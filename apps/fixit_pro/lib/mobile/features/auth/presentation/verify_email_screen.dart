import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_errors.dart';
import '../../../../core/auth/auth_providers.dart';
import '../../../../core/firebase/firebase_bootstrap.dart';
import 'widgets/auth_scaffold.dart';

/// Waits for the user to open the link in their verification email.
/// It re-checks every few seconds, so the user moves on by themselves.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  static const _resendCooldownSeconds = 30;
  static const _checkEverySeconds = 4;

  Timer? _timer;
  int _ticks = 0;
  int _cooldown = 0;
  bool _checking = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _ticks++;
      if (_cooldown > 0) setState(() => _cooldown--);
      if (_ticks % _checkEverySeconds == 0) _check(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;
    _checking = true;
    try {
      final verified =
          await ref.read(authRepositoryProvider).reloadAndCheckVerified();
      // When verified, the router leaves this screen by itself.
      if (!mounted || verified || silent) return;
      setState(() {
        _message = 'Not verified yet. Open the link in the email, then '
            'tap this button again.';
      });
    } catch (error) {
      if (!mounted || silent) return;
      setState(() => _message = authErrorMessage(error));
    } finally {
      _checking = false;
    }
  }

  Future<void> _resend() async {
    setState(() {
      _cooldown = _resendCooldownSeconds;
      _message = null;
    });
    try {
      await ref.read(authRepositoryProvider).resendVerificationEmail();
      if (mounted) setState(() => _message = 'Verification email sent.');
    } catch (error) {
      if (mounted) setState(() => _message = authErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(sessionProvider).value?.email ?? 'your email';

    return AuthScaffold(
      title: 'Verify your email',
      subtitle: 'We sent a verification link to $email. '
          'Open it to continue.',
      children: [
        if (FirebaseBootstrap.useEmulators)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Developer note: with the Firebase emulators no real email '
                'is sent. Copy the verification link printed in the '
                '"firebase emulators:start" terminal and open it in a '
                'browser.',
              ),
            ),
          ),
        const SizedBox(height: 16),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_message!, textAlign: TextAlign.center),
          ),
        FilledButton(
          onPressed: _checking ? null : () => _check(),
          child: const Text("I've verified my email"),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _cooldown > 0 ? null : _resend,
          child: Text(
            _cooldown > 0 ? 'Resend email ($_cooldown s)' : 'Resend email',
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          child: const Text('Use a different account'),
        ),
      ],
    );
  }
}
