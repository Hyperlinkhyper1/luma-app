import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../../app/smooth_scroll.dart';
import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../lumina/lumina_dialogs.dart';
import '../../../../../../lumina/lumina_scope.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../../game_tools/minecraft/data/skin_model.dart';
import '../../../text_library/minecraft/player_skin.dart' show fetchSkinByName;
import '../../data/minecraft_launcher_database.dart';
import '../../logic/microsoft_auth_client.dart';
import '../../logic/minecraft_session.dart';
import '../../logic/skin_library.dart';
import '../../logic/skin_profile_client.dart';
import '../../logic/wardrobe/avatar_model.dart';
import '../../logic/wardrobe/avatar_rasterizer.dart';
import '../../logic/wardrobe/cosmetic_catalogue.dart';
import '../../logic/wardrobe/cosmetics.dart';
import '../../logic/wardrobe/emotes.dart';
import '../../logic/wardrobe/wardrobe_mannequin.dart';
import '../../logic/wardrobe/wardrobe_store.dart';
import '../../minecraft_launcher_scope.dart';
import '../instance_actions.dart';
import '../launcher_kit.dart';
import '../microsoft_sign_in.dart';
import 'avatar_view.dart';
import 'cosmetics_view.dart';
import 'emotes_view.dart';
import 'featured_view.dart';
import 'outfit_bar.dart';
import 'skin_tiles.dart';
import 'wardrobe_kit.dart';

enum WardrobeTab { featured, cosmetics, emotes, skins }

/// One item or a whole bundle tried on the stand without being bought.
class _Trying {
  const _Trying(this.items, {this.label});
  final List<(Cosmetic, WornItem)> items;
  final String? label;

  WornItem? get single => items.length == 1 && label == null ? items.first.$2 : null;
  String nameIn(String language) => label ?? items.first.$1.nameIn(language);
  bool hasSlot(CosmeticSlot slot) => items.any((e) => e.$1.slot == slot);
}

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

/// The launcher's wardrobe: 3D clothes and emotes the Luma Client shows in
/// the game, and the skins kept on this device. The stand shows it all on the
/// player's own skin.
///
/// Wearing a skin or cape changes it on the account, the same as in the
/// official launcher. Outfits stay on this device.
class WardrobePage extends StatefulWidget {
  const WardrobePage({
    super.key,
    this.initialTab = WardrobeTab.featured,
    this.store,
  });

  final WardrobeTab initialTab;

  /// Where the outfits are kept, when not in the shared place.
  final WardrobeStore? store;

  @override
  State<WardrobePage> createState() => _WardrobePageState();
}

class _WardrobePageState extends State<WardrobePage> {
  final _client = SkinProfileClient();
  late final _store = widget.store ?? WardrobeStore.instance;

  /// Someone who comes back from the game may have changed clothes there.
  late final AppLifecycleListener _lifecycle;
  final _search = TextEditingController();
  StreamSubscription<McAccount?>? _accountSub;

  late WardrobeTab _tab = widget.initialTab;
  CosmeticCatalogue? _catalogue;
  AvatarModel? _avatar;
  int _dressing = 0;
  EmotePlay? _play;
  AvatarTurn? _turn;
  final _zoom = AvatarZoom();

  /// On the stand without being bought. It never reaches the outfit.
  _Trying? _trying;

  SkinLibrary? _library;
  final _models = <String, (McSkin, Uint8List)>{};
  McAccount? _account;
  McSkinProfile? _profile;
  String? _profileError;

  /// The profile failed to load because the saved sign-in is dead.
  bool _signInAgain = false;
  _ShownSkin? _current;
  _ShownSkin? _shown;

  /// The account's skin as everyone can look it up, for the stand while the
  /// account itself can't be reached.
  _ShownSkin? _borrowed;
  final _capeImages = <String, ui.Image>{};
  bool _loadingProfile = false;
  bool _busy = false;
  int _request = 0;

  static final _defaultSkin = mcDefaultSkin();

  bool get _canWear => _account?.type == 'microsoft';

