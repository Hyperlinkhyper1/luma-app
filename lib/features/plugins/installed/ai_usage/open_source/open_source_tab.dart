import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../leaderboard/ai_catalog_scope.dart';
import '../leaderboard/ai_model.dart';
import '../leaderboard/ai_vendor_style.dart';
import 'vram_estimate.dart';

/// The plugin's **Open Source** section: pick an open-weight model and see
/// what it takes to run it yourself, and which hardware can.
///
/// Everything here is computed on the device from the catalogue's parameter
/// counts — no request is made and nothing is sent anywhere.
class OpenSourceTab extends StatefulWidget {
  const OpenSourceTab({super.key});

  @override
  State<OpenSourceTab> createState() => _OpenSourceTabState();
}

/// Width at which the controls and the hardware list sit side by side
/// instead of stacking.
const double _kTwoColumnWidth = 1100;

/// Memory of the card a model too big for every listed device is sized
/// against — the 80 GB datacentre class people actually rent.
const double _kClusterGpuGb = 80;

class _OpenSourceTabState extends State<OpenSourceTab> {
  AiModel? _model;
  Quantization _quantization = Quantization.q4;
  int _context = 8192;
  bool _kv8bit = false;
  bool _started = false;
  bool _showWontRun = false;
  double? _customGb;
  final _customController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AiCatalogScope.of(context).load();
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  /// Only models whose weights are downloadable *and* whose parameter count is
  /// known — without the count there is nothing to size, and guessing one
  /// would be worse than leaving the model out.
  List<AiModel> _runnable(List<AiModel> models) {
    final list = [
      for (final m in models)
        if (m.openWeights && (m.parametersB ?? 0) > 0) m,
    ]..sort((a, b) => b.parametersB!.compareTo(a.parametersB!));
    return list;
  }

  void _onCustomChanged(String text) {
    final gb = double.tryParse(text.trim().replaceAll(',', '.'));
    setState(() => _customGb = gb != null && gb > 0 ? gb : null);
  }

