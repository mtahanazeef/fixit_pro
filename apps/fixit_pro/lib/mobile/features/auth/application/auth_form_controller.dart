import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/auth_errors.dart';
import '../../../../core/auth/auth_providers.dart';
import '../../../../core/models/user_role.dart';

/// What the auth forms need to show: a spinner and an error message.
class AuthFormState {
  const AuthFormState({this.isLoading = false, this.errorMessage});

  final bool isLoading;
  final String? errorMessage;
}

/// Runs sign-in, registration and password reset for the auth screens.
/// Each action returns true on success. Errors become a friendly message.
class AuthFormController extends Notifier<AuthFormState> {
  @override
  AuthFormState build() => const AuthFormState();

  Future<bool> signIn({required String email, required String password}) {
    return _run(
      () => ref
          .read(authRepositoryProvider)
          .signIn(email: email, password: password),
    );
  }

  Future<bool> register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    required UserRole role,
  }) {
    return _run(
      () => ref.read(authRepositoryProvider).register(
            fullName: fullName,
            phone: phone,
            email: email,
            password: password,
            role: role,
          ),
    );
  }

  Future<bool> sendPasswordReset(String email) {
    return _run(() => ref.read(authRepositoryProvider).sendPasswordReset(email));
  }

  Future<bool> _run(Future<void> Function() action) async {
    state = const AuthFormState(isLoading: true);
    try {
      await action();
      // After a successful sign-in the router may already have left this
      // screen and disposed the controller, so check before touching state.
      if (ref.mounted) state = const AuthFormState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = AuthFormState(errorMessage: authErrorMessage(error));
      }
      return false;
    }
  }
}

final authFormControllerProvider =
    NotifierProvider.autoDispose<AuthFormController, AuthFormState>(
  AuthFormController.new,
);
