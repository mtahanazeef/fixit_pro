import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/bookings/booking_event.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/mobile/features/bookings/presentation/widgets/booking_timeline.dart';

void main() {
  test('fromMap reads a full event', () {
    final e = BookingEvent.fromMap('e1', {
      'status': 'in_progress',
      'actorId': 'p1',
      'note': 'Arrived',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 3, 13, 30)),
    });
    expect(e.status, BookingStatus.inProgress);
    expect(e.actorId, 'p1');
    expect(e.note, 'Arrived');
    expect(e.createdAt, DateTime(2026, 12, 3, 13, 30));
  });

  test('fromMap survives missing and wrongly typed fields', () {
    final e = BookingEvent.fromMap('e2', {'note': '', 'actorId': 5});
    expect(e.status, BookingStatus.requested);
    expect(e.note, isNull);
    expect(e.actorId, '');
    expect(e.createdAt, isNull);
  });

  test('sortOldestFirst puts pending times last', () {
    final a = BookingEvent(
        eventId: 'a', status: BookingStatus.accepted, createdAt: DateTime(2026, 12, 2));
    final b = BookingEvent(
        eventId: 'b', status: BookingStatus.requested, createdAt: DateTime(2026, 12, 1));
    const pending = BookingEvent(eventId: 'c', status: BookingStatus.confirmed);
    final sorted = sortOldestFirst([pending, a, b]);
    expect(sorted.map((e) => e.eventId), ['b', 'a', 'c']);
  });

  test('formatEventTime', () {
    expect(formatEventTime(null), 'Just now');
    expect(formatEventTime(DateTime(2026, 12, 3, 13, 30)), '3 Dec, 1:30 PM');
    expect(formatEventTime(DateTime(2026, 12, 3, 0, 5)), '3 Dec, 12:05 AM');
  });
}
