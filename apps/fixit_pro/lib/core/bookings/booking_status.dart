/// Where a booking is in its life. The same names are used by the backend
/// (functions/booking_state.py). Only Cloud Functions change the status.
enum BookingStatus {
  requested('requested', 'Requested'),
  accepted('accepted', 'Accepted'),
  quotationSent('quotation_sent', 'Quotation sent'),
  confirmed('confirmed', 'Confirmed'),
  inProgress('in_progress', 'In progress'),
  completed('completed', 'Completed'),
  rejected('rejected', 'Rejected'),
  cancelled('cancelled', 'Cancelled');

  const BookingStatus(this.wireName, this.label);

  /// The value stored in Firestore.
  final String wireName;
  final String label;

  /// Unknown values count as [requested], the earliest and safest state.
  static BookingStatus parse(Object? value) {
    for (final status in values) {
      if (status.wireName == value) return status;
    }
    return BookingStatus.requested;
  }

  /// Mirrors the backend: a customer may cancel until the booking is confirmed.
  bool get customerCanCancel =>
      this == requested || this == accepted || this == quotationSent;

  bool get providerCanRespond => this == requested;

  bool get isFinished =>
      this == completed || this == rejected || this == cancelled;
}
