import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import 'app_notification.dart';
import 'notification_repository.dart';
import 'push_service.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepository(FirebaseFirestore.instance);
});

/// The signed-in user's latest notifications, newest first.
final notificationsProvider =
    StreamProvider.autoDispose<List<AppNotification>>((ref) {
  final uid = ref.watch(sessionProvider.select((s) => s.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(notificationRepositoryProvider).watch(uid);
});

/// How many are unread (for the bell). Zero while loading or on error.
final unreadNotificationCountProvider = Provider.autoDispose<int>((ref) {
  final list = ref.watch(notificationsProvider).value ?? const [];
  return list.where((n) => !n.isRead).length;
});

final pushServiceProvider = Provider<PushService>((ref) => FirebasePushService());

/// Watching this registers the phone for push messages once a verified user
/// is signed in. Failures are ignored.
final pushRegistrationProvider = Provider<void>((ref) {
  final uid = ref.watch(
    sessionProvider.select(
      (s) => s.value?.emailVerified == true ? s.value?.uid : null,
    ),
  );
  if (uid == null) return;
  unawaited(ref.read(pushServiceProvider).register().catchError((_) {}));
});
