import 'package:envied/envied.dart';
import 'package:zonixweb/core/config/app_environment.dart';

part 'supabase_options.g.dart';

/// Supabase project connection details, used for image storage.
///
/// Prod values come from the .env file (see .env.example), compiled into the
/// app at build time by envied — after changing .env, regenerate with:
///
///   dart run build_runner build
///
/// Dev and QA values come from --dart-define-from-file=.env.dev / .env.qa.
///
/// The values are compiled into the app rather than shipped as a
/// downloadable asset. That is tidiness, not secrecy: anything in client
/// code can be extracted. The anon key is public by design — same as the
/// Firebase web config in firebase_options.dart — and access is governed by
/// row-level security policies on the Supabase side. Never put a secret
/// (e.g. the service_role key) here.
class SupabaseOptions {
  static String get url => AppEnvironment.current.isProd
      ? _ProdSupabaseOptions.url
      : _requireDefined('SUPABASE_URL', _definedUrl);
  static String get anonKey => AppEnvironment.current.isProd
      ? _ProdSupabaseOptions.anonKey
      : _requireDefined('SUPABASE_ANON_KEY', _definedAnonKey);

  static const String _definedUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _definedAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  static String _requireDefined(String key, String value) {
    if (value.isEmpty) {
      throw StateError(
        'Missing $key for ${AppEnvironment.current.name}. Run with '
        '--dart-define-from-file=.env.${AppEnvironment.current.name}.',
      );
    }
    return value;
  }
}

@Envied(path: '.env', requireEnvFile: true, name: 'ProdSupabaseOptions')
abstract class ProdSupabaseOptions {
  @EnviedField(varName: 'SUPABASE_URL', obfuscate: true)
  static final String url = _ProdSupabaseOptions.url;

  @EnviedField(varName: 'SUPABASE_ANON_KEY', obfuscate: true)
  static final String anonKey = _ProdSupabaseOptions.anonKey;
}
