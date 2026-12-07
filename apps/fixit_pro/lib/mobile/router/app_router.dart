import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/models/user_role.dart';
import '../features/assistant/presentation/assistant_screen.dart';
import '../features/auth/presentation/account_issue_screen.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/auth/presentation/verify_email_screen.dart';
import '../features/bookings/presentation/booking_details_screen.dart';
import '../features/chat/presentation/chat_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/bookings/presentation/create_booking_screen.dart';
import '../features/bookings/presentation/my_bookings_screen.dart';
import '../features/bookings/presentation/provider_requests_screen.dart';
import '../features/bookings/presentation/submit_quotation_screen.dart';
import '../features/discovery/presentation/category_providers_screen.dart';
import '../features/feedback/presentation/rate_job_screen.dart';
import '../features/feedback/presentation/report_problem_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/discovery/presentation/provider_details_screen.dart';
import '../features/discovery/presentation/search_screen.dart';
import '../features/home/presentation/customer_home_screen.dart';
import '../features/home/presentation/provider_home_screen.dart';
import '../features/profile/presentation/edit_profile_screen.dart';
import '../features/provider/presentation/professional_profile_screen.dart';
import '../features/provider/presentation/verification_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import 'auth_redirect.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Tells GoRouter to re-run `redirect` whenever the session changes.
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      session: ref.read(sessionProvider),
      location: state.matchedLocation,
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: '/register/customer',
        builder: (_, _) => const RegisterScreen(role: UserRole.customer),
      ),
      GoRoute(
        path: '/register/provider',
        builder: (_, _) => const RegisterScreen(role: UserRole.provider),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (_, _) => const VerifyEmailScreen(),
      ),
      GoRoute(
        path: '/account-issue',
        builder: (_, _) => const AccountIssueScreen(),
      ),
      GoRoute(
        path: '/customer',
        builder: (_, _) => const CustomerHomeScreen(),
        routes: [
          GoRoute(path: 'search', builder: (_, _) => const SearchScreen()),
          GoRoute(
            path: 'assistant',
            builder: (_, _) => const AssistantScreen(),
          ),
          GoRoute(
            path: 'category/:categoryId',
            builder: (_, state) => CategoryProvidersScreen(
              categoryId: state.pathParameters['categoryId']!,
            ),
          ),
          GoRoute(
            path: 'provider/:providerId',
            builder: (_, state) => ProviderDetailsScreen(
              providerId: state.pathParameters['providerId']!,
            ),
            routes: [
              GoRoute(
                path: 'book',
                builder: (_, state) => CreateBookingScreen(
                  providerId: state.pathParameters['providerId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'bookings',
            builder: (_, _) => const MyBookingsScreen(),
            routes: [
              GoRoute(
                path: ':bookingId',
                builder: (_, state) => BookingDetailsScreen(
                  bookingId: state.pathParameters['bookingId']!,
                  viewer: UserRole.customer,
                ),
                routes: [
                  GoRoute(
                    path: 'chat',
                    builder: (_, state) => ChatScreen(
                      bookingId: state.pathParameters['bookingId']!,
                      viewer: UserRole.customer,
                    ),
                  ),
                  GoRoute(
                    path: 'review',
                    builder: (_, state) => RateJobScreen(
                      bookingId: state.pathParameters['bookingId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'report',
                    builder: (_, state) => ReportProblemScreen(
                      bookingId: state.pathParameters['bookingId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: 'notifications',
            builder: (_, _) =>
                const NotificationsScreen(viewer: UserRole.customer),
          ),
          GoRoute(
            path: 'settings',
            builder: (_, _) => const SettingsScreen(),
          ),
          GoRoute(
            path: 'profile',
            builder: (_, _) => const ProfileScreen(),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, _) => const EditProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/provider',
        builder: (_, _) => const ProviderHomeScreen(),
        routes: [
          GoRoute(
            path: 'profile',
            builder: (_, _) =>
                const ProfileScreen(
              editRoute: '/provider/profile/edit',
              settingsRoute: '/provider/settings',
            ),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, _) => const EditProfileScreen(),
              ),
            ],
          ),
          GoRoute(
            path: 'requests',
            builder: (_, _) => const ProviderRequestsScreen(),
            routes: [
              GoRoute(
                path: ':bookingId',
                builder: (_, state) => BookingDetailsScreen(
                  bookingId: state.pathParameters['bookingId']!,
                  viewer: UserRole.provider,
                ),
                routes: [
                  GoRoute(
                    path: 'chat',
                    builder: (_, state) => ChatScreen(
                      bookingId: state.pathParameters['bookingId']!,
                      viewer: UserRole.provider,
                    ),
                  ),
                  GoRoute(
                    path: 'report',
                    builder: (_, state) => ReportProblemScreen(
                      bookingId: state.pathParameters['bookingId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'quote',
                    builder: (_, state) => SubmitQuotationScreen(
                      bookingId: state.pathParameters['bookingId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: 'notifications',
            builder: (_, _) =>
                const NotificationsScreen(viewer: UserRole.provider),
          ),
          GoRoute(
            path: 'settings',
            builder: (_, _) => const SettingsScreen(
              editRoute: '/provider/profile/edit',
              notificationsRoute: '/provider/notifications',
            ),
          ),
          GoRoute(
            path: 'professional',
            builder: (_, _) => const ProfessionalProfileScreen(),
          ),
          GoRoute(
            path: 'verification',
            builder: (_, _) => const VerificationScreen(),
          ),
        ],
      ),
    ],
  );
});
