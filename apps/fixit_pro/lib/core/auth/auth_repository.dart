import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_role.dart';
import 'auth_session.dart';

/// All Firebase Authentication work for the app lives here, so screens never
/// talk to Firebase directly.
class AuthRepository {
  AuthRepository(this._auth, this._functions);

  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  /// Emits a new [AuthSession] on sign-in, sign-out, token refresh and
  /// user reload (for example after the email is verified).
  Stream<AuthSession> sessions() => _auth.userChanges().asyncMap(_toSession);

  Future<AuthSession> _toSession(User? user) async {
    if (user == null) return AuthSession.signedOut;
    final token = await user.getIdTokenResult();
    return AuthSession(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      emailVerified: user.emailVerified,
      role: UserRole.tryParse(token.claims?['role']),
    );
  }

  Future<void> signIn({required String email, required String password}) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Creates a customer or provider account.
  ///
  /// The backend function creates the account and sets the role, so the role
  /// can never be chosen or changed by the client. Admin is not allowed here.
  /// Afterwards we sign in and send the verification email.
  Future<void> register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    assert(role != UserRole.admin, 'Admins cannot self-register.');
    await _functions.httpsCallable('register_account').call({
      'fullName': fullName,
      'phone': phone,
      'email': email,
      'password': password,
      'role': role.name,
    });
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    try {
      await credential.user?.sendEmailVerification();
    } on FirebaseAuthException {
      // The account exists. The user can resend from the verify screen.
    }
  }

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> resendVerificationEmail() async {
    await _auth.currentUser?.sendEmailVerification();
  }

  /// Reloads the user from the server. Returns true once the email is
  /// verified. On success it also refreshes the ID token, which makes
  /// [sessions] emit so the router moves the user on.
  Future<bool> reloadAndCheckVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    await user.reload();
    final refreshed = _auth.currentUser;
    if (refreshed != null && refreshed.emailVerified) {
      await refreshed.getIdToken(true);
      return true;
    }
    return false;
  }

  Future<void> signOut() => _auth.signOut();
}
