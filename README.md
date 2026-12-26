# DedSec

DedSec discovers devices advertising Bonjour/DNS-SD services on Wi-Fi. Tap **Scan network** to browse for up to 12 seconds. Tap a result to view its advertised name, host, addresses and service categories. Long-press text to select it.

**Explore services** searches 22 DNS-SD types by name, protocol or use. Filter by family or select **Found** to see only announced services. Expand a result and tap its device to see that service first. A full scan listens in three groups of up to eight for four seconds each. Earlier groups remain snapshots. A focused scan replaces the results and listens to one type for 12 seconds. A device can appear after its group has finished, so retry with a focused scan if needed.

| Family | Advertisements |
| --- | --- |
| Media | Kodi, AirPlay, Google Cast, RTSP, RAOP, DAAP, Spotify Connect, MPD, DACP |
| Office | IPP, IPPS, eSCL over HTTP or HTTPS, CalDAV |
| Files | SMB, WebDAV, secure WebDAV |
| Smart home | HomeKit, Home Assistant, MQTT |
| Web | HTTP, HTTPS |

The app listens only for advertised services. It groups announcements by hostname, falling back to an address or service identity. Counts are estimates. Sleeping devices, client isolation, filtered multicast, missing permissions and devices without these advertisements can all reduce coverage. A discovery result records an announcement during the scan and does not establish current reachability.

The app keeps results in memory, clears them on backgrounding or losing Wi-Fi and has no account, analytics SDK or backend. It uses the operating system's service discovery and name resolution. Changing Wi-Fi networks without a disconnect event may leave old results visible until the next scan.

## TV and player remotes

Open **TV & player remotes** and tap **Scan network**. Choose a device under **Remote controls**. DedSec sends commands only when you tap a button. The device must allow the command. An acknowledgment confirms a protocol response, not a visible change on the TV.

- Android full scans also look for DLNA MediaRenderer advertisements using SSDP on private IPv4 Wi-Fi. Supported services provide play, pause, stop, track changes and volume adjustment. The player must already have media loaded. TV power, channel selection and vendor-specific pairing are outside this protocol. iOS builds use Bonjour only.
- On both platforms, Kodi advertises its JSON-RPC control service for navigation, home, back, menu, volume and mute. MPD provides music playback and track controls. Servers requiring authentication may decline requests.
- Other receivers, including AirPlay and Cast, appear separately when discovered. Use their companion apps for pairing and playback.

Make and model come from the device description or advertised metadata and are self-reported. A TV-like name is a hint only. Missing metadata is shown as **Not reported**.

## Connect to a service

Open a live result in Devices or Map. Each connection uses the address and port from that specific service announcement. **Connect** opens a TCP socket with a five-second connection timeout. The app sends no application data and discards received bytes. Disconnect manually or let the socket close after 30 seconds. Leaving details, losing the result or backgrounding the app releases the connection. A successful TCP connection does not establish a TLS or authenticated session.

**Open web page** opens the service root in the system browser. **Open in app** hands SMB, IPP, IPPS, RTSP, DAAP or MQTT addresses to a compatible client. If there is no handler, use **Copy address**. The printer queue path or share name may need to be entered in the client. Use a media app's AirPlay or Cast picker to start playback. Imported reports remain read-only.

## Development

Built with Flutter 3.50.4, Dart 3.14.4, JDK 21 and Android SDK 36. iOS requires macOS and Xcode. Use a physical phone on Wi-Fi for discovery.

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter run
```

## Release

Confirm ownership of the provisional application ID dev.flingnetwork.fling and configure store signing before distribution. Android release builds are unsigned by default. For a signed bundle set FLING_KEYSTORE to the absolute upload keystore path and supply FLING_STORE_PASSWORD, FLING_KEY_ALIAS and FLING_KEY_PASSWORD via your secret store. Run `flutter build appbundle --release`. Keep the signing key outside the project. For iOS select the signing team in Runner and run `flutter build ipa --release` on macOS.

Before shipping, run these checks on Android and iOS.

- Test on Wi-Fi with a known printer or receiver. Verify names and IP addresses against the device, then check an empty network.
- Deny and restore local network access where prompted. Check the recovery message and rescan.
- Stop, rescan, disconnect Wi-Fi mid-scan, background and reopen. Verify old results disappear and the app can scan again.
- Verify the signed build on a phone with large text and a screen reader.

When changing service types, update both lib/catalog.dart and NSBonjourServices in ios/Runner/Info.plist. Review Android local network permissions before raising the target SDK to 37. The current nsd_android dependency still uses the Kotlin Gradle plugin. Recheck compatibility before upgrading Flutter.

## Live views and saved reports

Open **Network map & activity** for a logical view of Wi-Fi devices and the services they advertise, including announced TCP ports. The map does not infer physical routing or test port reachability. Activity shows up to 500 discovery and withdrawal events from the current scan. **This phone** reads local interface addresses independently of discovery.

Select **Reports** to open **Scan reports**. The viewer reads UTF-8 files locally, with limits of 2 MiB and 10,000 records and additional complexity limits. Nmap XML displays each host's first IP address and per-port state, protocol, service and version when present. Hosts without ports show host status. ZMap CSV accepts a column named saddr or a single address per line. Classification, source port, success and timestamp_str are optional. Search and state filters apply to imported records only. Leaving the reports screen clears its in-memory view.
