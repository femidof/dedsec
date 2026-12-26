import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

const rendererUrn = 'urn:schemas-upnp-org:device:MediaRenderer:1';
typedef Control = ({String urn, Uri url});

String? _field(XmlElement e, String name) {
  final value = e.getElement(name)?.innerText.trim();
  return value == null || value.isEmpty || value.length > 256 ? null : value;
}

bool _sameHost(Uri uri, String host) =>
    uri.scheme == 'http' &&
    uri.host == host &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment &&
    uri.port > 0 &&
    uri.port <= 65535;

Uri? descriptionLocation(String reply, InternetAddress source) {
  if (source.type != InternetAddressType.IPv4) return null;
  final b = source.rawAddress;
  if (!(b[0] == 10 ||
      b[0] == 192 && b[1] == 168 ||
      b[0] == 172 && b[1] >= 16 && b[1] <= 31)) {
    return null;
  }
  if (!reply.startsWith('HTTP/1.1 200 ')) return null;
  final raw = RegExp(
    r'^location:[ \t]*([^\r\n]+)',
    caseSensitive: false,
    multiLine: true,
  ).firstMatch(reply)?.group(1);
  final url = raw == null ? null : Uri.tryParse(raw.trim());
  return url != null && _sameHost(url, source.address) ? url : null;
}

Future<XmlElement> _xml(Uri uri, {String? action, String? body}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  client.findProxy = (_) => 'DIRECT';
  Future<XmlElement> read() async {
    final request = await client.openUrl(action == null ? 'GET' : 'POST', uri);
    request.followRedirects = false;
    if (action != null) {
      request.headers.contentType = ContentType(
        'text',
        'xml',
        charset: 'utf-8',
      );
      request.headers.set('SOAPAction', '"$action"');
      final bytes = utf8.encode(body!);
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close();
    if (response.statusCode != 200) {
      throw const HttpException('Request declined');
    }
    final data = <int>[];
    await for (final chunk in response) {
      if (data.length + chunk.length > 262144) throw const FormatException();
      data.addAll(chunk);
    }
    final text = utf8.decode(data);
    if (text.contains('<!DOCTYPE') || text.contains('<!ENTITY')) {
      throw const FormatException();
    }
    return XmlDocument.parse(text).rootElement;
  }

  try {
    return await read().timeout(const Duration(seconds: 4));
  } finally {
    client.close(force: true);
  }
}

class Renderer {
  Renderer(
    this.address,
    this.name,
    this.make,
    this.model,
    this.transport,
    this.volume,
  );
  final String address, name;
  final String? make, model;
  final Control? transport, volume;

  static Renderer? parse(Uri location, XmlElement root) {
    final device = root.getElement('device');
    if (device == null ||
        !(_field(device, 'deviceType') ?? '').startsWith(
          'urn:schemas-upnp-org:device:MediaRenderer:',
        )) {
      return null;
    }
    final base = Uri.tryParse(_field(root, 'URLBase') ?? '') ?? location;
    final services =
        device.getElement('serviceList')?.findElements('service') ??
        <XmlElement>[];
    Control? find(String kind) {
      for (final service in services) {
        final urn = _field(service, 'serviceType');
        final endpoint = _field(service, 'controlURL');
        if (urn == null ||
            endpoint == null ||
            !RegExp('^urn:schemas-upnp-org:service:$kind:[0-9]+\$')
                .hasMatch(urn)) {
          continue;
        }
        final url = (base.hasAuthority ? base : location).resolve(endpoint);
        if (_sameHost(url, location.host)) return (urn: urn, url: url);
      }
      return null;
    }

    return Renderer(
      location.host,
      _field(device, 'friendlyName') ?? location.host,
      _field(device, 'manufacturer'),
      _field(device, 'modelName'),
      find('AVTransport'),
      find('RenderingControl'),
    );
  }

  Future<XmlElement> _call(
    Control control,
    String action,
    String params,
  ) async {
    final urn = control.urn;
    final root = await _xml(
      control.url,
      action: '$urn#$action',
      body:
          '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
          '<u:$action xmlns:u="$urn"><InstanceID>0</InstanceID>$params</u:$action></s:Body></s:Envelope>',
    );
    return root.descendantElements.firstWhere(
      (e) => e.name.local == '${action}Response',
    );
  }

  Future<void> send(String action) async {
    if (action == 'Louder' || action == 'Quieter') {
      const channel = '<Channel>Master</Channel>';
      final response = await _call(volume!, 'GetVolume', channel);
      final current = int.parse(
        response.descendantElements
            .firstWhere((e) => e.name.local == 'CurrentVolume')
            .innerText
            .trim(),
      );
      if (current < 0 || current > 100) throw const FormatException();
      final next = (current + (action == 'Louder' ? 2 : -2)).clamp(0, 100);
      await _call(
        volume!,
        'SetVolume',
        '$channel<DesiredVolume>$next</DesiredVolume>',
      );
    } else {
      if (!const {
        'Play',
        'Pause',
        'Stop',
        'Next',
        'Previous',
      }.contains(action)) {
        throw ArgumentError();
      }
      await _call(
        transport!,
        action,
        action == 'Play' ? '<Speed>1</Speed>' : '',
      );
    }
  }
}

class RendererSearch {
  RawDatagramSocket? _socket;
  bool _closed = false;
  final _seen = <String>{};
  void close() {
    _closed = true;
    _socket?.close();
  }

  Future<void> start(
    void Function(Renderer) found,
    void Function() failed,
  ) async {
    try {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      if (_closed) {
        socket.close();
        return;
      }
      _socket = socket;
      socket.multicastHops = 1;
      socket.listen(
        (event) {
          if (event != RawSocketEvent.read || _closed) return;
          final packet = socket.receive();
          if (packet == null ||
              packet.data.length > 8192 ||
              _seen.length >= 32) {
            return;
          }
          try {
            final location = descriptionLocation(
              latin1.decode(packet.data),
              packet.address,
            );
            if (location != null && _seen.add(location.host)) {
              unawaited(_load(location, found));
            }
          } on FormatException {
            return;
          }
        },
        onError: (Object e) {
          if (!_closed) failed();
        },
      );
      final request = ascii.encode(
        'M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 2\r\nST: $rendererUrn\r\n\r\n',
      );
      if (socket.send(request, InternetAddress('239.255.255.250'), 1900) == 0) {
        failed();
      }
    } catch (_) {
      if (!_closed) failed();
    }
  }

  Future<void> _load(Uri location, void Function(Renderer) found) async {
    try {
      final renderer = Renderer.parse(location, await _xml(location));
      if (!_closed && renderer != null) found(renderer);
    } catch (_) {
      /* Malformed or unavailable device descriptions are ignored. */
    }
  }
}
