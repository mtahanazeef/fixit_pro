import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/admin/admin_theme.dart';

void main() {
  testWidgets('filled buttons can sit in a Row under the admin theme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: adminTheme(),
        home: Scaffold(
          body: Row(
            children: [
              Expanded(child: const Text('Title')),
              FilledButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.add),
                label: const Text('Add category'),
              ),
              const SizedBox(width: 12),
              FilledButton(onPressed: () {}, child: const Text('Approve')),
            ],
          ),
        ),
      ),
    );
    // A layout error here is how the missing Approve / Reject buttons showed up.
    expect(tester.takeException(), isNull);
    expect(find.text('Add category'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(tester.getSize(find.byType(FilledButton).last).width, lessThan(300));
  });
}
