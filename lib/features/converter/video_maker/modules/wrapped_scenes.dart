import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart';

import '../render/scene_kit.dart';

/// The opener: color rushing at you, then the year on a card with the title
/// running across it.
void paintIntro(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final m = math.min(s.w, s.h);
  final cardW = s.stacked ? m * 0.84 : m * 0.92;
  final cardH = s.stacked ? m * 1.02 : m * 0.74;
  final c = s.center + Offset(0, s.stacked ? -s.h * 0.02 : -s.h * 0.03);
  s.tunnel(c, [p.bg, p.a, p.b, p.c]);

  final pop = s.spring(0.15);
  if (pop <= 0) return;
  final card = Rect.fromCenter(center: c, width: cardW, height: cardH);
  final on = onColor(p.ink);
  s.rotated(c, -3 + math.sin(s.t * 1.3) * 1.6, () {
    s.scaled(c, pop, pop, () => s.roundRect(card, 72, p.ink));
    s.text(
      s.value('kicker'),
      Rect.fromLTRB(card.left + 60, card.top + cardH * 0.06, card.right - 60,
          card.top + cardH * 0.2),
      font: SceneFont.label,
      color: on,
      max: 54,
      p: s.out(0.45),
      field: 'kicker',
    );
    s.text(
      s.value('year'),
      Rect.fromLTRB(card.left + 46, card.top + cardH * 0.2, card.right - 46,
          card.top + cardH * 0.7),
      color: readable(p.ink, [p.bg, p.a, p.c]),
      max: 420,
      stretch: s.stacked ? 1.55 : 1.15,
      enter: TextEnter.stretch,
      p: s.spring(0.5, 1),
      field: 'year',
    );
  });

  final bandH = cardH * 0.17;
  final bandC = Offset(s.w / 2, card.top + cardH * 0.82);
  final slide = s.out(0.7, 0.9);
  if (slide > 0 && s.value('title').isNotEmpty) {
    s.rotated(bandC, -7, () {
      final band = Rect.fromLTRB(-s.w * 0.3 - s.w * 1.8 * (1 - slide),
          bandC.dy - bandH / 2, s.w * 1.3 - s.w * 1.8 * (1 - slide),
          bandC.dy + bandH / 2);
      s.canvas.drawRect(band, s.fill(p.a));
      s.canvas.save();
      s.canvas.clipRect(band);
      s.marquee(s.value('title'), band.top + bandH * 0.08, bandH * 0.84,
          onColor(p.a),
          speed: 170, left: -s.w * 0.3, right: s.w * 1.3);
      s.canvas.restore();
      s.mark('title', Rect.fromLTRB(0, band.top, s.w, band.bottom));
    });
  }

  s.pill(
    s.value('name'),
    Rect.fromLTRB(
        s.w * 0.08, card.bottom + 26, s.w * 0.92, card.bottom + 26 + m * 0.13),
    color: p.ink,
    max: 58,
    p: s.spring(1.1),
    field: 'name',
  );
}

/// One huge number, counting up between two rows of bouncing bars.
void paintBigNumber(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final grow = s.out(0, 1);
  final bars = s.h * (s.stacked ? 0.17 : 0.13);
  s.equalizer(bars, [p.a, p.b, p.c], grow: grow);
  s.equalizer(bars, [p.c, p.a, p.b], fromTop: true, grow: grow);

  final l = s.w * (s.stacked ? 0.07 : 0.14);
  final r = s.w - l;
  final top = s.h * (s.stacked ? 0.23 : 0.17);
  final bottom = s.h * (s.stacked ? 0.77 : 0.83);
  Rect row(double a, double b) => Rect.fromLTRB(
      l, top + (bottom - top) * a, r, top + (bottom - top) * b);

  s.text(s.value('kicker'), row(0, 0.17),
      font: SceneFont.label,
      color: s.ink,
      max: 66,
      lines: 2,
      p: s.out(0.15),
      field: 'kicker');
  s.number('number', row(0.19, 0.64),
      color: s.ink, stretch: s.stacked ? 1.7 : 1.25, delay: 0.5, length: 2);
  s.text(s.value('unit'), row(0.66, 0.8),
      color: readable(p.bg, [p.b, p.c, s.ink]),
      max: 118,
      p: s.out(0.8),
      field: 'unit');
  s.pill(s.value('note'), row(0.83, 1),
      color: p.b, max: 46, p: s.spring(1.5), field: 'note', lines: 2);
}

