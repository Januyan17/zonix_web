import 'package:zonixweb/features/support/models/support_message.dart';

int? _intOrNull(Object? raw) => switch (raw) {
  int v => v,
  num v => v.toInt(),
  String v => int.tryParse(v),
  _ => null,
};

String? _textOrNull(Object? raw) {
  if (raw is! String) return null;
  final t = raw.trim();
  return t.isEmpty ? null : t;
}

class SupportSettings {
  const SupportSettings({
    required this.messageLimit,
    required this.imageLimit,
    this.editLimit = 4,
    this.deleteLimit = 2,
    this.deletedRetentionDays = 90,
    this.updatedAt,
    this.updatedBy,
  });

  static const minLimit = 0;
  static const maxLimit = 100;
  static const minRetentionDays = 1;
  static const maxRetentionDays = 3650;

  final int messageLimit;
  final int imageLimit;
  final int editLimit;
  final int deleteLimit;
  final int deletedRetentionDays;
  final DateTime? updatedAt;
  final String? updatedBy;

  factory SupportSettings.fromMap(Map<String, dynamic> map) => SupportSettings(
    messageLimit: _intOrNull(map['message_limit']) ?? 0,
    imageLimit: _intOrNull(map['image_limit']) ?? 0,
    editLimit: _intOrNull(map['edit_limit']) ?? 4,
    deleteLimit: _intOrNull(map['delete_limit']) ?? 2,
    deletedRetentionDays: _intOrNull(map['deleted_retention_days']) ?? 90,
    updatedAt: parseSupportDate(map['updated_at']),
    updatedBy: _textOrNull(map['updated_by']),
  );
}

class SupportLimitOverride {
  const SupportLimitOverride({
    required this.ownerUid,
    this.messageLimit,
    this.imageLimit,
    this.editLimit,
    this.deleteLimit,
    this.expiresAt,
    this.note,
    this.updatedAt,
    this.updatedBy,
  });

  static const noteMaxLength = 300;

  final String ownerUid;
  final int? messageLimit;
  final int? imageLimit;
  final int? editLimit;
  final int? deleteLimit;
  final DateTime? expiresAt;
  final String? note;
  final DateTime? updatedAt;
  final String? updatedBy;

  bool isExpiredAt(DateTime now) {
    final e = expiresAt;
    return e != null && !e.isAfter(now);
  }

  bool get isExpired => isExpiredAt(DateTime.now());

  static SupportLimitOverride? tryFromMap(Map<String, dynamic> map) {
    final ownerUid = _textOrNull(map['owner_uid']);
    if (ownerUid == null) return null;
    return SupportLimitOverride(
      ownerUid: ownerUid,
      messageLimit: _intOrNull(map['message_limit']),
      imageLimit: _intOrNull(map['image_limit']),
      editLimit: _intOrNull(map['edit_limit']),
      deleteLimit: _intOrNull(map['delete_limit']),
      expiresAt: parseSupportDate(map['expires_at']),
      note: _textOrNull(map['note']),
      updatedAt: parseSupportDate(map['updated_at']),
      updatedBy: _textOrNull(map['updated_by']),
    );
  }
}

class SupportEffectiveLimits {
  const SupportEffectiveLimits({
    required this.messageLimit,
    required this.imageLimit,
    required this.windowHours,
    required this.hasOverride,
    this.overrideExpiresAt,
    this.editLimit = 4,
    this.deleteLimit = 2,
    this.blocked = false,
    this.blockedReason,
    this.blockedUntil,
  });

  final int messageLimit;
  final int imageLimit;
  final int windowHours;
  final bool hasOverride;
  final DateTime? overrideExpiresAt;
  final int editLimit;
  final int deleteLimit;
  final bool blocked;
  final String? blockedReason;
  final DateTime? blockedUntil;

  static SupportEffectiveLimits fromJson(Object? raw) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return SupportEffectiveLimits(
      messageLimit: _intOrNull(map['message_limit']) ?? 0,
      imageLimit: _intOrNull(map['image_limit']) ?? 0,
      windowHours: _intOrNull(map['window_hours']) ?? 24,
      hasOverride: map['has_override'] == true,
      overrideExpiresAt: parseSupportDate(map['override_expires_at']),
      editLimit: _intOrNull(map['edit_limit']) ?? 4,
      deleteLimit: _intOrNull(map['delete_limit']) ?? 2,
      blocked: map['blocked'] == true,
      blockedReason: _textOrNull(map['blocked_reason']),
      blockedUntil: parseSupportDate(map['blocked_until']),
    );
  }
}

class SupportUsage {
  const SupportUsage({required this.messages, required this.photos});

