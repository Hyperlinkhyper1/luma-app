import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../tests/ai_benchmark.dart';
import '../tests/ai_benchmark_repository.dart';
import '../tests/benchmark_webview.dart';
import '../tests/cathedral_test_page.dart' show glbViewerFile;
import 'asset_studio_view.dart' show saveStudioFile;

/// The scene kinds the server's "Add models" makes, with the label each is
/// listed under. Both are product names, so neither is translated.
const kGeneratedAssetKinds = {
  'asset_threejs': 'Three.js',
  'asset_blender': 'Blender',
};

String generatedAssetFormat(AiBenchmark asset) =>
    asset.kind == 'asset_blender' ? 'GLB' : 'HTML';

/// One AI-made model: its live 3D view under a header that can save it.
class GeneratedAssetDetail extends StatefulWidget {
  const GeneratedAssetDetail({
    super.key,
    required this.asset,
    required this.repository,
    required this.onBack,
  });

  final AiBenchmark asset;
  final AiBenchmarkRepository repository;
  final VoidCallback onBack;

  @override
  State<GeneratedAssetDetail> createState() => _GeneratedAssetDetailState();
}

class _GeneratedAssetDetailState extends State<GeneratedAssetDetail> {
  late Future<File> _page = _load();
  bool _saving = false;
  bool _shown = false;
  String? _status;
  Timer? _statusTimer;

  bool get _glb => widget.asset.kind == 'asset_blender';

  Future<File> _scene() => widget.repository.sceneFile(
    widget.asset.id,
    extension: _glb ? 'glb' : 'html',
  );

  Future<File> _load() async {
    final scene = await _scene();
    return _glb ? glbViewerFile(scene) : scene;
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  void _flash(String message) {
    _statusTimer?.cancel();
    setState(() => _status = message);
    _statusTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _status = null);
    });
  }

  Future<void> _download() async {
    setState(() => _saving = true);
    try {
      final bytes = await (await _scene()).readAsBytes();
      final stem = widget.asset.id.replaceFirst('${widget.asset.kind}_', '');
      final name = '$stem.${_glb ? 'glb' : 'html'}';
      final path = await saveStudioFile(name, bytes);
      if (mounted && path != null) {
        _flash(L.of(context).aiUsageAssetSaved(name));
      }
    } catch (e) {
      if (mounted) _flash(L.of(context).aiUsageAssetSaveFailed('$e'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final a = widget.asset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(
            children: [
              IconButton(
                tooltip: t.aiUsageAssetBackTooltip,
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      a.model,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _status ??
                          '${kGeneratedAssetKinds[a.kind]} · ${a.description}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _status != null ? luma.accent : luma.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              LumaPrimaryButton(
                label: context.isPhoneWidth
                    ? generatedAssetFormat(a)
                    : _glb
                    ? t.aiUsageAssetDownloadGlb
                    : t.aiUsageAssetDownloadHtml,
                icon: Icons.download_rounded,
                loading: _saving,
                onTap: _saving ? null : _download,
              ),
            ],
          ),
        ),
        Container(height: 1, color: luma.border),
        Expanded(
          child: BenchmarkWebview.supported
              ? _viewer(context)
              : LumaEmptyState(
                  icon: Icons.view_in_ar_rounded,
                  title: t.aiTestNotAvailablePlatform,
                  subtitle: t.aiTestScenePlatformBody(a.model),
                ),
        ),
      ],
    );
  }

  Widget _viewer(BuildContext context) {
    final t = L.of(context);
    return FutureBuilder<File>(
      future: _page,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LumaEmptyState(
            icon: Icons.cloud_off_rounded,
            title: t.aiTestCouldNotLoadModel(widget.asset.model),
            subtitle: t.aiTestLoadFailedBody('${snapshot.error}'),
            action: LumaGhostButton(
              label: t.commonRetry,
              icon: Icons.refresh_rounded,
              onTap: () => setState(() => _page = _load()),
            ),
          );
        }
        final page = snapshot.data;
        return Stack(
          children: [
            if (page != null)
              Positioned.fill(
                child: BenchmarkWebview(
                  path: page.path,
                  onLoaded: () {
                    if (mounted) setState(() => _shown = true);
                  },
                ),
              ),
            if (!_shown) const Center(child: CircularProgressIndicator()),
          ],
        );
      },
    );
  }
}
