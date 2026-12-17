import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart';

import '../render/scene_kit.dart';

/// The opener: kinetic Wrapped ribbons, crisp zine card with the year, and a
/// high-contrast ticker strip cutting across it.
void paintIntro(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.ribbon(
    [p.a, p.b, p.c],
    yFrac: s.stacked ? 0.46 : 0.5,
    thickness: s.stacked ? 120 : 100,
    amp: 110,
    speed: 1.0,
    angle: -14,
  );
  s.wrappedBar('WRAPPED', s.value('year').isEmpty ? '2026' : s.value('year'), s.ink);

  final m = math.min(s.w, s.h);
  final cardW = s.stacked ? m * 0.84 : m * 0.96;
  final cardH = s.stacked ? m * 0.96 : m * 0.68;
  final c = s.center + Offset(0, s.stacked ? -s.h * 0.01 : 0);

  final pop = s.spring(0.12);
  if (pop <= 0) return;
  final card = Rect.fromCenter(center: c, width: cardW, height: cardH);
  final cardFill = p.ink;
  final on = onColor(cardFill);
  final accent = readable(cardFill, [p.a, p.b, p.bg, on]);

  s.rotated(c, -2.2 + math.sin(s.t * 1.2) * 1.1, () {
    s.scaled(c, pop, pop, () {
      s.offsetCard(
        card,
        fillColor: cardFill,
        borderColor: accent,
        shadowColor: p.b,
        radius: 26,
        borderWidth: 5,
        shadow: const Offset(18, 18),
      );
      s.cropMarks(card.deflate(24), on.withValues(alpha: 0.35), len: 22, strokeWidth: 3);
    });
    s.text(
      s.value('kicker').toUpperCase(),
      Rect.fromLTRB(card.left + 56, card.top + cardH * 0.08, card.right - 56,
          card.top + cardH * 0.21),
      font: SceneFont.label,
      color: on,
      max: 44,
      p: s.out(0.4),
      field: 'kicker',
    );
    s.text(
      s.value('year'),
      Rect.fromLTRB(card.left + 40, card.top + cardH * 0.21, card.right - 40,
          card.top + cardH * 0.72),
      color: accent,
      max: 440,
      stretch: s.stacked ? 1.48 : 1.12,
      enter: TextEnter.stretch,
      p: s.spring(0.45, 0.95),
      field: 'year',
    );
  });

  final bandH = cardH * 0.16;
  final bandC = Offset(s.w / 2, card.top + cardH * 0.81);
  final slide = s.out(0.68, 0.85);
  if (slide > 0 && s.value('title').isNotEmpty) {
    s.rotated(bandC, -5.5, () {
      final band = Rect.fromLTRB(
        -s.w * 0.3 - s.w * 1.7 * (1 - slide),
        bandC.dy - bandH / 2,
        s.w * 1.3 - s.w * 1.7 * (1 - slide),
        bandC.dy + bandH / 2,
      );
      final bandColor = readable(cardFill, [p.b, p.a, p.c]);
      s.canvas.drawRect(band, s.fill(bandColor));
      s.canvas.drawRect(band, s.stroke(p.ink, 4));
      s.canvas.save();
      s.canvas.clipRect(band);
      s.marquee(
        s.value('title').toUpperCase(),
        band.top + bandH * 0.1,
        bandH * 0.8,
        onColor(bandColor),
        speed: 175,
        left: -s.w * 0.3,
        right: s.w * 1.3,
      );
      s.canvas.restore();
      s.mark('title', Rect.fromLTRB(0, band.top, s.w, band.bottom));
    });
  }

  s.pill(
    s.value('name'),
    Rect.fromLTRB(
        s.w * 0.08, card.bottom + 34, s.w * 0.92, card.bottom + 34 + m * 0.12),
    color: p.ink,
    max: 52,
    p: s.spring(1.05),
    field: 'name',
  );
}

/// One huge counting number framed by live audio waveforms.
void paintBigNumber(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.wrappedBar('LISTENING TIME', 'WRAPPED', s.ink);

  final grow = s.out(0.05, 0.9);
  final waveH = s.h * (s.stacked ? 0.11 : 0.11);
  final waveColor = readable(p.bg, [p.a, p.b, s.ink]).withValues(alpha: 0.85);
  s.waveform(
    Rect.fromLTWH(s.w * 0.06, s.h * (s.stacked ? 0.11 : 0.11), s.w * 0.88, waveH),
    waveColor,
    bars: s.stacked ? 26 : 42,
    seed: 1.2,
    grow: grow,
  );
  s.waveform(
    Rect.fromLTWH(s.w * 0.06, s.h - waveH - s.h * 0.05, s.w * 0.88, waveH),
    readable(p.bg, [p.b, p.a, s.ink]).withValues(alpha: 0.75),
    bars: s.stacked ? 26 : 42,
    seed: 3.7,
    grow: grow,
  );

  final l = s.w * (s.stacked ? 0.07 : 0.12);
  final r = s.w - l;
  final top = s.h * (s.stacked ? 0.25 : 0.23);
  final bottom = s.h * (s.stacked ? 0.81 : 0.82);
  Rect row(double a, double b) =>
      Rect.fromLTRB(l, top + (bottom - top) * a, r, top + (bottom - top) * b);

  s.text(
    s.value('kicker'),
    row(0, 0.15),
    font: SceneFont.label,
    color: s.ink,
    max: 58,
    lines: 2,
    p: s.out(0.15),
    field: 'kicker',
  );
  s.number(
    'number',
    row(0.17, 0.62),
    color: readable(p.bg, [p.a, s.ink]),
    stretch: s.stacked ? 1.62 : 1.22,
    delay: 0.45,
    length: 1.9,
  );
  s.text(
    s.value('unit').toUpperCase(),
    row(0.64, 0.78),
    color: s.ink,
    max: 112,
    p: s.out(0.75),
    field: 'unit',
  );
  s.pill(
    s.value('note'),
    row(0.82, 1.0),
    color: readable(p.bg, [p.b, p.c, p.ink]),
    max: 44,
    p: s.spring(1.45),
    field: 'note',
    lines: 2,
  );
}

/// Top song: editorial vinyl sleeve with spinning record sliding out.
void paintTopSong(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.07));
  s.ribbon([p.a.withValues(alpha: 0.3), p.b.withValues(alpha: 0.22)],
      yFrac: 0.36, thickness: 90, amp: 80, layers: 2, angle: -8);
  s.wrappedBar('TOP SONG', '#01', s.ink);

  final art = s.stacked ? s.w * 0.58 : s.h * 0.56;
  final square = !s.stacked && s.w <= s.h * 1.2;
  final c = s.stacked
      ? Offset(s.w * 0.42, s.h * 0.39)
      : Offset(s.w * (square ? 0.34 : 0.25), s.h * (square ? 0.38 : 0.52));
  final side = s.w > s.h * 1.2 || s.stacked ? art : s.w * 0.44;

  final slide = s.out(0.7, 1.05);
  final discR = side * 0.46;
  final disc = c + Offset(side * (0.08 + 0.36 * slide), 0);
  if (s.t > 0.35) {
    s.rotated(disc, s.t * 115, () => _record(s, disc, discR));
  }
  final pop = s.spring(0.22);
  s.scaled(c, pop, pop, () {
    final sleeve = Rect.fromCenter(center: c, width: side, height: side);
    s.offsetCard(
      sleeve,
      fillColor: p.ink,
      borderColor: p.ink,
      shadowColor: p.a,
      radius: 14,
      borderWidth: 5,
      shadow: const Offset(-14, 14),
    );
    s.photo('picture', sleeve.deflate(5), radius: 10);
  });

  final Rect column;
  final double alignX;
  if (s.stacked) {
    column = s.box(0.07, 0.61, 0.93, 0.93);
    alignX = 0;
  } else if (square) {
    column = s.box(0.06, 0.65, 0.94, 0.95);
    alignX = 0;
  } else {
    column = s.box(0.57, 0.2, 0.95, 0.84);
    alignX = -1;
  }
  Rect row(double a, double b) => Rect.fromLTRB(
      column.left,
      column.top + column.height * a,
      column.right,
      column.top + column.height * b);

  if (s.stacked || square) {
    s.pill(s.value('kicker').toUpperCase(),
        s.box(0.06, s.stacked ? 0.11 : 0.08, 0.94, s.stacked ? 0.17 : 0.16),
        color: p.a, max: 46, p: s.spring(0.1), field: 'kicker');
  } else {
    s.pill(s.value('kicker').toUpperCase(), row(0, 0.16),
        color: p.a, max: 40, alignX: -1, p: s.spring(0.1), field: 'kicker');
  }
  final from = s.stacked || square ? 0.0 : 0.2;
  s.text(
    s.value('title'),
    row(from, 0.5),
    color: s.ink,
    max: s.stacked ? 148 : 124,
    lines: 2,
    alignX: alignX,
    p: s.out(0.65),
    field: 'title',
  );
  s.text(
    s.value('artist'),
    row(0.52, 0.68),
    font: SceneFont.label,
    color: readable(p.bg, [p.a, p.b, s.ink]),
    max: 58,
    alignX: alignX,
    p: s.out(0.85),
    field: 'artist',
  );
  _statPill(s, row(0.74, 0.98), alignX: alignX, delay: 1.25);
}

