import 'dart:ui';

/// Where a dragged item ends up, and the lines it lined up with.
typedef Snap = ({Offset offset, double? guideX, double? guideY});

const _grid = 10.0;
const _reach = 6.0;

/// Lines [moving] up with the edges and middles of [others] and of the
/// screen, or else with a grid of ten pixels, and keeps it on the screen.
Snap snapMove(Rect moving, Iterable<Rect> others, Size screen) {
  final xs = [
    screen.width / 2,
    for (final rect in others) ...[rect.left, rect.center.dx, rect.right],
  ];
  final ys = [
    screen.height / 2,
    for (final rect in others) ...[rect.top, rect.center.dy, rect.bottom],
  ];
  final x = _along(moving.left, moving.width, xs);
  final y = _along(moving.top, moving.height, ys);
  final left = _keepIn(x.start, moving.width, screen.width);
  final top = _keepIn(y.start, moving.height, screen.height);
  return (
    offset: Offset(left, top),
    guideX: left == x.start ? x.guide : null,
    guideY: top == y.start ? y.guide : null,
  );
}

({double start, double? guide}) _along(
  double start,
  double length,
  List<double> lines,
) {
  var best = _reach;
  double? guide;
  var result = (start / _grid).roundToDouble() * _grid;
  for (final line in lines) {
    for (final part in [0.0, length / 2, length]) {
      final distance = (start + part - line).abs();
      if (distance < best) {
        best = distance;
        guide = line;
        result = line - part;
      }
    }
  }
  return (start: result, guide: guide);
}

double _keepIn(double start, double length, double room) =>
    length >= room ? 0 : start.clamp(0, room - length);

/// [rect] moved, and made smaller when it has to be, so it fits on [screen].
Rect fitOnScreen(Rect rect, Size screen) {
  final width = rect.width.clamp(0.0, screen.width);
  final height = rect.height.clamp(0.0, screen.height);
  return Rect.fromLTWH(
    _keepIn(rect.left, width, screen.width),
    _keepIn(rect.top, height, screen.height),
    width,
    height,
  );
}

/// The first free place for something of [size], down and then to the right.
Offset freePlace(Size size, Iterable<Rect> taken, Size screen) {
  const margin = 40.0;
  const gap = 20.0;
  for (var x = margin; x + size.width <= screen.width - margin; x += gap) {
    for (var y = margin; y + size.height <= screen.height - 100; y += gap) {
      final rect = Rect.fromLTWH(x, y, size.width, size.height);
      if (!taken.any((other) => other.inflate(gap / 2).overlaps(rect))) {
        return rect.topLeft;
      }
    }
  }
  return const Offset(margin, margin);
}
