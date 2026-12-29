import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/bedrock_edition.dart';
import '../logic/key_art.dart';
import '../logic/launcher_prefs.dart';
import '../logic/library_view.dart';
import '../minecraft_launcher_repository.dart';
import '../minecraft_launcher_scope.dart';
import 'bedrock_section.dart';
import 'instance_card.dart';
import 'key_art_view.dart';
import 'launcher_kit.dart';

/// The launcher's Home: one instance put forward over Mojang's art for its
/// game version, which the shell draws behind this page and the top bar, and
/// a row of cards to switch to another.
class LauncherHomePage extends StatefulWidget {
  const LauncherHomePage({super.key});

  @override
  State<LauncherHomePage> createState() => _LauncherHomePageState();
}

class _LauncherHomePageState extends State<LauncherHomePage> {
  late final Stream<List<McInstance>> _instances = MinecraftLauncherScope.of(
    context,
  ).watchInstances();
  final _ownChoice = ValueNotifier<String?>(null);

  @override
  void initState() {
    super.initState();
    LauncherPrefsStore.instance.load();
  }

  @override
  void dispose() {
    _ownChoice.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = MinecraftLauncherScope.of(context);
    final featured = LauncherNav.maybeOf(context)?.featuredId ?? _ownChoice;
    return StreamData<List<McInstance>>(
      stream: _instances,
      builder: (context, instances) => ListenableBuilder(
        listenable: Listenable.merge([
          featured,
          keyArtChanges,
          ActiveLaunchRegistry.instance,
        ]),
        builder: (context, _) => BedrockBuilder(
          builder: (context, installed) {
            final bedrock = installed ?? const <BedrockInstall>[];
            final picked = bedrock
                .where((b) => b.channel.id == featured.value)
                .firstOrNull;
            return LayoutBuilder(
              builder: (context, constraints) => _layout(
                context,
                constraints,
                repository,
                homeInstances(instances),
                featuredInstance(instances, featured.value),
                bedrock,
                picked ?? (instances.isEmpty ? bedrock.firstOrNull : null),
                (id) => featured.value = id,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _layout(
    BuildContext context,
    BoxConstraints constraints,
    MinecraftLauncherRepository repository,
    List<McInstance> cards,
    McInstance? instance,
    List<BedrockInstall> bedrock,
    BedrockInstall? pickedBedrock,
    ValueChanged<String> onPick,
  ) {
    final width = constraints.maxWidth;
    final side = width < 700 ? 20.0 : 40.0;
    final cardHeight = (constraints.maxHeight * 0.23).clamp(96.0, 205.0);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 0, side, width < 700 ? 20 : 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: math.min(720, width - side * 2),
                  child: pickedBedrock != null
                      ? _BedrockHero(install: pickedBedrock)
                      : instance == null
                      ? const _EmptyHero()
                      : _Hero(instance: instance, repository: repository),
                ),
              ),
            ),
          ),
          if (cards.isNotEmpty || bedrock.isNotEmpty)
            SizedBox(
              height: cardHeight,
              child: _CardRow(
                width: width - side * 2,
                height: cardHeight,
                cards: cards,
                bedrock: bedrock,
                selected: pickedBedrock?.channel.id ?? instance?.id,
                repository: repository,
                onPick: onPick,
              ),
            ),
        ],
      ),
    );
  }
}

double _titleSize(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return width >= 1300 ? 56 : (width >= 900 ? 46 : 36);
}

