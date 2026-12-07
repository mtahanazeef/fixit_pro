import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/bookings/booking_providers.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/core/profile/user_profile.dart';
import 'package:fixit_pro/core/provider_profile/provider_profile.dart';
import 'package:fixit_pro/core/provider_profile/provider_providers.dart';
import 'package:fixit_pro/core/provider_profile/verification_status.dart';
import 'package:fixit_pro/mobile/features/home/presentation/provider_home_screen.dart';

import '../provider/provider_fakes.dart';

const _user = UserProfile(
  uid: 'u1',
  fullName: 'Sara Ahmed',
  email: 'sara@example.com',
  phone: '03001234567',
  role: UserRole.provider,
);

class _Harness extends ConsumerWidget {
  const _Harness({required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionProvider);
    return MaterialApp(home: home);
  }
}

Booking _b(String id, BookingStatus status,
    {int? price, DateTime? completedAt, DateTime? createdAt}) {
  return Booking(
    bookingId: id,
    customerId: 'c1',
    customerName: 'Customer $id',
    providerId: 'u1',
    categoryName: 'Plumbing',
    description: 'Leak',
    address: 'Lahore',
    preferredDate: '2026-12-03',
    preferredTime: '10:00',
    status: status,
    quotedPrice: price,
    completedAt: completedAt,
    createdAt: createdAt,
  );
}

ProviderProfile _profile(VerificationStatus status, {bool available = true}) =>
    ProviderProfile(
      providerId: 'u1',
      status: status,
      isAvailable: available,
    );

Widget _app({
  required ProviderProfile profile,
  Stream<List<Booking>>? bookings,
  FakeProviderRepository? repo,
}) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(
        (ref) => Stream.value(
          const AuthSession(uid: 'u1', emailVerified: true, role: UserRole.provider),
        ),
      ),
      userProfileProvider.overrideWith((ref) => Stream<UserProfile?>.value(_user)),
      providerProfileProvider.overrideWith(
        (ref) => Stream<ProviderProfile?>.value(profile),
      ),
      providerBookingsProvider
          .overrideWith((ref) => bookings ?? Stream.value(<Booking>[])),
      if (repo != null) providerRepositoryProvider.overrideWithValue(repo),
    ],
    child: const _Harness(home: ProviderHomeScreen()),
  );
}

Future<void> _show(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('shows the counts and earnings', (tester) async {
    final now = DateTime.now();
    await _show(
      tester,
      _app(
        profile: _profile(VerificationStatus.approved),
        bookings: Stream.value([
          _b('a', BookingStatus.requested),
          _b('b', BookingStatus.requested),
          _b('c', BookingStatus.confirmed, price: 900),
          _b('d', BookingStatus.completed, price: 2500, completedAt: now),
          _b('e', BookingStatus.completed, price: 1000,
              completedAt: DateTime(2020, 1, 1)),
        ]),
      ),
    );

    expect(find.text('New requests'), findsOneWidget);
    expect(find.text('2'), findsWidgets); // new requests and completed
    expect(find.text('Rs 2,500'), findsOneWidget); // this month
    expect(find.text('Rs 3,500'), findsOneWidget); // total
    expect(find.text('Total earnings'), findsOneWidget);
  });

  testWidgets('lists at most three recent jobs', (tester) async {
    final base = DateTime(2026, 12, 1);
    await _show(
      tester,
      _app(
        profile: _profile(VerificationStatus.approved),
        bookings: Stream.value([
          for (var i = 0; i < 5; i++)
            _b('j$i', BookingStatus.requested, createdAt: base.add(Duration(days: -i))),
        ]),
      ),
    );

    expect(find.text('Recent jobs'), findsOneWidget);
    expect(find.text('Customer j0'), findsOneWidget);
    expect(find.text('Customer j2'), findsOneWidget);
    expect(find.text('Customer j3'), findsNothing);
  });

  testWidgets('no bookings: zeros and no recent list', (tester) async {
    await _show(tester, _app(profile: _profile(VerificationStatus.approved)));
    expect(find.text('Recent jobs'), findsNothing);
    expect(find.text('Rs 0'), findsWidgets);
  });

  testWidgets('a booking error does not break the dashboard', (tester) async {
    await _show(
      tester,
      _app(
        profile: _profile(VerificationStatus.approved),
        bookings: Stream<List<Booking>>.error(StateError('boom')),
      ),
    );
    expect(find.text('Could not load your jobs.'), findsOneWidget);
    expect(find.text('Booking requests'), findsOneWidget); // shortcuts still there
  });

  group('availability switch', () {
    testWidgets('an approved provider can pause requests', (tester) async {
      final repo = FakeProviderRepository();
      await _show(
        tester,
        _app(profile: _profile(VerificationStatus.approved), repo: repo),
      );
      expect(find.text('Customers can book you.'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(milliseconds: 100));

      expect(repo.availabilitySet, isFalse);
      expect(repo.savedUid, 'u1');
    });

    testWidgets('a paused provider can resume', (tester) async {
      final repo = FakeProviderRepository();
      await _show(
        tester,
        _app(
          profile: _profile(VerificationStatus.approved, available: false),
          repo: repo,
        ),
      );
      expect(find.text('Paused. Customers cannot book you.'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(milliseconds: 100));
      expect(repo.availabilitySet, isTrue);
    });

    testWidgets('a failure is shown', (tester) async {
      final repo = FakeProviderRepository()..error = StateError('boom');
      await _show(
        tester,
        _app(profile: _profile(VerificationStatus.approved), repo: repo),
      );
      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('went wrong'), findsOneWidget);
    });

    for (final status in [
      VerificationStatus.pending,
      VerificationStatus.submitted,
      VerificationStatus.rejected,
    ]) {
      testWidgets('no switch while ${status.name}', (tester) async {
        await _show(tester, _app(profile: _profile(status)));
        expect(find.byType(Switch), findsNothing);
      });
    }
  });
}
