import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/models/alignment_guide.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/snap_alignment_engine.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/overlay_painter.dart';

class _MockCanvasToolContext implements CanvasToolContext {
  CanvasScene scene;
  dynamic lastCommand;
  List<dynamic>? drafts;

  _MockCanvasToolContext(this.scene);

  @override
  CanvasScene get currentScene => scene;

  @override
  void executeCommand(dynamic command) {
    lastCommand = command;
  }

  @override
  void setDraftObject(dynamic draft) {
    drafts = draft != null ? [draft] : null;
  }

  @override
  void setDraftObjects(List<dynamic>? d) {
    drafts = d;
  }

  @override
  void setMarqueeRect(Rect? rect) {}

  @override
  void setSelectedIds(Set<String> ids) {
    scene = scene.copyWith(selectedIds: ids);
  }
}

void main() {
  group('SnapAlignmentEngine Pure Domain Tests', () {
    test('snaps center-to-center when moving bounds are within snap threshold', () {
      // Target at (100, 100, 200, 200) -> center is (200, 200)
      const target = Rect.fromLTWH(100, 100, 200, 200);

      // Moving object at (500, 148, 100, 100) -> center is (550, 198)
      // Moving center X is 550 vs target center X 200 (diff 350 > 6 -> no snap on X)
      // Moving center Y is 198 vs target center Y 200 (diff 2 <= 6 -> snaps on Y to 200!)
      const moving = Rect.fromLTWH(500, 148, 100, 100);

      final result = SnapAlignmentEngine.calculateSnap(
        movingBounds: moving,
        targetBounds: [target],
        snapThreshold: 6.0,
      );

      expect(result.hasSnap, isTrue);
      expect(result.snappedOffset.dx, 0.0);
      expect(result.snappedOffset.dy, equals(200.0 - 198.0)); // +2.0

      expect(result.guides.length, 1);
      final guideY = result.guides.first;
      expect(guideY.axis, Axis.horizontal);
      expect(guideY.coordinate, 200.0); // Target center Y
      expect(guideY.isCenter, isTrue);
    });

    test('snaps both X and Y center simultaneously when aligning concentric shapes', () {
      // Stationary circle at center (200, 200), radius 100 -> rect (100, 100, 200, 200)
      const target = Rect.fromLTWH(100, 100, 200, 200);

      // Moving ellipse at (148, 48, 100, 300) -> center is (198, 198)
      // Center delta to target (200, 200) is (+2, +2) -> both within 6.0!
      const moving = Rect.fromLTWH(148, 48, 100, 300);

      final result = SnapAlignmentEngine.calculateSnap(
        movingBounds: moving,
        targetBounds: [target],
        snapThreshold: 6.0,
      );

      expect(result.hasSnap, isTrue);
      expect(result.snappedOffset.dx, equals(2.0));
      expect(result.snappedOffset.dy, equals(2.0));
      expect(result.guides.length, equals(2));

      final vGuide = result.guides.firstWhere((g) => g.isVertical);
      final hGuide = result.guides.firstWhere((g) => g.isHorizontal);

      expect(vGuide.coordinate, equals(200.0));
      expect(hGuide.coordinate, equals(200.0));
      expect(vGuide.isCenter, isTrue);
      expect(hGuide.isCenter, isTrue);
    });

    test('snaps edge-to-edge when edges are within snap threshold', () {
      // Target at (50, 50, 100, 100) -> left = 50, right = 150, center = 100
      const target = Rect.fromLTWH(50, 50, 100, 100);

      // Moving object with width 60 at (48, 300, 60, 60)
      // Moving left = 48 (2px from target left 50). Moving center = 78 (22px from target center 100).
      const moving = Rect.fromLTWH(48, 300, 60, 60);

      final result = SnapAlignmentEngine.calculateSnap(
        movingBounds: moving,
        targetBounds: [target],
        snapThreshold: 5.0,
      );

      expect(result.hasSnap, isTrue);
      expect(result.snappedOffset.dx, equals(2.0));
      final guide = result.guides.firstWhere((g) => g.isVertical);
      expect(guide.coordinate, equals(50.0));
      expect(guide.type, equals(AlignmentGuideType.edge));
    });

    test('does not snap when distance exceeds threshold', () {
      const target = Rect.fromLTWH(100, 100, 200, 200);
      const moving = Rect.fromLTWH(500, 500, 100, 100);

      final result = SnapAlignmentEngine.calculateSnap(
        movingBounds: moving,
        targetBounds: [target],
        snapThreshold: 6.0,
      );

      expect(result.hasSnap, isFalse);
      expect(result.snappedOffset, equals(Offset.zero));
      expect(result.guides, isEmpty);
    });
  });

  group('SelectTool Snapping Integration Tests', () {
    test('moving selected object magnetically snaps onto target center and emits guides', () {
      const circle = CircleObject(
        id: 'bg_circle',
        position: Offset(200, 200),
        radius: 100, // bounds: (100, 100, 300, 300), center (200, 200)
      );

      final movingRect = RectangleObject(
        id: 'moving_rect',
        position: const Offset(50, 50),
        size: const Size(60, 60), // bounds: (50, 50, 110, 110), center (80, 80)
      );

      final scene = CanvasScene(
        objects: [circle, movingRect],
        selectedIds: {'moving_rect'},
      );

      final context = _MockCanvasToolContext(scene);
      final tool = SelectTool();

      // Start drag inside movingRect at (80, 80)
      tool.onPointerDown(const Offset(80, 80), context);

      // Drag by (118, 118) -> candidate center would be (80+118, 80+118) = (198, 198)
      // Target center is (200, 200). Delta diff is 2px, which is <= snapThreshold(7.0).
      tool.onPointerMove(const Offset(198, 198), context);

      // Tool should have snapped to center and generated 2 alignment guides!
      expect(tool.activeGuides.length, equals(2));
      expect(context.drafts, isNotNull);
      expect(context.drafts!.length, equals(1));

      final draft = context.drafts!.first as RectangleObject;
      // Snapped center must be exactly (200, 200) -> position (200 - 30, 200 - 30) = (170, 170)
      expect(draft.position.dx, equals(170.0));
      expect(draft.position.dy, equals(170.0));

      // Releasing pointer commits the snapped translation
      tool.onPointerUp(const Offset(198, 198), context);
      expect(context.lastCommand, isNotNull);
      expect(tool.activeGuides, isEmpty);
    });

    test('OverlayPainter renders smart alignment guidelines without crashing', () {
      final scene = CanvasScene(
        objects: const [
          CircleObject(id: 'c1', position: Offset(200, 200), radius: 50),
        ],
        selectedIds: {'c1'},
      );

      final tool = SelectTool();
      final painter = OverlayPainter(
        scene: scene,
        activeTool: tool,
        selectionColor: const Color(0xFFB9FF66),
      );

      // Painting with or without active guides runs smoothly
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      painter.paint(canvas, const Size(800, 600));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
    });
  });
}
