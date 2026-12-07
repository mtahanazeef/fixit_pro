import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/bookings/booking_errors.dart';
import '../../../../core/chat/chat_providers.dart';
import '../../bookings/application/booking_controller.dart';

/// Sends chat messages. Errors become a friendly message.
class ChatActionsController extends Notifier<BookingActionState> {
  @override
  BookingActionState build() => const BookingActionState();

  /// Returns true if the message was sent.
  Future<bool> send(String bookingId, String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return false;
    state = const BookingActionState(isBusy: true);
    try {
      await ref.read(chatRepositoryProvider).sendMessage(bookingId, clean);
      if (ref.mounted) state = const BookingActionState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = BookingActionState(errorMessage: bookingErrorMessage(error));
      }
      return false;
    }
  }

  /// Opening a chat clears the unread counter. A failure here is not worth
  /// bothering the user with.
  Future<void> markRead(String bookingId) async {
    try {
      await ref.read(chatRepositoryProvider).markRead(bookingId);
    } catch (_) {}
  }
}

final chatActionsControllerProvider =
    NotifierProvider.autoDispose<ChatActionsController, BookingActionState>(
  ChatActionsController.new,
);
