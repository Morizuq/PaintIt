import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/canvas_image_picker.dart';
import 'package:paintit/features/canvas_engine/application/image_format_validator.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/image_upload_modal.dart';

class MockTestPicker extends ImagePicker {
  XFile? fileToReturn;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    return fileToReturn;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ImageFormatValidator', () {
    test('detects empty byte array', () {
      final result = ImageFormatValidator.validate(Uint8List(0), fileName: 'empty.png');
      expect(result.isValid, isFalse);
      expect(result.kind, equals(ImageFormatKind.empty));
      expect(result.errorMessage, contains('empty'));
    });

    test('detects SVG from file extension', () {
      final result = ImageFormatValidator.validate(
        Uint8List.fromList([1, 2, 3]),
        fileName: 'icon.svg',
      );
      expect(result.isValid, isFalse);
      expect(result.kind, equals(ImageFormatKind.svg));
      expect(result.isSvg, isTrue);
      expect(result.errorMessage, contains('SVG vector graphic'));
      expect(result.actionableHint, contains('without raster tracing'));
    });

    test('detects SVG from direct <svg magic bytes', () {
      final svgBytes = Uint8List.fromList(utf8.encode('<svg width="100" height="100"></svg>'));
      final result = ImageFormatValidator.validate(svgBytes);
      expect(result.isValid, isFalse);
      expect(result.kind, equals(ImageFormatKind.svg));
      expect(result.isSvg, isTrue);
    });

    test('detects SVG from XML prolog with <svg>', () {
      final xmlBytes = Uint8List.fromList(
        utf8.encode('<?xml version="1.0"?>\n<svg xmlns="http://www.w3.org/2000/svg"></svg>'),
      );
      final result = ImageFormatValidator.validate(xmlBytes);
      expect(result.isValid, isFalse);
      expect(result.kind, equals(ImageFormatKind.svg));
    });

    test('detects AVIF from magic bytes and extension', () {
      // ISO BMFF with ftypavif: [0, 0, 0, 28, 'f', 't', 'y', 'p', 'a', 'v', 'i', 'f']
      final avifBytes = Uint8List.fromList([
        0x00, 0x00, 0x00, 0x1C,
        0x66, 0x74, 0x79, 0x70, // ftyp
        0x61, 0x76, 0x69, 0x66, // avif
      ]);
      final result1 = ImageFormatValidator.validate(avifBytes);
      expect(result1.isValid, isFalse);
      expect(result1.kind, equals(ImageFormatKind.avif));
      expect(result1.isAvif, isTrue);
      expect(result1.errorMessage, contains('AVIF'));

      final result2 = ImageFormatValidator.validate(
        Uint8List.fromList([1, 2, 3, 4, 5]),
        fileName: 'photo.avif',
      );
      expect(result2.isValid, isFalse);
      expect(result2.kind, equals(ImageFormatKind.avif));
    });

    test('detects HEIC from magic bytes and extension', () {
      // ISO BMFF with ftypheic: [0, 0, 0, 28, 'f', 't', 'y', 'p', 'h', 'e', 'i', 'c']
      final heicBytes = Uint8List.fromList([
        0x00, 0x00, 0x00, 0x1C,
        0x66, 0x74, 0x79, 0x70, // ftyp
        0x68, 0x65, 0x69, 0x63, // heic
      ]);
      final result1 = ImageFormatValidator.validate(heicBytes);
      expect(result1.isValid, isFalse);
      expect(result1.kind, equals(ImageFormatKind.heic));
      expect(result1.isHeic, isTrue);
      expect(result1.errorMessage, contains('HEIC'));

      final result2 = ImageFormatValidator.validate(
        Uint8List.fromList([1, 2, 3]),
        fileName: 'photo.heic',
      );
      expect(result2.isValid, isFalse);
      expect(result2.kind, equals(ImageFormatKind.heic));
    });

