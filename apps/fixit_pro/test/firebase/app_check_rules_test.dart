import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/firebase/app_check_rules.dart';

void main() {
  group('appCheckShouldRun', () {
    test('only when asked for and talking to the real project', () {
      expect(appCheckShouldRun(enabled: true, usingEmulators: false), isTrue);
      expect(appCheckShouldRun(enabled: true, usingEmulators: true), isFalse);
      expect(appCheckShouldRun(enabled: false, usingEmulators: false), isFalse);
      expect(appCheckShouldRun(enabled: false, usingEmulators: true), isFalse);
    });
  });

  group('appCheckProblem', () {
    test('nothing to complain about when it is off', () {
      expect(appCheckProblem(enabled: false, isWeb: true, siteKey: ''), isNull);
    });

    test('web needs a reCAPTCHA site key', () {
      expect(appCheckProblem(enabled: true, isWeb: true, siteKey: ''), contains('RECAPTCHA_SITE_KEY'));
      expect(appCheckProblem(enabled: true, isWeb: true, siteKey: '   '), isNotNull);
      expect(appCheckProblem(enabled: true, isWeb: true, siteKey: 'abc'), isNull);
    });

    test('mobile does not need a site key', () {
      expect(appCheckProblem(enabled: true, isWeb: false, siteKey: ''), isNull);
    });
  });
}
