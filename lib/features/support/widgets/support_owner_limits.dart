import 'dart:async';

import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/core/widgets/delete_confirm_dialog.dart';
import 'package:zonixweb/features/support/models/support_limits.dart';
import 'package:zonixweb/features/support/models/support_message.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';
import 'package:zonixweb/features/support/widgets/support_override_dialog.dart';

class SupportOwnerLimitsBar extends StatefulWidget {
  const SupportOwnerLimitsBar({
    super.key,
    required this.ownerUid,
    required this.ownerLabel,
    required this.messages,
    this.onShowMessage,
    this.service,
  });

  final String ownerUid;
  final String ownerLabel;
  final List<SupportMessage> messages;
  final ValueChanged<String>? onShowMessage;
  final SupportService? service;

  @override
  State<SupportOwnerLimitsBar> createState() => _SupportOwnerLimitsBarState();
}

class _SupportOwnerLimitsBarState extends State<SupportOwnerLimitsBar> {
  late final SupportService _service = widget.service ?? SupportService();

  SupportEffectiveLimits? _limits;
  bool _loading = true;
  Object? _error;
  bool _busy = false;

  List<SupportMessageAction>? _actions;
  Object? _actionsError;
  Timer? _actionsDebounce;

  @override
  void initState() {
    super.initState();
    supportLimitsChanged.addListener(_reloadAll);
    _load();
    _loadActions();
  }

  @override
  void didUpdateWidget(SupportOwnerLimitsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.messages, widget.messages)) {
      _actionsDebounce?.cancel();
      _actionsDebounce = Timer(const Duration(milliseconds: 600), _loadActions);
    }
  }

  @override
  void dispose() {
    _actionsDebounce?.cancel();
    supportLimitsChanged.removeListener(_reloadAll);
    super.dispose();
  }

  void _reloadAll() {
    _load();
    _loadActions();
  }

  Future<void> _loadActions() async {
    try {
      final actions = await _service.fetchActions(widget.ownerUid);
      if (!mounted) return;
      setState(() {
        _actions = actions;
        _actionsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionsError = e);
    }
  }

  Future<void> _openActivity() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ActivityDialog(
        ownerLabel: widget.ownerLabel,
        actions: _actions,
        error: _actionsError,
        messages: widget.messages,
        onShowMessage: widget.onShowMessage,
        onRetry: _loadActions,
      ),
    );
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = _limits == null;
      _error = null;
    });
    try {
      final limits = await _service.limitsFor(widget.ownerUid);
      if (!mounted) return;
      setState(() {
        _limits = limits;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _toast(String message) {
    if (mounted) showSnackBarMessage(context, message);
  }

  Future<void> _extend() async {
    if (_busy) return;
    setState(() => _busy = true);
    SupportLimitOverride? existing;
    SupportSettings? defaults;
    try {
      final results = await Future.wait([
        _service.fetchOverride(widget.ownerUid),
        _service.fetchSettings(),
      ]);
      existing = results[0] as SupportLimitOverride?;
      defaults = results[1] as SupportSettings?;
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      _toast('Could not load current limits. ${friendlySupportError(e)}');
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final draft = await showSupportOverrideDialog(
      context,
      title: 'Extend limits · ${widget.ownerLabel}',
      existing: existing,
      defaults: defaults,
    );
    if (draft == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.saveOverride(widget.ownerUid, draft);
      _toast('Limits saved');
    } catch (e) {
      _toast('Could not save limits. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeOverride() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Remove custom limits?',
        message:
            '${widget.ownerLabel} goes back to the default daily limits right '
            'away.',
        confirmLabel: 'Remove override',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.deleteOverride(widget.ownerUid);
      _toast('Override removed');
    } catch (e) {
      _toast('Could not remove override. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final limits = _limits;
    final muted = TextStyle(
      fontSize: AppDimens.fontLabel,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    );

    final Widget summary;
    if (_loading) {
      summary = Text('Loading limits…', style: muted);
    } else if (limits == null) {
      summary = Tooltip(
        message: _error == null ? '' : friendlySupportError(_error!),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: AppDimens.iconSm,
              color: scheme.error,
            ),
            const SizedBox(width: AppDimens.spacing4),
            Flexible(
              child: Text(
                'Could not load limits',
                style: muted.copyWith(color: scheme.error),
              ),
            ),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    } else {
      final usage = SupportUsage.from(
        widget.messages,
        windowHours: limits.windowHours,
      );
      final messagesFull = usage.messages >= limits.messageLimit;
      final photosFull = usage.photos >= limits.imageLimit;
      TextStyle part(bool full) =>
          muted.copyWith(color: full ? scheme.error : scheme.onSurfaceVariant);
      final expires = limits.overrideExpiresAt;
      summary = Wrap(
        spacing: AppDimens.spacing8,
        runSpacing: AppDimens.spacing4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Tooltip(
            message:
                'Owner messages in the last ${limits.windowHours} hours, '
                'deleted ones included. Text and photos are counted '
                'separately. Your replies are not limited.',
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Messages ${usage.messages}/${limits.messageLimit}',
                    style: part(messagesFull),
                  ),
                  TextSpan(text: ' · ', style: muted),
                  TextSpan(
                    text: 'Photos ${usage.photos}/${limits.imageLimit}',
                    style: part(photosFull),
                  ),
                  TextSpan(text: ' used today', style: muted),
                ],
              ),
            ),
          ),
          _actionUsage(limits, muted, part),
          if (limits.hasOverride)
            _Badge(
              label: expires == null
                  ? 'Custom limits'
                  : 'Extended until ${formatShortDateTime(expires)}',
            ),
        ],
      );
    }

    final actions = [
      if (_busy)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppDimens.spacing8),
          child: SizedBox(
            width: AppDimens.iconSm,
            height: AppDimens.iconSm,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      if (limits?.hasOverride == true)
        TextButton(
          onPressed: _busy ? null : _removeOverride,
          style: TextButton.styleFrom(foregroundColor: scheme.error),
          child: const Text('Remove override'),
        ),
      TextButton.icon(
        onPressed: _openActivity,
        icon: const Icon(Icons.history_rounded, size: AppDimens.iconSm),
        label: const Text('Activity'),
      ),
      TextButton.icon(
        onPressed: _busy ? null : _extend,
        icon: const Icon(Icons.tune_rounded, size: AppDimens.iconSm),
        label: const Text('Extend limits'),
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final head = [
            Icon(
              Icons.speed_rounded,
              size: AppDimens.iconSm,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppDimens.spacing6),
            Expanded(child: summary),
          ];
          if (constraints.maxWidth >= 720) {
            return Row(children: [...head, ...actions]);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: head),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
            ],
          );
        },
      ),
    );
  }
}

