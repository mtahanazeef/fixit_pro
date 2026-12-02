import '../models/user_role.dart';

/// A snapshot of who is signed in. The router decides where to send the user
/// based only on this object.
class AuthSession {
  const AuthSession({
    this.uid,
    this.email,
    this.displayName,
    this.emailVerified = false,
    this.role,
  });

  /// Nobody is signed in.
  static const AuthSession signedOut = AuthSession();

  final String? uid;
  final String? email;
  final String? displayName;
  final bool emailVerified;

  /// From the `role` custom claim. Null means the account has no valid role.
  final UserRole? role;

  bool get isSignedIn => uid != null;

  @override
  bool operator ==(Object other) =>
      other is AuthSession &&
      other.uid == uid &&
      other.email == email &&
      other.displayName == displayName &&
      other.emailVerified == emailVerified &&
      other.role == role;

  @override
  int get hashCode => Object.hash(uid, email, displayName, emailVerified, role);
}
