import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zonixweb/features/shops/models/shop.dart';
import 'package:zonixweb/features/shops/models/shop_list_entry.dart';
import 'package:zonixweb/features/shops/widgets/deleted_shops_notice.dart';
import 'package:zonixweb/features/shops/widgets/shop_tile.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SizedBox(width: 600, child: child)),
    ),
  );

  const liveShop = Shop(
    id: 'psg0001',
    name: 'PSG',
    slug: 'psg0001',
    isActive: true,
    ownerUid: 'owner',
    createdAt: '2026-01-01T00:00:00.000Z',
  );

  group('ShopTile status', () {
    testWidgets('a deleted shop shows Deleted', (tester) async {
      await pump(
        tester,
        ShopTile(
          entry: const ShopListEntry(
            slug: '002',
            indexedName: 'Shop 002',
            shop: null,
            deleted: true,
          ),
          onOpen: () {},
        ),
      );

      expect(find.text('Deleted'), findsOneWidget);
      expect(find.text('missing'), findsNothing);
    });

    testWidgets('an unreadable shop still shows missing', (tester) async {
      await pump(
        tester,
        ShopTile(
          entry: const ShopListEntry(
            slug: '003',
            indexedName: 'Shop 003',
            shop: null,
          ),
          onOpen: () {},
        ),
      );

      expect(find.text('missing'), findsOneWidget);
      expect(find.text('Deleted'), findsNothing);
    });

    testWidgets('a live shop still shows Active', (tester) async {
      await pump(
        tester,
        ShopTile(
          entry: const ShopListEntry(
            slug: 'psg0001',
            indexedName: 'PSG',
            shop: liveShop,
          ),
          onOpen: () {},
        ),
      );

      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Deleted'), findsNothing);
    });
  });

  testWidgets('DeletedShopsNotice lists each shop and its paths', (
    tester,
  ) async {
    await pump(
      tester,
      const DeletedShopsNotice(
        entries: [
          ShopListEntry(
            slug: '002',
            indexedName: 'Shop 002',
            shop: null,
            deleted: true,
          ),
          ShopListEntry(
            slug: '004',
            indexedName: 'Shop 004',
            shop: null,
            deleted: true,
          ),
        ],
      ),
    );

    expect(find.text('2 deleted shops'), findsOneWidget);
    expect(find.text('Shop 002 (002)'), findsOneWidget);
    expect(find.text('Shop 004 (004)'), findsOneWidget);
    expect(find.text('admin_shop_index/002   ·   shops/002'), findsOneWidget);
  });
}
