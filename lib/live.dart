import 'style.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'discovery.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key, required this.scanner, required this.details});
  final Scanner scanner;
  final ValueChanged<Device> details;
  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  var interfaces = NetworkInterface.list(includeLinkLocal: true);
  @override
  Widget build(BuildContext context) {
    final s = widget.scanner;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Network'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Map'),
              Tab(text: 'Activity'),
              Tab(text: 'This phone'),
            ],
          ),
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: s,
            builder: (context, _) {
              return Column(
                children: [
                  ListTile(
                    title: Text(
                      s.scanning
                          ? 'Scanning…'
                          : s.wifi == true
                          ? 'Wi-Fi connected'
                          : 'Wi-Fi unavailable',
                    ),
                    subtitle: Text(
                      s.message ?? 'Only advertised services appear here.',
                    ),
                    trailing: FilledButton(
                      onPressed: s.wifi != true
                          ? s.refresh
                          : s.scanning
                          ? s.stop
                          : s.scan,
                      child: Text(
                        s.wifi != true
                            ? 'Retry'
                            : s.scanning
                            ? 'Stop'
                            : 'Scan',
                      ),
                    ),
                  ),
                  if (s.scanning) const LinearProgressIndicator(),
                  const Divider(),
                  Expanded(
                    child: TabBarView(
                      children: [
                        ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: s.devices.length + 1,
                          itemBuilder: (context, i) {
                            if (i == 0) {
                              return ListTile(
                                leading: const Icon(Icons.wifi),
                                title: Text(
                                  'Wi-Fi · ${s.devices.length} ${s.devices.length == 1 ? 'device' : 'devices'}',
                                ),
                                subtitle: Text(
                                  s.devices.isEmpty
                                      ? 'Scan to discover devices.'
                                      : 'Select a device for its details.',
                                ),
                              );
                            }
                            final d = s.devices[i - 1];
                            return Container(
                              margin: const EdgeInsets.only(left: 27),
                              decoration: const BoxDecoration(
                                border: Border(
                                  left: BorderSide(
                                    color: Color(0xff60938a),
                                    width: 2,
                                  ),
                                ),
                              ),
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.horizontal_rule),
                                onTap: () => widget.details(d),
                                title: Text(d.name),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (d.addresses.isNotEmpty)
                                      Text(
                                        d.addresses.join(', '),
                                        style: addressStyle,
                                      ),
                                    for (final label in d.services)
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.subdirectory_arrow_right,
                                            size: 18,
                                          ),
                                          Expanded(
                                            child: Text(_label(d, label)),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        if (s.events.isEmpty)
                          const Center(
                            child: Text('No device changes in this scan.'),
                          )
                        else
                          ListView.builder(
                            itemCount: s.events.length,
                            itemBuilder: (context, i) {
                              final e = s.events[s.events.length - 1 - i];
                              return ListTile(
                                leading: Icon(
                                  e.found
                                      ? Icons.add_circle_outline
                                      : Icons.remove_circle_outline,
                                ),
                                title: Text(e.name),
                                subtitle: Text(
                                  e.found
                                      ? 'First seen'
                                      : 'No longer advertised',
                                ),
                                trailing: Text(
                                  e.time.toString().substring(11, 19),
                                ),
                              );
                            },
                          ),
                        FutureBuilder(
                          future: interfaces,
                          builder: (context, snapshot) => ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              ListTile(
                                title: const Text('Local interfaces'),
                                subtitle: const Text(
                                  'Includes Wi-Fi, mobile and VPN interfaces when available.',
                                ),
                                trailing: IconButton(
                                  tooltip: 'Refresh addresses',
                                  icon: const Icon(Icons.refresh),
                                  onPressed: () => setState(
                                    () => interfaces = NetworkInterface.list(
                                      includeLinkLocal: true,
                                    ),
                                  ),
                                ),
                              ),
                              if (snapshot.connectionState !=
                                  ConnectionState.done)
                                const LinearProgressIndicator()
                              else if (snapshot.hasError)
                                const Text(
                                  'Could not read local addresses. Try refreshing.',
                                )
                              else if (snapshot.data!.isEmpty)
                                const Text('No local addresses found.')
                              else
                                for (final n in snapshot.data!)
                                  ListTile(
                                    title: Text(n.name),
                                    subtitle: SelectableText(
                                      n.addresses
                                          .map((a) => a.address)
                                          .join('\n'),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _label(Device d, String label) {
    final ports = d.endpoints
        .where((e) => categories[e.type] == label)
        .map((e) => '$label · TCP ${e.port}')
        .toSet();
    return ports.isEmpty ? label : ports.join(', ');
  }
}
