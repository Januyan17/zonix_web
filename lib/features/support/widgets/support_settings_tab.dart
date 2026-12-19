import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/core/widgets/delete_confirm_dialog.dart';
import 'package:zonixweb/core/widgets/section_header.dart';
import 'package:zonixweb/core/widgets/state_cards.dart';
import 'package:zonixweb/features/contact_zonix/widgets/supabase_setup_banner.dart';
import 'package:zonixweb/features/support/models/support_conversation.dart';
import 'package:zonixweb/features/support/models/support_limits.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';
import 'package:zonixweb/features/support/widgets/support_bits.dart';
import 'package:zonixweb/features/support/widgets/support_blocked_owners_section.dart';
import 'package:zonixweb/features/support/widgets/support_override_dialog.dart';
import 'package:zonixweb/features/support/widgets/support_storage_settings.dart';

class SupportSettingsTab extends StatefulWidget {
  const SupportSettingsTab({
    super.key,
    required this.adminRecognised,
    required this.onRecheckAdmin,
    this.service,
  });

  final bool? adminRecognised;
  final VoidCallback onRecheckAdmin;
  final SupportService? service;

  @override
  State<SupportSettingsTab> createState() => _SupportSettingsTabState();
}

class _SupportSettingsTabState extends State<SupportSettingsTab> {
  late final SupportService _service = widget.service ?? SupportService();

  final _formKey = GlobalKey<FormState>();
  final _messageLimit = TextEditingController();
  final _imageLimit = TextEditingController();
  final _editLimit = TextEditingController();
  final _deleteLimit = TextEditingController();

  SupportSettings? _settings;
  bool _settingsLoading = true;
  Object? _settingsError;
  bool _saving = false;

  List<SupportLimitOverride>? _overrides;
  Object? _overridesError;
  final _busyOwners = <String>{};

  @override
  void initState() {
    super.initState();
    _messageLimit.addListener(_rebuild);
    _imageLimit.addListener(_rebuild);
    _editLimit.addListener(_rebuild);
    _deleteLimit.addListener(_rebuild);
    supportInboxFeed.addListener(_rebuild);
    supportLimitsChanged.addListener(_loadOverrides);
    _loadSettings();
    _loadOverrides();
  }

