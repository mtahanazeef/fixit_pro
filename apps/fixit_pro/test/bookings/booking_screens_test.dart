import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking_providers.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/discovery/discovery_providers.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/core/provider_profile/provider_providers.dart';
import 'package:fixit_pro/core/provider_profile/service_category.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/booking_details_screen.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/create_booking_screen.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/my_bookings_screen.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/provider_requests_screen.dart';

import '../discovery/discovery_fakes.dart';
import '../profile/fakes.dart';
import 'booking_fakes.dart';

const _categories = [
  ServiceCategory(id: 'plumbing', name: 'Plumbing', sortOrder: 0),
  ServiceCategory(id: 'electrical', name: 'Electrical', sortOrder: 1),
];

// A valid 1x1 picture, so the thumbnail decodes.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Keeps the fake session alive, like the router does in the real app.
class _Harness extends ConsumerWidget {
  const _Harness({required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionProvider);
    return MaterialApp(home: home);
  }
}

Widget _app(
  Widget screen,
  FakeBookingRepository repo, {
  UserRole role = UserRole.customer,
  FakePhotoPicker? picker,
}) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(
        (ref) => Stream.value(
          AuthSession(
            uid: role == UserRole.customer ? 'c1' : 'p1',
            emailVerified: true,
            role: role,
          ),
        ),
      ),
      serviceCategoriesProvider.overrideWith(
        (ref) => Stream<List<ServiceCategory>>.value(_categories),
      ),
      discoveryRepositoryProvider.overrideWithValue(
        FakeDiscoveryRepository([sara, bilal]),
      ),
      bookingRepositoryProvider.overrideWithValue(repo),
      bookingIdGeneratorProvider.overrideWithValue(() => 'fixedbookingid1234567890'),
      if (picker != null) photoPickerProvider.overrideWithValue(picker),
    ],
    child: _Harness(home: screen),
  );
}

Future<void> _show(WidgetTester tester, Widget app) async {
  // A tall screen, so everything is visible without scrolling.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  await _settle(tester);
}

/// Long enough for dialogs and sheets to open or close (about 250 ms).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

