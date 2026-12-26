import 'style.dart';

import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xml/xml.dart';

typedef Finding = ({String address, String state, String detail});
typedef Report = ({String source, List<Finding> rows});
const maxBytes = 2 * 1024 * 1024;

Report parseReport(Uint8List bytes) {
  if (bytes.length > maxBytes) throw const FormatException();
  final text = utf8.decode(bytes).trim();
  final rows = <Finding>[];
  void add(String address, String state, String detail) {
    if (rows.length >= 10000 ||
        InternetAddress.tryParse(address) == null ||
        state.length > 80 ||
        detail.length > 512) {
      throw const FormatException();
    }
    rows.add((
      address: address,
      state: state.isEmpty ? 'Unknown' : state,
      detail: detail,
    ));
  }

  final xml = text.startsWith('<');
  if (xml) {
    if (text.contains('<!ENTITY') || '<'.allMatches(text).length > 50000) {
      throw const FormatException();
    }
    final root = XmlDocument.parse(text).rootElement;
    if (root.name.local != 'nmaprun') throw const FormatException();
    for (final host in root.findElements('host')) {
      final ip = host
          .findElements('address')
          .map((a) => a.getAttribute('addr') ?? '')
          .where((a) => InternetAddress.tryParse(a) != null)
          .firstOrNull;
      if (ip == null) throw const FormatException();
      final name = host
          .getElement('hostnames')
          ?.getElement('hostname')
          ?.getAttribute('name');
      final ports =
          host.getElement('ports')?.findElements('port') ?? <XmlElement>[];
      if (ports.isEmpty) {
        add(
          ip,
          host.getElement('status')?.getAttribute('state') ?? '',
          name ?? 'Host',
        );
      }
      for (final port in ports) {
        final service = port.getElement('service');
        add(
          ip,
          port.getElement('state')?.getAttribute('state') ?? '',
          [
            name,
            port.getAttribute('protocol'),
            port.getAttribute('portid'),
            service?.getAttribute('name'),
            service?.getAttribute('product'),
            service?.getAttribute('version'),
          ].whereType<String>().join(' · '),
        );
      }
    }
  } else {
    if (','.allMatches(text).length > 150000 ||
        '\n'.allMatches(text).length > 10001) {
      throw const FormatException();
    }
    final records = csv.decode(text);
    if (records.isEmpty) throw const FormatException();
    final header = records.first
        .map((e) => e.toString().trim().toLowerCase())
        .toList();
    final bare =
        header.length == 1 && InternetAddress.tryParse(header.single) != null;
    if (bare) header[0] = 'saddr';
    if (!header.contains('saddr')) throw const FormatException();
    for (final record in records.skip(bare ? 0 : 1)) {
      if (record.length != header.length) throw const FormatException();
      String? field(String key) {
        final i = header.indexOf(key);
        return i < 0 ? null : record[i].toString().trim();
      }

      add(
        field('saddr')!,
        field('classification') ?? 'Recorded',
        [
          if (field('sport') != null) 'Port ${field('sport')}',
          if (field('success') != null) 'Success ${field('success')}',
          field('timestamp_str'),
        ].whereType<String>().join(' · '),
      );
    }
  }
  return (source: xml ? 'Nmap XML' : 'ZMap CSV', rows: rows);
}

class Reports extends StatefulWidget {
  const Reports({super.key});
  @override
  State<Reports> createState() => _ReportsState();
}

class _ReportsState extends State<Reports> {
  Report? report;
  String? error, filter;
  bool loading = false;
  String query = '';
  String filename = '';
  Future<void> pick() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final file = await openFile();
      if (file == null) return;
      if (await file.length() > maxBytes) throw const FormatException();
      final parsed = await compute(parseReport, await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        report = parsed;
        filename = file.name;
        query = '';
        filter = null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not read this file. Choose Nmap XML or ZMap CSV up to 2 MB and 10,000 results.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = report;
    final rows = data?.rows ?? <Finding>[];
    final counts = <String, int>{};
    for (final row in rows) {
      counts.update(row.state, (n) => n + 1, ifAbsent: () => 1);
    }
    final visible = rows
        .where(
          (r) =>
              (filter == null || r.state == filter) &&
              '${r.address} ${r.detail} ${r.state}'.toLowerCase().contains(
                query,
              ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan reports'),
        actions: [
          IconButton(
            tooltip: 'Import report',
            onPressed: loading ? null : pick,
            icon: const Icon(Icons.file_open_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: visible.length + 1,
          itemBuilder: (context, i) {
            if (i > 0) {
              final r = visible[i - 1];
              return SelectionArea(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.address, style: addressStyle),
                  subtitle: Text(
                    [
                      r.state,
                      r.detail,
                    ].where((s) => s.isNotEmpty).join('  ·  '),
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (loading) const LinearProgressIndicator(),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (data == null) ...[
                  const SizedBox(height: 12),
                  const RadarPanel(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Icon(
                        Icons.insert_chart_outlined,
                        size: 64,
                        color: mint,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Explore a saved scan',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Choose an Nmap XML or ZMap CSV file to review addresses and services. DedSec reads it locally and clears the view when you leave.',
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: loading ? null : pick,
                    child: const Text('Choose report'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Up to 2 MB and 10,000 results',
                    textAlign: TextAlign.center,
                  ),
                ] else ...[
                  Text(
                    data.source,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(filename, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 12),
                  Text(
                    '${rows.map((r) => r.address).toSet().length} addresses  ·  ${rows.length} records',
                  ),
                  const SizedBox(height: 12),
                  if (rows.isNotEmpty && counts.length <= 12)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Row(
                        children: [
                          for (final e in counts.entries.take(12).indexed)
                            Expanded(
                              flex: e.$2.value,
                              child: Container(
                                height: 12,
                                color: Colors
                                    .primaries[(e.$1 + 8) %
                                        Colors.primaries.length]
                                    .shade700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 56,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: counts.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, j) {
                        final e = counts.entries.elementAt(j);
                        return FilterChip(
                          label: Text('${e.key}  ${e.value}'),
                          selected: filter == e.key,
                          avatar: CircleAvatar(
                            backgroundColor: Colors
                                .primaries[(j + 8) % Colors.primaries.length]
                                .shade700,
                          ),
                          onSelected: (on) =>
                              setState(() => filter = on ? e.key : null),
                        );
                      },
                    ),
                  ),
                  TextField(
                    key: ObjectKey(data.rows),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'Search addresses or services',
                    ),
                    onChanged: (v) =>
                        setState(() => query = v.trim().toLowerCase()),
                  ),
                  if (query.isNotEmpty || filter != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'Showing ${visible.length} of ${rows.length} records',
                        ),
                      ),
                    ),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Text(
                        rows.isEmpty
                            ? 'No records in this report.'
                            : 'No matching records.',
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
