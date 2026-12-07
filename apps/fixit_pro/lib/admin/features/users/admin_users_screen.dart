import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/admin/admin_models.dart';
import '../../../core/admin/admin_providers.dart';
import '../../../core/models/user_role.dart';
import '../../application/admin_controller.dart';
import '../shell/page_frame.dart';

/// Which users to show for a role filter and a search text.
List<AdminUser> filterUsers(List<AdminUser> users, UserRole? role, String search) {
  final text = search.trim().toLowerCase();
  return [
    for (final user in users)
      if ((role == null || user.role == role) &&
          (text.isEmpty ||
              user.fullName.toLowerCase().contains(text) ||
              user.email.toLowerCase().contains(text) ||
              user.phone.contains(text)))
        user,
  ];
}

/// All customers and providers, with Suspend and Restore.
class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  UserRole? _role;
  String _search = '';

  Future<void> _toggle(AdminUser user) async {
    final suspend = user.isActive;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(suspend ? 'Suspend ${user.fullName}?' : 'Restore ${user.fullName}?'),
        content: Text(suspend
            ? 'They will be signed out and cannot sign in until you restore them.'
            : 'They will be able to sign in again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(suspend ? 'Suspend' : 'Restore'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref
        .read(adminActionsControllerProvider.notifier)
        .setUserActive(user.uid, active: !user.isActive);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final users = ref.watch(adminUsersProvider);
    final action = ref.watch(adminActionsControllerProvider);

    return PageFrame(
      title: 'Users',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final entry in <(String, UserRole?)>[
                ('All', null),
                ('Customers', UserRole.customer),
                ('Providers', UserRole.provider),
              ])
                ChoiceChip(
                  label: Text(entry.$1),
                  selected: _role == entry.$2,
                  onSelected: (_) => setState(() => _role = entry.$2),
                ),
              SizedBox(
                width: 260,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search name, email or phone',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) => setState(() => _search = value),
                ),
              ),
            ],
          ),
          if (action.errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(action.errorMessage!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: users.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const Center(child: Text('Could not load the users.')),
              data: (all) {
                final list = filterUsers(all, _role, _search);
                if (list.isEmpty) return const Center(child: Text('No users match.'));
                return ListView(
                  children: [
                    for (final user in list)
                      Card(
                        child: ListTile(
                          leading: Icon(
                            user.role == UserRole.provider
                                ? Icons.handyman_outlined
                                : user.isAdmin
                                    ? Icons.admin_panel_settings_outlined
                                    : Icons.person_outline,
                          ),
                          title: Text(user.fullName),
                          subtitle: Text(
                            '${user.email}  ·  ${user.phone}\n'
                            '${user.role?.label ?? 'No role'}'
                            '${user.isActive ? '' : '  ·  Suspended'}',
                          ),
                          isThreeLine: true,
                          trailing: user.isAdmin
                              ? null
                              : OutlinedButton(
                                  onPressed: action.isBusy ? null : () => _toggle(user),
                                  child: Text(user.isActive ? 'Suspend' : 'Restore'),
                                ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
