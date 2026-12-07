import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/bookings/booking.dart';
import '../../../../core/bookings/booking_event.dart';
import '../../../../core/chat/chat_message.dart';
import '../../../../core/chat/chat_providers.dart';
import '../../../../core/bookings/booking_providers.dart';
import '../../../../core/bookings/booking_status.dart';
import '../../../../core/models/user_role.dart';
import '../../../../core/quotations/quotation.dart';
import '../../../../core/quotations/quotation_providers.dart';
import '../../feedback/presentation/widgets/booking_feedback_actions.dart';
import '../application/booking_controller.dart';
import '../application/quotation_controller.dart';
import 'widgets/booking_status_chip.dart';
import 'widgets/booking_timeline.dart';
import 'widgets/reason_dialog.dart';

/// One booking, for the customer or for the provider. Each sees only the
/// actions they are allowed to take; the backend checks them again.
class BookingDetailsScreen extends ConsumerWidget {
  const BookingDetailsScreen({
    super.key,
    required this.bookingId,
    required this.viewer,
  });

  final String bookingId;
  final UserRole viewer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booking = ref.watch(bookingProvider(bookingId));

    return Scaffold(
      appBar: AppBar(title: const Text('Booking')),
      body: booking.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load this booking.')),
        data: (data) => data == null
            ? const Center(child: Text('This booking could not be found.'))
            : _Details(booking: data, viewer: viewer),
      ),
    );
  }
}

String? _hint(BookingStatus status, UserRole viewer) {
  if (viewer == UserRole.customer) {
    return switch (status) {
      BookingStatus.requested => 'Waiting for the provider to answer.',
      BookingStatus.accepted => 'The provider accepted. A quotation will follow.',
      BookingStatus.quotationSent => 'Review the quotation below.',
      BookingStatus.confirmed => 'Booking confirmed. The provider will contact you.',
      BookingStatus.inProgress => 'The provider is working on your job.',
      BookingStatus.completed => 'The job is done. Thank you for using FixIt Pro.',
      BookingStatus.rejected => 'The provider could not take this job.',
      _ => null,
    };
  }
  return switch (status) {
    BookingStatus.accepted => 'Send your price so the customer can confirm.',
    BookingStatus.quotationSent => 'Waiting for the customer to answer your quotation.',
    BookingStatus.confirmed => 'The customer confirmed this job. Start it when you arrive.',
    BookingStatus.inProgress => 'Mark the job as completed when you finish.',
    BookingStatus.completed => 'You finished this job.',
    _ => null,
  };
}

class _Details extends ConsumerWidget {
  const _Details({required this.booking, required this.viewer});

