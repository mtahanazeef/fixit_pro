import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/provider_profile/provider_providers.dart';
import 'widgets/provider_results.dart';

/// Providers offering one service category.
class CategoryProvidersScreen extends ConsumerWidget {
  const CategoryProvidersScreen({super.key, required this.categoryId});

  final String categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(serviceCategoriesProvider).value ?? const [];
    final name = categories
        .where((category) => category.id == categoryId)
        .map((category) => category.name)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(name ?? 'Providers')),
      body: ProviderResults(categoryId: categoryId),
    );
  }
}
