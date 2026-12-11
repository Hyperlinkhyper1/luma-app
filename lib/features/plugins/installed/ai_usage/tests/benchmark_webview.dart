import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../_shared/windows_webview.dart';
import 'scene_overlay_hider.dart';
import 'workshop_awp_asset.dart';

/// The Content-Security-Policy a downloaded benchmark scene runs under. Scenes
/// are LLM-written and come from the luma server, so they are untrusted code:
/// they get the CDNs they import from and nothing to send data back with — no
/// fetch, XHR or WebSocket beyond data: and blob: URLs. Mirrors the policy the
/// server's preview renderer (server/tool/renderer_network.mjs) enforces.
const sceneCsp =
    "default-src 'none'; "
    "script-src 'unsafe-inline' 'unsafe-eval' blob: https://cdn.jsdelivr.net "
    'https://unpkg.com https://cdnjs.cloudflare.com https://esm.sh '
    'https://cdn.tailwindcss.com; '
    "style-src 'unsafe-inline' https://fonts.googleapis.com; "
    'font-src data: https://fonts.gstatic.com; '
    'img-src data: blob: https:; '
    'media-src data: blob:; '
    'connect-src data: blob:; '
    'worker-src blob: data:; '
    "frame-src 'none'; "
    "object-src 'none'; "
    "base-uri 'none'; "
    "form-action 'none'";

/// [html] with [sceneCsp] in front of everything but its doctype, so the
/// policy is in force before the scene's first script or stylesheet. The
/// charset comes first because the policy pushes the scene's own
/// `<meta charset>` past the 1024 bytes a browser scans for it.
String withSceneCsp(String html) {
  final source = html.startsWith('﻿') ? html.substring(1) : html;
  final doctype = RegExp(
    r'^\s*<!doctype[^>]*>',
    caseSensitive: false,
  ).firstMatch(source);
  final at = doctype?.end ?? 0;
  return '${source.substring(0, at)}'
      '<meta charset="utf-8">'
      '<meta http-equiv="Content-Security-Policy" content="$sceneCsp">'
      '${source.substring(at)}';
}

/// Writes the scene at [path] next to itself with [withSceneCsp] applied and
/// returns the copy's path. A copy newer than the scene is reused.
Future<String> sandboxedScene(
  String path, {
  Future<Uint8List> Function()? workshopAwp,
}) async {
  final source = File(path);
  final updatedAt = await source.lastModified();
  final defaultCopy = File('$path.sandboxed.html');
  final workshopCopy = File('$path.workshop.sandboxed.html');
  var copy = workshopAwp == null ? defaultCopy : workshopCopy;

  Future<bool> fresh(File file) async =>
      await file.exists() && !(await file.lastModified()).isBefore(updatedAt);

  if (await fresh(copy)) {
    return copy.path;
  }
  var html = utf8.decode(await source.readAsBytes(), allowMalformed: true);
  if (workshopAwp != null) {
    copy = defaultCopy;
    if (html.contains(workshopAwpSlot)) {
      try {
        html = embedWorkshopAwp(html, await workshopAwp());
        copy = workshopCopy;
      } catch (_) {
        // Let the viewer's local file picker take over if Valve is unreachable.
      }
    }
    if (await fresh(copy)) return copy.path;
  }
  final temp = File('${copy.path}.${DateTime.now().microsecondsSinceEpoch}');
  await temp.writeAsString(withSceneCsp(html), flush: true);
  await temp.rename(copy.path);
  return copy.path;
}

/// Opens a benchmark document from the bundle or download cache. Downloaded
/// scenes and inline HTML run under [sceneCsp], and no scene may read other
/// files: on Android a `file://` page with universal file access could read
/// anything in the app's data directory and post it out.
class BenchmarkWebview extends StatefulWidget {
  const BenchmarkWebview({
    super.key,
    this.path,
    this.assetPath,
    this.html,
    this.workshopGun,
    this.onLoaded,
    this.onMessage,
    this.onKey,
    this.onError,
    this.hideOverlays = false,
  }) : assert(
         (path != null ? 1 : 0) +
                 (assetPath != null ? 1 : 0) +
                 (html != null ? 1 : 0) ==
             1,
       );

  final String? path;
  final String? assetPath;
  final String? html;

  /// A Weapon Skin test kind: its Workshop gun is fetched and embedded.
  final String? workshopGun;
  final VoidCallback? onLoaded;
  final ValueChanged<dynamic>? onMessage;

