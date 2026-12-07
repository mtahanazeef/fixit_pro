import 'package:material_ui/material_ui.dart';

import '../../../../../core/discovery/provider_listing.dart';
import '../../../../../core/widgets/profile_avatar.dart';

/// One provider in a list: photo, name, rating, experience and top skills.
class ProviderCard extends StatelessWidget {
  const ProviderCard({super.key, required this.listing, required this.onTap});

  final ProviderListing listing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = [
      if (listing.experienceYears > 0)
        '${listing.experienceYears} yr${listing.experienceYears == 1 ? '' : 's'} experience',
      if (listing.completedJobs > 0) '${listing.completedJobs} jobs',
    ].join(' · ');

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProfileAvatar(
                initials: listing.initials,
                imageUrl: listing.profileImage,
                radius: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(listing.fullName, style: theme.textTheme.titleMedium),
                    if (!listing.isAvailable)
                      Text(
                        'Not taking requests',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.error),
                      ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, size: 18),
                        const SizedBox(width: 2),
                        Text(listing.ratingLabel),
                        if (facts.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              facts,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (listing.skills.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final skill in listing.skills.take(3))
                            Chip(
                              label: Text(skill),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
