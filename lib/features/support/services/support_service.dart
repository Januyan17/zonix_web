import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:zonixweb/features/contact_zonix/services/live_feed.dart';
import 'package:zonixweb/features/support/models/support_conversation.dart';
import 'package:zonixweb/features/support/models/support_limits.dart';
import 'package:zonixweb/features/support/models/support_message.dart';

class SupportService {
  SupportService({SupabaseClient? client, FirebaseAuth? auth})
    : _client = client ?? Supabase.instance.client,
      _auth = auth ?? FirebaseAuth.instance;

  final SupabaseClient _client;
  final FirebaseAuth _auth;

  static const _messages = 'support_messages';
  static const _conversations = 'support_conversations';
  static const _settings = 'support_settings';
  static const _overrides = 'support_limit_overrides';
  static const _blocks = 'support_blocks';
  static const _actions = 'support_message_actions';
  static const imageBucket = 'support-images';

  static int _channelSeq = 0;
  static String _channelName(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_channelSeq++}';

  String? get _uid => _auth.currentUser?.uid;
  String get _nowIso => DateTime.now().toUtc().toIso8601String();

  Future<List<SupportConversation>> fetchConversations() async {
    final rows = await _client
        .from(_conversations)
        .select()
        .order('last_message_at', ascending: false);
    return [for (final row in rows) ?SupportConversation.tryFromMap(row)];
  }

