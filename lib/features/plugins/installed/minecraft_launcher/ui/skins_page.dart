import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../../game_tools/minecraft/data/skin_model.dart';
import '../../game_tools/minecraft/ui/mc_skin_painter.dart';
import '../../text_library/minecraft/player_skin.dart' show fetchSkinByName;
import '../data/minecraft_launcher_database.dart';
import '../logic/microsoft_auth_client.dart';
import '../logic/minecraft_session.dart';
import '../logic/skin_library.dart';
import '../logic/skin_profile_client.dart';
import '../minecraft_launcher_scope.dart';
import 'instance_actions.dart';
import 'launcher_kit.dart';
import 'microsoft_sign_in.dart';

/// A skin on the stand: one from the library, or the one the account wears.
class _ShownSkin {
  const _ShownSkin({
    required this.model,
    required this.png,
    required this.slim,
    this.saved,
  });
  final McSkin model;
  final Uint8List png;
  final bool slim;

  /// Null for the account's current skin when it is not in the library.
  final SavedSkin? saved;

  _ShownSkin withSlim(bool slim) => _ShownSkin(
    model: model,
    png: png,
    slim: slim,
    saved: saved?.copyWith(slim: slim),
  );
}

/// The launcher's wardrobe: skins kept on this device, the one the active
/// account is wearing, and its capes. Wearing one changes it on the account,
/// the same as in the official launcher.
class SkinsPage extends StatefulWidget {
  const SkinsPage({super.key});

  @override
  State<SkinsPage> createState() => _SkinsPageState();
}

class _SkinsPageState extends State<SkinsPage> {
  final _client = SkinProfileClient();
  StreamSubscription<McAccount?>? _accountSub;

  SkinLibrary? _library;
  final _models = <String, (McSkin, Uint8List)>{};
  McAccount? _account;
  McSkinProfile? _profile;
  String? _profileError;

  /// The profile failed to load because the saved sign-in is dead.
  bool _signInAgain = false;
  _ShownSkin? _current;
  _ShownSkin? _shown;
  final _capeImages = <String, ui.Image>{};
  bool _loadingProfile = false;
  bool _busy = false;
  int _request = 0;

  bool get _canWear => _account?.type == 'microsoft';

  @override
  void initState() {
    super.initState();
    _openLibrary();
    _accountSub = MinecraftLauncherScope.read(context)
        .watchActiveAccount()
        .listen((account) {
          if (!mounted) return;
          final changed =
              account?.uuid != _account?.uuid ||
              _signInAgain && account?.accessToken != _account?.accessToken;
          _account = account;
          if (changed || _profile == null && _profileError == null) {
            _loadProfile();
          }
        });
  }

  @override
  void dispose() {
    _accountSub?.cancel();
    for (final image in _capeImages.values) {
      image.dispose();
    }
    super.dispose();
  }

  Future<void> _openLibrary() async {
    final library = await SkinLibrary.open();
    for (final skin in library.skins) {
      await _readModel(library, skin);
    }
    if (!mounted) return;
    setState(() {
      _library = library;
      _shown ??= _pick(library.skins.firstOrNull);
    });
  }

  Future<void> _readModel(SkinLibrary library, SavedSkin skin) async {
    try {
      final png = await library.bytesOf(skin);
      final model = McSkin.fromPng(png);
      if (model != null) _models[skin.id] = (model, png);
    } on FileSystemException {
      // Removed behind luma's back: it is left out of the grid.
    }
  }

  _ShownSkin? _pick(SavedSkin? skin) {
    final model = skin == null ? null : _models[skin.id];
    if (skin == null || model == null) return null;
    return _ShownSkin(
      model: model.$1,
      png: model.$2,
      slim: skin.slim,
      saved: skin,
    );
  }

  /// The account with a token that works, renewed first if it ran out.
  Future<String> _token() async {
    final fresh = await MinecraftSession.ensureFresh(
      MinecraftLauncherScope.read(context),
      _account!,
    );
    return fresh.accessToken ?? '';
  }

  Future<void> _loadProfile() async {
    final request = ++_request;
    if (!_canWear) {
      setState(() {
        _profile = null;
        _current = null;
        _profileError = null;
        _signInAgain = false;
        _loadingProfile = false;
      });
      return;
    }
    setState(() {
      _loadingProfile = true;
      _profileError = null;
      _signInAgain = false;
    });
    try {
      final profile = await _client.fetch(await _token());
      if (!mounted || request != _request) return;
      await _useProfile(profile);
    } catch (e) {
      if (mounted && request == _request) {
        setState(() {
          _profileError = '$e';
          _signInAgain = switch (e) {
            MicrosoftAuthException(:final signInAgain) => signInAgain,
            SkinProfileException(:final signInAgain) => signInAgain,
            _ => false,
          };
        });
      }
    } finally {
      if (mounted && request == _request) {
        setState(() => _loadingProfile = false);
      }
    }
  }

