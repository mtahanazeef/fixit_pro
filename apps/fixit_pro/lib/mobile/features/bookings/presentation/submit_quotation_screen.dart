import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/quotations/quotation.dart';
import '../application/quotation_controller.dart';

void _goBack(BuildContext context) => context.pop();

/// The provider sends a price for a booking they accepted.
class SubmitQuotationScreen extends ConsumerStatefulWidget {
  const SubmitQuotationScreen({
    super.key,
    required this.bookingId,
    this.onSent = _goBack,
  });

  final String bookingId;

  /// Called after the quotation was sent. By default it closes the screen.
  final void Function(BuildContext context) onSent;

  @override
  ConsumerState<SubmitQuotationScreen> createState() =>
      _SubmitQuotationScreenState();
}

class _SubmitQuotationScreenState extends ConsumerState<SubmitQuotationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _price = TextEditingController();
  final _description = TextEditingController();

  @override
  void dispose() {
    _price.dispose();
    _description.dispose();
    super.dispose();
  }

  String? _validatePrice(String? value) {
    final price = int.tryParse((value ?? '').trim());
    if (price == null) return 'Enter the price in rupees';
    if (price < minQuotationPrice || price > maxQuotationPrice) {
      return 'Enter ${formatPrice(minQuotationPrice)} to ${formatPrice(maxQuotationPrice)}';
    }
    return null;
  }

  String? _validateDescription(String? value) {
    final length = (value ?? '').trim().length;
    if (length < 10) return 'Describe the work (at least 10 characters)';
    if (length > 500) return 'Use 500 characters or fewer';
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final sent = await ref.read(quotationActionsControllerProvider.notifier).submit(
          bookingId: widget.bookingId,
          price: int.parse(_price.text.trim()),
          description: _description.text,
        );
    if (!sent || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Quotation sent')),
    );
    widget.onSent(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = ref.watch(quotationActionsControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Send a quotation')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'Give the customer a price for the job. They can accept or '
                  'reject it. You can send up to 3 quotations per booking.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: _validatePrice,
                  decoration: const InputDecoration(
                    labelText: 'Price',
                    prefixText: 'Rs ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _description,
                  maxLines: 4,
                  maxLength: 500,
                  validator: _validateDescription,
                  decoration: const InputDecoration(
                    labelText: 'What the price includes',
                    helperText: 'Work, parts and anything the customer should know',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                if (action.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      action.errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                FilledButton(
                  onPressed: action.isBusy ? null : _submit,
                  child: Text(action.isBusy ? 'Sending...' : 'Send quotation'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