/// A cover with its record sliding out and spinning.
void paintTopSong(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final art = s.stacked ? s.w * 0.6 : s.h * 0.6;
  final c = s.stacked
      ? Offset(s.w * 0.43, s.h * 0.39)
      : Offset(s.w * (s.w > s.h * 1.2 ? 0.25 : 0.29),
          s.h * (s.w > s.h * 1.2 ? 0.5 : 0.36));
  final side = s.w > s.h * 1.2 || s.stacked ? art : s.w * 0.46;
  final square = !s.stacked && s.w <= s.h * 1.2;

  s.halftone(
      Rect.fromLTRB(0, s.h * 0.86, s.w, s.h + 40), mixColor(p.bg, p.b, 0.5));
  final blob = s.spring(0, 1);
  s.canvas.drawPath(
    Scene.flower(c + Offset(side * 0.1, 0),
        side * (s.stacked ? 0.88 : 0.78) * blob,
        petals: 10, depth: 0.09, turn: s.t * 0.25),
    s.fill(p.b),
  );

  final slide = s.out(0.75, 1.1);
  final discR = side * 0.46;
  final disc = c + Offset(side * (0.08 + 0.34 * slide), 0);
  if (s.t > 0.4) {
    s.rotated(disc, s.t * 110, () => _record(s, disc, discR));
  }
  final pop = s.spring(0.25);
  s.scaled(c, pop, pop, () {
    s.photo('picture', Rect.fromCenter(center: c, width: side, height: side),
        radius: side * 0.07);
  });

  final Rect column;
  final double alignX;
  if (s.stacked) {
    column = s.box(0.07, 0.62, 0.93, 0.93);
    alignX = 0;
  } else if (square) {
    column = s.box(0.06, 0.64, 0.94, 0.95);
    alignX = 0;
  } else {
    column = s.box(0.59, 0.2, 0.96, 0.82);
    alignX = -1;
  }
  Rect row(double a, double b) => Rect.fromLTRB(column.left,
      column.top + column.height * a, column.right,
      column.top + column.height * b);

  if (s.stacked || square) {
    s.pill(s.value('kicker'), s.box(0.06, s.stacked ? 0.08 : 0.03, 0.94, 0.15),
        color: p.a, max: 56, p: s.spring(0.1), field: 'kicker');
  } else {
    s.pill(s.value('kicker'), row(0, 0.16),
        color: p.a, max: 46, alignX: -1, p: s.spring(0.1), field: 'kicker');
  }
  final from = s.stacked || square ? 0.0 : 0.2;
  s.text(s.value('title'), row(from, 0.52),
      color: s.ink,
      max: s.stacked ? 150 : 130,
      lines: 2,
      alignX: alignX,
      p: s.out(0.7),
      field: 'title');
  s.text(s.value('artist'), row(0.54, 0.7),
      font: SceneFont.label,
      color: readable(p.bg, [p.a, s.ink]),
      max: 62,
      alignX: alignX,
      p: s.out(0.9),
      field: 'artist');
  _statPill(s, row(0.76, 1), alignX: alignX, delay: 1.3);
}

/// Rows of the artist's name sliding by, their picture in a turning flower.
void paintTopArtist(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final name = s.value('name');
  final rows = s.stacked ? 11 : 6;
  final rowH = s.h / rows;
  for (var i = 0; i < rows; i++) {
    s.marquee(name, i * rowH, rowH, mixColor(p.bg, p.ink, 0.1),
        speed: i.isEven ? 90 : -90);
  }

  final r = math.min(s.w * 0.42, s.h * 0.33);
  final c = Offset(s.w / 2, s.h * (s.stacked ? 0.43 : 0.45));
  final pop = s.spring(0.2, 1);
  s.scaled(c, pop, pop, () {
    s.canvas.drawPath(
      Scene.star(c, r * 1.16, points: 18, inner: 0.86, turn: -s.t * 0.3),
      s.fill(p.b),
    );
    s.photo('picture', Rect.fromCircle(center: c, radius: r),
        clip: Scene.flower(c, r, petals: 12, depth: 0.05, turn: s.t * 0.35));
  });

  s.pill(s.value('kicker'), s.box(0.06, 0.05, 0.94, s.stacked ? 0.13 : 0.16),
      color: p.ink, max: 54, p: s.spring(0.1), field: 'kicker');

  final bandH = math.min(s.h * (s.stacked ? 0.13 : 0.2), 240.0);
  final bandC = Offset(s.w / 2, s.h * (s.stacked ? 0.69 : 0.75));
  final slide = s.out(0.7, 0.8);
  s.rotated(bandC, -4, () {
    final band = Rect.fromLTRB(
        -80 + s.w * 1.3 * (1 - slide),
        bandC.dy - bandH / 2,
        s.w + 80 + s.w * 1.3 * (1 - slide),
        bandC.dy + bandH / 2);
    if (slide > 0) s.canvas.drawRect(band, s.fill(p.a));
    s.text(
      name,
      Rect.fromLTRB(s.w * 0.07, band.top + bandH * 0.1, s.w * 0.93,
          band.bottom - bandH * 0.1),
      color: onColor(p.a),
      max: 190,
      enter: TextEnter.stretch,
      p: s.spring(0.95),
      field: 'name',
    );
  });
  _statPill(s, s.box(0.06, s.stacked ? 0.81 : 0.86, 0.94, s.stacked ? 0.9 : 0.97),
      alignX: 0, delay: 1.5);
}

