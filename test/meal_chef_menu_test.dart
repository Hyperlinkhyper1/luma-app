import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:drift/native.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_api.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/chef_deals.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/chef_kitchen.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/chef_menu_view.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/chef_planner.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/chef_recipes.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/meal_chef_api.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/meal_chef_models.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_models.dart';
import 'package:luma/features/plugins/installed/recipe_book/chef/meal_chef_page.dart';
import 'package:luma/features/plugins/installed/recipe_book/data/recipe_book_database.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_book_controller.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

/// Set to a folder to look at the menu, with real recipes and photos from the
/// supermarkets' websites.
final _pictures = Platform.environment['MEAL_CHEF_PICTURES'];

String _page(String name, {String image = 'https://cdn.recipes.lidl/a.jpg'}) =>
    '<script type="application/ld+json">${jsonEncode({
          '@graph': [
            {
              '@type': 'Recipe',
              'name': name,
              'image': ['https://evil.example/x.jpg', image],
              'prepTime': 'PT15M',
              'cookTime': 'PT1H5M',
              'recipeYield': '4 porties',
              'recipeIngredient': ['300 g orzo', '1 ui &amp; prei'],
              'recipeInstructions': [
                {'@type': 'HowToStep', 'text': 'Kook de orzo.'},
              ],
            },
          ],
        })}</script>';

class _FakeChef extends MealChefApi {
  _FakeChef() : super('https://luma.test');

  final menus = <Map<String, Object?>>[];
  final cooked = <Map<String, Object?>>[];
  List<ChefDish> Function(Map<String, Object?>)? dishes;
  final failing = <String>{};
  int atOnce = 0, most = 0;
  bool old = false;

  @override
  Future<(String, List<ChefDish>)> menu(Map<String, Object?> body,
      {required String signIn, required String unreachable}) async {
    menus.add(body);
    if (old) throw const MealChefException('no', status: 404);
    return ('Hoi', dishes!(body));
  }

  @override
  Future<ChefMeal> plan(Map<String, Object?> body,
      {required String signIn, required String unreachable}) async {
    cooked.add(body);
    most = math.max(most, ++atOnce);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    atOnce--;
    final title = (body['dish'] as Map?)?['title'] as String? ?? 'Los';
    if (failing.contains(title)) throw const MealChefException('Mislukt');
    return ChefMeal.tryParse({
      'title': title,
      'ingredients': [
        {'name': 'Orzo', 'amount': '300', 'unit': 'g'},
      ],
      'steps': ['Kook.'],
      'message': 'Klaar',
    })!;
  }
}

class _Sync extends ChangeNotifier implements SyncService {
  @override
  bool get serverReady => true;
  @override
  String? get serverUrl => 'https://luma.test';
  @override
  String? get authToken => 'token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _FakeRecipes extends ChefRecipeSource {
  _FakeRecipes() : super(client: MockClient((_) async => http.Response('', 404)));

  int asked = 0;

  @override
  Future<List<StoreRecipe>> find(
      {required List<String> stores,
      required int days,
      String wishes = '',
      Set<String> avoid = const {}}) async {
    asked++;
    return [
      for (var i = 0; i < 20; i++)
        StoreRecipe(
          id: 'jumbo:$asked-$i',
          store: 'jumbo',
          url: 'https://www.jumbo.com/recepten/$i',
          title: 'Recept $i',
          ingredients: const ['orzo'],
        ),
    ];
  }
}

ChefPlanner _planner(MealChefApi api, {int days = 7, ChefRecipeSource? recipes}) =>
    ChefPlanner(
      api: api,
      recipes: recipes ?? _FakeRecipes(),
      findDeals: () async => const [],
      answers: const MealChefAnswers(
        allergies: '',
        people: 2,
        useDeals: null,
        stores: ['jumbo'],
        notes: '',
        appliances: {'airfryer'},
      ),
      days: days,
      language: 'nl',
      errors: (signIn: 'in', unreachable: 'weg'),
      start: DateTime(2027, 1, 4),
    );

