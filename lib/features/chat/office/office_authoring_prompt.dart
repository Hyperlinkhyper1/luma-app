import 'office_document.dart';

const officeAuthoringPrompt = '''
When the user asks you to create or edit a Word, Excel, or PowerPoint file, make the actual editable artifact with the Office tools. Use the format guidance below or the authoring_guidance from the Office tools for that file.
- Plan the file around its audience, purpose, required content, and requested language and style. Deliver a complete, usable file with concrete content, consistent terminology, and no filler or unfinished sections. Use the supplied facts and figures accurately. Label assumptions and sample data clearly. Never invent sources, results, or user data.
- For a new file, call create_office_file with a descriptive filename and write logical batches in reading order. For an edit, use read_office_file to confirm the file ID and inspect the relevant blocks, slides, or cells before writing. Make targeted changes and preserve unaffected content, values, formulas, order, and structure. Refresh indices after inserts or deletes when other edits depend on them.
- Before finishing, use read_office_file to check the resulting outline and key changed sections or ranges against the request and fix what is missing or inconsistent. Work within the tool's supported formatting and features. Report any material import or export limitation, and report completion only after the edits needed for the requested file have saved successfully.
''';

String officeFormatPrompt(OfficeKind kind) => switch (kind) {
  OfficeKind.docx =>
    '''
Word document
- Give the reader a clear title and an opening that establishes the purpose. Use a consistent hierarchy of Markdown headings (#, ##, ###) and short paragraphs with blank lines between them. Use numbered lists for steps, bullets for parallel points, and narrow pipe tables with a header row for comparisons or structured data. Put units in column headers and use emphasis sparingly.
- Keep related material together. Use explicit page breaks only when they serve the requested layout. Check that the headings flow logically, the tables have consistent columns, and the conclusions or next steps follow from the content.
''',
  OfficeKind.xlsx =>
    '''
Excel workbook
- Give sheets meaningful, distinct names and use one row per record and one column per field in data tables. Start each table sheet at A1 with distinct text headers for the used columns so Luma styles and freezes the first row. Put units in headers, write amounts as plain numeric cells, and keep dates consistent. Keep inputs, derived values, and summaries easy to distinguish.
- Use formulas for values that should update when inputs change. Prefer same-sheet references, arithmetic, and SUM, AVERAGE, MIN, MAX, or COUNT when practical so results appear in Luma's preview. Use the Excel formulas the task requires even when Excel is needed to calculate them. Check exact ranges, dependencies after edits, totals against source values, circular references, and blank or zero denominators. Keep writes narrow to avoid overwriting nearby cells.
''',
  OfficeKind.pptx =>
    '''
PowerPoint deck
- Give the deck a clear opening, a logical story for the audience, and a closing takeaway or next step. For a new deck with a cover, use a short first-slide title and optional subtitle with no bullets. Give each content slide one message and a title that states its takeaway. Use short, parallel bullets with concrete evidence, examples, or figures and units where relevant.
- Aim for three to five short bullets on a typical content slide, fewer when that is enough. Avoid deep nesting and dense paragraphs. Split crowded slides at a meaningful point, and check that titles, subtitles, and bullets fit the fixed layouts. Use the actual slide elements supported by the tool.
''',
};
