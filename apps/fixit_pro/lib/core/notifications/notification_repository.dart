import 'package:cloud_firestore/cloud_firestore.dart';

import 'app_notification.dart';

/// Reads the signed-in user's notifications. The only thing the app may
/// change is `isRead` (see firestore.rules); the backend creates them.
class NotificationRepository {
  NotificationRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _items(String uid) =>
      _db.collection('notifications').doc(uid).collection('items');

  /// The latest 50, newest first.
  Stream<List<AppNotification>> watch(String uid) {
    return _items(uid)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              AppNotification.fromMap(doc.id, doc.data()),
          ],
        );
  }

  Future<void> markRead(String uid, String id) {
    return _items(uid).doc(id).update({'isRead': true});
  }

  Future<void> markAllRead(String uid, Iterable<String> ids) {
    final batch = _db.batch();
    for (final id in ids) {
      batch.update(_items(uid).doc(id), {'isRead': true});
    }
    return batch.commit();
  }
}
