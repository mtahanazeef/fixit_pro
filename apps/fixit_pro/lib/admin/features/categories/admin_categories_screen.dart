import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/admin/admin_models.dart';
import '../../../core/admin/admin_providers.dart';
import '../../application/admin_controller.dart';
import '../shell/page_frame.dart';

final _idPattern = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

/// Checks for the category form. The server repeats them.
String? validateCategoryId(String? value) {
  final text = (value ?? '').trim();
  if (text.length < 2 || text.length > 40 || !_idPattern.hasMatch(text)) {
    return 'Lowercase letters, digits and dashes, e.g. ac-repair';
  }
  return null;
}

String? validateCategoryName(String? value) {
  final length = (value ?? '').trim().length;
  return length < 2 || length > 40 ? 'Use 2 to 40 characters' : null;
}

String? validateCategoryOrder(String? value) {
  final order = int.tryParse((value ?? '').trim());
  return order == null || order < 0 || order > 999 ? 'A number from 0 to 999' : null;
}

/// Add, rename, reorder and hide service categories.
class AdminCategoriesScreen extends ConsumerWidget {
  const AdminCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(adminCategoriesProvider);

    return PageFrame(
      title: 'Categories',
      actions: [
        FilledButton.icon(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => const CategoryDialog(),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Add category'),
        ),
      ],
      child: categories.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Could not load the categories.')),
        data: (list) => list.isEmpty
            ? const Center(child: Text('No categories yet.'))
            : ListView(
                children: [
                  for (final category in list)
                    Card(
                      child: ListTile(
                        title: Text(category.name),
                        subtitle: Text(
                          '${category.id}  ·  order ${category.sortOrder}'
                          '${category.isActive ? '' : '  ·  Hidden'}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => CategoryDialog(existing: category),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// The add / edit form. The id of an existing category cannot change.
class CategoryDialog extends ConsumerStatefulWidget {
  const CategoryDialog({super.key, this.existing});

  final AdminCategory? existing;

  @override
  ConsumerState<CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<CategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _id = TextEditingController(text: widget.existing?.id ?? '');
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _order =
      TextEditingController(text: '${widget.existing?.sortOrder ?? 0}');
  late bool _active = widget.existing?.isActive ?? true;

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref.read(adminActionsControllerProvider.notifier).saveCategory(
          id: _id.text,
          name: _name.text,
          sortOrder: int.parse(_order.text.trim()),
          isActive: _active,
          isNew: widget.existing == null,
        );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = ref.watch(adminActionsControllerProvider);
    final isNew = widget.existing == null;

    return AlertDialog(
      title: Text(isNew ? 'Add category' : 'Edit category'),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _id,
                enabled: isNew,
                decoration: const InputDecoration(labelText: 'Id'),
                validator: validateCategoryId,
              ),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: validateCategoryName,
              ),
              TextFormField(
                controller: _order,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Order'),
                validator: validateCategoryOrder,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Visible to customers'),
                value: _active,
                onChanged: (value) => setState(() => _active = value),
              ),
              if (action.errorMessage != null)
                Text(action.errorMessage!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            ref.read(adminActionsControllerProvider.notifier).clearError();
            Navigator.of(context).pop();
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: action.isBusy ? null : _save,
          child: Text(action.isBusy ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}
