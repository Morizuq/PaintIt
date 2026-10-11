import 'dart:convert';
import 'dart:typed_data';

/// The recognized format category of an uploaded or dropped file.
enum ImageFormatKind { validRaster, svg, avif, heic, unsupported, empty }

/// Structured validation result providing human-readable explanations and guidance.
class ImageValidationResult {
  final bool isValid;
  final ImageFormatKind kind;
  final String? errorMessage;
  final String? actionableHint;

  const ImageValidationResult({
    required this.isValid,
    required this.kind,
    this.errorMessage,
    this.actionableHint,
  });

  bool get isSvg => kind == ImageFormatKind.svg;
  bool get isAvif => kind == ImageFormatKind.avif;
  bool get isHeic => kind == ImageFormatKind.heic;

  static const ImageValidationResult valid = ImageValidationResult(
    isValid: true,
    kind: ImageFormatKind.validRaster,
  );
}

/// Service that validates file headers (magic bytes) and file extensions
/// before passing data to Flutter's raster image decoder.
class ImageFormatValidator {
  const ImageFormatValidator._();

  static const List<String> supportedRasterExtensions = [
    'png',
    'jpg',
    'jpeg',
    'webp',
    'bmp',
    'gif',
  ];

  /// Inspects [bytes] and [fileName] to verify compatibility with raster image decoding.
  static ImageValidationResult validate(Uint8List bytes, {String? fileName}) {
    if (bytes.isEmpty) {
      return const ImageValidationResult(
        isValid: false,
        kind: ImageFormatKind.empty,
        errorMessage: 'The selected file is empty (0 bytes).',
        actionableHint:
            'Please choose a valid PNG, JPG, WEBP, or BMP image file.',
      );
    }

    final String ext = (fileName != null && fileName.contains('.'))
        ? fileName.split('.').last.toLowerCase().trim()
        : '';

    // 1. Check for SVG (Vector XML document)
    if (ext == 'svg' || _isSvgHeader(bytes)) {
      return const ImageValidationResult(
        isValid: false,
        kind: ImageFormatKind.svg,
        errorMessage: 'This file is an SVG vector graphic, not a raster image.',
        actionableHint:
            'SVG files are already scalable vector paths. You can import SVGs directly to your canvas without raster tracing.',
      );
    }

    // 2. Check for AVIF (AV1 Image File Format)
    if (ext == 'avif' || _isAvifHeader(bytes)) {
      return const ImageValidationResult(
        isValid: false,
        kind: ImageFormatKind.avif,
        errorMessage:
            'AVIF image format is not supported by the browser image decoder.',
        actionableHint:
            'Please convert or export this image as PNG, JPG, or WEBP before uploading.',
      );
    }

    // 3. Check for HEIC / HEIF (High Efficiency Image Container)
    if (ext == 'heic' || ext == 'heif' || _isHeicHeader(bytes)) {
      return const ImageValidationResult(
        isValid: false,
        kind: ImageFormatKind.heic,
        errorMessage: 'HEIC image format is not supported in the web browser.',
        actionableHint:
            'Please convert this image to PNG or JPG before uploading.',
      );
    }

    // 4. Validate known supported raster magic bytes
    if (_isSupportedRasterHeader(bytes)) {
      return ImageValidationResult.valid;
    }

    // 5. If header doesn't match standard magic bytes, check if extension is supported
    if (supportedRasterExtensions.contains(ext)) {
      // Extension is valid (e.g. BMP without standard header or progressive JPEG), allow decoder attempt
      return ImageValidationResult.valid;
    }

    // 6. Unknown / unsupported format
    final String formatDisplay = ext.isNotEmpty ? '.$ext' : 'this';
    return ImageValidationResult(
      isValid: false,
      kind: ImageFormatKind.unsupported,
      errorMessage: 'Unsupported image format ($formatDisplay).',
      actionableHint:
          'Please upload a supported raster image: PNG, JPG, WEBP, or BMP.',
    );
  }

  /// Checks if [bytes] begin with SVG XML headers (`<svg`, `<?xml`, etc.)
  static bool _isSvgHeader(Uint8List bytes) {
    if (bytes.length < 4) return false;

    // Check direct '<svg' (0x3C, 0x73, 0x76, 0x67)
    if (bytes[0] == 0x3C &&
        bytes[1] == 0x73 &&
        bytes[2] == 0x76 &&
        bytes[3] == 0x67) {
      return true;
    }

    // Check XML prolog '<?xml' (0x3C, 0x3F, 0x78, 0x6D, 0x6C)
    if (bytes.length >= 5 &&
        bytes[0] == 0x3C &&
        bytes[1] == 0x3F &&
        bytes[2] == 0x78 &&
        bytes[3] == 0x6D &&
        bytes[4] == 0x6C) {
      // Probe first 512 bytes for '<svg'
      final int searchLen = bytes.length < 512 ? bytes.length : 512;
      final String preview = utf8
          .decode(bytes.sublist(0, searchLen), allowMalformed: true)
          .toLowerCase();
      return preview.contains('<svg');
    }

    // Search leading whitespace-tolerant '<svg' within first 256 bytes
    final int searchLen = bytes.length < 256 ? bytes.length : 256;
    for (int i = 0; i < searchLen - 4; i++) {
      if (bytes[i] == 0x3C &&
          bytes[i + 1] == 0x73 &&
          bytes[i + 2] == 0x76 &&
          bytes[i + 3] == 0x67) {
        return true;
      }
    }

    return false;
  }

  /// Checks if [bytes] match AVIF container signatures (ftypavif, ftypavis).
  static bool _isAvifHeader(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // Bytes 4-7: 'ftyp' (0x66, 0x74, 0x79, 0x70)
    if (bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      // Bytes 8-11: 'avif' (0x61, 0x76, 0x69, 0x66) or 'avis' (0x61, 0x76, 0x69, 0x73)
      if (bytes[8] == 0x61 &&
          bytes[9] == 0x76 &&
          bytes[10] == 0x69 &&
          (bytes[11] == 0x66 || bytes[11] == 0x73)) {
        return true;
      }
    }
    return false;
  }

  /// Checks if [bytes] match HEIC / HEIF container signatures (ftypheic, ftypmif1).
  static bool _isHeicHeader(Uint8List bytes) {
    if (bytes.length < 12) return false;
    if (bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      // 'heic', 'heix', 'mif1', 'msf1'
      final String brand = String.fromCharCodes(
        bytes.sublist(8, 12),
      ).toLowerCase();
      return brand == 'heic' ||
          brand == 'heix' ||
          brand == 'mif1' ||
          brand == 'msf1';
    }
    return false;
  }

  /// Checks if [bytes] match known supported raster formats (PNG, JPEG, WEBP, BMP, GIF).
  static bool _isSupportedRasterHeader(Uint8List bytes) {
    if (bytes.length < 4) return false;

    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }

    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return true;
    }

    // WEBP: 'RIFF' .... 'WEBP'
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }

    // BMP: 'BM' (0x42, 0x4D)
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return true;
    }

    // GIF: 'GIF8'
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }

    return false;
  }
}