/// A countdown from five to one.
void paintTopFive(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final corner = Offset(s.w * 0.98, s.h * 0.02);
  s.canvas.drawPath(
    Scene.flower(corner, math.min(s.w, s.h) * 0.36 * s.spring(0),
        petals: 9, depth: 0.13, turn: s.t * 0.3),
    s.fill(p.b),
  );

  final area = s.stacked ? s.box(0.06, 0.07, 0.94, 0.94) : s.box(0.06, 0.05, 0.94, 0.95);
  final titleH = area.height * (s.stacked ? 0.15 : 0.18);
  s.text(
    s.value('title'),
    Rect.fromLTWH(area.left, area.top, area.width * 0.78, titleH),
    color: s.ink,
    max: 128,
    lines: 2,
    alignX: -1,
    p: s.out(0.1),
    field: 'title',
  );

  final listTop = area.top + titleH + area.height * 0.02;
  final gap = area.height * 0.014;
  final rowH = (area.bottom - listTop - gap * 4) / 5;
  for (var i = 0; i < 5; i++) {
    final n = i + 1;
    final slide = s.out(0.35 + (4 - i) * 0.3, 0.8);
    if (slide <= 0) continue;
    final first = i == 0;
    final color = first ? p.a : mixColor(p.bg, p.ink, 0.1);
    final on = first ? onColor(p.a) : s.ink;
    final r = Rect.fromLTWH(
      area.left + s.w * (1 - slide),
      listTop + i * (rowH + gap),
      area.width,
      rowH,
    );
    final pulse =
        first ? 1 + 0.02 * math.sin(math.max(0, s.t - 2.4) * 5) : 1.0;
    s.scaled(r.center, pulse, pulse, () {
      s.roundRect(r, math.min(44, rowH * 0.28), color);
      final pad = rowH * 0.13;
      final art = rowH - pad * 2;
      final numberW = art * 0.72;
      s.text('$n',
          Rect.fromLTWH(r.left + pad, r.top + pad, numberW, art),
          color: first ? on : readable(color, [p.a, p.b, s.ink]),
          max: 130,
          enter: TextEnter.none);
      s.photo(
          'picture$n',
          Rect.fromLTWH(r.left + pad * 2 + numberW, r.top + pad, art, art),
          radius: art * 0.16);
      final textL = r.left + pad * 4 + numberW + art;
      final sub = s.value('sub$n');
      final mid = sub.isEmpty ? r.bottom - pad : r.top + rowH * 0.56;
      s.text(s.value('title$n'),
          Rect.fromLTRB(textL, r.top + pad, r.right - pad * 2, mid),
          color: on,
          max: 64,
          alignX: -1,
          alignY: sub.isEmpty ? 0 : 1,
          enter: TextEnter.none,
          field: 'title$n');
      s.text(sub,
          Rect.fromLTRB(textL, r.top + rowH * 0.58, r.right - pad * 2, r.bottom - pad),
          font: SceneFont.label,
          color: on.withValues(alpha: 0.75),
          max: 42,
          alignX: -1,
          alignY: -1,
          enter: TextEnter.none,
          field: 'sub$n');
    });
  }
}

