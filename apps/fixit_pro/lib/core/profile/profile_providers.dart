import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import 'photo_picker.dart';
import 'profile_repository.dart';
import 'user_profile.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    FirebaseFirestore.instance,
    FirebaseStorage.instance,
    FirebaseAuth.instance,
  );
});

final photoPickerProvider = Provider<PhotoPicker>((ref) {
  return ImagePickerPhotoPicker();
});

/// The signed-in user's profile, kept up to date live.
/// Null while signed out or if the profile document is missing.
final userProfileProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(sessionProvider.select((session) => session.value?.uid));
  if (uid == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watchProfile(uid);
});
