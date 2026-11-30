import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/admin/admin_app.dart';
import 'package:fixit_pro/mobile/mobile_app.dart';

void main() {
  testWidgets('Mobile app starts and shows the FixIt Pro home screen',
      (tester) async {
    await tester.pumpWidget(const MobileApp());
    expect(find.text('FixIt Pro Mobile'), findsOneWidget);
  });

  testWidgets('Admin app starts and shows the admin home screen',
      (tester) async {
    await tester.pumpWidget(const AdminApp());
    expect(find.text('FixIt Pro Admin'), findsWidgets);
  });
}
