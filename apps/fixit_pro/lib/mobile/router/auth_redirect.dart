import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_session.dart';
import '../../core/models/user_role.dart';

/// Routes anyone can open without signing in.
const Set<String> publicRoutes = {
  '/login',
  '/register/customer',
  '/register/provider',
  '/forgot-password',
};

/// Decides where the user must be, based only on who they are.
/// Returns null when [location] is already correct.
///
/// This is the app's navigation guard. It improves the experience, but it is
/// not the security boundary: Firestore rules and Cloud Functions are.
String? authRedirect({
  required AsyncValue<AuthSession> session,
  required String location,
}) {
  final AuthSession? current =
      session.hasError ? AuthSession.signedOut : session.value;

  // Still finding out who is signed in.
  if (current == null) return location == '/splash' ? null : '/splash';

  if (!current.isSignedIn) {
    return publicRoutes.contains(location) ? null : '/login';
  }

  // Signed in but no valid role, or an admin using the mobile app.
  final role = current.role;
  if (role == null || role == UserRole.admin) {
    return location == '/account-issue' ? null : '/account-issue';
  }

  if (!current.emailVerified) {
    return location == '/verify-email' ? null : '/verify-email';
  }

  // Verified customer or provider: only their own area.
  final home = role == UserRole.customer ? '/customer' : '/provider';
  final inOwnArea = location == home || location.startsWith('$home/');
  return inOwnArea ? null : home;
}