void main() {
  group('Create booking screen', () {
    testWidgets('empty form shows every problem and sends nothing', (tester) async {
      final repo = FakeBookingRepository();
      await _show(
        tester,
        _app(CreateBookingScreen(providerId: 'p2', onCreated: (_, _) {}), repo),
      );
      await tester.tap(find.text('Send request'));
      await _settle(tester);

      expect(find.text('Choose a service'), findsOneWidget); // two categories
      expect(find.text('Describe the problem (at least 10 characters)'), findsOneWidget);
      expect(find.text('Enter your address (at least 5 characters)'), findsOneWidget);
      expect(find.text('Choose a date'), findsNWidgets(2)); // button label + error
      expect(find.text('Choose a time'), findsNWidgets(2));
      expect(repo.calls, isEmpty);
    });

    testWidgets('a provider with one service has it preselected', (tester) async {
      await _show(
        tester,
        _app(CreateBookingScreen(providerId: 'p1', onCreated: (_, _) {}),
            FakeBookingRepository()),
      );
      expect(find.text('Booking with Sara Ahmed'), findsOneWidget);
      expect(find.text('Plumbing'), findsOneWidget);
    });

    testWidgets('a valid form creates the booking', (tester) async {
      final repo = FakeBookingRepository();
      String? createdId;
      await _show(
        tester,
        _app(
          CreateBookingScreen(providerId: 'p1', onCreated: (_, id) => createdId = id),
          repo,
        ),
      );

      await tester.enterText(find.byType(TextFormField).at(0), 'The kitchen sink is leaking');
      await tester.enterText(find.byType(TextFormField).at(1), 'House 5, Johar Town');
      await tester.tap(find.text('Choose a date'));
      await _settle(tester);
      await tester.tap(find.text('OK'));
      await _settle(tester);
      await tester.tap(find.text('Choose a time'));
      await _settle(tester);
      await tester.tap(find.text('OK'));
      await _settle(tester);

      await tester.tap(find.text('Send request'));
      await _settle(tester);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(repo.created, isNotNull);
      expect(repo.created!['providerId'], 'p1');
      expect(repo.created!['categoryId'], 'plumbing');
      expect(repo.created!['description'], 'The kitchen sink is leaking');
      expect(repo.created!['address'], 'House 5, Johar Town');
      expect(repo.created!['preferredDate'],
          '${tomorrow.year}-${_two(tomorrow.month)}-${_two(tomorrow.day)}');
      expect(repo.created!['preferredTime'], '10:00');
      expect(createdId, 'fixedbookingid1234567890');
    });

    testWidgets('photos can be added and removed, up to four', (tester) async {
      final picker = FakePhotoPicker()..result = _png;
      await _show(
        tester,
        _app(CreateBookingScreen(providerId: 'p1', onCreated: (_, _) {}),
            FakeBookingRepository(), picker: picker),
      );

      await tester.tap(find.text('Add photo'));
      await _settle(tester);
      await tester.tap(find.text('Choose from gallery'));
      await _settle(tester);
      expect(find.byKey(const ValueKey('photo-0')), findsOneWidget);
      expect(picker.lastMaxDimension, 1600);

      await tester.tap(find.byTooltip('Remove photo 1'));
      await _settle(tester);
      expect(find.byKey(const ValueKey('photo-0')), findsNothing);

      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Add photo'));
        await _settle(tester);
        await tester.tap(find.text('Choose from gallery'));
        await _settle(tester);
      }
      expect(find.byKey(const ValueKey('photo-3')), findsOneWidget);
      expect(find.text('Add photo'), findsNothing); // the limit is four
    });

    testWidgets('a provider who is gone shows a message', (tester) async {
      await _show(
        tester,
        _app(CreateBookingScreen(providerId: 'zzz', onCreated: (_, _) {}),
            FakeBookingRepository()),
      );
      expect(find.text('This provider is no longer available.'), findsOneWidget);
    });
  });

  group('Booking lists', () {
    testWidgets('My bookings shows each booking with its status', (tester) async {
      final repo = FakeBookingRepository()
        ..list = [
          sampleBooking(),
          sampleBooking(id: 'b2', status: BookingStatus.cancelled),
        ];
      await _show(tester, _app(const MyBookingsScreen(), repo));

      expect(find.text('Plumbing'), findsNWidgets(2));
      expect(find.text('Requested'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Sara Ahmed'), findsNWidgets(2)); // the provider
      expect(find.text('Thu, 3 Dec 2026 at 1:30 PM'), findsNWidgets(2));
    });

    testWidgets('My bookings explains when there are none', (tester) async {
      await _show(tester, _app(const MyBookingsScreen(), FakeBookingRepository()));
      expect(find.textContaining('no bookings yet'), findsOneWidget);
    });

    testWidgets('provider requests show the customer', (tester) async {
      final repo = FakeBookingRepository()..list = [sampleBooking()];
      await _show(
        tester,
        _app(const ProviderRequestsScreen(), repo, role: UserRole.provider),
      );
      expect(find.text('Ali Khan'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);
    });

    testWidgets('provider requests explain when there are none', (tester) async {
      await _show(
        tester,
        _app(const ProviderRequestsScreen(), FakeBookingRepository(),
            role: UserRole.provider),
      );
      expect(find.textContaining('No requests yet'), findsOneWidget);
    });
  });

  group('Booking details: customer', () {
    Widget screen(FakeBookingRepository repo) => _app(
          const BookingDetailsScreen(bookingId: 'b1', viewer: UserRole.customer),
          repo,
        );

    testWidgets('shows the booking and a cancel button', (tester) async {
      final repo = FakeBookingRepository()..current = sampleBooking();
      await _show(tester, screen(repo));

      expect(find.text('Plumbing'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);
      expect(find.text('Sara Ahmed'), findsOneWidget);
      expect(find.text('Provider'), findsOneWidget);
      expect(find.text('Thu, 3 Dec 2026 at 1:30 PM'), findsOneWidget);
      expect(find.text('House 5, Johar Town, Lahore'), findsOneWidget);
      expect(find.text('The kitchen sink is leaking badly.'), findsOneWidget);
      expect(find.text('Waiting for the provider to answer.'), findsOneWidget);
      expect(find.text('Cancel booking'), findsOneWidget);
      expect(find.text('Accept request'), findsNothing);
    });

    testWidgets('cancelling asks first, then cancels with the reason', (tester) async {
      final repo = FakeBookingRepository()..current = sampleBooking();
      await _show(tester, screen(repo));

      await tester.tap(find.text('Cancel booking'));
      await _settle(tester);
      expect(find.text('Cancel this booking?'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'Fixed it myself');
      await tester.tap(find.text('Yes, cancel'));
      await _settle(tester);

      expect(repo.cancelledId, 'b1');
      expect(repo.cancelReason, 'Fixed it myself');
    });

    testWidgets('"Keep booking" cancels nothing', (tester) async {
      final repo = FakeBookingRepository()..current = sampleBooking();
      await _show(tester, screen(repo));

      await tester.tap(find.text('Cancel booking'));
      await _settle(tester);
      await tester.tap(find.text('Keep booking'));
      await _settle(tester);

      expect(repo.cancelledId, isNull);
    });

    testWidgets('a failed cancel shows the server message', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking()
        ..error = StateError('boom');
      await _show(tester, screen(repo));

      await tester.tap(find.text('Cancel booking'));
      await _settle(tester);
      await tester.tap(find.text('Yes, cancel'));
      await _settle(tester);

      expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    });

    testWidgets('no cancel button once the booking is confirmed', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.confirmed);
      await _show(tester, screen(repo));
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Cancel booking'), findsNothing);
    });

    testWidgets('shows the provider\'s reason for a rejection', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.rejected, note: 'Fully booked');
      await _show(tester, screen(repo));
      expect(find.text('Reason: Fully booked'), findsOneWidget);
      expect(find.text('Cancel booking'), findsNothing);
    });

    testWidgets('a missing booking shows a message', (tester) async {
      await _show(tester, screen(FakeBookingRepository()));
      expect(find.text('This booking could not be found.'), findsOneWidget);
    });
  });

  group('Booking details: provider', () {
    Widget screen(FakeBookingRepository repo) => _app(
          const BookingDetailsScreen(bookingId: 'b1', viewer: UserRole.provider),
          repo,
          role: UserRole.provider,
        );

    testWidgets('shows the customer and accept / reject buttons', (tester) async {
      final repo = FakeBookingRepository()..current = sampleBooking();
      await _show(tester, screen(repo));

      expect(find.text('Customer'), findsOneWidget);
      expect(find.text('Ali Khan'), findsOneWidget);
      expect(find.text('Accept request'), findsOneWidget);
      expect(find.text('Reject request'), findsOneWidget);
      expect(find.text('Cancel booking'), findsNothing);
      expect(find.text('Waiting for the provider to answer.'), findsNothing);
    });

    testWidgets('accepting calls the backend', (tester) async {
      final repo = FakeBookingRepository()..current = sampleBooking();
      await _show(tester, screen(repo));

      await tester.tap(find.text('Accept request'));
      await _settle(tester);

      expect(repo.respondedId, 'b1');
      expect(repo.respondAccept, isTrue);
    });

    testWidgets('rejecting needs a reason', (tester) async {
      final repo = FakeBookingRepository()..current = sampleBooking();
      await _show(tester, screen(repo));

      await tester.tap(find.text('Reject request'));
      await _settle(tester);
      await tester.tap(find.text('Send rejection'));
      await _settle(tester);
      expect(find.text('Use 10 to 300 characters'), findsOneWidget);
      expect(repo.respondedId, isNull);

      await tester.enterText(find.byType(TextFormField), 'Fully booked this week');
      await tester.tap(find.text('Send rejection'));
      await _settle(tester);

      expect(repo.respondedId, 'b1');
      expect(repo.respondAccept, isFalse);
      expect(repo.respondReason, 'Fully booked this week');
    });

    testWidgets('no buttons once the request was answered', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.accepted);
      await _show(tester, screen(repo));
      expect(find.text('Accept request'), findsNothing);
      expect(find.text('Reject request'), findsNothing);
    });
  });
}
