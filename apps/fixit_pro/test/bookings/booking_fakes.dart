import 'dart:typed_data';

import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/bookings/booking_event.dart';
import 'package:fixit_pro/core/bookings/booking_repository.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/quotations/quotation.dart';
import 'package:fixit_pro/core/quotations/quotation_repository.dart';

/// Replaces Firebase in tests. Records what it was asked to do.
class FakeBookingRepository implements BookingRepository {
  /// If set, every write throws it.
  Object? error;

  /// What the watch methods return.
  Booking? current;
  List<Booking> list = [];

  /// What [watchEvents] returns.
  List<BookingEvent> events = [];

  /// Order of the calls, to check "upload photos, then create".
  final List<String> calls = [];

  String? uploadedUid;
  String? uploadedBookingId;
  List<Uint8List>? uploadedImages;

  Map<String, Object?>? created;
  String? cancelledId;
  String? cancelReason;
  String? respondedId;
  bool? respondAccept;
  String? respondReason;
  String? startedId;
  String? startNote;
  String? completedId;
  String? completeNote;

  @override
  Stream<List<BookingEvent>> watchEvents(String bookingId) => Stream.value(events);

  @override
  Future<void> startJob(String bookingId, {String? note}) async {
    if (error != null) throw error!;
    startedId = bookingId;
    startNote = note;
  }

  @override
  Future<void> completeJob(String bookingId, {String? note}) async {
    if (error != null) throw error!;
    completedId = bookingId;
    completeNote = note;
  }

  @override
  Stream<List<Booking>> watchCustomerBookings(String uid) => Stream.value(list);

  @override
  Stream<List<Booking>> watchProviderBookings(String uid) => Stream.value(list);

  @override
  Stream<Booking?> watchBooking(String bookingId) => Stream.value(current);

  @override
  Future<String> imageUrl(String path) async => 'https://example.com/$path';

  @override
  Future<void> uploadImages({
    required String uid,
    required String bookingId,
    required List<Uint8List> images,
  }) async {
    calls.add('upload');
    if (error != null) throw error!;
    uploadedUid = uid;
    uploadedBookingId = bookingId;
    uploadedImages = images;
  }

  @override
  Future<void> createBooking({
    required String bookingId,
    required String providerId,
    required String categoryId,
    required String description,
    required String address,
    required String preferredDate,
    required String preferredTime,
    required int imageCount,
  }) async {
    calls.add('create');
    if (error != null) throw error!;
    created = {
      'bookingId': bookingId,
      'providerId': providerId,
      'categoryId': categoryId,
      'description': description,
      'address': address,
      'preferredDate': preferredDate,
      'preferredTime': preferredTime,
      'imageCount': imageCount,
    };
  }

  @override
  Future<void> cancelBooking(String bookingId, {String? reason}) async {
    if (error != null) throw error!;
    cancelledId = bookingId;
    cancelReason = reason;
  }

  @override
  Future<void> respondToBooking(
    String bookingId, {
    required bool accept,
    String? reason,
  }) async {
    if (error != null) throw error!;
    respondedId = bookingId;
    respondAccept = accept;
    respondReason = reason;
  }
}

Booking sampleBooking({
  String id = 'b1',
  BookingStatus status = BookingStatus.requested,
  String? note,
  String? quotationId,
  int? quotedPrice,
}) {
  return Booking(
    bookingId: id,
    customerId: 'c1',
    customerName: 'Ali Khan',
    providerId: 'p1',
    providerName: 'Sara Ahmed',
    categoryId: 'plumbing',
    categoryName: 'Plumbing',
    description: 'The kitchen sink is leaking badly.',
    address: 'House 5, Johar Town, Lahore',
    preferredDate: '2026-12-03',
    preferredTime: '13:30',
    status: status,
    statusNote: note,
    quotationId: quotationId,
    quotedPrice: quotedPrice,
  );
}

/// Replaces Firebase for quotations. Records what it was asked to do.
class FakeQuotationRepository implements QuotationRepository {
  /// If set, every write throws it.
  Object? error;

  /// What [watchQuotation] returns.
  Quotation? current;

  String? submittedBookingId;
  int? submittedPrice;
  String? submittedDescription;

  String? respondedId;
  bool? respondAccept;
  String? respondReason;

  @override
  Stream<Quotation?> watchQuotation(String quotationId) => Stream.value(current);

  @override
  Future<void> submitQuotation({
    required String bookingId,
    required int estimatedPrice,
    required String description,
  }) async {
    if (error != null) throw error!;
    submittedBookingId = bookingId;
    submittedPrice = estimatedPrice;
    submittedDescription = description;
  }

  @override
  Future<void> respondToQuotation(
    String quotationId, {
    required bool accept,
    String? reason,
  }) async {
    if (error != null) throw error!;
    respondedId = quotationId;
    respondAccept = accept;
    respondReason = reason;
  }
}

const sampleQuotation = Quotation(
  quotationId: 'q1',
  bookingId: 'b1',
  providerId: 'p1',
  providerName: 'Sara Ahmed',
  customerId: 'c1',
  estimatedPrice: 2500,
  description: 'Replace the tap and the pipe joint.',
  status: QuotationStatus.sent,
);
