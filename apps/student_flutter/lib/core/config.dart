/// Build-time configuration passed with `--dart-define-from-file=env/<flavor>.json`.
/// Only public values belong here (Supabase URL + anon key). The service-role
/// key must never be compiled into the app.
class AppConfig {
  const AppConfig({required this.supabaseUrl, required this.supabaseAnonKey});

  final String supabaseUrl;
  final String supabaseAnonKey;

  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _anon = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Returns the configuration or a list of human-readable problems.
  static (AppConfig?, List<String>) fromEnvironment() => validate(_url, _anon);

  static (AppConfig?, List<String>) validate(String url, String anon) {
    final problems = <String>[];
    if (url.isEmpty) problems.add('SUPABASE_URL is not set');
    if (url.isNotEmpty &&
        !url.startsWith('https://') &&
        !url.startsWith('http://10.0.2.2') &&
        !url.startsWith('http://127.0.0.1') &&
        !url.startsWith('http://localhost')) {
      problems.add('SUPABASE_URL must use https');
    }
    if (anon.isEmpty) problems.add('SUPABASE_ANON_KEY is not set');
    if (_looksLikeServiceRole(anon)) problems.add('SUPABASE_ANON_KEY looks like a service-role key; never ship it in the app');
    if (problems.isNotEmpty) return (null, problems);
    return (AppConfig(supabaseUrl: url, supabaseAnonKey: anon), problems);
  }

  static bool _looksLikeServiceRole(String key) {
    if (key.startsWith('sb_secret_')) return true;
    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      var p = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      while (p.length % 4 != 0) {
        p += '=';
      }
      return String.fromCharCodes(Uri.parse('data:;base64,$p').data!.contentAsBytes()).contains('service_role');
    } catch (_) {
      return false;
    }
  }
}
