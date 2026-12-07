import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:zonixweb/core/utils/error_utils.dart';

const _offlineMarkers = [
  'failed to fetch',
  'socketexception',
  'clientexception',
  'xmlhttprequest',
  'network is unreachable',
  'connection refused',
  'connection closed',
  'connection reset',
  'failed host lookup',
  'networkerror',
  'err_internet_disconnected',
];

bool isOfflineMessage(String? message) {
  if (message == null) return false;
  final m = message.toLowerCase();
  return _offlineMarkers.any(m.contains);
}

bool isOfflineError(Object error) => isOfflineMessage(describeError(error));

String friendlySupportError(Object error) {
  final raw = error is PostgrestException
      ? [error.message, error.details, error.hint].whereType<Object>().join(' ')
      : describeError(error);
  final m = raw.toLowerCase();
  if (m.contains('support_limit_reached')) {
    return 'The daily message limit has been reached. Try again later.';
  }
  if (m.contains('support_blocked')) {
    return 'This owner is blocked from contacting support.';
  }
  if (m.contains('support_message_deleted')) {
    return 'This message was already deleted, so it can no longer be edited.';
  }
  if (m.contains('support_not_allowed')) {
    return 'You can only edit or delete your own replies.';
  }
  if (error is PostgrestException && error.code == '23514') {
    return 'Supabase rejected these values. Limits must be between 0 and '
        '100, and notes and reasons at most 300 characters.';
  }
  if (error is PostgrestException && error.code == '22001') {
    return 'That text is too long.';
  }
  if (error is StorageException) {
    if (isOfflineMessage(error.message)) {
      return 'You appear to be offline. Check your connection and try again.';
    }
    return 'The photo could not be reached in storage (${error.message}).';
  }
  if (isOfflineMessage(raw)) {
    return 'You appear to be offline. Check your connection and try again.';
  }
  if (error is PostgrestException &&
      (error.code == '42501' || error.code == 'PGRST116')) {
    return 'Supabase did not accept this change. It may not recognise this '
        'admin, or the message no longer exists.';
  }
  return 'Something went wrong: ${describeError(error)}';
}
