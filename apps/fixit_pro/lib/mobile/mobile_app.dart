import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// Root widget of the customer / provider mobile app.
///
/// Phase 1: only proves the entry point and shared theme work.
/// Phase 3 replaces [MobileHomeScreen] with GoRouter + role-based navigation.
class MobileApp extends StatelessWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FixIt Pro',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const MobileHomeScreen(),
    );
  }
}

class MobileHomeScreen extends StatelessWidget {
  const MobileHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('FixIt Pro')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.home_repair_service,
                size: 72,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text('FixIt Pro Mobile', style: textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                'Phase 1 setup complete: mobile entry point is running.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