  Stream<List<SupportConversation>> watchConversations() {
    late final StreamController<List<SupportConversation>> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;

    Future<void> load() async {
      try {
        final list = await fetchConversations();
        if (!closed) controller.add(list);
      } catch (e) {
        if (!closed) controller.addError(e);
      }
    }

    void scheduleLoad() {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 300), load);
    }

    controller = StreamController<List<SupportConversation>>(
      onListen: () {
        unawaited(load());
        channel = _client
            .channel(_channelName('support-inbox'))
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: _messages,
              callback: (_) => scheduleLoad(),
            )
            .subscribe((status, error) {
              if (closed) return;
              if (status == RealtimeSubscribeStatus.subscribed) {
                scheduleLoad();
              } else if (status == RealtimeSubscribeStatus.channelError ||
                  status == RealtimeSubscribeStatus.timedOut) {
                controller.addError(
                  error ?? StateError('Live updates were interrupted.'),
                );
              }
            });
      },
      onCancel: () async {
        closed = true;
        debounce?.cancel();
        final c = channel;
        channel = null;
        if (c != null) await _client.removeChannel(c);
      },
    );
    return controller.stream;
  }

  Future<List<SupportMessage>> fetchMessages(String ownerUid) async {
    final rows = await _client
        .from(_messages)
        .select()
        .eq('owner_uid', ownerUid)
        .order('created_at', ascending: true);
    return [for (final row in rows) ?SupportMessage.tryFromMap(row)];
  }

  RealtimeChannel subscribeToConversation(
    String ownerUid, {
    required void Function(PostgresChangePayload payload) onChange,
    required void Function(RealtimeSubscribeStatus status, Object? error)
    onStatus,
  }) {
    final filter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'owner_uid',
      value: ownerUid,
    );
    return _client
        .channel(_channelName('support-thread'))
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: _messages,
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: _messages,
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: _messages,
          callback: onChange,
        )
        .subscribe(onStatus);
  }

  Future<void> removeChannel(RealtimeChannel channel) =>
      _client.removeChannel(channel);

  Future<SupportMessage> sendReply(String ownerUid, String body) async {
    final row = await _client
        .from(_messages)
        .insert({'owner_uid': ownerUid, 'sender': 'admin', 'body': body})
        .select()
        .single();
    return _parseOrThrow(row);
  }

  Future<SupportMessage> editReply(String id, String body) =>
      _update(id, {'body': body});

  Future<SupportMessage> softDeleteReply(String id) =>
      _update(id, {'deleted_at': _nowIso});

  Future<void> removePermanently(SupportMessage message) async {
    final path = message.imagePath;
    if (path != null) {
      await _client.storage.from(imageBucket).remove([path]);
      SupportImageUrls.instance.forget(path);
    }
    final rows = await _client
        .from(_messages)
        .delete()
        .eq('id', message.id)
        .select('id');
    if (rows.isEmpty) {
      throw StateError(
        'Nothing was removed. Supabase may not recognise this admin.',
      );
    }
  }

  Future<int> deleteConversation(String ownerUid) async {
    final imageRows = await _client
        .from(_messages)
        .select('image_path')
        .eq('owner_uid', ownerUid)
        .not('image_path', 'is', null);
    final paths = <String>{
      for (final r in imageRows)
        if (r['image_path'] is String && (r['image_path'] as String).isNotEmpty)
          r['image_path'] as String,
    };
    try {
      final listed = await _client.storage
          .from(imageBucket)
          .list(
            path: ownerUid,
            searchOptions: const SearchOptions(limit: 1000),
          );
      for (final f in listed) {
        if (f.id != null) paths.add('$ownerUid/${f.name}');
      }
    } catch (_) {}
    if (paths.isNotEmpty) {
      await _client.storage.from(imageBucket).remove(paths.toList());
      paths.forEach(SupportImageUrls.instance.forget);
    }
    final rows = await _client
        .from(_messages)
        .delete()
        .eq('owner_uid', ownerUid)
        .select('id');
    if (rows.isEmpty) {
      throw StateError(
        'Nothing was deleted. Supabase may not recognise this admin.',
      );
    }
    return rows.length;
  }

  Future<int> markRead(String ownerUid) async {
    final result = await _client.rpc(
      'support_mark_read',
      params: {'p_owner_uid': ownerUid},
    );
    return result is num ? result.toInt() : 0;
  }

  Future<SupportSettings> fetchSettings() async {
    final row = await _client.from(_settings).select().eq('id', 1).single();
    return SupportSettings.fromMap(row);
  }

  Future<SupportSettings> updateSettings({
    required int messageLimit,
    required int imageLimit,
    required int editLimit,
    required int deleteLimit,
  }) async {
    final row = await _client
        .from(_settings)
        .update({
          'message_limit': messageLimit,
          'image_limit': imageLimit,
          'edit_limit': editLimit,
          'delete_limit': deleteLimit,
          'updated_at': _nowIso,
          'updated_by': ?_uid,
        })
        .eq('id', 1)
        .select()
        .single();
    supportLimitsChanged.value++;
    return SupportSettings.fromMap(row);
  }

  Future<SupportSettings> updateRetention(int days) async {
    final row = await _client
        .from(_settings)
        .update({
          'deleted_retention_days': days,
          'updated_at': _nowIso,
          'updated_by': ?_uid,
        })
        .eq('id', 1)
        .select()
        .single();
    supportLimitsChanged.value++;
    return SupportSettings.fromMap(row);
  }

  Future<({int removed, List<Object> errors})> purgeMessages(
    Iterable<SupportMessage> messages,
  ) async {
    var removed = 0;
    final errors = <Object>[];
    for (final m in messages) {
      try {
        await removePermanently(m);
        removed++;
      } catch (e) {
        errors.add(e);
      }
    }
    return (removed: removed, errors: errors);
  }

  Future<List<SupportOrphanImage>> fetchOrphanImages() async {
    final result = await _client.rpc('support_orphan_images');
    if (result is! List) return const [];
    return [
      for (final row in result)
        if (row is Map) ?SupportOrphanImage.tryFromMap(Map.from(row)),
    ];
  }

  Future<int> deleteStorageFiles(List<String> names) async {
    var removed = 0;
    for (var i = 0; i < names.length; i += 100) {
      final batch = names.sublist(i, math.min(i + 100, names.length));
      await _client.storage.from(imageBucket).remove(batch);
      batch.forEach(SupportImageUrls.instance.forget);
      removed += batch.length;
    }
    return removed;
  }

  Future<SupportEffectiveLimits> limitsFor(String ownerUid) async {
    final result = await _client.rpc(
      'support_admin_limits_for',
      params: {'p_owner_uid': ownerUid},
    );
    return SupportEffectiveLimits.fromJson(result);
  }

  Future<List<SupportLimitOverride>> fetchOverrides() async {
    final rows = await _client
        .from(_overrides)
        .select()
        .order('updated_at', ascending: false);
    return [for (final row in rows) ?SupportLimitOverride.tryFromMap(row)];
  }

  Future<SupportLimitOverride?> fetchOverride(String ownerUid) async {
    final row = await _client
        .from(_overrides)
        .select()
        .eq('owner_uid', ownerUid)
        .maybeSingle();
    return row == null ? null : SupportLimitOverride.tryFromMap(row);
  }

  Future<SupportLimitOverride> saveOverride(
    String ownerUid,
    SupportOverrideDraft draft,
  ) async {
    final row = await _client
        .from(_overrides)
        .upsert({
          'owner_uid': ownerUid,
          'message_limit': draft.messageLimit,
          'image_limit': draft.imageLimit,
          'edit_limit': draft.editLimit,
          'delete_limit': draft.deleteLimit,
          'expires_at': draft.expiresAt?.toUtc().toIso8601String(),
          'note': draft.note,
          'updated_at': _nowIso,
          'updated_by': ?_uid,
        }, onConflict: 'owner_uid')
        .select()
        .single();
    supportLimitsChanged.value++;
    final saved = SupportLimitOverride.tryFromMap(row);
    if (saved == null) throw StateError('Unexpected reply from Supabase.');
    return saved;
  }

  Future<void> deleteOverride(String ownerUid) async {
    final rows = await _client
        .from(_overrides)
        .delete()
        .eq('owner_uid', ownerUid)
        .select('owner_uid');
    supportLimitsChanged.value++;
    if (rows.isEmpty) {
      throw StateError(
        'Nothing was removed. The override may already be gone, or Supabase '
        'may not recognise this admin.',
      );
    }
  }

  Future<List<SupportMessageAction>> fetchActions(
    String ownerUid, {
    int limit = 200,
  }) async {
    final rows = await _client
        .from(_actions)
        .select()
        .eq('owner_uid', ownerUid)
        .order('created_at', ascending: false)
        .limit(limit);
    return [for (final row in rows) ?SupportMessageAction.tryFromMap(row)];
  }

  Future<List<SupportBlock>> fetchBlocks() async {
    final rows = await _client
        .from(_blocks)
        .select()
        .order('updated_at', ascending: false);
    return [for (final row in rows) ?SupportBlock.tryFromMap(row)];
  }

  Future<SupportBlock> saveBlock(
    String ownerUid,
    SupportBlockDraft draft,
  ) async {
    final row = await _client
        .from(_blocks)
        .upsert({
          'owner_uid': ownerUid,
          'reason': draft.reason,
          'blocked_until': draft.blockedUntil?.toUtc().toIso8601String(),
        }, onConflict: 'owner_uid')
        .select()
        .single();
    final saved = SupportBlock.tryFromMap(row);
    if (saved == null) throw StateError('Unexpected reply from Supabase.');
    SupportBlocksStore.instance.put(saved);
    supportLimitsChanged.value++;
    return saved;
  }

  Future<void> unblock(String ownerUid) async {
    final rows = await _client
        .from(_blocks)
        .delete()
        .eq('owner_uid', ownerUid)
        .select('owner_uid');
    SupportBlocksStore.instance.drop([ownerUid]);
    supportLimitsChanged.value++;
    if (rows.isEmpty) {
      throw StateError(
        'Nothing was removed. The block may already be gone, or Supabase may '
        'not recognise this admin.',
      );
    }
  }

  Future<int> removeExpiredBlocks() async {
    final rows = await _client
        .from(_blocks)
        .delete()
        .lt('blocked_until', _nowIso)
        .select('owner_uid');
    SupportBlocksStore.instance.drop([
      for (final r in rows)
        if (r['owner_uid'] is String) r['owner_uid'] as String,
    ]);
    supportLimitsChanged.value++;
    return rows.length;
  }

  Future<String> downloadUrl(String path) {
    final name = path.split('/').last;
    return _client.storage
        .from(imageBucket)
        .createSignedUrl(
          path,
          SupportImageUrls.lifetimeSeconds,
          download: DownloadBehavior.named(name),
        );
  }

  Future<SupportMessage> _update(String id, Map<String, dynamic> values) async {
    final row = await _client
        .from(_messages)
        .update(values)
        .eq('id', id)
        .select()
        .single();
    return _parseOrThrow(row);
  }

  static SupportMessage _parseOrThrow(Map<String, dynamic> row) {
    final message = SupportMessage.tryFromMap(row);
    if (message == null) throw StateError('Unexpected reply from Supabase.');
    return message;
  }
}

