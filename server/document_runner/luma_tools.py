"""Luma's file tools for the tool-calling benchmarks: builds a Word, Excel or
PowerPoint file from the list of tool calls a model made on it.

    python luma_tools.py job.json output.pptx report.json

Every call the model makes replays the whole list, so a build never depends on
what an earlier one left behind, and a call that fails simply isn't kept. The
job holds data only; nothing in it is ever run as code.

The report carries what the model is told back (an outline with the indices
its next calls use, and layout warnings) and what the checks read (all text,
the colours used, and counts).
"""

import io
import json
import math
import re
import sys
from pathlib import Path


class ToolError(Exception):
    """A call the model got wrong; the message goes back to it."""


SLIDE_W, SLIDE_H = 13.333, 7.5
PAGE_W, PAGE_H = 8.27, 11.69
FONTS = ('Calibri', 'Cambria', 'Arial', 'Times New Roman', 'Courier New')


# ---- Reading a model's JSON ------------------------------------------------


def num(value, where, default=None, low=-1000, high=100000):
    if value is None:
        if default is None:
            raise ToolError(f'{where} is missing.')
        return default
    if isinstance(value, bool):
        raise ToolError(f'{where} must be a number.')
    try:
        number = float(value)
    except (TypeError, ValueError):
        raise ToolError(f'{where} must be a number, not {json.dumps(value)[:60]}.') from None
    if not math.isfinite(number) or not low <= number <= high:
        raise ToolError(f'{where} is out of range: {number}.')
    return number


def listed(value, where, limit=400):
    if value is None:
        return []
    if not isinstance(value, list):
        raise ToolError(f'{where} must be a list.')
    if len(value) > limit:
        raise ToolError(f'{where} has {len(value)} items; send at most {limit}.')
    return value


def mapping(value, where):
    if value is None:
        return {}
    if not isinstance(value, dict):
        raise ToolError(f'{where} must be an object.')
    return value


def pairs(value, where):
    """'A=3, B:D=14' (or the same as an object) as a dict."""
    if isinstance(value, str):
        found = {}
        for part in filter(None, (p.strip() for p in re.split(r'[,;]', value))):
            match = re.fullmatch(r'([A-Za-z]{1,2}(?::[A-Za-z]{1,2})?|\d+(?::\d+)?)\s*=\s*(\d+(?:\.\d+)?)', part)
            if not match:
                raise ToolError(f'{where} is written like "A=3, B:D=14", not "{part[:30]}".')
            found[match.group(1)] = match.group(2)
        return found
    return mapping(value, where)


def choice(value, where, options, default=None):
    if value is None and default is not None:
        return default
    if value not in options:
        raise ToolError(f'{where} must be one of {", ".join(options)}, not {json.dumps(value)[:60]}.')
    return value


def clean(text):
    """Text Office can store: XML has no room for control characters."""
    return re.sub(r'[\x00-\x08\x0b\x0c\x0e-\x1f\ud800-\udfff\ufffe\uffff]', '', str(text))


class Theme:
    """The colours and fonts the file was created with. A colour anywhere is
    a name from here or a hex value."""

    def __init__(self, spec):
        spec = mapping(spec, 'theme')
        self.colors = {}
        colors = spec.get('colors')
        if isinstance(colors, list):
            colors = {str(mapping(c, f'theme.colors[{i}]').get('name')): c.get('value') for i, c in enumerate(colors)}
        for name, value in mapping(colors, 'theme.colors').items():
            match = re.fullmatch(r'#?([0-9a-fA-F]{6})', str(value).strip())
            if not match:
                raise ToolError(f'theme.colors.{name} must be a hex colour such as #1A2B3C.')
            self.colors[str(name).strip().lower()] = match.group(1).upper()
        self.heading = self.font(spec.get('heading_font'), 'theme.heading_font')
        self.body = self.font(spec.get('body_font'), 'theme.body_font')
        self.used = {}

    @staticmethod
    def font(name, where):
        if name is None:
            return 'Calibri'
        for font in FONTS:
            if font.lower() == str(name).strip().lower():
                return font
        raise ToolError(f'{where} must be one of {", ".join(FONTS)}.')

    def face(self, name):
        if name in (None, 'body'):
            return self.body
        if name == 'heading':
            return self.heading
        return self.font(name, 'font')

    def color(self, value, where, default=None):
        """(RRGGBB, alpha) or None for no colour."""
        if value is None:
            value = default
        if value in (None, '', 'none', 'transparent'):
            return None
        text = str(value).strip()
        match = re.fullmatch(r'#?([0-9a-fA-F]{6})([0-9a-fA-F]{2})?', text)
        short = re.fullmatch(r'#([0-9a-fA-F]{3})', text)
        if text.lower() in self.colors:
            found, alpha = self.colors[text.lower()], 1.0
        elif match:
            found = match.group(1).upper()
            alpha = int(match.group(2), 16) / 255 if match.group(2) else 1.0
        elif short:
            found, alpha = ''.join(c * 2 for c in short.group(1)).upper(), 1.0
        elif text.lower() in ('white', 'black'):
            found, alpha = ('FFFFFF' if text.lower() == 'white' else '000000'), 1.0
        else:
            names = ', '.join(self.colors) or 'none set'
            raise ToolError(f'{where}: unknown colour "{text[:40]}". Use a hex value or a theme colour ({names}).')
        self.used[found] = self.used.get(found, 0) + 1
        return found, alpha

    def pick(self, *names, default='1F2937'):
        """The first of [names] the theme has, for parts left unstyled."""
        for name in names:
            if name in self.colors:
                return self.colors[name]
        # A brand names its colours its own way. Its first is taken as the
        # main one and the next that isn't a light or a near-black as accent.
        listed_ = list(self.colors.values())
        if listed_:
            for name in names:
                if name == 'primary':
                    return next((c for c in listed_ if luminance(c) < 150), listed_[0])
                if name == 'accent':
                    return next((c for c in listed_[1:] if 60 < luminance(c) < 200), listed_[0])
                if name in ('ink', 'text'):
                    return min(listed_, key=luminance)
                if name in ('surface', 'background'):
                    return max(listed_, key=luminance)
        return default

    def series(self, index):
        usable = [c for c in self.colors.values() if 40 < luminance(c) < 225]
        ring = usable or ['2563EB', 'F97316', '0D9488', 'A855F7']
        return ring[index % len(ring)]


def luminance(color):
    r, g, b = (int(color[i:i + 2], 16) for i in (0, 2, 4))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def runs_of(value, where):
    """Text as runs: plain, with **bold** and *italic*, or a list of
    {text, bold, italic, color, size}. One list of runs per line."""
    if isinstance(value, list):
        lines = [[]]
        for i, run in enumerate(value):
            run = {'text': run} if isinstance(run, (str, int, float)) else mapping(run, f'{where}[{i}]')
            pieces = clean(run.get('text', '')).split('\n')
            for n, piece in enumerate(pieces):
                if n:
                    lines.append([])
                if piece:
                    lines[-1].append({**run, 'text': piece})
        return lines
    lines = []
    for line in clean('' if value is None else value).split('\n'):
        runs = []
        for part in re.split(r'(\*\*[^*]+\*\*|(?<![\w*])\*[^*\s][^*]*\*(?![\w*]))', line):
            if not part:
                continue
            if part.startswith('**') and part.endswith('**') and len(part) > 4:
                runs.append({'text': part[2:-2], 'bold': True})
            elif part.startswith('*') and part.endswith('*') and len(part) > 2:
                runs.append({'text': part[1:-1], 'italic': True})
            else:
                runs.append({'text': part})
        lines.append(runs)
    return lines


def plain(value):
    return '\n'.join(''.join(r['text'] for r in line) for line in runs_of(value, 'text'))


# ---- Measuring and drawing with Pillow ------------------------------------

_FONT_FILES = {
    'Calibri': ('Carlito-{}.ttf', 'calibri{}.ttf'),
    'Cambria': ('Caladea-{}.ttf', 'cambria{}.ttc'),
    'Arial': ('LiberationSans-{}.ttf', 'arial{}.ttf'),
    'Times New Roman': ('LiberationSerif-{}.ttf', 'times{}.ttf'),
    'Courier New': ('LiberationMono-{}.ttf', 'cour{}.ttf'),
}
_font_paths = None
_font_cache = {}


def font_path(face, bold=False, italic=False):
    global _font_paths
    if _font_paths is None:
        _font_paths = {}
        for root in ('/usr/share/fonts', 'C:/Windows/Fonts'):
            folder = Path(root)
            if folder.is_dir():
                for file in folder.rglob('*.tt[fc]'):
                    _font_paths.setdefault(file.name.lower(), str(file))
    linux, windows = _FONT_FILES[face]
    style = 'BoldItalic' if bold and italic else 'Bold' if bold else 'Italic' if italic else 'Regular'
    short = 'z' if bold and italic else ('bd' if face in ('Arial', 'Times New Roman', 'Courier New') else 'b') if bold else 'i' if italic else ''
    for name in (linux.format(style), windows.format(short), windows.format(short).replace('.ttc', '.ttf'),
                 linux.format('Regular'), windows.format('')):
        if name.lower() in _font_paths:
            return _font_paths[name.lower()]
    return None


def pil_font(face, size, bold=False, italic=False):
    from PIL import ImageFont
    key = (face, round(size, 1), bool(bold), bool(italic))
    if key not in _font_cache:
        path = font_path(face, bold, italic)
        _font_cache[key] = ImageFont.truetype(path, max(1, size)) if path else ImageFont.load_default(max(1, size))
    return _font_cache[key]


def wrap_runs(lines, width, style):
    """[lines] of runs broken to [width]. [style] gives a run's font and
    colour. Returns rows of (text, font, colour) pieces."""
    rows = []
    for line in lines:
        row, used = [], 0
        for run in line:
            font, color = style(run)
            for word in re.findall(r'\s+|[^\s]+', run['text']):
                wide = font.getlength(word)
                if used + wide > width and row and not word.isspace():
                    rows.append(row)
                    row, used = [], 0
                if word.isspace() and not row:
                    continue
                row.append((word, font, color))
                used += wide
        rows.append(row or [('', style({'text': ''})[0], None)])
    return rows


def text_height(value, width, size, theme, font=None, bold=False, spacing=1.2):
    """How tall [value] comes out, in points, wrapped to [width] points."""
    face = theme.face(font)

    def style(run):
        points = num(run.get('size'), 'size', size, 1, 400)
        return pil_font(face, points, run.get('bold', bold), run.get('italic')), None

    rows = wrap_runs(runs_of(value, 'text'), max(1, width), style)
    return sum(max((f.size for _, f, _ in row), default=size) * spacing for row in rows)


def rgba(found, opacity=1.0):
    color, alpha = found
    return tuple(int(color[i:i + 2], 16) for i in (0, 2, 4)) + (round(255 * alpha * opacity),)


