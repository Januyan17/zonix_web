import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/features/support/models/support_limits.dart';

enum _Expiry {
  keep('Keep current'),
  day('24 hours'),
  week('7 days'),
  month('30 days'),
  never('No expiry'),
  custom('Custom…');

  const _Expiry(this.label);
  final String label;
}

Future<SupportOverrideDraft?> showSupportOverrideDialog(
  BuildContext context, {
  required String title,
  SupportLimitOverride? existing,
  SupportSettings? defaults,
}) {
  return showDialog<SupportOverrideDraft>(
    context: context,
    builder: (_) =>
        _OverrideDialog(title: title, existing: existing, defaults: defaults),
  );
}

class _OverrideDialog extends StatefulWidget {
  const _OverrideDialog({
    required this.title,
    required this.existing,
    required this.defaults,
  });

  final String title;
  final SupportLimitOverride? existing;
  final SupportSettings? defaults;

  @override
  State<_OverrideDialog> createState() => _OverrideDialogState();
}

class _OverrideDialogState extends State<_OverrideDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _messages = TextEditingController(
    text: widget.existing?.messageLimit?.toString() ?? '',
  );
  late final _edits = TextEditingController(
    text: widget.existing?.editLimit?.toString() ?? '',
  );
  late final _deletes = TextEditingController(
    text: widget.existing?.deleteLimit?.toString() ?? '',
  );
  late final _photos = TextEditingController(
    text: widget.existing?.imageLimit?.toString() ?? '',
  );
  late final _note = TextEditingController(text: widget.existing?.note ?? '');

  late final bool _canKeep =
      widget.existing != null &&
      widget.existing!.expiresAt != null &&
      !widget.existing!.isExpired;
  late _Expiry _expiry = _canKeep
      ? _Expiry.keep
      : widget.existing != null && widget.existing!.expiresAt == null
      ? _Expiry.never
      : _Expiry.day;
  DateTime? _custom;
  String? _formError;

  @override
  void dispose() {
    _messages.dispose();
    _photos.dispose();
    _edits.dispose();
    _deletes.dispose();
    _note.dispose();
    super.dispose();
  }

  DateTime? get _expiresAt {
    final now = DateTime.now();
    return switch (_expiry) {
      _Expiry.keep => widget.existing?.expiresAt,
      _Expiry.day => now.add(const Duration(hours: 24)),
      _Expiry.week => now.add(const Duration(days: 7)),
      _Expiry.month => now.add(const Duration(days: 30)),
      _Expiry.never => null,
      _Expiry.custom => _custom,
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
      _expiry = _Expiry.custom;
      _formError = null;
    });
  }

  String? _validateLimit(String? raw) {
    final t = raw?.trim() ?? '';
    if (t.isEmpty) return null;
    final v = int.tryParse(t);
    if (v == null ||
        v < SupportSettings.minLimit ||
        v > SupportSettings.maxLimit) {
      return 'Enter a whole number from 0 to 100';
    }
    return null;
  }

  int? _parse(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : int.parse(t);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final messageLimit = _parse(_messages);
    final imageLimit = _parse(_photos);
    final editLimit = _parse(_edits);
    final deleteLimit = _parse(_deletes);
    if (messageLimit == null &&
        imageLimit == null &&
        editLimit == null &&
        deleteLimit == null) {
      setState(() => _formError = 'Set at least one limit.');
      return;
    }
    final expiresAt = _expiresAt;
    if (_expiry == _Expiry.custom && expiresAt == null) {
      setState(() => _formError = 'Pick a custom expiry date and time.');
      return;
    }
    if (expiresAt != null && !expiresAt.isAfter(DateTime.now())) {
      setState(() => _formError = 'The expiry must be in the future.');
      return;
    }
    final note = _note.text.trim();
    Navigator.of(context).pop(
      SupportOverrideDraft(
        messageLimit: messageLimit,
        imageLimit: imageLimit,
        editLimit: editLimit,
        deleteLimit: deleteLimit,
        expiresAt: expiresAt,
        note: note.isEmpty ? null : note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final defaults = widget.defaults;
    final expiresAt = _expiresAt;
    InputDecoration limitDecoration(String label, int? fallback) =>
        InputDecoration(
          labelText: label,
          hintText: fallback == null ? 'Default' : 'Default ($fallback)',
          helperText: 'Blank = use default',
        );
    final numberOnly = [FilteringTextInputFormatter.digitsOnly];

    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _messages,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: numberOnly,
                        decoration: limitDecoration(
                          'Messages / 24 h',
                          defaults?.messageLimit,
                        ),
                        validator: _validateLimit,
                      ),
                    ),
                    const SizedBox(width: AppDimens.spacing12),
                    Expanded(
                      child: TextFormField(
                        controller: _photos,
                        keyboardType: TextInputType.number,
                        inputFormatters: numberOnly,
                        decoration: limitDecoration(
                          'Photos / 24 h',
                          defaults?.imageLimit,
                        ),
                        validator: _validateLimit,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimens.spacing12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _edits,
                        keyboardType: TextInputType.number,
                        inputFormatters: numberOnly,
                        decoration: limitDecoration(
                          'Edit limit / 24 h',
                          defaults?.editLimit,
                        ),
                        validator: _validateLimit,
                      ),
                    ),
                    const SizedBox(width: AppDimens.spacing12),
                    Expanded(
                      child: TextFormField(
                        controller: _deletes,
                        keyboardType: TextInputType.number,
                        inputFormatters: numberOnly,
                        decoration: limitDecoration(
                          'Delete limit / 24 h',
                          defaults?.deleteLimit,
                        ),
                        validator: _validateLimit,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimens.spacing20),
                Text(
                  'Expires',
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
                    for (final e in _Expiry.values)
                      if (e != _Expiry.keep || _canKeep)
                        ChoiceChip(
                          label: Text(
                            e == _Expiry.keep
                                ? 'Keep (${formatShortDateTime(widget.existing!.expiresAt!)})'
                                : e == _Expiry.custom && _custom != null
                                ? formatShortDateTime(_custom!)
                                : e.label,
                          ),
                          selected: _expiry == e,
                          onSelected: (_) {
                            if (e == _Expiry.custom) {
                              _pickCustom();
                            } else {
                              setState(() {
                                _expiry = e;
                                _formError = null;
                              });
                            }
                          },
                        ),
                  ],
                ),
                const SizedBox(height: AppDimens.spacing8),
                Text(
                  expiresAt == null
                      ? 'These limits stay until you remove them.'
                      : 'Back to the defaults after '
                            '${formatShortDateTime(expiresAt)}.',
                  style: TextStyle(
                    fontSize: AppDimens.fontLabel,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppDimens.spacing16),
                TextFormField(
                  controller: _note,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: SupportLimitOverride.noteMaxLength,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'Why these limits? Only admins see this',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_formError != null) ...[
                  const SizedBox(height: AppDimens.spacing8),
                  Text(_formError!, style: TextStyle(color: scheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save limits')),
      ],
    );
  }
}
