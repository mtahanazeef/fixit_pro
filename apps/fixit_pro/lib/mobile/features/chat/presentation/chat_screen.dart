import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/bookings/booking_providers.dart';
import '../../../../core/chat/chat_message.dart';
import '../../../../core/chat/chat_providers.dart';
import '../../../../core/models/user_role.dart';
import '../application/chat_controller.dart';
import 'widgets/message_bubble.dart';

/// The chat of one booking, between its customer and its provider.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.bookingId, required this.viewer});

  final String bookingId;
  final UserRole viewer;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Opening the chat, or receiving a message while it is open, clears the
    // unread counter. `fireImmediately` covers the unread messages that are
    // already there when the screen opens.
    ref.listenManual(chatSummaryProvider(widget.bookingId), (_, next) {
      final summary = next.value;
      if (summary != null && summary.unreadFor(widget.viewer) > 0) {
        ref
            .read(chatActionsControllerProvider.notifier)
            .markRead(widget.bookingId);
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final sent = await ref
        .read(chatActionsControllerProvider.notifier)
        .send(widget.bookingId, _text.text);
    if (sent && mounted) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uid = ref.watch(sessionProvider.select((s) => s.value?.uid));
    final booking = ref.watch(bookingProvider(widget.bookingId)).value;
    final messages = ref.watch(chatMessagesProvider(widget.bookingId));
    final action = ref.watch(chatActionsControllerProvider);

    final otherName = widget.viewer == UserRole.customer
        ? booking?.providerName
        : booking?.customerName;
    final open = booking != null && chatIsOpen(booking.status);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          otherName == null || otherName.isEmpty ? 'Chat' : otherName,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Expanded(
                  child: messages.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, _) =>
                        const Center(child: Text('Could not load the chat.')),
                    data: (list) => list.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'No messages yet. Say hello!',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView(
                            reverse: true,
                            padding: const EdgeInsets.all(16),
                            children: [
                              for (final message in list.reversed)
                                MessageBubble(
                                  message: message,
                                  mine: message.senderId == uid,
                                ),
                            ],
                          ),
                  ),
                ),
                if (booking != null && !open)
                  Container(
                    width: double.infinity,
                    color: theme.colorScheme.surfaceContainerHighest,
                    padding: const EdgeInsets.all(12),
                    child: const Text(
                      'Chat opens after the provider accepts the request.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (action.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      action.errorMessage!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          enabled: open,
                          maxLength: 1000,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.newline,
                          decoration: const InputDecoration(
                            hintText: 'Write a message',
                            counterText: '',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      IconButton.filled(
                        tooltip: 'Send',
                        onPressed: open && !action.isBusy ? _send : null,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
