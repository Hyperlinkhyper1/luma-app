# Assistant tools

The tools the Assistant's model can call during a chat, what each one does,
and when a turn is offered it. Keep this list in step with the code when a
tool is added or removed.

| Where | What it defines |
| --- | --- |
| [`lib/features/chat/ai_tools.dart`](../lib/features/chat/ai_tools.dart) | `AiToolRegistry`: the app, notes, calendar, CS2, memory and web tools |
| [`lib/features/chat/finance_ai_tools.dart`](../lib/features/chat/finance_ai_tools.dart) | The Finance tools |
| [`lib/features/chat/assistant_files.dart`](../lib/features/chat/assistant_files.dart) | `create_artifact` (`AssistantArtifactStore`) and attachments |
| [`lib/features/chat/office/assistant_workbench.dart`](../lib/features/chat/office/assistant_workbench.dart) | The three Office tools |
| [`lib/features/chat/file_convert_tool.dart`](../lib/features/chat/file_convert_tool.dart) | `convert_file` (`AssistantFileConverter`) |
| [`lib/features/chat/chat_controller.dart`](../lib/features/chat/chat_controller.dart) | Which tools a turn gets (`toolSchemas`) and how each call runs (`runTool`) |

## The tools

### Luma / the app

| Tool | What it does |
| --- | --- |
| `install_plugin` | Installs a plugin by its id. |
| `navigate_luma` | Opens a page (home, converter, finance, passwords, notes, assistant, plugins, settings, account, calendar, game-tools) or any installed plugin id. |
| `generate_qr_code` | Makes a QR code for a URL, saves it in the QR plugin and drops `qr.png` in the chat. |

### Getting to know the user

Defined in [`companion.dart`](../lib/features/chat/companion/companion.dart).
Only offered on the Assistant tab, while luma may be curious and Memory is on,
and never to the on-device model.

| Tool | What it does |
| --- | --- |
| `get_to_know` | Plans one question to come back to later, and marks opening questions as already answered. Kept encrypted on this device. |

### Notes

| Tool | What it does |
| --- | --- |
| `create_note` | Creates a note from a title and a body. |
| `search_notes` | Searches notes by title and content. Only offered to the on-device model; the others get `search_luma`. |

### Everything else in luma, and mail

Defined in [`connected_ai_tools.dart`](../lib/features/chat/agent/connections/connected_ai_tools.dart).
They only read, so the always-on agent may use them by itself too.

| Tool | What it does |
| --- | --- |
| `search_luma` | Searches notes, notebooks, tasks, school, boards, mind maps, texts, recipes, dinners, groceries, datasets, plants and the mood journal, minus what the user switched off. |
| `list_luma` | Lists the newest items of one of those. |
| `read_luma` | Reads one item, in parts when it is long. |
| `search_mail` | Searches the connected mail accounts, or lists the latest mail. Offered once the user lets the Assistant read mail. |
| `read_mail` | Reads one mail without marking it read. |

### Calendar

| Tool | What it does |
| --- | --- |
| `create_calendar_event` | Adds an event: title, start, optional end, description, location, all-day, reminder minutes. |
| `list_upcoming_events` | Reads the events in the next N days, repeats worked out, from luma's calendar and connected Google and Outlook calendars. |
| `plan_dinner` | Saves a meal (ingredients, instructions, servings, minutes) to the calendar's dinner planner. |

### CS2

| Tool | What it does |
| --- | --- |
| `search_cs2_skins` | Searches luma's skin catalog. |
| `track_cs2_skin` | Tracks one copy of a skin: wear, StatTrak and what was paid. Never uses the market price as the purchase price. |
| `check_cs2_skin_price` | Looks up the current market price without tracking the skin. |

### Finance (amounts in EUR)

| Tool | What it does |
| --- | --- |
| `add_finance_transaction` | Records one expense or income. |
| `list_finance_options` | Lists the existing categories, merchants and pots, so a transaction uses their exact names. |
| `list_finance_transactions` | Reads recent ledger entries (also used to check for a duplicate before adding one). |
| `get_finance_summary` | Summarises one month: income, spending, net, spending by category, and a comparison with the month before. |
| `list_finance_holdings` | Reads tracked stocks and their cached prices. |
| `get_market_trend` | Reads the price trend for one stock ticker. |

### Memory and the web

| Tool | What it does |
| --- | --- |
| `remember` | Saves facts to a memory page (`you` / `topics` / `areas`, global or project). |
| `web_search` | Searches the web and cites the results. |

### Files

| Tool | What it does |
| --- | --- |
| `create_artifact` | Creates a downloadable file (txt, md, pdf, html, csv, json, svg) in the Artifacts library. A PDF can take stock photos. |
| `create_office_file` | Starts a .docx, .pptx or .xlsx that fills in live beside the chat. |
| `edit_office_file` | Builds or changes that file a section, a few slides or one table at a time. |
| `read_office_file` | Reads an Office file the model hasn't seen yet. |
| `convert_file` | Converts a file the user attached into another format **on this device**. See below. |

## `convert_file`

Drop a file into the chat and ask for it in another format: "make this an
mp3", "turn this into a litematic". There are three ways to attach one:

- drag it from Explorer or a file manager onto the chat;
- use the attach button;
- copy it in Explorer and paste it into the composer.

