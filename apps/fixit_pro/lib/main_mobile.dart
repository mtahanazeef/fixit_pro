import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/firebase/firebase_bootstrap.dart';
import 'mobile/mobile_app.dart';

/// Entry point for the customer / provider app (Android, iOS).
///
/// Run:   flutter run -t lib/main_mobile.dart
/// Build: flutter build apk -t lib/main_mobile.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();
  runApp(const ProviderScope(child: MobileApp()));
}
