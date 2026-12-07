import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/profile/photo_picker.dart';
import '../../../../core/profile/profile_errors.dart';
import '../../../../core/profile/profile_providers.dart';
import '../../../../core/profile/text_normalizers.dart';

/// What the edit screen needs to show: busy or not, and any error.
class ProfileEditState {
  const ProfileEditState({this.isBusy = false, this.errorMessage});

  final bool isBusy;
  final String? errorMessage;
}

/// Saves profile details and changes or removes the profile photo.
/// Each action returns true on success; errors become a friendly message.
class ProfileEditController extends Notifier<ProfileEditState> {
  @override
  ProfileEditState build() => const ProfileEditState();

  String _uid() {
    final uid = ref.read(sessionProvider).value?.uid;
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  Future<bool> saveDetails({
    required String fullName,
    required String phone,
  }) {
    return _run(
      () => ref.read(profileRepositoryProvider).updateDetails(
            uid: _uid(),
            fullName: normalizeName(fullName),
            phone: normalizePhone(phone),
          ),
    );
  }

  /// Picks a photo and uploads it. Cancelling the picker is not an error.
  Future<bool> changePhoto(PhotoSource source) {
    return _run(() async {
      final bytes = await ref.read(photoPickerProvider).pick(source);
      if (bytes == null) return;
      // The Storage rules reject files of 2 MB or more; fail early instead.
      if (bytes.length >= maxPhotoBytes) throw const PhotoTooLargeException();
      await ref
          .read(profileRepositoryProvider)
          .uploadAvatar(uid: _uid(), bytes: bytes);
    });
  }

  Future<bool> removePhoto() {
    return _run(
      () => ref.read(profileRepositoryProvider).removeAvatar(_uid()),
    );
  }

  Future<bool> _run(Future<void> Function() action) async {
    state = const ProfileEditState(isBusy: true);
    try {
      await action();
      // The screen may have been closed while waiting.
      if (ref.mounted) state = const ProfileEditState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = ProfileEditState(errorMessage: profileErrorMessage(error));
      }
      return false;
    }
  }
}

final profileEditControllerProvider =
    NotifierProvider.autoDispose<ProfileEditController, ProfileEditState>(
  ProfileEditController.new,
);
