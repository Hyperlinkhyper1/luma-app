import 'dart:math' as math;
import 'dart:ui';

/// What an icon's background is filled with.
enum IconFill { none, solid, gradient }

enum IconLayerType { symbol, text, shape, image, drawing }

enum IconShape { circle, square, ring, triangle, diamond, star, line, heart }

/// One line drawn by hand. Points run from 0 to 1 over the icon.
class IconStroke {
  const IconStroke({
    required this.color,
    required this.width,
    required this.points,
  });

  factory IconStroke.fromJson(Map<String, dynamic> json) {
    final flat = json['points'] as List? ?? const [];
    return IconStroke(
      color: _int(json['color'], 0xFFFFFFFF),
      width: _double(json['width'], 0.06),
      points: [
        for (var i = 0; i + 1 < flat.length; i += 2)
          Offset(_double(flat[i], 0), _double(flat[i + 1], 0)),
      ],
    );
  }

  final int color;
  final double width;
  final List<Offset> points;

  Map<String, dynamic> toJson() => {
    'color': color,
    'width': width,
    'points': [
      for (final point in points) ...[_round(point.dx), _round(point.dy)],
    ],
  };
}

/// One thing on an icon. Its position is the middle, from -0.5 to 0.5.
class IconLayer {
  const IconLayer({
    required this.type,
    this.value = '',
    this.x = 0,
    this.y = 0,
    this.scale = 0.55,
    this.rotation = 0,
    this.color = 0xFFFFFFFF,
    this.opacity = 1,
    this.strokes = const [],
  });

  factory IconLayer.fromJson(Map<String, dynamic> json) => IconLayer(
    type: _name(IconLayerType.values, json['type'], IconLayerType.symbol),
    value: json['value'] as String? ?? '',
    x: _double(json['x'], 0).clamp(-0.5, 0.5),
    y: _double(json['y'], 0).clamp(-0.5, 0.5),
    scale: _double(json['scale'], 0.55).clamp(0.05, 1.5),
    rotation: _double(json['rotation'], 0),
    color: _int(json['color'], 0xFFFFFFFF),
    opacity: _double(json['opacity'], 1).clamp(0, 1),
    strokes: [
      for (final stroke in _maps(json['strokes'])) IconStroke.fromJson(stroke),
    ],
  );

  final IconLayerType type;

  /// A symbol's name, a text, an [IconShape]'s name or a picture's path.
  final String value;
  final double x;
  final double y;
  final double scale;

  /// In degrees.
  final double rotation;
  final int color;
  final double opacity;
  final List<IconStroke> strokes;

  IconLayer copyWith({
    String? value,
    double? x,
    double? y,
    double? scale,
    double? rotation,
    int? color,
    double? opacity,
    List<IconStroke>? strokes,
  }) => IconLayer(
    type: type,
    value: value ?? this.value,
    x: x ?? this.x,
    y: y ?? this.y,
    scale: scale ?? this.scale,
    rotation: rotation ?? this.rotation,
    color: color ?? this.color,
    opacity: opacity ?? this.opacity,
    strokes: strokes ?? this.strokes,
  );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'value': value,
    'x': x,
    'y': y,
    'scale': scale,
    'rotation': rotation,
    'color': color,
    'opacity': opacity,
    if (strokes.isNotEmpty)
      'strokes': [for (final stroke in strokes) stroke.toJson()],
  };
}

/// An icon as the user made it: a tile with layers on top.
class IconDesign {
  const IconDesign({
    this.fill = IconFill.solid,
    this.color = 0xFF1C1C20,
    this.color2 = 0xFF44444C,
    this.angle = 135,
    this.radius = 0.24,
    this.borderWidth = 0,
    this.borderColor = 0x66FFFFFF,
    this.shadow = true,
    this.layers = const [],
  });

  factory IconDesign.fromJson(Map<String, dynamic> json) => IconDesign(
    fill: _name(IconFill.values, json['fill'], IconFill.solid),
    color: _int(json['color'], 0xFF1C1C20),
    color2: _int(json['color2'], 0xFF44444C),
    angle: _double(json['angle'], 135),
    radius: _double(json['radius'], 0.24).clamp(0, 0.5),
    borderWidth: _double(json['borderWidth'], 0).clamp(0, 0.2),
    borderColor: _int(json['borderColor'], 0x66FFFFFF),
    shadow: json['shadow'] != false,
    layers: [
      for (final layer in _maps(json['layers'])) IconLayer.fromJson(layer),
    ],
  );

  /// A dark tile with one white symbol on it.
  factory IconDesign.symbol(String symbol, {int color = 0xFF1C1C20}) =>
      IconDesign(
        color: color,
        layers: [IconLayer(type: IconLayerType.symbol, value: symbol)],
      );