class _Hero extends StatelessWidget {
  const _Hero({required this.instance, required this.repository});
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final running = ActiveLaunchRegistry.instance.isRunning(instance.id);
    final update = keyArtFor(instance.versionId).updateName;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          instance.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: kOnArt,
            fontSize: _titleSize(context),
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [instanceSubtitle(instance), ?update].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: kOnArtMuted,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _HeroButton(
              key: const ValueKey('minecraft-home-play'),
              label: running ? t.commonStop : t.mcLauncherPlay,
              fill: running ? luma.danger : luma.accent,
              onFill: running ? Colors.white : luma.onAccent,
              onTap: running
                  ? () => stopInstance(instance.id)
                  : () => playInstance(context, repository, instance),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: t.mcLauncherViewInstance,
              color: kOnArt,
              iconSize: 22,
              onPressed: () => openInstancePage(context, instance),
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

class _BedrockHero extends StatelessWidget {
  const _BedrockHero({required this.install});
  final BedrockInstall install;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final state = BedrockEdition.instance.stateOf(install.channel);
    final closed = state == BedrockState.closed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          bedrockName(t, install.channel),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: kOnArt,
            fontSize: _titleSize(context),
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t.mcBedrockDetail(install.version),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: kOnArtMuted,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 18),
        _HeroButton(
          key: const ValueKey('minecraft-home-play'),
          label: bedrockPlayLabel(t, state),
          fill: closed ? luma.accent : luma.surface,
          onFill: closed ? luma.onAccent : luma.textSecondary,
          onTap: closed ? () => playBedrock(context, install) : null,
        ),
      ],
    );
  }
}

/// Before the first instance: the newest art, and the way to make one.
class _EmptyHero extends StatelessWidget {
  const _EmptyHero();

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.mcLauncherNoInstances,
          style: TextStyle(
            color: kOnArt,
            fontSize: _titleSize(context),
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t.mcLauncherNoInstancesSubtitle,
          style: const TextStyle(
            color: kOnArtMuted,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 18),
        _HeroButton(
          label: t.mcLauncherNewInstance,
          fill: luma.accent,
          onFill: luma.onAccent,
          onTap: () => LauncherNav.maybeOf(context)?.newInstance(),
        ),
      ],
    );
  }
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({
    super.key,
    required this.label,
    required this.fill,
    required this.onFill,
    required this.onTap,
  });

  final String label;
  final Color fill;
  final Color onFill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: fill,
    borderRadius: BorderRadius.circular(8),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      hoverColor: onFill.withValues(alpha: 0.12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 108, minHeight: 42),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                color: onFill,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// As many cards as fit, Bedrock Edition last, then a tile that opens the
/// Versions tab with all of them. With room to spare, a card for a new
/// instance comes in between.
class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.width,
    required this.height,
    required this.cards,
    required this.bedrock,
    required this.selected,
    required this.repository,
    required this.onPick,
  });

  final double width;
  final double height;
  final List<McInstance> cards;
  final List<BedrockInstall> bedrock;

  /// The id of an instance or of a [BedrockChannel].
  final String? selected;
  final MinecraftLauncherRepository repository;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final nav = LauncherNav.maybeOf(context);
    final gap = width < 900 ? 12.0 : 20.0;
    final allWidth = math.min(height * 0.7, 96.0);
    final slots = ((width - allWidth) / (190 + gap)).floor().clamp(1, 5);
    final cardWidth = (width - allWidth) / slots - gap;
    final shownBedrock = bedrock
        .take(cards.isEmpty ? slots : slots - 1)
        .toList();
    final shown = cards.take(slots - shownBedrock.length).toList();
    return Row(
      children: [
        for (final instance in shown)
          Padding(
            padding: EdgeInsets.only(right: gap),
            child: SizedBox(
              width: cardWidth,
              child: _VersionCard(
                key: ValueKey('minecraft-home-card ${instance.id}'),
                seed: instance.id,
                name: instance.name,
                art: keyArtFile(instance),
                iconBuilder: instance.iconPath == null
                    ? null
                    : (size) => McInstanceIcon(
                        instance: instance,
                        size: size,
                        radius: 7,
                      ),
                running: ActiveLaunchRegistry.instance.isRunning(instance.id),
                height: height,
                selected: instance.id == selected,
                onTap: () => onPick(instance.id),
                onMenu: (position) =>
                    showInstanceMenu(context, repository, instance, position),
              ),
            ),
          ),
        for (final install in shownBedrock)
          Padding(
            padding: EdgeInsets.only(right: gap),
            child: SizedBox(
              width: cardWidth,
              child: _VersionCard(
                key: ValueKey('minecraft-home-card ${install.channel.id}'),
                seed: install.channel.id,
                name: install.channel == BedrockChannel.release
                    ? t.mcBedrockTitle
                    : bedrockName(t, install.channel),
                art: keyArtFile(null),
                iconBuilder: install.logo == null
                    ? null
                    : (size) =>
                          BedrockIcon(install: install, size: size, radius: 7),
                running:
                    BedrockEdition.instance.stateOf(install.channel) ==
                    BedrockState.running,
                height: height,
                selected: install.channel.id == selected,
                onTap: () => onPick(install.channel.id),
              ),
            ),
          ),
        if (shown.length + shownBedrock.length < slots)
          Padding(
            padding: EdgeInsets.only(right: gap),
            child: SizedBox(
              width: cardWidth,
              child: _IconTile(
                icon: Icons.add_rounded,
                label: t.mcLauncherNewInstance,
                onTap: () => nav?.newInstance(),
              ),
            ),
          ),
        SizedBox(
          width: allWidth,
          child: _IconTile(
            icon: Icons.apps_rounded,
            tooltip: t.mcLauncherAllVersions,
            onTap: () => nav?.openSection(LauncherSection.versions),
          ),
        ),
      ],
    );
  }
}

