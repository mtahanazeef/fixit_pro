/// Form validators. They mirror the rules in the backend
/// (functions/src/validation.ts); the backend is the one that enforces them.
abstract final class Validators {
  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static final RegExp _phone = RegExp(r'^\+?\d{10,15}$');

  static String? fullName(String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return 'Enter your full name';
    if (name.length < 2 || name.length > 60) {
      return 'Name must be 2 to 60 characters';
    }
    return null;
  }

  static String? email(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Enter your email';
    if (!_email.hasMatch(email)) return 'Enter a valid email';
    return null;
  }

  static String? phone(String? value) {
    final phone = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (phone.isEmpty) return 'Enter your phone number';
    if (!_phone.hasMatch(phone)) return 'Enter a valid phone number';
    return null;
  }

  /// Rules for choosing a password (registration).
  static String? newPassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Enter a password';
    if (password.length < 8 ||
        !RegExp(r'[A-Za-z]').hasMatch(password) ||
        !RegExp(r'\d').hasMatch(password)) {
      return 'Use 8+ characters with a letter and a number';
    }
    return null;
  }

  /// Sign-in only checks that something was typed.
  static String? requiredPassword(String? value) {
    if ((value ?? '').isEmpty) return 'Enter your password';
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() original) {
    return (value) {
      if ((value ?? '').isEmpty) return 'Confirm your password';
      if (value != original()) return 'Passwords do not match';
      return null;
    };
  }
}
