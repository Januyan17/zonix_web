import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zonixweb/app/zonix_admin_app.dart';
import 'package:zonixweb/core/config/app_environment.dart';
import 'package:zonixweb/core/config/supabase_options.dart';
import 'package:zonixweb/core/services/supabase_access_token.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load();
  await Firebase.initializeApp(options: AppEnvironment.current.firebaseOptions);
  await _activateAppCheck();

  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    webPersistentTabManager: WebPersistentMultipleTabManager(),
  );
  await Supabase.initialize(
    url: SupabaseOptions.url,
    publishableKey: SupabaseOptions.anonKey,
    // Admins sign in with Firebase; Supabase recognises them through
    // Third-Party Auth. Null (signed out, or no role claim yet) means anon.
    accessToken: SupabaseAccessToken.get,
  );
  runApp(const ZonixAdminApp());
}

const _appCheckDebugToken = String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');

Future<void> _activateAppCheck() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    debugPrint('[AppCheck] skipped (not Android)');
    return;
  }
  try {
    final useDebug = kDebugMode || _appCheckDebugToken.isNotEmpty;
    final appCheck = FirebaseAppCheck.instance;
    await appCheck.activate(
      providerAndroid: useDebug
          ? AndroidDebugProvider(
              debugToken: _appCheckDebugToken.isEmpty
                  ? null
                  : _appCheckDebugToken,
            )
          : const AndroidPlayIntegrityProvider(),
    );
    await appCheck.setTokenAutoRefreshEnabled(true);
    debugPrint(
      useDebug
          ? '[AppCheck] activated (debug provider)'
          : '[AppCheck] activated (play integrity)',
    );
  } catch (e, st) {
    debugPrint('[AppCheck] activation failed: $e\n$st');
  }
}
