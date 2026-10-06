import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:paintit/features/canvas_engine/application/canvas_image_picker.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/image_upload_modal.dart';

class FakeImagePicker extends ImagePicker {
  XFile? fileToReturn;
  bool shouldThrow = false;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    if (shouldThrow) {
      throw Exception('Simulated picker failure');
    }
    return fileToReturn;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeImagePicker fakePicker;
  late CanvasImagePicker canvasImagePicker;

  setUp(() {
    fakePicker = FakeImagePicker();
    canvasImagePicker = CanvasImagePicker(picker: fakePicker);
  });

  group('SelectedImageData', () {
    test('holds name and bytes correctly', () {
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      const name = 'sample.png';
      final data = SelectedImageData(name: name, bytes: bytes);

      expect(data.name, equals('sample.png'));
      expect(data.bytes, equals(bytes));
    });
  });

  group('CanvasImagePicker', () {
    test('returns SelectedImageData when user selects an image', () async {
      final fakeBytes = Uint8List.fromList([10, 20, 30, 40]);
      fakePicker.fileToReturn = XFile.fromData(
        fakeBytes,
        path: 'test_logo.png',
      );

      final result = await canvasImagePicker.pickImage();

      expect(result, isNotNull);
      expect(result!.name, equals('test_logo.png'));
      expect(result.bytes, equals(fakeBytes));
    });

    test('returns null when user cancels selection', () async {
      fakePicker.fileToReturn = null;

      final result = await canvasImagePicker.pickImage();

      expect(result, isNull);
    });
  });

  group('ImageUploadModal with CanvasImagePicker', () {
    testWidgets('clicking Browse files triggers image picker', (tester) async {
      fakePicker.fileToReturn = null;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImageUploadModal(imagePicker: canvasImagePicker),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Drop image here'), findsOneWidget);
      expect(find.text('Browse files…'), findsOneWidget);

      await tester.tap(find.text('Browse files…'));
      await tester.pump();

      expect(find.text('Drop image here'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping drop placeholder triggers image picker', (tester) async {
      fakePicker.fileToReturn = null;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImageUploadModal(imagePicker: canvasImagePicker),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Drop image here'));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('handles picker failure gracefully by showing error message', (tester) async {
      fakePicker.shouldThrow = true;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImageUploadModal(imagePicker: canvasImagePicker),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Browse files…'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('Could not load selected image:'), findsOneWidget);
    });
  });
}
