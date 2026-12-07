import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/bookings/booking_providers.dart';
import '../../../../../core/bookings/provider_stats.dart';
import '../../../../../core/quotations/quotation.dart';
import '../../../bookings/presentation/widgets/booking_card.dart';

/// The provider's numbers and latest jobs. If the bookings cannot be loaded
/// the rest of the dashboard still works.
class DashboardStats extends ConsumerWidget {
  const DashboardStats({super.key, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(providerBookingsProvider);
    final theme = Theme.of(context);

    return bookings.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: LinearProgressIndicator(),
      ),
      error: (_, _) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('Could not load your jobs.', textAlign: TextAlign.center),
      ),
      data: (list) {
        final stats = ProviderStats.from(list, _clock());
        final recent = list.take(3).toList();

        Widget tile(String label, String value, {VoidCallback? onTap}) => Card(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text(label, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            );
        void openRequests() => context.push('/provider/requests');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2.2,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [
                tile('New requests', '${stats.newRequests}', onTap: openRequests),
                tile('Waiting for customer', '${stats.awaitingCustomer}',
                    onTap: openRequests),
                tile('Upcoming jobs', '${stats.upcoming}', onTap: openRequests),
                tile('In progress', '${stats.inProgress}', onTap: openRequests),
                tile('Completed', '${stats.completed}'),
                tile('Earned this month', formatPrice(stats.monthEarnings)),
              ],
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.payments_outlined),
                title: const Text('Total earnings'),
                trailing: Text(
                  formatPrice(stats.totalEarnings),
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Recent jobs', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final booking in recent)
                BookingCard(
                  booking: booking,
                  otherPerson: booking.customerName,
                  onTap: () =>
                      context.push('/provider/requests/${booking.bookingId}'),
                ),
            ],
          ],
        );
      },
    );
  }
}
