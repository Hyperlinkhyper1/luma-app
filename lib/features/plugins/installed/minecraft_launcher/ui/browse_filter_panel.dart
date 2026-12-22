import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/browse_filters.dart';
import 'modrinth_ui.dart';

String browseOptionLabel(BrowseOption option) =>
    option.label ?? prettyTag(option.id);

String playSideLabel(L t, PlaySide side) => switch (side) {
  PlaySide.client => t.mcBrowseSideClient,
  PlaySide.server => t.mcBrowseSideServer,
};

IconData _sideIcon(PlaySide side) => switch (side) {
  PlaySide.client => Icons.desktop_windows_rounded,
  PlaySide.server => Icons.dns_rounded,
};

/// Everything Browse can narrow its results by: beside the results in a wide
/// window, in a sheet on a narrow one.
class BrowseFilterPanel extends StatelessWidget {
  const BrowseFilterPanel({
    super.key,
    required this.groups,
    required this.filters,
    required this.showSide,
    required this.onChanged,
    this.touch = false,
  });

  final List<BrowseFilterGroup> groups;
  final BrowseFilters filters;
  final bool showSide;
  final ValueChanged<BrowseFilters> onChanged;

  /// Taller rows, with the hide button always there instead of on hover.
  final bool touch;

  static String _title(L t, BrowseSection section) => switch (section) {
    BrowseSection.loaders => t.mcBrowseLoader,
    BrowseSection.resolutions => t.mcBrowseResolution,
    BrowseSection.performance => t.mcBrowsePerformance,
    BrowseSection.categories => t.mcBrowseCategories,
    BrowseSection.features => t.mcBrowseFeatures,
  };

