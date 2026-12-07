import 'package:cloud_firestore/cloud_firestore.dart';

import '../bookings/booking_status.dart';
import '../models/user_role.dart';

/// Chat is open once the provider accepted, and stays open after the job.
/// The backend repeats this rule (functions/chats.py).
bool chatIsOpen(BookingStatus status) => switch (status) {
      BookingStatus.accepted ||
      BookingStatus.quotationSent ||
      BookingStatus.confirmed ||
      BookingStatus.inProgress ||
      BookingStatus.completed =>
        true,
      BookingStatus.requested ||
      BookingStatus.rejected ||
      BookingStatus.cancelled =>
        false,
    };

/// One message from `chats/{bookingId}/messages/{id}`.
class ChatMessage {
  const ChatMessage({
    required this.messageId,
    required this.senderId,
    required this.text,
    this.createdAt,
  });

  final String messageId;
  final String senderId;
  final String text;
  final DateTime? createdAt;

  /// Tolerant of missing or wrongly typed fields.
  factory ChatMessage.fromMap(String id, Map<String, dynamic> data) {
    final sender = data['senderId'];
    final text = data['text'];
    final created = data['createdAt'];
    return ChatMessage(
      messageId: id,
      senderId: sender is String ? sender : '',
      text: text is String ? text : '',
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }
}

/// The chat document: last message and the unread counters.
class ChatSummary {
  const ChatSummary({
    required this.bookingId,
    this.lastMessage = '',
    this.customerUnread = 0,
    this.providerUnread = 0,
  });

  final String bookingId;
  final String lastMessage;
  final int customerUnread;
  final int providerUnread;

  factory ChatSummary.fromMap(String id, Map<String, dynamic> data) {
    int count(String key) {
      final value = data[key];
      return value is num ? value.toInt() : 0;
    }

    final last = data['lastMessage'];
    return ChatSummary(
      bookingId: id,
      lastMessage: last is String ? last : '',
      customerUnread: count('customerUnread'),
      providerUnread: count('providerUnread'),
    );
  }

  int unreadFor(UserRole role) =>
      role == UserRole.provider ? providerUnread : customerUnread;
}
