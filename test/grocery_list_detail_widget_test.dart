import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_repository.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_scope.dart';
import 'package:luma/features/plugins/installed/groceries/grocery_list_detail_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

const _listName = 'Groceries for Saturday';
const _launcher = MethodChannel('plugins.flutter.io/url_launcher');

void main() {
  testWidgets('shares all markets in order or only the selected market', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final urls = <Uri>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_launcher, (
      call,
    ) async {
      expect(call.method, 'launch');
      urls.add(Uri.parse(call.arguments['url'] as String));
      return true;
    });

    await _showList(tester, [
      _item(id: 1, market: 'jumbo', marketName: 'Jumbo', name: 'Eggs'),
      _item(
        id: 2,
        market: 'ah',
        marketName: 'Albert Heijn',
        name: 'Café & crème + sugar',
        quantity: 2,
      ),
      _item(id: 3, market: 'ah', marketName: 'Albert Heijn', name: 'Bread'),
    ]);

    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();
    expect(urls.single.origin, 'https://wa.me');
    expect(urls.single.queryParameters, {
      'text':
          '$_listName\n\n*Albert Heijn*\n- 2 × Café & crème + sugar\n'
          '- 1 × Bread\n\n*Jumbo*\n- 1 × Eggs',
    });

    final shareJumbo = find.byTooltip('Share Jumbo on WhatsApp');
    await tester.ensureVisible(shareJumbo);
    await tester.tap(shareJumbo);
    await tester.pumpAndSettle();
    expect(urls, hasLength(2));
    expect(
      urls.last.queryParameters['text'],
      '$_listName\n\n*Jumbo*\n- 1 × Eggs',
    );
  });

  testWidgets('offers to copy the same text when WhatsApp cannot open', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_launcher, (_) async => false);
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });

    await _showList(tester, [
      _item(id: 1, market: 'jumbo', marketName: 'Jumbo', name: 'Eggs'),
    ]);
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    expect(copied, '$_listName\n\n*Jumbo*\n- 1 × Eggs');
  });

  testWidgets('does not offer sharing on an empty list', (tester) async {
    await _showList(tester, []);
    expect(find.text('No items yet'), findsOneWidget);
    expect(find.byIcon(Icons.share_outlined), findsNothing);
  });
}

Future<void> _showList(
  WidgetTester tester,
  List<GroceryListItemRecord> items,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: LumaTheme.dark,
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      home: Scaffold(
        body: GroceriesScope(
          repository: _GroceriesRepository(items),
          child: GroceryListDetailPage(
            listId: 1,
            onBack: () {},
            onOpenSearch: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

GroceryListItemRecord _item({
  required int id,
  required String market,
  required String marketName,
  required String name,
  int quantity = 1,
}) => GroceryListItemRecord(
  id: id,
  listId: 1,
  productId: null,
  market: market,
  marketName: marketName,
  name: name,
  brand: null,
  imageUrl: null,
  category: null,
  price: 2.5,
  quantity: quantity,
  addedAt: DateTime.utc(2026),
);

class _GroceriesRepository implements GroceriesRepository {
  _GroceriesRepository(this.items);

  final List<GroceryListItemRecord> items;

  @override
  Stream<List<GroceryListItemRecord>> watchItems(int listId) =>
      Stream.value(items);

  @override
  Stream<String?> watchListName(int id) => Stream.value(_listName);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