  @override
  Widget build(BuildContext context) {
    final repo = AiCatalogScope.of(context);
    final luma = context.luma;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final t = L.of(context);
        if (repo.loading) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          );
        }

        final models = _runnable(repo.catalog.models);
        if (models.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: LumaEmptyState(
              icon: Icons.memory_outlined,
              title: t.aiOsEmptyTitle,
              subtitle: t.aiOsEmptySubtitle,
            ),
          );
        }

        final model = _model ?? models.first;
        final estimate = estimateVram(
          parametersB: model.parametersB!,
          quantization: _quantization,
          contextTokens: _context,
          kvCacheBits: _kv8bit ? 8 : 16,
        );

        final controls = _Controls(
          models: models,
          model: model,
          onModel: (m) => setState(() => _model = m),
          quantization: _quantization,
          onQuantization: (q) => setState(() => _quantization = q),
          context: _context,
          onContext: (c) => setState(() => _context = c),
          kv8bit: _kv8bit,
          onKv8bit: (v) => setState(() => _kv8bit = v),
        );
        final estimateCard = _EstimateCard(model: model, estimate: estimate);
        final hardware = _HardwareSection(
          estimate: estimate,
          customController: _customController,
          customGb: _customGb,
          onCustomChanged: _onCustomChanged,
          showWontRun: _showWontRun,
          onToggleWontRun: () => setState(() => _showWontRun = !_showWontRun),
        );
        final footnote = Text(
          t.aiOsFootnote,
          style: TextStyle(color: luma.textMuted, fontSize: 11.5, height: 1.5),
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            const padding = EdgeInsets.fromLTRB(20, 16, 20, 24);
            if (constraints.maxWidth >= _kTwoColumnWidth) {
              return SingleChildScrollView(
                padding: padding,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 11,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          controls,
                          const SizedBox(height: 16),
                          estimateCard,
                          const SizedBox(height: 12),
                          footnote,
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(flex: 9, child: hardware),
                  ],
                ),
              );
            }
            return ListView(
              padding: padding,
              children: [
                controls,
                const SizedBox(height: 16),
                estimateCard,
                const SizedBox(height: 16),
                hardware,
                const SizedBox(height: 12),
                footnote,
              ],
            );
          },
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.models,
    required this.model,
    required this.onModel,
    required this.quantization,
    required this.onQuantization,
    required this.context,
    required this.onContext,
    required this.kv8bit,
    required this.onKv8bit,
  });

  final List<AiModel> models;
  final AiModel model;
  final ValueChanged<AiModel> onModel;
  final Quantization quantization;
  final ValueChanged<Quantization> onQuantization;
  final int context;
  final ValueChanged<int> onContext;
  final bool kv8bit;
  final ValueChanged<bool> onKv8bit;

  @override
  Widget build(BuildContext buildContext) {
    final luma = buildContext.luma;
    final t = L.of(buildContext);
    final parametersB = model.parametersB!;
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Field(
            label: t.aiOsFieldModel,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: luma.background,
                border: Border.all(color: luma.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<AiModel>(
                  value: model,
                  isExpanded: true,
                  dropdownColor: luma.surface,
                  borderRadius: BorderRadius.circular(12),
                  itemHeight: 56,
                  icon: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(Icons.expand_more_rounded,
                        color: luma.textMuted),
                  ),
                  selectedItemBuilder: (context) => [
                    for (final m in models)
                      _ModelOptionRow(model: m, compact: true),
                  ],
                  items: [
                    for (final m in models)
                      DropdownMenuItem(value: m, child: _ModelOptionRow(model: m)),
                  ],
                  onChanged: (m) {
                    if (m != null) onModel(m);
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _Field(
            label: t.aiOsFieldQuantization,
            help: quantization.blurb(t),
            child: _OptionStrip(
              minTileWidth: 84,
              children: [
                for (final q in Quantization.values)
                  _OptionTile(
                    label: q.label,
                    badge: t.aiOsBitsPerWeight(q.bitsPerWeight.toStringAsFixed(1)),
                    caption: _gb(parametersB * q.bitsPerWeight / 8),
                    fill: (q.bitsPerWeight / 16).clamp(0.0, 1.0),
                    selected: q == quantization,
                    onTap: () => onQuantization(q),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _Field(
            label: t.aiOsFieldContext,
            trailing: _KvSwitch(value: kv8bit, onChanged: onKv8bit),
            child: _OptionStrip(
              minTileWidth: 72,
              children: [
                for (final c in kContextPresets)
                  _OptionTile(
                    label: _contextLabel(c),
                    caption: '+${_gb(estimateVram(
                      parametersB: parametersB,
                      quantization: quantization,
                      contextTokens: c,
                      kvCacheBits: kv8bit ? 8 : 16,
                    ).kvCacheGb)}',
                    selected: c == context,
                    onTap: () => onContext(c),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Context presets are powers of two, so they read as 32K and 128K — the
/// names runtimes and model cards use — rather than a decimal 33K and 131K.
String _contextLabel(int tokens) => '${tokens ~/ 1024}K';

/// A memory figure at the precision that matters for its size: tenths for
/// what fits on one card, whole gigabytes once it's a cluster's worth.
String _gb(double gb) =>
    '${gb.toStringAsFixed(gb >= 100 ? 0 : 1)} GB';

class _KvSwitch extends StatelessWidget {
  const _KvSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Tooltip(
      message: t.aiOsKv8bitTooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t.aiOsKv8bit,
            style: TextStyle(
              color: value ? luma.textPrimary : luma.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            height: 24,
            child: FittedBox(
              child: Switch(
                value: value,
                onChanged: onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One row in the model picker: a vendor badge, the name, and — in the full
/// (dropdown-open) form — the parameter count and rating, so choosing a
/// model doesn't mean reading plain text against plain text.
class _ModelOptionRow extends StatelessWidget {
  const _ModelOptionRow({required this.model, this.compact = false});

  final AiModel model;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        VendorBadge(
          vendor: model.vendor,
          vendorName: model.vendorName,
          size: compact ? 22 : 28,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                compact
                    ? '${model.name}  ·  ${_paramLabel(model.parametersB!)}'
                    : model.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (!compact)
                Text(
                  '${model.vendorName} · ${_paramLabel(model.parametersB!)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                ),
            ],
          ),
        ),
        if (!compact && model.llmStatsIndex != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: luma.accentSubtle,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              model.llmStatsIndex!.toStringAsFixed(1),
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

String _paramLabel(double parametersB) =>
    '${parametersB.toStringAsFixed(parametersB >= 100 ? 0 : 1)}B';

/// Lays a set of options out as one evenly divided strip when there is room,
/// and wraps them at a fixed width when there isn't — so the choices fill the
/// card on a desktop instead of huddling at its left edge.
class _OptionStrip extends StatelessWidget {
  const _OptionStrip({required this.children, required this.minTileWidth});

  final List<Widget> children;
  final double minTileWidth;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final needed =
            children.length * minTileWidth + (children.length - 1) * _gap;
        if (constraints.maxWidth >= needed) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  Expanded(child: children[i]),
                ],
              ],
            ),
          );
        }
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final child in children)
              SizedBox(width: minTileWidth, child: child),
          ],
        );
      },
    );
  }
}

/// A selectable option tile: a label, an optional [badge] beside it, an
/// optional precision bar (denser fill, closer to lossless) and a caption
/// carrying what picking it costs.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
    this.badge,
    this.fill,
  });

  final String label;
  final String caption;
  final String? badge;
  final double? fill;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final radius = BorderRadius.circular(10);
    return Material(
      color: selected ? luma.accentSubtle : luma.background,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected ? luma.accent : luma.border,
          width: selected ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? luma.textPrimary : luma.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(height: 2),
                Text(
                  badge!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 10),
                ),
              ],
              if (fill != null) ...[
                const SizedBox(height: 7),
                _Meter(
                  ratio: fill!,
                  color: selected ? luma.accent : luma.textMuted,
                  height: 4,
                ),
              ],
              const SizedBox(height: 6),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? luma.textPrimary : luma.textMuted,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.child,
    this.help,
    this.trailing,
  });

  final String label;
  final String? help;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 24,
          child: Row(
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: help == null
                    ? const SizedBox.shrink()
                    : Text(
                        help!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(color: luma.textSecondary, fontSize: 11.5),
                      ),
              ),
              ?trailing,
            ],
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