List<ChefDish> _week(Map<String, Object?> body, {Set<int> keep = const {}}) => [
      for (var i = 0; i < (body['days']! as int); i++)
        ChefDish(
          title: 'Dag ${i + 1}${keep.isEmpty || keep.contains(i) ? '' : ' nieuw'}',
          recipeId: ((body['recipes'] as List)[i] as Map)['id'] as String,
          keep: keep.contains(i),
        ),
    ];

RemoteProduct _deal(String id, String name, {String? text = '25% korting'}) =>
    RemoteProduct(
      id: id,
      name: name,
      brand: null,
      category: null,
      imageUrl: null,
      market: const RemoteMarket(id: 1, slug: 'ah', name: 'AH'),
      price: 1,
      oldPrice: 2,
      isDiscounted: true,
      quantity: null,
      discountPercentage: null,
      discountText: text,
    );

class _DealsApi extends GroceriesApi {
  _DealsApi(this.shelves);

  final Map<String, List<RemoteProduct>> shelves;
  final asked = <String?>[];

  @override
  Future<List<ProductCategory>> fetchCategories(
          {List<String>? marketSlugs}) async =>
      [for (final name in shelves.keys) ProductCategory(name: name, count: 1)];

  @override
  Future<List<RemoteProduct>> search({
    String? query,
    List<String>? marketSlugs,
    String? category,
    bool onlyDeals = false,
    ProductSort sort = ProductSort.relevance,
    int limit = 40,
    int offset = 0,
  }) async {
    if (offset == 0) asked.add(category);
    return (shelves[category] ?? const []).skip(offset).take(limit).toList();
  }
}

