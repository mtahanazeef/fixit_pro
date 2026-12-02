import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/mobile/router/auth_redirect.dart';

String? redirect(AuthSession session, String location) {
  return authRedirect(session: AsyncData(session), location: location);
}

const customer = AuthSession(
  uid: 'c1',
  emailVerified: true,
  role: UserRole.customer,
);
const provider = AuthSession(
  uid: 'p1',
  emailVerified: true,
  role: UserRole.provider,
);

void main() {
  group('while loading', () {
    test('goes to splash', () {
      expect(
        authRedirect(
          session: const AsyncLoading<AuthSession>(),
          location: '/login',
        ),
        '/splash',
      );
    });

    test('stays on splash', () {
      expect(
        authRedirect(
          session: const AsyncLoading<AuthSession>(),
          location: '/splash',
        ),
        isNull,
      );
    });
  });

  group('signed out', () {
    test('can open public pages', () {
      for (final path in publicRoutes) {
        expect(redirect(AuthSession.signedOut, path), isNull, reason: path);
      }
    });

    test('is sent to login from protected pages', () {
      expect(redirect(AuthSession.signedOut, '/customer'), '/login');
      expect(redirect(AuthSession.signedOut, '/provider'), '/login');
      expect(redirect(AuthSession.signedOut, '/splash'), '/login');
    });

    test('an error while loading is treated as signed out', () {
      final result = authRedirect(
        session: AsyncError<AuthSession>('boom', StackTrace.empty),
        location: '/customer',
      );
      expect(result, '/login');
    });
  });

  group('signed in', () {
    test('without a role goes to account-issue', () {
      const noRole = AuthSession(uid: 'x', emailVerified: true);
      expect(redirect(noRole, '/customer'), '/account-issue');
      expect(redirect(noRole, '/account-issue'), isNull);
    });

    test('admin cannot use the mobile app', () {
      const admin = AuthSession(
        uid: 'a1',
        emailVerified: true,
        role: UserRole.admin,
      );
      expect(redirect(admin, '/customer'), '/account-issue');
      expect(redirect(admin, '/provider'), '/account-issue');
    });

    test('unverified email goes to verify-email', () {
      const unverified = AuthSession(uid: 'u', role: UserRole.customer);
      expect(redirect(unverified, '/customer'), '/verify-email');
      expect(redirect(unverified, '/verify-email'), isNull);
    });

    test('customer goes to the customer area only', () {
      expect(redirect(customer, '/login'), '/customer');
      expect(redirect(customer, '/splash'), '/customer');
      expect(redirect(customer, '/provider'), '/customer');
      expect(redirect(customer, '/customer'), isNull);
      expect(redirect(customer, '/customer/bookings'), isNull);
    });

    test('provider goes to the provider area only', () {
      expect(redirect(provider, '/login'), '/provider');
      expect(redirect(provider, '/customer'), '/provider');
      expect(redirect(provider, '/provider'), isNull);
    });
  });
}
