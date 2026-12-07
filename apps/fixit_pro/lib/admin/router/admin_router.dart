import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../features/auth/admin_login_screen.dart';
import '../features/bookings/admin_booking_screen.dart';
import '../features/bookings/admin_bookings_screen.dart';
import '../features/categories/admin_categories_screen.dart';
import '../features/complaints/admin_complaints_screen.dart';
import '../features/overview/admin_overview_screen.dart';
import '../features/providers/provider_queue_screen.dart';
import '../features/providers/provider_review_screen.dart';
import '../features/shell/admin_shell.dart';
import '../features/users/admin_users_screen.dart';
import 'admin_redirect.dart';

final adminRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/loading',
    refreshListenable: refresh,
    redirect: (context, state) => adminRedirect(
      session: ref.read(sessionProvider),
      location: state.matchedLocation,
    ),
    routes: [
      GoRoute(
        path: '/loading',
        builder: (_, _) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/login', builder: (_, _) => const AdminLoginScreen()),
      ShellRoute(
        builder: (_, state, child) =>
            AdminShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const AdminOverviewScreen()),
          GoRoute(
            path: '/providers',
            builder: (_, _) => const ProviderQueueScreen(),
            routes: [
              GoRoute(
                path: ':providerId',
                builder: (_, state) => ProviderReviewScreen(
                  providerId: state.pathParameters['providerId']!,
                ),
              ),
            ],
          ),
          GoRoute(path: '/users', builder: (_, _) => const AdminUsersScreen()),
          GoRoute(
            path: '/bookings',
            builder: (_, _) => const AdminBookingsScreen(),
            routes: [
              GoRoute(
                path: ':bookingId',
                builder: (_, state) => AdminBookingScreen(
                  bookingId: state.pathParameters['bookingId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/categories',
            builder: (_, _) => const AdminCategoriesScreen(),
          ),
          GoRoute(
            path: '/complaints',
            builder: (_, _) => const AdminComplaintsScreen(),
          ),
        ],
      ),
    ],
  );
});