/// Five bars racing to their numbers.
void paintRace(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.wave(s.h * 0.86, mixColor(p.bg, p.c, 0.6), swing: 30);

  final area = s.stacked ? s.box(0.07, 0.08, 0.93, 0.94) : s.box(0.07, 0.06, 0.93, 0.95);
  final titleH = area.height * 0.15;
  s.text(s.value('title'),
      Rect.fromLTWH(area.left, area.top, area.width, titleH),
      color: s.ink,
      max: 116,
      lines: 2,
      alignX: -1,
      p: s.out(0.1),
      field: 'title');

  final numbers = [
    for (var i = 1; i <= 5; i++) SceneNumber.parse(s.value('number$i')),
  ];
  final most = numbers.fold(
      0.0, (m, n) => math.max(m, n == null ? 0 : n.value.abs()));
  final colors = [p.a, p.b, p.ink, p.a, p.b];
  final listTop = area.top + titleH + area.height * 0.03;
  final rowH = (area.bottom - listTop) / 5;
  final unit = s.value('unit');
  for (var i = 0; i < 5; i++) {
    final n = i + 1;
    final enter = s.out(0.25 + i * 0.1);
    if (enter <= 0) continue;
    final grow = s.ease(0.5 + i * 0.08, 1.9);
    final number = numbers[i];
    final share = number == null || most == 0 ? 0.0 : number.value.abs() / most;
    final top = listTop + i * rowH;
    s.text(
      s.value('name$n'),
      Rect.fromLTWH(area.left, top, area.width * 0.9, rowH * 0.36),
      color: s.ink,
      max: 60,
      alignX: -1,
      alignY: 1,
      p: enter,
      field: 'name$n',
    );
    final barTop = top + rowH * 0.42;
    final barH = rowH * 0.42;
    final least = barH;
    final length = (least + (area.width - least) * share * grow) * enter;
    final bar = Rect.fromLTWH(area.left, barTop, length, barH);
    s.roundRect(bar, barH * 0.5, colors[i]);

    final shown = number == null
        ? s.value('number$n')
        : number.format(s.locale, number.value * grow);
    final label = unit.isEmpty ? shown : '$shown $unit';
    final size = math.min(50.0, barH * 0.56);
    final tp = sceneText(label, SceneFont.heavy, size, onColor(colors[i]));
    if (tp.width + barH <= length) {
      tp.paint(
          s.canvas,
          Offset(bar.right - tp.width - barH * 0.45,
              bar.center.dy - tp.height / 2));
    } else {
      final outside = sceneText(label, SceneFont.heavy, size, s.ink);
      outside.paint(
          s.canvas, Offset(bar.right + 22, bar.center.dy - outside.height / 2));
    }
    s.mark('number$n', bar);
  }
}

/// Five thick layers rolling up, biggest on top.
void paintGenres(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final top = s.h * (s.stacked ? 0.26 : 0.25);
  s.text(s.value('title'),
      s.box(0.07, s.stacked ? 0.09 : 0.05, 0.93, s.stacked ? 0.22 : 0.21),
      color: s.ink, max: 128, lines: 2, p: s.out(0.1), field: 'title');

  const weights = [1.5, 1.2, 1.0, 0.85, 0.85];
  final total = weights.reduce((a, b) => a + b);
  final colors = [
    p.a,
    p.b,
    p.c,
    mixColor(p.bg, p.ink, 0.86),
    mixColor(p.bg, p.a, 0.55),
  ];
  var y = top;
  for (var i = 0; i < 5; i++) {
    final height = (s.h - top) * weights[i] / total;
    final rise = s.spring(0.3 + i * 0.16, 1.1);
    final at = y + (s.h + 120 - y) * (1 - rise);
    if (rise > 0) {
      s.wave(at, colors[i], swing: s.h * 0.011, phase: i * 1.9);
      s.text(
        s.value('name${i + 1}'),
        Rect.fromLTRB(s.w * 0.08, at + height * 0.24, s.w * 0.92,
            at + height * 0.9),
        color: onColor(colors[i]),
        max: i == 0 ? 190 : 150,
        enter: TextEnter.none,
        field: 'name${i + 1}',
      );
    }
    y += height;
  }
}

