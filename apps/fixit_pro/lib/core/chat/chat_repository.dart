import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'chat_message.dart';

/// Reads a booking's chat and asks the backend to send messages. The app
/// never writes a message itself: the rules forbid it.
class ChatRepository {
  ChatRepository(this._db, this._functions);

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  DocumentReference<Map<String, dynamic>> _chat(String bookingId) =>
      _db.collection('chats').doc(bookingId);

  /// The latest 200 messages, oldest first.
  Stream<List<ChatMessage>> watchMessages(String bookingId) {
    return _chat(bookingId)
        .collection('messages')
        .orderBy('createdAt')
        .limitToLast(200)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              ChatMessage.fromMap(doc.id, doc.data()),
          ],
        );
  }

  /// Null until the first message is sent.
  Stream<ChatSummary?> watchChat(String bookingId) {
    return _chat(bookingId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : ChatSummary.fromMap(doc.id, data);
    });
  }

  Future<void> sendMessage(String bookingId, String text) async {
    await _functions
        .httpsCallable('send_message')
        .call({'bookingId': bookingId, 'text': text});
  }

  Future<void> markRead(String bookingId) async {
    await _functions.httpsCallable('mark_chat_read').call({'bookingId': bookingId});
  }
}
