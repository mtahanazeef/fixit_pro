import 'package:fixit_pro/core/discovery/discovery_repository.dart';
import 'package:fixit_pro/core/discovery/provider_listing.dart';

/// Replaces Firestore in tests. Filters by category like the real query.
class FakeDiscoveryRepository implements DiscoveryRepository {
  FakeDiscoveryRepository(this.listings);

  final List<ProviderListing> listings;
  String? lastCategoryId;

  @override
  Stream<List<ProviderListing>> watchListings({String? categoryId}) {
    lastCategoryId = categoryId;
    return Stream.value([
      for (final listing in listings)
        if (categoryId == null || listing.categoryIds.contains(categoryId))
          listing,
    ]);
  }

  @override
  Stream<ProviderListing?> watchListing(String providerId) {
    final match = listings.where((l) => l.providerId == providerId);
    return Stream.value(match.isEmpty ? null : match.first);
  }
}

const sara = ProviderListing(
  providerId: 'p1',
  fullName: 'Sara Ahmed',
  description: 'Ten years of home plumbing and pipe repair work.',
  experienceYears: 10,
  skills: ['Pipe fitting', 'Leak repair'],
  serviceAreas: ['Johar Town', 'Model Town'],
  categoryIds: ['plumbing'],
  averageRating: 4.6,
  completedJobs: 40,
);

const bilal = ProviderListing(
  providerId: 'p2',
  fullName: 'Bilal Khan',
  description: 'Electrician for wiring and fan repairs.',
  experienceYears: 3,
  skills: ['Wiring', 'Fan repair'],
  serviceAreas: ['Gulberg'],
  categoryIds: ['electrical', 'plumbing'],
  averageRating: 3.8,
  completedJobs: 9,
);

const newcomer = ProviderListing(
  providerId: 'p3',
  fullName: 'Ali Raza',
  skills: ['Painting'],
  serviceAreas: ['Johar Town'],
  categoryIds: ['painting'],
);
