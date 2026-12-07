import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/discovery/discovery_providers.dart';
import '../../../../core/discovery/provider_listing.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../../../../core/widgets/profile_avatar.dart';
import '../../feedback/presentation/widgets/provider_reviews.dart';

/// A provider's public profile, with customer reviews.
class ProviderDetailsScreen extends ConsumerWidget {
  const ProviderDetailsScreen({super.key, required this.providerId});

  final String providerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listing = ref.watch(providerListingProvider(providerId));

    return Scaffold(
      appBar: AppBar(title: const Text('Provider')),
      body: listing.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load this provider.')),
        data: (data) => data == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'This provider is no longer available.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : _Details(listing: data),
      ),
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details({required this.listing});

  final ProviderListing listing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final categories = ref.watch(serviceCategoriesProvider).value ?? const [];
    final names = [
      for (final category in categories)
        if (listing.categoryIds.contains(category.id)) category.name,
    ];

    Widget section(String title, Widget child) => Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              child,
            ],
          ),
        );

    Widget chips(List<String> items) => Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [for (final item in items) Chip(label: Text(item))],
        );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ProfileAvatar(
                initials: listing.initials,
                imageUrl: listing.profileImage,
                radius: 56,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              listing.fullName,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.star_rounded, size: 20),
                const SizedBox(width: 4),
                Text(listing.ratingLabel),
                const SizedBox(width: 16),
                Text('${listing.completedJobs} jobs completed'),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${listing.experienceYears} years of experience',
              textAlign: TextAlign.center,
            ),
            if (listing.description.isNotEmpty)
              section('About', Text(listing.description)),
            if (names.isNotEmpty) section('Services', chips(names)),
            if (listing.skills.isNotEmpty) section('Skills', chips(listing.skills)),
            if (listing.serviceAreas.isNotEmpty)
              section('Service areas', chips(listing.serviceAreas)),
            section('Reviews', ProviderReviews(providerId: listing.providerId)),
            const SizedBox(height: 24),
            if (!listing.isAvailable)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Not taking new requests right now. Please check again later.',
                  textAlign: TextAlign.center,
                ),
              ),
            FilledButton(
              onPressed: listing.isAvailable
                  ? () => context
                      .push('/customer/provider/${listing.providerId}/book')
                  : null,
              child: const Text('Book now'),
            ),
          ],
        ),
      ),
    );
  }
}
