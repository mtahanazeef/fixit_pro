import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'discovery_repository.dart';
import 'provider_listing.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final discoveryRepositoryProvider = Provider<DiscoveryRepository>((ref) {
  return DiscoveryRepository(FirebaseFirestore.instance);
});

/// Approved providers; pass a category id to narrow them, or null for all.
final providerListingsProvider = StreamProvider.autoDispose
    .family<List<ProviderListing>, String?>((ref, categoryId) {
  return ref
      .watch(discoveryRepositoryProvider)
      .watchListings(categoryId: categoryId);
});

/// One provider's public listing.
final providerListingProvider =
    StreamProvider.autoDispose.family<ProviderListing?, String>((ref, id) {
  return ref.watch(discoveryRepositoryProvider).watchListing(id);
});
