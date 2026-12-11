import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_file/open_file.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../../media/ffmpeg_service.dart';
import '../../media/ffmpeg_setup.dart';
import '../export/video_exporter.dart';
import '../model/video_project.dart';
import 'editor_widgets.dart';

enum _Stage { checking, setup, choose, working, done, failed }

/// Asks how the video should come out, makes it, and says where it went.
class VideoExportDialog extends StatefulWidget {
  const VideoExportDialog({
    super.key,
    required this.project,
    required this.locale,
  });

  final VideoProject project;
  final String locale;

  @override
  State<VideoExportDialog> createState() => _VideoExportDialogState();
}

class _VideoExportDialogState extends State<VideoExportDialog> {
  _Stage _stage = _Stage.checking;
  int _shortSide = 1080;
  int _fps = 30;
  ExportQuality _quality = ExportQuality.good;

  double _progress = 0;
  ExportCancelToken? _token;
  final Stopwatch _watch = Stopwatch();
  String? _path;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  @override
  void dispose() {
    _token?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final ready = await Ffmpeg.available();
    if (!mounted) return;
    setState(() => _stage = ready ? _Stage.choose : _Stage.setup);
  }

  Future<void> _start() async {
    final t = L.of(context);
    final name = widget.project.name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .trim();
    var path = await FilePicker.saveFile(
      dialogTitle: t.videoMakerExportTitle,
      fileName: '${name.isEmpty ? t.videoMakerTitle : name}.mp4',
      type: FileType.custom,
      allowedExtensions: const ['mp4'],
    );
    if (path == null || !mounted) return;
    if (!path.toLowerCase().endsWith('.mp4')) path = '$path.mp4';

    final token = _token = ExportCancelToken();
    setState(() {
      _stage = _Stage.working;
      _progress = 0;
      _path = path;
      _error = null;
    });
    _watch
      ..reset()
      ..start();
    try {
      await VideoExporter(locale: widget.locale).export(
        widget.project,
        outputPath: path,
        settings: ExportSettings(
          shortSide: _shortSide,
          fps: _fps,
          quality: _quality,
        ),
        token: token,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) setState(() => _stage = _Stage.done);
    } on ExportCancelled {
      if (mounted) setState(() => _stage = _Stage.choose);
    } on FfmpegException catch (e) {
      _fail(e.message);
    } catch (e) {
      _fail('$e');
    } finally {
      _watch.stop();
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.failed;
      _error = message;
    });
  }

  String _qualityName(L t, ExportQuality q) => switch (q) {
        ExportQuality.small => t.videoMakerQualitySmall,
        ExportQuality.good => t.videoMakerQualityGood,
        ExportQuality.best => t.videoMakerQualityBest,
      };

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Dialog(
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: luma.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _stage == _Stage.done
                    ? t.videoMakerExportDone
                    : t.videoMakerExportTitle,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              ...switch (_stage) {
                _Stage.checking => [
                    const SizedBox(height: 24),
                    const Center(child: CircularProgressIndicator()),
                    const SizedBox(height: 24),
                  ],
                _Stage.setup => _setup(t),
                _Stage.choose => _choose(t, luma),
                _Stage.working => _working(t, luma),
                _Stage.done => _done(t, luma),
                _Stage.failed => _failed(t, luma),
              },
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buttons(List<Widget> children) => [
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Flexible(child: children[i]),
            ],
          ],
        ),
      ];

  VmButton _closeButton(String label) => VmButton(
        label: label,
        onTap: () => Navigator.of(context).pop(),
      );

  List<Widget> _setup(L t) => [
        const SizedBox(height: 14),
        FfmpegSetup(onReady: _check),
        ..._buttons([_closeButton(t.commonClose)]),
      ];

  List<Widget> _choose(L t, LumaPalette luma) {
    final size = widget.project.aspect.pixels(_shortSide);
    return [
      VmLabel(t.videoMakerResolution, top: 14),
      VmChoice<int>(
        options: const [720, 1080, 1440],
        selected: _shortSide,
        label: (v) => '${v}p',
        onSelect: (v) => setState(() => _shortSide = v),
      ),
      VmLabel(t.videoMakerSmoothness),
      VmChoice<int>(
        options: const [24, 30, 60],
        selected: _fps,
        label: (v) => '$v fps',
        onSelect: (v) => setState(() => _fps = v),
      ),
      VmLabel(t.videoMakerQuality),
      VmChoice<ExportQuality>(
        options: ExportQuality.values,
        selected: _quality,
        label: (v) => _qualityName(t, v),
        onSelect: (v) => setState(() => _quality = v),
      ),
      const SizedBox(height: 16),
      Text(
        'MP4 · ${size.width.round()} × ${size.height.round()} · '
        '${clockLabel(widget.project.duration)}',
        style: TextStyle(color: luma.textMuted, fontSize: 12.5),
      ),
      ..._buttons([
        _closeButton(t.commonCancel),
        VmButton(
          label: t.commonExport,
          icon: Icons.ios_share_rounded,
          primary: true,
          onTap: _start,
        ),
      ]),
    ];
  }

  List<Widget> _working(L t, LumaPalette luma) {
    final left = _progress > 0.03
        ? _watch.elapsedMilliseconds / 1000 * (1 - _progress) / _progress
        : null;
    return [
      const SizedBox(height: 20),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: _progress == 0 ? null : _progress,
          minHeight: 8,
          backgroundColor: luma.surfaceHover,
          valueColor: AlwaysStoppedAnimation(luma.accent),
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Text(
            '${(_progress * 100).floor()}%',
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          if (left != null)
            Text(
              t.videoMakerTimeLeft(clockLabel(left).split('.').first),
              style: TextStyle(color: luma.textMuted, fontSize: 12.5),
            ),
        ],
      ),
      ..._buttons([
        VmButton(
          label: t.commonCancel,
          onTap: () => _token?.cancel(),
        ),
      ]),
    ];
  }

  List<Widget> _done(L t, LumaPalette luma) => [
        const SizedBox(height: 10),
        Text(
          _path ?? '',
          style: TextStyle(
            color: luma.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        ..._buttons([
          _closeButton(t.commonClose),
          VmButton(
            label: t.videoMakerOpenVideo,
            icon: Icons.play_arrow_rounded,
            primary: true,
            onTap: () => unawaited(OpenFile.open(_path!)),
          ),
        ]),
      ];

  List<Widget> _failed(L t, LumaPalette luma) => [
        const SizedBox(height: 10),
        Text(
          t.videoMakerExportFailed,
          style: TextStyle(color: luma.danger, fontSize: 13.5),
        ),
        const SizedBox(height: 6),
        Text(
          _error ?? '',
          style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
        ),
        ..._buttons([
          _closeButton(t.commonClose),
          VmButton(
            label: t.commonTryAgain,
            primary: true,
            onTap: () => setState(() => _stage = _Stage.choose),
          ),
        ]),
      ];
}
