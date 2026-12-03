import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:luma/features/chat/assistant_files.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/office/assistant_workbench.dart';
import 'package:luma/features/chat/office/office_document.dart';
import 'package:luma/features/chat/office/office_export.dart';
import 'package:luma/features/chat/stock_images.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

Uint8List _jpeg(int width, int height) => img.encodeJpg(
  img.Image(width: width, height: height)..clear(img.ColorRgb8(40, 120, 200)),
);

Uint8List _png(int width, int height) =>
    img.encodePng(img.Image(width: width, height: height));

Map<String, List<int>> _unzip(Uint8List bytes) => {
  for (final file in ZipDecoder().decodeBytes(bytes))
    file.name: file.content as List<int>,
};

/// Hands out a fixed photo per search, or fails for searches in [failing].
class _FakeStock implements StockImageSource {
  _FakeStock({this.failing = const {}});
  final Set<String> failing;
  final queries = <String>[];
  final avoided = <Set<String>>[];
  var _next = 0;

  @override
  Future<StockImage> find(String query, {Set<String> avoid = const {}}) async {
    queries.add(query);
    avoided.add({...avoid});
    if (failing.contains(query)) {
      throw FormatException('No free stock photo was found for "$query".');
    }
    _next++;
    return StockImage(
      id: 'photo-$_next',
      bytes: _jpeg(200, 100),
      extension: 'jpg',
      width: 200,
      height: 100,
      creator: 'Ann Lee',
      license: 'by',
      licenseVersion: '2.0',
      provider: 'flickr',
      landingUrl: 'https://www.flickr.com/photos/x/$_next',
    );
  }
}