def fill_of(value, theme, where, default=None):
    """None, a colour, or ('gradient', from, to, angle). A gradient is written
    'navy > coral' or 'navy > coral @ 45'."""
    if isinstance(value, str) and '>' in value:
        match = re.fullmatch(r'\s*([^>@]+?)\s*>\s*([^>@]+?)\s*(?:@\s*(-?\d+(?:\.\d+)?)\s*(?:deg|°)?)?\s*', value)
        if not match:
            raise ToolError(f'{where}: write a gradient as "colour > colour @ angle".')
        value = {'from': match.group(1), 'to': match.group(2), 'angle': match.group(3)}
    if isinstance(value, dict):
        first = theme.color(value.get('from'), f'{where}.from')
        last = theme.color(value.get('to'), f'{where}.to')
        if not first or not last:
            raise ToolError(f'{where}: a gradient needs from and to.')
        return ('gradient', first, last, num(value.get('angle'), f'{where}.angle', 90, -360, 360))
    return theme.color(value, where, default)


def is_gradient(fill):
    return fill is not None and fill[0] == 'gradient'


def gradient_image(size, fill, opacity):
    from PIL import Image
    import numpy as np
    width, height = size
    radians = math.radians(fill[3])
    dx, dy = math.cos(radians), math.sin(radians)
    xs = (np.arange(width) + .5) / width - .5
    ys = (np.arange(height) + .5) / height - .5
    at = np.clip((xs[None, :] * dx + ys[:, None] * dy) / (abs(dx) + abs(dy) or 1) + .5, 0, 1)[..., None]
    first = np.array(rgba(fill[1], opacity), dtype=float)
    last = np.array(rgba(fill[2], opacity), dtype=float)
    return Image.fromarray((first + (last - first) * at).round().astype('uint8'), 'RGBA')


ELEMENTS = ('rect', 'round_rect', 'ellipse', 'line', 'polygon', 'text', 'chart', 'table')


def box_of(el, where, theme, size):
    """x, y, w and h. Plain text without a height is as tall as it needs to
    be at [size], the size it gets when it doesn't name one."""
    wide, tall = num(el.get('w'), f'{where}.w', low=0), el.get('h')
    if tall is None and el.get('type') == 'text' and el.get('text'):
        points = num(el.get('size'), f'{where}.size', size, 3, 400)
        spacing = num(el.get('line_spacing'), f'{where}.line_spacing', 1.15, .6, 3)
        tall = text_height(el['text'], wide * 72, points, theme, el.get('font'), el.get('bold'), 1.2 * spacing) / 72
    return (num(el.get('x'), f'{where}.x', 0), num(el.get('y'), f'{where}.y', 0), wide, num(tall, f'{where}.h', low=0))


def points_of(el, where):
    points = []
    for i, point in enumerate(listed(el.get('points'), f'{where}.points', 600)):
        if not isinstance(point, (list, tuple)) or len(point) != 2:
            raise ToolError(f'{where}.points[{i}] must be [x, y].')
        points.append((num(point[0], f'{where}.points[{i}][0]'), num(point[1], f'{where}.points[{i}][1]')))
    if len(points) < 2:
        raise ToolError(f'{where}.points needs at least two points.')
    return points


def draw_elements(spec, theme, where, warn, scale=200):
    """Elements drawn as one PNG, for Word and Excel. Same vocabulary and
    units (inches) as a slide."""
    from PIL import Image, ImageDraw, ImageFilter
    width = num(spec.get('width'), f'{where}.width', 6.2, .2, 14)
    height = num(spec.get('height'), f'{where}.height', 3, .2, 14)
    # Pillow's lines and polygons have hard edges; drawn at twice the size and
    # scaled down at the end they come out smooth.
    final = (round(width * scale), round(height * scale))
    scale *= 2
    size = (final[0] * 2, final[1] * 2)
    back = fill_of(spec.get('background'), theme, f'{where}.background')
    if is_gradient(back):
        image = gradient_image(size, back, 1)
    else:
        image = Image.new('RGBA', size, rgba(back) if back else (255, 255, 255, 0))
    for i, el in enumerate(listed(spec.get('elements'), f'{where}.elements')):
        at = f'{where}.elements[{i}]'
        el = mapping(el, at)
        kind = choice(el.get('type'), f'{at}.type', ELEMENTS)
        opacity = num(el.get('opacity'), f'{at}.opacity', 1, 0, 1)
        layer = Image.new('RGBA', size, (0, 0, 0, 0))
        pen = ImageDraw.Draw(layer)
        if kind in ('line', 'polygon'):
            points = [(x * scale, y * scale) for x, y in points_of(el, at)]
            fill = fill_of(el.get('fill'), theme, f'{at}.fill') if kind == 'polygon' else None
            stroke = theme.color(el.get('stroke'), f'{at}.stroke', None if fill else theme.pick('ink'))
            thick = max(1, round(num(el.get('stroke_width'), f'{at}.stroke_width', 1.5, 0, 200) * scale / 72))
            if fill:
                paint_shape(layer, fill, opacity, lambda d, c: d.polygon(points, fill=c), size)
            if stroke:
                ring = points + points[:1] if kind == 'polygon' else points
                pen.line(ring, fill=rgba(stroke, opacity), width=thick, joint='curve')
                if thick > 3:
                    r = thick / 2
                    for x, y in ring:
                        pen.ellipse((x - r, y - r, x + r, y + r), fill=rgba(stroke, opacity))
        elif kind == 'table':
            raise ToolError(f'{at}: a table can\'t go inside a drawing; use a table of its own.')
        else:
            x, y, w, h = box_of(el, at, theme, 14)
            bounds = (x * scale, y * scale, (x + w) * scale, (y + h) * scale)
            if x < -1 or y < -1 or x + w > width + 1 or y + h > height + 1:
                warn(f'{at} ({kind}) lies outside its {width:g} x {height:g} in drawing.')
            if kind == 'chart':
                picture = Image.open(io.BytesIO(chart_picture(el.get('chart'), theme, f'{at}.chart', w, h))).convert('RGBA')
                layer.paste(picture.resize((max(1, round(w * scale)), max(1, round(h * scale)))), (round(bounds[0]), round(bounds[1])))
            elif kind != 'text':
                fill = fill_of(el.get('fill'), theme, f'{at}.fill')
                stroke = theme.color(el.get('stroke'), f'{at}.stroke')
                thick = max(1, round(num(el.get('stroke_width'), f'{at}.stroke_width', 1, 0, 200) * scale / 72))
                radius = num(el.get('radius'), f'{at}.radius', min(w, h) * .12, 0, 20) * scale if kind == 'round_rect' else 0

                def shape(d, color=None, **kw):
                    if kind == 'ellipse':
                        d.ellipse(bounds, fill=color, **kw)
                    elif radius:
                        d.rounded_rectangle(bounds, radius, fill=color, **kw)
                    else:
                        d.rectangle(bounds, fill=color, **kw)
                if el.get('shadow') and fill:
                    shade = Image.new('RGBA', size, (0, 0, 0, 0))
                    shape(ImageDraw.Draw(shade), (10, 15, 30, 80))
                    image = Image.alpha_composite(image, shade.filter(ImageFilter.GaussianBlur(scale * .05)))
                if fill:
                    paint_shape(layer, fill, opacity, shape, size)
                if stroke:
                    shape(pen, None, outline=rgba(stroke, opacity), width=thick)
            if kind != 'chart' and el.get('text') not in (None, '', []):
                draw_text(layer, el, theme, at, (x, y, w, h), scale, opacity, warn)
            turn = num(el.get('rotate'), f'{at}.rotate', 0, -360, 360)
            if turn:
                centre = ((bounds[0] + bounds[2]) / 2, (bounds[1] + bounds[3]) / 2)
                layer = layer.rotate(-turn, resample=Image.BICUBIC, center=centre)
        box = layer.getbbox()
        if box:
            image.alpha_composite(layer.crop(box), box[:2])
    out = io.BytesIO()
    image.resize(final, Image.LANCZOS).save(out, 'PNG')
    return out.getvalue(), width, height


def paint_shape(layer, fill, opacity, shape, size):
    from PIL import Image, ImageDraw
    if not is_gradient(fill):
        shape(ImageDraw.Draw(layer), rgba(fill, opacity))
        return
    mask = Image.new('L', size, 0)
    shape(ImageDraw.Draw(mask), 255)
    box = mask.getbbox()
    if box:
        paint = gradient_image((box[2] - box[0], box[3] - box[1]), fill, opacity)
        layer.paste(paint, box[:2], mask.crop(box))


def draw_text(layer, el, theme, where, box, scale, opacity, warn):
    from PIL import ImageDraw
    x, y, w, h = box
    size = num(el.get('size'), f'{where}.size', 14, 3, 400)
    base = theme.color(el.get('color'), f'{where}.color', theme.pick('ink', 'text'))
    face = theme.face(el.get('font'))
    spacing = num(el.get('line_spacing'), f'{where}.line_spacing', 1.15, .6, 3)

    def style(run):
        points = num(run.get('size'), f'{where}.size', size, 3, 400)
        color = theme.color(run.get('color'), f'{where}.color') or base
        return (pil_font(face, points * scale / 72, run.get('bold', el.get('bold')), run.get('italic', el.get('italic'))), color)

    rows = wrap_runs(runs_of(el.get('text'), f'{where}.text'), w * scale, style)
    heights = [max(f.size for _, f, _ in row) * spacing for row in rows]
    total = sum(heights)
    if total > h * scale * 1.08:
        warn(f'{where}: the text needs about {total / scale:.2f} in of height but its box is {h:g} in.')
    valign = choice(el.get('valign'), f'{where}.valign', ('top', 'middle', 'bottom'), 'top' if el.get('type') == 'text' else 'middle')
    align = choice(el.get('align'), f'{where}.align', ('left', 'center', 'right'), 'left' if el.get('type') == 'text' else 'center')
    top = y * scale + (0 if valign == 'top' else (h * scale - total) / (2 if valign == 'middle' else 1))
    pen = ImageDraw.Draw(layer)
    for row, tall in zip(rows, heights):
        while row and row[-1][0].isspace():
            row = row[:-1]
        wide = sum(f.getlength(t) for t, f, _ in row)
        left = x * scale + (0 if align == 'left' else (w * scale - wide) / (2 if align == 'center' else 1))
        for text, font, color in row:
            pen.text((left, top + tall * .8), text, font=font, fill=rgba(color or base, opacity), anchor='ls')
            left += font.getlength(text)
        top += tall


# ---- Charts ----------------------------------------------------------------

CHARTS = ('column', 'stacked_column', 'bar', 'stacked_bar', 'line', 'area', 'stacked_area', 'pie', 'doughnut')


def chart_data(spec, theme, where):
    spec = mapping(spec, where)
    kind = choice(spec.get('kind'), f'{where}.kind', CHARTS)
    categories = [clean(c) for c in listed(spec.get('categories'), f'{where}.categories', 60)]
    series = []
    for i, item in enumerate(listed(spec.get('series'), f'{where}.series', 12)):
        item = mapping(item, f'{where}.series[{i}]')
        values = [None if v is None else num(v, f'{where}.series[{i}].values[{n}]', low=-1e12, high=1e12)
                  for n, v in enumerate(listed(item.get('values'), f'{where}.series[{i}].values', 60))]
        if len(values) != len(categories):
            raise ToolError(f'{where}.series[{i}] has {len(values)} values for {len(categories)} categories.')
        color = theme.color(item.get('color'), f'{where}.series[{i}].color', theme.series(i))
        series.append((clean(item.get('name', f'Series {i + 1}')), values, color[0]))
    if not categories or not series:
        raise ToolError(f'{where} needs categories and at least one series.')
    colors = [theme.color(c, f'{where}.colors[{i}]')[0] for i, c in enumerate(listed(spec.get('colors'), f'{where}.colors', 60))]
    return kind, categories, series, colors, spec


