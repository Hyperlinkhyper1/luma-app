import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:open_file/open_file.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../office/assistant_workbench.dart';
import '../office/office_document.dart';
import '../office/office_export.dart' show sheetHasHeaderRow;
import 'assistant_picture_panel.dart';
import 'chat_markdown.dart';

/// Below this width the chat has no room for a side panel, so files open
/// full screen instead.
const assistantFilePanelBreakpoint = 1000.0;

/// Shares the chat's layout decision with file links inside the chat. The
/// chat's available width can be smaller than the window's MediaQuery width.
class AssistantFilePanelLayout extends InheritedWidget {
  const AssistantFilePanelLayout({
    super.key,
    required this.sidePanel,
    required super.child,
  });

  final bool sidePanel;

  static bool usesSidePanel(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<AssistantFilePanelLayout>()
          ?.sidePanel ??
      MediaQuery.sizeOf(context).width >= assistantFilePanelBreakpoint;

  @override
  bool updateShouldNotify(AssistantFilePanelLayout oldWidget) =>
      sidePanel != oldWidget.sidePanel;
}

/// Shows [path] in luma's own preview: the side panel when the window is
/// wide enough, a full-screen page otherwise. Falls back to the system's
/// default app when no workbench is in scope.
Future<void> openAssistantFile(BuildContext context, String path) async {
  if (!await File(path).exists()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L.of(context).assistantPreviewNotFound)),
      );
    }
    return;
  }
  if (!context.mounted) return;
  final workbench = AssistantWorkbenchScope.maybeOf(context);
  if (workbench == null) {
    await openAssistantFileExternally(context, path);
    return;
  }
  if (workbench.file?.path != path) await workbench.openPath(path);
  if (!context.mounted) return;
  if (!AssistantFilePanelLayout.usesSidePanel(context)) {
    await showAssistantFilePreview(context, workbench);
  }
}

/// Presents the current session on a narrow screen without reloading it or
/// interrupting the Assistant's work.
Future<void> showAssistantFilePreview(
  BuildContext context,
  AssistantWorkbench workbench,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => Scaffold(
      body: SafeArea(
        child: AssistantFilePanel(
          workbench: workbench,
          onClose: () => Navigator.of(context).maybePop(),
        ),
      ),
    ),
  ),
);

/// Hands [path] to the system. When nothing is registered for its type
/// (ShellExecute's SE_ERR_NOASSOC, "HINSTANCE=31"), Windows is asked to show
/// its "Open with" chooser instead of failing.
Future<void> openAssistantFileExternally(
  BuildContext context,
  String path,
) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  String? error;
  try {
    final result = await OpenFile.open(path);
    if (result.type != ResultType.done) {
      if (Platform.isWindows) {
        await Process.start('rundll32.exe', [
          'shell32.dll,OpenAs_RunDLL',
          path,
        ], mode: ProcessStartMode.detached);
      } else {
        error = result.type == ResultType.noAppToOpen
            ? t.assistantPreviewNoApp
            : result.message;
      }
    }
  } catch (failure) {
    error = '$failure';
  }
  if (error != null) {
    messenger.showSnackBar(SnackBar(content: Text(error)));
  }
}

Future<void> showAssistantFileInFolder(String path) async {
  if (Platform.isWindows) {
    await Process.start('explorer.exe', [
      '/select,',
      path,
    ], mode: ProcessStartMode.detached);
  } else {
    await OpenFile.open(File(path).parent.path);
  }
}

/// The right-hand side panel's width for a window [available] wide.
double assistantFilePanelWidth(double available) =>
    (available * 0.42).clamp(380.0, 860.0);

/// The side panel slot in the wide chat layout: nothing until a file is
/// open, then [AssistantFilePanel] at [assistantFilePanelWidth]. Inside a
/// chat the panel only shows a file that belongs to [conversationId]; with
/// [anyConversation] (the Artifacts and Projects libraries) it shows
/// whatever is open.
class AssistantFilePanelSlot extends StatelessWidget {
  const AssistantFilePanelSlot({
    super.key,
    required this.workbench,
    required this.availableWidth,
    required this.conversationId,
    this.anyConversation = false,
  });
  final AssistantWorkbench workbench;
  final double availableWidth;
  final int? conversationId;
  final bool anyConversation;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: workbench,
    builder: (context, _) {
      final visible = anyConversation
          ? workbench.hasFile
          : workbench.showsIn(conversationId);
      if (!visible) return const SizedBox.shrink();
      return SizedBox(
        width: assistantFilePanelWidth(availableWidth),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: context.luma.border)),
          ),
          child: AssistantFilePanel(
            workbench: workbench,
            onClose: workbench.close,
          ),
        ),
      );
    },
  );
}

