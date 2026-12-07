import 'package:material_ui/material_ui.dart';

import '../../../../../core/discovery/provider_filter.dart';

/// Opens the filter sheet. Returns the new filter, or null if dismissed.
Future<ProviderFilter?> showFilterSheet(
  BuildContext context,
  ProviderFilter current,
) {
  return showModalBottomSheet<ProviderFilter>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _FilterSheet(initial: current),
  );
}

const _ratings = <(String, double)>[
  ('Any rating', 0),
  ('3+ stars', 3),
  ('4+ stars', 4),
  ('4.5+ stars', 4.5),
];

const _experience = <(String, int)>[
  ('Any experience', 0),
  ('1+ years', 1),
  ('3+ years', 3),
  ('5+ years', 5),
  ('10+ years', 10),
];

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final ProviderFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late ProviderFilter _filter = widget.initial;
  late final TextEditingController _area =
      TextEditingController(text: widget.initial.area);

  @override
  void dispose() {
    _area.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        // Keeps the buttons above the keyboard.
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Filters', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            Text('Sort by', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final sort in ProviderSort.values)
                  ChoiceChip(
                    label: Text(sort.label),
                    selected: _filter.sort == sort,
                    onSelected: (_) =>
                        setState(() => _filter = _filter.copyWith(sort: sort)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Minimum rating', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, value) in _ratings)
                  ChoiceChip(
                    label: Text(label),
                    selected: _filter.minRating == value,
                    onSelected: (_) => setState(
                        () => _filter = _filter.copyWith(minRating: value)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Experience', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, value) in _experience)
                  ChoiceChip(
                    label: Text(label),
                    selected: _filter.minExperience == value,
                    onSelected: (_) => setState(
                        () => _filter = _filter.copyWith(minExperience: value)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _area,
              decoration: const InputDecoration(
                labelText: 'Service area (for example: Johar Town)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(
                      context,
                      ProviderFilter(query: widget.initial.query),
                    ),
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(
                      context,
                      _filter.copyWith(area: _area.text.trim()),
                    ),
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
