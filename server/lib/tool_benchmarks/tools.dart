part of '../tool_benchmarks.dart';

/// One of Luma's tools in the test. [block] names the arguments that carry
/// the content itself: with ScaleDown making the calls those come straight
/// from the model's step instead of through Toolcall.
class BenchmarkTool {
  const BenchmarkTool(this.name, this.description, this.parameters,
      {this.required = const [], this.block = const [], this.blockHint = ''});

  final String name;
  final String description;
  final Map<String, Map<String, Object>> parameters;
  final List<String> required;
  final List<String> block;

  /// How the block is written when it isn't the one argument's value.
  final String blockHint;

  Map<String, Object> definition({required bool scaleDown}) {
    final left = {
      for (final e in parameters.entries)
        if (!scaleDown || !block.contains(e.key)) e.key: e.value,
    };
    return {
      'type': 'function',
      'function': {
        'name': name,
        'description': description,
        'parameters': {
          'type': 'object',
          'properties': left,
          'required': [
            for (final r in required)
              if (left.containsKey(r)) r,
          ],
        },
      },
    };
  }
}

Map<String, Object> _text(String about) =>
    {'type': 'string', 'description': about};
Map<String, Object> _number(String about) =>
    {'type': 'number', 'description': about};
Map<String, Object> _whole(String about) =>
    {'type': 'integer', 'description': about};
Map<String, Object> _flag(String about) =>
    {'type': 'boolean', 'description': about};
Map<String, Object> _oneOf(List<String> values, String about) =>
    {'type': 'string', 'enum': values, 'description': about};
Map<String, Object> _list(Map<String, Object> items, String about) =>
    {'type': 'array', 'items': items, 'description': about};
Map<String, Object> _object(Map<String, Map<String, Object>> properties,
        {List<String> required = const [], String about = ''}) =>
    {
      'type': 'object',
      if (about.isNotEmpty) 'description': about,
      'properties': properties,
      if (required.isNotEmpty) 'required': required,
    };

final _rows = _list(
    _list({'type': 'string'}, 'One row.'), 'Rows of cells, the header first.');

final _chartKind = _oneOf([
  'column',
  'stacked_column',
  'bar',
  'stacked_bar',
  'line',
  'area',
  'stacked_area',
  'pie',
  'doughnut',
], 'The chart type.');

final _chart = _object({
  'kind': _chartKind,
  'title': _text('Optional title inside the chart.'),
  'categories': _list({'type': 'string'}, 'One label per value.'),
  'series': _list(
      _object({
        'name': _text('Its name in the legend.'),
        'values': _list({'type': 'number'}, 'One number per category.'),
        'color': _text('Its colour.'),
      }, required: [
        'name',
        'values'
      ]),
      'The data series.'),
  'colors': _list({'type': 'string'},
      'Colour per value, for pies, doughnuts and charts with one series.'),
  'labels': _flag('Write the values on the chart.'),
  'legend': _flag('Show the legend.'),
  'format': _text('Number format, such as #,##0 or 0%.'),
  'text_color': _text('Colour of labels and axes; light on a dark page.'),
  'text_size': _number('Size of labels in points.'),
  'hide_grid': _flag('Leave the gridlines out.'),
}, required: [
  'kind',
  'categories',
  'series'
]);

