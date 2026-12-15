# The document runner

Builds the files of the three Office benchmarks (Excel Workbook, PowerPoint
Deck, Word Document). `../lib/document_benchmarks.dart` is luma-sync's side.

1. A model replies with a Python script in an HTML envelope. luma-sync writes
   it to `/opt/luma-document-jobs/<id>.job.json`. Uploading a finished
   `.xlsx`, `.pptx` or `.docx` from the dashboard skips to step 3.
2. `runner.py` runs the script as an unprivileged user in an empty folder. It
   must save `output.<ext>`.
3. The file is checked (no macros, nothing linked from outside), LibreOffice
   turns it into pages, and `<id>.result.json` goes back with the file, its
   page pictures and a few counts.
4. luma-sync wraps those in one viewer page, stored like any other scene.

The script is untrusted code. The container has no network, a read-only
image, none of luma's data or keys, and shares only the job folder, which the
user running scripts cannot open.

## Starting it

The dashboard's **Update & restart server** builds and starts it. By hand:

```sh
docker compose up -d --build document-runner   # in server/
docker compose logs -f document-runner
```

The image holds LibreOffice, so the first build downloads several hundred MB.

## Changing it

- Library versions: edit `requirements.txt`, and the versions named in
  `../lib/document_benchmarks/prompts.dart`.
- Tests: `python -m unittest` in this folder.

## Files made with luma's tools

The Longitude tests send no script but a list of tool calls (`tools` in the
job). `luma_tools.py` builds the file from all of them, as the same
unprivileged user, and reports an outline, layout warnings and the text back.
Every call is checked; a bad one fails with a sentence the model can act on.
Test it with `python -m unittest` (needs `requirements.txt` for the builds).
