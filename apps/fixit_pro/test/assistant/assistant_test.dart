import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/assistant/assistant_models.dart';
import 'package:fixit_pro/core/assistant/assistant_providers.dart';
import 'package:fixit_pro/core/assistant/assistant_repository.dart';
import 'package:fixit_pro/core/provider_profile/provider_providers.dart';
import 'package:fixit_pro/core/provider_profile/service_category.dart';
import 'package:fixit_pro/mobile/features/assistant/application/assistant_controller.dart';
import 'package:fixit_pro/mobile/features/assistant/presentation/assistant_screen.dart';

/// Replaces the backend. Records every question.
class FakeAssistantRepository implements AssistantRepository {
  Object? error;
  AssistantReply reply = const AssistantReply(
    text: 'That sounds like a plumbing job.',
    categoryIds: ['plumbing'],
    isBasic: false,
  );

  final List<String> asked = [];
  final List<List<Map<String, String>>> histories = [];

  @override
  Future<AssistantReply> ask(String message, List<Map<String, String>> history) async {
    if (error != null) throw error!;
    asked.add(message);
    histories.add(history);
    return reply;
  }
}

ProviderContainer _container(FakeAssistantRepository repo) {
  final c = ProviderContainer(
    overrides: [assistantRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(c.dispose);
  c.listen(assistantControllerProvider, (_, _) {});
  return c;
}

void main() {
  group('AssistantReply.fromMap', () {
    test('reads a normal answer', () {
      final r = AssistantReply.fromMap({
        'reply': ' Try a plumber. ',
        'categoryIds': ['plumbing', 3, 'electrical'],
        'urgency': 'emergency',
        'source': 'ai',
      });
      expect(r.text, 'Try a plumber.');
      expect(r.categoryIds, ['plumbing', 'electrical']);
      expect(r.urgency, AssistantUrgency.emergency);
      expect(r.isBasic, isFalse);
    });

    test('survives missing or wrong fields', () {
      final r = AssistantReply.fromMap({'reply': 5, 'categoryIds': 'x', 'urgency': 'wow'});
      expect(r.text, contains('could not answer'));
      expect(r.categoryIds, isEmpty);
      expect(r.urgency, AssistantUrgency.normal);
      expect(r.isBasic, isTrue);
    });
  });

  group('AssistantController', () {
    test('sends a question and keeps both bubbles', () async {
      final repo = FakeAssistantRepository();
      final c = _container(repo);
      expect(await c.read(assistantControllerProvider.notifier).send('  sink is leaking  '), isTrue);
      final s = c.read(assistantControllerProvider);
      expect(repo.asked, ['sink is leaking']);
      expect(s.messages.map((m) => m.isUser), [true, false]);
      expect(s.isSending, isFalse);
      expect(s.errorMessage, isNull);
    });

    test('rejects text that is too short or too long without calling the server', () async {
      final repo = FakeAssistantRepository();
      final n = _container(repo).read(assistantControllerProvider.notifier);
      expect(await n.send(' a '), isFalse);
      expect(await n.send('x' * (assistantMaxLength + 1)), isFalse);
      expect(repo.asked, isEmpty);
    });

    test('earlier messages are sent as history, at most six', () async {
      final repo = FakeAssistantRepository();
      final n = _container(repo).read(assistantControllerProvider.notifier);
      for (var i = 0; i < 5; i++) {
        await n.send('question $i');
      }
      expect(repo.histories.first, isEmpty);
      expect(repo.histories[1], [
        {'role': 'user', 'text': 'question 0'},
        {'role': 'assistant', 'text': 'That sounds like a plumbing job.'},
      ]);
      expect(repo.histories.last, hasLength(assistantHistoryLimit));
      expect(repo.histories.last.last['text'], isNotEmpty);
    });

    test('a failure keeps the question and shows a message', () async {
      final repo = FakeAssistantRepository()
        ..error = FirebaseFunctionsException(
          message: 'You have reached today\'s limit for the assistant.',
          code: 'resource-exhausted',
        );
      final c = _container(repo);
      expect(await c.read(assistantControllerProvider.notifier).send('sink is leaking'), isFalse);
      final s = c.read(assistantControllerProvider);
      expect(s.errorMessage, contains('limit'));
      expect(s.messages, hasLength(1));
      expect(s.isSending, isFalse);
    });

    test('a failed question is not sent again as history', () async {
      final repo = FakeAssistantRepository()..error = StateError('x');
      final c = _container(repo);
      final n = c.read(assistantControllerProvider.notifier);
      await n.send('first');
      repo.error = null;
      await n.send('second');
      // The failed question is still on screen, so it is part of the context.
      expect(repo.histories.single, [
        {'role': 'user', 'text': 'first'},
      ]);
    });

    test('clear starts a new chat', () async {
      final c = _container(FakeAssistantRepository());
      final n = c.read(assistantControllerProvider.notifier);
      await n.send('sink is leaking');
      n.clear();
      expect(c.read(assistantControllerProvider).messages, isEmpty);
    });

    test('error messages', () {
      String m(String code) =>
          assistantErrorMessage(FirebaseFunctionsException(message: 'Server text', code: code));
      expect(m('resource-exhausted'), 'Server text');
      expect(m('unauthenticated'), 'Please sign in again.');
      expect(m('unavailable'), contains('Cannot reach'));
      expect(m('internal'), contains('not working'));
      expect(assistantErrorMessage(StateError('x')), contains('not working'));
    });
  });

  group('AssistantScreen', () {
    Future<GoRouter> show(WidgetTester tester, FakeAssistantRepository repo) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const AssistantScreen()),
        GoRoute(
          path: '/customer/category/:id',
          builder: (_, s) => Scaffold(body: Text('category ${s.pathParameters['id']}')),
        ),
      ]);
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            assistantRepositoryProvider.overrideWithValue(repo),
            serviceCategoriesProvider.overrideWith(
              (ref) => Stream.value(const [
                ServiceCategory(id: 'plumbing', name: 'Plumbing'),
                ServiceCategory(id: 'electrical', name: 'Electrical'),
              ]),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      return router;
    }

    Future<void> ask(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.byIcon(Icons.send));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('starts with a welcome and examples', (tester) async {
      await show(tester, FakeAssistantRepository());
      expect(find.text('Hi! I am FixIt AI.'), findsOneWidget);
      expect(find.text('My kitchen sink is leaking'), findsOneWidget);
    });

    testWidgets('tapping an example asks it', (tester) async {
      final repo = FakeAssistantRepository();
      await show(tester, repo);
      await tester.tap(find.text('The AC is not cooling'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(repo.asked, ['The AC is not cooling']);
    });

    testWidgets('shows the answer and a category chip that opens the category', (tester) async {
      final repo = FakeAssistantRepository();
      final router = await show(tester, repo);
      await ask(tester, 'sink is leaking');
      expect(find.text('sink is leaking'), findsOneWidget);
      expect(find.text('That sounds like a plumbing job.'), findsOneWidget);
      expect(find.text('Simple mode: the AI is not available, so this is a basic match.'),
          findsNothing);

      await tester.tap(find.widgetWithText(ActionChip, 'Plumbing'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('category plumbing'), findsOneWidget);
      expect(router.state.matchedLocation, '/customer/category/plumbing');
    });

    testWidgets('categories that are not active are not offered', (tester) async {
      final repo = FakeAssistantRepository()
        ..reply = const AssistantReply(text: 'Try this.', categoryIds: ['gone']);
      await show(tester, repo);
      await ask(tester, 'something broke');
      expect(find.byType(ActionChip), findsNothing);
    });

    testWidgets('basic mode is explained', (tester) async {
      final repo = FakeAssistantRepository()
        ..reply = const AssistantReply(text: 'Looks like Plumbing.', isBasic: true);
      await show(tester, repo);
      await ask(tester, 'sink is leaking');
      expect(find.textContaining('Simple mode'), findsOneWidget);
    });

    testWidgets('an emergency answer is shown', (tester) async {
      final repo = FakeAssistantRepository()
        ..reply = const AssistantReply(
          text: 'Safety first: leave the area.',
          urgency: AssistantUrgency.emergency,
        );
      await show(tester, repo);
      await ask(tester, 'I smell gas');
      expect(find.textContaining('Safety first'), findsOneWidget);
    });

    testWidgets('a failure shows the error and keeps the screen usable', (tester) async {
      final repo = FakeAssistantRepository()
        ..error = FirebaseFunctionsException(message: 'x', code: 'unavailable');
      await show(tester, repo);
      await ask(tester, 'sink is leaking');
      expect(find.textContaining('Cannot reach'), findsOneWidget);
      expect(find.byIcon(Icons.send), findsOneWidget);
    });

    testWidgets('New chat clears the conversation', (tester) async {
      await show(tester, FakeAssistantRepository());
      await ask(tester, 'sink is leaking');
      await tester.tap(find.byTooltip('New chat'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Hi! I am FixIt AI.'), findsOneWidget);
    });
  });
}
