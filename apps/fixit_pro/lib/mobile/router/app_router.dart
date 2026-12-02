import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/models/user_role.dart';
import '../features/auth/presentation/account_issue_screen.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/auth/presentation/verify_email_screen.dart';
import '../features/home/presentation/customer_home_screen.dart';
import '../features/home/presentation/provider_home_screen.dart';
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
      ),
      GoRoute(
        path: '/provider',
        builder: (_, _) => const ProviderHomeScreen(),
      ),
    ],
  );
});