/// The smallest listed device that holds [estimate] without spilling, if any.
HardwareProfile? _smallestFit(VramEstimate estimate) {
  HardwareProfile? best;
  for (final h in kHardwareProfiles) {
    final verdict = fitIn(estimate, h.vramGb);
    if (verdict != FitVerdict.comfortable && verdict != FitVerdict.tight) {
      continue;
    }
    if (best == null || h.vramGb < best.vramGb) best = h;
  }
  return best;
}

class _EstimateCard extends StatelessWidget {
  const _EstimateCard({required this.model, required this.estimate});

  final AiModel model;
  final VramEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final fit = _smallestFit(estimate);
    final clusterCount = (estimate.totalGb / (_kClusterGpuGb * 0.85)).ceil();

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                estimate.totalGb.toStringAsFixed(1),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    t.aiOsGbOfMemory,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textSecondary, fontSize: 14),
                  ),
                ),
              ),
              if (model.licenseName != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_open_rounded,
                            size: 14, color: luma.success),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            model.licenseName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: luma.textMuted, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _FitBanner(
            icon: fit != null ? Icons.check_circle_rounded : Icons.dns_rounded,
            color: fit != null ? luma.success : luma.warning,
            text: fit != null
                ? t.aiOsSmallestFit(fit.name)
                : t.aiOsNeedsCluster(clusterCount),
          ),
          const SizedBox(height: 16),
          _Breakdown(estimate: estimate),
        ],
      ),
    );
  }
}