  Future<void> _signIn() => _run(() async {
    final repository = MinecraftLauncherScope.read(context);
    final account = await signInToMicrosoft(context, repository);
    if (account == null) return;
    if (!account.isActive) await repository.setActiveAccount(account.id);
    if (!mounted) return;
    _account = account;
    await _loadProfile();
  });

  Future<void> _useProfile(McSkinProfile profile) async {
    final active = profile.activeSkin;
    _ShownSkin? current;
    if (active != null) {
      final png = await _client.downloadTexture(active.url);
      final model = McSkin.fromPng(png);
      if (model != null) {
        current = _ShownSkin(model: model, png: png, slim: active.slim);
      }
    }
    for (final cape in profile.capes) {
      if (_capeImages.containsKey(cape.id)) continue;
      try {
        final bytes = await _client.downloadTexture(cape.url);
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        if (!mounted) {
          image.dispose();
          return;
        }
        _capeImages[cape.id] = image;
      } catch (_) {
        // The cape still shows by name.
      }
    }
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _current = current;
      _shown ??= current;
    });
  }

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _say('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _wear(_ShownSkin skin) => _run(() async {
    final t = L.of(context);
    final profile = await _client.uploadSkin(
      await _token(),
      skin.png,
      slim: skin.slim,
    );
    if (!mounted) return;
    _say(t.mcSkinApplied);
    await _useProfile(profile);
  });

  Future<void> _wearCape(String? capeId) => _run(() async {
    final profile = await _client.setCape(await _token(), capeId);
    if (mounted) setState(() => _profile = profile);
  });

  Future<void> _add(Uint8List bytes, String name, {bool? slim}) async {
    final library = _library;
    if (library == null) return;
    final t = L.of(context);
    final saved = await library.add(bytes, name: name, slim: slim);
    if (!mounted) return;
    if (saved == null) {
      _say(t.mcSkinNotASkin);
      return;
    }
    await _readModel(library, saved);
    if (mounted) setState(() => _shown = _pick(saved));
  }

  Future<void> _addFromFile() => _run(() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png'],
      allowMultiple: true,
    );
    for (final path in result?.paths.nonNulls ?? const <String>[]) {
      final file = File(path);
      final name = file.uri.pathSegments.last.replaceFirst(
        RegExp(r'\.png$', caseSensitive: false),
        '',
      );
      await _add(await file.readAsBytes(), name);
    }
  });

  Future<void> _addFromPlayer() async {
    final t = L.of(context);
    final name = await _askText(
      title: t.mcSkinFromPlayer,
      label: t.mcSkinPlayerName,
      action: t.commonAdd,
    );
    if (name == null) return;
    await _run(() async {
      try {
        final skin = await fetchSkinByName(name);
        await _add(skin.png, skin.label ?? name, slim: skin.model == 'slim');
      } catch (_) {
        if (mounted) _say(t.mcSkinPlayerNotFound(name));
      }
    });
  }

  Future<String?> _askText({
    required String title,
    required String label,
    required String action,
    String initial = '',
  }) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(labelText: label, counterText: ''),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(L.of(context).commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(action),
          ),
        ],
      ),
    );
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _rename(SavedSkin skin) async {
    final t = L.of(context);
    final name = await _askText(
      title: t.commonRename,
      label: t.commonName,
      action: t.commonSave,
      initial: skin.name,
    );
    if (name == null) return;
    await _update(skin.copyWith(name: name));
  }

  Future<void> _update(SavedSkin skin) async {
    await _library?.update(skin);
    if (!mounted) return;
    setState(() {
      if (_shown?.saved?.id == skin.id) _shown = _pick(skin);
    });
  }

  Future<void> _remove(SavedSkin skin) async {
    await _library?.remove(skin);
    if (!mounted) return;
    setState(() {
      _models.remove(skin.id);
      if (_shown?.saved?.id == skin.id) {
        _shown = _pick(_library?.skins.firstOrNull) ?? _current;
      }
    });
  }

  Future<void> _export(_ShownSkin skin) => _run(() async {
    final path = await FilePicker.saveFile(
      fileName: '${skin.saved?.name ?? _account?.username ?? 'skin'}.png',
      type: FileType.custom,
      allowedExtensions: ['png'],
    );
    if (path != null) await File(path).writeAsBytes(skin.png);
  });

  void _setSlim(bool slim) {
    final shown = _shown;
    if (shown == null) return;
    final next = shown.withSlim(slim);
    setState(() => _shown = next);
    if (next.saved case final SavedSkin saved) unawaited(_update(saved));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return SmoothScroll(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              McSectionTitle(t.mcSkinTitle),
              McButtonWrap(
                children: [
                  LumaGhostButton(
                    label: t.mcSkinFromPlayer,
                    icon: Icons.person_search_rounded,
                    onTap: _busy ? null : _addFromPlayer,
                  ),
                  McBrandButton(
                    label: t.mcSkinFromFile,
                    icon: Icons.add_rounded,
                    onTap: _addFromFile,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _stand(context),
                    const SizedBox(height: 20),
                    _wardrobe(context),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 300, child: _stand(context)),
                  const SizedBox(width: 24),
                  Expanded(child: _wardrobe(context)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _stand(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final shown = _shown;
    final wearing =
        shown != null &&
        (identical(shown, _current) ||
            (_current != null && _sameLook(shown, _current!)));
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 340,
            child: shown == null
                ? Center(
                    child: Icon(
                      Icons.checkroom_rounded,
                      size: 64,
                      color: luma.textMuted,
                    ),
                  )
                : _TurntableSkin(skin: shown.model, slim: shown.slim),
          ),
          if (shown != null) ...[
            const SizedBox(height: 12),
            Text(
              shown.saved == null
                  ? t.mcSkinCurrent
                  : (shown.saved!.name.isEmpty
                        ? t.mcSkinUnnamed
                        : shown.saved!.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                McChip(
                  label: t.mcSkinWide,
                  selected: !shown.slim,
                  onTap: () => _setSlim(false),
                ),
                const SizedBox(width: 6),
                McChip(
                  label: t.mcSkinSlim,
                  selected: shown.slim,
                  onTap: () => _setSlim(true),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LumaPrimaryButton(
              label: wearing ? t.mcSkinWearing : t.mcSkinWear,
              icon: wearing ? Icons.check_rounded : Icons.checkroom_rounded,
              expand: true,
              loading: _busy,
              onTap: _canWear && !wearing ? () => _wear(shown) : null,
            ),
            if (!_canWear) ...[
              const SizedBox(height: 8),
              Text(
                t.mcSkinNeedsMicrosoft,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 8),
            LumaGhostButton(
              label: t.mcSkinSavePng,
              icon: Icons.download_rounded,
              expand: true,
              onTap: () => _export(shown),
            ),
          ],
        ],
      ),
    );
  }

  static bool _sameLook(_ShownSkin a, _ShownSkin b) {
    if (a.slim != b.slim) return false;
    for (var i = 0; i < a.model.pixels.length; i++) {
      if (a.model.pixels[i] != b.model.pixels[i]) return false;
    }
    return true;
  }

  Widget _wardrobe(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final library = _library;
    final saved = [
      for (final skin in library?.skins ?? const <SavedSkin>[])
        if (_models.containsKey(skin.id)) skin,
    ];
    final heading = TextStyle(
      color: luma.textPrimary,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    final current = _current;
    final profile = _profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_canWear) ...[
          Text(t.mcSkinOnAccount(_account!.username), style: heading),
          const SizedBox(height: 10),
          if (_profileError case final String error)
            _ProfileProblem(
              message: error,
              action: _signInAgain
                  ? LumaPrimaryButton(
                      label: t.minecraftLauncherSignInMicrosoft,
                      icon: Icons.window_rounded,
                      loading: _busy,
                      onTap: _signIn,
                    )
                  : LumaGhostButton(label: t.commonRetry, onTap: _loadProfile),
            )
          else if (_loadingProfile && profile == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (current != null)
                  _SkinTile(
                    skin: current.model,
                    slim: current.slim,
                    label: t.mcSkinCurrent,
                    selected: identical(_shown, current),
                    onTap: () => setState(() => _shown = current),
                    menu: [
                      (
                        icon: Icons.bookmark_add_outlined,
                        label: t.mcSkinKeep,
                        run: () => _run(
                          () => _add(
                            current.png,
                            _account?.username ?? '',
                            slim: current.slim,
                          ),
                        ),
                      ),
                    ],
                  ),
                if (profile != null && profile.capes.isNotEmpty) ...[
                  _CapeTile(
                    label: t.mcSkinNoCape,
                    selected: profile.activeCape == null,
                    onTap: () => _wearCape(null),
                  ),
                  for (final cape in profile.capes)
                    _CapeTile(
                      label: cape.name,
                      image: _capeImages[cape.id],
                      selected: cape.active,
                      onTap: () => _wearCape(cape.id),
                    ),
                ],
              ],
            ),
          const SizedBox(height: 24),
        ],
        Text(t.mcSkinSaved, style: heading),
        const SizedBox(height: 10),
        if (library == null)
          const Center(child: CircularProgressIndicator(strokeWidth: 2.4))
        else if (saved.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: LumaEmptyState(
              icon: Icons.checkroom_rounded,
              title: t.mcSkinNoneSaved,
              subtitle: t.mcSkinNoneSavedHint,
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final skin in saved)
                _SkinTile(
                  key: ValueKey(skin.id),
                  skin: _models[skin.id]!.$1,
                  slim: skin.slim,
                  label: skin.name.isEmpty ? t.mcSkinUnnamed : skin.name,
                  selected: _shown?.saved?.id == skin.id,
                  onTap: () => setState(() => _shown = _pick(skin)),
                  menu: [
                    (
                      icon: Icons.edit_outlined,
                      label: t.commonRename,
                      run: () => _rename(skin),
                    ),
                    (
                      icon: Icons.delete_outline_rounded,
                      label: t.commonDelete,
                      run: () => _remove(skin),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

class _ProfileProblem extends StatelessWidget {
  const _ProfileProblem({required this.message, required this.action});
  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, color: luma.warning),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, style: TextStyle(color: luma.textSecondary)),
          ),
          const SizedBox(width: 12),
          action,
        ],
      ),
    );
  }
}

/// The big model; dragging turns it.
class _TurntableSkin extends StatefulWidget {
  const _TurntableSkin({required this.skin, required this.slim});
  final McSkin skin;
  final bool slim;

  @override
  State<_TurntableSkin> createState() => _TurntableSkinState();
}

class _TurntableSkinState extends State<_TurntableSkin> {
  double _yaw = 0.5;
  double _pitch = 0.15;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onPanUpdate: (details) => setState(() {
      _yaw += details.delta.dx * 0.012;
      _pitch = (_pitch + details.delta.dy * 0.008).clamp(-0.9, 0.9);
    }),
    child: MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: McSkinModelPainter(
            skin: widget.skin,
            revision: 0,
            slim: widget.slim,
            overlay: true,
            yaw: _yaw,
            pitch: _pitch,
            background: context.luma.surfaceHover,
          ),
        ),
      ),
    ),
  );
}

