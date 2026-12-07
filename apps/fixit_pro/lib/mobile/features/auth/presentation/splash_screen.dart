import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/fixit_logo.dart';

/// Shown briefly while the app finds out whether someone is signed in.
/// The router replaces it automatically as soon as that is known.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const FixItLogo(size: 112),
            const SizedBox(height: 16),
            Text('FixIt Pro', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
