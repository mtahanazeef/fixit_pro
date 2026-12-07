/// A provider as customers see them: the safe public copy in
/// `provider_listings/{uid}` (never the private provider document).
class ProviderListing {
  const ProviderListing({
    required this.providerId,
    required this.fullName,
    this.profileImage,
    this.description = '',
    this.experienceYears = 0,
    this.skills = const [],
    this.serviceAreas = const [],
    this.categoryIds = const [],
    this.averageRating = 0,
    this.completedJobs = 0,
    this.isAvailable = true,
  });

  final String providerId;
  final String fullName;
  final String? profileImage;
  final String description;
  final int experienceYears;
  final List<String> skills;
  final List<String> serviceAreas;
  final List<String> categoryIds;
  final double averageRating;
  final int completedJobs;

  /// False while the provider is not taking new requests.
  final bool isAvailable;

  /// Tolerant of missing or wrongly typed fields.
  factory ProviderListing.fromMap(String id, Map<String, dynamic> data) {
    List<String> strings(String key) {
      final value = data[key];
      return value is List ? value.whereType<String>().toList() : const [];
    }

    final image = data['profileImage'];
    final years = data['experienceYears'];
    final rating = data['averageRating'];
    final jobs = data['completedJobs'];
    return ProviderListing(
      providerId: id,
      fullName: data['fullName'] is String ? data['fullName'] as String : '',
      profileImage: image is String && image.isNotEmpty ? image : null,
      description:
          data['description'] is String ? data['description'] as String : '',
      experienceYears: years is num ? years.toInt() : 0,
      skills: strings('skills'),
      serviceAreas: strings('serviceAreas'),
      categoryIds: strings('categoryIds'),
      averageRating: rating is num ? rating.toDouble() : 0,
      completedJobs: jobs is num ? jobs.toInt() : 0,
      isAvailable: data['isAvailable'] != false,
    );
  }

  /// Up to two capital letters, for the avatar when there is no photo.
  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final second = parts.length > 1 ? parts[1][0] : '';
    return (parts.first[0] + second).toUpperCase();
  }

  /// "4.5" once the provider has jobs or a rating, otherwise "New".
  String get ratingLabel => averageRating == 0 && completedJobs == 0
      ? 'New'
      : averageRating.toStringAsFixed(1);
}