const _cardRadius = BorderRadius.all(Radius.circular(12));

class _VersionCard extends StatefulWidget {
  const _VersionCard({
    super.key,
    required this.seed,
    required this.name,
    required this.art,
    required this.iconBuilder,
    required this.running,
    required this.height,
    required this.selected,
    required this.onTap,
    this.onMenu,
  });

  final String seed;
  final String name;
  final File? art;
  final Widget Function(double size)? iconBuilder;
  final bool running;
  final double height;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMenu;

  @override
  State<_VersionCard> createState() => _VersionCardState();
}

class _VersionCardState extends State<_VersionCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final file = widget.art;
    final icon = widget.iconBuilder;
    final onMenu = widget.onMenu;
    final placeholder = KeyArtPlaceholder(
      seed: widget.seed,
      glyph: icon == null,
    );
    final inset = (widget.height * 0.11).clamp(10.0, 22.0);
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: widget.selected,
      child: ClipRRect(
        borderRadius: _cardRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedScale(
              scale: _hovering && !still ? 1.05 : 1,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: file == null
                  ? placeholder
                  : Image(
                      image: ResizeImage(FileImage(file), width: 720),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: [0, 0.65],
                  colors: [Color(0xC4000000), Color(0x00000000)],
                ),
              ),
            ),
            if (icon != null)
              Positioned(
                left: inset,
                top: inset,
                child: icon(widget.height * 0.24),
              ),
            if (widget.running)
              Positioned(
                right: inset,
                top: inset,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: luma.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black54, width: 2),
                  ),
                ),
              ),
            Positioned(
              left: inset,
              right: inset,
              bottom: inset * 0.75,
              child: Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: kOnArt,
                  fontSize: (widget.height * 0.145).clamp(15.0, 28.0),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onTap,
                onSecondaryTapUp: onMenu == null
                    ? null
                    : (d) => onMenu(d.globalPosition),
                onHover: (hovering) => setState(() => _hovering = hovering),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: _cardRadius,
                    border: Border.all(
                      color: widget.selected
                          ? luma.accent
                          : Colors.white.withValues(
                              alpha: _hovering ? 0.4 : 0.14,
                            ),
                      width: widget.selected ? 2 : 1,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.icon,
    required this.onTap,
    this.label,
    this.tooltip,
  });

  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    final tile = Material(
      color: const Color(0x9E1C1C22),
      shape: const RoundedRectangleBorder(
        borderRadius: _cardRadius,
        side: BorderSide(color: Color(0x24FFFFFF)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: Colors.white.withValues(alpha: 0.08),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: kOnArt, size: label == null ? 36 : 30),
              if (label != null) ...[
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kOnArtMuted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? tile : Tooltip(message: tooltip!, child: tile);
  }
}
