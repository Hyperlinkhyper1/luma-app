import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../../l10n/app_localizations.dart';
import '../../live/live_moon.dart';
import '../../live/reply_speaker.dart';
import '../../widgets/chat_markdown.dart';
import 'island_protocol.dart';

/// The window the island moves around in. What it doesn't cover at a given
/// moment is cut away, so clicks there reach whatever is underneath.
const kIslandWindowSize = Size(480, 540);

/// The gap above the island.
const kIslandTop = 6.0;

const _tile = Color(0xFF1F1F22);
const _tileHover = Color(0xFF2E2E33);
const _ink = Color(0xFFF5F5F7);
const _inkSoft = Color(0xFFA1A1A8);
const _live = Color(0xFF32D74B);
const _resting = Color(0xFFFF9F0A);

enum _Shape { pill, peek, open }

/// luma at the top of the screen: a small black pill that grows to say
/// something, or opens to be asked something.
class IslandView extends StatefulWidget {
  const IslandView({
    super.key,
    required this.state,
    required this.level,
    required this.actions,
    this.onSize,
    this.onOpenChanged,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.startOpen = false,
  });

  final IslandState state;
  final ValueListenable<double> level;
  final IslandActions actions;

  /// The island's size, on every frame it changes.
  final ValueChanged<Size>? onSize;

  /// Whether the panel is open, which is the only time it needs the keyboard.
  final ValueChanged<bool>? onOpenChanged;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragUpdate;
  final VoidCallback? onDragEnd;
  final bool startOpen;

  @override
  State<IslandView> createState() => IslandViewState();
}

class IslandViewState extends State<IslandView> {
  static const _peekTime = Duration(seconds: 14);

  final _text = TextEditingController();
  final _focus = FocusNode();
  late _Shape _shape = widget.startOpen ? _Shape.open : _Shape.pill;
  Timer? _peekTimer;
  bool _hovering = false;

  /// Whether the next question takes the screen along; follows watching
  /// until the user decides.
  bool? _look;
  bool get _looks =>
      widget.state.canLook && (_look ?? widget.state.eye != IslandEye.off);

  @override
  void initState() {
    super.initState();
    if (!widget.startOpen && widget.state.notice != null) _peek();
  }

  @override
  void didUpdateWidget(IslandView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final state = widget.state;
    final before = oldWidget.state;
    final newNotice =
        state.notice != null && state.notice!.id != before.notice?.id;
    final newReply = state.reply != null && state.reply != before.reply;
    if (_shape != _Shape.open && (newNotice || newReply)) _peek();
    if (_shape == _Shape.peek && state.notice == null && state.reply == null) {
      _shape = _Shape.pill;
    }
  }

  void _peek() {
    _shape = _Shape.peek;
    _restartPeek();
  }

  void _restartPeek() {
    _peekTimer?.cancel();
    _peekTimer = Timer(_peekTime, () {
      if (!mounted || _shape != _Shape.peek) return;
      if (_hovering) {
        _restartPeek();
      } else {
        setState(() => _shape = _Shape.pill);
      }
    });
  }

