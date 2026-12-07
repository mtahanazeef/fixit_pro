import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/provider_profile/provider_errors.dart';
import 'package:fixit_pro/core/provider_profile/provider_profile.dart';
import 'package:fixit_pro/core/provider_profile/service_category.dart';
import 'package:fixit_pro/core/provider_profile/verification_status.dart';

import 'provider_fakes.dart';

void main() {
  group('VerificationStatus.parse', () {
    test('reads known values', () {
      expect(VerificationStatus.parse('submitted'), VerificationStatus.submitted);
      expect(VerificationStatus.parse('approved'), VerificationStatus.approved);
      expect(VerificationStatus.parse('rejected'), VerificationStatus.rejected);
      expect(VerificationStatus.parse('pending'), VerificationStatus.pending);
    });

    test('treats unknown or missing values as pending', () {
      expect(VerificationStatus.parse('banana'), VerificationStatus.pending);
      expect(VerificationStatus.parse(null), VerificationStatus.pending);
      expect(VerificationStatus.parse(5), VerificationStatus.pending);
    });
  });

  group('ProviderProfile.fromMap', () {
    test('reads every field', () {
      final profile = ProviderProfile.fromMap('p1', {
        'description': 'Plumber',
        'experienceYears': 7,
        'skills': ['a', 'b'],
        'serviceAreas': ['Lahore'],
        'categoryIds': ['plumbing'],
        'verificationDocuments': ['verification_documents/p1/cnic_front.jpg'],
        'verificationStatus': 'rejected',
        'rejectionReason': 'Blurry CNIC',
        'averageRating': 4.5,
        'completedJobs': 12,
      });
      expect(profile.providerId, 'p1');
      expect(profile.experienceYears, 7);
      expect(profile.skills, ['a', 'b']);
      expect(profile.status, VerificationStatus.rejected);
      expect(profile.rejectionReason, 'Blurry CNIC');
      expect(profile.averageRating, 4.5);
      expect(profile.completedJobs, 12);
      expect(profile.hasDocument(VerificationDocType.cnicFront), isTrue);
      expect(profile.hasDocument(VerificationDocType.cnicBack), isFalse);
    });

    test('survives missing and wrongly typed fields', () {
      final profile = ProviderProfile.fromMap('p1', {
        'description': 5,
        'experienceYears': 'ten',
        'skills': 'plumbing',
        'categoryIds': [1, 'ok', null],
        'rejectionReason': '',
      });
      expect(profile.description, '');
      expect(profile.experienceYears, 0);
      expect(profile.skills, isEmpty);
      expect(profile.categoryIds, ['ok']);
      expect(profile.rejectionReason, isNull);
      expect(profile.status, VerificationStatus.pending);
    });

    test('a document path of another provider does not count', () {
      final profile = ProviderProfile.fromMap('p1', {
        'verificationDocuments': ['verification_documents/p2/cnic_front.jpg'],
      });
      expect(profile.hasDocument(VerificationDocType.cnicFront), isFalse);
    });
  });

  group('submission checks', () {
    test('a complete profile has nothing missing and can be submitted', () {
      final profile = completeProfile();
      expect(profile.missingForSubmission(), isEmpty);
      expect(profile.canSubmit(), isTrue);
    });

    test('an empty profile lists everything that is missing', () {
      final missing = const ProviderProfile(providerId: 'p1')
          .missingForSubmission();
      expect(missing.length, 6);
      expect(missing.join(' '), contains('description'.substring(0, 5)));
      expect(missing.any((m) => m.contains('CNIC (front)')), isTrue);
      expect(missing.any((m) => m.contains('CNIC (back)')), isTrue);
    });

    test('the certificate is optional', () {
      expect(completeProfile().missingForSubmission(), isEmpty);
    });

    test('a short description is reported', () {
      expect(
        completeProfile(description: 'too short').missingForSubmission(),
        isNotEmpty,
      );
    });

    test('an inactive or unknown category is reported', () {
      final profile = completeProfile();
      expect(profile.missingForSubmission(activeCategoryIds: {'plumbing'}), isEmpty);
      expect(profile.missingForSubmission(activeCategoryIds: {'electrical'}), isNotEmpty);
    });

    test('only pending and rejected profiles can be submitted', () {
      ProviderProfile withStatus(VerificationStatus status) => ProviderProfile(
            providerId: 'u1',
            description: completeProfile().description,
            skills: const ['Pipe fitting'],
            serviceAreas: const ['Lahore'],
            categoryIds: const ['plumbing'],
            verificationDocuments: completeProfile().verificationDocuments,
            status: status,
          );
      expect(withStatus(VerificationStatus.pending).canSubmit(), isTrue);
      expect(withStatus(VerificationStatus.rejected).canSubmit(), isTrue);
      expect(withStatus(VerificationStatus.submitted).canSubmit(), isFalse);
      expect(withStatus(VerificationStatus.approved).canSubmit(), isFalse);
    });

    test('edit locks follow the status', () {
      ProviderProfile with_(VerificationStatus s) =>
          ProviderProfile(providerId: 'u1', status: s);
      expect(with_(VerificationStatus.pending).canEditStructure, isTrue);
      expect(with_(VerificationStatus.rejected).canEditStructure, isTrue);
      expect(with_(VerificationStatus.submitted).canEditText, isFalse);
      expect(with_(VerificationStatus.approved).canEditText, isTrue);
      expect(with_(VerificationStatus.approved).canEditStructure, isFalse);
    });
  });

  group('normalizeTags', () {
    test('trims, collapses spaces, drops blanks and repeats', () {
      expect(
        normalizeTags(['  Pipe   fitting ', 'pipe fitting', '', '  ', 'Wiring']),
        ['Pipe fitting', 'Wiring'],
      );
    });
  });

  group('ServiceCategory.fromMap', () {
    test('reads name and order, falls back to the id', () {
      final c = ServiceCategory.fromMap('plumbing', {'name': 'Plumbing', 'sortOrder': 2});
      expect(c.name, 'Plumbing');
      expect(c.sortOrder, 2);
      expect(ServiceCategory.fromMap('x', {}).name, 'x');
    });
  });

  group('providerErrorMessage', () {
    test('explains an oversized document', () {
      expect(providerErrorMessage(const DocumentTooLargeException()), contains('too large'));
    });

    test('shows the server message for a failed precondition', () {
      final error = FirebaseFunctionsException(
        message: 'Please add: at least one skill.',
        code: 'failed-precondition',
      );
      expect(providerErrorMessage(error), 'Please add: at least one skill.');
    });

    test('hides details of other function errors', () {
      final error = FirebaseFunctionsException(message: 'boom: stack', code: 'internal');
      expect(providerErrorMessage(error), contains('went wrong'));
      final denied = FirebaseFunctionsException(message: 'x', code: 'permission-denied');
      expect(providerErrorMessage(denied), contains('permission'));
    });

    test('falls back to a generic message', () {
      expect(providerErrorMessage(StateError('x')), contains('went wrong'));
    });
  });
}
