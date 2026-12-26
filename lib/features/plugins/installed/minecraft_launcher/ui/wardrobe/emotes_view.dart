import 'package:flutter/material.dart';

import '../../../../../../app/smooth_scroll.dart';
import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../lumina/lumina_dialogs.dart';
import '../../../../../../lumina/lumina_prices.dart';
import '../../../../../../lumina/lumina_rarity.dart';
import '../../../../../../lumina/lumina_scope.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../../game_tools/minecraft/data/skin_model.dart';
import '../../logic/wardrobe/avatar_model.dart';
import '../../logic/wardrobe/cosmetic_catalogue.dart';
import '../../logic/wardrobe/emotes.dart';
import '../../logic/wardrobe/wardrobe_mannequin.dart';
import '../../logic/wardrobe/wardrobe_store.dart';
import '../../logic/wardrobe/wardrobe_views.dart';
import '../launcher_kit.dart';
import 'avatar_view.dart';
import 'wardrobe_kit.dart';

/// The emotes: which ones are on the wheel in the game, and all of them to
/// try on the stand.
class EmotesView extends StatelessWidget {
  const EmotesView({
    super.key,
    required this.catalogue,
    required this.store,
    required this.query,
    required this.playing,
    required this.onPlay,
    required this.padding,
    this.mannequin,
  });

  final CosmeticCatalogue catalogue;
  final WardrobeStore store;
  final String query;

  /// The emote the stand is doing.
  final String? playing;

  /// Null stops it.
  final ValueChanged<Emote?> onPlay;
  final EdgeInsets padding;

  /// The player, or null for [wardrobeMannequin].
  final Mannequin? mannequin;

  static Mannequin? _cachedFor;
  static AvatarModel? _cachedModel;

  static AvatarModel _modelFor(Mannequin mannequin) {
    if (_cachedFor == mannequin && _cachedModel != null) {
      return _cachedModel!;
    }
    _cachedFor = mannequin;
    return _cachedModel = AvatarModel(
      skin: mannequin.skin,
      slim: mannequin.slim,
    );
  }

  void _toggleOnWheel(BuildContext context, Emote emote, bool on) {
    if (on) {
      store.removeFromWheel(emote.id);
    } else if (!store.addToWheel(emote.id)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(L.of(context).mcEmoteWheelFull)));
    }
  }

  Future<void> _buy(BuildContext context, Emote emote, AvatarModel model) async {
    final t = L.of(context);
    final name = emote.nameIn(catalogueLanguage(context));
    final bought = await showLuminaPurchase(
      context,
      item: emote.id,
      name: name,
      what: t.luminaBuyEmote,
      picture: EmotePicture(emote: emote, model: model, hovering: true),
    );
    if (!bought) return;
    store.addToWheel(emote.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t.luminaBought(name))));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final lumina = LuminaScope.maybeOf(context);
    final language = catalogueLanguage(context);
    final search = query.trim().toLowerCase();
    int priceOf(Emote emote) =>
        lumina?.priceOf(emote.id) ?? kLuminaPrices[emote.id] ?? 0;
    LuminaRarity rarityOf(Emote emote) => luminaRarityForPrice(priceOf(emote));
    final shown = [
      for (final emote in catalogue.emotes)
        if (emote.nameIn(language).toLowerCase().contains(search) ||
            emote.nameIn('en').toLowerCase().contains(search) ||
            luminaRarityLabel(t, rarityOf(emote)).toLowerCase().contains(search) ||
            luminaRarityEnglish(rarityOf(emote)).contains(search))
          emote,
    ]..sort((a, b) {
      final byRarity = rarityOf(a).index.compareTo(rarityOf(b).index);
      return byRarity != 0 ? byRarity : priceOf(a).compareTo(priceOf(b));
    });
    return ValueListenableBuilder<McSkin>(
      valueListenable: wardrobeMannequin,
      builder: (context, skin, _) {
        final model = _modelFor(mannequin ?? (skin: skin, slim: false));
        return ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final wheel = store.value.wheel;
            return SmoothScroll(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: padding.copyWith(top: 0, bottom: 20),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          WardrobeHeading(
                            t.mcEmoteWheel,
                            subtitle: t.mcEmoteWheelHint,
                          ),
                          const SizedBox(height: 12),
                          _Wheel(catalogue: catalogue, store: store),
                          const SizedBox(height: 22),
                          WardrobeHeading(t.mcEmoteAll),
                        ],
                      ),
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: LumaEmptyState(
                        icon: Icons.search_off_rounded,
                        title: t.mcWardrobeNothingFound,
                      ),
                    )
                  else
                    SliverPadding(
                      padding: padding.copyWith(top: 0),
                      sliver: SliverGrid.builder(
                        gridDelegate: wardrobeGrid,
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final emote = shown[i];
                          final on = wheel.contains(emote.id);
                          final active = playing == emote.id;
                          final forSale =
                              !on && !(lumina?.owns(emote.id) ?? false);
                          final itemPrice =
                              lumina?.priceOf(emote.id) ??
                              kLuminaPrices[emote.id];
                          return WardrobeCard(
                            key: ValueKey(emote.id),
                            name: emote.nameIn(language),
                            selected: on,
                            action: on ? t.mcEmoteOffWheel : t.mcEmoteOnWheel,
                            actionIcon: on
                                ? Icons.check_rounded
                                : Icons.add_rounded,
                            price: !forSale ? null : itemPrice,
                            rarity: itemPrice == null
                                ? null
                                : luminaRarityForPrice(itemPrice),
                            onAction: forSale
                                ? () => _buy(context, emote, model)
                                : () => _toggleOnWheel(context, emote, on),
                            onTap: () => onPlay(active ? null : emote),
                            picture: (hovering) => EmotePicture(
                              emote: emote,
                              model: model,
                              hovering: hovering,
                            ),
                            corner: EmotePlayBadge(playing: active),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class EmotePlayBadge extends StatelessWidget {
  const EmotePlayBadge({super.key, required this.playing});
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: playing ? brand.fill : luma.surface.withValues(alpha: 0.9),
        shape: BoxShape.circle,
      ),
      child: Icon(
        playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
        size: 17,
        color: playing ? brand.onFill : luma.textSecondary,
      ),
    );
  }
}

