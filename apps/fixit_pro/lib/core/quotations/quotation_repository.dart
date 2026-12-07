import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'quotation.dart';

/// Reads quotations and asks the backend to create or answer them. The app
/// never writes a quotation itself: the rules forbid it.
class QuotationRepository {
  QuotationRepository(this._db, this._functions);

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  Stream<Quotation?> watchQuotation(String quotationId) {
    return _db.collection('quotations').doc(quotationId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : Quotation.fromMap(doc.id, data);
    });
  }

  Future<void> submitQuotation({
    required String bookingId,
    required int estimatedPrice,
    required String description,
  }) async {
    await _functions.httpsCallable('submit_quotation').call({
      'bookingId': bookingId,
      'estimatedPrice': estimatedPrice,
      'description': description,
    });
  }

  Future<void> respondToQuotation(
    String quotationId, {
    required bool accept,
    String? reason,
  }) async {
    await _functions.httpsCallable('respond_to_quotation').call({
      'quotationId': quotationId,
      'decision': accept ? 'accept' : 'reject',
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
  }
}