  /// Called with the `KeyboardEvent.key` of each arrow or Enter press made
  /// inside the page. Clicking a scene hands WebView2 the keyboard, so a
  /// caller with its own shortcuts would otherwise stop hearing them.
  /// Windows only. The bridge signs each press with a token the scene never
  /// sees, so a scene cannot post fake ones.
  final ValueChanged<String>? onKey;
  final ValueChanged<String>? onError;

  /// Runs [sceneOverlayHider] in the page, so nothing the scene draws over
  /// its own canvas shows. The arena sets it while voting.
  final bool hideOverlays;

  static bool get supported =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.windows ||
        TargetPlatform.android ||
        TargetPlatform.iOS => true,
        _ => false,
      };

  @override
  State<BenchmarkWebview> createState() => _BenchmarkWebviewState();
}

class _BenchmarkWebviewState extends State<BenchmarkWebview> {
  StreamSubscription<dynamic>? _messages;
  Timer? _loadedFallback;
  bool _loadedFired = false;
  bool _failed = false;
  String? _error;
  int _generation = 0;

  /// The [sandboxedScene] copy of [BenchmarkWebview.path], once written.
  String? _scenePath;
  int _preparing = 0;

  // The documents already use WebView2's messaging API. Supplying its mobile
  // equivalent here keeps the benchmark files identical on every platform.
  static const _messageBridge = r'''
(() => {
  const pending = [];
  let ready = !!(window.flutter_inappwebview &&
    window.flutter_inappwebview._platformReady);
  const send = value => {
    const bridge = window.flutter_inappwebview;
    if (!ready || !bridge || typeof bridge.callHandler !== 'function') {
      return false;
    }
    bridge.callHandler('lumaBenchmark', value);
    return true;
  };
  window.chrome = window.chrome || {};
  window.chrome.webview = window.chrome.webview || {};
  window.chrome.webview.postMessage = value => {
    if (!send(value)) pending.push(value);
  };
  window.addEventListener('flutterInAppWebViewPlatformReady', () => {
    ready = true;
    while (pending.length && send(pending[0])) pending.shift();
  });
})();
''';

  static const _forwardedKeys = {
    'ArrowLeft',
    'ArrowRight',
    'ArrowDown',
    'Enter',
  };

  final String _keyToken = List.generate(
    4,
    (_) => Random.secure().nextInt(1 << 32).toRadixString(36),
  ).join();

  String get _keyBridge =>
      '''
(() => {
  const webview = window.chrome && window.chrome.webview;
  if (!webview) return;
  const post = webview.postMessage.bind(webview);
  const keys = ${jsonEncode(_forwardedKeys.toList())};
  const token = ${jsonEncode(_keyToken)};
  window.addEventListener('keydown', e => {
    if (!e.isTrusted || e.repeat || e.ctrlKey || e.altKey || e.metaKey ||
        e.shiftKey || !keys.includes(e.key)) return;
    const t = e.target;
    if (t && (t.isContentEditable || t.tagName === 'TEXTAREA' ||
        t.tagName === 'SELECT' || (t.tagName === 'INPUT' &&
        !['range', 'checkbox', 'radio', 'button']
          .includes((t.type || '').toLowerCase())))) return;
    post({lumaKey: e.key, token});
  }, true);
})();
''';