Dragging uses `AssistantDropZone`
([`lib/features/chat/widgets/assistant_drop_zone.dart`](../lib/features/chat/widgets/assistant_drop_zone.dart)),
built on the `desktop_drop` package. It works on Windows, Linux, macOS and
Android, and does nothing on iOS. A drop goes through the same filtering as a
paste (`_attachFromOutside` in `chat_page.dart`). Folders are skipped, and
the three-attachment limit still applies. The zone is only switched on in
the chat view on Orbit or Nova. The model never reads the file. All it sees is the file's
name, format and size, plus the formats it can be turned into. It calls
`convert_file` with the file's name and a target format. Luma then runs the
converter locally and the result appears in the chat and in the Artifacts
library.

| Kind | Reads | Can become |
| --- | --- | --- |
| Picture | png, jpg/jpeg, webp, gif, bmp, tif/tiff, ico, svg | png, jpg, bmp, tiff, ico |
| Audio | mp3, ogg, flac, m4a, wav, aac, opus, wma, aiff | mp3, ogg, m4a, aac, flac, wav |
| Video | mp4, mov, mkv, webm, ogv, mpg/mpeg, m4v, avi, flv, wmv | mp4, mov, m4v, webm, ogv, mpg, mpeg, and audio only: m4a, mp3, ogg, aac, flac, wav |
| Minecraft schematic | schem, litematic, bp, schematic, nbt, mcstructure | any of the others |

A file is never offered its own format as a target. Lossy audio (mp3, ogg,
m4a, aac) takes an optional `quality` of `smaller`, `balanced` (the default)
or `high`, which match the converter page's presets.

**How it works**

- **Attaching.** Audio, video, schematics and the pictures that aren't image
  attachments (bmp, tiff, ico, gif, svg) are attached as a *local file*
  (`AssistantAttachment.localFile`). This is a reference to the file where it
  already is, with no bytes copied. The same happens to a png/jpg/webp over
  4 MB, which used to be refused. For these files there is no 4 MB limit.
- **What the model sees.** A local file's `<luma_attachment>` holds its name,
  format and size, says the file stays on the device, and lists the targets.
  The local path is stored in the message's metadata so the tool can find
  the file, but it never appears in the prompt or in a tool result.
- **Small pictures** (png/jpg/webp up to 4 MB) are still sent as images, so
  "what's in this photo" keeps working. They also remember their path and
  can be converted. With a model that can't see images they are sent as a
  local file instead of being refused.
- **Running it.** `FileConversion`
  ([`lib/features/converter/file_conversion.dart`](../lib/features/converter/file_conversion.dart))
  puts the converter's tools behind one call. Pictures go through the `image`
  package (SVG is rasterised first), schematics through `SchematicService`,
  and audio and video through the local ffmpeg (`Ffmpeg.transcodeToFile`),
  which streams from the original path. Pictures and schematics are read into
  memory and capped at 256 MB. Audio and video have no cap.
- **Results** go to the Artifacts folder through
  `AssistantArtifactStore.newFile` / `registerFile`. The model gets the new
  file's name, format, size and any lossy-conversion notes, never its path.
- **Errors come back as statuses, not crashes:**
  - `needs_info`: no attachment has that name. The message lists the ones
    that exist.
  - `invalid`: that target isn't possible for this file.
  - `unavailable`: the file was moved or deleted, or ffmpeg is missing. The
    user can set ffmpeg up from the Converter page.
  - In every error case any half-written output is deleted.
- **Across devices.** Chats sync, but the files don't. A synced chat on
  another device still shows the attachment, and converting it there returns
  `unavailable` and asks the user to attach the file again.

## When a tool is offered

`ChatController.sendMessage` builds `toolSchemas` for each turn:

- **Plan mode:** no tools.
- **Deep research and Ultra Reasoning:** only `web_search`.
- **`web_search` is offered only to the on-device model**
  (`localAssistantSchemas`). Cloud models get `schemas`, which leave it out,
  and `runTool` refuses the call from them as well.
- **`remember`** is offered only while memory is switched on.
- **File tools need Orbit or Nova** (`assistantFilesAllowed`). These are
  `create_artifact`, `generate_qr_code`, `convert_file` and the Office tools.
  `runTool` checks the plan again on every call. On the server,
  `server/lib/assistant_files.dart` strips these tools from Free-plan
  requests and counts them as file use.
- **The three Office tools** are never given to the on-device model: its
  context is too small for them.
- **`convert_file`** is offered only when the chat holds a convertible
  attachment, in this message or an earlier one. A file attached earlier can
  be converted again later.

## Tests

- `test/assistant_convert_file_test.dart` covers `convert_file`:
  - format lists and a real picture conversion;
  - local-file attachments and keeping the path out of the prompt;
  - the error statuses;
  - the server's file-tool lists;
  - the controller offering the tool only when it should and running it
    end to end.
- `test/assistant_drop_zone_test.dart` covers the drag-over panel, the drop
  handing over files (folders skipped) and the disabled state.
- `test/assistant_projects_artifacts_test.dart` covers `create_artifact`,
  `generate_qr_code` and the plan gate.
- `test/assistant_office_workbench_test.dart` and `test/stock_images_test.dart`
  cover the Office tools.
