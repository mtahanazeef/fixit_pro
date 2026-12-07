import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/assistant/assistant_models.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../../discovery/presentation/widgets/category_icons.dart';
import '../application/assistant_controller.dart';

const _examples = [
  'My kitchen sink is leaking',
  'The AC is not cooling',
  'A socket sparks when I plug something in',
];

/// Chat with FixIt AI. It suggests a service; the user still books normally.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = preset ?? _input.text;
    final ok = await ref.read(assistantControllerProvider.notifier).send(text);
    if (ok && preset == null) _input.clear();
    // Wait for the new bubble to be laid out, then show it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(assistantControllerProvider);
    final categories = ref.watch(serviceCategoriesProvider).value ?? const [];
    final names = {for (final c in categories) c.id: c.name};
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('FixIt AI'),
        actions: [
          if (state.messages.isNotEmpty)
            IconButton(
              tooltip: 'New chat',
              icon: const Icon(Icons.refresh),
              onPressed: state.isSending
                  ? null
                  : ref.read(assistantControllerProvider.notifier).clear,
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              Expanded(
                child: state.messages.isEmpty
                    ? _Welcome(onExample: state.isSending ? null : _send)
                    : ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final message in state.messages)
                            _Bubble(message: message, categoryNames: names),
                          if (state.isSending)
                            const Padding(
                              padding: EdgeInsets.all(8),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text('FixIt AI is thinking...'),
                              ),
                            ),
                        ],
                      ),
              ),
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    state.errorMessage!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        enabled: !state.isSending,
                        maxLength: assistantMaxLength,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Describe the problem',
                          border: OutlineInputBorder(),
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Send',
                      icon: const Icon(Icons.send),
                      onPressed: state.isSending ? null : _send,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onExample});

  final void Function(String)? onExample;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Hi! I am FixIt AI.', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Tell me what is wrong at home and I will suggest the right service. '
          'I cannot book for you, and I may be wrong, so check before you book.',
        ),
        const SizedBox(height: 16),
        for (final example in _examples)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ActionChip(
              label: Text(example),
              onPressed: onExample == null ? null : () => onExample!(example),
            ),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.categoryNames});

  final AssistantMessage message;
  final Map<String, String> categoryNames;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reply = message.reply;
    final mine = message.isUser;
    final emergency = reply?.urgency == AssistantUrgency.emergency;

    // Suggestions that are no longer active categories are skipped.
    final suggestions = [
      for (final id in reply?.categoryIds ?? const <String>[])
        if (categoryNames.containsKey(id)) id,
    ];

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 480),
        decoration: BoxDecoration(
          color: mine
              ? theme.colorScheme.primaryContainer
              : emergency
                  ? theme.colorScheme.errorContainer
                  : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.text),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final id in suggestions)
                    ActionChip(
                      avatar: Icon(categoryIcon(id), size: 18),
                      label: Text(categoryNames[id]!),
                      onPressed: () => context.push('/customer/category/$id'),
                    ),
                ],
              ),
            ],
            if (reply != null && reply.isBasic) ...[
              const SizedBox(height: 8),
              Text(
                'Simple mode: the AI is not available, so this is a basic match.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
