import 'lightning_models.dart';

const kBlitzortungHost = 'map.blitzortung.org';
const kLightningMapsHost = 'www.lightningmaps.org';

/// Builds the official live map URL for Blitzortung or LightningMaps.org.
///
/// Only documented URL query and hash parameters are used so the official
/// client handles its own live data stream in compliance with Blitzortung's
/// terms of use.
Uri buildLightningMapUri({
  required LightningMapSource source,
  required double latitude,
  required double longitude,
  required int zoom,
  required bool isDarkTheme,
  required LightningMapStyle style,
  required LightningMapOptions options,
  String languageCode = 'en',
}) {
  final lat = latitude.clamp(-85.0, 85.0);
  final lon = longitude.clamp(-180.0, 180.0);
  final clampedZoom = zoom.clamp(2, 14);
  return switch (source) {
    LightningMapSource.blitzortung => _buildBlitzortungUri(
      lat: lat,
      lon: lon,
      zoom: clampedZoom,
      isDarkTheme: isDarkTheme,
      style: style,
      options: options,
    ),
    LightningMapSource.lightningMaps => _buildLightningMapsUri(
      lat: lat,
      lon: lon,
      zoom: clampedZoom,
      isDarkTheme: isDarkTheme,
      style: style,
      options: options,
      languageCode: languageCode,
    ),
  };
}

Uri _buildBlitzortungUri({
  required double lat,
  required double lon,
  required int zoom,
  required bool isDarkTheme,
  required LightningMapStyle style,
  required LightningMapOptions options,
}) {
  final (mapStyle, styleRange) = switch (style) {
    LightningMapStyle.satellite => ('0', '0'),
    LightningMapStyle.dark => ('1', '2'),
    LightningMapStyle.light => ('2', '6'),
    LightningMapStyle.auto => isDarkTheme ? ('1', '2') : ('2', '6'),
  };

  final lightningRange = switch (options.historyMinutes) {
    <= 20 => '4',
    <= 60 => '12',
    _ => '23',
  };

  String bit(bool v) => v ? '1' : '0';

  return Uri(
    scheme: 'https',
    host: kBlitzortungHost,
    path: '/index.php',
    queryParameters: {
      'interactive': '1',
      'NavigationControl': '1',
      'FullScreenControl': '0',
      'ScaleControl': '1',
      'Advertisment': '0',
      'Cookies': '0',
      'MenuButtonDiv': '1',
      'InfoDiv': bit(options.strikeCounters),
      'MapStyle': mapStyle,
      'MapStyleRangeValue': styleRange,
      'LightningCheckboxChecked': '1',
      'LightningRangeValue': lightningRange,
      'CirclesCheckboxChecked': bit(options.thunderRings),
      'CirclesRangeValue': '5',
      'CountingCheckboxChecked': bit(options.strikeCounters),
      'CountingRangeValue': '3',
      'LinksCheckboxChecked': bit(options.detectorLinks),
      'LinksRangeValue': '10',
      'DetectorsCheckboxChecked': bit(options.detectors),
      'DetectorsRangeValue': '12',
      'DayNightCheckboxChecked': bit(options.dayNight),
      'DayNightRangeValue': '5',
      'AudioCheckboxChecked': bit(options.sound),
      'AudioRangeValue': '8',
    },
    fragment: '$zoom/${lat.toStringAsFixed(4)}/${lon.toStringAsFixed(4)}',
  );
}

Uri _buildLightningMapsUri({
  required double lat,
  required double lon,
  required int zoom,
  required bool isDarkTheme,
  required LightningMapStyle style,
  required LightningMapOptions options,
  required String languageCode,
}) {
  const supportedLanguages = {'en', 'nl', 'fr', 'es'};
  final lang = supportedLanguages.contains(languageCode) ? languageCode : 'en';

  final mapType = style == LightningMapStyle.satellite ? 'sat' : 'oss';
  final darkness = switch (style) {
    LightningMapStyle.dark => 55,
    LightningMapStyle.light => 0,
    LightningMapStyle.satellite => 0,
    LightningMapStyle.auto => isDarkTheme ? 55 : 0,
  };

  final thunderLevel = options.thunderRings ? 4 : 1;
  final soundParam = options.sound ? 11 : 0;
  final detectorsParam = options.detectors ? 2 : 0;
  final linksParam = options.detectorLinks ? 2 : 0;
  final dayNightParam = options.dayNight ? 1 : 0;

  final hash =
      'm=$mapType;'
      't=$thunderLevel;'
      's=$soundParam;'
      'o=0;'
      'b=$darkness;'
      'd=$detectorsParam;'
      'dl=$linksParam;'
      'dc=0;'
      'dn=$dayNightParam;'
      'y=${lat.toStringAsFixed(4)};'
      'x=${lon.toStringAsFixed(4)};'
      'z=$zoom;';

  return Uri(
    scheme: 'https',
    host: kLightningMapsHost,
    path: '/',
    queryParameters: {'lang': lang},
    fragment: hash,
  );
}

/// Only official map hosts stay inside the embedded webview. Links to
/// terms, project homepages or other sites open in the system browser.
bool isAllowedLightningMapUri(Uri? uri) {
  if (uri == null) return false;
  if (uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  if (host == kBlitzortungHost) {
    return uri.path.isEmpty || uri.path == '/' || uri.path == '/index.php';
  }
  if (host == kLightningMapsHost || host == 'lightningmaps.org') {
    return uri.path.isEmpty || uri.path == '/' || uri.path == '/index.php';
  }
  return false;
}
