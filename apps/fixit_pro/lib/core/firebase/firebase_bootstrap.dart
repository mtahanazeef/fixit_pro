import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import 'app_check_setup.dart';

/// Region where FixIt Pro's Cloud Functions will run (closest to Pakistan).
/// Always call functions through [FirebaseBootstrap.functions] so the region
/// and emulator settings stay consistent.
const String kFunctionsRegion = 'asia-south1';

/// Starts Firebase for both entry points (mobile and admin).
///
/// In debug builds the app talks to the local Firebase Emulator Suite, so
/// development never touches real data. Pass
/// `--dart-define=USE_EMULATORS=false` to connect a debug build to the real
/// project instead. Release builds always use the real project.
abstract final class FirebaseBootstrap {
  static const bool useEmulators =
      kDebugMode && bool.fromEnvironment('USE_EMULATORS', defaultValue: true);

  static FirebaseFunctions get functions =>
      FirebaseFunctions.instanceFor(region: kFunctionsRegion);

  static Future<void> initialize() async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // Does nothing unless started with --dart-define=APP_CHECK=true.
    await activateAppCheck(usingEmulators: useEmulators);

    if (useEmulators) {
      await _connectToEmulators();
    }

    debugPrint(
      'FixIt Pro: Firebase ready – project='
      '${Firebase.app().options.projectId}, '
      'emulators=$useEmulators (host: ${useEmulators ? _emulatorHost : '-'})',
    );
  }

  /// Override with `--dart-define=EMULATOR_HOST=<address>` when needed.
  /// With a physical phone on USB, run `adb reverse` for each emulator port
  /// and pass EMULATOR_HOST=127.0.0.1 (see README_PHONE.md).
  static const String _hostOverride = String.fromEnvironment('EMULATOR_HOST');

  /// The Android emulator reaches your PC through the special address
  /// 10.0.2.2. Web and the iOS simulator use 127.0.0.1.
  static String get _emulatorHost {
    if (_hostOverride.isNotEmpty) return _hostOverride;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return '10.0.2.2';
    }
    return '127.0.0.1';
  }

  static Future<void> _connectToEmulators() async {
    final host = _emulatorHost;
    // Ports must match the "emulators" section of firebase.json.
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    await FirebaseStorage.instance.useStorageEmulator(host, 9199);
    functions.useFunctionsEmulator(host, 5001);
  }
}
