/// Where a provider is in the verification process.
/// Only Cloud Functions change this value (see functions/verification.py).
enum VerificationStatus {
  /// Profile not submitted yet.
  pending,

  /// Waiting for an admin to review.
  submitted,
  approved,
  rejected;

  /// Unknown or missing values count as [pending], the safest choice.
  static VerificationStatus parse(Object? value) => switch (value) {
        'submitted' => VerificationStatus.submitted,
        'approved' => VerificationStatus.approved,
        'rejected' => VerificationStatus.rejected,
        _ => VerificationStatus.pending,
      };

  String get label => switch (this) {
        VerificationStatus.pending => 'Not submitted',
        VerificationStatus.submitted => 'Under review',
        VerificationStatus.approved => 'Verified',
        VerificationStatus.rejected => 'Changes needed',
      };
}