/// The file preview: a header with the file and what the model is doing in
/// it, over a rendering of the file that follows every edit live.
class AssistantFilePanel extends StatelessWidget {
  const AssistantFilePanel({
    super.key,
    required this.workbench,
    required this.onClose,
  });
  final AssistantWorkbench workbench;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: workbench,
    builder: (context, _) {
      final file = workbench.file;
      final luma = context.luma;
      final picture = workbench.picture;
      if (picture != null) {
        return ColoredBox(
          color: luma.background,
          child: AssistantPicturePanel(
            key: ValueKey('picture ${picture.conversationId}'),
            workbench: workbench,
            studio: picture,
            onClose: onClose,
          ),
        );
      }
      return ColoredBox(
        color: luma.background,
        child: file == null
            ? const SizedBox.shrink()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PanelHeader(
                    workbench: workbench,
                    file: file,
                    onClose: onClose,
                  ),
                  Divider(height: 1, color: luma.border),
                  Expanded(
                    child: _PanelBody(
                      key: ValueKey(file.path),
                      workbench: workbench,
                      file: file,
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

IconData _iconFor(AssistantPreviewFile file) => switch (file.officeKind) {
  OfficeKind.docx => Icons.description_outlined,
  OfficeKind.pptx => Icons.slideshow_outlined,
  OfficeKind.xlsx => Icons.grid_on_rounded,
  null => switch (file.extension) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'png' || 'jpg' || 'jpeg' || 'webp' || 'svg' => Icons.image_outlined,
    _ => Icons.insert_drive_file_outlined,
  },
};

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.workbench,
    required this.file,
    required this.onClose,
  });
  final AssistantWorkbench workbench;
  final AssistantPreviewFile file;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final textTheme = Theme.of(context).textTheme;
    final status = _statusText(context);
    final saveError = workbench.session?.saveError;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 6, 8),
      child: Row(
        children: [
          Icon(_iconFor(file), size: 18, color: luma.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (status != null || saveError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        if (saveError == null && workbench.modelActive) ...[
                          AssistantPulseDot(color: luma.accent),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            saveError != null
                                ? t.assistantPreviewSaveError
                                : status!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: saveError != null
                                  ? luma.warning
                                  : luma.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: t.assistantPreviewOpenExternally,
            icon: Icon(
              Icons.open_in_new_rounded,
              size: 18,
              color: luma.textSecondary,
            ),
            onPressed: () => openAssistantFileExternally(context, file.path),
          ),
          if (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
            IconButton(
              tooltip: t.assistantPreviewShowInFolder,
              icon: Icon(
                Icons.folder_open_outlined,
                size: 18,
                color: luma.textSecondary,
              ),
              onPressed: () => showAssistantFileInFolder(file.path),
            ),
          IconButton(
            tooltip: t.assistantPreviewClose,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: luma.textSecondary,
            ),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }

  String? _statusText(BuildContext context) {
    final t = L.of(context);
    final session = workbench.session;
    final focus = workbench.focus;
    if (!workbench.modelActive || session == null) return null;
    if (focus == null) return t.assistantPreviewWorking;
    if (focus.start < 0) return t.assistantPreviewReadingOutline;
    final part = _partLabel(context, session.document, focus);
    return switch (focus.activity) {
      OfficeActivity.reading => t.assistantPreviewReading(part),
      OfficeActivity.writing => t.assistantPreviewWriting(part),
      OfficeActivity.deleting => t.assistantPreviewDeleting(part),
    };
  }

  static String _partLabel(
    BuildContext context,
    OfficeDocument document,
    OfficeFocus focus,
  ) {
    final t = L.of(context);
    String range(int a, int? b) => b == null ? '${a + 1}' : '${a + 1}–${b + 1}';
    switch (document.kind) {
      case OfficeKind.docx:
        return t.assistantPreviewPartBlock(range(focus.start, focus.end));
      case OfficeKind.pptx:
        return t.assistantPreviewPartSlide(range(focus.start, focus.end));
      case OfficeKind.xlsx:
        final sheet = focus.start < document.sheets.length
            ? document.sheets[focus.start].name
            : '';
        final from = focus.cellStart;
        if (from == null) return sheet;
        final to = focus.cellEnd ?? from;
        final cells = from == to
            ? cellName(from.$1, from.$2)
            : '${cellName(from.$1, from.$2)}:${cellName(to.$1, to.$2)}';
        return '$sheet!$cells';
    }
  }
}

class AssistantPulseDot extends StatefulWidget {
  const AssistantPulseDot({super.key, required this.color});
  final Color color;
  @override
  State<AssistantPulseDot> createState() => AssistantPulseDotState();
}

class AssistantPulseDotState extends State<AssistantPulseDot>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.35, end: 1.0).animate(_controller),
    child: Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
    ),
  );
}

