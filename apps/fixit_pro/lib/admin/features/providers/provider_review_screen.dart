import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/admin/admin_models.dart';
import '../../../core/admin/admin_providers.dart';
import '../../../core/provider_profile/provider_profile.dart';
import '../../../core/provider_profile/verification_status.dart';
import '../../../mobile/features/bookings/presentation/widgets/reason_dialog.dart';
import '../../application/admin_controller.dart';
import '../shell/page_frame.dart';

/// One provider's profile and documents, with Approve and Reject.
class ProviderReviewScreen extends ConsumerWidget {
  const ProviderReviewScreen({super.key, required this.providerId});

  final String providerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final submission = ref.watch(adminSubmissionProvider(providerId));
    final categories = ref.watch(adminCategoriesProvider).value ?? const [];
    final names = {for (final c in categories) c.id: c.name};

    return PageFrame(
      title: 'Review provider',
      child: submission.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Could not load this provider.')),
        data: (item) => item == null
            ? const Center(child: Text('Provider not found.'))
            : _Review(item: item, categoryNames: names),
      ),
    );
  }
}

class _Review extends ConsumerWidget {
  const _Review({required this.item, required this.categoryNames});

  final ProviderSubmission item;
  final Map<String, String> categoryNames;

  Future<void> _approve(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Approve this provider?'),
        content: const Text('They will appear in search and can receive bookings.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref
        .read(adminActionsControllerProvider.notifier)
        .reviewProvider(item.profile.providerId, approve: true);
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final reason = await showReasonDialog(
      context,
      title: 'Reject this provider',
      confirmLabel: 'Reject',
      backLabel: 'Cancel',
      required: true,
    );
    if (reason == null) return;
    await ref
        .read(adminActionsControllerProvider.notifier)
        .reviewProvider(item.profile.providerId, approve: false, reason: reason);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = item.profile;
    final action = ref.watch(adminActionsControllerProvider);

    Widget field(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 160, child: Text(label, style: theme.textTheme.labelLarge)),
              Expanded(child: Text(value.isEmpty ? '-' : value)),
            ],
          ),
        );

    return ListView(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                field('Status', profile.status.label),
                field('Email', item.user?.email ?? ''),
                field('Phone', item.user?.phone ?? ''),
                field('Experience', '${profile.experienceYears} years'),
                field('Categories',
                    profile.categoryIds.map((id) => categoryNames[id] ?? id).join(', ')),
                field('Skills', profile.skills.join(', ')),
                field('Service areas', profile.serviceAreas.join(', ')),
                field('About', profile.description),
                if (profile.rejectionReason != null)
                  field('Last rejection', profile.rejectionReason!),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Documents', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final type in VerificationDocType.values)
              _DocumentCard(
                label: type.label,
                path: profile.hasDocument(type) ? type.pathFor(profile.providerId) : null,
              ),
          ],
        ),
        const SizedBox(height: 24),
        if (action.errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              action.errorMessage!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (profile.status == VerificationStatus.submitted)
          Row(
            children: [
              FilledButton.icon(
                onPressed: action.isBusy ? null : () => _approve(context, ref),
                icon: const Icon(Icons.check),
                label: const Text('Approve'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: action.isBusy ? null : () => _reject(context, ref),
                icon: const Icon(Icons.close),
                label: const Text('Reject'),
              ),
            ],
          )
        else
          Text(
            'This profile is not waiting for review (${profile.status.label}).',
            style: theme.textTheme.bodyMedium,
          ),
      ],
    );
  }
}

/// A document photo. Tap to see it larger.
class _DocumentCard extends ConsumerWidget {
  const _DocumentCard({required this.label, required this.path});

  final String label;
  final String? path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    Widget content;
    if (path == null) {
      content = const Center(child: Text('Not uploaded'));
    } else {
      final url = ref.watch(adminDocumentUrlProvider(path!));
      content = url.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Could not load')),
        data: (link) => InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => Dialog(
              child: InteractiveViewer(child: Image.network(link)),
            ),
          ),
          child: Image.network(
            link,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Center(child: Text('Could not show the image')),
          ),
        ),
      );
    }
    return SizedBox(
      width: 280,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.all(12), child: Text(label, style: theme.textTheme.labelLarge)),
            SizedBox(height: 180, width: double.infinity, child: content),
          ],
        ),
      ),
    );
  }
}
