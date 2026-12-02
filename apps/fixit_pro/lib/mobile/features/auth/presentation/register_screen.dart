import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/validators.dart';
import '../../../../core/models/user_role.dart';
import '../application/auth_form_controller.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/password_field.dart';

/// Registration for customers and providers. The [role] only chooses which
/// form is shown; the backend decides what the account is allowed to be.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, required this.role});

  final UserRole role;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool get _isProvider => widget.role == UserRole.provider;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    // On success the router moves the user to the verify-email screen.
    await ref.read(authFormControllerProvider.notifier).register(
          fullName: _name.text,
          phone: _phone.text,
          email: _email.text,
          password: _password.text,
          role: widget.role,
        );
  }

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(authFormControllerProvider);

    return AuthScaffold(
      title: _isProvider ? 'Join as a provider' : 'Create your account',
      subtitle: _isProvider
          ? 'Offer your skills to customers across the city.'
          : 'Book trusted home service professionals.',
      children: [
        if (_isProvider) ...[
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'New provider accounts are reviewed by FixIt Pro. '
                'You can accept jobs once your profile is approved.',
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                validator: Validators.fullName,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phone,
                validator: Validators.phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: '0300 1234567',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                validator: Validators.email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                validator: Validators.newPassword,
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _confirm,
                label: 'Confirm password',
                validator: Validators.confirmPassword(() => _password.text),
                textInputAction: TextInputAction.done,
                onSubmitted: _submit,
              ),
              const SizedBox(height: 24),
              AuthErrorText(form.errorMessage),
              AuthSubmitButton(
                label: 'Create account',
                isLoading: form.isLoading,
                onPressed: _submit,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => context.go('/login'),
          child: const Text('Already have an account? Log in'),
        ),
        TextButton(
          onPressed: () => context.go(
            _isProvider ? '/register/customer' : '/register/provider',
          ),
          child: Text(
            _isProvider
                ? 'Sign up as a customer instead'
                : 'Sign up as a service provider instead',
          ),
        ),
      ],
    );
  }
}
