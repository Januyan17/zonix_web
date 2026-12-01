import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zonixweb/features/shops/models/product.dart';
import 'package:zonixweb/features/shops/utils/product_writes.dart';

void main() {
  final now = DateTime(2026, 11, 29, 10, 30);
  final nowIso = now.toIso8601String();

  Map<String, Object?> update({
    int? previousStock,
    int? newStock,
    bool hadCount = true,
    String? imageUrl,
  }) => productUpdatePayload(
    name: 'Tea',
    description: null,
    category: 'Drinks',
    sku: null,
    price: 120,
    cost: 80,
    imageUrl: imageUrl,
    previousStock: previousStock,
    newStock: newStock,
    hadCount: hadCount,
    now: now,
  );

  group('stockWriteFor', () {
    test('writes the difference as an increment', () {
      expect(
        stockWriteFor(previousStock: 10, newStock: 15, hadCount: true),
        FieldValue.increment(5),
      );
      expect(
        stockWriteFor(previousStock: 10, newStock: 4, hadCount: true),
        FieldValue.increment(-6),
      );
    });

    test('writes nothing when the stock is unchanged', () {
      expect(
        stockWriteFor(previousStock: 10, newStock: 10, hadCount: true),
        isNull,
      );
    });

    test('writes nothing when the stock field was cleared', () {
      expect(
        stockWriteFor(previousStock: 10, newStock: null, hadCount: true),
        isNull,
      );
    });

    test('writes an absolute value when the doc had no count', () {
      expect(
        stockWriteFor(previousStock: null, newStock: 8, hadCount: false),
        8,
      );
    });

    test('writes an absolute value over a legacy stock field', () {
      // Shown 10 from `stock`, but there's no `count` to increment: an
      // increment would leave count at 2.
      expect(
        stockWriteFor(previousStock: 10, newStock: 12, hadCount: false),
        12,
      );
    });
  });

  group('productUpdatePayload', () {
    test('uses mobile field names and stamps the sync fields', () {
      final payload = update(previousStock: 3, newStock: 5);

      expect(payload['cost_price'], 80);
      expect(payload['count'], FieldValue.increment(2));
      expect(payload.containsKey('stock'), isFalse);
      expect(payload.containsKey('cost'), isFalse);
      expect(payload['updated_at'], nowIso);
      expect(payload['_synced_at'], FieldValue.serverTimestamp());
    });

    test('leaves count out entirely when stock did not change', () {
      final payload = update(previousStock: 3, newStock: 3);

      expect(payload.containsKey('count'), isFalse);
    });

    test('an image-only change still stamps the sync fields', () {
      final payload = update(
        previousStock: 3,
        newStock: 3,
        imageUrl: 'https://example.com/new.jpg',
      );

      expect(payload['image_url'], 'https://example.com/new.jpg');
      expect(payload['updated_at'], nowIso);
      expect(payload['_synced_at'], FieldValue.serverTimestamp());
    });
  });

  group('newProductPayload', () {
    test('starts available, not deleted, and synced', () {
      final payload = newProductPayload(
        Product(
          id: 'p1',
          name: 'Tea',
          category: 'Drinks',
          price: 120,
          stock: 5,
          createdAt: nowIso,
        ),
        now,
      );

      expect(payload['count'], 5);
      expect(payload['is_available'], isTrue);
      expect(payload['is_deleted'], isFalse);
      expect(payload['created_at'], nowIso);
      expect(payload['updated_at'], nowIso);
      expect(payload['_synced_at'], FieldValue.serverTimestamp());
    });
  });

  group('productDeletePayload', () {
    test('is a soft delete with sync fields', () {
      expect(productDeletePayload(now), {
        'is_deleted': true,
        'updated_at': nowIso,
        '_synced_at': FieldValue.serverTimestamp(),
      });
    });
  });
}