  @override
  void dispose() {
    supportInboxFeed.removeListener(_rebuild);
    supportLimitsChanged.removeListener(_loadOverrides);
    _messageLimit.dispose();
    _imageLimit.dispose();
    _editLimit.dispose();
    _deleteLimit.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _toast(String message) {
    if (mounted) showSnackBarMessage(context, message);
  }

  void _applySettings(SupportSettings s) {
    _settings = s;
    _messageLimit.text = '${s.messageLimit}';
    _imageLimit.text = '${s.imageLimit}';
    _editLimit.text = '${s.editLimit}';
    _deleteLimit.text = '${s.deleteLimit}';
  }

  Future<void> _loadSettings() async {
    setState(() {
      _settingsLoading = true;
      _settingsError = null;
    });
    try {
      final s = await _service.fetchSettings();
      if (!mounted) return;
      setState(() {
        _applySettings(s);
        _settingsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _settingsLoading = false;
        _settingsError = e;
      });
    }
  }

  Future<void> _loadOverrides() async {
    if (!mounted) return;
    setState(() => _overridesError = null);
    try {
      final list = await _service.fetchOverrides();
      if (!mounted) return;
      setState(() => _overrides = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _overridesError = e);
    }
  }

  String? _validateLimit(String? raw) {
    final v = int.tryParse(raw?.trim() ?? '');
    if (v == null ||
        v < SupportSettings.minLimit ||
        v > SupportSettings.maxLimit) {
      return 'Enter a whole number from 0 to 100';
    }
    return null;
  }

  bool get _dirty {
    final s = _settings;
    if (s == null) return false;
    return _messageLimit.text.trim() != '${s.messageLimit}' ||
        _imageLimit.text.trim() != '${s.imageLimit}' ||
        _editLimit.text.trim() != '${s.editLimit}' ||
        _deleteLimit.text.trim() != '${s.deleteLimit}';
  }

  Future<void> _saveSettings() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final saved = await _service.updateSettings(
        messageLimit: int.parse(_messageLimit.text.trim()),
        imageLimit: int.parse(_imageLimit.text.trim()),
        editLimit: int.parse(_editLimit.text.trim()),
        deleteLimit: int.parse(_deleteLimit.text.trim()),
      );
      if (!mounted) return;
      setState(() => _applySettings(saved));
      _toast('Default limits saved');
    } catch (e) {
      _toast('Could not save limits. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  SupportConversation? _conversationFor(String ownerUid) =>
      supportInboxFeed.value?.where((c) => c.ownerUid == ownerUid).firstOrNull;

  String _labelFor(String ownerUid) {
    final c = _conversationFor(ownerUid);
    return c == null ? ownerUid : c.displayShopName;
  }

  Future<void> _edit(SupportLimitOverride o) async {
    final draft = await showSupportOverrideDialog(
      context,
      title: 'Edit limits · ${_labelFor(o.ownerUid)}',
      existing: o,
      defaults: _settings,
    );
    if (draft == null || !mounted) return;
    setState(() => _busyOwners.add(o.ownerUid));
    try {
      await _service.saveOverride(o.ownerUid, draft);
      _toast('Limits saved');
    } catch (e) {
      _toast('Could not save limits. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _busyOwners.remove(o.ownerUid));
    }
  }

  Future<void> _delete(SupportLimitOverride o) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(
        title: 'Remove custom limits?',
        message:
            '${_labelFor(o.ownerUid)} goes back to the default daily limits '
            'right away.',
        confirmLabel: 'Remove override',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyOwners.add(o.ownerUid));
    try {
      await _service.deleteOverride(o.ownerUid);
      _toast('Override removed');
    } catch (e) {
      _toast('Could not remove override. ${friendlySupportError(e)}');
    } finally {
      if (mounted) setState(() => _busyOwners.remove(o.ownerUid));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: AppDimens.paddingAll24,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.adminRecognised == false) ...[
                  SupabaseSetupBanner(onRetry: widget.onRecheckAdmin),
                  const SizedBox(height: AppDimens.spacing16),
                ],
                const SectionHeader(
                  icon: Icons.speed_rounded,
                  label: 'Default daily limits',
                ),
                const SizedBox(height: AppDimens.spacing10),
                _buildSettingsCard(),
                const SizedBox(height: AppDimens.spacing24),
                SupportRetentionCard(service: _service),
                const SizedBox(height: AppDimens.spacing24),
                SectionHeader(
                  icon: Icons.person_search_rounded,
                  label: 'Owner overrides',
                  trailing: IconButton(
                    tooltip: 'Refresh',
                    onPressed: _loadOverrides,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
                const SizedBox(height: AppDimens.spacing10),
                _buildOverrides(),
                const SizedBox(height: AppDimens.spacing24),
                SupportBlockedOwnersSection(service: _service),
                const SizedBox(height: AppDimens.spacing24),
                SupportStorageCleanupCard(service: _service),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsCard() {
    if (_settingsLoading && _settings == null) return const LoadingCard();
    final error = _settingsError;
    if (error != null && _settings == null) {
      return isOfflineError(error)
          ? SupportOfflineBanner(onRetry: _loadSettings)
          : ErrorCard(
              title: 'Could not load support settings.',
              message: friendlySupportError(error),
              onRetry: _loadSettings,
            );
    }
    final scheme = Theme.of(context).colorScheme;
    final updatedAt = _settings?.updatedAt;
    final numberOnly = [FilteringTextInputFormatter.digitsOnly];
    Widget field(TextEditingController c, String label, String helper) =>
        TextFormField(
          controller: c,
          enabled: !_saving,
          keyboardType: TextInputType.number,
          inputFormatters: numberOnly,
          validator: _validateLimit,
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            helperMaxLines: 2,
          ),
        );

    return Card(
      child: Padding(
        padding: AppDimens.paddingAll20,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'How many messages each shop owner can send, edit and delete '
                'from the app in any 24 hours. Text messages and photos are '
                'counted separately, and deleted ones still count. 0 means '
                'owners cannot do that at all. Your own replies are never '
                'limited.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppDimens.spacing16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final a = field(
                    _messageLimit,
                    'Messages per 24 hours',
                    'Text messages, 0–100',
                  );
                  final b = field(
                    _imageLimit,
                    'Photos per 24 hours',
                    'Photo messages, 0–100',
                  );
                  final c = field(
                    _editLimit,
                    'Edits per 24 hours',
                    'Owner edits to their messages, 0–100',
                  );
                  final d = field(
                    _deleteLimit,
                    'Deletes per 24 hours',
                    'Owner deletes of their messages, 0–100',
                  );
                  final fields = [a, b, c, d];
                  if (constraints.maxWidth < 520) {
                    return Column(
                      children: [
                        for (var i = 0; i < fields.length; i++) ...[
                          if (i > 0)
                            const SizedBox(height: AppDimens.spacing12),
                          fields[i],
                        ],
                      ],
                    );
                  }
                  final perRow = constraints.maxWidth >= 900 ? 4 : 2;
                  return Column(
                    children: [
                      for (var r = 0; r < fields.length; r += perRow) ...[
                        if (r > 0) const SizedBox(height: AppDimens.spacing12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = r; i < r + perRow; i++) ...[
                              if (i > r)
                                const SizedBox(width: AppDimens.spacing16),
                              Expanded(child: fields[i]),
                            ],
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: AppDimens.spacing16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      updatedAt == null
                          ? 'Never updated'
                          : 'Last updated ${formatRelativeDate(updatedAt)} '
                                '(${formatShortDateTime(updatedAt)})',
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
                          : () => setState(() => _applySettings(_settings!)),
                      child: const Text('Reset'),
                    ),
                  const SizedBox(width: AppDimens.spacing8),
                  FilledButton.icon(
                    onPressed: _saving || !_dirty ? null : _saveSettings,
                    icon: _saving
                        ? const SizedBox(
                            width: AppDimens.iconSm,
                            height: AppDimens.iconSm,
                            child: CircularProgressIndicator(strokeWidth: 2),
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
    );
  }

  Widget _buildOverrides() {
    final list = _overrides;
    final error = _overridesError;
    if (list == null && error == null) return const LoadingCard();
    if (list == null) {
      return isOfflineError(error!)
          ? SupportOfflineBanner(onRetry: _loadOverrides)
          : ErrorCard(
              title: 'Could not load owner overrides.',
              message: friendlySupportError(error),
              onRetry: _loadOverrides,
            );
    }
    if (list.isEmpty) {
      return const EmptyCard(
        message:
            'No owner overrides. Use "Extend limits" in a conversation to '
            'give one owner different limits.',
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final muted = TextStyle(
      fontSize: AppDimens.fontLabel,
      color: scheme.onSurfaceVariant,
    );
    String limit(int? v, int? fallback) =>
        v == null ? 'Default${fallback == null ? '' : ' ($fallback)'}' : '$v';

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
            DataColumn(label: Text('Shop / owner')),
            DataColumn(label: Text('Messages'), numeric: true),
            DataColumn(label: Text('Photos'), numeric: true),
            DataColumn(label: Text('Edits'), numeric: true),
            DataColumn(label: Text('Deletes'), numeric: true),
            DataColumn(label: Text('Expires')),
            DataColumn(label: Text('Note')),
            DataColumn(label: Text('Updated')),
            DataColumn(label: Text('')),
          ],
          rows: [
            for (final o in list)
              () {
                final c = _conversationFor(o.ownerUid);
                final expired = o.isExpiredAt(now);
                final busy = _busyOwners.contains(o.ownerUid);
                final expires = o.expiresAt;
                return DataRow(
                  cells: [
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c?.displayShopName ?? 'Unknown shop',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              c?.displayOwnerName ?? o.ownerUid,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                    DataCell(
                      Text(limit(o.messageLimit, _settings?.messageLimit)),
                    ),
                    DataCell(Text(limit(o.imageLimit, _settings?.imageLimit))),
                    DataCell(Text(limit(o.editLimit, _settings?.editLimit))),
                    DataCell(
                      Text(limit(o.deleteLimit, _settings?.deleteLimit)),
                    ),
                    DataCell(
                      expires == null
                          ? const Text('Never')
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  formatShortDateTime(expires),
                                  style: expired
                                      ? TextStyle(
                                          color: scheme.onSurfaceVariant,
                                          decoration:
                                              TextDecoration.lineThrough,
                                        )
                                      : null,
                                ),
                                if (expired) ...[
                                  const SizedBox(width: AppDimens.spacing6),
                                  _ExpiredPill(scheme: scheme),
                                ],
                              ],
                            ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Tooltip(
                          message: o.note ?? '',
                          child: Text(
                            o.note ?? '—',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: o.note == null ? muted : null,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        o.updatedAt == null
                            ? '—'
                            : formatShortDateTime(o.updatedAt!),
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
                                  tooltip: 'Edit',
                                  onPressed: () => _edit(o),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  onPressed: () => _delete(o),
                                  color: scheme.error,
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                  ),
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
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Expired',
        style: TextStyle(
          fontSize: AppDimens.fontCaption,
          fontWeight: FontWeight.w700,
          color: scheme.onErrorContainer,
        ),
      ),
    );
  }
}
