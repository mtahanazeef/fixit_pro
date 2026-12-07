import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../firebase/firebase_bootstrap.dart';
import 'chat_message.dart';
import 'chat_repository.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(FirebaseFirestore.instance, FirebaseBootstrap.functions);
});

final chatMessagesProvider =
    StreamProvider.autoDispose.family<List<ChatMessage>, String>((ref, id) {
  return ref.watch(chatRepositoryProvider).watchMessages(id);
});

final chatSummaryProvider =
    StreamProvider.autoDispose.family<ChatSummary?, String>((ref, id) {
  return ref.watch(chatRepositoryProvider).watchChat(id);
});
