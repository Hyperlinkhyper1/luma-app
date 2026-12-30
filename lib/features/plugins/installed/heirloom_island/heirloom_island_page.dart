import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'heirloom_island_scope.dart';
import 'logic/heirloom_game.dart';

/// Downloads and starts the game Heirloom Island, which has its own window.
class HeirloomIslandPage extends StatefulWidget {
  const HeirloomIslandPage({super.key});

  static const cover = 'assets/heirloom_island/cover.jpg';

  @override
  State<HeirloomIslandPage> createState() => _HeirloomIslandPageState();
}

class _HeirloomIslandPageState extends State<HeirloomIslandPage> {
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final game = HeirloomIslandScope.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(game.load()));
  }

  Future<void> _remove(HeirloomGame game) async {
    final t = L.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.heirloomRemoveTitle),
        content: Text(t.heirloomRemoveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.heirloomRemove),
          ),
        ],
      ),
    );
    if (sure ?? false) await game.remove();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final game = HeirloomIslandScope.of(context);
    if (game.status == HeirloomStatus.unsupported) {
      return LumaEmptyState(
        icon: Icons.desktop_windows_rounded,
        title: t.heirloomWindowsOnlyTitle,
        subtitle: t.heirloomWindowsOnlyBody,
      );
    }
    final luma = context.luma;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.asset(
                    HeirloomIslandPage.cover,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                t.pluginNameHeirloomIsland,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t.heirloomAbout,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              _Controls(game: game, onRemove: () => _remove(game)),
              if (game.problem != null) ...[
                const SizedBox(height: 14),
                _Problem(problem: game.problem!),
              ],
              if (game.save != null) ...[
                const SizedBox(height: 14),
                Text(
                  game.save!.island.isEmpty
                      ? t.heirloomSavedOnTheWay(game.save!.player)
                      : t.heirloomSaved(game.save!.player, game.save!.island),
                  style: TextStyle(color: luma.textMuted, fontSize: 13.5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.game, required this.onRemove});

  final HeirloomGame game;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final size = t.heirloomMegabytes((game.release.bytes / 1000000).ceil());
    switch (game.status) {
      case HeirloomStatus.downloading || HeirloomStatus.unpacking:
        final unpacking = game.status == HeirloomStatus.unpacking;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              unpacking
                  ? t.heirloomUnpacking
                  : t.heirloomDownloading((game.progress * 100).floor()),
              style: TextStyle(
                color: luma.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: unpacking ? null : game.progress,
                      minHeight: 10,
                      color: luma.accent,
                      backgroundColor: luma.accentSubtle,
                    ),
                  ),
                ),
                if (!unpacking) ...[
                  const SizedBox(width: 14),
                  LumaGhostButton(label: t.commonCancel, onTap: game.cancel),
                ],
              ],
            ),
          ],
        );
      case HeirloomStatus.running:
        return Row(
          children: [
            Icon(Icons.sports_esports_rounded, color: luma.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t.heirloomRunning,
                style: TextStyle(color: luma.textPrimary),
              ),
            ),
          ],
        );
      case HeirloomStatus.ready:
        final language = Localizations.localeOf(context).languageCode;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IntrinsicWidth(
              child: LumaPrimaryButton(
                icon: Icons.play_arrow_rounded,
                label: t.heirloomPlay,
                onTap: () => unawaited(game.play(language)),
              ),
            ),
            if (game.outdated)
              IntrinsicWidth(
                child: LumaGhostButton(
                  icon: Icons.download_rounded,
                  label: t.heirloomUpdate(size),
                  onTap: () => unawaited(game.install()),
                ),
              ),
            IntrinsicWidth(
              child: LumaGhostButton(
                icon: Icons.delete_outline_rounded,
                label: t.heirloomRemove,
                onTap: onRemove,
              ),
            ),
          ],
        );
      case HeirloomStatus.missing:
        return Wrap(
          spacing: 14,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IntrinsicWidth(
              child: LumaPrimaryButton(
                icon: Icons.download_rounded,
                label: t.heirloomDownload(size),
                onTap: () => unawaited(game.install()),
              ),
            ),
            Text(
              t.heirloomDownloadHint,
              style: TextStyle(color: luma.textMuted, fontSize: 13.5),
            ),
          ],
        );
      case HeirloomStatus.checking || HeirloomStatus.unsupported:
        return const SizedBox(height: 44);
    }
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.problem});

  final HeirloomProblem problem;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Row(
      children: [
        Icon(Icons.error_outline_rounded, color: luma.danger, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(switch (problem) {
            HeirloomProblem.offline => t.heirloomProblemOffline,
            HeirloomProblem.unavailable => t.heirloomProblemUnavailable,
            HeirloomProblem.damaged => t.heirloomProblemDamaged,
            HeirloomProblem.disk => t.heirloomProblemDisk,
            HeirloomProblem.start => t.heirloomProblemStart,
          }, style: TextStyle(color: luma.danger)),
        ),
      ],
    );
  }
}
