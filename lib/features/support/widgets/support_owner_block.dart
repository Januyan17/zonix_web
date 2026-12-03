import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/widgets/support_block_actions.dart';

class SupportOwnerBlockBar extends StatefulWidget {
  const SupportOwnerBlockBar({
    super.key,
    required this.ownerUid,
    required this.ownerLabel,
    this.service,
  });

  final String ownerUid;
  final String ownerLabel;
  final SupportService? service;

  @override
  State<SupportOwnerBlockBar> createState() => _SupportOwnerBlockBarState();
}

class _SupportOwnerBlockBarState extends State<SupportOwnerBlockBar> {
  final _store = SupportBlocksStore.instance;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_rebuild);
  }

  @override
  void dispose() {
    _store.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _run(Future<bool> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(
      fontSize: AppDimens.fontLabel,
      color: scheme.onSurfaceVariant,
    );
    final active = _store.activeFor(widget.ownerUid);

    final Widget status;
    if (!_store.loaded && _store.loading) {
      status = Text('Checking block status…', style: muted);
    } else if (!_store.loaded && _store.error != null) {
      status = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              'Could not check block status',
              style: muted.copyWith(color: scheme.error),
            ),
          ),
          TextButton(onPressed: _store.refresh, child: const Text('Retry')),
        ],
      );
    } else if (active == null) {
      status = const _ActivePill();
    } else {
      status = Wrap(
        spacing: AppDimens.spacing8,
        runSpacing: AppDimens.spacing4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const SupportBlockedChip(),
          Text(supportBlockUntilLabel(active.blockedUntil), style: muted),
          if (active.reason != null)
            Tooltip(
              message: active.reason!,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  '“${active.reason}”',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted.copyWith(fontStyle: FontStyle.italic),
                ),
              ),
            ),
        ],
      );
    }

    final actions = <Widget>[
      if (_busy)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppDimens.spacing8),
          child: SizedBox(
            width: AppDimens.iconSm,
            height: AppDimens.iconSm,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      if (_store.loaded && active == null)
        TextButton.icon(
          onPressed: _busy
              ? null
              : () => _run(
                  () => editSupportBlock(
                    context,
                    ownerUid: widget.ownerUid,
                    label: widget.ownerLabel,
                    existing: _store.blockFor(widget.ownerUid),
                    service: widget.service,
                  ),
                ),
          style: TextButton.styleFrom(foregroundColor: scheme.error),
          icon: const Icon(Icons.block_rounded, size: AppDimens.iconSm),
          label: const Text('Block support'),
        ),
      if (active != null) ...[
        TextButton.icon(
          onPressed: _busy
              ? null
              : () => _run(
                  () => editSupportBlock(
                    context,
                    ownerUid: widget.ownerUid,
                    label: widget.ownerLabel,
                    existing: active,
                    service: widget.service,
                  ),
                ),
          icon: const Icon(Icons.edit_outlined, size: AppDimens.iconSm),
          label: const Text('Edit block'),
        ),
        TextButton.icon(
          onPressed: _busy
              ? null
              : () => _run(
                  () => unblockSupportOwner(
                    context,
                    ownerUid: widget.ownerUid,
                    label: widget.ownerLabel,
                    service: widget.service,
                  ),
                ),
          style: TextButton.styleFrom(foregroundColor: ZonixColors.emerald),
          icon: const Icon(Icons.lock_open_rounded, size: AppDimens.iconSm),
          label: const Text('Unblock'),
        ),
      ],
    ];

    return Container(
      color: active == null
          ? null
          : scheme.errorContainer.withValues(alpha: 0.35),
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final head = [
            Icon(
              active == null
                  ? Icons.verified_user_outlined
                  : Icons.gpp_bad_outlined,
              size: AppDimens.iconSm,
              color: active == null ? scheme.onSurfaceVariant : scheme.error,
            ),
            const SizedBox(width: AppDimens.spacing6),
            Expanded(child: status),
          ];
          if (constraints.maxWidth >= 560) {
            return Row(children: [...head, ...actions]);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: head),
              Wrap(alignment: WrapAlignment.end, children: actions),
            ],
          );
        },
      ),
    );
  }
}

class _ActivePill extends StatelessWidget {
  const _ActivePill();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.spacing8,
          vertical: AppDimens.spacing2,
        ),
        decoration: BoxDecoration(
          color: ZonixColors.emeraldContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: const Text(
          'Active',
          style: TextStyle(
            fontSize: AppDimens.fontCaption,
            fontWeight: FontWeight.w800,
            color: ZonixColors.onEmeraldContainer,
          ),
        ),
      ),
    );
  }
}
