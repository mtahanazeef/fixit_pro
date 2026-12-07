import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/bookings/booking.dart';
import '../../../../../core/bookings/booking_status.dart';
import '../../../../../core/feedback/feedback_providers.dart';
import '../../../../../core/models/user_role.dart';
import 'star_rating.dart';

/// Statuses in which a problem can be reported (the backend checks again).
bool canReportProblem(BookingStatus status) => switch (status) {
      BookingStatus.accepted ||
      BookingStatus.quotationSent ||
      BookingStatus.confirmed ||
      BookingStatus.inProgress ||
      BookingStatus.completed ||
      BookingStatus.cancelled =>
        true,
      _ => false,
    };

/// "Rate this job" and "Report a problem" for a booking, with what the
/// person already sent. Shown under the other booking actions.
class BookingFeedbackActions extends ConsumerWidget {
  const BookingFeedbackActions({super.key, required this.booking, required this.viewer});

  final Booking booking;
  final UserRole viewer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isCustomer = viewer == UserRole.customer;
    final id = booking.bookingId;
    final canRate = isCustomer && booking.status == BookingStatus.completed;
    final canReport = canReportProblem(booking.status);
    if (!canRate && !canReport) return const SizedBox.shrink();

    final review = canRate ? ref.watch(bookingReviewProvider(id)).value : null;
    final complaint = canReport ? ref.watch(myComplaintProvider(id)).value : null;
    final base = isCustomer ? '/customer/bookings/$id' : '/provider/requests/$id';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canRate && review == null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.icon(
              onPressed: () => context.push('$base/review'),
              icon: const Icon(Icons.star_outline_rounded),
              label: const Text('Rate this job'),
            ),
          ),
        if (review != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your rating', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  StarRating(rating: review.rating.toDouble(), size: 24),
                  if (review.comment != null) ...[
                    const SizedBox(height: 8),
                    Text(review.comment!),
                  ],
                ],
              ),
            ),
          ),
        if (canReport && complaint == null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: OutlinedButton.icon(
              onPressed: () => context.push('$base/report'),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Report a problem'),
            ),
          ),
        if (complaint != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your report: ${complaint.statusLabel}',
                      style: theme.textTheme.titleSmall),
                  if (complaint.resolution != null) ...[
                    const SizedBox(height: 4),
                    Text('Reply from FixIt Pro: ${complaint.resolution}'),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
