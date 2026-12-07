import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feedback/feedback_controller.dart';
import '../../../../core/feedback/feedback_providers.dart';
import 'widgets/star_rating.dart';

const reviewCommentMax = 500;

/// The customer rates a finished job.
class RateJobScreen extends ConsumerStatefulWidget {
  const RateJobScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<RateJobScreen> createState() => _RateJobScreenState();
}

class _RateJobScreenState extends ConsumerState<RateJobScreen> {
  final _comment = TextEditingController();
  int _rating = 0;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await ref
        .read(feedbackControllerProvider.notifier)
        .submitReview(widget.bookingId, _rating, _comment.text);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you for your review.')),
      );
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = ref.watch(feedbackControllerProvider);
    final existing = ref.watch(bookingReviewProvider(widget.bookingId)).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Rate this job')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: existing != null
                ? [
                    Text('You already rated this job.', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    StarRating(rating: existing.rating.toDouble(), size: 32),
                    if (existing.comment != null) ...[
                      const SizedBox(height: 12),
                      Text(existing.comment!),
                    ],
                  ]
                : [
                    Text('How was the service?', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    Center(
                      child: StarPicker(
                        value: _rating,
                        onChanged: (value) => setState(() => _rating = value),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _comment,
                      maxLength: reviewCommentMax,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        labelText: 'Comment (optional)',
                        hintText: 'What went well? What could be better?',
                        border: OutlineInputBorder(),
                      ),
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
                      onPressed: action.isBusy || _rating == 0 ? null : _submit,
                      child: Text(action.isBusy ? 'Sending...' : 'Submit review'),
                    ),
                    if (_rating == 0)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('Tap a star to rate.', textAlign: TextAlign.center),
                      ),
                  ],
          ),
        ),
      ),
    );
  }
}
