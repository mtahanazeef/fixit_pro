import 'dart:typed_data';

import 'package:fixit_pro/core/profile/photo_picker.dart';
import 'package:fixit_pro/core/profile/profile_repository.dart';
import 'package:fixit_pro/core/profile/user_profile.dart';

/// Replaces Firebase in tests. Records what it was asked to do.
class FakeProfileRepository implements ProfileRepository {
  /// If set, every write throws it.
  Object? error;

  String? savedUid;
  String? savedFullName;
  String? savedPhone;
  Uint8List? uploadedBytes;
  String? removedUid;

  @override
  Stream<UserProfile?> watchProfile(String uid) => const Stream.empty();

  @override
  Future<void> updateDetails({
    required String uid,
    required String fullName,
    required String phone,
  }) async {
    if (error != null) throw error!;
    savedUid = uid;
    savedFullName = fullName;
    savedPhone = phone;
  }

  @override
  Future<void> uploadAvatar({
    required String uid,
    required Uint8List bytes,
  }) async {
    if (error != null) throw error!;
    savedUid = uid;
    uploadedBytes = bytes;
  }

  @override
  Future<void> removeAvatar(String uid) async {
    if (error != null) throw error!;
    removedUid = uid;
  }
}

/// Returns whatever [result] is set to, as if the user picked that photo.
/// Null means the user cancelled.
class FakePhotoPicker implements PhotoPicker {
  Uint8List? result;
  PhotoSource? lastSource;
  double? lastMaxDimension;

  @override
  Future<Uint8List?> pick(PhotoSource source, {double maxDimension = 800}) async {
    lastSource = source;
    lastMaxDimension = maxDimension;
    return result;
  }
}