class _PanelBody extends StatelessWidget {
  const _PanelBody({super.key, required this.workbench, required this.file});
  final AssistantWorkbench workbench;
  final AssistantPreviewFile file;

  @override
  Widget build(BuildContext context) {
    final session = workbench.session;
    if (session != null) {
      final document = session.document;
      return switch (document.kind) {
        OfficeKind.docx => _WordView(
          document: document,
          imagesDir: AssistantWorkbench.imagesDir(session.file.path),
          focus: workbench.focus,
          revision: workbench.revision,
        ),
        OfficeKind.pptx => _SlidesView(
          document: document,
          focus: workbench.focus,
          revision: workbench.revision,
        ),
        OfficeKind.xlsx => _SheetView(
          document: document,
          focus: workbench.focus,
          revision: workbench.revision,
        ),
      };
    }
    return switch (file.extension) {
      'png' || 'jpg' || 'jpeg' || 'webp' => InteractiveViewer(
        maxScale: 6,
        child: Center(child: Image.file(File(file.path))),
      ),
      'svg' => InteractiveViewer(
        maxScale: 6,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SvgPicture.file(File(file.path)),
          ),
        ),
      ),
      'pdf' => _PdfView(path: file.path),
      'txt' ||
      'md' ||
      'csv' ||
      'json' ||
      'html' ||
      'xml' ||
      'log' => _TextView(path: file.path, markdown: file.extension == 'md'),
      _ => _Unsupported(file: file),
    };
  }
}

class _Unsupported extends StatelessWidget {
  const _Unsupported({required this.file});
  final AssistantPreviewFile file;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_iconFor(file), size: 40, color: luma.textMuted),
            const SizedBox(height: 12),
            Text(
              t.assistantPreviewUnsupported,
              textAlign: TextAlign.center,
              style: TextStyle(color: luma.textSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: () => openAssistantFileExternally(context, file.path),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(t.assistantPreviewOpenExternally),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ paper

/// Word and PDF pages are always white paper with dark ink, whatever the
/// app theme, like the documents they stand for.
const _paper = Color(0xffffffff);
const _ink = Color(0xff1f2937);
const _inkSoft = Color(0xff4b5563);
const _heading = Color(0xff1f3a5f);
const _rule = Color(0xffbfc7d5);
const _tableHead = Color(0xffe7eef8);

class _Paper extends StatelessWidget {
  const _Paper({required this.child});
  final Widget child;

  static const _maxWidth = 780.0;
  static const _sideMargin = 16.0;

  /// A4's height over its width, so a sheet is a whole page even when the
  /// text on it is short.
  static const _a4Ratio = 297 / 210;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = math.min(
        _maxWidth,
        math.max(0.0, constraints.maxWidth - 2 * _sideMargin),
      );
      return Center(child: _sheet(width));
    },
  );

  Widget _sheet(double width) => SizedBox(
    width: width + 2 * _sideMargin,
    child: Container(
      margin: const EdgeInsets.fromLTRB(_sideMargin, 18, _sideMargin, 18),
      padding: const EdgeInsets.fromLTRB(44, 48, 44, 56),
      constraints: BoxConstraints(minHeight: width * _a4Ratio),
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _ink, fontSize: 14, height: 1.45),
        child: child,
      ),
    ),
  );
}

TextSpan _inlineSpan(String text, TextStyle style) => TextSpan(
  style: style,
  children: [
    for (final run in parseInline(text))
      TextSpan(
        text: run.text,
        style: TextStyle(
          fontWeight: run.bold ? FontWeight.w700 : null,
          fontStyle: run.italic ? FontStyle.italic : null,
        ),
      ),
  ],
);

/// Outlines the part the model is on, labelled with what it is doing, and
/// briefly tints parts that just changed.
class _FocusFrame extends StatelessWidget {
  const _FocusFrame({
    super.key,
    required this.focused,
    this.showTag = true,
    required this.activity,
    required this.child,
  });
  final bool focused;

