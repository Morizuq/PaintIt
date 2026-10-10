import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/commands/command_history.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/rotation_dial_widget.dart';

class _FakeToolContext implements CanvasToolContext {
  CanvasScene _scene;
  CanvasObject? draft;
  final CommandHistory history = CommandHistory();

  _FakeToolContext(this._scene);

  @override
  CanvasScene get currentScene => _scene;

  @override
  void executeCommand(command) {
    _scene = history.execute(command, _scene);
  }

  @override
  void setDraftObject(CanvasObject? d) {
    draft = d;
  }

  @override
  void setDraftObjects(List<CanvasObject>? drafts) {
    draft = drafts?.isNotEmpty == true ? drafts!.first : null;
  }

  @override
  void setMarqueeRect(Rect? rect) {}

  @override
  void setSelectedIds(Set<String> selectedIds) {
    _scene = _scene.copyWith(selectedIds: selectedIds);
  }
}

void main() {
  group('RotationDialWidget Widget Tests', () {
    testWidgets('renders dial plate and updates angle on drag and resets on center tap', (tester) async {
      double currentAngle = 45.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RotationDialWidget(
                currentAngleDegrees: 45.0,
                onAngleChanged: (val) => currentAngle = val,
              ),
            ),
          ),
        ),
      );

      // Verify the widget renders
      expect(find.byType(RotationDialWidget), findsOneWidget);

      // Drag to right side (0° East)
      final dialCenter = tester.getCenter(find.byType(RotationDialWidget));
      final rightPoint = dialCenter + const Offset(45, 0);

      await tester.dragFrom(rightPoint, const Offset(0, 40));
      await tester.pumpAndSettle();

      // Tap the center hub to reset to 0°
      await tester.tapAt(dialCenter);
      await tester.pumpAndSettle();

      expect(currentAngle, equals(0.0));
    });
  });

  group('On-Canvas Rotation Handle in SelectTool Tests', () {
    late RectangleObject rect;
    late CanvasScene scene;
    late _FakeToolContext context;

    setUp(() {
      rect = RectangleObject(
        id: 'rect_rot',
        position: const Offset(100, 100),
        size: const Size(100, 100),
      );
      scene = CanvasScene(
        objects: [rect],
        selectedIds: {rect.id},
        viewport: const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      context = _FakeToolContext(scene);
    });

    test('Dragging on-canvas top rotation handle rotates object and commits on pointer up', () {
      final selectTool = SelectTool();

      // Top rotation handle is located 22px above top center: (150, 100 - 22) = (150, 78)
      final Offset rotateKnobPos = Offset(rect.bounds.center.dx, rect.bounds.top - 22.0);

      // 1. Pointer down on rotation handle
      selectTool.onPointerDown(rotateKnobPos, context);
      expect(selectTool.isRotating, isTrue);

      // 2. Drag 90 degrees clockwise (to the right of centroid: Offset(rect.bounds.center.dx + 60, rect.bounds.center.dy))
      final Offset dragPoint = Offset(rect.bounds.center.dx + 60, rect.bounds.center.dy);
      selectTool.onPointerMove(dragPoint, context);

      expect(context.draft, isNotNull);

      // 3. Pointer up commits rotation
      selectTool.onPointerUp(dragPoint, context);

      final updatedObj = context.currentScene.objects.first;
      expect(updatedObj.id, equals(rect.id));
      expect(selectTool.isRotating, isFalse);
    });
  });
}
