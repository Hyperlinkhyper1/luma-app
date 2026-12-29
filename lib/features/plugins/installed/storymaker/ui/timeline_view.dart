import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

/// The events of one timeline, along a line that zooms and as a list.
class TimelineView extends StatefulWidget {
  const TimelineView({super.key});

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  int? _timeline;
  int? _involving;
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _addTimeline() async {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final name = await askStoryName(context, title: t.storyNewTimeline);
    if (name == null) return;
    final id = await desk.repository.createGroup(
      desk.data.story.id,
      StoryGroupKind.timeline,
      name,
    );
    if (mounted) setState(() => _timeline = id);
  }

  Future<void> _addEvent(StoryGroup timeline) async {
    final desk = StoryDesk.read(context);
    final id = await createStoryEntry(
      context,
      StoryKind.event,
      groupId: timeline.id,
    );
    if (id != null) desk.openEntry(id);
  }

  Future<void> _settings(StoryGroup timeline) async {
    final repository = StoryDesk.read(context).repository;
    final result = await showDialog<(String, StoryCalendar)>(
      context: context,
      builder: (_) => _CalendarDialog(timeline: timeline),
    );
    if (result == null) return;
    await repository.updateGroup(
      timeline,
      name: result.$1,
      calendar: result.$2,
    );
  }

  Future<void> _delete(StoryGroup timeline) async {
    final t = L.of(context);
    final repository = StoryDesk.read(context).repository;
    final sure = await confirmStoryDelete(
      context,
      title: t.storyDeleteTitle(timeline.name),
      message: t.storyDeleteTimelineMessage,
    );
    if (sure) await repository.deleteGroup(timeline);
  }

  bool _involves(StoryData data, StoryEntry event) {
    final id = _involving;
    if (id == null || data.entry(id) == null) return true;
    return event.placeId == id ||
        data.connectionsOf(event.id).any((c) => c.other.id == id) ||
        data.mentionsOf(id).any((e) => e.id == event.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final data = StoryDesk.of(context).data;
    final timelines = data.groupsOf(StoryGroupKind.timeline);
    if (timelines.isEmpty) {
      return LumaEmptyState(
        icon: Icons.timeline_rounded,
        title: t.storyNoTimelines,
        action: IntrinsicWidth(
          child: LumaPrimaryButton(
            label: t.storyNewTimeline,
            onTap: _addTimeline,
          ),
        ),
      );
    }
    final timeline =
        timelines.where((g) => g.id == _timeline).firstOrNull ??
        timelines.first;
    final calendar = StoryCalendar.decode(timeline.calendar);
    final events = [
      for (final e in data.eventsOf(timeline))
        if (data.matches(e, _query.text) && _involves(data, e)) e,
    ];
    final dated = [
      for (final e in events)
        if (e.year != null) e,
    ];
    final involving = data.entry(_involving);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: timeline.id,
                  borderRadius: BorderRadius.circular(10),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  items: [
                    for (final g in timelines)
                      DropdownMenuItem(value: g.id, child: Text(g.name)),
                  ],
                  onChanged: (id) => setState(() => _timeline = id),
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: t.commonMore,
                iconColor: luma.textSecondary,
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => _settings(timeline),
                    child: Text(t.storyTimelineSettings),
                  ),
                  PopupMenuItem(
                    value: _addTimeline,
                    child: Text(t.storyNewTimeline),
                  ),
                  if (timelines.length > 1)
                    PopupMenuItem(
                      value: () => _delete(timeline),
                      child: Text(t.commonDelete),
                    ),
                ],
              ),
              FilledButton.icon(
                onPressed: () => _addEvent(timeline),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(t.storyKindEvent),
              ),
              SizedBox(
                width: 190,
                child: TextField(
                  controller: _query,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: t.commonFilter,
                    prefixIcon: const Icon(Icons.search_rounded, size: 17),
                  ),
                ),
              ),
              if (involving != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: EntryChip(
                    entry: involving,
                    prefix: t.storyInvolving,
                    onRemove: () => setState(() => _involving = null),
                  ),
                )
              else
                TextButton.icon(
                  onPressed: () async {
                    final id = await pickEntry(
                      context,
                      where: (e) => e.type != StoryKind.event,
                    );
                    if (id != null && mounted) setState(() => _involving = id);
                  },
                  icon: const Icon(Icons.filter_alt_rounded, size: 17),
                  label: Text(t.storyInvolving),
                ),
            ],
          ),
        ),
        if (dated.isNotEmpty)
          _Axis(key: ValueKey(timeline.id), events: dated, calendar: calendar),
        Expanded(
          child: events.isEmpty
              ? LumaEmptyState(
                  icon: StoryKind.event.icon,
                  title: t.storyNoEvents,
                  subtitle: t.storyNoEventsHint,
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: events.length,
                  itemBuilder: (context, i) =>
                      _EventRow(event: events[i], calendar: calendar),
                ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.calendar});

  final StoryEntry event;
  final StoryCalendar calendar;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final data = StoryDesk.of(context).data;
    final place = data.entry(event.placeId);
    final involved = [
      ?place,
      for (final c in data.connectionsOf(event.id)) c.other,
    ];
    final when = Text(
      storyDate(t, calendar, event) ?? t.storyNoDate,
      style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
    );
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          event.name,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (event.tagline.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              event.tagline,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
          ),
        if (involved.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [for (final e in involved) EntryChip(entry: e)],
            ),
          ),
      ],
    );
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => StoryDesk.read(context).openEntry(event.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: context.isPhoneWidth
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [when, const SizedBox(height: 3), what],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 170, child: when),
                  Expanded(child: what),
                ],
              ),
      ),
    );
  }
}