void main() {
  group('stock lines', () {
    test('splits content at stock photo lines only', () {
      final segments = splitStockLines(
        'Intro text.\n![A calm lake](stock: mountain lake )\nMore text with '
        '![inline](stock:x) mid-line.',
      );
      expect(segments, hasLength(3));
      expect((segments[0] as StockText).text, 'Intro text.\n');
      final request = segments[1] as StockRequest;
      expect(request.caption, 'A calm lake');
      expect(request.query, 'mountain lake');
      expect((segments[2] as StockText).text, contains('![inline](stock:x)'));
    });

    test('refuses more photos than one call may ask for', () {
      final content = List.filled(
        maxStockImagesPerCall + 1,
        '![a](stock:b)',
      ).join('\n');
      expect(() => splitStockLines(content), throwsFormatException);
    });
  });

  test('credit names the creator, the site and the licence', () {
    final base = StockImage(
      id: '1',
      bytes: Uint8List(0),
      extension: 'jpg',
      width: 1,
      height: 1,
      creator: 'Gael "G" Varoquaux',
      license: 'by-sa',
      licenseVersion: '2.0',
      provider: 'flickr',
    );
    expect(base.credit, "Photo: Gael 'G' Varoquaux (Flickr), CC BY-SA 2.0");
    final anonymous = StockImage(
      id: '2',
      bytes: Uint8List(0),
      extension: 'jpg',
      width: 1,
      height: 1,
      license: 'cc0',
      provider: 'wikimedia',
    );
    expect(anonymous.credit, 'Photo: Wikimedia Commons, CC0');
  });

  test('reads the pixel size from PNG and JPEG headers', () {
    expect(imageSizeOf(_png(31, 17)), (31, 17));
    expect(imageSizeOf(_jpeg(640, 360)), (640, 360));
    expect(imageSizeOf(Uint8List.fromList([1, 2, 3, 4])), isNull);
  });

  group('Openverse', () {
    test('asks for reusable licences, skips avoided ids, falls back to the '
        'thumbnail and scales big photos down', () async {
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        if (request.url.host == 'api.openverse.org' &&
            request.url.path == '/v1/images/') {
          return http.Response(
            jsonEncode({
              'results': [
                {'id': 'used', 'url': 'https://img.test/used.jpg'},
                {
                  'id': 'fresh',
                  'url': 'https://img.test/missing.jpg',
                  'thumbnail': 'https://img.test/thumb.jpg',
                  'title': 'Lake',
                  'creator': 'Ann',
                  'license': 'by',
                  'license_version': '4.0',
                  'provider': 'flickr',
                  'foreign_landing_url': 'https://flickr.test/1',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/thumb.jpg') {
          return http.Response.bytes(_jpeg(2400, 1200), 200);
        }
        return http.Response('gone', 404);
      });
      final image = await OpenverseStockImages(
        client: client,
      ).find('mountain lake', avoid: {'used'});

      final search = requested.first;
      expect(search.queryParameters['q'], 'mountain lake');
      expect(search.queryParameters['license'], 'cc0,pdm,by,by-sa');
      expect(search.queryParameters['mature'], 'false');
      expect(
        requested.map((u) => u.path),
        isNot(contains('/used.jpg')),
        reason: 'an avoided photo is never downloaded',
      );
      expect(image.id, 'fresh');
      expect(image.width, OpenverseStockImages.maxWidth);
      expect(image.height, 800);
      expect(imageSizeOf(image.bytes), (1600, 800));
      expect(image.credit, 'Photo: Ann (Flickr), CC BY 4.0');
      expect(image.landingUrl, 'https://flickr.test/1');
    });

    test('explains when nothing usable is found', () async {
      final client = MockClient(
        (request) async => http.Response(jsonEncode({'results': []}), 200),
      );
      expect(
        OpenverseStockImages(client: client).find('zzz'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('No free stock photo'),
          ),
        ),
      );
    });
  });

  group('Word pictures', () {
    test('image lines round-trip and unsafe names stay text', () {
      final blocks = parseDocMarkdown(
        '![Harbour at dawn](image:photo-1.jpg "Photo: Ann (Flickr), CC BY 2.0")\n\n'
        '![Escape](image:../../secret.jpg)',
      );
      expect(blocks.first.type, DocBlockType.image);
      expect(blocks.first.src, 'photo-1.jpg');
      expect(blocks.first.text, 'Harbour at dawn');
      expect(blocks.first.credit, 'Photo: Ann (Flickr), CC BY 2.0');
      expect(blocks.last.type, DocBlockType.paragraph);
      expect(
        parseDocMarkdown(blocks.first.toMarkdown()).single.src,
        'photo-1.jpg',
      );
      final json = DocBlock.fromJson(blocks.first.toJson());
      expect(json.src, 'photo-1.jpg');
      expect(
        DocBlock.fromJson({'t': 'image', 's': r'..\x.jpg'}).type,
        DocBlockType.paragraph,
      );
    });

    test('the .docx embeds the picture with its caption and credit', () {
      final doc = OfficeDocument(
        OfficeKind.docx,
        blocks: [
          const DocBlock(DocBlockType.paragraph, text: 'Before'),
          const DocBlock(
            DocBlockType.image,
            text: 'Harbour',
            src: 'photo-1.jpg',
            credit: 'Photo: Ann, CC BY 2.0',
          ),
          const DocBlock(DocBlockType.image, text: 'Lost', src: 'gone.jpg'),
        ],
      );
      final picture = _jpeg(400, 200);
      final parts = _unzip(
        exportOfficeDocument(doc, images: {'photo-1.jpg': picture}),
      );
      expect(parts['word/media/photo-1.jpg'], picture);
      expect(
        parts.keys.where((k) => k.startsWith('word/media/')),
        hasLength(1),
      );
      final types = utf8.decode(parts['[Content_Types].xml']!);
      expect(types, contains('Extension="jpg" ContentType="image/jpeg"'));
      final rels = utf8.decode(parts['word/_rels/document.xml.rels']!);
      expect(rels, contains('Target="media/photo-1.jpg"'));
      final xml = utf8.decode(parts['word/document.xml']!);
      expect(xml, contains('<a:blip r:embed="rId3"/>'));
      expect(xml, contains('cx="5760720" cy="2880360"'));
      expect(xml, contains('Photo: Ann, CC BY 2.0'));
      expect(
        xml,
        contains('>Lost<'),
        reason: 'a missing picture keeps its caption',
      );
      expect(
        utf8.decode(parts['word/styles.xml']!),
        contains('w:styleId="Caption"'),
      );
    });
  });

  group('tools', () {
    late ChatDatabase db;
    late ChatRepository repo;
    late Directory directory;

    setUp(() async {
      db = ChatDatabase(NativeDatabase.memory());
      repo = ChatRepository(db);
      directory = await Directory.systemTemp.createTemp('luma_stock_');
    });

    tearDown(() async {
      await db.close();
      await directory.delete(recursive: true);
    });

    test('edit_office_file places stock photos in a Word document', () async {
      final stock = _FakeStock(failing: {'unicorn office'});
      final workbench = AssistantWorkbench(
        repo,
        directory: () async => directory,
        stockImages: stock,
      );
      addTearDown(workbench.dispose);
      final chat = await repo.createConversation();
      final created = await workbench.execute(
        chat,
        AssistantWorkbench.createTool,
        {'type': 'docx', 'name': 'trip'},
      );
      final id = created['file_id'];
      final result = await workbench
          .execute(chat, AssistantWorkbench.editTool, {
            'file_id': id,
            'action': 'append',
            'content':
                '# Harbour\n\nBoats leave early.\n\n'
                '![Morning boats](stock:harbour sunrise)\n\n'
                '![Office](stock:unicorn office)\n\nThe end.',
          });
      expect(result['status'], 'saved');
      final pictures = result['pictures'] as List;
      expect(pictures.single['image'], 'photo-1.jpg');
      expect(pictures.single['credit'], 'Photo: Ann Lee (Flickr), CC BY 2.0');
      expect(
        (result['warnings'] as List).first,
        contains('"Office" was left out'),
      );
      final blocks = workbench.session!.document.blocks;
      expect(blocks.map((b) => b.type), [
        DocBlockType.heading,
        DocBlockType.paragraph,
        DocBlockType.image,
        DocBlockType.paragraph,
      ]);
      final path = created['path'] as String;
      expect(
        File('${AssistantWorkbench.imagesDir(path)}/photo-1.jpg').existsSync(),
        isTrue,
      );
      final docx = _unzip(File(path).readAsBytesSync());
      expect(docx['word/media/photo-1.jpg'], isNotNull);

      await workbench.execute(chat, AssistantWorkbench.editTool, {
        'file_id': id,
        'action': 'append',
        'content': '![Second](stock:harbour sunrise)',
      });
      expect(
        stock.avoided.last,
        contains('photo-1'),
        reason: 'the same photo is not placed twice',
      );

      final readBack = await workbench.execute(
        chat,
        AssistantWorkbench.readTool,
        {'file_id': id, 'index': 2},
      );
      expect(
        readBack['content'],
        contains('![Morning boats](image:photo-1.jpg'),
      );
    });

    test('made-up pictures and pictures on slides are refused', () async {
      final workbench = AssistantWorkbench(
        repo,
        directory: () async => directory,
        stockImages: _FakeStock(),
      );
      addTearDown(workbench.dispose);
      final chat = await repo.createConversation();
      final doc = await workbench.execute(chat, AssistantWorkbench.createTool, {
        'type': 'docx',
        'name': 'a',
      });
      final invented = await workbench
          .execute(chat, AssistantWorkbench.editTool, {
            'file_id': doc['file_id'],
            'action': 'append',
            'content': '![Cat](image:cat.jpg)',
          });
      expect(invented['status'], 'invalid');
      expect(workbench.session!.document.blocks, isEmpty);

      final deck = await workbench.execute(
        chat,
        AssistantWorkbench.createTool,
        {'type': 'pptx', 'name': 'b'},
      );
      final slide = await workbench.execute(chat, AssistantWorkbench.editTool, {
        'file_id': deck['file_id'],
        'action': 'append',
        'content': '# Title\n![Cat](stock:cat)',
      });
      expect(slide['status'], 'invalid');
    });

    test('create_artifact lays stock photos out in a PDF', () async {
      final stock = _FakeStock();
      final store = AssistantArtifactStore(
        repo,
        directory: () async => directory,
        stockImages: stock,
      );
      final chat = await repo.createConversation();
      final result = await store.create(chat, {
        'name': 'flyer',
        'type': 'pdf',
        'content':
            'Harbour walk\n\nMeet at the pier.\n'
            '![Boats at dawn](stock:harbour boats)\n'
            'Bring a coat.',
      });
      expect(result['status'], 'created');
      expect(stock.queries, ['harbour boats']);
      expect((result['pictures'] as List).single['caption'], 'Boats at dawn');
      final pdf = PdfDocument(
        inputBytes: File(result['path'] as String).readAsBytesSync(),
      );
      addTearDown(pdf.dispose);
      final text = PdfTextExtractor(pdf).extractText();
      expect(text, contains('Meet at the pier.'));
      expect(text, contains('Boats at dawn'));
      expect(text, contains('CC BY 2.0'));
      expect(text, contains('Bring a coat.'));
      expect(text, isNot(contains('stock:')));
    });
  });
}
