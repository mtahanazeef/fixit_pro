import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/auth/validators.dart';
import 'package:fixit_pro/core/models/user_role.dart';

void main() {
  group('Validators', () {
    test('email', () {
      expect(Validators.email('ali@example.com'), isNull);
      expect(Validators.email(' ali@example.com '), isNull);
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('ali@'), isNotNull);
      expect(Validators.email('not an email'), isNotNull);
    });

    test('phone accepts common formats', () {
      expect(Validators.phone('03001234567'), isNull);
      expect(Validators.phone('0300 123-4567'), isNull);
      expect(Validators.phone('+923001234567'), isNull);
      expect(Validators.phone('123'), isNotNull);
      expect(Validators.phone('abcdefghijk'), isNotNull);
      expect(Validators.phone(''), isNotNull);
    });

    test('new password needs 8 characters, a letter and a number', () {
      expect(Validators.newPassword('Secret123'), isNull);
      expect(Validators.newPassword('short1'), isNotNull);
      expect(Validators.newPassword('onlyletters'), isNotNull);
      expect(Validators.newPassword('12345678'), isNotNull);
      expect(Validators.newPassword(''), isNotNull);
    });

    test('full name', () {
      expect(Validators.fullName('Ali Khan'), isNull);
      expect(Validators.fullName(' '), isNotNull);
      expect(Validators.fullName('A'), isNotNull);
    });

    test('confirm password must match', () {
      final check = Validators.confirmPassword(() => 'Secret123');
      expect(check('Secret123'), isNull);
      expect(check('Different1'), isNotNull);
      expect(check(''), isNotNull);
    });
  });

  group('UserRole.tryParse', () {
    test('parses known roles', () {
      expect(UserRole.tryParse('customer'), UserRole.customer);
      expect(UserRole.tryParse('provider'), UserRole.provider);
      expect(UserRole.tryParse('admin'), UserRole.admin);
    });

    test('unknown or invalid values give null', () {
      expect(UserRole.tryParse(null), isNull);
      expect(UserRole.tryParse('superuser'), isNull);
      expect(UserRole.tryParse('Customer'), isNull);
      expect(UserRole.tryParse(42), isNull);
    });
  });
}
