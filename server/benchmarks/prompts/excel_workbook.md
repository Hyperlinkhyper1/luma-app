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

============================================================
HOW TO DELIVER THE FILE
============================================================

You reply with a Python script. It is run once, and the file it saves is
your result.

- Save the file as `output.xlsx` in the current folder.
- Python 3.13 with XlsxWriter 3.3 and openpyxl 3.1, plus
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
  Excel. It must look right in both, and no page may show an error, a
  repair message or a blank area.
- No macros, and nothing linked from outside the file.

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

Put the script in this exact envelope, with your code in place of the
comment:

<!DOCTYPE html>
<html><body><script type="text/x-python" id="benchmark-document">
# your Python script
</script></body></html>

Write the code exactly as Python reads it: do not HTML-escape anything, and
never write a closing script tag inside the code. Reply with that document
and nothing else: no explanation, and no Markdown code fences.
