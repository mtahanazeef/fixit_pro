import 'booking.dart';
import 'booking_status.dart';

/// The numbers on the provider dashboard, worked out from the provider's own
/// bookings. Earnings are the agreed prices of completed jobs, in rupees.
class ProviderStats {
  const ProviderStats({
    this.newRequests = 0,
    this.awaitingCustomer = 0,
    this.upcoming = 0,
    this.inProgress = 0,
    this.completed = 0,
    this.totalEarnings = 0,
    this.monthEarnings = 0,
  });

  /// Waiting for the provider to accept or reject.
  final int newRequests;

  /// Accepted, or a quotation is out: the customer has to answer.
  final int awaitingCustomer;

  /// Confirmed, not started yet.
  final int upcoming;
  final int inProgress;
  final int completed;
  final int totalEarnings;

  /// Completed this calendar month (by the phone's local time).
  final int monthEarnings;

  factory ProviderStats.from(Iterable<Booking> bookings, DateTime now) {
    var newRequests = 0,
        awaiting = 0,
        upcoming = 0,
        inProgress = 0,
        completed = 0,
        total = 0,
        month = 0;
    for (final booking in bookings) {
      switch (booking.status) {
        case BookingStatus.requested:
          newRequests++;
        case BookingStatus.accepted || BookingStatus.quotationSent:
          awaiting++;
        case BookingStatus.confirmed:
          upcoming++;
        case BookingStatus.inProgress:
          inProgress++;
        case BookingStatus.completed:
          completed++;
          final price = booking.quotedPrice ?? 0;
          total += price;
          final done = booking.completedAt?.toLocal();
          if (done != null && done.year == now.year && done.month == now.month) {
            month += price;
          }
        case BookingStatus.rejected || BookingStatus.cancelled:
          break;
      }
    }
    return ProviderStats(
      newRequests: newRequests,
      awaitingCustomer: awaiting,
      upcoming: upcoming,
      inProgress: inProgress,
      completed: completed,
      totalEarnings: total,
      monthEarnings: month,
    );
  }
}
