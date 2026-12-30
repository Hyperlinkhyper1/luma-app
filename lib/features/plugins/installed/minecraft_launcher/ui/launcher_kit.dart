import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/bedrock_edition.dart';
import '../logic/game_process_manager.dart';
import '../logic/instance_share.dart';
import '../logic/jump_in.dart';
import '../logic/launcher_prefs.dart';
import '../logic/launcher_window.dart';
import '../logic/modpack_importer.dart';
import '../logic/other_launchers/hand_over.dart';
import '../logic/open_target.dart';
import '../logic/quick_play.dart';
import '../logic/version_change.dart';
import '../minecraft_launcher_repository.dart';
import 'crash_dialog.dart';
import 'download_progress_sheet.dart';
import 'instance_detail_page.dart';
import 'instance_share_dialogs.dart';
import 'official_launcher_hand_off.dart';
import 'other_launcher_hand_off.dart';

/// The launcher's own top-level pages: the four tabs in the middle of the top
/// bar, then the ones behind its icons.
enum LauncherSection {
  home,
  versions,
  discover,
  skins,
  servers,
  accounts,
  settings;

  static const tabs = [home, versions, discover, skins];
}

/// What the launcher shell offers the pages inside it: switching section,
/// starting a new instance, and which instance Home puts forward.
class LauncherNav extends InheritedWidget {
  const LauncherNav({
    super.key,
    required this.openSection,
    required this.newInstance,
    required this.featuredId,
    required super.child,
  });

  final void Function(LauncherSection section) openSection;
  final VoidCallback newInstance;

  /// The instance picked on Home, or a [BedrockChannel.id]; null until one is.
  /// The shell draws its art behind the top bar, so the choice lives above the
  /// page.
  final ValueNotifier<String?> featuredId;

  /// Safe from event handlers too: nothing here changes over the shell's
  /// life, so no dependency is registered.
  static LauncherNav? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LauncherNav>();

  @override
  bool updateShouldNotify(LauncherNav oldWidget) => false;
}

/// Attached to a route's settings so the top bar can name the page.
class LauncherRouteInfo {
  const LauncherRouteInfo({required this.title, this.instanceId});
  final String title;
  final String? instanceId;
}

/// The play colour. Modrinth's green, taken from the theme's own success
/// token so every luma theme keeps a matching shade.
({Color fill, Color onFill, Color hover}) launcherBrand(LumaPalette luma) {
  final fill = luma.success;
  final onFill = ThemeData.estimateBrightnessForColor(fill) == Brightness.light
      ? const Color(0xFF0B1A12)
      : Colors.white;
  return (
    fill: fill,
    onFill: onFill,
    hover: Color.lerp(
      fill,
      onFill == Colors.white ? Colors.black : Colors.white,
      0.12,
    )!,
  );
}

/// A stable hue per instance, for instances that have no icon of their own.
Color instanceTint(String seed) {
  var hash = 0;
  for (final unit in seed.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(1, (hash % 360).toDouble(), 0.55, 0.58).toColor();
}

/// An instance's icon: its picked image, else a tinted block glyph.
class McInstanceIcon extends StatelessWidget {
  const McInstanceIcon({
    super.key,
    required this.instance,
    this.size = 48,
    this.radius,
  });

  final McInstance instance;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final path = instance.iconPath;
    final file = path == null ? null : File(path);
    return McSquareImage(
      size: size,
      radius: radius,
      file: file != null && file.existsSync() ? file : null,
      seed: instance.id,
    );
  }
}

/// A rounded square showing a file, raw image bytes, or a tinted glyph —
/// [fallbackIcon], or a painted block when there is none. Minecraft art is
/// pixel art, so images are never smoothed.
class McSquareImage extends StatelessWidget {
  const McSquareImage({
    super.key,
    required this.size,
    required this.seed,
    this.fallbackIcon,
    this.file,
    this.bytes,
    this.radius,
  });

