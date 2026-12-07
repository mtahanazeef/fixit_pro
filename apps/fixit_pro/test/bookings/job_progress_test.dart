import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking_event.dart';
import 'package:fixit_pro/core/bookings/booking_providers.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/quotations/quotation_providers.dart';
import 'package:fixit_pro/mobile/features/bookings/application/booking_controller.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/booking_details_screen.dart';

import 'booking_fakes.dart';

class _Harness extends ConsumerWidget {
  const _Harness({required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionProvider);
    return MaterialApp(home: home);
  }
}

Widget _app(FakeBookingRepository repo, UserRole role) {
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
      bookingRepositoryProvider.overrideWithValue(repo),
      quotationRepositoryProvider.overrideWithValue(FakeQuotationRepository()),
    ],
    child: _Harness(home: BookingDetailsScreen(bookingId: 'b1', viewer: role)),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _show(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  await _settle(tester);
}

void main() {
  group('Controller', () {
    late FakeBookingRepository repo;
    late ProviderContainer container;

    setUp(() {
      repo = FakeBookingRepository();
      container = ProviderContainer(
        overrides: [bookingRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.listen(bookingActionsControllerProvider, (_, _) {});
    });

    BookingActionsController controller() =>
        container.read(bookingActionsControllerProvider.notifier);

    test('startJob and completeJob send the id and the trimmed note', () async {
      expect(await controller().startJob('b1', note: '  On my way '), isTrue);
      expect(repo.startedId, 'b1');
      expect(repo.startNote, 'On my way');

      expect(await controller().completeJob('b1', note: ' Tap replaced '), isTrue);
      expect(repo.completedId, 'b1');
      expect(repo.completeNote, 'Tap replaced');
    });

    test('a refusal becomes a message', () async {
      repo.error = FirebaseFunctionsException(
        message: 'A confirmed booking cannot become completed.',
        code: 'failed-precondition',
      );
      expect(await controller().completeJob('b1'), isFalse);
      expect(
        container.read(bookingActionsControllerProvider).errorMessage,
        contains('cannot become completed'),
      );
    });
  });

  group('Provider details', () {
    testWidgets('a confirmed booking has Start job, which asks first', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.confirmed);
      await _show(tester, _app(repo, UserRole.provider));

      expect(find.text('Mark as completed'), findsNothing);
      await tester.tap(find.text('Start job'));
      await _settle(tester);
      expect(find.text('Start this job?'), findsOneWidget);

      await tester.tap(find.text('Not yet'));
      await _settle(tester);
      expect(repo.startedId, isNull);

      await tester.tap(find.text('Start job'));
      await _settle(tester);
      await tester.tap(find.text('Start job').last);
      await _settle(tester);
      expect(repo.startedId, 'b1');
    });

    testWidgets('an in-progress booking can be completed with a note', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.inProgress);
      await _show(tester, _app(repo, UserRole.provider));

      expect(find.text('Start job'), findsNothing);
      await tester.tap(find.text('Mark as completed'));
      await _settle(tester);
      await tester.enterText(find.byType(TextFormField).last, 'Tap replaced');
      await tester.tap(find.text('Mark completed'));
      await _settle(tester);

      expect(repo.completedId, 'b1');
      expect(repo.completeNote, 'Tap replaced');
    });

    testWidgets('a completed booking has no job buttons', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.completed);
      await _show(tester, _app(repo, UserRole.provider));

      expect(find.text('Start job'), findsNothing);
      expect(find.text('Mark as completed'), findsNothing);
    });

    testWidgets('a server error is shown', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.inProgress)
        ..error = FirebaseFunctionsException(
          message: 'You are not allowed to make this change.',
          code: 'failed-precondition',
        );
      await _show(tester, _app(repo, UserRole.provider));
      await tester.tap(find.text('Mark as completed'));
      await _settle(tester);
      await tester.tap(find.text('Mark completed'));
      await _settle(tester);

      expect(find.text('You are not allowed to make this change.'), findsOneWidget);
    });
  });

  group('Customer details', () {
    testWidgets('has no job buttons, but sees progress', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.inProgress);
      await _show(tester, _app(repo, UserRole.customer));

      expect(find.text('Start job'), findsNothing);
      expect(find.text('Mark as completed'), findsNothing);
      expect(find.text('The provider is working on your job.'), findsOneWidget);
    });

    testWidgets('shows the timeline with notes, newest highlighted last', (tester) async {
      final repo = FakeBookingRepository()
        ..current = sampleBooking(status: BookingStatus.completed, note: 'Tap replaced')
        ..events = [
          BookingEvent(
            eventId: '1',
            status: BookingStatus.requested,
            createdAt: DateTime(2026, 12, 1, 9, 0),
          ),
          BookingEvent(
            eventId: '2',
            status: BookingStatus.inProgress,
            createdAt: DateTime(2026, 12, 3, 13, 30),
          ),
          BookingEvent(
            eventId: '3',
            status: BookingStatus.completed,
            note: 'All done',
            createdAt: DateTime(2026, 12, 3, 15, 0),
          ),
        ];
      await _show(tester, _app(repo, UserRole.customer));

      expect(find.text('Progress'), findsOneWidget);
      expect(find.text('1 Dec, 9:00 AM'), findsOneWidget);
      expect(find.text('3 Dec, 1:30 PM'), findsOneWidget);
      expect(find.text('All done'), findsOneWidget);
      expect(find.text('Note from the provider: Tap replaced'), findsOneWidget);
    });

    testWidgets('no events means no Progress section', (tester) async {
      final repo = FakeBookingRepository()..current = sampleBooking();
      await _show(tester, _app(repo, UserRole.customer));
      expect(find.text('Progress'), findsNothing);
    });
  });
}
