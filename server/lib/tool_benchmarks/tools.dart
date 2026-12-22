part of '../tool_benchmarks.dart';

/// One of Luma's tools in the test. [block] names the arguments that carry
/// the content itself: with ScaleDown making the calls those come straight
/// from the model's step instead of through Toolcall.
class BenchmarkTool {
  const BenchmarkTool(this.name, this.description, this.parameters,
      {this.required = const [],
      this.block = const [],
      this.blockHint = '',
      this.stepParameters = const {},
      this.plainBlock = false});

  final String name;
  final String description;
  final Map<String, Map<String, Object>> parameters;
  final List<String> required;
  final List<String> block;

  /// How the block is written when it isn't the one argument's value.
  final String blockHint;

  /// Small values that only exist with ScaleDown, where the block can then be
  /// plain code instead of JSON around it.
  final Map<String, Map<String, Object>> stepParameters;

  /// The block is the content itself, not JSON.
  final bool plainBlock;

  /// What Toolcall fills in from a step's sentences.
  Map<String, Map<String, Object>> get small => {
        for (final e in parameters.entries)
          if (!block.contains(e.key)) e.key: e.value,
        ...stepParameters,
      };

  Map<String, Object> definition({required bool scaleDown}) {
    final left = scaleDown ? small : parameters;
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

const _imageGuide =
    'Draws a high-resolution .png image using the body of the JavaScript '
    'function draw(ctx, W, H, theme). ctx is a 2D canvas context of W by H '
    'pixels (default 1920 by 1080, each 400 to 2560). theme.midnight and so '
    'on are the theme\'s colours; theme.heading and theme.body are its fonts. '
    'Helpers: ease(x), clamp(x, a, b), lerp(a, b, x), seg(p, a, b), rand(n). '
    'No network or external images. The answer shows any error.';

const _modelGuide =
    'Builds a 3D .glb model in headless Blender 4.5 using a Python (bpy) '
    'script. Every mesh in the scene is exported to one .glb. Do not open, '
    'save, import, export or render files; no network or add-ons. Prefer '
    'bpy.data, bmesh and mathutils (no viewport/UI operators). Z is up, '
    '1 unit = 1 metre, standing on z = 0 at the origin. Use Principled BSDF '
    'with plain values for base colour, metallic, roughness, emission and '
    'alpha (procedural texture nodes are lost on glTF export). Look inputs '
    'up safely with bsdf.inputs.get(...). No cameras, lights or backdrops. '
    'Stay under 400,000 triangles and finish within two minutes.';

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

final _themeSpec = _object({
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
]);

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
          'decides what it is: .docx, .xlsx, .pptx, .svg, .html, .png, .glb '
          'or .mp4. The theme\'s colour names then work everywhere in the file.',
      {
        'file': _text('File name, such as plan.docx.'),
        'title': _text('What the file is called for the reader.'),
        'theme': _themeSpec,
      },
      required: ['file', 'theme'],
      block: ['theme'],
      blockHint: 'the theme, as one JSON object.'),
  BenchmarkTool(
      'set_theme',
      'Gives a file that is already there another theme, and draws it again '
          'with it. Its content stays.',
      {
        'file': _text('Which file.'),
        'theme': _object(const {}, about: 'The whole theme, as for create_file.'),
      },
      required: ['file', 'theme'],
      block: ['theme'],
      blockHint: 'the whole theme, as for create_file.'),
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
      blockHint: 'the file itself, not JSON.',
      plainBlock: true),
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
      blockHint: 'two blocks, neither of them JSON: first the exact text to '
          'find, then what comes in its place.',
      plainBlock: true),
  BenchmarkTool(
      'draw_image',
      'Renders a .png image from a 2D canvas script. $_imageGuide',
      {
        'file': _text('The .png file.'),
        'width': _whole('Width in pixels, 400 to 2560. Default 1920.'),
        'height': _whole('Height in pixels, 400 to 2560. Default 1080.'),
        'code': _text('The body of draw(ctx, W, H, theme).'),
      },
      required: ['file', 'code'],
      block: ['code'],
      blockHint: 'the JavaScript body of draw(ctx, W, H, theme), not JSON.',
      plainBlock: true),
  BenchmarkTool(
      'build_model',
      'Builds a 3D .glb model from a Blender 4.5 Python script. $_modelGuide',
      {
        'file': _text('The .glb file.'),
        'script': _text('The complete Blender 4.5 Python (bpy) script.'),
      },
      required: ['file', 'script'],
      block: ['script'],
      blockHint: 'the Blender Python (bpy) script, not JSON.',
      plainBlock: true),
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
      block: ['scenes'],
      blockHint: 'the code of one scene as plain JavaScript, not JSON. One '
          'scene per step.',
      stepParameters: {
        'name': _text('The scene\'s short name.'),
        'seconds': _number('The scene\'s length, 1 to 20.'),
        'transition': _oneOf(['cut', 'fade', 'slide', 'wipe'],
            'How the scene takes over from the last one.'),
      },
      plainBlock: true),
  BenchmarkTool(
      'look_at_file',
      'Shows a file\'s parts with their indices.',
      {'file': _text('Which file.')},
      required: ['file']),
  BenchmarkTool(
      'finish',
      'Ends the job. Only call it when all deliverables are done.',
      {
        'summary':
            _text('Two or three sentences to the user about what you made.')
      },
      required: ['summary']),
];

