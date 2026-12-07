import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/admin/admin_models.dart';
import 'package:fixit_pro/core/admin/admin_repository.dart';
import 'package:fixit_pro/core/auth/auth_repository.dart';
import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/bookings/booking_event.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/models/user_role.dart';
import 'package:fixit_pro/core/provider_profile/provider_profile.dart';
import 'package:fixit_pro/core/provider_profile/verification_status.dart';

/// Replaces Firebase for the admin screens. Records what it was asked to do.
class FakeAdminRepository implements AdminRepository {
  /// If set, every action throws it.
  Object? error;

  AdminCounts counts = const AdminCounts();
  List<AdminUser> users = [];
  List<ProviderSubmission> submissions = [];
  List<AdminCategory> categories = [];
  List<Booking> bookings = [];
  List<BookingEvent> events = [];

  BookingStatus? lastStatusFilter;

  String? reviewedId;
  bool? reviewApprove;
  String? reviewReason;

  String? activeUid;
  bool? activeValue;

  Map<String, Object?>? savedCategory;

  @override
  Future<AdminCounts> loadCounts() async => counts;

  @override
  Stream<List<AdminUser>> watchUsers() => Stream.value(users);

  @override
  Stream<List<ProviderSubmission>> watchSubmissions() => Stream.value(submissions);

  @override
  Stream<ProviderSubmission?> watchSubmission(String providerId) => Stream.value(
        [...submissions].where((s) => s.profile.providerId == providerId).firstOrNull,
      );

  @override
  Stream<List<AdminCategory>> watchCategories() => Stream.value(categories);

  @override
  Stream<List<Booking>> watchBookings({BookingStatus? status}) {
    lastStatusFilter = status;
    return Stream.value([
      for (final b in bookings)
        if (status == null || b.status == status) b,
    ]);
  }

  @override
  Stream<Booking?> watchBooking(String id) =>
      Stream.value(bookings.where((b) => b.bookingId == id).firstOrNull);

  @override
  Stream<List<BookingEvent>> watchBookingEvents(String id) => Stream.value(events);

  @override
  Future<String> documentUrl(String path) async => 'https://example.com/$path';

  @override
  Future<void> reviewProvider(String providerId,
      {required bool approve, String? reason}) async {
    if (error != null) throw error!;
    reviewedId = providerId;
    reviewApprove = approve;
    reviewReason = reason;
  }

  @override
  Future<void> setUserActive(String uid, {required bool active}) async {
    if (error != null) throw error!;
    activeUid = uid;
    activeValue = active;
  }

  @override
  Future<void> saveCategory({
    required String id,
    required String name,
    required int sortOrder,
    required bool isActive,
    required bool isNew,
  }) async {
    if (error != null) throw error!;
    savedCategory = {
      'id': id,
      'name': name,
      'sortOrder': sortOrder,
      'isActive': isActive,
      'isNew': isNew,
    };
  }
}

/// Only what the admin login uses.
class FakeAuthRepository extends Fake implements AuthRepository {
  Object? signInError;
  String? signedInEmail;
  int signOutCount = 0;

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (signInError != null) throw signInError!;
    signedInEmail = email.trim();
  }

  @override
  Future<void> signOut() async => signOutCount++;
}

const sara = AdminUser(
  uid: 'p1',
  fullName: 'Sara Ahmed',
  email: 'sara@example.com',
  phone: '03001234567',
  role: UserRole.provider,
);
const ali = AdminUser(
  uid: 'c1',
  fullName: 'Ali Khan',
  email: 'ali@example.com',
  phone: '03111234567',
  role: UserRole.customer,
);
const suspended = AdminUser(
  uid: 'c2',
  fullName: 'Zain Blocked',
  email: 'zain@example.com',
  phone: '03221234567',
  role: UserRole.customer,
  isActive: false,
);
const root = AdminUser(
  uid: 'a1',
  fullName: 'FixIt Admin',
  email: 'admin@fixit.test',
  phone: '03000000000',
  role: UserRole.admin,
);

ProviderSubmission submission({
  VerificationStatus status = VerificationStatus.submitted,
  AdminUser user = sara,
}) {
  return ProviderSubmission(
    user: user,
    profile: ProviderProfile(
      providerId: user.uid,
      description: 'Ten years fixing leaks and pipes.',
      experienceYears: 10,
      skills: const ['Leak repair', 'Pipe fitting'],
      serviceAreas: const ['Johar Town'],
      categoryIds: const ['plumbing'],
      verificationDocuments: [
        'verification_documents/${user.uid}/cnic_front.jpg',
        'verification_documents/${user.uid}/cnic_back.jpg',
      ],
      status: status,
    ),
  );
}

Booking booking(String id, BookingStatus status, {int? price}) => Booking(
      bookingId: id,
      customerId: 'c1',
      customerName: 'Ali Khan',
      providerId: 'p1',
      providerName: 'Sara Ahmed',
      categoryName: 'Plumbing',
      description: 'The kitchen sink is leaking badly.',
      address: 'House 5, Johar Town, Lahore',
      preferredDate: '2026-12-03',
      preferredTime: '13:30',
      status: status,
      quotedPrice: price,
    );
