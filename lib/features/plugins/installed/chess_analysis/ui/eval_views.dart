import 'package:flutter/material.dart';

import '../../../../../theme/luma_theme.dart';
import '../logic/review.dart';
import 'grade_style.dart';

const _whiteSide = Color(0xFFF4F1FA);
const _blackSide = Color(0xFF3B3547);

/// How the game stands, as a bar next to the board: White's share is light.
class EvalBar extends StatelessWidget {
  const EvalBar({super.key, required this.score, required this.flipped});

  final Score? score;
  final bool flipped;

  @override
  Widget build(BuildContext context) {
    final chance = score?.whiteChance ?? 50;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: score?.label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 14,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: chance / 100),
            duration: still ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            builder: (context, share, _) => CustomPaint(
              size: Size.infinite,
              painter: _BarPainter(share, flipped),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.share, this.flipped);

  final double share;
  final bool flipped;

  @override
  void paint(Canvas canvas, Size size) {
    final height = size.height * share;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = _blackSide)
      ..drawRect(
        Rect.fromLTWH(
          0,
          flipped ? 0 : size.height - height,
          size.width,
          height,
        ),
        Paint()..color = _whiteSide,
      );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.share != share || old.flipped != flipped;
}

/// White's winning chance through the whole game. Tap or drag to go there.
class EvalGraph extends StatelessWidget {
  const EvalGraph({
    super.key,
    required this.evals,
    required this.reviews,
    required this.moveCount,
    required this.ply,
    required this.label,
    required this.onSelect,
  });

  final List<PositionEval> evals;
  final List<MoveReview> reviews;
  final int moveCount;
  final int ply;
  final String label;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Semantics(
      label: label,
      child: LayoutBuilder(
        builder: (context, constraints) {
          void select(Offset at) => onSelect(
            (at.dx / constraints.maxWidth * moveCount).round().clamp(
              0,
              moveCount,
            ),
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => select(details.localPosition),
            onHorizontalDragUpdate: (details) => select(details.localPosition),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 84,
                width: double.infinity,
                child: CustomPaint(
                  painter: _GraphPainter(
                    evals: evals,
                    reviews: reviews,
                    moveCount: moveCount,
                    ply: ply,
                    luma: luma,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.evals,
    required this.reviews,
    required this.moveCount,
    required this.ply,
    required this.luma,
  });

  final List<PositionEval> evals;
  final List<MoveReview> reviews;
  final int moveCount;
  final int ply;
  final LumaPalette luma;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(int index) => Offset(
      index / moveCount * size.width,
      size.height * (1 - evals[index].score.whiteChance / 100),
    );
    canvas.drawRect(Offset.zero & size, Paint()..color = _blackSide);
    if (evals.isNotEmpty) {
      final area = Path()..moveTo(0, size.height);
      for (var i = 0; i < evals.length; i++) {
        final point = at(i);
        area.lineTo(point.dx, point.dy);
      }
      area
        ..lineTo(at(evals.length - 1).dx, size.height)
        ..close();
      canvas.drawPath(area, Paint()..color = _whiteSide);
    }
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()..color = const Color(0x66887FA0),
    );
    for (var i = 0; i < reviews.length; i++) {
      final grade = reviews[i].grade;
      if (grade != MoveGrade.mistake && grade != MoveGrade.blunder) continue;
      final point = at(i + 1);
      final center = Offset(
        point.dx.clamp(4, size.width - 4),
        point.dy.clamp(4, size.height - 4),
      );
      canvas
        ..drawCircle(center, 4, Paint()..color = _blackSide)
        ..drawCircle(center, 3, Paint()..color = grade.color(luma));
    }
    final x = (ply / moveCount * size.width).clamp(1.0, size.width - 1);
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = const Color(0xFF8468DE)
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_GraphPainter old) =>
      old.evals != evals || old.ply != ply || old.luma != luma;
}
