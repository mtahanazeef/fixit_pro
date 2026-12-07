import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/models/user_role.dart';
import '../../../../../core/notifications/notification_providers.dart';

/// The bell in the app bar, with the number of unread notifications.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key, required this.viewer});

  final UserRole viewer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationCountProvider);
    return IconButton(
      tooltip: 'Notifications',
      icon: Badge.count(
        count: unread,
        isLabelVisible: unread > 0,
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () => context.push(
        viewer == UserRole.provider
            ? '/provider/notifications'
            : '/customer/notifications',
      ),
    );
  }
}
