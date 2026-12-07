import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../firebase/firebase_bootstrap.dart';
import 'quotation.dart';
import 'quotation_repository.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final quotationRepositoryProvider = Provider<QuotationRepository>((ref) {
  return QuotationRepository(
    FirebaseFirestore.instance,
    FirebaseBootstrap.functions,
  );
});

/// One quotation, live.
final quotationProvider =
    StreamProvider.autoDispose.family<Quotation?, String>((ref, id) {
  return ref.watch(quotationRepositoryProvider).watchQuotation(id);
});
