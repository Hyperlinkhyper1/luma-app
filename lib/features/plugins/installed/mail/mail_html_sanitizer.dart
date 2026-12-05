import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// The result of cleaning one message's HTML.
class SanitizedMail {
  const SanitizedMail({required this.html, required this.blockedImages});

  final String html;

  /// How many remote images were removed because the sender is not trusted.
  /// Non-zero puts a "Load images" bar over the message.
  final int blockedImages;
}

/// Turns a stranger's HTML into something safe to hand to the renderer.
///
/// The reading pane draws mail with Flutter widgets, not a browser engine,
/// so no script can run whatever this lets through. This is the second wall:
/// it keeps a fixed allow-list of plain formatting tags and attributes,
/// drops everything else (scripts, frames, forms, embeds, styles, event
/// handlers), only lets links be http, https or mailto, and keeps images to
/// inline `data:` ones unless [allowRemoteImages] is set, so opening a mail
/// does not tell the sender it was read. `file:` URLs never survive, which
/// stops a mail from pulling a picture off this device's disk.
class MailHtmlSanitizer {
  const MailHtmlSanitizer();

  static const _allowedTags = {
    'a',
    'abbr',
    'address',
    'b',
    'big',
    'blockquote',
    'br',
    'caption',
    'center',
    'cite',
    'code',
    'col',
    'colgroup',
    'dd',
    'del',
    'div',
    'dl',
    'dt',
    'em',
    'font',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'hr',
    'i',
    'img',
    'ins',
    'kbd',
    'li',
    'mark',
    'ol',
    'p',
    'pre',
    'q',
    's',
    'small',
    'span',
    'strike',
    'strong',
    'sub',
    'sup',
    'table',
    'tbody',
    'td',
    'tfoot',
    'th',
    'thead',
    'tr',
    'tt',
    'u',
    'ul',
  };

  /// Removed together with everything inside them.
  static const _droppedWithContent = {
    'script',
    'style',
    'iframe',
    'frame',
    'frameset',
    'object',
    'embed',
    'applet',
    'form',
    'input',
    'button',
    'select',
    'textarea',
    'option',
    'noscript',
    'template',
    'svg',
    'math',
    'audio',
    'video',
    'source',
    'track',
    'canvas',
    'link',
    'meta',
    'base',
    'title',
    'head',
    'portal',
    'dialog',
  };

  static const _allowedAttributes = {
    'align',
    'alt',
    'bgcolor',
    'border',
    'cellpadding',
    'cellspacing',
    'color',
    'colspan',
    'dir',
    'face',
    'height',
    'href',
    'rowspan',
    'size',
    'src',
    'start',
    'style',
    'title',
    'type',
    'valign',
    'width',
  };

  /// CSS that could fetch something or behave like code.
  static final _dangerousCss = RegExp(
    r'url\s*\(|expression\s*\(|@import|javascript:|behavior\s*:|-moz-binding|image-set\s*\(|var\s*\(',
    caseSensitive: false,
  );

  SanitizedMail sanitize(
    String input, {
    bool allowRemoteImages = false,
    Map<String, String> inlineImages = const {},
  }) {
    final fragment = html_parser.parseFragment(input);
    var blocked = 0;

    void clean(dom.Node node) {
      for (final child in node.nodes.toList()) {
        if (child is dom.Comment) {
          child.remove();
          continue;
        }
        if (child is! dom.Element) continue;
        final tag = child.localName?.toLowerCase() ?? '';
        if (_droppedWithContent.contains(tag)) {
          child.remove();
          continue;
        }
        clean(child);
        if (!_allowedTags.contains(tag)) {
          final parent = child.parentNode;
          if (parent != null) {
            for (final grandChild in child.nodes.toList()) {
              parent.insertBefore(grandChild, child);
            }
          }
          child.remove();
          continue;
        }
        _cleanAttributes(child, tag);
        if (tag == 'a') {
          final href = child.attributes['href'];
          final safe = href == null ? null : safeLinkTarget(href);
          if (safe == null) {
            child.attributes.remove('href');
          } else {
            child.attributes['href'] = safe;
          }
        } else if (tag == 'img') {
          final src = (child.attributes['src'] ?? '').trim();
          final resolved = _imageSource(src, inlineImages);
          if (resolved == _ImageVerdict.remote) {
            if (allowRemoteImages) continue;
            blocked++;
            child.remove();
          } else if (resolved == _ImageVerdict.drop) {
            child.remove();
          } else if (resolved is _InlineImage) {
            child.attributes['src'] = resolved.dataUri;
          }
        }
      }
    }

    clean(fragment);
    return SanitizedMail(html: fragment.outerHtml, blockedImages: blocked);
  }

