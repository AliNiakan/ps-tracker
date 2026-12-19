import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'services/supabase_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep decoded cover textures cached smoothly without unbounded memory growth.
  PaintingBinding.instance.imageCache.maximumSize = 260;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 96 * 1024 * 1024;
  await SupabaseService.instance.initialize();
  runApp(
    const ProviderScope(
      child: PsTrackerApp(),
    ),
  );
}