  /// The program's own icon, without a tile behind it.
  factory IconDesign.picture(String path) => IconDesign(
    fill: IconFill.none,
    shadow: false,
    layers: [IconLayer(type: IconLayerType.image, value: path, scale: 1)],
  );

  final IconFill fill;
  final int color;
  final int color2;
  final double angle;

  /// Corner radius as a part of the size; 0.5 is a circle.
  final double radius;
  final double borderWidth;
  final int borderColor;
  final bool shadow;
  final List<IconLayer> layers;

  IconDesign copyWith({
    IconFill? fill,
    int? color,
    int? color2,
    double? angle,
    double? radius,
    double? borderWidth,
    int? borderColor,
    bool? shadow,
    List<IconLayer>? layers,
  }) => IconDesign(
    fill: fill ?? this.fill,
    color: color ?? this.color,
    color2: color2 ?? this.color2,
    angle: angle ?? this.angle,
    radius: radius ?? this.radius,
    borderWidth: borderWidth ?? this.borderWidth,
    borderColor: borderColor ?? this.borderColor,
    shadow: shadow ?? this.shadow,
    layers: layers ?? this.layers,
  );

  Map<String, dynamic> toJson() => {
    'fill': fill.name,
    'color': color,
    'color2': color2,
    'angle': angle,
    'radius': radius,
    'borderWidth': borderWidth,
    'borderColor': borderColor,
    'shadow': shadow,
    'layers': [for (final layer in layers) layer.toJson()],
  };
}

/// Something that opens: a file, folder, program, Store app or web address.
class HomeShortcut {
  const HomeShortcut({
    required this.name,
    required this.target,
    required this.icon,
    this.showLabel = false,
    this.ownIcon,
  });

  factory HomeShortcut.fromJson(Map<String, dynamic> json) => HomeShortcut(
    name: json['name'] as String? ?? '',
    target: json['target'] as String? ?? '',
    icon: IconDesign.fromJson(_map(json['icon'])),
    showLabel: json['showLabel'] == true,
    ownIcon: json['ownIcon'] as String?,
  );

  final String name;
  final String target;
  final IconDesign icon;
  final bool showLabel;

  /// The picture Windows shows for [target], kept so the editor can offer it.
  final String? ownIcon;

  HomeShortcut copyWith({
    String? name,
    String? target,
    IconDesign? icon,
    bool? showLabel,
    String? ownIcon,
  }) => HomeShortcut(
    name: name ?? this.name,
    target: target ?? this.target,
    icon: icon ?? this.icon,
    showLabel: showLabel ?? this.showLabel,
    ownIcon: ownIcon ?? this.ownIcon,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'target': target,
    'icon': icon.toJson(),
    'showLabel': showLabel,
    if (ownIcon != null) 'ownIcon': ownIcon,
  };
}

enum HomeWidgetType {
  sky(110, 110),
  moon(110, 110),
  calendar(110, 110),
  weather(110, 110),
  media(340, 86),
  clock(240, 110),
  analogClock(110, 110),
  system(240, 110),
  note(240, 110),
  photo(240, 240);

  const HomeWidgetType(this.width, this.height);

  /// The size it is designed at; larger ones are scaled up.
  final double width;
  final double height;
}

/// How a widget looks, and what it shows.
class HomeWidgetData {
  const HomeWidgetData({
    required this.type,
    this.background = 0xFF1C1C20,
    this.opacity = 1,
    this.radius = 14,
    this.foreground = 0xFFFFFFFF,
    this.accent = 0xFF1E90FF,
    this.text = '',
    this.path = '',
    this.place = '',
    this.latitude,
    this.longitude,
    this.fahrenheit = false,
    this.seconds = false,
    this.mondayFirst = true,
  });

  factory HomeWidgetData.fromJson(Map<String, dynamic> json) => HomeWidgetData(
    type: _name(HomeWidgetType.values, json['type'], HomeWidgetType.clock),
    background: _int(json['background'], 0xFF1C1C20),
    opacity: _double(json['opacity'], 1).clamp(0, 1),
    radius: _double(json['radius'], 14).clamp(0, 60),
    foreground: _int(json['foreground'], 0xFFFFFFFF),
    accent: _int(json['accent'], 0xFF1E90FF),
    text: json['text'] as String? ?? '',
    path: json['path'] as String? ?? '',
    place: json['place'] as String? ?? '',
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    fahrenheit: json['fahrenheit'] == true,
    seconds: json['seconds'] == true,
    mondayFirst: json['mondayFirst'] != false,
  );

  final HomeWidgetType type;
  final int background;
  final double opacity;
  final double radius;
  final int foreground;
  final int accent;
  final String text;
  final String path;
  final String place;
  final double? latitude;
  final double? longitude;
  final bool fahrenheit;
  final bool seconds;
  final bool mondayFirst;