  /// Only the first part of a range carries the label.
  final bool showTag;
  final OfficeActivity? activity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final color = activity == OfficeActivity.reading
        ? const Color(0xff0ea5e9)
        : luma.accent;
    final reduce = MediaQuery.of(context).disableAnimations;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: focused ? color.withValues(alpha: 0.08) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: focused
                  ? color.withValues(alpha: 0.85)
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: child,
        ),
        if (focused && showTag && activity != null)
          PositionedDirectional(
            top: -9,
            end: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                switch (activity!) {
                  OfficeActivity.reading => t.assistantPreviewTagReading,
                  OfficeActivity.writing => t.assistantPreviewTagWriting,
                  OfficeActivity.deleting => t.assistantPreviewTagDeleting,
                },
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Keeps one key per part and scrolls the focused part into view whenever
/// the workbench revision moves on.
mixin _FollowsFocus<T extends StatefulWidget> on State<T> {
  final Map<int, GlobalKey> _keys = {};
  int _followedRevision = -1;

  GlobalKey keyFor(int index) => _keys.putIfAbsent(index, GlobalKey.new);

  void follow(int revision, OfficeFocus? focus) {
    if (revision == _followedRevision || focus == null || focus.start < 0) {
      return;
    }
    _followedRevision = revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[focus.start]?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.25,
        duration: MediaQuery.of(target).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }
}

/// A picture in a Word document, centred, with its caption and credit under
/// it the way the exported file prints them.
class _DocPicture extends StatelessWidget {
  const _DocPicture({
    required this.file,
    required this.caption,
    required this.credit,
  });
  final File file;
  final String caption;
  final String credit;

  @override
  Widget build(BuildContext context) {
    final label = Text.rich(
      TextSpan(
        children: [
          if (caption.isNotEmpty)
            _inlineSpan(
              caption,
              const TextStyle(
                color: _inkSoft,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          if (credit.isNotEmpty)
            TextSpan(
              text: caption.isEmpty ? credit : ' · $credit',
              style: const TextStyle(color: Color(0xff7a8494), fontSize: 11),
            ),
        ],
      ),
      textAlign: TextAlign.center,
    );
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 340),
          child: Image.file(
            file,
            fit: BoxFit.contain,
            semanticLabel: caption.isEmpty ? null : caption,
            errorBuilder: (context, error, stack) => Container(
              height: 140,
              color: _tableHead,
              alignment: Alignment.center,
              child: const Icon(
                Icons.image_not_supported_outlined,
                color: _inkSoft,
              ),
            ),
          ),
        ),
        if (caption.isNotEmpty || credit.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6), child: label),
      ],
    );
  }
}

class _WordView extends StatefulWidget {
  const _WordView({
    required this.document,
    required this.imagesDir,
    required this.focus,
    required this.revision,
  });
  final OfficeDocument document;

  /// Where the document's pictures are, by [DocBlock.src].
  final String imagesDir;
  final OfficeFocus? focus;
  final int revision;

  @override
  State<_WordView> createState() => _WordViewState();
}

