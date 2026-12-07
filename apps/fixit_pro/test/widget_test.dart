import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/admin/admin_app.dart';
import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/bookings/booking_providers.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/core/profile/user_profile.dart';
import 'package:fixit_pro/core/provider_profile/provider_profile.dart';
import 'package:fixit_pro/core/provider_profile/provider_providers.dart';
import 'package:fixit_pro/core/provider_profile/service_category.dart';
import 'package:fixit_pro/mobile/mobile_app.dart';

Widget _mobileApp(AuthSession session) {
  return ProviderScope(
    overrides: [
      // Fake session and profile, so the test never needs Firebase.
      sessionProvider.overrideWith((ref) => Stream.value(session)),
      providerBookingsProvider.overrideWith((ref) => Stream.value(<Booking>[])),
      userProfileProvider.overrideWith(
        (ref) => Stream<UserProfile?>.value(null),
      ),
      serviceCategoriesProvider.overrideWith(
        (ref) => Stream<List<ServiceCategory>>.value(const []),
      ),
      providerProfileProvider.overrideWith(
        (ref) => Stream<ProviderProfile?>.value(
          const ProviderProfile(providerId: 'u2'),
        ),
      ),
    ],
    child: const MobileApp(),
  );
}

void main() {
  testWidgets('Signed-out user sees the login screen', (tester) async {
    await tester.pumpWidget(_mobileApp(AuthSession.signedOut));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('Login form validates empty fields', (tester) async {
    await tester.pumpWidget(_mobileApp(AuthSession.signedOut));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Log in'));
    await tester.pump();

    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets('Unverified user is sent to verify email', (tester) async {
    await tester.pumpWidget(
      _mobileApp(
        const AuthSession(
          uid: 'u1',
          email: 'ali@example.com',
          role: UserRole.customer,
        ),
      ),
    );
    // The verify screen has a repeating timer, so pumpAndSettle would never
    // finish. Pump a few frames instead.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Verify your email'), findsOneWidget);

    // Remove the screen so its timer is cancelled before the test ends.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Verified customer lands on the customer home', (tester) async {
    await tester.pumpWidget(
      _mobileApp(
        const AuthSession(
          uid: 'u1',
          email: 'ali@example.com',
          displayName: 'Ali Khan',
          emailVerified: true,
          role: UserRole.customer,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome, Ali Khan'), findsOneWidget);
  });

  testWidgets('Verified provider lands on the provider home', (tester) async {
    await tester.pumpWidget(
      _mobileApp(
        const AuthSession(
          uid: 'u2',
          displayName: 'Sara',
          emailVerified: true,
          role: UserRole.provider,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome, Sara'), findsOneWidget);
    expect(find.text('Service Provider'), findsOneWidget);
  });

  testWidgets('Admin app starts and shows the admin home screen',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith((ref) => Stream.value(AuthSession.signedOut)),
            ],
            child: const AdminApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('FixIt Pro Admin'), findsWidgets);
  });
}
