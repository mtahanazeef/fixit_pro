/// What the assistant says about how urgent the problem is.
enum AssistantUrgency {
  low,
  normal,
  emergency;

  static AssistantUrgency parse(Object? value) => switch (value) {
        'low' => low,
        'emergency' => emergency,
        _ => normal,
      };
}

/// The server's answer to one question (callable `ask_assistant`).
class AssistantReply {
  const AssistantReply({
    required this.text,
    this.categoryIds = const [],
    this.urgency = AssistantUrgency.normal,
    this.isBasic = false,
  });

  final String text;

  /// Ids of service categories the assistant suggests.
  final List<String> categoryIds;
  final AssistantUrgency urgency;

  /// True when the simple keyword helper answered instead of the AI.
  final bool isBasic;

  /// Tolerant of missing or wrongly typed fields.
  factory AssistantReply.fromMap(Map<dynamic, dynamic> data) {
    final reply = data['reply'];
    final ids = data['categoryIds'];
    return AssistantReply(
      text: reply is String && reply.trim().isNotEmpty
          ? reply.trim()
          : 'Sorry, I could not answer that.',
      categoryIds: ids is List ? [for (final id in ids) if (id is String) id] : const [],
      urgency: AssistantUrgency.parse(data['urgency']),
      isBasic: data['source'] != 'ai',
    );
  }
}

/// One bubble in the conversation.
class AssistantMessage {
  const AssistantMessage.user(this.text)
      : isUser = true,
        reply = null;

  AssistantMessage.assistant(AssistantReply answer)
      : isUser = false,
        text = answer.text,
        reply = answer;

  final bool isUser;
  final String text;

  /// Only set for assistant messages.
  final AssistantReply? reply;
}
