import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../converter/file_conversion.dart';
import 'assistant_file_policy.dart';
import 'data/chat_repository.dart';
import 'providers/ai_client.dart';
import 'stock_images.dart';

export 'assistant_file_policy.dart';

/// A copy of a picture over the 4 MB limit that is small enough to send, or
/// null when it can't be read. Models scale larger pictures down themselves.
Uint8List? _shrinkPicture(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    var picture = img.bakeOrientation(decoded);
    if (picture.width > 2560 || picture.height > 2560) {
      picture = picture.width >= picture.height
          ? img.copyResize(
              picture,
              width: 2560,
              interpolation: img.Interpolation.average,
            )
          : img.copyResize(
              picture,
              height: 2560,
              interpolation: img.Interpolation.average,
            );
    }
    if (picture.hasAlpha) {
      final paper = img.Image(width: picture.width, height: picture.height)
        ..clear(img.ColorRgb8(255, 255, 255));
      picture = img.compositeImage(paper, picture);
    }
    for (final quality in const [88, 70, 50]) {
      final jpeg = img.encodeJpg(picture, quality: quality);
      if (jpeg.length <= 4 * 1024 * 1024) return jpeg;
    }
  } catch (_) {}
  return null;
}

class AssistantAttachment {
  const AssistantAttachment({
    required this.name,
    required this.mimeType,
    this.text,
    this.base64Data,
    this.localPath,
    this.sizeBytes,
  });

  /// A file the converter can handle, kept where it is on disk. Neither its
  /// bytes nor its path reach the model: the prompt only names it, its
  /// format and size, and what `convert_file` can turn it into.
  factory AssistantAttachment.localFile(File file, int sizeBytes) =>
      AssistantAttachment(
        name: p.basename(file.path),
        mimeType: localFileMimeType,
        localPath: file.absolute.path,
        sizeBytes: sizeBytes,
      );

  static const localFileMimeType = 'application/x-luma-local-file';

  final String name;
  final String mimeType;
  final String? text;
  final String? base64Data;

  /// Where the file was attached from, on this device. Set for local files
  /// and for pictures, so `convert_file` can work from the original.
  final String? localPath;
  final int? sizeBytes;

  bool get isLocalFile => mimeType == localFileMimeType && localPath != null;
  bool get isImage => !isLocalFile && mimeType.startsWith('image/');

  /// Whether `convert_file` can turn this attachment into another format.
  bool get isConvertible =>
      (isLocalFile || isImage) && FileConversion.kindOf(name) != null;

  /// This picture as a local file, for a model that cannot see images.
  AssistantAttachment asLocalFile() => AssistantAttachment(
    name: name,
    mimeType: localFileMimeType,
    localPath: localPath,
    sizeBytes: sizeBytes,
  );

  /// An uploaded Word, PowerPoint or Excel file, still as its bytes. The
  /// controller turns it into an editable copy plus a text attachment
  /// before the message is saved, so these bytes never reach history.
  bool get isOffice =>
      base64Data != null && officeUploadMimeTypes.containsValue(mimeType);

  /// Office files are imported rather than read as text, so they may be
  /// larger than other attachments.
  static const officeMaxBytes = 20 * 1024 * 1024;

  void validate() {
    if (name.isEmpty || name.length > 255) {
      throw const FormatException('Invalid attachment name.');
    }
    if (isLocalFile) {
      if (localPath!.isEmpty || FileConversion.kindOf(name) == null) {
        throw const FormatException('Unsupported attachment type.');
      }
    } else if (isImage) {
      if (!const ['image/png', 'image/jpeg', 'image/webp'].contains(mimeType) ||
          base64Data == null ||
          base64Data!.length > 5600000 ||
          base64Decode(base64Data!).length > 4 * 1024 * 1024) {
        throw const FormatException(
          'Unsupported image or image larger than 4 MB.',
        );
      }
    } else if (isOffice) {
      if (base64Data!.length > officeMaxBytes * 4 ~/ 3 + 4) {
        throw const FormatException(
          'Word, PowerPoint and Excel files must be smaller than 20 MB.',
        );
      }
    } else if (text == null || text!.length > 30000) {
      throw const FormatException(
        'Attachment text is too long (maximum 30,000 characters).',
      );
    }
  }