/// Top artist: kinetic name wall, crisp editorial portrait with registration
/// marks, and a bold angled name band.
void paintTopArtist(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final name = s.value('name');
  final rows = s.stacked ? 10 : 6;
  final rowH = s.h / rows;
  for (var i = 0; i < rows; i++) {
    s.marquee(
      name.toUpperCase(),
      i * rowH,
      rowH,
      s.ink.withValues(alpha: 0.075),
      speed: i.isEven ? 95 : -95,
    );
  }
  s.wrappedBar('TOP ARTIST', '#01', s.ink);

  final r = math.min(s.w * 0.39, s.h * 0.29);
  final c = Offset(s.w / 2, s.h * (s.stacked ? 0.43 : 0.46));
  final pop = s.spring(0.2, 1);
  s.scaled(c, pop, pop, () {
    final frame = Rect.fromCenter(center: c, width: r * 2.15, height: r * 2.15);
    s.cropMarks(frame, readable(p.bg, [p.a, p.b, s.ink]), len: 30, strokeWidth: 5);
    s.canvas.drawCircle(c + const Offset(14, 14), r, s.fill(p.a));
    s.canvas.drawCircle(c, r + 6, s.fill(p.ink));
    s.photo('picture', Rect.fromCircle(center: c, radius: r),
        clip: Path()..addOval(Rect.fromCircle(center: c, radius: r)));
  });

  s.pill(
    s.value('kicker').toUpperCase(),
    s.box(0.06, s.stacked ? 0.1 : 0.08, 0.94, s.stacked ? 0.17 : 0.17),
    color: p.ink,
    max: 44,
    p: s.spring(0.1),
    field: 'kicker',
  );

  final bandH = math.min(s.h * (s.stacked ? 0.12 : 0.18), 220.0);
  final bandC = Offset(s.w / 2, s.h * (s.stacked ? 0.7 : 0.76));
  final slide = s.out(0.68, 0.8);
  s.rotated(bandC, -3.5, () {
    final band = Rect.fromLTRB(
      -80 + s.w * 1.3 * (1 - slide),
      bandC.dy - bandH / 2,
      s.w + 80 + s.w * 1.3 * (1 - slide),
      bandC.dy + bandH / 2,
    );
    if (slide > 0) {
      s.canvas.drawRect(band.shift(const Offset(0, 12)), s.fill(p.ink));
      s.canvas.drawRect(band, s.fill(p.a));
      s.canvas.drawRect(band, s.stroke(p.ink, 4));
    }
    s.text(
      name,
      Rect.fromLTRB(
          s.w * 0.07, band.top + bandH * 0.1, s.w * 0.93, band.bottom - bandH * 0.1),
      color: onColor(p.a),
      max: 184,
      enter: TextEnter.stretch,
      p: s.spring(0.92),
      field: 'name',
    );
  });
  _statPill(
    s,
    s.box(0.06, s.stacked ? 0.82 : 0.87, 0.94, s.stacked ? 0.91 : 0.97),
    alignX: 0,
    delay: 1.45,
  );
}

/// Top five songs: stark editorial leaderboard with #1 highlighted.
void paintTopFive(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.06));
  s.wrappedBar('TOP SONGS', '01 — 05', s.ink);

  final area = s.stacked
      ? s.box(0.06, 0.1, 0.94, 0.95)
      : s.box(0.06, 0.1, 0.94, 0.95);
  final titleH = area.height * (s.stacked ? 0.14 : 0.17);
  s.text(
    s.value('title'),
    Rect.fromLTWH(area.left, area.top, area.width, titleH),
    color: s.ink,
    max: 124,
    lines: 2,
    alignX: -1,
    p: s.out(0.1),
    field: 'title',
  );

  final listTop = area.top + titleH + area.height * 0.025;
  final gap = area.height * 0.018;
  final rowH = (area.bottom - listTop - gap * 4) / 5;
  for (var i = 0; i < 5; i++) {
    final n = i + 1;
    final slide = s.out(0.32 + (4 - i) * 0.28, 0.78);
    if (slide <= 0) continue;
    final first = i == 0;
    final cardBg = first ? p.a : mixColor(p.bg, p.ink, 0.08);
    final on = first ? onColor(p.a) : s.ink;
    final r = Rect.fromLTWH(
      area.left + s.w * (1 - slide),
      listTop + i * (rowH + gap),
      area.width,
      rowH,
    );
    final pulse = first ? 1 + 0.015 * math.sin(math.max(0, s.t - 2.3) * 5) : 1.0;
    s.scaled(r.center, pulse, pulse, () {
      if (first) {
        s.offsetCard(
          r,
          fillColor: cardBg,
          borderColor: p.ink,
          shadowColor: p.b,
          radius: 16,
          borderWidth: 4,
          shadow: const Offset(10, 10),
        );
      } else {
        s.roundRect(r, 14, cardBg);
        s.canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(14)),
          s.stroke(s.ink.withValues(alpha: 0.18), 2),
        );
      }
      final pad = rowH * 0.13;
      final art = rowH - pad * 2;
      final numberW = art * 0.85;
      s.text(
        '0$n',
        Rect.fromLTWH(r.left + pad, r.top + pad, numberW, art),
        color: first ? on : readable(cardBg, [p.a, p.b, s.ink]),
        max: 96,
        enter: TextEnter.none,
      );
      s.photo(
        'picture$n',
        Rect.fromLTWH(r.left + pad * 2 + numberW, r.top + pad, art, art),
        radius: art * 0.12,
      );
      final textL = r.left + pad * 3.8 + numberW + art;
      final sub = s.value('sub$n');
      final mid = sub.isEmpty ? r.bottom - pad : r.top + rowH * 0.56;
      s.text(
        s.value('title$n'),
        Rect.fromLTRB(textL, r.top + pad, r.right - pad * 2, mid),
        color: on,
        max: 62,
        alignX: -1,
        alignY: sub.isEmpty ? 0 : 1,
        enter: TextEnter.none,
        field: 'title$n',
      );
      s.text(
        sub,
        Rect.fromLTRB(
            textL, r.top + rowH * 0.58, r.right - pad * 2, r.bottom - pad),
        font: SceneFont.label,
        color: on.withValues(alpha: 0.72),
        max: 40,
        alignX: -1,
        alignY: -1,
        enter: TextEnter.none,
        field: 'sub$n',
      );
    });
  }
}

