import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/admin/features/complaints/admin_complaints_screen.dart';
import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_repository.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/feedback/complaint.dart';
import 'package:fixit_pro/core/feedback/feedback_controller.dart';
import 'package:fixit_pro/core/feedback/feedback_providers.dart';
import 'package:fixit_pro/core/feedback/review.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/core/profile/user_profile.dart';
import 'package:fixit_pro/mobile/features/feedback/presentation/rate_job_screen.dart';
import 'package:fixit_pro/mobile/features/feedback/presentation/report_problem_screen.dart';
import 'package:fixit_pro/mobile/features/feedback/presentation/widgets/booking_feedback_actions.dart';
import 'package:fixit_pro/mobile/features/feedback/presentation/widgets/provider_reviews.dart';
import 'package:fixit_pro/mobile/features/settings/presentation/settings_screen.dart';

import 'feedback_fakes.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _Watch extends ConsumerWidget {
  const _Watch(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionProvider);
    return child;
  }
}

class _FakeAuth extends Fake implements AuthRepository {
  String? resetEmail;
  int signOuts = 0;
  Object? error;

  @override
  Future<void> sendPasswordReset(String email) async {
    if (error != null) throw error!;
    resetEmail = email;
  }

  @override
  Future<void> signOut() async => signOuts++;
}

/// Shows [screen] inside a router so push() works. Returns the router.
Future<GoRouter> _show(
  WidgetTester tester,
  Widget screen,
  FakeFeedbackRepository repo, {
  _FakeAuth? auth,
}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => Scaffold(body: _Watch(screen))),
    GoRoute(path: '/customer/bookings/:id/review', builder: (_, _) => const Text('rate page')),
    GoRoute(path: '/customer/bookings/:id/report', builder: (_, _) => const Text('report page')),
    GoRoute(path: '/provider/requests/:id/report', builder: (_, _) => const Text('provider report page')),
    GoRoute(path: '/customer/profile/edit', builder: (_, _) => const Text('edit page')),
    GoRoute(path: '/bookings/:id', builder: (_, _) => const Text('admin booking page')),
  ]);
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        feedbackRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith(
          (ref) => Stream.value(
            const AuthSession(uid: 'c1', emailVerified: true, role: UserRole.customer),
          ),
        ),
        if (auth != null) authRepositoryProvider.overrideWithValue(auth),
        userProfileProvider.overrideWith(
          (ref) => Stream.value(const UserProfile(
            uid: 'c1', fullName: 'Ali Khan', email: 'ali@example.com', phone: '0300',
            role: UserRole.customer,
          )),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  return router;
}

Booking _booking(BookingStatus status) => Booking(
      bookingId: 'b1', customerId: 'c1', providerId: 'p1', customerName: 'Ali Khan',
      providerName: 'Sara Ahmed', categoryName: 'Plumbing', status: status,
    );

