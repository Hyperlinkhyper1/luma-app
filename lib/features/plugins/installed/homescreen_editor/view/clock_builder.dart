import 'dart:async';

import 'package:flutter/widgets.dart';

/// Rebuilds right when the minute, or the second, changes.
class ClockBuilder extends StatefulWidget {
  const ClockBuilder({super.key, this.seconds = false, required this.builder});

  final bool seconds;
  final Widget Function(BuildContext context, DateTime now) builder;

  /// Stops the clock, for screenshots and tests.
  static DateTime? fixed;

  @override
  State<ClockBuilder> createState() => _ClockBuilderState();
}

class _ClockBuilderState extends State<ClockBuilder> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void didUpdateWidget(ClockBuilder old) {
    super.didUpdateWidget(old);
    if (old.seconds != widget.seconds) _wait();
  }

  void _wait() {
    _timer?.cancel();
    if (ClockBuilder.fixed != null) return;
    final now = DateTime.now();
    final left = widget.seconds
        ? 1000 - now.millisecond
        : 60000 - now.second * 1000 - now.millisecond;
    _timer = Timer(Duration(milliseconds: left + 5), () {
      if (!mounted) return;
      setState(() {});
      _wait();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, ClockBuilder.fixed ?? DateTime.now());
}
