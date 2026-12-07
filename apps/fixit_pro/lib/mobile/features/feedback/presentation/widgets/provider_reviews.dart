import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/feedback/feedback_providers.dart';
import 'star_rating.dart';

String _date(DateTime? value) {
  if (value == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year}';
}

/// The reviews list of a provider's public page.
class ProviderReviews extends ConsumerWidget {
  const ProviderReviews({super.key, required this.providerId, this.limit = 10});

  final String providerId;
  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(providerReviewsProvider(providerId));
    final theme = Theme.of(context);

    return reviews.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Text('Could not load the reviews.'),
      data: (list) {
        if (list.isEmpty) return const Text('No reviews yet.');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final review in list.take(limit))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StarRating(rating: review.rating.toDouble()),
                        const SizedBox(width: 8),
                        Text(review.customerName, style: theme.textTheme.labelLarge),
                        const SizedBox(width: 8),
                        Text(_date(review.createdAt), style: theme.textTheme.bodySmall),
                      ],
                    ),
                    if (review.comment != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(review.comment!),
                      ),
                  ],
                ),
              ),
            if (list.length > limit)
              Text('Showing the latest $limit reviews.', style: theme.textTheme.bodySmall),
          ],
        );
      },
    );
  }
}
