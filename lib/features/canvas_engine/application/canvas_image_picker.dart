import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';

/// Representation of an image selected by the user.
class SelectedImageData {
  final String name;
  final Uint8List bytes;

  const SelectedImageData({
    required this.name,
    required this.bytes,
  });
}

/// Platform-resilient image picker service.
///
/// Uses [ImagePicker] which reliably handles mobile web (iOS Safari & Chrome)
/// where file-input focus events, detached DOM elements, and HEIC transcoding
/// break conventional file-picker libraries.
class CanvasImagePicker {
  final ImagePicker _picker;

  CanvasImagePicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  /// Prompts the user to pick an image from the photo gallery / local files.
  ///
  /// Returns `null` if the user cancels the selection dialog.
  Future<SelectedImageData?> pickImage() async {
    final XFile? file = await _picker.pickImage(
      source: ImageSource.gallery,
    );

    if (file == null) {
      return null;
    }

    final Uint8List bytes = await file.readAsBytes();
    final String resolvedName = file.name.isNotEmpty
        ? file.name
        : (file.path.isNotEmpty ? file.path.split('/').last : 'image.png');
    return SelectedImageData(
      name: resolvedName,
      bytes: bytes,
    );
  }
}
