import 'verification_status.dart';

/// The documents a provider can upload. File names must match the Storage
/// rules (storage.rules) and the Cloud Function checks.
enum VerificationDocType {
  cnicFront('cnic_front.jpg', 'CNIC (front)', required: true),
  cnicBack('cnic_back.jpg', 'CNIC (back)', required: true),
  certificate('certificate.jpg', 'Certificate (optional)', required: false);

  const VerificationDocType(this.fileName, this.label, {required this.required});

  final String fileName;
  final String label;
  final bool required;

  /// Where the file lives in Firebase Storage.
  String pathFor(String uid) => 'verification_documents/$uid/$fileName';
}

/// Removes blanks and repeated entries (ignoring case), keeps the order.
List<String> normalizeTags(Iterable<String> values) {
  final seen = <String>{};
  final result = <String>[];
  for (final value in values) {
    final cleaned = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isNotEmpty && seen.add(cleaned.toLowerCase())) {
      result.add(cleaned);
    }
  }
  return result;
}

/// A provider's professional profile, from the `providers/{uid}` document.
class ProviderProfile {
  const ProviderProfile({
    required this.providerId,
    this.description = '',
    this.experienceYears = 0,
    this.skills = const [],
    this.serviceAreas = const [],
    this.categoryIds = const [],
    this.verificationDocuments = const [],
    this.status = VerificationStatus.pending,
    this.rejectionReason,
    this.averageRating = 0,
    this.completedJobs = 0,
    this.totalEarnings = 0,
    this.isAvailable = true,
  });

  final String providerId;
  final String description;
  final int experienceYears;
  final List<String> skills;
  final List<String> serviceAreas;
  final List<String> categoryIds;
  final List<String> verificationDocuments;
  final VerificationStatus status;
  final String? rejectionReason;
  final double averageRating;
  final int completedJobs;

  /// Rupees from completed jobs. Only Cloud Functions change it.
  final int totalEarnings;

  /// False while the provider pauses new requests. Missing means available.
  final bool isAvailable;

  /// Tolerant of missing or wrongly typed fields.
  factory ProviderProfile.fromMap(String id, Map<String, dynamic> data) {
    List<String> strings(String key) {
      final value = data[key];
      return value is List ? value.whereType<String>().toList() : const [];
    }

    final years = data['experienceYears'];
    final rating = data['averageRating'];
    final jobs = data['completedJobs'];
    final reason = data['rejectionReason'];
    final earnings = data['totalEarnings'];

    return ProviderProfile(
      providerId: id,
      description: data['description'] is String
          ? data['description'] as String
          : '',
      experienceYears: years is num ? years.toInt() : 0,
      skills: strings('skills'),
      serviceAreas: strings('serviceAreas'),
      categoryIds: strings('categoryIds'),
      verificationDocuments: strings('verificationDocuments'),
      status: VerificationStatus.parse(data['verificationStatus']),
      rejectionReason: reason is String && reason.isNotEmpty ? reason : null,
      averageRating: rating is num ? rating.toDouble() : 0,
      completedJobs: jobs is num ? jobs.toInt() : 0,
      totalEarnings: earnings is num ? earnings.toInt() : 0,
      isAvailable: data['isAvailable'] != false,
    );
  }

  bool hasDocument(VerificationDocType type) =>
      verificationDocuments.contains(type.pathFor(providerId));

  /// Documents and categories can change only before or after a review.
  bool get canEditStructure =>
      status == VerificationStatus.pending ||
      status == VerificationStatus.rejected;

  /// Text fields are locked only while an admin is reviewing.
  bool get canEditText => status != VerificationStatus.submitted;

  /// What is still missing before the profile can be submitted. The server
  /// repeats these checks, so this list is for guidance only.
  List<String> missingForSubmission({Set<String>? activeCategoryIds}) {
    final missing = <String>[];
    final length = description.trim().length;
    if (length < 20 || length > 500) {
      missing.add('A description of 20 to 500 characters');
    }
    if (skills.isEmpty) missing.add('At least one skill');
    if (serviceAreas.isEmpty) missing.add('At least one service area');
    final categoriesOk = categoryIds.isNotEmpty &&
        (activeCategoryIds == null ||
            categoryIds.every(activeCategoryIds.contains));
    if (!categoriesOk) missing.add('At least one service category');
    for (final type in VerificationDocType.values) {
      if (type.required && !hasDocument(type)) {
        missing.add('${type.label} photo');
      }
    }
    return missing;
  }

  bool canSubmit({Set<String>? activeCategoryIds}) =>
      canEditStructure &&
      missingForSubmission(activeCategoryIds: activeCategoryIds).isEmpty;
}