Map<String, Object> _elements({required bool tables}) => _list(
    _object({
      'type': _oneOf([
        'rect',
        'round_rect',
        'ellipse',
        'line',
        'polygon',
        'text',
        'chart',
        if (tables) 'table',
      ], 'What to draw.'),
      'x': _number('Left edge.'),
      'y': _number('Top edge.'),
      'w': _number('Width.'),
      'h': _number('Height.'),
      'points': _list(_list({'type': 'number'}, '[x, y]'),
          'For line and polygon, instead of x, y, w and h. Many points make a curve.'),
      'fill': _text('Colour or gradient.'),
      'stroke': _text('Outline or line colour.'),
      'stroke_width': _number('In points.'),
      if (tables) 'dash': _oneOf(['dash', 'dot'], 'A broken line.'),
      if (tables) 'arrow': _flag('An arrowhead at the end of a line.'),
      'radius': _number('Corner radius of a round_rect, in inches.'),
      'opacity': _number('0 to 1.'),
      'rotate': _number('Degrees, clockwise.'),
      'shadow': _flag('A soft shadow.'),
      'text': _text('Text, also inside a rect, round_rect or ellipse.'),
      'size': _number('Text size in points.'),
      'font': _oneOf(['heading', 'body'], 'Which of the theme\'s fonts.'),
      'color': _text('Text colour.'),
      'bold': _flag('Bold text.'),
      'italic': _flag('Italic text.'),
      'align': _oneOf(['left', 'center', 'right'], 'Text alignment.'),
      'valign': _oneOf(['top', 'middle', 'bottom'], 'Where the text sits.'),
      'line_spacing': _number('1 is single.'),
      'chart': _chart,
      if (tables) 'rows': _rows,
      if (tables) 'widths': _list({'type': 'number'}, 'Relative column widths.'),
      if (tables) 'header_fill': _text('Colour of a table\'s header row.'),
      if (tables) 'stripe': _text('Colour of every other table row.'),
      if (tables) 'total_row': _flag('Make the last table row bold.'),
    }, required: [
      'type'
    ]),
    'Drawn in order, later ones on top.');

final _action = _oneOf(['append', 'insert', 'replace', 'delete'],
    'append adds at the end; insert puts them before index at; replace and delete work from index at.');
final _at = _whole('Index from the last answer, counted from 0.');
final _count =
    _whole('How many to replace or delete. Default: as many as you send, or 1.');

final Map<String, Map<String, Object>> _blockFields = {
  'type': _oneOf([
    'cover',
    'contents',
    'heading',
    'paragraph',
    'bullets',
    'numbered',
    'quote',
    'callout',
    'figures',
    'table',
    'chart',
    'drawing',
    'columns',
    'page_break',
    'spacer',
  ], 'cover: a full page drawing (elements, background; A4 coordinates) with title, subtitle and line as real text on it; only as block 0. contents: the headings, as links. quote: text and by. callout: a coloured box with title and text. figures: big numbers side by side (items). drawing: elements on a canvas of width by height. columns: blocks side by side.'),
  'text': _text('For heading, paragraph, quote and callout.'),
  'level': _whole('Heading level, 1 to 3.'),
  'title': _text('For cover, contents and callout.'),
  'subtitle': _text('For cover.'),
  'line': _text('A small third line on a cover.'),
  'title_top': _number('Where a cover\'s title starts, in inches from the top.'),
  'title_size': _number('A cover title\'s size in points.'),
  'by': _text('Who said a quote.'),
  'items': _list(
      _object({
        'value': _text('The big number, for figures.'),
        'label': _text('What it is, for figures.'),
        'fill': _text('The tile\'s colour, for figures.'),
        'text': _text('The text, for bullets and numbered.'),
      }),
      'For figures, bullets and numbered.'),
  'rows': _rows,
  'widths':
      _list({'type': 'number'}, 'Relative widths of table columns or of columns.'),
  'header_fill': _text('Table header colour.'),
  'stripe': _text('Colour of every other table row.'),
  'total_row': _flag('Make the last table row bold.'),
  'chart': _chart,
  'width': _number('Width of a chart or drawing in inches.'),
  'height': _number('Height of a chart, drawing or spacer in inches.'),
  'background': _text('Background of a cover or drawing: colour or gradient.'),
  'elements': _elements(tables: false),
  'full_bleed': _flag('A drawing as wide as the page, past the margins.'),
  'caption': _text('A line under a table, chart or drawing.'),
  'fill': _text('Colour of a callout or of figures.'),
  'accent': _text('The bar beside a callout.'),
  'color': _text('Text colour.'),
  'size': _number('Text size in points.'),
  'align': _oneOf(['left', 'center', 'right', 'justify'], 'Text alignment.'),
};