  /// Sub-categories only show under a category that is in use.
  bool _shown(BrowseFilterGroup group, BrowseOption option) {
    final parent = option.parentId;
    if (parent == null) return true;
    return filters.included.contains(parent) ||
        group.options.any(
          (o) => o.parentId == parent && filters.included.contains(o.id),
        );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final compact = groups.where((g) => g.compact);
    final long = groups.where((g) => !g.compact);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in compact)
          _Section(
            title: _title(t, group.section),
            child: _pills([
              for (final option in group.options)
                _Pill(
                  label: browseOptionLabel(option),
                  selected: filters.included.contains(option.id),
                  touch: touch,
                  onTap: () => onChanged(filters.toggle(group, option.id)),
                ),
            ]),
          ),
        if (showSide)
          _Section(
            title: t.mcBrowseSide,
            child: _pills([
              for (final side in PlaySide.values)
                _Pill(
                  label: playSideLabel(t, side),
                  icon: _sideIcon(side),
                  selected: filters.side == side,
                  touch: touch,
                  onTap: () => onChanged(
                    filters.withSide(filters.side == side ? null : side),
                  ),
                ),
            ]),
          ),
        for (final group in long)
          _Section(
            title: _title(t, group.section),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final option in group.options)
                  if (_shown(group, option))
                    _OptionRow(
                      key: ValueKey('${group.section.name}-${option.id}'),
                      option: option,
                      included: filters.included.contains(option.id),
                      excluded:
                          group.match == BrowseMatch.all &&
                          filters.excluded.contains(option.id),
                      touch: touch,
                      onToggle: () =>
                          onChanged(filters.toggle(group, option.id)),
                      onToggleExcluded: group.match == BrowseMatch.all
                          ? () => onChanged(filters.toggleExcluded(option.id))
                          : null,
                    ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _pills(List<Widget> children) =>
      Wrap(spacing: 6, runSpacing: 6, children: children);
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                color: context.luma.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.touch,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool touch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final radius = BorderRadius.circular(context.lumaDecor.pillRadius);
    final color = selected ? luma.accent : luma.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(
            horizontal: touch ? 14 : 10,
            vertical: touch ? 11 : 6,
          ),
          decoration: BoxDecoration(
            color: selected ? luma.accentSubtle : luma.surface,
            borderRadius: radius,
            border: Border.all(color: selected ? luma.accent : luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One tag: a tap asks for it, the button at the end hides it instead.
class _OptionRow extends StatefulWidget {
  const _OptionRow({
    super.key,
    required this.option,
    required this.included,
    required this.excluded,
    required this.touch,
    required this.onToggle,
    required this.onToggleExcluded,
  });

  final BrowseOption option;
  final bool included;
  final bool excluded;
  final bool touch;
  final VoidCallback onToggle;
  final VoidCallback? onToggleExcluded;

  @override
  State<_OptionRow> createState() => _OptionRowState();
}

class _OptionRowState extends State<_OptionRow> {
  bool _hovering = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final option = widget.option;
    final label = browseOptionLabel(option);
    final radius = context.lumaDecor.buttonBorderRadius;
    final nested = option.parentId != null;
    final color = widget.included
        ? luma.accent
        : widget.excluded
        ? luma.danger
        : _hovering
        ? luma.textPrimary
        : luma.textSecondary;
    final showHide =
        widget.touch || _hovering || _focused || widget.excluded;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: Semantics(
          button: true,
          selected: widget.included,
          child: InkWell(
            onTap: widget.onToggle,
            borderRadius: radius,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              constraints: BoxConstraints(minHeight: widget.touch ? 46 : 32),
              padding: EdgeInsets.only(left: nested ? 26 : 8, right: 2),
              decoration: BoxDecoration(
                color: widget.included
                    ? luma.accentSubtle
                    : widget.excluded
                    ? luma.danger.withValues(alpha: 0.10)
                    : Colors.transparent,
                borderRadius: radius,
              ),
              child: Row(
                children: [
                  if (!nested) ...[
                    Icon(modrinthTagIcon(option.id), size: 16, color: color),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: widget.included
                            ? FontWeight.w700
                            : FontWeight.w500,
                        decoration: widget.excluded
                            ? TextDecoration.lineThrough
                            : null,
                        decorationColor: luma.danger,
                      ),
                    ),
                  ),
                  if (widget.onToggleExcluded != null)
                    Opacity(
                      opacity: showHide ? 1 : 0,
                      child: IconButton(
                        onPressed: widget.onToggleExcluded,
                        tooltip: widget.excluded
                            ? t.mcBrowseShowTag(label)
                            : t.mcBrowseHideTag(label),
                        icon: const Icon(Icons.block_rounded),
                        iconSize: widget.touch ? 18 : 15,
                        color: widget.excluded ? luma.danger : luma.textMuted,
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        constraints: BoxConstraints.tightFor(
                          width: widget.touch ? 44 : 28,
                          height: widget.touch ? 44 : 28,
                        ),
                      ),
                    )
                  else if (widget.included)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(Icons.check_rounded, size: 16, color: color),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The filters at work, each with a way to take it off again.
class BrowseActiveFilters extends StatelessWidget {
  const BrowseActiveFilters({
    super.key,
    required this.groups,
    required this.filters,
    required this.onChanged,
  });

  final List<BrowseFilterGroup> groups;
  final BrowseFilters filters;
  final ValueChanged<BrowseFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final side = filters.side;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (side != null)
          _chip(
            context,
            playSideLabel(t, side),
            luma.accent,
            () => onChanged(filters.withSide(null)),
          ),
        for (final group in groups) ...[
          for (final option in filters.includedIn(group))
            _chip(
              context,
              browseOptionLabel(option),
              luma.accent,
              () => onChanged(filters.toggle(group, option.id)),
            ),
          for (final option in filters.excludedIn(group))
            _chip(
              context,
              t.mcBrowseNotTag(browseOptionLabel(option)),
              luma.danger,
              () => onChanged(filters.toggleExcluded(option.id)),
            ),
        ],
        TextButton(
          onPressed: () => onChanged(const BrowseFilters()),
          style: TextButton.styleFrom(
            foregroundColor: luma.textSecondary,
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 12.5),
          ),
          child: Text(t.mcBrowseClearAll),
        ),
      ],
    );
  }

  Widget _chip(
    BuildContext context,
    String label,
    Color color,
    VoidCallback onRemove,
  ) {
    final radius = BorderRadius.circular(context.lumaDecor.pillRadius);
    return Tooltip(
      message: L.of(context).mcBrowseRemoveFilter,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onRemove,
          borderRadius: radius,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 5, 7, 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: radius,
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.close_rounded, size: 14, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
