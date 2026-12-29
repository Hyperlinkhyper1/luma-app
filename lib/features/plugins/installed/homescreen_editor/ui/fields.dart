import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';

const _swatches = [
  0xFF1C1C20,
  0xFFFFFFFF,
  0xFF8A8D98,
  0xFFE5484D,
  0xFFF76B15,
  0xFFFFC53D,
  0xFF46A758,
  0xFF12A594,
  0xFF1E90FF,
  0xFF3E63DD,
  0xFF8E4EC6,
  0xFFE93D82,
];

class FieldTitle extends StatelessWidget {
  const FieldTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: context.luma.textSecondary,
      ),
    ),
  );
}

/// A button as wide as its label, so a few fit next to each other.
class SmallButton extends StatelessWidget {
  const SmallButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: luma.textPrimary,
        side: BorderSide(color: luma.border),
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: DefaultTextStyle.of(
          context,
        ).style.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 17),
      label: Text(label),
    );
  }
}

class SliderField extends StatelessWidget {
  const SliderField({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.onEnd,
    this.show,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final VoidCallback onEnd;

  /// The value as text; a percentage of [max] without it.
  final String Function(double value)? show;

  @override
  Widget build(BuildContext context) {
    final text = show?.call(value) ?? '${(value / max * 100).round()}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: FieldTitle(label)),
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 6),
              child: Text(
                text,
                style: TextStyle(fontSize: 12, color: context.luma.textMuted),
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          ),
          child: SizedBox(
            height: 24,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              label: label,
              semanticFormatterCallback: show,
              onChanged: onChanged,
              onChangeEnd: (_) => onEnd(),
            ),
          ),
        ),
      ],
    );
  }
}

class SwitchField extends StatelessWidget {
  const SwitchField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    title: Text(
      label,
      style: TextStyle(fontSize: 13, color: context.luma.textPrimary),
    ),
    subtitle: hint == null
        ? null
        : Text(
            hint!,
            style: TextStyle(fontSize: 12, color: context.luma.textMuted),
          ),
    value: value,
    onChanged: onChanged,
  );
}

class ColorField extends StatelessWidget {
  const ColorField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final known = _swatches.contains(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldTitle(label),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final color in _swatches)
              _Swatch(
                color: Color(color),
                selected: color == value,
                onTap: () => onChanged(color),
              ),
            Tooltip(
              message: L.of(context).homescreenOwnColor,
              child: _Swatch(
                color: known ? luma.surfaceHover : Color(value),
                selected: !known,
                icon: Icons.colorize_rounded,
                onTap: () async {
                  final picked = await showDialog<int>(
                    context: context,
                    builder: (_) => _ColorDialog(value),
                  );
                  if (picked != null) onChanged(picked);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _hex(Color color) =>
    color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2);

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Semantics(
      button: true,
      selected: selected,
      label: icon == null ? '#${_hex(color)}' : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? luma.accent : luma.border,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: icon == null
              ? null
              : Icon(
                  icon,
                  size: 15,
                  color: color.computeLuminance() > 0.45
                      ? Colors.black87
                      : Colors.white,
                ),
        ),
      ),
    );
  }
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog(this.value);

  final int value;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late HSVColor _color = HSVColor.fromColor(Color(widget.value)).withAlpha(1);
  late final _text = TextEditingController(text: _hex(_color.toColor()));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(HSVColor color) => setState(() {
    _color = color;
    _text.text = _hex(color.toColor());
  });

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(t.homescreenOwnColor),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _area(
              height: 170,
              painter: _ShadePainter(_color),
              onPoint: (x, y) =>
                  _set(_color.withSaturation(x).withValue(1 - y)),
            ),
            const SizedBox(height: 12),
            _area(
              height: 20,
              painter: _HuePainter(_color.hue),
              onPoint: (x, _) => _set(_color.withHue(x * 359.9)),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _color.toColor(),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.luma.border),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _text,
                    decoration: const InputDecoration(prefixText: '#'),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onChanged: (text) {
                      if (text.length != 6) return;
                      final color = Color(
                        0xFF000000 | int.parse(text, radix: 16),
                      );
                      setState(() => _color = HSVColor.fromColor(color));
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _color.toColor().toARGB32()),
          child: Text(material.okButtonLabel),
        ),
      ],
    );
  }

  Widget _area({
    required double height,
    required CustomPainter painter,
    required void Function(double x, double y) onPoint,
  }) => LayoutBuilder(
    builder: (context, box) {
      void at(Offset point) => onPoint(
        (point.dx / box.maxWidth).clamp(0, 1),
        (point.dy / height).clamp(0, 1),
      );
      return GestureDetector(
        onPanDown: (details) => at(details.localPosition),
        onPanUpdate: (details) => at(details.localPosition),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: CustomPaint(
            size: Size(box.maxWidth, height),
            painter: painter,
          ),
        ),
      );
    },
  );
}

void _ring(Canvas canvas, Offset center) => canvas
  ..drawCircle(
    center,
    7,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.black45,
  )
  ..drawCircle(
    center,
    7,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white,
  );

class _ShadePainter extends CustomPainter {
  const _ShadePainter(this.color);

  final HSVColor color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final pure = HSVColor.fromAHSV(1, color.hue, 1, 1).toColor();
    canvas
      ..drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [Colors.white, pure],
          ).createShader(rect),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black],
          ).createShader(rect),
      );
    _ring(
      canvas,
      Offset(color.saturation * size.width, (1 - color.value) * size.height),
    );
  }

  @override
  bool shouldRepaint(_ShadePainter old) => old.color != color;
}

class _HuePainter extends CustomPainter {
  const _HuePainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            for (var i = 0; i <= 6; i++)
              HSVColor.fromAHSV(1, i * 60 % 360, 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    _ring(canvas, Offset(hue / 360 * size.width, size.height / 2));
  }

  @override
  bool shouldRepaint(_HuePainter old) => old.hue != hue;
}
