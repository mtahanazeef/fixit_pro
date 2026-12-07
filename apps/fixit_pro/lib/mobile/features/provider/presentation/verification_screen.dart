import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/profile/photo_picker.dart';
import '../../../../core/provider_profile/provider_profile.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../application/provider_controllers.dart';
import 'widgets/verification_banner.dart';

/// Shows what is missing, lets the provider upload ID photos and sends the
/// profile for review.
class VerificationScreen extends ConsumerWidget {
  const VerificationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(providerProfileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Verification')),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load your profile.')),
        data: (data) => data == null
            ? const Center(child: Text('Provider profile not found.'))
            : _VerificationBody(profile: data),
      ),
    );
  }
}

class _VerificationBody extends ConsumerWidget {
  const _VerificationBody({required this.profile});

  final ProviderProfile profile;

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    VerificationDocType type,
  ) async {
    final source = await showModalBottomSheet<PhotoSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, PhotoSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, PhotoSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    await ref
        .read(providerActionsControllerProvider.notifier)
        .uploadDocument(type, source);
  }

  Future<void> _submit(BuildContext context, WidgetRef ref) async {
    final sent =
        await ref.read(providerActionsControllerProvider.notifier).submit();
    if (!sent || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sent for review')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final action = ref.watch(providerActionsControllerProvider);
    final categories = ref.watch(serviceCategoriesProvider).value;
    final activeIds = categories?.map((c) => c.id).toSet();
    final missing = profile.missingForSubmission(activeCategoryIds: activeIds);
    final editable = profile.canEditStructure && !action.isBusy;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            VerificationBanner(
              status: profile.status,
              rejectionReason: profile.rejectionReason,
            ),
            const SizedBox(height: 16),
            if (profile.canEditStructure) ...[
              Text('Checklist', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (missing.isEmpty)
                const ListTile(
                  leading: Icon(Icons.check_circle_outline),
                  title: Text('Everything is ready to send'),
                )
              else
                for (final item in missing)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.radio_button_unchecked),
                    title: Text(item),
                  ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push('/provider/professional'),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit professional profile'),
              ),
              const SizedBox(height: 24),
            ],
            Text('ID documents', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Only you and the FixIt Pro team can see these photos.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final type in VerificationDocType.values)
              Card(
                child: ListTile(
                  leading: Icon(
                    profile.hasDocument(type)
                        ? Icons.check_circle
                        : Icons.upload_file_outlined,
                  ),
                  title: Text(type.label),
                  subtitle: Text(
                    profile.hasDocument(type) ? 'Uploaded' : 'Not uploaded',
                  ),
                  trailing: !profile.canEditStructure
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: editable
                                  ? () => _choose(context, ref, type)
                                  : null,
                              child: Text(
                                profile.hasDocument(type) ? 'Replace' : 'Upload',
                              ),
                            ),
                            if (profile.hasDocument(type))
                              IconButton(
                                tooltip: 'Remove',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: editable
                                    ? () => ref
                                        .read(providerActionsControllerProvider
                                            .notifier)
                                        .removeDocument(type)
                                    : null,
                              ),
                          ],
                        ),
                ),
              ),
            const SizedBox(height: 16),
            if (action.isBusy) const LinearProgressIndicator(),
            if (action.errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  action.errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (profile.canEditStructure)
              FilledButton(
                onPressed: !action.isBusy &&
                        profile.canSubmit(activeCategoryIds: activeIds)
                    ? () => _submit(context, ref)
                    : null,
                child: const Text('Send for review'),
              ),
          ],
        ),
      ),
    );
  }
}
