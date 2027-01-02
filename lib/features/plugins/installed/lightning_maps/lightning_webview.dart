import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../_shared/windows_webview.dart';
import 'lightning_map_url.dart';

class LightningWebviewController {
  Future<void> Function()? _reload;

  Future<void> reload() => _reload?.call() ?? Future.value();
}

/// Hosts the official Blitzortung or LightningMaps.org live map inside an
/// embedded WebView on Windows and Android, with a browser launcher on Linux.
class LightningWebview extends StatefulWidget {
  const LightningWebview({
    super.key,
    required this.uri,
    required this.controller,
    required this.onOpenExternal,
  });

  final Uri uri;
  final LightningWebviewController controller;
  final ValueChanged<Uri> onOpenExternal;

  static bool get supported => !Platform.isLinux;

  @override
  State<LightningWebview> createState() => _LightningWebviewState();
}

class _LightningWebviewState extends State<LightningWebview> {
  WebviewController? _windows;
  InAppWebViewController? _android;
  StreamSubscription<String>? _windowsUrlSub;
  StreamSubscription<LoadingState>? _windowsLoadSub;

  Uri? _lastLoadedUri;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.controller._reload = _reload;
    _lastLoadedUri = widget.uri;
  }

  @override
  void didUpdateWidget(covariant LightningWebview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._reload = null;
      widget.controller._reload = _reload;
    }
    if (oldWidget.uri != widget.uri) {
      unawaited(_navigateTo(oldWidget.uri, widget.uri));
    }
  }

  Future<void> _navigateTo(Uri previous, Uri next) async {
    _lastLoadedUri = next;
    final onlyFragmentChanged =
        previous.removeFragment() == next.removeFragment() &&
        previous.fragment != next.fragment;
    final needsFullReload =
        onlyFragmentChanged && next.host == kBlitzortungHost;

    if (mounted) {
      setState(() {
        _failed = false;
        if (!onlyFragmentChanged || needsFullReload) _loading = true;
      });
    }
    try {
      if (Platform.isWindows) {
        final controller = _windows;
        if (controller == null) return;
        await controller.loadUrl(next.toString());
        if (needsFullReload) await controller.reload();
      } else if (!Platform.isLinux) {
        final controller = _android;
        if (controller == null) return;
        await controller.loadUrl(
          urlRequest: URLRequest(url: WebUri(next.toString())),
        );
        if (needsFullReload) await controller.reload();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _reload() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      if (Platform.isWindows) {
        await _windows?.loadUrl(widget.uri.toString());
        await _windows?.reload();
      } else if (!Platform.isLinux) {
        await _android?.reload();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _attachWindows(WebviewController controller) {
    _windows = controller;
    _windowsUrlSub = controller.url.listen((raw) {
      final uri = Uri.tryParse(raw);
      if (uri == null ||
          const {'about', 'data', 'blob', 'javascript'}.contains(uri.scheme)) {
        return;
      }
      if (isAllowedLightningMapUri(uri)) {
        _lastLoadedUri = uri;
        return;
      }
      final restore = _lastLoadedUri ?? widget.uri;
      unawaited(controller.loadUrl(restore.toString()));
      widget.onOpenExternal(uri);
    });
    _windowsLoadSub = controller.loadingState.listen((state) {
      if (!mounted) return;
      if (state == LoadingState.navigationCompleted) {
        setState(() => _loading = false);
      }
    });
  }

  void _onLoaded() {
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    widget.controller._reload = null;
    unawaited(_windowsUrlSub?.cancel());
    unawaited(_windowsLoadSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;

    if (Platform.isLinux) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: LumaEmptyState(
            icon: Icons.bolt_rounded,
            title: t.lightningMapsLinuxTitle,
            subtitle: t.lightningMapsLinuxSubtitle,
            action: FilledButton.icon(
              onPressed: () => unawaited(
                launchUrl(widget.uri, mode: LaunchMode.externalApplication),
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(t.lightningMapsOpenBrowser),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: Platform.isWindows
              ? WindowsWebview(
                  fileUrl: widget.uri.toString(),
                  onController: _attachWindows,
                  onLoaded: _onLoaded,
                )
              : InAppWebView(
                  initialUrlRequest: URLRequest(
                    url: WebUri(widget.uri.toString()),
                  ),
                  initialSettings: InAppWebViewSettings(
                    useShouldOverrideUrlLoading: true,
                    supportMultipleWindows: false,
                    transparentBackground: true,
                    mediaPlaybackRequiresUserGesture: false,
                  ),
                  onWebViewCreated: (controller) => _android = controller,
                  shouldOverrideUrlLoading: (controller, action) async {
                    final rawUri = action.request.url;
                    final uri = rawUri == null
                        ? null
                        : Uri.tryParse(rawUri.toString());
                    if (uri == null ||
                        !action.isForMainFrame ||
                        isAllowedLightningMapUri(uri)) {
                      return NavigationActionPolicy.ALLOW;
                    }
                    widget.onOpenExternal(uri);
                    return NavigationActionPolicy.CANCEL;
                  },
                  onLoadStop: (controller, url) => _onLoaded(),
                  onReceivedError: (controller, request, error) {
                    if (request.isForMainFrame == true && mounted) {
                      setState(() {
                        _loading = false;
                        _failed = true;
                      });
                    }
                  },
                ),
        ),
        if (_loading)
          IgnorePointer(
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: luma.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: luma.border),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              ),
            ),
          ),
        if (_failed)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LumaCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 32,
                      color: luma.textMuted,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t.lightningMapsMapLoadFailed,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: luma.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(t.commonRetry),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => widget.onOpenExternal(widget.uri),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: Text(t.lightningMapsOpenBrowser),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
