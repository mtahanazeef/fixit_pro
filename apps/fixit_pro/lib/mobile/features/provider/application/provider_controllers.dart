import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/profile/photo_picker.dart';
import '../../../../core/profile/profile_providers.dart';
import '../../../../core/provider_profile/provider_errors.dart';
import '../../../../core/provider_profile/provider_profile.dart';
import '../../../../core/provider_profile/provider_providers.dart';

/// What the provider screens need to show: busy or not, and any error.
class ProviderActionState {
  const ProviderActionState({this.isBusy = false, this.errorMessage});

  final bool isBusy;
  final String? errorMessage;
}

/// Saves the professional profile, uploads documents and submits for review.
/// Each action returns true on success; errors become a friendly message.
class ProviderActionsController extends Notifier<ProviderActionState> {
  @override
  ProviderActionState build() => const ProviderActionState();

  String _uid() {
    final uid = ref.read(sessionProvider).value?.uid;
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  Future<bool> saveProfile({
    required String description,
    required int experienceYears,
    required List<String> skills,
    required List<String> serviceAreas,
    required List<String> categoryIds,
  }) {
    return _run(
      () => ref.read(providerRepositoryProvider).saveProfile(
            uid: _uid(),
            description: description.trim(),
            experienceYears: experienceYears,
            skills: normalizeTags(skills),
            serviceAreas: normalizeTags(serviceAreas),
            categoryIds: categoryIds,
          ),
    );
  }

  /// Picks a document photo and uploads it. Cancelling is not an error.
  Future<bool> uploadDocument(VerificationDocType type, PhotoSource source) {
    return _run(() async {
      final bytes = await ref
          .read(photoPickerProvider)
          .pick(source, maxDimension: 1600);
      if (bytes == null) return;
      // The Storage rules reject files of 5 MB or more; fail early instead.
      if (bytes.length >= maxDocumentBytes) {
        throw const DocumentTooLargeException();
      }
      await ref
          .read(providerRepositoryProvider)
          .uploadDocument(uid: _uid(), type: type, bytes: bytes);
    });
  }

  Future<bool> removeDocument(VerificationDocType type) {
    return _run(
      () => ref
          .read(providerRepositoryProvider)
          .removeDocument(uid: _uid(), type: type),
    );
  }

  Future<bool> submit() {
    return _run(() => ref.read(providerRepositoryProvider).submitForReview());
  }

  Future<bool> _run(Future<void> Function() action) async {
    state = const ProviderActionState(isBusy: true);
    try {
      await action();
      // The screen may have been closed while waiting.
      if (ref.mounted) state = const ProviderActionState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = ProviderActionState(errorMessage: providerErrorMessage(error));
      }
      return false;
    }
  }
}

final providerActionsControllerProvider =
    NotifierProvider.autoDispose<ProviderActionsController, ProviderActionState>(
  ProviderActionsController.new,
);
