import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';

import '../profile/profile_errors.dart';

/// A problem photo is bigger than the Storage rules allow.
class BookingImageTooLargeException implements Exception {
  const BookingImageTooLargeException();
}

/// The largest problem photo the Storage rules accept (3 MB).
const int maxBookingImageBytes = 3 * 1024 * 1024;

/// Turns an error into a short message that is safe to show.
String bookingErrorMessage(Object error) {
  if (error is BookingImageTooLargeException) {
    return 'A photo is too large. Choose photos under 3 MB.';
  }
  if (error is FirebaseFunctionsException) {
    return switch (error.code) {
      // Our own functions write these messages for the user, so they are
      // safe to show ("That time has already passed today.").
      'invalid-argument' ||
      'failed-precondition' ||
      'already-exists' ||
      'resource-exhausted' =>
        error.message ?? 'Please check the details and try again.',
      'not-found' => 'This booking could not be found.',
      'permission-denied' ||
      'unauthenticated' =>
        'You do not have permission to do that.',
      'unavailable' || 'deadline-exceeded' =>
        'No internet connection. Please try again.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  if (error is FirebaseException) return profileErrorMessage(error);
  return 'Something went wrong. Please try again.';
}