    test('accepts valid raster headers for PNG, JPEG, WEBP, BMP, GIF', () {
      // PNG: 89 50 4E 47
      final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(ImageFormatValidator.validate(pngBytes).isValid, isTrue);

      // JPEG: FF D8 FF
      final jpgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      expect(ImageFormatValidator.validate(jpgBytes).isValid, isTrue);

      // WEBP: RIFF....WEBP
      final webpBytes = Uint8List.fromList([
        0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50,
      ]);
      expect(ImageFormatValidator.validate(webpBytes).isValid, isTrue);

      // BMP: BM
      final bmpBytes = Uint8List.fromList([0x42, 0x4D, 0x00, 0x00]);
      expect(ImageFormatValidator.validate(bmpBytes).isValid, isTrue);

      // GIF: GIF8
      final gifBytes = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
      expect(ImageFormatValidator.validate(gifBytes).isValid, isTrue);
    });

    test('accepts supported extensions even if header is incomplete', () {
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5, 6]);
      expect(ImageFormatValidator.validate(bytes, fileName: 'icon.png').isValid, isTrue);
      expect(ImageFormatValidator.validate(bytes, fileName: 'icon.jpg').isValid, isTrue);
      expect(ImageFormatValidator.validate(bytes, fileName: 'icon.webp').isValid, isTrue);
      expect(ImageFormatValidator.validate(bytes, fileName: 'icon.bmp').isValid, isTrue);
    });

    test('rejects unrecognized binary files with informative message', () {
      final bytes = Uint8List.fromList([0x00, 0x01, 0x02, 0x03]);
      final result = ImageFormatValidator.validate(bytes, fileName: 'document.pdf');
      expect(result.isValid, isFalse);
      expect(result.kind, equals(ImageFormatKind.unsupported));
      expect(result.errorMessage, contains('.pdf'));
    });
  });

  group('ImageUploadModal error handling and SVG action UI', () {
    late MockTestPicker mockPicker;
    late CanvasImagePicker imagePicker;

    setUp(() {
      mockPicker = MockTestPicker();
      imagePicker = CanvasImagePicker(picker: mockPicker);
    });

    testWidgets('shows vector SVG banner and allows 1-click import to canvas', (tester) async {
      final String svgXml =
          '<svg viewBox="0 0 100 100"><path d="M 10 10 L 90 10 L 90 90 Z" /></svg>';
      final svgBytes = Uint8List.fromList(utf8.encode(svgXml));

      mockPicker.fileToReturn = XFile.fromData(
        svgBytes,
        path: 'tesla_icon.svg',
      );

      final container = ProviderContainer();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: ImageUploadModal(imagePicker: imagePicker),
            ),
          ),
        ),
      );
      await tester.pump();

      // Trigger file pick
      await tester.tap(find.text('Browse files…'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Verify the friendly SVG guidance banner is shown instead of Skia ImageCodecException
      expect(find.text('Vector SVG Detected'), findsOneWidget);
      expect(find.textContaining('This file is an SVG vector graphic'), findsOneWidget);
      expect(find.text('Import "tesla_icon.svg" directly to Canvas'), findsOneWidget);

      // Tap the 1-click import button
      await tester.tap(find.text('Import "tesla_icon.svg" directly to Canvas'));
      await tester.pumpAndSettle();

      // Modal should be dismissed
      expect(find.byType(ImageUploadModal), findsNothing);

      // Verify objects were added to the canvas scene
      final scene = container.read(canvasControllerProvider).scene;
      expect(scene.objects.isNotEmpty, isTrue);
    });

    testWidgets('shows warning banner for AVIF and allows dismissal', (tester) async {
      final avifBytes = Uint8List.fromList([
        0x00, 0x00, 0x00, 0x1C,
        0x66, 0x74, 0x79, 0x70, // ftyp
        0x61, 0x76, 0x69, 0x66, // avif
      ]);

      mockPicker.fileToReturn = XFile.fromData(
        avifBytes,
        path: 'photo.avif',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImageUploadModal(imagePicker: imagePicker),
            ),
          ),
        ),
      );
      await tester.pump();

      // Trigger file pick
      await tester.tap(find.text('Browse files…'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Verify AVIF specific banner
      expect(find.text('AVIF Format Not Supported'), findsOneWidget);
      expect(
        find.textContaining('AVIF image format is not supported by the browser image decoder'),
        findsOneWidget,
      );

      // Dismiss banner by tapping the error banner's close button (last close icon)
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump();

      expect(find.text('AVIF Format Not Supported'), findsNothing);
    });
  });
}
