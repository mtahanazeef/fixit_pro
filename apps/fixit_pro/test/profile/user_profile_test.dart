import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/profile_errors.dart';
import 'package:fixit_pro/core/profile/text_normalizers.dart';
import 'package:fixit_pro/core/profile/user_profile.dart';
import 'package:firebase_core/firebase_core.dart';

void main() {
  group('UserProfile.fromMap', () {
    test('reads every field', () {
      final profile = UserProfile.fromMap({
        'uid': 'u1',
        'fullName': 'Ali Khan',
        'email': 'ali@example.com',
        'phone': '03001234567',
        'role': 'provider',
        'profileImage': 'https://example.com/a.jpg',
        'isActive': false,
      });
      expect(profile.uid, 'u1');
      expect(profile.fullName, 'Ali Khan');
      expect(profile.email, 'ali@example.com');
      expect(profile.phone, '03001234567');
      expect(profile.role, UserRole.provider);
      expect(profile.profileImage, 'https://example.com/a.jpg');
      expect(profile.isActive, isFalse);
    });

    test('survives missing and wrongly typed fields', () {
      final profile = UserProfile.fromMap({
        'fullName': 42,
        'role': 'superuser',
        'profileImage': 7,
        'isActive': 'yes',
      });
      expect(profile.fullName, '');
      expect(profile.role, isNull);
      expect(profile.profileImage, isNull);
      expect(profile.isActive, isTrue);
    });

    test('treats an empty photo URL as no photo', () {
      expect(UserProfile.fromMap({'profileImage': ''}).profileImage, isNull);
    });
  });

  group('UserProfile.initials', () {
    UserProfile named(String name) => UserProfile(
          uid: 'u',
          fullName: name,
          email: '',
          phone: '',
        );

    test('uses the first letters of the first two words', () {
      expect(named('Ali Khan').initials, 'AK');
      expect(named('muhammad taha khan').initials, 'MT');
    });

    test('handles one word, extra spaces and empty names', () {
      expect(named('Sara').initials, 'S');
      expect(named('  Ali   Khan ').initials, 'AK');
      expect(named('').initials, '?');
    });
  });

  group('normalizers', () {
    test('normalizeName trims and collapses spaces', () {
      expect(normalizeName('  Ali   Khan '), 'Ali Khan');
    });

    test('normalizePhone removes spaces and dashes', () {
      expect(normalizePhone('0300 123-4567'), '03001234567');
      expect(normalizePhone('+92 300 1234567'), '+923001234567');
    });
  });

  group('profileErrorMessage', () {
    test('explains an oversized photo', () {
      expect(
        profileErrorMessage(const PhotoTooLargeException()),
        contains('too large'),
      );
    });

    test('maps permission errors', () {
      final error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
      expect(profileErrorMessage(error), contains('permission'));
    });

    test('maps network errors', () {
      final error = FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      expect(profileErrorMessage(error), contains('internet'));
    });

    test('falls back to a generic message', () {
      expect(profileErrorMessage(StateError('x')), contains('went wrong'));
    });
  });
}
