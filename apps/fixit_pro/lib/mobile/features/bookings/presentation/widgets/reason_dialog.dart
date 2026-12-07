import 'package:material_ui/material_ui.dart';

/// Asks for a reason. Returns the text (empty if the reason is optional and
/// left blank), or null if the user backed out.
Future<String?> showReasonDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String backLabel,
  required bool required,
  int minLength = 10,
  int maxLength = 300,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _ReasonDialog(
      title: title,
      confirmLabel: confirmLabel,
      backLabel: backLabel,
      required: required,
      minLength: minLength,
      maxLength: maxLength,
    ),
  );
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.confirmLabel,
    required this.backLabel,
    required this.required,
    required this.minLength,
    required this.maxLength,
  });

  final String title;
  final String confirmLabel;
  final String backLabel;
  final bool required;
  final int minLength;
  final int maxLength;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty && !widget.required) return null;
    if (text.length < widget.minLength || text.length > widget.maxLength) {
      return 'Use ${widget.minLength} to ${widget.maxLength} characters';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          maxLines: 3,
          validator: _validate,
          decoration: InputDecoration(
            labelText: widget.required ? 'Reason' : 'Reason (optional)',
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.backLabel),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, _controller.text.trim());
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
