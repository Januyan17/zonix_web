import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zonixweb/features/shops/models/product.dart';
import 'package:zonixweb/features/shops/widgets/products/product_form_dialog.dart';

void main() {
  ProductFormResult? popped;

  Future<void> openDialog(WidgetTester tester, {Product? product}) async {
    popped = null;
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                popped = await showDialog<ProductFormResult>(
                  context: context,
                  builder: (_) => ProductFormDialog(product: product),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label).first;

  FilledButton saveButton(WidgetTester tester) => tester.widget<FilledButton>(
    find.byWidgetPredicate((w) => w is FilledButton),
  );

  testWidgets('save is disabled until name, category and price are filled', (
    tester,
  ) async {
    await openDialog(tester);
    expect(saveButton(tester).onPressed, isNull);

    await tester.enterText(field('Name'), 'Tea');
    await tester.pump();
    expect(saveButton(tester).onPressed, isNull);

    await tester.enterText(field('Category'), 'Drinks');
    await tester.pump();
    expect(saveButton(tester).onPressed, isNull);

    await tester.enterText(field('Price'), '120');
    await tester.pump();
    expect(saveButton(tester).onPressed, isNotNull);

    await tester.tap(find.byWidgetPredicate((w) => w is FilledButton));
    await tester.pumpAndSettle();
    expect(popped?.category, 'Drinks');
    expect(popped?.price, 120.0);
  });

  testWidgets('clearing a required field shows Required and disables save', (
    tester,
  ) async {
    await openDialog(
      tester,
      product: const Product(
        id: 'p1',
        name: 'Tea',
        category: 'Drinks',
        price: 120,
      ),
    );
    expect(saveButton(tester).onPressed, isNotNull);

    await tester.enterText(field('Price'), '');
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    expect(saveButton(tester).onPressed, isNull);

    await tester.enterText(field('Price'), '99');
    await tester.enterText(field('Category'), '  ');
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    expect(saveButton(tester).onPressed, isNull);
  });
}
