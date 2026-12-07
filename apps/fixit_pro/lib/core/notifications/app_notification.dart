import 'package:cloud_firestore/cloud_firestore.dart';

/// One in-app notification, from `notifications/{uid}/items/{id}`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.type = 'booking',
    this.bookingId = '',
    this.isRead = false,
    this.createdAt,
  });

  final String id;
  final String title;
  final String body;

  /// `booking` or `chat`.
  final String type;
  final String bookingId;
  final bool isRead;
  final DateTime? createdAt;

  bool get isChat => type == 'chat';

  /// Tolerant of missing or wrongly typed fields.
  factory AppNotification.fromMap(String id, Map<String, dynamic> data) {
    String text(String key) {
      final value = data[key];
      return value is String ? value : '';
    }

    final created = data['createdAt'];
    return AppNotification(
      id: id,
      title: text('title'),
      body: text('body'),
      type: text('type').isEmpty ? 'booking' : text('type'),
      bookingId: text('bookingId'),
      isRead: data['isRead'] == true,
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }
}
