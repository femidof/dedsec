import 'package:material_ui/material_ui.dart';

import 'discovery.dart';
import 'style.dart';

const families = {
  Family.media: (Icons.cast, 'Media'),
  Family.files: (Icons.folder_outlined, 'Files'),
  Family.office: (Icons.print_outlined, 'Office'),
  Family.home: (Icons.home_outlined, 'Smart home'),
  Family.web: (Icons.language, 'Web'),
};

class Explorer extends StatefulWidget {
  const Explorer({super.key, required this.scanner, required this.details});
  final Scanner scanner;
  final void Function(Device, String) details;
  @override
  State<Explorer> createState() => _ExplorerState();
}

class _ExplorerState extends State<Explorer> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String query = '';
  Family? family;
  bool foundOnly = false;
  @override
  Widget build(BuildContext context) {
    final s = widget.scanner;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Service explorer')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListenableBuilder(
              listenable: s,
              builder: (context, _) {
                final matches = {
                  for (final entry in catalog.entries)
                    entry.key: s.devices
                        .where((d) => d.services.contains(entry.value.name))
                        .toList(),
                };
                final count = matches.values
                    .where((list) => list.isNotEmpty)
                    .length;
                final entries =
                    catalog.entries.where((entry) {
                      final kind = entry.value;
                      return (!foundOnly || matches[entry.key]!.isNotEmpty) &&
                          (family == null || kind.family == family) &&
                          '${entry.key} ${kind.name} ${kind.hint}'
                              .toLowerCase()
                              .contains(query);
                    }).toList()..sort((a, b) {
                      final diff = matches[b.key]!.length.compareTo(
                        matches[a.key]!.length,
                      );
                      return diff == 0
                          ? a.value.name.compareTo(b.value.name)
                          : diff;
                    });
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.scanning
                                  ? s.progress
                                  : s.wifi != true
                                  ? 'Connect to Wi-Fi'
                                  : s.message == null
                                  ? '${catalog.length} supported services'
                                  : '$count types found · ${s.checked.length} checked',
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: s.wifi != true
                                ? s.refresh
                                : s.scanning
                                ? s.stop
                                : () => s.scan(),
                            child: Text(
                              s.wifi != true
                                  ? 'Retry'
                                  : s.scanning
                                  ? 'Stop'
                                  : 'Scan all',
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (s.scanning) const LinearProgressIndicator(),
                    Expanded(
                      child: ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.all(16),
                        itemCount: entries.length + 1,
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  controller: search,
                                  decoration: const InputDecoration(
                                    labelText: 'Search services or protocols',
                                    prefixIcon: Icon(Icons.search),
                                  ),
                                  onChanged: (text) => setState(
                                    () => query = text.trim().toLowerCase(),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    FilterChip(
                                      label: Text('Found · $count'),
                                      selected: foundOnly,
                                      onSelected: (on) =>
                                          setState(() => foundOnly = on),
                                    ),
                                    for (final group in families.entries)
                                      FilterChip(
                                        label: Text(group.value.$2),
                                        selected: family == group.key,
                                        onSelected: (on) => setState(
                                          () => family = on ? group.key : null,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (entries.isEmpty)
                                  const Text(
                                    'No matches. Try another search or clear the filters.',
                                  ),
                              ],
                            );
                          }
                          final entry = entries[i - 1];
                          final type = entry.key;
                          final kind = entry.value;
                          final devices = matches[type]!;
                          final status = devices.isNotEmpty
                              ? '${devices.length} ${devices.length == 1 ? "device" : "devices"}'
                              : s.failed.contains(type)
                              ? 'Unavailable'
                              : s.listening.contains(type)
                              ? 'Listening…'
                              : s.checked.contains(type)
                              ? 'None found'
                              : 'Not checked';
                          return ExpansionTile(
                            key: PageStorageKey(type),
                            tilePadding: EdgeInsets.zero,
                            leading: Icon(
                              families[kind.family]!.$1,
                              color: theme.colorScheme.primary,
                            ),
                            title: Text(
                              kind.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '$type  ·  $status',
                              style: addressStyle.copyWith(fontSize: 13),
                            ),
                            expandedCrossAxisAlignment:
                                CrossAxisAlignment.stretch,
                            childrenPadding: const EdgeInsets.only(bottom: 16),
                            children: [
                              Text(kind.hint, style: theme.textTheme.bodyLarge),
                              for (final device in devices)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(device.name),
                                  subtitle: Text(
                                    device.addresses.firstOrNull ??
                                        device.host ??
                                        'Unresolved',
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => widget.details(device, type),
                                ),
                              if (!s.scanning && s.wifi == true) ...[
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.radar),
                                  label: Text('Scan only ${kind.name}'),
                                  onPressed: () => s.scan(only: type),
                                ),
                                const Text(
                                  'Replaces current results with a 12-second scan.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
