# Repository Guidelines

## Project Structure & Module Organization

`luma` is a Flutter desktop/Android utility app. State is managed via the **Scope pattern**: each feature exposes an `InheritedWidget` (`*Scope`) that holds a repository, initialized in `main.dart` and nested at the widget tree root. Repositories own all business logic; widgets read from them via `context.dependOnInheritedWidgetOfExactType`.

```
lib/
  main.dart                  App entry: initialises all DBs, repos, SyncService, PeerSyncController, nests all Scopes
  theme/luma_theme.dart      LumaPalette design tokens + ThemeData factory
  app/
    background_memory.dart   Gives memory back while the window is in the tray or minimised
    app_shell.dart           Navigation shell (rail + IndexedStack); _pluginPageFor() maps plugin IDs → widgets
    nav_rail.dart            Desktop rail destinations; bottom_nav.dart is the phone equivalent
    server_account_gate.dart Placeholder page shown instead of a server-only plugin
    update/                  Self-update via GitHub Releases (check → download → silent Inno installer on Windows)
    widgets.dart             Shared UI primitives (cards, pills, StreamData…)
    home_widgets.dart        Android 1x1 home-screen widget per plugin: paints each plugin's icon on
                             the accent and syncs it to the native provider (PluginWidgets.kt)
                             Each phone-usable plugin also has its own launcher widget, generated
                             by tool/plugin_widgets/ (45 of them, plus the "pick a plugin" one)
  account/                   Account + plan UI (plan.dart holds kPlans: storage, sync and family limits)
    stats_section.dart       Account's Stats tab: lifetime money totals + the travel map card
    travel/                  World travel map (bundled outline in assets/world/, picked countries in SettingsController)
  family/                    Family groups: repository, scope, invite dialog, in-app inbox
  features/
    chat/                    The Assistant. providers/ holds one client per AI provider + the
                             Aurora/Nebula/Pulsar modes; keys live encrypted in ai_key_store.dart
      account/               Sidebar account menu → Usage, Settings (Chat/Memory/User), Agents
      memory/                Memory, user profile and chat prefs; the automatic, every-plan
                             `assistant_memory` sync collection, fed into the system prompt
    converter/               File converter; platform-split via _io.dart / _stub.dart / _web.dart suffix pattern
      tools/                 One screen per tool; the hub tiles in converter_page.dart map to these
      schematic/             Minecraft block formats: a read/write NBT codec, block tables, and
                             formats/ with one reader+writer per format, all going through the
                             shared Schematic model so any format converts to any other
        textures/            Block textures for the 3D preview, read at runtime from the user's
                             own Minecraft install. luma ships no Mojang assets — see below
      video_maker/           Clipchamp-style video editor (desktop). FrameRenderer draws any moment of a
                             project, and preview, thumbnails and MP4 export all use it. Presets
                             are lists of VideoModules (modules/): fields the user fills in plus
                             a paint function of time; add one to kVideoPresets
      corruption/            The file corruptor + fixer pair. Damage is a list of DamageOps that
                             know how to undo themselves, recorded in a .lumafix sidecar; the
                             fixer either replays that or falls back to repairers/, one
                             structural repairer per format family
    home/                    Dashboard home page
    notes/                   Simple notes (JSON store, no drift)
      notebook/              NotebookLM-style notebooks: sources cut into numbered passages
                             (notebook_passages.dart), a chat and studio that may only use
                             those passages and cite them, all through NoteAiService so it
                             counts toward the AI limit. Own JSON file and sync collection,
                             merged per notebook
    passwords/               AES-encrypted vault (drift DB + PasswordCrypto)
    plugins/
      installed/<id>/        One sub-directory per plugin with its own DB, repository, scope, and page widget
      plugin_catalog_service.dart   Fetches plugins/registry.json from GitHub
  finance/                   Personal finance (drift SQLite); amounts stored as integer cents
  l10n/                      ARB files + generated localizations (en, nl, fr, es, zh); config in l10n.yaml
  profiles/                  A folder, databases and keys of its own for every account on a device
  p2p/                       Wi-Fi/LAN peer sync (nsd + WebSocket protocol)
  pet/                       The luma pet: Ctrl+Shift+Space quick launcher. A global
                             hotkey shrinks the one desktop window into a small
                             always-on-top panel that searches every page and
                             installed plugin, then restores it exactly
  settings/                  SettingsController (shared_preferences-like, ChangeNotifier)
  storage/                   StorageGuard: local-disk-usage display only, no cap
  sync/                      Server sync (SyncService coordinates multiple SyncCollection adapters)
    server_access.dart       The app-wide gate: no luma-server traffic without an approved account
windows/luma_apo/            Audio Tools' system-wide mic EQ: an APO DLL audiodg loads onto a mic
                             (so Discord hears the EQ with no virtual cable) and the elevated
                             luma_apo_setup.exe that installs it. test/apo_test.cpp drives it
                             like the audio engine does; the eq.bin layout mirrors system_eq.dart
minecraft_client/            The Luma Client: a Fabric mod (Java, Gradle) with luma's own Minecraft main
                             menu, HUD and zoom. Its built jars, one per release, are in assets/minecraft_client/
island_game/                 Heirloom Island: the Unity game the plugin of that name downloads and starts
server/                      Standalone Dart HTTP server; deploy via docker-compose
  agent_runner/              Isolated container of coding-agent CLIs (OpenCode, Kilo, Gemini CLI, …)
                             for free Add benchmark runs; talks to luma-sync only through a job
                             folder (lib/agent_jobs.dart). Scenes are tagged harness api/agent
  document_runner/           Isolated, network-less container for the Excel/PowerPoint/Word benchmarks:
                             runs the model's Python script and draws the file's pages with
                             LibreOffice; lib/document_benchmarks.dart is luma-sync's side
  blender_runner/            Isolated, network-less headless Blender: runs the model's bpy script and
                             returns the .glb, for "Add models" and the Cathedral benchmark;
                             lib/asset_models.dart is luma-sync's side
  arena_browser/             Isolated container with one ordinary Chromium, streamed over VNC to
                             /admin/arena and used there by hand for arena.ai matches;
                             lib/arena_browser.dart unpacks what was downloaded. arena.ai's terms
                             allow one account and no automation: never drive or read the page
plugins/
  registry.json              Catalog of available plugins (fetched at runtime)
  <id>/manifest.json         Per-plugin metadata
```

Plan limits live in `lib/account/plan.dart` and are enforced in three
different places: storage quota **server-side** via `kPlanQuotaBytes` in
`server/lib/store.dart`, sync-collection count by
`SyncService.enableCollection`, and family size **server-side** by
`kFamilyMemberLimit` in `server/lib/family_store.dart` — change one and the
other must follow.

**Server access is gated.** Nothing in the app may reach a luma server until
this device is signed in to an *approved* account (email verified, or approved
from the admin dashboard). Two layers enforce it:

1. Call sites check `SyncService.serverReady` — never `signedIn` — before
   doing any server-backed work.
2. Their HTTP goes through `GatedServerClient` (`lib/sync/server_access.dart`),
   which refuses to open a socket while the gate is shut. The only exceptions
   are the account handshake itself (`ServerAccessGate.accountSetupPaths`)
   and the approval re-check (`SyncApi.approvalCheck`, path
   `ServerAccessGate.approvalCheckPath`), which a device that still holds a
   token but was put back to "waiting for approval" sends once a minute so it
   reopens on its own once approved. The server answers a pending account
   with `account_not_approved` and nothing else.

The Luma Client asks the server about other players' outfits from inside the
game, with a pass the app leaves in `minecraft/cosmetics-pass.json` and deletes
as soon as the gate shuts (`CosmeticsPass`). Without that file it sends nothing.

**A round of sync runs every ten seconds, so it has to cost nothing when nothing changed.** A collection
whose `reportsEveryChange` is true is left alone until its `changes` stream fires or the server has another
version (`SyncService._isSettled`), with a full comparison every ten minutes to be safe. So a write to a synced
drift database has to go through drift, or name its tables in `updates`. What hangs on `onSyncCompleted` runs
just as often: ask the server with an ETag and don't read whole tables. `test/sync_quiet_rounds_test.dart`
guards it.

