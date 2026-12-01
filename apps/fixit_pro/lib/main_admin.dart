import 'package:material_ui/material_ui.dart';

import 'admin/admin_app.dart';
import 'core/firebase/firebase_bootstrap.dart';

/// Entry point for the administrator dashboard (Web).
///
/// Run:   flutter run -t lib/main_admin.dart -d chrome
/// Build: flutter build web -t lib/main_admin.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();
  runApp(const AdminApp());
}
