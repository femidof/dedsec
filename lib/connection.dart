import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'discovery.dart';
import 'style.dart';
import 'remote.dart';

Uri? serviceUri(Endpoint endpoint) {
  final scheme = catalog[endpoint.type]?.scheme;
  if (scheme == null) return null;
  return Uri(
    scheme: scheme,
    host: endpoint.address,
    port: endpoint.port,
    path: '/',
  );
}

class DeviceSheet extends StatelessWidget {
  const DeviceSheet({super.key, required this.device, this.preferred});
  final String? preferred;
  final Device device;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(device.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(device.kind, style: Theme.of(context).textTheme.titleMedium),
          Text('Make · ${device.make ?? "Not reported"}'),
          Text('Model · ${device.model ?? "Not reported"}'),
          const SizedBox(height: 8),
          if (device.host != null)
            SelectableText(device.host!, style: addressStyle),
          if (device.addresses.isNotEmpty)
            SelectableText(device.addresses.join('\n'), style: addressStyle),
          const SizedBox(height: 12),
          Text(device.services.join(', ')),
          if (device.hasRemote)
            RemotePanel(key: ValueKey(device.id), device: device),
          if (device.services.any((label) => label != 'DLNA')) ...[
            const SizedBox(height: 20),
            Text('Connections', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text(
              'Connect opens a TCP connection for up to 30 seconds. Use a compatible app to sign in or use the service.',
            ),
            for (final label in device.services)
              if (label != 'DLNA' &&
                  !device.endpoints.any((e) => categories[e.type] == label))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  subtitle: const Text(
                    'No usable address or port was advertised.',
                  ),
                ),
            for (final endpoint in [
              ...device.endpoints.where((e) => e.type == preferred),
              ...device.endpoints.where((e) => e.type != preferred),
            ])
              ConnectionRow(key: ValueKey(endpoint), endpoint: endpoint),
          ] else if (!device.hasRemote)
            const Text("This renderer did not advertise supported controls."),
        ],
      ),
    ),
  );
}

class ConnectionRow extends StatefulWidget {
  const ConnectionRow({super.key, required this.endpoint});
  final Endpoint endpoint;
  @override
  State<ConnectionRow> createState() => _ConnectionRowState();
}

class _ConnectionRowState extends State<ConnectionRow> {
  Socket? socket;
  Timer? expiry;
  bool connecting = false;
  String? status;
  String? appMessage;

  void disconnect(String reason) {
    expiry?.cancel();
    final previous = socket;
    socket = null;
    previous?.destroy();
    if (mounted) setState(() => status = reason);
  }

  Future<void> connect() async {
    if (connecting || socket != null) return;
    final e = widget.endpoint;
    setState(() {
      connecting = true;
      status = 'Connecting…';
    });
    try {
      final client = await Socket.connect(
        e.address,
        e.port,
        timeout: const Duration(seconds: 5),
      );
      if (!mounted) {
        client.destroy();
        return;
      }
      socket = client;
      void closed(String message) {
        if (identical(socket, client)) disconnect(message);
      }

      client.listen(
        (_) {},
        onDone: () => closed('The service closed the connection.'),
        onError: (Object _) => closed('Connection lost.'),
        cancelOnError: true,
      );
      expiry = Timer(
        const Duration(seconds: 30),
        () => closed('Disconnected after 30 seconds.'),
      );
      status = 'TCP connected';
    } catch (_) {
      status = 'Could not connect. Check Wi-Fi and try scanning again.';
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  Future<void> open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The system may reject a URL when no app handles its scheme.
    }
    if (mounted) {
      setState(
        () => appMessage = 'No app could open this service. Copy the address into a compatible app.',
      );
    }
  }

  @override
  void dispose() {
    expiry?.cancel();
    socket?.destroy();
    socket = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.endpoint;
    final uri = serviceUri(e);
    final address = e.address.contains(':')
        ? '[${e.address}]:${e.port}'
        : '${e.address}:${e.port}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Text(
          '${categories[e.type]} · TCP ${e.port}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ink,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.smartphone, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: connecting
                        ? const LinearProgressIndicator(color: mint)
                        : socket != null
                        ? const Divider(color: mint, thickness: 3)
                        : Row(
                            children: [
                              for (int i = 0; i < 12; i++)
                                const Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Divider(
                                      color: Color(0xff9babb0),
                                      thickness: 2,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    socket != null ? Icons.link : Icons.link_off,
                    color: socket != null ? mint : Colors.white,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SelectableText(
                uri?.toString() ?? address,
                style: addressStyle.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(
                  status ?? 'Disconnected',
                  style: const TextStyle(
                    color: mint,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(catalog[e.type]!.hint),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              onPressed: connecting
                  ? null
                  : socket == null
                  ? connect
                  : () => disconnect('Disconnected'),
              child: Text(socket == null ? 'Connect' : 'Disconnect'),
            ),
            if (uri != null)
              OutlinedButton(
                onPressed: () => open(uri),
                child: Text(
                  uri.scheme.startsWith('http')
                      ? 'Open web page'
                      : 'Open in app',
                ),
              ),
            IconButton(
              tooltip: 'Copy address',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () async {
                try {
                  await Clipboard.setData(
                    ClipboardData(text: uri?.toString() ?? address),
                  );
                  if (mounted) setState(() => appMessage = 'Address copied');
                } catch (_) {
                  if (mounted) {
                    setState(
                      () => appMessage =
                          'Select the address to copy it manually.',
                    );
                  }
                }
              },
            ),
          ],
        ),

        if (appMessage != null)
          Semantics(liveRegion: true, child: Text(appMessage!)),
      ],
    );
  }
}