def chart_picture(spec, theme, where, width, height):
    kind, categories, series, colors, spec = chart_data(spec, theme, where)
    import matplotlib
    matplotlib.use('Agg')
    from matplotlib import font_manager, pyplot
    for face in {theme.body, theme.heading}:
        for bold in (False, True):
            path = font_path(face, bold)
            if path and path.endswith('.ttf'):
                font_manager.fontManager.addfont(path)
    path = font_path(theme.body)
    family = font_manager.FontProperties(fname=path).get_name() if path and path.endswith('.ttf') else 'DejaVu Sans'
    ink = '#' + theme.color(spec.get('text_color'), f'{where}.text_color', theme.pick('ink', 'text'))[0]
    size = num(spec.get('text_size'), f'{where}.text_size', 9, 5, 40)
    with pyplot.rc_context({'font.family': family, 'font.size': size, 'text.color': ink,
                            'axes.labelcolor': ink, 'xtick.color': ink, 'ytick.color': ink}):
        figure, axes = pyplot.subplots(figsize=(max(1, width), max(.8, height)), dpi=200)
        figure.patch.set_alpha(0)
        axes.patch.set_alpha(0)
        labels = bool(spec.get('labels'))
        show = number_text(spec.get('format'))
        if kind in ('pie', 'doughnut'):
            values = [v or 0 for v in series[0][1]]
            if min(values) < 0 or sum(values) <= 0:
                pyplot.close(figure)
                raise ToolError(f'{where}: a {kind} needs positive values.')
            paint = ['#' + (colors[i] if i < len(colors) else theme.series(i)) for i in range(len(values))]
            axes.pie(values, colors=paint, startangle=90, counterclock=False, labels=None,
                     autopct=(lambda p: f'{p:.0f}%' if p >= 4 else '') if labels else None, pctdistance=.78 if kind == 'doughnut' else .62,
                     wedgeprops={'width': .42 if kind == 'doughnut' else 1, 'edgecolor': 'white', 'linewidth': 1.5},
                     textprops={'color': 'white', 'fontweight': 'bold', 'fontsize': size})
            if spec.get('legend', True):
                axes.legend(categories, loc='center left', bbox_to_anchor=(1, .5), frameon=False)
        else:
            flat = kind in ('bar', 'stacked_bar')
            stacked = kind.startswith('stacked')
            spots = list(range(len(categories)))
            base = [0.0] * len(categories)
            wide = .62 if stacked or len(series) == 1 else .8 / len(series)
            for i, (name, values, color) in enumerate(series):
                values = [v or 0 for v in values]
                if kind == 'line':
                    axes.plot(spots, values, color='#' + color, linewidth=2.4, marker='o', markersize=5, label=name)
                    if labels:
                        for x, v in zip(spots, values):
                            axes.annotate(show(v), (x, v), textcoords='offset points', xytext=(0, 7), ha='center')
                elif kind in ('area', 'stacked_area'):
                    tops = [b + v for b, v in zip(base, values)] if stacked else values
                    axes.fill_between(spots, base if stacked else 0, tops, color='#' + color, alpha=.9 if stacked else .45, label=name, linewidth=0)
                    axes.plot(spots, tops, color='#' + color, linewidth=1.6)
                    base = tops if stacked else base
                else:
                    shift = [s if stacked or len(series) == 1 else s - .4 + wide * (i + .5) for s in spots]
                    paint = ['#' + c for c in colors] if len(series) == 1 and len(colors) == len(values) else '#' + color
                    draw = axes.barh if flat else axes.bar
                    bars = draw(shift, values, wide, color=paint, label=name, **({'left' if flat else 'bottom': base} if stacked else {}))
                    if labels:
                        axes.bar_label(bars, labels=[show(v) if v else '' for v in values], padding=0 if stacked else 3,
                                       label_type='center' if stacked else 'edge', color='white' if stacked else ink)
                    if stacked:
                        base = [b + v for b, v in zip(base, values)]
            if flat:
                axes.set_yticks(spots, categories)
                axes.invert_yaxis()
            else:
                axes.set_xticks(spots, categories)
            value_axis = axes.xaxis if flat else axes.yaxis
            value_axis.set_major_formatter(lambda v, _: show(v))
            axes.grid(axis='x' if flat else 'y', color=ink, alpha=.14, linewidth=.8)
            axes.set_axisbelow(True)
            axes.tick_params(length=0)
            for side in ('top', 'right', 'left', 'bottom'):
                axes.spines[side].set_visible(False)
            if spec.get('legend', len(series) > 1):
                axes.legend(loc='upper center', bbox_to_anchor=(.5, -.1), ncols=min(5, len(series)), frameon=False)
        if spec.get('title'):
            axes.set_title(clean(spec['title']), loc='left', fontweight='bold', fontsize=size * 1.25, pad=10)
        out = io.BytesIO()
        figure.savefig(out, format='png', transparent=True, bbox_inches='tight', pad_inches=.06)
        pyplot.close(figure)
        return out.getvalue()


def number_text(pattern):
    """A small part of Excel's number formats, for drawn charts."""
    pattern = str(pattern or '#,##0')
    percent = '%' in pattern
    places = len(re.search(r'\.(0+)', pattern).group(1)) if re.search(r'\.(0+)', pattern) else 0
    before, after = (re.sub(r'["\\]', '', part) for part in re.match(r'^([^#0]*)[#0,.]*(.*)$', pattern).groups())
    after = after.replace('%', '')

    def show(value):
        body = f'{abs(value) * (100 if percent else 1):,.{places}f}'
        return f'{"-" if value < 0 else ""}{before}{body}{"%" if percent else ""}{after}'
    return show


# ---- PowerPoint -------------------------------------------------------------


def splice(items, call, name, where):
    """Applies a call's append, insert, replace or delete to [items]."""
    action = choice(call.get('action'), 'action', ('append', 'insert', 'replace', 'delete'), 'append')
    new = listed(call.get(name), name, 60)
    at = int(num(call.get('at'), 'at', len(items) if action in ('append',) else None, 0, 100000))
    if action != 'delete' and not new:
        raise ToolError(f'{name} is empty; send at least one {where}.')
    if action == 'append':
        items.extend(new)
        return list(range(len(items) - len(new), len(items)))
    if at > len(items) or (action != 'insert' and at >= len(items)):
        raise ToolError(f'at is {at}, but the file has {len(items)} {where}s (0 to {len(items) - 1}).')
    count = int(num(call.get('count'), 'count', len(new) if action == 'replace' else 1, 1, 1000)) if action != 'insert' else 0
    items[at:at + count] = [] if action == 'delete' else new
    return [] if action == 'delete' else list(range(at, at + len(new)))


def build_pptx(calls, theme, report):
    from pptx import Presentation
    from pptx.util import Inches
    slides, touched = [], []
    for call in calls:
        touched = splice(slides, call, 'slides', 'slide')
    deck = Presentation()
    deck.slide_width, deck.slide_height = Inches(SLIDE_W), Inches(SLIDE_H)
    for n, spec in enumerate(slides):
        where = f'slides[{n}]'
        spec = mapping(spec, where)
        warn = report.warner(n in touched)
        slide = deck.slides.add_slide(deck.slide_layouts[6])
        title = plain(spec.get('title', '')).strip()
        if title:
            slide._element.cSld.set('name', title[:120])
        back = fill_of(spec.get('background'), theme, f'{where}.background')
        if back:
            paint(slide.background.fill, back)
        elements = listed(spec.get('elements'), f'{where}.elements')
        if not elements:
            raise ToolError(f'{where} has no elements; a slide is drawn from its elements.')
        for i, el in enumerate(elements):
            at = f'{where}.elements[{i}]'
            add_element(slide, mapping(el, at), theme, at, report, warn)
        notes = plain(spec.get('notes', '')).strip()
        if notes:
            slide.notes_slide.notes_text_frame.text = notes
            report.count('notes')
        transition(slide, spec.get('transition'), f'{where}.transition')
        report.count('slides')
        texts = [plain(e['text']).replace('\n', ' ') for e in elements if isinstance(e, dict) and e.get('text')]
        report.line(n, f'{title or (texts or ["(no text)"])[0][:80]} · {len(elements)} elements'
                       f'{"" if notes else " · no notes"}')
        report.say(title, notes, *texts)
    if not slides:
        slide = deck.slides.add_slide(deck.slide_layouts[6])
    report.parts = len(slides)
    return deck.save


def paint(fill, value):
    from pptx.dml.color import RGBColor
    from pptx.oxml.ns import qn
    if value is None:
        fill.background()
        return
    if not is_gradient(value):
        fill.solid()
        fill.fore_color.rgb = RGBColor.from_string(value[0])
        fade(fill._xPr.find(qn('a:solidFill')), value[1]) if value[1] < 1 else None
        return
    fill.gradient()
    fill.gradient_angle = -value[3] % 360
    for stop, (color, alpha) in zip(fill.gradient_stops, value[1:3]):
        stop.color.rgb = RGBColor.from_string(color)
        if alpha < 1:
            fade(stop._gs, alpha)


def fade(parent, alpha):
    from lxml import etree
    from pptx.oxml.ns import qn
    for color in parent.iter(qn('a:srgbClr')):
        etree.SubElement(color, qn('a:alpha')).set('val', str(round(alpha * 100000)))


def with_opacity(fill, opacity):
    if fill is None or opacity >= 1:
        return fill
    if is_gradient(fill):
        return ('gradient', (fill[1][0], fill[1][1] * opacity), (fill[2][0], fill[2][1] * opacity), fill[3])
    return (fill[0], fill[1] * opacity)


def outline(line, el, theme, where, default=None):
    from pptx.dml.color import RGBColor
    from pptx.util import Pt
    stroke = theme.color(el.get('stroke'), f'{where}.stroke', default)
    if not stroke:
        line.fill.background()
        return
    line.color.rgb = RGBColor.from_string(stroke[0])
    line.width = Pt(num(el.get('stroke_width'), f'{where}.stroke_width', 1.5, 0, 200))
    dash = el.get('dash')
    if dash:
        from pptx.enum.dml import MSO_LINE
        line.dash_style = MSO_LINE.DASH if dash != 'dot' else MSO_LINE.ROUND_DOT


