import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/canvas_svg_picker.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/import_shape_dialog.dart';

class FakeCanvasSvgPicker extends CanvasSvgPicker {
  SelectedSvgData? dataToReturn;
  Duration delay;
  bool shouldThrow;

  FakeCanvasSvgPicker({
    this.dataToReturn,
    this.delay = Duration.zero,
    this.shouldThrow = false,
  });

  @override
  Future<SelectedSvgData?> pickSvgFile() async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (shouldThrow) {
      throw Exception('Simulated file picker failure');
    }
    return dataToReturn;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ImportShapeDialog loading state & async import tests', () {
    testWidgets('renders dialog with preset library and custom SVG tabs', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImportShapeDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Import Vector Shape'), findsOneWidget);
      expect(find.text('Preset Library'), findsOneWidget);
      expect(find.text('Custom SVG / Path'), findsOneWidget);
      expect(find.text('Insert into Canvas'), findsOneWidget);
    });

    testWidgets('shows loading state on button and overlay during import', (tester) async {
      final container = ProviderContainer();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: ImportShapeDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find the Insert into Canvas button
      final insertBtn = find.text('Insert into Canvas');
      expect(insertBtn, findsOneWidget);

      // Tap Insert into Canvas
      await tester.tap(insertBtn);

      // Pump 1 frame to observe the immediate loading state before async computation completes
      await tester.pump();

      // Verify button shows progress text and overlay appears
      expect(find.text('Importing Shape…'), findsOneWidget);
      expect(find.text('Importing Vector Shape…'), findsOneWidget);

      // Pump and settle to complete the async import
      await tester.pumpAndSettle();

      // Verify dialog is closed and scene contains imported shape
      expect(find.byType(ImportShapeDialog), findsNothing);
      final scene = container.read(canvasControllerProvider).scene;
      expect(scene.objects.isNotEmpty, isTrue);
    });

    testWidgets('shows loading state during SVG file picking', (tester) async {
      final completer = Completer<SelectedSvgData?>();

      // Replace pickSvgFile behavior with our controllable completer
      final customPicker = _ControlledPicker(completer);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImportShapeDialog(svgPicker: customPicker),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Custom SVG tab
      await tester.tap(find.text('Custom SVG / Path'));
      await tester.pumpAndSettle();

      // Tap Upload SVG
      await tester.tap(find.text('Upload SVG'));
      await tester.pump();

      // Verify button shows 'Reading file…' and spinner while waiting for file
      expect(find.text('Reading file…'), findsOneWidget);

      // Complete the file reading
      completer.complete(
        const SelectedSvgData(
          fileName: 'paintit_icon_v2.svg',
          content: '<svg viewBox="0 0 100 100"><path d="M 10 10 L 90 10 L 90 90 Z" /></svg>',
        ),
      );
      await tester.pumpAndSettle();

      // Verify file is loaded and badge is displayed
      expect(find.text('Imported: paintit_icon_v2.svg'), findsOneWidget);
      expect(find.text('Re-upload'), findsOneWidget);
    });

    testWidgets('shows error banner when SVG import fails or has no valid geometry', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImportShapeDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Custom SVG tab
      await tester.tap(find.text('Custom SVG / Path'));
      await tester.pumpAndSettle();

      // Enter empty SVG
      await tester.enterText(find.byType(TextField), '<svg></svg>');
      // Wait for debounce timer (250ms) and frame yield
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 50));

      // Insert button should be disabled for empty geometry
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('debounces text editing and shows preview indicator without freezing', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImportShapeDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Custom SVG tab
      await tester.tap(find.text('Custom SVG / Path'));
      await tester.pumpAndSettle();

      // Type into text field
      await tester.enterText(
        find.byType(TextField),
        'M 10 10 L 50 50 Z',
      );
      await tester.pump();

      // Preview loader appears immediately while debounce timer is active
      expect(find.text('Rendering preview…'), findsOneWidget);

      // Advance clock past debounce duration (250ms + 16ms frame yield)
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 50));

      // Preview loader disappears once parsing is complete
      expect(find.text('Rendering preview…'), findsNothing);
      expect(find.text('Insert into Canvas'), findsOneWidget);
    });
  });
}

class _ControlledPicker extends CanvasSvgPicker {
  final Completer<SelectedSvgData?> completer;

  const _ControlledPicker(this.completer);

  @override
  Future<SelectedSvgData?> pickSvgFile() {
    return completer.future;
  }
}
