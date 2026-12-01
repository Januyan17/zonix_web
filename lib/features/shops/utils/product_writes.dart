/// The exact field maps this portal writes to shops/{slug}/products/{id}.
///
/// The Zonix mobile app owns this schema, and two of its rules shape every
/// write here:
///
///  * A till only picks up a product change when `_synced_at` was set to
///    the server timestamp in that same write, so every write carries
///    [productSyncFields].
///  * Tills change stock with `FieldValue.increment` on `count`, from
///    several devices at once. An edit here must not overwrite those sales,
///    so stock edits are written as an increment too (see [stockWriteFor]).
///
/// Kept free of any Firestore instance so the payloads can be tested
/// directly; [ShopService] only decides which document they go to.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:zonixweb/features/shops/models/product.dart';

/// `updated_at` (ISO string, the mobile app's format) and `_synced_at`
/// (server timestamp), required on every product write.
Map<String, Object?> productSyncFields(DateTime now) => {
  'updated_at': now.toIso8601String(),
  '_synced_at': FieldValue.serverTimestamp(),
};

/// A new product doc. Starts available and not deleted, as the mobile app
/// expects.
Map<String, Object?> newProductPayload(Product product, DateTime now) => {
  ...product.toMap(),
  'is_available': true,
  'is_deleted': false,
  ...productSyncFields(now),
};

/// How an edit changes `count`.
///
/// [previousStock] is the stock the edit dialog showed when it opened;
/// [newStock] is what the admin saved. [hadCount] is whether the doc had a
/// numeric `count` field at all (see [Product.hasCount]).
///
///  * Doc had a `count`: the difference is written as an increment, so
///    sales a till recorded while the dialog was open are kept. No change,
///    or a cleared field, writes nothing.
///  * Doc had no `count` (never set, or only a legacy `stock`): an entered
///    value is written as-is. Incrementing a missing field would store just
///    the delta.
Object? stockWriteFor({
  required int? previousStock,
  required int? newStock,
  required bool hadCount,
}) {
  if (newStock == null) return null;
  if (!hadCount) return newStock;
  final delta = newStock - (previousStock ?? 0);
  if (delta == 0) return null;
  return FieldValue.increment(delta);
}

/// The fields an edit writes. `count` is left out entirely when
/// [stockWriteFor] has nothing to write.
Map<String, Object?> productUpdatePayload({
  required String name,
  required String? description,
  required String category,
  required String? sku,
  required double price,
  required double? cost,
  required String? imageUrl,
  required int? previousStock,
  required int? newStock,
  required bool hadCount,
  required DateTime now,
}) {
  final count = stockWriteFor(
    previousStock: previousStock,
    newStock: newStock,
    hadCount: hadCount,
  );
  return {
    'name': name,
    'description': description,
    'category': category,
    'sku': sku,
    'price': price,
    'cost_price': cost,
    'count': ?count,
    'image_url': imageUrl,
    ...productSyncFields(now),
  };
}

/// A soft delete. The doc stays so tills can sync the removal; every list
/// and count in the portal skips `is_deleted == true`.
Map<String, Object?> productDeletePayload(DateTime now) => {
  'is_deleted': true,
  ...productSyncFields(now),
};
