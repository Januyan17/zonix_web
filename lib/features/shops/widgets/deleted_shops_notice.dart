import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/features/shops/models/shop_list_entry.dart';

class DeletedShopsNotice extends StatelessWidget {
  const DeletedShopsNotice({super.key, required this.entries});

  final List<ShopListEntry> entries;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final count = entries.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimens.spacing16),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.delete_outline, color: colorScheme.error),
              const SizedBox(width: AppDimens.spacing8),
              Expanded(
                child: Text(
                  '$count deleted shop${count == 1 ? '' : 's'}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.spacing6),
          Text(
            'The shop record no longer exists in Firestore, but the shop is '
            'still listed here. Remove what is left to clear it from the '
            'portal.',
            style: TextStyle(
              fontSize: AppDimens.fontBody,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppDimens.spacing12),
          for (final entry in entries) _DeletedShopRow(entry: entry),
        ],
      ),
    );
  }
}

class _DeletedShopRow extends StatelessWidget {
  const _DeletedShopRow({required this.entry});

  final ShopListEntry entry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final paths = ['admin_shop_index/${entry.slug}', 'shops/${entry.slug}'];

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimens.spacing8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.indexedName} (${entry.slug})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppDimens.spacing2),
                SelectableText(
                  paths.join('   ·   '),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: AppDimens.fontBody,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy shop code',
            icon: const Icon(Icons.copy_rounded, size: AppDimens.iconSm),
            onPressed: () => Clipboard.setData(ClipboardData(text: entry.slug)),
          ),
        ],
      ),
    );
  }
}
