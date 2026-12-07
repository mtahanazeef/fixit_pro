import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bookings/booking.dart';
import '../bookings/booking_event.dart';
import '../bookings/booking_status.dart';
import '../firebase/firebase_bootstrap.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(
    FirebaseFirestore.instance,
    FirebaseStorage.instance,
    FirebaseBootstrap.functions,
  );
});

/// The overview numbers. `ref.invalidate` reloads them.
final adminCountsProvider = FutureProvider.autoDispose<AdminCounts>((ref) {
  return ref.watch(adminRepositoryProvider).loadCounts();
});

final adminUsersProvider = StreamProvider.autoDispose<List<AdminUser>>((ref) {
  return ref.watch(adminRepositoryProvider).watchUsers();
});

final adminSubmissionsProvider =
    StreamProvider.autoDispose<List<ProviderSubmission>>((ref) {
  return ref.watch(adminRepositoryProvider).watchSubmissions();
});

final adminSubmissionProvider = StreamProvider.autoDispose
    .family<ProviderSubmission?, String>((ref, id) {
  return ref.watch(adminRepositoryProvider).watchSubmission(id);
});

final adminCategoriesProvider =
    StreamProvider.autoDispose<List<AdminCategory>>((ref) {
  return ref.watch(adminRepositoryProvider).watchCategories();
});

/// The bookings list, optionally for one status.
final adminBookingsProvider = StreamProvider.autoDispose
    .family<List<Booking>, BookingStatus?>((ref, status) {
  return ref.watch(adminRepositoryProvider).watchBookings(status: status);
});

final adminBookingProvider =
    StreamProvider.autoDispose.family<Booking?, String>((ref, id) {
  return ref.watch(adminRepositoryProvider).watchBooking(id);
});

final adminBookingEventsProvider = StreamProvider.autoDispose
    .family<List<BookingEvent>, String>((ref, id) {
  return ref.watch(adminRepositoryProvider).watchBookingEvents(id);
});

/// A download link for a verification document.
final adminDocumentUrlProvider =
    FutureProvider.autoDispose.family<String, String>((ref, path) {
  return ref.watch(adminRepositoryProvider).documentUrl(path);
});
