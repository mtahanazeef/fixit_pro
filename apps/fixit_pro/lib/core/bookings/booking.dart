import 'package:cloud_firestore/cloud_firestore.dart';

import 'booking_status.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "2026-12-03" -> "Thu, 3 Dec 2026". Returns the input if it is not a date.
String formatBookingDate(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) return value;
  final date = DateTime(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
  return '${_weekdays[date.weekday - 1]}, ${date.day} '
      '${_months[date.month - 1]} ${date.year}';
}

/// "13:30" -> "1:30 PM". Returns the input if it is not a time.
String formatBookingTime(String value) {
  final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value);
  if (match == null) return value;
  final hour = int.parse(match[1]!);
  final suffix = hour >= 12 ? 'PM' : 'AM';
  final twelve = hour % 12 == 0 ? 12 : hour % 12;
  return '$twelve:${match[2]} $suffix';
}

/// A booking, from the `bookings/{id}` document.
class Booking {
  const Booking({
    required this.bookingId,
    required this.customerId,
    required this.providerId,
    this.customerName = '',
    this.providerName = '',
    this.categoryId = '',
    this.categoryName = '',
    this.description = '',
    this.imageUrls = const [],
    this.address = '',
    this.preferredDate = '',
    this.preferredTime = '',
    this.status = BookingStatus.requested,
    this.statusNote,
    this.quotationId,
    this.quotedPrice,
    this.createdAt,
    this.completedAt,
  });

  final String bookingId;
  final String customerId;
  final String customerName;
  final String providerId;
  final String providerName;
  final String categoryId;
  final String categoryName;
  final String description;

  /// Storage paths (not download links) of the problem photos.
  final List<String> imageUrls;
  final String address;
  final String preferredDate;
  final String preferredTime;
  final BookingStatus status;

  /// The cancel or reject reason, if any.
  final String? statusNote;

  /// The quotation waiting for (or accepted by) the customer, if any.
  final String? quotationId;

  /// Its price in rupees, copied onto the booking for lists.
  final int? quotedPrice;

  /// Null for a moment after creation, until the server fills it in.
  final DateTime? createdAt;

  /// When the provider marked the job as done (Phase 9), if they did.
  final DateTime? completedAt;

  /// Tolerant of missing or wrongly typed fields.
  factory Booking.fromMap(String id, Map<String, dynamic> data) {
    String text(String key) {
      final value = data[key];
      return value is String ? value : '';
    }

    final images = data['imageUrls'];
    final note = data['statusNote'];
    final created = data['createdAt'];
    final quotation = data['quotationId'];
    final price = data['quotedPrice'];
    final completed = data['completedAt'];
    return Booking(
      bookingId: id,
      customerId: text('customerId'),
      customerName: text('customerName'),
      providerId: text('providerId'),
      providerName: text('providerName'),
      categoryId: text('categoryId'),
      categoryName: text('categoryName'),
      description: text('description'),
      imageUrls: images is List ? images.whereType<String>().toList() : const [],
      address: text('address'),
      preferredDate: text('preferredDate'),
      preferredTime: text('preferredTime'),
      status: BookingStatus.parse(data['status']),
      statusNote: note is String && note.isNotEmpty ? note : null,
      quotationId: quotation is String && quotation.isNotEmpty ? quotation : null,
      quotedPrice: price is num ? price.toInt() : null,
      createdAt: created is Timestamp ? created.toDate() : null,
      completedAt: completed is Timestamp ? completed.toDate() : null,
    );
  }

  String get whenLabel =>
      '${formatBookingDate(preferredDate)} at ${formatBookingTime(preferredTime)}';
}

/// Newest first. A booking whose time is not set yet was just created, so
/// it goes first.
List<Booking> sortNewestFirst(Iterable<Booking> bookings) {
  final list = bookings.toList();
  list.sort((a, b) {
    final x = a.createdAt, y = b.createdAt;
    if (x == null && y == null) return 0;
    if (x == null) return -1;
    if (y == null) return 1;
    return y.compareTo(x);
  });
  return list;
}
