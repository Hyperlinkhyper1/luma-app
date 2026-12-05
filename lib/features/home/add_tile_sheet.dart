import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../settings/ai_features.dart';
import '../../theme/luma_theme.dart';
import 'dashboard_tile_previews.dart';
import 'dashboard_tiles.dart';

/// The Add tile picker: every tile drawn as a small preview of itself,
/// grouped by what it is for and searchable by name or description.
Future<DashboardTileDefinition?> showAddTileSheet(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return showModalBottomSheet<DashboardTileDefinition>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(maxWidth: math.min(size.width, 1040)),
    builder: (context) => SafeArea(
      child: SizedBox(
        height: math.min(size.height * .86, 780),
        child: const AddTileSheet(),
      ),
    ),
  );
}

class AddTileSheet extends StatefulWidget {
  const AddTileSheet({super.key});

  static const gridKey = ValueKey('home-add-tile-grid');

  @override
  State<AddTileSheet> createState() => _AddTileSheetState();
}

class _AddTileSheetState extends State<AddTileSheet> {
  DashboardTileCategory? _category;
  String _query = '';

  String _categoryLabel(L t, DashboardTileCategory category) =>
      switch (category) {
        DashboardTileCategory.money => t.homeTileCategoryMoney,
        DashboardTileCategory.everyday => t.homeTileCategoryEveryday,
        DashboardTileCategory.shortcuts => t.homeTileCategoryShortcuts,
        DashboardTileCategory.games => t.homeTileCategoryGames,
        DashboardTileCategory.developer => t.homeTileCategoryDeveloper,
      };

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final palette = context.luma;
    final ai = aiFeaturesEnabled(context);
    final available = [
      for (final item in dashboardTileDefinitions)
        if (ai || item.kind != 'ai_usage') item,
    ];
    final query = _query.trim().toLowerCase();
    final shown = available.where((item) {
      if (_category != null && item.category != _category) return false;
      if (query.isEmpty) return true;
      return item.localizedTitle(context).toLowerCase().contains(query) ||
          item.localizedDescription(context).toLowerCase().contains(query);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.homeAddSheetTitle,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t.homeAddSheetSubtitle,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: t.commonSearchHint,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(t.commonAll),
                selected: _category == null,
                onSelected: (_) => setState(() => _category = null),
              ),
              for (final category in DashboardTileCategory.values)
                if (available.any((item) => item.category == category))
                  ChoiceChip(
                    label: Text(_categoryLabel(t, category)),
                    selected: _category == category,
                    onSelected: (_) => setState(
                      () => _category = _category == category ? null : category,
                    ),
                  ),
            ],
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: Text(
                    t.homeAddSheetNoMatches,
                    style: TextStyle(color: palette.textSecondary),
                  ),
                )
              : GridView.builder(
                  key: AddTileSheet.gridKey,
                  padding: const EdgeInsets.fromLTRB(24, 6, 24, 24),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    mainAxisExtent: 232,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                  ),
                  itemCount: shown.length,
                  itemBuilder: (context, index) => _TileCard(
                    definition: shown[index],
                    onTap: () => Navigator.pop(context, shown[index]),
                  ),
                ),
        ),
      ],
    );
  }
}

class _TileCard extends StatefulWidget {
  const _TileCard({required this.definition, required this.onTap});
  final DashboardTileDefinition definition;
  final VoidCallback onTap;
  @override
  State<_TileCard> createState() => _TileCardState();
}

class _TileCardState extends State<_TileCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.luma;
    final definition = widget.definition;
    final color = dashboardTileColor(palette, definition.kind);
    final title = definition.localizedTitle(context);
    return Semantics(
      button: true,
      label: title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 140),
          offset: Offset(0, _hover ? -.015 : 0),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _hover ? palette.accent : palette.border,
                width: _hover ? 1.5 : 1,
              ),
              boxShadow: _hover
                  ? [
                      BoxShadow(
                        color: palette.accent.withValues(alpha: .18),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: widget.onTap,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color.alphaBlend(
                                  color.withValues(alpha: .12),
                                  palette.background,
                                ),
                                palette.background,
                              ],
                            ),
                            border: Border.all(
                              color: Color.lerp(palette.border, color, .2)!,
                            ),
                          ),
                          child: DashboardTilePreview(
                            kind: definition.kind,
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(definition.icon, size: 16, color: color),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 140),
                            child: _hover
                                ? Icon(
                                    Icons.add_circle_rounded,
                                    key: const ValueKey('add'),
                                    size: 18,
                                    color: palette.accent,
                                  )
                                : Text(
                                    '${definition.defaultWidth}×${definition.defaultHeight}',
                                    key: const ValueKey('size'),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textMuted,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      SizedBox(
                        height: 31,
                        child: Text(
                          definition.localizedDescription(context),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.3,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
