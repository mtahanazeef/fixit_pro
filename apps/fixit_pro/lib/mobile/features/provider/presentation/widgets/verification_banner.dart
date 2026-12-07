import 'package:material_ui/material_ui.dart';

import '../../../../../core/provider_profile/verification_status.dart';

/// A coloured card that explains the provider's verification status.
class VerificationBanner extends StatelessWidget {
  const VerificationBanner({
    super.key,
    required this.status,
    this.rejectionReason,
    this.onAction,
  });

  final VerificationStatus status;
  final String? rejectionReason;

  /// Shown as a button when the provider has something to do.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final (IconData icon, Color background, Color foreground, String title,
        String message, String? action) = switch (status) {
      VerificationStatus.pending => (
          Icons.assignment_outlined,
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          'Finish your profile',
          'Add your details and ID photos, then send them for review. '
              'You can accept jobs once you are verified.',
          'Complete profile',
        ),
      VerificationStatus.submitted => (
          Icons.hourglass_top,
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
          'Under review',
          'We are checking your details. This usually takes a short while.',
          null,
        ),
      VerificationStatus.approved => (
          Icons.verified_outlined,
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          'You are verified',
          'Customers can now find and book you.',
          null,
        ),
      VerificationStatus.rejected => (
          Icons.error_outline,
          scheme.errorContainer,
          scheme.onErrorContainer,
          'Changes needed',
          rejectionReason ?? 'Please review your details and send them again.',
          'Fix and resubmit',
        ),
    };

    return Card(
      color: background,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: foreground),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: foreground),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(message, style: TextStyle(color: foreground)),
            if (action != null && onAction != null) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: onAction, child: Text(action)),
            ],
          ],
        ),
      ),
    );
  }
}
