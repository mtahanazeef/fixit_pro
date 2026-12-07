import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../firebase/firebase_bootstrap.dart';
import 'provider_profile.dart';
import 'provider_repository.dart';
import 'service_category.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final providerRepositoryProvider = Provider<ProviderRepository>((ref) {
  return ProviderRepository(
    FirebaseFirestore.instance,
    FirebaseStorage.instance,
    FirebaseBootstrap.functions,
  );
});

/// The signed-in provider's profile, kept up to date live.
final providerProfileProvider = StreamProvider<ProviderProfile?>((ref) {
  final uid = ref.watch(sessionProvider.select((session) => session.value?.uid));
  if (uid == null) return Stream.value(null);
  return ref.watch(providerRepositoryProvider).watchProfile(uid);
});

/// Active service categories, in display order.
final serviceCategoriesProvider = StreamProvider<List<ServiceCategory>>((ref) {
  return ref.watch(providerRepositoryProvider).watchCategories();
});
