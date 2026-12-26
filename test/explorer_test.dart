import 'dart:io';

import 'package:dedsec/discovery.dart';
import 'package:dedsec/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nsd/nsd.dart';

void main() {
  test('iOS declares every catalog entry once', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final declared = RegExp(r'<string>(_[^<]+\._tcp)</string>')
        .allMatches(plist)
        .map((m) => m[1]);
    expect(declared, unorderedEquals(catalog.keys));
    for (final type in catalog.keys) {
      expect(type, matches(RegExp(r'^_[A-Za-z0-9-]{1,15}\._tcp$')));
    }
    expect(categories.values.toSet(), hasLength(catalog.length));
  });
  testWidgets('scan rotates service groups and preserves earlier results', (
    t,
  ) async {
    final active = <String, Discovery>{};
    final scanner =
        Scanner(
            open: (type) async => active[type] = Discovery(type),
            close: (d) async {
              active.remove(d.id);
            },
          )
          ..network(true)
          ..scan();
    addTearDown(scanner.dispose);
    await t.pump();
    final first = active['_ipp._tcp']!;
    first.add(const Service(name: 'Desk', host: 'desk.local'));
    await t.pump(const Duration(seconds: 4));
    expect(active.length, Scanner.batchSize);
    first.add(const Service(name: 'Discard me', host: 'late.local'));
    active['_rtsp._tcp']!.add(
      const Service(name: 'Camera', host: 'cam.local', port: 8554),
    );
    await t.pump(const Duration(seconds: 4));
    active['_hap._tcp']!.add(const Service(name: 'Light', host: 'lamp.local'));
    await t.pump(const Duration(seconds: 4));
    expect(scanner.devices.map((d) => d.name), ['Camera', 'Desk', 'Light']);
    expect(scanner.checked, unorderedEquals(catalog.keys));
    expect(active, isEmpty);
  });
  testWidgets('search, focused scan and open the selected service', (t) async {
    final handles = <String, Discovery>{};
    final scanner = Scanner(
      open: (type) async => handles[type] = Discovery(type),
      close: (_) async {},
    )..network(true);
    addTearDown(scanner.dispose);
    await t.pumpWidget(DedSec(scanner: scanner));
    await t.tap(find.text('Explore services'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'rtsp');
    await t.pumpAndSettle();
    await t.tap(find.text('Video stream'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Scan only Video stream'));
    await t.pumpAndSettle();
    await t.tap(find.text('Scan only Video stream'));
    await t.pump();
    expect(handles.keys, ['_rtsp._tcp']);
    handles.values.single.add(
      const Service(name: 'Studio camera', host: 'cam.local', port: 8554),
    );
    await t.pump(const Duration(seconds: 12));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Studio camera'));
    await t.pumpAndSettle();
    await t.tap(find.text('Studio camera'));
    await t.pumpAndSettle();
    expect(find.text('rtsp://cam.local:8554/'), findsOneWidget);
    expect(find.text('Open in app'), findsOneWidget);
  });
}
