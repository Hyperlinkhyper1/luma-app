part of '../document_benchmarks.dart';

/// Appended to each of the three prompts.
String documentOutputContract(String kind) {
  final test = documentBenchmarks[kind]!;
  final libraries = switch (test.ext) {
    'xlsx' => 'XlsxWriter 3.3 and openpyxl 3.1',
    'pptx' => 'python-pptx 1.0',
    _ => 'python-docx 1.2',
  };
  final notes = switch (test.ext) {
    'xlsx' => _excelNotes,
    'pptx' => _powerpointNotes,
    _ => _wordNotes,
  };
  return '''


============================================================
HOW TO DELIVER THE FILE
============================================================

You reply with a Python script. It is run once, and the file it saves is
your result.

- Save the file as `output.${test.ext}` in the current folder.
- Python 3.13 with $libraries, plus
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
  ${test.app}. It must look right in both, and no page may show an error, a
  repair message or a blank area.
- No macros, and nothing linked from outside the file.

$notes
Put the script in this exact envelope, with your code in place of the
comment:

<!DOCTYPE html>
<html><body><script type="text/x-python" id="benchmark-document">
# your Python script
</script></body></html>

Write the code exactly as Python reads it: do not HTML-escape anything, and
never write a closing script tag inside the code. Reply with that document
and nothing else: no explanation, and no Markdown code fences.
''';
}

const _excelPrompt = r'''
Make a polished, finished Excel workbook: the 2025 business review of
Spaak & Co, a small bicycle shop that rents, repairs and sells bikes and
runs guided tours. The owner will open it, look at the first sheet, and
decide on the spot whether it looks professional.

You are judged on how GOOD the workbook looks and how well it is organised.
Correct numbers are the minimum; the layout and styling are the test.

THE DATA (all amounts in euros)

Month,Rentals,Repairs,Bike sales,Tours,Staff,Rent,Parts and stock,Marketing,Revenue budget
Jan,4200,6100,9800,0,9200,3400,6900,600,21500
Feb,4600,6400,10400,0,9200,3400,7200,600,22000
Mar,7800,8200,15600,900,9800,3400,10100,1400,30000
Apr,12400,9100,21300,3200,11600,3400,13200,2100,42000
May,17900,9600,24800,6100,13400,3400,15100,2300,54000
Jun,22600,9900,23100,8800,14900,3400,14300,1900,63000
Jul,27300,9200,19700,12600,15800,3400,12500,1500,70000
Aug,28800,8800,17200,13900,15800,3400,11100,1200,72000
Sep,18200,9700,16900,7400,13100,3400,10800,1300,54000
Oct,9700,8900,13200,2600,10700,3400,8900,900,37000
Nov,5100,7300,11900,0,9500,3400,8000,1600,27000
Dec,4300,5800,16400,0,9300,3400,10700,2400,25000

Rentals, Repairs, Bike sales and Tours are revenue. Staff, Rent, Parts and
stock, and Marketing are costs. Use exactly these figures, and write the
workbook in English.

THE SHEETS

1. Dashboard. The showpiece, readable without scrolling much: a title, a row
   of headline figures (such as total revenue, total costs, profit, margin
   and revenue against budget), at least three real Excel charts of
   different kinds, and a short written summary of what the year shows.
2. Monthly. Every month with revenue per stream, total revenue, total costs,
   profit, margin, and the difference from budget, with a totals row.
3. Streams. The four revenue streams compared: total, share of revenue, best
   and worst month, and first half against second half.
4. Costs. The same care for the four kinds of cost.
5. What if. A few clearly marked input cells (such as a change in rental
   prices, staff costs or bike sales) that recalculate the year's profit
   next to the real result.
6. Data. The raw table above, as a proper Excel table.

You may add a sheet if it earns its place.

WHAT GOOD MEANS

- Live formulas: every total, share and comparison is a formula reading the
  Data sheet, never a typed-in number. No cell shows an error.
- One design across all sheets: a small colour palette, one or two fonts,
  clear title, header and total styles, and charts in the same colours.
- Number formats that fit: euros with thousands separators, percentages,
  negatives that stand out.
- Columns wide enough for their contents (no ####, nothing cut off), text
  left and numbers right, generous spacing, and gridlines hidden where they
  only add noise.
- Conditional formatting where it helps someone see something: data bars,
  colour scales or icons, used sparingly.
- Charts with a title, labelled axes and a readable legend, lined up neatly
  and never covering cells or each other.
- Practical touches: frozen header rows, sheet tab colours, a sensible print
  setup, and the Dashboard opening first at the top left.

WHAT FAILS

Default, unstyled tables; a wall of numbers; clashing colours; charts on top
of data; empty sheets; borders around everything.
''';

