import 'package:material_ui/material_ui.dart';

import 'widgets/provider_results.dart';

/// Search across every approved provider.
class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Find a provider')),
      body: const ProviderResults(autofocus: true),
    );
  }
}
