import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../bookings/booking.dart';
import '../bookings/booking_event.dart';
import '../bookings/booking_status.dart';
import '../provider_profile/provider_profile.dart';
import 'admin_models.dart';

/// Everything the admin dashboard reads and does.
///
/// Reading is direct (the rules let admins read). Every change goes through
/// a Cloud Function, because the rules do not let any client write.
class AdminRepository {
  AdminRepository(this._db, this._storage, this._functions);

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;

  // ------------------------------------------------------------ reading ----

  Future<AdminCounts> loadCounts() async {
    Future<int> count(Query<Map<String, dynamic>> query) async =>
        (await query.count().get()).count ?? 0;

    final users = _db.collection('users');
    final bookings = _db.collection('bookings');
    final results = await Future.wait([
      count(users.where('role', isEqualTo: 'customer')),
      count(users.where('role', isEqualTo: 'provider')),
      count(_db
          .collection('providers')
          .where('verificationStatus', isEqualTo: 'submitted')),
      count(bookings),
      count(bookings.where('status', whereIn: [
        BookingStatus.accepted.wireName,
        BookingStatus.quotationSent.wireName,
        BookingStatus.confirmed.wireName,
        BookingStatus.inProgress.wireName,
      ])),
      count(bookings.where('status', isEqualTo: BookingStatus.completed.wireName)),
    ]);
    return AdminCounts(
      customers: results[0],
      providers: results[1],
      pendingReviews: results[2],
      bookings: results[3],
      activeBookings: results[4],
      completedBookings: results[5],
    );
  }

  /// The newest 200 users.
  Stream<List<AdminUser>> watchUsers() {
    return _db
        .collection('users')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((s) => [for (final d in s.docs) AdminUser.fromMap(d.id, d.data())]);
  }

  Future<AdminUser?> _user(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    final data = doc.data();
    return data == null ? null : AdminUser.fromMap(doc.id, data);
  }

  /// Providers waiting for review, with their names.
  Stream<List<ProviderSubmission>> watchSubmissions() {
    return _db
        .collection('providers')
        .where('verificationStatus', isEqualTo: 'submitted')
        .snapshots()
        .asyncMap((snapshot) => Future.wait([
              for (final doc in snapshot.docs)
                _user(doc.id).then(
                  (user) => ProviderSubmission(
                    profile: ProviderProfile.fromMap(doc.id, doc.data()),
                    user: user,
                  ),
                ),
            ]));
  }

  /// One provider, whatever their status (to review or to look at).
  Stream<ProviderSubmission?> watchSubmission(String providerId) {
    return _db.collection('providers').doc(providerId).snapshots().asyncMap(
      (doc) async {
        final data = doc.data();
        if (data == null) return null;
        return ProviderSubmission(
          profile: ProviderProfile.fromMap(doc.id, data),
          user: await _user(doc.id),
        );
      },
    );
  }

  Stream<List<AdminCategory>> watchCategories() {
    return _db.collection('categories').orderBy('sortOrder').snapshots().map(
          (s) => [
            for (final d in s.docs) AdminCategory.fromMap(d.id, d.data()),
          ],
        );
  }

  /// The newest 100 bookings. With a status filter the list is sorted here,
  /// so no extra Firestore index is needed.
  Stream<List<Booking>> watchBookings({BookingStatus? status}) {
    final base = _db.collection('bookings');
    final query = status == null
        ? base.orderBy('createdAt', descending: true).limit(100)
        : base.where('status', isEqualTo: status.wireName).limit(100);
    return query.snapshots().map((s) {
      final list = [for (final d in s.docs) Booking.fromMap(d.id, d.data())];
      return status == null ? list : sortNewestFirst(list);
    });
  }

  Stream<Booking?> watchBooking(String id) {
    return _db.collection('bookings').doc(id).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : Booking.fromMap(doc.id, data);
    });
  }

  Stream<List<BookingEvent>> watchBookingEvents(String id) {
    return _db
        .collection('bookings')
        .doc(id)
        .collection('events')
        .snapshots()
        .map((s) => sortOldestFirst([
              for (final d in s.docs) BookingEvent.fromMap(d.id, d.data()),
            ]));
  }

  /// A link to a verification document (the storage rules let admins read).
  Future<String> documentUrl(String path) => _storage.ref(path).getDownloadURL();

  // ------------------------------------------------------------ actions ----

  Future<void> reviewProvider(
    String providerId, {
    required bool approve,
    String? reason,
  }) async {
    await _functions.httpsCallable('review_provider').call({
      'providerId': providerId,
      'decision': approve ? 'approve' : 'reject',
      if (!approve) 'reason': reason,
    });
  }

  Future<void> setUserActive(String uid, {required bool active}) async {
    await _functions
        .httpsCallable('set_user_active')
        .call({'uid': uid, 'isActive': active});
  }

  Future<void> saveCategory({
    required String id,
    required String name,
    required int sortOrder,
    required bool isActive,
    required bool isNew,
  }) async {
    await _functions.httpsCallable('save_category').call({
      'categoryId': id,
      'name': name,
      'sortOrder': sortOrder,
      'isActive': isActive,
      'isNew': isNew,
    });
  }
}