  final Booking booking;
  final UserRole viewer;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final reason = await showReasonDialog(
      context,
      title: 'Cancel this booking?',
      confirmLabel: 'Yes, cancel',
      backLabel: 'Keep booking',
      required: false,
      minLength: 3,
    );
    if (reason == null) return;
    await ref
        .read(bookingActionsControllerProvider.notifier)
        .cancel(booking.bookingId, reason: reason);
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final reason = await showReasonDialog(
      context,
      title: 'Reject this request?',
      confirmLabel: 'Send rejection',
      backLabel: 'Back',
      required: true,
    );
    if (reason == null) return;
    await ref
        .read(bookingActionsControllerProvider.notifier)
        .respond(booking.bookingId, accept: false, reason: reason);
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final note = await showReasonDialog(
      context,
      title: 'Start this job?',
      confirmLabel: 'Start job',
      backLabel: 'Not yet',
      required: false,
      minLength: 3,
    );
    if (note == null) return;
    await ref
        .read(bookingActionsControllerProvider.notifier)
        .startJob(booking.bookingId, note: note);
  }

  Future<void> _complete(BuildContext context, WidgetRef ref) async {
    final note = await showReasonDialog(
      context,
      title: 'Mark as completed?',
      confirmLabel: 'Mark completed',
      backLabel: 'Not yet',
      required: false,
      minLength: 3,
    );
    if (note == null) return;
    await ref
        .read(bookingActionsControllerProvider.notifier)
        .completeJob(booking.bookingId, note: note);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final action = ref.watch(bookingActionsControllerProvider);
    final events = ref.watch(bookingEventsProvider(booking.bookingId)).value ??
        const <BookingEvent>[];
    final unreadChat = ref
            .watch(chatSummaryProvider(booking.bookingId))
            .value
            ?.unreadFor(viewer) ??
        0;
    final isCustomer = viewer == UserRole.customer;
    final hint = _hint(booking.status, viewer);

    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: theme.textTheme.bodySmall),
                    Text(value),
                  ],
                ),
              ),
            ],
          ),
        );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    booking.categoryName,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                BookingStatusChip(status: booking.status),
              ],
            ),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(hint),
              ),
            if (booking.statusNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  booking.status == BookingStatus.completed ||
                          booking.status == BookingStatus.inProgress
                      ? 'Note from the provider: ${booking.statusNote}'
                      : 'Reason: ${booking.statusNote}',
                ),
              ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    row(
                      Icons.person_outline,
                      isCustomer ? 'Provider' : 'Customer',
                      isCustomer ? booking.providerName : booking.customerName,
                    ),
                    if (booking.quotedPrice != null)
                      row(
                        Icons.payments_outlined,
                        booking.status == BookingStatus.quotationSent
                            ? 'Quoted price'
                            : 'Agreed price',
                        formatPrice(booking.quotedPrice!),
                      ),
                    row(Icons.event, 'When', booking.whenLabel),
                    row(Icons.place_outlined, 'Address', booking.address),
                    row(Icons.description_outlined, 'Problem', booking.description),
                  ],
                ),
              ),
            ),
            if (booking.status == BookingStatus.quotationSent &&
                booking.quotationId != null) ...[
              const SizedBox(height: 16),
              _QuotationCard(
                quotationId: booking.quotationId!,
                canAnswer: isCustomer,
              ),
            ],
            if (booking.imageUrls.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Photos', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final path in booking.imageUrls) _Photo(path: path),
                ],
              ),
            ],
            if (events.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Progress', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              BookingTimeline(events: events),
            ],
            if (chatIsOpen(booking.status)) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => context.push(
                  isCustomer
                      ? '/customer/bookings/${booking.bookingId}/chat'
                      : '/provider/requests/${booking.bookingId}/chat',
                ),
                icon: Badge.count(
                  count: unreadChat,
                  isLabelVisible: unreadChat > 0,
                  child: const Icon(Icons.chat_bubble_outline),
                ),
                label: const Text('Open chat'),
              ),
            ],
            BookingFeedbackActions(booking: booking, viewer: viewer),
            const SizedBox(height: 24),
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
            if (isCustomer && booking.status.customerCanCancel)
              OutlinedButton.icon(
                onPressed: action.isBusy ? null : () => _cancel(context, ref),
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Cancel booking'),
              ),
            if (!isCustomer && booking.status == BookingStatus.accepted)
              FilledButton.icon(
                onPressed: action.isBusy
                    ? null
                    : () => context
                        .push('/provider/requests/${booking.bookingId}/quote'),
                icon: const Icon(Icons.request_quote_outlined),
                label: const Text('Send quotation'),
              ),
            if (!isCustomer && booking.status == BookingStatus.confirmed)
              FilledButton.icon(
                onPressed: action.isBusy ? null : () => _start(context, ref),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start job'),
              ),
            if (!isCustomer && booking.status == BookingStatus.inProgress)
              FilledButton.icon(
                onPressed: action.isBusy ? null : () => _complete(context, ref),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Mark as completed'),
              ),
            if (!isCustomer && booking.status.providerCanRespond) ...[
              FilledButton(
                onPressed: action.isBusy
                    ? null
                    : () => ref
                        .read(bookingActionsControllerProvider.notifier)
                        .respond(booking.bookingId, accept: true),
                child: const Text('Accept request'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: action.isBusy ? null : () => _reject(context, ref),
                child: const Text('Reject request'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Photo extends ConsumerWidget {
  const _Photo({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(bookingImageUrlProvider(path));
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 120,
        height: 120,
        child: url.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Icon(Icons.broken_image_outlined),
          data: (link) => Image.network(
            link,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
          ),
        ),
      ),
    );
  }
}


/// The quotation for a booking. The customer can accept or reject it; the
/// provider only sees what they sent.
class _QuotationCard extends ConsumerWidget {
  const _QuotationCard({required this.quotationId, required this.canAnswer});

  final String quotationId;
  final bool canAnswer;

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final reason = await showReasonDialog(
      context,
      title: 'Reject this quotation?',
      confirmLabel: 'Yes, reject',
      backLabel: 'Keep quotation',
      required: false,
      minLength: 3,
    );
    if (reason == null) return;
    await ref
        .read(quotationActionsControllerProvider.notifier)
        .respond(quotationId, accept: false, reason: reason);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final quotation = ref.watch(quotationProvider(quotationId));
    final action = ref.watch(quotationActionsControllerProvider);

    return Card(
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: quotation.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Text('Could not load the quotation.'),
          data: (data) {
            if (data == null) return const Text('Quotation not found.');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Quotation', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  formatPrice(data.estimatedPrice),
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(data.description),
                if (action.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      action.errorMessage!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                if (canAnswer && data.canBeAnswered) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: action.isBusy
                        ? null
                        : () => ref
                            .read(quotationActionsControllerProvider.notifier)
                            .respond(quotationId, accept: true),
                    child: const Text('Accept quotation'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: action.isBusy ? null : () => _reject(context, ref),
                    child: const Text('Reject quotation'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