  void _onWindowsMessage(dynamic message) {
    if (!mounted) return;
    if (message is Map && message.containsKey('lumaKey')) {
      final key = message['lumaKey'];
      if (message['token'] == _keyToken &&
          key is String &&
          _forwardedKeys.contains(key)) {
        widget.onKey?.call(key);
      }
      return;
    }
    widget.onMessage?.call(message);
  }

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(BenchmarkWebview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.assetPath != widget.assetPath ||
        oldWidget.html != widget.html ||
        oldWidget.workshopGun != widget.workshopGun) {
      _loadedFallback?.cancel();
      unawaited(_messages?.cancel());
      _messages = null;
      _loadedFired = false;
      _failed = false;
      _error = null;
      if (oldWidget.path != widget.path ||
          oldWidget.workshopGun != widget.workshopGun) {
        _prepare();
      }
    }
  }

  void _prepare() {
    final path = widget.path;
    final generation = ++_preparing;
    _scenePath = null;
    if (path == null || !BenchmarkWebview.supported) return;
    sandboxedScene(
      path,
      workshopAwp: switch (widget.workshopGun) {
        final kind? => () => loadWorkshopMesh(kind),
        null => null,
      },
    ).then(
      (copy) {
        if (mounted && generation == _preparing) {
          setState(() => _scenePath = copy);
        }
      },
      onError: (Object error) {
        if (mounted && generation == _preparing) _fail('$error');
      },
    );
  }

  void _loadStarted() {
    if (_loadedFired || _failed) return;
    _loadedFallback?.cancel();
    _loadedFallback = Timer(const Duration(seconds: 8), _loaded);
  }

  void _loaded() {
    _loadedFallback?.cancel();
    if (!mounted || _loadedFired || _failed) return;
    _loadedFired = true;
    widget.onLoaded?.call();
  }

  void _fail(String message) {
    _loadedFallback?.cancel();
    if (!mounted || _failed) return;
    _loaded();
    _failed = true;
    if (widget.onError case final onError?) {
      onError(message);
    } else {
      setState(() => _error = message);
    }
  }

  void _retry() {
    setState(() {
      _generation++;
      _loadedFired = false;
      _failed = false;
      _error = null;
    });
    if (_scenePath == null) _prepare();
  }

  @override
  Widget build(BuildContext context) {
    if (!BenchmarkWebview.supported) return const SizedBox.shrink();
    if (_error case final error?) {
      final t = L.of(context);
      return LumaEmptyState(
        icon: Icons.error_outline_rounded,
        title: t.commonError,
        subtitle: t.commonErrorDetail(error),
        action: FilledButton.icon(
          onPressed: _retry,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(t.commonRetry),
        ),
      );
    }
    final path = _scenePath;
    if (widget.path != null && path == null) return const SizedBox.shrink();
    final html = widget.html == null ? null : withSceneCsp(widget.html!);
    final sourceKey = ValueKey((
      widget.path,
      widget.assetPath,
      widget.html,
      _generation,
    ));
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return WindowsWebview(
        key: sourceKey,
        fileUrl: html == null
            ? Uri.file(path ?? windowsAssetPath(widget.assetPath!)).toString()
            : null,
        html: html,
        onLoaded: _loaded,
        onController:
            widget.onMessage == null &&
                widget.onKey == null &&
                !widget.hideOverlays
            ? null
            : (controller) async {
                if (widget.hideOverlays) {
                  await controller.addScriptToExecuteOnDocumentCreated(
                    sceneOverlayHider,
                  );
                }
                if (widget.onMessage == null && widget.onKey == null) return;
                unawaited(_messages?.cancel());
                _messages = controller.webMessage.listen(
                  _onWindowsMessage,
                  onError: (Object _) {},
                );
                if (widget.onKey != null) {
                  await controller.addScriptToExecuteOnDocumentCreated(
                    _keyBridge,
                  );
                }
              },
      );
    }
    return InAppWebView(
      key: sourceKey,
      initialFile: widget.assetPath,
      initialUrlRequest: path == null
          ? null
          : URLRequest(url: WebUri(Uri.file(path).toString())),
      initialData: html == null ? null : InAppWebViewInitialData(data: html),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        hardwareAcceleration: true,
        supportZoom: false,
        allowFileAccess: html == null,
        allowContentAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        allowingReadAccessTo: path == null
            ? null
            : WebUri(Uri.file(path).toString()),
      ),
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      initialUserScripts: widget.onMessage == null && !widget.hideOverlays
          ? null
          : UnmodifiableListView([
              if (widget.onMessage != null)
                UserScript(
                  source: _messageBridge,
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                ),
              if (widget.hideOverlays)
                UserScript(
                  source: sceneOverlayHider,
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                ),
            ]),
      onWebViewCreated: (controller) {
        if (widget.onMessage == null) return;
        controller.addJavaScriptHandler(
          handlerName: 'lumaBenchmark',
          callback: (arguments) {
            if (mounted && arguments.isNotEmpty) {
              widget.onMessage?.call(arguments.first);
            }
            return null;
          },
        );
      },
      onLoadStart: (_, _) => _loadStarted(),
      onLoadStop: (_, _) => _loaded(),
      onReceivedError: (_, request, error) {
        if (request.isForMainFrame == true) _fail(error.description);
      },
      onReceivedHttpError: (_, request, response) {
        if (request.isForMainFrame == true) {
          _fail(response.reasonPhrase ?? 'HTTP ${response.statusCode}');
        }
      },
    );
  }

  @override
  void dispose() {
    _loadedFallback?.cancel();
    unawaited(_messages?.cancel());
    super.dispose();
  }
}
