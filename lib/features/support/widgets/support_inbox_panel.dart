import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/core/widgets/empty_state.dart';
import 'package:zonixweb/core/widgets/error_banner.dart';
import 'package:zonixweb/features/support/models/support_conversation.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';
import 'package:zonixweb/features/support/widgets/support_bits.dart';
import 'package:zonixweb/features/support/widgets/support_block_actions.dart';

enum SupportInboxFilter {
  all('All'),
  unread('Unread'),
  blocked('Blocked');

  const SupportInboxFilter(this.label);
  final String label;
}

class SupportInboxPanel extends StatefulWidget {
  const SupportInboxPanel({
    super.key,
    required this.selectedOwnerUid,
    required this.onSelect,
  });

  final String? selectedOwnerUid;
  final ValueChanged<SupportConversation> onSelect;

  @override
  State<SupportInboxPanel> createState() => _SupportInboxPanelState();
}

class _SupportInboxPanelState extends State<SupportInboxPanel> {
  final _feed = supportInboxFeed;
  final _blocks = SupportBlocksStore.instance;
  final _searchController = TextEditingController();
  SupportInboxFilter _filter = SupportInboxFilter.all;

  @override
  void initState() {
    super.initState();
    _feed.addListener(_rebuild);
    _blocks.addListener(_rebuild);
    _searchController.addListener(_rebuild);
  }