  final int messages;
  final int photos;

  static SupportUsage from(
    Iterable<SupportMessage> all, {
    int windowHours = 24,
    DateTime? now,
  }) {
    final cutoff = (now ?? DateTime.now()).subtract(
      Duration(hours: windowHours),
    );
    var messages = 0;
    var photos = 0;
    for (final m in all) {
      if (!m.isOwner || !m.createdAt.isAfter(cutoff)) continue;
      if (m.hasImage) {
        photos++;
      } else {
        messages++;
      }
    }
    return SupportUsage(messages: messages, photos: photos);
  }
}

class SupportOverrideDraft {
  const SupportOverrideDraft({
    required this.messageLimit,
    required this.imageLimit,
    required this.expiresAt,
    required this.note,
    this.editLimit,
    this.deleteLimit,
  });

  final int? messageLimit;
  final int? imageLimit;
  final int? editLimit;
  final int? deleteLimit;
  final DateTime? expiresAt;
  final String? note;
}

class SupportBlock {
  const SupportBlock({
    required this.ownerUid,
    this.reason,
    this.blockedUntil,
    this.createdAt,
    this.updatedAt,
    this.updatedBy,
  });

  static const reasonMaxLength = 300;

  final String ownerUid;
  final String? reason;
  final DateTime? blockedUntil;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? updatedBy;

  bool isActiveAt(DateTime now) {
    final until = blockedUntil;
    return until == null || until.isAfter(now);
  }

  bool get isActive => isActiveAt(DateTime.now());

  static SupportBlock? tryFromMap(Map<String, dynamic> map) {
    final ownerUid = _textOrNull(map['owner_uid']);
    if (ownerUid == null) return null;
    return SupportBlock(
      ownerUid: ownerUid,
      reason: _textOrNull(map['reason']),
      blockedUntil: parseSupportDate(map['blocked_until']),
      createdAt: parseSupportDate(map['created_at']),
      updatedAt: parseSupportDate(map['updated_at']),
      updatedBy: _textOrNull(map['updated_by']),
    );
  }
}

class SupportBlockDraft {
  const SupportBlockDraft({required this.reason, required this.blockedUntil});

  final String? reason;
  final DateTime? blockedUntil;
}

enum SupportActionKind {
  edit('edit', 'Edited'),
  delete('delete', 'Deleted');

  const SupportActionKind(this.value, this.label);
  final String value;
  final String label;

  static SupportActionKind? parse(Object? raw) {
    for (final k in values) {
      if (k.value == raw) return k;
    }
    return null;
  }
}

class SupportMessageAction {
  const SupportMessageAction({
    required this.id,
    required this.ownerUid,
    required this.action,
    required this.createdAt,
    this.messageId,
  });

  final String id;
  final String ownerUid;
  final String? messageId;
  final SupportActionKind action;
  final DateTime createdAt;

  static SupportMessageAction? tryFromMap(Map<String, dynamic> map) {
    final id = map['id'];
    final ownerUid = _textOrNull(map['owner_uid']);
    final action = SupportActionKind.parse(map['action']);
    final createdAt = parseSupportDate(map['created_at']);
    if (id == null || ownerUid == null || action == null || createdAt == null) {
      return null;
    }
    return SupportMessageAction(
      id: '$id',
      ownerUid: ownerUid,
      messageId: map['message_id'] == null ? null : '${map['message_id']}',
      action: action,
      createdAt: createdAt,
    );
  }
}

class SupportActionUsage {
  const SupportActionUsage({required this.edits, required this.deletes});

  final int edits;
  final int deletes;

  static SupportActionUsage from(
    Iterable<SupportMessageAction> actions, {
    int windowHours = 24,
    DateTime? now,
  }) {
    final cutoff = (now ?? DateTime.now()).subtract(
      Duration(hours: windowHours),
    );
    var edits = 0;
    var deletes = 0;
    for (final a in actions) {
      if (!a.createdAt.isAfter(cutoff)) continue;
      if (a.action == SupportActionKind.edit) {
        edits++;
      } else {
        deletes++;
      }
    }
    return SupportActionUsage(edits: edits, deletes: deletes);
  }
}

class SupportOrphanImage {
  const SupportOrphanImage({required this.name, this.createdAt, this.size});

  final String name;
  final DateTime? createdAt;
  final int? size;

  static SupportOrphanImage? tryFromMap(Map<String, dynamic> map) {
    final name = _textOrNull(map['name']);
    if (name == null) return null;
    return SupportOrphanImage(
      name: name,
      createdAt: parseSupportDate(map['created_at']),
      size: _intOrNull(map['size']),
    );
  }
}

String formatSupportBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unit]}';
}
