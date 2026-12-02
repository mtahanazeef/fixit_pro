/// The three roles on the platform.
///
/// The role lives in the Firebase Auth custom claim `role`, which only the
/// backend can set. The app reads it; it never writes it.
enum UserRole {
  customer,
  provider,
  admin;

  /// Parses a claim value. Returns null for anything unknown, so a missing
  /// or tampered value can never be treated as a valid role.
  static UserRole? tryParse(Object? value) {
    if (value is! String) return null;
    for (final role in UserRole.values) {
      if (role.name == value) return role;
    }
    return null;
  }

  String get label => switch (this) {
        UserRole.customer => 'Customer',
        UserRole.provider => 'Service Provider',
        UserRole.admin => 'Administrator',
      };
}
