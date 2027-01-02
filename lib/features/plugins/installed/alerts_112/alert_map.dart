import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:webview_windows/webview_windows.dart';

import '../_shared/windows_webview.dart';
import 'alert_112.dart';

/// Lets the page tell the map what to show. Calls made before the map has
/// finished loading are dropped; [AlertMap.onReady] says when to send them.
class AlertMapController {
  Future<void> Function(String script)? _run;

  void _call(String method, List<Object?> args) {
    final values = args.map(jsonEncode).join(', ');
    unawaited(_run?.call('window.A112 && A112.$method($values)'));
  }

  void setAlerts(List<Alert112> alerts, DateTime now) => _call('setAlerts', [
    [
      for (final alert in alerts)
        if (alert.dot case final (double, double) dot)
          {
            'id': alert.id,
            'service': alert.service.name,
            'lat': dot.$1,
            'lon': dot.$2,
            'urgent': alert.priority == AlertPriority.urgent,
            'age': now.difference(alert.time).inMinutes.clamp(0, 1440),
          },
    ],
  ]);

  /// Plays the arrival animation for [alert], with [note] under its headline.
  void announce(Alert112 alert, String note) {
    final dot = alert.dot;
    if (dot == null) return;
    _call('announce', [
      {
        'id': alert.id,
        'service': alert.service.name,
        'lat': dot.$1,
        'lon': dot.$2,
        'title': alert.headline,
        'note': note,
      },
    ]);
  }

  void select(Alert112? alert) => _call('select', [alert?.id]);

  void focus(Alert112 alert) {
    final dot = alert.dot;
    if (dot == null) return;
    _call('focus', [dot.$1, dot.$2, alert.place!.exact ? 13 : 11]);
  }

  void showCountry() => _call('home', const []);

  void _setPointer(Offset at) => _call('setPointer', [at.dx, at.dy]);
}

/// The map of the Netherlands: MapLibre in an embedded webview, sharing
/// Transport Tracker's copy of the library.
class AlertMap extends StatefulWidget {
  const AlertMap({
    super.key,
    required this.controller,
    required this.light,
    required this.onReady,
    required this.onSelect,
    required this.onError,
  });

  final AlertMapController controller;
  final bool light;
  final VoidCallback onReady;

  /// The id of the tapped alert, or null for a tap next to all of them.
  final ValueChanged<String?> onSelect;
  final VoidCallback onError;

  /// Linux has no embedded webview.
  static bool get supported => !Platform.isLinux;

  @override
  State<AlertMap> createState() => _AlertMapState();
}

class _AlertMapState extends State<AlertMap> {
  static const _page = 'assets/alerts_112/index.html';

  WebviewController? _windows;
  InAppWebViewController? _inApp;
  StreamSubscription<dynamic>? _messages;
  Offset? _pointer;

  late final String _query = 'theme=${widget.light ? 'light' : 'dark'}';

  @override
  void initState() {
    super.initState();
    widget.controller._run = _run;
  }

  Future<void> _run(String script) async {
    try {
      if (Platform.isWindows) {
        await _windows?.executeScript(script);
      } else {
        await _inApp?.evaluateJavascript(source: script);
      }
    } catch (_) {
      // The webview is not attached yet, or already gone.
    }
  }

  void _onMessage(String name, List<dynamic> args) {
    if (!mounted) return;
    switch (name) {
      case 'mapReady':
        widget.onReady();
      case 'select':
        widget.onSelect(args.firstOrNull as String?);
      case 'mapError':
        widget.onError();
    }
  }

  void _onWindowsController(WebviewController controller) {
    _windows = controller;
    _messages = controller.webMessage.listen((raw) {
      try {
        final message = (raw is String ? jsonDecode(raw) : raw) as Map;
        _onMessage('${message['name']}', message['args'] as List? ?? const []);
      } catch (_) {
        // Not one of the map's own messages.
      }
    });
  }

  void _onHover(Offset position) {
    final at = Offset(position.dx.roundToDouble(), position.dy.roundToDouble());
    if (at == _pointer) return;
    _pointer = at;
    widget.controller._setPointer(at);
  }

  @override
  void dispose() {
    widget.controller._run = null;
    unawaited(_messages?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) {
      return MouseRegion(
        opaque: false,
        onHover: (event) => _onHover(event.localPosition),
        child: WindowsWebview(
          fileUrl: Uri.file(
            windowsAssetPath(_page),
          ).replace(query: _query).toString(),
          onController: _onWindowsController,
          onError: widget.onError,
        ),
      );
    }
    return InAppWebView(
      initialUrlRequest: URLRequest(
        url: WebUri('file:///android_asset/flutter_assets/$_page?$_query'),
      ),
      initialSettings: InAppWebViewSettings(
        transparentBackground: true,
        supportZoom: false,
      ),
      onWebViewCreated: (controller) {
        _inApp = controller;
        controller.addJavaScriptHandler(
          handlerName: 'alerts_bridge',
          callback: (args) {
            _onMessage('${args[0]}', args[1] as List? ?? const []);
          },
        );
      },
    );
  }
}
