enum SupportSender {
  owner('owner'),
  admin('admin');

  const SupportSender(this.value);
  final String value;

  static SupportSender? parse(Object? raw) {
    for (final s in values) {
      if (s.value == raw) return s;
    }
    return null;
  }
}

DateTime? parseSupportDate(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toLocal();
}

String? _text(Object? raw) {
  if (raw is! String) return null;
  final t = raw.trim();
  return t.isEmpty ? null : t;
}

class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.ownerUid,
    required this.sender,
    required this.body,
    required this.createdAt,
    this.shopId,
    this.shopName,
    this.ownerName,
    this.platform,
    this.appVersion,
    this.adminUid,
    this.editedAt,
    this.deletedAt,
    this.adminReadAt,
    this.imagePath,
    this.hasImage = false,
    this.deletedBy,
  });

  static const bodyMaxLength = 1000;

  final String id;
  final String ownerUid;
  final SupportSender sender;
  final String? body;
  final DateTime createdAt;
  final String? shopId;
  final String? shopName;
  final String? ownerName;
  final String? platform;
  final String? appVersion;
  final String? adminUid;
  final DateTime? editedAt;
  final DateTime? deletedAt;
  final DateTime? adminReadAt;
  final String? imagePath;
  final bool hasImage;
  final SupportSender? deletedBy;

  bool get isOwner => sender == SupportSender.owner;
  bool get isAdmin => sender == SupportSender.admin;
  bool get isDeleted =>
      deletedAt != null || (body == null && imagePath == null);
  bool get showsImage => !isDeleted && imagePath != null;
  bool get hasContent => body != null || imagePath != null;
  bool get isSoftDeleted => deletedAt != null;
  String? get note {
    final b = body?.trim();
    return b == null || b.isEmpty ? null : b;
  }

  bool get isEdited => editedAt != null && !isDeleted;
  bool get isUnread => isOwner && adminReadAt == null;

  static SupportMessage? tryFromMap(Map<String, dynamic> map) {
    final id = map['id'];
    final ownerUid = map['owner_uid'];
    final sender = SupportSender.parse(map['sender']);
    final createdAt = parseSupportDate(map['created_at']);
    if (id is! String || ownerUid is! String || sender == null) return null;
    if (createdAt == null) return null;
    return SupportMessage(
      id: id,
      ownerUid: ownerUid,
      sender: sender,
      body: map['body'] as String?,
      createdAt: createdAt,
      shopId: _text(map['shop_id']),
      shopName: _text(map['shop_name']),
      ownerName: _text(map['owner_name']),
      platform: _text(map['platform']),
      appVersion: _text(map['app_version']),
      adminUid: _text(map['admin_uid']),
      editedAt: parseSupportDate(map['edited_at']),
      deletedAt: parseSupportDate(map['deleted_at']),
      adminReadAt: parseSupportDate(map['admin_read_at']),
      imagePath: _text(map['image_path']),
      hasImage: map['has_image'] == true || _text(map['image_path']) != null,
      deletedBy: SupportSender.parse(map['deleted_by']),
    );
  }

  SupportMessage markedRead(DateTime at) => SupportMessage(
    id: id,
    ownerUid: ownerUid,
    sender: sender,
    body: body,
    createdAt: createdAt,
    shopId: shopId,
    shopName: shopName,
    ownerName: ownerName,
    platform: platform,
    appVersion: appVersion,
    adminUid: adminUid,
    editedAt: editedAt,
    deletedAt: deletedAt,
    adminReadAt: adminReadAt ?? at,
    imagePath: imagePath,
    hasImage: hasImage,
    deletedBy: deletedBy,
  );
}
