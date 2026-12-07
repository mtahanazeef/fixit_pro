import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/bookings/booking_providers.dart';
import 'widgets/booking_card.dart';

/// Booking requests sent to this provider, newest first.
class ProviderRequestsScreen extends ConsumerWidget {
  const ProviderRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(providerBookingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Booking requests')),
      body: bookings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load your requests.')),
        data: (list) => list.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No requests yet. Customers can book you once you are verified.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final booking in list)
                        BookingCard(
                          booking: booking,
                          otherPerson: booking.customerName,
                          onTap: () => context
                              .push('/provider/requests/${booking.bookingId}'),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
