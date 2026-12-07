import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/quotations/quotation_providers.dart';
import 'package:fixit_pro/mobile/features/bookings/application/booking_controller.dart';
import 'package:fixit_pro/mobile/features/bookings/application/quotation_controller.dart';

import 'booking_fakes.dart';

void main() {
  late FakeQuotationRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = FakeQuotationRepository();
    container = ProviderContainer(
      overrides: [quotationRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.listen(quotationActionsControllerProvider, (_, _) {});
  });

  QuotationActionsController controller() =>
      container.read(quotationActionsControllerProvider.notifier);
  BookingActionState state() => container.read(quotationActionsControllerProvider);

  test('submit sends the price and the trimmed description', () async {
    final ok = await controller().submit(
      bookingId: 'b1',
      price: 2500,
      description: '  Replace the tap  ',
    );
    expect(ok, isTrue);
    expect(repo.submittedBookingId, 'b1');
    expect(repo.submittedPrice, 2500);
    expect(repo.submittedDescription, 'Replace the tap');
    expect(state().isBusy, isFalse);
    expect(state().errorMessage, isNull);
  });

  test('a refused quotation shows the server message', () async {
    repo.error = FirebaseFunctionsException(
      message: 'You can send at most 3 quotations.',
      code: 'failed-precondition',
    );
    final ok = await controller().submit(
      bookingId: 'b1',
      price: 2500,
      description: 'Replace the tap',
    );
    expect(ok, isFalse);
    expect(state().errorMessage, contains('at most 3'));
    expect(state().isBusy, isFalse);
  });

  test('accept and reject reach the repository', () async {
    expect(await controller().respond('q1', accept: true), isTrue);
    expect(repo.respondedId, 'q1');
    expect(repo.respondAccept, isTrue);

    expect(
      await controller().respond('q1', accept: false, reason: '  Too high '),
      isTrue,
    );
    expect(repo.respondAccept, isFalse);
    expect(repo.respondReason, 'Too high');
  });

  test('an unexpected error becomes a friendly message', () async {
    repo.error = StateError('boom');
    expect(await controller().respond('q1', accept: true), isFalse);
    expect(state().errorMessage, contains('went wrong'));
  });
}