  /// The key its weather is found under, or null before a place is chosen.
  String? get weatherKey => latitude == null || longitude == null
      ? null
      : '${latitude!.toStringAsFixed(2)},${longitude!.toStringAsFixed(2)}';

  HomeWidgetData copyWith({
    int? background,
    double? opacity,
    double? radius,
    int? foreground,
    int? accent,
    String? text,
    String? path,
    String? place,
    double? latitude,
    double? longitude,
    bool? fahrenheit,
    bool? seconds,
    bool? mondayFirst,
  }) => HomeWidgetData(
    type: type,
    background: background ?? this.background,
    opacity: opacity ?? this.opacity,
    radius: radius ?? this.radius,
    foreground: foreground ?? this.foreground,
    accent: accent ?? this.accent,
    text: text ?? this.text,
    path: path ?? this.path,
    place: place ?? this.place,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    fahrenheit: fahrenheit ?? this.fahrenheit,
    seconds: seconds ?? this.seconds,
    mondayFirst: mondayFirst ?? this.mondayFirst,
  );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'background': background,
    'opacity': opacity,
    'radius': radius,
    'foreground': foreground,
    'accent': accent,
    'text': text,
    'path': path,
    'place': place,
    'latitude': latitude,
    'longitude': longitude,
    'fahrenheit': fahrenheit,
    'seconds': seconds,
    'mondayFirst': mondayFirst,
  };
}

/// The room a shortcut's name takes under its icon.
const kLabelHeight = 24.0;
const kLabelWidth = 96.0;

/// A shortcut or a widget at its place, in logical pixels of the main screen.
class HomeItem {
  const HomeItem({
    required this.id,
    required this.rect,
    this.shortcut,
    this.widget,
  });

  /// Null for something this version can't show.
  static HomeItem? fromJson(Map<String, dynamic> json) {
    final shortcut = json['shortcut'];
    final widget = json['widget'];
    final type = widget is Map ? widget['type'] : null;
    if (shortcut is! Map &&
        !HomeWidgetType.values.any((known) => known.name == type)) {
      return null;
    }
    return HomeItem(
      id: json['id'] as String? ?? '',
      rect: Rect.fromLTWH(
        _double(json['x'], 0),
        _double(json['y'], 0),
        _double(json['w'], 64).clamp(16, 4000),
        _double(json['h'], 64).clamp(16, 4000),
      ),
      shortcut: shortcut is Map ? HomeShortcut.fromJson(_map(shortcut)) : null,
      widget: shortcut is Map ? null : HomeWidgetData.fromJson(_map(widget)),
    );
  }

  final String id;
  final Rect rect;
  final HomeShortcut? shortcut;
  final HomeWidgetData? widget;

  /// [rect] with the name under it.
  Rect get bounds {
    if (shortcut?.showLabel != true) return rect;
    final width = math.max(rect.width, kLabelWidth);
    return Rect.fromLTWH(
      rect.center.dx - width / 2,
      rect.top,
      width,
      rect.height + kLabelHeight,
    );
  }

  double get cornerRadius => switch ((shortcut, widget)) {
    (final shortcut?, _) => shortcut.icon.radius * rect.width,
    (_, final widget?) => widget.radius,
    _ => 0,
  };

  HomeItem copyWith({
    String? id,
    Rect? rect,
    HomeShortcut? shortcut,
    HomeWidgetData? widget,
  }) => HomeItem(
    id: id ?? this.id,
    rect: rect ?? this.rect,
    shortcut: shortcut ?? this.shortcut,
    widget: widget ?? this.widget,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'x': _round(rect.left),
    'y': _round(rect.top),
    'w': _round(rect.width),
    'h': _round(rect.height),
    if (shortcut != null) 'shortcut': shortcut!.toJson(),
    if (widget != null) 'widget': widget!.toJson(),
  };
}

/// The looks a taskbar can have.
enum TaskbarDesign { dock, classic, islands, player, minimal, retro }

class TaskbarConfig {
  const TaskbarConfig({
    this.enabled = false,
    this.design = TaskbarDesign.dock,
    this.atTop = false,
    this.replacesWindows = true,
    this.onTop = false,
    this.size = 60,
    this.background = 0xFF1C1C20,
    this.opacity = 0.92,
    this.foreground = 0xFFFFFFFF,
    this.accent = 0xFF1E90FF,
    this.radius = 16,
    this.showStart = true,
    this.showRunning = true,
    this.pins = const [],
  });

