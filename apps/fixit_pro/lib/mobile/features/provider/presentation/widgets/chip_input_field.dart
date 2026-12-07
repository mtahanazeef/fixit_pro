import 'package:material_ui/material_ui.dart';

import '../../../../../core/provider_profile/provider_profile.dart';

/// A text box where each entry becomes a removable chip (skills, areas).
class ChipInputField extends StatefulWidget {
  const ChipInputField({
    super.key,
    required this.label,
    required this.items,
    required this.onChanged,
    this.maxItems = 10,
    this.minLength = 2,
    this.maxLength = 40,
    this.enabled = true,
  });

  final String label;
  final List<String> items;
  final ValueChanged<List<String>> onChanged;
  final int maxItems;
  final int minLength;
  final int maxLength;
  final bool enabled;

  @override
  State<ChipInputField> createState() => _ChipInputFieldState();
}

class _ChipInputFieldState extends State<ChipInputField> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final text = _controller.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return;
    if (text.length < widget.minLength || text.length > widget.maxLength) {
      setState(() => _error =
          'Use ${widget.minLength} to ${widget.maxLength} characters');
      return;
    }
    if (widget.items.length >= widget.maxItems) {
      setState(() => _error = 'You can add up to ${widget.maxItems}');
      return;
    }
    // normalizeTags drops duplicates (ignoring case).
    widget.onChanged(normalizeTags([...widget.items, text]));
    _controller.clear();
    setState(() => _error = null);
  }

  void _remove(String item) {
    widget.onChanged([
      for (final other in widget.items)
        if (other != item) other,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _controller,
          enabled: widget.enabled,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _add(),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          decoration: InputDecoration(
            labelText: widget.label,
            helperText: '${widget.items.length} of ${widget.maxItems} added',
            errorText: _error,
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: 'Add',
              icon: const Icon(Icons.add),
              onPressed: widget.enabled ? _add : null,
            ),
          ),
        ),
        if (widget.items.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final item in widget.items)
                InputChip(
                  label: Text(item),
                  onDeleted: widget.enabled ? () => _remove(item) : null,
                ),
            ],
          ),
        ],
      ],
    );
  }
}
