import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../converter_widgets.dart';
import '../downscaler_service.dart';
import '../icon_compressor.dart';

/// Offers to shrink [source] into a PNG of at most [maxBytes] on this device.
/// It opens on settings that already fit, which the user can change before
/// taking the result. Returns the PNG, or null when cancelled.
Future<Uint8List?> showIconCompressDialog(
  BuildContext context, {
  required Uint8List source,
  required int maxBytes,
}) {
  return showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (_) => IconCompressDialog(source: source, maxBytes: maxBytes),
  );
}

class IconCompressDialog extends StatefulWidget {
  const IconCompressDialog({
    super.key,
    required this.source,
    required this.maxBytes,
  });

  final Uint8List source;
  final int maxBytes;

  @override
  State<IconCompressDialog> createState() => _IconCompressDialogState();
}

class _IconCompressDialogState extends State<IconCompressDialog> {
  PreparedIcon? _icon;
  bool _failed = false;
  DownscaleParams _params = IconCompressor.base;
  Uint8List? _png;
  bool _rendering = true;
  Timer? _debounce;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final icon = await IconCompressor.prepare(widget.source);
    if (!mounted) return;
    if (icon == null) {
      setState(() {
        _failed = true;
        _rendering = false;
      });
      return;
    }
    _icon = icon;
    final gen = ++_gen;
    final fit = await IconCompressor.autoFit(icon, widget.maxBytes);
    if (!mounted || gen != _gen) return;
    setState(() {
      _params = fit.params;
      _png = fit.png;
      _rendering = false;
    });
  }

  void _change(DownscaleParams params) {
    setState(() {
      _params = params;
      _rendering = true;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), _render);
  }

  Future<void> _render() async {
    final icon = _icon;
    if (icon == null) return;
    final gen = ++_gen;
    final params = _params;
    final Uint8List png;
    try {
      png = await IconCompressor.render(icon, params);
    } on FormatException {
      if (mounted && gen == _gen) setState(() => _failed = true);
      return;
    }
    if (!mounted || gen != _gen) return;
    setState(() {
      _png = png;
      _rendering = false;
    });
  }

  bool get _fits => _png != null && _png!.length <= widget.maxBytes;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final canUse = _fits && !_rendering && !_failed;
    return AlertDialog(
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        t.iconCompressTitle,
        style: TextStyle(
          color: luma.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t.iconCompressBody((widget.source.length / 1024).ceil()),
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              if (_failed)
                ConverterBanner(
                  icon: Icons.error_outline_rounded,
                  color: luma.danger,
                  message: t.downscalerDecodeFailed,
                )
              else if (_icon == null || _png == null)
                _Working(label: t.iconCompressWorking)
              else ...[
                _Preview(
                  png: _png!,
                  busy: _rendering,
                  fits: _fits,
                  maxBytes: widget.maxBytes,
                  originalBytes: widget.source.length,
                ),
                const SizedBox(height: 14),
                _Settings(
                  params: _params,
                  longSide: _icon!.longSide,
                  onChanged: _change,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            t.commonCancel,
            style: TextStyle(color: luma.textSecondary),
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: luma.accent,
            foregroundColor: luma.onAccent,
            disabledBackgroundColor: luma.accent.withValues(alpha: 0.35),
            disabledForegroundColor: luma.onAccent.withValues(alpha: 0.7),
          ),
          onPressed: canUse ? () => Navigator.of(context).pop(_png) : null,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(t.iconCompressUse),
        ),
      ],
    );
  }
}

class _Working extends StatelessWidget {
  const _Working({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.6,
              color: luma.accent,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: TextStyle(color: luma.textSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.png,
    required this.busy,
    required this.fits,
    required this.maxBytes,
    required this.originalBytes,
  });

  final Uint8List png;
  final bool busy;
  final bool fits;
  final int maxBytes;
  final int originalBytes;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final status = fits ? luma.success : luma.danger;
    final size = IconCompressor.pngSize(png);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: luma.accent, width: 2),
                  image: DecorationImage(
                    image: MemoryImage(png),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              if (busy)
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: luma.background.withValues(alpha: 0.55),
                  ),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: luma.accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      fits
                          ? Icons.check_circle_rounded
                          : Icons.error_outline_rounded,
                      size: 18,
                      color: status,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        t.iconCompressResult((png.length / 1024).ceil()),
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (png.length / maxBytes).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: luma.border,
                    color: status,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  fits
                      ? '${t.downscalerOriginal}: ${formatBytes(originalBytes)}'
                            '${size == null ? '' : ' · ${size.$1}×${size.$2}'}'
                      : t.iconCompressOver,
                  style: TextStyle(
                    color: fits ? luma.textMuted : luma.danger,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Settings extends StatelessWidget {
  const _Settings({
    required this.params,
    required this.longSide,
    required this.onChanged,
  });

  final DownscaleParams params;
  final int longSide;
  final ValueChanged<DownscaleParams> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final minSide = longSide < IconCompressor.minSide
        ? longSide
        : IconCompressor.minSide;
    final side = (params.maxSide == 0 ? longSide : params.maxSide).clamp(
      minSide,
      longSide,
    );
    final stops = DownscalerService.colorStops;
    final colorIdx = stops.indexOf(params.colors);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (longSide > minSide)
          _SliderRow(
            label: t.iconCompressSize,
            valueLabel: t.iconCompressPixels(side),
            value: side.toDouble(),
            min: minSide.toDouble(),
            max: longSide.toDouble(),
            divisions: ((longSide - minSide) / 16).ceil().clamp(1, 1000),
            onChanged: (v) => onChanged(params.copyWith(maxSide: v.round())),
          ),
        _ToggleRow(
          label: t.iconCompressSquare,
          value: params.cropSquare,
          onChanged: (v) => onChanged(params.copyWith(cropSquare: v)),
        ),
        _ToggleRow(
          label: t.downscalerColorDepthTitle,
          value: params.reduceColors,
          onChanged: (v) => onChanged(params.copyWith(reduceColors: v)),
        ),
        if (params.reduceColors) ...[
          _SliderRow(
            label: t.downscalerColors,
            valueLabel: '${params.colors}',
            value: (colorIdx < 0 ? stops.length - 1 : colorIdx).toDouble(),
            min: 0,
            max: (stops.length - 1).toDouble(),
            divisions: stops.length - 1,
            indent: true,
            onChanged: (v) =>
                onChanged(params.copyWith(colors: stops[v.round()])),
          ),
          _ToggleRow(
            label: t.downscalerDithering,
            value: params.dither,
            indent: true,
            onChanged: (v) => onChanged(params.copyWith(dither: v)),
          ),
        ],
        _ToggleRow(
          label: t.downscalerStripMetadataTitle,
          value: params.stripMetadata,
          onChanged: (v) => onChanged(params.copyWith(stripMetadata: v)),
        ),
        _ToggleRow(
          label: t.downscalerPngRecompressTitle,
          value: params.pngRecompress,
          onChanged: (v) => onChanged(params.copyWith(pngRecompress: v)),
        ),
        const SizedBox(height: 6),
        Text(
          t.iconCompressFromConverter,
          style: TextStyle(color: context.luma.textMuted, fontSize: 11),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.indent = false,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: EdgeInsets.only(left: indent ? 20 : 0),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text(
              label,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              activeColor: luma.accent,
              inactiveColor: luma.border,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 62,
            child: Text(
              valueLabel,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.indent = false,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: EdgeInsets.only(left: indent ? 20 : 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
          ),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: luma.onAccent,
              activeTrackColor: luma.accent,
            ),
          ),
        ],
      ),
    );
  }
}
