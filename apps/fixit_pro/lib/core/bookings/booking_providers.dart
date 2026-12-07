import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../firebase/firebase_bootstrap.dart';
import 'booking.dart';
import 'booking_event.dart';
import 'booking_repository.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  return BookingRepository(
    FirebaseFirestore.instance,
    FirebaseStorage.instance,
    FirebaseBootstrap.functions,
  );
});

/// Makes the id of a new booking (24 random letters and digits). The app
/// picks it before uploading photos. Tests replace it with a fixed id.
final bookingIdGeneratorProvider = Provider<String Function()>((ref) {
  final random = Random.secure();
  const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return () => List.generate(
        24,
        (_) => alphabet[random.nextInt(alphabet.length)],
      ).join();
});

/// The signed-in customer's bookings, newest first.
final customerBookingsProvider = StreamProvider.autoDispose<List<Booking>>((ref) {
  final uid = ref.watch(sessionProvider.select((s) => s.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(bookingRepositoryProvider).watchCustomerBookings(uid);
});

/// Booking requests sent to the signed-in provider, newest first.
final providerBookingsProvider = StreamProvider.autoDispose<List<Booking>>((ref) {
  final uid = ref.watch(sessionProvider.select((s) => s.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(bookingRepositoryProvider).watchProviderBookings(uid);
});

/// One booking, live.
final bookingProvider =
    StreamProvider.autoDispose.family<Booking?, String>((ref, id) {
  return ref.watch(bookingRepositoryProvider).watchBooking(id);
});

/// The history of one booking, oldest first, live.
final bookingEventsProvider =
    StreamProvider.autoDispose.family<List<BookingEvent>, String>((ref, id) {
  return ref.watch(bookingRepositoryProvider).watchEvents(id);
});

/// A link for a stored booking photo.
final bookingImageUrlProvider =
    FutureProvider.autoDispose.family<String, String>((ref, path) {
  return ref.watch(bookingRepositoryProvider).imageUrl(path);
});