  final double size;
  final String seed;
  final IconData? fallbackIcon;
  final File? file;
  final Uint8List? bytes;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final tint = instanceTint(seed);
    final corner = BorderRadius.circular(radius ?? size * 0.22);
    Widget fallback() => Container(
      color: Color.alphaBlend(tint.withValues(alpha: 0.20), luma.surfaceHover),
      alignment: Alignment.center,
      child: fallbackIcon != null
          ? Icon(fallbackIcon, color: tint, size: size * 0.5)
          : McBlockGlyph(tint: tint, size: size * 0.52),
    );
    final Widget child;
    if (file != null) {
      child = Image.file(
        file!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => fallback(),
      );
    } else if (bytes != null) {
      child = Image.memory(
        bytes!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.none,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback(),
      );
    } else {
      child = fallback();
    }
    return ClipRRect(
      borderRadius: corner,
      child: SizedBox(width: size, height: size, child: child),
    );
  }
}

/// The painted block that stands in for an instance without an icon.
class McBlockGlyph extends StatelessWidget {
  const McBlockGlyph({super.key, required this.tint, this.size = 48});
  final Color tint;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _BlockGlyphPainter(tint));
}

/// An isometric block in three shades of [tint]: top lit, left in half
/// shade, right in shadow, the way a block reads in the game's inventory.
class _BlockGlyphPainter extends CustomPainter {
  const _BlockGlyphPainter(this.tint);
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final top = Offset(w / 2, 0);
    final left = Offset(0, h * 0.25);
    final right = Offset(w, h * 0.25);
    final centre = Offset(w / 2, h * 0.5);
    final bottom = Offset(w / 2, h);
    final leftBottom = Offset(0, h * 0.75);
    final rightBottom = Offset(w, h * 0.75);
    Path face(List<Offset> points) => Path()..addPolygon(points, true);
    final hsl = HSLColor.fromColor(tint);
    Color shade(double lightness) =>
        hsl.withLightness(lightness.clamp(0.0, 1.0)).toColor();
    canvas
      ..drawPath(
        face([top, right, centre, left]),
        Paint()..color = shade(hsl.lightness + 0.12),
      )
      ..drawPath(
        face([left, centre, bottom, leftBottom]),
        Paint()..color = shade(hsl.lightness - 0.04),
      )
      ..drawPath(
        face([centre, right, rightBottom, bottom]),
        Paint()..color = shade(hsl.lightness - 0.18),
      );
  }

  @override
  bool shouldRepaint(_BlockGlyphPainter oldDelegate) =>
      oldDelegate.tint != tint;
}

/// A filled button in the play colour (or red, for [danger]): "Play",
/// "New instance", "Add account".
class McBrandButton extends StatefulWidget {
  const McBrandButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
    this.large = false,
  });

  final String label;
  final IconData icon;
  /// Null greys the button out.
  final VoidCallback? onTap;
  final bool danger;
  final bool large;

  @override
  State<McBrandButton> createState() => _McBrandButtonState();
}

class _McBrandButtonState extends State<McBrandButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    final fill = widget.danger ? luma.danger : brand.fill;
    final onFill = widget.danger ? Colors.white : brand.onFill;
    final hover = widget.danger
        ? Color.lerp(fill, Colors.black, 0.12)!
        : brand.hover;
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: widget.large ? 44 : 36,
          padding: EdgeInsets.symmetric(horizontal: widget.large ? 20 : 14),
          decoration: BoxDecoration(
            color: !enabled
                ? fill.withValues(alpha: 0.35)
                : _hovering
                ? hover
                : fill,
            borderRadius: BorderRadius.circular(widget.large ? 14 : 12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, color: onFill, size: widget.large ? 22 : 20),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: onFill,
                  fontSize: widget.large ? 16 : 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The green "Play" pill, or a red "Stop" while the instance is running.
class McPlayButton extends StatelessWidget {
  const McPlayButton({
    super.key,
    required this.running,
    required this.onPlay,
    required this.onStop,
    this.large = false,
  });

  final bool running;
  final VoidCallback? onPlay;
  final VoidCallback onStop;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return McBrandButton(
      label: running ? t.commonStop : t.mcLauncherPlay,
      icon: running ? Icons.stop_rounded : Icons.play_arrow_rounded,
      onTap: running ? onStop : onPlay,
      danger: running,
      large: large,
    );
  }
}

