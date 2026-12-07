import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/bookings/booking_errors.dart';
import '../../../../core/quotations/quotation_providers.dart';
import 'booking_controller.dart';

/// Sends a quotation (provider) and answers one (customer).
/// Errors become a friendly message, in the same state as the bookings.
class QuotationActionsController extends Notifier<BookingActionState> {
  @override
  BookingActionState build() => const BookingActionState();

  Future<bool> submit({
    required String bookingId,
    required int price,
    required String description,
  }) {
    return _run(
      () => ref.read(quotationRepositoryProvider).submitQuotation(
            bookingId: bookingId,
            estimatedPrice: price,
            description: description.trim(),
          ),
    );
  }

  Future<bool> respond(String quotationId,
      {required bool accept, String? reason}) {
    return _run(
      () => ref.read(quotationRepositoryProvider).respondToQuotation(
            quotationId,
            accept: accept,
            reason: reason?.trim(),
          ),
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

final quotationActionsControllerProvider =
    NotifierProvider.autoDispose<QuotationActionsController, BookingActionState>(
  QuotationActionsController.new,
);
