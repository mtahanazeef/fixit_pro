import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/discovery/discovery_providers.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/core/profile/user_profile.dart';
import 'package:fixit_pro/core/provider_profile/provider_providers.dart';
import 'package:fixit_pro/core/provider_profile/service_category.dart';
import 'package:fixit_pro/mobile/features/discovery/presentation/category_providers_screen.dart';
import 'package:fixit_pro/mobile/features/discovery/presentation/provider_details_screen.dart';
import 'package:fixit_pro/mobile/features/discovery/presentation/search_screen.dart';
import 'package:fixit_pro/mobile/features/home/presentation/customer_home_screen.dart';

import 'discovery_fakes.dart';

const _categories = [
  ServiceCategory(id: 'plumbing', name: 'Plumbing', sortOrder: 0),
  ServiceCategory(id: 'electrical', name: 'Electrical', sortOrder: 1),
];

const _user = UserProfile(
  uid: 'c1',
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

Widget _app(Widget screen, FakeDiscoveryRepository repo) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(
        (ref) => Stream.value(
          const AuthSession(
            uid: 'c1',
            emailVerified: true,
            role: UserRole.customer,
          ),
        ),
      ),
      userProfileProvider.overrideWith((ref) => Stream<UserProfile?>.value(_user)),
      serviceCategoriesProvider.overrideWith(
        (ref) => Stream<List<ServiceCategory>>.value(_categories),
      ),
      discoveryRepositoryProvider.overrideWithValue(repo),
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

/// Long enough for the filter sheet to finish sliding in or out (about
/// 250 ms). Not pumpAndSettle, which can hang on a focused text field.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('Customer home', () {
    testWidgets('shows the search box and every category', (tester) async {
      await _show(tester, _app(const CustomerHomeScreen(), FakeDiscoveryRepository([])));
      expect(find.text('Welcome, Ali Khan'), findsOneWidget);
      expect(find.text('Search providers'), findsOneWidget);
      expect(find.text('Plumbing'), findsOneWidget);
      expect(find.text('Electrical'), findsOneWidget);
    });
  });

  group('Category screen', () {
    testWidgets('lists only providers of that category, best rated first',
        (tester) async {
      final repo = FakeDiscoveryRepository([sara, bilal, newcomer]);
      await _show(
        tester,
        _app(const CategoryProvidersScreen(categoryId: 'plumbing'), repo),
      );
      expect(repo.lastCategoryId, 'plumbing');
      expect(find.text('Plumbing'), findsOneWidget); // title
      expect(find.text('Sara Ahmed'), findsOneWidget);
      expect(find.text('Bilal Khan'), findsOneWidget);
      expect(find.text('Ali Raza'), findsNothing);
      expect(find.textContaining('2 providers'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Sara Ahmed')).dy,
        lessThan(tester.getTopLeft(find.text('Bilal Khan')).dy),
      );
    });

    testWidgets('says so when a category has no providers', (tester) async {
      await _show(
        tester,
        _app(const CategoryProvidersScreen(categoryId: 'plumbing'),
            FakeDiscoveryRepository([newcomer])),
      );
      expect(find.text('No providers are available here yet.'), findsOneWidget);
    });
  });

  group('Search screen', () {
    testWidgets('searching narrows the list and can be cleared', (tester) async {
      await _show(
        tester,
        _app(const SearchScreen(), FakeDiscoveryRepository([sara, bilal, newcomer])),
      );
      expect(find.byType(Card), findsNWidgets(3));

      await tester.enterText(find.byType(TextField), 'wiring');
      await _settle(tester);
      expect(find.text('Bilal Khan'), findsOneWidget);
      expect(find.text('Sara Ahmed'), findsNothing);

      await tester.tap(find.byTooltip('Clear search'));
      await _settle(tester);
      expect(find.byType(Card), findsNWidgets(3));
    });

    testWidgets('shows a message when nothing matches', (tester) async {
      await _show(
        tester,
        _app(const SearchScreen(), FakeDiscoveryRepository([sara])),
      );
      await tester.enterText(find.byType(TextField), 'zzz');
      await _settle(tester);
      expect(find.text('No providers match your search or filters.'), findsOneWidget);
    });

    testWidgets('the filter sheet narrows by rating and can be reset',
        (tester) async {
      await _show(
        tester,
        _app(const SearchScreen(), FakeDiscoveryRepository([sara, bilal, newcomer])),
      );

      await tester.tap(find.byTooltip('Filters'));
      await _settle(tester);
      await tester.tap(find.text('4+ stars'));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await _settle(tester);

      expect(find.text('Sara Ahmed'), findsOneWidget);
      expect(find.text('Bilal Khan'), findsNothing);
      expect(find.text('Ali Raza'), findsNothing);

      await tester.tap(find.byTooltip('Filters'));
      await _settle(tester);
      await tester.tap(find.text('Reset'));
      await _settle(tester);
      expect(find.byType(Card), findsNWidgets(3));
    });

    testWidgets('the filter sheet narrows by service area', (tester) async {
      await _show(
        tester,
        _app(const SearchScreen(), FakeDiscoveryRepository([sara, bilal, newcomer])),
      );
      await tester.tap(find.byTooltip('Filters'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField).last, 'gulberg');
      await tester.tap(find.text('Apply'));
      await _settle(tester);

      expect(find.text('Bilal Khan'), findsOneWidget);
      expect(find.text('Sara Ahmed'), findsNothing);
    });
  });

  group('Provider details', () {
    testWidgets('shows the public profile', (tester) async {
      await _show(
        tester,
        _app(const ProviderDetailsScreen(providerId: 'p1'),
            FakeDiscoveryRepository([sara])),
      );
      expect(find.text('Sara Ahmed'), findsOneWidget);
      expect(find.text('Ten years of home plumbing and pipe repair work.'),
          findsOneWidget);
      expect(find.text('10 years of experience'), findsOneWidget);
      expect(find.text('40 jobs completed'), findsOneWidget);
      expect(find.text('Plumbing'), findsOneWidget); // category name, not id
      expect(find.text('Pipe fitting'), findsOneWidget);
      expect(find.text('Johar Town'), findsOneWidget);
      expect(find.text('Book now'), findsOneWidget);
    });

    testWidgets('a provider who is not listed shows a message', (tester) async {
      await _show(
        tester,
        _app(const ProviderDetailsScreen(providerId: 'zzz'),
            FakeDiscoveryRepository([sara])),
      );
      expect(find.text('This provider is no longer available.'), findsOneWidget);
    });
  });
}