/// The line itself. Dragging moves it, the wheel or a pinch zooms.
class _Axis extends StatefulWidget {
  const _Axis({super.key, required this.events, required this.calendar});

  final List<StoryEntry> events;
  final StoryCalendar calendar;

  @override
  State<_Axis> createState() => _AxisState();
}

class _AxisState extends State<_Axis> {
  static const _lanes = 4;
  static const _laneHeight = 23.0;
  static const _top = 12.0;
  static const _lineAt = _top + _lanes * _laneHeight + 4;
  static const _height = _lineAt + 26;

  /// The year at the left edge and how wide a year is. Null fits everything.
  double? _left;
  double? _scale;
  double _grabScale = 1;
  double _width = 1;

  /// Year 1 comes right after year -1, so earlier years move up one.
  static double _place(int year) => (year < 0 ? year + 1 : year).toDouble();

  double _startOf(StoryEntry e) =>
      _place(e.year!) +
      ((e.month ?? 1) - 1) / widget.calendar.monthCount +
      ((e.day ?? 1) - 1) / 31 / widget.calendar.monthCount;

  double _endOf(StoryEntry e) =>
      math.max(_startOf(e), e.endYear == null ? -1e12 : _place(e.endYear!));

  (double, double) _view(double width) {
    if (_left case final left?) return (left, _scale!);
    final first = widget.events.map(_startOf).reduce(math.min);
    final last = widget.events.map(_endOf).reduce(math.max);
    final span = math.max(last - first, 1.0);
    // Room on the right for the name of the last event.
    final scale = width / (span * 1.3 + 1);
    return (first - span * .06 - .3, scale);
  }

  void _zoom(double factor, double x, double width) {
    final (left, scale) = _view(width);
    final next = (scale * factor).clamp(1e-5, 2400.0);
    setState(() {
      _left = left + x / scale - x / next;
      _scale = next;
    });
  }