const _powerpointPrompt = r'''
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
''';

const _wordPrompt = r'''
Make a polished, finished Word document: the 2025 annual report of
Noorderlicht Observatory, a public observatory run by volunteers. It will be
printed and handed to the town council, so it has to look like a designed
publication.

You are judged on how GOOD the document looks and how well it is organised.
The content below is the minimum; layout and typography are the test.

THE FACTS

- Founded in 1987 on a hill outside a small town; 64 volunteers, 2 paid
  staff. Chair: Marit Hoekstra. Motto: "Everyone's sky."
- Visitors: 2021 6,200; 2022 9,800; 2023 11,400; 2024 12,900; 2025 15,300.
- Visitors in 2025 by kind: public evenings 6,900; schools 4,300; courses
  1,250; events 2,850.
- Highlights of 2025: the partial solar eclipse of 29 March (1,140 visitors
  in one morning); the new 60 cm telescope, named Vesper, opened on 13
  September; 92 school classes, up from 71; 18 new variable stars measured by
  the research group.
- Finances in euros. Income: admissions 86,400; municipal subsidy 45,000;
  donations 38,200; courses 21,700; shop 9,300. Expenses: staff 78,500;
  building and energy 41,300; telescope maintenance 24,600; education 19,800;
  outreach 14,200; insurance and administration 11,900.
- The Vesper telescope cost EUR 212,000, paid from a separate fund raised
  over six years, outside the figures above.
- Programme: public evenings on Friday and Saturday; school visits on weekday
  mornings; a ten-week beginners' course twice a year; a monthly research
  night.
- A teacher wrote: "One girl asked if she could come back tomorrow. She has
  come back every Friday since."
- Challenges: light pollution from a new business park, a roof that needs
  replacing (estimate EUR 95,000), and evening volunteers who are hard to
  find.
- Goals for 2026: 17,000 visitors; 110 school classes; a lighting agreement
  with the town; the roof fund at EUR 50,000; 10 new evening volunteers.

Use these facts, work out totals and percentages where they help, and invent
no other figures. Write in English.

THE DOCUMENT

8 to 12 pages of A4: a designed cover, a table of contents, a foreword by the
chair, the year in figures, highlights, education and public programme,
research and the Vesper telescope, finances, challenges, goals for 2026, and
a short closing page with thanks and visiting information.

WHAT GOOD MEANS

- A real design: a colour palette, at most two fonts, a clear hierarchy from
  title to caption, comfortable margins and line spacing.
- Real Word structure: built-in heading styles that you have restyled, real
  lists, real tables, and headers and footers with page numbers that the
  cover leaves out.
- The table of contents must already show its entries and page numbers.
  Fields are not refreshed when the file is opened, so an empty contents
  field stays empty.
- Variety that serves the reader: a panel of key figures, pull quotes,
  shaded callout boxes, well-styled tables with aligned numbers and totals,
  and at least two charts (drawn with matplotlib in your colours, at 200 dpi
  or more, with a caption).
- Clean pages: headings stay with their text, tables don't split across
  pages, no nearly empty pages, no stray blank lines, nothing outside the
  margins by accident.

WHAT FAILS

Black text with default blue headings, unstyled tables, one long stream of
paragraphs, charts in clashing default colours, a cover that is only a line
of text.
''';

