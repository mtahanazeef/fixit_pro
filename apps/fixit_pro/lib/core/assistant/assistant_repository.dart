import 'package:cloud_functions/cloud_functions.dart';

import 'assistant_models.dart';

/// Asks the backend assistant. The AI key never reaches the app: the app
/// only calls the `ask_assistant` function.
class AssistantRepository {
  AssistantRepository(this._functions);

  final FirebaseFunctions _functions;

  /// [history] is the recent conversation as `{role, text}` maps.
  Future<AssistantReply> ask(
    String message,
    List<Map<String, String>> history,
  ) async {
    final result = await _functions
        .httpsCallable('ask_assistant')
        .call({'message': message, 'history': history});
    final data = result.data;
    if (data is! Map) {
      throw StateError('Unexpected answer from the assistant.');
    }
    return AssistantReply.fromMap(data);
  }
}
