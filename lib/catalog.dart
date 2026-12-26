enum Family { web, office, files, media, home }

class ServiceKind {
  const ServiceKind(this.name, this.family, this.hint, [this.scheme]);
  final String name;
  final Family family;
  final String hint;
  final String? scheme;
}

const catalog = {
  '_xbmc-jsonrpc._tcp': ServiceKind(
    'Kodi',
    Family.media,
    'Enable remote control from other systems in Kodi settings, then use the navigation pad.',
  ),
  '_https._tcp': ServiceKind(
    'Secure web',
    Family.web,
    'Open the device dashboard in your browser.',
    'https',
  ),
  '_ipps._tcp': ServiceKind(
    'Secure printer',
    Family.office,
    'Use a printing app. You may need a queue name.',
    'ipps',
  ),
  '_ipp._tcp': ServiceKind(
    'Printer',
    Family.office,
    'Use a printing app. You may need a queue name.',
    'ipp',
  ),
  '_airplay._tcp': ServiceKind(
    'AirPlay',
    Family.media,
    'Choose this receiver from the AirPlay menu in your media app.',
  ),
  '_googlecast._tcp': ServiceKind(
    'Google Cast',
    Family.media,
    'Use the Cast button in your media app to select this receiver.',
  ),
  '_http._tcp': ServiceKind(
    'Web',
    Family.web,
    'Open a local web page in your browser.',
    'http',
  ),
  '_smb._tcp': ServiceKind(
    'File sharing',
    Family.files,
    'Open a shared folder in a file manager. A share name may be required.',
    'smb',
  ),
  '_webdav._tcp': ServiceKind(
    'WebDAV',
    Family.files,
    'Use the HTTP address in a WebDAV client. You may need a folder path.',
    'http',
  ),
  '_webdavs._tcp': ServiceKind(
    'Secure WebDAV',
    Family.files,
    'Use the HTTPS address in a WebDAV client. You may need a folder path.',
    'https',
  ),
  '_uscan._tcp': ServiceKind(
    'Document scanner',
    Family.office,
    'Select this scanner in an eSCL scanning app.',
  ),
  '_uscans._tcp': ServiceKind(
    'Secure scanner',
    Family.office,
    'Select this scanner in an eSCL scanning app with TLS support.',
  ),
  '_rtsp._tcp': ServiceKind(
    'Video stream',
    Family.media,
    'Open a camera or media stream in an RTSP player. You may need the stream path.',
    'rtsp',
  ),
  '_raop._tcp': ServiceKind(
    'AirPlay audio',
    Family.media,
    'Choose this speaker from the AirPlay audio menu.',
  ),
  '_daap._tcp': ServiceKind(
    'Music library',
    Family.media,
    'Browse shared music in a DAAP client.',
    'daap',
  ),
  '_spotify-connect._tcp': ServiceKind(
    'Spotify Connect',
    Family.media,
    'Choose this speaker in the Spotify device picker.',
  ),
  '_mpd._tcp': ServiceKind(
    'Music Player Daemon',
    Family.media,
    'Use the playback buttons above if your music server allows remote controls.',
  ),
  '_caldav._tcp': ServiceKind(
    'CalDAV calendars',
    Family.office,
    'Copy the server address into a CalDAV calendar app. A calendar path may be required.',
    'http',
  ),
  '_hap._tcp': ServiceKind(
    'HomeKit',
    Family.home,
    'Use the Home app to pair or control this accessory.',
  ),
  '_home-assistant._tcp': ServiceKind(
    'Home Assistant',
    Family.home,
    'Select this server in the Home Assistant companion app.',
  ),
  '_mqtt._tcp': ServiceKind(
    'MQTT',
    Family.home,
    'Use an MQTT client to access the message broker.',
    'mqtt',
  ),
  '_dacp._tcp': ServiceKind(
    'Media remote',
    Family.media,
    'Pair a DACP remote with this music player.',
  ),
};

final categories = Map<String, String>.unmodifiable(
  catalog.map((key, value) => MapEntry(key, value.name)),
);
