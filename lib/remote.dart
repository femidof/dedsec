import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'discovery.dart';
import 'style.dart';

const kodiMethods = {
  'Up': 'Input.Up',
  'Down': 'Input.Down',
  'Left': 'Input.Left',
  'Right': 'Input.Right',
  'Select': 'Input.Select',
  'Back': 'Input.Back',
  'Home': 'Input.Home',
  'Menu': 'Input.ContextMenu',
  'Louder': 'Application.SetVolume',
  'Quieter': 'Application.SetVolume',
  'Mute': 'Application.SetMute',
};
const mpdCommands = {
  'Play': 'play',
  'Pause': 'pause 1',
  'Next': 'next',
  'Previous': 'previous',
  'Stop': 'stop',
};

Future<void> playerCommand(Endpoint endpoint, String key) async {
  final kodi = endpoint.type == '_xbmc-jsonrpc._tcp';
  if (!kodi && endpoint.type != '_mpd._tcp') throw ArgumentError();
  final command = (kodi ? kodiMethods : mpdCommands)[key];
  if (command == null) throw ArgumentError();
  final socket = await Socket.connect(
    endpoint.address,
    endpoint.port,
    timeout: const Duration(seconds: 3),
  );
  Future<void> exchange() async {
    var bytes = 0;
    final stream = socket
        .map((chunk) {
          bytes += chunk.length;
          if (bytes > 65536) throw const FormatException();
          return chunk;
        })
        .cast<List<int>>()
        .transform(utf8.decoder);
    if (kodi) {
      socket.writeln(
        jsonEncode({
          'jsonrpc': '2.0',
          'method': command,
          'id': 1,
          if (key == 'Mute') 'params': {'mute': 'toggle'},
          if (key == 'Louder' || key == 'Quieter')
            'params': {'volume': key == 'Louder' ? 'increment' : 'decrement'},
        }),
      );
      var buffer = '';
      await for (final part in stream) {
        buffer += part;
        dynamic reply;
        try {
          reply = jsonDecode(buffer);
        } on FormatException {
          continue;
        }
        if (reply is Map && reply['id'] == 1 && reply.containsKey('result')) {
          return;
        }
        throw const FormatException();
      }
    } else {
      var greeted = false;
      await for (final line in stream.transform(const LineSplitter())) {
        if (!greeted) {
          if (!line.startsWith('OK MPD ')) throw const FormatException();
          greeted = true;
          socket.writeln(command);
        } else if (line == 'OK') {
          return;
        } else if (line.startsWith('ACK')) {
          throw const FormatException();
        }
      }
    }
    throw const SocketException('No reply');
  }

  try {
    await exchange().timeout(const Duration(seconds: 4));
  } finally {
    socket.destroy();
  }
}

class RemotePanel extends StatefulWidget {
  const RemotePanel({super.key, required this.device});
  final Device device;
  @override
  State<RemotePanel> createState() => _RemotePanelState();
}

