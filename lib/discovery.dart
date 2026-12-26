import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'renderer.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:nsd/nsd.dart';

import 'catalog.dart';
export 'catalog.dart';

typedef Endpoint = ({String type, String address, int port});

class Device {
  Device(this.name, this.host, this.id);
  final String id;
  final endpoints = <Endpoint>{};
  String name;
  Renderer? renderer;
  String? make, model;
  Endpoint? remoteEndpoint(String type) =>
      endpoints.where((e) => e.type == type).firstOrNull;
  bool get hasRemote =>
      renderer?.transport != null ||
      renderer?.volume != null ||
      remoteEndpoint('_mpd._tcp') != null ||
      remoteEndpoint('_xbmc-jsonrpc._tcp') != null;
  String get kind {
    if (renderer != null) {
      final text = '${renderer!.model ?? ''} ${renderer!.name}';
      if (RegExp(
        r'\b(tv|television|smarttv)\b',
        caseSensitive: false,
      ).hasMatch(text)) {
        return 'Likely TV';
      }
      return 'Media renderer';
    }
    if (services.contains('Kodi')) return 'Media center';
    if (services.contains('Music Player Daemon')) return 'Music player';
    if (services.contains('Google Cast')) return 'Cast receiver';
    if (services.contains('AirPlay')) return 'AirPlay receiver';
    if (services.contains('AirPlay audio') ||
        services.contains('Spotify Connect')) {
      return 'Audio receiver';
    }
    if (services.any((s) => s.toLowerCase().contains('printer'))) {
      return 'Printer';
    }
    if (services.any((s) => s.toLowerCase().contains('scanner'))) {
      return 'Scanner';
    }
    return 'Network device';
  }

  String get identity => [kind, ?make, ?model].join(' · ');

  final String? host;
  final addresses = <String>{};
  final services = <String>{};
}

List<Device> groupServices(Map<String, List<Service>> snapshots) {
  final devices = <String, Device>{};
  for (final entry in snapshots.entries) {
    for (final service in entry.value) {
      final host = service.host?.replaceFirst(RegExp(r'\.$'), '');
      final ips = service.addresses?.map((ip) => ip.address).toList() ?? [];
      final name = service.name?.trim();
      final key = host?.isNotEmpty == true
          ? host!.toLowerCase()
          : ips.firstOrNull ?? '${entry.key}/$name';
      final device = devices.putIfAbsent(
        key,
        () => Device(
          name?.isNotEmpty == true
              ? name!
              : host ?? ips.firstOrNull ?? 'Unnamed device',
          host,
          key,
        ),
      );
      device.addresses.addAll(ips);
      String? attribute(List<String> keys) {
        for (final key in keys) {
          final bytes = service.txt?[key];
          if (bytes == null || bytes.length > 128) continue;
          final value = utf8.decode(bytes, allowMalformed: true).trim();
          if (value.isNotEmpty && !RegExp(r'[\x00-\x1f\x7f]').hasMatch(value)) {
            return value;
          }
        }
        return null;
      }

      device.make ??= attribute(['manufacturer', 'make', 'brand', 'usb_MFG']);
      device.model ??= attribute([
        'model',
        'modelName',
        'usb_MDL',
        if (entry.key == '_googlecast._tcp' || entry.key == '_hap._tcp') 'md',
        if (entry.key == '_raop._tcp') 'am',
      ]);
      if (entry.key == '_googlecast._tcp') {
        device.name = attribute(['fn']) ?? device.name;
      }
      final label = categories[entry.key]!;
      device.services.add(label);
      if (service.port != null && service.port! > 0 && service.port! <= 65535) {
        for (final address in ips) {
          device.endpoints.add((
            type: entry.key,
            address: address,
            port: service.port!,
          ));
        }
        if (ips.isEmpty &&
            host != null &&
            RegExp(
              r'^[A-Za-z0-9_-]+(?:[.][A-Za-z0-9_-]+)*[.]local$',
              caseSensitive: false,
            ).hasMatch(host)) {
          device.endpoints.add((
            type: entry.key,
            address: host,
            port: service.port!,
          ));
        }
      }
    }
  }
  return devices.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}

class Scanner extends ChangeNotifier {
  Scanner({this.open = _open, this.close = stopDiscovery});
  final Future<Discovery> Function(String) open;
  final Future<void> Function(Discovery) close;
  static Future<Discovery> _open(String type) =>
      startDiscovery(type, ipLookupType: IpLookupType.any);

  bool? wifi;
  bool scanning = false;
  String? message;
  List<Device> devices = [];
  final events = <({DateTime time, String name, bool found})>[];
  void _recordChanges(List<Device> next) {
    final before = {for (final d in devices) d.id: d};
    final after = {for (final d in next) d.id: d};
    for (final d in [
      ...devices.where((d) => !after.containsKey(d.id)),
      ...next.where((d) => !before.containsKey(d.id)),
    ]) {
      events.add((
        time: DateTime.now(),
        name: d.name,
        found: after.containsKey(d.id),
      ));
    }
    if (events.length > 500) events.removeRange(0, events.length - 500);
    devices = next;
  }

