import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import 'app_check_rules.dart';

const bool _enabled = bool.fromEnvironment('APP_CHECK');
const String _siteKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');

/// Proves to Firebase that calls come from the real FixIt Pro app.
///
/// Does nothing unless the app was started with `--dart-define=APP_CHECK=true`
/// against the real project (never on the emulators). Debug builds use the
/// debug provider; release builds use Play Integrity (Android), App Attest
/// (iOS) and reCAPTCHA v3 (web). See docs/SECURITY.md and README_PHASE15B.md.
Future<void> activateAppCheck({required bool usingEmulators}) async {
  if (!appCheckShouldRun(enabled: _enabled, usingEmulators: usingEmulators)) {
    return;
  }
  final problem = appCheckProblem(enabled: _enabled, isWeb: kIsWeb, siteKey: _siteKey);
  if (problem != null) throw StateError(problem);

  // Parameter and class names follow firebase_app_check 0.4.x/0.5.x
  // (providerWeb / providerAndroid / providerApple).
  await FirebaseAppCheck.instance.activate(
    providerWeb: ReCaptchaV3Provider(_siteKey),
    providerAndroid: kReleaseMode
        ? const AndroidPlayIntegrityProvider()
        : const AndroidDebugProvider(),
    providerApple: kReleaseMode
        ? const AppleAppAttestProvider()
        : const AppleDebugProvider(),
  );
}