def add_element(slide, el, theme, where, report, warn):
    from pptx.enum.shapes import MSO_SHAPE
    from pptx.util import Inches
    kind = choice(el.get('type'), f'{where}.type', ELEMENTS)
    opacity = num(el.get('opacity'), f'{where}.opacity', 1, 0, 1)
    shapes = slide.shapes
    if kind in ('line', 'polygon'):
        points = points_of(el, where)
        builder = shapes.build_freeform(round(points[0][0] * 9600), round(points[0][1] * 9600), scale=914400 / 9600)
        builder.add_line_segments([(round(x * 9600), round(y * 9600)) for x, y in points[1:]], close=kind == 'polygon')
        shape = builder.convert_to_shape()
        shape.shadow.inherit = False
        if kind == 'polygon':
            fill = fill_of(el.get('fill'), theme, f'{where}.fill', None if el.get('stroke') else theme.pick('primary', 'accent'))
            paint(shape.fill, with_opacity(fill, opacity))
            outline(shape.line, el, theme, where)
        else:
            shape.fill.background()
            outline(shape.line, el, theme, where, theme.pick('ink', 'primary'))
            if opacity < 1:
                fade(shape.line._ln, opacity)
            if el.get('arrow'):
                from lxml import etree
                from pptx.oxml.ns import qn
                etree.SubElement(shape.line._ln, qn('a:tailEnd')).set('type', 'triangle')
        return
    x, y, w, h = box_of(el, where, theme, 16)
    if not w or not h:
        raise ToolError(f'{where}: w and h must be above 0.')
    if kind in ('text', 'chart', 'table') and (x < -.01 or y < -.01 or x + w > SLIDE_W + .02 or y + h > SLIDE_H + .02):
        warn(f'{where} ({kind}) runs off the slide, which is {SLIDE_W} x {SLIDE_H} in.')
    box = (Inches(x), Inches(y), Inches(w), Inches(h))
    if kind == 'chart':
        add_chart(shapes, el.get('chart'), theme, f'{where}.chart', box)
        report.count('charts')
        return
    if kind == 'table':
        add_table(shapes, el, theme, where, box, warn)
        report.count('tables')
        report.say(*(plain(c) for row in el.get('rows') or [] if isinstance(row, list) for c in row))
        return
    if kind == 'text':
        shape = shapes.add_textbox(*box)
    else:
        shape = shapes.add_shape({'rect': MSO_SHAPE.RECTANGLE, 'round_rect': MSO_SHAPE.ROUNDED_RECTANGLE,
                                  'ellipse': MSO_SHAPE.OVAL}[kind], *box)
        if not el.get('shadow'):
            shape.shadow.inherit = False
        if kind == 'round_rect':
            radius = num(el.get('radius'), f'{where}.radius', min(w, h) * .12, 0, 20)
            shape.adjustments[0] = min(.5, radius / min(w, h))
        paint(shape.fill, with_opacity(fill_of(el.get('fill'), theme, f'{where}.fill'), opacity))
        outline(shape.line, el, theme, where)
    shape.rotation = num(el.get('rotate'), f'{where}.rotate', 0, -360, 360)
    if el.get('text') not in (None, '', []):
        size = num(el.get('size'), f'{where}.size', 16, 4, 400)
        spacing = num(el.get('line_spacing'), f'{where}.line_spacing', 1.0, .6, 3)
        write_text(shape.text_frame, el, theme, where, size, spacing, kind)
        need = text_height(el['text'], w * 72, size, theme, el.get('font'), el.get('bold'), 1.2 * spacing)
        if need > h * 72 * 1.06 + 2:
            warn(f'{where}: the text needs about {need / 72:.2f} in of height but its box is {h:g} in.')
        if size < 10:
            warn(f'{where}: {size:g} pt is too small to read on a slide.')


def write_text(frame, el, theme, where, size, spacing, kind):
    from pptx.dml.color import RGBColor
    from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
    from pptx.util import Pt
    frame.word_wrap = True
    frame.margin_left = frame.margin_right = frame.margin_top = frame.margin_bottom = 0
    boxed = kind != 'text'
    frame.vertical_anchor = {'top': MSO_ANCHOR.TOP, 'middle': MSO_ANCHOR.MIDDLE, 'bottom': MSO_ANCHOR.BOTTOM}[
        choice(el.get('valign'), f'{where}.valign', ('top', 'middle', 'bottom'), 'middle' if boxed else 'top')]
    align = {'left': PP_ALIGN.LEFT, 'center': PP_ALIGN.CENTER, 'right': PP_ALIGN.RIGHT}[
        choice(el.get('align'), f'{where}.align', ('left', 'center', 'right'), 'center' if boxed else 'left')]
    base = theme.color(el.get('color'), f'{where}.color', theme.pick('ink', 'text'))
    for n, line in enumerate(runs_of(el.get('text'), f'{where}.text')):
        paragraph = frame.paragraphs[0] if n == 0 else frame.add_paragraph()
        paragraph.alignment = align
        paragraph.line_spacing = spacing
        for run in line:
            piece = paragraph.add_run()
            piece.text = run['text']
            font = piece.font
            font.name = theme.face(run.get('font', el.get('font')))
            font.size = Pt(num(run.get('size'), f'{where}.size', size, 4, 400))
            font.bold = bool(run.get('bold', el.get('bold')))
            font.italic = bool(run.get('italic', el.get('italic')))
            font.color.rgb = RGBColor.from_string((theme.color(run.get('color'), f'{where}.color') or base)[0])


def add_chart(shapes, spec, theme, where, box):
    from pptx.chart.data import CategoryChartData
    from pptx.dml.color import RGBColor
    from pptx.enum.chart import XL_CHART_TYPE as T, XL_LEGEND_POSITION
    from pptx.util import Pt
    kind, categories, series, colors, spec = chart_data(spec, theme, where)
    data = CategoryChartData()
    data.categories = categories
    for name, values, _ in series[:1] if kind in ('pie', 'doughnut') else series:
        data.add_series(name, values)
    chart = shapes.add_chart({
        'column': T.COLUMN_CLUSTERED, 'stacked_column': T.COLUMN_STACKED, 'bar': T.BAR_CLUSTERED, 'stacked_bar': T.BAR_STACKED,
        'line': T.LINE_MARKERS, 'area': T.AREA, 'stacked_area': T.AREA_STACKED, 'pie': T.PIE, 'doughnut': T.DOUGHNUT}[kind], *box, data).chart
    ink = RGBColor.from_string(theme.color(spec.get('text_color'), f'{where}.text_color', theme.pick('ink', 'text'))[0])
    chart.font.name = theme.body
    chart.font.size = Pt(num(spec.get('text_size'), f'{where}.text_size', 12, 6, 60))
    chart.font.color.rgb = ink
    chart.has_title = bool(spec.get('title'))
    if chart.has_title:
        chart.chart_title.text_frame.text = clean(spec['title'])
    round_chart = kind in ('pie', 'doughnut')
    chart.has_legend = bool(spec.get('legend', round_chart or len(series) > 1))
    if chart.has_legend:
        chart.legend.position = XL_LEGEND_POSITION.RIGHT if round_chart else XL_LEGEND_POSITION.BOTTOM
        chart.legend.include_in_layout = False
    plot = chart.plots[0]
    pattern = clean(spec.get('format') or '#,##0')
    if spec.get('labels'):
        plot.has_data_labels = True
        labels = plot.data_labels
        labels.number_format, labels.number_format_is_linked = ('0%' if round_chart else pattern), False
        labels.show_percentage, labels.show_value = round_chart, not round_chart
        labels.font.size = chart.font.size
        labels.font.color.rgb = RGBColor(255, 255, 255) if round_chart or kind.startswith('stacked') else ink
    if round_chart:
        for i in range(len(categories)):
            fill = plot.series[0].points[i].format.fill
            fill.solid()
            fill.fore_color.rgb = RGBColor.from_string(colors[i] if i < len(colors) else theme.series(i))
        return
    if 'column' in kind or 'bar' in kind:
        plot.gap_width = 55
        plot.overlap = 100 if kind.startswith('stacked') else -8
    for item, (_, values, color) in zip(plot.series, series):
        if kind == 'line':
            item.format.line.color.rgb = RGBColor.from_string(color)
            item.format.line.width = Pt(3)
            item.smooth = False
            item.marker.format.fill.solid()
            item.marker.format.fill.fore_color.rgb = RGBColor.from_string(color)
        else:
            item.format.fill.solid()
            item.format.fill.fore_color.rgb = RGBColor.from_string(color)
            if len(series) == 1 and len(colors) == len(values):
                for i, each in enumerate(colors):
                    fill = item.points[i].format.fill
                    fill.solid()
                    fill.fore_color.rgb = RGBColor.from_string(each)
    axis = chart.value_axis
    axis.has_major_gridlines = not spec.get('hide_grid')
    if axis.has_major_gridlines:
        axis.major_gridlines.format.line.color.rgb = ink
        fade(axis.major_gridlines.format.line._ln, .16)
    axis.tick_labels.number_format, axis.tick_labels.number_format_is_linked = pattern, False
    axis.format.line.fill.background()
    chart.category_axis.format.line.color.rgb = ink
    chart.category_axis.has_major_gridlines = False
    if 'bar' in kind:
        chart.category_axis.reverse_order = True


def table_rows(el, where):
    rows = [listed(r, f'{where}.rows[{i}]', 30) for i, r in enumerate(listed(el.get('rows'), f'{where}.rows', 200))]
    if not rows or not rows[0]:
        raise ToolError(f'{where}.rows is empty.')
    for i, row in enumerate(rows):
        if len(row) != len(rows[0]):
            raise ToolError(f'{where}.rows[{i}] has {len(row)} cells; the header has {len(rows[0])}.')
    widths = [num(v, f'{where}.widths[{i}]', low=.01) for i, v in enumerate(listed(el.get('widths'), f'{where}.widths', 30))]
    if widths and len(widths) != len(rows[0]):
        raise ToolError(f'{where}.widths has {len(widths)} values for {len(rows[0])} columns.')
    return rows, widths or [1] * len(rows[0])


def numeric(value):
    return bool(re.fullmatch(r'\s*[-+−]?\s*(?:€|EUR|\$)?\s*[-+−]?[\d.,]+\s*(?:%|[a-zA-Z€]{1,4})?\s*', plain(value)))


