import '../models/user_role.dart';

/// A user's profile, read from the `users/{uid}` Firestore document.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.phone,
    this.role,
    this.profileImage,
    this.isActive = true,
  });

  final String uid;
  final String fullName;
  final String email;
  final String phone;
  final UserRole? role;

  /// Download URL of the profile photo, or null if there is none.
  final String? profileImage;
  final bool isActive;

  /// Tolerant of missing or wrongly-typed fields, so one bad document can
  /// never crash the screen.
  factory UserProfile.fromMap(Map<String, dynamic> data) {
    String text(String key) {
      final value = data[key];
      return value is String ? value : '';
    }

    final image = data['profileImage'];
    return UserProfile(
      uid: text('uid'),
      fullName: text('fullName'),
      email: text('email'),
      phone: text('phone'),
      role: UserRole.tryParse(data['role']),
      profileImage: image is String && image.isNotEmpty ? image : null,
      isActive: data['isActive'] is bool ? data['isActive'] as bool : true,
    );
  }

  /// Up to two capital letters, for the avatar when there is no photo.
  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts[1][0] : '';
    return (first + second).toUpperCase();
  }
}
