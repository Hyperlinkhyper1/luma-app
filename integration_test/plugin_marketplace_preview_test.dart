// Renders plugin detail pages against the local plugins/ folder, so new
// screenshots and manifests can be checked before they are pushed:
//
//   flutter test integration_test/plugin_marketplace_preview_test.dart -d windows
//
// Writes luma_detail_<id>.png to the system temp folder.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:luma/features/plugins/data/plugin_database.dart';
import 'package:luma/features/plugins/plugin_catalog_service.dart';
import 'package:luma/features/plugins/plugin_repository.dart';
import 'package:luma/features/plugins/plugin_scope.dart';
import 'package:luma/features/plugins/plugins_page.dart';

import '../tool/plugin_screenshots/harness.dart';
import '../tool/plugin_screenshots/shots.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  const ids = String.fromEnvironment('PLUGINS', defaultValue: 'subway-builder,calculator,mind-map');
  for (final id in ids.split(',')) {
    testWidgets('detail $id', (tester) async {
      await prepareShotEnvironment();
      const size = Size(1360, 1000);
      await binding.setSurfaceSize(size);
      final plugins = '${projectRoot.path}/plugins';
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final file = File('$plugins${Uri.decodeComponent(req.uri.path)}');
        if (await file.exists()) {
          req.response.headers.contentType = ContentType('image', 'jpeg');
          await req.response.addStream(file.openRead());
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });
      PluginCatalogService.screenshotBase = 'http://127.0.0.1:${server.port}';
      final service = PluginCatalogService(
        get: (uri) async {
          final rel = uri.path.split('/plugins/').last;
          final file = File('$plugins/$rel');
          return http.Response.bytes(
            await file.readAsBytes(),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        },
      );
      final repo = PluginRepository(
        PluginDatabase(NativeDatabase.memory()),
        service,
      );
      final focus = ValueNotifier<String?>(id);
      final capture = GlobalKey();
      final page = await base(
        PluginScope(
          repository: repo,
          child: PluginsPage(
            onOpenPlugin: (_) {},
            focusRequest: focus,
            catalogService: service,
          ),
        ),
      );
      await tester.pumpWidget(shotApp(capture, size, page));
      await settle(tester, 4000);
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '${Directory.systemTemp.path}/luma_detail_$id.png',
      ).writeAsBytesSync(png!.buffer.asUint8List());
      while (tester.takeException() != null) {}
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 500);
      while (tester.takeException() != null) {}
      await server.close(force: true);
    });
  }
}
