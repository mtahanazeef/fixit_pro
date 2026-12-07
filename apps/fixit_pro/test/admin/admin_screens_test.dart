import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/admin/features/auth/admin_login_screen.dart';
import 'package:fixit_pro/admin/features/bookings/admin_booking_screen.dart';
import 'package:fixit_pro/admin/features/bookings/admin_bookings_screen.dart';
import 'package:fixit_pro/admin/features/categories/admin_categories_screen.dart';
import 'package:fixit_pro/admin/features/overview/admin_overview_screen.dart';
import 'package:fixit_pro/admin/features/providers/provider_queue_screen.dart';
import 'package:fixit_pro/admin/features/providers/provider_review_screen.dart';
import 'package:fixit_pro/admin/features/users/admin_users_screen.dart';
import 'package:fixit_pro/core/admin/admin_models.dart';
import 'package:fixit_pro/core/admin/admin_providers.dart';
import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking_event.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/provider_profile/verification_status.dart';

import 'admin_fakes.dart';

/// Lets streams and futures deliver their values.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _show(
  WidgetTester tester,
  Widget screen, {
  FakeAdminRepository? repo,
  FakeAuthRepository? auth,
  Stream<AuthSession>? session,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(repo ?? FakeAdminRepository()),
        if (auth != null) authRepositoryProvider.overrideWithValue(auth),
        sessionProvider.overrideWith((ref) => session ?? Stream.value(AuthSession.signedOut)),
      ],
      child: MaterialApp(home: Scaffold(body: _Watch(screen))),
    ),
  );
  await _settle(tester);
}

/// Keeps the session stream alive, like the real router does.
class _Watch extends ConsumerWidget {
  const _Watch(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionProvider);
    return child;
  }
}

