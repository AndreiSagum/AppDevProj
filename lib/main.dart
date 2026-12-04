import 'package:flutter/material.dart';

import 'app.dart';
import 'config.dart';
import 'data/backend.dart';
import 'data/repository.dart';
import 'data/supabase_backend.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Backend backend = supabaseKey.isEmpty
      ? MemoryBackend() // no key configured: run on throw-away in-memory data
      : SupabaseBackend(url: supabaseUrl, key: supabaseKey);
  final repo = Repository(backend);
  // First run on an empty database: load the sample data. If the database can't be reached,
  // the app still opens and shows the error with a Retry button.
  try {
    await repo.seedIfEmpty();
  } on RepoException catch (e) {
    debugPrint('Could not load sample data: $e');
  }
  runApp(SchedulingApp(repo: repo));
}
