import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/core/widgets/delete_confirm_dialog.dart';
import 'package:zonixweb/features/support/models/support_limits.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';

String supportBlockUntilLabel(DateTime? until) =>
    until == null ? 'until unblocked' : 'until ${formatShortDateTime(until)}';

Future<bool> editSupportBlock(
  BuildContext context, {
  required String ownerUid,
  required String label,
  SupportBlock? existing,
  SupportService? service,
}) async {
  final draft = await showDialog<SupportBlockDraft>(
    context: context,
    builder: (_) => _BlockDialog(
      title: existing == null
          ? 'Block support · $label'
          : 'Edit block · $label',
      existing: existing,
    ),
  );
  if (draft == null || !context.mounted) return false;
  final until = supportBlockUntilLabel(draft.blockedUntil);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => DeleteConfirmDialog(
      title: existing == null ? 'Block support?' : 'Update block?',
      message:
          '$label will not be able to send messages or photos, or edit '
          'messages, $until. They can still read the chat and you can still '
          'reply.${draft.reason == null ? '' : '\n\nReason shown in the app: "${draft.reason}"'}',
      confirmLabel: existing == null ? 'Block' : 'Save block',
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await (service ?? SupportService()).saveBlock(ownerUid, draft);
    if (context.mounted) {
      showSnackBarMessage(
        context,
        existing == null ? '$label is blocked $until' : 'Block updated',
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      showSnackBarMessage(
        context,
        'Could not save block. ${friendlySupportError(e)}',
      );
    }
    return false;
  }
}

Future<bool> unblockSupportOwner(
  BuildContext context, {
  required String ownerUid,
  required String label,
  SupportService? service,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => DeleteConfirmDialog(
      title: 'Unblock support?',
      message: '$label can contact support again right away.',
      confirmLabel: 'Unblock',
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await (service ?? SupportService()).unblock(ownerUid);
    if (context.mounted) showSnackBarMessage(context, '$label is unblocked');
    return true;
  } catch (e) {
    if (context.mounted) {
      showSnackBarMessage(
        context,
        'Could not unblock. ${friendlySupportError(e)}',
      );
    }
    return false;
  }
}

class SupportBlockedChip extends StatelessWidget {
  const SupportBlockedChip({super.key, this.label = 'Blocked'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.spacing8,
        vertical: AppDimens.spacing2,
      ),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block_rounded, size: 12, color: scheme.error),
          const SizedBox(width: AppDimens.spacing4),
          Text(
            label,
            style: TextStyle(
              fontSize: AppDimens.fontCaption,
              fontWeight: FontWeight.w800,
              color: scheme.onErrorContainer,
            ),
          ),
        ],
      ),
    );
  }
}

enum _Duration {
  keep('Keep current'),
  day('24 hours'),
  week('7 days'),
  month('30 days'),
  manual('Until I unblock'),
  custom('Custom…');

  const _Duration(this.label);
  final String label;
}

class _BlockDialog extends StatefulWidget {
  const _BlockDialog({required this.title, required this.existing});

  final String title;
  final SupportBlock? existing;

  @override
  State<_BlockDialog> createState() => _BlockDialogState();
}

class _BlockDialogState extends State<_BlockDialog> {
  late final _reason = TextEditingController(
    text: widget.existing?.reason ?? '',
  );
  late final bool _canKeep =
      widget.existing?.blockedUntil != null && widget.existing!.isActive;
  late _Duration _duration = _canKeep
      ? _Duration.keep
      : widget.existing != null && widget.existing!.blockedUntil == null
      ? _Duration.manual
      : _Duration.day;
  DateTime? _custom;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  DateTime? get _until {
    final now = DateTime.now();
    return switch (_duration) {
      _Duration.keep => widget.existing?.blockedUntil,
      _Duration.day => now.add(const Duration(hours: 24)),
      _Duration.week => now.add(const Duration(days: 7)),
      _Duration.month => now.add(const Duration(days: 30)),
      _Duration.manual => null,
      _Duration.custom => _custom,
    };
  }

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final initial = _custom ?? now.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() {
      _custom = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _duration = _Duration.custom;
      _error = null;
    });
  }

  void _submit() {
    final until = _until;
    if (_duration == _Duration.custom && until == null) {
      setState(() => _error = 'Pick a custom date and time.');
      return;
    }
    if (until != null && !until.isAfter(DateTime.now())) {
      setState(() => _error = 'The end of the block must be in the future.');
      return;
    }
    final reason = _reason.text.trim();
    if (reason.length > SupportBlock.reasonMaxLength) {
      setState(() => _error = 'The reason can be at most 300 characters.');
      return;
    }
    Navigator.of(context).pop(
      SupportBlockDraft(
        reason: reason.isEmpty ? null : reason,
        blockedUntil: until,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final until = _until;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _reason,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                maxLength: SupportBlock.reasonMaxLength,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  hintText: 'Shown to the owner in the app',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: AppDimens.spacing12),
              Text(
                'Block for',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimens.spacing8),
              Wrap(
                spacing: AppDimens.spacing8,
                runSpacing: AppDimens.spacing8,
                children: [
                  for (final d in _Duration.values)
                    if (d != _Duration.keep || _canKeep)
                      ChoiceChip(
                        label: Text(
                          d == _Duration.keep
                              ? 'Keep (${formatShortDateTime(widget.existing!.blockedUntil!)})'
                              : d == _Duration.custom && _custom != null
                              ? formatShortDateTime(_custom!)
                              : d.label,
                        ),
                        selected: _duration == d,
                        onSelected: (_) {
                          if (d == _Duration.custom) {
                            _pickCustom();
                          } else {
                            setState(() {
                              _duration = d;
                              _error = null;
                            });
                          }
                        },
                      ),
                ],
              ),
              const SizedBox(height: AppDimens.spacing8),
              Text(
                until == null
                    ? 'Blocked until you unblock this owner.'
                    : 'Blocked until ${formatShortDateTime(until)}.',
                style: TextStyle(
                  fontSize: AppDimens.fontLabel,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppDimens.spacing8),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: scheme.error),
          onPressed: _submit,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
