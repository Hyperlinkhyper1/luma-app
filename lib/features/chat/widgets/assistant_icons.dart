import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The Assistant sidebar's own line icons. Each glyph is a hand-drawn SVG on
/// a 24-unit grid: thin rounded strokes, no fills beyond the odd soft tint,
/// one colour — the quiet look of the Claude app's sidebar rather than
/// Material's heavier stock set.
enum AssistantGlyph {
  panel,
  search,
  newChat,
  projects,
  artifacts,
  customize,
  chevron,
  agents,
  more,
  unfold,
  compose,
}

const _stroke = 1.6;

String _wrap(String body) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" '
    'stroke="#000" stroke-width="$_stroke" stroke-linecap="round" '
    'stroke-linejoin="round">$body</svg>';

const _bodies = <AssistantGlyph, String>{
  AssistantGlyph.panel:
      '<rect x="3.25" y="4.25" width="17.5" height="15.5" rx="3"/>'
      '<path d="M9.25 4.25v15.5"/>',
  AssistantGlyph.search:
      '<circle cx="10.75" cy="10.75" r="6.25"/>'
      '<path d="m15.5 15.5 4.75 4.75"/>',
  AssistantGlyph.newChat:
      '<circle cx="12" cy="12" r="9" fill="#000" fill-opacity="0.16" '
      'stroke="none"/>'
      '<path d="M12 7.75v8.5M7.75 12h8.5"/>',
  AssistantGlyph.projects:
      '<path d="M3.75 7.25a2 2 0 0 1 2-2h3.59a2 2 0 0 1 1.42.59L12 7h6.25'
      'a2 2 0 0 1 2 2v8.75a2 2 0 0 1-2 2H5.75a2 2 0 0 1-2-2z"/>'
      '<path d="M3.75 10.25h16.5"/>',
  AssistantGlyph.artifacts:
      '<path d="M7.5 4 11.25 10.5h-7.5z"/>'
      '<circle cx="16.5" cy="7.25" r="3.25"/>'
      '<rect x="4.25" y="13.5" width="6.5" height="6.5" rx="1.5"/>'
      '<path d="M16.5 13.5c.3 1.7 1.55 2.95 3.25 3.25-1.7.3-2.95 1.55-3.25 '
      '3.25-.3-1.7-1.55-2.95-3.25-3.25 1.7-.3 2.95-1.55 3.25-3.25z"/>',
  AssistantGlyph.customize:
      '<rect x="3.5" y="7.25" width="17" height="12.25" rx="2.5"/>'
      '<path d="M8.75 7.25v-1.5a2 2 0 0 1 2-2h2.5a2 2 0 0 1 2 2v1.5"/>'
      '<path d="M3.5 12.75h17"/>'
      '<path d="M10.5 12.75v1.25h3v-1.25"/>',
  AssistantGlyph.chevron: '<path d="M9.25 6.25 15 12l-5.75 5.75"/>',
  AssistantGlyph.agents:
      '<rect x="4.75" y="8.25" width="14.5" height="11" rx="3.25"/>'
      '<path d="M12 8.25V5.75"/>'
      '<circle cx="12" cy="4.5" r="1.25"/>'
      '<path d="M9.5 12.75v1.75M14.5 12.75v1.75"/>'
      '<path d="M2.75 12.5v2.25M21.25 12.5v2.25"/>',
  AssistantGlyph.more:
      '<circle cx="5.75" cy="12" r="1.4" fill="#000" stroke="none"/>'
      '<circle cx="12" cy="12" r="1.4" fill="#000" stroke="none"/>'
      '<circle cx="18.25" cy="12" r="1.4" fill="#000" stroke="none"/>',
  AssistantGlyph.unfold: '<path d="m8 9 4-4 4 4M8 15l4 4 4-4"/>',
  AssistantGlyph.compose:
      '<path d="M11 4.75H7.25a2.5 2.5 0 0 0-2.5 2.5v9.5a2.5 2.5 0 0 0 2.5 '
      '2.5h9.5a2.5 2.5 0 0 0 2.5-2.5V13"/>'
      '<path d="M17.6 3.9a1.9 1.9 0 0 1 2.7 2.7l-7.1 7.1-3.45.75.75-3.45z"/>',
};

final _svgs = {
  for (final glyph in AssistantGlyph.values) glyph: _wrap(_bodies[glyph]!),
};

/// The complete SVG document for [glyph], drawn in black; [AssistantIcon]
/// recolours it.
String assistantIconSvg(AssistantGlyph glyph) => _svgs[glyph]!;

/// Paints an [AssistantGlyph]. Size and colour default to the surrounding
/// [IconTheme], so it drops in wherever an [Icon] would, including inside an
/// `IconButton`.
class AssistantIcon extends StatelessWidget {
  const AssistantIcon(this.glyph, {super.key, this.size, this.color});

  final AssistantGlyph glyph;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final dimension = size ?? theme.size ?? 24;
    final tint = color ?? theme.color ?? const Color(0xFF000000);
    return SizedBox.square(
      dimension: dimension,
      child: SvgPicture.string(
        assistantIconSvg(glyph),
        width: dimension,
        height: dimension,
        excludeFromSemantics: true,
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      ),
    );
  }
}
