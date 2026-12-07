import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/auth/auth_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/profile/photo_picker.dart';
import 'package:fixit_pro/core/profile/profile_providers.dart';
import 'package:fixit_pro/core/provider_profile/provider_errors.dart';
import 'package:fixit_pro/core/provider_profile/provider_profile.dart';
import 'package:fixit_pro/core/provider_profile/provider_providers.dart';
import 'package:fixit_pro/mobile/features/provider/application/provider_controllers.dart';

import '../profile/fakes.dart';
import 'provider_fakes.dart';

void main() {
  late FakeProviderRepository repo;
  late FakePhotoPicker picker;
  late ProviderContainer container;

  setUp(() async {
    repo = FakeProviderRepository();
    picker = FakePhotoPicker();
    container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(
          (ref) => Stream.value(
            const AuthSession(
              uid: 'u1',
              emailVerified: true,
              role: UserRole.provider,
            ),
          ),
        ),
        providerRepositoryProvider.overrideWithValue(repo),
        photoPickerProvider.overrideWithValue(picker),
      ],
    );
    addTearDown(container.dispose);
    // Riverpod pauses a stream provider nobody listens to, so listen first,
    // then wait for the fake session and keep the controller alive.
    container.listen(sessionProvider, (_, _) {});
    await container.read(sessionProvider.future);
    container.listen(providerActionsControllerProvider, (_, _) {});
  });

  ProviderActionsController controller() =>
      container.read(providerActionsControllerProvider.notifier);
  ProviderActionState state() => container.read(providerActionsControllerProvider);

  test('saveProfile sends cleaned values for the signed-in provider', () async {
    final ok = await controller().saveProfile(
      description: '  Plumber in Lahore  ',
      experienceYears: 5,
      skills: ['  Pipe   fitting ', 'pipe fitting', ''],
      serviceAreas: ['Johar Town', ' johar  town'],
      categoryIds: ['plumbing'],
    );

    expect(ok, isTrue);
    expect(repo.savedUid, 'u1');
    expect(repo.savedDescription, 'Plumber in Lahore');
    expect(repo.savedYears, 5);
    expect(repo.savedSkills, ['Pipe fitting']);
    expect(repo.savedAreas, ['Johar Town']);
    expect(repo.savedCategoryIds, ['plumbing']);
    expect(state().isBusy, isFalse);
    expect(state().errorMessage, isNull);
  });

  test('saveProfile turns a failure into a friendly message', () async {
    repo.error = StateError('boom');
    final ok = await controller().saveProfile(
      description: 'x',
      experienceYears: 0,
      skills: [],
      serviceAreas: [],
      categoryIds: [],
    );
    expect(ok, isFalse);
    expect(state().errorMessage, contains('went wrong'));
  });

  test('uploadDocument asks for a larger photo and uploads it', () async {
    picker.result = Uint8List.fromList([1, 2, 3]);

    final ok = await controller()
        .uploadDocument(VerificationDocType.cnicFront, PhotoSource.camera);

    expect(ok, isTrue);
    expect(picker.lastSource, PhotoSource.camera);
    expect(picker.lastMaxDimension, 1600);
    expect(repo.uploadedType, VerificationDocType.cnicFront);
    expect(repo.uploadedBytes, [1, 2, 3]);
    expect(repo.savedUid, 'u1');
  });

  test('cancelling the picker uploads nothing and shows no error', () async {
    picker.result = null;
    final ok = await controller()
        .uploadDocument(VerificationDocType.cnicBack, PhotoSource.gallery);
    expect(ok, isTrue);
    expect(repo.uploadedBytes, isNull);
    expect(state().errorMessage, isNull);
  });

  test('a document of 5 MB or more is rejected before uploading', () async {
    picker.result = Uint8List(maxDocumentBytes);
    final ok = await controller()
        .uploadDocument(VerificationDocType.cnicFront, PhotoSource.gallery);
    expect(ok, isFalse);
    expect(repo.uploadedBytes, isNull);
    expect(state().errorMessage, contains('too large'));
  });

  test('removeDocument removes the chosen document', () async {
    final ok = await controller().removeDocument(VerificationDocType.certificate);
    expect(ok, isTrue);
    expect(repo.removedType, VerificationDocType.certificate);
  });

  test('submit calls the backend once', () async {
    expect(await controller().submit(), isTrue);
    expect(repo.submitCount, 1);
  });

  test('submit shows the server message when the profile is incomplete', () async {
    repo.error = FirebaseFunctionsException(
      message: 'Please add: at least one skill.',
      code: 'failed-precondition',
    );
    expect(await controller().submit(), isFalse);
    expect(state().errorMessage, 'Please add: at least one skill.');
    expect(state().isBusy, isFalse);
  });
}
