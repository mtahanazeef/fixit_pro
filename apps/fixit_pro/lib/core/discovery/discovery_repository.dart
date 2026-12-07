import 'package:cloud_firestore/cloud_firestore.dart';

import 'provider_listing.dart';

/// Reads the public provider listings. Customers never read the private
/// provider documents; the Firestore rules would refuse that anyway.
class DiscoveryRepository {
  DiscoveryRepository(this._db);

  final FirebaseFirestore _db;

  /// Most providers loaded at once. Search and filters run on this list.
  static const int maxListings = 200;

  CollectionReference<Map<String, dynamic>> get _listings =>
      _db.collection('provider_listings');

  /// Approved providers, optionally only those offering [categoryId].
  Stream<List<ProviderListing>> watchListings({String? categoryId}) {
    Query<Map<String, dynamic>> query = _listings;
    if (categoryId != null) {
      query = query.where('categoryIds', arrayContains: categoryId);
    }
    return query.limit(maxListings).snapshots().map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              ProviderListing.fromMap(doc.id, doc.data()),
          ],
        );
  }

  /// One provider, or null if they are not (or no longer) listed.
  Stream<ProviderListing?> watchListing(String providerId) {
    return _listings.doc(providerId).snapshots().map((snapshot) {
      final data = snapshot.data();
      return data == null
          ? null
          : ProviderListing.fromMap(snapshot.id, data);
    });
  }
}
