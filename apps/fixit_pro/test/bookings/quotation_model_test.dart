import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/quotations/quotation.dart';

void main() {
  test('formatPrice groups thousands', () {
    expect(formatPrice(100), 'Rs 100');
    expect(formatPrice(2500), 'Rs 2,500');
    expect(formatPrice(1000000), 'Rs 1,000,000');
  });

  test('QuotationStatus.parse maps unknown values to withdrawn', () {
    expect(QuotationStatus.parse('sent'), QuotationStatus.sent);
    expect(QuotationStatus.parse('accepted'), QuotationStatus.accepted);
    expect(QuotationStatus.parse('weird'), QuotationStatus.withdrawn);
    expect(QuotationStatus.parse(null), QuotationStatus.withdrawn);
  });

  test('fromMap reads a full document', () {
    final q = Quotation.fromMap('q1', {
      'bookingId': 'b1',
      'providerId': 'p1',
      'providerName': 'Sara Ahmed',
      'customerId': 'c1',
      'estimatedPrice': 2500,
      'description': 'Replace the tap.',
      'status': 'sent',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
    });
    expect(q.quotationId, 'q1');
    expect(q.estimatedPrice, 2500);
    expect(q.status, QuotationStatus.sent);
    expect(q.canBeAnswered, isTrue);
    expect(q.createdAt, DateTime(2026, 12, 1));
  });

  test('fromMap survives missing and wrongly typed fields', () {
    final q = Quotation.fromMap('q2', {'estimatedPrice': 'lots', 'status': 5});
    expect(q.estimatedPrice, 0);
    expect(q.description, '');
    expect(q.status, QuotationStatus.withdrawn);
    expect(q.canBeAnswered, isFalse);
  });

  test('a booking reads quotationId and quotedPrice', () {
    final withQuote = Booking.fromMap('b1', {
      'status': 'quotation_sent',
      'quotationId': 'q1',
      'quotedPrice': 2500,
    });
    expect(withQuote.quotationId, 'q1');
    expect(withQuote.quotedPrice, 2500);

    final without = Booking.fromMap('b2', {'status': 'requested'});
    expect(without.quotationId, isNull);
    expect(without.quotedPrice, isNull);
  });
}
