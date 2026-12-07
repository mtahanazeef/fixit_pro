import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_providers.dart';
import '../../../../core/profile/profile_providers.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../../../../core/provider_profile/verification_status.dart';
import '../../../../core/widgets/fixit_logo.dart';
import '../../../../core/widgets/profile_avatar.dart';
import '../../provider/application/availability_controller.dart';
import '../../provider/presentation/widgets/verification_banner.dart';
import '../../../../core/models/user_role.dart';
import '../../notifications/presentation/widgets/notification_bell.dart';
import 'widgets/dashboard_stats.dart';

/// Provider dashboard: verification status, availability switch, job
/// numbers, earnings, recent jobs and shortcuts.
class ProviderHomeScreen extends ConsumerWidget {
  const ProviderHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final profile = ref.watch(userProfileProvider).value;
    final provider = ref.watch(providerProfileProvider);
    final theme = Theme.of(context);
    final availability = ref.watch(availabilityControllerProvider);
    final name = profile?.fullName ?? session?.displayName ?? 'there';

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FixItLogo(size: 30),
            SizedBox(width: 10),
            Text('FixIt Pro Provider'),
          ],
        ),
        actions: [
          const NotificationBell(viewer: UserRole.provider),
          IconButton(
            tooltip: 'My profile',
            icon: ProfileAvatar(
              initials: profile?.initials ?? '?',
              imageUrl: profile?.profileImage,
              radius: 16,
            ),
            onPressed: () => context.push('/provider/profile'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Welcome, $name',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Center(child: Chip(label: Text('Service Provider'))),
              const SizedBox(height: 16),
              provider.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => const Text(
                  'Could not load your verification status.',
                  textAlign: TextAlign.center,
                ),
                data: (data) => data == null
                    ? const Text(
                        'Provider profile not found.',
                        textAlign: TextAlign.center,
                      )
                    : VerificationBanner(
                        status: data.status,
                        rejectionReason: data.rejectionReason,
                        onAction: () => context.push('/provider/verification'),
                      ),
              ),
              if (provider.value?.status == VerificationStatus.approved) ...[
                const SizedBox(height: 8),
                Card(
                  child: SwitchListTile(
                    title: const Text('Accepting new requests'),
                    subtitle: Text(
                      provider.value!.isAvailable
                          ? 'Customers can book you.'
                          : 'Paused. Customers cannot book you.',
                    ),
                    value: provider.value!.isAvailable,
                    onChanged: availability.isBusy
                        ? null
                        : (value) => ref
                            .read(availabilityControllerProvider.notifier)
                            .setAvailable(value),
                  ),
                ),
                if (availability.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      availability.errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              const DashboardStats(),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.work_outline),
                      title: const Text('Professional profile'),
                      subtitle: const Text('Skills, areas and categories'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/provider/professional'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.inbox_outlined),
                      title: const Text('Booking requests'),
                      subtitle: const Text('Accept or reject new jobs'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/provider/requests'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.verified_user_outlined),
                      title: const Text('Verification'),
                      subtitle: const Text('ID documents and review status'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/provider/verification'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
