import 'package:envied/envied.dart';

part 'supabase_options.g.dart';

/// Supabase project connection details, used for image storage. Read from
/// the .env file (see .env.example) at build time by envied — after changing
/// .env, regenerate with:
///
///   dart run build_runner build --delete-conflicting-outputs
///
/// The values are compiled (obfuscated) into the app rather than shipped as
/// a downloadable asset. That is tidiness, not secrecy: anything in client
/// code can be extracted. The anon key is public by design — same as the
/// Firebase web config in firebase_options.dart — and access is governed by
/// row-level security policies on the Supabase side. Never put a secret
/// (e.g. the service_role key) here.
@Envied(path: '.env', requireEnvFile: true)
abstract class SupabaseOptions {
  @EnviedField(varName: 'SUPABASE_URL', obfuscate: true)
  static final String url = _SupabaseOptions.url;

  @EnviedField(varName: 'SUPABASE_ANON_KEY', obfuscate: true)
  static final String anonKey = _SupabaseOptions.anonKey;
}