/// One number in a sunburst.
void paintAge(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final c = Offset(s.w / 2, s.h * (s.stacked ? 0.47 : 0.5));
  s.sunburst(c, p.b, speed: 0.22);
  final r = math.min(s.w * 0.4, s.h * 0.3);
  final pop = s.spring(0.2, 1);
  s.canvas.drawPath(
    Scene.star(c, r * 1.2 * pop, points: 20, inner: 0.88, turn: s.t * 0.4),
    s.fill(p.a),
  );
  s.canvas.drawCircle(c, r * pop, s.fill(p.ink));
  final n = SceneNumber.parse(s.value('number'));
  s.number(
    'number',
    Rect.fromCenter(center: c, width: r * 1.5, height: r * 1.4),
    color: readable(p.ink, [p.bg, p.a, p.c]),
    max: 520,
    stretch: 1.2,
    delay: 0.6,
    length: 2.2,
    from: n == null ? 0 : math.max(0, n.value - 40),
  );
  s.pill(s.value('kicker'),
      s.box(0.06, s.stacked ? 0.1 : 0.03, 0.94, s.stacked ? 0.18 : 0.15),
      color: p.ink, max: 60, p: s.spring(0.1), field: 'kicker');
  s.pill(s.value('note'),
      s.box(0.06, s.stacked ? 0.79 : 0.86, 0.94, s.stacked ? 0.9 : 0.98),
      color: p.c, max: 52, lines: 2, p: s.spring(1.8), field: 'note');
}

/// A crowd of dots, one of which turns out to be you.
void paintFan(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  const step = 92.0;
  final c = Offset(s.w / 2, s.h * (s.stacked ? 0.48 : 0.5));
  final grow = s.spring(1.05, 1.2);
  final r = math.min(s.w * 0.41, s.h * (s.stacked ? 0.3 : 0.4)) * grow;
  final dim = mixColor(p.bg, p.ink, 0.26);
  final cols = (s.w / step).ceil() + 1;
  final rows = (s.h / step).ceil() + 1;
  for (var i = -cols ~/ 2 - 1; i <= cols ~/ 2 + 1; i++) {
    for (var j = -rows ~/ 2 - 1; j <= rows ~/ 2 + 1; j++) {
      if (i == 0 && j == 0) continue;
      var v = Offset(i * step, j * step);
      final d = v.distance;
      final arrive = s.out(d * 0.0006, 0.6);
      if (arrive <= 0) continue;
      v = v * (math.sqrt(d * d + r * r * 1.16) / d);
      final wobble = 1 + 0.25 * math.sin(s.t * 3 - d * 0.012);
      s.canvas.drawCircle(c + v, step * 0.22 * arrive * wobble, s.fill(dim));
    }
  }
  if (s.t < 1.05) {
    final blink = 1 + 0.25 * math.sin(s.t * 12);
    s.canvas.drawCircle(c, step * 0.22 * blink * s.out(0), s.fill(p.a));
    return;
  }
  s.canvas.drawCircle(c, math.max(r, step * 0.22), s.fill(p.a));
  final on = onColor(p.a);
  Rect row(double a, double b, double width) => Rect.fromLTRB(
      c.dx - r * width, c.dy - r + 2 * r * a, c.dx + r * width,
      c.dy - r + 2 * r * b);
  if (grow < 0.5) return;
  s.text(s.value('kicker'), row(0.14, 0.31, 0.62),
      font: SceneFont.label,
      color: on,
      max: 56,
      lines: 2,
      p: s.out(1.4),
      field: 'kicker');
  s.number('number', row(0.32, 0.7, 0.82),
      color: on, stretch: 1.2, delay: 1.4, length: 1.4,
      suffix: s.value('unit'));
  s.text(s.value('note'), row(0.71, 0.88, 0.6),
      font: SceneFont.label,
      color: on,
      max: 50,
      lines: 2,
      p: s.out(1.9),
      field: 'note');
}

/// The year as twelve bars, the tallest lit up.
void paintMonths(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final area = s.stacked ? s.box(0.06, 0.09, 0.94, 0.93) : s.box(0.07, 0.07, 0.93, 0.94);
  s.text(s.value('title'),
      Rect.fromLTWH(area.left, area.top, area.width, area.height * 0.17),
      color: s.ink,
      max: 120,
      lines: 2,
      alignX: -1,
      p: s.out(0.1),
      field: 'title');
  s.pill(
      s.value('note'),
      Rect.fromLTWH(area.left, area.top + area.height * 0.18, area.width,
          area.height * 0.1),
      color: p.a,
      max: 46,
      alignX: -1,
      p: s.spring(2),
      field: 'note');

  final numbers = [
    for (var i = 1; i <= 12; i++)
      math.max(0.0, SceneNumber.parse(s.value('m$i'))?.value ?? 0.0),
  ];
  final most = numbers.reduce(math.max);
  final chart = Rect.fromLTRB(area.left, area.top + area.height * 0.31,
      area.right, area.bottom - area.height * 0.06);
  final step = chart.width / 12;
  for (var i = 0; i < 12; i++) {
    final rise = s.spring(0.4 + i * 0.08, 0.9);
    final share = most == 0 ? 0.0 : numbers[i] / most;
    final top = share == 1 && most > 0;
    final height = (chart.height * share * rise).clamp(step * 0.2, chart.height * 1.1);
    final r = Rect.fromLTRB(chart.left + i * step + step * 0.1,
        chart.bottom - height, chart.left + (i + 1) * step - step * 0.1,
        chart.bottom);
    if (rise > 0) s.roundRect(r, step * 0.24, top && s.t > 1.8 ? p.a : p.b);
    s.mark('m${i + 1}', r);
    s.text(
      _monthLetter(s.locale, i),
      Rect.fromLTRB(r.left - 6, chart.bottom + 10, r.right + 6, area.bottom),
      color: s.ink,
      max: 40,
      enter: TextEnter.none,
    );
  }
}

