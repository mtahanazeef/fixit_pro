import 'package:fixit_pro/core/feedback/complaint.dart';
import 'package:fixit_pro/core/feedback/feedback_repository.dart';
import 'package:fixit_pro/core/feedback/review.dart';

/// Replaces Firebase for reviews and complaints. Records what it was asked.
class FakeFeedbackRepository implements FeedbackRepository {
  /// If set, every action throws it.
  Object? error;

  List<Review> providerReviews = [];
  Review? review;
  Complaint? myComplaint;
  List<Complaint> complaints = [];

  String? lastStatusFilter = 'unset';

  ({String bookingId, int rating, String? comment})? sentReview;
  ({String bookingId, ComplaintReason reason, String description})? sentComplaint;
  ({String id, bool resolved, String note})? resolution;

  @override
  Stream<List<Review>> watchProviderReviews(String providerId) =>
      Stream.value(providerReviews);

  @override
  Stream<Review?> watchReview(String bookingId) => Stream.value(review);

  @override
  Stream<Complaint?> watchMyComplaint(String bookingId, String uid) =>
      Stream.value(myComplaint);

  @override
  Stream<List<Complaint>> watchAllComplaints({String? status}) {
    lastStatusFilter = status;
    return Stream.value([
      for (final c in complaints)
        if (status == null || c.status == status) c,
    ]);
  }

  @override
  Future<void> submitReview(String bookingId, int rating, String? comment) async {
    if (error != null) throw error!;
    sentReview = (bookingId: bookingId, rating: rating, comment: comment);
  }

  @override
  Future<void> fileComplaint(
      String bookingId, ComplaintReason reason, String description) async {
    if (error != null) throw error!;
    sentComplaint = (bookingId: bookingId, reason: reason, description: description);
  }

  @override
  Future<void> resolveComplaint(String complaintId,
      {required bool resolved, required String note}) async {
    if (error != null) throw error!;
    resolution = (id: complaintId, resolved: resolved, note: note);
  }
}
