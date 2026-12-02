import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/auth_service.dart';
import 'core/config.dart';
import 'core/providers.dart';
import 'data/api/content_api.dart';
import 'data/api/supabase_exam_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (config, problems) = AppConfig.fromEnvironment();
  if (config == null) {
    runApp(ConfigErrorApp(problems: problems));
    return;
  }
  await Supabase.initialize(url: config.supabaseUrl, publishableKey: config.supabaseAnonKey);
  final client = Supabase.instance.client;
  runApp(
    ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(SupabaseAuthService(client)),
        examApiProvider.overrideWithValue(SupabaseExamApi(client)),
        contentApiProvider.overrideWithValue(SupabaseContentApi(client)),
      ],
      child: const StudentApp(),
    ),
  );
}