final _style = _object({
  'bold': _flag('Bold.'),
  'italic': _flag('Italic.'),
  'size': _number('Points.'),
  'font': _oneOf(['heading', 'body'], 'Which of the theme\'s fonts.'),
  'color': _text('Text colour.'),
  'fill': _text('Cell colour.'),
  'align': _oneOf(['left', 'center', 'right'], 'Horizontal.'),
  'valign': _oneOf(['top', 'middle', 'bottom'], 'Vertical.'),
  'format': _text('Number format, such as #,##0 or 0.0%.'),
  'border': _text('all, or any of: top bottom left right.'),
  'border_color': _text('Border colour.'),
  'wrap': _flag('Wrap text.'),
  'indent': _whole('0 to 15.'),
}, about: 'How the cells look.');

const _filmGuide =
    'A scene is the body of the JavaScript function draw(ctx, t, p, W, H, '
    'theme), called once per frame. ctx is a 2D canvas context of W = 1280 '
    'by H = 720, cleared before each frame. t is the time in the scene in '
    'seconds; p runs from 0 to 1 over the scene. theme.midnight and so on are '
    'the theme\'s colours; theme.heading and theme.body are its fonts. '
    'Helpers: ease(x) smooths 0..1, clamp(x, a, b), lerp(a, b, x), '
    'seg(p, a, b) is the eased progress of p between a and b, rand(n) is a '
    'fixed random number from 0 to 1 for n. Draw from t and p only, so that '
    'every frame can be drawn on its own. 24 frames a second, no sound. The '
    'answer shows errors.';