/// The tools as the request's `tools`.
List<Map<String, Object>> benchmarkToolDefinitions({bool scaleDown = false}) =>
    [for (final t in benchmarkTools) t.definition(scaleDown: scaleDown)];

/// What Toolcall is told when it makes the calls of several steps at once.
String scaleDownBatchInstruction() => [
      'Turn every step into exactly one tool call, and send them all together '
          'with one make_calls: one entry per step, in the same order, with '
          'the step\'s number. Copy file names, sheet names, titles and '
          'numbers exactly as written in that same step. Leave out optional '
          'values the step does not mention. The tools, with the values each '
          'one takes:',
      for (final t in benchmarkTools)
        '- ${t.name}: ${t.description.split(RegExp(r'(?<=\.)\s')).first} '
            '${t.small.isEmpty ? 'It takes no values.' : 'Values: ${t.small.keys.map((k) => t.required.contains(k) || k == 'seconds' ? '$k (required)' : k).join(', ')}.'}',
    ].join('\n');

/// Toolcall always answers with one call, so several steps need a tool that
/// holds several: every small value of every tool, side by side.
List<Map<String, Object>> scaleDownBatchTools() {
  final fields = <String, Map<String, Object>>{};
  for (final t in benchmarkTools) {
    for (final e in t.small.entries) {
      final known = fields[e.key];
      if (known == null) {
        fields[e.key] = e.value;
        continue;
      }
      fields[e.key] = {
        ...known,
        'description': '${known['description']}'.contains('${e.value['description']}')
            ? known['description']!
            : '${known['description']} For ${t.name}: ${e.value['description']}',
        if (known['enum'] is List && e.value['enum'] is List)
          'enum': {...known['enum'] as List, ...e.value['enum'] as List}.toList(),
      };
    }
  }
  return [
    {
      'type': 'function',
      'function': {
        'name': 'make_calls',
        'description': 'Makes the tool calls of all steps, in order.',
        'parameters': _object({
          'calls': _list(
              _object({
                'step': _whole('The number of the step.'),
                'tool': _oneOf([for (final t in benchmarkTools) t.name], 'The tool the step uses.'),
                ...fields,
              }, required: [
                'step',
                'tool'
              ]),
              'One call per step.'),
        }, required: [
          'calls'
        ]),
      },
    },
  ];
}

/// The calls in a make_calls [answer], by the step's place in the reply.
/// Steps it left out, and values their tool doesn't take, aren't in there.
Map<int, ToolcallAnswer> scaleDownBatch(ToolcallAnswer answer) {
  var sent = answer.args['calls'];
  if (sent is String) {
    try {
      sent = looseJson(sent);
    } on FormatException {
      return const {};
    }
  }
  if (sent is! List) return const {};
  final calls = <int, ToolcallAnswer>{};
  for (final c in sent) {
    if (c is! Map) continue;
    final step = ToolWorkspace._int(c['step']);
    if (step == null || step < 1) continue;
    final name = '${c['tool'] ?? ''}'.trim();
    final tool = benchmarkTools.where((t) => t.name == name).firstOrNull;
    calls.putIfAbsent(
        step - 1,
        () => ToolcallAnswer(name, {
              for (final e in c.entries)
                if (tool != null && tool.small.containsKey(e.key) && e.value != null && e.value != '')
                  '${e.key}': e.value,
            }));
  }
  return calls;
}

