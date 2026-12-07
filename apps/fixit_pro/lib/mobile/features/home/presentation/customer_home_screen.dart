import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/profile/profile_providers.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../../../../core/widgets/fixit_logo.dart';
import '../../../../core/widgets/profile_avatar.dart';
import '../../discovery/presentation/widgets/category_icons.dart';
import '../../notifications/presentation/widgets/notification_bell.dart';
import '../../../../core/models/user_role.dart';

/// Customer landing page: search and the service categories.
/// Phase 7 adds bookings and bottom navigation.
class CustomerHomeScreen extends ConsumerWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final profile = ref.watch(userProfileProvider).value;
    final categories = ref.watch(serviceCategoriesProvider);
    final theme = Theme.of(context);
    final name = profile?.fullName ?? session?.displayName ?? 'there';

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FixItLogo(size: 30),
            SizedBox(width: 10),
            Text('FixIt Pro'),
          ],
        ),
        actions: [
          const NotificationBell(viewer: UserRole.customer),
          IconButton(
            tooltip: 'My profile',
            icon: ProfileAvatar(
              initials: profile?.initials ?? '?',
              imageUrl: profile?.profileImage,
              radius: 16,
            ),
            onPressed: () => context.push('/customer/profile'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text('Welcome, $name', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'What needs fixing today?',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.auto_awesome),
                  title: const Text('Ask FixIt AI'),
                  subtitle: const Text('Not sure which service you need?'),
                  onTap: () => context.push('/customer/assistant'),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.search),
                  title: const Text('Search providers'),
                  subtitle: const Text('Name, skill or area'),
                  onTap: () => context.push('/customer/search'),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.event_note_outlined),
                  title: const Text('My bookings'),
                  subtitle: const Text('Requests and their status'),
                  onTap: () => context.push('/customer/bookings'),
                ),
              ),
              const SizedBox(height: 24),
              Text('Services', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              categories.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (_, _) =>
                    const Text('Could not load the services. Try again later.'),
                data: (list) => list.isEmpty
                    ? const Text('No services are available yet.')
                    : GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.5,
                        children: [
                          for (final category in list)
                            Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => context
                                    .push('/customer/category/${category.id}'),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(categoryIcon(category.id), size: 32),
                                    const SizedBox(height: 8),
                                    Text(
                                      category.name,
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