/// The tools, in the order the model sees them.
final List<BenchmarkTool> benchmarkTools = [
  const BenchmarkTool(
      'list_sources', 'Lists the source documents for this job.', {}),
  BenchmarkTool('read_source', 'Reads one source document in full.', {
    'name': _oneOf([...toolBenchmarkSources.keys], 'Which one.'),
  }, required: [
    'name'
  ]),
  BenchmarkTool(
      'create_file',
      'Starts a new, empty file that appears beside the chat. The extension '
          'decides what it is: .docx, .xlsx, .pptx, .svg, .html or .mp4. The '
          'theme\'s colour names then work everywhere in the file.',
      {
        'file': _text('File name, such as plan.docx.'),
        'title': _text('What the file is called for the reader.'),
        'theme': _object({
          'colors': _list(
              _object({
                'name': _text('Such as midnight.'),
                'value': _text('Hex, such as #0B1D3A.'),
              }, required: [
                'name',
                'value'
              ]),
              'Every colour of the brand.'),
          'heading_font': _text('Font for headings.'),
          'body_font': _text('Font for everything else.'),
        }, required: [
          'colors',
          'heading_font',
          'body_font'
        ]),
      },
      required: ['file', 'title', 'theme'],
      block: ['theme']),
  BenchmarkTool(
      'edit_document',
      'Adds or changes blocks of a Word file, and its page settings.',
      {
        'file': _text('The .docx file.'),
        'action': _action,
        'at': _at,
        'count': _count,
        'page': _object({
          'header': _text('Small text at the top of every page but the cover.'),
          'footer': _text('The same at the bottom, before the page number.'),
          'margin': _number('Inches. Default 0.9.'),
          'size': _number('Body text size in points. Default 10.5.'),
        }, about: 'Optional page settings.'),
        'blocks': _list(
            _object({
              ..._blockFields,
              'columns': _list(
                  _object({
                    'blocks': _list(_object(_blockFields, required: ['type']),
                        'Blocks of this column.'),
                  }, required: [
                    'blocks'
                  ]),
                  'For a columns block: two or three.'),
            }, required: [
              'type'
            ]),
            'The blocks, in reading order.'),
      },
      required: ['file', 'action'],
      block: ['blocks', 'page'],
      blockHint: 'the list of blocks, or {"page": {…}, "blocks": […]} to set '
          'the page too.'),
  BenchmarkTool(
      'edit_slides',
      'Adds or changes slides of a PowerPoint file. A slide is empty until you '
          'draw it: background first, then every shape, text, chart and table '
          'as an element.',
      {
        'file': _text('The .pptx file.'),
        'action': _action,
        'at': _at,
        'count': _count,
        'slides': _list(
            _object({
              'title': _text('The slide\'s point, for the outline. Draw it as '
                  'a text element too.'),
              'background': _text('Colour or gradient.'),
              'elements': _elements(tables: true),
              'notes': _text('Speaker notes.'),
              'transition': _oneOf(
                  ['none', 'fade', 'push', 'wipe', 'cover'], 'Into this slide.'),
            }, required: [
              'title',
              'elements'
            ]),
            'The slides, in order.'),
      },
      required: ['file', 'action'],
      block: ['slides']),
  BenchmarkTool(
      'edit_sheet',
      'Creates a sheet of an Excel file, or changes one: everything you send '
          'is laid over what the sheet already has. Gridlines are off unless '
          'you turn them on.',
      {
        'file': _text('The .xlsx file.'),
        'sheet':
            _text('The sheet\'s name. A new name makes a new sheet at the end.'),
        'action': _oneOf([
          'update',
          'replace',
          'delete'
        ], 'update (the default) adds to the sheet; replace clears it first; delete removes it.'),
        'options': _object({
          'widths': _text('Column widths in characters, such as "A=3, B:D=14".'),
          'heights': _text('Row heights in points, such as "1=40, 3:9=22".'),
          'tab_color': _text('The tab\'s colour.'),
          'position': _whole('Moves the tab; 0 is first.'),
          'freeze': _text('First cell that scrolls, such as B4.'),
          'gridlines': _flag('Show gridlines.'),
          'zoom': _whole('Percent.'),
        }),
        'cells': _list(
            _object({
              'at': _text('Top left cell, such as B4.'),
              'rows': _list(
                  _list({'type': 'string'}, 'One row.'),
                  'Text, plain numbers such as 1640 or 0.46, or formulas such '
                  'as =SUM(B2:B6). An empty string leaves a cell as it is.'),
              'style': _style,
            }, required: [
              'at',
              'rows'
            ]),
            'Blocks of cells.'),
        'merges': _list(
            _object({
              'range': _text('Such as B2:H2.'),
              'value': _text('Text, number or formula.'),
              'style': _style,
            }, required: [
              'range'
            ]),
            'Merged cells, for titles and tiles.'),
        'formats': _list(
            _object({'range': _text('Such as C5:G12.'), 'style': _style},
                required: ['range', 'style']),
            'Styles for ranges, on top of what is there.'),
        'charts': _list(
            _object({
              'at': _text('Cell under its top left corner. A chart at the same '
                  'cell is replaced.'),
              'width': _number('Pixels.'),
              'height': _number('Pixels.'),
              'chart': _object({
                'kind': _chartKind,
                'title': _text('Optional title.'),
                'categories': _text(r'Cells, such as =Finance!$A$5:$A$9.'),
                'series': _list(
                    _object({
                      'name': _text('Its name in the legend.'),
                      'values': _text(r'Cells, such as =Finance!$B$5:$B$9.'),
                      'color': _text('Its colour.'),
                    }, required: [
                      'name',
                      'values'
                    ]),
                    'The data series.'),
                'colors':
                    _list({'type': 'string'}, 'Per slice, for pies and doughnuts.'),
                'labels': _flag('Write the values on it.'),
                'legend': _flag('Show the legend.'),
                'format': _text('Number format of the axis.'),
                'text_color': _text('Colour of labels and axes.'),
                'background': _text('Colour behind the chart.'),
              }, required: [
                'kind',
                'categories',
                'series'
              ]),
            }, required: [
              'at',
              'chart'
            ]),
            'Native charts that read their data from cells.'),
        'pictures': _list(
            _object({
              'at': _text('Cell under its top left corner.'),
              'width': _number('Inches.'),
              'height': _number('Inches.'),
              'background': _text('Colour or gradient.'),
              'elements': _elements(tables: false),
            }, required: [
              'at',
              'width',
              'height',
              'elements'
            ]),
            'Drawings, such as a banner across the top.'),
        'rules': _list(
            _object({
              'range': _text('Such as F5:F9.'),
              'kind': _oneOf(['data_bar', 'color_scale', 'icons', 'highlight'],
                  'Conditional formatting.'),
              'color': _text('Bar colour, or text colour of a highlight.'),
              'fill': _text('Cell colour of a highlight.'),
              'when': _oneOf(['<', '>', '<=', '>=', '=='], 'For highlight.'),
              'value': _number('For highlight.'),
            }, required: [
              'range',
              'kind'
            ]),
            'Conditional formatting.'),
      },
      required: ['file', 'sheet'],
      block: [
        'options',
        'cells',
        'merges',
        'formats',
        'charts',
        'pictures',
        'rules'
      ],
      blockHint: 'one object with any of options, cells, merges, formats, '
          'charts, pictures and rules.'),
  BenchmarkTool(
      'write_file',
      'Writes the whole content of an .svg or .html file. An .html file is one '
          'self-contained page: inline CSS and JavaScript, no downloads of any '
          'kind.',
      {
        'file': _text('The .svg or .html file.'),
        'content': _text('The complete file.'),
      },
      required: ['file', 'content'],
      block: ['content'],
      blockHint: 'the file itself, not JSON.'),
  BenchmarkTool(
      'replace_in_file',
      'Replaces one exact piece of text in an .svg or .html file.',
      {
        'file': _text('The .svg or .html file.'),
        'find': _text('Text that occurs exactly once.'),
        'replace': _text('What comes in its place.'),
      },
      required: ['file', 'find', 'replace'],
      block: ['find', 'replace'],
      blockHint: 'an object with find and replace.'),
  BenchmarkTool(
      'edit_film',
      'Adds or changes scenes of an .mp4 file. $_filmGuide',
      {
        'file': _text('The .mp4 file.'),
        'action': _action,
        'at': _at,
        'count': _count,
        'scenes': _list(
            _object({
              'name': _text('Short name.'),
              'seconds': _number('Length, 1 to 20.'),
              'transition': _oneOf(['cut', 'fade', 'slide', 'wipe'],
                  'How this scene takes over from the last one.'),
              'code': _text('The body of draw.'),
            }, required: [
              'name',
              'seconds',
              'code'
            ]),
            'The scenes, in order.'),
      },
      required: ['file', 'action'],
      block: ['scenes']),
  BenchmarkTool(
      'look_at_file',
      'Shows a file\'s parts with their indices.',
      {'file': _text('Which file.')},
      required: ['file']),
  BenchmarkTool(
      'finish',
      'Ends the job. Only call it when all five files are done.',
      {
        'summary':
            _text('Two or three sentences to the user about what you made.')
      },
      required: ['summary']),
];

