import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// The paper a note is laid out on, as Word names them. A-series and B5 are
/// ISO sizes; the rest are the North American ones.
enum NotePaperSize {
  a3(297, 420, metric: true),
  a4(210, 297, metric: true),
  a5(148, 210, metric: true),
  b5(176, 250, metric: true),
  letter(215.9, 279.4),
  legal(215.9, 355.6),
  tabloid(279.4, 431.8),
  executive(184.15, 266.7);

  const NotePaperSize(this.widthMm, this.heightMm, {this.metric = false});

  /// Portrait width and height in millimetres.
  final double widthMm;
  final double heightMm;

  /// ISO sizes measure in centimetres; the North American ones in inches.
  final bool metric;
}

/// Word's margin presets, in inches: top, right, bottom, left.
enum NoteMargins {
  normal(1, 1, 1, 1),
  narrow(0.5, 0.5, 0.5, 0.5),
  moderate(1, 0.75, 1, 0.75),
  wide(1, 2, 1, 2);

  const NoteMargins(this.top, this.right, this.bottom, this.left);

  final double top;
  final double right;
  final double bottom;
  final double left;
}

/// A note's paper size, orientation, margins and page numbering. The settings
/// are saved with the note and follow it to every synced device.
@immutable
class NotePageSetup {
  const NotePageSetup({
    this.size = NotePaperSize.a4,
    this.landscape = false,
    this.margins = NoteMargins.normal,
    this.showPageNumbers = false,
  });

  /// Screen pixels per inch at 100% zoom, the way word processors show a page.
  static const double pixelsPerInch = 96;
  static const double _mmPerInch = 25.4;

  final NotePaperSize size;
  final bool landscape;
  final NoteMargins margins;
  final bool showPageNumbers;

  double get widthMm => landscape ? size.heightMm : size.widthMm;
  double get heightMm => landscape ? size.widthMm : size.heightMm;

  /// The page at 100% zoom, in logical pixels.
  double get widthPx => widthMm / _mmPerInch * pixelsPerInch;
  double get heightPx => heightMm / _mmPerInch * pixelsPerInch;

  /// The margins at 100% zoom, in logical pixels.
  EdgeInsets get marginsPx => EdgeInsets.fromLTRB(
    margins.left * pixelsPerInch,
    margins.top * pixelsPerInch,
    margins.right * pixelsPerInch,
    margins.bottom * pixelsPerInch,
  );

  /// The page and its margins in twentieths of a point, as Word stores them.
  int get widthTwips => (widthMm / _mmPerInch * 1440).round();
  int get heightTwips => (heightMm / _mmPerInch * 1440).round();
  ({int top, int right, int bottom, int left}) get marginTwips => (
    top: (margins.top * 1440).round(),
    right: (margins.right * 1440).round(),
    bottom: (margins.bottom * 1440).round(),
    left: (margins.left * 1440).round(),
  );

  /// `21 × 29.7 cm` for ISO paper, `8.5 × 11 in` for the rest.
  String get dimensions {
    String trim(double v) {
      final fixed = v.toStringAsFixed(2);
      return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
    }

    if (size.metric) {
      return '${trim(widthMm / 10)} × ${trim(heightMm / 10)} cm';
    }
    return '${trim(widthMm / _mmPerInch)} × ${trim(heightMm / _mmPerInch)} in';
  }

  factory NotePageSetup.fromJson(Object? json) {
    if (json is! Map) return const NotePageSetup();
    T pick<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.where((v) => v.name == raw).firstOrNull ?? fallback;
    return NotePageSetup(
      size: pick(NotePaperSize.values, json['size'], NotePaperSize.a4),
      landscape: json['landscape'] == true,
      margins: pick(NoteMargins.values, json['margins'], NoteMargins.normal),
      showPageNumbers: json['showPageNumbers'] == true,
    );
  }

  Map<String, Object?> toJson() => {
    'size': size.name,
    'landscape': landscape,
    'margins': margins.name,
    if (showPageNumbers) 'showPageNumbers': true,
  };

  NotePageSetup copyWith({
    NotePaperSize? size,
    bool? landscape,
    NoteMargins? margins,
    bool? showPageNumbers,
  }) => NotePageSetup(
    size: size ?? this.size,
    landscape: landscape ?? this.landscape,
    margins: margins ?? this.margins,
    showPageNumbers: showPageNumbers ?? this.showPageNumbers,
  );

  @override
  bool operator ==(Object other) =>
      other is NotePageSetup &&
      other.size == size &&
      other.landscape == landscape &&
      other.margins == margins &&
      other.showPageNumbers == showPageNumbers;

  @override
  int get hashCode => Object.hash(size, landscape, margins, showPageNumbers);
}