/// Top artist sprint: five horizontal bars racing across an editorial grid.
void paintRace(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.wrappedBar('TOP ARTISTS', 'SPRINT', s.ink);

  final area = s.box(0.07, 0.1, 0.93, 0.94);
  final titleH = area.height * 0.15;
  s.text(
    s.value('title'),
    Rect.fromLTWH(area.left, area.top, area.width, titleH),
    color: s.ink,
    max: 114,
    lines: 2,
    alignX: -1,
    p: s.out(0.1),
    field: 'title',
  );

  final numbers = [
    for (var i = 1; i <= 5; i++) SceneNumber.parse(s.value('number$i')),
  ];
  final most =
      numbers.fold(0.0, (m, n) => math.max(m, n == null ? 0 : n.value.abs()));
  final colors = [p.a, p.b, p.c, mixColor(p.bg, p.ink, 0.8), p.a];
  final listTop = area.top + titleH + area.height * 0.03;
  final rowH = (area.bottom - listTop) / 5;
  final unit = s.value('unit');

  for (var i = 0; i < 5; i++) {
    final n = i + 1;
    final enter = s.out(0.22 + i * 0.1);
    if (enter <= 0) continue;
    final grow = s.ease(0.48 + i * 0.08, 1.85);
    final number = numbers[i];
    final share = number == null || most == 0 ? 0.0 : number.value.abs() / most;
    final top = listTop + i * rowH;
    s.text(
      '#${i + 1}  ${s.value('name$n')}',
      Rect.fromLTWH(area.left, top, area.width * 0.9, rowH * 0.36),
      color: s.ink,
      max: 56,
      alignX: -1,
      alignY: 1,
      p: enter,
      field: 'name$n',
    );
    final barTop = top + rowH * 0.42;
    final barH = rowH * 0.42;
    final track = Rect.fromLTWH(area.left, barTop, area.width, barH);
    s.roundRect(track, 12, s.ink.withValues(alpha: 0.08));

    final least = barH;
    final length = (least + (area.width - least) * share * grow) * enter;
    final bar = Rect.fromLTWH(area.left, barTop, length, barH);
    s.roundRect(bar, 12, colors[i]);
    if (i == 0) {
      s.canvas.drawRRect(
        RRect.fromRectAndRadius(bar, const Radius.circular(12)),
        s.stroke(p.ink, 3),
      );
    }

    final shown = number == null
        ? s.value('number$n')
        : number.format(s.locale, number.value * grow);
    final label = unit.isEmpty ? shown : '$shown $unit';
    final size = math.min(46.0, barH * 0.54);
    final tp = sceneText(label, SceneFont.heavy, size, onColor(colors[i]));
    if (tp.width + barH <= length) {
      tp.paint(
        s.canvas,
        Offset(bar.right - tp.width - barH * 0.38, bar.center.dy - tp.height / 2),
      );
    } else {
      final outside = sceneText(label, SceneFont.heavy, size, s.ink);
      outside.paint(
        s.canvas,
        Offset(bar.right + 18, bar.center.dy - outside.height / 2),
      );
    }
    s.mark('number$n', bar);
  }
}

/// Top genres: bold stacked editorial strata rising up with crisp rank tags.
void paintGenres(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.wrappedBar('TOP GENRES', '01 — 05', s.ink);

  final top = s.h * (s.stacked ? 0.25 : 0.25);
  s.text(
    s.value('title'),
    s.box(0.06, s.stacked ? 0.1 : 0.1, 0.94, s.stacked ? 0.22 : 0.22),
    color: s.ink,
    max: 118,
    lines: 2,
    alignX: -1,
    p: s.out(0.1),
    field: 'title',
  );

  const weights = [1.45, 1.18, 1.0, 0.88, 0.84];
  final total = weights.reduce((a, b) => a + b);
  final colors = [
    p.a,
    p.b,
    p.c,
    mixColor(p.bg, p.ink, 0.88),
    mixColor(p.bg, p.a, 0.45),
  ];
  var y = top;
  for (var i = 0; i < 5; i++) {
    final height = (s.h - top) * weights[i] / total;
    final rise = s.spring(0.28 + i * 0.15, 1.0);
    final at = y + (s.h + 120 - y) * (1 - rise);
    if (rise > 0) {
      final band = Rect.fromLTRB(0, at, s.w, s.h + 20);
      s.canvas.drawRect(band, s.fill(colors[i]));
      s.canvas.drawLine(
          Offset(0, at), Offset(s.w, at), s.stroke(p.ink, 4));
      final on = onColor(colors[i]);
      final rankW = s.w * 0.16;
      s.text(
        '0${i + 1}',
        Rect.fromLTRB(s.w * 0.06, at + height * 0.18, s.w * 0.06 + rankW,
            at + height * 0.84),
        font: SceneFont.label,
        color: on.withValues(alpha: 0.72),
        max: 56,
        alignX: -1,
        enter: TextEnter.none,
      );
      s.text(
        s.value('name${i + 1}'),
        Rect.fromLTRB(s.w * 0.06 + rankW, at + height * 0.14, s.w * 0.94,
            at + height * 0.88),
        color: on,
        max: i == 0 ? 176 : 140,
        alignX: -1,
        enter: TextEnter.none,
        field: 'name${i + 1}',
      );
    }
    y += height;
  }
}

/// Listening age: 2025 Wrapped signature era dial + bold editorial stamp card.
void paintAge(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.wrappedBar('LISTENING AGE', 'ERA', s.ink);

  final c = Offset(s.w / 2, s.h * (s.stacked ? 0.49 : 0.51));
  final r = math.min(s.w * 0.42, s.h * 0.3);
  final pop = s.spring(0.18, 1);

  final ringPaint = s.stroke(s.ink.withValues(alpha: 0.22), 3);
  s.canvas.drawCircle(c, r * 1.24 * pop, ringPaint);
  const ticks = 24;
  for (var i = 0; i < ticks; i++) {
    final a = i / ticks * math.pi * 2 + s.t * 0.25;
    final p0 = c + Offset(math.cos(a), math.sin(a)) * (r * 1.14 * pop);
    final p1 = c + Offset(math.cos(a), math.sin(a)) * (r * (i.isEven ? 1.3 : 1.22) * pop);
    s.canvas.drawLine(p0, p1, s.stroke(i.isEven ? p.a : s.ink.withValues(alpha: 0.35), i.isEven ? 5 : 2.5));
  }

  final card = Rect.fromCenter(center: c, width: r * 1.85, height: r * 1.65);
  s.scaled(c, pop, pop, () {
    s.offsetCard(
      card,
      fillColor: p.ink,
      borderColor: p.a,
      shadowColor: p.b,
      radius: 28,
      borderWidth: 6,
      shadow: const Offset(16, 16),
    );
  });

  final n = SceneNumber.parse(s.value('number'));
  s.number(
    'number',
    card.deflate(r * 0.16),
    color: readable(p.ink, [p.a, p.b, p.bg]),
    max: 500,
    stretch: 1.18,
    delay: 0.55,
    length: 2.1,
    from: n == null ? 0 : math.max(0, n.value - 40),
  );
  s.pill(
    s.value('kicker').toUpperCase(),
    s.box(0.06, s.stacked ? 0.11 : 0.08, 0.94, s.stacked ? 0.18 : 0.18),
    color: p.ink,
    max: 48,
    p: s.spring(0.1),
    field: 'kicker',
  );
  s.pill(
    s.value('note'),
    s.box(0.06, s.stacked ? 0.8 : 0.85, 0.94, s.stacked ? 0.9 : 0.97),
    color: readable(p.bg, [p.c, p.b, p.a]),
    max: 48,
    lines: 2,
    p: s.spring(1.7),
    field: 'note',
  );
}

/// Top fan percentile: kinetic dot matrix converging on your bold badge.
void paintFan(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  const step = 88.0;
  final c = Offset(s.w / 2, s.h * (s.stacked ? 0.5 : 0.52));
  final grow = s.spring(0.95, 1.15);
  final r = math.min(s.w * 0.4, s.h * (s.stacked ? 0.29 : 0.38)) * grow;
  final dim = s.ink.withValues(alpha: 0.2);
  final cols = (s.w / step).ceil() + 1;
  final rows = (s.h / step).ceil() + 1;
  for (var i = -cols ~/ 2 - 1; i <= cols ~/ 2 + 1; i++) {
    for (var j = -rows ~/ 2 - 1; j <= rows ~/ 2 + 1; j++) {
      if (i == 0 && j == 0) continue;
      var v = Offset(i * step, j * step);
      final d = v.distance;
      final arrive = s.out(d * 0.00055, 0.55);
      if (arrive <= 0) continue;
      v = v * (math.sqrt(d * d + r * r * 1.18) / d);
      final wobble = 1 + 0.2 * math.sin(s.t * 3 - d * 0.012);
      s.canvas.drawCircle(c + v, step * 0.18 * arrive * wobble, s.fill(dim));
    }
  }
  s.wrappedBar('SUPERFAN', 'TOP %', s.ink);
  if (s.t < 0.95) {
    final blink = 1 + 0.28 * math.sin(s.t * 12);
    s.canvas.drawCircle(c, step * 0.24 * blink * s.out(0), s.fill(p.a));
    return;
  }
  final rad = math.max(r, step * 0.22);
  s.canvas.drawCircle(c + const Offset(14, 14), rad, s.fill(p.b));
  s.canvas.drawCircle(c, rad, s.fill(p.a));
  s.canvas.drawCircle(c, rad, s.stroke(p.ink, 6));
  final on = onColor(p.a);
  Rect row(double a, double b, double width) => Rect.fromLTRB(
      c.dx - r * width,
      c.dy - r + 2 * r * a,
      c.dx + r * width,
      c.dy - r + 2 * r * b);
  if (grow < 0.5) return;
  s.text(
    s.value('kicker').toUpperCase(),
    row(0.14, 0.31, 0.64),
    font: SceneFont.label,
    color: on,
    max: 48,
    lines: 2,
    p: s.out(1.3),
    field: 'kicker',
  );
  s.number(
    'number',
    row(0.31, 0.69, 0.84),
    color: on,
    stretch: 1.18,
    delay: 1.3,
    length: 1.4,
    suffix: s.value('unit'),
  );
  s.text(
    s.value('note'),
    row(0.7, 0.87, 0.62),
    font: SceneFont.label,
    color: on,
    max: 46,
    lines: 2,
    p: s.out(1.8),
    field: 'note',
  );
}

