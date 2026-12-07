import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/admin/admin_providers.dart';
import '../../../core/bookings/booking_status.dart';
import '../../../core/quotations/quotation.dart';
import '../shell/page_frame.dart';

/// Every booking on the platform, newest first, optionally for one status.
class AdminBookingsScreen extends ConsumerStatefulWidget {
  const AdminBookingsScreen({super.key});

  @override
  ConsumerState<AdminBookingsScreen> createState() => _AdminBookingsScreenState();
}

class _AdminBookingsScreenState extends ConsumerState<AdminBookingsScreen> {
  BookingStatus? _status;

  @override
  Widget build(BuildContext context) {
    final bookings = ref.watch(adminBookingsProvider(_status));

    return PageFrame(
      title: 'Bookings',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: _status == null,
                onSelected: (_) => setState(() => _status = null),
              ),
              for (final status in BookingStatus.values)
                ChoiceChip(
                  label: Text(status.label),
                  selected: _status == status,
                  onSelected: (_) => setState(() => _status = status),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: bookings.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const Center(child: Text('Could not load the bookings.')),
              data: (list) => list.isEmpty
                  ? const Center(child: Text('No bookings.'))
                  : ListView(
                      children: [
                        for (final booking in list)
                          Card(
                            child: ListTile(
                              title: Text(
                                '${booking.categoryName.isEmpty ? 'Booking' : booking.categoryName}: '
                                '${booking.customerName} → ${booking.providerName}',
                              ),
                              subtitle: Text(
                                '${booking.whenLabel}'
                                '${booking.quotedPrice == null ? '' : '  ·  ${formatPrice(booking.quotedPrice!)}'}',
                              ),
                              trailing: Chip(label: Text(booking.status.label)),
                              onTap: () => context.go('/bookings/${booking.bookingId}'),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
