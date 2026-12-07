import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

enum PhotoSource { camera, gallery }

/// Lets the user choose a photo. It is an interface so tests can replace
/// the real camera and gallery with a fake.
abstract class PhotoPicker {
  /// Returns the image bytes, or null if the user cancelled.
  /// [maxDimension] is the longest side in pixels. Avatars are small;
  /// ID documents need to stay readable, so they ask for more.
  Future<Uint8List?> pick(PhotoSource source, {double maxDimension = 800});
}

class ImagePickerPhotoPicker implements PhotoPicker {
  ImagePickerPhotoPicker([ImagePicker? picker])
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pick(
    PhotoSource source, {
    double maxDimension = 800,
  }) async {
    final file = await _picker.pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // Shrink big photos before upload: faster, cheaper, and under the
      // size limits enforced by the Storage rules.
      maxWidth: maxDimension,
      maxHeight: maxDimension,
      imageQuality: 80,
    );
    return file?.readAsBytes();
  }
}
