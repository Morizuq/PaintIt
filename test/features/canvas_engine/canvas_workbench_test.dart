import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
import 'package:paintit/features/canvas_engine/domain/tools/rectangle_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/canvas_workbench.dart';
import 'package:paintit/features/canvas_engine/presentation/gesture_surface.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/grid_painter.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/overlay_painter.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/scene_painter.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/canvas_toolbar.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/inspector_panel.dart';

void main() {
  Widget buildTestWorkbench() {
    return const ProviderScope(
      child: MaterialApp(
        home: CanvasWorkbench(),
      ),
    );
  }

  group('CanvasWorkbench Widget Tests', () {
    testWidgets('renders all 3 CustomPainters, GestureSurface, and Toolbar',
        (tester) async {
      await tester.pumpWidget(buildTestWorkbench());
      await tester.pump();

      // Verify painters are mounted
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is GridPainter,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is ScenePainter,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is OverlayPainter,
        ),
        findsOneWidget,
      );

      // Verify GestureSurface, Toolbar, and InspectorPanel are mounted
      expect(find.byType(GestureSurface), findsOneWidget);
      expect(find.byType(CanvasToolbar), findsOneWidget);
      expect(find.byType(InspectorPanel), findsOneWidget);
      expect(find.text('0 objects'), findsOneWidget);
      expect(find.text('100%'), findsAtLeastNWidgets(1));
    });

    testWidgets('switching tools via Toolbar updates active tool',
        (tester) async {
      await tester.pumpWidget(buildTestWorkbench());
      await tester.pump();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(CanvasWorkbench)),
      );

      expect(container.read(toolControllerProvider), isA<SelectTool>());

      // Tap Rectangle Tool
      await tester.tap(find.byTooltip('Rectangle (R)'));
      await tester.pump();

      expect(container.read(toolControllerProvider), isA<RectangleTool>());
    });

    testWidgets(
        'interactive drag-to-draw creates shape and updates HUD and allows undo',
        (tester) async {
      await tester.pumpWidget(buildTestWorkbench());
      await tester.pump();

      // 1. Switch to Rectangle tool
      await tester.tap(find.byTooltip('Rectangle (R)'));
      await tester.pump();

      // 2. Drag on GestureSurface to create a rectangle
      final gestureLocation = tester.getCenter(find.byType(GestureSurface));
      final gesture = await tester.startGesture(gestureLocation);
      await gesture.moveBy(const Offset(80, 60));
      await tester.pump();

      await gesture.up();
      await tester.pump();

      // Verify object was created in state and HUD reflects it
      expect(find.text('1 object'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(CanvasWorkbench)),
      );
      expect(container.read(canvasControllerProvider).scene.objects.length, 1);

      // 3. Tap Undo on toolbar
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();

      expect(find.text('0 objects'), findsOneWidget);
      expect(container.read(canvasControllerProvider).scene.objects.isEmpty, isTrue);
    });
  });
}
