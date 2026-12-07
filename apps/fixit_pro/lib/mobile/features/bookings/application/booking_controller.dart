import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/bookings/booking_errors.dart';
import '../../../../core/bookings/booking_providers.dart';

/// What the booking screens need to show: busy or not, and any error.
class BookingActionState {
  const BookingActionState({this.isBusy = false, this.errorMessage});

  final bool isBusy;
  final String? errorMessage;
}

/// Creates, cancels and answers bookings. Errors become a friendly message.
class BookingActionsController extends Notifier<BookingActionState> {
  @override
  BookingActionState build() => const BookingActionState();

  String _uid() {
    final uid = ref.read(sessionProvider).value?.uid;
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  /// Uploads the photos, then creates the booking. Returns the new booking
  /// id, or null if something failed (the message is in the state).
  Future<String?> createBooking({
    required String providerId,
    required String categoryId,
    required String description,
    required String address,
    required String preferredDate,
    required String preferredTime,
    required List<Uint8List> images,
  }) async {
    String? bookingId;
    final ok = await _run(() async {
      // The Storage rules reject photos of 3 MB or more; fail early instead.
      if (images.any((bytes) => bytes.length >= maxBookingImageBytes)) {
        throw const BookingImageTooLargeException();
      }
      final id = ref.read(bookingIdGeneratorProvider)();
      final repo = ref.read(bookingRepositoryProvider);
      await repo.uploadImages(uid: _uid(), bookingId: id, images: images);
      await repo.createBooking(
        bookingId: id,
        providerId: providerId,
        categoryId: categoryId,
        description: description.trim(),
        address: address.trim(),
        preferredDate: preferredDate,
        preferredTime: preferredTime,
        imageCount: images.length,
      );
      bookingId = id;
    });
    return ok ? bookingId : null;
  }

  Future<bool> cancel(String bookingId, {String? reason}) {
    return _run(
      () => ref
          .read(bookingRepositoryProvider)
          .cancelBooking(bookingId, reason: reason?.trim()),
    );
  }

  Future<bool> respond(String bookingId,
      {required bool accept, String? reason}) {
    return _run(
      () => ref
          .read(bookingRepositoryProvider)
          .respondToBooking(bookingId, accept: accept, reason: reason?.trim()),
    );
  }

  Future<bool> startJob(String bookingId, {String? note}) {
    return _run(
      () => ref
          .read(bookingRepositoryProvider)
          .startJob(bookingId, note: note?.trim()),
    );
  }

  Future<bool> completeJob(String bookingId, {String? note}) {
    return _run(
      () => ref
          .read(bookingRepositoryProvider)
          .completeJob(bookingId, note: note?.trim()),
    );
  }

  Future<bool> _run(Future<void> Function() action) async {
    state = const BookingActionState(isBusy: true);
    try {
      await action();
      // The screen may have been closed while waiting.
      if (ref.mounted) state = const BookingActionState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = BookingActionState(errorMessage: bookingErrorMessage(error));
      }
      return false;
    }
  }
}

final bookingActionsControllerProvider =
    NotifierProvider.autoDispose<BookingActionsController, BookingActionState>(
  BookingActionsController.new,
);
