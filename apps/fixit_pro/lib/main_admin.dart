import 'package:material_ui/material_ui.dart';

import 'admin/admin_app.dart';

/// Entry point for the administrator dashboard (Web).
///
/// Run:   flutter run -t lib/main_admin.dart -d chrome
/// Build: flutter build web -t lib/main_admin.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Phase 2: Firebase.initializeApp(...) goes here.
  runApp(const AdminApp());
}