String _monthLetter(String locale, int month) {
  try {
    return DateFormat('LLLLL', locale).format(DateTime(2026, month + 1));
  } catch (_) {
    return 'JFMAMJJASOND'[month];
  }
}

/// Three snapshots dropping onto the table.
void paintPhotos(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.canvas.drawPath(
    Scene.flower(Offset(s.w * 0.9, s.h * 0.86), math.min(s.w, s.h) * 0.5,
        petals: 8, depth: 0.16, turn: s.t * 0.2),
    s.fill(p.a),
  );
  s.canvas.drawPath(
    Scene.star(Offset(s.w * 0.06, s.h * 0.3), math.min(s.w, s.h) * 0.28,
        points: 14, inner: 0.7, turn: -s.t * 0.25),
    s.fill(p.b),
  );
  s.text(s.value('title'),
      s.box(0.07, s.stacked ? 0.05 : 0.03, 0.93, s.stacked ? 0.17 : 0.17),
      color: s.ink, max: 130, lines: 2, p: s.out(0.1), field: 'title');

  final wide = s.w > s.h * 1.2;
  final size = wide
      ? math.min(s.w * 0.27, s.h * 0.6)
      : math.min(s.w * 0.52, s.h * 0.31);
  final spots = wide
      ? const [(0.2, 0.6, -7.0), (0.5, 0.57, 3.0), (0.8, 0.61, 8.0)]
      : const [(0.32, 0.39, -8.0), (0.67, 0.58, 7.0), (0.36, 0.79, -4.0)];
  for (var i = 0; i < 3; i++) {
    final drop = s.spring(0.4 + i * 0.5, 0.9);
    if (drop <= 0) continue;
    final (fx, fy, deg) = spots[i];
    final c = Offset(s.w * fx, s.h * fy + math.sin(s.t * 1.2 + i) * 6);
    final zoom = 1.9 - 0.9 * drop;
    s.rotated(c, deg * (2 - drop), () {
      s.scaled(c, zoom, zoom, () {
        final frame =
            Rect.fromCenter(center: c, width: size, height: size * 1.16);
        s.roundRect(frame.translate(0, 16).inflate(4), 20,
            const Color(0x55000000));
        s.roundRect(frame, 16, const Color(0xFFFFFFFF));
        final pad = size * 0.055;
        final photo = Rect.fromLTWH(
            frame.left + pad, frame.top + pad, size - pad * 2, size - pad * 2);
        s.photo('picture${i + 1}', photo, radius: 8);
        s.text(
          s.value('sub${i + 1}'),
          Rect.fromLTRB(photo.left, photo.bottom + 6, photo.right,
              frame.bottom - 8),
          font: SceneFont.label,
          color: const Color(0xFF141014),
          max: 44,
          enter: TextEnter.none,
          field: 'sub${i + 1}',
        );
      });
    });
  }
}