class SupportImageUrls {
  SupportImageUrls._();

  static final instance = SupportImageUrls._();

  static const lifetimeSeconds = 3600;
  static const _refreshMargin = Duration(minutes: 5);
  static const _thumbTransform = TransformOptions(
    width: 480,
    height: 480,
    resize: ResizeMode.contain,
    quality: 70,
  );

  final _cache = <String, ({String url, DateTime expiresAt})>{};
  final _pending = <String, Future<String>>{};
  bool _thumbsUnavailable = false;

  bool get thumbsAvailable => !_thumbsUnavailable;

  void markThumbsUnavailable() {
    if (_thumbsUnavailable) return;
    _thumbsUnavailable = true;
    debugPrint(
      '[Support] resized thumbnails are unavailable; showing original photos',
    );
  }

  static String _key(String path, bool thumb) => thumb ? 'thumb:$path' : path;

  StorageFileApi _bucket(SupabaseClient? client) =>
      (client ?? Supabase.instance.client).storage.from(
        SupportService.imageBucket,
      );

  void _store(String key, String url) {
    _cache[key] = (
      url: url,
      expiresAt: DateTime.now().add(const Duration(seconds: lifetimeSeconds)),
    );
  }

  String? cached(String path, {bool thumb = false}) {
    if (thumb && _thumbsUnavailable) thumb = false;
    final hit = _cache[_key(path, thumb)];
    if (hit == null) return null;
    if (hit.expiresAt.difference(DateTime.now()) <= _refreshMargin) return null;
    return hit.url;
  }