  static const textExtensions = [
    'txt',
    'md',
    'csv',
    'json',
    'html',
    'xml',
    'dart',
    'js',
    'py',
    'css',
    'yaml',
    'yml',
    'log',
    'pdf',
    'docx',
    'pptx',
    'xlsx',
  ];
  static const imageExtensions = ['png', 'jpg', 'jpeg', 'webp'];

  /// Files attached as a [localFile] reference for `convert_file`: audio,
  /// video, schematics and the pictures that are not image attachments.
  static List<String> get localFileExtensions => [
    for (final extension in FileConversion.inputExtensions)
      if (!imageExtensions.contains(extension) &&
          !textExtensions.contains(extension))
        extension,
  ];

  static const _shrinkMaxBytes = 60 * 1024 * 1024;

  static Future<AssistantAttachment> fromFile(File file) async {
    final extension = p
        .extension(file.path)
        .replaceFirst('.', '')
        .toLowerCase();
    final name = p.basename(file.path);
    final officeMime = officeUploadMimeTypes[extension];
    if (officeMime != null) {
      if (await file.length() > officeMaxBytes) {
        throw const FormatException(
          'Word, PowerPoint and Excel files must be smaller than 20 MB.',
        );
      }
      return AssistantAttachment(
        name: name,
        mimeType: officeMime,
        base64Data: base64Encode(await file.readAsBytes()),
      );
    }
    final size = await file.length();
    final convertible = FileConversion.kindOf(name) != null;
    if (convertible &&
        !imageExtensions.contains(extension) &&
        !textExtensions.contains(extension)) {
      return AssistantAttachment.localFile(file, size);
    }
    if (size > 4 * 1024 * 1024) {
      if (imageExtensions.contains(extension) && size <= _shrinkMaxBytes) {
        final small = await compute(_shrinkPicture, await file.readAsBytes());
        if (small != null) {
          return AssistantAttachment(
            name: name,
            mimeType: 'image/jpeg',
            base64Data: base64Encode(small),
            localPath: file.absolute.path,
            sizeBytes: size,
          );
        }
      }
      if (convertible) return AssistantAttachment.localFile(file, size);
      throw const FormatException('Each attachment must be smaller than 4 MB.');
    }
    final bytes = await file.readAsBytes();
    if (imageExtensions.contains(extension)) {
      return AssistantAttachment(
        name: name,
        mimeType: switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'webp' => 'image/webp',
          _ => 'image/png',
        },
        base64Data: base64Encode(bytes),
        localPath: file.absolute.path,
        sizeBytes: size,
      );
    }
    if (!textExtensions.contains(extension)) {
      throw const FormatException('Unsupported attachment type.');
    }
    String content;
    if (extension == 'pdf') {
      final document = PdfDocument(inputBytes: bytes);
      try {
        content = PdfTextExtractor(document).extractText();
      } finally {
        document.dispose();
      }
      if (content.trim().isEmpty) {
        throw const FormatException(
          'This PDF has no readable text. Upload a text PDF or an image instead.',
        );
      }
    } else {
      content = utf8.decode(bytes);
    }
    if (content.length > 30000) {
      throw const FormatException(
        'Attachment text is too long (maximum 30,000 characters).',
      );
    }
    return AssistantAttachment(
      name: name,
      mimeType: 'text/plain',
      text: content,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'mimeType': mimeType,
    if (text != null) 'text': text,
    if (base64Data != null) 'base64Data': base64Data,
    if (localPath != null) 'localPath': localPath,
    if (sizeBytes != null) 'sizeBytes': sizeBytes,
  };