/// A round, quiet icon button: the top bar's back arrow, a card's kebab.
class McRoundIconButton extends StatelessWidget {
  const McRoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 36,
    this.filled = true,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: Material(
        color: filled ? luma.surface : Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: size * 0.55,
              color: enabled
                  ? luma.textSecondary
                  : luma.textMuted.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of buttons that wraps. luma's buttons fill whatever width they are
/// offered, and a plain [Wrap] offers each child the whole line.
class McButtonWrap extends StatelessWidget {
  const McButtonWrap({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [for (final child in children) IntrinsicWidth(child: child)],
  );
}

/// A Modrinth-style section heading ("Jump in", "Library").
class McSectionTitle extends StatelessWidget {
  const McSectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Text(
          text,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// An icon and a label, for the launcher's popup menus.
class LauncherMenuRow extends StatelessWidget {
  const LauncherMenuRow({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Icon(icon, size: 18, color: color ?? luma.textSecondary),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color ?? luma.textPrimary),
          ),
        ),
      ],
    );
  }
}

/// The route to an instance's page, named so the top bar knows which
/// instance is open.
Route<void> instancePageRoute(
  McInstance instance, {
  InstanceTab tab = InstanceTab.overview,
}) => MaterialPageRoute<void>(
  settings: RouteSettings(
    name: '/instance',
    arguments: LauncherRouteInfo(title: instance.name, instanceId: instance.id),
  ),
  builder: (_) => InstanceDetailPage(instanceId: instance.id, initialTab: tab),
);

/// Opens an instance's page inside the launcher, under its top bar.
Future<void> openInstancePage(BuildContext context, McInstance instance) =>
    Navigator.of(context).push(instancePageRoute(instance));

/// Starts [instance] with the active account, optionally straight into a
/// world or onto a server, and records the session for playtime and logs. With
/// [PlayWith.officialLauncher] the Minecraft Launcher starts it instead, always
/// at the title screen, and [PlayWith.other] is a launcher that gets its files.
Future<void> playInstance(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance, {
  QuickPlayTarget? quickPlay,
}) async {
  if (ActiveLaunchRegistry.instance.isRunning(instance.id)) return;
  final prefs = LauncherPrefsStore.instance;
  if (!prefs.loaded) await prefs.load();
  try {
    // Waits for a version change that is still busy, and undoes one that was
    // cut off. Either way the caller's copy can have the wrong version.
    await VersionChange.recover(repository, instance.id);
    instance = await repository.watchInstance(instance.id).first ?? instance;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    return;
  }
  if (!context.mounted) return;
  if (prefs.value.playWith == PlayWith.officialLauncher) {
    return playWithOfficialLauncher(context, repository, instance);
  }
  if (prefs.value.playWith.other case final other?) {
    return playWithOtherLauncher(
      context,
      repository,
      instance,
      other,
      quickPlay: quickPlay,
    );
  }
  if (await LauncherHandOver.recordOf(instance.id) != null) {
    if (!context.mounted) return;
    final back = await bringInstancesBack(context, repository, [instance]);
    if (!back || !context.mounted) return;
  }
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final nav = LauncherNav.maybeOf(context);
  final rootNavigator = Navigator.of(context, rootNavigator: true);
  final launcherNavigator = nav == null ? null : Navigator.of(context);
  final t = L.of(context);
  final account = await repository.watchActiveAccount().first;
  if (account == null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(t.mcLauncherAddAccountFirst),
        action: nav == null
            ? null
            : SnackBarAction(
                label: t.minecraftLauncherTabAccounts,
                onPressed: () => nav.openSection(LauncherSection.accounts),
              ),
      ),
    );
    return;
  }
  if (!context.mounted) return;

  int? launchId;
  try {
    launchId = await repository.recordLaunchStart(instance.id);
    if (!context.mounted) {
      await repository.recordLaunchEnd(launchId, exitCode: -1);
      return;
    }
    final handle = await showDownloadProgressAndLaunch(
      context,
      repository: repository,
      instance: instance,
      account: account,
      quickPlay: quickPlay,
    );
    if (handle == null) {
      await repository.recordLaunchEnd(launchId, exitCode: -1);
      launchId = null;
      // Chosen just now, when luma turned out not to be able to sign in.
      if (prefs.value.playWith == PlayWith.officialLauncher &&
          context.mounted) {
        await playWithOfficialLauncher(context, repository, instance);
      }
      return;
    }
    final id = launchId;
    final startedAt = DateTime.now();
    ActiveLaunchRegistry.instance.register(
      instance.id,
      handle,
      quickPlay: quickPlay,
    );
    unawaited(
      handle.exitCode.then(
        (code) => _gameClosed(
          repository: repository,
          instance: instance,
          handle: handle,
          launchId: id,
          startedAt: startedAt,
          exitCode: code,
          rootNavigator: rootNavigator,
          launcherNavigator: launcherNavigator,
        ),
      ),
    );
    // From here the session belongs to _gameClosed: nothing below may mark
    // the launch as failed.
    launchId = null;
    await repository.markLaunched(instance.id);
    // A game that died at once has already had its window brought back.
    if (ActiveLaunchRegistry.instance.isRunning(instance.id)) {
      unawaited(LauncherWindow.gameStarted().catchError((_) {}));
    }
    if (quickPlay is QuickPlayServer) {
      unawaited(
        JumpIn.recordServerJoin(
          instance.id,
          quickPlay.address,
        ).catchError((_) {}),
      );
    }
  } catch (_) {
    if (launchId != null) {
      await repository.recordLaunchEnd(launchId, exitCode: -1);
    }
  }
}

