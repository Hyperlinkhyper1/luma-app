Make a polished, finished PowerPoint presentation for Tideline, a startup
that builds floating solar farms on reservoirs. Its founders will show it to
investors tomorrow, so it has to look like a professional designer made it.

You are judged on how GOOD the slides look and how well the story is
organised. The content below is the minimum; the design is the test.

THE FACTS

- Tideline puts solar panels on floating platforms on drinking-water and
  hydropower reservoirs. Tagline: "Power that floats."
- The problem: large solar farms compete with farmland, and land near the
  grid is scarce and expensive. Reservoirs lose water to evaporation.
- The solution: a modular platform, 24 panels each, towed into place. Water
  cooling makes panels 9% more productive, and the shade cuts evaporation
  under them by 60%. No land is used.
- How it works: survey, assemble on shore, tow and moor, connect to the
  grid. A 5 MW site takes 14 weeks.
- Installed capacity in MW: 2022 0.4, 2023 2.1, 2024 6.8, 2025 15.5.
- Revenue in millions of euros: 2022 0.3, 2023 1.4, 2024 4.2, 2025 9.6, and
  forecast 2026 17.0, 2027 29.5.
- Market: 42 GW of suitable reservoir area in Europe; 1.1 GW installed.
- Against ground-mounted and rooftop solar:
  cost per MWh: Tideline EUR 47, ground-mounted EUR 44, rooftop EUR 78;
  land used per MW: Tideline none, ground-mounted 1.6 hectares, rooftop none;
  typical site size: Tideline 5 to 50 MW, ground-mounted 5 to 200 MW,
  rooftop under 1 MW;
  saves water: Tideline yes, the others no.
- Customers: 11 water companies in the Netherlands, Portugal and Spain, with
  contracts of 20 years. One says: "We were going to buy land. It turned out
  we already owned the best site we could ask for."
- Team: Ines Duarte, chief executive, hydropower engineer; Bram Visser, chief
  technology officer, naval architect; Lucia Romero, chief commercial
  officer, formerly in water utilities.
- The ask: EUR 12 million. 55% for building sites, 25% for a second assembly
  yard in Portugal, 20% for the team.
- Roadmap: Q2 2026 second yard opens; Q4 2026 40 MW installed; 2027 first
  hydropower hybrid site; 2028 100 MW installed.

Use these facts and invent no other figures. Write in English.

THE DECK

11 to 14 slides in 16:9, telling one story: a cover, the problem, the
solution, how it works, the market, traction with charts, the comparison, the
customers, the team, the roadmap, the ask and a closing slide. Vary the
layouts: no two neighbouring slides should have the same composition.

WHAT GOOD MEANS

- One clear visual identity: a colour palette, at most two fonts, a grid,
  and a motif that returns across the deck.