  factory AssistantAttachment.fromJson(Map<String, dynamic> json) =>
      AssistantAttachment(
        name: json['name'] as String,
        mimeType: json['mimeType'] as String,
        text: json['text'] as String?,
        base64Data: json['base64Data'] as String?,
        localPath: json['localPath'] as String?,
        sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
      );

  /// What the model is told about this attachment. A local file's path never
  /// appears here.
  String get promptText {
    final escape = const HtmlEscape();
    if (isLocalFile) {
      final format = FileConversion.extensionOf(name);
      final blind = imageExtensions.contains(format)
          ? 'If the user asks what is in this picture, say that the selected '
                'model can\'t see it and that another one can be picked in the '
                'model menu. '
          : '';
      final size = sizeBytes == null ? '' : ' size="${formatBytes(sizeBytes!)}"';
      return '<luma_attachment name="${escape.convert(name)}" '
          'format="$format"$size kept_on_device="true">\n'
          '[This file stays on the user\'s device and its contents are not '
          'shown to you. ${blind}To convert it, call convert_file with this name; '
          'Luma converts it locally. It can become: '
          '${FileConversion.targetsFor(name).join(', ')}.]\n'
          '</luma_attachment>';
    }
    final convertHint = isConvertible
        ? ' It can be converted locally with convert_file to: '
              '${FileConversion.targetsFor(name).join(', ')}.'
        : '';
    return '<luma_attachment name="${escape.convert(name)}">\n'
        '${text ?? '[image attached.$convertHint]'}\n</luma_attachment>';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

List<AssistantAttachment> chatAttachmentsOf(String? metadata) {
  try {
    final decoded = jsonDecode(metadata ?? '{}');
    final list = decoded is Map ? decoded['attachments'] : null;
    return [
      for (final item in list is List ? list : const [])
        if (item is Map)
          AssistantAttachment.fromJson(Map<String, dynamic>.from(item)),
    ];
  } catch (_) {
    return const [];
  }
}

class AssistantArtifactStore {
  AssistantArtifactStore(
    this.repository, {
    Future<Directory> Function()? directory,
    StockImageSource? stockImages,
  }) : _directory = directory ?? _defaultDirectory,
       _stockImages = stockImages ?? OpenverseStockImages();
  final ChatRepository repository;
  final Future<Directory> Function() _directory;
  final StockImageSource _stockImages;

  static Future<Directory> _defaultDirectory() async => Directory(
    p.join(
      (await getApplicationSupportDirectory()).path,
      'assistant_artifacts',
    ),
  );

  static const toolName = 'create_artifact';

  /// A fresh path in the Artifacts folder for a file called [name], for a
  /// tool that writes the file itself before [registerFile].
  Future<File> newFile(String name) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    return File(
      p.join(directory.path, '${DateTime.now().microsecondsSinceEpoch}_$name'),
    );
  }

  /// Lists a file already written to a [newFile] path in the conversation's
  /// artifacts, deleting it again if that fails.
  Future<Map<String, dynamic>> registerFile(
    int conversationId,
    File file, {
    required String name,
    required String mimeType,
  }) async {
    try {
      final id = await repository.addArtifact(
        conversationId: conversationId,
        name: name,
        path: file.path,
        mimeType: mimeType,
      );
      return {
        'status': 'created',
        'id': id,
        'name': name,
        'path': file.path,
        'mimeType': mimeType,
      };
    } catch (_) {
      try {
        await file.delete();
      } catch (_) {}
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createQr(int conversationId, String url) async {
    final painter = QrPainter(
      data: url,
      version: QrVersions.auto,
      eyeStyle: const QrEyeStyle(color: Color(0xff000000)),
      dataModuleStyle: const QrDataModuleStyle(color: Color(0xff000000)),
    );
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(const Color(0xffffffff), BlendMode.src)
      ..translate(16, 16);
    painter.paint(canvas, const Size(480, 480));
    final picture = recorder.endRecording();
    final image = await picture.toImage(512, 512);
    final data = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) throw StateError('Could not save the QR image.');
    final directory = await _directory();
    await directory.create(recursive: true);
    final file = File(
      p.join(directory.path, '${DateTime.now().microsecondsSinceEpoch}_qr.png'),
    );
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    final id = await repository.addArtifact(
      conversationId: conversationId,
      name: 'qr.png',
      path: file.path,
      mimeType: 'image/png',
    );
    return {
      'status': 'created',
      'id': id,
      'name': 'qr.png',
      'path': file.path,
      'mimeType': 'image/png',
    };
  }

  static final schema = AiToolDefinition(
    name: toolName,
    description:
        'Create a downloadable file in the user\'s Artifacts library. Provide the complete content. PDF content is plain text; only when the user asks for pictures, photos or stock images, a line ![caption](stock:2-4 English search words) places a free-licence stock photo there, credited under it (at most $maxStockImagesPerCall). SVG must be a valid SVG document. Do not claim a file exists until this tool succeeds.',
    parameters: {
      'type': 'object',
      'properties': {
        'name': {
          'type': 'string',
          'description': 'A short file name, without directories.',
        },
        'type': {
          'type': 'string',
          'enum': [
            for (final type in assistantArtifactTypes.keys)
              if (!assistantOfficeArtifactTypes.contains(type)) type,
          ],
        },
        'content': {
          'type': 'string',
          'description': 'Complete file content, without Markdown fences.',
        },
      },
      'required': ['name', 'type', 'content'],
    },
  );

  Future<Map<String, dynamic>> create(
    int conversationId,
    Map<String, dynamic> input, {
    String? requiredType,
  }) async {
    final type = input['type'];
    final content = input['content'];
    if (type is String && assistantOfficeArtifactTypes.contains(type)) {
      throw const FormatException(
        'Word, PowerPoint and Excel files are made with create_office_file.',
      );
    }
    if (type is! String ||
        !assistantArtifactTypes.containsKey(type) ||
        (requiredType != null && type != requiredType)) {
      throw const FormatException('Choose a supported artifact type.');
    }
    if (content is! String ||
        content.trim().isEmpty ||
        content.length > 250000) {
      throw const FormatException(
        'The artifact must contain complete content (maximum 250,000 characters).',
      );
    }
    if (type == 'json') {
      jsonDecode(content);
    }
    if (type == 'svg' && !content.contains('<svg')) {
      throw const FormatException('The image must contain an SVG document.');
    }
    final rawName = p.basename(input['name']?.toString() ?? 'artifact');
    final stem = p
        .basenameWithoutExtension(rawName)
        .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '_');
    final name =
        '${stem.isEmpty ? 'artifact' : stem.substring(0, stem.length.clamp(0, 80))}.$type';
    final directory = await _directory();
    await directory.create(recursive: true);
    final file = File(
      p.join(directory.path, '${DateTime.now().microsecondsSinceEpoch}_$name'),
    );
    Uint8List bytes;
    final pictures = <Map<String, String>>[];
    final missing = <String>[];
    if (type == 'pdf') {
      final segments = splitStockLines(content);
      final parts = <Object>[];
      final avoid = <String>{};
      for (final segment in segments) {
        switch (segment) {
          case StockText(:final text):
            parts.add(text);
          case StockRequest(:final caption, :final query):
            try {
              final image = await _stockImages.find(query, avoid: avoid);
              avoid.add(image.id);
              parts.add((image: image, caption: caption));
              pictures.add({
                'caption': caption,
                'credit': image.credit,
                if (image.landingUrl.isNotEmpty) 'source': image.landingUrl,
              });
            } on FormatException catch (e) {
              missing.add(
                'The picture "${caption.isEmpty ? query : caption}" was left '
                'out: ${e.message}',
              );
            }
        }
      }
      bytes = await _pdfBytes(parts);
    } else {
      bytes = Uint8List.fromList(utf8.encode(content));
    }
    await file.writeAsBytes(bytes, flush: true);
    final mime = switch (type) {
      'pdf' => 'application/pdf',
      'html' => 'text/html',
      'csv' => 'text/csv',
      'json' => 'application/json',
      'svg' => 'image/svg+xml',
      'md' => 'text/markdown',
      _ => 'text/plain',
    };
    try {
      final id = await repository.addArtifact(
        conversationId: conversationId,
        name: name,
        path: file.path,
        mimeType: mime,
      );
      return {
        'status': 'created',
        'id': id,
        'name': name,
        'path': file.path,
        'mimeType': mime,
        if (pictures.isNotEmpty) 'pictures': pictures,
        if (missing.isNotEmpty) 'warnings': missing,
      };
    } catch (_) {
      await file.delete();
      rethrow;
    }
  }

  /// Lays out [parts] on A4 pages: each String as flowing text, each stock
  /// photo centred at the text width (no taller than [_pictureMaxHeight])
  /// with its caption and credit under it, moved to a new page when it does
  /// not fit on this one.
  static Future<Uint8List> _pdfBytes(List<Object> parts) async {
    const pictureGap = 10.0;
    final document = PdfDocument();
    try {
      final body = PdfStandardFont(PdfFontFamily.helvetica, 11);
      final small = PdfStandardFont(
        PdfFontFamily.helvetica,
        9,
        style: PdfFontStyle.italic,
      );
      var page = document.pages.add();
      final size = page.getClientSize();
      final next = Rect.fromLTWH(0, 0, size.width, size.height);
      var y = 0.0;
      for (final part in parts) {
        if (part is String) {
          final text = part.replaceFirst(RegExp(r'^\n+'), '').trimRight();
          if (text.isEmpty) continue;
          if (size.height - y < 24) {
            page = document.pages.add();
            y = 0;
          }
          final result = PdfTextElement(text: text, font: body).draw(
            page: page,
            bounds: Rect.fromLTWH(0, y, size.width, size.height - y),
            format: PdfLayoutFormat(
              layoutType: PdfLayoutType.paginate,
              paginateBounds: next,
            ),
          );
          if (result != null) {
            page = result.page;
            y = result.bounds.bottom + pictureGap;
          }
          continue;
        }
        final (:image, :caption) = part as ({StockImage image, String caption});
        var w = size.width;
        var h = w * image.height / math.max(1, image.width);
        if (h > _pictureMaxHeight) {
          h = _pictureMaxHeight;
          w = h * image.width / math.max(1, image.height);
        }
        final label = [
          if (caption.isNotEmpty) caption,
          image.credit,
        ].join(' · ');
        const labelHeight = 28.0;
        if (y > 0 && y + h + labelHeight + 4 > size.height) {
          page = document.pages.add();
          y = 0;
        }
        page.graphics.drawImage(
          PdfBitmap(image.bytes),
          Rect.fromLTWH((size.width - w) / 2, y, w, h),
        );
        y += h + 4;
        final result =
            PdfTextElement(
              text: label,
              font: small,
              brush: PdfSolidBrush(PdfColor(85, 95, 109)),
              format: PdfStringFormat(alignment: PdfTextAlignment.center),
            ).draw(
              page: page,
              bounds: Rect.fromLTWH(0, y, size.width, size.height - y),
              format: PdfLayoutFormat(
                layoutType: PdfLayoutType.paginate,
                paginateBounds: next,
              ),
            );
        if (result != null) {
          page = result.page;
          y = result.bounds.bottom + pictureGap * 1.6;
        }
      }
      return Uint8List.fromList(await document.save());
    } finally {
      document.dispose();
    }
  }

  static const _pictureMaxHeight = 340.0;
}
