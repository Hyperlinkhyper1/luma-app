/// Turning files and web pages into source text, on this device.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../chat/office/office_document.dart';
import '../../chat/office/office_import.dart';
import '../../plugins/installed/file_viewer/document_extractors.dart';

/// Why something could not become a source. The screen words it.
enum NotebookImportProblem {
  unsupported,
  tooLarge,
  empty,
  unreadable,
  badAddress,
  unreachable,
}

class NotebookImportException implements Exception {
  const NotebookImportException(this.problem);
  final NotebookImportProblem problem;
  @override
  String toString() => 'NotebookImportException(${problem.name})';
}

/// The title and text something was read as.
typedef NotebookImport = ({String title, String text});

abstract final class NotebookImporter {
  static const _plainExtensions = [
    'txt',
    'md',
    'markdown',
    'csv',
    'tsv',
    'json',
    'xml',
    'yaml',
    'yml',
    'log',
    'srt',
    'vtt',
    'tex',
  ];
  static const _webExtensions = ['html', 'htm'];
  static const extensions = [
    'pdf',
    'docx',
    'pptx',
    'xlsx',
    ..._webExtensions,
    ..._plainExtensions,
  ];

  static const maxFileBytes = 40 * 1024 * 1024;
  static const _maxPageBytes = 8 * 1024 * 1024;

  /// Longest text one source keeps, about a 250-page book.
  static const maxChars = 500000;

  static Future<NotebookImport> file(File file) async {
    final name = p.basename(file.path);
    if (!extensions.contains(_extension(name))) {
      throw const NotebookImportException(NotebookImportProblem.unsupported);
    }
    final Uint8List bytes;
    try {
      if (await file.length() > maxFileBytes) {
        throw const NotebookImportException(NotebookImportProblem.tooLarge);
      }
      bytes = await file.readAsBytes();
    } on FileSystemException {
      throw const NotebookImportException(NotebookImportProblem.unreadable);
    }
    return _read(name, bytes);
  }

  static Future<NotebookImport> _read(String name, Uint8List bytes) async {
    final String text;
    try {
      text = await compute(textOfFile, (name: name, bytes: bytes));
    } catch (_) {
      throw const NotebookImportException(NotebookImportProblem.unreadable);
    }
    return _checked(p.basenameWithoutExtension(name), text);
  }

  static NotebookImport _checked(String title, String text) {
    final clean = tidy(text);
    if (clean.isEmpty) {
      throw const NotebookImportException(NotebookImportProblem.empty);
    }
    return (title: title.trim(), text: clean);
  }

  static String _extension(String name) =>
      p.extension(name).replaceFirst('.', '').toLowerCase();

