import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/admin/admin_providers.dart';
import '../shell/page_frame.dart';

/// The numbers at a glance.
class AdminOverviewScreen extends ConsumerWidget {
  const AdminOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(adminCountsProvider);
    final theme = Theme.of(context);

    Widget tile(String label, int value, {VoidCallback? onTap, bool highlight = false}) {
      return SizedBox(
        width: 220,
        child: Card(
          color: highlight ? theme.colorScheme.tertiaryContainer : null,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text(label),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PageFrame(
      title: 'Overview',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.invalidate(adminCountsProvider),
        ),
      ],
      child: counts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load the numbers.'),
              TextButton(
                onPressed: () => ref.invalidate(adminCountsProvider),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
        data: (c) => SingleChildScrollView(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              tile(
                'Providers waiting for review',
                c.pendingReviews,
                highlight: c.pendingReviews > 0,
                onTap: () => context.go('/providers'),
              ),
              tile('Customers', c.customers, onTap: () => context.go('/users')),
              tile('Providers', c.providers, onTap: () => context.go('/users')),
              tile('Bookings', c.bookings, onTap: () => context.go('/bookings')),
              tile('Active bookings', c.activeBookings),
              tile('Completed bookings', c.completedBookings),
            ],
          ),
        ),
      ),
    );
  }
}
