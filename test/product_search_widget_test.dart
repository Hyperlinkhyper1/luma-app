import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_api.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_scope.dart';
import 'package:luma/features/plugins/installed/groceries/product_search_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _FakeGroceriesApi extends GroceriesApi {
  final sorts = <ProductSort>[];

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
    sorts.add(sort);
    return [
      _product('1', quantity: '6 x 1,5 l', unitPrice: 0.46, unit: 'l'),
      _product('2', unitPrice: 12.5, unit: 'kg'),
      _product('3', quantity: 'per stuk'),
      _product('4'),
    ];
  }

  @override
  Future<List<ProductCategory>> fetchCategories({
    List<String>? marketSlugs,
  }) async => const [];
}

RemoteProduct _product(
  String id, {
  String? quantity,
  double? unitPrice,
  String? unit,
}) => RemoteProduct(
  id: id,
  name: 'Product $id with a name that is long enough to take up two lines',
  brand: null,
  category: null,
  imageUrl: null,
  market: const RemoteMarket(id: 1, slug: 'ah', name: 'Albert Heijn'),
  price: 4.14,
  oldPrice: null,
  isDiscounted: false,
  quantity: quantity,
  discountPercentage: null,
  discountText: null,
  unitPrice: unitPrice,
  unitPriceUnit: unit,
);

void main() {
  for (final size in const [Size(360, 800), Size(1400, 900)]) {
    testWidgets('sorts by and shows the price per kg/L at ${size.width}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _FakeGroceriesApi();
      addTearDown(api.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: GroceriesApiScope(
            api: api,
            child: Scaffold(body: ProductSearchPage(listId: 1, onBack: () {})),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('€0.46/L · 6 x 1,5 l'), findsOneWidget);
      expect(find.text('€12.50/kg'), findsOneWidget);
      expect(find.text('per stuk'), findsOneWidget);

      for (final (label, sort) in const [
        ('Price per kg/L ↑', ProductSort.unitPriceAsc),
        ('Price per kg/L ↓', ProductSort.unitPriceDesc),
      ]) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(api.sorts.last, sort);
      }
    });
  }
}
