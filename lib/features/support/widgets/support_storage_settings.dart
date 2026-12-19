import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/core/widgets/delete_confirm_dialog.dart';
import 'package:zonixweb/core/widgets/section_header.dart';
import 'package:zonixweb/core/widgets/state_cards.dart';
import 'package:zonixweb/features/support/models/support_limits.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';
import 'package:zonixweb/features/support/widgets/support_bits.dart';
import 'package:zonixweb/features/support/widgets/support_image.dart';

class SupportRetentionCard extends StatefulWidget {
  const SupportRetentionCard({super.key, this.service});

  final SupportService? service;

  @override
  State<SupportRetentionCard> createState() => _SupportRetentionCardState();
}

class _SupportRetentionCardState extends State<SupportRetentionCard> {
  late final SupportService _service = widget.service ?? SupportService();
  final _formKey = GlobalKey<FormState>();
  final _days = TextEditingController();

  static const _quickPicks = [30, 90, 180, 365];

  SupportSettings? _settings;
  bool _loading = true;
  Object? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _days.addListener(_rebuild);
    _load();
  }

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await _service.fetchSettings();
      if (!mounted) return;
      setState(() {
        _settings = s;
        _days.text = '${s.deletedRetentionDays}';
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

  String? _validate(String? raw) {
    final v = int.tryParse(raw?.trim() ?? '');
    if (v == null ||
        v < SupportSettings.minRetentionDays ||
        v > SupportSettings.maxRetentionDays) {
      return 'Enter a whole number from 1 to 3650';
    }
    return null;
  }

  bool get _dirty =>
      _settings != null &&
      _days.text.trim() != '${_settings!.deletedRetentionDays}';

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final saved = await _service.updateRetention(
        int.parse(_days.text.trim()),
      );
      if (!mounted) return;
      setState(() {
        _settings = saved;
        _days.text = '${saved.deletedRetentionDays}';
      });
      showSnackBarMessage(
        context,
        'Deleted messages are now kept for ${saved.deletedRetentionDays} days',
      );
    } catch (e) {
      if (mounted) {
        showSnackBarMessage(
          context,
          'Could not save retention. ${friendlySupportError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _who(String? uid) {
    if (uid == null) return '';
    if (uid == FirebaseAuth.instance.currentUser?.uid) return ' by you';
    return ' by ${uid.length > 10 ? '${uid.substring(0, 10)}…' : uid}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          icon: Icons.auto_delete_outlined,
          label: 'Deleted message retention',
        ),
        const SizedBox(height: AppDimens.spacing10),
        if (_loading && _settings == null)
          const LoadingCard()
        else if (_settings == null)
          isOfflineError(_error!)
              ? SupportOfflineBanner(onRetry: _load)
              : ErrorCard(
                  title: 'Could not load the retention setting.',
                  message: friendlySupportError(_error!),
                  onRetry: _load,
                )
        else
          Card(
            child: Padding(
              padding: AppDimens.paddingAll20,
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Messages and photos deleted by owners or admins are '
                      'kept for this many days so they can be reviewed, then '
                      'removed automatically every night at 3:00 AM.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppDimens.spacing16),
                    Wrap(
                      spacing: AppDimens.spacing16,
                      runSpacing: AppDimens.spacing12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 260,
                          child: TextFormField(
                            controller: _days,
                            enabled: !_saving,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            validator: _validate,
                            decoration: const InputDecoration(
                              labelText: 'Keep deleted messages for (days)',
                              helperText: '1–3650 days',
                            ),
                          ),
                        ),
                        Wrap(
                          spacing: AppDimens.spacing8,
                          children: [
                            for (final d in _quickPicks)
                              ChoiceChip(
                                label: Text('$d days'),
                                selected: _days.text.trim() == '$d',
                                onSelected: _saving
                                    ? null
                                    : (_) => _days.text = '$d',
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimens.spacing16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _settings!.updatedAt == null
                                ? 'Never updated'
                                : 'Settings last updated '
                                      '${formatShortDateTime(_settings!.updatedAt!)}'
                                      '${_who(_settings!.updatedBy)}',
                            style: TextStyle(
                              fontSize: AppDimens.fontLabel,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (_dirty)
                          TextButton(
                            onPressed: _saving
                                ? null
                                : () => _days.text =
                                      '${_settings!.deletedRetentionDays}',
                            child: const Text('Reset'),
                          ),
                        const SizedBox(width: AppDimens.spacing8),
                        FilledButton.icon(
                          onPressed: _saving || !_dirty ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: AppDimens.iconSm,
                                  height: AppDimens.iconSm,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.save_outlined,
                                  size: AppDimens.iconLg,
                                ),
                          label: const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SupportStorageCleanupCard extends StatefulWidget {
  const SupportStorageCleanupCard({super.key, this.service});

  final SupportService? service;

  @override
  State<SupportStorageCleanupCard> createState() =>
      _SupportStorageCleanupCardState();
}

class _SupportStorageCleanupCardState extends State<SupportStorageCleanupCard> {
  late final SupportService _service = widget.service ?? SupportService();

  List<SupportOrphanImage>? _files;
  bool _loading = true;
  Object? _error;
  bool _deletingAll = false;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await _service.fetchOrphanImages();
      if (!mounted) return;
      setState(() {
        _files = files;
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

  Future<void> _deleteOne(SupportOrphanImage f) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Delete this file?',
        message:
            '"${f.name}" is not used by any message. It will be removed from '
            'storage forever.',
        confirmLabel: 'Delete',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy.add(f.name));
    try {
      await _service.deleteStorageFiles([f.name]);
      if (!mounted) return;
      setState(() => _files = _files?.where((x) => x.name != f.name).toList());
      _toast('File deleted');
    } catch (e) {
      _toast('Could not delete file. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _busy.remove(f.name));
    }
  }

  Future<void> _deleteAll() async {
    final files = _files ?? const [];
    if (files.isEmpty) return;
    final total = files.fold<int>(0, (sum, f) => sum + (f.size ?? 0));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Delete all unused files?',
        message:
            'Removes ${files.length} file${files.length == 1 ? '' : 's'} '
            '(${formatSupportBytes(total)}) that no message uses. This cannot '
            'be undone.',
        confirmLabel: 'Delete all',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deletingAll = true);
    try {
      final removed = await _service.deleteStorageFiles([
        for (final f in files) f.name,
      ]);
      _toast('Deleted $removed file${removed == 1 ? '' : 's'}');
    } catch (e) {
      _toast('Could not delete all files. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _deletingAll = false);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    final total = files?.fold<int>(0, (sum, f) => sum + (f.size ?? 0)) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          icon: Icons.cleaning_services_outlined,
          label: 'Storage cleanup',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (files != null && files.isNotEmpty)
                TextButton.icon(
                  onPressed: _deletingAll || _loading ? null : _deleteAll,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: _deletingAll
                      ? const SizedBox(
                          width: AppDimens.iconSm,
                          height: AppDimens.iconSm,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(
                          Icons.delete_sweep_outlined,
                          size: AppDimens.iconSm,
                        ),
                  label: const Text('Delete all'),
                ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimens.spacing10),
        _buildBody(files, total),
      ],
    );
  }

  Widget _buildBody(List<SupportOrphanImage>? files, int total) {
    if (_loading && files == null) return const LoadingCard();
    final error = _error;
    if (files == null) {
      return isOfflineError(error!)
          ? SupportOfflineBanner(onRetry: _load)
          : ErrorCard(
              title: 'Could not check storage.',
              message: friendlySupportError(error),
              onRetry: _load,
            );
    }
    if (files.isEmpty) {
      return const EmptyCard(
        message:
            'No unused photo files. Files from failed uploads show up here '
            'after an hour.',
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(
      fontSize: AppDimens.fontLabel,
      color: scheme.onSurfaceVariant,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              '${files.length} unused file${files.length == 1 ? '' : 's'} · '
              '${formatSupportBytes(total)} in total. They are also removed '
              'automatically once they are a day old.',
              style: muted,
            ),
          ),
          Divider(height: 1, color: ZonixColors.navy.withValues(alpha: 0.06)),
          for (final f in files)
            ListTile(
              key: ValueKey(f.name),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(AppDimens.radiusMedium),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: SupportSignedImage(
                    path: f.name,
                    thumbnail: true,
                    width: 48,
                    height: 48,
                  ),
                ),
              ),
              title: Text(
                f.name.split('/').last,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                [
                  f.name,
                  if (f.size != null) formatSupportBytes(f.size!),
                  if (f.createdAt != null) formatShortDateTime(f.createdAt!),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
              trailing: _busy.contains(f.name)
                  ? const SizedBox(
                      width: AppDimens.iconSm,
                      height: AppDimens.iconSm,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      tooltip: 'Delete file',
                      color: scheme.error,
                      onPressed: _deletingAll ? null : () => _deleteOne(f),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
            ),
        ],
      ),
    );
  }
}
