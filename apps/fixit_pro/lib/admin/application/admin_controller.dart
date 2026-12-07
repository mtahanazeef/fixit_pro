import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/admin/admin_providers.dart';

/// Busy flag and the last error of an admin action.
class AdminActionState {
  const AdminActionState({this.isBusy = false, this.errorMessage});

  final bool isBusy;
  final String? errorMessage;
}

/// A short message that is safe to show an admin.
String adminErrorMessage(Object error) {
  if (error is FirebaseFunctionsException) {
    return switch (error.code) {
      // Our own functions write these messages, so they are safe to show.
      'invalid-argument' ||
      'failed-precondition' ||
      'already-exists' ||
      'not-found' ||
      'permission-denied' =>
        error.message ?? 'The request was refused.',
      'unauthenticated' => 'Please sign in again.',
      'unavailable' || 'deadline-exceeded' =>
        'Cannot reach the server. Check the connection.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}

/// Runs the admin's changes (review, suspend, categories).
class AdminActionsController extends Notifier<AdminActionState> {
  @override
  AdminActionState build() => const AdminActionState();

  Future<bool> reviewProvider(String id,
          {required bool approve, String? reason}) =>
      _run(() => ref
          .read(adminRepositoryProvider)
          .reviewProvider(id, approve: approve, reason: reason?.trim()));

  Future<bool> setUserActive(String uid, {required bool active}) => _run(
        () => ref
            .read(adminRepositoryProvider)
            .setUserActive(uid, active: active),
      );

  Future<bool> saveCategory({
    required String id,
    required String name,
    required int sortOrder,
    required bool isActive,
    required bool isNew,
  }) =>
      _run(() => ref.read(adminRepositoryProvider).saveCategory(
            id: id.trim(),
            name: name.trim(),
            sortOrder: sortOrder,
            isActive: isActive,
            isNew: isNew,
          ));

  void clearError() => state = const AdminActionState();

  Future<bool> _run(Future<void> Function() action) async {
    state = const AdminActionState(isBusy: true);
    try {
      await action();
      if (ref.mounted) state = const AdminActionState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = AdminActionState(errorMessage: adminErrorMessage(error));
      }
      return false;
    }
  }
}

final adminActionsControllerProvider =
    NotifierProvider.autoDispose<AdminActionsController, AdminActionState>(
  AdminActionsController.new,
);