- Each slide makes one point, with the point as its title ("Capacity has
  more than doubled every year", not "Traction"). Few words, large type.
- Show, don't list: native, editable PowerPoint charts for the numbers, a
  real table for the comparison, and diagrams drawn with shapes for the
  process and the roadmap. Draw icons and illustrations from shapes.
- Precise layout: consistent margins, aligned edges, equal gaps. Nothing
  overflows its box, overlaps by accident or leaves the slide. Check your
  text sizes against your box sizes.
- Strong contrast everywhere, also for small text and chart labels.
- Speaker notes on every slide: two or three sentences to say out loud.

WHAT FAILS

The default white template, slides of bullet points, empty placeholders
("Click to add title"), text running out of its box, tiny text, a picture of
a chart instead of a chart.

============================================================
HOW TO DELIVER THE FILE
============================================================

You reply with a Python script. It is run once, and the file it saves is
your result.

- Save the file as `output.pptx` in the current folder.
- Python 3.13 with python-pptx 1.0, plus
  matplotlib 3.11, Pillow 13, NumPy and lxml. Nothing else can be installed.
- There is no network and there are no other files: no downloads, no logos,
  no templates. Draw any picture you need in the script.
- The script must finish within 120 seconds. If it raises an error there is
  no file, so use only library features you are sure of, and put repeated
  work in a few small helper functions you call by keyword.
- Most failed scripts look up something they never made. Keep every object
  you create (sheet, table, slide, shape, section) in a variable and use
  that variable; never look it up again by name or index. Loop over the data
  itself (`for i, row in enumerate(rows)`) instead of over typed-in counts,
  and make each table with exactly as many rows and columns as you fill.
- Before you reply, read your script once from top to bottom as the
  interpreter would: every name defined before it is used, every index
  inside what exists, every call one the library really has.
- Fonts: use Calibri, Cambria, Arial, Times New Roman or Courier New. Others
  are replaced, which breaks your layout.
- The file is opened in LibreOffice, and pictures of its pages are what
  people see first and vote on. It can also be opened in Microsoft
  PowerPoint. It must look right in both, and no page may show an error, a
  repair message or a blank area.
- No macros, and nothing linked from outside the file.

Library reminders:

- The imports you need:
  `from pptx import Presentation`
  `from pptx.util import Inches, Pt, Emu`
  `from pptx.dml.color import RGBColor`
  `from pptx.enum.text import PP_ALIGN, MSO_ANCHOR`
  `from pptx.enum.shapes import MSO_SHAPE, MSO_CONNECTOR`
  `from pptx.chart.data import CategoryChartData`
  `from pptx.enum.chart import XL_CHART_TYPE, XL_LEGEND_POSITION,
  XL_LABEL_POSITION`
- Set `prs.slide_width` and `prs.slide_height` for 16:9 (the default is 4:3),
  and build on `prs.slide_layouts[6]`, the blank one.
- Positions and sizes must be whole numbers: wrap sums in `Emu(int(...))`.
- Colours: call `shape.fill.solid()` before
  `shape.fill.fore_color.rgb = RGBColor(0x12, 0x34, 0x56)`; no outline is
  `shape.line.fill.background()`.
- The ellipse is `MSO_SHAPE.OVAL`; there is no CIRCLE or LINE. A straight line
  is `slide.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, x1, y1, x2, y2)`.
- Assign attributes on their own lines: `f(a.b = 1)` is a syntax error.
- Notes: `slide.notes_slide.notes_text_frame.text = '...'`.
- The blank layout has no placeholders: `slide.placeholders[1]` and
  `slide.shapes.title` fail or are None. Add every text with
  `slide.shapes.add_textbox(...)` and keep the shape it returns.
- Text: `tf = box.text_frame`, `tf.word_wrap = True`, then
  `p = tf.paragraphs[0]` for the first line and `p = tf.add_paragraph()` for
  each next one; `run = p.add_run()`, `run.text = ...`, `run.font.size =
  Pt(20)`. Don't index `p.runs[...]` you didn't add.
- Charts: `data = CategoryChartData()`, `data.categories = [...]`,
  `data.add_series('Revenue', [...])`, then `chart = slide.shapes.add_chart(
  XL_CHART_TYPE.COLUMN_CLUSTERED, x, y, cx, cy, data).chart`. Only read
  `chart.plots[0].series[i]` for a series you added. A pie or doughnut
  chart has no axes: `chart.value_axis` raises an error there.
- Tables: `table = slide.shapes.add_table(rows, cols, x, y, cx, cy).table`,
  with rows and cols counted from your data; `table.cell(r, c)` must stay
  inside them.

Put the script in this exact envelope, with your code in place of the
comment:

<!DOCTYPE html>
<html><body><script type="text/x-python" id="benchmark-document">
# your Python script
</script></body></html>

Write the code exactly as Python reads it: do not HTML-escape anything, and
never write a closing script tag inside the code. Reply with that document
and nothing else: no explanation, and no Markdown code fences.