/// Saves the session, brings luma's window back, and explains the crash if
/// the game ended with an error nobody asked for.
Future<void> _gameClosed({
  required MinecraftLauncherRepository repository,
  required McInstance instance,
  required GameProcessHandle handle,
  required int launchId,
  required DateTime startedAt,
  required int exitCode,
  required NavigatorState rootNavigator,
  required NavigatorState? launcherNavigator,
}) async {
  final crashed =
      exitCode != 0 && !ActiveLaunchRegistry.instance.wasStopped(instance.id);
  await repository.finishSession(
    launchId,
    startedAt: startedAt,
    exitCode: exitCode,
    logFilePath: handle.logFilePath,
  );
  await LauncherWindow.gameClosed(force: crashed).catchError((_) {});
  if (!crashed || !rootNavigator.mounted) return;
  await showCrashDialog(
    rootNavigator.context,
    repository: repository,
    instance: instance,
    logFile: File(handle.logFilePath),
    startedAt: startedAt,
    exitCode: exitCode,
    onViewLogs: launcherNavigator == null
        ? null
        : () {
            if (!launcherNavigator.mounted) return;
            launcherNavigator
              ..popUntil((route) => route.isFirst)
              ..push(instancePageRoute(instance, tab: InstanceTab.logs));
          },
  );
}

void stopInstance(String instanceId) =>
    ActiveLaunchRegistry.instance.stop(instanceId);

