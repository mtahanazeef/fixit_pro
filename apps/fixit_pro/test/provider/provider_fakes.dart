import 'dart:typed_data';

import 'package:fixit_pro/core/provider_profile/provider_profile.dart';
import 'package:fixit_pro/core/provider_profile/provider_repository.dart';
import 'package:fixit_pro/core/provider_profile/service_category.dart';

/// Replaces Firebase in tests. Records what it was asked to do.
class FakeProviderRepository implements ProviderRepository {
  /// If set, every write throws it.
  Object? error;

  String? savedUid;
  String? savedDescription;
  int? savedYears;
  List<String>? savedSkills;
  List<String>? savedAreas;
  List<String>? savedCategoryIds;

  VerificationDocType? uploadedType;
  Uint8List? uploadedBytes;
  VerificationDocType? removedType;
  int submitCount = 0;
  bool? availabilitySet;

  @override
  Stream<ProviderProfile?> watchProfile(String uid) => const Stream.empty();

  @override
  Stream<List<ServiceCategory>> watchCategories() => const Stream.empty();

  @override
  Future<void> saveProfile({
    required String uid,
    required String description,
    required int experienceYears,
    required List<String> skills,
    required List<String> serviceAreas,
    required List<String> categoryIds,
  }) async {
    if (error != null) throw error!;
    savedUid = uid;
    savedDescription = description;
    savedYears = experienceYears;
    savedSkills = skills;
    savedAreas = serviceAreas;
    savedCategoryIds = categoryIds;
  }

  @override
  Future<void> setAvailability({
    required String uid,
    required bool available,
  }) async {
    if (error != null) throw error!;
    savedUid = uid;
    availabilitySet = available;
  }

  @override
  Future<void> uploadDocument({
    required String uid,
    required VerificationDocType type,
    required Uint8List bytes,
  }) async {
    if (error != null) throw error!;
    savedUid = uid;
    uploadedType = type;
    uploadedBytes = bytes;
  }

  @override
  Future<void> removeDocument({
    required String uid,
    required VerificationDocType type,
  }) async {
    if (error != null) throw error!;
    savedUid = uid;
    removedType = type;
  }

  @override
  Future<void> submitForReview() async {
    if (error != null) throw error!;
    submitCount++;
  }
}

/// A profile that passes every submission check for provider `u1`.
ProviderProfile completeProfile({
  String providerId = 'u1',
  List<String>? documents,
  String description = 'Ten years of home plumbing and pipe repair work.',
}) {
  return ProviderProfile(
    providerId: providerId,
    description: description,
    experienceYears: 10,
    skills: const ['Pipe fitting'],
    serviceAreas: const ['Lahore'],
    categoryIds: const ['plumbing'],
    verificationDocuments: documents ??
        [
          'verification_documents/$providerId/cnic_front.jpg',
          'verification_documents/$providerId/cnic_back.jpg',
        ],
  );
}
