import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

/// Platform-agnostic file saving service that leverages [FilePicker] to trigger
/// native file save dialogs on desktop/mobile and browser downloads on Flutter web.
class CanvasFileSaver {
  const CanvasFileSaver._();

  /// Saves a UTF-8 text file (such as `.dart` or `.svg`).
  static Future<bool> saveTextFile({
    required String fileName,
    required String content,
    String? dialogTitle,
  }) async {
    final Uint8List bytes = Uint8List.fromList(utf8.encode(content));
    return saveBinaryFile(
      fileName: fileName,
      bytes: bytes,
      dialogTitle: dialogTitle,
    );
  }

  /// Saves binary bytes (such as `.png`).
  static Future<bool> saveBinaryFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
  }) async {
    final String? extension = fileName.contains('.')
        ? fileName.split('.').last
        : null;

    final Uri? destination = await FilePicker.saveFile(
      dialogTitle: dialogTitle ?? 'Save File',
      fileName: fileName,
      type: extension != null ? FileType.custom : FileType.any,
      allowedExtensions: extension != null ? [extension] : null,
      bytes: bytes,
    );

    return destination != null;
  }
}