/// Holds a moment out of the emote, and does it all under the pointer.
class EmotePicture extends StatefulWidget {
  const EmotePicture({
    super.key,
    required this.emote,
    required this.model,
    required this.hovering,
  });
  final Emote emote;
  final AvatarModel model;
  final bool hovering;

  @override
  State<EmotePicture> createState() => _EmotePictureState();
}

class _EmotePictureState extends State<EmotePicture> {
  late EmotePlay? _play = widget.hovering ? EmotePlay(widget.emote) : null;

  @override
  void didUpdateWidget(EmotePicture old) {
    super.didUpdateWidget(old);
    if (old.hovering == widget.hovering) return;
    _play = widget.hovering ? EmotePlay(widget.emote) : null;
  }

  @override
  Widget build(BuildContext context) => AvatarView(
    model: widget.model,
    camera: emoteCamera,
    play: _play,
    poseAt: (widget.emote, tellingMoment(widget.emote)),
    onPlayed: () {
      if (mounted && widget.hovering) {
        setState(() => _play = EmotePlay(widget.emote));
      }
    },
  );
}

/// The eight places on the wheel, in the order the game shows them.
class _Wheel extends StatelessWidget {
  const _Wheel({required this.catalogue, required this.store});
  final CosmeticCatalogue catalogue;
  final WardrobeStore store;

  @override
  Widget build(BuildContext context) {
    final wheel = store.value.wheel;
    return LayoutBuilder(
      builder: (context, constraints) {
        final across = constraints.maxWidth < 620 ? 2 : 4;
        const gap = 8.0;
        final width = (constraints.maxWidth - gap * (across - 1)) / across;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < wheel.length; i++)
              SizedBox(
                width: width.floorToDouble(),
                child: _place(context, i, catalogue.emote(wheel[i])),
              ),
          ],
        );
      },
    );
  }

  Widget _place(BuildContext context, int index, Emote? emote) {
    final chip = _WheelPlace(
      index: index,
      emote: emote,
      onRemove: emote == null ? null : () => store.removeFromWheel(emote.id),
    );
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != index,
      onAcceptWithDetails: (details) => store.swapOnWheel(details.data, index),
      builder: (context, over, _) => emote == null
          ? _WheelPlace(index: index, emote: null, highlighted: over.isNotEmpty)
          : Draggable<int>(
              data: index,
              feedback: Material(
                type: MaterialType.transparency,
                child: SizedBox(
                  width: 170,
                  child: _WheelPlace(
                    index: index,
                    emote: emote,
                    highlighted: true,
                  ),
                ),
              ),
              childWhenDragging: Opacity(opacity: 0.35, child: chip),
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: over.isEmpty
                    ? chip
                    : _WheelPlace(
                        index: index,
                        emote: emote,
                        highlighted: true,
                      ),
              ),
            ),
    );
  }
}

class _WheelPlace extends StatelessWidget {
  const _WheelPlace({
    required this.index,
    required this.emote,
    this.onRemove,
    this.highlighted = false,
  });
  final int index;
  final Emote? emote;
  final VoidCallback? onRemove;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final emote = this.emote;
    return Container(
      height: 42,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: emote == null ? Colors.transparent : luma.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlighted ? launcherBrand(luma).fill : luma.border,
        ),
      ),
      child: Row(
        children: [
          Text(
            '${index + 1}',
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              emote?.nameIn(catalogueLanguage(context)) ?? t.mcEmoteNoneHere,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: emote == null ? luma.textMuted : luma.textPrimary,
                fontSize: 13.5,
                fontWeight: emote == null ? FontWeight.w400 : FontWeight.w600,
              ),
            ),
          ),
          if (onRemove case final VoidCallback remove)
            McRoundIconButton(
              icon: Icons.close_rounded,
              tooltip: t.mcEmoteOffWheel,
              size: 28,
              filled: false,
              onTap: remove,
            ),
        ],
      ),
    );
  }
}
