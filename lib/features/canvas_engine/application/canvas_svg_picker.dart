import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

/// Representation of an SVG file selected by the user.
class SelectedSvgData {
  final String fileName;
  final String content;

  const SelectedSvgData({
    required this.fileName,
    required this.content,
  });
}

/// Platform-agnostic file picker service for vector SVG documents.
class CanvasSvgPicker {
  const CanvasSvgPicker();

  /// Prompts the user to pick an `.svg` file from their local computer or device.
  ///
  /// Returns `null` if the user cancels the picker or the file is unreadable.
  Future<SelectedSvgData?> pickSvgFile() async {
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['svg'],
      );

      if (files.isEmpty) {
        return null;
      }

      final PlatformFile file = files.first;
      final Uint8List bytes = await file.readAsBytes();

      if (bytes.isEmpty) {
        return null;
      }

      final String content = utf8.decode(bytes);
      return SelectedSvgData(
        fileName: file.name,
        content: content,
      );
    } catch (_) {
      return null;
    }
  }
}
