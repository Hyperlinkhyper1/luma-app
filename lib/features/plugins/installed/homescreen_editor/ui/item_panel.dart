import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../homescreen_models.dart';
import '../homescreen_repository.dart';
import '../logic/weather_service.dart';
import 'fields.dart';
import 'icon_editor.dart';
import 'names.dart';
import 'target_picker.dart';

/// The settings of one shortcut or widget.
class ItemPanel extends StatelessWidget {
  const ItemPanel({
    super.key,
    required this.repository,
    required this.item,
    required this.onClose,
  });

  final HomescreenRepository repository;
  final HomeItem item;
  final VoidCallback onClose;

  void _shortcut(HomeShortcut Function(HomeShortcut) change, {String? merge}) =>
      repository.updateItem(
        item.id,
        (item) => item.copyWith(shortcut: change(item.shortcut!)),
        merge: merge == null ? null : '$merge ${item.id}',
      );

  void _widget(
    HomeWidgetData Function(HomeWidgetData) change, {
    String? merge,
  }) => repository.updateItem(
    item.id,
    (item) => item.copyWith(widget: change(item.widget!)),
    merge: merge == null ? null : '$merge ${item.id}',
  );

  void _remove() {
    onClose();
    repository.edit(
      (layout) => layout.copyWith(
        items: [
          for (final other in layout.items)
            if (other.id != item.id) other,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final widget = item.widget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: onClose,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text(
                widget == null
                    ? t.homescreenShortcut
                    : widgetName(t, widget.type),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: context.luma.textPrimary,
                ),
              ),
            ),
            IconButton(
              tooltip: t.homescreenRemove,
              onPressed: _remove,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
        if (widget == null)
          ..._shortcutFields(context, t, item.shortcut!)
        else
          ..._widgetFields(context, t, widget),
      ],
    );
  }

  List<Widget> _shortcutFields(
    BuildContext context,
    L t,
    HomeShortcut shortcut,
  ) => [
    const SizedBox(height: 8),
    LumaPrimaryButton(
      icon: Icons.brush_rounded,
      label: t.homescreenEditIcon,
      expand: true,
      onTap: () async {
        final icon = await editIcon(context, repository, shortcut);
        if (icon != null) {
          _shortcut((shortcut) => shortcut.copyWith(icon: icon));
        }
      },
    ),
    SliderField(
      label: t.homescreenIconSize,
      value: item.rect.width,
      min: 24,
      max: 256,
      show: (value) => '${value.round()}',
      onChanged: (size) => repository.updateItem(
        item.id,
        (item) => item.copyWith(
          rect: Rect.fromLTWH(item.rect.left, item.rect.top, size, size),
        ),
        merge: 'size ${item.id}',
      ),
      onEnd: repository.endEdit,
    ),
    FieldTitle(t.homescreenName),
    _TextField(
      key: ValueKey('name ${item.id}'),
      value: shortcut.name,
      onChanged: (name) =>
          _shortcut((shortcut) => shortcut.copyWith(name: name), merge: 'name'),
    ),
    SwitchField(
      label: t.homescreenShowName,
      value: shortcut.showLabel,
      onChanged: (show) =>
          _shortcut((shortcut) => shortcut.copyWith(showLabel: show)),
    ),
    FieldTitle(t.homescreenOpens),
    SelectableText(
      shortcut.target,
      style: TextStyle(fontSize: 12, color: context.luma.textMuted),
    ),
    const SizedBox(height: 10),
    SmallButton(
      icon: Icons.play_arrow_rounded,
      label: t.homescreenTryIt,
      onTap: () => repository.native?.open(shortcut.target),
    ),
  ];

