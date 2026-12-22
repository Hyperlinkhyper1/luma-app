import 'package:url_launcher/url_launcher.dart';

/// [url] when it is a plain web link, or null.
///
/// Windows hands a link to whatever program owns its scheme, and a `file:`
/// link to a program starts that program. Text written by someone else (a mod
/// description, a news feed, a server answer) must therefore never pick the
/// scheme.
Uri? webLinkOf(String? url) {
  final uri = Uri.tryParse(url?.trim() ?? '');
  if (uri == null || uri.host.isEmpty) return null;
  return uri.isScheme('https') || uri.isScheme('http') ? uri : null;
}

/// Opens [url] in the browser when it is a web link and does nothing
/// otherwise. Returns whether a browser opened.
Future<bool> openWebLink(String? url) async {
  final uri = webLinkOf(url);
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
