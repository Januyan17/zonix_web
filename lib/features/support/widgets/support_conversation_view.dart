import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/core/widgets/delete_confirm_dialog.dart';
import 'package:zonixweb/core/widgets/empty_state.dart';
import 'package:zonixweb/core/widgets/state_cards.dart';
import 'package:zonixweb/features/shops/screens/shop_detail_screen.dart';
import 'package:zonixweb/features/shops/services/shop_service.dart';
import 'package:zonixweb/features/support/models/support_conversation.dart';
import 'package:zonixweb/features/support/models/support_message.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';
import 'package:zonixweb/features/support/widgets/support_bits.dart';
import 'package:zonixweb/features/support/widgets/support_image.dart';
import 'package:zonixweb/features/support/widgets/support_owner_block.dart';
import 'package:zonixweb/features/support/widgets/support_owner_limits.dart';

class SupportConversationView extends StatefulWidget {
  const SupportConversationView({
    super.key,
    required this.ownerUid,
    required this.shopService,
    this.conversation,
    this.onClose,
    this.onDeleted,
    this.service,
  });

  final String ownerUid;
  final ShopService shopService;
  final SupportConversation? conversation;
  final VoidCallback? onClose;
  final VoidCallback? onDeleted;
  final SupportService? service;

  @override
  State<SupportConversationView> createState() =>
      _SupportConversationViewState();
}

class _SupportConversationViewState extends State<SupportConversationView> {
  late final SupportService _service = widget.service ?? SupportService();

  List<SupportMessage> _messages = const [];
  bool _loading = true;
  Object? _error;

  RealtimeChannel? _channel;
  bool _live = false;
  bool _everSubscribed = false;

  final _composer = TextEditingController();
  late final _composerFocus = FocusNode(onKeyEvent: _onComposerKey);
  bool _sending = false;

  String? _editingId;
  final _editController = TextEditingController();
  late final _editFocus = FocusNode(onKeyEvent: _onEditKey);
  bool _savingEdit = false;

