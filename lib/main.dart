import 'package:material_ui/material_ui.dart';

import 'discovery.dart';
import 'connection.dart';
import 'reports.dart';
import 'live.dart';
import 'remote.dart';
import 'explorer.dart';
import 'style.dart';

void main() => runApp(const DedSec());

class DedSec extends StatelessWidget {
  const DedSec({super.key, this.scanner});
  final Scanner? scanner;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'DedSec',
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: NetworkPage(scanner: scanner),
  );
}

class NetworkPage extends StatefulWidget {
  const NetworkPage({super.key, this.scanner});
  final Scanner? scanner;
  @override
  State<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends State<NetworkPage> with WidgetsBindingObserver {
  late final Scanner scanner;
  String? serviceFilter;
  @override
  void initState() {
    super.initState();
    scanner = widget.scanner ?? (Scanner()..watch());
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) scanner.reset();
    if (state == AppLifecycleState.resumed) scanner.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.scanner == null) scanner.dispose();
    super.dispose();
  }

  void details(Device d, [String? preferred]) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => ListenableBuilder(
        listenable: scanner,
        builder: (context, _) {
          final current = scanner.devices
              .where((device) => device.id == d.id)
              .firstOrNull;
          if (current == null) {
            return const SafeArea(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'This result is no longer available. Scan again to reconnect.',
                ),
              ),
            );
          }
          return DeviceSheet(device: current, preferred: preferred);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SizedBox(
              width: double.infinity,
              child: ListenableBuilder(
                listenable: scanner,
                builder: (context, _) {
                  final ready = scanner.wifi == true;
                  final busy = scanner.scanning;
                  return FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          Theme.of(context).brightness == Brightness.dark
                          ? mint
                          : ink,
                      foregroundColor:
                          Theme.of(context).brightness == Brightness.dark
                          ? ink
                          : mint,
                      minimumSize: const Size(0, 54),
                    ),
                    onPressed: !ready
                        ? scanner.refresh
                        : busy
                        ? scanner.stop
                        : scanner.scan,
                    icon: Icon(
                      !ready
                          ? Icons.refresh
                          : busy
                          ? Icons.stop
                          : Icons.radar,
                    ),
                    label: Text(
                      !ready
                          ? 'Check again'
                          : busy
                          ? 'Stop scan'
                          : scanner.message == null
                          ? 'Scan network'
                          : 'Scan again',
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListenableBuilder(
            listenable: scanner,
            builder: (context, _) {
              final theme = Theme.of(context);
              final ready = scanner.wifi == true;
              final busy = scanner.scanning;
              final devices = scanner.devices
                  .where(
                    (d) =>
                        serviceFilter == null ||
                        d.services.contains(serviceFilter),
                  )
                  .toList();
              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: devices.length + 1,
                itemBuilder: (context, i) {
                  if (i > 0) {
                    final d = devices[i - 1];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => details(d),
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xffe3ede7),
                        child: Icon(
                          d.hasRemote
                              ? Icons.settings_remote_outlined
                              : d.services.contains('Printer')
                              ? Icons.print_outlined
                              : d.services.contains('AirPlay') ||
                                    d.services.contains('Google Cast')
                              ? Icons.cast
                              : Icons.devices_outlined,
                          color: ink,
                        ),
                      ),
                      title: Text(
                        d.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          d.identity,
                          d.addresses.firstOrNull ?? d.host ?? d.services.first,
                        ].join('\n'),
                        style: addressStyle,
                      ),
                      trailing: d.hasRemote
                          ? const Icon(
                              Icons.gamepad_outlined,
                              semanticLabel: 'Remote available',
                            )
                          : const Icon(Icons.chevron_right),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Image.asset(
                            'assets/mark.png',
                            width: 36,
                            height: 36,
                            color: theme.colorScheme.primary,
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'DedSec',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1.3,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            label: const Text('Reports'),
                            icon: const Icon(Icons.insert_chart_outlined),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const Reports(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      RadarPanel(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    ready ? Icons.wifi : Icons.wifi_off,
                                    color: mint,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      scanner.wifi == null
                                          ? 'Checking Wi-Fi'
                                          : ready
                                          ? 'Wi-Fi connected'
                                          : 'Wi-Fi unavailable',
                                      style: const TextStyle(
                                        color: mint,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              Text(
                                busy
                                    ? 'Scanning…'
                                    : !ready
                                    ? 'Connect to Wi-Fi'
                                    : scanner.message == null
                                    ? 'Find devices'
                                    : '${scanner.devices.length} ${scanner.devices.length == 1 ? 'device' : 'devices'} found',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 34,
                                  height: 1.1,
                                  letterSpacing: -1,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  !ready
                                      ? 'Join a Wi-Fi network to discover nearby devices.'
                                      : busy
                                      ? scanner.progress
                                      : scanner.message ?? 'A scan takes up to 12 seconds. Some devices may stay hidden.',
                                  style: const TextStyle(
                                    color: Color(0xffd5e4e1),
                                    height: 1.45,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              if (busy) const SizedBox(height: 20),
                              if (busy)
                                const LinearProgressIndicator(color: mint),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.hub_outlined),
                        label: const Text('Explore services'),
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  Explorer(scanner: scanner, details: details),
                            ),
                          );
                          if (mounted) setState(() => serviceFilter = null);
                        },
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.account_tree_outlined),
                        label: const Text('Network map & activity'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                LivePage(scanner: scanner, details: details),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.settings_remote_outlined),
                        label: Text(
                          scanner.devices.any((d) => d.hasRemote)
                              ? 'Remotes · ${scanner.devices.where((d) => d.hasRemote).length}'
                              : 'TV & player remotes',
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                RemoteList(scanner: scanner, details: details),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Devices',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        serviceFilter != null
                            ? 'Showing ${devices.length} of ${scanner.devices.length} devices'
                            : busy
                            ? 'Listening for services on this Wi-Fi…'
                            : scanner.message == null
                            ? 'DedSec looks for these services on your Wi-Fi.'
                            : 'Only devices that announced a service appear here.',
                        style: const TextStyle(height: 1.5, fontSize: 16),
                      ),
                      const SizedBox(height: 14),
                      if (scanner.devices.isNotEmpty || serviceFilter != null)
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final service in {
                              ...scanner.devices.expand((d) => d.services),
                              ?serviceFilter,
                            })
                              FilterChip(
                                label: Text(service),
                                selected: serviceFilter == service,
                                onSelected: (v) => setState(
                                  () => serviceFilter = v ? service : null,
                                ),
                              ),
                          ],
                        ),
                      if (devices.isEmpty && serviceFilter != null)
                        const Text(
                          'No matching devices. Clear the filter to see all results.',
                        ),
                      if (scanner.devices.isEmpty &&
                          !busy &&
                          scanner.message == null)
                        Column(
                          children: [
                            for (final item in const [
                              (Icons.cast, 'Media', 'Cast, RTSP, MPD'),
                              (Icons.folder_outlined, 'Files', 'SMB, WebDAV'),
                              (Icons.print_outlined, 'Office', 'IPP, eSCL'),
                              (
                                Icons.home_outlined,
                                'Smart home',
                                'HomeKit, MQTT',
                              ),
                              (Icons.language, 'Web', 'HTTP, HTTPS'),
                            ])
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      item.$1,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        item.$2,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        item.$3,
                                        textAlign: TextAlign.end,
                                        style: TextStyle(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        )
                      else
                        const Divider(height: 1),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );
}