/// Twelve monthly bars with editorial grid lines and peak-month highlight.
void paintMonths(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.wrappedBar('YEAR IN REVIEW', 'JAN — DEC', s.ink);

  final area = s.box(0.06, 0.1, 0.94, 0.94);
  s.text(
    s.value('title'),
    Rect.fromLTWH(area.left, area.top, area.width, area.height * 0.16),
    color: s.ink,
    max: 114,
    lines: 2,
    alignX: -1,
    p: s.out(0.1),
    field: 'title',
  );
  s.pill(
    s.value('note'),
    Rect.fromLTWH(area.left, area.top + area.height * 0.17, area.width,
        area.height * 0.095),
    color: p.a,
    max: 44,
    alignX: -1,
    p: s.spring(1.85),
    field: 'note',
  );

  final numbers = [
    for (var i = 1; i <= 12; i++)
      math.max(0.0, SceneNumber.parse(s.value('m$i'))?.value ?? 0.0),
  ];
  final most = numbers.reduce(math.max);
  final chart = Rect.fromLTRB(area.left, area.top + area.height * 0.31,
      area.right, area.bottom - area.height * 0.065);

  for (var g = 0; g <= 4; g++) {
    final gy = chart.top + chart.height * g / 4;
    s.canvas.drawLine(
      Offset(chart.left, gy),
      Offset(chart.right, gy),
      s.stroke(s.ink.withValues(alpha: g == 4 ? 0.35 : 0.1), 2),
    );
  }

  final step = chart.width / 12;
  for (var i = 0; i < 12; i++) {
    final rise = s.spring(0.36 + i * 0.075, 0.88);
    final share = most == 0 ? 0.0 : numbers[i] / most;
    final top = share == 1 && most > 0;
    final height =
        (chart.height * share * rise).clamp(step * 0.18, chart.height * 1.05);
    final r = Rect.fromLTRB(
      chart.left + i * step + step * 0.12,
      chart.bottom - height,
      chart.left + (i + 1) * step - step * 0.12,
      chart.bottom,
    );
    if (rise > 0) {
      final col = top && s.t > 1.7 ? p.a : mixColor(p.bg, p.ink, 0.25);
      s.roundRect(r, 8, col);
      if (top && s.t > 1.7) {
        s.canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(8)),
          s.stroke(p.ink, 3),
        );
        s.canvas.drawCircle(
          Offset(r.center.dx, r.top - 20),
          10,
          s.fill(p.b),
        );
      }
    }
    s.mark('m${i + 1}', r);
    s.text(
      _monthLetter(s.locale, i),
      Rect.fromLTRB(r.left - 6, chart.bottom + 10, r.right + 6, area.bottom),
      font: SceneFont.label,
      color: top && s.t > 1.7 ? readable(p.bg, [p.a, s.ink]) : s.ink,
      max: 36,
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

/// Zine photo collage: three crisp bordered snapshots taped onto the page.
void paintPhotos(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.ribbon([p.a.withValues(alpha: 0.35), p.b.withValues(alpha: 0.3)],
      yFrac: 0.62, thickness: 95, amp: 90, layers: 2, angle: 12);
  s.wrappedBar('SNAPSHOTS', 'WRAPPED', s.ink);

  s.text(
    s.value('title'),
    s.box(0.06, s.stacked ? 0.1 : 0.09, 0.94, s.stacked ? 0.2 : 0.21),
    color: s.ink,
    max: 118,
    lines: 2,
    alignX: -1,
    p: s.out(0.1),
    field: 'title',
  );

  final wide = s.w > s.h * 1.2;
  final size = wide
      ? math.min(s.w * 0.26, s.h * 0.56)
      : math.min(s.w * 0.5, s.h * 0.29);
  final spots = wide
      ? const [(0.2, 0.61, -6.0), (0.5, 0.58, 2.5), (0.8, 0.62, 7.0)]
      : const [(0.32, 0.4, -7.0), (0.67, 0.59, 6.0), (0.36, 0.8, -3.5)];
  for (var i = 0; i < 3; i++) {
    final drop = s.spring(0.36 + i * 0.46, 0.85);
    if (drop <= 0) continue;
    final (fx, fy, deg) = spots[i];
    final c = Offset(s.w * fx, s.h * fy + math.sin(s.t * 1.2 + i) * 5);
    final zoom = 1.75 - 0.75 * drop;
    s.rotated(c, deg * (2 - drop), () {
      s.scaled(c, zoom, zoom, () {
        final frame =
            Rect.fromCenter(center: c, width: size, height: size * 1.18);
        s.offsetCard(
          frame,
          fillColor: const Color(0xFFF6F3EC),
          borderColor: const Color(0xFF101010),
          shadowColor: const Color(0x88000000),
          radius: 10,
          borderWidth: 4,
          shadow: const Offset(12, 12),
        );
        final tape = Rect.fromCenter(
          center: Offset(frame.center.dx, frame.top),
          width: size * 0.34,
          height: 26,
        );
        s.canvas.drawRect(tape, s.fill((i.isEven ? p.a : p.b).withValues(alpha: 0.9)));
        final pad = size * 0.055;
        final photo = Rect.fromLTWH(
            frame.left + pad, frame.top + pad, size - pad * 2, size - pad * 2);
        s.photo('picture${i + 1}', photo, radius: 4);
        s.text(
          s.value('sub${i + 1}'),
          Rect.fromLTRB(photo.left, photo.bottom + 6, photo.right,
              frame.bottom - 8),
          font: SceneFont.label,
          color: const Color(0xFF121212),
          max: 40,
          enter: TextEnter.none,
          field: 'sub${i + 1}',
        );
      });
    });
  }
}

/// Collectible Wrapped personality card that flips over.
void paintPersonality(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.ribbon([p.a, p.b], yFrac: 0.52, thickness: 100, amp: 95, layers: 2, angle: -18);
  s.wrappedBar('PERSONALITY', 'CARD', s.ink);

  s.pill(
    s.value('kicker').toUpperCase(),
    s.box(0.06, s.stacked ? 0.1 : 0.09, 0.94, s.stacked ? 0.165 : 0.17),
    color: p.a,
    max: 46,
    p: s.spring(0.1),
    field: 'kicker',
  );

  final wide = s.w > s.h * 1.2;
  final top = s.h * (s.stacked ? 0.19 : 0.2);
  final bottom = s.h * (s.stacked ? 0.92 : 0.95);
  final cardW = wide ? s.w * 0.74 : s.w * 0.82;
  final card = Rect.fromCenter(
    center: Offset(s.w / 2, (top + bottom) / 2),
    width: cardW,
    height: bottom - top,
  );
  final enter = s.spring(0.2);
  final flip = s.ease(0.92, 0.68);
  final turn = math.cos(flip * math.pi);
  if (enter <= 0) return;
  s.scaled(card.center, enter * math.max(0.01, turn.abs()), enter, () {
    if (turn > 0) {
      s.offsetCard(
        card,
        fillColor: p.b,
        borderColor: p.ink,
        shadowColor: p.ink,
        radius: 28,
        borderWidth: 6,
        shadow: const Offset(16, 16),
      );
      s.cropMarks(card.deflate(32), onColor(p.b).withValues(alpha: 0.45),
          len: 28, strokeWidth: 4);
      final r = math.min(card.width, card.height) * 0.26;
      s.canvas.drawCircle(card.center, r, s.fill(p.a));
      s.canvas.drawCircle(card.center, r, s.stroke(p.ink, 5));
      s.canvas.drawCircle(card.center, r * 0.36, s.fill(p.ink));
      return;
    }
    s.offsetCard(
      card,
      fillColor: p.ink,
      borderColor: p.a,
      shadowColor: p.b,
      radius: 28,
      borderWidth: 6,
      shadow: const Offset(16, 16),
    );
    final on = onColor(p.ink);
    final Rect art;
    final Rect copy;
    if (wide) {
      final side = card.height * 0.66;
      art = Rect.fromCenter(
          center: Offset(card.left + side * 0.72, card.center.dy),
          width: side,
          height: side);
      copy = Rect.fromLTRB(art.right + 56, card.top + card.height * 0.14,
          card.right - 56, card.bottom - card.height * 0.14);
    } else {
      final side = math.min(card.width * 0.72, card.height * 0.46);
      art = Rect.fromCenter(
          center:
              Offset(card.center.dx, card.top + card.height * 0.08 + side / 2),
          width: side,
          height: side);
      copy = Rect.fromLTRB(card.left + 54, art.bottom + card.height * 0.04,
          card.right - 54, card.bottom - card.height * 0.05);
    }
    s.photo('picture', art, radius: 18);
    s.canvas.drawRRect(
      RRect.fromRectAndRadius(art, const Radius.circular(18)),
      s.stroke(p.a, 4),
    );
    final alignX = wide ? -1.0 : 0.0;
    s.text(
      s.value('title'),
      Rect.fromLTRB(
          copy.left, copy.top, copy.right, copy.top + copy.height * 0.46),
      color: readable(p.ink, [p.a, p.b, on]),
      max: 124,
      lines: 2,
      alignX: alignX,
      alignY: wide ? 1 : 0,
      p: s.out(1.45),
      field: 'title',
    );
    s.text(
      s.value('note'),
      Rect.fromLTRB(
          copy.left, copy.top + copy.height * 0.52, copy.right, copy.bottom),
      font: SceneFont.label,
      color: on,
      max: 48,
      lines: 5,
      alignX: alignX,
      alignY: wide ? -1 : 0,
      p: s.out(1.75),
      field: 'note',
    );
  });
}

/// The iconic Wrapped sharecard: everything at once in a crisp editorial grid.
void paintSummary(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final wide = s.w > s.h * 1.2;
  final square = !wide && !s.stacked;
  final artArea = wide
      ? Rect.fromLTRB(0, 0, s.w * 0.4, s.h)
      : Rect.fromLTRB(0, 0, s.w, s.h * (square ? 0.36 : 0.4));

  s.canvas.save();
  s.canvas.clipRect(artArea);
  s.canvas.drawRect(artArea, s.fill(p.ink));
  s.ribbon(
    [p.a, p.b, p.c],
    yFrac: wide ? 0.5 : 0.22,
    thickness: 86,
    amp: 70,
    speed: 0.7,
    angle: -16,
  );
  s.canvas.restore();
  s.canvas.drawLine(
    wide ? Offset(artArea.right, 0) : Offset(0, artArea.bottom),
    wide ? Offset(artArea.right, s.h) : Offset(s.w, artArea.bottom),
    s.stroke(p.ink, 5),
  );

  final side = wide
      ? math.min(artArea.width * 0.68, s.h * 0.58)
      : artArea.height * 0.7;
  final pop = s.spring(0.15);
  s.scaled(artArea.center, pop, pop, () {
    final pic = Rect.fromCenter(center: artArea.center, width: side, height: side);
    s.offsetCard(
      pic,
      fillColor: p.bg,
      borderColor: onColor(p.ink),
      shadowColor: p.a,
      radius: 16,
      borderWidth: 5,
      shadow: const Offset(12, 12),
    );
    s.photo('picture', pic.deflate(5), radius: 12);
  });

  final area = wide
      ? s.box(0.44, 0.08, 0.95, 0.89)
      : Rect.fromLTRB(
          s.w * 0.07, artArea.bottom + s.h * 0.025, s.w * 0.93, s.h * 0.91);
  final colW = area.width * 0.47;
  final colB = area.left + area.width * 0.53;
  final lists = area.height * (wide ? 0.65 : 0.62);
  final headH = lists * 0.16;
  final rowH = (lists - headH) / 5;

  void column(double left, String head, String prefix, double delay) {
    s.text(
      s.value(head).toUpperCase(),
      Rect.fromLTWH(left, area.top, colW, headH * 0.8),
      font: SceneFont.label,
      color: readable(p.bg, [p.a, p.b, s.ink]),
      max: 36,
      alignX: -1,
      p: s.out(delay),
      field: head,
    );
    for (var i = 1; i <= 5; i++) {
      final val = s.value('$prefix$i');
      s.text(
        val.isEmpty ? '' : '$i  $val',
        Rect.fromLTWH(
            left, area.top + headH + (i - 1) * rowH, colW, rowH * 0.86),
        color: s.ink,
        max: 44,
        alignX: -1,
        p: s.out(delay + i * 0.085),
        field: '$prefix$i',
      );
    }
  }

  column(area.left, 'titleA', 'a', 0.45);
  column(colB, 'titleB', 'b', 0.6);

  final dividerY = area.top + lists + area.height * 0.025;
  s.canvas.drawLine(
    Offset(area.left, dividerY),
    Offset(area.right, dividerY),
    s.stroke(s.ink.withValues(alpha: 0.25), 2.5),
  );

  final statTop = dividerY + area.height * 0.03;
  void stat(double left, String head, void Function(Rect) body, double delay) {
    final box = Rect.fromLTRB(left, statTop, left + colW, area.bottom);
    s.text(
      s.value(head).toUpperCase(),
      Rect.fromLTWH(left, statTop, colW, box.height * 0.28),
      font: SceneFont.label,
      color: s.ink.withValues(alpha: 0.72),
      max: 34,
      alignX: -1,
      p: s.out(delay),
      field: head,
    );
    body(Rect.fromLTRB(
        left, statTop + box.height * 0.32, left + colW, box.bottom));
  }

  final strong = readable(p.bg, [p.a, p.b, s.ink]);
  stat(
    area.left,
    'unit',
    (r) => s.number('number', r,
        color: strong,
        max: 112,
        alignX: -1,
        alignY: -1,
        delay: 1.15,
        length: 1.4,
        enter: TextEnter.rise),
    1.05,
  );
  stat(
    colB,
    'titleC',
    (r) => s.text(s.value('genre'), r,
        color: strong,
        max: 112,
        alignX: -1,
        alignY: -1,
        p: s.out(1.35),
        field: 'genre'),
    1.2,
  );

  final footY = s.h * 0.945;
  final fp = sceneText('WRAPPED 2026', SceneFont.heavy, 26, s.ink.withValues(alpha: 0.65));
  fp.paint(s.canvas, Offset(wide ? area.left : s.w * 0.07, footY));
}

/// The finale: kinetic ribbon sweep, bold headline, and crisp sign-off pill.
void paintOutro(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.07));
  s.ribbon([p.a, p.b, p.c], yFrac: 0.5, thickness: 110, amp: 120, angle: -12);
  s.confetti([p.a, p.b, p.c], count: 48);
  s.wrappedBar('WRAPPED', 'FINALE', s.ink);

  final r = s.stacked ? s.box(0.07, 0.29, 0.93, 0.6) : s.box(0.1, 0.22, 0.9, 0.66);
  s.text(
    s.value('title'),
    r,
    color: s.ink,
    max: 290,
    lines: 3,
    stretch: s.stacked ? 1.32 : 1.12,
    enter: TextEnter.stretch,
    p: s.spring(0.2, 1),
    field: 'title',
  );
  s.pill(
    s.value('note'),
    s.box(0.07, s.stacked ? 0.66 : 0.74, 0.93, s.stacked ? 0.75 : 0.88),
    color: p.a,
    max: 52,
    lines: 2,
    p: s.spring(0.85),
    field: 'note',
  );
}