  void _cleanAttributes(dom.Element element, String tag) {
    for (final key in element.attributes.keys.toList()) {
      final name = '$key'.toLowerCase();
      if (!_allowedAttributes.contains(name)) {
        element.attributes.remove(key);
        continue;
      }
      if (name == 'href' && tag != 'a') element.attributes.remove(key);
      if (name == 'src' && tag != 'img') element.attributes.remove(key);
      if (name == 'style') {
        final style = _cleanStyle(element.attributes[key] ?? '');
        if (style.isEmpty) {
          element.attributes.remove(key);
        } else {
          element.attributes[key] = style;
        }
      }
    }
  }

  static String _cleanStyle(String style) {
    final kept = <String>[];
    for (final declaration in style.split(';')) {
      final d = declaration.trim();
      if (d.isEmpty || !d.contains(':')) continue;
      if (_dangerousCss.hasMatch(d) || d.contains('\\')) continue;
      final property = d.substring(0, d.indexOf(':')).trim().toLowerCase();
      if (property == 'position' || property.startsWith('background-image')) {
        continue;
      }
      kept.add(d);
    }
    return kept.join('; ');
  }

  /// A link the user may follow, or null. Only web and mail links survive;
  /// `javascript:`, `file:`, `data:` and app schemes are all refused.
  static String? safeLinkTarget(String raw) {
    final href = raw.trim();
    final uri = Uri.tryParse(href);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      return uri.host.isEmpty ? null : href;
    }
    if (scheme == 'mailto') return href;
    return null;
  }

  static Object _imageSource(String src, Map<String, String> inlineImages) {
    final lower = src.toLowerCase();
    if (lower.startsWith('data:image/') &&
        !lower.startsWith('data:image/svg')) {
      return _InlineImage(src);
    }
    if (lower.startsWith('cid:')) {
      final cid = _normalizeCid(src.substring(4));
      final data = inlineImages[cid];
      return data == null ? _ImageVerdict.drop : _InlineImage(data);
    }
    if (lower.startsWith('https://') || lower.startsWith('http://')) {
      return _ImageVerdict.remote;
    }
    return _ImageVerdict.drop;
  }

  static String _normalizeCid(String cid) =>
      cid.trim().replaceAll(RegExp(r'^<|>$'), '').toLowerCase();

  /// The key [sanitize] expects in `inlineImages` for a Content-ID header.
  static String cidKey(String contentId) => _normalizeCid(contentId);
}

enum _ImageVerdict { remote, drop }

class _InlineImage {
  const _InlineImage(this.dataUri);
  final String dataUri;
}

/// Plain text with URLs turned into links, for mail that has no HTML part.
/// Escapes everything first, so the text cannot smuggle markup in.
String plainTextToHtml(String text) {
  final escaped = text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
  final linked = escaped.replaceAllMapped(
    RegExp(r'https?://[^\s<>&"]+'),
    (m) => '<a href="${m[0]}">${m[0]}</a>',
  );
  return '<div style="white-space: pre-wrap">${linked.replaceAll('\n', '<br>')}</div>';
}