/// The tools as the request's `tools`.
List<Map<String, Object>> benchmarkToolDefinitions({bool scaleDown = false}) =>
    [for (final t in benchmarkTools) t.definition(scaleDown: scaleDown)];

/// What the model is told about the tools when it doesn't get them itself:
/// the same descriptions and schemas, as text.
String _toolsAsText() {
  final out = StringBuffer('\nTHE TOOLS\n');
  for (final t in benchmarkTools) {
    out.write('\n## ${t.name}\n${t.description}\n');
    final small = [
      for (final e in t.parameters.entries)
        if (!t.block.contains(e.key))
          '- ${e.key}${t.required.contains(e.key) ? '' : ' (optional)'}: '
              '${e.value['description']}'
              '${e.value['enum'] is List ? ' One of: ${(e.value['enum'] as List).join(', ')}.' : ''}',
    ];
    if (small.isNotEmpty) out.write('In the sentences:\n${small.join('\n')}\n');
    if (t.block.isEmpty) continue;
    final single = t.block.length == 1;
    out.write('In the block: ${t.blockHint.isEmpty ? t.block.single : t.blockHint}\n');
    if (t.name == 'write_file') continue;
    out.write('${jsonEncode(single ? t.parameters[t.block.single]! : {
            for (final b in t.block) b: t.parameters[b],
          })}\n');
  }
  return out.toString();
}