def add_table(shapes, el, theme, where, box, warn):
    from pptx.util import Emu
    rows, widths = table_rows(el, where)
    frame = shapes.add_table(len(rows), len(rows[0]), *box)
    table = frame.table
    table.horz_banding = table.first_row = False
    for i, wide in enumerate(widths):
        table.columns[i].width = Emu(round(box[2] * wide / sum(widths)))
    size = num(el.get('size'), f'{where}.size', 14, 5, 80)
    header = fill_of(el.get('header_fill'), theme, f'{where}.header_fill', theme.pick('primary'))
    header_ink = el.get('header_color') or ('#FFFFFF' if header and not is_gradient(header) and luminance(header[0]) < 150 else None)
    stripe = fill_of(el.get('stripe'), theme, f'{where}.stripe')
    need = 0
    for r, row in enumerate(rows):
        table.rows[r].height = Emu(round(box[3] / len(rows)))
        tall = 0
        for c, value in enumerate(row):
            cell = table.cell(r, c)
            cell.margin_left = cell.margin_right = Emu(91440)
            cell.margin_top = cell.margin_bottom = Emu(36000)
            paint(cell.fill, header if r == 0 else stripe if r % 2 == 0 else fill_of(el.get('fill'), theme, f'{where}.fill'))
            bold = r == 0 or (el.get('total_row') and r == len(rows) - 1)
            style = {**el, 'text': value if value is not None else '', 'bold': bold, 'valign': 'middle',
                     'align': 'right' if c and numeric(rows[min(r, 1) if r == 0 and len(rows) > 1 else r][c]) else 'left',
                     'color': header_ink if r == 0 else el.get('color')}
            write_text(cell.text_frame, style, theme, where, size, 1, 'text')
            cell.vertical_anchor = cell.text_frame.vertical_anchor
            cell.margin_left = cell.margin_right = Emu(91440)
            cell.margin_top = cell.margin_bottom = Emu(36000)
            tall = max(tall, text_height(value, box[2] / 12700 * widths[c] / sum(widths) - 14.4, size, theme, None, bold) + 6)
        need += max(tall, box[3] / 12700 / len(rows))
    if need > box[3] / 12700 * 1.06:
        warn(f'{where}: the table needs about {need / 72:.2f} in of height but got {box[3] / 914400:.2f} in.')


def transition(slide, value, where):
    if value in (None, '', 'none'):
        return
    from lxml import etree
    kind = choice(value, where, ('fade', 'push', 'wipe', 'cover'))
    ns = 'http://schemas.openxmlformats.org/presentationml/2006/main'
    tag = etree.Element(f'{{{ns}}}transition', spd='med')
    etree.SubElement(tag, f'{{{ns}}}{kind}')
    after = slide._element.find(f'{{{ns}}}clrMapOvr')
    if after is None:
        after = slide._element.cSld
    after.addnext(tag)


# ---- Word -------------------------------------------------------------------

BLOCKS = ('cover', 'contents', 'heading', 'paragraph', 'bullets', 'numbered', 'quote', 'callout', 'figures',
          'table', 'chart', 'drawing', 'columns', 'page_break', 'spacer')


def build_docx(calls, theme, report):
    from docx import Document
    from docx.enum.section import WD_SECTION
    from docx.oxml.ns import qn
    from docx.shared import Inches, Pt, RGBColor
    blocks, touched, page = [], [], {}
    for call in calls:
        page.update(mapping(call.get('page'), 'page'))
        if call.get('blocks') or call.get('action') == 'delete' or not call.get('page'):
            touched = splice(blocks, call, 'blocks', 'block')
    doc = Document()
    section = doc.sections[0]
    section.page_width, section.page_height = Inches(PAGE_W), Inches(PAGE_H)
    margin = num(page.get('margin'), 'page.margin', .9, .3, 2.5)
    section.left_margin = section.right_margin = Inches(margin)
    section.top_margin, section.bottom_margin = Inches(max(.8, margin)), Inches(max(.8, margin))
    ink = theme.pick('ink', 'text')
    size = num(page.get('size'), 'page.size', 10.5, 7, 16)

    def face(style, name, points, color, bold=None):
        style.font.name = name
        style.element.get_or_add_rPr().get_or_add_rFonts().set(qn('w:eastAsia'), name)
        for attribute in ('w:asciiTheme', 'w:hAnsiTheme', 'w:eastAsiaTheme', 'w:cstheme'):
            style.element.rPr.rFonts.attrib.pop(qn(attribute), None)
        style.font.size = Pt(points)
        style.font.color.rgb = RGBColor.from_string(color)
        if bold is not None:
            style.font.bold = bold

    face(doc.styles['Normal'], theme.body, size, ink)
    doc.styles['Normal'].paragraph_format.line_spacing = 1.2
    doc.styles['Normal'].paragraph_format.space_after = Pt(7)
    for level, points in ((1, 24), (2, 15), (3, 12)):
        style = doc.styles[f'Heading {level}']
        face(style, theme.heading, points, theme.pick('primary', 'ink') if level < 3 else theme.pick('accent', 'primary'), True)
        style.paragraph_format.space_before = Pt(18 if level == 1 else 12)
        style.paragraph_format.space_after = Pt(6)
        style.paragraph_format.keep_with_next = True
    face(doc.styles['Title'], theme.heading, 40, theme.pick('primary', 'ink'), True)
    border = doc.styles['Title'].element.pPr.find(qn('w:pBdr'))
    if border is not None:
        doc.styles['Title'].element.pPr.remove(border)

    headings = [(i, plain(b.get('text', '')), int(num(b.get('level'), 'level', 1, 1, 3)))
                for i, b in enumerate(blocks) if isinstance(b, dict) and b.get('type') == 'heading']
    writer = WordWriter(doc, theme, report, PAGE_W - 2 * margin, headings)
    for i, block in enumerate(blocks):
        block = mapping(block, f'blocks[{i}]')
        writer.warn = report.warner(i in touched)
        before = len(report.text)
        writer.add(doc, block, f'blocks[{i}]', i)
        said = ' '.join(report.text[before:]).replace('\n', ' ')
        report.line(i, f'{block.get("type")}{": " + said[:90] if said else ""}')
    covered = bool(blocks) and blocks[0].get('type') == 'cover'
    section.different_first_page_header_footer = covered
    for part, text in ((section.header, page.get('header')), (section.footer, page.get('footer'))):
        paragraph = part.paragraphs[0]
        if text:
            report.say(plain(text))
            writer.runs(paragraph, text, {'size': 8.5, 'color': page.get('color')}, 'page')
        if part is not section.header and page.get('page_numbers', True):
            paragraph.add_run('   ' if text else '')
            field(paragraph, 'PAGE', theme)
    report.parts = len(blocks)
    return doc.save


def field(paragraph, code, theme):
    from docx.oxml import OxmlElement
    from docx.oxml.ns import qn
    from docx.shared import Pt
    run = paragraph.add_run()
    run.font.size = Pt(8.5)
    run.font.bold = True
    for kind in ('begin', None, 'separate', 'text', 'end'):
        if kind is None:
            part = OxmlElement('w:instrText')
            part.set(qn('xml:space'), 'preserve')
            part.text = f' {code} '
        elif kind == 'text':
            part = OxmlElement('w:t')
            part.text = '1'
        else:
            part = OxmlElement('w:fldChar')
            part.set(qn('w:fldCharType'), kind)
        run._r.append(part)