  bool _marking = false;
  bool _deletingConversation = false;
  bool _showPhotos = false;
  final _bubbleKeys = <String, GlobalKey>{};
  bool _showDeleted = true;
  bool _purging = false;
  int? _retentionDays;
  String? _highlightId;
  Timer? _highlightTimer;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _composer.addListener(_rebuild);
    _editController.addListener(_rebuild);
    SupportBlocksStore.instance.addListener(_rebuild);
    supportLimitsChanged.addListener(_loadRetention);
    _loadRetention();
    _load();
    _channel = _service.subscribeToConversation(
      widget.ownerUid,
      onChange: _applyChange,
      onStatus: _onStatus,
    );
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => _rebuild());
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    SupportBlocksStore.instance.removeListener(_rebuild);
    supportLimitsChanged.removeListener(_loadRetention);
    _ticker?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) unawaited(_service.removeChannel(channel));
    _composer.dispose();
    _composerFocus.dispose();
    _editController.dispose();
    _editFocus.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _toast(String message) {
    if (mounted) showSnackBarMessage(context, message);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final messages = await _service.fetchMessages(widget.ownerUid);
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _loading = false;
        _error = null;
      });
      _warmImages(messages);
      unawaited(_maybeMarkRead());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _onStatus(RealtimeSubscribeStatus status, Object? error) {
    if (!mounted || _channel == null) return;
    final live = status == RealtimeSubscribeStatus.subscribed;
    if (live && _everSubscribed && !_live) unawaited(_load(silent: true));
    if (live) _everSubscribed = true;
    if (live != _live) setState(() => _live = live);
  }

  void _applyChange(PostgresChangePayload payload) {
    if (!mounted) return;
    if (payload.eventType == PostgresChangeEvent.delete) {
      final id = payload.oldRecord['id'];
      if (id is String && _messages.any((m) => m.id == id)) {
        setState(() => _messages = _messages.where((m) => m.id != id).toList());
      }
      return;
    }
    final message = SupportMessage.tryFromMap(payload.newRecord);
    if (message == null || message.ownerUid != widget.ownerUid) return;
    _upsert(message);
    _warmImages([message]);
    unawaited(_maybeMarkRead());
  }

  Future<void> _loadRetention() async {
    try {
      final settings = await _service.fetchSettings();
      if (mounted) {
        setState(() => _retentionDays = settings.deletedRetentionDays);
      }
    } catch (_) {}
  }

  Future<void> _purgeDeleted() async {
    final deleted = _messages.where((m) => m.isSoftDeleted).toList();
    if (deleted.isEmpty || _purging) return;
    final photos = deleted.where((m) => m.imagePath != null).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Permanently delete all deleted messages?',
        message:
            'This removes ${deleted.length} deleted message'
            '${deleted.length == 1 ? '' : 's'}'
            '${photos == 0 ? '' : ' and $photos photo${photos == 1 ? '' : 's'}'} '
            'forever. Messages that are not deleted stay. This cannot be '
            'undone.',
        confirmLabel: 'Delete permanently',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _purging = true);
    try {
      final result = await _service.purgeMessages(deleted);
      if (result.errors.isEmpty) {
        _toast(
          'Permanently deleted ${result.removed} message'
          '${result.removed == 1 ? '' : 's'}',
        );
      } else {
        _toast(
          'Deleted ${result.removed} of ${deleted.length}. '
          '${friendlySupportError(result.errors.first)}',
        );
      }
    } finally {
      if (mounted) setState(() => _purging = false);
      await _load(silent: true);
    }
  }

  void _warmImages(Iterable<SupportMessage> messages) {
    final paths = [
      for (final m in messages)
        if (m.imagePath != null) m.imagePath!,
    ];
    if (paths.isNotEmpty) unawaited(warmSupportImages(context, paths));
  }

  void _upsert(SupportMessage message) {
    final next = [..._messages];
    final i = next.indexWhere((m) => m.id == message.id);
    if (i >= 0) {
      next[i] = message;
    } else {
      next.add(message);
    }
    next.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    setState(() => _messages = next);
  }

  Future<void> _maybeMarkRead() async {
    if (_marking) return;
    final unreadIds = {
      for (final m in _messages)
        if (m.isUnread) m.id,
    };
    if (unreadIds.isEmpty) return;
    _marking = true;
    var ok = false;
    try {
      await _service.markRead(widget.ownerUid);
      ok = true;
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _messages = [
          for (final m in _messages)
            unreadIds.contains(m.id) ? m.markedRead(now) : m,
        ];
      });
      clearSupportUnreadLocally(widget.ownerUid);
    } catch (_) {
    } finally {
      _marking = false;
    }
    if (ok && mounted && _messages.any((m) => m.isUnread)) {
      unawaited(_maybeMarkRead());
    }
  }

  bool _isEnter(KeyEvent event) =>
      event.logicalKey == LogicalKeyboardKey.enter ||
      event.logicalKey == LogicalKeyboardKey.numpadEnter;

  KeyEventResult _onComposerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_isEnter(event)) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    if (_composer.value.composing.isValid) return KeyEventResult.ignored;
    _send();
    return KeyEventResult.handled;
  }

  KeyEventResult _onEditKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _cancelEdit();
      return KeyEventResult.handled;
    }
    if (!_isEnter(event) || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (_editController.value.composing.isValid) return KeyEventResult.ignored;
    _saveEdit();
    return KeyEventResult.handled;
  }

  Future<void> _send() async {
    final body = _composer.text.trim();
    if (_sending || body.isEmpty) return;
    if (body.length > SupportMessage.bodyMaxLength) {
      _toast(
        'Replies can be at most ${SupportMessage.bodyMaxLength} characters.',
      );
      return;
    }
    setState(() => _sending = true);
    try {
      final saved = await _service.sendReply(widget.ownerUid, body);
      if (!mounted) return;
      _composer.clear();
      _upsert(saved);
      _toast('Reply sent');
    } catch (e) {
      _toast('Could not send reply. ${friendlySupportError(e)}');
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _composerFocus.requestFocus();
      }
    }
  }

  void _startEdit(SupportMessage message) {
    setState(() {
      _editingId = message.id;
      _editController.text = message.body ?? '';
    });
    _editFocus.requestFocus();
  }

  void _cancelEdit() {
    if (_savingEdit) return;
    setState(() => _editingId = null);
  }

  Future<void> _saveEdit() async {
    final id = _editingId;
    if (id == null || _savingEdit) return;
    final original = _messages.where((m) => m.id == id).firstOrNull;
    final body = _editController.text.trim();
    if (body.isEmpty) {
      _toast('A reply cannot be empty. Use Delete to remove it.');
      return;
    }
    if (body.length > SupportMessage.bodyMaxLength) {
      _toast(
        'Replies can be at most ${SupportMessage.bodyMaxLength} characters.',
      );
      return;
    }
    if (original != null && original.body == body) {
      setState(() => _editingId = null);
      return;
    }
    setState(() => _savingEdit = true);
    try {
      final saved = await _service.editReply(id, body);
      if (!mounted) return;
      setState(() => _editingId = null);
      _upsert(saved);
      _toast('Reply updated');
    } catch (e) {
      _toast('Could not update reply. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _savingEdit = false);
    }
  }

  Future<void> _softDelete(SupportMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteConfirmDialog(
        title: 'Hide this reply from the owner?',
        message:
            'The owner will no longer see this reply. It stays here, marked '
            'as deleted, until it is removed automatically or you delete it '
            'permanently.',
        confirmLabel: 'Hide from owner',
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final saved = await _service.softDeleteReply(message.id);
      if (!mounted) return;
      if (_editingId == message.id) setState(() => _editingId = null);
      _upsert(saved);
      _toast('Reply hidden from owner');
    } catch (e) {
      _toast('Could not hide reply. ${friendlySupportError(e)}');
    }
  }

  Future<void> _removePermanently(SupportMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Delete permanently?',
        message: message.imagePath != null
            ? 'This removes the message and its photo forever. It cannot be '
                  'undone.'
            : 'This removes the message forever. It cannot be undone.',
        confirmLabel: 'Delete permanently',
      ),
    );
    if (confirmed != true || !mounted) return;
    final before = _messages;
    setState(() {
      _messages = _messages.where((m) => m.id != message.id).toList();
      if (_editingId == message.id) _editingId = null;
    });
    try {
      await _service.removePermanently(message);
      _toast('Message deleted permanently');
    } catch (e) {
      if (mounted) setState(() => _messages = before);
      _toast('Could not delete permanently. ${friendlySupportError(e)}');
    }
  }

  Future<void> _deleteConversation() async {
    if (_deletingConversation) return;
    final info = _headerInfo();
    final count = _messages.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Delete this conversation?',
        message:
            'Permanently deletes ${count == 1 ? 'the 1 message' : 'all $count messages'} '
            'with "${info.shopName}" (${info.ownerName}), for you and the shop '
            'owner. This cannot be undone.',
        confirmLabel: 'Delete conversation',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deletingConversation = true);
    try {
      await _service.deleteConversation(widget.ownerUid);
      removeSupportConversationLocally(widget.ownerUid);
      if (!mounted) return;
      setState(() {
        _messages = const [];
        _editingId = null;
      });
      _toast('Conversation deleted');
      widget.onDeleted?.call();
    } catch (e) {
      _toast('Could not delete conversation. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _deletingConversation = false);
    }
  }

  SupportConversation? get _liveConversation {
    final fromFeed = supportInboxFeed.value
        ?.where((c) => c.ownerUid == widget.ownerUid)
        .firstOrNull;
    return fromFeed ?? widget.conversation;
  }

  _HeaderInfo _headerInfo() {
    final c = _liveConversation;
    String? pick(String? Function(SupportMessage m) field, String? fallback) {
      for (final m in _messages.reversed) {
        if (!m.isOwner) continue;
        final v = field(m);
        if (v != null) return v;
      }
      return fallback;
    }

    return _HeaderInfo(
      shopName: pick((m) => m.shopName, c?.shopName) ?? 'Unknown shop',
      ownerName: pick((m) => m.ownerName, c?.ownerName) ?? 'Unknown owner',
      shopId: pick((m) => m.shopId, c?.shopId),
      platform: pick((m) => m.platform, c?.platform),
      appVersion: pick((m) => m.appVersion, c?.appVersion),
    );
  }

  void _showMessage(String id) {
    if (!_messages.any((m) => m.id == id)) {
      _toast('That message is no longer in the chat');
      return;
    }
    setState(() {
      _showPhotos = false;
      _highlightId = id;
    });
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _highlightId = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _bubbleKeys[id]?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _openImage(SupportMessage message) {
    showSupportImageLightbox(context, message: message, service: _service);
  }

  void _openShop(String shopId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ShopDetailScreen(slug: shopId, shopService: widget.shopService),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offline =
        (_error != null && isOfflineError(_error!)) ||
        (_everSubscribed && !_live && isOfflineMessage(supportInboxFeed.error));
    final info = _headerInfo();
    final photoCount = _messages.where((m) => m.showsImage).length;
    final deletedCount = _messages.where((m) => m.isSoftDeleted).length;
    return Container(
      decoration: supportPanelDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            info: info,
            live: _live,
            offline: offline,
            onOpenShop: _openShop,
            onClose: widget.onClose,
            deleting: _deletingConversation,
            onDelete: _messages.isEmpty ? null : _deleteConversation,
            deletedCount: deletedCount,
            purging: _purging,
            onPurgeDeleted: _purgeDeleted,
          ),
          SupportOwnerBlockBar(
            ownerUid: widget.ownerUid,
            ownerLabel: info.shopName,
            service: _service,
          ),
          const SizedBox(height: AppDimens.spacing6),
          _ViewSwitch(
            showPhotos: _showPhotos,
            photoCount: photoCount,
            onChanged: (v) => setState(() => _showPhotos = v),
            showDeleted: _showDeleted,
            deletedCount: deletedCount,
            onShowDeletedChanged: (v) => setState(() => _showDeleted = v),
          ),
          Divider(height: 1, color: ZonixColors.navy.withValues(alpha: 0.08)),
          Expanded(
            child: ColoredBox(
              color: ZonixColors.navy.withValues(alpha: 0.02),
              child: _showPhotos && _messages.isNotEmpty
                  ? SupportPhotoGrid(messages: _messages, onOpen: _openImage)
                  : _buildBody(offline),
            ),
          ),
          Divider(height: 1, color: ZonixColors.navy.withValues(alpha: 0.08)),
          SupportOwnerLimitsBar(
            onShowMessage: _showMessage,
            ownerUid: widget.ownerUid,
            ownerLabel: info.shopName,
            messages: _messages,
            service: _service,
          ),
          if (SupportBlocksStore.instance.activeFor(widget.ownerUid) != null)
            const _BlockedNote(),
          _Composer(
            controller: _composer,
            focusNode: _composerFocus,
            sending: _sending,
            onSend: _send,
          ),
        ],
      ),
    );
  }

  Widget _buildBody(bool offline) {
    if (_loading && _messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null && _messages.isEmpty) {
      return ListView(
        padding: AppDimens.paddingAll20,
        children: [
          if (offline)
            SupportOfflineBanner(onRetry: _load)
          else
            ErrorCard(
              title: 'Could not load this conversation.',
              message: friendlySupportError(error),
              onRetry: _load,
            ),
        ],
      );
    }
    if (_messages.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          icon: Icons.forum_outlined,
          title: 'No support messages yet',
          message: 'Messages in this conversation will show up here live.',
        ),
      );
    }

    final visible = _showDeleted
        ? _messages
        : _messages.where((m) => !m.isSoftDeleted).toList();
    if (visible.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: Icons.visibility_off_outlined,
          title: 'Only deleted messages',
          message: 'Every message here is deleted.',
          action: TextButton(
            onPressed: () => setState(() => _showDeleted = true),
            child: const Text('Show deleted messages'),
          ),
        ),
      );
    }

    final entries = <Object>[];
    DateTime? lastDay;
    for (final m in visible) {
      final day = DateTime(
        m.createdAt.year,
        m.createdAt.month,
        m.createdAt.day,
      );
      if (lastDay == null || day != lastDay) {
        entries.add(day);
        lastDay = day;
      }
      entries.add(m);
    }
    final ids = {for (final m in _messages) m.id};
    _bubbleKeys.removeWhere((id, _) => !ids.contains(id));

    return SingleChildScrollView(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in entries)
            if (entry is DateTime)
              _DaySeparator(day: entry)
            else
              _bubbleFor(entry as SupportMessage),
        ],
      ),
    );
  }

  Widget _bubbleFor(SupportMessage m) {
    final highlighted = _highlightId == m.id;
    return AnimatedContainer(
      key: _bubbleKeys.putIfAbsent(m.id, GlobalKey.new),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.spacing4),
      decoration: BoxDecoration(
        color: highlighted
            ? ZonixColors.cyan.withValues(alpha: 0.18)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
      ),
      child: _MessageBubble(
        key: ValueKey(m.id),
        message: m,
        editing: _editingId == m.id,
        editController: _editController,
        editFocus: _editFocus,
        savingEdit: _savingEdit,
        onEdit: () => _startEdit(m),
        onDelete: () => _softDelete(m),
        onRemove: () => _removePermanently(m),
        onOpenImage: () => _openImage(m),
        onSaveEdit: _saveEdit,
        onCancelEdit: _cancelEdit,
        retentionDays: _retentionDays,
      ),
    );
  }
}

