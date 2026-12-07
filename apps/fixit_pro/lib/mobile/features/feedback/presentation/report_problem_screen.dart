import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feedback/complaint.dart';
import '../../../../core/feedback/feedback_controller.dart';
import '../../../../core/feedback/feedback_providers.dart';

String? validateComplaintDescription(String? value) {
  final text = (value ?? '').trim();
  if (text.length < complaintDescriptionMin) {
    return 'Please write at least $complaintDescriptionMin characters.';
  }
  if (text.length > complaintDescriptionMax) {
    return 'Please keep it under $complaintDescriptionMax characters.';
  }
  return null;
}

/// A customer or provider reports a problem with a booking. An admin reads it.
class ReportProblemScreen extends ConsumerStatefulWidget {
  const ReportProblemScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends ConsumerState<ReportProblemScreen> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  ComplaintReason? _reason;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref
        .read(feedbackControllerProvider.notifier)
        .fileComplaint(widget.bookingId, _reason!, _description.text);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your report was sent. We will review it.')),
      );
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = ref.watch(feedbackControllerProvider);
    final existing = ref.watch(myComplaintProvider(widget.bookingId)).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Report a problem')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (existing != null) ...[
                Text('You already reported this booking.', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('Status: ${existing.statusLabel}'),
              ] else
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Tell us what went wrong. An administrator will read '
                        'this. For danger or an emergency, call 1122 first.',
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<ComplaintReason>(
                        initialValue: _reason,
                        decoration: const InputDecoration(
                          labelText: 'What is the problem?',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final reason in ComplaintReason.values)
                            DropdownMenuItem(value: reason, child: Text(reason.label)),
                        ],
                        validator: (value) => value == null ? 'Choose what the problem is' : null,
                        onChanged: (value) => setState(() => _reason = value),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _description,
                        maxLength: complaintDescriptionMax,
                        minLines: 4,
                        maxLines: 8,
                        decoration: const InputDecoration(
                          labelText: 'Describe what happened',
                          border: OutlineInputBorder(),
                        ),
                        validator: validateComplaintDescription,
                      ),
                      if (action.errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            action.errorMessage!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      FilledButton(
                        onPressed: action.isBusy ? null : _submit,
                        child: Text(action.isBusy ? 'Sending...' : 'Send report'),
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
