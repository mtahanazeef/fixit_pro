import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
import 'package:fixit_pro/core/provider_profile/verification_status.dart';
import 'package:fixit_pro/mobile/features/home/presentation/provider_home_screen.dart';
import 'package:fixit_pro/mobile/features/provider/presentation/professional_profile_screen.dart';
import 'package:fixit_pro/mobile/features/provider/presentation/verification_screen.dart';

import 'provider_fakes.dart';

const _user = UserProfile(
  uid: 'u1',
  fullName: 'Sara Ahmed',
  email: 'sara@example.com',
  phone: '03001234567',
  role: UserRole.provider,
);

const _categories = [
  ServiceCategory(id: 'plumbing', name: 'Plumbing', sortOrder: 0),
  ServiceCategory(id: 'electrical', name: 'Electrical', sortOrder: 1),
];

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
  Widget screen, {
  required ProviderProfile profile,
  FakeProviderRepository? repo,
}) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(
        (ref) => Stream.value(
          const AuthSession(
            uid: 'u1',
            emailVerified: true,
            role: UserRole.provider,
          ),
        ),
      ),
      userProfileProvider.overrideWith((ref) => Stream<UserProfile?>.value(_user)),
      providerBookingsProvider.overrideWith((ref) => Stream.value(<Booking>[])),
      providerProfileProvider.overrideWith(
        (ref) => Stream<ProviderProfile?>.value(profile),
      ),
      serviceCategoriesProvider.overrideWith(
        (ref) => Stream<List<ServiceCategory>>.value(_categories),
      ),
      if (repo != null) providerRepositoryProvider.overrideWithValue(repo),
    ],
    child: _Harness(home: screen),
  );
}

