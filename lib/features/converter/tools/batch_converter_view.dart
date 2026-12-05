import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../batch/batch_image.dart';
import '../batch/batch_io.dart';
import '../batch/batch_plan.dart';
import '../batch/batch_runner.dart';
import '../converter_widgets.dart';
import '../image_convert.dart';
import '../media/ffmpeg_service.dart';
import '../media/ffmpeg_setup.dart';
import '../media/media_formats.dart';

/// Converts many files at once: whole folders or a handful of picked files,
/// each sorted into pictures, audio or video and given that kind's target.
class BatchConverterView extends StatefulWidget {
  const BatchConverterView({super.key, required this.onBack, this.io});

  final VoidCallback onBack;

  /// Replaces the disk and ffmpeg in tests.
  final BatchIo? io;

  @override
  State<BatchConverterView> createState() => _BatchConverterViewState();
}

class _BatchConverterViewState extends State<BatchConverterView> {
  late final BatchRunner _runner;
  final _nameCtrl = TextEditingController(text: BatchNaming.defaultTemplate);

  BatchSettings _settings = const BatchSettings();
  bool _recursive = true;
  bool? _ffmpegReady;
  bool _scanning = false;
  bool _ranOnce = false;
  String? _notice;

  String _svgFailed = '';
  String _unreadable = '';

  @override
  void initState() {
    super.initState();
    _runner = BatchRunner(
      io: widget.io ?? LocalBatchIo(),
      encodeImage: (bytes, source, target, quality) => encodeBatchImage(
        bytes,
        source,
        target,
        quality,
        svgFailedMessage: _svgFailed,
        unreadableMessage: _unreadable,
      ),
    )..addListener(_onRunnerChanged);
    _checkFfmpeg();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = L.of(context);
    _svgFailed = t.pictureConvRasterizeFailed;
    _unreadable = t.converterImageCouldNotRead;
  }

  @override
  void dispose() {
    _runner
      ..removeListener(_onRunnerChanged)
      ..dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _onRunnerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _checkFfmpeg() async {
    final ready = await Ffmpeg.available();
    if (!mounted) return;
    setState(() => _ffmpegReady = ready);
  }

  static final _allExtensions = [
    ...ImageConvert.inputExtensions,
    ...kAudioInputExtensions,
    ...kVideoInputExtensions,
  ];

  Future<void> _addFiles() async {
    final result = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: _allExtensions,
    );
    if (result == null) return;
    final paths = [
      for (final f in result.files)
        if (f.path != null) f.path!,
    ];
    final sources = await batchSourcesFromPaths(paths);
    _queue(sources);
  }

  Future<void> _addFolder() async {
    final path = await FilePicker.getDirectoryPath();
    if (path == null || !mounted) return;
    setState(() {
      _scanning = true;
      _notice = null;
    });
    List<BatchSource> sources;
    try {
      sources = await scanBatchFolder(path, recursive: _recursive);
    } catch (_) {
      sources = const [];
    }
    if (!mounted) return;
    setState(() => _scanning = false);
    _queue(sources);
  }

  void _queue(List<BatchSource> sources) {
    if (!mounted) return;
    final added = _runner.add(sources);
    setState(() {
      _notice = added == 0 ? L.of(context).batchConvNothingAdded : null;
      if (added > 0) _ranOnce = false;
    });
  }

  Future<void> _pickOutputFolder() async {
    final path = await FilePicker.getDirectoryPath();
    if (path == null || !mounted) return;
    setState(() => _settings = _settings.copyWith(outputFolder: path));
  }

  void _setSettings(BatchSettings next) => setState(() => _settings = next);

  void _insertToken(String token) {
    final sel = _nameCtrl.selection;
    final text = _nameCtrl.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(start, end, token);
    _nameCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    _setSettings(_settings.copyWith(nameTemplate: next));
  }

  Future<void> _start() async {
    setState(() {
      _notice = null;
      _ranOnce = true;
    });
    await _runner.run(_settings);
  }