// ── New Wrapped modules ───────────────────────────────────────────────────

/// Top album (Wrapped 2025): stacked vinyl sleeves + crisp jewel-case spotlight.
void paintTopAlbum(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.07));
  s.wrappedBar('TOP ALBUM', '#01', s.ink);

  final wide = s.w > s.h * 1.2;
  final side = wide ? s.h * 0.54 : math.min(s.w * 0.62, s.h * 0.36);
  final c = wide
      ? Offset(s.w * 0.27, s.h * 0.53)
      : Offset(s.w * 0.5, s.h * (s.stacked ? 0.41 : 0.42));

  final pop = s.spring(0.18);
  s.scaled(c, pop, pop, () {
    final back1 = Rect.fromCenter(center: c, width: side, height: side);
    s.rotated(c, -8 + math.sin(s.t * 1.2) * 1.5, () {
      s.roundRect(back1, 14, p.b);
      s.canvas.drawRRect(
          RRect.fromRectAndRadius(back1, const Radius.circular(14)),
          s.stroke(p.ink, 4));
    });
    s.rotated(c, 7 - math.sin(s.t * 1.1) * 1.5, () {
      s.roundRect(back1, 14, p.a);
      s.canvas.drawRRect(
          RRect.fromRectAndRadius(back1, const Radius.circular(14)),
          s.stroke(p.ink, 4));
    });
    final discShift = s.out(0.55, 0.95) * side * 0.26;
    final discC = c + Offset(0, -discShift);
    s.rotated(discC, s.t * 95, () => _record(s, discC, side * 0.44));
    s.offsetCard(
      back1,
      fillColor: p.ink,
      borderColor: p.ink,
      shadowColor: const Color(0x66000000),
      radius: 14,
      borderWidth: 5,
      shadow: const Offset(0, 16),
    );
    s.photo('picture', back1.deflate(5), radius: 10);
  });

  final Rect col;
  final double alignX;
  if (wide) {
    col = s.box(0.56, 0.22, 0.94, 0.85);
    alignX = -1;
  } else {
    col = s.box(0.07, s.stacked ? 0.64 : 0.66, 0.93, 0.94);
    alignX = 0;
  }
  Rect row(double a, double b) => Rect.fromLTRB(
      col.left, col.top + col.height * a, col.right, col.top + col.height * b);

  if (wide) {
    s.pill(s.value('kicker').toUpperCase(), row(0, 0.16),
        color: p.a, max: 40, alignX: -1, p: s.spring(0.1), field: 'kicker');
  } else {
    s.pill(s.value('kicker').toUpperCase(),
        s.box(0.06, s.stacked ? 0.1 : 0.08, 0.94, s.stacked ? 0.165 : 0.16),
        color: p.a, max: 44, p: s.spring(0.1), field: 'kicker');
  }
  s.text(
    s.value('title'),
    row(wide ? 0.2 : 0.0, 0.52),
    color: s.ink,
    max: wide ? 120 : 142,
    lines: 2,
    alignX: alignX,
    p: s.out(0.6),
    field: 'title',
  );
  s.text(
    s.value('artist'),
    row(0.54, 0.7),
    font: SceneFont.label,
    color: readable(p.bg, [p.a, p.b, s.ink]),
    max: 54,
    alignX: alignX,
    p: s.out(0.8),
    field: 'artist',
  );
  _statPill(s, row(0.75, 0.98), alignX: alignX, delay: 1.2);
}