  @override
  void initState() {
    super.initState();
    _store.addListener(_dress);
    _lifecycle = AppLifecycleListener(onResume: _store.refresh);
    unawaited(_openCatalogue());
    unawaited(loadWardrobeMannequin());
    _openLibrary();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) LuminaScope.read(context)?.refresh();
    });
    _accountSub = MinecraftLauncherScope.read(context)
        .watchActiveAccount()
        .listen((account) {
          if (!mounted) return;
          final changed =
              account?.uuid != _account?.uuid ||
              _signInAgain && account?.accessToken != _account?.accessToken;
          if (account?.uuid != _account?.uuid) _borrowed = null;
          _account = account;
          if (changed || _profile == null && _profileError == null) {
            _loadProfile();
          }
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lumina = LuminaScope.maybeOf(context);
    if (lumina == null || !lumina.confirmed) return;
    unawaited(
      _store.load().then((_) {
        if (mounted && lumina.confirmed) _store.keepOnly(lumina.owns);
      }),
    );
  }

  @override
  void dispose() {
    _store.removeListener(_dress);
    _lifecycle.dispose();
    _accountSub?.cancel();
    _search.dispose();
    _zoom.dispose();
    for (final image in _capeImages.values) {
      image.dispose();
    }
    super.dispose();
  }

  Future<void> _openCatalogue() async {
    await _store.refresh();
    final catalogue = await CosmeticCatalogue.load();
    if (!mounted) return;
    setState(() => _catalogue = catalogue);
    await _dress();
  }

  /// Puts what the stand shows together: the skin, and over it the outfit.
  /// On the skins tab only the skin, so nothing hides it.
  Future<void> _dress() async {
    final turn = ++_dressing;
    final worn = <WornCosmetic>[];
    final catalogue = _catalogue;
    if (catalogue != null && _tab != WardrobeTab.skins) {
      final outfit = {..._store.value.active.worn};
      if (_trying case final _Trying trying) {
        for (final (cosmetic, item) in trying.items) {
          outfit[cosmetic.slot] = item;
        }
      }
      for (final item in outfit.values) {
        final cosmetic = catalogue.cosmetic(item.id);
        if (cosmetic == null) continue;
        final texture = await catalogue.texture(cosmetic, item.variant);
        if (!mounted || turn != _dressing) return;
        worn.add(
          WornCosmetic(
            cosmetic,
            texture,
            hand: item.hand,
            offset: item.offset,
          ),
        );
      }
    }
    if (!mounted) return;
    final skin = _shown ?? _borrowed;
    setState(() {
      _avatar = AvatarModel(
        skin: skin?.model ?? _defaultSkin,
        slim: skin?.slim ?? false,
        worn: worn,
      );
    });
  }

  /// The cards show everything on the same skin as the stand.
  Mannequin? get _mannequin => switch (_shown ?? _borrowed) {
    final _ShownSkin skin => (skin: skin.model, slim: skin.slim),
    null => null,
  };

  void _show(_ShownSkin? skin) {
    setState(() => _shown = skin);
    unawaited(_dress());
  }

  Future<void> _borrowSkin() async {
    final account = _account;
    if (account == null || _shown != null || _borrowed != null) return;
    try {
      final skin = await fetchSkinByName(account.username);
      final model = McSkin.fromPng(skin.png);
      if (!mounted || model == null || account.uuid != _account?.uuid) return;
      _borrowed = _ShownSkin(
        model: model,
        png: skin.png,
        slim: skin.model == 'slim',
      );
      await _dress();
    } catch (_) {
      // The stand keeps luma's own figure.
    }
  }

  void _openTab(WardrobeTab tab) {
    setState(() {
      _tab = tab;
      _play = null;
      _trying = null;
      _search.clear();
    });
    unawaited(_dress());
  }

  void _worn(Cosmetic cosmetic) {
    _trying = null;
    _turnTo(cosmetic);
    unawaited(_dress());
  }

  void _try((Cosmetic, WornItem)? trying) {
    setState(() => _trying = trying == null ? null : _Trying([trying]));
    if (trying case (final cosmetic, _)) _turnTo(cosmetic);
    unawaited(_dress());
  }

  void _tryBundle(String name, List<(Cosmetic, WornItem)> items) {
    setState(() {
      _trying = items.isEmpty ? null : _Trying(items, label: name);
      if (items.isNotEmpty) _turn = AvatarTurn(0.5);
    });
    unawaited(_dress());
  }

  void _turnTo(Cosmetic cosmetic) => setState(() {
    _turn = AvatarTurn(switch (cosmetic.slot) {
      CosmeticSlot.cape ||
      CosmeticSlot.back ||
      CosmeticSlot.wings ||
      CosmeticSlot.tail => math.pi - 0.5,
      _ => 0.5,
    });
  });

  void _playEmote(Emote? emote) => setState(() {
    _play = emote == null ? null : EmotePlay(emote);
    if (emote != null) _turn = AvatarTurn(0.5);
  });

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
    unawaited(_dress());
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
        unawaited(_borrowSkin());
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
    unawaited(_dress());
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
    if (mounted) _show(_pick(saved));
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
    unawaited(_dress());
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
    unawaited(_dress());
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
    _show(next);
    if (next.saved case final SavedSkin saved) unawaited(_update(saved));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 860;
      final padding = EdgeInsets.fromLTRB(24, 0, wide ? 20 : 24, 32);
      final page = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: padding.copyWith(top: 8, bottom: 16),
            child: _header(context),
          ),
          Expanded(child: _content(context, padding)),
        ],
      );
      if (!wide) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: SizedBox(
                height: (constraints.maxHeight * 0.42).clamp(220, 420),
                child: _side(context),
              ),
            ),
            Expanded(child: page),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: page),
          SizedBox(
            width: constraints.maxWidth >= 1200 ? 380 : 310,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 24, 24),
              child: _side(context),
            ),
          ),
        ],
      );
    },
  );

  Widget _header(BuildContext context) {
    final t = L.of(context);
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (tab, icon, label) in [
              (
                WardrobeTab.featured,
                Icons.auto_awesome_rounded,
                t.mcWardrobeFeatured,
              ),
              (
                WardrobeTab.cosmetics,
                Icons.checkroom_rounded,
                t.mcWardrobeCosmetics,
              ),
              (
                WardrobeTab.emotes,
                Icons.emoji_people_rounded,
                t.mcWardrobeEmotes,
              ),
              (WardrobeTab.skins, Icons.brush_rounded, t.mcSkinTitle),
            ])
              _TabButton(
                icon: icon,
                label: label,
                selected: _tab == tab,
                onTap: () => _openTab(tab),
              ),
          ],
        ),
        if (_tab == WardrobeTab.skins)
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
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const LuminaBalanceButton(),
              SizedBox(width: 210, child: _searchField(context)),
            ],
          ),
      ],
    );
  }

  Widget _searchField(BuildContext context) {
    final luma = context.luma;
    final radius = BorderRadius.circular(12);
    return TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      style: TextStyle(color: luma.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        hintText: L.of(context).commonSearch,
        prefixIcon: Icon(Icons.search_rounded, color: luma.textMuted, size: 20),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: luma.textMuted,
                ),
                onPressed: () => setState(_search.clear),
              ),
        filled: true,
        fillColor: luma.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: luma.border.withValues(alpha: 0.6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: launcherBrand(luma).fill),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, EdgeInsets padding) {
    final catalogue = _catalogue;
    if (_tab != WardrobeTab.skins && catalogue == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    return switch (_tab) {
      WardrobeTab.featured => FeaturedView(
        catalogue: catalogue!,
        store: _store,
        query: _search.text,
        onWorn: _worn,
        onTryItem: _try,
        onTryBundle: _tryBundle,
        playing: _play?.emote.id,
        onPlay: _playEmote,
        padding: padding,
        mannequin: _mannequin,
      ),
      WardrobeTab.cosmetics => CosmeticsView(
        catalogue: catalogue!,
        store: _store,
        query: _search.text,
        onWorn: _worn,
        trying: _trying?.single,
        onTry: _try,
        padding: padding,
        mannequin: _mannequin,
      ),
      WardrobeTab.emotes => EmotesView(
        catalogue: catalogue!,
        store: _store,
        query: _search.text,
        playing: _play?.emote.id,
        onPlay: _playEmote,
        padding: padding,
        mannequin: _mannequin,
      ),
      WardrobeTab.skins => SmoothScroll(
        child: ListView(
          key: const ValueKey('skins'),
          padding: padding,
          children: [_skins(context)],
        ),
      ),
    };
  }

  Widget _side(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_tab != WardrobeTab.skins) ...[
        OutfitBar(store: _store),
        const SizedBox(height: 10),
      ],
      Expanded(
        child: Stack(
          fit: StackFit.expand,
          children: [
            _stand(context),
            if (_trying case final _Trying trying)
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Center(child: _tryingLabel(context, trying)),
              ),
            if (_avatar != null)
              Positioned(right: 10, bottom: 10, child: _zoomButtons(context)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (_tab == WardrobeTab.skins)
        ..._skinControls(context)
      else
        OutfitFooter(store: _store),
    ],
  );

  Widget _tryingLabel(BuildContext context, _Trying trying) {
    final luma = context.luma;
    final t = L.of(context);
    return Material(
      color: luma.surface.withValues(alpha: 0.92),
      shape: StadiumBorder(side: BorderSide(color: luma.border)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 3, 4, 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                t.luminaTryingOn(trying.nameIn(catalogueLanguage(context))),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            McRoundIconButton(
              icon: Icons.close_rounded,
              tooltip: t.luminaStopTrying,
              size: 28,
              filled: false,
              onTap: () => _try(null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stand(BuildContext context) {
    final luma = context.luma;
    final avatar = _avatar;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: luma.border.withValues(alpha: 0.7)),
        gradient: RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 0.9,
          colors: [
            Color.lerp(luma.surfaceHover, luma.accent, 0.1)!,
            luma.surface,
          ],
        ),
      ),
      child: avatar == null
          ? null
          : LayoutBuilder(
              builder: (context, constraints) {
                // Hats need room above the player, wings and pets next to it.
                final dressed = _tab != WardrobeTab.skins;
                final wide =
                    dressed &&
                    const [
                      CosmeticSlot.wings,
                      CosmeticSlot.pet,
                      CosmeticSlot.aura,
                    ].any(
                      (slot) =>
                          (_trying?.hasSlot(slot) ?? false) ||
                          _store.value.active.worn.containsKey(slot),
                    );
                final shape = constraints.maxHeight / constraints.maxWidth;
                return AvatarView(
                  model: avatar,
                  camera: AvatarCamera(
                    yaw: 0.5,
                    pitch: 0.12,
                    lookAt: Vec3(0, dressed ? 20 : 17.5, 0),
                    span: math.max(dressed ? 54 : 46, (wide ? 45 : 27) * shape),
                  ),
                  turnable: true,
                  moving: true,
                  turn: _turn,
                  zoom: _zoom,
                  play: _play,
                  onPlayed: () {
                    if (mounted) setState(() => _play = null);
                  },
                );
              },
            ),
    );
  }

  Widget _zoomButtons(BuildContext context) {
    final t = L.of(context);
    return ListenableBuilder(
      listenable: _zoom,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          McRoundIconButton(
            icon: Icons.zoom_in_rounded,
            tooltip: t.schemViewerZoomIn,
            size: 32,
            onTap: _zoom.canZoomIn ? _zoom.zoomIn : null,
          ),
          const SizedBox(height: 6),
          McRoundIconButton(
            icon: Icons.zoom_out_rounded,
            tooltip: t.schemViewerZoomOut,
            size: 32,
            onTap: _zoom.canZoomOut ? _zoom.zoomOut : null,
          ),
        ],
      ),
    );
  }

  List<Widget> _skinControls(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final shown = _shown;
    if (shown == null) return const [];
    final wearing =
        identical(shown, _current) ||
        (_current != null && _sameLook(shown, _current!));
    return [
      Text(
        shown.saved == null
            ? t.mcSkinCurrent
            : (shown.saved!.name.isEmpty ? t.mcSkinUnnamed : shown.saved!.name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: luma.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 10),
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
      const SizedBox(height: 12),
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
          style: TextStyle(color: luma.textMuted, fontSize: 12.5, height: 1.35),
        ),
      ],
      const SizedBox(height: 8),
      LumaGhostButton(
        label: t.mcSkinSavePng,
        icon: Icons.download_rounded,
        expand: true,
        onTap: () => _export(shown),
      ),
    ];
  }

  static bool _sameLook(_ShownSkin a, _ShownSkin b) {
    if (a.slim != b.slim) return false;
    for (var i = 0; i < a.model.pixels.length; i++) {
      if (a.model.pixels[i] != b.model.pixels[i]) return false;
    }
    return true;
  }

  Widget _skins(BuildContext context) {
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
            SkinProfileProblem(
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
                  SkinTile(
                    skin: current.model,
                    slim: current.slim,
                    label: t.mcSkinCurrent,
                    selected: identical(_shown, current),
                    onTap: () => _show(current),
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
                  CapeTile(
                    label: t.mcSkinNoCape,
                    selected: profile.activeCape == null,
                    onTap: () => _wearCape(null),
                  ),
                  for (final cape in profile.capes)
                    CapeTile(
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
                SkinTile(
                  key: ValueKey(skin.id),
                  skin: _models[skin.id]!.$1,
                  slim: skin.slim,
                  label: skin.name.isEmpty ? t.mcSkinUnnamed : skin.name,
                  selected: _shown?.saved?.id == skin.id,
                  onTap: () => _show(_pick(skin)),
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

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    final color = selected ? brand.onFill : luma.textSecondary;
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? brand.fill : luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? brand.fill : luma.border.withValues(alpha: 0.7),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
