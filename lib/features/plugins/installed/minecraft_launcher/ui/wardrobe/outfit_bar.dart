import 'package:flutter/material.dart';

import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../logic/launcher_prefs.dart';
import '../../logic/luma_client.dart';
import '../../logic/wardrobe/wardrobe_store.dart';
import '../launcher_kit.dart';

/// Which outfit is on, with the one before and after it a tap away.
class OutfitBar extends StatelessWidget {
  const OutfitBar({super.key, required this.store});
  final WardrobeStore store;

  static String nameOf(L t, Wardrobe wardrobe, Outfit outfit) =>
      outfit.name.isEmpty
      ? t.mcWardrobeOutfit(wardrobe.outfits.indexOf(outfit) + 1)
      : outfit.name;

  Future<void> _rename(BuildContext context) async {
    final t = L.of(context);
    final controller = TextEditingController(text: store.value.active.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mcWardrobeRenameOutfit),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: InputDecoration(labelText: t.commonName, counterText: ''),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(t.commonSave),
          ),
        ],
      ),
    );
    if (name != null) store.rename(name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final wardrobe = store.value;
        final several = wardrobe.outfits.length > 1;
        return Row(
          children: [
            _BarButton(
              icon: Icons.arrow_back_rounded,
              tooltip: t.mcWardrobePreviousOutfit,
              onTap: several ? () => store.step(-1) : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Material(
                color: luma.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: luma.border.withValues(alpha: 0.7)),
                ),
                clipBehavior: Clip.antiAlias,
                child: PopupMenuButton<VoidCallback>(
                  tooltip: t.commonMore,
                  color: luma.surface,
                  onSelected: (run) => run(),
                  itemBuilder: (menuContext) => [
                    if (several) ...[
                      for (final outfit in wardrobe.outfits)
                        PopupMenuItem(
                          value: () => store.select(outfit.id),
                          child: LauncherMenuRow(
                            icon: outfit.id == wardrobe.activeId
                                ? Icons.check_rounded
                                : Icons.checkroom_rounded,
                            label: nameOf(t, wardrobe, outfit),
                          ),
                        ),
                      const PopupMenuDivider(),
                    ],
                    PopupMenuItem(
                      value: () => _rename(context),
                      child: LauncherMenuRow(
                        icon: Icons.edit_outlined,
                        label: t.commonRename,
                      ),
                    ),
                    PopupMenuItem(
                      value: () => store.add(copy: true),
                      child: LauncherMenuRow(
                        icon: Icons.copy_rounded,
                        label: t.mcWardrobeCopyOutfit,
                      ),
                    ),
                    PopupMenuItem(
                      value: store.removeActive,
                      child: LauncherMenuRow(
                        icon: Icons.delete_outline_rounded,
                        label: t.commonDelete,
                        color: luma.danger,
                      ),
                    ),
                  ],
                  child: SizedBox(
                    height: 40,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            nameOf(t, wardrobe, wardrobe.active),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 18,
                          color: luma.textMuted,
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _BarButton(
              icon: Icons.arrow_forward_rounded,
              tooltip: t.mcWardrobeNextOutfit,
              onTap: several ? () => store.step(1) : null,
            ),
            const SizedBox(width: 8),
            _BarButton(
              icon: Icons.add_rounded,
              tooltip: t.mcWardrobeNewOutfit,
              onTap: wardrobe.outfits.length < Wardrobe.mostOutfits
                  ? store.add
                  : null,
            ),
          ],
        );
      },
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: Material(
        color: luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: luma.border.withValues(alpha: 0.7)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              icon,
              size: 20,
              color: onTap == null
                  ? luma.textMuted.withValues(alpha: 0.5)
                  : luma.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the outfit shows in the game, and a way out of it.
class OutfitFooter extends StatelessWidget {
  const OutfitFooter({super.key, required this.store});
  final WardrobeStore store;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final prefs = LauncherPrefsStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, prefs]),
      builder: (context, _) {
        final off = prefs.loaded && !prefs.value.lumaClient;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              off
                  ? t.mcWardrobeClientOff
                  : t.mcWardrobeInGame(LumaClient.versions),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: off ? luma.warning : luma.textMuted,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            if (off)
              TextButton(
                onPressed: () =>
                    prefs.save(prefs.value.copyWith(lumaClient: true)),
                child: Text(t.mcClientUse),
              )
            else if (store.value.active.worn.isNotEmpty)
              TextButton(
                onPressed: store.takeEverythingOff,
                child: Text(t.mcWardrobeTakeAllOff),
              ),
          ],
        );
      },
    );
  }
}
