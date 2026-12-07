import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/discovery/discovery_providers.dart';
import 'package:fixit_pro/core/discovery/provider_listing.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/provider_profile/provider_providers.dart';
import 'package:fixit_pro/core/provider_profile/service_category.dart';
import 'package:fixit_pro/mobile/features/discovery/presentation/provider_details_screen.dart';
import 'package:fixit_pro/mobile/features/discovery/presentation/widgets/provider_card.dart';

import 'discovery_fakes.dart';

const _paused = ProviderListing(
  providerId: 'p9',
  fullName: 'Zain Paused',
  categoryIds: ['plumbing'],
  isAvailable: false,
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

Widget _app(Widget screen, FakeDiscoveryRepository repo) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(
        (ref) => Stream.value(
          const AuthSession(uid: 'c1', emailVerified: true, role: UserRole.customer),
        ),
      ),
      serviceCategoriesProvider.overrideWith(
        (ref) => Stream<List<ServiceCategory>>.value(
          const [ServiceCategory(id: 'plumbing', name: 'Plumbing', sortOrder: 0)],
        ),
      ),
      discoveryRepositoryProvider.overrideWithValue(repo),
    ],
    child: _Harness(home: screen),
  );
}

Future<void> _show(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('the details screen of a paused provider cannot be booked', (tester) async {
    await _show(
      tester,
      _app(const ProviderDetailsScreen(providerId: 'p9'),
          FakeDiscoveryRepository([_paused])),
    );
    expect(
      find.text('Not taking new requests right now. Please check again later.'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Book now'));
    expect(button.onPressed, isNull);
  });

  testWidgets('an available provider can still be booked', (tester) async {
    await _show(
      tester,
      _app(const ProviderDetailsScreen(providerId: 'p1'),
          FakeDiscoveryRepository([sara])),
    );
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Book now'));
    expect(button.onPressed, isNotNull);
    expect(find.textContaining('Not taking new requests'), findsNothing);
  });

  testWidgets('the card marks a paused provider', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ProviderCard(listing: _paused, onTap: () {}))),
    );
    expect(find.text('Not taking requests'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ProviderCard(listing: sara, onTap: () {}))),
    );
    expect(find.text('Not taking requests'), findsNothing);
  });
}