/// What the model is told about the tools when it doesn't get them itself:
/// the same descriptions and schemas, as text.
String _toolsAsText() {
  final out = StringBuffer('\nTHE TOOLS\n');
  for (final t in benchmarkTools) {
    out.write('\n## ${t.name}\n${t.description}\n');
    final small = [
      for (final e in t.small.entries)
        '- ${e.key}${t.required.contains(e.key) || t.stepParameters.containsKey(e.key) && e.key != 'transition' ? '' : ' (optional)'}: '
            '${e.value['description']}'
            '${e.value['enum'] is List ? ' One of: ${(e.value['enum'] as List).join(', ')}.' : ''}',
    ];
    if (small.isNotEmpty) out.write('In the sentences:\n${small.join('\n')}\n');
    if (t.block.isEmpty) continue;
    final single = t.block.length == 1;
    out.write('In the block: ${t.blockHint.isEmpty ? t.block.single : t.blockHint}\n');
    if (t.plainBlock) continue;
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

/// Full JSON tool descriptions for an agent-harness CLI invoking `luma-tool`.
String _agentToolsAsText() {
  final out = StringBuffer('\nTHE TOOLS\n');
  for (final t in benchmarkTools) {
    final schema = {
      'type': 'object',
      'properties': t.parameters,
      if (t.required.isNotEmpty) 'required': t.required,
    };
    out.write('\n## ${t.name}\n${t.description}\nParameters JSON schema:\n${jsonEncode(schema)}\n');
  }
  return out.toString();
}

/// Complete `PROMPT.md` handed to an agent harness for a Longitude run.
String agentToolPrompt(String brief, {required bool scaleDown}) {
  if (scaleDown) {
    return '''
${toolSystemPrompt(scaleDown: true).trimRight()}

AGENT HARNESS BRIDGE (SCALEDOWN)
You are running inside a coding-agent harness. Instead of replying in chat with your steps, send them through the `luma-tool` command on your PATH:
- Write every `### Step` section that doesn't need a result you haven't seen yet, up to 12, to a temporary file (for example `step.md`) and run:
  `luma-tool step --file step.md`
  (or pipe via stdin: `luma-tool step <<'EOF' ... EOF`).
- Read the printed tool answers after each command and continue from there.
- Local files in this folder are only scratch files; only files created and edited through `luma-tool step` count as deliverables.
- When a `finish` step succeeds (it prints "The job is done."), stop.

BRIEF

${brief.trim()}
''';
  }
  return '''
${_toolSystemPrompt.trimRight()}

AGENT HARNESS BRIDGE
You are running inside a coding-agent harness. Luma's tools are available through the `luma-tool` command on your PATH:
- Call a tool with a JSON file (recommended for large payloads):
  `luma-tool <tool_name> --file args.json`
- Or inline JSON / stdin:
  `luma-tool <tool_name> '{"name":"company"}'`
  `luma-tool list_sources`
- Read the printed output after every call: it shows the file's part indices, warnings, or why a call failed.
- Local files in this folder are only scratch files; only files created and edited through `luma-tool` count as deliverables.
- Start by reading every source (`luma-tool list_sources`, then `luma-tool read_source` for each source).
- When `luma-tool finish` succeeds (it prints "The job is done."), stop.
${_agentToolsAsText()}
BRIEF

${brief.trim()}
''';
}

/// One `### Step` of a model working through ScaleDown.
class ScaleDownStep {
  const ScaleDownStep(this.sentences, this.blocks, {this.cut = false});

  /// What Toolcall gets to see.
  final String sentences;

  /// The fenced blocks, for the tool itself.
  final List<String> blocks;

  /// The reply ended inside the last block.
  final bool cut;
}

final _stepHead = RegExp(r'^ {0,3}#{2,4}[ \t]*step\b(.*)$', caseSensitive: false);

/// A step's heading as models also write it: `# Step`, `**Step 1**`,
/// `### 1. Step` or a bare `Step 1:`. Only looked for in a reply without a
/// single proper one, where such a line can't be part of a step's sentences.
final _looseStepHead = RegExp(
    r'^ {0,3}(?:#{1,6}[ \t]*(?:[*_]{1,2})?(?:\d+[.):]?[ \t]*)?step\b(.*)'
    r'|[*_]{1,2}(?:\d+[.):]?[ \t]*)?step\b(.*)'
    r'|step(?:[ \t]*\d+)?[ \t]*(:.*)?)$',
    caseSensitive: false);
final _fenceOpen = RegExp(r'^[ \t]*(`{3,}|~{3,})[^\n`]*$');

/// The steps in a reply. A heading inside a block doesn't count: an .html
/// file can hold anything.
List<ScaleDownStep> parseScaleDownSteps(String reply) {
  final steps = _stepsIn(reply, _stepHead);
  return steps.isEmpty ? _stepsIn(reply, _looseStepHead) : steps;
}

List<ScaleDownStep> _stepsIn(String reply, RegExp head) {
  final steps = <(StringBuffer, List<StringBuffer>)>[];
  final titles = <String>[];
  String? closing;
  // Some put the whole reply in one fence: its end opens no block.
  String? around;
  final lines = reply.replaceAll('\r\n', '\n').trimRight().split('\n');
  for (final (n, line) in lines.indexed) {
    if (closing != null) {
      if (line.trim() == closing) {
        closing = null;
      } else {
        steps.last.$2.last.writeln(line);
      }
      continue;
    }
    if (head.firstMatch(line) case final found?) {
      steps.add((StringBuffer(), []));
      titles.add([for (var g = 1; g <= found.groupCount; g++) found[g] ?? '']
          .join()
          .replaceFirst(RegExp(r'^[ \t]*\d*[ \t]*[*_]*[ \t]*[-–—:.)]*[ \t]*[*_]*'), '')
          .replaceFirst(RegExp(r'[*_#\s]+$'), '')
          .trim());
      continue;
    }
    final fence = _fenceOpen.firstMatch(line);
    if (steps.isEmpty) {
      if (fence != null) around = around == null ? fence.group(1) : null;
      continue;
    }
    if (around != null && n == lines.length - 1 && line.trim() == around) break;
    if (fence != null) {
      closing = fence.group(1);
      steps.last.$2.add(StringBuffer());
    } else {
      steps.last.$1.writeln(line);
    }
  }
  return [
    for (final (i, (said, blocks)) in steps.indexed)
      ScaleDownStep(
          said.toString().trim().isEmpty ? titles[i] : said.toString().trim(),
          [for (final b in blocks) b.toString().trimRight()],
          cut: closing != null && i == steps.length - 1),
  ];
}

final _writtenCall = RegExp(r'<tool_call>\s*(\{.*?\})\s*</tool_call>', dotAll: true);

/// Tool calls a model wrote as text, the way it was trained to when nothing
/// turns them into real ones.
List<(String, String)> writtenToolCalls(String reply) {
  final out = <(String, String)>[];
  for (final m in _writtenCall.allMatches(reply)) {
    try {
      final call = looseJson(m[1]!);
      if (call is! Map || call['name'] is! String) continue;
      final args = call['arguments'] ?? call['parameters'] ?? const {};
      out.add(('${call['name']}', args is String ? args : jsonEncode(args)));
    } on FormatException {
      continue;
    }
  }
  return out;
}

/// The `### Step` for a call the model under test made itself, where it had to
/// write one: the same small values in its sentence and the same content in
/// its block. ScaleDown still makes the call.
String scaleDownStepFor(String name, Map<String, dynamic> raw) {
  final tool = benchmarkTools.where((t) => t.name == name).firstOrNull;
  final args = tool == null ? raw : tidyToolArguments(tool, raw);
  final block = {
    for (final b in tool?.block ?? const <String>[])
      if (args[b] != null) b: args[b],
  };
  final said = [
    for (final e in args.entries)
      if (!block.containsKey(e.key) && e.value != null && e.value is! Map && e.value is! List)
        e.key == 'at' ? 'at index ${e.value}' : '${e.key}: ${e.value}',
  ];
  final out = StringBuffer('### Step\nUse $name${said.isEmpty ? '' : ' with ${said.join(', ')}'}.\n');
  if (block.isEmpty) return '$out';
  final plain = const {'write_file', 'draw_image', 'build_model'}.contains(name);
  final text = plain ? '${block.values.single}' : jsonEncode(block);
  var fence = '```';
  while (text.contains(fence)) {
    fence += '`';
  }
  out.write('$fence\n$text\n$fence\n');
  return '$out';
}

/// [text] as JSON. A model writing it by hand, instead of through an API that
/// escapes for it, leaves line breaks inside strings, a comma too many or a
/// regular expression's `\d`: those are put right, anything else is an error.
Object? looseJson(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    try {
      return jsonDecode(_mendJson(text));
    } on FormatException {
      // The first error is the one about the text as it was written.
    }
    rethrow;
  }
}

String _mendJson(String text) {
  final out = StringBuffer();
  var inside = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (!inside) {
      if (c == ',' && RegExp(r'\s*[\]}]').matchAsPrefix(text, i + 1) != null) {
        continue;
      }
      if (c == '"') inside = true;
      out.write(c);
      continue;
    }
    if (c == r'\' && i + 1 < text.length) {
      final next = text[++i];
      if (next == "'") {
        out.write(next);
      } else if ('"\\/bfnrtu'.contains(next)) {
        out.write('$c$next');
      } else {
        out.write('\\\\');
        i--;
      }
      continue;
    }
    if (c == '"') inside = false;
    out.write(switch (c) { '\n' => r'\n', '\r' => r'\r', '\t' => r'\t', _ => c });
  }
  return out.toString();
}