  List<Widget> _widgetFields(BuildContext context, L t, HomeWidgetData data) {
    final type = data.type;
    return [
      if (type == HomeWidgetType.weather) ...[
        _PlaceField(
          key: ValueKey('place ${item.id}'),
          place: data.place,
          onPicked: (place) => _widget(
            (data) => data.copyWith(
              place: place.name,
              latitude: place.latitude,
              longitude: place.longitude,
            ),
          ),
        ),
        SwitchField(
          label: t.homescreenFahrenheit,
          value: data.fahrenheit,
          onChanged: (on) => _widget((data) => data.copyWith(fahrenheit: on)),
        ),
      ],
      if (type == HomeWidgetType.note) ...[
        FieldTitle(t.homescreenText),
        _TextField(
          key: ValueKey('note ${item.id}'),
          value: data.text,
          lines: 5,
          onChanged: (text) =>
              _widget((data) => data.copyWith(text: text), merge: 'text'),
        ),
      ],
      if (type == HomeWidgetType.photo) ...[
        const SizedBox(height: 8),
        LumaPrimaryButton(
          icon: Icons.image_rounded,
          label: t.homescreenChoosePicture,
          expand: true,
          onTap: () async {
            final path = await pickPicture(repository);
            if (path != null) _widget((data) => data.copyWith(path: path));
          },
        ),
      ],
      if (type == HomeWidgetType.clock || type == HomeWidgetType.analogClock)
        SwitchField(
          label: t.homescreenShowSeconds,
          value: data.seconds,
          onChanged: (on) => _widget((data) => data.copyWith(seconds: on)),
        ),
      if (type == HomeWidgetType.calendar)
        SwitchField(
          label: t.homescreenMondayFirst,
          value: data.mondayFirst,
          onChanged: (on) => _widget((data) => data.copyWith(mondayFirst: on)),
        ),
      if (type != HomeWidgetType.sky && type != HomeWidgetType.photo) ...[
        FieldTitle(t.homescreenLook),
        LumaSegmentedTabs(
          tabs: [
            t.homescreenLookDark,
            t.homescreenLookLight,
            t.homescreenLookGlass,
            t.homescreenLookClear,
          ],
          selectedIndex: _look(data),
          onSelect: (i) => _widget(
            (data) => switch (i) {
              0 => data.copyWith(
                background: 0xFF1C1C20,
                foreground: 0xFFFFFFFF,
                opacity: 1,
              ),
              1 => data.copyWith(
                background: 0xFFFFFFFF,
                foreground: 0xFF1C1C20,
                opacity: 1,
              ),
              2 => data.copyWith(
                background: 0xFF1C1C20,
                foreground: 0xFFFFFFFF,
                opacity: 0.45,
              ),
              _ => data.copyWith(foreground: 0xFFFFFFFF, opacity: 0),
            },
          ),
        ),
        ColorField(
          label: t.homescreenBackground,
          value: data.background,
          onChanged: (color) =>
              _widget((data) => data.copyWith(background: color)),
        ),
        SliderField(
          label: t.homescreenBackgroundOpacity,
          value: data.opacity,
          min: 0,
          max: 1,
          onChanged: (opacity) => _widget(
            (data) => data.copyWith(opacity: opacity),
            merge: 'opacity',
          ),
          onEnd: repository.endEdit,
        ),
        if (type != HomeWidgetType.moon)
          ColorField(
            label: t.homescreenTextColor,
            value: data.foreground,
            onChanged: (color) =>
                _widget((data) => data.copyWith(foreground: color)),
          ),
        if (const {
          HomeWidgetType.media,
          HomeWidgetType.system,
          HomeWidgetType.analogClock,
        }.contains(type))
          ColorField(
            label: t.homescreenAccent,
            value: data.accent,
            onChanged: (color) =>
                _widget((data) => data.copyWith(accent: color)),
          ),
      ],
      SliderField(
        label: t.homescreenRoundness,
        value: data.radius,
        min: 0,
        max: 60,
        onChanged: (radius) =>
            _widget((data) => data.copyWith(radius: radius), merge: 'radius'),
        onEnd: repository.endEdit,
      ),
    ];
  }

  static int _look(HomeWidgetData data) => data.opacity == 0
      ? 3
      : data.opacity < 0.9
      ? 2
      : Color(data.background).computeLuminance() > 0.5
      ? 1
      : 0;
}

class _TextField extends StatefulWidget {
  const _TextField({
    super.key,
    required this.value,
    required this.onChanged,
    this.lines = 1,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final int lines;

  @override
  State<_TextField> createState() => _TextFieldState();
}

class _TextFieldState extends State<_TextField> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(_TextField old) {
    super.didUpdateWidget(old);
    // Undo changes the text from outside.
    if (widget.value != _text.text) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    maxLines: widget.lines,
    decoration: const InputDecoration(isDense: true),
    onChanged: widget.onChanged,
  );
}

class _PlaceField extends StatefulWidget {
  const _PlaceField({super.key, required this.place, required this.onPicked});

  final String place;
  final ValueChanged<WeatherPlace> onPicked;

  @override
  State<_PlaceField> createState() => _PlaceFieldState();
}

class _PlaceFieldState extends State<_PlaceField> {
  final _weather = WeatherService();
  late final _text = TextEditingController(text: widget.place);
  List<WeatherPlace>? _found;
  bool _failed = false;
  bool _searching = false;

  @override
  void dispose() {
    _text.dispose();
    _weather.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final name = _text.text.trim();
    if (name.length < 2 || _searching) return;
    setState(() {
      _searching = true;
      _failed = false;
    });
    List<WeatherPlace>? found;
    try {
      found = await _weather.search(name, L.of(context).localeName);
    } catch (_) {
      _failed = true;
    }
    if (!mounted) return;
    setState(() {
      _found = found;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final found = _found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldTitle(t.homescreenPlace),
        TextField(
          controller: _text,
          decoration: InputDecoration(
            isDense: true,
            hintText: t.homescreenPlaceHint,
            errorText: _failed
                ? t.homescreenPlaceFailed
                : found != null && found.isEmpty
                ? t.homescreenPlaceNotFound
                : null,
            helperText: t.homescreenWeatherSource,
            helperMaxLines: 3,
            suffixIcon: IconButton(
              tooltip: t.homescreenSearchPlace,
              onPressed: _searching ? null : () => unawaited(_search()),
              icon: const Icon(Icons.search_rounded),
            ),
          ),
          onSubmitted: (_) => unawaited(_search()),
        ),
        for (final place in found ?? const <WeatherPlace>[])
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.place_rounded),
            title: Text(place.name),
            subtitle: Text(place.region),
            onTap: () {
              widget.onPicked(place);
              setState(() {
                _text.text = place.name;
                _found = null;
              });
            },
          ),
      ],
    );
  }
}
