import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'admin/admin_app.dart';
import 'core/firebase/firebase_bootstrap.dart';

/// Entry point for the admin dashboard (Flutter Web).
///
/// Run:   flutter run -d chrome -t lib/main_admin.dart
/// Build: flutter build web -t lib/main_admin.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();
  runApp(const ProviderScope(child: AdminApp()));
}