  final _active = <Discovery, VoidCallback>{};
  Timer? _deadline;
  static const batchSize = 8;
  RendererSearch? _search;
  bool rendererUnavailable = false;
  final checked = <String>{};
  final failed = <String>{};
  Set<String> listening = {};
  String? focus;
  String get progress => focus != null
      ? 'Listening for ${categories[focus]}…'
      : 'Listening for services · group ${_batch + 1} of ${(categories.length / batchSize).ceil()}';
  int _batch = 0;
  int _generation = 0;
  bool _disposed = false;
  StreamSubscription<List<ConnectivityResult>>? _changes;

  void watch() {
    _changes = Connectivity().onConnectivityChanged.listen(
      (states) => network(states.contains(ConnectivityResult.wifi)),
      onError: (_) => network(false),
    );
    refresh();
  }

  Future<void> refresh() async {
    final version = _generation;
    try {
      final states = await Connectivity().checkConnectivity();
      if (version == _generation) {
        network(states.contains(ConnectivityResult.wifi));
      }
    } catch (_) {
      if (version == _generation) network(false);
    }
  }

  void network(bool connected) {
    if (_disposed || wifi == connected) return;
    wifi = connected;
    reset();
  }

  Future<void> _release(Discovery handle) async {
    try {
      await close(handle);
    } catch (_) {
      // The OS can already have released the session after a network change.
    }
  }

  void _end() {
    _generation++;
    scanning = false;
    _deadline?.cancel();
    _search?.close();
    _search = null;
    listening = {};
    _closeBatch();
  }

  void _closeBatch() {
    for (final entry in _active.entries) {
      entry.key.removeListener(entry.value);
      unawaited(_release(entry.key));
    }
    _active.clear();
  }

  void reset() {
    _end();
    devices = [];
    events.clear();
    checked.clear();
    failed.clear();
    focus = null;
    message = null;
    notifyListeners();
  }

  void stop() {
    _end();
    message = 'Scan stopped. Results may be incomplete.';
    notifyListeners();
  }

  void scan({String? only}) {
    if (_disposed ||
        wifi != true ||
        scanning ||
        (only != null && !categories.containsKey(only))) {
      return;
    }
    final version = ++_generation;
    final types = only == null ? categories.keys.toList() : [only];
    final snapshots = <String, List<Service>>{};
    scanning = true;
    focus = only;
    devices = [];
    events.clear();
    checked.clear();
    failed.clear();
    message = null;

    final renderers = <String, Renderer>{};
    final rendererIds = <String, String>{};
    void publish() {
      final next = groupServices(snapshots);
      for (final r in renderers.values) {
        var d = next
            .where((item) => item.addresses.contains(r.address))
            .firstOrNull;
        if (d == null) {
          d = Device(r.name, null, r.address);
          next.add(d);
        }
        final stableId = rendererIds[r.address] ??= d.id;
        if (stableId != d.id) {
          final merged = Device(r.name, d.host, stableId);
          merged.services.addAll(d.services);
          merged.addresses.addAll(d.addresses);
          merged.endpoints.addAll(d.endpoints);
          merged.make = d.make;
          merged.model = d.model;
          next[next.indexOf(d)] = merged;
          d = merged;
        }
        d.renderer = r;
        d.name = r.name;
        d.addresses.add(r.address);
        d.make = r.make ?? d.make;
        d.model = r.model ?? d.model;
        d.services.add('DLNA');
      }
      _recordChanges(next);
      notifyListeners();
    }

    rendererUnavailable = false;
    if (only == null && Platform.isAndroid) {
      _search = RendererSearch();
      unawaited(
        _search!.start(
          (r) {
            if (version != _generation) return;
            renderers[r.address] = r;
            publish();
          },
          () {
            if (version == _generation) {
              rendererUnavailable = true;
              notifyListeners();
            }
          },
        ),
      );
    }
    void runBatch(int index) {
      if (version != _generation) return;
      _batch = index;
      final batch = types.skip(index * batchSize).take(batchSize).toSet();
      listening = batch;
      bool current() => version == _generation && index == _batch;
      void advance() {
        if (!current()) return;
        _deadline?.cancel();
        for (final type in batch) {
          if (snapshots.containsKey(type)) {
            checked.add(type);
          } else {
            failed.add(type);
          }
        }
        if ((index + 1) * batchSize < types.length) {
          _closeBatch();
          runBatch(index + 1);
          return;
        }
        _end();
        message = checked.isEmpty && devices.isEmpty
            ? 'Discovery failed. Check local network access in Settings and try again.'
            : failed.isNotEmpty || rendererUnavailable
            ? 'Some services could not be checked. Try another scan.'
            : devices.isEmpty
            ? 'No devices found. Check local network access and make sure your devices are awake on this Wi-Fi.'
            : only == null
            ? 'Scan complete'
            : '${categories[only]} scan complete';
        notifyListeners();
      }

      _deadline = Timer(Duration(seconds: only == null ? 4 : 12), advance);
      notifyListeners();
      for (final type in batch) {
        unawaited(
          Future.sync(() => open(type)).then(
            (handle) {
              if (!current()) return _release(handle);
              void update() {
                if (!current()) return;
                snapshots[type] = handle.services;
                _recordChanges(groupServices(snapshots));
                notifyListeners();
              }

              _active[handle] = update;
              handle.addListener(update);
              update();
            },
            onError: (Object error) {
              if (!current()) return;
              failed.add(type);
              if (batch.every(failed.contains) && _search == null) advance();
            },
          ),
        );
      }
    }

    runBatch(0);
  }

  @override
  void dispose() {
    _disposed = true;
    _changes?.cancel();
    _end();
    super.dispose();
  }
}