class _RemotePanelState extends State<RemotePanel> {
  String? pending, feedback;
  bool error = false;
  Future<void> send(String key, Future<void> Function(String) command) async {
    if (pending != null) return;
    setState(() {
      pending = key;
      feedback = null;
      error = false;
    });
    try {
      await command(key);
      feedback = '$key acknowledged';
    } catch (_) {
      error = true;
      feedback =
          'No confirmation. Check remote access on the player and try again.';
    } finally {
      if (mounted) setState(() => pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final renderer = device.renderer;
    final kodi = device.remoteEndpoint('_xbmc-jsonrpc._tcp');
    final mpd = device.remoteEndpoint('_mpd._tcp');
    final theme = Theme.of(context);
    Widget button(
      String key,
      IconData icon,
      Future<void> Function(String) command, {
      bool primary = false,
    }) => IconButton.filled(
      tooltip: key,
      onPressed: pending == null ? () => send(key, command) : null,
      style: IconButton.styleFrom(
        backgroundColor: primary ? mint : const Color(0xff294047),
        foregroundColor: primary ? ink : Colors.white,
        disabledBackgroundColor: const Color(0xff294047),
        disabledForegroundColor: Colors.white70,
        minimumSize: const Size(48, 48),
      ),
      icon: pending == key
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: mint),
            )
          : Icon(icon),
    );
    Widget controls(
      Map<String, IconData> items,
      Future<void> Function(String) command,
    ) => Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 8,
      children: [
        for (final item in items.entries)
          button(
            item.key,
            item.value,
            command,
            primary: item.key == 'Play' || item.key == 'Select',
          ),
      ],
    );
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 10),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    const transport = {
      'Previous': Icons.skip_previous,
      'Play': Icons.play_arrow,
      'Pause': Icons.pause,
      'Stop': Icons.stop,
      'Next': Icons.skip_next,
    };
    const volume = {'Quieter': Icons.volume_down, 'Louder': Icons.volume_up};
    Future<void> nav(String key) => playerCommand(kodi!, key);
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      decoration: BoxDecoration(
        color: ink,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          if (kodi != null) ...[
            title('Kodi remote'),
            button('Up', Icons.keyboard_arrow_up, nav),
            controls({
              'Left': Icons.chevron_left,
              'Select': Icons.check,
              'Right': Icons.chevron_right,
            }, nav),
            button('Down', Icons.keyboard_arrow_down, nav),
            const SizedBox(height: 12),
            controls({
              'Back': Icons.arrow_back,
              'Home': Icons.home_outlined,
              'Menu': Icons.menu,
            }, nav),
            const SizedBox(height: 10),
            controls({...volume, 'Mute': Icons.volume_off}, nav),
          ],
          if (renderer != null &&
              (renderer.transport != null || renderer.volume != null)) ...[
            title('TV & player · DLNA'),
            if (renderer.transport != null) controls(transport, renderer.send),
            if (renderer.volume != null) ...[
              const SizedBox(height: 10),
              controls(volume, renderer.send),
            ],
          ],
          if (mpd != null) ...[
            title('Music player · MPD'),
            controls(transport, (key) => playerCommand(mpd, key)),
          ],
          if (feedback != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  feedback!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: error ? const Color(0xffffc2a7) : mint,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class RemoteList extends StatelessWidget {
  const RemoteList({super.key, required this.scanner, required this.details});
  final Scanner scanner;
  final ValueChanged<Device> details;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('TV & player remotes')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: scanner,
        builder: (context, _) {
          final players = scanner.devices
              .where(
                (d) =>
                    d.hasRemote ||
                    d.renderer != null ||
                    d.services.any(
                      (label) => catalog.values.any(
                        (s) => s.name == label && s.family == Family.media,
                      ),
                    ),
              )
              .toList();
          final ready = players.where((d) => d.hasRemote).toList();
          final others = players.where((d) => !d.hasRemote).toList();
          Widget row(Device d) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              d.hasRemote ? Icons.settings_remote_outlined : Icons.cast,
            ),
            title: Text(d.name),
            subtitle: Text(d.identity),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => details(d),
          );
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              RadarPanel(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        scanner.scanning
                            ? 'Looking for players…'
                            : ready.isNotEmpty
                            ? '${ready.length} ${ready.length == 1 ? "remote" : "remotes"} available'
                            : 'Find a remote',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        Platform.isAndroid
                            ? 'Look for DLNA TVs, Kodi and MPD players on this Wi-Fi.'
                            : 'Look for Kodi and MPD players on this Wi-Fi.',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: mint,
                          foregroundColor: ink,
                        ),
                        onPressed: scanner.wifi != true
                            ? scanner.refresh
                            : scanner.scanning
                            ? scanner.stop
                            : () => scanner.scan(),
                        child: Text(
                          scanner.wifi != true
                              ? 'Check Wi-Fi'
                              : scanner.scanning
                              ? 'Stop scan'
                              : 'Scan network',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (scanner.wifi != true)
                const Text('Connect to Wi-Fi first.')
              else if (scanner.rendererUnavailable)
                const Text(
                  'TV discovery was unavailable. Check local network permissions.',
                )
              else if (scanner.message != null)
                Text(scanner.message!),
              if (ready.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Remote controls',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ...ready.map(row),
              ] else if (!scanner.scanning) ...[
                const SizedBox(height: 12),
                const Text(
                  'Enable remote control or media sharing on your player, then run a full network scan.',
                ),
              ],
              if (others.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  'Other media devices',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text('These devices may need their own app or pairing.'),
                ...others.map(row),
              ],
            ],
          );
        },
      ),
    ),
  );
}