  void open() {
    _peekTimer?.cancel();
    widget.onOpenChanged?.call(true);
    setState(() => _shape = _Shape.open);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void collapse() {
    if (!mounted || _shape != _Shape.open) return;
    _focus.unfocus();
    widget.onOpenChanged?.call(false);
    setState(() => _shape = _Shape.pill);
  }

  void _ask(String text, {required bool look}) {
    final question = text.trim();
    if (question.isEmpty || widget.state.mood == LiveMood.thinking) return;
    _text.clear();
    widget.actions.ask(question, look: look && widget.state.canLook);
  }

  @override
  void dispose() {
    _peekTimer?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 340);
    const curve = Cubic(0.22, 1.12, 0.36, 1);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): collapse},
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: kIslandTop),
          child: _SizeReporter(
            onSize: widget.onSize,
            child: MouseRegion(
              onEnter: (_) => setState(() => _hovering = true),
              onExit: (_) => setState(() => _hovering = false),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _shape == _Shape.pill ? 18 : 30),
                duration: duration,
                curve: Curves.easeOutCubic,
                builder: (context, radius, child) => Material(
                  color: Colors.black,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(radius),
                    side: const BorderSide(color: Color(0xFF29292D)),
                  ),
                  child: child,
                ),
                child: AnimatedSize(
                  duration: duration,
                  curve: curve,
                  alignment: Alignment.topCenter,
                  child: switch (_shape) {
                    _Shape.pill => _pill(context),
                    _Shape.peek => _peekCard(context),
                    _Shape.open => _panel(context),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _draggable({required VoidCallback onTap, required Widget child}) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onHorizontalDragStart: (_) => widget.onDragStart?.call(),
        onHorizontalDragUpdate: (_) => widget.onDragUpdate?.call(),
        onHorizontalDragEnd: (_) => widget.onDragEnd?.call(),
        child: child,
      );

  Widget _pill(BuildContext context) {
    final t = L.of(context);
    final state = widget.state;
    final talking = state.mood != LiveMood.idle;
    return Semantics(
      container: true,
      button: true,
      label: t.islandOpen,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: _draggable(
          onTap: open,
          child: SizedBox(
            height: _hovering ? 38 : 34,
            width: talking || _hovering ? 188 : 132,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Row(
                children: [
                  _Face(
                    mood: state.mood,
                    level: widget.level,
                    accent: Color(state.accent),
                  ),
                  Expanded(
                    child: talking || _hovering
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              talking ? state.status : t.islandAskHint,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _inkSoft,
                                fontSize: 12,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  _Eye(eye: state.eye, unread: state.notice != null),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _peekCard(BuildContext context) {
    final t = L.of(context);
    final state = widget.state;
    final notice = state.notice;
    final title = notice == null ? state.question : notice.title;
    final text = notice?.text ?? spokenText(state.reply ?? '', limit: 260);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: _draggable(
        onTap: open,
        child: SizedBox(
          width: 400,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 10, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: _Face(
                    mood: state.mood,
                    level: widget.level,
                    accent: Color(state.accent),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _inkSoft,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        Text(
                          text,
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _IconTap(
                  icon: Icons.close_rounded,
                  tooltip: t.commonClose,
                  onTap: () {
                    widget.actions.dismissNotice();
                    setState(() => _shape = _Shape.pill);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final t = L.of(context);
    final state = widget.state;
    final thinking = state.mood == LiveMood.thinking;
    final answer = state.reply ?? (state.draft.isEmpty ? null : state.draft);
    final questions = state.suggestions.isNotEmpty
        ? state.suggestions
        : state.canLook
        ? [t.islandAskExplain, t.islandAskSummarise, t.islandAskNext]
        : [t.liveTryCalendar, t.liveTryNotes];
    return SizedBox(
      width: 440,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _draggable(
              onTap: collapse,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  _Face(
                    mood: state.mood,
                    level: widget.level,
                    accent: Color(state.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      state.status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _inkSoft, fontSize: 13),
                    ),
                  ),
                  if (state.question != null && !thinking)
                    _IconTap(
                      icon: Icons.add_rounded,
                      tooltip: t.liveStartOver,
                      onTap: widget.actions.startOver,
                    ),
                  _IconTap(
                    icon: Icons.keyboard_arrow_up_rounded,
                    tooltip: t.islandCollapse,
                    onTap: collapse,
                  ),
                ],
              ),
            ),
            if (state.notice case final notice?) ...[
              const SizedBox(height: 8),
              _noticeCard(context, notice),
            ],
            if (state.question case final question?) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  question,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _inkSoft, fontSize: 13),
                ),
              ),
              if (answer != null) ...[
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: state.notice == null ? 160 : 72,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChatMarkdown(
                      source: answer,
                      color: state.replyFailed ? _resting : _ink,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            _quickButtons(context),
            const SizedBox(height: 10),
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: questions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, i) => _Chip(
                  label: questions[i],
                  onTap: thinking
                      ? null
                      : () => _ask(questions[i], look: state.canLook),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _field(context, thinking: thinking),
          ],
        ),
      ),
    );
  }

  Widget _noticeCard(BuildContext context, IslandNotice notice) => DecoratedBox(
    decoration: BoxDecoration(
      color: _tile,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (notice.title case final title?)
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _inkSoft, fontSize: 12),
                  ),
                Text(
                  notice.text,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          _IconTap(
            icon: Icons.close_rounded,
            tooltip: L.of(context).commonClose,
            onTap: widget.actions.dismissNotice,
          ),
        ],
      ),
    ),
  );

  Widget _quickButtons(BuildContext context) {
    final t = L.of(context);
    final state = widget.state;
    final actions = widget.actions;
    final thinking = state.mood == LiveMood.thinking;
    final accent = Color(state.accent);
    final buttons = [
      if (state.canTalk)
        _QuickButton(
          icon: switch (state.mood) {
            LiveMood.listening => Icons.stop_rounded,
            LiveMood.speaking => Icons.volume_off_rounded,
            _ => Icons.mic_rounded,
          },
          label: switch (state.mood) {
            LiveMood.listening => t.islandDone,
            LiveMood.speaking => t.islandQuiet,
            _ => t.islandTalk,
          },
          active: state.mood == LiveMood.listening,
          accent: accent,
          onTap: thinking ? null : actions.talk,
        ),
      if (state.canLook) ...[
        _QuickButton(
          icon: Icons.center_focus_strong_rounded,
          label: t.islandLook,
          accent: accent,
          onTap: thinking ? null : () => _ask(t.islandAskScreen, look: true),
        ),
        _QuickButton(
          icon: state.eye == IslandEye.off
              ? Icons.visibility_off_rounded
              : Icons.visibility_rounded,
          label: state.eye == IslandEye.off ? t.islandWatch : t.islandWatching,
          active: state.eye != IslandEye.off,
          accent: state.eye == IslandEye.paused ? _resting : _live,
          onTap: actions.watch,
        ),
        if (state.eye == IslandEye.watching)
          _QuickButton(
            icon: Icons.snooze_rounded,
            label: t.islandSnooze,
            accent: accent,
            onTap: actions.snooze,
          ),
      ],
      _QuickButton(
        icon: Icons.forum_rounded,
        label: t.islandChat,
        accent: accent,
        onTap: actions.openChat,
      ),
      _QuickButton(
        icon: Icons.open_in_new_rounded,
        label: 'luma',
        accent: accent,
        onTap: actions.openLuma,
      ),
    ];
    return Row(
      children: [for (final button in buttons) Expanded(child: button)],
    );
  }

  Widget _field(BuildContext context, {required bool thinking}) {
    final t = L.of(context);
    final accent = Color(widget.state.accent);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _tile,
        borderRadius: BorderRadius.circular(21),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              onEditingComplete: () => _ask(_text.text, look: _looks),
              cursorColor: accent,
              style: const TextStyle(color: _ink, fontSize: 14),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.fromLTRB(16, 13, 8, 13),
                hintText: _looks ? t.islandAskAboutScreen : t.liveTypeHint,
                hintStyle: const TextStyle(color: _inkSoft, fontSize: 14),
              ),
            ),
          ),
          if (widget.state.canLook)
            _IconTap(
              icon: _looks
                  ? Icons.screenshot_monitor_rounded
                  : Icons.desktop_access_disabled_rounded,
              tooltip: _looks ? t.islandScreenGoes : t.islandScreenStays,
              color: _looks ? accent : _inkSoft,
              onTap: () => setState(() => _look = !_looks),
            ),
          ValueListenableBuilder(
            valueListenable: _text,
            builder: (context, value, _) => _IconTap(
              icon: Icons.arrow_upward_rounded,
              tooltip: t.liveSend,
              color: accent,
              onTap: value.text.trim().isEmpty || thinking
                  ? null
                  : () => _ask(_text.text, look: _looks),
            ),
          ),
          const SizedBox(width: 5),
        ],
      ),
    );
  }
}

