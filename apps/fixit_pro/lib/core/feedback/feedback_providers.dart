import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../firebase/firebase_bootstrap.dart';
import 'complaint.dart';
import 'feedback_repository.dart';
import 'review.dart';

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  return FeedbackRepository(FirebaseFirestore.instance, FirebaseBootstrap.functions);
});

final providerReviewsProvider =
    StreamProvider.autoDispose.family<List<Review>, String>((ref, providerId) {
  return ref.watch(feedbackRepositoryProvider).watchProviderReviews(providerId);
});

final bookingReviewProvider =
    StreamProvider.autoDispose.family<Review?, String>((ref, bookingId) {
  return ref.watch(feedbackRepositoryProvider).watchReview(bookingId);
});

final myComplaintProvider =
    StreamProvider.autoDispose.family<Complaint?, String>((ref, bookingId) {
  final uid = ref.watch(sessionProvider.select((s) => s.value?.uid));
  if (uid == null) return const Stream.empty();
  return ref.watch(feedbackRepositoryProvider).watchMyComplaint(bookingId, uid);
});

/// Admin: complaints, for one status or (null) all of them.
final adminComplaintsProvider =
    StreamProvider.autoDispose.family<List<Complaint>, String?>((ref, status) {
  return ref.watch(feedbackRepositoryProvider).watchAllComplaints(status: status);
});