extension on _SupportOwnerLimitsBarState {
  Widget _actionUsage(
    SupportEffectiveLimits limits,
    TextStyle muted,
    TextStyle Function(bool full) part,
  ) {
    final actions = _actions;
    if (actions == null) {
      return Text(
        _actionsError == null
            ? 'Edits · Deletes loading…'
            : 'Edits · Deletes unavailable',
        style: muted,
      );
    }
    final usage = SupportActionUsage.from(
      actions,
      windowHours: limits.windowHours,
    );
    return Tooltip(
      message:
          'Owner edits and deletes in the last ${limits.windowHours} hours. '
          'Your own edits and deletes are not counted.',
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Edits ${usage.edits}/${limits.editLimit}',
              style: part(usage.edits >= limits.editLimit),
            ),
            TextSpan(text: ' · ', style: muted),
            TextSpan(
              text: 'Deletes ${usage.deletes}/${limits.deleteLimit}',
              style: part(usage.deletes >= limits.deleteLimit),
            ),
            TextSpan(text: ' used', style: muted),
          ],
        ),
      ),
    );
  }
}

class _ActivityDialog extends StatelessWidget {
  const _ActivityDialog({
    required this.ownerLabel,
    required this.actions,
    required this.error,
    required this.messages,
    required this.onShowMessage,
    required this.onRetry,
  });

  final String ownerLabel;
  final List<SupportMessageAction>? actions;
  final Object? error;
  final List<SupportMessage> messages;
  final ValueChanged<String>? onShowMessage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final byId = {for (final m in messages) m.id: m};
    final list = actions;

    final Widget body;
    if (list == null && error == null) {
      body = const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (list == null) {
      body = Padding(
        padding: const EdgeInsets.all(AppDimens.spacing16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Could not load activity. ${friendlySupportError(error!)}',
              style: TextStyle(color: scheme.error),
            ),
            const SizedBox(height: AppDimens.spacing8),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                onRetry();
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    } else if (list.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          'This owner has not edited or deleted any messages.',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    } else {
      body = ListView.separated(
        shrinkWrap: true,
        itemCount: list.length,
        separatorBuilder: (_, _) =>
            Divider(height: 1, color: ZonixColors.navy.withValues(alpha: 0.06)),
        itemBuilder: (context, i) {
          final a = list[i];
          final m = a.messageId == null ? null : byId[a.messageId];
          final isEdit = a.action == SupportActionKind.edit;
          final color = isEdit ? ZonixColors.chartBlue : scheme.error;
          final String preview;
          if (m == null) {
            preview = 'Message no longer in the chat';
          } else if (m.isDeleted && !m.hasContent) {
            preview = m.hasImage
                ? 'This photo was deleted'
                : 'This message was deleted';
          } else if (m.isDeleted) {
            final content = m.imagePath != null
                ? (m.note == null ? '📷 Photo' : '📷 Photo · ${m.note}')
                : (m.body ?? '');
            preview = 'Deleted · $content';
          } else if (m.showsImage) {
            preview = m.note == null ? '📷 Photo' : '📷 Photo · ${m.note}';
          } else {
            preview = m.body ?? '';
          }
          return ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(
                isEdit ? Icons.edit_outlined : Icons.delete_outline_rounded,
                size: AppDimens.iconSm,
                color: color,
              ),
            ),
            title: Text(
              '${a.action.label} a message',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              preview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontStyle: m == null || m.isDeleted
                    ? FontStyle.italic
                    : FontStyle.normal,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: formatShortDateTime(a.createdAt),
                  child: Text(
                    formatRelativeDate(a.createdAt),
                    style: TextStyle(
                      fontSize: AppDimens.fontCaption,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (m != null && onShowMessage != null)
                  IconButton(
                    tooltip: 'Show in chat',
                    icon: const Icon(Icons.my_location_rounded, size: 18),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onShowMessage!(m.id);
                    },
                  ),
              ],
            ),
          );
        },
      );
    }

    return AlertDialog(
      title: Text('Activity · $ownerLabel'),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 520,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 460),
          child: body,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.spacing8,
        vertical: AppDimens.spacing2,
      ),
      decoration: BoxDecoration(
        color: ZonixColors.cyanContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: ZonixColors.cyan.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: AppDimens.fontCaption,
          fontWeight: FontWeight.w700,
          color: ZonixColors.onCyanContainer,
        ),
      ),
    );
  }
}
