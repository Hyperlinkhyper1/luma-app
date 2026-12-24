import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../../theme/luma_theme.dart';
import '../logic/position.dart';
import '../logic/review.dart';
import 'grade_style.dart';
import 'piece_painter.dart';

/// A position, with the move that led to it and the one the engine prefers.
class ChessBoard extends StatelessWidget {
  const ChessBoard({
    super.key,
    required this.position,
    required this.semanticLabel,
    this.flipped = false,
    this.lastMove,
    this.grade,
    this.arrow,
  });

  final Position position;
  final String semanticLabel;
  final bool flipped;
  final ChessMove? lastMove;
  final MoveGrade? grade;
  final ChessMove? arrow;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Semantics(
      label: semanticLabel,
      image: true,
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _BoardPainter(
                position: position,
                flipped: flipped,
                lastMove: lastMove,
                sign: grade?.sign ?? '',
                markColor: grade?.color(luma) ?? luma.accent,
                arrow: arrow,
                accent: luma.accent,
                danger: luma.danger,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.position,
    required this.flipped,
    required this.lastMove,
    required this.sign,
    required this.markColor,
    required this.arrow,
    required this.accent,
    required this.danger,
  });

  static const _light = Color(0xFFE9E4F2);
  static const _dark = Color(0xFF9184B5);

  final Position position;
  final bool flipped;
  final ChessMove? lastMove;
  final String sign;
  final Color markColor;
  final ChessMove? arrow;
  final Color accent;
  final Color danger;

  Rect _square(int square, double side) {
    final file = square % 8;
    final rank = square ~/ 8;
    return Rect.fromLTWH(
      (flipped ? 7 - file : file) * side,
      (flipped ? rank : 7 - rank) * side,
      side,
      side,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width / 8;
    for (var square = 0; square < 64; square++) {
      final light = (square % 8 + square ~/ 8).isOdd;
      canvas.drawRect(
        _square(square, side),
        Paint()..color = light ? _light : _dark,
      );
    }
    if (lastMove case final move?) {
      final mark = Paint()..color = markColor.withValues(alpha: 0.5);
      canvas
        ..drawRect(_square(move.from, side), mark)
        ..drawRect(_square(move.to, side), mark);
    }
    if (position.isCheck) {
      final king = _square(position.kingSquare(position.whiteToMove), side);
      canvas.drawCircle(
        king.center,
        side * 0.48,
        Paint()
          ..color = danger.withValues(alpha: 0.6)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, side * 0.08),
      );
    }
    for (var i = 0; i < 8; i++) {
      final file = flipped ? 7 - i : i;
      final rank = flipped ? i : 7 - i;
      _text(
        canvas,
        String.fromCharCode(97 + file),
        Offset((i + 1) * side - side * 0.05, size.height - side * 0.02),
        side * 0.19,
        i.isEven ? _light : _dark,
        const Alignment(1, 1),
      );
      _text(
        canvas,
        '${rank + 1}',
        Offset(side * 0.05, i * side + side * 0.02),
        side * 0.19,
        i.isEven ? _dark : _light,
        const Alignment(-1, -1),
      );
    }
    for (var square = 0; square < 64; square++) {
      final piece = position.board[square];
      if (piece != 0) {
        PiecePainter.paint(
          canvas,
          _square(square, side).deflate(side * 0.03),
          piece,
        );
      }
    }
    if (arrow case final move?) _arrow(canvas, move, side);
    if (lastMove case final move? when sign.isNotEmpty) {
      final square = _square(move.to, side);
      final radius = side * 0.2;
      final center = Offset(
        min(square.right - side * 0.06, size.width - radius),
        max(square.top + side * 0.06, radius),
      );
      canvas
        ..drawCircle(center, radius, Paint()..color = markColor)
        ..drawCircle(
          center,
          radius,
          Paint()
            ..color = _ink(markColor)
            ..style = PaintingStyle.stroke
            ..strokeWidth = side * 0.02,
        );
      _text(
        canvas,
        sign,
        center,
        side * 0.25,
        _ink(markColor),
        Alignment.center,
      );
    }
  }

  static Color _ink(Color background) => background.computeLuminance() > 0.35
      ? const Color(0xFF1A1526)
      : Colors.white;

  void _arrow(Canvas canvas, ChessMove move, double side) {
    final from = _square(move.from, side).center;
    final to = _square(move.to, side).center;
    final way = (to - from) / (to - from).distance;
    final across = Offset(-way.dy, way.dx);
    final start = from + way * side * 0.3;
    final neck = to - way * side * 0.32;
    final shaft = across * side * 0.08;
    final head = across * side * 0.21;
    final path = Path()
      ..addPolygon([
        start + shaft,
        neck + shaft,
        neck + head,
        to,
        neck - head,
        neck - shaft,
        start - shaft,
      ], true);
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = const Color(0x991A1526)
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = side * 0.03,
      )
      ..drawPath(path, Paint()..color = accent.withValues(alpha: 0.82));
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at,
    double size,
    Color color,
    Alignment anchor,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at - anchor.alongSize(painter.size));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.position != position ||
      old.flipped != flipped ||
      old.lastMove != lastMove ||
      old.sign != sign ||
      old.markColor != markColor ||
      old.arrow != arrow ||
      old.accent != accent ||
      old.danger != danger;
}