/// A card that flips over to tell you who you are.
void paintPersonality(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  for (var i = 5; i >= 1; i--) {
    s.canvas.drawPath(
      Scene.flower(s.center, math.max(s.w, s.h) * 0.17 * i,
          petals: 8,
          depth: 0.1,
          turn: s.t * 0.15 * (i.isEven ? 1 : -1)),
      s.fill(i.isEven ? p.bg : mixColor(p.bg, p.c, 0.45)),
    );
  }
  s.pill(s.value('kicker'),
      s.box(0.06, s.stacked ? 0.07 : 0.03, 0.94, s.stacked ? 0.15 : 0.14),
      color: p.a, max: 58, p: s.spring(0.1), field: 'kicker');

  final wide = s.w > s.h * 1.2;
  final top = s.h * (s.stacked ? 0.18 : 0.17);
  final bottom = s.h * (s.stacked ? 0.92 : 0.96);
  final cardW = wide ? s.w * 0.72 : s.w * 0.82;
  final card = Rect.fromCenter(
    center: Offset(s.w / 2, (top + bottom) / 2),
    width: cardW,
    height: bottom - top,
  );
  final enter = s.spring(0.2);
  final flip = s.ease(0.95, 0.7);
  final turn = math.cos(flip * math.pi);
  if (enter <= 0) return;
  s.scaled(card.center, enter * math.max(0.01, turn.abs()), enter, () {
    if (turn > 0) {
      s.roundRect(card, 64, p.b);
      final r = math.min(card.width, card.height) * 0.34;
      s.canvas.drawPath(
          Scene.flower(card.center, r,
              petals: 10, depth: 0.2, turn: s.t * 0.8),
          s.fill(p.a));
      s.canvas.drawCircle(card.center, r * 0.34, s.fill(p.c));
      return;
    }
    s.roundRect(card, 64, p.ink);
    final on = onColor(p.ink);
    final Rect art;
    final Rect copy;
    if (wide) {
      final side = card.height * 0.66;
      art = Rect.fromCenter(
          center: Offset(card.left + side * 0.72, card.center.dy),
          width: side,
          height: side);
      copy = Rect.fromLTRB(art.right + 60, card.top + card.height * 0.16,
          card.right - 60, card.bottom - card.height * 0.16);
    } else {
      final side = math.min(card.width * 0.74, card.height * 0.48);
      art = Rect.fromCenter(
          center: Offset(card.center.dx, card.top + card.height * 0.07 + side / 2),
          width: side,
          height: side);
      copy = Rect.fromLTRB(card.left + 60, art.bottom + card.height * 0.03,
          card.right - 60, card.bottom - card.height * 0.05);
    }
    s.photo('picture', art,
        clip: Scene.flower(art.center, art.width / 2,
            petals: 10, depth: 0.08, turn: s.t * 0.3));
    final alignX = wide ? -1.0 : 0.0;
    s.text(
      s.value('title'),
      Rect.fromLTRB(
          copy.left, copy.top, copy.right, copy.top + copy.height * 0.48),
      color: readable(p.ink, [p.a, p.bg, on]),
      max: 130,
      lines: 2,
      alignX: alignX,
      alignY: wide ? 1 : 0,
      p: s.out(1.5),
      field: 'title',
    );
    s.text(
      s.value('note'),
      Rect.fromLTRB(
          copy.left, copy.top + copy.height * 0.54, copy.right, copy.bottom),
      font: SceneFont.label,
      color: on,
      max: 50,
      lines: 5,
      alignX: alignX,
      alignY: wide ? -1 : 0,
      p: s.out(1.8),
      field: 'note',
    );
  });
}

/// The card to screenshot: everything at once.
void paintSummary(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final wide = s.w > s.h * 1.2;
  final square = !wide && !s.stacked;
  final artArea = wide
      ? Rect.fromLTRB(0, 0, s.w * 0.4, s.h)
      : Rect.fromLTRB(0, 0, s.w, s.h * (square ? 0.36 : 0.43));
  s.canvas.save();
  s.canvas.clipRect(artArea);
  s.tunnel(artArea.center, [p.a, p.b, p.bg, p.c], speed: 0.45);
  s.canvas.restore();
  final side = wide
      ? math.min(artArea.width * 0.72, s.h * 0.62)
      : artArea.height * 0.72;
  final pop = s.spring(0.15);
  s.scaled(artArea.center, pop, pop, () {
    s.photo(
        'picture',
        Rect.fromCenter(center: artArea.center, width: side, height: side),
        radius: 26);
  });

  final area = wide
      ? s.box(0.45, 0.1, 0.95, 0.92)
      : Rect.fromLTRB(s.w * 0.08, artArea.bottom + s.h * 0.03, s.w * 0.92,
          s.h * 0.95);
  final colW = area.width * 0.47;
  final colB = area.left + area.width * 0.53;
  final lists = area.height * (wide ? 0.66 : 0.62);
  final headH = lists * 0.15;
  final rowH = (lists - headH) / 5;

  void column(double left, String head, String prefix, double delay) {
    s.text(s.value(head), Rect.fromLTWH(left, area.top, colW, headH * 0.8),
        font: SceneFont.label,
        color: s.ink,
        max: 42,
        alignX: -1,
        p: s.out(delay),
        field: head);
    for (var i = 1; i <= 5; i++) {
      s.text(
        s.value('$prefix$i').isEmpty ? '' : '$i  ${s.value('$prefix$i')}',
        Rect.fromLTWH(
            left, area.top + headH + (i - 1) * rowH, colW, rowH * 0.86),
        color: s.ink,
        max: 46,
        alignX: -1,
        p: s.out(delay + i * 0.09),
        field: '$prefix$i',
      );
    }
  }

  column(area.left, 'titleA', 'a', 0.5);
  column(colB, 'titleB', 'b', 0.65);

  final statTop = area.top + lists + area.height * 0.04;
  void stat(double left, String head, void Function(Rect) body, double delay) {
    final box = Rect.fromLTRB(left, statTop, left + colW, area.bottom);
    s.text(s.value(head),
        Rect.fromLTWH(left, statTop, colW, box.height * 0.28),
        font: SceneFont.label,
        color: s.ink,
        max: 42,
        alignX: -1,
        p: s.out(delay),
        field: head);
    body(Rect.fromLTRB(
        left, statTop + box.height * 0.32, left + colW, box.bottom));
  }

  final strong = readable(p.bg, [p.b, p.ink]);
  stat(
      area.left,
      'unit',
      (r) => s.number('number', r,
          color: strong,
          max: 120,
          alignX: -1,
          alignY: -1,
          delay: 1.2,
          length: 1.4,
          enter: TextEnter.rise),
      1.1);
  stat(
      colB,
      'titleC',
      (r) => s.text(s.value('genre'), r,
          color: strong,
          max: 120,
          alignX: -1,
          alignY: -1,
          p: s.out(1.4),
          field: 'genre'),
      1.25);
}

