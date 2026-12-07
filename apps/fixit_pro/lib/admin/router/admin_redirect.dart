import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_session.dart';
import '../../core/models/user_role.dart';

/// Decides where the admin must be. Returns null when [location] is right.
///
/// Only a signed-in admin gets past the login page. This is a convenience:
/// the real protection is that the rules and Cloud Functions check the role.
String? adminRedirect({
  required AsyncValue<AuthSession> session,
  required String location,
}) {
  final current = session.hasError ? AuthSession.signedOut : session.value;
  if (current == null) return location == '/loading' ? null : '/loading';

  final isAdmin = current.isSignedIn && current.role == UserRole.admin;
  if (!isAdmin) return location == '/login' ? null : '/login';

  // An admin never needs the login or loading pages.
  if (location == '/login' || location == '/loading') return '/';
  return null;
}