void main() {
  group('models', () {
    test('Review.fromMap', () {
      final r = Review.fromMap('b1', {
        'rating': 4, 'customerName': 'Ali', 'providerId': 'p1', 'comment': ' Good ',
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
      });
      expect((r.rating, r.customerName, r.comment), (4, 'Ali', 'Good'));
      expect(r.createdAt, DateTime(2026, 12, 1));
    });

    test('Review.fromMap survives bad data and clamps the rating', () {
      final r = Review.fromMap('b2', {'rating': 99, 'comment': 5, 'customerName': 3});
      expect((r.rating, r.comment, r.customerName), (5, null, 'Customer'));
      expect(Review.fromMap('b3', {'rating': -4}).rating, 1);
      expect(Review.fromMap('b4', {}).rating, 1);
    });

    test('Complaint.fromMap and labels', () {
      final c = Complaint.fromMap('b1_c1', {
        'bookingId': 'b1', 'reporterRole': 'customer', 'reason': 'no_show',
        'description': 'Nobody came', 'status': 'resolved', 'resolution': ' Sorted ',
      });
      expect(c.reason, ComplaintReason.noShow);
      expect((c.statusLabel, c.isOpen, c.resolution), ('Resolved', false, 'Sorted'));
      final bad = Complaint.fromMap('x', {'reason': 'wizard', 'status': 5});
      expect((bad.reason, bad.status, bad.isOpen), (null, 'open', true));
      expect(Complaint.fromMap('y', {'status': 'dismissed'}).statusLabel, 'Dismissed');
    });

    test('every reason round-trips through its wire name', () {
      for (final reason in ComplaintReason.values) {
        expect(ComplaintReason.tryParse(reason.wire), reason);
        expect(reason.label, isNotEmpty);
      }
      expect(ComplaintReason.tryParse('nope'), isNull);
    });

    test('report rules', () {
      expect(canReportProblem(BookingStatus.requested), isFalse);
      expect(canReportProblem(BookingStatus.rejected), isFalse);
      for (final s in [BookingStatus.accepted, BookingStatus.confirmed, BookingStatus.inProgress,
                       BookingStatus.completed, BookingStatus.cancelled, BookingStatus.quotationSent]) {
        expect(canReportProblem(s), isTrue, reason: s.name);
      }
      expect(validateComplaintDescription('short'), isNotNull);
      expect(validateComplaintDescription('x' * 10), isNull);
      expect(validateComplaintDescription('x' * 501), isNotNull);
    });
  });

  group('FeedbackController', () {
    late FakeFeedbackRepository repo;
    late ProviderContainer container;

    setUp(() {
      repo = FakeFeedbackRepository();
      container = ProviderContainer(
        overrides: [feedbackRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.listen(feedbackControllerProvider, (_, _) {});
    });

    FeedbackController c() => container.read(feedbackControllerProvider.notifier);

    test('sends a review', () async {
      expect(await c().submitReview('b1', 5, ' Great '), isTrue);
      expect(repo.sentReview?.rating, 5);
    });

    test('refuses a missing rating without calling the server', () async {
      expect(await c().submitReview('b1', 0, ''), isFalse);
      expect(repo.sentReview, isNull);
      expect(container.read(feedbackControllerProvider).errorMessage, contains('1 to 5'));
    });

    test('files and resolves complaints', () async {
      await c().fileComplaint('b1', ComplaintReason.safety, 'Sparks everywhere');
      expect(repo.sentComplaint?.reason, ComplaintReason.safety);
      await c().resolveComplaint('b1_c1', resolved: false, note: 'Not a violation');
      expect((repo.resolution?.resolved, repo.resolution?.note), (false, 'Not a violation'));
    });

    test('server refusals are shown, others are generic', () async {
      repo.error = FirebaseFunctionsException(
          message: 'You already reviewed this job.', code: 'already-exists');
      expect(await c().submitReview('b1', 5, ''), isFalse);
      expect(container.read(feedbackControllerProvider).errorMessage, 'You already reviewed this job.');
      repo.error = StateError('x');
      await c().submitReview('b1', 5, '');
      expect(container.read(feedbackControllerProvider).errorMessage, contains('went wrong'));
      expect(container.read(feedbackControllerProvider).isBusy, isFalse);
      c().clearError();
      expect(container.read(feedbackControllerProvider).errorMessage, isNull);
    });

    test('error codes', () {
      String m(String code) =>
          feedbackErrorMessage(FirebaseFunctionsException(message: 'Server text', code: code));
      expect(m('failed-precondition'), 'Server text');
      expect(m('unauthenticated'), 'Please sign in again.');
      expect(m('unavailable'), contains('Cannot reach'));
      expect(m('internal'), contains('went wrong'));
    });
  });

  group('RateJobScreen', () {
    testWidgets('needs a star, then sends rating and comment', (tester) async {
      final repo = FakeFeedbackRepository();
      await _show(tester, const RateJobScreen(bookingId: 'b1'), repo);

      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

      await tester.tap(find.byKey(const Key('star-4')));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'Very tidy work');
      await tester.tap(find.text('Submit review'));
      await _settle(tester);
      expect(repo.sentReview?.rating, 4);
      expect(repo.sentReview?.comment, 'Very tidy work');
    });

    testWidgets('an existing review is shown instead of the form', (tester) async {
      final repo = FakeFeedbackRepository()
        ..review = const Review(bookingId: 'b1', rating: 5, comment: 'Done well');
      await _show(tester, const RateJobScreen(bookingId: 'b1'), repo);
      expect(find.text('You already rated this job.'), findsOneWidget);
      expect(find.text('Done well'), findsOneWidget);
      expect(find.text('Submit review'), findsNothing);
    });

    testWidgets('a server refusal is shown', (tester) async {
      final repo = FakeFeedbackRepository()
        ..error = FirebaseFunctionsException(message: 'You can rate a job after it is completed.', code: 'failed-precondition');
      await _show(tester, const RateJobScreen(bookingId: 'b1'), repo);
      await tester.tap(find.byKey(const Key('star-5')));
      await _settle(tester);
      await tester.tap(find.text('Submit review'));
      await _settle(tester);
      expect(find.text('You can rate a job after it is completed.'), findsOneWidget);
    });
  });

  group('ReportProblemScreen', () {
    testWidgets('checks the form, then sends', (tester) async {
      final repo = FakeFeedbackRepository();
      await _show(tester, const ReportProblemScreen(bookingId: 'b1'), repo);

      await tester.tap(find.text('Send report'));
      await _settle(tester);
      expect(find.text('Choose what the problem is'), findsOneWidget);
      expect(repo.sentComplaint, isNull);

      await tester.tap(find.byType(DropdownButtonFormField<ComplaintReason>));
      await _settle(tester);
      await tester.tap(find.text('Poor quality of work').last);
      await _settle(tester);
      await tester.enterText(find.byType(TextFormField), 'The pipe still leaks after the repair.');
      await tester.tap(find.text('Send report'));
      await _settle(tester);
      expect(repo.sentComplaint?.reason, ComplaintReason.poorQuality);
      expect(repo.sentComplaint?.description, 'The pipe still leaks after the repair.');
    });

    testWidgets('a short description is refused', (tester) async {
      final repo = FakeFeedbackRepository();
      await _show(tester, const ReportProblemScreen(bookingId: 'b1'), repo);
      await tester.tap(find.byType(DropdownButtonFormField<ComplaintReason>));
      await _settle(tester);
      await tester.tap(find.text('Safety concern').last);
      await _settle(tester);
      await tester.enterText(find.byType(TextFormField), 'bad');
      await tester.tap(find.text('Send report'));
      await _settle(tester);
      expect(find.textContaining('at least'), findsOneWidget);
      expect(repo.sentComplaint, isNull);
    });

    testWidgets('an earlier report is shown instead of the form', (tester) async {
      final repo = FakeFeedbackRepository()
        ..myComplaint = const Complaint(id: 'b1_c1', bookingId: 'b1', status: 'open');
      await _show(tester, const ReportProblemScreen(bookingId: 'b1'), repo);
      expect(find.text('You already reported this booking.'), findsOneWidget);
      expect(find.text('Send report'), findsNothing);
    });
  });

  group('BookingFeedbackActions', () {
    testWidgets('customer of a completed job can rate and report', (tester) async {
      final router = await _show(
        tester,
        BookingFeedbackActions(booking: _booking(BookingStatus.completed), viewer: UserRole.customer),
        FakeFeedbackRepository(),
      );
      expect(find.text('Rate this job'), findsOneWidget);
      expect(find.text('Report a problem'), findsOneWidget);
      await tester.tap(find.text('Rate this job'));
      await _settle(tester);
      expect(find.text('rate page'), findsOneWidget);
      expect(router.state.matchedLocation, '/customer/bookings/b1/review');
    });

    testWidgets('shows the existing rating and the admin reply', (tester) async {
      final repo = FakeFeedbackRepository()
        ..review = const Review(bookingId: 'b1', rating: 4, comment: 'Nice')
        ..myComplaint = const Complaint(
            id: 'b1_c1', bookingId: 'b1', status: 'resolved', resolution: 'We refunded you.');
      await _show(
        tester,
        BookingFeedbackActions(booking: _booking(BookingStatus.completed), viewer: UserRole.customer),
        repo,
      );
      expect(find.text('Rate this job'), findsNothing);
      expect(find.text('Your rating'), findsOneWidget);
      expect(find.text('Report a problem'), findsNothing);
      expect(find.text('Your report: Resolved'), findsOneWidget);
      expect(find.textContaining('We refunded you.'), findsOneWidget);
    });

    testWidgets('a provider can report but never rate', (tester) async {
      final router = await _show(
        tester,
        BookingFeedbackActions(booking: _booking(BookingStatus.completed), viewer: UserRole.provider),
        FakeFeedbackRepository(),
      );
      expect(find.text('Rate this job'), findsNothing);
      await tester.tap(find.text('Report a problem'));
      await _settle(tester);
      expect(router.state.matchedLocation, '/provider/requests/b1/report');
    });

    testWidgets('nothing for a request that is only waiting', (tester) async {
      await _show(
        tester,
        BookingFeedbackActions(booking: _booking(BookingStatus.requested), viewer: UserRole.customer),
        FakeFeedbackRepository(),
      );
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('a customer cannot rate a job that is not completed', (tester) async {
      await _show(
        tester,
        BookingFeedbackActions(booking: _booking(BookingStatus.inProgress), viewer: UserRole.customer),
        FakeFeedbackRepository(),
      );
      expect(find.text('Rate this job'), findsNothing);
      expect(find.text('Report a problem'), findsOneWidget);
    });
  });

  group('ProviderReviews', () {
    testWidgets('lists reviews or says there are none', (tester) async {
      await _show(
        tester,
        const ProviderReviews(providerId: 'p1'),
        FakeFeedbackRepository()
          ..providerReviews = [
            Review(bookingId: 'b1', rating: 5, customerName: 'Ali', comment: 'Excellent',
                createdAt: DateTime(2026, 12, 3)),
            const Review(bookingId: 'b2', rating: 3, customerName: 'Zain'),
          ],
      );
      expect(find.text('Ali'), findsOneWidget);
      expect(find.text('Excellent'), findsOneWidget);
      expect(find.text('03/12/2026'), findsOneWidget);
      expect(find.text('Zain'), findsOneWidget);

      await _show(tester, const ProviderReviews(providerId: 'p1'), FakeFeedbackRepository());
      expect(find.text('No reviews yet.'), findsOneWidget);
    });

    testWidgets('only the latest are shown', (tester) async {
      await _show(
        tester,
        const ProviderReviews(providerId: 'p1', limit: 2),
        FakeFeedbackRepository()
          ..providerReviews = [
            for (var i = 0; i < 4; i++) Review(bookingId: 'b$i', rating: 5, customerName: 'N$i'),
          ],
      );
      expect(find.text('N0'), findsOneWidget);
      expect(find.text('N3'), findsNothing);
      expect(find.text('Showing the latest 2 reviews.'), findsOneWidget);
    });
  });

  group('SettingsScreen', () {
    testWidgets('shows the account and opens edit profile', (tester) async {
      final router = await _show(tester, const SettingsScreen(), FakeFeedbackRepository(), auth: _FakeAuth());
      expect(find.text('Ali Khan'), findsOneWidget);
      expect(find.text('ali@example.com'), findsOneWidget);
      await tester.tap(find.text('Edit profile'));
      await _settle(tester);
      expect(router.state.matchedLocation, '/customer/profile/edit');
    });

    testWidgets('password reset asks first, then emails the link', (tester) async {
      final auth = _FakeAuth();
      await _show(tester, const SettingsScreen(), FakeFeedbackRepository(), auth: auth);
      await tester.tap(find.text('Change password'));
      await _settle(tester);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(auth.resetEmail, isNull);

      await tester.tap(find.text('Change password'));
      await _settle(tester);
      await tester.tap(find.text('Send link'));
      await _settle(tester);
      expect(auth.resetEmail, 'ali@example.com');
      expect(find.text('Check your email for the reset link.'), findsOneWidget);
    });

    testWidgets('sign out asks first', (tester) async {
      final auth = _FakeAuth();
      await _show(tester, const SettingsScreen(), FakeFeedbackRepository(), auth: auth);
      await tester.tap(find.text('Sign out'));
      await _settle(tester);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(auth.signOuts, 0);

      await tester.tap(find.text('Sign out'));
      await _settle(tester);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Sign out')));
      await _settle(tester);
      expect(auth.signOuts, 1);
    });
  });

  group('AdminComplaintsScreen', () {
    final open = const Complaint(
      id: 'b1_c1', bookingId: 'b1', reporterRole: 'customer', reason: ComplaintReason.noShow,
      description: 'Nobody came to my house.',
    );
    final done = const Complaint(
      id: 'b2_c1', bookingId: 'b2', reporterRole: 'provider', reason: ComplaintReason.rudeBehavior,
      description: 'The customer shouted.', status: 'resolved', resolution: 'Warned the customer.',
    );

    testWidgets('shows open complaints first and filters by status', (tester) async {
      final repo = FakeFeedbackRepository()..complaints = [open, done];
      await _show(tester, const AdminComplaintsScreen(), repo);
      expect(find.text('Nobody came to my house.'), findsOneWidget);
      expect(find.text('The customer shouted.'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Resolved'));
      await _settle(tester);
      expect(repo.lastStatusFilter, 'resolved');
      expect(find.text('Admin note: Warned the customer.'), findsOneWidget);
      // A closed complaint cannot be closed again.
      expect(find.text('Resolve'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await _settle(tester);
      expect(repo.lastStatusFilter, isNull);
      expect(find.byType(Card), findsNWidgets(2));
    });

    testWidgets('resolving needs a note', (tester) async {
      final repo = FakeFeedbackRepository()..complaints = [open];
      await _show(tester, const AdminComplaintsScreen(), repo);
      await tester.tap(find.widgetWithText(FilledButton, 'Resolve'));
      await _settle(tester);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Resolve')));
      await _settle(tester);
      expect(repo.resolution, isNull, reason: 'an empty note must not be sent');

      await tester.enterText(find.byType(TextFormField), 'We contacted the provider.');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Resolve')));
      await _settle(tester);
      expect(repo.resolution?.id, 'b1_c1');
      expect(repo.resolution?.resolved, isTrue);
      expect(repo.resolution?.note, 'We contacted the provider.');
    });

    testWidgets('dismissing sends resolved false', (tester) async {
      final repo = FakeFeedbackRepository()..complaints = [open];
      await _show(tester, const AdminComplaintsScreen(), repo);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Dismiss'));
      await _settle(tester);
      await tester.enterText(find.byType(TextFormField), 'No rule was broken here.');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Dismiss')));
      await _settle(tester);
      expect(repo.resolution?.resolved, isFalse);
    });

    testWidgets('View booking opens the booking page', (tester) async {
      final repo = FakeFeedbackRepository()..complaints = [open];
      final router = await _show(tester, const AdminComplaintsScreen(), repo);
      await tester.tap(find.text('View booking'));
      await _settle(tester);
      expect(router.state.matchedLocation, '/bookings/b1');
    });
  });
}
