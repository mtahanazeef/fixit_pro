import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fixit_pro/core/widgets/fixit_logo.dart';

Widget _wrap(Widget child) =>
    MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('the logo draws at the requested size without errors', (tester) async {
    await tester.pumpWidget(_wrap(const FixItLogo(size: 96)));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(FixItLogo)), const Size(96, 96));
  });

  testWidgets('light-page and dark versions also draw', (tester) async {
    await tester.pumpWidget(_wrap(const FixItLogo(size: 48, tile: false)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(_wrap(const FixItLogo(size: 48, dark: true)));
    expect(tester.takeException(), isNull);
  });

  testWidgets('withName shows the wordmark under the mark', (tester) async {
    await tester.pumpWidget(_wrap(const FixItLogo(size: 100, withName: true)));
    expect(tester.takeException(), isNull);
    expect(find.text('FixIt Pro', findRichText: true), findsOneWidget);
    expect(tester.getSize(find.byType(FixItLogo)).height, greaterThan(100));
  });

  testWidgets('horizontal puts the name beside the mark', (tester) async {
    await tester.pumpWidget(_wrap(const FixItLogo(size: 80, horizontal: true)));
    expect(tester.takeException(), isNull);
    expect(find.text('FixIt Pro', findRichText: true), findsOneWidget);
    final size = tester.getSize(find.byType(FixItLogo));
    expect(size.width, greaterThan(size.height));
  });
}
