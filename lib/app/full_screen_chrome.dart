import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';

/// A page that has the whole window, with luma's bars tucked away behind its
/// edges.
///
/// The bars slide in over the page when the mouse rests on the top or left
/// edge, or when the small handle at the top is tapped. They leave again when
/// the mouse does, when the page is touched, or when [page] changes.
class FullScreenChrome extends StatefulWidget {
  const FullScreenChrome({
    super.key,
    required this.page,
    required this.topBar,
    this.sideBar,
    this.bottomBar,
    required this.child,
  });

  /// Names what [child] is showing, so opening something else from the bars
  /// puts them away.
  final String page;
  final Widget topBar;
  final Widget? sideBar;
  final Widget? bottomBar;
  final Widget child;

  @override
  State<FullScreenChrome> createState() => _FullScreenChromeState();
}

enum _Zone { topEdge, leftEdge, handle, topBar, sideBar, bottomBar }

class _FullScreenChromeState extends State<FullScreenChrome>
    with SingleTickerProviderStateMixin {
  static const _edge = 6.0;

  /// Long enough that crossing an edge on the way to something else does not
  /// bring the bars in.
  static const _revealDelay = Duration(milliseconds: 180);
  static const _hideDelay = Duration(milliseconds: 350);

  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final _curve = CurvedAnimation(
    parent: _slide,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  final Set<_Zone> _hovered = {};
  int _pressed = 0;
  bool _revealed = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _slide.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
  }

  @override
  void didUpdateWidget(FullScreenChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) _hide();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curve.dispose();
    _slide.dispose();
    super.dispose();
  }

  void _reveal() {
    _timer?.cancel();
    _revealed = true;
    _slide.forward();
  }

  void _hide() {
    _timer?.cancel();
    _revealed = false;
    _slide.reverse();
  }

  void _enter(_Zone zone) {
    _hovered.add(zone);
    _timer?.cancel();
    if (!_revealed) _timer = Timer(_revealDelay, _reveal);
  }

  void _exit(_Zone zone) {
    _hovered.remove(zone);
    if (_hovered.isNotEmpty) return;
    _timer?.cancel();
    _hideSoon();
  }

  void _hideSoon() {
    if (!_revealed) return;
    _timer?.cancel();
    _timer = Timer(_hideDelay, () {
      if (!mounted || _hovered.isNotEmpty) return;
      // A menu opened from a bar covers it, and an icon being dragged can
      // leave it: neither means the user is done with the bars.
      final covered = ModalRoute.of(context)?.isCurrent == false;
      if (covered || _pressed > 0) {
        _hideSoon();
      } else {
        _hide();
      }
    });
  }

  Widget _edgeStrip(_Zone zone) => MouseRegion(
    opaque: false,
    hitTestBehavior: HitTestBehavior.translucent,
    onEnter: (_) => _enter(zone),
    onExit: (_) => _exit(zone),
    child: const SizedBox.expand(),
  );

  Widget _bar(_Zone zone, Offset from, Widget bar) => SlideTransition(
    position: Tween(begin: from, end: Offset.zero).animate(_curve),
    child: MouseRegion(
      onEnter: (_) => _enter(zone),
      onExit: (_) => _exit(zone),
      child: Listener(
        onPointerDown: (_) => _pressed++,
        onPointerUp: (_) => _pressed--,
        onPointerCancel: (_) => _pressed--,
        child: Material(
          color: context.luma.background,
          elevation: 8,
          child: bar,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final sideBar = widget.sideBar;
    final bottomBar = widget.bottomBar;
    return Stack(
      children: [
        // No title bar here, so the OS status bar and any display cutout
        // have to be kept clear; this fills the strip beside them.
        Positioned.fill(child: ColoredBox(color: luma.background)),
        Positioned.fill(
          child: Listener(
            onPointerDown: (_) {
              if (_revealed) _hide();
            },
            child: SafeArea(child: widget.child),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _edge,
          child: _edgeStrip(_Zone.topEdge),
        ),
        if (sideBar != null)
          Positioned(
            top: 0,
            left: 0,
            bottom: 0,
            width: _edge,
            child: _edgeStrip(_Zone.leftEdge),
          ),
        Positioned(
          top: MediaQuery.paddingOf(context).top,
          left: 0,
          right: 0,
          child: Center(
            child: MouseRegion(
              onEnter: (_) => _enter(_Zone.handle),
              onExit: (_) => _exit(_Zone.handle),
              child: _Handle(onTap: _reveal),
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _slide,
            builder: (context, bars) {
              final away = _slide.isDismissed;
              return Offstage(
                offstage: away,
                child: TickerMode(
                  enabled: !away,
                  child: ExcludeFocus(excluding: away, child: bars!),
                ),
              );
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _bar(_Zone.topBar, const Offset(0, -1), widget.topBar),
                Expanded(
                  // Keeps the side bar's shadow off the top bar.
                  child: ClipRect(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (sideBar != null)
                          _bar(_Zone.sideBar, const Offset(-1, 0), sideBar),
                      ],
                    ),
                  ),
                ),
                if (bottomBar != null)
                  _bar(_Zone.bottomBar, const Offset(0, 1), bottomBar),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The small grip at the top of a full-screen page. It is the only way to the
/// bars on a touch screen, so it takes a wider tap than it shows.
class _Handle extends StatelessWidget {
  const _Handle({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Semantics(
      button: true,
      label: L.of(context).fullScreenShowBars,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const ValueKey('full-screen-handle'),
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: SizedBox(
            width: 96,
            height: 18,
            child: Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: luma.textSecondary.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
