import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/launcher_prefs.dart';
import 'instance_actions.dart';

/// How a game starts: memory, window and extra Java arguments.
@immutable
class LaunchOptions {
  const LaunchOptions({
    required this.minMemoryMb,
    required this.maxMemoryMb,
    required this.width,
    required this.height,
    required this.fullscreen,
    required this.jvmArgs,
  });

  factory LaunchOptions.of(McInstance instance) => LaunchOptions(
    minMemoryMb: instance.minMemoryMb,
    maxMemoryMb: instance.maxMemoryMb,
    width: instance.resolutionWidth,
    height: instance.resolutionHeight,
    fullscreen: instance.fullscreen,
    jvmArgs: instance.jvmArgs ?? '',
  );

  factory LaunchOptions.ofPrefs(LauncherPrefs prefs) => LaunchOptions(
    minMemoryMb: prefs.minMemoryMb,
    maxMemoryMb: prefs.maxMemoryMb,
    width: prefs.resolutionWidth,
    height: prefs.resolutionHeight,
    fullscreen: prefs.fullscreen,
    jvmArgs: prefs.jvmArgs,
  );

  final int minMemoryMb;
  final int maxMemoryMb;
  final int width;
  final int height;
  final bool fullscreen;
  final String jvmArgs;
}

/// Edits [LaunchOptions]; the instance page and the launcher's defaults for
/// new instances both use it. Every finished change is reported at once.
class LaunchOptionsForm extends StatefulWidget {
  const LaunchOptionsForm({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final LaunchOptions initial;
  final ValueChanged<LaunchOptions> onChanged;

  @override
  State<LaunchOptionsForm> createState() => _LaunchOptionsFormState();
}

class _LaunchOptionsFormState extends State<LaunchOptionsForm> {
  static const _minMemory = 512.0;
  static const _maxMemory = 16384.0;
  static const _sizes = [(854, 480), (1280, 720), (1600, 900), (1920, 1080)];

  late RangeValues _memory = RangeValues(
    widget.initial.minMemoryMb.toDouble().clamp(_minMemory, _maxMemory),
    widget.initial.maxMemoryMb.toDouble().clamp(_minMemory, _maxMemory),
  );
  late bool _fullscreen = widget.initial.fullscreen;
  late final _width = TextEditingController(text: '${widget.initial.width}');
  late final _height = TextEditingController(text: '${widget.initial.height}');
  late final _jvmArgs = TextEditingController(text: widget.initial.jvmArgs);

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    _jvmArgs.dispose();
    super.dispose();
  }

  static int? _size(TextEditingController controller, int min) {
    final value = int.tryParse(controller.text);
    return value != null && value >= min && value <= 16384 ? value : null;
  }

  void _report() {
    final width = _size(_width, 320);
    final height = _size(_height, 240);
    final valid = width != null && height != null;
    widget.onChanged(
      LaunchOptions(
        minMemoryMb: _memory.start.round(),
        maxMemoryMb: _memory.end.round(),
        // A half-typed size keeps the last good one.
        width: valid ? width : widget.initial.width,
        height: valid ? height : widget.initial.height,
        fullscreen: _fullscreen,
        jvmArgs: _jvmArgs.text.trim(),
      ),
    );
  }

  void _useSize(int width, int height) {
    setState(() {
      _width.text = '$width';
      _height.text = '$height';
    });
    _report();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final title = TextStyle(
      color: luma.textPrimary,
      fontWeight: FontWeight.w700,
    );
    Widget sizeField(TextEditingController controller, String label) =>
        SizedBox(
          width: 110,
          child: TextField(
            controller: controller,
            enabled: !_fullscreen,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            decoration: InputDecoration(labelText: label, isDense: true),
            onChanged: (_) {
              setState(() {});
              _report();
            },
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.mcLauncherMemory, style: title),
        Text(
          t.mcLauncherMemoryRange(_memory.start.round(), _memory.end.round()),
          style: TextStyle(color: luma.textMuted, fontSize: 12),
        ),
        RangeSlider(
          values: _memory,
          min: _minMemory,
          max: _maxMemory,
          divisions: 62,
          labels: RangeLabels(
            '${_memory.start.round()}',
            '${_memory.end.round()}',
          ),
          onChanged: (v) => setState(() => _memory = v),
          onChangeEnd: (_) => _report(),
        ),
        const SizedBox(height: 12),
        Text(t.mcLauncherWindowTitle, style: title),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.mcLauncherFullscreen),
            value: _fullscreen,
            onChanged: (v) {
              setState(() => _fullscreen = v);
              _report();
            },
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            sizeField(_width, t.mcLauncherWidth),
            Text('×', style: TextStyle(color: luma.textMuted)),
            sizeField(_height, t.mcLauncherHeight),
            const SizedBox(width: 6),
            if (!_fullscreen)
              for (final (width, height) in _sizes)
                McChip(
                  label: '$width × $height',
                  selected:
                      _width.text == '$width' && _height.text == '$height',
                  onTap: () => _useSize(width, height),
                ),
          ],
        ),
        const SizedBox(height: 18),
        Text(t.mcLauncherJvmArgs, style: title),
        const SizedBox(height: 8),
        TextField(
          controller: _jvmArgs,
          decoration: InputDecoration(hintText: t.mcLauncherJvmArgsHint),
          onChanged: (_) => _report(),
        ),
      ],
    );
  }
}