/// Longest listening streak: animated calendar grid + giant day count.
void paintStreak(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.wrappedBar('STREAK', 'NON-STOP', s.ink);

  final cols = s.stacked ? 7 : 12;
  final rows = s.stacked ? 6 : 4;
  final gridBox = s.box(0.06, s.stacked ? 0.11 : 0.12, 0.94, s.stacked ? 0.34 : 0.36);
  final cw = gridBox.width / cols;
  final ch = gridBox.height / rows;
  final totalCells = cols * rows;
  final litCount = (totalCells * s.ease(0.15, 1.5)).round();
  for (var i = 0; i < totalCells; i++) {
    final cx = i % cols;
    final cy = i ~/ cols;
    final cell = Rect.fromLTWH(
      gridBox.left + cx * cw + 5,
      gridBox.top + cy * ch + 5,
      cw - 10,
      ch - 10,
    );
    final lit = i < litCount;
    s.roundRect(
      cell,
      8,
      lit ? (i == litCount - 1 ? p.b : p.a) : s.ink.withValues(alpha: 0.1),
    );
  }

  final card = s.box(0.07, s.stacked ? 0.38 : 0.4, 0.93, s.stacked ? 0.82 : 0.84);
  final pop = s.spring(0.25);
  s.scaled(card.center, pop, pop, () {
    s.offsetCard(
      card,
      fillColor: p.ink,
      borderColor: p.a,
      shadowColor: p.b,
      radius: 26,
      borderWidth: 5,
      shadow: const Offset(14, 14),
    );
  });
  final on = onColor(p.ink);
  Rect row(double a, double b) => Rect.fromLTRB(
      card.left + 44,
      card.top + card.height * a,
      card.right - 44,
      card.top + card.height * b);

  s.text(
    s.value('kicker').toUpperCase(),
    row(0.08, 0.24),
    font: SceneFont.label,
    color: on.withValues(alpha: 0.8),
    max: 44,
    p: s.out(0.35),
    field: 'kicker',
  );
  s.number(
    'number',
    row(0.24, 0.72),
    color: readable(p.ink, [p.a, p.b, on]),
    max: 420,
    stretch: 1.25,
    delay: 0.5,
    length: 1.6,
  );
  s.text(
    s.value('unit').toUpperCase(),
    row(0.73, 0.9),
    color: on,
    max: 76,
    p: s.out(0.9),
    field: 'unit',
  );

  s.pill(
    s.value('note'),
    s.box(0.07, s.stacked ? 0.85 : 0.87, 0.93, s.stacked ? 0.94 : 0.96),
    color: p.a,
    max: 44,
    lines: 2,
    p: s.spring(1.4),
    field: 'note',
  );
}

/// Listening club (Wrapped 2025): exclusive membership card over aura glow.
void paintClub(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.auraGlow(Offset(s.w * 0.22, s.h * 0.28), math.max(s.w, s.h) * 0.5, p.a, alpha: 0.55);
  s.auraGlow(Offset(s.w * 0.8, s.h * 0.75), math.max(s.w, s.h) * 0.48, p.b, alpha: 0.5);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.wrappedBar('CLUB PASS', 'MEMBER', s.ink);

  final wide = s.w > s.h * 1.2;
  final card = wide ? s.box(0.09, 0.14, 0.91, 0.9) : s.box(0.07, 0.13, 0.93, 0.92);
  final pop = s.spring(0.16);
  if (pop <= 0) return;

  s.scaled(card.center, pop, pop, () {
    s.offsetCard(
      card,
      fillColor: p.ink,
      borderColor: p.a,
      shadowColor: p.b,
      radius: 28,
      borderWidth: 5,
      shadow: const Offset(16, 16),
    );
    s.cropMarks(card.deflate(24), onColor(p.ink).withValues(alpha: 0.35),
        len: 20, strokeWidth: 3);
  });

  final on = onColor(p.ink);
  final accent = readable(p.ink, [p.a, p.b, on]);

  if (wide) {
    final side = card.height * 0.62;
    final art = Rect.fromCenter(
        center: Offset(card.left + side * 0.74, card.center.dy),
        width: side,
        height: side);
    s.photo('picture', art, clip: Path()..addOval(art));
    s.canvas.drawOval(art, s.stroke(accent, 5));
    final copy = Rect.fromLTRB(art.right + 50, card.top + 40, card.right - 48, card.bottom - 40);
    Rect row(double a, double b) => Rect.fromLTRB(
        copy.left, copy.top + copy.height * a, copy.right, copy.top + copy.height * b);
    s.text(s.value('kicker').toUpperCase(), row(0, 0.14),
        font: SceneFont.label, color: accent, max: 38, alignX: -1, p: s.out(0.35), field: 'kicker');
    s.text(s.value('title'), row(0.16, 0.5),
        color: on, max: 116, lines: 2, alignX: -1, p: s.out(0.55), field: 'title');
    s.pill(s.value('role'), row(0.52, 0.68),
        color: p.a, max: 36, alignX: -1, p: s.spring(0.85), field: 'role');
    s.text(s.value('note'), row(0.72, 0.98),
        font: SceneFont.label, color: on.withValues(alpha: 0.8), max: 42, lines: 3, alignX: -1, p: s.out(1.1), field: 'note');
  } else {
    final pad = card.width * 0.07;
    s.text(
      s.value('kicker').toUpperCase(),
      Rect.fromLTRB(card.left + pad, card.top + card.height * 0.05,
          card.right - pad, card.top + card.height * 0.13),
      font: SceneFont.label,
      color: accent,
      max: 40,
      p: s.out(0.3),
      field: 'kicker',
    );
    final side = math.min(card.width * 0.56, card.height * 0.34);
    final art = Rect.fromCenter(
      center: Offset(card.center.dx, card.top + card.height * 0.15 + side / 2),
      width: side,
      height: side,
    );
    s.photo('picture', art, clip: Path()..addOval(art));
    s.canvas.drawOval(art, s.stroke(accent, 5));
    final bodyTop = art.bottom + card.height * 0.03;
    final bodyH = card.bottom - bodyTop - card.height * 0.04;
    Rect row(double a, double b) => Rect.fromLTRB(
        card.left + pad, bodyTop + bodyH * a, card.right - pad, bodyTop + bodyH * b);
    s.text(s.value('title'), row(0, 0.38),
        color: on, max: 120, lines: 2, p: s.out(0.55), field: 'title');
    s.pill(s.value('role'), row(0.41, 0.6),
        color: p.a, max: 38, p: s.spring(0.85), field: 'role');
    s.text(s.value('note'), row(0.64, 1.0),
        font: SceneFont.label, color: on.withValues(alpha: 0.8), max: 44, lines: 3, p: s.out(1.1), field: 'note');
  }
}

