import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/hand_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/canvas_workbench.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/canvas_toolbar.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/offscreen_beacon_overlay.dart';

void main() {
  group('CanvasViewport Navigation & Framing Mathematics', () {
    test(
      'getVisibleWorldRect returns correct world bounds for screen size',
      () {
        const viewport = CanvasViewport(
          position: Offset(100, 50),
          zoomScale: 2.0,
        );
        const screenSize = Size(800, 600);

        final rect = viewport.getVisibleWorldRect(screenSize);

        // (0 - 100) / 2 = -50
        // (800 - 100) / 2 = 350
        // (0 - 50) / 2 = -25
        // (600 - 50) / 2 = 275
        expect(rect.left, -50.0);
        expect(rect.top, -25.0);
        expect(rect.right, 350.0);
        expect(rect.bottom, 275.0);
      },
    );

    test('fitToRect calculates zoom and position to center bounding box', () {
      const targetBounds = Rect.fromLTWH(100, 100, 200, 100);
      const screenSize = Size(1000, 800);
      const padding = EdgeInsets.all(50.0);

      final fitted = CanvasViewport.fitToRect(
        targetBounds: targetBounds,
        screenSize: screenSize,
        padding: padding,
      );

      // Available: 900 x 700. ScaleX: 900 / 200 = 4.5, ScaleY: 700 / 100 = 7.0. Clamped to maxZoom 4.0
      expect(fitted.zoomScale, 4.0);

      // Target center is (200, 150). Screen center is (500, 400).
      // Position = screenCenter - (targetCenter * zoom) = (500 - 800, 400 - 600) = (-300, -200)
      expect(fitted.position.dx, -300.0);
      expect(fitted.position.dy, -200.0);
    });

    test('centerOnPoint centers target world coordinate on screen', () {
      const viewport = CanvasViewport(position: Offset.zero, zoomScale: 1.5);
      const screenSize = Size(800, 600);
      const worldPoint = Offset(400, 300);

      final centered = viewport.centerOnPoint(worldPoint, screenSize);

      // Screen center is (400, 300).
      // newPos = (400, 300) - (400, 300) * 1.5 = (400 - 600, 300 - 450) = (-200, -150)
      expect(centered.position.dx, -200.0);
      expect(centered.position.dy, -150.0);
      expect(centered.zoomScale, 1.5);
    });
  });

  group('CanvasController Camera & Bounds Operations', () {
    test('contentBounds computes union bounding box of all objects', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(canvasControllerProvider.notifier);

      final rect1 = RectangleObject(
        id: 'r1',
        position: const Offset(10, 20),
        size: const Size(100, 50),
        paintConfig: const PaintConfig(),
      );
      final rect2 = RectangleObject(
        id: 'r2',
        position: const Offset(300, 400),
        size: const Size(50, 60),
        paintConfig: const PaintConfig(),
      );

      controller.executeCommand(AddObjectCommand(object: rect1));
      controller.executeCommand(AddObjectCommand(object: rect2));

      final bounds = container
          .read(canvasControllerProvider)
          .scene
          .contentBounds;
      expect(bounds, isNotNull);
      // RectangleObject inflates by half strokeWidth (default strokeWidth is 2.0 -> 1.0 inflate)
      expect(bounds!.left, 9.0);
      expect(bounds.top, 19.0);
      expect(bounds.right, 351.0);
      expect(bounds.bottom, 461.0);
    });

    test('zoomToFitAll frames all objects within given screen size', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(canvasControllerProvider.notifier);

      final rect = RectangleObject(
        id: 'far_away',
        position: const Offset(2000, 3000),
        size: const Size(200, 200),
        paintConfig: const PaintConfig(),
      );
      controller.executeCommand(AddObjectCommand(object: rect));

      controller.zoomToFitAll(const Size(1000, 800));

      final viewport = container.read(canvasControllerProvider).scene.viewport;
      final visible = viewport.getVisibleWorldRect(const Size(1000, 800));

      // The far away rect MUST be inside visible world rect
      expect(visible.contains(rect.bounds.center), isTrue);
    });
  });

  group('Interactive Navigation & Offscreen Locator Widgets', () {
    Widget buildTestApp() {
      return const ProviderScope(child: MaterialApp(home: CanvasWorkbench()));
    }

    testWidgets(
      'OffscreenBeaconOverlay renders beacon when object is out of view and clicking centers it',
      (tester) async {
        await tester.pumpWidget(buildTestApp());
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CanvasWorkbench)),
        );
        final controller = container.read(canvasControllerProvider.notifier);

        // Create an object far out of initial view (e.g. at 3500, 4000)
        final farObject = RectangleObject(
          id: 'lost_object',
          position: const Offset(3500, 4000),
          size: const Size(120, 80),
          paintConfig: const PaintConfig(),
        );
        controller.executeCommand(AddObjectCommand(object: farObject));
        await tester.pump();

        // Beacon should now be visible on screen
        expect(find.byType(OffscreenBeaconOverlay), findsOneWidget);
        expect(find.textContaining('px'), findsOneWidget);

        // Click the beacon to locate and center the object
        await tester.tap(find.textContaining('px'));
        await tester.pump();

        final viewport = container
            .read(canvasControllerProvider)
            .scene
            .viewport;
        final visible = viewport.getVisibleWorldRect(
          tester.getSize(find.byType(CanvasWorkbench)),
        );

        expect(visible.contains(farObject.bounds.center), isTrue);
      },
    );

    testWidgets(
      'CanvasMinimap expands and clicking Fit All frames the canvas',
      (tester) async {
        await tester.pumpWidget(buildTestApp());
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CanvasWorkbench)),
        );
        final controller = container.read(canvasControllerProvider.notifier);

        final farObject = RectangleObject(
          id: 'distant_star',
          position: const Offset(1500, 1200),
          size: const Size(100, 100),
          paintConfig: const PaintConfig(),
        );
        controller.executeCommand(AddObjectCommand(object: farObject));
        await tester.pump();

        // Open minimap
        expect(find.byIcon(Icons.map_outlined), findsOneWidget);
        await tester.tap(find.byIcon(Icons.map_outlined));
        await tester.pump();

        expect(find.text('Navigator'), findsOneWidget);

        // Tap Fit button in minimap
        await tester.tap(find.byTooltip('Fit All to View (F)'));
        await tester.pump();

        final viewport = container
            .read(canvasControllerProvider)
            .scene
            .viewport;
        final visible = viewport.getVisibleWorldRect(
          tester.getSize(find.byType(CanvasWorkbench)),
        );
        expect(visible.contains(farObject.bounds.center), isTrue);
      },
    );

    testWidgets(
      'Hand Tool can be selected via Toolbar and keyboard shortcut H',
      (tester) async {
        await tester.pumpWidget(buildTestApp());
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CanvasWorkbench)),
        );

        // Click Hand Tool in toolbar
        await tester.tap(find.byTooltip('Hand / Pan (H or Space)'));
        await tester.pump();

        expect(container.read(toolControllerProvider), isA<HandTool>());

        // Press V to switch back to Select
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.pump();
        expect(container.read(toolControllerProvider).name, 'Select');

        // Press H to switch to Hand tool
        await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
        await tester.pump();
        expect(container.read(toolControllerProvider), isA<HandTool>());
      },
    );

    testWidgets('Pressing F key triggers Zoom to Fit All', (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pump();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(CanvasWorkbench)),
      );
      final controller = container.read(canvasControllerProvider.notifier);

      final farObject = RectangleObject(
        id: 'far_rect',
        position: const Offset(2000, 2000),
        size: const Size(150, 150),
        paintConfig: const PaintConfig(),
      );
      controller.executeCommand(AddObjectCommand(object: farObject));
      await tester.pump();

      // Press 'F'
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();

      final viewport = container.read(canvasControllerProvider).scene.viewport;
      final visible = viewport.getVisibleWorldRect(
        tester.getSize(find.byType(CanvasWorkbench)),
      );
      expect(visible.contains(farObject.bounds.center), isTrue);
    });

    testWidgets(
      'Mouse wheel scroll smoothly zooms viewport without requiring modifier key',
      (tester) async {
        await tester.pumpWidget(buildTestApp());
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CanvasWorkbench)),
        );

        final initialZoom = container
            .read(canvasControllerProvider)
            .scene
            .viewport
            .zoomScale;

        // Send standard mouse wheel event
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: const Offset(300, 300),
            scrollDelta: const Offset(0, 20),
          ),
        );
        await tester.pump();

        final newZoom = container
            .read(canvasControllerProvider)
            .scene
            .viewport
            .zoomScale;
        expect(newZoom, isNot(equals(initialZoom)));
      },
    );

    testWidgets(
      'InspectorPanel can be collapsed and expanded with clear clearance',
      (tester) async {
        await tester.pumpWidget(buildTestApp());
        await tester.pump();

        // Initially expanded
        expect(find.text('Canvas'), findsOneWidget);

        // Tap collapse button
        await tester.tap(find.byTooltip('Collapse Inspector'));
        await tester.pump();

        // Title should be collapsed into expand button
        expect(find.text('Canvas'), findsNothing);
        expect(find.byTooltip('Expand Inspector Panel'), findsOneWidget);

        // Tap expand button
        await tester.tap(find.byTooltip('Expand Inspector Panel'));
        await tester.pump();

        expect(find.text('Canvas'), findsOneWidget);
      },
    );

    testWidgets(
      'CanvasToolbar switches to vertical left rail on mobile screen size',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(buildTestApp());
        await tester.pump();

        final toolbarFinder = find.byType(CanvasToolbar);
        expect(toolbarFinder, findsOneWidget);
        final CanvasToolbar toolbar = tester.widget(toolbarFinder);
        expect(toolbar.orientation, Axis.vertical);
      },
    );
  });
}
