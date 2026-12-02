# AI benchmark scenes

The AI Usage plugin's **Tests** tab (Pagoda Test, Engine Test) used to ship
every benchmark scene inside the app bundle. Those scenes are megabytes of
HTML the app has to download, install and update whether anyone opens the tab
or not — so they live here now, on the server, and the app fetches them on
demand and caches them on disk.

## Layout

```
server/benchmarks/
  manifest.json        the roster: id, test kind, model name, description
  scenes/              one self-contained HTML or GLB file per scene
  weapon_skin/         shared AWP mesh and viewer template for Weapon Skin
  previews/            optional PNG thumbnail per scene (<id>.png), plus one
                       generic tile artwork per test kind
                       (<kind>-preview.png) shown while a scene has none —
                       a failed render (solid colour, loading screen, consent
                       wall) is worse than no thumbnail, so delete those
                       instead of checking them in
```

`scenes/pagoda.html` is the base template new Pagoda scenes are built from.
It is not served (its name matches no benchmark id).

## How serving works

`server/lib/ai_benchmark_store.dart` overlays `<dataDir>/ai_benchmarks/` on
top of this directory: a file the operator dropped into the data directory
wins, everything else falls back to what is checked in here. The manifest is
rebuilt from disk on every request, so there is no refresh or rescan step.

## Uploading from the admin dashboard

Maintenance tab → **AI benchmark scenes** → *Upload test…* takes the file
plus the test, company, model and reasoning effort, derives the id
(`keyboard_sonnet55_high`) and display name (`Sonnet 5.5 (High)`), and:

1. saves it to `<dataDir>/ai_benchmarks/uploads/` with its stanza in
   `uploads.json`, so the app lists it at once;