  factory TaskbarConfig.fromJson(Map<String, dynamic> json) => TaskbarConfig(
    enabled: json['enabled'] == true,
    design: _name(TaskbarDesign.values, json['design'], TaskbarDesign.dock),
    atTop: json['atTop'] == true,
    replacesWindows: json['replacesWindows'] != false,
    onTop: json['onTop'] == true,
    size: _double(json['size'], 60).clamp(32, 120),
    background: _int(json['background'], 0xFF1C1C20),
    opacity: _double(json['opacity'], 0.92).clamp(0, 1),
    foreground: _int(json['foreground'], 0xFFFFFFFF),
    accent: _int(json['accent'], 0xFF1E90FF),
    radius: _double(json['radius'], 16).clamp(0, 60),
    showStart: json['showStart'] != false,
    showRunning: json['showRunning'] != false,
    pins: [for (final pin in _maps(json['pins'])) HomeShortcut.fromJson(pin)],
  );

  final bool enabled;
  final TaskbarDesign design;
  final bool atTop;

  /// Takes the place of the Windows taskbar, which is gone meanwhile.
  final bool replacesWindows;

  /// Above every window with room kept free for it, instead of on the desktop.
  final bool onTop;

  /// A bar that is the only one there has to stay in reach.
  bool get staysVisible => onTop || replacesWindows;
  final double size;
  final int background;
  final double opacity;
  final int foreground;
  final int accent;
  final double radius;
  final bool showStart;
  final bool showRunning;
  final List<HomeShortcut> pins;

  TaskbarConfig copyWith({
    bool? enabled,
    TaskbarDesign? design,
    bool? atTop,
    bool? replacesWindows,
    bool? onTop,
    double? size,
    int? background,
    double? opacity,
    int? foreground,
    int? accent,
    double? radius,
    bool? showStart,
    bool? showRunning,
    List<HomeShortcut>? pins,
  }) => TaskbarConfig(
    enabled: enabled ?? this.enabled,
    design: design ?? this.design,
    atTop: atTop ?? this.atTop,
    replacesWindows: replacesWindows ?? this.replacesWindows,
    onTop: onTop ?? this.onTop,
    size: size ?? this.size,
    background: background ?? this.background,
    opacity: opacity ?? this.opacity,
    foreground: foreground ?? this.foreground,
    accent: accent ?? this.accent,
    radius: radius ?? this.radius,
    showStart: showStart ?? this.showStart,
    showRunning: showRunning ?? this.showRunning,
    pins: pins ?? this.pins,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'design': design.name,
    'atTop': atTop,
    'replacesWindows': replacesWindows,
    'onTop': onTop,
    'size': size,
    'background': background,
    'opacity': opacity,
    'foreground': foreground,
    'accent': accent,
    'radius': radius,
    'showStart': showStart,
    'showRunning': showRunning,
    'pins': [for (final pin in pins) pin.toJson()],
  };
}

/// Everything on the homescreen.
class HomeLayout {
  const HomeLayout({
    this.items = const [],
    this.taskbar = const TaskbarConfig(),
  });

  factory HomeLayout.fromJson(Map<String, dynamic> json) => HomeLayout(
    items: [for (final item in _maps(json['items'])) ?HomeItem.fromJson(item)],
    taskbar: TaskbarConfig.fromJson(_map(json['taskbar'])),
  );

  final List<HomeItem> items;
  final TaskbarConfig taskbar;

  bool has(HomeWidgetType type) =>
      items.any((item) => item.widget?.type == type);

  HomeItem? item(String? id) =>
      items.where((item) => item.id == id).firstOrNull;

  /// Every picture file the layout still uses.
  Set<String> get pictures => {
    for (final shortcut in [
      ...items.map((item) => item.shortcut).nonNulls,
      ...taskbar.pins,
    ]) ...[
      ?shortcut.ownIcon,
      for (final layer in shortcut.icon.layers)
        if (layer.type == IconLayerType.image) layer.value,
    ],
    for (final item in items)
      if (item.widget case final widget? when widget.path.isNotEmpty)
        widget.path,
  };

  HomeLayout copyWith({List<HomeItem>? items, TaskbarConfig? taskbar}) =>
      HomeLayout(items: items ?? this.items, taskbar: taskbar ?? this.taskbar);

  Map<String, dynamic> toJson() => {
    'items': [for (final item in items) item.toJson()],
    'taskbar': taskbar.toJson(),
  };
}

double _round(double value) => (value * 1000).roundToDouble() / 1000;

double _double(Object? value, double fallback) =>
    value is num && value.isFinite ? value.toDouble() : fallback;

int _int(Object? value, int fallback) =>
    value is num ? value.toInt() : fallback;

T _name<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((value) => value.name == name).firstOrNull ?? fallback;

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

Iterable<Map<String, dynamic>> _maps(Object? value) => value is List
    ? value.whereType<Map>().map(Map<String, dynamic>.from)
    : const [];
