import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:nsd/nsd.dart';

const categories = {
  '_https._tcp': 'Secure web',
  '_ipps._tcp': 'Secure printer',
  '_ipp._tcp': 'Printer',
  '_airplay._tcp': 'AirPlay',
  '_googlecast._tcp': 'Google Cast',
  '_http._tcp': 'Web',
  '_smb._tcp': 'File sharing',
};

typedef Endpoint = ({String type, String address, int port});

class Device {
  Device(this.name, this.host, this.id);
  final String id;
  final endpoints = <Endpoint>{};
  final String name;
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
    message = null;
    notifyListeners();
  }

  void stop() {
    _end();
    message = 'Scan stopped. Results may be incomplete.';
    notifyListeners();
  }

  void scan() {
    if (_disposed || wifi != true || scanning) return;
    final version = ++_generation;
    final snapshots = <String, List<Service>>{};
    scanning = true;
    devices = [];
    events.clear();
    message = null;
    notifyListeners();
    void finish() {
      if (_generation != version) return;
      _end();
      message = snapshots.isEmpty
          ? 'Discovery failed. Check local network access in Settings and try again.'
          : snapshots.length < categories.length
          ? 'Some services could not be checked. Try another scan.'
          : devices.isEmpty
          ? 'No devices found. Check local network access and make sure your devices are awake on this Wi-Fi.'
          : 'Scan complete';
      notifyListeners();
    }

    _deadline = Timer(const Duration(seconds: 12), finish);
    var failures = 0;
    for (final type in categories.keys) {
      unawaited(
        Future.sync(() => open(type)).then(
          (handle) {
            if (_generation != version) return _release(handle);
            void update() {
              if (_generation != version) return;
              snapshots[type] = handle.services;
              _recordChanges(groupServices(snapshots));
              notifyListeners();
            }

            _active[handle] = update;
            handle.addListener(update);
            update();
          },
          onError: (Object error) {
            if (++failures == categories.length) finish();
          },
        ),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _changes?.cancel();
    _end();
    super.dispose();
  }
}
