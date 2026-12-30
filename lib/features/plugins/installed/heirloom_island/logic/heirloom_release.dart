/// The one build of the game this luma downloads. The address, size and hash
/// are part of the app, so nothing else can ever be started in its place.
///
/// `island_game/package.sh` writes this file. A new build only reaches people
/// with a new luma.
class HeirloomRelease {
  const HeirloomRelease({
    required this.version,
    required this.url,
    required this.bytes,
    required this.sha256,
  });

  final String version;
  final String url;
  final int bytes;
  final String sha256;
}

const heirloomRelease = HeirloomRelease(
  version: '1.0.0',
  url:
      'https://github.com/Hyperlinkhyper1/luma-app/releases/download/heirloom-island-v1.0.0/heirloom-island-1.0.0-windows-x64.zip',
  bytes: 60725056,
  sha256: 'f9fc8fb2d4df20c4a41e569e55e2d537acb633fac40ffc907bee55498be00d7a',
);