/// Music evolution (Wrapped 2024): three kinetic phases across the year.
void paintEvolution(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.07));
  s.wrappedBar('EVOLUTION', '3 PHASES', s.ink);

  final area = s.box(0.06, 0.1, 0.94, 0.94);
  final titleH = area.height * (s.stacked ? 0.14 : 0.18);
  s.text(
    s.value('title'),
    Rect.fromLTWH(area.left, area.top, area.width, titleH),
    color: s.ink,
    max: 118,
    lines: 2,
    alignX: -1,
    p: s.out(0.1),
    field: 'title',
  );

  final content = Rect.fromLTRB(
      area.left, area.top + titleH + area.height * 0.03, area.right, area.bottom);
  final colors = [p.a, p.b, p.c];
  final wide = s.w > s.h * 1.2;

  if (wide) {
    final gap = content.width * 0.03;
    final colW = (content.width - gap * 2) / 3;
    for (var i = 0; i < 3; i++) {
      final n = i + 1;
      final pop = s.spring(0.32 + i * 0.4, 0.85);
      if (pop <= 0) continue;
      final card = Rect.fromLTWH(
          content.left + i * (colW + gap), content.top, colW, content.height);
      final bg = colors[i];
      final on = onColor(bg);
      s.scaled(card.center, pop, pop, () {
        s.offsetCard(
          card,
          fillColor: bg,
          borderColor: p.ink,
          shadowColor: p.ink,
          radius: 22,
          borderWidth: 5,
          shadow: const Offset(10, 10),
        );
        s.text(
          '0$n  ${s.value('s$n').toUpperCase()}',
          Rect.fromLTWH(card.left + 26, card.top + 26, card.width - 52, card.height * 0.18),
          font: SceneFont.label,
          color: on.withValues(alpha: 0.78),
          max: 40,
          alignX: -1,
          enter: TextEnter.none,
          field: 's$n',
        );
        s.text(
          s.value('m$n'),
          Rect.fromLTWH(card.left + 26, card.top + card.height * 0.28,
              card.width - 52, card.height * 0.62),
          color: on,
          max: 86,
          lines: 4,
          alignX: -1,
          alignY: 0,
          enter: TextEnter.none,
          field: 'm$n',
        );
      });
    }
  } else {
    final gap = content.height * 0.035;
    final rowH = (content.height - gap * 2) / 3;
    for (var i = 0; i < 3; i++) {
      final n = i + 1;
      final slide = s.out(0.3 + i * 0.42, 0.82);
      if (slide <= 0) continue;
      final card = Rect.fromLTWH(
        content.left + (i.isEven ? -1 : 1) * s.w * 0.9 * (1 - slide),
        content.top + i * (rowH + gap),
        content.width,
        rowH,
      );
      final bg = colors[i];
      final on = onColor(bg);
      s.offsetCard(
        card,
        fillColor: bg,
        borderColor: p.ink,
        shadowColor: p.ink,
        radius: 22,
        borderWidth: 5,
        shadow: const Offset(10, 10),
      );
      s.text(
        '0$n · ${s.value('s$n').toUpperCase()}',
        Rect.fromLTWH(card.left + 32, card.top + rowH * 0.12,
            card.width - 64, rowH * 0.24),
        font: SceneFont.label,
        color: on.withValues(alpha: 0.78),
        max: 42,
        alignX: -1,
        enter: TextEnter.none,
        field: 's$n',
      );
      s.text(
        s.value('m$n'),
        Rect.fromLTWH(card.left + 32, card.top + rowH * 0.36,
            card.width - 64, rowH * 0.54),
        color: on,
        max: 96,
        lines: 2,
        alignX: -1,
        enter: TextEnter.none,
        field: 'm$n',
      );
    }
  }
}

/// Audio aura: luminous orbiting mood glows behind stacked editorial type.
void paintAura(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  final m = math.max(s.w, s.h);
  final breathe = 0.92 + 0.08 * math.sin(s.t * 1.8);
  final c1 = Offset(
    s.w * (0.34 + 0.1 * math.cos(s.t * 0.9)),
    s.h * (0.38 + 0.08 * math.sin(s.t * 1.1)),
  );
  final c2 = Offset(
    s.w * (0.68 + 0.1 * math.sin(s.t * 0.8)),
    s.h * (0.58 + 0.09 * math.cos(s.t * 1.0)),
  );
  final c3 = Offset(
    s.w * (0.48 + 0.08 * math.sin(s.t * 1.2)),
    s.h * (0.66 - 0.07 * math.cos(s.t * 0.7)),
  );
  s.auraGlow(c1, m * 0.48 * breathe, p.a, alpha: 0.85);
  s.auraGlow(c2, m * 0.46 * breathe, p.b, alpha: 0.8);
  s.auraGlow(c3, m * 0.42 * breathe, p.c, alpha: 0.7);

  s.wrappedBar('AUDIO AURA', 'VIBE', s.ink);
  s.cropMarks(s.box(0.06, 0.12, 0.94, 0.92), s.ink.withValues(alpha: 0.4),
      len: 28, strokeWidth: 4);

  s.pill(
    s.value('kicker').toUpperCase(),
    s.box(0.08, s.stacked ? 0.15 : 0.14, 0.92, s.stacked ? 0.22 : 0.23),
    color: p.ink,
    max: 44,
    p: s.spring(0.1),
    field: 'kicker',
  );
  s.text(
    s.value('mood1'),
    s.box(0.08, s.stacked ? 0.3 : 0.28, 0.92, s.stacked ? 0.5 : 0.51),
    color: s.ink,
    max: 210,
    stretch: s.stacked ? 1.2 : 1.05,
    enter: TextEnter.rise,
    p: s.out(0.4, 0.85),
    field: 'mood1',
  );
  s.text(
    s.value('mood2'),
    s.box(0.08, s.stacked ? 0.51 : 0.51, 0.92, s.stacked ? 0.71 : 0.74),
    color: readable(p.bg, [p.b, p.a, s.ink]),
    max: 210,
    stretch: s.stacked ? 1.2 : 1.05,
    enter: TextEnter.rise,
    p: s.out(0.75, 0.85),
    field: 'mood2',
  );
  s.pill(
    s.value('note'),
    s.box(0.08, s.stacked ? 0.78 : 0.8, 0.92, s.stacked ? 0.88 : 0.9),
    color: p.ink,
    max: 44,
    lines: 2,
    p: s.spring(1.2),
    field: 'note',
  );
}