class _WordViewState extends State<_WordView> with _FollowsFocus {
  @override
  Widget build(BuildContext context) {
    follow(widget.revision, widget.focus);
    final document = widget.document;
    final focus = widget.focus;
    final counters = <int>[0, 0, 0];
    var previous = DocBlockType.paragraph;
    final pages = <List<Widget>>[[]];
    for (final (i, block) in document.blocks.indexed) {
      if (block.type == DocBlockType.pageBreak) {
        previous = block.type;
        pages.add([SizedBox(key: keyFor(i))]);
        continue;
      }
      final children = pages.last;
      if (block.type == DocBlockType.numbered) {
        if (previous != DocBlockType.numbered &&
            previous != DocBlockType.bullet) {
          counters.fillRange(0, 3, 0);
        }
        counters[block.level]++;
        for (var l = block.level + 1; l < 3; l++) {
          counters[l] = 0;
        }
      }
      previous = block.type;
      final focused = focus != null && focus.covers(i);
      children.add(
        Padding(
          padding: EdgeInsets.only(
            top: block.type == DocBlockType.heading ? 10 : 0,
            bottom: switch (block.type) {
              DocBlockType.bullet || DocBlockType.numbered => 3,
              _ => 9,
            },
          ),
          child: _FocusFrame(
            key: keyFor(i),
            focused: focused,
            activity: focused ? focus.activity : null,
            showTag: focused && i == focus.start,
            child: _block(block, counters[block.level.clamp(0, 2)]),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        children: [
          for (final (p, children) in pages.indexed)
            _Paper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (p == 0 &&
                      document.title.isNotEmpty &&
                      document.blocks.isEmpty)
                    Text(
                      document.title,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: _heading,
                      ),
                    ),
                  if (p == 0 && document.blocks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Text(
                        L.of(context).assistantPreviewEmptyDocument,
                        style: const TextStyle(color: _inkSoft),
                      ),
                    ),
                  ...children,
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _block(DocBlock block, int number) {
    const body = TextStyle(color: _ink, fontSize: 14, height: 1.45);
    switch (block.type) {
      case DocBlockType.heading:
        final size = switch (block.level) {
          1 => 22.0,
          2 => 18.0,
          _ => 15.5,
        };
        return Text.rich(
          _inlineSpan(
            block.text,
            TextStyle(
              color: block.level >= 3 ? const Color(0xff2e4b73) : _heading,
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
        );
      case DocBlockType.paragraph:
        return Text.rich(_inlineSpan(block.text, body));
      case DocBlockType.quote:
        return Container(
          padding: const EdgeInsetsDirectional.only(start: 14),
          decoration: const BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: _rule, width: 3),
            ),
          ),
          child: Text.rich(
            _inlineSpan(
              block.text,
              body.copyWith(fontStyle: FontStyle.italic, color: _inkSoft),
            ),
          ),
        );
      case DocBlockType.bullet:
      case DocBlockType.numbered:
        final marker = block.type == DocBlockType.bullet
            ? const ['•', '◦', '▪'][block.level.clamp(0, 2)]
            : switch (block.level) {
                0 => '$number.',
                1 => '${String.fromCharCode(96 + number.clamp(1, 26))}.',
                _ => '${_roman(number)}.',
              };
        return Padding(
          padding: EdgeInsetsDirectional.only(start: 18.0 + 22 * block.level),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 24, child: Text(marker, style: body)),
              Expanded(child: Text.rich(_inlineSpan(block.text, body))),
            ],
          ),
        );
      case DocBlockType.pageBreak:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Divider(color: _rule, thickness: 1, height: 1),
        );
      case DocBlockType.image:
        return _DocPicture(
          file: File(
            '${widget.imagesDir}${Platform.pathSeparator}${block.src}',
          ),
          caption: block.text,
          credit: block.credit,
        );
      case DocBlockType.table:
        final columns = block.rows.fold(1, (m, r) => math.max(m, r.length));
        return Table(
          border: TableBorder.all(color: _rule, width: 1),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (final (r, row) in block.rows.indexed)
              TableRow(
                decoration: r == 0
                    ? const BoxDecoration(color: _tableHead)
                    : null,
                children: [
                  for (var c = 0; c < columns; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      child: Text.rich(
                        _inlineSpan(
                          c < row.length ? row[c] : '',
                          body.copyWith(
                            fontSize: 13,
                            fontWeight: r == 0 ? FontWeight.w700 : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
    }
  }

  static String _roman(int n) {
    const values = [10, 9, 5, 4, 1];
    const glyphs = ['x', 'ix', 'v', 'iv', 'i'];
    var rest = n.clamp(1, 39);
    final out = StringBuffer();
    for (var i = 0; i < values.length; i++) {
      while (rest >= values[i]) {
        out.write(glyphs[i]);
        rest -= values[i];
      }
    }
    return out.toString();
  }
}

// ----------------------------------------------------------- slides

class _SlidesView extends StatefulWidget {
  const _SlidesView({
    required this.document,
    required this.focus,
    required this.revision,
  });
  final OfficeDocument document;
  final OfficeFocus? focus;
  final int revision;

  @override
  State<_SlidesView> createState() => _SlidesViewState();
}

class _SlidesViewState extends State<_SlidesView> with _FollowsFocus {
  @override
  Widget build(BuildContext context) {
    follow(widget.revision, widget.focus);
    final luma = context.luma;
    final slides = widget.document.slides;
    final focus = widget.focus;
    if (slides.isEmpty) {
      return Center(
        child: Text(
          L.of(context).assistantPreviewEmptyDocument,
          style: TextStyle(color: luma.textSecondary),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 18, 18, 24),
      child: Column(
        children: [
          for (final (i, slide) in slides.indexed)
            Padding(
              key: keyFor(i),
              padding: const EdgeInsets.only(bottom: 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 26,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: luma.textSecondary, fontSize: 12),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _slideFrame(i, slide, focus),
                        if (slide.transition != null)
                          _TransitionChip(transition: slide.transition!),
                        if (slide.notes.isNotEmpty)
                          _SlideNotes(notes: slide.notes),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _slideFrame(int i, OfficeSlide slide, OfficeFocus? focus) =>
      _FocusFrame(
        focused: focus != null && focus.covers(i),
        activity: focus?.activity,
        showTag: focus != null && i == focus.start,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: FittedBox(
              child: SizedBox(
                width: 960,
                height: 540,
                child: MediaQuery.withNoTextScaling(
                  child: _SlideCanvas(slide: slide, first: i == 0),
                ),
              ),
            ),
          ),
        ),
      );
}

class _SlideNotes extends StatelessWidget {
  const _SlideNotes({required this.notes});

  final List<String> notes;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: ExpansionTile(
      dense: true,
      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
      childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: Text(L.of(context).commonNotes),
      children: [
        for (final note in notes)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text.rich(
              _inlineSpan(
                note,
                TextStyle(color: context.luma.textSecondary, fontSize: 13),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The transition into a slide, under its thumbnail: which effect and how
/// long it plays.
class _TransitionChip extends StatelessWidget {
  const _TransitionChip({required this.transition});
  final DeckTransition transition;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final name = switch (transition.type) {
      'morph' => t.assistantTransitionMorph,
      'fade' => t.assistantTransitionFade,
      'push' => t.assistantTransitionPush,
      'wipe' => t.assistantTransitionWipe,
      'cover' => t.assistantTransitionCover,
      'uncover' => t.assistantTransitionUncover,
      'split' => t.assistantTransitionSplit,
      'zoom' => t.assistantTransitionZoom,
      _ => t.assistantTransitionCut,
    };
    final seconds = (transition.effectiveDurationMs / 1000)
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.animation, size: 14, color: luma.textSecondary),
          const SizedBox(width: 4),
          Text(
            t.assistantPreviewTransition(name, seconds),
            style: TextStyle(color: luma.textSecondary, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

/// A slide drawn on a 960×540 canvas with the same geometry the exporter
/// writes, so the preview matches PowerPoint.
class _SlideCanvas extends StatelessWidget {
  const _SlideCanvas({required this.slide, required this.first});
  final OfficeSlide slide;
  final bool first;

  static const _accent = Color(0xff2563eb);

  @override
  Widget build(BuildContext context) {
    final layout = slide.effectiveLayout(first: first);
    final cover = layout == OfficeSlideLayout.cover;
    final statement = layout == OfficeSlideLayout.statement;
    if (cover || statement) {
      return ColoredBox(
        color: cover ? _heading : const Color(0xffeff6ff),
        child: Stack(
          children: [
            if (statement) _ruleAt(left: 66, top: 150),
            _SlideBox(
              left: 66,
              top: 180,
              width: 828,
              height: 108,
              alignment: Alignment.bottomLeft,
              child: _title(
                fontSize: cover ? 44 : 42,
                color: cover ? Colors.white : _heading,
              ),
            ),
            if (slide.subtitle.isNotEmpty)
              _SlideBox(
                left: 66,
                top: 300,
                width: 828,
                height: 90,
                child: Text.rich(
                  _inlineSpan(
                    slide.subtitle,
                    TextStyle(
                      color: cover ? const Color(0xffdbeafe) : _inkSoft,
                      fontSize: 22,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final hasSubtitle = slide.subtitle.isNotEmpty;
    final bodyTop = hasSubtitle ? 169.2 : 129.6;
    final groups = layout == OfficeSlideLayout.columns ? slide.columns : null;
    return ColoredBox(
      color: Colors.white,
      child: Stack(
        children: [
          _SlideBox(
            left: 54,
            top: 36,
            width: 852,
            height: 72,
            alignment: Alignment.bottomLeft,
            child: _title(fontSize: 32, color: _heading),
          ),
          _ruleAt(left: 54, top: 111.6),
          if (hasSubtitle)
            _SlideBox(
              left: 54,
              top: 126,
              width: 852,
              height: 39.6,
              child: Text.rich(
                _inlineSpan(
                  slide.subtitle,
                  const TextStyle(color: _inkSoft, fontSize: 20),
                ),
              ),
            ),
          if (groups == null)
            _SlideBox(
              left: 54,
              top: bodyTop,
              width: 852,
              height: 489.6 - bodyTop,
              child: _bullets(slide.bullets),
            )
          else
            for (final (index, group) in groups.indexed)
              _SlideBox(
                left: index == 0 ? 54 : 504,
                top: bodyTop,
                width: 402,
                height: 489.6 - bodyTop,
                child: _bullets(group.skip(1), heading: group.first.text),
              ),
        ],
      ),
    );
  }

  Widget _title({required double fontSize, required Color color}) => Text.rich(
    _inlineSpan(
      slide.title,
      TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1.1,
      ),
    ),
  );

  Widget _ruleAt({required double left, required double top}) => Positioned(
    left: left,
    top: top,
    width: 108,
    height: 3,
    child: const ColoredBox(color: _accent),
  );

  Widget _bullets(Iterable<SlideBullet> bullets, {String? heading}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (heading != null)
        Text.rich(
          _inlineSpan(
            heading,
            const TextStyle(
              color: _heading,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      for (final bullet in bullets) _bullet(bullet, column: heading != null),
    ],
  );

  Widget _bullet(SlideBullet bullet, {required bool column}) {
    final level = column ? bullet.level - 1 : bullet.level;
    final fontSize = column
        ? (level == 0 ? 18.0 : 16.0)
        : (level == 0 ? 20.0 : 17.0);
    return Padding(
      padding: EdgeInsets.only(left: 27.0 * level, top: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text(
              level == 0 ? '•' : '–',
              style: TextStyle(color: _accent, fontSize: fontSize),
            ),
          ),
          Expanded(
            child: Text.rich(
              _inlineSpan(
                bullet.text,
                TextStyle(color: _ink, fontSize: fontSize, height: 1.3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wrap text at the same width as its exported text box and let it shrink
/// to the available height if a long edit needs more lines.
class _SlideBox extends StatelessWidget {
  const _SlideBox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.child,
    this.alignment = Alignment.topLeft,
  });

  final double left;
  final double top;
  final double width;
  final double height;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: left,
    top: top,
    width: width,
    height: height,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: SizedBox(width: width, child: child),
    ),
  );
}

// ------------------------------------------------------------ sheet

class _SheetView extends StatefulWidget {
  const _SheetView({
    required this.document,
    required this.focus,
    required this.revision,
  });
  final OfficeDocument document;
  final OfficeFocus? focus;
  final int revision;

  @override
  State<_SheetView> createState() => _SheetViewState();
}

class _SheetViewState extends State<_SheetView> {
  static const _rowHeight = 26.0;
  static const _rowHeaderWidth = 44.0;
  int _selected = 0;
  int _followedRevision = -1;
  final _vertical = ScrollController();
  final _horizontal = ScrollController();

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  List<double> _widths(OfficeSheet sheet, int columns) => [
    for (var c = 0; c < columns; c++)
      () {
        var widest = 0;
        for (final row in sheet.rows.take(400)) {
          if (c < row.length) {
            widest = math.max(widest, displayCellValue(sheet, row[c]).length);
          }
        }
        return (widest * 7.4 + 18).clamp(72.0, 300.0);
      }(),
  ];

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final sheets = widget.document.sheets;
    final focus = widget.focus;
    if (sheets.isEmpty) {
      return Center(
        child: Text(
          L.of(context).assistantPreviewEmptyDocument,
          style: TextStyle(color: luma.textSecondary),
        ),
      );
    }
    if (focus != null &&
        focus.start >= 0 &&
        widget.revision != _followedRevision) {
      _selected = focus.start;
    }
    _selected = _selected.clamp(0, sheets.length - 1);
    final sheet = sheets[_selected];
    final columns = math.max(sheet.columnCount + 2, 8);
    final rows = math.max(sheet.rows.length + 6, 30);
    final widths = _widths(sheet, columns);
    final header = sheetHasHeaderRow(sheet);
    final showFocus = focus != null && focus.start == _selected;

    if (showFocus && widget.revision != _followedRevision) {
      _followedRevision = widget.revision;
      final cell = focus.cellStart;
      if (cell != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final reduce = MediaQuery.of(context).disableAnimations;
          void go(ScrollController controller, double offset) {
            if (!controller.hasClients) return;
            final target = offset.clamp(
              0.0,
              controller.position.maxScrollExtent,
            );
            final visible = controller.position.viewportDimension;
            if (target >= controller.offset &&
                target <= controller.offset + visible - 60) {
              return;
            }
            if (reduce) {
              controller.jumpTo(target);
            } else {
              controller.animateTo(
                target,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
              );
            }
          }

          go(_vertical, math.max(0, cell.$1 - 3) * _rowHeight);
          go(
            _horizontal,
            widths.take(cell.$2).fold<double>(0, (a, b) => a + b) - 40,
          );
        });
      }
    } else if (!showFocus) {
      _followedRevision = widget.revision;
    }

    final gridLine = luma.border;
    final accent = focus?.activity == OfficeActivity.reading
        ? const Color(0xff0ea5e9)
        : luma.accent;
    Widget headerCell(String text, double width) => Container(
      width: width,
      height: _rowHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: luma.surface,
        border: Border(
          right: BorderSide(color: gridLine),
          bottom: BorderSide(color: gridLine),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: luma.textSecondary),
      ),
    );

    final totalWidth =
        _rowHeaderWidth + widths.fold<double>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Scrollbar(
            controller: _horizontal,
            child: SingleChildScrollView(
              controller: _horizontal,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totalWidth,
                child: Column(
                  children: [
                    Row(
                      children: [
                        headerCell('', _rowHeaderWidth),
                        for (var c = 0; c < columns; c++)
                          headerCell(columnName(c), widths[c]),
                      ],
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: _vertical,
                        itemExtent: _rowHeight,
                        itemCount: rows,
                        itemBuilder: (context, r) => Row(
                          children: [
                            headerCell('${r + 1}', _rowHeaderWidth),
                            for (var c = 0; c < columns; c++)
                              _cell(
                                sheet,
                                r,
                                c,
                                widths[c],
                                bold: header && r == 0 && c < sheet.columnCount,
                                focused: showFocus && focus.coversCell(r, c),
                                accent: accent,
                                gridLine: gridLine,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (sheets.length > 1 || sheets.first.name != 'Sheet1')
          Container(
            height: 34,
            decoration: BoxDecoration(
              color: luma.surface,
              border: Border(top: BorderSide(color: luma.border)),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (i, s) in sheets.indexed)
                  InkWell(
                    onTap: () => setState(() => _selected = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == _selected ? luma.background : null,
                        border: Border(
                          top: BorderSide(
                            color: i == _selected
                                ? luma.accent
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        s.name,
                        style: TextStyle(
                          fontSize: 12,
                          color: i == _selected
                              ? luma.textPrimary
                              : luma.textSecondary,
                          fontWeight: i == _selected ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(
    OfficeSheet sheet,
    int r,
    int c,
    double width, {
    required bool bold,
    required bool focused,
    required Color accent,
    required Color gridLine,
  }) {
    final raw = sheet.cell(r, c);
    final value = displayCellValue(sheet, raw);
    final numeric = parseSheetNumber(value) != null;
    return Container(
      width: width,
      height: _rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: numeric ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: focused
            ? accent.withValues(alpha: 0.14)
            : bold
            ? context.luma.accentSubtle
            : null,
        border: focused
            ? Border.all(color: accent, width: 1.2)
            : Border(
                right: BorderSide(color: gridLine),
                bottom: BorderSide(color: gridLine),
              ),
      ),
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5,
          color: context.luma.textPrimary,
          fontWeight: bold ? FontWeight.w600 : null,
        ),
      ),
    );
  }
}

// ------------------------------------------------------ plain files

class _PdfView extends StatefulWidget {
  const _PdfView({required this.path});
  final String path;
  @override
  State<_PdfView> createState() => _PdfViewState();
}

class _PdfViewState extends State<_PdfView> {
  late final Future<List<String>> _pages = _extract();

  Future<List<String>> _extract() async {
    final bytes = await File(widget.path).readAsBytes();
    final document = PdfDocument(inputBytes: bytes);
    try {
      final extractor = PdfTextExtractor(document);
      return [
        for (var i = 0; i < document.pages.count; i++)
          extractor.extractText(startPageIndex: i, endPageIndex: i),
      ];
    } finally {
      document.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
    future: _pages,
    builder: (context, snap) {
      final t = L.of(context);
      if (snap.hasError) {
        return Center(child: Text(t.assistantPreviewUnsupported));
      }
      final pages = snap.data;
      if (pages == null) {
        return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
      }
      if (pages.every((p) => p.trim().isEmpty)) {
        return Center(child: Text(t.assistantPreviewNoPdfText));
      }
      return ListView.builder(
        itemCount: pages.length,
        itemBuilder: (context, i) => _Paper(
          child: SelectableText(
            pages[i].trimRight(),
            style: const TextStyle(color: _ink, fontSize: 13.5, height: 1.5),
          ),
        ),
      );
    },
  );
}

class _TextView extends StatefulWidget {
  const _TextView({required this.path, required this.markdown});
  final String path;
  final bool markdown;
  @override
  State<_TextView> createState() => _TextViewState();
}

class _TextViewState extends State<_TextView> {
  late final Future<String> _text = File(widget.path).readAsString();

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _text,
    builder: (context, snap) {
      if (snap.hasError) {
        return Center(child: Text(L.of(context).assistantPreviewUnsupported));
      }
      final text = snap.data;
      if (text == null) {
        return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: widget.markdown
            ? ChatMarkdown(source: text)
            : SelectableText(
                text,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  height: 1.45,
                  color: context.luma.textPrimary,
                ),
              ),
      );
    },
  );
}
