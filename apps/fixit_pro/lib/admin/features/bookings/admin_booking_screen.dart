import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/admin/admin_providers.dart';
import '../../../core/quotations/quotation.dart';
import '../../../mobile/features/bookings/presentation/widgets/booking_timeline.dart';
import '../shell/page_frame.dart';

/// One booking, read only: who, what, when, price and its history.
class AdminBookingScreen extends ConsumerWidget {
  const AdminBookingScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booking = ref.watch(adminBookingProvider(bookingId));
    final events = ref.watch(adminBookingEventsProvider(bookingId)).value ?? const [];
    final theme = Theme.of(context);

    Widget field(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 140, child: Text(label, style: theme.textTheme.labelLarge)),
              Expanded(child: Text(value.isEmpty ? '-' : value)),
            ],
          ),
        );

    return PageFrame(
      title: 'Booking',
      child: booking.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Could not load this booking.')),
        data: (b) => b == null
            ? const Center(child: Text('Booking not found.'))
            : ListView(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          field('Status', b.status.label),
                          field('Service', b.categoryName),
                          field('Customer', b.customerName),
                          field('Provider', b.providerName),
                          field('When', b.whenLabel),
                          field('Address', b.address),
                          field('Problem', b.description),
                          field('Quoted price',
                              b.quotedPrice == null ? '' : formatPrice(b.quotedPrice!)),
                          field('Note', b.statusNote ?? ''),
                        ],
                      ),
                    ),
                  ),
                  if (events.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('History', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    BookingTimeline(events: events),
                  ],
                ],
              ),
      ),
    );
  }
}