**Every account has its own data on a device** (`lib/profiles/luma_profiles.dart`). `LumaProfiles.open` runs first in `main` and points
`getApplicationSupportDirectory` at the open profile, so databases, files and `SecureSecretStore` keys are apart without a feature doing
anything. The first profile is the app support folder itself, the others are in `luma_profiles/`. Another account signing in, or signing
out, restarts luma: never swap the data of a running one, because repositories and singletons hold on to it. Only what is the same for
everyone (downloaded programs, models, Minecraft's own files) may use `getSharedSupportDirectory`, and a file saved in the user's
documents goes through `getProfileDocumentsDirectory`. `test/luma_profiles_test.dart` guards it.

Plugins that are useless without the server are listed in
`AppShell.serverOnlyPlugins` and render a `ServerAccountGate` instead of their
page until an account is approved.

**No Minecraft assets are bundled.** The schematic preview's block textures
are Mojang's, so they are never committed or shipped. `converter/schematic/
textures/` finds a client jar or resource pack already on the user's machine
(luma's own launcher plugin, `.minecraft`, or a third-party launcher) and
reads the textures and block models out of it at runtime. When there is
nothing to borrow, `texture_downloader.dart` can fetch the vanilla client jar
from Mojang's public CDN on request — the same unauthenticated endpoint the
launcher plugin uses, cached to the shared `<app support>/minecraft/versions/
<id>/<id>.jar` so the two never download it twice. That fetch is always the
user's explicit choice, and the fallback is still flat per-block colours.
Keep it that way: nothing Mojang-owned enters the repo or a build artifact.

The Text Library plugin's Minecraft hall (`assets/text_library/scene/`)
follows the same rule. The page asks the app for the files it wants;
`text_library/minecraft/vanilla_assets.dart` reads only textures and font
definitions out of the user's jar at runtime and hands them over as base64.
With no jar, the page paints its own look-alike textures (`textures.js`) and
uses luma's own pixel lettering (`pixelfont.js`), which it turns into a real
TTF so the book editor can be a plain contenteditable. The page loads
three.js from `assets/airline_tycoon/scene/vendor/` rather than a copy.

The hall's basement classroom (`classroom.js`, Nova only) runs on the
server's classroom tutor (`server/lib/classroom.dart`, model picked on the
admin dashboard's Assistant tab). Every question and every check is a fresh
model call carrying only the tutor's instructions and the lesson (country,
school, year, level, subject, book, chapter, paragraph, topic), plus the
earlier questions' text to avoid repeats; never a chat history. Keep it that
way. An account sets its country once; only the Users tab's Actions menu can
reset it.

**The Minecraft launcher's Home** shows Mojang's key art for the instance's
version (`minecraft_launcher/logic/key_art.dart`). The same rule holds: the
device downloads the official wallpaper from minecraft.net once and keeps it in
`<app support>/minecraft/key_art/`; no picture goes into the repo, a build or a
marketplace screenshot. For a new update, add a `KeyArt` at the top of
`kKeyArt` with its archive from minecraft.net/collectibles. Until then its
instances use the hero image of Mojang's own launcher feed. The setting
`LauncherPrefs.keyArt` turns it off, and nothing is fetched before that
setting has loaded. Every other page has the same art behind it, heavily blurred
(`KeyArtBackdrop.blurred`), so a new launcher page leaves its own background
transparent.

**An instance's Overview** is flat and quiet, with the game in its pictures only:
`playtime_landscape.dart` turns playtime per day into ground, `pixel_kit.dart` has the panels
and buttons. Its block and item pictures come out of the user's own jar at runtime
(`McTextures`), with blocks luma paints itself when there is none, so the same rule holds: none go into the repo or a marketplace
screenshot. The landscape does not move, and hovering must not draw it again.

**The Luma Client** (`minecraft_client/`) is the in-game half of the Minecraft
launcher, with one jar per Minecraft release (26.2, 26.3, 26.4). The app bundles
the built jars, so after any change run `./gradlew installAsset` there and commit
`assets/minecraft_client/luma-client-<release>.jar` with it. `LumaClient`
(`minecraft_launcher/logic/luma_client.dart`) unpacks the right one and passes it
with `-Dfabric.addMods`: never copy it into an instance's mods folder. A vanilla
instance borrows Fabric for the launch and stays vanilla.

All releases share `src/`. What Minecraft changed between them is in `glue/`
(package `cc.lumaapp.client.mc`), and `versions/<release>/gradle.properties` says
which glue a release uses and which classes have another name there. A new release
needs a folder in `versions/`, a line in `settings.gradle` and one in
`LumaClient.oldestLoaders`. Only the Fabric API modules nested in the jar may be
used, and the menu's village is drawn with the player's own block textures, so no
Mojang files go in. Other mods add their buttons to Minecraft's own title screen, so
`GameMenu` keeps that one click away. `./gradlew :mc26.2:runClientGameTest` opens a
real game, clicks through it and leaves pictures in
`versions/26.2/build/run/clientGameTest/screenshots`; run it for every release.

The village has a `Look` (`scene/`): a `Season` and a `Weather`. The season is the one
outside, by the date on the player's computer and turned round for time zones south of the
equator, unless the player chose one on `SettingsPage.LUMA`. Both are baked into the
village's mesh, so a change builds a new one while the old one stays on screen. `Night`
draws the sky and what is in the air: the weather, or with `Weather.SEASON` the season's
snow, petals, fireflies or leaves. Lightning is one soft flash, and none with Minecraft's
own "Hide Lightning Flashes" on: keep it that way. `-Ponly=seasons` leaves a picture of
each season and weather.

The village's three houses are shops (`scene/Shop`) that sell the Wardrobe's cosmetics, each its own places of the
body. A click on a house sends the player in (`menu/Stroll`), and `menu/ShopScreen` is the inside (`scene/ShopRoom`), with
other pieces on the mannequins every day. `PlaceMesh` builds the village and the shops alike, and `Ground` finds the way
over their blocks, so a new block in the village may not close off a door: `PlacesTest` walks every route in every season.
What is only tried on is never saved or shown to others. The skins of the mannequins and shopkeepers are luma's own
(`dart run tool/minecraft_cosmetics/shop_skins.dart`). `-Ponly=shop` runs just the shops, with a made-up luma app.

The client has its own settings (`menu/SettingsScreen`, one `SettingsPage` per tab) and
resource packs (`PacksScreen`). They take the place of the game's from the main menu and
the pause menu, unless `ClientConfig.ownSettings` is off. The lists of options are read
from Minecraft's own screens through the access widener, so never copy such a list: a
release that adds an option then shows it by itself. A new client option goes on
`SettingsPage.LUMA`. The packs go through the game's `PackSelectionModel`. Minecraft's
own options stay reachable under More, because other mods add their buttons there; Sodium
and Iris get a link (`Neighbours`). A new icon has to be added to `icons.otf` as well.
The packs screen can download resource packs and shader packs (`DownloadPacksScreen`, `packs/`) straight from
Modrinth, which is asked only while that screen is open. `Modrinth` takes files from Modrinth's own CDN only, with a
plain `.zip` name, and `Downloads` gives a file its name once its SHA-512 is right and never replaces one that is
there: keep it that way. A search's pictures are WebP, which Java can't read, so the originals come from `/projects`.
Nothing is recorded for the launcher, which finds new files in the folders itself. `-Ponly=packs` tests it with a
made-up catalogue, `-Ponly=modrinth` with the real one.
The overlay editor (`ClientSettingsScreen`) edits the placements in place and saves when it
closes; Cancel copies the old ones back. `-Ponly=editor` runs just that screen.
The overlay (`hud/`) is pixel art: `Boxes` and `PixelIcon` draw it in whole pixels of the game's font (`Canvas.pixels`), flush with the
edges of the screen. Parts placed in exactly the same corner or middle of an edge are lined up next to each other by
`HudOverlay.layout`, so a new part only needs the corner it starts in.
The song that is playing (`media/`, Windows only) is on the menu's card and in the overlay part
`HudModule.SONG`. Its buttons (`SongPlayer`) work while the chat is open. It is only read while something asks for `NowPlaying.track()`, and never sent
anywhere. `-Ponly=song` runs just that test, with made-up songs.
`-Ponly=settings` runs just these screens, and `-Pmods=a.jar;b.jar` adds mods to that
game.

Screenshots can be larger than the window (`screenshot/`, `ClientConfig.screenshotSize`).
`SizedScreenshot` gives the window another size for one frame, draws that off screen, saves it
and puts the size back before the next frame shows. It has to do what `Minecraft.renderFrame`
does, so compare the two for a new release. With Iris it draws a few frames, because shader
packs start over at a new size. `-Ponly=screenshots` takes one at every size.

**The studio** (`studio/`, `menu/CapturesScreen`, `menu/StudioScreen`). F9 captures the world as it is into
`<game folder>/luma-captures/<time>/`: the chunks the client has, entities (players as mannequins), time and weather, and the
distant terrain of Voxy or Distant Horizons. `capture.json` is written last, so a folder without it is unfinished. The main
menu opens a capture as a frozen world of its own, in which the player is only a camera; nothing in it is ever saved, and the
world it came from is never touched. Voxy's data is taken with a RocksDB checkpoint (hard links) and Distant Horizons' with
`VACUUM INTO`, both through reflection, so neither mod is needed. The studio never sends an empty chunk to the client, because
that would replace the distant terrain, and keeps the biome seed, because Voxy names its data after it. `StudioRender` draws
the view several times, each shifted by a part of a pixel, and weaves those into one picture of up to 16K: every part shows the
whole view, so shader packs leave no seams. The pixels wait in a file, not in memory. `WorldFormat` in `glue/` holds what
differs per release. `-Ponly=studio` captures, opens and renders a world, and `-Pmods=` adds the mods to test it with.

The game's own buttons, sliders, switches, tabs and lists are restyled in `widget/`:
`Skin` draws in place of Minecraft's widget sprites and `Labels` sets their text in
Roboto (`font/ui_<gui scale>.json`), so screens of other mods change along. The
client setting `widgets` turns both off.

`widget/Compact` puts the game's own menus outside a world in a panel, at the size of luma's own
screens (client setting `compactMenus`). It lists those screens by name, lowers the GUI scale while one
is open and tells the screen that the panel is the whole window. In a world nothing changes, because the
HUD behind the menu would shrink along. The worlds and servers in such a panel are cards (`Compact.isCard`), and `CardListMixin`,
`ListEntryMixin` and `WorldEntryMixin` make room for them. `-Ponly=menus` runs just that game test, with a few worlds of its own.

**Entities on the graphics card** (`entity/`, client setting `gpuEntities`). Minecraft works out every corner of
every entity model on the processor, each frame. `EntityMesh` keeps a model's shape on the graphics card, a frame
only sends where its parts are, and `EntityBatch` draws all models of one shape and texture at once with
`shaders/core/entity.vsh`. That shader feeds Minecraft's own `core/entity.fsh`, so compare it with Minecraft's
`entity.vsh` for a new release; the draw calls are in `EntityPass` in `glue/`. Models that blend (players, slimes, a
horse's marks) stay with Minecraft, and so does everything else on the same spot, because layers that lie exactly on
each other would flicker. It turns itself off for shader packs, for resource packs with an entity shader of their own
and for mods that change `ModelPart`. `-Ponly=entities` compares the picture with Minecraft's, and
`./gradlew :mc26.2:runBenchmark` measures the frame rate both ways (`-Pmobs=100,300`); close other games first.

**The Wardrobe** (`minecraft_launcher/ui/wardrobe/`, `logic/wardrobe/`) holds luma's own 3D
clothes and emotes next to the skins. `assets/minecraft_cosmetics/` is generated: change a
design in `tool/minecraft_cosmetics/`, run `dart tool/minecraft_cosmetics/generate.dart` and
look at it with `sheet.dart`. All designs are original, so nothing of Mojang or another
launcher goes in. Names are in the catalogue in every app language, because the game shows
them too. The Luma Client carries the same files in its jars, so run `installAsset` as well.

Cosmetics have the skin's pixels: `Studio.settle` gives every box one texel per pixel, on the skin's own seams, and adds the
grain. Draw at that size (`detail` above 1 is reduced and loses small shapes), and use `Studio.relief` for a drawing with an
outline, so it is closed all round. Only pets, auras and creatures on a shoulder are finer (`Design.density`). Run
`dart run tool/minecraft_cosmetics/audit.dart` for holes and loose pieces, and `sheet.dart` with `--turn=180` and `--tip=-38`
to see the other sides.

A texture that moves (`half_void`) is a strip of `frames` pictures below each other, shown
`frameTime` seconds each; its paint asks `Studio.moment` how far along it is. A new place to
wear something goes in `CosmeticSlot`, `Slot.java` and the server's `kCosmeticSlots`.

The launcher (`avatar_model.dart`, `emotes.dart`) and the client (`wardrobe/Cosmetic.java`,
`Emote.java`, `EmotePose.java`) both work out the shapes and poses: change both. The generator
writes the outcome to `src/gametest/resources/wardrobe.json`, and the game test compares.
A part of an aura that circles the player has `clear`, its distance from the middle (and `ring` when it
goes all the way round): it moves out while a limb reaches that far, so no emote goes through it. That
sum is in `AvatarModel._reach` and `Limbs.java`.
Outfits and the emote wheel are in `<app support>/minecraft/wardrobe.json`, which a running
game reads again within a second, so it is only ever replaced whole.
The client's Wardrobe tab (`menu/ClothesPanel.java`) changes the worn outfit in that same file. Both sides
read it again right before they change it (`WardrobeStore._catchUp`, `Wardrobe.save`), so a new way to change
it has to do that too. The client only offers what `wardrobe-owned.json` lists, which the launcher writes at
launch and after a purchase; buying is only possible in the village's shops (see Lumina). Its pictures (`CosmeticPicture.java`) use the views of
`wardrobe_views.dart`: change both. `-Ponly=clothes` runs just that tab.
`-Ponly=wardrobe` runs just that game test; `test/minecraft_wardrobe_test.dart` guards the rest.

**Seeing each other's outfits and emotes** (`wardrobe/OtherPlayers.java`, `SharingServer.java`,
`server/lib/minecraft_cosmetics.dart`). While other players are near, the client asks the
server every ten seconds what they wear and sends its own outfit when that changed. Alone, or
with `ClientConfig.shareCosmetics` off, it sends nothing. Keep these rules: the game only gets
the pass, never the account's token, because any mod can read what the game has; an outfit is
only accepted for a Minecraft account that Mojang confirms (the server makes the challenge, the
client joins it, the Minecraft token never goes to luma); and the server drops what the account
did not buy (`mayWearCosmetic`). The server keeps outfits, not who asked about whom.

Emotes go over a WebSocket (`SharedEmotes.java`, `server/lib/minecraft_emotes.dart`), open
only while others are near. The game that plays one names who may see it, so nobody can ask
what someone is doing, and the server forgets it once it is over. A game that disappears has
its emote ended by the server. `server/test/minecraft_cosmetics_test.dart`,
`test/minecraft_cosmetics_pass_test.dart` and `OtherPlayersTest.java` guard it.

**Lumina** (`lib/lumina/`, `server/lib/lumina.dart`) is the moon coin the Wardrobe's
cosmetics and emotes cost. The server alone keeps balances and who owns what
(`<data>/lumina.json`); the app shows its last answer and asks to buy, at the price the
user saw. A purchase is once per account and covers every colour. Every plan adds an amount
a month (`kPlanMonthlyLumina` and `Plan.monthlyLumina`: change both). Nothing runs at the
turn of a month: `settle` adds what is due when the wallet is next looked at, so call it
before and after a plan change. Packs (`kLuminaPacks`, also in both places) can't be paid
for yet: the operator gives Lumina on the dashboard's Products tab or in the Users tab's
Actions menu.

Prices are in `lumina_prices.dart`, an identical copy in the app and on the server, never in
the generated catalogue. A new cosmetic or emote needs one there. Something not owned can be
tried on the launcher's stand but never reaches `wardrobe.json`, and the server leaves it out
of what other players see (`mayWearCosmetic`). `test/lumina_test.dart` and
`server/test/lumina_test.dart` guard this.

The shops in the Luma Client's village pay through the running app, because any mod can read what the game has: never
give the game a token or let it ask the server itself. After the player's yes the game (`wardrobe/LuminaShop.java`) leaves
`request.json` in `minecraft/lumina-shop/`, and `GameShop` (`logic/wardrobe/game_shop.dart`) buys it with the signed-in
account and writes `answer.json`. `wallet.json`, with the balance and prices, is only there while someone is signed in.
Whoever renames a request owns it: the game takes one back after six seconds and the app ignores old ones, so nothing is
bought after the player was told that it failed. `test/minecraft_game_shop_test.dart` guards it.

**Starting an instance checks as little as it can.** `VerifiedFiles` (`logic/verified_files.dart`)
keeps the size and date of every shared game file whose hash was right, in `minecraft/verified_files.json`,
and only hashes one again when those changed. The Forge and NeoForge installers only run when
`ForgeStyleInstall` (`logic/forge_style_install.dart`) has no record of a finished install, or a file it
made is gone. A version JSON alone is no proof: the installer writes it first.
`test/minecraft_verified_files_test.dart` and `test/minecraft_forge_install_test.dart` guard both.

**Memory of a game** (`logic/memory_arguments.dart`). At launch luma adds the two options that save memory from
the `default-user-jvm` list in Mojang's version file, and only for luma's own Java, because Java won't start with an
option it doesn't know. The rest of that list (ZGC, touching the whole heap) takes more memory: leave it out. With
Voxy installed on a card under 12 GB that isn't NVIDIA's it also limits Voxy's buffer, which is otherwise always 4 GB
and ends up in the computer's own memory. All of it goes before the player's own arguments, so theirs win.
Mojang's launcher gets the same, because it uses its own Java. Any other launcher only gets the Voxy limit
(`MemoryArguments.addedTo`), because luma can't tell which Java it uses.
`test/minecraft_memory_arguments_test.dart` guards it.

**Linked Minecraft instances.** An instance imported with "Play from the original
folder" has `McInstances.linkedDir` and runs in another launcher's folder.
`McPaths.instanceDir` and `instanceSubDir` return that folder, and throw
`LinkedFolderMissingException` when it is gone instead of creating it again.
`McPaths.ownDir` is always luma's own folder: logs, natives, icons and everything
else only luma needs goes there, and it is the only instance folder that may be
deleted. "Move into luma" (`logic/instance_mover.dart`) is all or nothing: a failed
move puts every file back, and an original is only deleted once every copy was compared
with it. `test/minecraft_linked_instance_test.dart` guards both.

**Moving or copying a player's files** goes through `SafeCopy` (`logic/safe_copy.dart`): a
plain `rename` or `copy` in Dart replaces a file that is in its way, and a copy that is cut
off looks like a whole file. A move that was cut off is recorded (`hand_over.json`, with
`returning` on the way back, or `import_move.json`) and `VersionChange.recoverLocked`
completes it with `InstanceMover.finish` before anything uses the files. When both places
have a file and they differ, both stay: a world gets a name of its own, because mixing two
breaks it, and other files go to `.luma-set-aside` in luma's folder. All of it runs in the
`InstanceLock`. `test/minecraft_transfer_safety_test.dart` guards it.

**Launcher-wide game settings** (`logic/shared_game_settings.dart`, `LauncherPrefs.shareKeybinds`,
`LauncherPrefs.shareGameSettings`, `LauncherPrefs.sharedSettingsOff`). Shared Minecraft keybinds
(`key_*` in `options.txt`) and general settings (`options.txt` plus `config/luma-client.json`) live
in `minecraft/shared_options.txt` and `minecraft/shared_luma_client.json`. Before launch, enabled
categories are merged into the instance while preserving per-instance keys (`version`,
`resourcePacks`, `incompatibleResourcePacks`, `lastServer`, `serversJoined`, `takeBackOutfit`), and
when creating a fresh `options.txt` the shared `version` is copied so Minecraft's DataFixer does not
treat modern values as legacy version 0. On game exit, only keys changed during that session (or new
keys not yet in the shared store) are merged back so concurrent instances and mod keybinds from other
packs are preserved. `test/minecraft_shared_settings_test.dart` guards this.

**Changing the version of an instance** (`logic/version_plan.dart`, `logic/version_change.dart`,
`ui/version_review.dart`) also moves its mods and packs, and is all or nothing. `VersionPlanner`
only looks: when a catalogue can't be reached it throws, because a mod without an answer is not a mod
without a new version. `VersionChange.apply` downloads everything to `.luma-version-change/` in the
game folder, writes a journal of every rename, renames, and then changes the records in one database
transaction. That transaction is the turning point: before it `recover` undoes the journal, after it
only the old files are left to delete. Keep that order, and delete nothing of the player earlier.
`recover` runs before Play, before the Content tab reads the folder and before the next change. Work
on an instance's files goes through `InstanceLock`, which does not nest.
`test/minecraft_version_change_test.dart` guards it.

**Data packs belong to a world.** The game only reads them from
`saves/<world>/datapacks/`, so they are browsed and installed from a world's settings
(`ui/world_settings_page.dart`) or the Data packs tab, never into the instance.
`WorldDataPacks` (`logic/world_data_packs.dart`) takes that folder as the truth and only
keeps which project a file came from, in `world_data_packs.json` in `McPaths.ownDir`. On
Modrinth one project can hold a mod and a data pack: always ask for the `datapack` loader
and take the `.zip`. `test/minecraft_world_data_packs_test.dart` guards it.

**The page of a world** (`ui/world_settings_page.dart`) has its map, its settings and its data packs.
The map is drawn from the world's own region files (`logic/world_map/`): `region_painter.dart` reads
chunks of every version, one pixel per block, and never writes in the world. Colours are averages of
the textures in the player's own jar, worked out at runtime (`map_colors.dart`), so none go into the
repo. Finished pieces are kept in `world_maps` in `McPaths.ownDir`; raise `MapColors._look` when the
drawing changes. `WorldLevelFile` changes a setting by replacing only that value's bytes in
`level.dat`, and refuses while the game has the world open: never write that file from a parsed
tree, because mods keep things in it. `test/minecraft_world_map_test.dart` guards it.

**Xaero's World Map in Storymaker.** "New map" can draw a map from what Xaero's World Map saved (`storymaker/ui/xaero_import.dart`).
The reading is in the launcher's `logic/world_map/`: `xaero_maps.dart` finds the maps in every launcher, `xaero_region.dart` reads
the saved regions (versions up to 8.8, a newer one is refused) and `map_picture.dart` draws a part as one JPG. Xaero's keeps no
blocks of a singleplayer world, so that is drawn from the world's own files. All of it only reads.
`test/xaero_import_test.dart` guards it.

**Importing or restoring a world always adds one.** `WorldReader.importWorldZip` never writes
in a world that is there: it unpacks in a `.luma-import-…` folder in `saves`, compares every
file with the zip's checksum and only then gives the world a free name. A backup refuses what an
import would not take, so keep those limits shared. Copying an instance refuses while one of its
worlds is open, and stops when a file of a world can't be read.
`test/minecraft_world_zip_test.dart` guards it.

**Stats from other launchers.** "Import stats" (`logic/external_play_stats.dart`)
reads the playtime the Modrinth App (seconds, `app.db`), Prism Launcher and MultiMC
(seconds, `instance.cfg`) and CurseForge (milliseconds, `minecraftinstance.json`)
recorded per instance; ATLauncher keeps none. It goes in `mc_imported_stats` and only
counts in the overall figures, never in a luma instance's own playtime. A row's
`sourceKey` has to stay the same between scans, or importing again counts the time
twice. `test/minecraft_play_stats_import_test.dart` guards both.

**Stats of all instances in the game.** The Luma Client's Stats tab has "All instances" next
to "This instance". The launcher leaves the overall playtime, the launches, every `saves`
folder and its accounts' ids in `.luma-client.json` (`LauncherTotals`), and
`data/LauncherStats.java` reads the worlds. Minecraft doesn't record in which game mode
something was done, so a world counts as a whole under its own mode (adventure with survival,
spectator with creative). The exception is a world set to creative in which the player mined a lot
(`playedAsSurvival`), such as a copy of a survival server: blocks broken in creative never count as mined. Only the launcher's own accounts count, because a world also keeps
the statistics of everyone who joined it. The tab itself is `menu/StatsPanel`; its blocks
are drawn from the player's own textures (`Canvas.block`). "See all stats" opens `StatsScreen` with every
statistic Minecraft kept (`WorldStats.counts`): a list, and a grid of items and of mobs (`StatsEntries`). Its arrows go through
all instances, this one, each world and each server (`PlaceStats`). There is no world in the menu, so items there have no
components and get only their model, and `Mobs` makes render states by hand; a mob that can't do without a world shows its spawn
egg. A server tells its statistics only when asked, so `ServerStats` asks once a minute while the player is on one, as Minecraft's
own stats screen does, and keeps the answer in `config/luma-server-stats`. It never leaves the computer. Behind one address a
network counts on each of its servers apart; the one with the most playtime is kept. `-Ponly=stats` runs just that game test.

**Playing through the Minecraft Launcher.** `LauncherPrefs.playWith` can hand an
instance to Mojang's own launcher (`logic/official_launcher.dart`). It is optional: Mojang
approved luma's Microsoft app in December 2026, so luma can sign in by itself. That approval
belongs to the client ID, so keep the same one. luma adds an installation to
`.minecraft/launcher_profiles.json` plus a `versions/luma-<instance id>-…` folder, and
the player presses Play there. Never read that launcher's account files, change only
luma's own entry in the list, and write nothing while the launcher is open: it saves its
own list over ours. `test/minecraft_official_launcher_test.dart` guards it.

**Bedrock Edition** (`logic/bedrock_edition.dart`, `ui/bedrock_section.dart`) is only opened, never
installed or changed: it comes from the Microsoft Store and signs in by itself, so it is not an
instance and has no row in the database. `BedrockEdition` finds the game and its Preview in the
registry's list of Store packages, reads the app id Windows starts it by from the package's own
manifest (older ones have another), and watches the process. There is no Stop, because killing it can
lose a world. Its logo is read from the game's own folder, so none goes into the repo or a marketplace
screenshot. On Home a `BedrockChannel.id` can stand in `LauncherNav.featuredId`.
`test/minecraft_bedrock_test.dart` guards it.

**Playing through other launchers.** `LauncherPrefs.playWith` can also be Prism Launcher,
MultiMC, ATLauncher, the Modrinth App or CurseForge (`logic/other_launchers/`, Windows only,
and only the ones that are installed). Those only play from their own folders, so
`LauncherHandOver` moves an instance's files there on the first Play and sets
`McInstances.linkedDir`; choosing another launcher moves them back. `hand_over.json` in
`McPaths.ownDir` tells such an instance from one that was imported as linked, which is started
where it is and never moved. The record is written before the first file moves and the link
after the last, so a move that was cut off is recognised: keep that order. Prism, MultiMC and
ATLauncher start without their window (`--launch`). The Modrinth App's database is only read:
luma opens an empty `.mrpack` with it, finds the instance by that pack's version, and starts it
with the link its own shortcuts use. CurseForge can't be started with an instance, so the
player presses Play there. Never read another launcher's accounts, change only instances luma
added, and write nothing for a launcher that is open. `test/minecraft_other_launchers_test.dart`
guards it.

**Sharing a Minecraft instance.** "Share as Luma file" writes a `.luma` JSON file
(`logic/instance_share.dart`) with the Minecraft version, the loader and the
Modrinth/CurseForge project and version ids of everything installed. It holds no
files, no download addresses and no settings such as JVM arguments, because the
file comes from a stranger: `InstanceShareImporter` asks the catalogues for names,
addresses and hashes. Keep it that way, and raise `_formatVersion` when an older
luma could no longer read a new file. `test/minecraft_instance_share_test.dart`
guards it.

**Storymaker** (`features/plugins/installed/storymaker/`) keeps everything in a story as one kind of row,
a `StoryEntry` with a `StoryKind`: characters, countries, tech, but also scenes and events, whose `groupId` is
their plotline or timeline. Text links entries by name (`[[name]]`), so names are unique within a story and only
`renameEntry` may change one: it takes every link along. Names of kinds, relations and terms are stored, so never
rename those enum values. A drawn map stores its recipe (`StoryTerrain`: seed and brush strokes), so a change to
the noise or the sea level changes the coasts of maps people already drew on. A new map is an empty sheet (`land` 0)
that the user draws, in a `MapStyle`: `modern` is printed in colour and can be shown on a globe (`map_globe.dart`), `pirate`
and `ink` are drawn with a pen (`MapStyle.inked`), and `atlas` is only for older maps with generated land. Never put
generated land in a new map. Everything on the land is a `MapMark`, whose enum names are stored too. `MapCoast` works out
coasts, grounds and relief in an isolate. A forest or mountain range is stored as the stroke it was brushed with;
`MapScattering` works out where every tree stands from that stroke alone, so a change to its spacing or its `_chance` moves
the trees on maps people already drew. Their drawings (`map_symbols.dart`) are luma's own. A new `MapScatter`, `MapSymbol` or
`MapGround` goes at the end of its enum and needs a string in every ARB file.
`test/storymaker_test.dart` guards it.

**Meal chef** (`recipe_book/chef/`, `server/lib/meal_chef.dart`). A menu of one to seven days is made in two steps:
`/ai/meal-chef/plan` chooses the dishes, then `ChefPlanner` has every day cooked by `/ai/meal-chef`, three at a time, so no
answer takes longer than the proxy allows. A swap only cooks the day that changed. Recipes come from the supermarkets' own
websites (`chef_recipes.dart`), read by the user's device: the server never fetches or keeps one, and the chef writes the steps
in its own words. Albert Heijn refuses programs on its recipe pages, so only the names in its public sitemap are used: never work
around that. The chef writes such a dish's whole recipe itself, and it gets no link (`StoreRecipe.isComplete`). A supermarket's photo is saved with the recipe on the device but never published (`LocalRecipe.photoFromSource`).
Deals are asked for per department (`chef_deals.dart`), because a store's plain list of deals starts with games and wine. The
appliances (`kKitchenAppliances`, `kMealChefAppliances` on the server: change both) are saved with the recipes and sync along.
`test/meal_chef_menu_test.dart` guards it, and saves pictures in the folder `MEAL_CHEF_PICTURES` names.

**The Wiki plugin is an offline copy of wiki.luma-app.cc.** The built site
lives in `assets/wiki_site/site.zip`, and `features/plugins/installed/wiki/`
serves it from a loopback server (`WikiSiteServer`) into a WebView. Its
Content-Security-Policy keeps every request on that loopback origin, so the
copy never reaches the live wiki or the sync server (the leaderboards page's
live fetch is blocked and the snapshot's numbers stay). The copy does not
update itself: refresh it with `node tool/wiki_mirror/mirror.mjs` while the
wiki is up, and commit the new zip. `test/wiki_site_test.dart` checks that the
zip still holds the whole site.

**Always-on agent** (`lib/features/chat/agent/`). `AssistantAgentHost` wraps the
shell and owns the one `AssistantAgent`, which holds the `ChatController` every
Assistant screen shares, so it keeps working with the window closed to the
tray. By itself it may only look things up (`AiToolRegistry.readOnlySchemas`);
anything that changes something happens in a chat turn the user starts. Keep
these rules when changing it: nothing looks at the screen before the user
agreed to the explanation (`watchExplained`), watching always shows on the
island, windows matching `hiddenWords` and luma's own window are never
pictured, and pictures stay in memory (`ChatController.sendMessage`'s
`screenshot` is sent but never saved). Background checks count toward
`checksPerDay`. The settings are per device and not synced.

**The Assistant tab's conversations are private**
(`ChatConversations.isPrivate`). `ChatRepository` encrypts their titles, messages
and metadata with `ChatVault` (key in `SecureSecretStore`), and refuses to write
when that key can't be reached: never fall back to clear text. They are kept out
of chat sync, artifact sync, the JSON export and every list under Chat, so any new
reader of `chat_messages` or `chat_artifacts` has to skip `sealed` and
`isPrivate` rows. `test/private_chat_test.dart` guards this.

Memory (`AssistantMemoryRepository`) is encrypted with the same vault. When it
can't be read it must never sync as an empty one: `exportData` throws while it is
locked, and `SyncCollection.copyLost` makes the server's copy win once it is lost
for good. `test/assistant_memory_privacy_test.dart` guards that.

`Companion` (`features/chat/companion/`) is what makes that tab want to get to
know the user. Its opening questions are localized strings picked on the device,
so showing one calls no model; a check-in planned with `get_to_know` is only
announced on the island, never quoted there or in `AgentConfig`. Adding a
`CompanionTopic` needs a string in every ARB file. It must not ask about the
sensitive subjects its prompt rules out.

The Assistant reads what the user has through `agent/connections/`.
`LumaLibrary` turns each part of luma into plain text items for the
`search_luma`/`list_luma`/`read_luma` tools: when a plugin gains data worth
asking about, add a `LumaSource` there. Passwords, secure chats, the card
wallet and the emergency card stay out. Mail goes through `MailRepository`, so
its per-device lock holds, and needs `readsMail`. `CalendarConnections` reads
Google through the calendar's secret iCal address (`ical.dart`) and Outlook
through Microsoft Graph with `Calendars.Read`; links and tokens live in
`SecureSecretStore` and never sync. Google has no Keep API for personal
accounts, so Keep is an import of a Takeout export (`keep_import.dart`).
Everything here only reads.

The island (`agent/island/`, Windows only) is a second desktop_multi_window
engine that draws an `IslandState` and reports taps; it never touches a
repository. Its window is see-through and cut to the island's size with a Win32
region. Nothing in it may have focus until it is opened, because Flutter
activates its window the moment something does.

**Audio Tools' microphone** (`features/plugins/installed/audio_tools/`, Windows only). luma adds no audio driver. It plays the
voice and the soundboard into a device that comes out as a microphone again: a virtual cable, else the "Steam Streaming
Microphone" that Steam installs (`AudioDevices.virtualMicrophone`). Steam's driver passes samples on without converting them, so
its output is opened exclusively, 16-bit stereo at the rate of its microphone side: any other format changes the pitch. While it
is on it is the Windows default microphone (`windows/runner/default_microphone.cpp`). Without luma it is silent, so the user's own
has to come back on every way out: `HeldMicrophone` is saved before the switch, and code that stops luma with `exit` calls
`giveDefaultMicrophoneBack` first. The engine never listens to the microphone it feeds, and trouble with the speakers the user
hears themself on never stops it. `Soundboard` keeps its own copies of the sounds and does not sync.
`test/audio_tools_microphone_test.dart` guards it.

**Breach check** (`features/passwords/breach/`, the second tab of Passwords). Nothing is looked up until the user presses a
button, and a fault is never shown as "nothing found". An address goes to Have I Been Pwned with the user's own key, else to
XposedOrNot; of a password only the first five characters of its SHA-1 hash are sent. The inbox scan goes through
`MailRepository`, so its per-device lock holds: results stay in memory, show only while the account is unlocked, and nothing is
marked read. `BreachMailClassifier` finds companies' own warnings by points, on the device. A new phrase in its patterns also
needs one in `searches`, because the provider only returns mails that hold one of those. Never offer a warning's links: such
mails are often faked. `test/breach_check_test.dart` and `test/breach_page_widget_test.dart` guard it.

**Homescreen Editor** (`features/plugins/installed/homescreen_editor/`, Windows only). The page
edits a `HomeLayout`; `HomescreenController` shows it on the real desktop in a see-through
desktop_multi_window engine that covers the main screen and is cut to its items with a region
(`DesktopSurface`). A taskbar that is always visible has a second such window, which reserves its
room like the Windows taskbar does and hides for full-screen games. Both only draw what they are
sent and never take focus. A window that got its size while hidden draws stretched until its size
changes once more: keep `_refreshSurface`. The preview and the desktop share `view/`, and
`TaskbarMetrics` gives both the drawing and the region, so change a bar's size there.
`windows/runner/homescreen_native.cpp` reads the song, volume, apps, icons and open windows. Hiding
the desktop icons and letting the Windows taskbar hide itself are off until the user asks, and are
put back when it is turned off, the plugin is removed or luma quits. A luma taskbar replaces the
Windows one unless `TaskbarConfig.replacesWindows` is off: the Windows one hides itself, which frees
its room, and its window is hidden too, again each time Windows shows it (`RemoveTaskbar`). It only goes
once luma's own bar is ready, and code that stops luma with `exit` calls `giveWindowsTaskbarBack`
first: never leave a PC without a taskbar. `HomescreenFeed` only asks for
what the layout shows; weather goes to Open-Meteo with nothing but the place the user picked. The
layout holds paths of this PC, so it does not sync. Names in `kSymbols` are saved in layouts: never
rename one. `test/homescreen_editor_test.dart` and `test/homescreen_editor_widget_test.dart` guard
it; the latter saves pictures in the folder `HOMESCREEN_PICTURES` names.

**Heirloom Island** (`island_game/`, `features/plugins/installed/heirloom_island/`, Windows only) is a Unity 6 game in a
window of its own. luma ships none of it: the page downloads one zip whose address, size and SHA-256 are compiled into
`heirloom_release.dart`, so nothing else can be started in its place, and a new game only reaches people with a new luma.
Its folder is `<app support>/heirloom_island`: `game-<version>` may be deleted, `saves` never. The release that holds the
zip has a tag of its own (`heirloom-island-v…`) and must not be marked as the latest, because luma's updater looks there.
`test/heirloom_island_test.dart` guards it.

Every model is a GLB made for this game. `island_game/models/*.py` describe them, and `./models.sh [file or model]` lets a
headless Blender write them to `Glb/`, which is in the repo. The game never reads a GLB: the build bakes them, together with
the textures `Assets/Scripts/Art` paints, to `Resources/Generated` (not in the repo). A material in a GLB is only a name
from `Materials.cs`. `Sheet.Run` draws models next to each other in `Shots`.

The sounds and the music are never generated. They come out of free Unity Asset Store packs, which may be used in a game but
not handed on as files. So `node sounds.mjs` takes them from the packs on this PC to `Resources/Sounds` and
`Resources/Music`, which are not in the repo either: never commit them. Without a music pack there is only ambience.

E opens the bag and F uses things. The tent is a stage of its own (`App.Inside`, `App.Back`) while the island waits, so a
position is only saved when the stage is an `Isle`. Whoever stands somewhere has a `Body`, which the player walks around.
A conversation starts with `Story.Meet` and ends with `Part`; `Talk.cs` moves mouths and hands by the letters as they
appear, so a new line only needs `Say`, with a `Gesture` when it should start with one. `HEIRLOOM_BUILD` picks another
folder to build in while somebody plays.

What stands in the tent and at the camp is `SaveData.placed`. `Furniture` knows how big each thing is and makes all of it anew
after a change; a new thing needs a line in `Furniture.Kinds`, one in `Icons.Poses` and an `item.` text. A sapling is in the
same list and counts as a tree once it is old enough. The hotbar (`SaveData.bar`) only names what is in the bag. A boulder
stays whole on purpose, because the old pickaxe can't break it. `Puppet.Gait` places the feet first and is not smoothed.

An id in a saved game is a place in `Growth.Plant`, so a change there or to an `IslandShape` moves the
trees on islands people already have. Weeds have ids from
100000 on, so more kinds of plants can be added without moving the others. All waiting goes by game time (`Time.deltaTime`, `WaitForSeconds`), or the
self-playing test runs away from it. Every text is in `Resources/strings.txt` in luma's five languages.

In `island_game/`: `./unity.sh Heirloom.EditorTools.Build.Windows` builds, `./unity.sh Heirloom.EditorTools.Check.Islands`
checks that everything on each island can be reached, `./play.sh <name> <island> <language> [chapter]` lets the game play
itself without a window and leaves pictures in `Shots/<name>`, and `./package.sh` makes the zip and fills in
`heirloom_release.dart`.

**Voice typing.** With nothing typed, the Assistant's send button is a mic
(`features/chat/voice/`, the `record` package, 16 kHz mono WAV). The clip goes
to `POST /api/v1/ai/transcribe` (`server/lib/api_transcribe.dart`). The admin
Assistant tab's Transcription card picks the mode: **auto** (the `whisper`
compose service, `server/whisper/`, running openai/whisper-large-v3-turbo on
the CPU, with OpenRouter's model taking over when it is busy, loading, or the
host is past the CPU or memory limit), **provider** (always OpenRouter), or
**server** (always local; recordings queue instead of falling back). The
worker's network is internal-only: its image downloads and converts the model
at build time. `server/test/transcribe_*_test.dart` cover the routing.

**Automod presets.** The Team Clipboard's Discord bot has ready-made slur and
swear filters (`server/lib/team_discord_presets.dart`). The word lists and the
undisguising live on the server only. A team lead (not just anyone with
`botSettings`) can put an OpenRouter decision model behind the swear filter, so
only swearing aimed at a person goes; when the model can't answer, the message
stays.

**Automod notices** (`server/lib/team_discord_notices.dart`). Automod tells the author
about a removal in a DM and in the channel. Discord shows a message to one person only in
answer to a click or a command, so the channel gets a ping with a button, and the button
shows the reason. The ping itself is public: never put the reason in it.

**Honeypot.** The Team Clipboard's Discord bot times out, kicks or bans whoever
posts in a trap channel (`server/lib/team_discord_honeypot.dart`). It must never
act on a guess: only messages someone wrote count (not Discord's join notices),
and the server's owner and anyone whose role can moderate are left alone. When
their roles can't be read, nothing happens. A kick that also clears messages is a
ban that is lifted right away, because Discord only clears messages with a ban.
Each trap holds one embed with the punishment and the number caught. The server
owns that count (`honeypotNotices`), apart from the rules the app saves, and edits
the same message rather than posting a new one.

**Tool-calling benchmarks** (`server/lib/tool_benchmarks.dart`, kinds
`transit_launch` and `scaledown_transit`) give a model one brief and luma's
file tools, and store the whole run as a replay page that looks like the
Assistant. Each call really builds its file: Office files in document-runner
(`document_runner/luma_tools.py`, which replays every call made on a file), the
film in the renderer (`tool/film_render.mjs`). The replay's clock only counts
time a model was working. In `scaledown_transit` the model writes steps;
ScaleDown's Toolcall makes the calls and reviews the files, only ever through its
free OpenRouter id (`kToolcall`): Toolcall Fast and ScaleDown's own API cost money. It is
limited by requests a day, not tokens, so one request turns all steps of a
reply into calls (`make_calls`), one correction covers the steps that are left,
and one review reads every changed file: keep it that way. Both are checked: `scaleDownMismatch` refuses a call that says something its step
doesn't, and `reviewNotes` drops a finding whose quote or evidence isn't
really there. The replay shows the file checks before and after the review;
never feed `checks.dart` to the model or the reviewer, it is the grader. A tool's
arguments live in both `tool_benchmarks/tools.dart` and `luma_tools.py`:
change both. The `late-changes` source replaces figures on purpose, and
`checks.dart` looks for the new ones. OpenAI's reasoning models refuse
tools on chat completions, so those runs go to its Responses API
(`tool_benchmarks/responses.dart`); Azure switches when a deployment asks.

`finish` measures the files against the numbers the brief itself names, the
theme and the layout warnings (`help.dart`, `shortfalls`), and hands the job back
with what is left, at most three times without progress; a resumed run hears the
same. That help never touches the facts: figures from `late-changes`, the tagline
and unread sources stay out of it. A finished run that only failed those, or
something that can't be undone (`_settledChecks`), counts as done and isn't
offered for resuming. When a check changes, look at both. `set_theme` puts a
file's theme right afterwards.

A model under test that only words a call differently still gets it carried out
(`tidyToolArguments`), an edit of a file it forgot to create starts that file
(`ToolWorkspace.startsFiles`, not through ScaleDown), and one that keeps
sending the same call is pulled out of it (`_movesOn`), which takes the repeats
out of the conversation but not out of the replay. A run is kept every minute
and whenever it stops short (`checkpoint.dart`, `ToolRunFolder`, in
`benchmark_runs/<id>.tool.json`), and `api_tool_resume.dart` goes on from that:
anything new a run remembers belongs in `save` and `restore`. Saved runs from
before that are rebuilt from their replay and transcript. A stored replay is
served in today's player (`currentToolReplay`), so a change to the page reaches
old runs, and must keep reading their data.

**AI judge** (`server/lib/benchmark_judge.dart`, the Tests tab's AI judge card)
lets a model vote in the arena, blind. One conversation holds up to
`kJudgeMaxVotesPerCall` (25) votes: `look` and `submit_votes` both take lists, so
never turn a vote into a call of its own. When a model's context, picture limit or
payload limit is too small, `judgeFewerVotes` lowers the number and the matches go
back in the queue. Looks run in the isolated renderer (`POST /look`,
`server/tool/scene_look.mjs`) and are stateless: each one opens the scene again and
carries out its steps. Entries' names must never reach the model. Votes and their
reasons are in `<data>/benchmark_judge/judge.sqlite`; the vote itself goes into
`BenchmarkVoteStore` as user `ai:<model>`, and deleting a run takes both out.
An entry the judge marks as not working at all (`a_broken`, `b_broken`) gets a benchmark report in
the Inbox by itself, one per scene (`BenchmarkReportStore.file` with `automatic`).

**Scored text tests** (`server/lib/benchmark_tasks.dart`: bug fixing, data
analysis, document understanding, planning, security review). Each has a part one
and a much harder part two (`*_hard.dart`). Part one must stay word for word: a
report from task set 2, which was part one alone, keeps its score in the app's
chart under "Original tasks only", and running the same model at the same effort
over it only asks part two and joins the answers (`partOneAnswer`). Part two is
generated by `server/tool/benchmark_tasks_hard/generate.mjs`, which gets every key
by running the task, and `benchmark_tasks_hard_test.dart` works the optima, the
ledger and the freight terms out again. A changed prompt or key needs a new
`benchmarkTaskSet`.

**Decider test (Support emails)** (`DeciderTest.support` in
`server/lib/decider_test.dart`) shares the moderation test's runner, dashboard
view and app page, with its own suite and runs. Each case asks a department and
an urgency and counts only when both are right. The suite
(`decider_support_suite.dart`) is generated: change the cases in
`server/tool/decider_support_suite/generate.mjs`, which refuses to write when its
solver and the hand label disagree. Any edit turns earlier runs into "older
suite".

**Robot Battles** (`server/lib/robot_battles.dart`) runs a model's `ai.js`, so the
battles are fought in the isolated renderer (`POST /robot-battles`), never in
luma-sync. Its image can't reach `assets/`, so `server/tool/robot_battles_engine/`
is a copy of `assets/robot_battles/engine/`: change both.

The app's robot arena (`ai_usage/tests/robot_arena/`, the Arena button on that test) has the
models' robots fight live. `RobotArenaServer` serves `assets/robot_battles/` from loopback, and
`viewer/ai_worker.js` runs each `ai.js` in a Worker of its own. That is code a model wrote: the
page's Content-Security-Policy keeps `connect-src 'none'`, which the workers inherit. Robots that
broke a build limit may fight there, held to the engine's caps, and nothing from it counts for the
benchmark. The AI comes from `aiSource` in the result page. Pages without it get a stand-in
driver, and the server restores it at startup from `benchmark_runs/` where the reply is still kept
(`restoreRobotFighters`). `test/robot_arena_test.dart` guards the app side.

**Airline game** (`assets/airline_game/`, `server/lib/airline_game.dart`, `api_airline_game.dart`) has four contenders and
fixed rules ("Maple") each run an airline for five years, deciding every quarter at the same moment. There are two variants. In a
live match, started on the Tests tab's Airline game card, models decide themselves; its answers are kept per quarter, so it can go
on after a stop. In `airline_algorithm`, an Add benchmark kind, a model writes `decide(state)` once, and the app lets any four
play (`ai_usage/tests/airline_game/`). The engine is `assets/airline_game/engine/`; `server/tool/airline_game_engine/` is a copy
of it. After a change copy the folder, run `node airline_game_prompt.mjs` in `server/tool` and
`dart run tool/export_benchmark_prompts.dart` in `server`. The same ruleset, luck number and decisions must always give the same
match, so nothing in the engine may use `Math.random` or the clock, and a changed rule makes earlier results incomparable.
Algorithms are code a model wrote: on the server they only run in the isolated renderer, in the app in a Worker under a policy with
`connect-src 'none'`. Nobody may see a rival's plans or exact figures: what a contender gets is only what `view.js` gives.
`server/test/airline_game_test.mjs`, `server/test/airline_game_test.dart` and `test/airline_match_test.dart` guard it.

**AI Lab** (`server/lib/ai_lab.dart`, the admin dashboard's AI Lab tab) trains
the operator's own language models, up to 8B parameters, on Google Colab. The
server only keeps datasets, runs and reported progress in `/data/ai_lab`. The
notebook `server/ai_lab/luma_ai_lab.ipynb` is opened from the public GitHub
repo, so a change to it only reaches Colab once it is on `master`; it fetches
`trainer.py` from the server with a run code, a per-run bearer token stored
hashed. The Hugging Face token stays in Colab and must never be sent to luma.
`to_example` in `trainer.py` and `aiLabExample` in `ai_lab_dataset.dart` read
the same data formats, and `MAX_PARAMS` and `kAiLabMaxParams` are the same
limit: change both. `server/test/ai_lab_test.dart` covers the server side.

A finished run can be trained again on other datasets (`trainFurther`), and a
scratch model can grow first, to at most 3B (`kAiLabGrowthShapes`). `grow` in
`trainer.py` keeps every old weight and zeroes what the new ones write, so the
grown model answers as it did; that needs attention heads of one width across
all shapes. `config.training` is new for each training and goes into the
checkpoint, so one that was cancelled is never resumed.

A model can also take in images and audio (`config.senses`, any of
`kAiLabSenses`), whether fine-tuned, from scratch or trained further. Frozen
SigLIP 2 and Whisper encoders turn files into features, and a small projector
per sense, the only new weights, puts them between the model's words; it is
saved as `senses.safetensors` next to the model. `media_example` in
`trainer.py` and `aiLabMediaExample` in `ai_lab_dataset.dart` read the same
rows: change both. Datasets carry the `senses` they teach, and the server
refuses a run whose senses and datasets don't match (`_useSenses`). Media only
comes from Hugging Face; uploads stay text. Dataset previews go through
`/admin/ai-lab/hub/media`, so the dashboard's policy needs no outside hosts.

Distillation (`server/lib/ai_lab_teacher.dart`) has a bigger model answer
questions and keeps its top-20 token odds with each answer, as the `teacher`
key of a dataset row. `aiLabTeacherSteps` writes that shape and `soft_targets`
in `trainer.py` reads it: change both. Teachers are limited to models whose
makers allow training on their output: OpenRouter requests always carry
`enforce_distillable_text`, and a model behind another key must be in
OpenRouter's distillable list (`aiLabMayTeach`). Keys whose own terms forbid
it (OpenAI, Google, Z.ai) stay out of `kAiLabTeacherUpstreams`.

**Plugin shortcuts** (`lib/app/plugin_shortcuts.dart`, `windows/runner/plugin_shortcuts.cpp`,
`PluginHomeShortcuts.kt`; Settings → General → Shortcuts) start luma with `--open-plugin=<id>`. A
second luma.exe hands the id to the running one with `WM_COPYDATA`. Nothing is stored about which
exist: the `.lnk` files are read each time, so never overwrite or delete one that isn't luma's.
Pinning to the taskbar goes through Windows' `TaskbarManager` (`taskbar_pin.cpp`), which asks the user. It only pins
the program that asks and only what is in the Start menu, so a second luma.exe (`--pin-plugin=<id>`) takes on the
shortcut's app id, and the entry in the Start menu's `luma` folder has to stay: deleting it is what unpins. Older Windows
gets the interface Chromium used, which newer versions silently ignore. luma checks whether the pin is really there, and
otherwise the user is told how to pin it. The uninstaller
runs `luma.exe --remove-shortcuts`. `test/plugin_shortcuts_test.dart` guards the dialog.

**Memory in the background** (`lib/app/background_memory.dart`). Closing the window only hides it, so
`BackgroundMemory` asks every thirty seconds whether it can be seen (lifecycle events don't arrive when luma starts in
the tray). Out of sight it drops the picture cache, hands unused pages back to Windows and, after five minutes, unloads
the on-device model. Each extra window (pet, island, desktop) is an engine with its own copy of luma's code, so the
pet's is closed five minutes after it was last used: `windowCloseForGood`, never `windowManager.destroy()`, which quits
the app. `test/background_memory_test.dart` guards it.

**Platform-specific code** uses the suffix convention: `feature_io.dart` (Windows/Android/native), `feature_stub.dart` (unsupported platforms), `feature_web.dart` (web). The main `feature.dart` file exports the right one via conditional imports.

## Build, Test, and Development Commands

```powershell
flutter run -d windows                                         # run desktop app
flutter run -d android                                         # run on Android device/emulator
flutter test                                                   # all unit + widget tests
flutter test test/finance_logic_test.dart                      # single test file
flutter analyze                                                # lint (flutter_lints)
flutter build windows --release --no-tree-shake-icons --split-debug-info=build/symbols   # Windows release (--no-tree-shake-icons is required)
flutter build linux --release --no-tree-shake-icons --split-debug-info=build/symbols     # Linux x64 bundle
flutter build apk --release --no-tree-shake-icons              # Android APK
dart run build_runner build                                    # regenerate drift .g.dart files after schema changes
flutter gen-l10n                                               # regenerate localizations after editing lib/l10n/*.arb
```

`--no-tree-shake-icons` is **always required** for release builds because icon codepoints are constructed dynamically at runtime.

`--split-debug-info` keeps the names and lines of stack traces out of the desktop builds, which saves some 45 MB of
memory in every engine. CI keeps them as `symbols-windows` and `symbols-linux`; `flutter symbolize` reads a trace with them.

The version string is injected at build time: `--dart-define=APP_VERSION=<version>` (set by CI as `1.0.<run_number>`).

### Server (companion sync server)

```powershell
cd server
dart run bin/luma_server.dart      # run locally
.\run_local.ps1                    # PowerShell helper with env vars
docker-compose up                  # containerised deploy
```

## Coding Style & Naming Conventions

- Linter: `flutter_lints` (`flutter analyze`). No customisations beyond the defaults in `analysis_options.yaml`.
- Dart SDK constraint: `^3.12.2`.
- File names: `snake_case.dart`. Widget files named after the widget class they export.
- No trailing comments in production code.
- Repository classes are plain Dart objects (not `ChangeNotifier` unless they need to notify widgets directly).

## Testing Guidelines

- Framework: `flutter_test` (standard Flutter unit + widget tests).
- Test files live in `test/`.
- Run all tests: `flutter test`.
- Run a single file: `flutter test test/<file>_test.dart`.
- Integration/sync tests (`sync_integration_test.dart`, `p2p_test.dart`) require no external services — they spin up in-process fakes.
- `server_access_test.dart` and `local_account_test.dart` cover the server-access gate. Any change to what may reach the server before approval should be reflected there.
- Plugins with logic worth testing get their own file (`calculator_test.dart`, `worth_counter_test.dart`, `school_repository_test.dart`, …), plus a `*_widget_test.dart` where the UI is the thing under test.

## Plugin Development

Adding a new plugin requires four steps (see `PLUGIN_GUIDE.md` for full detail):

1. Add entry to `plugins/registry.json` and create `plugins/<id>/manifest.json`.
2. Implement code under `lib/features/plugins/installed/<id>/` — follow the pattern of existing plugins (DB → repository → scope → page).
3. Register the scope in `main.dart` (initialise DB/repository, nest the scope).
4. Add the plugin ID → widget mapping in `app_shell.dart` → `_pluginPageFor()`.
5. If it does something on a phone, add its id to `PLUGINS` in `tool/plugin_widgets/generate.mjs`, then run `node tool/plugin_widgets/generate.mjs` and `flutter test tool/plugin_widgets/render_previews_test.dart` so it gets its own home-screen widget. `test/home_widgets_test.dart` pins the count.

## CI / Release

GitHub Actions (`.github/workflows/release.yml`) builds on every push to `master`:
- Windows: produces `dist/luma-setup.exe` (Inno Setup installer).
- Linux: produces `luma-<version>-linux-x64.tar.gz`.
- Android: produces one release-signed APK per ABI (`--split-per-abi`) — `luma-<version>-arm64-v8a.apk`, `-armeabi-v7a`, `-x86_64`. A universal APK would carry all three copies of every native library (engine, `libapp.so`, ONNX Runtime, ML Kit), stored uncompressed, which is why it weighed ~240 MB against a 20 MB Windows installer. The in-app updater picks the asset matching its own ABI (`UpdateService.pickAssetName`), so the trailing `-<abi>.apk` in those names is load-bearing. The job fails on purpose if an APK came out debug-signed — a debug-signed release can never be installed over a properly signed one.
- All three are attached to an automatically created GitHub Release tagged `v1.0.<run_number>`.

Windows and Linux build while `security.yml` runs; Android holds the signing key and waits for it. The build jobs only upload artifacts. `publish` needs the security checks to pass, signs the manifest and puts everything on the release at once. Keep `contents: write` in that job only.

The Minecraft world converter takes ten to fifteen minutes to compile, so its installed files are cached under a key made from `tool/world_converter/`, `world_versions.dart` and the Java version. Anything new that goes into that build has to be in the key too. `verify_round_trip_test.dart` runs on every build, cached or not.

The in-app updater (`lib/app/update/`) polls GitHub Releases on startup and can apply the Windows installer silently (no admin rights needed; installs to `%LOCALAPPDATA%\Programs\luma`).

## Commit Conventions

Commits use short, lowercase, freeform messages (no conventional-commits prefix). There are no enforced branch or PR conventions observed in the history.
