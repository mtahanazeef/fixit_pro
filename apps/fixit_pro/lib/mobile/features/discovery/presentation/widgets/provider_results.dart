import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/discovery/discovery_providers.dart';
import '../../../../../core/discovery/provider_filter.dart';
import 'filter_sheet.dart';
import 'provider_card.dart';

/// Search box, filter button and the list of matching providers.
/// Used by the category screen (one category) and the search screen (all).
class ProviderResults extends ConsumerStatefulWidget {
  const ProviderResults({super.key, this.categoryId, this.autofocus = false});

  /// Null searches every approved provider.
  final String? categoryId;
  final bool autofocus;

  @override
  ConsumerState<ProviderResults> createState() => _ProviderResultsState();
}

class _ProviderResultsState extends ConsumerState<ProviderResults> {
  final _search = TextEditingController();
  ProviderFilter _filter = const ProviderFilter();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final result = await showFilterSheet(context, _filter);
    if (result != null && mounted) setState(() => _filter = result);
  }

  @override
  Widget build(BuildContext context) {
    final listings = ref.watch(providerListingsProvider(widget.categoryId));
    final theme = Theme.of(context);
    final badge = _filter.sheetFilterCount;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      autofocus: widget.autofocus,
                      textInputAction: TextInputAction.search,
                      onChanged: (value) => setState(
                          () => _filter = _filter.copyWith(query: value)),
                      decoration: InputDecoration(
                        hintText: 'Search by name, skill or area',
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                        suffixIcon: _filter.query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  _search.clear();
                                  setState(() =>
                                      _filter = _filter.copyWith(query: ''));
                                },
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Filters',
                    onPressed: _openFilters,
                    icon: Badge(
                      isLabelVisible: badge > 0,
                      label: Text('$badge'),
                      child: const Icon(Icons.tune),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: listings.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => const Center(
                  child: Text('Could not load providers. Please try again.'),
                ),
                data: (all) {
                  final shown = applyFilter(all, _filter);
                  if (all.isEmpty) {
                    return const _Message(
                      icon: Icons.engineering_outlined,
                      text: 'No providers are available here yet.',
                    );
                  }
                  if (shown.isEmpty) {
                    return const _Message(
                      icon: Icons.search_off,
                      text: 'No providers match your search or filters.',
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '${shown.length} provider${shown.length == 1 ? '' : 's'} · ${_filter.sort.label}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      for (final listing in shown)
                        ProviderCard(
                          listing: listing,
                          onTap: () => context
                              .push('/customer/provider/${listing.providerId}'),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
