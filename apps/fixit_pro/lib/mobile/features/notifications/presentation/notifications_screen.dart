import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/models/user_role.dart';
import '../../../../core/notifications/app_notification.dart';
import '../../../../core/notifications/notification_providers.dart';
import '../../bookings/presentation/widgets/booking_timeline.dart';

/// Where tapping a notification goes: the booking, or its chat.
String notificationRoute(AppNotification note, UserRole viewer) {
  final base = viewer == UserRole.provider
      ? '/provider/requests/${note.bookingId}'
      : '/customer/bookings/${note.bookingId}';
  return note.isChat ? '$base/chat' : base;
}

/// The signed-in user's notifications, newest first.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key, required this.viewer});

  final UserRole viewer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final uid = ref.watch(sessionProvider.select((s) => s.value?.uid));
    final repo = ref.read(notificationRepositoryProvider);
    final unread = (notifications.value ?? const <AppNotification>[])
        .where((n) => !n.isRead)
        .map((n) => n.id)
        .toList();

    Future<void> open(AppNotification note) async {
      if (uid != null && !note.isRead) {
        try {
          await repo.markRead(uid, note.id);
        } catch (_) {}
      }
      if (note.bookingId.isNotEmpty && context.mounted) {
        context.push(notificationRoute(note, viewer));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread.isNotEmpty && uid != null)
            TextButton(
              onPressed: () async {
                try {
                  await repo.markAllRead(uid, unread);
                } catch (_) {}
              },
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: notifications.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load your notifications.')),
        data: (list) => list.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No notifications yet.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    children: [
                      for (final note in list)
                        ListTile(
                          leading: Icon(
                            note.isChat
                                ? Icons.chat_bubble_outline
                                : Icons.event_note_outlined,
                          ),
                          title: Text(
                            note.title,
                            style: TextStyle(
                              fontWeight: note.isRead
                                  ? FontWeight.normal
                                  : FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            '${note.body}\n${formatEventTime(note.createdAt)}',
                          ),
                          isThreeLine: true,
                          trailing: note.isRead
                              ? null
                              : const Icon(Icons.circle, size: 10),
                          onTap: () => open(note),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
