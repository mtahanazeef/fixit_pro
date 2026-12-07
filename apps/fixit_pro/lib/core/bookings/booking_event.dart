import 'package:cloud_firestore/cloud_firestore.dart';

import 'booking_status.dart';

/// One step in a booking's history, from `bookings/{id}/events/{eventId}`.
class BookingEvent {
  const BookingEvent({
    required this.eventId,
    required this.status,
    this.actorId = '',
    this.note,
    this.createdAt,
  });

  final String eventId;
  final BookingStatus status;
  final String actorId;
  final String? note;

  /// Null for a moment, while the server is still writing the time.
  final DateTime? createdAt;

  /// Tolerant of missing or wrongly typed fields.
  factory BookingEvent.fromMap(String id, Map<String, dynamic> data) {
    final note = data['note'];
    final actor = data['actorId'];
    final created = data['createdAt'];
    return BookingEvent(
      eventId: id,
      status: BookingStatus.parse(data['status']),
      actorId: actor is String ? actor : '',
      note: note is String && note.isNotEmpty ? note : null,
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }
}

/// Oldest first. Events whose time is not known yet go last, because they
/// were only just written.
List<BookingEvent> sortOldestFirst(List<BookingEvent> events) {
  final sorted = [...events];
  sorted.sort((a, b) {
    final x = a.createdAt, y = b.createdAt;
    if (x == null && y == null) return 0;
    if (x == null) return 1;
    if (y == null) return -1;
    return x.compareTo(y);
  });
  return sorted;
}