/// The goodbye, under confetti.
void paintOutro(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.confetti([p.a, p.b, p.c]);
  final r = s.stacked ? s.box(0.07, 0.3, 0.93, 0.6) : s.box(0.1, 0.2, 0.9, 0.66);
  s.text(s.value('title'), r,
      color: s.ink,
      max: 300,
      lines: 3,
      stretch: s.stacked ? 1.35 : 1.15,
      enter: TextEnter.stretch,
      p: s.spring(0.2, 1),
      field: 'title');
  s.pill(s.value('note'),
      s.box(0.07, s.stacked ? 0.65 : 0.74, 0.93, s.stacked ? 0.73 : 0.88),
      color: p.a, max: 56, lines: 2, p: s.spring(0.9), field: 'note');
}

/// "214 plays", as a pill.
void _statPill(
  Scene s,
  Rect box, {
  required double alignX,
  required double delay,
}) {
  final p = s.palette;
  final n = SceneNumber.parse(s.value('number'));
  final unit = s.value('unit');
  String say(double at) => [
        n == null ? s.value('number') : n.format(s.locale, n.value * at),
        unit,
      ].where((e) => e.isNotEmpty).join(' ');
  final done = say(1);
  if (done.isEmpty) {
    s.mark('number', box);
    return;
  }
  s.pill(say(s.out(delay, 1.4)), box,
      color: p.c,
      font: SceneFont.heavy,
      max: 54,
      alignX: alignX,
      p: s.spring(delay),
      field: 'number');
}

void _record(Scene s, Offset c, double r) {
  final p = s.palette;
  s.canvas.drawCircle(c, r, s.fill(const Color(0xFF0B0A0C)));
  final groove = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..color = const Color(0x30FFFFFF);
  for (var i = 0; i < 7; i++) {
    s.canvas.drawCircle(c, r * (0.48 + i * 0.075), groove);
  }
  s.canvas.drawCircle(
    c,
    r * 0.98,
    Paint()
      ..shader = SweepGradient(
        colors: const [
          Color(0x00FFFFFF),
          Color(0x44FFFFFF),
          Color(0x00FFFFFF),
          Color(0x00FFFFFF),
          Color(0x44FFFFFF),
          Color(0x00FFFFFF),
        ],
        stops: const [0, 0.08, 0.16, 0.5, 0.58, 0.66],
      ).createShader(Rect.fromCircle(center: c, radius: r)),
  );
  s.canvas.drawCircle(c, r * 0.36, s.fill(p.a));
  s.canvas.drawCircle(c + Offset(r * 0.2, 0), r * 0.07, s.fill(p.c));
  s.canvas.drawCircle(c, r * 0.05, s.fill(const Color(0xFF0B0A0C)));
}

Color mixColor(Color a, Color b, double amount) => Color.lerp(a, b, amount)!;