typedef _TileAction = ({IconData icon, String label, VoidCallback run});

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.menu = const [],
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final List<_TileAction> menu;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    return SizedBox(
      width: 128,
      height: 188,
      child: Material(
        color: selected
            ? Color.alphaBlend(brand.fill.withValues(alpha: 0.1), luma.surface)
            : luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? brand.fill : luma.border.withValues(alpha: 0.6),
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
                  child: Column(
                    children: [
                      Expanded(child: Center(child: child)),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (menu.isNotEmpty)
                Positioned(
                  top: 0,
                  right: 0,
                  child: PopupMenuButton<int>(
                    tooltip: L.of(context).commonMore,
                    color: luma.surface,
                    iconSize: 18,
                    icon: Icon(Icons.more_vert_rounded, color: luma.textMuted),
                    onSelected: (i) => menu[i].run(),
                    itemBuilder: (context) => [
                      for (var i = 0; i < menu.length; i++)
                        PopupMenuItem(
                          value: i,
                          child: LauncherMenuRow(
                            icon: menu[i].icon,
                            label: menu[i].label,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkinTile extends StatelessWidget {
  const _SkinTile({
    super.key,
    required this.skin,
    required this.slim,
    required this.label,
    required this.selected,
    required this.onTap,
    this.menu = const [],
  });
  final McSkin skin;
  final bool slim;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final List<_TileAction> menu;

  @override
  Widget build(BuildContext context) => _Tile(
    label: label,
    selected: selected,
    onTap: onTap,
    menu: menu,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: McSkinModelPainter(
          skin: skin,
          revision: 0,
          slim: slim,
          overlay: true,
          yaw: 0.45,
          pitch: 0.12,
        ),
      ),
    ),
  );
}

class _CapeTile extends StatelessWidget {
  const _CapeTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.image,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ui.Image? image;

  @override
  Widget build(BuildContext context) {
    final cape = image;
    return _Tile(
      label: label,
      selected: selected,
      onTap: onTap,
      child: cape == null
          ? Icon(
              Icons.block_rounded,
              size: 34,
              color: context.luma.textMuted,
            )
          : AspectRatio(
              aspectRatio: 10 / 16,
              child: CustomPaint(painter: _CapePainter(cape)),
            ),
    );
  }
}

/// The outside of a cape: a 10 × 16 patch of its 64 × 32 sheet.
class _CapePainter extends CustomPainter {
  const _CapePainter(this.image);
  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = image.width / 64;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(scale, scale, 10 * scale, 16 * scale),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.none,
    );
  }

  @override
  bool shouldRepaint(_CapePainter oldDelegate) => oldDelegate.image != image;
}
