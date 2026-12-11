import 'package:flutter/material.dart';

import '../../../../theme/luma_theme.dart';

/// A square icon button with a tooltip.
class VmIconButton extends StatelessWidget {
  const VmIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.danger = false,
    this.size = 36,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool danger;
  final double size;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            hoverColor: luma.surfaceHover,
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                icon,
                size: 19,
                color: (danger ? luma.danger : luma.textSecondary)
                    .withValues(alpha: enabled ? 1 : 0.35),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button with a label, filled when it is the main thing to do.
class VmButton extends StatelessWidget {
  const VmButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.primary = false,
    this.danger = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool primary;
  final bool danger;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final enabled = onTap != null;
    final fg = primary
        ? luma.onAccent
        : (danger ? luma.danger : luma.textPrimary);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: primary ? luma.accent : luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: primary ? BorderSide.none : BorderSide(color: luma.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: primary ? luma.accentHover : luma.surfaceHover,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: fg),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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

/// The small heading over a group of controls.
class VmLabel extends StatelessWidget {
  const VmLabel(this.text, {super.key, this.top = 18});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 8),
        child: Text(
          text,
          style: TextStyle(
            color: context.luma.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

/// A row of options, one of which is picked.
class VmChoice<T> extends StatelessWidget {
  const VmChoice({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelect,
    this.icon,
  });

  final List<T> options;
  final T selected;
  final String Function(T) label;
  final IconData Function(T)? icon;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final o in options)
          Semantics(
            button: true,
            selected: o == selected,
            child: Material(
              color: o == selected ? luma.accentSubtle : luma.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
                side: BorderSide(
                  color: o == selected ? luma.accent : luma.border,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                hoverColor: luma.surfaceHover,
                onTap: () => onSelect(o),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon!(o),
                            size: 15,
                            color: o == selected
                                ? luma.accent
                                : luma.textSecondary),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          label(o),
                          style: TextStyle(
                            color: o == selected
                                ? luma.accent
                                : luma.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A named slider with its value written out.
class VmSlider extends StatelessWidget {
  const VmSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String Function(double) display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final shown = value.clamp(min, max).toDouble();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                display(value),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 12.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              activeTrackColor: luma.accent,
              inactiveTrackColor: luma.border,
              thumbColor: luma.accent,
              overlayColor: luma.accentSubtle,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              trackShape: const RectangularSliderTrackShape(),
            ),
            child: Slider(
              value: shown,
              min: min,
              max: max > min ? max : min + 0.001,
              semanticFormatterCallback: display,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// A text field that shows [value] and reports typing. Changes from outside,
/// like an undo, replace what it shows without moving the cursor needlessly.
class VmTextField extends StatefulWidget {
  const VmTextField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.lines = 1,
    this.focusNode,
    this.dense = false,
    this.align = TextAlign.start,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? label;
  final int lines;
  final FocusNode? focusNode;
  final bool dense;
  final TextAlign align;

  @override
  State<VmTextField> createState() => _VmTextFieldState();
}

class _VmTextFieldState extends State<VmTextField> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(VmTextField old) {
    super.didUpdateWidget(old);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    OutlineInputBorder border(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c),
        );
    return TextField(
      controller: _controller,
      focusNode: widget.focusNode,
      onChanged: widget.onChanged,
      minLines: 1,
      maxLines: widget.lines,
      textAlign: widget.align,
      style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
      cursorColor: luma.accent,
      decoration: InputDecoration(
        isDense: true,
        labelText: widget.label,
        labelStyle: TextStyle(color: luma.textMuted, fontSize: 13),
        floatingLabelStyle: TextStyle(color: luma.textSecondary, fontSize: 13),
        filled: true,
        fillColor: luma.background,
        contentPadding: EdgeInsets.symmetric(
          horizontal: widget.dense ? 8 : 12,
          vertical: widget.dense ? 9 : 12,
        ),
        enabledBorder: border(luma.border),
        focusedBorder: border(luma.accent),
      ),
    );
  }
}

/// "1:07.5", or "0:04.2" for a short one.
String clockLabel(double seconds) {
  final tenths = (seconds * 10).round();
  final m = tenths ~/ 600;
  final s = (tenths % 600) ~/ 10;
  return '$m:${'$s'.padLeft(2, '0')}.${tenths % 10}';
}
