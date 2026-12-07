import 'provider_listing.dart';

enum ProviderSort {
  rating('Top rated'),
  experience('Most experienced'),
  jobs('Most jobs');

  const ProviderSort(this.label);
  final String label;
}

/// What the customer typed and chose in the filters.
class ProviderFilter {
  const ProviderFilter({
    this.query = '',
    this.minRating = 0,
    this.minExperience = 0,
    this.area = '',
    this.sort = ProviderSort.rating,
  });

  final String query;
  final double minRating;
  final int minExperience;
  final String area;
  final ProviderSort sort;

  /// True when something narrows the results (sorting does not count).
  bool get isFiltering =>
      query.trim().isNotEmpty ||
      minRating > 0 ||
      minExperience > 0 ||
      area.trim().isNotEmpty;

  /// Number of filters set in the sheet (not the search text), for a badge.
  int get sheetFilterCount =>
      (minRating > 0 ? 1 : 0) +
      (minExperience > 0 ? 1 : 0) +
      (area.trim().isNotEmpty ? 1 : 0);

  ProviderFilter copyWith({
    String? query,
    double? minRating,
    int? minExperience,
    String? area,
    ProviderSort? sort,
  }) {
    return ProviderFilter(
      query: query ?? this.query,
      minRating: minRating ?? this.minRating,
      minExperience: minExperience ?? this.minExperience,
      area: area ?? this.area,
      sort: sort ?? this.sort,
    );
  }
}

/// Filters and sorts providers on the device.
///
/// Firestore has no text search, and one query per filter combination would
/// need many indexes. The list is already limited to approved providers (and
/// one category), so filtering here is simple and fast at this scale.
List<ProviderListing> applyFilter(
  List<ProviderListing> items,
  ProviderFilter filter,
) {
  final words = filter.query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  final area = filter.area.trim().toLowerCase();

  bool matches(ProviderListing p) {
    if (p.averageRating < filter.minRating) return false;
    if (p.experienceYears < filter.minExperience) return false;
    if (area.isNotEmpty &&
        !p.serviceAreas.any((a) => a.toLowerCase().contains(area))) {
      return false;
    }
    if (words.isNotEmpty) {
      final text = [
        p.fullName,
        p.description,
        ...p.skills,
        ...p.serviceAreas,
      ].join(' ').toLowerCase();
      if (!words.every(text.contains)) return false;
    }
    return true;
  }

  int compare(ProviderListing a, ProviderListing b) {
    final byName = a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
    return switch (filter.sort) {
      ProviderSort.rating => _first(
          b.averageRating.compareTo(a.averageRating),
          _first(b.completedJobs.compareTo(a.completedJobs), byName)),
      ProviderSort.experience => _first(
          b.experienceYears.compareTo(a.experienceYears),
          _first(b.averageRating.compareTo(a.averageRating), byName)),
      ProviderSort.jobs => _first(
          b.completedJobs.compareTo(a.completedJobs),
          _first(b.averageRating.compareTo(a.averageRating), byName)),
    };
  }

  return items.where(matches).toList()..sort(compare);
}

int _first(int primary, int fallback) => primary != 0 ? primary : fallback;
