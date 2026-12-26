import 'dart:convert';
import 'dart:io';

import 'package:dedsec/discovery.dart';
import 'package:dedsec/renderer.dart';
import 'package:dedsec/remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsd/nsd.dart';
import 'package:xml/xml.dart';

void main() {
  test(
    'Cast metadata describes the receiver without assuming a maker or remote',
    () {
      final device = groupServices({
        '_googlecast._tcp': [
          Service(
            name: 'id',
            txt: {'fn': utf8.encode('Living room'), 'md': utf8.encode('TV 42')},
          ),
        ],
      }).single;
      expect(device.name, 'Living room');
      expect(device.model, 'TV 42');
      expect(device.make, isNull);
      expect(device.hasRemote, isFalse);
    },
  );
  test('DLNA description and control URLs must stay on the responder', () {
    final ip = InternetAddress('192.168.1.7');
    Uri? location(String host) => descriptionLocation(
      'HTTP/1.1 200 OK\r\nLOCATION: http://$host:1400/desc.xml\r\n\r\n',
      ip,
    );
    expect(location('192.168.1.8'), isNull);
    expect(location('example.org'), isNull);
    final renderer = Renderer.parse(
      location(ip.address)!,
      XmlDocument.parse(
        '''<root xmlns="urn:schemas-upnp-org:device-1-0"><device>
 <deviceType>$rendererUrn</deviceType><friendlyName>Living room TV</friendlyName>
 <manufacturer>Example</manufacturer><modelName>Screen 7</modelName>
 <serviceList>
 <service><serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType><controlURL>/play</controlURL></service>
 <service><serviceType>urn:schemas-upnp-org:service:RenderingControl:1</serviceType><controlURL>http://192.168.1.9/other</controlURL></service>
 </serviceList></device></root>''',
      ).rootElement,
    )!;
    expect(renderer.make, 'Example');
    expect(renderer.model, 'Screen 7');
    expect(renderer.transport!.url.toString(), 'http://192.168.1.7:1400/play');
    expect(renderer.volume, isNull);
  });
  test('DLNA play posts a SOAP action and volume changes use current value', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final actions = <String>[];
    server.listen((req) async {
      final name = req.headers
          .value('soapaction')!
          .split('#')
          .last
          .replaceAll('"', '');
      actions.add(name);
      final data = await utf8.decoder.bind(req).join();
      if (name == 'Play') expect(data, contains('<Speed>1</Speed>'));
      if (name == 'SetVolume') {
        expect(data, contains('<DesiredVolume>100</DesiredVolume>'));
      }
      req.response.write(
        '<Envelope><Body><${name}Response><CurrentVolume>99</CurrentVolume></${name}Response></Body></Envelope>',
      );
      await req.response.close();
    });
    final uri = Uri.parse('http://127.0.0.1:${server.port}/control');
    final renderer = Renderer(
      uri.host,
      'Test',
      null,
      null,
      (url: uri, urn: 'urn:schemas-upnp-org:service:AVTransport:1'),
      (url: uri, urn: 'urn:schemas-upnp-org:service:RenderingControl:1'),
    );
    await renderer.send('Play');
    await renderer.send('Louder');
    expect(actions, ['Play', 'GetVolume', 'SetVolume']);
  });
  for (final kodi in [true, false]) {
    test(
      kodi
          ? 'Kodi navigation waits for a JSON reply'
          : 'MPD requires a greeting and acknowledgment',
      () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(server.close);
        server.listen((peer) async {
          if (!kodi) peer.writeln('OK MPD 0.23.0');
          final line = await peer
              .cast<List<int>>()
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .first;
          if (kodi) {
            expect(jsonDecode(line)['method'], 'Input.Left');
            peer.write('{"jsonrpc":"2.0","id":1,"result":"OK"}');
          } else {
            expect(line, 'pause 1');
            peer.writeln('OK');
          }
          await peer.flush();
          await peer.close();
        });
        await playerCommand((
          address: server.address.address,
          port: server.port,
          type: kodi ? '_xbmc-jsonrpc._tcp' : '_mpd._tcp',
        ), kodi ? 'Left' : 'Pause');
      },
    );
  }
}