  void _move(double dx, double width) {
    final (left, scale) = _view(width);
    setState(() {
      _left = left - dx / scale;
      _scale = scale;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Container(
      height: _height,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: luma.surface,
        border: Border.all(color: luma.border),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(child: _line(context)),
          VerticalDivider(width: 1, color: luma.border),
          Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              QuietIcon(
                icon: Icons.add_rounded,
                tooltip: t.storyZoomIn,
                onTap: () => _zoom(1.5, _width / 2, _width),
              ),
              QuietIcon(
                icon: Icons.remove_rounded,
                tooltip: t.storyZoomOut,
                onTap: () => _zoom(1 / 1.5, _width / 2, _width),
              ),
              QuietIcon(
                icon: Icons.fit_screen_rounded,
                tooltip: t.storyFit,
                onTap: () => setState(() => _left = _scale = null),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          final width = _width = box.maxWidth;
          final (left, scale) = _view(width);
          double x(double year) => (year - left) * scale;

          final ends = List.filled(_lanes, double.negativeInfinity);
          final marks = <Widget>[];
          for (final e in widget.events) {
            final from = x(_startOf(e));
            if (from > width) continue;
            final to = x(_endOf(e));
            var lane = ends.indexWhere((end) => end <= from);
            final crowded = lane < 0;
            if (crowded) lane = _lanes - 1;
            final painter = TextPainter(
              text: TextSpan(
                text: e.name,
                style: DefaultTextStyle.of(
                  context,
                ).style.copyWith(fontSize: 12),
              ),
              textDirection: Directionality.of(context),
              maxLines: 1,
            )..layout(maxWidth: 180);
            final text = painter.width + 2;
            painter.dispose();
            if (!crowded) ends[lane] = math.max(from + text + 26, to + 8);
            if (math.max(to, from + text + 20) < 0) continue;
            marks.add(
              Positioned(
                left: from - 6,
                top: _top + lane * _laneHeight,
                child: _Mark(
                  event: e,
                  when: storyDate(t, widget.calendar, e)!,
                  length: math.min(to - from, width * 3),
                  labelWidth: crowded ? 0 : text,
                  stem: _lineAt - _top - lane * _laneHeight,
                ),
              ),
            );
          }

          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  onPointerSignal: (signal) {
                    if (signal is! PointerScrollEvent) return;
                    GestureBinding.instance.pointerSignalResolver.register(
                      signal,
                      (_) => _zoom(
                        math.exp(-signal.scrollDelta.dy / 400),
                        signal.localPosition.dx,
                        width,
                      ),
                    );
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: (_) => _grabScale = 1,
                    onScaleUpdate: (d) {
                      if (d.scale != _grabScale) {
                        _zoom(
                          d.scale / _grabScale,
                          d.localFocalPoint.dx,
                          width,
                        );
                        _grabScale = d.scale;
                      }
                      _move(d.focalPointDelta.dx, width);
                    },
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: CustomPaint(
                        painter: _Ruler(
                          left: left,
                          scale: scale,
                          at: _lineAt,
                          line: luma.border,
                          color: luma.textMuted,
                          label: (year) => storyYear(t, widget.calendar, year),
                          style: DefaultTextStyle.of(context).style,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ...marks,
            ],
          );
        },
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({
    required this.event,
    required this.when,
    required this.length,
    required this.labelWidth,
    required this.stem,
  });

  final StoryEntry event;
  final String when;
  final double length;
  final double labelWidth;
  final double stem;

  @override
  Widget build(BuildContext context) {
    final color = StoryKind.event.color;
    final luma = context.luma;
    return Tooltip(
      message: '${event.name}\n$when',
      child: GestureDetector(
        onTap: () => StoryDesk.read(context).openEntry(event.id),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 5.5,
                top: 12,
                child: IgnorePointer(
                  child: Container(
                    width: 1,
                    height: math.max(stem - 12, 0),
                    color: color.withValues(alpha: .35),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 12 + length,
                    height: 12,
                    margin: const EdgeInsets.only(top: 3),
                    decoration: BoxDecoration(
                      color: length > 0 ? color.withValues(alpha: .4) : color,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: luma.surface, width: 1.5),
                    ),
                  ),
                  if (labelWidth > 0)
                    Container(
                      width: labelWidth + 6,
                      padding: const EdgeInsets.only(left: 4, top: 1),
                      child: Text(
                        event.name,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: luma.textPrimary, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ruler extends CustomPainter {
  const _Ruler({
    required this.left,
    required this.scale,
    required this.at,
    required this.line,
    required this.color,
    required this.label,
    required this.style,
  });

  final double left;
  final double scale;
  final double at;
  final Color line;
  final Color color;
  final String Function(int year) label;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, at),
      Offset(size.width, at),
      Paint()
        ..color = color
        ..strokeWidth = 1.5,
    );
    // The smallest round number of years that leaves room for its label.
    var step = 1;
    const factors = [2, 5, 10];
    for (var power = 1, i = 0; step * scale < 96; i++) {
      step = power * factors[i % 3];
      if (i % 3 == 2) power *= 10;
    }
    final last = left + size.width / scale;
    for (var y = (left / step).floor() * step; y <= last; y += step) {
      // Drawn from year 1 rather than from a year 0 that doesn't exist.
      final place = y == 0 ? 1 : y;
      if (place == 1 && step == 1 && y == 0) {
        _tick(canvas, size, 0, label(-1), paint);
        continue;
      }
      _tick(
        canvas,
        size,
        place.toDouble(),
        label(place < 1 ? place - 1 : place),
        paint,
      );
    }
  }

  void _tick(Canvas canvas, Size size, double place, String text, Paint paint) {
    final x = (place - left) * scale;
    canvas.drawLine(Offset(x, 0), Offset(x, at + 5), paint);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: color, fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, Offset(x + 4, at + 6));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_Ruler old) =>
      old.left != left ||
      old.scale != scale ||
      old.color != color ||
      old.line != line ||
      old.label(1) != label(1) ||
      old.label(-1) != label(-1);
}

class _CalendarDialog extends StatefulWidget {
  const _CalendarDialog({required this.timeline});
  final StoryGroup timeline;

  @override
  State<_CalendarDialog> createState() => _CalendarDialogState();
}

class _CalendarDialogState extends State<_CalendarDialog> {
  late final _calendar = StoryCalendar.decode(widget.timeline.calendar);
  late final _name = TextEditingController(text: widget.timeline.name);
  late final _before = TextEditingController(text: _calendar.before);
  late final _after = TextEditingController(text: _calendar.after);
  late final _months = TextEditingController(text: _calendar.months.join(', '));

  @override
  void dispose() {
    for (final c in [_name, _before, _after, _months]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    Navigator.pop(context, (
      name.isEmpty ? widget.timeline.name : name,
      StoryCalendar(
        before: _before.text.trim(),
        after: _after.text.trim(),
        months: [
          for (final m in _months.text.split(RegExp('[,，、\n]')))
            if (m.trim().isNotEmpty) m.trim(),
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.storyTimelineSettings),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              TextField(
                controller: _name,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: t.commonName,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _before,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: t.storyEraBefore,
                        hintText: t.storyBeforeEra,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _after,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: t.storyEraAfter,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _months,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: t.storyMonths,
                  helperText: t.storyMonthsHint,
                  helperMaxLines: 2,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(onPressed: _save, child: Text(t.commonSave)),
      ],
    );
  }
}
