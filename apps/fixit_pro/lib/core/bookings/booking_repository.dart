import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'booking.dart';
import 'booking_event.dart';

/// Reads bookings and asks the backend to change them. The app never writes
/// a booking or its status itself: the rules forbid it.
class BookingRepository {
  BookingRepository(this._db, this._storage, this._functions);

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;

  Stream<List<Booking>> _watch(String field, String uid) {
    return _db
        .collection('bookings')
        .where(field, isEqualTo: uid)
        .snapshots()
        .map(
          (snapshot) => sortNewestFirst([
            for (final doc in snapshot.docs) Booking.fromMap(doc.id, doc.data()),
          ]),
        );
  }

  Stream<List<Booking>> watchCustomerBookings(String uid) =>
      _watch('customerId', uid);

  Stream<List<Booking>> watchProviderBookings(String uid) =>
      _watch('providerId', uid);

  Stream<Booking?> watchBooking(String bookingId) {
    return _db.collection('bookings').doc(bookingId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : Booking.fromMap(doc.id, data);
    });
  }

  /// The booking's history. Sorted here, not in the query, so an event whose
  /// server time is still pending is not dropped.
  Stream<List<BookingEvent>> watchEvents(String bookingId) {
    return _db
        .collection('bookings')
        .doc(bookingId)
        .collection('events')
        .snapshots()
        .map(
          (snapshot) => sortOldestFirst([
            for (final doc in snapshot.docs)
              BookingEvent.fromMap(doc.id, doc.data()),
          ]),
        );
  }

  /// Uploads the photos to the paths the backend will record:
  /// `booking_images/{uid}/{bookingId}/1.jpg`, `2.jpg`, and so on.
  Future<void> uploadImages({
    required String uid,
    required String bookingId,
    required List<Uint8List> images,
  }) async {
    for (var i = 0; i < images.length; i++) {
      await _storage
          .ref('booking_images/$uid/$bookingId/${i + 1}.jpg')
          .putData(images[i], SettableMetadata(contentType: 'image/jpeg'));
    }
  }

  /// A link that can show a stored photo.
  Future<String> imageUrl(String path) => _storage.ref(path).getDownloadURL();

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
    await _functions.httpsCallable('create_booking').call({
      'bookingId': bookingId,
      'providerId': providerId,
      'categoryId': categoryId,
      'description': description,
      'address': address,
      'preferredDate': preferredDate,
      'preferredTime': preferredTime,
      'imageCount': imageCount,
    });
  }

  Future<void> cancelBooking(String bookingId, {String? reason}) async {
    await _functions.httpsCallable('cancel_booking').call({
      'bookingId': bookingId,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
  }

  Future<void> respondToBooking(
    String bookingId, {
    required bool accept,
    String? reason,
  }) async {
    await _functions.httpsCallable('respond_to_booking').call({
      'bookingId': bookingId,
      'decision': accept ? 'accept' : 'reject',
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
  }

  Future<void> startJob(String bookingId, {String? note}) async {
    await _functions.httpsCallable('start_job').call({
      'bookingId': bookingId,
      if (note != null && note.isNotEmpty) 'reason': note,
    });
  }

  Future<void> completeJob(String bookingId, {String? note}) async {
    await _functions.httpsCallable('complete_job').call({
      'bookingId': bookingId,
      if (note != null && note.isNotEmpty) 'reason': note,
    });
  }
}