void main() {
  group('login', () {
    testWidgets('checks the fields before calling the server', (tester) async {
      final auth = FakeAuthRepository();
      await _show(tester, const AdminLoginScreen(), auth: auth);
      await tester.tap(find.text('Sign in'));
      await _settle(tester);
      expect(find.text('Enter your email'), findsOneWidget);
      expect(auth.signedInEmail, isNull);
    });

    testWidgets('signs in with the typed email', (tester) async {
      final auth = FakeAuthRepository();
      await _show(tester, const AdminLoginScreen(), auth: auth);
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), ' admin@fixit.test ');
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'Secret123');
      await tester.tap(find.text('Sign in'));
      await _settle(tester);
      expect(auth.signedInEmail, 'admin@fixit.test');
    });

    testWidgets('a signed-in non-admin is signed out with a message', (tester) async {
      final auth = FakeAuthRepository();
      await _show(
        tester,
        const AdminLoginScreen(),
        auth: auth,
        session: Stream.value(
          const AuthSession(uid: 'c1', emailVerified: true, role: UserRole.customer),
        ),
      );
      expect(auth.signOutCount, 1);
      expect(find.text('This account is not an administrator.'), findsOneWidget);
    });
  });

  group('overview', () {
    testWidgets('shows the counts', (tester) async {
      final repo = FakeAdminRepository()
        ..counts = const AdminCounts(
          customers: 12, providers: 7, pendingReviews: 3,
          bookings: 40, activeBookings: 5, completedBookings: 21,
        );
      await _show(tester, const AdminOverviewScreen(), repo: repo);
      for (final n in ['12', '7', '3', '40', '5', '21']) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
    });
  });

  group('provider reviews', () {
    testWidgets('queue lists submissions, or says it is empty', (tester) async {
      await _show(tester, const ProviderQueueScreen(),
          repo: FakeAdminRepository()..submissions = [submission()]);
      expect(find.text('Sara Ahmed'), findsOneWidget);
      expect(find.textContaining('10 years'), findsOneWidget);

      await _show(tester, const ProviderQueueScreen());
      expect(find.text('No providers are waiting for review.'), findsOneWidget);
    });

    testWidgets('approve asks first, then sends the decision', (tester) async {
      final repo = FakeAdminRepository()..submissions = [submission()];
      await _show(tester, const ProviderReviewScreen(providerId: 'p1'), repo: repo);

      await tester.tap(find.text('Approve').first);
      await _settle(tester);
      expect(find.text('Approve this provider?'), findsOneWidget);
      expect(repo.reviewedId, isNull);

      await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Approve')));
      await _settle(tester);
      expect((repo.reviewedId, repo.reviewApprove), ('p1', true));
    });

    testWidgets('reject needs a reason', (tester) async {
      final repo = FakeAdminRepository()..submissions = [submission()];
      await _show(tester, const ProviderReviewScreen(providerId: 'p1'), repo: repo);

      await tester.tap(find.text('Reject').first);
      await _settle(tester);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Reject')));
      await _settle(tester);
      expect(repo.reviewedId, isNull, reason: 'empty reason must not be sent');

      await tester.enterText(find.byType(TextFormField).last, 'The CNIC photo is blurry.');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Reject')));
      await _settle(tester);
      expect((repo.reviewApprove, repo.reviewReason), (false, 'The CNIC photo is blurry.'));
    });

    testWidgets('no buttons once a provider is already decided', (tester) async {
      final repo = FakeAdminRepository()
        ..submissions = [submission(status: VerificationStatus.approved)];
      await _show(tester, const ProviderReviewScreen(providerId: 'p1'), repo: repo);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
    });

    testWidgets('unknown provider', (tester) async {
      await _show(tester, const ProviderReviewScreen(providerId: 'nope'));
      expect(find.text('Provider not found.'), findsOneWidget);
    });
  });

  group('users', () {
    FakeAdminRepository repo() => FakeAdminRepository()..users = [ali, sara, suspended, root];

    testWidgets('lists everyone and filters by role and search', (tester) async {
      await _show(tester, const AdminUsersScreen(), repo: repo());
      expect(find.text('Ali Khan'), findsOneWidget);
      expect(find.text('FixIt Admin'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zain');
      await _settle(tester);
      expect(find.text('Zain Blocked'), findsOneWidget);
      expect(find.text('Ali Khan'), findsNothing);

      await tester.enterText(find.byType(TextField), 'nobody');
      await _settle(tester);
      expect(find.text('No users match.'), findsOneWidget);
    });

    testWidgets('suspend asks first', (tester) async {
      final r = repo();
      await _show(tester, const AdminUsersScreen(), repo: r);
      await tester.tap(find.text('Suspend').first);
      await _settle(tester);
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(r.activeUid, isNull);

      await tester.tap(find.text('Suspend').first);
      await _settle(tester);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Suspend')));
      await _settle(tester);
      expect(r.activeValue, isFalse);
    });

    testWidgets('a suspended user can be restored; admins have no button', (tester) async {
      final r = repo();
      await _show(tester, const AdminUsersScreen(), repo: r);
      // Three non-admin users, one admin: three buttons in total.
      expect(find.byType(OutlinedButton), findsNWidgets(3));

      await tester.tap(find.text('Restore'));
      await _settle(tester);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Restore')));
      await _settle(tester);
      expect((r.activeUid, r.activeValue), ('c2', true));
    });
  });

  group('categories', () {
    testWidgets('add checks the form, then saves a new category', (tester) async {
      final repo = FakeAdminRepository()
        ..categories = const [AdminCategory(id: 'plumbing', name: 'Plumbing', sortOrder: 1)];
      await _show(tester, const AdminCategoriesScreen(), repo: repo);
      expect(find.text('Plumbing'), findsOneWidget);

      await tester.tap(find.text('Add category'));
      await _settle(tester);
      await tester.tap(find.text('Save'));
      await _settle(tester);
      expect(repo.savedCategory, isNull);

      await tester.enterText(find.widgetWithText(TextFormField, 'Id'), 'ac-repair');
      await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'AC Repair');
      await tester.enterText(find.widgetWithText(TextFormField, 'Order'), '4');
      await tester.tap(find.text('Save'));
      await _settle(tester);
      expect(repo.savedCategory, {
        'id': 'ac-repair', 'name': 'AC Repair', 'sortOrder': 4, 'isActive': true, 'isNew': true,
      });
    });

    testWidgets('a server refusal stays in the dialog', (tester) async {
      final repo = FakeAdminRepository()..error = StateError('x');
      await _show(tester, const AdminCategoriesScreen(), repo: repo);
      await tester.tap(find.text('Add category'));
      await _settle(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Id'), 'ac-repair');
      await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'AC Repair');
      await tester.enterText(find.widgetWithText(TextFormField, 'Order'), '4');
      await tester.tap(find.text('Save'));
      await _settle(tester);
      expect(find.textContaining('went wrong'), findsOneWidget);
      expect(find.text('Edit category'), findsNothing);
      expect(find.text('Add category'), findsWidgets);
    });
  });

  group('bookings', () {
    final all = [
      booking('b1', BookingStatus.requested),
      booking('b2', BookingStatus.completed, price: 4500),
    ];

    testWidgets('list can be filtered by status', (tester) async {
      final repo = FakeAdminRepository()..bookings = all;
      await _show(tester, const AdminBookingsScreen(), repo: repo);
      expect(find.byType(ListTile), findsNWidgets(2));

      await tester.tap(find.widgetWithText(ChoiceChip, BookingStatus.completed.label));
      await _settle(tester);
      expect(repo.lastStatusFilter, BookingStatus.completed);
      expect(find.byType(ListTile), findsOneWidget);
    });

    testWidgets('details are read only and show the history', (tester) async {
      final repo = FakeAdminRepository()
        ..bookings = all
        ..events = const [BookingEvent(eventId: 'e1', status: BookingStatus.requested)];
      await _show(tester, const AdminBookingScreen(bookingId: 'b2'), repo: repo);
      expect(find.textContaining('kitchen sink'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
    });

    testWidgets('unknown booking', (tester) async {
      await _show(tester, const AdminBookingScreen(bookingId: 'zzz'));
      expect(find.textContaining('not found'), findsOneWidget);
    });
  });
}
