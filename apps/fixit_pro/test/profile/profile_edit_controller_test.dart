import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/photo_picker.dart';
import 'package:fixit_pro/core/profile/profile_errors.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/mobile/features/profile/application/profile_edit_controller.dart';

import 'fakes.dart';

void main() {
  late FakeProfileRepository repo;
  late FakePhotoPicker picker;
  late ProviderContainer container;

  setUp(() async {
    repo = FakeProfileRepository();
    picker = FakePhotoPicker();
    container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(
          (ref) => Stream.value(
            const AuthSession(
              uid: 'u1',
              emailVerified: true,
              role: UserRole.customer,
            ),
          ),
        ),
        profileRepositoryProvider.overrideWithValue(repo),
        photoPickerProvider.overrideWithValue(picker),
      ],
    );
    addTearDown(container.dispose);
    // Riverpod pauses providers nobody listens to, so listen to the fake
    // session first (the router does this in the real app), then wait for it.
    container.listen(sessionProvider, (_, _) {});
    await container.read(sessionProvider.future);
    container.listen(profileEditControllerProvider, (_, _) {});
  });

  ProfileEditController controller() =>
      container.read(profileEditControllerProvider.notifier);
  ProfileEditState state() => container.read(profileEditControllerProvider);

  test('saveDetails sends cleaned values for the signed-in user', () async {
    final ok = await controller().saveDetails(
      fullName: '  Ali   Raza ',
      phone: '0300 111-2222',
    );

    expect(ok, isTrue);
    expect(repo.savedUid, 'u1');
    expect(repo.savedFullName, 'Ali Raza');
    expect(repo.savedPhone, '03001112222');
    expect(state().isBusy, isFalse);
    expect(state().errorMessage, isNull);
  });

  test('saveDetails turns a failure into a friendly message', () async {
    repo.error = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'permission-denied',
    );

    final ok = await controller().saveDetails(
      fullName: 'Ali Raza',
      phone: '03001112222',
    );

    expect(ok, isFalse);
    expect(state().isBusy, isFalse);
    expect(state().errorMessage, contains('permission'));
  });

  test('changePhoto uploads the picked photo', () async {
    picker.result = Uint8List.fromList([1, 2, 3]);

    final ok = await controller().changePhoto(PhotoSource.gallery);

    expect(ok, isTrue);
    expect(picker.lastSource, PhotoSource.gallery);
    expect(repo.uploadedBytes, [1, 2, 3]);
    expect(repo.savedUid, 'u1');
  });

  test('cancelling the picker uploads nothing and shows no error', () async {
    picker.result = null;

    final ok = await controller().changePhoto(PhotoSource.camera);

    expect(ok, isTrue);
    expect(repo.uploadedBytes, isNull);
    expect(state().errorMessage, isNull);
  });

  test('a photo of 2 MB or more is rejected before uploading', () async {
    picker.result = Uint8List(maxPhotoBytes);

    final ok = await controller().changePhoto(PhotoSource.gallery);

    expect(ok, isFalse);
    expect(repo.uploadedBytes, isNull);
    expect(state().errorMessage, contains('too large'));
  });

  test('removePhoto removes the photo of the signed-in user', () async {
    final ok = await controller().removePhoto();

    expect(ok, isTrue);
    expect(repo.removedUid, 'u1');
  });

  test('an upload failure is reported', () async {
    picker.result = Uint8List.fromList([1]);
    repo.error = FirebaseException(plugin: 'firebase_storage', code: 'unauthorized');

    final ok = await controller().changePhoto(PhotoSource.gallery);

    expect(ok, isFalse);
    expect(state().errorMessage, contains('permission'));
  });
}
