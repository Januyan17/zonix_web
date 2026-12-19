import 'package:zonixweb/features/support/models/support_message.dart';

class SupportConversation {
  const SupportConversation({
    required this.ownerUid,
    this.shopId,
    this.shopName,
    this.ownerName,
    this.appVersion,
    this.platform,
    this.lastSender,
    this.lastBody,
    this.lastMessageAt,
    this.unreadCount = 0,
    this.messageCount = 0,
    this.lastHasImage = false,
    this.lastDeleted = false,
  });

  final String ownerUid;
  final String? shopId;
  final String? shopName;
  final String? ownerName;
  final String? appVersion;
  final String? platform;
  final SupportSender? lastSender;
  final String? lastBody;
  final DateTime? lastMessageAt;
  final int unreadCount;
  final int messageCount;
  final bool lastHasImage;
  final bool lastDeleted;

  String get displayShopName => shopName ?? 'Unknown shop';
  String get displayOwnerName => ownerName ?? 'Unknown owner';

  bool get previewIsMuted =>
      lastDeleted ||
      (!lastHasImage && (lastBody == null || lastBody!.trim().isEmpty));

  String get preview {
    final note = lastBody?.replaceAll(RegExp(r'\s+'), ' ').trim();
    final hasNote = note != null && note.isNotEmpty;
    final String text;
    if (lastHasImage) {
      text = hasNote ? '📷 Photo · $note' : '📷 Photo';
    } else {
      text = hasNote ? note : 'Message deleted';
    }
    return lastSender == SupportSender.admin ? 'You: $text' : text;
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      shopName,
      ownerName,
      shopId,
    ].any((v) => v != null && v.toLowerCase().contains(q));
  }

  static String? _text(Object? raw) {
    if (raw is! String) return null;
    final t = raw.trim();
    return t.isEmpty ? null : t;
  }

  static int _int(Object? raw) => switch (raw) {
    int v => v,
    num v => v.toInt(),
    String v => int.tryParse(v) ?? 0,
    _ => 0,
  };

  static SupportConversation? tryFromMap(Map<String, dynamic> map) {
    final ownerUid = map['owner_uid'];
    if (ownerUid is! String || ownerUid.isEmpty) return null;
    return SupportConversation(
      ownerUid: ownerUid,
      shopId: _text(map['shop_id']),
      shopName: _text(map['shop_name']),
      ownerName: _text(map['owner_name']),
      appVersion: _text(map['app_version']),
      platform: _text(map['platform']),
      lastSender: SupportSender.parse(map['last_sender']),
      lastBody: map['last_body'] as String?,
      lastMessageAt: parseSupportDate(map['last_message_at']),
      unreadCount: _int(map['unread_count']),
      messageCount: _int(map['message_count']),
      lastHasImage: map['last_has_image'] == true,
      lastDeleted: map['last_deleted'] == true,
    );
  }

  SupportConversation withUnread(int count) => SupportConversation(
    ownerUid: ownerUid,
    shopId: shopId,
    shopName: shopName,
    ownerName: ownerName,
    appVersion: appVersion,
    platform: platform,
    lastSender: lastSender,
    lastBody: lastBody,
    lastMessageAt: lastMessageAt,
    unreadCount: count,
    messageCount: messageCount,
    lastHasImage: lastHasImage,
    lastDeleted: lastDeleted,
  );
}