void main() {
  group('supermarket recipes', () {
    test('reads the schema.org recipe and only a photo of a supermarket', () {
      final recipe = parseStoreRecipe(_page('Orzo'),
          id: 'lidl:orzo', store: 'lidl', url: 'https://recepten.lidl.nl/x')!;
      expect(recipe.title, 'Orzo');
      expect(recipe.minutes, 80);
      expect(recipe.servings, '4 porties');
      expect(recipe.ingredients, ['300 g orzo', '1 ui & prei']);
      expect(recipe.steps, ['Kook de orzo.']);
      expect(recipe.imageUrl, 'https://cdn.recipes.lidl/a.jpg');
      final odd = parseStoreRecipe(
          _page('Orzo', image: 'https://recipes.lidl.evil.example/a.jpg'),
          id: 'a',
          store: 'lidl',
          url: 'b')!;
      expect(odd.imageUrl, isNull);
      expect(parseStoreRecipe('<html></html>', id: 'a', store: 'ah', url: 'b'),
          isNull);
    });

    test('skips desserts, keeps what it read and never opens an AH recipe',
        () async {
      final folder = await Directory.systemTemp.createTemp('store_recipes');
      addTearDown(() => folder.delete(recursive: true));
      final asked = <String>[];
      final client = MockClient((request) async {
        asked.add('${request.url}');
        final url = '${request.url}';
        if (url.endsWith('recipes.xml')) {
          return http.Response(
              '<loc>https://www.ah.nl/allerhande/recept/R-R1/kip-met-rijst</loc>'
              '<loc>https://www.ah.nl/allerhande/recept/R-R2/appeltaart</loc>',
              200);
        }
        if (url.endsWith('sitemap.xml')) {
          return http.Response(
              '<loc>https://recepten.lidl.nl/recept/orzo-met-zalm</loc>'
              '<loc>https://recepten.lidl.nl/recept/chocolademousse</loc>',
              200);
        }
        return http.Response(_page('Orzo met zalm'), 200);
      });
      Future<List<StoreRecipe>> find() =>
          ChefRecipeSource(client: client, folder: folder)
              .find(stores: ['ah', 'lidl'], days: 3);
      final found = await find();
      expect(found.map((r) => r.title), ['Kip met rijst', 'Orzo met zalm']);
      expect(asked.where((u) => u.contains('/allerhande/recept/')), isEmpty);
      final before = asked.length;
      expect(await find(), hasLength(2));
      expect(asked, hasLength(before));
    });

    test('a store that is down adds nothing', () async {
      final folder = await Directory.systemTemp.createTemp('store_recipes');
      addTearDown(() => folder.delete(recursive: true));
      final source = ChefRecipeSource(
          client: MockClient((_) async => throw const SocketException('x')),
          folder: folder);
      expect(await source.find(stores: ['jumbo', 'lidl'], days: 7), isEmpty);
    });
  });

  group('deals', () {
    test('come from the departments people cook from', () async {
      final api = _DealsApi({
        'Non-food en HEMA': [_deal('game', 'Weerwolven')],
        'Vleeswaren': [_deal('ham', 'Ham')],
        'Vlees': [
          for (var i = 0; i < 130; i++)
            _deal('bulk$i', 'Kipfilet 4-pack', text: '3% volume voordeel'),
          _deal('kip', 'Kipfilet'),
        ],
        'Groente, aardappelen': [_deal('ui', 'Uien', text: null)],
      });
      final deals = await fetchMealChefDeals(api, ['ah']);
      expect(deals.map((d) => d.id), ['kip', 'ui']);
      expect(api.asked, ['Vlees', 'Groente, aardappelen']);
    });

    test('leave out what is no ingredient or no real deal', () {
      expect(isCookingDeal(_deal('a', 'Zalmfilet')), isTrue);
      expect(isCookingDeal(_deal('a', 'Broccoli 2-pack', text: null)), isTrue);
      expect(isCookingDeal(_deal('a', 'Chocomel vol')), isFalse);
      expect(
          isCookingDeal(
              _deal('a', 'Melk', text: 'Alleen online 10% korting')),
          isFalse);
    });

    test('fill a store without passing the server cap', () async {
      final api = _DealsApi({
        for (final c in ['Vlees', 'Vis', 'Groente', 'Kaas', 'Pasta', 'Diepvries'])
          c: [for (var i = 0; i < 90; i++) _deal('$c$i', '$c $i')],
      });
      expect(await fetchMealChefDeals(api, ['ah']),
          hasLength(kMealChefDealsPerStore));
    });
  });

  group('menu', () {
    test('cooks every day of a week, three at a time, for this kitchen',
        () async {
      final api = _FakeChef()..dishes = _week;
      final planner = _planner(api);
      await planner.plan();
      expect(planner.complete, isTrue);
      expect(planner.menu, hasLength(7));
      expect(api.most, 3);
      expect(api.menus.single['appliances'], ['airfryer']);
      expect(api.menus.single['startWeekday'], DateTime.monday);
      expect(api.cooked, hasLength(7));
      expect((api.cooked.first['recipe'] as Map)['title'], 'Recept 0');
      expect(planner.dateOf(6), DateTime(2027, 1, 10));
    });

    test('swapping one day leaves the others as they are', () async {
      final api = _FakeChef()..dishes = _week;
      final planner = _planner(api);
      await planner.plan();
      final before = planner.menu.map((d) => d.meal).toList();
      api
        ..cooked.clear()
        ..dishes = (b) => _week(b, keep: {0, 1, 3, 4, 5, 6});
      await planner.plan(swap: {2});
      expect(api.menus.last['swapDays'], [3]);
      expect(api.cooked, hasLength(1));
      for (var i = 0; i < 7; i++) {
        expect(identical(planner.menu[i].meal, before[i]), i != 2);
      }
    });

    test('a failed day can be tried again by itself', () async {
      final api = _FakeChef()
        ..dishes = _week
        ..failing.add('Dag 2');
      final planner = _planner(api);
      await planner.plan();
      expect(planner.complete, isFalse);
      expect(planner.menu[1].state, ChefDayState.failed);
      expect(planner.menu[1].error, 'Mislukt');
      api.failing.clear();
      await planner.retry(1);
      expect(planner.complete, isTrue);
    });

    test('an older server still cooks a single meal, but not a week',
        () async {
      final single = _planner(_FakeChef()..old = true, days: 1);
      await single.plan();
      expect(single.menu.single.title, 'Los');
      expect(single.message, 'Klaar');
      final week = _planner(_FakeChef()..old = true);
      await expectLater(week.plan(), throwsA(isA<MealChefException>()));
      expect(week.busy, isFalse);
    });
  });

  test('a recipe remembers its supermarket, and older ones still load', () {
    final now = DateTime(2027);
    final recipe = ChefMeal.tryParse({
      'title': 'Orzo',
      'ingredients': <Object>[],
      'steps': <Object>[],
    })!
        .toLocalRecipe('chef_1', now, sourceUrl: 'https://www.jumbo.com/x')
        .copyWith(photoFromSource: true);
    final json = jsonDecode(jsonEncode(recipe.toJson())) as Map<String, dynamic>;
    final read = LocalRecipe.fromJson(json);
    expect(read.sourceUrl, 'https://www.jumbo.com/x');
    expect(read.photoFromSource, isTrue);
    final old = LocalRecipe.fromJson(json
      ..remove('sourceUrl')
      ..remove('photoFromSource'));
    expect(old.sourceUrl, isNull);
    expect(old.photoFromSource, isFalse);
  });

  group('screens', () {
    final key = GlobalKey();

    Widget app(Widget child, {String language = 'en'}) => MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(language),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: RepaintBoundary(
            key: key,
            child: Scaffold(
              body: SingleChildScrollView(
                  padding: const EdgeInsets.all(20), child: child),
            ),
          ),
        );

    void size(WidgetTester tester, Size size) {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Widget view(ChefPlanner planner,
            {int selected = 0, ValueChanged<int>? onSwap}) =>
        ListenableBuilder(
          listenable: planner,
          builder: (_, _) => ChefMenuView(
            planner: planner,
            selected: selected,
            onSelect: (_) {},
            onSwap: onSwap ?? (_) {},
            onRetry: planner.retry,
            onPickStart: () {},
          ),
        );

    for (final (name, width) in [('phone', 360.0), ('desktop', 1080.0)]) {
      for (final language in ['en', 'nl', 'fr', 'es', 'zh']) {
        testWidgets('a week fits on a $name in $language', (tester) async {
          size(tester, Size(width, 1400));
          final planner = _planner(_FakeChef()
            ..dishes = _week
            ..failing.add('Dag 3'));
          await tester.runAsync(planner.plan);
          int? swapped;
          await tester.pumpWidget(app(
              view(planner, onSwap: (i) => swapped = i),
              language: language));
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.text('Dag 7'), findsOneWidget);
          await tester.tap(find.byIcon(Icons.shuffle_rounded).at(4));
          expect(swapped, 4);
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final width in [360.0, 1200.0]) {
      testWidgets('from the questions to a week in the planner at $width',
          (tester) async {
        size(tester, Size(width, 900));
        StorageGuardService.instance = StorageGuardService();
        final folder = Directory.systemTemp.createTempSync('meal_chef');
        final paths = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _Paths(folder.path);
        addTearDown(() {
          PathProviderPlatform.instance = paths;
          folder.deleteSync(recursive: true);
        });
        final sync = _Sync();
        final db = RecipeBookDatabase(NativeDatabase.memory());
        final controller = RecipeBookController(sync, db);
        final settings = (await tester.runAsync(SettingsController.load))!;
        settings.setSelectedPlanId('nova');
        final api = _FakeChef()..dishes = _week;
        await tester.pumpWidget(SettingsScope(
          controller: settings,
          child: SyncScope(
            service: sync,
            child: MaterialApp(
              locale: const Locale('en', 'US'),
              localizationsDelegates: L.localizationsDelegates,
              supportedLocales: L.supportedLocales,
              theme: LumaTheme.dark,
              home: MealChefPage(
                controller: controller,
                initialDay: DateTime(2030, 1, 7),
                api: api,
                recipes: _FakeRecipes(),
              ),
            ),
          ),
        ));

        Future<void> settle() async {
          for (var i = 0; i < 6; i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 15)));
            await tester.pump(const Duration(milliseconds: 150));
          }
        }

        Future<void> until(bool Function() done) async {
          for (var i = 0; i < 40 && !done(); i++) {
            await settle();
          }
          await settle();
        }

        Future<void> tap(String text) async {
          await settle();
          final target = find.text(text).last;
          await tester.ensureVisible(target);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(target);
          await settle();
          expect(tester.takeException(), isNull, reason: text);
        }

        await tap('Full week');
        await tap('No allergies');
        await tap('4');
        await tap('Air fryer');
        await tap('Continue');
        expect(controller.appliances, {'hob', 'oven', 'airfryer'});
        if (find.text('Jumbo').evaluate().isEmpty) {
          final deals = find.text("No, doesn't matter");
          if (deals.evaluate().isNotEmpty) {
            await tap("No, doesn't matter");
            await tap('Jumbo');
            await tap('Continue');
          }
        }
        await tap('No notes');
        expect(find.text('Your menu'), findsOneWidget);
        expect(api.menus.single['days'], 7);
        expect(api.menus.single['people'], 4);
        await tap('Add to planner');
        await until(() => controller.plannedCount == 7);
        for (var i = 0; i < 7; i++) {
          expect(
              controller
                  .plannedForDate(DateTime(2030, 1, 7 + i))
                  .map((m) => m.title),
              ['Dag ${i + 1}']);
        }

        api.dishes = (b) => _week(b, keep: {1, 2, 3, 4, 5, 6});
        final swap = find.byTooltip('Swap this dish').first;
        await tester.ensureVisible(swap);
        await settle();
        await tester.tap(swap);
        await until(() => api.cooked.length == 8);
        expect(api.menus.last['swapDays'], [1]);
        await tap('Add to planner');
        await until(() => controller
            .plannedForDate(DateTime(2030, 1, 7))
            .any((m) => m.title == 'Dag 1 nieuw'));
        await until(() => controller.plannedCount == 7);
        expect(
            controller
                .plannedForDate(DateTime(2030, 1, 7))
                .map((m) => m.title),
            ['Dag 1 nieuw']);
        expect(controller.plannedCount, 7);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(db.close);
        await tester.pump(const Duration(seconds: 30));
      });
    }

    testWidgets('an AH dish has its whole recipe in luma and no link',
        (tester) async {
      size(tester, const Size(1080, 1400));
      const ah = StoreRecipe(
        id: 'ah:R-R1',
        store: 'ah',
        url: 'https://www.ah.nl/allerhande/recept/R-R1/kip-met-rijst',
        title: 'Kip met rijst',
      );
      final planner = _planner(_FakeChef()..dishes = _week,
          days: 1, recipes: _FixedRecipes([ah]));
      await tester.runAsync(planner.plan);
      await tester.pumpWidget(app(view(planner)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Inspired by Albert Heijn'), findsOneWidget);
      expect(find.byIcon(Icons.open_in_new_rounded), findsNothing);
      expect(find.text('Orzo'), findsOneWidget);
      expect(find.text('300 g'), findsOneWidget);
      expect(find.text('Kook.'), findsOneWidget);
    });

    testWidgets('the kitchen picker adds and removes', (tester) async {
      size(tester, const Size(360, 900));
      var chosen = {'oven'};
      await tester.pumpWidget(app(StatefulBuilder(
        builder: (_, set) => KitchenPicker(
            selected: chosen, onChanged: (s) => set(() => chosen = s)),
      )));
      await tester.tap(find.text('Air fryer'));
      await tester.pump();
      await tester.tap(find.text('Oven'));
      await tester.pump();
      expect(chosen, {'airfryer'});
      expect(tester.takeException(), isNull);
    });

    testWidgets('pictures', (tester) async {
      Future<ByteData> read(File file) async =>
          ByteData.sublistView(await file.readAsBytes());
      final fonts = Directory('${Platform.environment['FLUTTER_ROOT']}'
          '/bin/cache/artifacts/material_fonts');
      await tester.runAsync(() async {
        final icons = FontLoader('MaterialIcons');
        for (final file in fonts.listSync().whereType<File>()) {
          if (file.path.toLowerCase().contains('materialicons')) {
            icons.addFont(read(file));
          }
        }
        await icons.load();
        for (final family in ['Roboto', 'Segoe UI']) {
          final text = FontLoader(family);
          for (final f in ['segoeui', 'segoeuib', 'seguisb']) {
            text.addFont(read(File('C:/Windows/Fonts/$f.ttf')));
          }
          await text.load();
        }
      });
      HttpOverrides.global = null;
      final folder = Directory('$_pictures/cache');
      final source = ChefRecipeSource(folder: folder);
      late List<StoreRecipe> found;
      await tester.runAsync(() async {
        final watch = Stopwatch()..start();
        found = await source
            .find(stores: ['jumbo', 'ah', 'lidl', 'hoogvliet'], days: 7);
        // ignore: avoid_print
        print('${found.length} recipes in ${watch.elapsedMilliseconds} ms\n'
            '${found.map((r) => '${r.store} ${r.title} ${r.minutes}m '
                '${r.ingredients.length} ${r.imageUrl != null}').join('\n')}');
      });
      final shown = found.where((r) => r.imageUrl != null).toList()
        ..shuffle(math.Random(1));
      final api = _RealChef(shown);
      final planner = _planner(api, recipes: _FixedRecipes(shown));
      await tester.runAsync(planner.plan);

      Future<void> shoot(String name) async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 250)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_pictures/$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      size(tester, const Size(1080, 1500));
      await tester.pumpWidget(app(const SizedBox()));
      await tester.runAsync(() => Future.wait([
            for (final r in shown.take(7))
              precacheImage(
                  ResizeImage.resizeIfNeeded(
                      1100, null, NetworkImage(r.imageUrl!)),
                  key.currentContext!,
                  onError: (e, _) => fail('${r.imageUrl}: $e')),
          ]));
      await tester.pumpWidget(app(view(planner, selected: 1), language: 'nl'));
      await shoot('week');
      tester.view.physicalSize = const Size(390, 1900);
      await shoot('week_phone');
      tester.view.physicalSize = const Size(640, 420);
      await tester.pumpWidget(app(
          KitchenPicker(
              selected: const {'hob', 'oven', 'airfryer'}, onChanged: (_) {}),
          language: 'nl'));
      await shoot('kitchen');
      planner.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    }, skip: _pictures == null);
  });
}

