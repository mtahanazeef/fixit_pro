import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/provider_profile/provider_profile.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../application/provider_controllers.dart';
import 'widgets/chip_input_field.dart';

/// Description, experience, skills, service areas and categories.
class ProfessionalProfileScreen extends ConsumerWidget {
  const ProfessionalProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(providerProfileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Professional profile')),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load your profile.')),
        data: (data) => data == null
            ? const Center(child: Text('Provider profile not found.'))
            : _ProfessionalForm(profile: data),
      ),
    );
  }
}

class _ProfessionalForm extends ConsumerStatefulWidget {
  const _ProfessionalForm({required this.profile});

  final ProviderProfile profile;

  @override
  ConsumerState<_ProfessionalForm> createState() => _ProfessionalFormState();
}

class _ProfessionalFormState extends ConsumerState<_ProfessionalForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _description;
  late final TextEditingController _years;
  late List<String> _skills;
  late List<String> _areas;
  late List<String> _categoryIds;

  @override
  void initState() {
    super.initState();
    // Filled once, so live updates never overwrite what the user is typing.
    final profile = widget.profile;
    _description = TextEditingController(text: profile.description);
    _years = TextEditingController(
      text: profile.experienceYears == 0 ? '' : '${profile.experienceYears}',
    );
    _skills = [...profile.skills];
    _areas = [...profile.serviceAreas];
    _categoryIds = [...profile.categoryIds];
  }

  @override
  void dispose() {
    _description.dispose();
    _years.dispose();
    super.dispose();
  }

  String? _validateDescription(String? value) {
    if ((value ?? '').trim().length > 500) return 'Use 500 characters or fewer';
    return null;
  }

  String? _validateYears(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final years = int.tryParse(text);
    if (years == null || years < 0 || years > 60) {
      return 'Enter a number from 0 to 60';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final saved = await ref
        .read(providerActionsControllerProvider.notifier)
        .saveProfile(
          description: _description.text,
          experienceYears: int.tryParse(_years.text.trim()) ?? 0,
          skills: _skills,
          serviceAreas: _areas,
          categoryIds: _categoryIds,
        );
    if (!saved || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profile saved')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = ref.watch(providerActionsControllerProvider);
    final categories = ref.watch(serviceCategoriesProvider);
    final textEnabled = widget.profile.canEditText && !action.isBusy;
    final structureEnabled = widget.profile.canEditStructure && !action.isBusy;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (!widget.profile.canEditText)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Your profile is under review, so it cannot be edited '
                    'right now.',
                  ),
                ),
              TextFormField(
                controller: _description,
                enabled: textEnabled,
                maxLines: 5,
                maxLength: 500,
                validator: _validateDescription,
                decoration: const InputDecoration(
                  labelText: 'About you and your work',
                  helperText: 'At least 20 characters to submit',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _years,
                enabled: textEnabled,
                keyboardType: TextInputType.number,
                validator: _validateYears,
                decoration: const InputDecoration(
                  labelText: 'Years of experience',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              ChipInputField(
                label: 'Skills (for example: Pipe fitting)',
                items: _skills,
                maxItems: 15,
                enabled: textEnabled,
                onChanged: (items) => setState(() => _skills = items),
              ),
              const SizedBox(height: 16),
              ChipInputField(
                label: 'Service areas (for example: Johar Town)',
                items: _areas,
                maxItems: 10,
                maxLength: 60,
                enabled: textEnabled,
                onChanged: (items) => setState(() => _areas = items),
              ),
              const SizedBox(height: 24),
              Text('Service categories', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                structureEnabled
                    ? 'Choose up to 10.'
                    : 'Categories can only be changed before you submit.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              categories.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) =>
                    const Text('Could not load the service categories.'),
                data: (list) => list.isEmpty
                    ? const Text('No service categories are available yet.')
                    : Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final category in list)
                            FilterChip(
                              label: Text(category.name),
                              selected: _categoryIds.contains(category.id),
                              onSelected: structureEnabled
                                  ? (on) => setState(() {
                                        if (on) {
                                          if (_categoryIds.length < 10) {
                                            _categoryIds = [
                                              ..._categoryIds,
                                              category.id,
                                            ];
                                          }
                                        } else {
                                          _categoryIds = [
                                            for (final id in _categoryIds)
                                              if (id != category.id) id,
                                          ];
                                        }
                                      })
                                  : null,
                            ),
                        ],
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
                onPressed: textEnabled ? _save : null,
                child: const Text('Save profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