class _HeaderInfo {
  const _HeaderInfo({
    required this.shopName,
    required this.ownerName,
    required this.shopId,
    required this.platform,
    required this.appVersion,
  });

  final String shopName;
  final String ownerName;
  final String? shopId;
  final String? platform;
  final String? appVersion;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.info,
    required this.live,
    required this.offline,
    required this.onOpenShop,
    required this.onClose,
    required this.deleting,
    required this.onDelete,
    required this.deletedCount,
    required this.purging,
    required this.onPurgeDeleted,
  });

  final _HeaderInfo info;
  final bool live;
  final bool offline;
  final ValueChanged<String> onOpenShop;
  final VoidCallback? onClose;
  final bool deleting;
  final VoidCallback? onDelete;
  final int deletedCount;
  final bool purging;
  final VoidCallback onPurgeDeleted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shopId = info.shopId;
    final platformLabel = supportPlatformLabel(info.platform, info.appVersion);

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          info.shopName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: ZonixColors.navy,
          ),
        ),
        const SizedBox(height: AppDimens.spacing2),
        Text(
          info.ownerName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: AppDimens.fontBody,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppDimens.spacing6),
        Wrap(
          spacing: AppDimens.spacing6,
          runSpacing: AppDimens.spacing6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (shopId != null)
              Tooltip(
                message: 'Copy shop id',
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: shopId));
                    if (context.mounted) {
                      showSnackBarMessage(context, 'Shop id copied');
                    }
                  },
                  child: SupportMetaChip(
                    icon: Icons.tag_rounded,
                    label: shopId,
                  ),
                ),
              ),
            if (platformLabel != null)
              SupportMetaChip(
                icon: supportPlatformIcon(info.platform),
                label: platformLabel,
              ),
            SupportLivePill(
              live: live,
              offline: offline,
              liveTooltip: 'New messages in this conversation appear live',
            ),
          ],
        ),
      ],
    );

    final actions = [
      if (shopId != null)
        OutlinedButton.icon(
          onPressed: () => onOpenShop(shopId),
          icon: const Icon(Icons.storefront_rounded, size: AppDimens.iconLg),
          label: const Text('Open shop'),
        ),
      if (deletedCount > 0)
        IconButton(
          tooltip: 'Permanently delete all deleted messages ($deletedCount)',
          onPressed: purging ? null : onPurgeDeleted,
          color: scheme.error,
          icon: purging
              ? const SizedBox(
                  width: AppDimens.iconSm,
                  height: AppDimens.iconSm,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Badge(
                  label: Text('$deletedCount'),
                  child: const Icon(Icons.auto_delete_outlined),
                ),
        ),
      IconButton(
        tooltip: 'Delete conversation',
        onPressed: deleting ? null : onDelete,
        color: scheme.error,
        icon: deleting
            ? const SizedBox(
                width: AppDimens.iconSm,
                height: AppDimens.iconSm,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.delete_sweep_outlined),
      ),
      if (onClose != null)
        IconButton(
          tooltip: 'Close conversation',
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 520;
          final row = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SupportAvatar(name: info.shopName),
              const SizedBox(width: AppDimens.spacing12),
              Expanded(child: details),
              if (!narrow)
                for (final a in actions) ...[
                  const SizedBox(width: AppDimens.spacing8),
                  a,
                ],
            ],
          );
          if (!narrow || actions.isEmpty) return row;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row,
              const SizedBox(height: AppDimens.spacing8),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(spacing: AppDimens.spacing8, children: actions),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.day});

  final DateTime day;

  String get _label {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return formatShortDate(day);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimens.spacing10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimens.spacing10,
            vertical: AppDimens.spacing4,
          ),
          decoration: BoxDecoration(
            color: ZonixColors.navy.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            _label,
            style: TextStyle(
              fontSize: AppDimens.fontCaption,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

enum _BubbleAction { edit, delete, remove }

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.editing,
    required this.editController,
    required this.editFocus,
    required this.savingEdit,
    required this.onEdit,
    required this.onDelete,
    required this.onRemove,
    required this.onOpenImage,
    required this.onSaveEdit,
    required this.onCancelEdit,
    required this.retentionDays,
  });

  final SupportMessage message;
  final bool editing;
  final TextEditingController editController;
  final FocusNode editFocus;
  final bool savingEdit;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRemove;
  final VoidCallback onOpenImage;
  final VoidCallback onSaveEdit;
  final VoidCallback onCancelEdit;
  final int? retentionDays;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = message;
    final mine = m.isAdmin;
    final deleted = m.isDeleted;
    final keptContent = deleted && m.hasContent;

    final bg = keptContent
        ? (mine ? ZonixColors.chartBlue.withValues(alpha: 0.10) : Colors.white)
        : deleted
        ? ZonixColors.navy.withValues(alpha: 0.05)
        : mine
        ? ZonixColors.chartBlue
        : Colors.white;
    final fg = deleted
        ? (keptContent ? ZonixColors.navy : scheme.onSurfaceVariant)
        : mine
        ? Colors.white
        : ZonixColors.navy;
    final metaColor = mine && !deleted
        ? Colors.white.withValues(alpha: 0.75)
        : scheme.onSurfaceVariant;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(mine ? 16 : 4),
      bottomRight: Radius.circular(mine ? 4 : 16),
    );

    final meta = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m.isEdited || (deleted && m.editedAt != null)) ...[
          Text(
            'edited',
            style: TextStyle(
              fontSize: 10.5,
              fontStyle: FontStyle.italic,
              color: metaColor,
            ),
          ),
          const SizedBox(width: AppDimens.spacing6),
        ],
        Tooltip(
          message: formatShortDateTime(m.createdAt),
          child: Text(
            supportClock(m.createdAt),
            style: TextStyle(fontSize: 10.5, color: metaColor),
          ),
        ),
      ],
    );

    final messageBody = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m.imagePath != null)
          Padding(
            padding: EdgeInsets.only(
              top: 2,
              bottom: m.note == null ? 0 : AppDimens.spacing8,
            ),
            child: SupportImageThumb(path: m.imagePath!, onTap: onOpenImage),
          ),
        if (m.note != null)
          SelectableText(
            m.note!,
            style: TextStyle(
              fontSize: AppDimens.fontBodyLg,
              height: 1.4,
              color: fg,
            ),
          ),
      ],
    );

    final Widget inner;
    if (keptContent) {
      inner = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _DeletedTag(message: m, retentionDays: retentionDays),
          const SizedBox(height: AppDimens.spacing6),
          Opacity(opacity: 0.55, child: messageBody),
        ],
      );
    } else if (deleted) {
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block_rounded, size: 14, color: fg),
          const SizedBox(width: AppDimens.spacing6),
          Flexible(
            child: Text(
              m.hasImage
                  ? 'This photo was deleted'
                  : 'This message was deleted',
              style: TextStyle(
                fontSize: AppDimens.fontBodyLg,
                fontStyle: FontStyle.italic,
                color: fg,
              ),
            ),
          ),
        ],
      );
    } else {
      inner = messageBody;
    }

    final Widget content;
    if (editing) {
      content = _EditBox(
        controller: editController,
        focusNode: editFocus,
        saving: savingEdit,
        onSave: onSaveEdit,
        onCancel: onCancelEdit,
      );
    } else {
      final box = Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: keptContent
              ? null
              : !mine || deleted
              ? Border.all(color: ZonixColors.navy.withValues(alpha: 0.08))
              : null,
          boxShadow: deleted
              ? null
              : [
                  BoxShadow(
                    color: ZonixColors.navy.withValues(alpha: 0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: inner,
            ),
            const SizedBox(height: AppDimens.spacing4),
            meta,
          ],
        ),
      );
      content = keptContent
          ? CustomPaint(
              foregroundPainter: _DashedBorderPainter(
                radius: radius,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              child: box,
            )
          : box;
    }

    final menu = PopupMenuButton<_BubbleAction>(
      tooltip: 'Message actions',
      padding: EdgeInsets.zero,
      iconSize: AppDimens.iconLg,
      icon: Icon(
        Icons.more_horiz_rounded,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
      ),
      onSelected: (a) => switch (a) {
        _BubbleAction.edit => onEdit(),
        _BubbleAction.delete => onDelete(),
        _BubbleAction.remove => onRemove(),
      },
      itemBuilder: (_) => [
        if (mine && !deleted) ...[
          const PopupMenuItem(
            value: _BubbleAction.edit,
            child: _MenuLabel(icon: Icons.edit_outlined, label: 'Edit'),
          ),
          const PopupMenuItem(
            value: _BubbleAction.delete,
            child: _MenuLabel(
              icon: Icons.visibility_off_outlined,
              label: 'Hide from owner',
            ),
          ),
          const PopupMenuDivider(),
        ],
        PopupMenuItem(
          value: _BubbleAction.remove,
          child: _MenuLabel(
            icon: Icons.delete_forever_rounded,
            label: 'Delete permanently',
            color: scheme.error,
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimens.spacing4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxBubble = math.min(560.0, constraints.maxWidth * 0.78);
          final bubble = ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: editing ? constraints.maxWidth - 48 : maxBubble,
            ),
            child: content,
          );
          return Row(
            mainAxisAlignment: mine
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (mine && !editing) menu,
              Flexible(child: bubble),
              if (!mine && !editing) menu,
            ],
          );
        },
      ),
    );
  }
}

