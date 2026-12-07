import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/discovery/provider_filter.dart';
import 'package:fixit_pro/core/discovery/provider_listing.dart';

import 'discovery_fakes.dart';

List<String> ids(List<ProviderListing> list) =>
    [for (final p in list) p.providerId];

void main() {
  const all = [newcomer, bilal, sara];

  group('ProviderListing.fromMap', () {
    test('reads every field', () {
      final p = ProviderListing.fromMap('p1', {
        'fullName': 'Sara Ahmed',
        'profileImage': 'https://example.com/a.jpg',
        'description': 'Plumber',
        'experienceYears': 10,
        'skills': ['a'],
        'serviceAreas': ['b'],
        'categoryIds': ['plumbing'],
        'averageRating': 4.5,
        'completedJobs': 3,
      });
      expect(p.providerId, 'p1');
      expect(p.profileImage, 'https://example.com/a.jpg');
      expect(p.experienceYears, 10);
      expect(p.averageRating, 4.5);
      expect(p.initials, 'SA');
    });

    test('survives missing and wrongly typed fields', () {
      final p = ProviderListing.fromMap('p1', {
        'fullName': 5,
        'profileImage': '',
        'skills': 'x',
        'categoryIds': [1, 'ok'],
        'averageRating': 'high',
      });
      expect(p.fullName, '');
      expect(p.profileImage, isNull);
      expect(p.skills, isEmpty);
      expect(p.categoryIds, ['ok']);
      expect(p.averageRating, 0);
      expect(p.initials, '?');
    });

    test('ratingLabel says New until there is a rating or a job', () {
      expect(newcomer.ratingLabel, 'New');
      expect(sara.ratingLabel, '4.6');
    });
  });

  group('applyFilter', () {
    test('no filter keeps everyone, best rated first', () {
      expect(ids(applyFilter(all, const ProviderFilter())), ['p1', 'p2', 'p3']);
    });

    test('searches name, skill, area and description, ignoring case', () {
      expect(ids(applyFilter(all, const ProviderFilter(query: 'SARA'))), ['p1']);
      expect(ids(applyFilter(all, const ProviderFilter(query: 'wiring'))), ['p2']);
      expect(ids(applyFilter(all, const ProviderFilter(query: 'gulberg'))), ['p2']);
      expect(ids(applyFilter(all, const ProviderFilter(query: 'pipe repair'))), ['p1']);
    });

    test('every word of the search must match', () {
      expect(applyFilter(all, const ProviderFilter(query: 'sara wiring')), isEmpty);
    });

    test('a blank search matches everyone', () {
      expect(applyFilter(all, const ProviderFilter(query: '   ')).length, 3);
    });

    test('filters by minimum rating', () {
      expect(ids(applyFilter(all, const ProviderFilter(minRating: 4))), ['p1']);
      expect(ids(applyFilter(all, const ProviderFilter(minRating: 3))), ['p1', 'p2']);
    });

    test('filters by minimum experience', () {
      expect(ids(applyFilter(all, const ProviderFilter(minExperience: 5))), ['p1']);
      expect(ids(applyFilter(all, const ProviderFilter(minExperience: 3))), ['p1', 'p2']);
    });

    test('filters by service area (partial, ignoring case)', () {
      expect(ids(applyFilter(all, const ProviderFilter(area: 'johar'))), ['p1', 'p3']);
    });

    test('combines filters', () {
      final result = applyFilter(
        all,
        const ProviderFilter(area: 'johar', minRating: 4, query: 'leak'),
      );
      expect(ids(result), ['p1']);
    });

    test('sorts by experience and by jobs', () {
      expect(
        ids(applyFilter(all, const ProviderFilter(sort: ProviderSort.experience))),
        ['p1', 'p2', 'p3'],
      );
      expect(
        ids(applyFilter(all, const ProviderFilter(sort: ProviderSort.jobs))),
        ['p1', 'p2', 'p3'],
      );
    });

    test('ties are broken by name', () {
      const a = ProviderListing(providerId: 'a', fullName: 'Zed');
      const b = ProviderListing(providerId: 'b', fullName: 'Amir');
      expect(ids(applyFilter([a, b], const ProviderFilter())), ['b', 'a']);
    });

    test('does not change the list it was given', () {
      final input = [newcomer, sara];
      applyFilter(input, const ProviderFilter());
      expect(ids(input), ['p3', 'p1']);
    });
  });

  group('ProviderFilter', () {
    test('isFiltering and sheetFilterCount', () {
      expect(const ProviderFilter().isFiltering, isFalse);
      expect(const ProviderFilter(sort: ProviderSort.jobs).isFiltering, isFalse);
      expect(const ProviderFilter(query: 'a').isFiltering, isTrue);
      const f = ProviderFilter(query: 'a', minRating: 4, area: 'x');
      expect(f.sheetFilterCount, 2);
    });
  });
}
