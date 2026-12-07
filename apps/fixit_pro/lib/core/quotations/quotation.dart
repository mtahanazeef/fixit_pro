import 'package:cloud_firestore/cloud_firestore.dart';

/// "2500" -> "Rs 2,500".
String formatPrice(int rupees) {
  final digits = rupees.abs().toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  return 'Rs ${rupees < 0 ? '-' : ''}$grouped';
}

/// The prices the backend accepts (functions/quotations.py).
const int minQuotationPrice = 100;
const int maxQuotationPrice = 1000000;

enum QuotationStatus {
  sent,
  accepted,
  rejected,
  withdrawn;

  /// Unknown values count as [withdrawn], so they can never be accepted.
  static QuotationStatus parse(Object? value) {
    for (final status in values) {
      if (status.name == value) return status;
    }
    return QuotationStatus.withdrawn;
  }
}

/// A provider's price for a booking, from `quotations/{id}`.
class Quotation {
  const Quotation({
    required this.quotationId,
    required this.bookingId,
    this.providerId = '',
    this.providerName = '',
    this.customerId = '',
    this.estimatedPrice = 0,
    this.description = '',
    this.status = QuotationStatus.withdrawn,
    this.createdAt,
  });

  final String quotationId;
  final String bookingId;
  final String providerId;
  final String providerName;
  final String customerId;
  final int estimatedPrice;
  final String description;
  final QuotationStatus status;
  final DateTime? createdAt;

  /// Tolerant of missing or wrongly typed fields.
  factory Quotation.fromMap(String id, Map<String, dynamic> data) {
    String text(String key) {
      final value = data[key];
      return value is String ? value : '';
    }

    final price = data['estimatedPrice'];
    final created = data['createdAt'];
    return Quotation(
      quotationId: id,
      bookingId: text('bookingId'),
      providerId: text('providerId'),
      providerName: text('providerName'),
      customerId: text('customerId'),
      estimatedPrice: price is num ? price.toInt() : 0,
      description: text('description'),
      status: QuotationStatus.parse(data['status']),
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }

  bool get canBeAnswered => status == QuotationStatus.sent;
}