Future<void> _show(WidgetTester tester, Widget app) async {
  // A tall screen, so the whole form is visible without scrolling.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

ProviderProfile _withStatus(VerificationStatus status, {String? reason}) {
  final base = completeProfile();
  return ProviderProfile(
    providerId: base.providerId,
    description: base.description,
    experienceYears: base.experienceYears,
    skills: base.skills,
    serviceAreas: base.serviceAreas,
    categoryIds: base.categoryIds,
    verificationDocuments: base.verificationDocuments,
    status: status,
    rejectionReason: reason,
  );
}

bool _enabled(WidgetTester tester, Finder finder) =>
    tester.widget<FilledButton>(finder).onPressed != null;

void main() {
  group('Provider home', () {
    testWidgets('a new provider is asked to finish their profile', (tester) async {
      await _show(
        tester,
        _app(const ProviderHomeScreen(),
            profile: const ProviderProfile(providerId: 'u1')),
      );
      expect(find.text('Welcome, Sara Ahmed'), findsOneWidget);
      expect(find.text('Finish your profile'), findsOneWidget);
      expect(find.text('Complete profile'), findsOneWidget);
    });

    testWidgets('a submitted profile shows that it is under review', (tester) async {
      await _show(
        tester,
        _app(const ProviderHomeScreen(),
            profile: _withStatus(VerificationStatus.submitted)),
      );
      expect(find.text('Under review'), findsOneWidget);
      expect(find.text('Complete profile'), findsNothing);
    });

    testWidgets('an approved provider sees the verified message', (tester) async {
      await _show(
        tester,
        _app(const ProviderHomeScreen(),
            profile: _withStatus(VerificationStatus.approved)),
      );
      expect(find.text('You are verified'), findsOneWidget);
    });

    testWidgets('a rejected provider sees the admin reason', (tester) async {
      await _show(
        tester,
        _app(const ProviderHomeScreen(),
            profile: _withStatus(VerificationStatus.rejected,
                reason: 'CNIC photo is blurry')),
      );
      expect(find.text('Changes needed'), findsOneWidget);
      expect(find.text('CNIC photo is blurry'), findsOneWidget);
      expect(find.text('Fix and resubmit'), findsOneWidget);
    });
  });

  group('Verification screen', () {
    testWidgets('an incomplete profile lists what is missing and blocks sending',
        (tester) async {
      await _show(
        tester,
        _app(const VerificationScreen(),
            profile: const ProviderProfile(providerId: 'u1')),
      );
      expect(find.text('At least one skill'), findsOneWidget);
      expect(find.text('CNIC (front) photo'), findsOneWidget);
      expect(
        _enabled(tester, find.widgetWithText(FilledButton, 'Send for review')),
        isFalse,
      );
    });

    testWidgets('a complete profile can be sent for review', (tester) async {
      final repo = FakeProviderRepository();
      await _show(
        tester,
        _app(const VerificationScreen(), profile: completeProfile(), repo: repo),
      );
      expect(find.text('Everything is ready to send'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Send for review'));
      await _settle(tester);

      expect(repo.submitCount, 1);
      expect(find.text('Sent for review'), findsOneWidget);
    });

    testWidgets('a failed submit shows the error', (tester) async {
      final repo = FakeProviderRepository()..error = StateError('x');
      await _show(
        tester,
        _app(const VerificationScreen(), profile: completeProfile(), repo: repo),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Send for review'));
      await _settle(tester);
      expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    });

    testWidgets('shows which documents are uploaded', (tester) async {
      await _show(
        tester,
        _app(const VerificationScreen(), profile: completeProfile()),
      );
      expect(find.text('Uploaded'), findsNWidgets(2));
      expect(find.text('Not uploaded'), findsOneWidget); // certificate
      expect(find.text('Replace'), findsNWidgets(2));
      expect(find.text('Upload'), findsOneWidget);
    });

    testWidgets('a submitted profile is locked', (tester) async {
      await _show(
        tester,
        _app(const VerificationScreen(),
            profile: _withStatus(VerificationStatus.submitted)),
      );
      expect(find.text('Under review'), findsOneWidget);
      expect(find.text('Send for review'), findsNothing);
      expect(find.text('Replace'), findsNothing);
      expect(find.text('Upload'), findsNothing);
    });
  });

  group('Professional profile screen', () {
    testWidgets('starts with the saved values', (tester) async {
      await _show(
        tester,
        _app(const ProfessionalProfileScreen(), profile: completeProfile()),
      );
      expect(find.text('Ten years of home plumbing and pipe repair work.'),
          findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('Pipe fitting'), findsOneWidget);
      expect(find.text('Lahore'), findsOneWidget);
      expect(find.text('Plumbing'), findsOneWidget);
      expect(find.text('Electrical'), findsOneWidget);
    });

    testWidgets('validates the years before saving', (tester) async {
      final repo = FakeProviderRepository();
      await _show(
        tester,
        _app(const ProfessionalProfileScreen(),
            profile: completeProfile(), repo: repo),
      );
      await tester.enterText(find.byType(TextFormField).at(1), '99');
      await tester.tap(find.text('Save profile'));
      await _settle(tester);

      expect(find.text('Enter a number from 0 to 60'), findsOneWidget);
      expect(repo.savedUid, isNull);
    });

    testWidgets('saves cleaned values, a new skill and a new category',
        (tester) async {
      final repo = FakeProviderRepository();
      await _show(
        tester,
        _app(const ProfessionalProfileScreen(),
            profile: completeProfile(), repo: repo),
      );

      await tester.enterText(find.byType(TextFormField).at(0), '  Plumber and fixer ');
      await tester.enterText(find.byType(TextFormField).at(1), '12');
      await tester.enterText(find.byType(TextField).at(2), 'Leak repair');
      await tester.tap(find.byTooltip('Add').first);
      await _settle(tester);
      await tester.tap(find.text('Electrical'));
      await _settle(tester);
      await tester.tap(find.text('Save profile'));
      await _settle(tester);

      expect(repo.savedUid, 'u1');
      expect(repo.savedDescription, 'Plumber and fixer');
      expect(repo.savedYears, 12);
      expect(repo.savedSkills, ['Pipe fitting', 'Leak repair']);
      expect(repo.savedAreas, ['Lahore']);
      expect(repo.savedCategoryIds, ['plumbing', 'electrical']);
      expect(find.text('Profile saved'), findsOneWidget);
    });

    testWidgets('a profile under review cannot be edited', (tester) async {
      await _show(
        tester,
        _app(const ProfessionalProfileScreen(),
            profile: _withStatus(VerificationStatus.submitted)),
      );
      expect(find.textContaining('under review'), findsOneWidget);
      expect(
        _enabled(tester, find.widgetWithText(FilledButton, 'Save profile')),
        isFalse,
      );
    });

    testWidgets('an approved provider cannot change categories', (tester) async {
      await _show(
        tester,
        _app(const ProfessionalProfileScreen(),
            profile: _withStatus(VerificationStatus.approved)),
      );
      final chip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Electrical'),
      );
      expect(chip.onSelected, isNull);
      expect(
        _enabled(tester, find.widgetWithText(FilledButton, 'Save profile')),
        isTrue,
      );
    });
  });
}