  /// [address] as a web address, or null when it is not one. The scheme may
  /// be left out.
  static Uri? parseAddress(String address) {
    final text = address.trim();
    if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
    final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme) ||
        uri.userInfo.isNotEmpty ||
        !uri.host.contains('.')) {
      return null;
    }
    return uri;
  }

  /// Reads the article on a public web page, straight from that site.
  static Future<NotebookImport> page(Uri address, {http.Client? client}) async {
    final web = client ?? http.Client();
    try {
      final request = http.Request('GET', address)
        ..headers['User-Agent'] = 'Mozilla/5.0 (compatible; luma notebook)'
        ..headers['Accept'] = 'text/html,application/pdf,text/plain;q=0.9';
      final response = await web
          .send(request)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw const NotebookImportException(NotebookImportProblem.unreachable);
      }
      final received = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 20),
      )) {
        received.add(chunk);
        if (received.length > _maxPageBytes) {
          throw const NotebookImportException(NotebookImportProblem.tooLarge);
        }
      }
      final bytes = received.takeBytes();
      final type = (response.headers['content-type'] ?? '').toLowerCase();
      if (type.contains('application/pdf')) {
        final last = address.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
        return _read(
          '${p.basenameWithoutExtension(last ?? address.host)}.pdf',
          bytes,
        );
      }
      final body = type.contains('iso-8859-1') || type.contains('windows-1252')
          ? latin1.decode(bytes)
          : utf8.decode(bytes, allowMalformed: true);
      if (type.contains('text/plain') || type.contains('markdown')) {
        return _checked(address.host, body);
      }
      if (type.isNotEmpty && !type.contains('html')) {
        throw const NotebookImportException(NotebookImportProblem.unsupported);
      }
      final read = readHtml(body);
      return _checked(
        read.title.isEmpty ? address.host : read.title,
        read.text,
      );
    } on NotebookImportException {
      rethrow;
    } catch (_) {
      throw const NotebookImportException(NotebookImportProblem.unreachable);
    } finally {
      if (client == null) web.close();
    }
  }

  static const _skipped = {
    'script',
    'style',
    'noscript',
    'template',
    'svg',
    'iframe',
    'nav',
    'footer',
    'aside',
    'form',
    'button',
    'select',
    'dialog',
  };
  static const _blocks = {
    'p',
    'div',
    'section',
    'article',
    'main',
    'header',
    'figure',
    'figcaption',
    'ul',
    'ol',
    'dl',
    'dt',
    'dd',
    'pre',
    'blockquote',
    'table',
  };

  /// The readable part of a page: its article or main element when it names
  /// one, without menus, footers and scripts, with headings and lists kept
  /// as Markdown.
  static NotebookImport readHtml(String source) {
    final document = html.parse(source);
    final title =
        document
            .querySelector('meta[property="og:title"]')
            ?.attributes['content'] ??
        document.querySelector('title')?.text ??
        document.querySelector('h1')?.text ??
        '';
    final articles = document.querySelectorAll('article');
    final root =
        (articles.length == 1 ? articles.single : null) ??
        document.querySelector('main') ??
        document.querySelector('[role="main"]') ??
        document.body;
    var text = root == null ? '' : _textOf(root);
    // Some sites leave their main element nearly empty.
    if (text.trim().length < 200 && document.body != null) {
      text = _textOf(document.body!);
    }
    return (title: title.replaceAll(RegExp(r'\s+'), ' ').trim(), text: text);
  }

  static String _textOf(dom.Element root) {
    final out = StringBuffer();
    var lineStart = true;
    void write(String text) {
      if (text.isEmpty) return;
      out.write(text);
      lineStart = text.endsWith('\n');
    }

    void inline(dom.Node node) {
      if (node is dom.Text) {
        final text = node.text.replaceAll(RegExp(r'\s+'), ' ');
        write(lineStart ? text.trimLeft() : text);
        return;
      }
      if (node is! dom.Element) return;
      final tag = node.localName ?? '';
      if (_skipped.contains(tag) ||
          node.attributes.containsKey('hidden') ||
          node.attributes['aria-hidden'] == 'true') {
        return;
      }
      void children() => node.nodes.forEach(inline);
      if (RegExp(r'^h[1-6]$').hasMatch(tag)) {
        final level = int.parse(tag.substring(1)).clamp(1, 3);
        write('\n\n${'#' * level} ');
        children();
        write('\n\n');
      } else if (tag == 'li') {
        write('\n- ');
        children();
      } else if (tag == 'br') {
        write('\n');
      } else if (tag == 'pre') {
        write('\n\n${node.text}\n\n');
      } else if (tag == 'tr') {
        write('\n');
        for (final cell in node.children) {
          inline(cell);
          write(' | ');
        }
      } else if (_blocks.contains(tag)) {
        write('\n\n');
        children();
        write('\n\n');
      } else {
        children();
      }
    }

    root.nodes.forEach(inline);
    return out.toString();
  }

  /// One shape for text from anywhere: plain line breaks, no control
  /// characters, no runs of blank lines, at most [maxChars] long.
  static String tidy(String text) {
    final clean = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(' ', ' ')
        .replaceAll(RegExp('[\u0000-\u0008\u000b-\u001f​﻿]'), '')
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return clean.length <= maxChars ? clean : clean.substring(0, maxChars);
  }
}

/// The text of a file by its extension. Top level, so it can run off the UI
/// thread.
String textOfFile(({String name, Uint8List bytes}) input) {
  final (:name, :bytes) = input;
  switch (NotebookImporter._extension(name)) {
    case 'pdf':
      return extractPdfPages(bytes).join('\n\n');
    case 'docx' || 'pptx' || 'xlsx':
      final document = importOfficeFile(name, bytes).document;
      return switch (document.kind) {
        OfficeKind.docx => [
          for (final block in document.blocks)
            if (block.type == DocBlockType.image)
              block.text
            else if (block.type != DocBlockType.pageBreak)
              '${block.toMarkdown()}'
                  '${block.type == DocBlockType.bullet || block.type == DocBlockType.numbered ? '' : '\n'}',
        ].join('\n'),
        OfficeKind.pptx => [
          for (final slide in document.slides)
            [
              if (slide.title.isNotEmpty) '# ${slide.title}',
              if (slide.subtitle.isNotEmpty) slide.subtitle,
              for (final b in slide.bullets) '${'  ' * b.level}- ${b.text}',
              ...slide.notes,
            ].join('\n'),
        ].join('\n\n'),
        OfficeKind.xlsx => [
          for (final sheet in document.sheets)
            [
              '# ${sheet.name}',
              for (final row in sheet.rows)
                if (row.any((c) => c.isNotEmpty)) row.join(' | '),
            ].join('\n'),
        ].join('\n\n'),
      };
    case 'html' || 'htm':
      return NotebookImporter.readHtml(
        utf8.decode(bytes, allowMalformed: true),
      ).text;
    default:
      return _decode(bytes);
  }
}

/// UTF-8, or UTF-16 when the file says so, else the Western code page old
/// Windows programs write.
String _decode(Uint8List bytes) {
  if (bytes.length >= 2) {
    final little = bytes[0] == 0xFF && bytes[1] == 0xFE;
    if (little || (bytes[0] == 0xFE && bytes[1] == 0xFF)) {
      return String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2)
          little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
      ]);
    }
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}
