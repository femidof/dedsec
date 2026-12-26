import 'dart:async';
import 'dart:io';

import 'package:dedsec/discovery.dart';
import 'package:dedsec/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsd/nsd.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Wi-Fi, live updates, host merging, details and scan expiry', (
    tester,
  ) async {
    final sessions = <String, Discovery>{};
    final closed = <Discovery>[];
    final scanner = Scanner(
      open: (type) async => sessions[type] = Discovery(type),
      close: (d) async => closed.add(d),
    )..network(false);
    addTearDown(scanner.dispose);
    await tester.pumpWidget(DedSec(scanner: scanner));
    expect(find.text('Scan network'), findsNothing);
    scanner.network(true);
    await tester.pump();
    await tester.tap(find.text('Scan network'));
    await tester.pump();
    sessions['_ipp._tcp']!.add(
      Service(
        name: 'Office',
        host: 'print.local.',
        addresses: [InternetAddress('192.168.1.12')],
      ),
    );
    sessions['_http._tcp']!.add(
      const Service(name: 'Control', host: 'PRINT.local'),
    );
    await tester.pump();
    expect(scanner.devices, hasLength(1));
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    expect(closed, unorderedEquals(sessions.values));
    await tester.scrollUntilVisible(find.text('Office'), 150);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Office'));
    await tester.pumpAndSettle();
    expect(find.text('Printer, Web'), findsOneWidget);
    expect(find.text('print.local'), findsOneWidget);
  });

  testWidgets('late discoveries are released after disconnection', (
    tester,
  ) async {
    final pending = Completer<Discovery>();
    var closed = 0;
    final scanner =
        Scanner(
            open: (_) => pending.future,
            close: (d) async {
              closed++;
            },
          )
          ..network(true)
          ..scan()
          ..network(false);
    pending.complete(Discovery('late'));
    await tester.pump();
    expect(closed, Scanner.batchSize);
    expect(scanner.devices, isEmpty);
    expect(scanner.scanning, isFalse);
    scanner.dispose();
  });

  testWidgets('native errors do not appear as empty success', (tester) async {
    final scanner = Scanner(open: (_) async => throw StateError('denied'))
      ..network(true)
      ..scan();
    await tester.pump();
    expect(scanner.scanning, isFalse);
    expect(scanner.message, contains('failed'));
    scanner.dispose();
  });

  testWidgets(
    'stopping then rescanning ignores old events and reports empty scans',
    (tester) async {
      final handles = <Discovery>[];
      final scanner =
          Scanner(
              open: (type) async {
                final handle = Discovery(type);
                handles.add(handle);
                return handle;
              },
              close: (_) async {},
            )
            ..network(true)
            ..scan();
      await tester.pump();
      scanner.stop();
      expect(scanner.message, contains('stopped'));
      scanner.scan();
      await tester.pump();
      handles.first.add(const Service(name: 'Stale printer'));
      expect(scanner.devices, isEmpty);
      await tester.pump(const Duration(seconds: 13));
      expect(scanner.message, contains('No devices found'));
      scanner.dispose();
    },
  );

  testWidgets('partial discovery remains useful and is labelled', (
    tester,
  ) async {
    final printer = Discovery('printer');
    final scanner =
        Scanner(
            open: (type) async {
              if (type == '_ipp._tcp') return printer;
              throw StateError('unavailable');
            },
            close: (_) async {},
          )
          ..network(true)
          ..scan();
    await tester.pump();
    printer.add(const Service(name: 'Studio'));
    await tester.pump(const Duration(seconds: 13));
    expect(scanner.message, contains('Some services'));
    expect(scanner.devices.single.name, 'Studio');
    scanner.dispose();
  });

  testWidgets(
    'map shows announced ports and activity tracks the last service',
    (tester) async {
      final handles = <String, Discovery>{};
      final scanner =
          Scanner(
              open: (type) async => handles[type] = Discovery(type),
              close: (_) async {},
            )
            ..network(true)
            ..scan();
      addTearDown(scanner.dispose);
      await tester.pumpWidget(DedSec(scanner: scanner));
      const printer = Service(
        name: 'Office',
        host: 'office.local',
        port: 631,
        type: '_ipp._tcp',
      );
      const web = Service(
        name: 'Panel',
        host: 'office.local',
        port: 80,
        type: '_http._tcp',
      );
      handles['_ipp._tcp']!.add(printer);
      handles['_http._tcp']!.add(web);
      await tester.pump();
      await tester.ensureVisible(find.text('Network map & activity'));
      await tester.tap(find.text('Network map & activity'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Printer · TCP 631'), findsOneWidget);
      expect(scanner.events.length, 1);
      handles['_http._tcp']!.remove(web);
      expect(scanner.events.length, 1);
      handles['_ipp._tcp']!.remove(printer);
      expect(scanner.events.last.found, isFalse);
      scanner.stop();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('device heading stays readable across theme changes', (
    tester,
  ) async {
    final scanner = Scanner()..network(true);
    addTearDown(scanner.dispose);
    final platform = tester.platformDispatcher;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    platform.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(DedSec(scanner: scanner));
    for (final mode in [Brightness.light, Brightness.dark]) {
      platform.platformBrightnessTestValue = mode;
      await tester.pumpAndSettle();
      final heading = find.text('Devices');
      final color = tester.widget<Text>(heading).style!.color!;
      final bg = Theme.of(tester.element(heading)).scaffoldBackgroundColor;
      final values = [color.computeLuminance(), bg.computeLuminance()]..sort();
      expect(
        (values.last + 0.05) / (values.first + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
}