  @override
  void dispose() {
    _feed.removeListener(_rebuild);
    _blocks.removeListener(_rebuild);
    _searchController.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    await Future.wait([_feed.refresh(), _blocks.refresh()]);
    if (!mounted) return;
    final error = _feed.error;
    showSnackBarMessage(
      context,
      error == null
          ? 'Inbox refreshed'
          : isOfflineMessage(error)
          ? 'You appear to be offline. Check your connection and try again.'
          : 'Refresh failed: $error',
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _feed.value ?? const <SupportConversation>[];
    final unreadConversations = all.where((c) => c.unreadCount > 0).length;
    bool isBlocked(SupportConversation c) =>
        _blocks.activeFor(c.ownerUid) != null;
    final blockedConversations = all.where(isBlocked).length;
    final query = _searchController.text;
    final visible = all
        .where(
          (c) => switch (_filter) {
            SupportInboxFilter.all => true,
            SupportInboxFilter.unread => c.unreadCount > 0,
            SupportInboxFilter.blocked => isBlocked(c),
          },
        )
        .where((c) => c.matches(query))
        .toList();
    final error = _feed.error;
    final offline = isOfflineMessage(error);
    final loadFailed = error != null && _feed.value == null;

    final Widget list;
    if (_feed.loading) {
      list = const Center(child: CircularProgressIndicator());
    } else if (loadFailed) {
      list = ListView(
        padding: AppDimens.paddingAll14,
        children: [
          if (offline)
            SupportOfflineBanner(onRetry: _refresh)
          else
            ErrorBanner(message: 'Could not load support messages: $error'),
        ],
      );
    } else if (visible.isEmpty) {
      list = _empty(query, all.isEmpty);
    } else {
      list = ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.spacing6),
        itemCount: visible.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          indent: 72,
          endIndent: 14,
          color: ZonixColors.navy.withValues(alpha: 0.06),
        ),
        itemBuilder: (context, i) {
          final c = visible[i];
          return _ConversationTile(
            key: ValueKey(c.ownerUid),
            conversation: c,
            selected: c.ownerUid == widget.selectedOwnerUid,
            blocked: _blocks.activeFor(c.ownerUid) != null,
            onTap: () => widget.onSelect(c),
          );
        },
      );
    }

    return Container(
      decoration: supportPanelDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      'Inbox',
                      style: TextStyle(
                        fontSize: AppDimens.fontTitleSm,
                        fontWeight: FontWeight.w800,
                        color: ZonixColors.navy,
                      ),
                    ),
                    const SizedBox(width: AppDimens.spacing10),
                    if (!_feed.loading)
                      SupportLivePill(live: error == null, offline: offline),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: _feed.refreshing ? null : _refresh,
                      icon: _feed.refreshing
                          ? const SizedBox(
                              width: AppDimens.iconSm,
                              height: AppDimens.iconSm,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimens.spacing8),
                _SearchField(controller: _searchController),
                const SizedBox(height: AppDimens.spacing10),
                Wrap(
                  spacing: AppDimens.spacing8,
                  children: [
                    for (final f in SupportInboxFilter.values)
                      ChoiceChip(
                        label: Text(switch (f) {
                          SupportInboxFilter.all =>
                            '${f.label} (${all.length})',
                          SupportInboxFilter.unread =>
                            '${f.label} ($unreadConversations)',
                          SupportInboxFilter.blocked =>
                            '${f.label} ($blockedConversations)',
                        }),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (offline && !loadFailed)
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: SupportOfflineBanner(),
            ),
          Divider(height: 1, color: ZonixColors.navy.withValues(alpha: 0.08)),
          Expanded(child: list),
        ],
      ),
    );
  }

  Widget _empty(String query, bool noneAtAll) {
    if (noneAtAll) {
      return const SingleChildScrollView(
        child: EmptyState(
          icon: Icons.forum_outlined,
          title: 'No support messages yet',
          message:
              'Messages shop owners send from the Zonix app show up here '
              'live.',
        ),
      );
    }
    if (query.trim().isNotEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matches',
          message: 'No conversations match "$query".',
        ),
      );
    }
    if (_filter == SupportInboxFilter.blocked) {
      return const SingleChildScrollView(
        child: EmptyState(
          icon: Icons.verified_user_outlined,
          title: 'No blocked owners',
          message: 'Owners you block from contacting support show up here.',
        ),
      );
    }
    return const SingleChildScrollView(
      child: EmptyState(
        icon: Icons.mark_chat_read_outlined,
        title: 'All caught up',
        message: 'There are no unread support messages.',
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
      borderSide: BorderSide(color: ZonixColors.navy.withValues(alpha: 0.12)),
    );
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: 'Search shop or owner',
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: border,
        enabledBorder: border,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
          borderSide: const BorderSide(
            color: ZonixColors.chartBlue,
            width: 1.6,
          ),
        ),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.close_rounded),
                onPressed: controller.clear,
              ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    super.key,
    required this.conversation,
    required this.selected,
    required this.blocked,
    required this.onTap,
  });

  final SupportConversation conversation;
  final bool selected;
  final bool blocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = conversation;
    final unread = c.unreadCount > 0;
    final at = c.lastMessageAt;
    return Material(
      color: selected
          ? ZonixColors.cyanContainer
          : unread
          ? ZonixColors.chartBlue.withValues(alpha: 0.035)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SupportAvatar(name: c.displayShopName),
              const SizedBox(width: AppDimens.spacing12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.displayShopName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: unread
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              color: ZonixColors.navy,
                            ),
                          ),
                        ),
                        if (at != null) ...[
                          const SizedBox(width: AppDimens.spacing8),
                          Tooltip(
                            message: formatShortDateTime(at),
                            child: Text(
                              supportAgo(at),
                              style: TextStyle(
                                fontSize: AppDimens.fontCaption,
                                fontWeight: unread
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: unread
                                    ? ZonixColors.chartBlue
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppDimens.spacing2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.displayOwnerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppDimens.fontLabel,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (blocked) ...[
                          const SizedBox(width: AppDimens.spacing6),
                          const SupportBlockedChip(),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppDimens.spacing4),
                    Row(
                      children: [
                        if (c.lastDeleted) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimens.spacing6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: ZonixColors.navy.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Deleted',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppDimens.spacing6),
                        ],
                        Expanded(
                          child: Text(
                            c.preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppDimens.fontBody,
                              fontStyle: c.previewIsMuted
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                              fontWeight: unread
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: c.lastDeleted
                                  ? scheme.onSurfaceVariant.withValues(
                                      alpha: 0.7,
                                    )
                                  : unread
                                  ? ZonixColors.navy
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (unread) ...[
                          const SizedBox(width: AppDimens.spacing8),
                          Badge(
                            label: Text('${c.unreadCount}'),
                            backgroundColor: ZonixColors.chartBlue,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
