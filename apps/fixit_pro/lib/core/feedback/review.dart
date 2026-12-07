import 'package:cloud_firestore/cloud_firestore.dart';

/// One customer review, from `reviews/{bookingId}`.
class Review {
  const Review({
    required this.bookingId,
    required this.rating,
    this.customerName = '',
    this.providerId = '',
    this.comment,
    this.createdAt,
  });

  final String bookingId;

  /// 1 to 5.
  final int rating;

  /// First name only (the backend stores nothing more).
  final String customerName;
  final String providerId;
  final String? comment;
  final DateTime? createdAt;

  /// Tolerant of missing or wrongly typed fields.
  factory Review.fromMap(String id, Map<String, dynamic> data) {
    String text(String key) {
      final value = data[key];
      return value is String ? value : '';
    }

    final rating = data['rating'];
    final comment = text('comment').trim();
    final created = data['createdAt'];
    return Review(
      bookingId: id,
      rating: rating is num ? rating.toInt().clamp(1, 5).toInt() : 1,
      customerName: text('customerName').isEmpty ? 'Customer' : text('customerName'),
      providerId: text('providerId'),
      comment: comment.isEmpty ? null : comment,
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }
}