class WordWriter:
    def __init__(self, doc, theme, report, width, headings):
        self.doc, self.theme, self.report, self.width, self.headings = doc, theme, report, width, headings
        self.warn = report.warner(False)
        self.marks = 100

    def runs(self, paragraph, value, style, where):
        from docx.shared import Pt, RGBColor
        base = self.theme.color(style.get('color'), f'{where}.color')
        for n, line in enumerate(runs_of(value, f'{where}.text')):
            if n:
                paragraph.add_run().add_break()
            for run in line:
                piece = paragraph.add_run(run['text'])
                color = self.theme.color(run.get('color'), f'{where}.color') or base
                if color:
                    piece.font.color.rgb = RGBColor.from_string(color[0])
                points = run.get('size', style.get('size'))
                if points is not None:
                    piece.font.size = Pt(num(points, f'{where}.size', low=4, high=200))
                if run.get('font', style.get('font')):
                    piece.font.name = self.theme.face(run.get('font', style.get('font')))
                if run.get('bold', style.get('bold')) is not None:
                    piece.font.bold = bool(run.get('bold', style.get('bold')))
                if run.get('italic', style.get('italic')):
                    piece.font.italic = True

    def align(self, paragraph, value, where, default='left'):
        from docx.enum.text import WD_ALIGN_PARAGRAPH as A
        paragraph.alignment = {'left': A.LEFT, 'center': A.CENTER, 'right': A.RIGHT, 'justify': A.JUSTIFY}[
            choice(value, f'{where}.align', ('left', 'center', 'right', 'justify'), default)]

    def shade(self, cell, color):
        from docx.oxml import OxmlElement
        from docx.oxml.ns import qn
        tag = OxmlElement('w:shd')
        tag.set(qn('w:val'), 'clear')
        tag.set(qn('w:color'), 'auto')
        tag.set(qn('w:fill'), color)
        cell._tc.get_or_add_tcPr().append(tag)

    def grid(self, parent, rows, columns, widths=None, borders=None, pad=80):
        """A fixed table with no borders but the ones asked for."""
        from docx.enum.table import WD_TABLE_ALIGNMENT
        from docx.oxml import OxmlElement
        from docx.oxml.ns import qn
        from docx.shared import Inches
        table = parent.add_table(rows, columns) if parent is self.doc else parent.add_table(rows, columns)
        table.autofit = False
        table.alignment = WD_TABLE_ALIGNMENT.CENTER
        total = self.width if parent is self.doc else self.inner
        widths = widths or [1] * columns
        for c, wide in enumerate(widths):
            for cell in table.columns[c].cells:
                cell.width = Inches(total * wide / sum(widths))
        properties = table._tbl.tblPr
        edge = OxmlElement('w:tblBorders')
        for side in ('top', 'left', 'bottom', 'right', 'insideH', 'insideV'):
            tag = OxmlElement(f'w:{side}')
            color = (borders or {}).get(side)
            tag.set(qn('w:val'), 'single' if color else 'nil')
            if color:
                tag.set(qn('w:sz'), '6')
                tag.set(qn('w:color'), color)
            edge.append(tag)
        properties.append(edge)
        cells = OxmlElement('w:tblCellMar')
        for side in ('top', 'left', 'bottom', 'right'):
            tag = OxmlElement(f'w:{side}')
            tag.set(qn('w:w'), str(pad if side in ('top', 'bottom') else pad * 2))
            tag.set(qn('w:type'), 'dxa')
            cells.append(tag)
        properties.append(cells)
        for row in table.rows:
            row._tr.get_or_add_trPr().append(OxmlElement('w:cantSplit'))
        return table

    def after(self, parent, points=8):
        """A table needs a paragraph after it; this one is only spacing."""
        from docx.shared import Pt
        gap = parent.add_paragraph()
        gap.paragraph_format.space_after = Pt(0)
        gap.paragraph_format.line_spacing = Pt(points)
        gap.add_run().font.size = Pt(1)

    def picture(self, parent, data, width, caption, where):
        from docx.shared import Inches, Pt
        paragraph = parent.add_paragraph()
        self.align(paragraph, 'center', where)
        paragraph.paragraph_format.keep_with_next = bool(caption)
        paragraph.paragraph_format.space_after = Pt(3 if caption else 10)
        paragraph.add_run().add_picture(io.BytesIO(data), width=Inches(width))
        self.caption(parent, caption, where)
        return paragraph

    def caption(self, parent, caption, where):
        if caption:
            from docx.shared import Pt
            line = parent.add_paragraph()
            self.align(line, 'center', where)
            line.paragraph_format.space_after = Pt(12)
            self.runs(line, caption, {'size': 8.5, 'italic': True, 'color': self.theme.pick('muted', 'ink')}, where)
            self.report.say(plain(caption))

    def add(self, parent, block, where, index=None):
        from docx.shared import Inches, Pt, RGBColor
        kind = choice(block.get('type'), f'{where}.type', BLOCKS)
        theme, report = self.theme, self.report
        nested = parent is not self.doc
        if nested and kind in ('cover', 'contents', 'columns', 'page_break'):
            raise ToolError(f'{where}: a {kind} block can\'t go inside columns.')
        room = self.inner if nested else self.width
        if kind in ('heading', 'paragraph', 'quote', 'callout') and not plain(block.get('text', '')).strip():
            raise ToolError(f'{where}.text is empty.')
        if kind == 'cover':
            if index:
                raise ToolError(f'{where}: the cover must be the first block (index 0).')
            self.cover(block, where)
        elif kind == 'contents':
            if block.get('title'):
                self.runs(parent.add_paragraph(), block['title'], {'size': 24, 'bold': True, 'font': 'heading', 'color': theme.pick('primary', 'ink')}, where)
            for at, text, level in self.headings:
                if level < 3:
                    self.link(text, f'part{at}', level)
            self.after(parent)
        elif kind == 'heading':
            level = int(num(block.get('level'), f'{where}.level', 1, 1, 3))
            paragraph = parent.add_paragraph(style=f'Heading {level}')
            self.runs(paragraph, block['text'], {'color': block.get('color')}, where)
            if index is not None:
                self.mark(paragraph, f'part{index}')
            report.say(plain(block['text']))
            report.count('headings')
        elif kind == 'paragraph':
            paragraph = parent.add_paragraph()
            self.align(paragraph, block.get('align'), where)
            self.runs(paragraph, block['text'], block, where)
            report.say(plain(block['text']))
        elif kind in ('bullets', 'numbered'):
            items = listed(block.get('items'), f'{where}.items', 80)
            if not items:
                raise ToolError(f'{where}.items is empty.')
            for n, item in enumerate(items):
                paragraph = parent.add_paragraph(style='List Bullet' if kind == 'bullets' else None)
                paragraph.paragraph_format.space_after = Pt(3)
                if kind == 'numbered':
                    paragraph.paragraph_format.left_indent = Inches(.3)
                    paragraph.paragraph_format.first_line_indent = Inches(-.3)
                    paragraph.paragraph_format.tab_stops.add_tab_stop(Inches(.3))
                    self.runs(paragraph, f'{n + 1}.\t', {'bold': True, 'color': theme.pick('accent', 'primary', 'ink')}, where)
                self.runs(paragraph, item, {}, where)
                report.say(plain(item))
        elif kind == 'quote':
            table = self.grid(parent, 1, 1, borders={'left': theme.pick('accent', 'primary')}, pad=120)
            paragraph = table.cell(0, 0).paragraphs[0]
            self.runs(paragraph, block['text'], {'size': block.get('size', 15), 'italic': True, 'font': 'heading', 'color': block.get('color', theme.pick('primary', 'ink'))}, where)
            if block.get('by'):
                self.runs(table.cell(0, 0).add_paragraph(), block['by'], {'size': 9, 'bold': True}, where)
            report.say(plain(block['text']), plain(block.get('by', '')))
            self.after(parent)
        elif kind == 'callout':
            fill = theme.color(block.get('fill'), f'{where}.fill', theme.pick('surface', 'background', default='EEF2F7'))
            table = self.grid(parent, 1, 1, borders={'left': theme.color(block.get('accent'), f'{where}.accent', theme.pick('accent', 'primary'))[0]}, pad=140)
            cell = table.cell(0, 0)
            self.shade(cell, fill[0])
            color = block.get('color') or ('#FFFFFF' if luminance(fill[0]) < 120 else None)
            paragraph = cell.paragraphs[0]
            if block.get('title'):
                self.runs(paragraph, block['title'], {'size': 12, 'bold': True, 'font': 'heading', 'color': color}, where)
                paragraph = cell.add_paragraph()
            paragraph.paragraph_format.space_after = Pt(0)
            self.runs(paragraph, block['text'], {'color': color}, where)
            report.say(plain(block.get('title', '')), plain(block['text']))
            self.after(parent)
        elif kind == 'figures':
            items = [mapping(item, f'{where}.items[{i}]') for i, item in enumerate(listed(block.get('items'), f'{where}.items', 6))]
            if not items:
                raise ToolError(f'{where}.items is empty.')
            table = self.grid(parent, 1, len(items), pad=120)
            fill = theme.color(block.get('fill'), f'{where}.fill', theme.pick('primary'))
            for i, item in enumerate(items):
                cell = table.cell(0, i)
                each = theme.color(item.get('fill'), f'{where}.items[{i}].fill') or fill
                self.shade(cell, each[0])
                light = '#FFFFFF' if luminance(each[0]) < 140 else theme.pick('ink')
                value = cell.paragraphs[0]
                value.paragraph_format.space_after = Pt(0)
                self.runs(value, item.get('value', ''), {'size': block.get('size', 22), 'bold': True, 'font': 'heading', 'color': item.get('color', light)}, where)
                label = cell.add_paragraph()
                label.paragraph_format.space_after = Pt(0)
                self.runs(label, item.get('label', ''), {'size': 8.5, 'color': light}, where)
                report.say(plain(item.get('value', '')), plain(item.get('label', '')))
            self.after(parent)
        elif kind == 'table':
            self.table(parent, block, where)
        elif kind == 'chart':
            width = min(num(block.get('width'), f'{where}.width', room, 1, 14), room)
            height = num(block.get('height'), f'{where}.height', 2.8, .8, 8)
            self.picture(parent, chart_picture(block.get('chart'), theme, f'{where}.chart', width, height), width, block.get('caption'), where)
            report.count('charts')
        elif kind == 'drawing':
            data, width, _ = draw_elements({'width': room, **block}, theme, where, self.warn)
            if block.get('full_bleed') and not nested:
                from docx.shared import Emu
                paragraph = self.picture(parent, data, PAGE_W, block.get('caption'), where)
                side = Inches((PAGE_W - self.width) / 2)
                paragraph.paragraph_format.left_indent = paragraph.paragraph_format.right_indent = Emu(-side)
            else:
                self.picture(parent, data, min(width, room), block.get('caption'), where)
            report.say(*(plain(e['text']) for e in block.get('elements') or [] if isinstance(e, dict) and e.get('text')))
            report.count('drawings')
        elif kind == 'columns':
            columns = listed(block.get('columns'), f'{where}.columns', 3)
            if len(columns) < 2:
                raise ToolError(f'{where}.columns needs two or three lists of blocks.')
            widths = [num(v, f'{where}.widths', low=.1) for v in listed(block.get('widths'), f'{where}.widths', 3)] or [1] * len(columns)
            if len(widths) != len(columns):
                raise ToolError(f'{where}.widths must have one value per column.')
            table = self.grid(parent, 1, len(columns), widths, pad=60)
            for c, items in enumerate(columns):
                cell = table.cell(0, c)
                self.inner = self.width * widths[c] / sum(widths) - .2
                if isinstance(items, dict):
                    items = items.get('blocks')
                for n, item in enumerate(listed(items, f'{where}.columns[{c}]', 30)):
                    self.add(cell, mapping(item, f'{where}.columns[{c}][{n}]'), f'{where}.columns[{c}][{n}]')
                first = cell.paragraphs[0]
                if not first.text and len(cell._tc) > 2:
                    first._p.getparent().remove(first._p)
                if cell._tc[-1].tag.endswith('}tbl'):
                    cell.add_paragraph()
            self.after(parent)
        elif kind == 'page_break':
            parent.add_page_break()
        else:
            self.after(parent, num(block.get('height'), f'{where}.height', .2, .02, 9) * 72)

    inner = 3.0

    def cover(self, block, where):
        from docx.enum.text import WD_BREAK
        from docx.shared import Inches, Pt
        data, _, _ = draw_elements({**block, 'width': PAGE_W, 'height': PAGE_H}, self.theme, where, self.warn, 150)
        paragraph = self.doc.add_paragraph()
        paragraph.paragraph_format.space_after = Pt(0)
        inline = paragraph.add_run().add_picture(io.BytesIO(data), width=Inches(PAGE_W), height=Inches(PAGE_H))._inline
        float_behind(inline)
        top = num(block.get('title_top'), f'{where}.title_top', 3.2, .5, 10)
        paragraph.paragraph_format.space_before = Pt(max(0, (top - 1.1) * 72))
        for text, style in ((block.get('title'), {'size': block.get('title_size', 44), 'bold': True, 'font': 'heading', 'color': block.get('color')}),
                            (block.get('subtitle'), {'size': 17, 'color': block.get('color')}),
                            (block.get('line'), {'size': 11, 'color': block.get('color')})):
            if text:
                line = self.doc.add_paragraph(style='Title' if style['size'] != 17 and style['size'] != 11 else None)
                line.paragraph_format.line_spacing = 1.0
                line.paragraph_format.space_after = Pt(12)
                self.runs(line, text, style, where)
                self.report.say(plain(text))
        self.report.say(*(plain(e['text']) for e in block.get('elements') or [] if isinstance(e, dict) and e.get('text')))
        self.doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)

    def table(self, parent, block, where):
        from docx.shared import Pt
        rows, widths = table_rows(block, where)
        theme = self.theme
        header = theme.color(block.get('header_fill'), f'{where}.header_fill', theme.pick('primary'))
        stripe = theme.color(block.get('stripe'), f'{where}.stripe')
        rule = theme.color(block.get('rule'), f'{where}.rule', theme.pick('rule', 'surface', default='D5DAE3'))[0]
        table = self.grid(parent, len(rows), len(rows[0]), widths, {'insideH': rule, 'bottom': header[0] if header else rule}, 50)
        for r, row in enumerate(rows):
            total = block.get('total_row') and r == len(rows) - 1
            for c, value in enumerate(row):
                cell = table.cell(r, c)
                paragraph = cell.paragraphs[0]
                paragraph.paragraph_format.space_after = Pt(0)
                if r < len(rows) - 1:
                    paragraph.paragraph_format.keep_with_next = len(rows) < 24
                self.align(paragraph, 'right' if c and numeric(rows[min(r + 1, len(rows) - 1) if r == 0 else r][c]) else 'left', where)
                color = ('#FFFFFF' if header and luminance(header[0]) < 150 else None) if r == 0 else block.get('color')
                self.runs(paragraph, '' if value is None else value, {'size': block.get('size', 9.5), 'bold': True if r == 0 or total else None, 'color': color}, where)
                if r == 0 and header:
                    self.shade(cell, header[0])
                elif stripe and r % 2 == 0:
                    self.shade(cell, stripe[0])
                self.report.say(plain(value) if value is not None else '')
        self.report.count('tables')
        self.after(parent, 6 if block.get('caption') else 10)
        self.caption(parent, block.get('caption'), where)

    def mark(self, paragraph, name):
        from docx.oxml import OxmlElement
        from docx.oxml.ns import qn
        self.marks += 1
        for tag in ('w:bookmarkStart', 'w:bookmarkEnd'):
            part = OxmlElement(tag)
            part.set(qn('w:id'), str(self.marks))
            if tag.endswith('Start'):
                part.set(qn('w:name'), name)
                paragraph._p.insert(1 if paragraph._p.pPr is not None else 0, part)
            else:
                paragraph._p.append(part)

    def link(self, text, target, level):
        from docx.oxml import OxmlElement
        from docx.oxml.ns import qn
        from docx.shared import Inches, Pt
        paragraph = self.doc.add_paragraph()
        paragraph.paragraph_format.space_after = Pt(4 if level == 1 else 2)
        paragraph.paragraph_format.left_indent = Inches(0 if level == 1 else .3)
        self.runs(paragraph, text, {'bold': level == 1, 'size': 12 if level == 1 else 10}, 'contents')
        tag = OxmlElement('w:hyperlink')
        tag.set(qn('w:anchor'), target)
        for run in list(paragraph.runs):
            tag.append(run._r)
        paragraph._p.append(tag)


