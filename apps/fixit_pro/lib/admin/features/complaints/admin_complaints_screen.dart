import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feedback/complaint.dart';
import '../../../core/feedback/feedback_controller.dart';
import '../../../core/feedback/feedback_providers.dart';
import '../../../mobile/features/bookings/presentation/widgets/reason_dialog.dart';
import '../shell/page_frame.dart';

const _filters = <(String, String?)>[
  ('Open', 'open'),
  ('Resolved', 'resolved'),
  ('Dismissed', 'dismissed'),
  ('All', null),
];

/// Complaints from customers and providers. An admin closes each one with a
/// note that the person who reported it will see.
class AdminComplaintsScreen extends ConsumerStatefulWidget {
  const AdminComplaintsScreen({super.key});

  @override
  ConsumerState<AdminComplaintsScreen> createState() => _AdminComplaintsScreenState();
}

class _AdminComplaintsScreenState extends ConsumerState<AdminComplaintsScreen> {
  String? _status = 'open';

  Future<void> _close(Complaint complaint, {required bool resolved}) async {
    final note = await showReasonDialog(
      context,
      title: resolved ? 'Resolve this complaint' : 'Dismiss this complaint',
      confirmLabel: resolved ? 'Resolve' : 'Dismiss',
      backLabel: 'Cancel',
      required: true,
    );
    if (note == null) return;
    await ref
        .read(feedbackControllerProvider.notifier)
        .resolveComplaint(complaint.id, resolved: resolved, note: note);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final complaints = ref.watch(adminComplaintsProvider(_status));
    final action = ref.watch(feedbackControllerProvider);

    return PageFrame(
      title: 'Complaints',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final (label, value) in _filters)
                ChoiceChip(
                  label: Text(label),
                  selected: _status == value,
                  onSelected: (_) => setState(() => _status = value),
                ),
            ],
          ),
          if (action.errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(action.errorMessage!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: complaints.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const Center(child: Text('Could not load the complaints.')),
              data: (list) => list.isEmpty
                  ? const Center(child: Text('No complaints here.'))
                  : ListView(
                      children: [
                        for (final complaint in list)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          complaint.reason?.label ?? 'Problem',
                                          style: theme.textTheme.titleMedium,
                                        ),
                                      ),
                                      Chip(label: Text(complaint.statusLabel)),
                                    ],
                                  ),
                                  Text('Reported by a ${complaint.reporterRole}'),
                                  const SizedBox(height: 8),
                                  Text(complaint.description),
                                  if (complaint.resolution != null) ...[
                                    const SizedBox(height: 8),
                                    Text('Admin note: ${complaint.resolution}'),
                                  ],
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      TextButton(
                                        onPressed: () => context.go('/bookings/${complaint.bookingId}'),
                                        child: const Text('View booking'),
                                      ),
                                      if (complaint.isOpen) ...[
                                        FilledButton(
                                          onPressed: action.isBusy
                                              ? null
                                              : () => _close(complaint, resolved: true),
                                          child: const Text('Resolve'),
                                        ),
                                        OutlinedButton(
                                          onPressed: action.isBusy
                                              ? null
                                              : () => _close(complaint, resolved: false),
                                          child: const Text('Dismiss'),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
