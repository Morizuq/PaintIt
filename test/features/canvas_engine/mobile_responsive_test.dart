import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/codegen_drawer.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/image_upload_modal.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/import_shape_dialog.dart';

void main() {
  group('Mobile Viewport Dialog & Modal Responsive Tests', () {
    testWidgets(
      'ImportShapeDialog renders without layout overflows on mobile screen (390x844)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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

        // Must find header
        expect(find.text('Import Vector Shape'), findsOneWidget);
        // Must find preset tabs
        expect(find.text('Preset Library'), findsOneWidget);
        expect(find.text('Custom SVG / Path'), findsOneWidget);
        // Must find presets
        expect(find.text('5-Point Star'), findsOneWidget);
        // Must find footer buttons
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Insert into Canvas'), findsOneWidget);

        // Tap preset to switch shape preview
        await tester.tap(find.text('Smooth Heart'));
        await tester.pumpAndSettle();

        // Switch to Custom SVG / Path tab
        await tester.tap(find.text('Custom SVG / Path'));
        await tester.pumpAndSettle();
        expect(find.text('Upload SVG'), findsOneWidget);

        // Zero exceptions/overflows
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ImageUploadModal renders without layout overflows on mobile screen (390x844)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ImageUploadModal(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // Must find title and Tab 0 controls
        expect(find.text('Raster → Flutter CustomPainter'), findsOneWidget);
        expect(find.text('Browse files…'), findsOneWidget);
        expect(find.text('Drop image here'), findsOneWidget);

        // Zero exceptions/overflows
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ImageUploadModal Tab 1 (Remove BG & Trace) renders without layout overflows on mobile screen (390x844)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // Generate synthetic test image
        final drawRecorder = ui.PictureRecorder();
        final canvas = Canvas(drawRecorder);
        canvas.drawCircle(
          const Offset(40, 40),
          30,
          Paint()..color = const Color(0xFFEA3338),
        );
        final picture = drawRecorder.endRecording();
        final testImage = await picture.toImage(80, 80);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ImageUploadModal(
                  initialImage: testImage,
                  initialImageName: 'ahead_fitness.png',
                  initialTab: 1,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // Must find Tab 1 controls
        expect(find.text('Vector Conversion'), findsOneWidget);
        expect(find.text('Tolerance'), findsOneWidget);
        expect(find.text('Curve fit tolerance'), findsOneWidget);
        expect(find.text('Cut out interior holes (letters, counters)'), findsOneWidget);
        expect(find.text('Lightbox (Pen Tool)'), findsOneWidget);

        // Zero exceptions/overflows
        final ex = tester.takeException();
        expect(ex, isNull);
      },
    );

    testWidgets(
      'CodegenModal sheet renders without layout overflows on mobile screen (390x844)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final container = ProviderContainer();
        container.read(canvasControllerProvider.notifier).executeCommand(
              AddObjectCommand(
                object: RectangleObject(
                  id: 'mobile_rect',
                  position: const Offset(50, 50),
                  size: const Size(100, 100),
                  paintConfig: const PaintConfig(color: Colors.blue),
                ),
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: CodegenModal(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Must find title bar elements
        expect(find.text('Copy Dart Code'), findsOneWidget);
        expect(find.byType(CodegenModal), findsOneWidget);

        // Zero exceptions/overflows
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ImportShapeDialog renders without layout overflows on desktop screen (1200x800)',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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

        // Switch to Custom SVG / Path tab on desktop
        await tester.tap(find.text('Custom SVG / Path'));
        await tester.pumpAndSettle();

        expect(find.text('Upload SVG'), findsOneWidget);
        expect(find.text('SVG Code / Path:'), findsOneWidget);

        // Zero exceptions/overflows
        expect(tester.takeException(), isNull);
      },
    );
  });
}