class _DeletedTag extends StatelessWidget {
  const _DeletedTag({required this.message, required this.retentionDays});

  final SupportMessage message;
  final int? retentionDays;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final deletedAt = message.deletedAt;
    final label = switch (message.deletedBy) {
      SupportSender.owner => 'Deleted by owner',
      SupportSender.admin => 'Deleted by admin',
      null => 'Deleted',
    };
    final days = retentionDays;
    final removal = deletedAt == null || days == null
        ? null
        : formatShortDate(deletedAt.add(Duration(days: days)));
    final small = TextStyle(
      fontSize: AppDimens.fontCaption,
      color: scheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppDimens.spacing6,
          runSpacing: AppDimens.spacing2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.spacing6,
                vertical: 1,
              ),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
            if (deletedAt != null)
              Text(formatShortDateTime(deletedAt), style: small),
          ],
        ),
        if (removal != null)
          Padding(
            padding: const EdgeInsets.only(top: AppDimens.spacing2),
            child: Text(
              'Will be permanently removed on $removal',
              style: small.copyWith(fontStyle: FontStyle.italic),
            ),
          ),
      ],
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.radius, required this.color});

  final BorderRadius radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = radius.toRRect(Offset.zero & size).deflate(0.6);
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const dash = 5.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _EditBox extends StatelessWidget {
  const _EditBox({
    required this.controller,
    required this.focusNode,
    required this.saving,
    required this.onSave,
    required this.onCancel,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 520,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: ZonixColors.cyanContainer,
        borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
        border: Border.all(color: ZonixColors.chartBlue, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: !saving,
            minLines: 1,
            maxLines: 8,
            maxLength: SupportMessage.bodyMaxLength,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: 'Edit your reply',
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Enter to save · Shift+Enter for a new line · Esc to cancel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppDimens.fontCaption,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: saving ? null : onCancel,
                child: const Text('Cancel'),
              ),
              const SizedBox(width: AppDimens.spacing4),
              FilledButton(
                onPressed: saving || controller.text.trim().isEmpty
                    ? null
                    : onSave,
                child: saving
                    ? const SizedBox(
                        width: AppDimens.iconSm,
                        height: AppDimens.iconSm,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: AppDimens.iconLg, color: color),
        const SizedBox(width: AppDimens.spacing10),
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({
    required this.showPhotos,
    required this.photoCount,
    required this.onChanged,
    required this.showDeleted,
    required this.deletedCount,
    required this.onShowDeletedChanged,
  });

  final bool showPhotos;
  final int photoCount;
  final ValueChanged<bool> onChanged;
  final bool showDeleted;
  final int deletedCount;
  final ValueChanged<bool> onShowDeletedChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Wrap(
        spacing: AppDimens.spacing8,
        children: [
          ChoiceChip(
            avatar: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
            label: const Text('Chat'),
            selected: !showPhotos,
            showCheckmark: false,
            onSelected: (_) => onChanged(false),
          ),
          ChoiceChip(
            avatar: const Icon(Icons.photo_library_outlined, size: 16),
            label: Text('Photos ($photoCount)'),
            selected: showPhotos,
            showCheckmark: false,
            onSelected: (_) => onChanged(true),
          ),
          if (!showPhotos)
            FilterChip(
              avatar: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text('Show deleted messages ($deletedCount)'),
              selected: showDeleted,
              showCheckmark: true,
              onSelected: onShowDeletedChanged,
            ),
        ],
      ),
    );
  }
}

class _BlockedNote extends StatelessWidget {
  const _BlockedNote();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Icon(
            Icons.block_rounded,
            size: AppDimens.iconXs,
            color: scheme.error,
          ),
          const SizedBox(width: AppDimens.spacing6),
          Flexible(
            child: Text(
              'This owner is blocked and cannot reply',
              style: TextStyle(
                fontSize: AppDimens.fontLabel,
                fontWeight: FontWeight.w600,
                color: scheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final canSend = !sending && controller.text.trim().isNotEmpty;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
      borderSide: BorderSide(color: ZonixColors.navy.withValues(alpha: 0.12)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: !sending,
              minLines: 1,
              maxLines: 6,
              maxLength: SupportMessage.bodyMaxLength,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                hintText:
                    'Write a reply…  (Enter to send, Shift+Enter for a '
                    'new line)',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: border,
                enabledBorder: border,
                disabledBorder: border,
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
                  borderSide: const BorderSide(
                    color: ZonixColors.chartBlue,
                    width: 1.6,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppDimens.spacing8),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: IconButton.filled(
              tooltip: 'Send',
              onPressed: canSend ? onSend : null,
              style: IconButton.styleFrom(
                backgroundColor: ZonixColors.chartBlue,
                foregroundColor: Colors.white,
                fixedSize: const Size(44, 44),
              ),
              icon: sending
                  ? const SizedBox(
                      width: AppDimens.iconSm,
                      height: AppDimens.iconSm,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: AppDimens.iconLg),
            ),
          ),
        ],
      ),
    );
  }
}
