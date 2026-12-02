import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../firebase/firebase_bootstrap.dart';
import 'auth_repository.dart';
import 'auth_session.dart';

/// Created lazily, so nothing touches Firebase until it is first used.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(FirebaseAuth.instance, FirebaseBootstrap.functions);
});

/// The current [AuthSession]. Tests replace this with a fake stream.
final sessionProvider = StreamProvider<AuthSession>((ref) {
  return ref.watch(authRepositoryProvider).sessions();
});