/// The system prompt of a run.
String toolSystemPrompt({required bool scaleDown}) => scaleDown
    ? '${_toolSystemPrompt.trimRight()}\n$_scaleDownSystemPrompt${_toolsAsText()}'
    : '${_toolSystemPrompt.trimRight()}\n- You can send several calls in one '
        'reply when none needs the answer of another. That is faster.\n';

/// One `### Step` of a model working through ScaleDown.
class ScaleDownStep {
  const ScaleDownStep(this.sentences, this.block);

  /// What Toolcall gets to see.
  final String sentences;

  /// The fenced block, for the tool itself; null when there is none.
  final String? block;
}

final _stepHead = RegExp(r'^#{2,4}[ \t]*step\b[^\n]*(?:\n|$)',
    caseSensitive: false, multiLine: true);
final _fenceOpen = RegExp(r'^[ \t]*(`{3,}|~{3,})[^\n`]*$');

/// The steps in a reply. A heading inside a block doesn't count: an .html
/// file can hold anything.
List<ScaleDownStep> parseScaleDownSteps(String reply) {
  final steps = <(StringBuffer, StringBuffer?)>[];
  String? closing;
  for (final line in reply.replaceAll('\r\n', '\n').split('\n')) {
    if (closing != null) {
      if (line.trim() == closing) {
        closing = null;
      } else {
        steps.last.$2!.writeln(line);
      }
      continue;
    }
    if (_stepHead.hasMatch(line)) {
      steps.add((StringBuffer(), null));
      continue;
    }
    if (steps.isEmpty) continue;
    final fence = _fenceOpen.firstMatch(line);
    if (fence != null && steps.last.$2 == null) {
      closing = fence.group(1);
      steps.last = (steps.last.$1, StringBuffer());
    } else {
      steps.last.$1.writeln(line);
    }
  }
  return [
    for (final (said, block) in steps)
      ScaleDownStep(said.toString().trim(), block?.toString().trimRight()),
  ];
}

/// The arguments of [tool]'s call: what Toolcall filled in, plus the step's
/// [block]. Throws [ToolCallError] when the block can't be what the tool
/// takes.
Map<String, dynamic> mergeScaleDownBlock(
    BenchmarkTool tool, Map<String, dynamic> args, String? block) {
  final merged = {
    for (final e in args.entries)
      if (!tool.block.contains(e.key)) e.key: e.value,
  };
  if (tool.block.isEmpty) return merged;
  if (block == null || block.trim().isEmpty) {
    if (args['action'] == 'delete') return merged;
    throw ToolCallError('The step has no block, and ${tool.name} needs one: '
        '${tool.blockHint.isEmpty ? tool.block.single : tool.blockHint}');
  }
  if (tool.name == 'write_file') return {...merged, 'content': block};
  final Object? value;
  try {
    value = jsonDecode(block);
  } on FormatException catch (e) {
    throw ToolCallError('The block is not valid JSON: ${e.message}'
        '${e.offset == null ? '' : ' at character ${e.offset}'}.');
  }
  if (value is Map<String, dynamic> && tool.block.any(value.containsKey)) {
    return {
      ...merged,
      for (final b in tool.block)
        if (value.containsKey(b)) b: value[b],
    };
  }
  if (tool.name == 'edit_sheet' || tool.name == 'replace_in_file') {
    throw ToolCallError('The block must be ${tool.blockHint}');
  }
  // One slide, block or scene on its own is a list of one.
  final main = tool.block.first;
  final list = tool.parameters[main]!['type'] == 'array';
  return {...merged, main: list && value is! List ? [value] : value};
}

/// A call that could not be carried out. The message goes to the model.
class ToolCallError implements Exception {
  const ToolCallError(this.message, {this.misrouted = false});
  final String message;

  /// The call named a tool, file or index that isn't there, which is
  /// Toolcall's mistake rather than the content's.
  final bool misrouted;
  @override
  String toString() => message;
}
