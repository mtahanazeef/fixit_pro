import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/bookings/booking_errors.dart';
import 'package:fixit_pro/core/bookings/booking_providers.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/mobile/features/bookings/application/booking_controller.dart';

import 'booking_fakes.dart';

void main() {
  late FakeBookingRepository repo;
  late ProviderContainer container;

  setUp(() async {
    repo = FakeBookingRepository();
    container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(
          (ref) => Stream.value(
            const AuthSession(
              uid: 'c1',
              emailVerified: true,
              role: UserRole.customer,
            ),
          ),
        ),
        bookingRepositoryProvider.overrideWithValue(repo),
        bookingIdGeneratorProvider.overrideWithValue(() => 'fixedbookingid1234567890'),
      ],
    );
    addTearDown(container.dispose);
    // Riverpod pauses a stream provider nobody listens to, so listen first,
    // then wait for the fake session and keep the controller alive.
    container.listen(sessionProvider, (_, _) {});
    await container.read(sessionProvider.future);
    container.listen(bookingActionsControllerProvider, (_, _) {});
  });

  BookingActionsController controller() =>
      container.read(bookingActionsControllerProvider.notifier);
  BookingActionState state() => container.read(bookingActionsControllerProvider);

  Future<String?> create({List<Uint8List> images = const []}) =>
      controller().createBooking(
        providerId: 'p1',
        categoryId: 'plumbing',
        description: '  Sink is leaking badly  ',
        address: ' House 5, Lahore ',
        preferredDate: '2026-12-03',
        preferredTime: '10:00',
        images: images,
      );

  test('createBooking uploads the photos first, then creates the booking', () async {
    final photo = Uint8List.fromList([1, 2, 3]);
    final id = await create(images: [photo, photo]);

    expect(id, 'fixedbookingid1234567890');
    expect(repo.calls, ['upload', 'create']);
    expect(repo.uploadedUid, 'c1');
    expect(repo.uploadedBookingId, id);
    expect(repo.created!['bookingId'], id);
    expect(repo.created!['imageCount'], 2);
    expect(repo.created!['description'], 'Sink is leaking badly');
    expect(repo.created!['address'], 'House 5, Lahore');
    expect(repo.created!['providerId'], 'p1');
    expect(state().isBusy, isFalse);
    expect(state().errorMessage, isNull);
  });

  test('a photo of 3 MB or more is rejected before anything is sent', () async {
    final id = await create(images: [Uint8List(maxBookingImageBytes)]);

    expect(id, isNull);
    expect(repo.calls, isEmpty);
    expect(state().errorMessage, contains('too large'));
  });

  test('if the upload fails, no booking is created', () async {
    repo.error = StateError('boom');
    final id = await create(images: [Uint8List.fromList([1])]);

    expect(id, isNull);
    expect(repo.calls, ['upload']);
    expect(state().errorMessage, contains('went wrong'));
  });

  test('the server message is shown when the booking is refused', () async {
    repo.error = FirebaseFunctionsException(
      message: 'That time has already passed today.',
      code: 'invalid-argument',
    );
    expect(await create(), isNull);
    expect(state().errorMessage, 'That time has already passed today.');
    expect(state().isBusy, isFalse);
  });

  test('cancel sends the booking id and the trimmed reason', () async {
    final ok = await controller().cancel('b1', reason: '  Fixed it myself ');
    expect(ok, isTrue);
    expect(repo.cancelledId, 'b1');
    expect(repo.cancelReason, 'Fixed it myself');
  });

  test('cancel failure becomes a message', () async {
    repo.error = FirebaseFunctionsException(
      message: 'A confirmed booking cannot become cancelled.',
      code: 'failed-precondition',
    );
    expect(await controller().cancel('b1'), isFalse);
    expect(state().errorMessage, contains('cannot become cancelled'));
  });

  test('respond accepts and rejects', () async {
    expect(await controller().respond('b1', accept: true), isTrue);
    expect(repo.respondAccept, isTrue);

    expect(
      await controller().respond('b1', accept: false, reason: ' Fully booked this week '),
      isTrue,
    );
    expect(repo.respondAccept, isFalse);
    expect(repo.respondReason, 'Fully booked this week');
  });
}
