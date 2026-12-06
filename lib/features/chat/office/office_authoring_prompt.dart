import '../stock_images.dart' show maxStockImagesPerCall;
import 'office_document.dart';

const officeAuthoringPrompt = '''
When the user asks you to create or edit a Word, Excel, or PowerPoint file, make the actual editable artifact with the Office tools. Use the format guidance below or the authoring_guidance from the Office tools for that file.
- Plan the file around its audience, purpose, required content, and requested language and style. Deliver a complete, usable file with concrete content, consistent terminology, and no filler or unfinished sections. Use the supplied facts and figures accurately. Label assumptions and sample data clearly. Never invent sources, results, or user data.
- For a new file, call create_office_file with a descriptive filename and write logical batches in reading order. For an edit, work from the file ID and numbered contents given below when they are there, and use read_office_file only for a file or part you have not been shown. Change the existing file in place rather than recreating it. Make targeted changes and preserve unaffected content, values, formulas, order, and structure. Refresh indices after inserts or deletes when other edits depend on them.
- Keep each edit_office_file call to about one section, two or three slides, or 40 rows, sent as plain Markdown with real line breaks and no ``` fence around it. Every step resends the whole conversation, so work in few steps: send consecutive appends as several edit_office_file calls in the same reply, in reading order, and do not narrate each step. If a result lists warnings, fix them with another edit before you finish. If a call is rejected as cut off or invalid, resend it smaller or corrected rather than repeating it.
- Edit results already report what changed, the new part count and any warnings, so do not read back what you just wrote or re-read the file before finishing. Read again only when inserts or deletes shifted indices you still need and you cannot work them out. Work within the tool's supported formatting and features. Report any material import or export limitation, and report completion only after the edits needed for the requested file have saved successfully.
''';

String officeFormatPrompt(OfficeKind kind) => switch (kind) {
  OfficeKind.docx =>
    '''
Word document
- Give the reader a clear title and an opening that establishes the purpose. Use a consistent hierarchy of Markdown headings (#, ##, ###) and short paragraphs with blank lines between them. Use numbered lists for steps, bullets for parallel points, and narrow pipe tables with a header row for comparisons or structured data. Put units in column headers and use emphasis sparingly.
- Keep related material together. Use explicit page breaks only when they serve the requested layout. Check that the headings flow logically, the tables have consistent columns, and the conclusions or next steps follow from the content.
$stockImageSkill''',
  OfficeKind.xlsx =>
    '''
Excel workbook
- Give sheets meaningful, distinct names and use one row per record and one column per field in data tables. Start each table sheet at A1 with distinct text headers for the used columns so Luma styles and freezes the first row. Put units in headers, write amounts as plain numeric cells, and keep dates consistent. Keep inputs, derived values, and summaries easy to distinguish.
- Use formulas for values that should update when inputs change. Prefer same-sheet references, arithmetic, and SUM, AVERAGE, MIN, MAX, or COUNT when practical so results appear in Luma's preview. Use the Excel formulas the task requires even when Excel is needed to calculate them. Check exact ranges, dependencies after edits, totals against source values, circular references, and blank or zero denominators. Keep writes narrow to avoid overwriting nearby cells.
''',
  OfficeKind.pptx =>
    '''
PowerPoint deck
- Plan the deck around who will see it, what they need to understand or decide, and how it will be used. Follow the requested slide count, language, and tone. Open with the point of the presentation, order the evidence so it builds toward the conclusion, and end with the takeaway or a concrete next step. Each slide should have one message, with a specific title that states the takeaway wherever possible.
- Choose a layout to suit each slide. In edit_office_file, start the slide with <!-- layout: cover -->, <!-- layout: statement -->, <!-- layout: columns -->, or <!-- layout: content -->. Use cover for the opening title and context. Use statement for a section divider, a major finding, a key number with its unit and context, or a decisive close. Cover and statement take a title and optional subtitle. Use columns for a meaningful side-by-side comparison. Write exactly two top-level heading bullets, each followed by one or more items indented by two spaces. Use content for a short set of evidence, steps, or recommendations. Vary layouts when the story calls for it and keep comparable slides consistent.
- Give each slide a # Title, an optional ## Subtitle, then any - bullets. Place directives before the title and separate slides with a line containing only ---. Keep titles short, subtitles to one line, and typical content to three to five short bullets when needed. Use parallel wording, limit nesting, and use bold sparingly to emphasize key figures or terms. Split a crowded slide or move detail into speaker notes. The layout, text and notes are editable in PowerPoint. Use the supported layouts for visual structure. Markdown tables, image links, and chart code appear as literal text.
- A comparison slide can use this structure.
<!-- layout: columns -->
<!-- note: The estimates use the same staffing assumptions. -->
# A staged launch reduces launch-day risk
- All at once
  - One launch date for everyone
- Staged rollout
  - Pilot feedback before wider release
- Write speaker notes when they help the presenter explain the slide, credit a supplied source, qualify a figure, or transition to the next point. Add one <!-- note: … --> line per paragraph before the title. Keep notes distinct from the visible slide and use real source names, dates, units and caveats from the material available. Keep information the audience must see on the slide itself.
- For a new deck or a substantial revision, call review_powerpoint_deck with file_id after writing to check the full slide order and layout warnings in one call. Fix issues that affect the requested output. Use edit_office_file to revise a slide and carry over its layout, transition, and speaker-note directives when the request keeps them. Use edit_powerpoint_slides to move or duplicate intact slides. For a small edit, check the warnings returned by that edit.
$slideTransitionSkill''',
};

/// When and how to put stock photos in a Word document or a PDF.
const stockImageSkill =
    '''
Stock photos
- Add pictures only when the user asks for pictures, photos, images or stock images. Then put each one on a line of its own, right after the paragraph it illustrates: ![Short caption](stock:2-4 plain English search words), such as ![Morning light over the harbour](stock:harbour sunrise boats). luma finds a free-licence photo, places it and prints its credit under it, and the result lists what was placed.
- Use one photo per section or fewer, never two in a row, and at most $maxStockImagesPerCall per call. Search for concrete, photographable subjects, not abstract ideas or text. Never write other image links or invent photo sources. If a photo is reported as left out, carry on without it and tell the user.
''';

/// Motion guidance for a live presentation.
const slideTransitionSkill = '''
Slide transitions
- When motion helps the live presentation, put a directive such as <!-- transition: fade smooth 0.6s --> before the title. It plays as the deck enters that slide. Use brief, consistent fades for pacing, Morph between related slides with matching objects, or a consistent push direction for a sequence. Use morph word or morph char for a meaningful word or figure change. Leave transitions out of a static handout, and preserve existing ones on edits unless the user asks to change them.
- Supported transition types and options include morph (object, word, char), fade (smooth, black), push, wipe, cover, uncover (left, right, up, down), split (out, in), zoom (in, out), cut (plain, black), and none.
''';
