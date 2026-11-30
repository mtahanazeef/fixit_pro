import 'package:material_ui/material_ui.dart';

import 'mobile/mobile_app.dart';

/// Entry point for the customer / provider app (Android, iOS).
///
/// Run:   flutter run -t lib/main_mobile.dart
/// Build: flutter build apk -t lib/main_mobile.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Phase 2: Firebase.initializeApp(...) goes here.
  runApp(const MobileApp());
}
