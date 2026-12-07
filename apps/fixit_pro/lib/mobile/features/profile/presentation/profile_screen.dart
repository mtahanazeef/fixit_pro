import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/profile/profile_providers.dart';
import '../../../../core/profile/user_profile.dart';
import '../../../../core/widgets/profile_avatar.dart';

/// The signed-in user's profile, with buttons to edit it or sign out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({
    super.key,
    this.editRoute = '/customer/profile/edit',
    this.settingsRoute = '/customer/settings',
  });

  /// Where "Edit profile" goes. Customers and providers have their own
  /// route trees, so the router passes the right one.
  final String editRoute;

  /// Where "Settings" goes (customer and provider trees are separate).
  final String settingsRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load your profile.')),
        data: (data) => data == null
            ? const Center(child: Text('Profile not found.'))
            : _ProfileBody(
                profile: data,
                editRoute: editRoute,
                settingsRoute: settingsRoute,
              ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({
    required this.profile,
    required this.editRoute,
    required this.settingsRoute,
  });

  final UserProfile profile;
  final String editRoute;
  final String settingsRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ProfileAvatar(
                initials: profile.initials,
                imageUrl: profile.profileImage,
                radius: 56,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              profile.fullName,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            if (profile.role != null)
              Center(child: Chip(label: Text(profile.role!.label))),
            const SizedBox(height: 16),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.email_outlined),
                    title: const Text('Email'),
                    subtitle: Text(profile.email),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.phone_outlined),
                    title: const Text('Phone'),
                    subtitle: Text(profile.phone),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => context.push(editRoute),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit profile'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.push(settingsRoute),
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Settings'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
