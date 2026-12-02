import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Turns any error from sign-in, registration or password reset into a
/// short message that is safe to show to the user.
String authErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' =>
        'Incorrect email or password.',
      'invalid-email' => 'Enter a valid email address.',
      'user-disabled' => 'This account has been disabled.',
      'too-many-requests' => 'Too many attempts. Please wait and try again.',
      'network-request-failed' => 'No internet connection.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  if (error is FirebaseFunctionsException) {
    return switch (error.code) {
      // These messages are written by our own function and are safe to show.
      'invalid-argument' ||
      'already-exists' =>
        error.message ?? 'Please check your details and try again.',
      'unavailable' ||
      'deadline-exceeded' =>
        'Cannot reach the server. Check your connection.',
      _ => 'Could not complete the request. Please try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}
