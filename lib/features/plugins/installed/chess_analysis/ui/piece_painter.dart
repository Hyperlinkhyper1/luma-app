import 'dart:ui';

import '../logic/position.dart';

/// luma's own chess pieces, drawn as shapes so that they look the same on
/// every device and at every size.
abstract final class PiecePainter {
  static const _lightFill = Color(0xFFFBF8F2);
  static const _lightInk = Color(0xFF4A4358);
  static const _darkFill = Color(0xFF3B3547);
  static const _darkInk = Color(0xFF15121C);
  static const _darkDetail = Color(0xFFCFC8DE);

  /// Draws [piece] (negative for Black) to fill [square].
  static void paint(Canvas canvas, Rect square, int piece) {
    final white = piece > 0;
    final kind = piece.abs();
    canvas
      ..save()
      ..translate(square.left, square.top)
      ..scale(square.width / 100, square.height / 100);
    final outline = _outlines[kind]!;
    canvas
      ..drawPath(outline, Paint()..color = white ? _lightFill : _darkFill)
      ..drawPath(
        outline,
        Paint()
          ..color = white ? _lightInk : _darkInk
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3.6,
      )
      ..drawPath(
        _details[kind]!,
        Paint()
          ..color = white ? _lightInk : _darkDetail
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3.2,
      )
      ..restore();
  }

  static Path _join(List<Path> parts) =>
      parts.reduce((a, b) => Path.combine(PathOperation.union, a, b));

  static Path _ball(double x, double y, double radius) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: radius));

  static Path _bar(double left, double top, double right, double bottom) =>
      Path()..addRRect(
        RRect.fromLTRBR(left, top, right, bottom, const Radius.circular(3)),
      );

  static Path _shape(List<double> xy) {
    final path = Path()..moveTo(xy[0], xy[1]);
    for (var i = 2; i < xy.length; i += 2) {
      path.lineTo(xy[i], xy[i + 1]);
    }
    return path..close();
  }

  static Path _lines(List<List<double>> lines) {
    final path = Path();
    for (final line in lines) {
      path
        ..moveTo(line[0], line[1])
        ..lineTo(line[2], line[3]);
    }
    return path;
  }

  static final Map<int, Path> _outlines = {
    Piece.pawn: _join([
      _ball(50, 32, 13),
      _bar(36, 44, 64, 51),
      Path()
        ..moveTo(43, 50)
        ..quadraticBezierTo(43, 68, 30, 78)
        ..lineTo(70, 78)
        ..quadraticBezierTo(57, 68, 57, 50)
        ..close(),
      _bar(25, 76, 75, 87),
    ]),
    Piece.rook: _join([
      _shape([
        26, 17, 38, 17, 38, 25, 44, 25, 44, 17, 56, 17, //
        56, 25, 62, 25, 62, 17, 74, 17, 74, 34, 66, 41, 34, 41, 26, 34,
      ]),
      _shape([36, 40, 64, 40, 68, 74, 32, 74]),
      _bar(27, 70, 73, 79),
      _bar(21, 77, 79, 87),
    ]),
    Piece.knight: _join([
      Path()
        ..moveTo(47, 21)
        ..lineTo(50, 11)
        ..lineTo(57, 21)
        ..cubicTo(76, 27, 80, 50, 73, 78)
        ..lineTo(33, 78)
        ..cubicTo(33, 66, 50, 60, 50, 47)
        ..cubicTo(44, 50, 39, 50, 34, 57)
        ..cubicTo(30, 61, 21, 57, 21, 50)
        ..cubicTo(21, 44, 31, 38, 33, 31)
        ..cubicTo(35, 25, 41, 22, 47, 21)
        ..close(),
      _bar(24, 76, 80, 87),
    ]),
    Piece.bishop: _join([
      _ball(50, 14, 5.5),
      Path()
        ..moveTo(50, 18)
        ..cubicTo(68, 30, 72, 48, 60, 57)
        ..lineTo(40, 57)
        ..cubicTo(28, 48, 32, 30, 50, 18)
        ..close(),
      _bar(35, 55, 65, 63),
      _shape([41, 62, 59, 62, 65, 78, 35, 78]),
      _bar(23, 76, 77, 87),
    ]),
    Piece.queen: _join([
      _ball(16, 29, 5.5),
      _ball(37, 19, 5.5),
      _ball(63, 19, 5.5),
      _ball(84, 29, 5.5),
      _shape([
        16,
        31,
        31,
        47,
        37,
        21,
        50,
        45,
        63,
        21,
        69,
        47,
        84,
        31,
        74,
        66,
        26,
        66, //
      ]),
      _bar(27, 64, 73, 72),
      _shape([31, 71, 69, 71, 74, 79, 26, 79]),
      _bar(21, 77, 79, 87),
    ]),
    Piece.king: _join([
      _bar(46.5, 7, 53.5, 31),
      _bar(39, 13, 61, 20),
      Path()
        ..moveTo(50, 28)
        ..cubicTo(56, 28, 59, 33, 60, 37)
        ..cubicTo(80, 29, 92, 48, 73, 66)
        ..lineTo(27, 66)
        ..cubicTo(8, 48, 20, 29, 40, 37)
        ..cubicTo(41, 33, 44, 28, 50, 28)
        ..close(),
      _bar(26, 64, 74, 72),
      _shape([30, 71, 70, 71, 75, 79, 25, 79]),
      _bar(21, 77, 79, 87),
    ]),
  };

  static final Map<int, Path> _details = {
    Piece.pawn: Path(),
    Piece.rook: _lines([
      [36, 41, 64, 41],
      [33, 70, 67, 70],
    ]),
    Piece.knight: _lines([
      [42.5, 33, 43.5, 33],
      [27, 50, 28, 49.5],
    ]),
    Piece.bishop: _lines([
      [50, 31, 50, 45],
      [43, 38, 57, 38],
    ]),
    Piece.queen: _lines([
      [31, 72, 69, 72],
    ]),
    Piece.king: _lines([
      [50, 41, 50, 59],
      [30, 72, 70, 72],
    ]),
  };
}