def float_behind(inline):
    """Turns an inline picture into one that fills the page behind its text."""
    from docx.oxml import parse_xml
    from docx.oxml.ns import nsdecls, qn
    anchor = parse_xml(
        f'<wp:anchor {nsdecls("wp", "a", "pic", "r")} distT="0" distB="0" distL="0" distR="0" simplePos="0" '
        'relativeHeight="0" behindDoc="1" locked="0" layoutInCell="1" allowOverlap="1"><wp:simplePos x="0" y="0"/>'
        '<wp:positionH relativeFrom="page"><wp:posOffset>0</wp:posOffset></wp:positionH>'
        '<wp:positionV relativeFrom="page"><wp:posOffset>0</wp:posOffset></wp:positionV>'
        '<wp:extent cx="0" cy="0"/><wp:wrapNone/></wp:anchor>')
    anchor.find(qn('wp:extent')).attrib.update(inline.find(qn('wp:extent')).attrib)
    for tag in ('wp:docPr', 'wp:cNvGraphicFramePr', 'a:graphic'):
        part = inline.find(qn(tag))
        if part is not None:
            anchor.append(part)
    inline.getparent().replace(inline, anchor)


# ---- Excel --------------------------------------------------------------------


def build_xlsx(calls, theme, report):
    from xlsxwriter.utility import xl_cell_to_rowcol, xl_col_to_name, xl_rowcol_to_cell
    sheets, order, touched = {}, [], None

    def cell_at(text, where):
        match = re.fullmatch(r'\$?([A-Za-z]{1,2})\$?([1-9]\d{0,4})', str(text).strip())
        if not match:
            raise ToolError(f'{where} must be a cell such as B2, not {json.dumps(text)[:40]}.')
        return xl_cell_to_rowcol(f'{match.group(1).upper()}{match.group(2)}')

    def range_at(text, where):
        parts = str(text).strip().split(':')
        if len(parts) > 2:
            raise ToolError(f'{where} must be a range such as A1:D8.')
        first = cell_at(parts[0], where)
        last = cell_at(parts[-1], where)
        top, bottom = sorted((first[0], last[0]))
        left, right = sorted((first[1], last[1]))
        if (bottom - top + 1) * (right - left + 1) > 20000:
            raise ToolError(f'{where} covers too many cells.')
        return top, left, bottom, right

    for call in calls:
        name = clean(call.get('sheet', '')).strip()
        if not name or len(name) > 31 or re.search(r"[\[\]:*?/\\]|^'|'$", name):
            raise ToolError('sheet must be a name of 1 to 31 characters without [ ] : * ? / \\')
        key = next((k for k in order if k.lower() == name.lower()), name)
        if call.get('action') == 'delete':
            if key not in sheets:
                raise ToolError(f'There is no sheet "{name}".')
            del sheets[key]
            order.remove(key)
            continue
        if key not in sheets:
            sheets[key] = {'cells': {}, 'styles': {}, 'merges': [], 'charts': [], 'pictures': [], 'rules': [], 'options': {}}
            order.append(key)
        if call.get('action') == 'replace':
            sheets[key] = {'cells': {}, 'styles': {}, 'merges': [], 'charts': [], 'pictures': [], 'rules': [], 'options': {}}
        touched, sheet = key, sheets[key]
        for option, value in mapping(call.get('options'), 'options').items():
            if option in ('widths', 'heights'):
                sheet['options'].setdefault(option, {}).update(pairs(value, f'options.{option}'))
            elif option == 'position':
                spot = int(num(value, 'options.position', low=0, high=100))
                order.remove(key)
                order.insert(min(spot, len(order)), key)
            else:
                sheet['options'][option] = value
        for i, block in enumerate(listed(call.get('cells'), 'cells')):
            block = mapping(block, f'cells[{i}]')
            row, column = cell_at(block.get('at'), f'cells[{i}].at')
            style = mapping(block.get('style'), f'cells[{i}].style')
            for r, values in enumerate(listed(block.get('rows'), f'cells[{i}].rows', 2000)):
                for c, value in enumerate(listed(values, f'cells[{i}].rows[{r}]', 200)):
                    if isinstance(value, (dict, list)):
                        raise ToolError(f'cells[{i}].rows[{r}][{c}] must be text, a number or a formula.')
                    if isinstance(value, str) and re.fullmatch(r'-?(?:0|[1-9]\d{0,14})(?:\.\d+)?', value):
                        value = float(value) if '.' in value else int(value)
                    if value not in (None, ''):
                        sheet['cells'][row + r, column + c] = value
                    if style:
                        sheet['styles'].setdefault((row + r, column + c), {}).update(style)
        for i, block in enumerate(listed(call.get('merges'), 'merges')):
            block = mapping(block, f'merges[{i}]')
            area = range_at(block.get('range'), f'merges[{i}].range')
            if any(not (area[2] < m[0] or area[0] > m[2] or area[3] < m[1] or area[1] > m[3]) and area != m[:4] for m in sheet['merges']):
                raise ToolError(f'merges[{i}].range overlaps an earlier merge on this sheet.')
            sheet['merges'] = [m for m in sheet['merges'] if m[:4] != area]
            sheet['merges'].append((*area, block.get('value', ''), mapping(block.get('style'), f'merges[{i}].style')))
        for i, block in enumerate(listed(call.get('formats'), 'formats')):
            block = mapping(block, f'formats[{i}]')
            top, left, bottom, right = range_at(block.get('range'), f'formats[{i}].range')
            for r in range(top, bottom + 1):
                for c in range(left, right + 1):
                    sheet['styles'].setdefault((r, c), {}).update(mapping(block.get('style'), f'formats[{i}].style'))
        for name_, where in (('charts', 'charts'), ('pictures', 'pictures'), ('rules', 'rules')):
            items = [mapping(b, f'{where}[{i}]') for i, b in enumerate(listed(call.get(name_), where, 40))]
            if name_ != 'rules':
                spots = {str(b.get('at')).upper() for b in items}
                sheet[name_] = [b for b in sheet[name_] if str(b.get('at')).upper() not in spots]
            sheet[name_].extend(items)

    import xlsxwriter

    def save(path):
        book = xlsxwriter.Workbook(str(path))
        formats = {}

        def style_of(style, where):
            key = json.dumps(style, sort_keys=True)
            if key in formats:
                return formats[key]
            spec = {'font_name': theme.face(style.get('font')), 'font_size': num(style.get('size'), f'{where}.size', 11, 4, 120),
                    'font_color': '#' + (theme.color(style.get('color'), f'{where}.color', theme.pick('ink', 'text')) or ('000000',))[0],
                    'valign': {'top': 'top', 'middle': 'vcenter', 'bottom': 'bottom'}[
                        choice(style.get('valign'), f'{where}.valign', ('top', 'middle', 'bottom'), 'middle')]}
            for flag in ('bold', 'italic'):
                if style.get(flag):
                    spec[flag] = True
            if style.get('wrap'):
                spec['text_wrap'] = True
            if style.get('align'):
                spec['align'] = choice(style['align'], f'{where}.align', ('left', 'center', 'right'))
            if style.get('indent'):
                spec['indent'] = int(num(style['indent'], f'{where}.indent', low=0, high=15))
            if style.get('format'):
                spec['num_format'] = clean(style['format'])
            fill = theme.color(style.get('fill'), f'{where}.fill')
            if fill:
                spec['bg_color'] = '#' + fill[0]
            sides = style.get('border')
            if sides:
                color = '#' + theme.color(style.get('border_color'), f'{where}.border_color', theme.pick('rule', 'ink'))[0]
                for side in ('top', 'bottom', 'left', 'right') if sides in (True, 'all') else str(sides).replace(',', ' ').split():
                    if side not in ('top', 'bottom', 'left', 'right'):
                        raise ToolError(f'{where}.border must be all, or any of top, bottom, left, right.')
                    spec[side], spec[f'{side}_color'] = 1, color
            formats[key] = book.add_format(spec)
            return formats[key]

        def put(ws, r, c, value, form):
            if isinstance(value, str) and value.startswith('=') and len(value) > 1:
                ws.write_formula(r, c, value, form)
            elif isinstance(value, bool):
                ws.write_boolean(r, c, value, form)
            elif isinstance(value, (int, float)):
                ws.write_number(r, c, value, form)
            elif value in (None, ''):
                ws.write_blank(r, c, None, form)
            else:
                ws.write_string(r, c, clean(value), form)

        pages = {name: book.add_worksheet(name) for name in order}
        for name in order:
            sheet, ws = sheets[name], pages[name]
            warn = report.warner(name == touched)
            options = sheet['options']
            if options.get('gridlines') is not True:
                ws.hide_gridlines(2)
            tab = theme.color(options.get('tab_color'), 'options.tab_color')
            if tab:
                ws.set_tab_color('#' + tab[0])
            if options.get('freeze'):
                ws.freeze_panes(*cell_at(options['freeze'], 'options.freeze'))
            if options.get('zoom'):
                ws.set_zoom(int(num(options['zoom'], 'options.zoom', low=10, high=400)))
            ws.set_landscape()
            ws.set_paper(9)
            ws.fit_to_pages(1, 0)
            widths = {}
            for span, wide in (options.get('widths') or {}).items():
                ends = str(span).upper().replace('$', '').split(':')
                first, last = cell_at(f'{ends[0]}1', 'options.widths')[1], cell_at(f'{ends[-1]}1', 'options.widths')[1]
                for c in range(first, last + 1):
                    widths[c] = num(wide, f'options.widths.{span}', low=0, high=255)
            for c, wide in widths.items():
                ws.set_column(c, c, wide)
            for row, tall in (options.get('heights') or {}).items():
                ends = str(row).split(':')
                if not all(re.fullmatch(r'[1-9]\d{0,4}', e) for e in ends):
                    raise ToolError('options.heights takes row numbers, such as {"1": 34}.')
                for r in range(int(ends[0]), int(ends[-1]) + 1):
                    ws.set_row(r - 1, num(tall, f'options.heights.{row}', low=0, high=409))
            merged = {(r, c) for m in sheet['merges'] for r in range(m[0], m[2] + 1) for c in range(m[1], m[3] + 1)}
            for top, left, bottom, right, value, style in sheet['merges']:
                style = {**sheet['styles'].get((top, left), {}), **style}
                form = style_of(style, 'merges.style')
                if (top, left) != (bottom, right):
                    ws.merge_range(top, left, bottom, right, '', form)
                put(ws, top, left, value if value != '' else sheet['cells'].get((top, left), ''), form)
                report.say(str(value))
            for at in sorted(set(sheet['cells']) | set(sheet['styles'])):
                if at in merged:
                    continue
                value, style = sheet['cells'].get(at), sheet['styles'].get(at, {})
                put(ws, *at, value, style_of(style, 'style'))
                if isinstance(value, str) and value.startswith('='):
                    report.count('formulas')
                elif value is not None:
                    report.say(str(value))
                    size = num(style.get('size'), 'size', 11)
                    wide = len(str(value)) * size / 11
                    beside = sheet['cells'].get((at[0], at[1] + 1)) is not None
                    if not style.get('wrap') and wide > widths.get(at[1], 8.43) * 1.15 and (beside or isinstance(value, (int, float))):
                        warn(f'{name}!{xl_rowcol_to_cell(*at)}: "{str(value)[:24]}" is wider than column {xl_col_to_name(at[1])}.')
            for i, block in enumerate(sheet['charts']):
                sheet_chart(book, ws, block, theme, f'charts[{i}]', cell_at, order)
                report.count('charts')
            for i, block in enumerate(sheet['pictures']):
                data, width, _ = draw_elements(block, theme, f'pictures[{i}]', warn)
                r, c = cell_at(block.get('at'), f'pictures[{i}].at')
                ws.insert_image(r, c, 'drawing.png', {'image_data': io.BytesIO(data), 'x_scale': .48, 'y_scale': .48, 'object_position': 2})
                report.count('drawings')
            for i, block in enumerate(sheet['rules']):
                sheet_rule(book, ws, block, theme, f'rules[{i}]', range_at)
            report.count('sheets')
            used = [*sheet['cells'], *((m[2], m[3]) for m in sheet['merges'])]
            if used or sheet['charts'] or sheet['pictures']:
                report.drawn.append(name)
            size = f'A1:{xl_rowcol_to_cell(max(r for r, _ in used), max(c for _, c in used))}' if used else 'empty'
            report.line(order.index(name), f'{name} · {size} · {len(sheet["charts"])} charts · {len(sheet["merges"])} merges')
        if not order:
            book.add_worksheet('Sheet1')
        book.close()

    report.parts = len(order)
    return save


