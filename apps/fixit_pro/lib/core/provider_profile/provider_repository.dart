import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'provider_profile.dart';
import 'service_category.dart';

/// Reads and edits the signed-in provider's own professional profile.
///
/// What a provider may change is enforced by the Firestore and Storage rules.
/// The verification status can only be changed by Cloud Functions.
class ProviderRepository {
  ProviderRepository(this._db, this._storage, this._functions);

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('providers').doc(uid);

  Stream<ProviderProfile?> watchProfile(String uid) {
    return _doc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      return data == null ? null : ProviderProfile.fromMap(snapshot.id, data);
    });
  }

  /// Active categories only (the rules allow nothing else for providers).
  /// Sorted here, because filtering and sorting on different fields would
  /// need a Firestore composite index.
  Stream<List<ServiceCategory>> watchCategories() {
    return _db
        .collection('categories')
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      final list = [
        for (final doc in snapshot.docs)
          ServiceCategory.fromMap(doc.id, doc.data()),
      ];
      list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return list;
    });
  }

  /// Saves the profile fields. Values must already be cleaned.
  Future<void> saveProfile({
    required String uid,
    required String description,
    required int experienceYears,
    required List<String> skills,
    required List<String> serviceAreas,
    required List<String> categoryIds,
  }) {
    return _doc(uid).update({
      'description': description,
      'experienceYears': experienceYears,
      'skills': skills,
      'serviceAreas': serviceAreas,
      'categoryIds': categoryIds,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Pauses or resumes new booking requests. The rules accept only a true or
  /// false value here, and only from the provider themselves.
  Future<void> setAvailability({required String uid, required bool available}) {
    return _doc(uid).update({
      'isAvailable': available,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Uploads a document photo and records its path on the profile.
  Future<void> uploadDocument({
    required String uid,
    required VerificationDocType type,
    required Uint8List bytes,
  }) async {
    final path = type.pathFor(uid);
    await _storage
        .ref(path)
        .putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    await _doc(uid).update({
      'verificationDocuments': FieldValue.arrayUnion([path]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeDocument({
    required String uid,
    required VerificationDocType type,
  }) async {
    final path = type.pathFor(uid);
    await _doc(uid).update({
      'verificationDocuments': FieldValue.arrayRemove([path]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    try {
      await _storage.ref(path).delete();
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') rethrow;
    }
  }

  /// Asks the backend to move the profile to "submitted". The backend checks
  /// everything again, so this cannot be faked from the app.
  Future<void> submitForReview() async {
    await _functions.httpsCallable('submit_verification').call();
  }
}