  bool get _needsFfmpeg => _runner.items.any(
        (i) =>
            !i.finished &&
            (i.source.kind == BatchKind.audio ||
                i.source.kind == BatchKind.video),
      );

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final items = _runner.items;
    final running = _runner.running;
    final kinds = _runner.kinds;
    final pending = _runner.pending;
    final ffmpegMissing = _ffmpegReady == false && _needsFfmpeg;
    final canStart = !running &&
        pending > 0 &&
        _settings.hasDestination &&
        !ffmpegMissing &&
        !_scanning;

    return ToolScaffold(
      icon: Icons.dynamic_feed_rounded,
      title: t.converterHubBatchTitle,
      subtitle: t.batchConvSubtitle,
      onBack: widget.onBack,
      children: [
        if (ffmpegMissing) ...[
          FfmpegSetup(onReady: () => setState(() => _ffmpegReady = true)),
          const SizedBox(height: 16),
        ],
        if (items.isEmpty)
          ConverterDropZone(
            onTap: _addFiles,
            icon: Icons.library_add_outlined,
            title: t.batchConvEmptyTitle,
            subtitle: t.batchConvEmptySubtitle,
          ),
        const SizedBox(height: 12),
        _AddRow(
          enabled: !running && !_scanning,
          scanning: _scanning,
          recursive: _recursive,
          onAddFiles: _addFiles,
          onAddFolder: _addFolder,
          onRecursive: (v) => setState(() => _recursive = v),
        ),
        if (_notice != null) ...[
          const SizedBox(height: 12),
          ConverterBanner(
            icon: Icons.info_outline_rounded,
            color: luma.accent,
            message: _notice!,
          ),
        ],
        if (items.isNotEmpty) ...[
          const SizedBox(height: 16),
          _QueueCard(
            runner: _runner,
            settings: _settings,
          ),
          const SizedBox(height: 16),
          _TargetsCard(
            kinds: kinds,
            settings: _settings,
            enabled: !running,
            onChanged: _setSettings,
          ),
          const SizedBox(height: 16),
          _OutputCard(
            settings: _settings,
            enabled: !running,
            nameCtrl: _nameCtrl,
            example: _example(),
            onChanged: _setSettings,
            onPickFolder: _pickOutputFolder,
            onToken: _insertToken,
          ),
          const SizedBox(height: 16),
          if (running)
            _ProgressCard(runner: _runner)
          else
            ConverterPrimaryButton(
              label: t.batchConvStart(pending),
              icon: Icons.bolt_rounded,
              loading: false,
              onTap: canStart ? _start : null,
            ),
          if (!running && _ranOnce) ...[
            const SizedBox(height: 16),
            _SummaryBanner(
              runner: _runner,
              settings: _settings,
            ),
          ],
        ],
      ],
    );
  }

  String _example() {
    final items = _runner.items;
    final first = items.isEmpty ? null : items.first.source;
    final kind = first?.kind ?? BatchKind.image;
    final name = BatchNaming.render(
      _settings.nameTemplate,
      stem: first?.stem ?? 'photo',
      index: 1,
      total: items.length,
      sourceExtension: first?.extension ?? 'png',
      date: DateTime.now(),
    );
    return '$name.${_settings.targetExtension(kind)}';
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({
    required this.enabled,
    required this.scanning,
    required this.recursive,
    required this.onAddFiles,
    required this.onAddFolder,
    required this.onRecursive,
  });

  final bool enabled;
  final bool scanning;
  final bool recursive;
  final VoidCallback onAddFiles;
  final VoidCallback onAddFolder;
  final ValueChanged<bool> onRecursive;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _SmallButton(
          icon: Icons.note_add_outlined,
          label: t.batchConvAddFiles,
          onTap: enabled ? onAddFiles : null,
        ),
        _SmallButton(
          icon: Icons.create_new_folder_outlined,
          label: t.batchConvAddFolder,
          onTap: enabled ? onAddFolder : null,
          busy: scanning,
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: recursive,
              onChanged: enabled ? onRecursive : null,
            ),
            const SizedBox(width: 4),
            Text(
              t.batchConvIncludeSubfolders,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
          ],
        ),
      ],
    );
  }
}

class _QueueCard extends StatelessWidget {
  const _QueueCard({required this.runner, required this.settings});