/// The arguments of [tool]'s call: what Toolcall filled in, plus the
/// [step]'s blocks. Throws [ToolCallError] when they can't be what the tool
/// takes.
Map<String, dynamic> mergeScaleDownBlock(
    BenchmarkTool tool, Map<String, dynamic> args, ScaleDownStep step) {
  final merged = {
    for (final e in args.entries)
      if (!tool.block.contains(e.key) && !tool.stepParameters.containsKey(e.key))
        e.key: e.value,
  };
  final blocks = step.blocks;
  if (tool.block.isEmpty) {
    if (blocks.isEmpty) return merged;
    throw ToolCallError('${tool.name} takes no block, and this step has one. '
        'Name the tool the block is for, or leave the block out.', misrouted: true);
  }
  final hint = tool.blockHint.isEmpty ? tool.block.single : tool.blockHint;
  if (blocks.every((b) => b.trim().isEmpty)) {
    if (args['action'] == 'delete' || tool.name == 'create_file') return merged;
    throw ToolCallError('The step has no block, and ${tool.name} needs one: $hint',
        misrouted: true);
  }
  if (step.cut) {
    throw const ToolCallError('The reply was cut off inside this step\'s '
        'block, so it did nothing. Send it again in smaller parts.');
  }
  final pair = tool.name == 'replace_in_file';
  if (blocks.length > (pair ? 2 : 1)) {
    throw ToolCallError('The step has ${blocks.length} blocks, and a step is '
        'one call. ${tool.name} takes $hint');
  }
  final block = blocks.first;
  if (tool.name == 'write_file') return {...merged, 'content': block};
  if (tool.name == 'draw_image') return {...merged, 'code': block};
  if (tool.name == 'build_model') return {...merged, 'script': block};
  if (pair && blocks.length == 2) {
    return {...merged, 'find': block, 'replace': blocks.last};
  }
  if (tool.name == 'edit_film' && !RegExp(r'^\s*[\[{]\s*(?:\{\s*)?"').hasMatch(block)) {
    if (args['seconds'] == null) {
      throw const ToolCallError('The step doesn\'t say how many seconds the '
          'scene lasts.', misrouted: true);
    }
    return {
      ...merged,
      'scenes': [
        {
          for (final key in tool.stepParameters.keys)
            if (args[key] != null) key: args[key],
          'code': block,
        }
      ],
    };
  }
  final Object? value;
  try {
    value = looseJson(block);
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
  if (tool.name == 'edit_sheet' || pair) {
    throw ToolCallError('The block must be $hint');
  }
  // One slide, block or scene on its own is a list of one.
  final main = tool.block.first;
  final list = tool.parameters[main]!['type'] == 'array';
  return {...merged, main: list && value is! List ? [value] : value};
}

/// [args] in the shape [tool] takes, where a model only wrote the same thing
/// differently: JSON inside a string, one item without the list around it, or
/// the fields of one slide, block or scene beside the file's name.
Map<String, dynamic> tidyToolArguments(
    BenchmarkTool tool, Map<String, dynamic> args) {
  Object? read(Object? value) {
    if (value is! String || !RegExp(r'^\s*[\[{]').hasMatch(value)) return value;
    try {
      return looseJson(value);
    } on FormatException {
      return value;
    }
  }

  final out = {...args};
  for (final e in tool.parameters.entries) {
    final type = e.value['type'];
    if (out[e.key] == null || type != 'array' && type != 'object') continue;
    var value = read(out[e.key]);
    if (type == 'array') {
      if (value is Map && value.length == 1 && value[e.key] is List) {
        value = value[e.key];
      }
      if (value is Map) value = [value];
      if (value is List && (e.value['items'] as Map)['type'] == 'object') {
        value = [for (final v in value) read(v)];
      }
    }
    out[e.key] = value;
  }
  final main = tool.block.firstOrNull;
  if (main == null || tool.name == 'edit_sheet') return out;
  if (out[main] == null && out['action'] != 'delete') {
    if (tool.parameters[main]!['items'] case {'properties': final Map fields}) {
      final own = {
        for (final key in args.keys)
          if (fields.containsKey(key) && !tool.parameters.containsKey(key))
            key: args[key],
      };
      if (own.isNotEmpty) {
        out
          ..removeWhere((key, _) => own.containsKey(key))
          ..[main] = [own];
      }
    }
  }
  if (tool.name == 'edit_document' && out[main] is List) {
    out[main] = [
      for (final b in out[main] as List)
        b is Map<String, dynamic> &&
                b['type'] == 'heading' &&
                '${b['text'] ?? ''}'.trim().isEmpty &&
                b['title'] is String
            ? {...b, 'text': b['title']}
            : b,
    ];
  }
  return out;
}

/// Where Toolcall's [call] says something the step's [sentences] don't, or
/// null. A wrong index, sheet or file that happens to exist would otherwise
/// overwrite good work without anybody noticing. [files] are the files there
/// are. With [strict] off, a count that had to be worked out is let through.
String? scaleDownMismatch(BenchmarkTool tool, Map<String, dynamic> call,
    String sentences, Iterable<String> files,
    {bool strict = true}) {
  var said = sentences.toLowerCase();
  if (tool.name == 'finish') {
    return RegExp(r'\bfinish').hasMatch(said) ? null : 'the step doesn\'t say to finish';
  }
  if (tool.parameters.containsKey('file')) {
    final file = '${call['file']}'.trim().toLowerCase();
    final named = [
      for (final f in files)
        if (said.contains(f.toLowerCase())) f.toLowerCase(),
    ];
    if (tool.name == 'create_file' ? !said.contains(file) : named.isNotEmpty && !named.contains(file)) {
      return 'the step doesn\'t name the file "${call['file']}"';
    }
    for (final f in {file, ...named}) {
      said = said.replaceAll(f, ' ');
    }
  }
  if (tool.name == 'edit_sheet') {
    final sheet = '${call['sheet']}'.trim().toLowerCase();
    if (!said.contains(sheet)) return 'the step doesn\'t name a sheet "${call['sheet']}"';
    said = said.replaceAll(sheet, ' ');
  }
  final action = '${call['action'] ?? ''}';
  if (tool.name == 'edit_sheet') {
    if (action == 'replace' && !RegExp(r'\breplac').hasMatch(said) ||
        action == 'delete' && !RegExp(r'\b(?:delet|remov)').hasMatch(said)) {
      return 'the step doesn\'t say to $action the sheet';
    }
    return null;
  }
  if (tool.parameters['action']?['enum'] case final List actions) {
    final told = actions.where((a) => RegExp('\\b$a\\b').hasMatch(said)).toList();
    if (told.length == 1 && told.single != action) {
      return 'the step says ${told.single}, not $action';
    }
    final numbers = {
      for (final m in RegExp(r'\d+(?:\.\d+)?').allMatches(said)) double.parse(m[0]!),
    };
    bool has(Object? n) => numbers.contains(n is num ? n.toDouble() : double.tryParse('$n'));
    if (action != 'append' && !has(call['at'])) {
      return call['at'] == null
          ? 'the step doesn\'t give the index to $action at'
          : 'the step doesn\'t mention index ${call['at']}';
    }
    final sent = call[tool.block.first];
    final usual = action == 'replace' && sent is List ? sent.length : 1;
    if (strict && action != 'append' && action != 'insert' &&
        call['count'] != null && '${call['count']}' != '$usual' && !has(call['count'])) {
      return 'the step doesn\'t say how many to $action';
    }
  }
  return null;
}

/// Whether [call] is plainly what the step's [sentences] ask for: they name
/// its tool, file and index, and nothing it needs is missing. When such a call
/// fails, the step was wrong and not the one who read it.
bool scaleDownAsWritten(BenchmarkTool tool, Map<String, dynamic> call, String sentences) {
  final said = sentences.toLowerCase();
  if (!said.contains(tool.name)) return false;
  if (tool.required.any((r) => !tool.block.contains(r) && call[r] == null)) return false;
  if (tool.stepParameters.containsKey('seconds') && call['action'] != 'delete' && call['seconds'] == null) return false;
  if (call['file'] != null && !said.contains('${call['file']}'.trim().toLowerCase())) return false;
  return call['at'] == null || RegExp('\\bindex ${RegExp.escape('${call['at']}')}\\b').hasMatch(said);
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