class _FixedRecipes extends ChefRecipeSource {
  _FixedRecipes(this.list);
  final List<StoreRecipe> list;

  @override
  Future<List<StoreRecipe>> find(
          {required List<String> stores,
          required int days,
          String wishes = '',
          Set<String> avoid = const {}}) async =>
      list;
}

/// Answers with the supermarkets' recipes as they are.
class _RealChef extends MealChefApi {
  _RealChef(this.recipes) : super('https://luma.test');
  final List<StoreRecipe> recipes;

  @override
  Future<(String, List<ChefDish>)> menu(Map<String, Object?> body,
          {required String signIn, required String unreachable}) async =>
      (
        '',
        [
          for (final r in recipes.take(7))
            ChefDish(title: r.title, minutes: r.minutes, recipeId: r.id),
        ],
      );

  @override
  Future<ChefMeal> plan(Map<String, Object?> body,
      {required String signIn, required String unreachable}) async {
    final r = body['recipe']! as Map;
    return ChefMeal.tryParse({
      'title': r['title'],
      'description': 'Een voorbeeld van hoe de chef het gerecht omschrijft.',
      'servings': 2,
      'cookMinutes': r['minutes'] ?? 0,
      'ingredients': [
        for (final (i, s) in (r['ingredients'] as List).indexed)
          {
            'name': s,
            'amount': i.isEven ? '200' : '2',
            'unit': i.isEven ? 'g' : 'piece',
            'dealId': i == 1 ? 'x' : '',
            'pantry': i > 6,
          },
      ],
      'steps': r['steps'] ?? ['Kook.'],
    })!;
  }
}