  final BatchRunner runner;
  final BatchSettings settings;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final items = runner.items;
    final running = runner.running;
    final hasFinished = items.any((i) => i.finished);
    return ConverterCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                t.batchConvFileCount(items.length),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              for (final k in runner.kinds) ...[
                FormatChip(
                  label:
                      '${_kindLabel(t, k)} ${items.where((i) => i.source.kind == k).length}',
                ),
                const SizedBox(width: 6),
              ],
              const Spacer(),
              if (!running && hasFinished)
                ConverterTextButton(
                  label: t.batchConvClearFinished,
                  onTap: runner.clearFinished,
                ),
              if (!running)
                ConverterTextButton(
                  label: t.commonClear,
                  onTap: runner.clear,
                ),
            ],
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: items.length,
              itemBuilder: (context, i) => _QueueRow(
                item: items[i],
                targetLabel:
                    settings.targetExtension(items[i].source.kind!).toUpperCase(),
                onRemove: running ? null : () => runner.remove(items[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.item,
    required this.targetLabel,
    required this.onRemove,
  });

  final BatchItem item;
  final String targetLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final source = item.source;
    final (Widget status, Color tone) = switch (item.status) {
      BatchItemStatus.queued => (
          Text(t.batchConvWaiting,
              style: TextStyle(color: luma.textMuted, fontSize: 12)),
          luma.textMuted,
        ),
      BatchItemStatus.working => (
          Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(luma.accent),
              ),
            ),
            const SizedBox(width: 6),
            Text(t.batchConvWorking,
                style: TextStyle(color: luma.accent, fontSize: 12)),
          ]),
          luma.accent,
        ),
      BatchItemStatus.done => (
          Text(
            t.batchConvSizeChange(
              formatBytes(source.size),
              formatBytes(item.outputSize ?? 0),
            ),
            style: TextStyle(color: luma.success, fontSize: 12),
          ),
          luma.success,
        ),
      BatchItemStatus.skipped => (
          Text(
            item.skipReason == BatchSkipReason.unreadable
                ? t.batchConvSkippedUnreadable
                : t.batchConvSkippedSame,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
          luma.textMuted,
        ),
      BatchItemStatus.failed => (
          Icon(Icons.error_outline_rounded, color: luma.danger, size: 16),
          luma.danger,
        ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(_kindIcon(source.kind!), color: tone, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textPrimary, fontSize: 13),
                ),
                if (item.status == BatchItemStatus.failed && item.error != null)
                  Text(
                    item.error!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.danger, fontSize: 11.5),
                  )
                else if (source.relativeDir.isNotEmpty)
                  Text(
                    source.relativeDir,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (item.status == BatchItemStatus.queued) ...[
            FormatChip(label: '${source.extension.toUpperCase()} → $targetLabel'),
            const SizedBox(width: 8),
          ],
          status,
          SizedBox(
            width: 32,
            child: onRemove == null
                ? null
                : IconButton(
                    tooltip: t.commonRemove,
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    onPressed: onRemove,
                    icon: Icon(Icons.close_rounded, color: luma.textMuted),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TargetsCard extends StatelessWidget {
  const _TargetsCard({
    required this.kinds,
    required this.settings,
    required this.enabled,
    required this.onChanged,
  });

  final Set<BatchKind> kinds;
  final BatchSettings settings;
  final bool enabled;
  final ValueChanged<BatchSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final qualityLabels = [
      t.convMediaQualitySmaller,
      t.convMediaQualityBalanced,
      t.convMediaQualityHigh,
    ];
    final sections = <Widget>[];

    void addSection(BatchKind kind, List<Widget> body) {
      if (sections.isNotEmpty) sections.add(const SizedBox(height: 20));
      sections
        ..add(Row(children: [
          Icon(_kindIcon(kind), color: luma.accent, size: 18),
          const SizedBox(width: 8),
          Text(
            _kindLabel(t, kind),
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            t.convMediaConvertTo,
            style: TextStyle(color: luma.textMuted, fontSize: 12.5),
          ),
        ]))
        ..add(const SizedBox(height: 10))
        ..addAll(body);
    }

    if (kinds.contains(BatchKind.image)) {
      addSection(BatchKind.image, [
        _Pills(
          labels: [for (final f in ImageConvert.targets) f.label],
          selected: ImageConvert.targets.indexOf(settings.imageTarget),
          onSelect: enabled
              ? (i) => onChanged(
                  settings.copyWith(imageTarget: ImageConvert.targets[i]))
              : null,
        ),
        if (settings.imageTarget == PictureFormat.jpg) ...[
          const SizedBox(height: 10),
          Row(children: [
            Text(t.convMediaQuality,
                style: TextStyle(color: luma.textSecondary, fontSize: 13)),
            Expanded(
              child: Slider(
                value: settings.jpgQuality.toDouble(),
                min: 10,
                max: 100,
                divisions: 90,
                onChanged: enabled
                    ? (v) => onChanged(settings.copyWith(jpgQuality: v.round()))
                    : null,
              ),
            ),
            Text('${settings.jpgQuality}',
                style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ]),
        ],
      ]);
    }

    if (kinds.contains(BatchKind.audio)) {
      addSection(BatchKind.audio, [
        _Pills(
          labels: [for (final f in kAudioTargets) f.label],
          selected: settings.audioTarget,
          onSelect: enabled
              ? (i) => onChanged(settings.copyWith(audioTarget: i))
              : null,
        ),
        if (settings.audioFormat.hasQuality) ...[
          const SizedBox(height: 10),
          _Pills(
            labels: qualityLabels,
            selected: settings.audioQuality,
            expand: true,
            onSelect: enabled
                ? (i) => onChanged(settings.copyWith(audioQuality: i))
                : null,
          ),
        ],
      ]);
    }

    if (kinds.contains(BatchKind.video)) {
      addSection(BatchKind.video, [
        _Pills(
          labels: [for (final f in kVideoTargets) f.label],
          selected: settings.videoTarget,
          onSelect: enabled
              ? (i) => onChanged(settings.copyWith(videoTarget: i))
              : null,
        ),
        if (settings.videoFormat.hasQuality) ...[
          const SizedBox(height: 10),
          _Pills(
            labels: qualityLabels,
            selected: settings.videoQuality,
            expand: true,
            onSelect: enabled
                ? (i) => onChanged(settings.copyWith(videoQuality: i))
                : null,
          ),
        ],
      ]);
    }

    sections
      ..add(const SizedBox(height: 14))
      ..add(_SwitchRow(
        label: t.batchConvSkipSame,
        value: settings.skipSameFormat,
        onChanged: enabled
            ? (v) => onChanged(settings.copyWith(skipSameFormat: v))
            : null,
      ));

    return ConverterCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: sections,
      ),
    );
  }
}

class _OutputCard extends StatelessWidget {
  const _OutputCard({
    required this.settings,
    required this.enabled,
    required this.nameCtrl,
    required this.example,
    required this.onChanged,
    required this.onPickFolder,
    required this.onToken,
  });

  final BatchSettings settings;
  final bool enabled;
  final TextEditingController nameCtrl;
  final String example;
  final ValueChanged<BatchSettings> onChanged;
  final VoidCallback onPickFolder;
  final ValueChanged<String> onToken;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final toFolder = settings.outputMode == BatchOutputMode.folder;
    final label = TextStyle(
      color: luma.textSecondary,
      fontSize: 13,
      fontWeight: FontWeight.w500,
    );
    final tokens = [
      ('{name}', t.batchConvTokenName),
      ('{n}', t.batchConvTokenNumber),
      ('{ext}', t.batchConvTokenExt),
      ('{date}', t.batchConvTokenDate),
    ];

    return ConverterCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.batchConvSaveTo, style: label),
          const SizedBox(height: 10),
          _Pills(
            labels: [t.batchConvSaveToFolder, t.batchConvSaveBeside],
            selected: toFolder ? 0 : 1,
            expand: true,
            onSelect: enabled
                ? (i) => onChanged(settings.copyWith(
                      outputMode: i == 0
                          ? BatchOutputMode.folder
                          : BatchOutputMode.besideOriginals,
                    ))
                : null,
          ),
          if (toFolder) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.folder_outlined, color: luma.textMuted, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    settings.outputFolder ?? t.batchConvNoFolder,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: settings.outputFolder == null
                          ? luma.textMuted
                          : luma.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _SmallButton(
                  icon: Icons.drive_folder_upload_outlined,
                  label: t.batchConvPickFolder,
                  onTap: enabled ? onPickFolder : null,
                ),
              ],
            ),
            const SizedBox(height: 6),
            _SwitchRow(
              label: t.batchConvKeepStructure,
              value: settings.keepStructure,
              onChanged: enabled
                  ? (v) => onChanged(settings.copyWith(keepStructure: v))
                  : null,
            ),
          ],
          const SizedBox(height: 16),
          Text(t.batchConvFileNames, style: label),
          const SizedBox(height: 10),
          TextField(
            controller: nameCtrl,
            enabled: enabled,
            style: TextStyle(color: luma.textPrimary, fontSize: 14),
            decoration: InputDecoration(
              isDense: true,
              hintText: BatchNaming.defaultTemplate,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onChanged: (v) => onChanged(settings.copyWith(nameTemplate: v)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (token, meaning) in tokens)
                Tooltip(
                  message: meaning,
                  child: _SmallButton(
                    label: '$token  $meaning',
                    onTap: enabled ? () => onToken(token) : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            t.batchConvExample(example),
            style: TextStyle(color: luma.textMuted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.runner});

  final BatchRunner runner;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final (:finished, :total) = runner.runProgress;
    final progress = total == 0 ? 0.0 : finished / total;
    return ConverterCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                t.batchConvProgress(finished, total),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (runner.cancelRequested)
                Text(
                  t.batchConvStopping,
                  style: TextStyle(color: luma.textMuted, fontSize: 13),
                )
              else
                ConverterTextButton(
                  label: t.batchConvStop,
                  onTap: runner.cancel,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: luma.surfaceHover,
              valueColor: AlwaysStoppedAnimation(luma.accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryBanner extends StatelessWidget {
  const _SummaryBanner({required this.runner, required this.settings});

  final BatchRunner runner;
  final BatchSettings settings;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final done = runner.count(BatchItemStatus.done);
    final skipped = runner.count(BatchItemStatus.skipped);
    final failed = runner.count(BatchItemStatus.failed);
    final totals = runner.totals;
    final message = StringBuffer(t.batchConvSummary(done, skipped, failed));
    if (done > 0) {
      message
        ..write('\n')
        ..write(t.batchConvSizeChange(
          formatBytes(totals.input),
          formatBytes(totals.output),
        ));
    }
    final folder = settings.outputMode == BatchOutputMode.folder
        ? settings.outputFolder
        : null;
    return ConverterBanner(
      icon: failed > 0
          ? Icons.error_outline_rounded
          : Icons.check_circle_outline_rounded,
      color: failed > 0 ? luma.danger : luma.success,
      message: message.toString(),
      trailing: folder == null || done == 0
          ? null
          : ConverterTextButton(
              label: t.batchConvOpenFolder,
              onTap: () => revealBatchFolder(folder),
            ),
    );
  }
}

class _Pills extends StatelessWidget {
  const _Pills({
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.expand = false,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int>? onSelect;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final pills = [
      for (var i = 0; i < labels.length; i++)
        _Pill(
          label: labels[i],
          selected: i == selected,
          onTap: onSelect == null ? null : () => onSelect!(i),
        ),
    ];
    if (!expand) {
      return Wrap(spacing: 8, runSpacing: 8, children: pills);
    }
    return Row(
      children: [
        for (var i = 0; i < pills.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: pills[i]),
        ],
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor:
          onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? luma.accentSubtle : luma.surfaceHover,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? luma.accent : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? luma.accent : luma.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final enabled = onTap != null;
    final fg = enabled ? luma.textPrimary : luma.textMuted;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: luma.surfaceHover,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(luma.accent),
                  ),
                )
              else if (icon != null)
                Icon(icon, color: fg, size: 16),
              if (busy || icon != null) const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: luma.textSecondary, fontSize: 13),
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

IconData _kindIcon(BatchKind kind) => switch (kind) {
      BatchKind.image => Icons.image_outlined,
      BatchKind.audio => Icons.music_note_rounded,
      BatchKind.video => Icons.videocam_outlined,
    };

String _kindLabel(L t, BatchKind kind) => switch (kind) {
      BatchKind.image => t.batchConvKindImage,
      BatchKind.audio => t.batchConvKindAudio,
      BatchKind.video => t.batchConvKindVideo,
    };