/// Peak day (Wrapped 2025 Listening Archive): archival ticket/file card.
void paintPeakDay(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.wrappedBar('ARCHIVE', 'PEAK DAY', s.ink);

  final card = s.stacked ? s.box(0.07, 0.13, 0.93, 0.91) : s.box(0.1, 0.13, 0.9, 0.92);
  final pop = s.spring(0.15);
  if (pop <= 0) return;

  final fillC = p.ink;
  final on = onColor(fillC);
  final accent = readable(fillC, [p.a, p.b, on]);

  s.scaled(card.center, pop, pop, () {
    s.offsetCard(
      card,
      fillColor: fillC,
      borderColor: accent,
      shadowColor: p.b,
      radius: 24,
      borderWidth: 5,
      shadow: const Offset(16, 16),
    );
    final cutY = card.top + card.height * 0.34;
    const dash = 18.0;
    for (var x = card.left + 26; x < card.right - 26; x += dash * 2) {
      s.canvas.drawLine(
        Offset(x, cutY),
        Offset(math.min(x + dash, card.right - 26), cutY),
        s.stroke(on.withValues(alpha: 0.3), 3),
      );
    }
    s.canvas.drawCircle(Offset(card.left, cutY), 22, s.fill(p.bg));
    s.canvas.drawCircle(Offset(card.right, cutY), 22, s.fill(p.bg));
  });

  final pad = card.width * 0.07;
  Rect row(double a, double b) => Rect.fromLTRB(
      card.left + pad,
      card.top + card.height * a,
      card.right - pad,
      card.top + card.height * b);

  s.text(
    s.value('kicker').toUpperCase(),
    row(0.05, 0.14),
    font: SceneFont.label,
    color: on.withValues(alpha: 0.72),
    max: 42,
    alignX: -1,
    p: s.out(0.25),
    field: 'kicker',
  );
  s.text(
    s.value('date'),
    row(0.14, 0.31),
    color: accent,
    max: 140,
    alignX: -1,
    p: s.out(0.45),
    field: 'date',
  );
  s.number(
    'number',
    row(0.38, 0.68),
    color: on,
    max: 340,
    stretch: 1.15,
    delay: 0.65,
    length: 1.5,
  );
  s.text(
    s.value('unit').toUpperCase(),
    row(0.68, 0.77),
    font: SceneFont.label,
    color: accent,
    max: 46,
    p: s.out(0.95),
    field: 'unit',
  );
  s.waveform(
    row(0.79, 0.87),
    accent.withValues(alpha: 0.65),
    bars: 26,
    seed: 2.3,
    grow: s.out(0.8, 0.9),
  );
  s.text(
    s.value('note'),
    row(0.88, 0.96),
    font: SceneFont.label,
    color: on.withValues(alpha: 0.85),
    max: 42,
    lines: 2,
    p: s.out(1.3),
    field: 'note',
  );
}

/// Sound town: Wrapped postcard / transit pass with checker strip & stamp.
void paintSoundTown(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.08));
  s.wrappedBar('SOUND TOWN', 'MATCH', s.ink);

  final stripH = s.stacked ? 44.0 : 38.0;
  s.checker(
    Rect.fromLTWH(0, s.h - stripH, s.w, stripH),
    p.ink,
    p.a,
    cell: stripH / 2,
    speed: 70,
  );

  final wide = s.w > s.h * 1.2;
  final picBox = wide
      ? s.box(0.07, 0.18, 0.44, 0.84)
      : s.box(0.11, s.stacked ? 0.19 : 0.17, 0.89, s.stacked ? 0.56 : 0.56);
  final pop = s.spring(0.2);
  s.scaled(picBox.center, pop, pop, () {
    s.offsetCard(
      picBox,
      fillColor: p.ink,
      borderColor: p.ink,
      shadowColor: p.b,
      radius: 20,
      borderWidth: 5,
      shadow: const Offset(14, 14),
    );
    s.photo('picture', picBox.deflate(5), radius: 15);
  });

  final Rect col;
  final double alignX;
  if (wide) {
    col = s.box(0.5, 0.18, 0.94, 0.84);
    alignX = -1;
  } else {
    col = s.box(0.07, 0.6, 0.93, 0.9);
    alignX = 0;
  }
  Rect row(double a, double b) => Rect.fromLTRB(
      col.left, col.top + col.height * a, col.right, col.top + col.height * b);

  if (wide) {
    s.pill(s.value('kicker').toUpperCase(), row(0, 0.18),
        color: p.a, max: 40, alignX: -1, p: s.spring(0.1), field: 'kicker');
  } else {
    s.pill(s.value('kicker').toUpperCase(),
        s.box(0.06, s.stacked ? 0.1 : 0.08, 0.94, s.stacked ? 0.16 : 0.15),
        color: p.a, max: 42, p: s.spring(0.1), field: 'kicker');
  }
  s.text(
    s.value('city'),
    row(wide ? 0.22 : 0.0, 0.58),
    color: s.ink,
    max: wide ? 150 : 170,
    lines: 2,
    alignX: alignX,
    enter: TextEnter.stretch,
    p: s.spring(0.55),
    field: 'city',
  );
  s.text(
    s.value('note'),
    row(0.62, 1.0),
    font: SceneFont.label,
    color: s.ink.withValues(alpha: 0.82),
    max: 48,
    lines: 3,
    alignX: alignX,
    p: s.out(0.95),
    field: 'note',
  );
}

/// Top podcast: studio waveform + framed show art + minutes listened.
void paintPodcast(Scene s) {
  final p = s.palette;
  s.background(p.bg);
  s.editorialGrid(s.ink.withValues(alpha: 0.07));
  s.wrappedBar('TOP PODCAST', 'ON AIR', s.ink);

  final wide = s.w > s.h * 1.2;
  final waveBox = wide
      ? s.box(0.04, 0.34, 0.96, 0.66)
      : s.box(0.04, s.stacked ? 0.28 : 0.26, 0.96, s.stacked ? 0.5 : 0.5);
  s.waveform(
    waveBox,
    readable(p.bg, [p.a, p.b, s.ink]).withValues(alpha: 0.32),
    bars: wide ? 44 : 28,
    seed: 5.1,
    grow: s.out(0.1, 0.9),
  );

  final side = wide ? s.h * 0.52 : math.min(s.w * 0.56, s.h * 0.34);
  final c = wide
      ? Offset(s.w * 0.25, s.h * 0.52)
      : Offset(s.w * 0.5, s.h * (s.stacked ? 0.39 : 0.39));
  final pop = s.spring(0.2);
  s.scaled(c, pop, pop, () {
    final art = Rect.fromCenter(center: c, width: side, height: side);
    s.offsetCard(
      art,
      fillColor: p.ink,
      borderColor: p.a,
      shadowColor: p.b,
      radius: 22,
      borderWidth: 5,
      shadow: const Offset(14, 14),
    );
    s.photo('picture', art.deflate(5), radius: 17);
  });

  final Rect col;
  final double alignX;
  if (wide) {
    col = s.box(0.52, 0.2, 0.94, 0.84);
    alignX = -1;
  } else {
    col = s.box(0.07, s.stacked ? 0.61 : 0.63, 0.93, 0.94);
    alignX = 0;
  }
  Rect row(double a, double b) => Rect.fromLTRB(
      col.left, col.top + col.height * a, col.right, col.top + col.height * b);

  if (wide) {
    s.pill(s.value('kicker').toUpperCase(), row(0, 0.16),
        color: p.a, max: 40, alignX: -1, p: s.spring(0.1), field: 'kicker');
  } else {
    s.pill(s.value('kicker').toUpperCase(),
        s.box(0.06, s.stacked ? 0.1 : 0.08, 0.94, s.stacked ? 0.165 : 0.16),
        color: p.a, max: 44, p: s.spring(0.1), field: 'kicker');
  }
  s.text(
    s.value('title'),
    row(wide ? 0.2 : 0.0, 0.5),
    color: s.ink,
    max: wide ? 120 : 140,
    lines: 2,
    alignX: alignX,
    p: s.out(0.55),
    field: 'title',
  );
  s.text(
    s.value('host'),
    row(0.52, 0.68),
    font: SceneFont.label,
    color: readable(p.bg, [p.a, p.b, s.ink]),
    max: 52,
    alignX: alignX,
    p: s.out(0.75),
    field: 'host',
  );
  _statPill(s, row(0.74, 0.98), alignX: alignX, delay: 1.15);
}

// ── Shared helpers ────────────────────────────────────────────────────────

/// "214 plays", as a crisp Wrapped pill.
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
  s.pill(
    say(s.out(delay, 1.35)),
    box,
    color: readable(p.bg, [p.b, p.a, p.ink]),
    font: SceneFont.heavy,
    max: 50,
    alignX: alignX,
    p: s.spring(delay),
    field: 'number',
  );
}

void _record(Scene s, Offset c, double r) {
  final p = s.palette;
  s.canvas.drawCircle(c, r, s.fill(const Color(0xFF0A0A0C)));
  final groove = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..color = const Color(0x2EFFFFFF);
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
  s.canvas.drawCircle(c + Offset(r * 0.2, 0), r * 0.07, s.fill(p.b));
  s.canvas.drawCircle(c, r * 0.05, s.fill(const Color(0xFF0A0A0C)));
}

Color mixColor(Color a, Color b, double amount) => Color.lerp(a, b, amount)!;
