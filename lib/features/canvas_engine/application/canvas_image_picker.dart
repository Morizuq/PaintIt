import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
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

/// Platform-resilient raster image picker service.
///
/// Restricts file selection to supported raster extensions (PNG, JPG, WEBP, BMP, GIF)
/// to prevent users from accidentally selecting vector files (like .svg) or unsupported formats.
class CanvasImagePicker {
  final ImagePicker? picker;

  const CanvasImagePicker({this.picker});

  static const List<String> supportedExtensions = [
    'png',
    'jpg',
    'jpeg',
    'webp',
    'bmp',
    'gif',
  ];

  /// Prompts the user to pick an image from local files with extension filtering.
  ///
  /// Returns `null` if the user cancels the selection dialog.
  Future<SelectedImageData?> pickImage() async {
    // 1. If an explicit ImagePicker instance was injected (e.g. for unit/widget tests), use it
    if (picker != null) {
      final XFile? file = await picker!.pickImage(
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

    // 2. Default to FilePicker with strict allowedExtensions filter
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: supportedExtensions,
      );

      if (files.isEmpty) {
        return null;
      }

      final PlatformFile file = files.first;
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        return null;
      }

      final String resolvedName =
          file.name.isNotEmpty ? file.name : 'image.png';
      return SelectedImageData(
        name: resolvedName,
        bytes: bytes,
      );
    } catch (_) {
      // 3. Fallback to ImagePicker if FilePicker is restricted on the current host
      final XFile? file = await ImagePicker().pickImage(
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
}