2. with `LUMA_BENCHMARK_GITHUB_TOKEN` set (see `server/.env.example`),
   commits the scene and the updated `manifest.json` as one commit to the
   dedicated benchmarks repository
   ([Hyperlinkhyper1/Luma-App-Benchmarks](https://github.com/Hyperlinkhyper1/Luma-App-Benchmarks)),
   at `scenes/<id>.<ext>` and `manifest.json` in its root;
3. renders its banner if it has none.

Uploads never commit to this repository. The server's token can only write
to the benchmarks repository, because a token with write access here could
change `lib/` and ship it to every client through the auto-release and the
silent updater. The server refuses to publish if `LUMA_BENCHMARK_GITHUB_REPO`
points here.

So an upload stays an upload in `<dataDir>/ai_benchmarks/uploads/` — on a
volume that survives redeploys — rather than coming back as a seed file.

## Publishing from the benchmarks repository

The server also reads that repository back (`lib/benchmark_repo_sync.dart`):
at startup and every 5 minutes it checks the branch head, and every scene
file a commit changed since the last check replaces the server's copy in
`uploads/` and gets its banner re-rendered. The dashboard's **Pull from
GitHub** button (Tests → AI benchmark scenes) does the same at once and says
what it imported. After the server is deployed with repository sync enabled,
push the scene and its `manifest.json` entry to the configured benchmarks
branch. Use **Pull from GitHub** for an immediate check, or wait for the next
automatic check. **Update & restart server** updates the app repository.

- Only files the repository changed since the last check come over, so a
  server-side edit whose GitHub commit failed is never overwritten by the
  older repository copy.
- The first check imports new listed scenes and keeps existing server copies.
  The repository was filled by a bulk import, so commit dates cannot say
  which copy is newer.
- A scene the server doesn't have comes over only once `manifest.json` lists
  it. The pull status lists scene files that are still missing a manifest
  entry. For Claude runs, merge the metadata with `_claude_runs/add_entries.py`
  in the benchmarks repository before pushing the manifest.
- A file an operator dropped into `<dataDir>/ai_benchmarks/` by hand always
  wins and is never replaced.

What was seen lives in `<dataDir>/ai_benchmarks/repo_sync.json`; delete it
to make the next check record a fresh baseline.
To make one part of the seed baked into the image, copy it from the
benchmarks repository into this folder by hand, review it, and commit it
like any other change. An upload wins over the seed only while it is newer. The company is stored as an optional `vendor` key; without one
the app still works the company out from the model name.

## Adding a scene by hand

The **AI benchmark banners** card's top-right cog configures an on-demand
render repair model on a server API key. Saving settings accepts its current
token prices and sets a maximum estimated cost per attempt (default $0.25).
Unknown prices, price increases and an input too expensive for that limit
block calls; OpenRouter also receives the accepted token-price caps.

After a render fails, **Repair once** makes one model call with only that
HTML and its recorded render error. It requests minimal exact edits, checks
the candidate in an isolated renderer directory, and saves only a passing
candidate. The original is backed up under `<dataDir>/benchmark_repairs/`;
the existing model label and roster metadata are preserved. Reported usage,
including failed repairs, enters the AI Usage feed of `aydenjue@outlook.com`.
Binary GLB files are unsupported. Rendering, uploads, startup and saving
settings never schedule an AI repair; there are no automatic retries.

### Weapon Skin

Run **Weapon Skin** from **Add benchmark**, or use
[the exported prompt](prompts/weapon_skin.md) and upload the resulting HTML
as a Weapon Skin test. The submission supplies the skin recipe. Luma applies
it to the shared AWP model and saves the assembled viewer for the app and
banner renderer.

The [editable Blender source](../../benchmarks/weapon_skin/awp.blend) and the
runtime mesh can both be rebuilt with
`blender --background --python tool/weapon_skin/build_awp.py` from the
repository root.

The Luma app downloads the AWP from
[Valve’s CS2 Workshop resources](https://www.counter-strike.net/workshop/workshopresources)
the first time you open a Weapon Skin result and stores the verified mesh
on your device. Previously saved results open in the current viewer with
their original recipes. A standalone viewer can also open
`weapon_snip_awp.obj` through **Load CS2 AWP**.

Banners show the same thing. The renderer's network is sealed off, so the
server fetches that same verified file itself (`lib/workshop_awp.dart`,
cached in `<dataDir>/cache/weapon_skin/`, never served to clients) and
embeds it in the page it hands the renderer, which then uses the recipe's
`workshopArt`. If Valve is unreachable the banner falls back to the bundled
stand-in mesh with the generic `art`; the render's notes say which mesh was
used (`mesh: CS2 Workshop AWP` or `mesh: stand-in AWP`).

### Registering a finished scene directly

1. Drop the scene in as `scenes/<test>_<model>.html` (`pagoda_…` or
   `engine_…`), fully self-contained (inline JS/CSS — the app loads it from
   disk with no network beside it).
2. Optionally add `previews/<test>_<model>.png` (16:10 crops best), or let
   the admin dashboard render it: Maintenance tab → **AI benchmark banners** →
   *Render missing banners* shoots every scene that has none, one by one;
   *Re-render all* redoes them all. Pagoda banners come out consistent
   whatever the scene: fast-forwarded to its brightest time of day and
   framed as the whole garden from an elevated three-quarter angle (see
   `server/tool/`). Rendered banners land in
   `<dataDir>/ai_benchmarks/previews/`, overriding the checked-in ones.
3. Add one stanza to `manifest.json` (or to
   `<dataDir>/ai_benchmarks/manifest.json` to override without touching the
   checkout):

```json
{"id": "pagoda_mymodel01", "kind": "pagoda", "model": "My Model 01",
 "description": "My Model 01 voxel garden benchmark"}
```

The next `GET /api/v1/ai-benchmarks` lists it; no restart needed. Scenes on
disk that the manifest doesn't name still show up (with a derived label), but
prefer the manifest — that is where the display name and description live.

In Docker the checked-in files are baked into the image under
`/seed/benchmarks`; the data volume starts empty and overrides per file.
