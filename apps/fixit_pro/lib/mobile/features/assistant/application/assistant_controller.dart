import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/assistant/assistant_models.dart';
import '../../../../core/assistant/assistant_providers.dart';

const assistantMinLength = 2;
const assistantMaxLength = 500;

/// How many earlier messages are sent along for context.
const assistantHistoryLimit = 6;

class AssistantState {
  const AssistantState({
    this.messages = const [],
    this.isSending = false,
    this.errorMessage,
  });

  final List<AssistantMessage> messages;
  final bool isSending;
  final String? errorMessage;
}

/// A short message that is safe to show a user.
String assistantErrorMessage(Object error) {
  if (error is FirebaseFunctionsException) {
    return switch (error.code) {
      // Our own server writes these two, so they are safe to show.
      'resource-exhausted' || 'invalid-argument' =>
        error.message ?? 'The assistant could not take that.',
      'unauthenticated' => 'Please sign in again.',
      'permission-denied' => 'The assistant is not available for this account.',
      'unavailable' || 'deadline-exceeded' =>
        'Cannot reach the server. Check the connection.',
      _ => 'The assistant is not working right now. Please try again.',
    };
  }
  return 'The assistant is not working right now. Please try again.';
}

/// Holds one conversation. It lives only while the screen is open.
class AssistantController extends Notifier<AssistantState> {
  @override
  AssistantState build() => const AssistantState();

  /// Returns true if a question was sent and answered.
  Future<bool> send(String text) async {
    final clean = text.trim();
    if (state.isSending ||
        clean.length < assistantMinLength ||
        clean.length > assistantMaxLength) {
      return false;
    }

    final earlier = state.messages;
    final history = [
      for (final m in earlier.length > assistantHistoryLimit
          ? earlier.sublist(earlier.length - assistantHistoryLimit)
          : earlier)
        {'role': m.isUser ? 'user' : 'assistant', 'text': m.text},
    ];

    state = AssistantState(
      messages: [...earlier, AssistantMessage.user(clean)],
      isSending: true,
    );
    try {
      final reply = await ref.read(assistantRepositoryProvider).ask(clean, history);
      if (!ref.mounted) return true;
      state = AssistantState(
        messages: [...state.messages, AssistantMessage.assistant(reply)],
      );
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = AssistantState(
          messages: state.messages,
          errorMessage: assistantErrorMessage(error),
        );
      }
      return false;
    }
  }

  void clear() => state = const AssistantState();
}

final assistantControllerProvider =
    NotifierProvider.autoDispose<AssistantController, AssistantState>(
  AssistantController.new,
);
