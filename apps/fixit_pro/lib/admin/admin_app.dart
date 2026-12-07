import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'admin_theme.dart';
import 'router/admin_router.dart';

/// Root widget of the admin dashboard.
class AdminApp extends ConsumerWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'FixIt Pro Admin',
      debugShowCheckedModeBanner: false,
      theme: adminTheme(),
      routerConfig: ref.watch(adminRouterProvider),
    );
  }
}
