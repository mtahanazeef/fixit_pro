import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/core/profile/user_profile.dart';
import 'package:fixit_pro/mobile/features/profile/presentation/edit_profile_screen.dart';
import 'package:fixit_pro/mobile/features/profile/presentation/profile_screen.dart';

import 'fakes.dart';

const _profile = UserProfile(
  uid: 'u1',
  fullName: 'Ali Khan',
  email: 'ali@example.com',
  phone: '03001234567',
  role: UserRole.customer,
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

Widget _app(Widget screen, {FakeProfileRepository? repo}) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(
        (ref) => Stream.value(
          const AuthSession(
            uid: 'u1',
            emailVerified: true,
            role: UserRole.customer,
          ),
        ),
      ),
      userProfileProvider.overrideWith(
        (ref) => Stream<UserProfile?>.value(_profile),
      ),
      if (repo != null) profileRepositoryProvider.overrideWithValue(repo),
    ],
    child: _Harness(home: screen),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('Profile screen shows the user details', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const ProfileScreen()));
    await _settle(tester);

    expect(find.text('Ali Khan'), findsOneWidget);
    expect(find.text('ali@example.com'), findsOneWidget);
    expect(find.text('03001234567'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text('AK'), findsOneWidget); // initials, no photo yet
    expect(find.text('Edit profile'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('Edit screen starts with the current values', (tester) async {
    await tester.pumpWidget(_app(const EditProfileScreen()));
    await _settle(tester);

    expect(find.text('Ali Khan'), findsOneWidget);
    expect(find.text('03001234567'), findsOneWidget);
    expect(find.text('Save changes'), findsOneWidget);
  });

  testWidgets('Edit screen validates before saving', (tester) async {
    final repo = FakeProfileRepository();
    await tester.pumpWidget(_app(const EditProfileScreen(), repo: repo));
    await _settle(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '');
    await tester.enterText(find.byType(TextFormField).at(1), '123');
    await tester.tap(find.text('Save changes'));
    await _settle(tester);

    expect(find.text('Enter your full name'), findsOneWidget);
    expect(find.text('Enter a valid phone number'), findsOneWidget);
    expect(repo.savedFullName, isNull);
  });

  testWidgets('Edit screen saves cleaned values', (tester) async {
    final repo = FakeProfileRepository();
    await tester.pumpWidget(_app(const EditProfileScreen(), repo: repo));
    await _settle(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '  Ali   Raza ');
    await tester.enterText(find.byType(TextFormField).at(1), '0300 111-2222');
    await tester.tap(find.text('Save changes'));
    await _settle(tester);

    expect(repo.savedUid, 'u1');
    expect(repo.savedFullName, 'Ali Raza');
    expect(repo.savedPhone, '03001112222');
    expect(find.text('Profile updated'), findsOneWidget);
  });
}