/// Play/Stop pill bound to the running state of [instance]. With [quickPlay]
/// it only offers Stop while the game is in that world or on that server.
class McInstancePlayButton extends StatefulWidget {
  const McInstancePlayButton({
    super.key,
    required this.instance,
    required this.repository,
    this.quickPlay,
    this.large = false,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final QuickPlayTarget? quickPlay;
  final bool large;

  @override
  State<McInstancePlayButton> createState() => _McInstancePlayButtonState();
}

class _McInstancePlayButtonState extends State<McInstancePlayButton> {
  Timer? _timer;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    ActiveLaunchRegistry.instance.addListener(_watch);
    _watch();
  }

  @override
  void didUpdateWidget(McInstancePlayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _watch();
  }

  @override
  void dispose() {
    ActiveLaunchRegistry.instance.removeListener(_watch);
    _timer?.cancel();
    super.dispose();
  }

  /// Worlds are opened and left inside the game, so this keeps looking for as
  /// long as it runs.
  void _watch() {
    if (widget.quickPlay == null ||
        !ActiveLaunchRegistry.instance.isRunning(widget.instance.id)) {
      _timer?.cancel();
      _timer = null;
      _open = false;
      return;
    }
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _check());
    unawaited(_check());
  }

  Future<void> _check() async {
    final target = widget.quickPlay;
    if (target == null) return;
    var open = false;
    try {
      open = await isTargetOpen(widget.instance.id, target);
    } catch (_) {}
    if (mounted && _timer != null && open != _open) {
      setState(() => _open = open);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ActiveLaunchRegistry.instance,
      builder: (context, _) {
        final running = ActiveLaunchRegistry.instance.isRunning(
          widget.instance.id,
        );
        final stop = running && (widget.quickPlay == null || _open);
        return McPlayButton(
          large: widget.large,
          running: stop,
          onPlay: running
              ? null
              : () => playInstance(
                  context,
                  widget.repository,
                  widget.instance,
                  quickPlay: widget.quickPlay,
                ),
          onStop: () => stopInstance(widget.instance.id),
        );
      },
    );
  }
}

/// Picks a Luma file or an `.mrpack` from disk and turns it into a new
/// instance, with a progress dialog while its files download.
Future<void> importInstanceFile(
  BuildContext context,
  MinecraftLauncherRepository repository,
) async {
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: [SharedInstance.fileExtension, 'mrpack', 'zip'],
  );
  final path = result?.files.single.path;
  if (path == null || !context.mounted) return;
  if (path.toLowerCase().endsWith('.${SharedInstance.fileExtension}')) {
    return importSharedInstance(context, repository, File(path));
  }
  await runModpackImport(
    context,
    (onStatus) => ModpackImporter.importMrpack(
      repository: repository,
      mrpackFile: File(path),
      onStatus: onStatus,
    ),
  );
}

/// Runs a modpack import, or another step that ends in a new instance,
/// behind a non-dismissible progress dialog. Returns the new instance's id,
/// or null after showing the error.
Future<String?> runModpackImport(
  BuildContext context,
  Future<String> Function(
    void Function(String status, double? fraction) onStatus,
  )
  run, {
  String? title,
}) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final notifier = ValueNotifier<({String status, double? fraction})>((
    status: t.mcLauncherImportStarting,
    fraction: null,
  ));
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ImportProgressDialog(notifier: notifier, title: title),
    ),
  );
  try {
    final id = await run(
      (status, fraction) =>
          notifier.value = (status: status, fraction: fraction),
    );
    if (navigator.canPop()) navigator.pop();
    return id;
  } catch (e) {
    if (navigator.canPop()) navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return null;
  }
  // The notifier is left to the GC: the dialog's fade-out still listens.
}

class _ImportProgressDialog extends StatelessWidget {
  const _ImportProgressDialog({required this.notifier, this.title});
  final ValueNotifier<({String status, double? fraction})> notifier;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return AlertDialog(
      title: Text(title ?? L.of(context).mcLauncherImportingModpack),
      content: SizedBox(
        width: lumaDialogWidth(context, 380),
        child: ValueListenableBuilder(
          valueListenable: notifier,
          builder: (context, state, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state.status,
                style: TextStyle(color: luma.textPrimary, fontSize: 14),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: state.fraction,
                  minHeight: 6,
                  backgroundColor: luma.border,
                  valueColor: AlwaysStoppedAnimation(launcherBrand(luma).fill),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