class _FitBanner extends StatelessWidget {
  const _FitBanner({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where the memory goes, as a stacked bar plus a legend. Each part is
/// labelled with its own figure — the bar shows proportion, the text carries
/// the value.
class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.estimate});

  final VramEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final parts = <(String, double, Color)>[
      (t.aiOsPartWeights, estimate.weightsGb, luma.accent),
      (t.aiOsPartContextCache, estimate.kvCacheGb, const Color(0xFF6EE7B7)),
      (t.aiOsPartRuntime, estimate.overheadGb, const Color(0xFFFDE68A)),
    ];
    final total = estimate.totalGb;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 10,
            width: double.infinity,
            child: Row(
              children: [
                for (final (_, value, color) in parts)
                  Expanded(
                    flex: (value / total * 1000).round().clamp(1, 1000),
                    child: ColoredBox(color: color),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            for (final (label, value, color) in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text('$label ',
                      style: TextStyle(
                          color: luma.textSecondary, fontSize: 12.5)),
                  Text(
                    _gb(value),
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// The hardware verdicts: a field for the user's own card, then every listed
/// device that can run the model, smallest first. Devices that can't are
/// folded into one line — a wall of identical "won't run" rows says nothing
/// the first one didn't.
class _HardwareSection extends StatelessWidget {
  const _HardwareSection({
    required this.estimate,
    required this.customController,
    required this.customGb,
    required this.onCustomChanged,
    required this.showWontRun,
    required this.onToggleWontRun,
  });

  final VramEstimate estimate;
  final TextEditingController customController;
  final double? customGb;
  final ValueChanged<String> onCustomChanged;
  final bool showWontRun;
  final VoidCallback onToggleWontRun;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);

    final indexed = [
      for (var i = 0; i < kHardwareProfiles.length; i++)
        (i, kHardwareProfiles[i], fitIn(estimate, kHardwareProfiles[i].vramGb)),
    ]..sort((a, b) {
        final byMemory = a.$2.vramGb.compareTo(b.$2.vramGb);
        return byMemory != 0 ? byMemory : a.$1.compareTo(b.$1);
      });
    final runs = [
      for (final r in indexed)
        if (r.$3 != FitVerdict.wontRun) r,
    ];
    final wontRun = [
      for (final r in indexed)
        if (r.$3 == FitVerdict.wontRun) r,
    ];
    final holds = runs
        .where((r) =>
            r.$3 == FitVerdict.comfortable || r.$3 == FitVerdict.tight)
        .length;

    final header = TextStyle(
      color: luma.textMuted,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                t.aiOsWhatCanRunIt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: header,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                t.aiOsCanHoldIt(holds, indexed.length),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(color: luma.textSecondary, fontSize: 11.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LumaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _HardwareRow(
                estimate: estimate,
                availableGb: customGb,
                name: Text(
                  t.aiOsYourGpu,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                memory: _MemoryField(
                  controller: customController,
                  onChanged: onCustomChanged,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Divider(height: 1, color: luma.border),
              ),
              for (final (_, hardware, _) in runs)
                _HardwareRow.listed(hardware: hardware, estimate: estimate),
              if (wontRun.isNotEmpty) ...[
                _WontRunToggle(
                  count: wontRun.length,
                  expanded: showWontRun,
                  onTap: onToggleWontRun,
                ),
                if (showWontRun)
                  for (final (_, hardware, _) in wontRun)
                    _HardwareRow.listed(hardware: hardware, estimate: estimate),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MemoryField extends StatelessWidget {
  const _MemoryField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide(color: color),
        );
    return SizedBox(
      height: 30,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          LengthLimitingTextInputFormatter(6),
        ],
        style: TextStyle(color: luma.textPrimary, fontSize: 12.5),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: luma.background,
          hintText: t.aiOsYourGpuHint,
          hintStyle: TextStyle(color: luma.textMuted, fontSize: 12),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          enabledBorder: border(luma.border),
          focusedBorder: border(luma.accent),
        ),
      ),
    );
  }
}

class _WontRunToggle extends StatelessWidget {
  const _WontRunToggle({
    required this.count,
    required this.expanded,
    required this.onTap,
  });

  final int count;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(Icons.block_rounded, size: 15, color: luma.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.aiOsHiddenWontRun(count),
                style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
              ),
            ),
            Text(
              expanded ? t.aiOsHide : t.aiOsShow,
              style: TextStyle(
                color: luma.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            Icon(
              expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 18,
              color: luma.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// One device line: its name and memory, a meter of how much of that memory
/// the model takes, and the verdict in words. With no [availableGb] yet (the
/// user's own card, before they type anything) the meter and verdict stay
/// empty.
class _HardwareRow extends StatelessWidget {
  const _HardwareRow({
    required this.estimate,
    required this.availableGb,
    required this.name,
    required this.memory,
    this.unified = false,
  });

  factory _HardwareRow.listed({
    required HardwareProfile hardware,
    required VramEstimate estimate,
  }) {
    return _HardwareRow(
      estimate: estimate,
      availableGb: hardware.vramGb,
      unified: hardware.unified,
      name: _ListedName(hardware.name),
      memory: _ListedMemory(hardware.vramGb),
    );
  }

  final VramEstimate estimate;
  final double? availableGb;
  final Widget name;
  final Widget memory;
  final bool unified;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final phone = context.isPhoneWidth;
    final available = availableGb;
    final verdict = available == null ? null : fitIn(estimate, available);
    final (label, color, icon) = switch (verdict) {
      null => (null, luma.textMuted, null),
      FitVerdict.comfortable =>
        (t.aiOsVerdictRunsWell, luma.success, Icons.check_circle_rounded),
      FitVerdict.tight =>
        (t.aiOsVerdictTightFit, luma.warning, Icons.warning_amber_rounded),
      FitVerdict.spills =>
        (t.aiOsVerdictSpills, luma.danger, Icons.swap_vert_rounded),
      FitVerdict.wontRun =>
        (t.aiOsVerdictWontRun, luma.textMuted, Icons.block_rounded),
    };

    final verdictLabel = label == null
        ? const SizedBox.shrink()
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Verdict is an icon *and* words, never colour on its own.
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 12.5),
                ),
              ),
            ],
          );

    final unifiedTag = unified
        ? Tooltip(
            message: t.aiOsUnifiedTooltip,
            child: Text(t.aiOsUnified,
                style: TextStyle(color: luma.textMuted, fontSize: 11)),
          )
        : const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (phone) Expanded(child: name) else SizedBox(width: 150, child: name),
          const SizedBox(width: 8),
          SizedBox(width: phone ? 58 : 70, child: memory),
          const SizedBox(width: 14),
          if (!phone)
            Expanded(
              child: available == null
                  ? const SizedBox.shrink()
                  : Tooltip(
                      message:
                          '${_gb(estimate.totalGb)} / ${_gb(available)}',
                      child: _Meter(
                        ratio: (estimate.totalGb / available).clamp(0.0, 1.0),
                        color: color,
                        height: 6,
                      ),
                    ),
            ),
          if (!phone) const SizedBox(width: 14),
          SizedBox(width: phone ? 112 : 118, child: verdictLabel),
          SizedBox(
            width: 52,
            child: Align(alignment: Alignment.centerRight, child: unifiedTag),
          ),
        ],
      ),
    );
  }
}

class _ListedName extends StatelessWidget {
  const _ListedName(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.luma.textPrimary, fontSize: 13),
      );
}

class _ListedMemory extends StatelessWidget {
  const _ListedMemory(this.gb);

  final double gb;

  @override
  Widget build(BuildContext context) => Text(
        '${gb.toStringAsFixed(gb % 1 == 0 ? 0 : 1)} GB',
        style: TextStyle(color: context.luma.textMuted, fontSize: 12),
      );
}

/// A thin horizontal gauge filled to [ratio].
class _Meter extends StatelessWidget {
  const _Meter({required this.ratio, required this.color, this.height = 5});

  final double ratio;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: context.luma.border),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: ratio,
              child: ColoredBox(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
