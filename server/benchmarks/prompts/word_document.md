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

============================================================
HOW TO DELIVER THE FILE
============================================================

You reply with a Python script. It is run once, and the file it saves is
your result.

- Save the file as `output.docx` in the current folder.
- Python 3.13 with python-docx 1.2, plus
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
  Word. It must look right in both, and no page may show an error, a
  repair message or a blank area.
- No macros, and nothing linked from outside the file.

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

Put the script in this exact envelope, with your code in place of the
comment:

<!DOCTYPE html>
<html><body><script type="text/x-python" id="benchmark-document">
# your Python script
</script></body></html>

Write the code exactly as Python reads it: do not HTML-escape anything, and
never write a closing script tag inside the code. Reply with that document
and nothing else: no explanation, and no Markdown code fences.
