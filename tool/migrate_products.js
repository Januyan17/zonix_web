#!/usr/bin/env node
/**
 * One-off data fix (NOT shipped with the portal): brings every
 * shops/{shopId}/products/{productId} doc in line with the Zonix mobile
 * app's schema, which is the source of truth.
 *
 * Per product doc:
 *   - `count` missing and `stock` is a number    -> count = stock
 *   - `cost_price` missing and `cost` is a number -> cost_price = cost
 *   - `updated_at` missing                        -> created_at (or now)
 *   - `is_deleted` missing                        -> false
 *   - anything changed                            -> _synced_at = serverTimestamp
 * The old `stock` / `cost` fields are left in place. Nothing is deleted.
 *
 * It also lists products still missing name, price or category, which the
 * mobile app needs, so they can be fixed by hand.
 *
 * Usage (from this tool/ folder, after `npm install`):
 *   node migrate_products.js <service-account.json> --dry-run   # print only
 *   node migrate_products.js <service-account.json>             # write
 *   node migrate_products.js <service-account.json> --shop <id> [--dry-run]
 */
const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const BATCH_LIMIT = 400;

const isMissing = (data, key) => data[key] === undefined || data[key] === null;
const isNum = (v) => typeof v === 'number' && Number.isFinite(v);
const isText = (v) => typeof v === 'string' && v.trim() !== '';

/** ISO string for `updated_at`: created_at if usable, else now. */
function updatedAtFrom(createdAt, nowIso) {
  if (isText(createdAt)) return createdAt;
  if (createdAt && typeof createdAt.toDate === 'function') {
    return createdAt.toDate().toISOString();
  }
  return nowIso;
}

/** The field changes one doc needs, as a plain object (empty = none). */
function fixesFor(data, nowIso) {
  const fixes = {};
  if (isMissing(data, 'count') && isNum(data.stock)) fixes.count = data.stock;
  if (isMissing(data, 'cost_price') && isNum(data.cost)) fixes.cost_price = data.cost;
  if (isMissing(data, 'updated_at')) fixes.updated_at = updatedAtFrom(data.created_at, nowIso);
  if (isMissing(data, 'is_deleted')) fixes.is_deleted = false;
  return fixes;
}

function missingRequired(data) {
  const missing = [];
  if (!isText(data.name)) missing.push('name');
  if (!isNum(data.price)) missing.push('price');
  if (!isText(data.category)) missing.push('category');
  return missing;
}

function describe(fixes) {
  return Object.entries(fixes)
    .map(([k, v]) => `${k}=${JSON.stringify(v)}`)
    .join(', ');
}

async function migrateShop(db, shopRef, { dryRun, nowIso }) {
  const snapshot = await shopRef.collection('products').get();
  const summary = { total: snapshot.size, changed: 0, byField: {}, incomplete: [] };
  let batch = db.batch();
  let pending = 0;

  for (const doc of snapshot.docs) {
    const data = doc.data();
    const fixes = fixesFor(data, nowIso);
    const fields = Object.keys(fixes);

    if (fields.length > 0) {
      summary.changed += 1;
      for (const f of fields) summary.byField[f] = (summary.byField[f] || 0) + 1;
      console.log(`    ${dryRun ? 'would set' : 'set'} ${doc.id}: ${describe(fixes)}`);
      if (!dryRun) {
        batch.update(doc.ref, {
          ...fixes,
          _synced_at: admin.firestore.FieldValue.serverTimestamp(),
        });
        pending += 1;
        if (pending >= BATCH_LIMIT) {
          await batch.commit();
          batch = db.batch();
          pending = 0;
        }
      }
    }

    const missing = missingRequired(data);
    if (missing.length > 0) {
      summary.incomplete.push({
        id: doc.id,
        name: isText(data.name) ? data.name : null,
        missing,
        deleted: data.is_deleted === true,
      });
    }
  }

  if (!dryRun && pending > 0) await batch.commit();
  return summary;
}

async function main() {
  const args = process.argv.slice(2);
  const keyPath = args.find((a) => !a.startsWith('--'));
  const dryRun = args.includes('--dry-run');
  const shopIndex = args.indexOf('--shop');
  const onlyShop = shopIndex > -1 ? args[shopIndex + 1] : undefined;

  if (!keyPath || (shopIndex > -1 && !onlyShop)) {
    console.error(
      'Usage: node migrate_products.js <service-account.json> [--dry-run] [--shop <id>]',
    );
    process.exit(1);
  }

  const serviceAccount = JSON.parse(fs.readFileSync(path.resolve(keyPath), 'utf8'));
  admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
  const db = admin.firestore();
  const nowIso = new Date().toISOString();

  // listDocuments() also returns shop ids that only exist as a parent of
  // subcollections, so no product is missed.
  const shopRefs = onlyShop
    ? [db.collection('shops').doc(onlyShop)]
    : await db.collection('shops').listDocuments();

  console.log(
    `${dryRun ? 'DRY RUN, nothing will be written.' : 'WRITING changes.'} ` +
      `${shopRefs.length} shop(s), project ${serviceAccount.project_id}\n`,
  );

  const totals = { shops: 0, products: 0, changed: 0, incomplete: 0 };
  for (const shopRef of shopRefs) {
    console.log(`Shop ${shopRef.id}`);
    const s = await migrateShop(db, shopRef, { dryRun, nowIso });
    const fieldList = Object.entries(s.byField)
      .map(([f, n]) => `${f}: ${n}`)
      .join(', ');
    console.log(
      `  ${s.total} product(s), ${s.changed} ${dryRun ? 'would change' : 'changed'}` +
        (fieldList ? ` (${fieldList})` : ''),
    );
    for (const p of s.incomplete) {
      console.log(
        `  ! ${p.id}${p.name ? ` "${p.name}"` : ''} missing ${p.missing.join(', ')}` +
          (p.deleted ? ' [soft-deleted]' : ''),
      );
    }
    console.log('');
    totals.shops += 1;
    totals.products += s.total;
    totals.changed += s.changed;
    totals.incomplete += s.incomplete.length;
  }

  console.log(
    `Done. ${totals.shops} shop(s), ${totals.products} product(s), ` +
      `${totals.changed} ${dryRun ? 'would change' : 'changed'}, ` +
      `${totals.incomplete} missing name/price/category.`,
  );
}

main().catch((err) => {
  console.error('✘', err.message || err);
  process.exit(1);
});