  Future<String> urlFor(
    String path, {
    bool thumb = false,
    SupabaseClient? client,
  }) {
    if (thumb && _thumbsUnavailable) thumb = false;
    final key = _key(path, thumb);
    final hit = cached(path, thumb: thumb);
    if (hit != null) return SynchronousFuture(hit);
    final inFlight = _pending[key];
    if (inFlight != null) return inFlight;
    final bucket = _bucket(client);
    final future =
        (thumb
                ? bucket.createSignedUrl(
                    path,
                    lifetimeSeconds,
                    transform: _thumbTransform,
                  )
                : bucket.createSignedUrl(path, lifetimeSeconds))
            .timeout(const Duration(seconds: 20))
            .then((url) {
              _store(key, url);
              return url;
            })
            .catchError((Object e, StackTrace st) {
              debugPrint('[Support] could not sign photo URL for $path: $e');
              Error.throwWithStackTrace(e, st);
            })
            .whenComplete(() => _pending.remove(key));
    _pending[key] = future;
    return future;
  }

  Future<void> prefetch(
    Iterable<String> paths, {
    SupabaseClient? client,
  }) async {
    final missing = {
      for (final p in paths)
        if (cached(p) == null && !_pending.containsKey(p)) p,
    }.toList();
    if (missing.isEmpty) return;
    try {
      final results = await _bucket(
        client,
      ).createSignedUrlsResult(missing, lifetimeSeconds);
      for (final r in results) {
        if (r is SignedUrlSuccess) _store(r.path, r.signedUrl);
      }
    } catch (e) {
      debugPrint('[Support] could not sign photo URLs in bulk: $e');
    }
  }

