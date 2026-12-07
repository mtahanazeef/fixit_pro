import 'package:firebase_core/firebase_core.dart';

/// The chosen photo is bigger than the Storage rules allow.
class PhotoTooLargeException implements Exception {
  const PhotoTooLargeException();
}

/// The largest photo the Storage rules accept (2 MB).
const int maxPhotoBytes = 2 * 1024 * 1024;

/// Turns an error from saving a profile or photo into a short message that
/// is safe to show to the user.
String profileErrorMessage(Object error) {
  if (error is PhotoTooLargeException) {
    return 'That photo is too large. Choose one under 2 MB.';
  }
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' ||
      'unauthorized' ||
      'unauthenticated' =>
        'You do not have permission to do that.',
      'unavailable' ||
      'network-request-failed' ||
      'retry-limit-exceeded' =>
        'No internet connection. Please try again.',
      'canceled' => 'The upload was cancelled.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}
