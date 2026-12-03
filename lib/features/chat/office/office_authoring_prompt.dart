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
- Give the deck a clear opening, a logical story for the audience, and a closing takeaway or next step. For a new deck with a cover, use a short first-slide title and optional subtitle with no bullets. Give each content slide one message and a title that states its takeaway. Use short, parallel bullets with concrete evidence, examples, or figures and units where relevant.
- Aim for three to five short bullets on a typical content slide, fewer when that is enough. Avoid deep nesting and dense paragraphs. Split crowded slides at a meaningful point, and check that titles, subtitles, and bullets fit the fixed layouts. Use the actual slide elements supported by the tool.
$slideTransitionSkill''',
};

/// When and how to put stock photos in a Word document or a PDF.
const stockImageSkill =
    '''
Stock photos
- Add pictures only when the user asks for pictures, photos, images or stock images. Then put each one on a line of its own, right after the paragraph it illustrates: ![Short caption](stock:2-4 plain English search words), such as ![Morning light over the harbour](stock:harbour sunrise boats). luma finds a free-licence photo, places it and prints its credit under it, and the result lists what was placed.
- Use one photo per section or fewer, never two in a row, and at most $maxStockImagesPerCall per call. Search for concrete, photographable subjects, not abstract ideas or text. Never write other image links or invent photo sources. If a photo is reported as left out, carry on without it and tell the user.
''';

/// The transition skill: how to choreograph motion between slides rather
/// than sprinkling effects. Luma names the title, subtitle, accent rule and
/// content box the same on every slide (`!!Title`, …), which is what lets
/// Morph carry them from one slide to the next.
const slideTransitionSkill = '''
Slide transitions
- Give every slide of a new deck a deliberate transition, written as the slide's first line: <!-- transition: TYPE [OPTION] [SECONDS]s -->. It plays while the deck moves into that slide. Types and options, default first: morph (object, word, char); fade (smooth, black); push, wipe, cover, uncover (left, right, up, down: the direction the motion travels, so push left brings the next slide in from the right); split (out, in); zoom (in, out); cut (plain, black); none.
- Morph is the backbone of a seamless deck. Luma keeps the title, subtitle, accent rule and content box as the same named objects on every slide, so Morph glides the title from the cover's centre up to the header, slides the accent rule in, and cross-fades the body in place, with nothing popping on or off. Use morph 1.4s into the first content slide and morph 0.9s to 1.1s between content slides.
- Choreograph with the words. When consecutive titles share words ("Revenue grew 12%" then "Revenue grew 18% in Q4"), use morph word so the shared words hold still and only the new ones travel. Use morph char when one number or short label changes. Keep a recurring title phrase identical across a run of slides, and build a list across slides by repeating the earlier bullets word for word and adding one, so Morph reveals each new point while the rest stays put.
- Use motion to show structure. Open the cover with fade smooth 1s. Go into a section divider, and into the closing slide, with fade black 0.8s to 1s. Use push left for a sequence that steps forward (timeline, process steps, before and after) and push right only to go back, keeping one direction for the whole sequence. Use cut for an instant reveal, such as an answer after its question.
- Restraint is what makes it look flawless: besides morph, use at most two other transition types in a deck, never a different effect per slide, zoom or split at most once, matching durations within a section, and nothing over 2s. Keep existing transitions when editing unless the user asks to change them; read_office_file shows them as the same comment line.
''';
