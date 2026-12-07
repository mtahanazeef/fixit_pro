import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking_providers.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/quotations/quotation.dart';
import 'package:fixit_pro/core/quotations/quotation_providers.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/booking_details_screen.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/submit_quotation_screen.dart';

import 'booking_fakes.dart';

/// Keeps the fake session alive, like the router does in the real app.
class _Harness extends ConsumerWidget {
  const _Harness({required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionProvider);
    return MaterialApp.router(routerConfig: router);
  }
}

Widget _app(
  Widget screen, {
  required FakeBookingRepository bookings,
  required FakeQuotationRepository quotations,
  UserRole role = UserRole.customer,
}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      GoRoute(
        path: '/provider/requests/:bookingId/quote',
        builder: (_, _) => const Scaffold(body: Text('QUOTE SCREEN')),
      ),
    ],
  );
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
      bookingRepositoryProvider.overrideWithValue(bookings),
      quotationRepositoryProvider.overrideWithValue(quotations),
    ],
    child: _Harness(router: router),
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
  group('Submit quotation screen', () {
    late FakeQuotationRepository quotations;

    Widget screen({void Function(BuildContext)? onSent}) => _app(
          SubmitQuotationScreen(
            bookingId: 'b1',
            onSent: onSent ?? (_) {},
          ),
          bookings: FakeBookingRepository(),
          quotations: quotations,
          role: UserRole.provider,
        );

    setUp(() => quotations = FakeQuotationRepository());

    testWidgets('an empty form shows both problems and sends nothing', (tester) async {
      await _show(tester, screen());
      await tester.tap(find.text('Send quotation').last);
      await _settle(tester);

      expect(find.text('Enter the price in rupees'), findsOneWidget);
      expect(find.text('Describe the work (at least 10 characters)'), findsOneWidget);
      expect(quotations.submittedBookingId, isNull);
    });

    testWidgets('a price below the minimum is refused', (tester) async {
      await _show(tester, screen());
      await tester.enterText(find.byType(TextFormField).first, '50');
      await tester.enterText(find.byType(TextFormField).last, 'Replace the tap and pipe');
      await tester.tap(find.text('Send quotation').last);
      await _settle(tester);

      expect(find.textContaining('Enter Rs 100 to Rs 1,000,000'), findsOneWidget);
      expect(quotations.submittedBookingId, isNull);
    });

    testWidgets('letters are not accepted in the price field', (tester) async {
      await _show(tester, screen());
      await tester.enterText(find.byType(TextFormField).first, 'ab12cd');
      await _settle(tester);
      expect(find.text('12'), findsOneWidget);
    });

    testWidgets('a valid form sends the quotation and calls onSent', (tester) async {
      var sent = false;
      await _show(tester, screen(onSent: (_) => sent = true));
      await tester.enterText(find.byType(TextFormField).first, '2500');
      await tester.enterText(find.byType(TextFormField).last, '  Replace the tap and pipe  ');
      await tester.tap(find.text('Send quotation').last);
      await _settle(tester);

      expect(quotations.submittedBookingId, 'b1');
      expect(quotations.submittedPrice, 2500);
      expect(quotations.submittedDescription, 'Replace the tap and pipe');
      expect(sent, isTrue);
      expect(find.text('Quotation sent'), findsOneWidget);
    });

    testWidgets('a server refusal is shown and the screen stays', (tester) async {
      quotations.error = FirebaseFunctionsException(
        message: 'You can send at most 3 quotations.',
        code: 'failed-precondition',
      );
      var sent = false;
      await _show(tester, screen(onSent: (_) => sent = true));
      await tester.enterText(find.byType(TextFormField).first, '2500');
      await tester.enterText(find.byType(TextFormField).last, 'Replace the tap and pipe');
      await tester.tap(find.text('Send quotation').last);
      await _settle(tester);

      expect(find.text('You can send at most 3 quotations.'), findsOneWidget);
      expect(sent, isFalse);
    });
  });

  group('Booking details: customer with a quotation', () {
    late FakeBookingRepository bookings;
    late FakeQuotationRepository quotations;

    Widget screen() => _app(
          const BookingDetailsScreen(bookingId: 'b1', viewer: UserRole.customer),
          bookings: bookings,
          quotations: quotations,
        );

    setUp(() {
      bookings = FakeBookingRepository()
        ..current = sampleBooking(
          status: BookingStatus.quotationSent,
          quotationId: 'q1',
          quotedPrice: 2500,
        );
      quotations = FakeQuotationRepository()..current = sampleQuotation;
    });

    testWidgets('shows the quotation with accept and reject', (tester) async {
      await _show(tester, screen());

      expect(find.text('Quotation'), findsOneWidget);
      expect(find.text('Rs 2,500'), findsWidgets);
      expect(find.text('Replace the tap and the pipe joint.'), findsOneWidget);
      expect(find.text('Quoted price'), findsOneWidget);
      expect(find.text('Accept quotation'), findsOneWidget);
      expect(find.text('Reject quotation'), findsOneWidget);
    });

    testWidgets('accepting sends accept', (tester) async {
      await _show(tester, screen());
      await tester.tap(find.text('Accept quotation'));
      await _settle(tester);

      expect(quotations.respondedId, 'q1');
      expect(quotations.respondAccept, isTrue);
    });

    testWidgets('rejecting asks for a note, then sends reject', (tester) async {
      await _show(tester, screen());
      await tester.tap(find.text('Reject quotation'));
      await _settle(tester);

      expect(find.text('Reject this quotation?'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, 'Too expensive');
      await tester.tap(find.text('Yes, reject'));
      await _settle(tester);

      expect(quotations.respondedId, 'q1');
      expect(quotations.respondAccept, isFalse);
      expect(quotations.respondReason, 'Too expensive');
    });

    testWidgets('keeping the quotation sends nothing', (tester) async {
      await _show(tester, screen());
      await tester.tap(find.text('Reject quotation'));
      await _settle(tester);
      await tester.tap(find.text('Keep quotation'));
      await _settle(tester);

      expect(quotations.respondedId, isNull);
    });

    testWidgets('a server error is shown on the card', (tester) async {
      quotations.error = FirebaseFunctionsException(
        message: 'This quotation was already answered.',
        code: 'failed-precondition',
      );
      await _show(tester, screen());
      await tester.tap(find.text('Accept quotation'));
      await _settle(tester);

      expect(find.text('This quotation was already answered.'), findsOneWidget);
    });

    testWidgets('an answered quotation has no buttons', (tester) async {
      quotations.current = const Quotation(
        quotationId: 'q1',
        bookingId: 'b1',
        estimatedPrice: 2500,
        description: 'Replace the tap and the pipe joint.',
        status: QuotationStatus.accepted,
      );
      await _show(tester, screen());

      expect(find.text('Accept quotation'), findsNothing);
      expect(find.text('Reject quotation'), findsNothing);
    });

    testWidgets('a confirmed booking shows the agreed price', (tester) async {
      bookings.current = sampleBooking(
        status: BookingStatus.confirmed,
        quotationId: 'q1',
        quotedPrice: 2500,
      );
      await _show(tester, screen());

      expect(find.text('Agreed price'), findsOneWidget);
      expect(find.text('Accept quotation'), findsNothing);
    });
  });

  group('Booking details: provider', () {
    late FakeBookingRepository bookings;
    late FakeQuotationRepository quotations;

    Widget screen() => _app(
          const BookingDetailsScreen(bookingId: 'b1', viewer: UserRole.provider),
          bookings: bookings,
          quotations: quotations,
          role: UserRole.provider,
        );

    setUp(() {
      bookings = FakeBookingRepository();
      quotations = FakeQuotationRepository()..current = sampleQuotation;
    });

    testWidgets('an accepted booking has a Send quotation button', (tester) async {
      bookings.current = sampleBooking(status: BookingStatus.accepted);
      await _show(tester, screen());

      expect(find.text('Send quotation'), findsOneWidget);
      await tester.tap(find.text('Send quotation'));
      await _settle(tester);
      expect(find.text('QUOTE SCREEN'), findsOneWidget);
    });

    testWidgets('after sending, the provider waits and cannot answer', (tester) async {
      bookings.current = sampleBooking(
        status: BookingStatus.quotationSent,
        quotationId: 'q1',
        quotedPrice: 2500,
      );
      await _show(tester, screen());

      expect(find.text('Send quotation'), findsNothing);
      expect(find.text('Accept quotation'), findsNothing);
      expect(find.text('Reject quotation'), findsNothing);
      expect(find.text('Rs 2,500'), findsWidgets);
      expect(
        find.text('Waiting for the customer to answer your quotation.'),
        findsOneWidget,
      );
    });
  });
}
