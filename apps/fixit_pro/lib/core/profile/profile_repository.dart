import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'user_profile.dart';

/// Reads and edits the signed-in user's own profile.
///
/// What a user may change is enforced by the Firestore and Storage rules,
/// not only by this code: name, phone and photo, nothing else.
class ProfileRepository {
  ProfileRepository(this._db, this._storage, this._auth);

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  /// Live updates of the profile. Null if the document does not exist.
  Stream<UserProfile?> watchProfile(String uid) {
    return _userDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      return data == null ? null : UserProfile.fromMap(data);
    });
  }

  /// Saves name and phone. The values must already be normalised.
  Future<void> updateDetails({
    required String uid,
    required String fullName,
    required String phone,
  }) async {
    await _userDoc(uid).update({
      'fullName': fullName,
      'phone': phone,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    // Keep the name shown by Firebase Auth in step. Firestore is the source
    // of truth, so a failure here is not worth failing the whole save.
    try {
      await _auth.currentUser?.updateDisplayName(fullName);
    } on FirebaseException {
      // Ignored on purpose.
    }
  }

  /// Uploads a new photo and saves its URL on the profile.
  Future<void> uploadAvatar({
    required String uid,
    required Uint8List bytes,
  }) async {
    final ref = _storage.ref('profile_images/$uid/avatar.jpg');
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    // The file name never changes, so add a version to the URL. Otherwise
    // the app could keep showing the previous photo from its image cache.
    final versioned = '$url&v=${DateTime.now().millisecondsSinceEpoch}';
    await _userDoc(uid).update({
      'profileImage': versioned,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Clears the photo from the profile and deletes the stored file.
  Future<void> removeAvatar(String uid) async {
    await _userDoc(
      uid,
    ).update({'profileImage': null, 'updatedAt': FieldValue.serverTimestamp()});
    try {
      await _storage.ref('profile_images/$uid/avatar.jpg').delete();
    } on FirebaseException catch (error) {
      // Nothing to delete is fine; anything else is not worth failing for,
      // because the profile no longer points at the file.
      if (error.code != 'object-not-found') rethrow;
    }
  }
}
