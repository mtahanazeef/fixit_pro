// Decisions about App Check that need no Firebase, so they can be tested.

/// App Check only runs when it was asked for (`--dart-define=APP_CHECK=true`)
/// and the app talks to the real project. The emulators never check it.
bool appCheckShouldRun({required bool enabled, required bool usingEmulators}) =>
    enabled && !usingEmulators;

/// A message when App Check is on but cannot work, otherwise null.
String? appCheckProblem({
  required bool enabled,
  required bool isWeb,
  required String siteKey,
}) {
  if (!enabled) return null;
  if (isWeb && siteKey.trim().isEmpty) {
    return 'App Check is on for the web app but RECAPTCHA_SITE_KEY is empty. '
        'Add --dart-define=RECAPTCHA_SITE_KEY=<your reCAPTCHA v3 site key>.';
  }
  return null;
}
