import 'package:flutter_test/flutter_test.dart';
import 'package:zonixweb/features/shops/models/product.dart';

void main() {
  group('Product.fromMap', () {
    test('reads stock from count ahead of the legacy stock field', () {
      final product = Product.fromMap('p1', {
        'name': 'Tea',
        'count': 7,
        'stock': 99,
      });

      expect(product.stock, 7);
      expect(product.hasCount, isTrue);
    });

    test('falls back to stock when count is missing', () {
      final product = Product.fromMap('p1', {'name': 'Tea', 'stock': 12});

      expect(product.stock, 12);
      expect(product.hasCount, isFalse);
    });

    test('a null count is not a count', () {
      final product = Product.fromMap('p1', {
        'name': 'Tea',
        'count': null,
        'stock': 3,
      });

      expect(product.stock, 3);
      expect(product.hasCount, isFalse);
    });

    test('reads cost from cost_price ahead of cost', () {
      final product = Product.fromMap('p1', {
        'name': 'Tea',
        'cost_price': 40,
        'cost': 10,
      });

      expect(product.cost, 40.0);
    });

    test('falls back to cost when cost_price is missing', () {
      final product = Product.fromMap('p1', {'name': 'Tea', 'cost': 10});

      expect(product.cost, 10.0);
    });
  });

  group('Product.toMap', () {
    test('writes the mobile app field names', () {
      final map = const Product(
        id: 'p1',
        name: 'Tea',
        category: 'Drinks',
        price: 120,
        cost: 80,
        stock: 5,
      ).toMap();

      expect(map['count'], 5);
      expect(map['cost_price'], 80);
      expect(map.containsKey('stock'), isFalse);
      expect(map.containsKey('cost'), isFalse);
    });
  });
}
