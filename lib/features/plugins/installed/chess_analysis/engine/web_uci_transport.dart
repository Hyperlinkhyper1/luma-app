import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../_shared/windows_webview.dart';
import 'engine_server.dart';
import 'uci_engine.dart';

/// The bundled Stockfish, in a WebView that is never shown. It is not tied
/// to a widget, so an analysis goes on while another page is open.
class WebUciTransport implements UciTransport {
  WebUciTransport._(this._server);

  static const _loadTimeout = Duration(seconds: 30);

  final EngineServer _server;
  final _lines = StreamController<String>();
  final _ready = Completer<void>();
  WebviewController? _windows;
  StreamSubscription<dynamic>? _messages;
  HeadlessInAppWebView? _mobile;
  bool _closed = false;

  static Future<WebUciTransport> start() async {
    final transport = WebUciTransport._(await EngineServer.start());
    try {
      await transport._open();
      await transport._ready.future.timeout(_loadTimeout);
      return transport;
    } catch (error) {
      await transport.close();
      throw EngineStoppedException('$error');
    }
  }

  Future<void> _open() async {
    final url = _server.url.toString();
    if (Platform.isWindows) {
      final controller = _windows = WebviewController();
      await WindowsWebview.initializeController(controller);
      await controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      _messages = controller.webMessage.listen(_onMessage);
      await controller.loadUrl(url);
      return;
    }
    final view = _mobile = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url)),
      onWebViewCreated: (controller) => controller.addJavaScriptHandler(
        handlerName: 'uci',
        callback: (arguments) => _onMessage(arguments.firstOrNull),
      ),
    );
    await view.run();
  }

  void _onMessage(Object? message) {
    if (message is! String || _closed) return;
    if (message == 'luma-ready') {
      if (!_ready.isCompleted) _ready.complete();
    } else if (message.startsWith('luma-error')) {
      final error = EngineStoppedException(message);
      if (!_ready.isCompleted) {
        _ready.completeError(error);
      } else {
        _lines.addError(error);
      }
    } else {
      _lines.add(message);
    }
  }

  @override
  Stream<String> get lines => _lines.stream;

  @override
  void send(String command) {
    if (_closed) return;
    final script = 'window.lumaUci(${jsonEncode(command)});';
    final Future<Object?>? sent = _windows != null
        ? _windows!.executeScript(script)
        : _mobile?.webViewController?.evaluateJavascript(source: script);
    unawaited(
      sent?.then<void>(
        (_) {},
        onError: (Object error) {
          if (!_closed) _lines.addError(error);
        },
      ),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _messages?.cancel();
    await _windows?.dispose();
    await _mobile?.dispose();
    await _server.close();
    unawaited(_lines.close());
  }
}
