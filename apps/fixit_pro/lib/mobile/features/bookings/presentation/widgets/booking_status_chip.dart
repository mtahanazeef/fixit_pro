import 'package:material_ui/material_ui.dart';

import '../../../../../core/bookings/booking_status.dart';

/// A small coloured label for a booking status.
class BookingStatusChip extends StatelessWidget {
  const BookingStatusChip({super.key, required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color background, Color foreground) = switch (status) {
      BookingStatus.requested => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      BookingStatus.accepted ||
      BookingStatus.quotationSent =>
        (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      BookingStatus.confirmed ||
      BookingStatus.inProgress ||
      BookingStatus.completed =>
        (scheme.primaryContainer, scheme.onPrimaryContainer),
      BookingStatus.rejected ||
      BookingStatus.cancelled =>
        (scheme.errorContainer, scheme.onErrorContainer),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status.label,
        style: TextStyle(color: foreground, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
