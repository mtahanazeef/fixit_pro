import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'complaint.dart';
import 'review.dart';

/// Reviews and complaints. Reading is direct; every change goes through a
/// Cloud Function (the rules do not let the app write either collection).
class FeedbackRepository {
  FeedbackRepository(this._db, this._functions);

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  /// The newest reviews of a provider. Sorted here, not in the query, so no
  /// composite index is needed.
  Stream<List<Review>> watchProviderReviews(String providerId) {
    return _db
        .collection('reviews')
        .where('providerId', isEqualTo: providerId)
        .limit(50)
        .snapshots()
        .map((snapshot) {
      final list = [
        for (final doc in snapshot.docs) Review.fromMap(doc.id, doc.data()),
      ];
      list.sort((a, b) => (b.createdAt ?? DateTime.now())
          .compareTo(a.createdAt ?? DateTime.now()));
      return list;
    });
  }

  /// The review of one booking, or null.
  Stream<Review?> watchReview(String bookingId) {
    return _db.collection('reviews').doc(bookingId).snapshots().map(
          (doc) => doc.exists && doc.data() != null
              ? Review.fromMap(doc.id, doc.data()!)
              : null,
        );
  }

  /// The signed-in user's own complaint about a booking, or null. A query is
  /// used (not a direct read) because the rules only allow documents whose
  /// `reporterId` is the caller, and a missing document cannot be checked.
  Stream<Complaint?> watchMyComplaint(String bookingId, String uid) {
    return _db
        .collection('complaints')
        .where('reporterId', isEqualTo: uid)
        .where('bookingId', isEqualTo: bookingId)
        .limit(1)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.isEmpty
              ? null
              : Complaint.fromMap(snapshot.docs.first.id, snapshot.docs.first.data()),
        );
  }

  /// Admin: all complaints, optionally one status. Newest first.
  Stream<List<Complaint>> watchAllComplaints({String? status}) {
    Query<Map<String, dynamic>> query = _db.collection('complaints');
    if (status != null) query = query.where('status', isEqualTo: status);
    return query.limit(200).snapshots().map((snapshot) {
      final list = [
        for (final doc in snapshot.docs) Complaint.fromMap(doc.id, doc.data()),
      ];
      list.sort((a, b) => (b.createdAt ?? DateTime.now())
          .compareTo(a.createdAt ?? DateTime.now()));
      return list;
    });
  }

  Future<void> submitReview(String bookingId, int rating, String? comment) async {
    await _functions.httpsCallable('submit_review').call({
      'bookingId': bookingId,
      'rating': rating,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
    });
  }

  Future<void> fileComplaint(
    String bookingId,
    ComplaintReason reason,
    String description,
  ) async {
    await _functions.httpsCallable('file_complaint').call({
      'bookingId': bookingId,
      'reason': reason.wire,
      'description': description.trim(),
    });
  }

  Future<void> resolveComplaint(
    String complaintId, {
    required bool resolved,
    required String note,
  }) async {
    await _functions.httpsCallable('resolve_complaint').call({
      'complaintId': complaintId,
      'status': resolved ? 'resolved' : 'dismissed',
      'resolution': note.trim(),
    });
  }
}
