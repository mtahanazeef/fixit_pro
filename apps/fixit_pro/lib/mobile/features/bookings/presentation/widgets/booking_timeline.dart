import 'package:material_ui/material_ui.dart';

import '../../../../../core/bookings/booking.dart';
import '../../../../../core/bookings/booking_event.dart';
import '../../../../../core/bookings/booking_status.dart';

/// "3 Dec, 1:30 PM" in the phone's local time, or "Just now" while the
/// server time is still pending.
String formatEventTime(DateTime? time) {
  if (time == null) return 'Just now';
  final local = time.toLocal();
  final hh = '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
  return '${local.day} ${_month(local.month)}, ${formatBookingTime(hh)}';
}

String _month(int m) => const [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ][m - 1];

/// The booking's history as a vertical list of steps, oldest first.
/// The last step is highlighted as the current one.
class BookingTimeline extends StatelessWidget {
  const BookingTimeline({super.key, required this.events});

  final List<BookingEvent> events;

  IconData _icon(BookingStatus status) => switch (status) {
        BookingStatus.requested => Icons.send_outlined,
        BookingStatus.accepted => Icons.thumb_up_alt_outlined,
        BookingStatus.quotationSent => Icons.request_quote_outlined,
        BookingStatus.confirmed => Icons.verified_outlined,
        BookingStatus.inProgress => Icons.build_outlined,
        BookingStatus.completed => Icons.check_circle_outline,
        BookingStatus.rejected => Icons.block,
        BookingStatus.cancelled => Icons.cancel_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var i = 0; i < events.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _icon(events[i].status),
                  size: 22,
                  color: i == events.length - 1
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        events[i].status.label,
                        style: i == events.length - 1
                            ? theme.textTheme.titleSmall
                            : theme.textTheme.bodyMedium,
                      ),
                      Text(
                        formatEventTime(events[i].createdAt),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (events[i].note != null)
                        Text(
                          events[i].note!,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
