import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/admin/admin_providers.dart';
import '../shell/page_frame.dart';

/// Providers who submitted their profile and wait for an admin.
class ProviderQueueScreen extends ConsumerWidget {
  const ProviderQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final submissions = ref.watch(adminSubmissionsProvider);

    return PageFrame(
      title: 'Provider reviews',
      child: submissions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Could not load the reviews.')),
        data: (list) => list.isEmpty
            ? const Center(child: Text('No providers are waiting for review.'))
            : ListView(
                children: [
                  for (final item in list)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(item.name),
                        subtitle: Text(
                          '${item.user?.email ?? ''}\n'
                          '${item.profile.experienceYears} years of experience, '
                          '${item.profile.skills.length} skills',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.go('/providers/${item.profile.providerId}'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
