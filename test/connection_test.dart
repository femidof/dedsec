import 'dart:io';

import 'package:dedsec/connection.dart';
import 'package:dedsec/discovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nsd/nsd.dart';

void main() {
  test('groups devices without assigning ports to unrelated addresses', () {
    final device = groupServices({
      '_http._tcp': [
        Service(
          name: 'Panel',
          host: 'desk.local',
          addresses: [InternetAddress('192.0.2.3')],
          port: 8080,
        ),
      ],
      '_smb._tcp': [
        Service(
          name: 'Files',
          host: 'desk.local',
          addresses: [InternetAddress('2001:db8::1')],
          port: 445,
        ),
      ],
      '_ipp._tcp': [
        const Service(name: 'Printer', host: 'desk.local', port: 0),
      ],
    }).single;
    expect(device.endpoints.map((e) => serviceUri(e).toString()), [
      'http://192.0.2.3:8080/',
      'smb://[2001:db8::1]:445/',
    ]);
    expect(
      serviceUri((type: '_airplay._tcp', address: 'desk.local', port: 7000)),
      isNull,
    );
  });
  testWidgets(
    'Connect opens a real loopback connection and Disconnect closes it',
    (tester) async {
      await tester.runAsync(() async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final accepted = server.first.timeout(const Duration(seconds: 5));
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ConnectionRow(
                  endpoint: (
                    type: '_http._tcp',
                    address: server.address.address,
                    port: server.port,
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Connect'));
          final peer = await accepted;
          try {
            final eof = peer.drain<void>();
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
            expect(find.text('TCP connected'), findsOneWidget);
            await tester.tap(find.text('Disconnect'));
            await eof.timeout(const Duration(seconds: 3));
            await tester.pump();
            expect(find.text('Disconnected'), findsOneWidget);
          } finally {
            peer.destroy();
          }
        } finally {
          await server.close();
        }
      });
    },
    timeout: const Timeout(Duration(seconds: 12)),
  );
}
