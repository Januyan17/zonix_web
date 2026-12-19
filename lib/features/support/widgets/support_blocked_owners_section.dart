import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/core/widgets/delete_confirm_dialog.dart';
import 'package:zonixweb/core/widgets/section_header.dart';
import 'package:zonixweb/core/widgets/state_cards.dart';
import 'package:zonixweb/features/support/models/support_conversation.dart';
import 'package:zonixweb/features/support/models/support_limits.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';
import 'package:zonixweb/features/support/widgets/support_bits.dart';
import 'package:zonixweb/features/support/widgets/support_block_actions.dart';

class SupportBlockedOwnersSection extends StatefulWidget {
  const SupportBlockedOwnersSection({super.key, this.service});

  final SupportService? service;

  @override
  State<SupportBlockedOwnersSection> createState() =>
      _SupportBlockedOwnersSectionState();
}

class _SupportBlockedOwnersSectionState
    extends State<SupportBlockedOwnersSection> {
  late final SupportService _service = widget.service ?? SupportService();
  final _store = SupportBlocksStore.instance;
  final _busyOwners = <String>{};
  bool _removingExpired = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_rebuild);
    supportInboxFeed.addListener(_rebuild);
    if (_store.loaded) _store.refresh();
  }

  @override
  void dispose() {
    _store.removeListener(_rebuild);
    supportInboxFeed.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  SupportConversation? _conversationFor(String ownerUid) =>
      supportInboxFeed.value?.where((c) => c.ownerUid == ownerUid).firstOrNull;

  String _labelFor(String ownerUid) =>
      _conversationFor(ownerUid)?.displayShopName ?? ownerUid;

  Future<void> _withBusy(
    String ownerUid,
    Future<bool> Function() action,
  ) async {
    setState(() => _busyOwners.add(ownerUid));
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busyOwners.remove(ownerUid));
    }
  }

  Future<void> _removeExpired(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Remove expired blocks?',
        message:
            'Deletes $count block${count == 1 ? '' : 's'} whose end date has '
            'passed. They no longer apply, so nobody is unblocked by this.',
        confirmLabel: 'Remove expired',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removingExpired = true);
    try {
      final removed = await _service.removeExpiredBlocks();
      if (mounted) {
        showSnackBarMessage(
          context,
          removed == 0
              ? 'No expired blocks to remove'
              : 'Removed $removed expired block${removed == 1 ? '' : 's'}',
        );
      }
    } catch (e) {
      if (mounted) {
        showSnackBarMessage(
          context,
          'Could not remove expired blocks. ${friendlySupportError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _removingExpired = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final blocks = [..._store.all]
      ..sort((a, b) {
        final active =
            (b.isActiveAt(now) ? 1 : 0) - (a.isActiveAt(now) ? 1 : 0);
        if (active != 0) return active;
        final au = a.updatedAt ?? a.createdAt;
        final bu = b.updatedAt ?? b.createdAt;
        if (au == null || bu == null) return 0;
        return bu.compareTo(au);
      });
    final expiredCount = blocks.where((b) => !b.isActiveAt(now)).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          icon: Icons.block_rounded,
          label: 'Blocked owners',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (expiredCount > 0)
                TextButton.icon(
                  onPressed: _removingExpired
                      ? null
                      : () => _removeExpired(expiredCount),
                  icon: _removingExpired
                      ? const SizedBox(
                          width: AppDimens.iconSm,
                          height: AppDimens.iconSm,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(
                          Icons.cleaning_services_outlined,
                          size: AppDimens.iconSm,
                        ),
                  label: Text('Remove expired ($expiredCount)'),
                ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _store.loading ? null : _store.refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimens.spacing10),
        _buildBody(blocks, now),
      ],
    );
  }

  Widget _buildBody(List<SupportBlock> blocks, DateTime now) {
    if (!_store.loaded) {
      final error = _store.error;
      if (error == null) return const LoadingCard();
      return isOfflineError(error)
          ? SupportOfflineBanner(onRetry: _store.refresh)
          : ErrorCard(
              title: 'Could not load blocked owners.',
              message: friendlySupportError(error),
              onRetry: _store.refresh,
            );
    }
    if (blocks.isEmpty) {
      return const EmptyCard(
        message:
            'No blocked owners. Use "Block support" in a conversation to stop '
            'an owner from sending messages.',
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(
      fontSize: AppDimens.fontLabel,
      color: scheme.onSurfaceVariant,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingTextStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            color: ZonixColors.navy,
          ),
          dataRowMinHeight: 56,
          dataRowMaxHeight: 72,
          columns: const [
            DataColumn(label: Text('Shop')),
            DataColumn(label: Text('Owner')),
            DataColumn(label: Text('Reason')),
            DataColumn(label: Text('Blocked until')),
            DataColumn(label: Text('Updated')),
            DataColumn(label: Text('')),
          ],
          rows: [
            for (final b in blocks)
              () {
                final c = _conversationFor(b.ownerUid);
                final active = b.isActiveAt(now);
                final until = b.blockedUntil;
                final busy = _busyOwners.contains(b.ownerUid);
                final updated = b.updatedAt ?? b.createdAt;
                return DataRow(
                  cells: [
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Text(
                          c?.displayShopName ?? 'Unknown shop',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Tooltip(
                          message: b.ownerUid,
                          child: Text(
                            c?.displayOwnerName ?? b.ownerUid,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Tooltip(
                          message: b.reason ?? '',
                          child: Text(
                            b.reason ?? '—',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: b.reason == null ? muted : null,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            until == null
                                ? 'Until unblocked'
                                : formatShortDateTime(until),
                            style: active
                                ? null
                                : TextStyle(
                                    color: scheme.onSurfaceVariant,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                          ),
                          const SizedBox(width: AppDimens.spacing6),
                          active
                              ? const SupportBlockedChip()
                              : _ExpiredPill(scheme: scheme),
                        ],
                      ),
                    ),
                    DataCell(
                      Text(
                        updated == null ? '—' : formatShortDateTime(updated),
                        style: muted,
                      ),
                    ),
                    DataCell(
                      busy
                          ? const SizedBox(
                              width: AppDimens.iconSm,
                              height: AppDimens.iconSm,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Edit block',
                                  onPressed: () => _withBusy(
                                    b.ownerUid,
                                    () => editSupportBlock(
                                      context,
                                      ownerUid: b.ownerUid,
                                      label: _labelFor(b.ownerUid),
                                      existing: b,
                                      service: _service,
                                    ),
                                  ),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  tooltip: active ? 'Unblock' : 'Remove',
                                  onPressed: () => _withBusy(
                                    b.ownerUid,
                                    () => unblockSupportOwner(
                                      context,
                                      ownerUid: b.ownerUid,
                                      label: _labelFor(b.ownerUid),
                                      service: _service,
                                    ),
                                  ),
                                  color: ZonixColors.emerald,
                                  icon: const Icon(Icons.lock_open_rounded),
                                ),
                              ],
                            ),
                    ),
                  ],
                );
              }(),
          ],
        ),
      ),
    );
  }
}

class _ExpiredPill extends StatelessWidget {
  const _ExpiredPill({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.spacing8,
        vertical: AppDimens.spacing2,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Expired',
        style: TextStyle(
          fontSize: AppDimens.fontCaption,
          fontWeight: FontWeight.w700,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