/// Reminders of the calls models most often get wrong. A script stops at its
/// first wrong argument, which says little about the document it would make.
const _excelNotes = r'''
Library reminders:

- Use XlsxWriter (`import xlsxwriter`) for a new workbook, and don't mix in
  openpyxl calls: `print_options`, `page_setup`, `sheet_view` and
  `column_dimensions` don't exist in XlsxWriter.
- Add every sheet first, in tab order, and keep each one in a variable:
  `dash = wb.add_worksheet('Dashboard')`, `monthly = wb.add_worksheet(
  'Monthly')`, and so on. Then fill them. A formula or chart may refer to a
  sheet only by the exact name you gave it, quoted when it has a space:
  `='What if'!B4`. `wb.get_worksheet_by_name()` returns None for a name that
  doesn't exist.
- If you use openpyxl instead: the new workbook already has one sheet,
  `wb.active`; rename it with `.title`, add the rest with
  `wb.create_sheet('Name')`, and never write `wb['Name']` for a sheet you
  haven't created (KeyError).
- Charts: `chart = wb.add_chart({'type': 'column'})` (also 'bar', 'line',
  'pie', 'doughnut', 'area', 'scatter'), then `chart.add_series({'name':
  ..., 'categories': ['Data', 1, 0, 12, 0], 'values': ['Data', 1, 1, 12,
  1]})` with [sheet, first_row, first_col, last_row, last_col], and
  `ws.insert_chart('B12', chart, {'x_scale': 1.2, 'y_scale': 1.1})`. Insert
  each chart once.
- An Excel table: `ws.add_table(0, 0, 12, 9, {'name': 'SalesData', 'style':
  'Table Style Medium 2', 'columns': [{'header': 'Month'}, ...]})` with
  exactly one header per column in the range, and the data written by
  `'data': rows` or by `ws.write` into the rows below the header.
- XlsxWriter page setup: `ws.set_margins(left=0.5, right=0.5, top=0.5,
  bottom=0.5)` takes only those four; `ws.set_header('&C...', {'margin':
  0.3})`, `ws.set_landscape()`, `ws.set_paper(9)`, `ws.fit_to_pages(1, 0)`,
  `ws.center_horizontally()`, `ws.hide_gridlines(2)`.
- Rows and columns count from 0 in number form: `ws.write(0, 0, ...)` is A1.
- A format can't be changed for one cell: make each with
  `wb.add_format({...})`. Merged ranges and tables must not overlap.
- Save under the exact name: `wb = xlsxwriter.Workbook('output.xlsx')`, and
  end with `wb.close()`.
''';

const _powerpointNotes = r'''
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
''';

const _wordNotes = r'''
Library reminders:

- The imports you need:
  `from docx import Document`
  `from docx.shared import Pt, Cm, RGBColor`
  `from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_TAB_ALIGNMENT,
  WD_TAB_LEADER, WD_BREAK`
  `from docx.enum.table import WD_TABLE_ALIGNMENT,
  WD_CELL_VERTICAL_ALIGNMENT`
  `from docx.enum.section import WD_SECTION`
  `from docx.oxml import OxmlElement`
  `from docx.oxml.ns import qn`
  Only lengths and colours come from `docx.shared`; every `WD_` name comes
  from `docx.enum`.
- Cell shading, cell borders and page number fields have no method: add an
  `OxmlElement('w:shd')` (or similar) and set its attributes with
  `element.set(qn('w:fill'), 'E8EEF5')`.
- `section.different_first_page_header_footer = True` keeps the header and
  footer off the cover.
- Pictures from matplotlib: save to an `io.BytesIO`, `seek(0)`, then
  `document.add_picture(buffer, width=Cm(15))`. Close each figure.
- A new document has exactly one section, `doc.sections[0]`; a second one
  exists only after `doc.add_section(WD_SECTION.NEW_PAGE)`, which returns
  it. Keep it in a variable.
- Tables: `table = doc.add_table(rows=len(data) + 1, cols=len(header))`,
  then fill `table.cell(r, c)` or `table.rows[r].cells[c]` only inside that
  size; add a row later with `table.add_row()`. A cell starts with one empty
  paragraph and no runs: write `cell.text = '...'`, or use
  `cell.paragraphs[0].add_run('...')`, never `cell.paragraphs[0].runs[0]`.
- A paragraph has runs only after you add them: keep the run that
  `p.add_run('...')` returns and style that. `doc.add_heading(text, level)`
  works for levels 0 to 9 and returns the paragraph.
- Styles: change the built-in ones through `doc.styles['Normal']`,
  `doc.styles['Heading 1']` and so on; a style you invent must first be
  added with `doc.styles.add_style('Pull Quote', WD_STYLE_TYPE.PARAGRAPH)`
  (`from docx.enum.style import WD_STYLE_TYPE`). `doc.styles['Name']` for a
  style that doesn't exist is a KeyError.
- The table of contents: write its entries yourself as paragraphs with a
  right tab stop and dot leader, and the page numbers you planned.
''';
