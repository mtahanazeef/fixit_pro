/// Cleans a name the same way the backend does: trimmed, single spaces.
String normalizeName(String value) {
  return value.trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// Removes spaces and dashes so every phone number is stored the same way.
/// The Firestore rules only accept `+` followed by digits, or digits alone.
String normalizePhone(String value) {
  return value.replaceAll(RegExp(r'[\s-]'), '');
}
