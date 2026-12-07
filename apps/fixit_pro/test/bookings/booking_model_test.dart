import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/bookings/booking_errors.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';

void main() {
  group('BookingStatus', () {
    test('parses every wire name and falls back to requested', () {
      for (final status in BookingStatus.values) {
        expect(BookingStatus.parse(status.wireName), status);
      }
      expect(BookingStatus.parse('banana'), BookingStatus.requested);
      expect(BookingStatus.parse(null), BookingStatus.requested);
    });

    test('customer can cancel only before confirmation', () {
      expect(BookingStatus.requested.customerCanCancel, isTrue);
      expect(BookingStatus.accepted.customerCanCancel, isTrue);
      expect(BookingStatus.quotationSent.customerCanCancel, isTrue);
      for (final status in [
        BookingStatus.confirmed,
        BookingStatus.inProgress,
        BookingStatus.completed,
        BookingStatus.rejected,
        BookingStatus.cancelled,
      ]) {
        expect(status.customerCanCancel, isFalse);
      }
    });

    test('provider can respond only to a requested booking', () {
      expect(BookingStatus.requested.providerCanRespond, isTrue);
      expect(BookingStatus.accepted.providerCanRespond, isFalse);
    });

    test('finished statuses', () {
      expect(BookingStatus.completed.isFinished, isTrue);
      expect(BookingStatus.cancelled.isFinished, isTrue);
      expect(BookingStatus.inProgress.isFinished, isFalse);
    });
  });

  group('date and time formatting', () {
    test('formats a date', () {
      expect(formatBookingDate('2026-12-03'), 'Thu, 3 Dec 2026');
      expect(formatBookingDate('2026-01-01'), 'Thu, 1 Jan 2026');
    });

    test('formats a time', () {
      expect(formatBookingTime('13:30'), '1:30 PM');
      expect(formatBookingTime('08:05'), '8:05 AM');
      expect(formatBookingTime('12:00'), '12:00 PM');
      expect(formatBookingTime('00:15'), '12:15 AM');
    });

    test('returns odd input unchanged', () {
      expect(formatBookingDate('soon'), 'soon');
      expect(formatBookingTime('later'), 'later');
    });
  });

  group('Booking.fromMap', () {
    test('reads every field', () {
      final booking = Booking.fromMap('b1', {
        'customerId': 'c1',
        'customerName': 'Ali Khan',
        'providerId': 'p1',
        'providerName': 'Sara Ahmed',
        'categoryId': 'plumbing',
        'categoryName': 'Plumbing',
        'description': 'Leak',
        'imageUrls': ['booking_images/c1/b1/1.jpg'],
        'address': 'Lahore',
        'preferredDate': '2026-12-03',
        'preferredTime': '13:30',
        'status': 'accepted',
        'statusNote': 'Fully booked',
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 2)),
      });
      expect(booking.bookingId, 'b1');
      expect(booking.status, BookingStatus.accepted);
      expect(booking.imageUrls, ['booking_images/c1/b1/1.jpg']);
      expect(booking.statusNote, 'Fully booked');
      expect(booking.createdAt, DateTime(2026, 12, 2));
      expect(booking.whenLabel, 'Thu, 3 Dec 2026 at 1:30 PM');
    });

    test('survives missing and wrongly typed fields', () {
      final booking = Booking.fromMap('b1', {
        'description': 5,
        'imageUrls': 'x',
        'status': 'banana',
        'statusNote': '',
        'createdAt': 'yesterday',
      });
      expect(booking.description, '');
      expect(booking.imageUrls, isEmpty);
      expect(booking.status, BookingStatus.requested);
      expect(booking.statusNote, isNull);
      expect(booking.createdAt, isNull);
    });
  });

  group('sortNewestFirst', () {
    test('newest first, and a just-created booking goes first', () {
      Booking at(String id, DateTime? time) =>
          Booking(bookingId: id, customerId: '', providerId: '', createdAt: time);
      final sorted = sortNewestFirst([
        at('old', DateTime(2026, 1, 1)),
        at('fresh', null),
        at('new', DateTime(2026, 6, 1)),
      ]);
      expect([for (final b in sorted) b.bookingId], ['fresh', 'new', 'old']);
    });
  });

  group('bookingErrorMessage', () {
    test('shows our own server messages', () {
      for (final code in [
        'invalid-argument',
        'failed-precondition',
        'already-exists',
        'resource-exhausted',
      ]) {
        final error = FirebaseFunctionsException(message: 'Custom text.', code: code);
        expect(bookingErrorMessage(error), 'Custom text.');
      }
    });

    test('hides details of other errors', () {
      expect(
        bookingErrorMessage(FirebaseFunctionsException(message: 'stack', code: 'internal')),
        contains('went wrong'),
      );
      expect(
        bookingErrorMessage(FirebaseFunctionsException(message: 'x', code: 'permission-denied')),
        contains('permission'),
      );
      expect(
        bookingErrorMessage(FirebaseFunctionsException(message: 'x', code: 'not-found')),
        contains('could not be found'),
      );
    });

    test('explains an oversized photo and falls back to a generic message', () {
      expect(bookingErrorMessage(const BookingImageTooLargeException()), contains('too large'));
      expect(bookingErrorMessage(StateError('x')), contains('went wrong'));
    });
  });
}
