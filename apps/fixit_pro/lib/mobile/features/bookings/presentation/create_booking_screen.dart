import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/discovery/discovery_providers.dart';
import '../../../../core/discovery/provider_listing.dart';
import '../../../../core/profile/photo_picker.dart';
import '../../../../core/profile/profile_providers.dart';
import '../../../../core/provider_profile/provider_providers.dart';
import '../application/booking_controller.dart';

const int _maxPhotos = 4;

/// Called after the booking was created. By default it opens the booking.
typedef BookingCreated = void Function(BuildContext context, String bookingId);

void _openBooking(BuildContext context, String id) =>
    context.go('/customer/bookings/$id');

/// A customer asks one provider for a service.
class CreateBookingScreen extends ConsumerWidget {
  const CreateBookingScreen({
    super.key,
    required this.providerId,
    this.onCreated = _openBooking,
  });

  final String providerId;
  final BookingCreated onCreated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listing = ref.watch(providerListingProvider(providerId));

    return Scaffold(
      appBar: AppBar(title: const Text('Request a service')),
      body: listing.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not load this provider.')),
        data: (data) => data == null
            ? const Center(child: Text('This provider is no longer available.'))
            : _BookingForm(listing: data, onCreated: onCreated),
      ),
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

class _BookingForm extends ConsumerStatefulWidget {
  const _BookingForm({required this.listing, required this.onCreated});

  final ProviderListing listing;
  final BookingCreated onCreated;

  @override
  ConsumerState<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends ConsumerState<_BookingForm> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _address = TextEditingController();
  late String? _categoryId = widget.listing.categoryIds.length == 1
      ? widget.listing.categoryIds.first
      : null;
  DateTime? _date;
  TimeOfDay? _time;
  final List<Uint8List> _photos = [];

  @override
  void dispose() {
    _description.dispose();
    _address.dispose();
    super.dispose();
  }

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _pickDate(FormFieldState<DateTime> field) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? _today.add(const Duration(days: 1)),
      firstDate: _today,
      lastDate: _today.add(const Duration(days: 90)),
    );
    if (picked == null) return;
    setState(() => _date = picked);
    field.didChange(picked);
  }

  Future<void> _pickTime(FormFieldState<TimeOfDay> field) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 10, minute: 0),
    );
    if (picked == null) return;
    setState(() => _time = picked);
    field.didChange(picked);
  }

  String? _validateTime(TimeOfDay? time) {
    if (time == null) return 'Choose a time';
    final minutes = time.hour * 60 + time.minute;
    if (minutes < 8 * 60 || minutes > 20 * 60) {
      return 'Choose a time between 8:00 AM and 8:00 PM';
    }
    final date = _date;
    if (date != null && date == _today) {
      final now = TimeOfDay.now();
      if (minutes <= now.hour * 60 + now.minute) {
        return 'That time has already passed today';
      }
    }
    return null;
  }

  Future<void> _addPhoto() async {
    final source = await showModalBottomSheet<PhotoSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, PhotoSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, PhotoSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final bytes = await ref
        .read(photoPickerProvider)
        .pick(source, maxDimension: 1600);
    if (bytes == null || !mounted) return;
    setState(() => _photos.add(bytes));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final date = _date!;
    final time = _time!;
    final id = await ref.read(bookingActionsControllerProvider.notifier).createBooking(
          providerId: widget.listing.providerId,
          categoryId: _categoryId!,
          description: _description.text,
          address: _address.text,
          preferredDate: '${date.year}-${_two(date.month)}-${_two(date.day)}',
          preferredTime: '${_two(time.hour)}:${_two(time.minute)}',
          images: _photos,
        );
    if (id == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Request sent')),
    );
    widget.onCreated(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = ref.watch(bookingActionsControllerProvider);
    final names = {
      for (final c in ref.watch(serviceCategoriesProvider).value ?? const [])
        c.id: c.name,
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Booking with ${widget.listing.fullName}',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _categoryId,
                decoration: const InputDecoration(
                  labelText: 'Service',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final id in widget.listing.categoryIds)
                    DropdownMenuItem(value: id, child: Text(names[id] ?? id)),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
                validator: (value) => value == null ? 'Choose a service' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Describe the problem',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final length = (value ?? '').trim().length;
                  if (length < 10) return 'Describe the problem (at least 10 characters)';
                  if (length > 1000) return 'Use 1000 characters or fewer';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _address,
                maxLines: 2,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Address',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final length = (value ?? '').trim().length;
                  if (length < 5) return 'Enter your address (at least 5 characters)';
                  if (length > 200) return 'Use 200 characters or fewer';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              FormField<DateTime>(
                validator: (_) => _date == null ? 'Choose a date' : null,
                builder: (field) => _PickerRow(
                  icon: Icons.event,
                  label: _date == null
                      ? 'Choose a date'
                      : '${_date!.year}-${_two(_date!.month)}-${_two(_date!.day)}',
                  errorText: field.errorText,
                  onPressed: () => _pickDate(field),
                ),
              ),
              const SizedBox(height: 8),
              FormField<TimeOfDay>(
                validator: (_) => _validateTime(_time),
                builder: (field) => _PickerRow(
                  icon: Icons.schedule,
                  label: _time == null
                      ? 'Choose a time'
                      : '${_two(_time!.hour)}:${_two(_time!.minute)}',
                  errorText: field.errorText,
                  onPressed: () => _pickTime(field),
                ),
              ),
              const SizedBox(height: 16),
              Text('Photos (optional)', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _photos.length; i++)
                    Stack(
                      key: ValueKey('photo-$i'),
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            _photos[i],
                            width: 80,
                            height: 80,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox(
                              width: 80,
                              height: 80,
                              child: Icon(Icons.image_outlined),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: IconButton.filledTonal(
                            tooltip: 'Remove photo ${i + 1}',
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _photos.removeAt(i)),
                          ),
                        ),
                      ],
                    ),
                  if (_photos.length < _maxPhotos)
                    OutlinedButton.icon(
                      onPressed: action.isBusy ? null : _addPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: const Text('Add photo'),
                    ),
                ],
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
                child: Text(action.isBusy ? 'Sending...' : 'Send request'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.errorText,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon),
          label: Text(label),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 12),
            child: Text(
              errorText!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }
}