/// The small moon: a crescent at rest, sound bars while listening or
/// speaking, a turning ring while thinking. Only moves when it has to.
class _Face extends StatefulWidget {
  const _Face({required this.mood, required this.level, required this.accent});

  final LiveMood mood;
  final ValueListenable<double> level;
  final Color accent;

  @override
  State<_Face> createState() => _FaceState();
}

class _FaceState extends State<_Face> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate();
  }

  @override
  void didUpdateWidget(_Face old) {
    super.didUpdateWidget(old);
    _animate();
  }

  void _animate() {
    final moves =
        widget.mood != LiveMood.idle &&
        !MediaQuery.disableAnimationsOf(context);
    if (moves && !_turn.isAnimating) {
      _turn.repeat();
    } else if (!moves) {
      _turn.stop();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size.square(18),
      painter: _FacePainter(
        mood: widget.mood,
        turn: _turn,
        level: widget.level,
        accent: widget.accent,
      ),
    ),
  );
}

class _FacePainter extends CustomPainter {
  _FacePainter({
    required this.mood,
    required this.turn,
    required this.level,
    required this.accent,
  }) : super(repaint: Listenable.merge([turn, level]));

  final LiveMood mood;
  final Animation<double> turn;
  final ValueListenable<double> level;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    switch (mood) {
      case LiveMood.idle:
        final moon = Path()
          ..addOval(Rect.fromCircle(center: center, radius: radius - 1));
        final shade = Path()
          ..addOval(
            Rect.fromCircle(
              center: center + Offset(radius * 0.55, -radius * 0.28),
              radius: radius * 0.82,
            ),
          );
        canvas.drawPath(
          Path.combine(PathOperation.difference, moon, shade),
          Paint()..color = accent,
        );
      case LiveMood.thinking:
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        final ring = Rect.fromCircle(center: center, radius: radius - 2);
        canvas.drawArc(
          ring,
          0,
          math.pi * 2,
          false,
          paint..color = accent.withValues(alpha: 0.22),
        );
        canvas.drawArc(
          ring,
          turn.value * math.pi * 2,
          math.pi * 0.7,
          false,
          paint..color = accent,
        );
      case LiveMood.listening || LiveMood.speaking:
        final paint = Paint()
          ..color = accent
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 4; i++) {
          final wave = 0.5 + 0.5 * math.sin(turn.value * math.pi * 2 + i * 1.7);
          final loud = mood == LiveMood.listening ? level.value : 0.7;
          final half = 1.2 + (radius - 2.4) * loud * (0.35 + 0.65 * wave);
          final x = 2.4 + i * (size.width - 4.8) / 3;
          canvas.drawLine(
            Offset(x, center.dy - half),
            Offset(x, center.dy + half),
            paint,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_FacePainter old) =>
      old.mood != mood || old.accent != accent;
}

/// The light that says whether luma can see the screen: green while it
/// watches, amber while that is paused.
class _Eye extends StatelessWidget {
  const _Eye({required this.eye, required this.unread});

