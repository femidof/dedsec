import 'dart:convert';
import 'dart:typed_data';

import 'package:dedsec/reports.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Nmap keeps port states separate from host status', () {
    final report = parseReport(
      utf8.encode(
        '''<?xml version="1.0"?>
<!DOCTYPE nmaprun>
<nmaprun><host><status state="up"/><address addr="192.0.2.1"/>
<ports><port protocol="tcp" portid="443"><state state="open"/><service name="https"/></port>
<port protocol="tcp" portid="80"><state state="closed"/></port></ports>
</host><host><address addr="2001:db8::1"/><status state="down"/></host></nmaprun>''',
      ),
    );
    expect(report.rows.map((r) => r.state), ['open', 'closed', 'down']);
    expect(report.rows.first.detail, 'tcp · 443 · https');
  });
  test(
    'CSV accepts quoted fields, reordered headers and plain address lists',
    () {
      final report = parseReport(
        utf8.encode(
          'classification,saddr,sport\r\n"reply, recorded",192.0.2.2,80\r\n',
        ),
      );
      expect(report.rows.single.state, 'reply, recorded');
      expect(report.rows.single.detail, 'Port 80');
      expect(parseReport(utf8.encode('192.0.2.3\n192.0.2.4')).rows.length, 2);
    },
  );
  test('rejects invalid, oversized and entity-bearing reports', () {
    for (final input in [
      'saddr\ninvalid',
      '<unrelated/>',
      '<!DOCTYPE nmaprun [<!ENTITY a "text">]><nmaprun/>',
    ]) {
      expect(() => parseReport(utf8.encode(input)), throwsFormatException);
    }
    expect(() => parseReport(Uint8List(maxBytes + 1)), throwsFormatException);
  });
}
