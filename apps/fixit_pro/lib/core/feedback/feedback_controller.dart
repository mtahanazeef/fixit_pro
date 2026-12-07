import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../mobile/features/bookings/application/booking_controller.dart';
import 'complaint.dart';
import 'feedback_providers.dart';

/// A short message that is safe to show. Our own functions write the texts
/// for the first group, so they are shown as they are.
String feedbackErrorMessage(Object error) {
  if (error is FirebaseFunctionsException) {
    return switch (error.code) {
      'invalid-argument' ||
      'failed-precondition' ||
      'already-exists' ||
      'not-found' ||
      'permission-denied' =>
        error.message ?? 'The request was refused.',
      'unauthenticated' => 'Please sign in again.',
      'unavailable' || 'deadline-exceeded' =>
        'Cannot reach the server. Check the connection.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}

/// Sends reviews and complaints, and (for admins) resolves complaints.
class FeedbackController extends Notifier<BookingActionState> {
  @override
  BookingActionState build() => const BookingActionState();

  Future<bool> _run(Future<void> Function() action) async {
    if (state.isBusy) return false;
    state = const BookingActionState(isBusy: true);
    try {
      await action();
      if (ref.mounted) state = const BookingActionState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = BookingActionState(errorMessage: feedbackErrorMessage(error));
      }
      return false;
    }
  }

  void clearError() => state = const BookingActionState();

  /// Returns true if the review was saved.
  Future<bool> submitReview(String bookingId, int rating, String comment) {
    if (rating < 1 || rating > 5) {
      state = const BookingActionState(errorMessage: 'Choose a rating from 1 to 5 stars.');
      return Future.value(false);
    }
    return _run(
      () => ref.read(feedbackRepositoryProvider).submitReview(bookingId, rating, comment),
    );
  }

  Future<bool> fileComplaint(
    String bookingId,
    ComplaintReason reason,
    String description,
  ) {
    return _run(
      () => ref.read(feedbackRepositoryProvider).fileComplaint(bookingId, reason, description),
    );
  }

  Future<bool> resolveComplaint(
    String complaintId, {
    required bool resolved,
    required String note,
  }) {
    return _run(
      () => ref
          .read(feedbackRepositoryProvider)
          .resolveComplaint(complaintId, resolved: resolved, note: note),
    );
  }
}

final feedbackControllerProvider =
    NotifierProvider.autoDispose<FeedbackController, BookingActionState>(
  FeedbackController.new,
);