def sheet_chart(book, ws, block, theme, where, cell_at, sheets):
    spec = mapping(block.get('chart'), f'{where}.chart')
    kind = choice(spec.get('kind'), f'{where}.chart.kind', CHARTS)
    stacked = kind.startswith('stacked')
    base = {'type': kind.replace('stacked_', '')}
    if stacked:
        base['subtype'] = 'stacked'
    chart = book.add_chart(base)
    ink = '#' + theme.color(spec.get('text_color'), f'{where}.text_color', theme.pick('ink', 'text'))[0]
    font = {'name': theme.body, 'size': num(spec.get('text_size'), f'{where}.text_size', 10, 5, 40), 'color': ink}

    def ref(value, at):
        text = str(value or '').strip()
        match = re.fullmatch(r"=?(?:'([^']+)'|([^'!]+))!\$?([A-Za-z]{1,2})\$?(\d+)(?::\$?([A-Za-z]{1,2})\$?(\d+))?", text)
        if not match:
            raise ToolError(f'{at} must point at cells, such as =Finance!$B$2:$B$6.')
        name = match.group(1) or match.group(2)
        real = next((s for s in sheets if s.lower() == name.lower()), None)
        if real is None:
            raise ToolError(f'{at} points at a sheet "{name}" that doesn\'t exist yet.')
        a, b, c, d = match.group(3), match.group(4), match.group(5) or match.group(3), match.group(6) or match.group(4)
        return f"='{real}'!${a.upper()}${b}:${c.upper()}${d}"

    series = listed(spec.get('series'), f'{where}.series', 12)
    if not series:
        raise ToolError(f'{where}.chart.series is empty.')
    round_chart = kind in ('pie', 'doughnut')
    colors = [theme.color(c, f'{where}.colors')[0] for c in listed(spec.get('colors'), f'{where}.colors', 60)]
    for i, item in enumerate(series):
        item = mapping(item, f'{where}.series[{i}]')
        color = '#' + theme.color(item.get('color'), f'{where}.series[{i}].color', theme.series(i))[0]
        entry = {'name': clean(item.get('name', f'Series {i + 1}')),
                 'categories': ref(spec.get('categories'), f'{where}.chart.categories'),
                 'values': ref(item.get('values'), f'{where}.chart.series[{i}].values')}
        if kind == 'line':
            entry.update(line={'color': color, 'width': 2.5}, marker={'type': 'circle', 'size': 6, 'fill': {'color': color}, 'border': {'color': color}})
        elif round_chart:
            entry['points'] = [{'fill': {'color': '#' + (colors[n] if n < len(colors) else theme.series(n))}, 'border': {'color': '#FFFFFF'}} for n in range(12)]
        else:
            entry['fill'] = {'color': color}
            if base['type'] in ('column', 'bar'):
                entry.update(gap=55, overlap=100 if stacked else 0)
        if spec.get('labels'):
            entry['data_labels'] = {'percentage': True, 'font': {**font, 'color': '#FFFFFF'}} if round_chart else {'value': True, 'font': font}
        chart.add_series(entry)
    if spec.get('title'):
        chart.set_title({'name': clean(spec['title']), 'name_font': {'name': theme.heading, 'size': font['size'] + 3, 'bold': True, 'color': ink}, 'overlay': False})
    else:
        chart.set_title({'none': True})
    if not round_chart:
        values = {'num_font': font, 'line': {'none': True}, 'major_gridlines': {'visible': not spec.get('hide_grid'), 'line': {'color': '#D8DDE6', 'width': .75}}}
        if spec.get('format'):
            values['num_format'] = clean(spec['format'])
        names = {'num_font': font, 'line': {'color': '#B8C0CC'}}
        if base['type'] == 'bar':
            names['reverse'] = True
        chart.set_x_axis(names if base['type'] != 'bar' else values)
        chart.set_y_axis(values if base['type'] != 'bar' else names)
    if spec.get('legend', round_chart or len(series) > 1):
        chart.set_legend({'position': 'right' if round_chart else 'bottom', 'font': font})
    else:
        chart.set_legend({'none': True})
    back = theme.color(spec.get('background'), f'{where}.background')
    chart.set_chartarea({'border': {'none': True}, 'fill': {'color': '#' + back[0]} if back else {'none': True}})
    chart.set_plotarea({'fill': {'none': True}})
    chart.set_size({'width': num(block.get('width'), f'{where}.width', 480, 80, 3000), 'height': num(block.get('height'), f'{where}.height', 288, 60, 3000)})
    ws.insert_chart(*cell_at(block.get('at'), f'{where}.at'), chart, {'object_position': 2})


def sheet_rule(book, ws, block, theme, where, range_at):
    area = range_at(block.get('range'), f'{where}.range')
    kind = choice(block.get('kind'), f'{where}.kind', ('data_bar', 'color_scale', 'icons', 'highlight'))
    if kind == 'data_bar':
        color = theme.color(block.get('color'), f'{where}.color', theme.pick('accent', 'primary'))
        rule = {'type': 'data_bar', 'bar_color': '#' + color[0], 'bar_solid': True}
    elif kind == 'color_scale':
        low = theme.color(block.get('low'), f'{where}.low', '#FFFFFF')
        high = theme.color(block.get('high'), f'{where}.high', theme.pick('accent', 'primary'))
        rule = {'type': '2_color_scale', 'min_color': '#' + low[0], 'max_color': '#' + high[0]}
    elif kind == 'icons':
        rule = {'type': 'icon_set', 'icon_style': '3_arrows'}
    else:
        test = choice(block.get('when'), f'{where}.when', ('<', '>', '<=', '>=', '=='))
        look = {'bold': True}
        for key, name in (('font_color', 'color'), ('bg_color', 'fill')):
            color = theme.color(block.get(name), f'{where}.{name}')
            if color:
                look[key] = '#' + color[0]
        rule = {'type': 'cell', 'criteria': test, 'value': num(block.get('value'), f'{where}.value', low=-1e12, high=1e12), 'format': book.add_format(look)}
    ws.conditional_format(*area, rule)


# ---- The report -----------------------------------------------------------------


class Report:
    def __init__(self):
        self.facts, self.text, self.outline, self.warnings, self.parts = {}, [], [], [], 0
        self.drawn = []
        self.all_warnings, self.open_warnings = 0, []

    def count(self, name):
        self.facts[name] = self.facts.get(name, 0) + 1

    def say(self, *texts):
        self.text.extend(t for t in texts if t)

    def line(self, index, text):
        self.outline.append(f'{index}: {text}'[:170])

    def warner(self, recent):
        """Only what the last call touched is worth telling the model about;
        all of them are counted."""
        def warn(text):
            self.all_warnings += 1
            if len(self.open_warnings) < 40:
                self.open_warnings.append(text)
            if recent and len(self.warnings) < 12:
                self.warnings.append(text)
        return warn


def formula_errors(path):
    """The cells LibreOffice worked out as errors, from its own copy."""
    from openpyxl import load_workbook
    found = []
    for sheet in load_workbook(path, data_only=True, read_only=True).worksheets:
        for row in sheet.iter_rows():
            for cell in row:
                if isinstance(cell.value, str) and re.fullmatch(r'#(REF|DIV/0|VALUE|NAME|N/A|NUM|NULL)[!?]?|Err:\d+', cell.value):
                    found.append(f'{sheet.title}!{cell.coordinate}: {cell.value}')
                    if len(found) == 20:
                        return found
    return found


def build(job, target):
    report = Report()
    theme = Theme(job.get('theme'))
    calls = [mapping(c, 'call') for c in listed(job.get('calls'), 'calls', 500)]
    maker = {'.pptx': build_pptx, '.docx': build_docx, '.xlsx': build_xlsx}[Path(target).suffix]
    maker(calls, theme, report)(str(target))
    return {'outline': report.outline, 'warnings': report.warnings, 'allWarnings': report.all_warnings,
            'openWarnings': report.open_warnings,
            'facts': report.facts, 'parts': report.parts, 'text': '\n'.join(report.text)[:200000],
            'colors': theme.used, 'fonts': [theme.heading, theme.body], 'drawn': report.drawn}


def main(argv):
    if argv[0] == '--errors':
        print(json.dumps(formula_errors(argv[1])))
        return 0
    job, target, out = argv
    try:
        result = build(json.loads(Path(job).read_text(encoding='utf-8')), target)
    except ToolError as e:
        result = {'error': str(e)[:600]}
    except (TypeError, ValueError, KeyError, IndexError, AttributeError, OverflowError) as e:
        # Something in the call the checks above didn't foresee. It is still
        # the call that has to change.
        result = {'error': f'This call could not be applied ({type(e).__name__}: {str(e)[:200]}). Check its types and values.'}
    Path(out).write_text(json.dumps(result), encoding='utf-8')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