  final IslandEye eye;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (unread)
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.only(right: 7),
            decoration: const BoxDecoration(
              color: _ink,
              shape: BoxShape.circle,
            ),
          ),
        SizedBox.square(
          dimension: 18,
          child: eye == IslandEye.off
              ? null
              : Icon(
                  Icons.visibility_rounded,
                  size: 15,
                  color: eye == IslandEye.watching ? _live : _resting,
                  semanticLabel: eye == IslandEye.watching
                      ? t.agentWatching
                      : t.islandWatchPaused,
                ),
        ),
      ],
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    enabled: onTap != null,
    onTap: onTap,
    child: Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: Column(
        children: [
          Material(
            color: active ? accent : _tile,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              hoverColor: active ? Colors.white24 : _tileHover,
              child: SizedBox.square(
                dimension: 44,
                child: Icon(
                  icon,
                  size: 20,
                  color: active ? Colors.black : _ink,
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _inkSoft, fontSize: 11.5),
          ),
        ],
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _tile,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      hoverColor: _tileHover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: onTap == null ? _inkSoft : _ink,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    ),
  );
}

class _IconTap extends StatelessWidget {
  const _IconTap({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = _inkSoft,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onTap,
    tooltip: tooltip,
    icon: Icon(icon),
    iconSize: 18,
    color: color,
    disabledColor: _inkSoft.withValues(alpha: 0.4),
    hoverColor: _tileHover,
    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
    padding: EdgeInsets.zero,
  );
}

class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onSize, required super.child});

  final ValueChanged<Size>? onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) => renderObject.onSize = onSize;
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onSize);

  ValueChanged<Size>? onSize;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    final now = _last = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize?.call(now));
  }
}
