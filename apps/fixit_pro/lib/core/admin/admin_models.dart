import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/user_role.dart';
import '../provider_profile/provider_profile.dart';

/// A row of the users list, from `users/{uid}`.
class AdminUser {
  const AdminUser({
    required this.uid,
    required this.fullName,
    this.email = '',
    this.phone = '',
    this.role,
    this.isActive = true,
    this.createdAt,
  });

  final String uid;
  final String fullName;
  final String email;
  final String phone;

  /// Null for a document with a missing or unknown role.
  final UserRole? role;

  /// Only an explicit `false` counts as suspended.
  final bool isActive;
  final DateTime? createdAt;

  /// Tolerant of missing or wrongly typed fields.
  factory AdminUser.fromMap(String id, Map<String, dynamic> data) {
    String text(String key) {
      final value = data[key];
      return value is String ? value : '';
    }

    final created = data['createdAt'];
    return AdminUser(
      uid: id,
      fullName: text('fullName').isEmpty ? '(no name)' : text('fullName'),
      email: text('email'),
      phone: text('phone'),
      role: UserRole.tryParse(data['role']),
      isActive: data['isActive'] != false,
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }

  bool get isAdmin => role == UserRole.admin;
}

/// A provider waiting for review: the profile plus who they are.
class ProviderSubmission {
  const ProviderSubmission({required this.profile, required this.user});

  final ProviderProfile profile;
  final AdminUser? user;

  String get name => user?.fullName ?? '(unknown user)';
}

/// A category as the admin sees it, including inactive ones.
class AdminCategory {
  const AdminCategory({
    required this.id,
    required this.name,
    this.sortOrder = 0,
    this.isActive = true,
  });

  final String id;
  final String name;
  final int sortOrder;
  final bool isActive;

  factory AdminCategory.fromMap(String id, Map<String, dynamic> data) {
    final name = data['name'];
    final order = data['sortOrder'];
    return AdminCategory(
      id: id,
      name: name is String && name.isNotEmpty ? name : id,
      sortOrder: order is num ? order.toInt() : 0,
      isActive: data['isActive'] != false,
    );
  }
}

/// The numbers on the overview page.
class AdminCounts {
  const AdminCounts({
    this.customers = 0,
    this.providers = 0,
    this.pendingReviews = 0,
    this.bookings = 0,
    this.activeBookings = 0,
    this.completedBookings = 0,
  });

  final int customers;
  final int providers;
  final int pendingReviews;
  final int bookings;

  /// Accepted, quotation sent, confirmed or in progress.
  final int activeBookings;
  final int completedBookings;
}
