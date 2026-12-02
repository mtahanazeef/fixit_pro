import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/models/user_role.dart';
import 'widgets/auth_scaffold.dart';

/// Shown to a signed-in account that cannot use the mobile app: an admin
/// (they use the web dashboard) or an account that has no valid role.
class AccountIssueScreen extends ConsumerWidget {
  const AccountIssueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(sessionProvider).value?.role;
    final isAdmin = role == UserRole.admin;

    return AuthScaffold(
      title: isAdmin ? 'Use the admin dashboard' : 'Account not ready',
      subtitle: isAdmin
          ? 'Administrator accounts are managed from the FixIt Pro web '
              'dashboard, not this app.'
          : 'Your account setup is incomplete. Sign out and create the '
              'account again, or contact support if this keeps happening.',
      children: [
        FilledButton(
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}
