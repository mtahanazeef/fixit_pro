import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/bookings/booking_errors.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../../bookings/application/booking_controller.dart';

/// Pauses or resumes new booking requests for the signed-in provider.
class AvailabilityController extends Notifier<BookingActionState> {
  @override
  BookingActionState build() => const BookingActionState();

  Future<bool> setAvailable(bool available) async {
    state = const BookingActionState(isBusy: true);
    try {
      final uid = ref.read(sessionProvider).value?.uid;
      if (uid == null) throw StateError('Not signed in');
      await ref
          .read(providerRepositoryProvider)
          .setAvailability(uid: uid, available: available);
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

final availabilityControllerProvider =
    NotifierProvider.autoDispose<AvailabilityController, BookingActionState>(
  AvailabilityController.new,
);
