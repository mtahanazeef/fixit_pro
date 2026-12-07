import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';

import '../profile/profile_errors.dart';

/// The chosen document photo is bigger than the Storage rules allow.
class DocumentTooLargeException implements Exception {
  const DocumentTooLargeException();
}

/// The largest document photo the Storage rules accept (5 MB).
const int maxDocumentBytes = 5 * 1024 * 1024;

/// Turns an error into a short message that is safe to show.
String providerErrorMessage(Object error) {
  if (error is DocumentTooLargeException) {
    return 'That photo is too large. Choose one under 5 MB.';
  }
  if (error is FirebaseFunctionsException) {
    return switch (error.code) {
      // Our own functions write these messages for the user
      // ("Please add: ..."), so they are safe to show.
      'failed-precondition' || 'invalid-argument' =>
        error.message ?? 'Please check your profile and try again.',
      'permission-denied' || 'unauthenticated' =>
        'You do not have permission to do that.',
      'unavailable' || 'deadline-exceeded' =>
        'No internet connection. Please try again.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  if (error is FirebaseException) return profileErrorMessage(error);
  return 'Something went wrong. Please try again.';
}