  void forget(String path) {
    _cache.remove(path);
    _cache.remove(_key(path, true));
  }
}

NetworkImage supportImageProvider(String url) =>
    NetworkImage(url, webHtmlElementStrategy: WebHtmlElementStrategy.prefer);

final supportLimitsChanged = ValueNotifier<int>(0);

class SupportBlocksStore extends ChangeNotifier {
  SupportBlocksStore._();

  static final instance = SupportBlocksStore._();

  Map<String, SupportBlock>? _byOwner;
  Object? _error;
  bool _loading = false;
  Timer? _expiryTimer;

  bool get loaded => _byOwner != null;
  bool get loading => _loading;
  Object? get error => _error;
  List<SupportBlock> get all => _byOwner?.values.toList() ?? const [];

  SupportBlock? blockFor(String ownerUid) => _byOwner?[ownerUid];

  SupportBlock? activeFor(String ownerUid) {
    final b = _byOwner?[ownerUid];
    return b != null && b.isActive ? b : null;
  }

  @override
  void addListener(VoidCallback listener) {
    final first = !hasListeners;
    super.addListener(listener);
    if (first && !_loading) unawaited(refresh());
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    notifyListeners();
    try {
      final list = await SupportService().fetchBlocks();
      _byOwner = {for (final b in list) b.ownerUid: b};
      _error = null;
    } catch (e) {
      _error = e;
    } finally {
      _loading = false;
      _scheduleExpiry();
      notifyListeners();
    }
  }

  void put(SupportBlock block) {
    _byOwner = {...?_byOwner, block.ownerUid: block};
    _scheduleExpiry();
    notifyListeners();
  }

  void drop(Iterable<String> ownerUids) {
    final map = _byOwner;
    if (map == null) return;
    _byOwner = Map.of(map)..removeWhere((k, _) => ownerUids.contains(k));
    _scheduleExpiry();
    notifyListeners();
  }

  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    final now = DateTime.now();
    DateTime? next;
    for (final b in all) {
      final until = b.blockedUntil;
      if (until == null || !until.isAfter(now)) continue;
      if (next == null || until.isBefore(next)) next = until;
    }
    if (next == null) return;
    final wait = next.difference(now) + const Duration(seconds: 1);
    if (wait > const Duration(days: 1)) return;
    _expiryTimer = Timer(wait, () {
      notifyListeners();
      _scheduleExpiry();
    });
  }
}

final supportInboxFeed = LiveFeed<List<SupportConversation>>(
  () => SupportService().watchConversations(),
  fetch: () => SupportService().fetchConversations(),
);

int supportUnreadTotal() =>
    supportInboxFeed.value?.fold<int>(0, (sum, c) => sum + c.unreadCount) ?? 0;

void clearSupportUnreadLocally(String ownerUid) {
  final list = supportInboxFeed.value;
  if (list == null) return;
  if (!list.any((c) => c.ownerUid == ownerUid && c.unreadCount > 0)) return;
  supportInboxFeed.setLocal([
    for (final c in list) c.ownerUid == ownerUid ? c.withUnread(0) : c,
  ]);
}

void removeSupportConversationLocally(String ownerUid) {
  final list = supportInboxFeed.value;
  if (list == null) return;
  supportInboxFeed.setLocal(list.where((c) => c.ownerUid != ownerUid).toList());
}
