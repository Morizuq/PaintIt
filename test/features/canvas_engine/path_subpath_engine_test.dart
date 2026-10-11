import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/commands/split_path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_subpath_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

class _FakeToolContext implements CanvasToolContext {
  @override
  CanvasScene currentScene;

  _FakeToolContext(this.currentScene);

  @override
  void executeCommand(dynamic command) {
    currentScene = command.execute(currentScene);
  }

  @override
  void setDraftObject(dynamic draft) {}

  @override
  void setDraftObjects(dynamic drafts) {}

  @override
  void setMarqueeRect(Rect? rect) {}

  @override
  void setSelectedIds(Set<String> selectedIds) {
    currentScene = currentScene.copyWith(selectedIds: selectedIds);
  }
}

void main() {
  group('PathSubpathEngine Tests', () {
    late PathObject compoundLogo;

    setUp(() {
      // Simulate an imported logo with two disjoint contours:
      // Contour 1: Top badge (triangle/shield)
      // Contour 2: Bottom letter/text bar (rectangle)
      final commands = [
        // Top shield contour
        PathCommand.moveTo(100, 50),
        PathCommand.lineTo(150, 100),
        PathCommand.lineTo(50, 100),
        PathCommand.close(),
        // Bottom bar contour
        PathCommand.moveTo(50, 130),
        PathCommand.lineTo(150, 130),
        PathCommand.lineTo(150, 150),
        PathCommand.lineTo(50, 150),
        PathCommand.close(),
      ];

      final path = PathCommands.toPath(commands);
      compoundLogo = PathObject(
        id: 'compound_logo',
        position: const Offset(50, 50),
        path: path,
        commands: commands,
        paintConfig: const PaintConfig(),
      );
    });

    test('countSubpaths accurately detects multiple contours in compound path', () {
      final count = PathSubpathEngine.countSubpaths(compoundLogo);
      expect(count, equals(2));
    });

    test('separateSubpaths separates disjoint contours into distinct PathObjects', () {
      final parts = PathSubpathEngine.separateSubpaths(compoundLogo);
      expect(parts.length, equals(2));
      expect(parts[0].id, equals('compound_logo_part_1'));
      expect(parts[1].id, equals('compound_logo_part_2'));

      // Both parts should have valid independent paths and commands
      expect(parts[0].commands, isNotNull);
      expect(parts[0].commands!.length, equals(4));
      expect(parts[1].commands, isNotNull);
      expect(parts[1].commands!.length, equals(5));
    });

    test('separateSubpaths preserves interior hole cutouts in letter-like shapes', () {
      // Contour 1: Outer loop of letter 'A'
      // Contour 2: Inner triangle cutout hole inside 'A'
      // Contour 3: Disjoint letter 'T'
      final commands = [
        // Outer loop of 'A'
        PathCommand.moveTo(100, 0),
        PathCommand.lineTo(150, 100),
        PathCommand.lineTo(50, 100),
        PathCommand.close(),
        // Inner cutout hole inside 'A' (fully enclosed within outer bounds)
        PathCommand.moveTo(100, 40),
        PathCommand.lineTo(120, 80),
        PathCommand.lineTo(80, 80),
        PathCommand.close(),
        // Separate disjoint letter 'T'
        PathCommand.moveTo(200, 0),
        PathCommand.lineTo(250, 0),
        PathCommand.lineTo(250, 100),
        PathCommand.close(),
      ];

      final pathObj = PathObject(
        id: 'compound_typography',
        position: const Offset(50, 0),
        path: PathCommands.toPath(commands),
        commands: commands,
      );

      final parts = PathSubpathEngine.separateSubpaths(pathObj);
      // The outer 'A' and inner cutout should stay together as 1 compound part with hole,
      // while 'T' should be a separate 2nd part.
      expect(parts.length, equals(2));
      expect(parts[0].commands!.length, equals(8)); // 4 outer + 4 inner cutout
      expect(parts[1].commands!.length, equals(4)); // 4 for 'T'
    });

    test('SplitPathCommand atomically replaces compound path with separate parts and supports undo', () {
      final parts = PathSubpathEngine.separateSubpaths(compoundLogo);
      final initialScene = CanvasScene(
        objects: [compoundLogo],
        selectedIds: {compoundLogo.id},
      );

      final command = SplitPathCommand(
        originalObject: compoundLogo,
        newObjects: parts,
        groupId: 'logo_group',
      );

      // Execute: original replaced by 2 parts, grouped, both selected
      final executedScene = command.execute(initialScene);
      expect(executedScene.objects.length, equals(2));
      expect(executedScene.objects.any((o) => o.id == compoundLogo.id), isFalse);
      expect(executedScene.selectedIds.length, equals(2));
      expect(executedScene.groups['logo_group'], equals({'compound_logo_part_1', 'compound_logo_part_2'}));

      // Undo: restores original object, removes group, restores original selection
      final undoneScene = command.undo(executedScene);
      expect(undoneScene.objects.length, equals(1));
      expect(undoneScene.objects.first.id, equals(compoundLogo.id));
      expect(undoneScene.selectedIds, equals({compoundLogo.id}));
      expect(undoneScene.groups.containsKey('logo_group'), isFalse);
    });

    test('SelectTool suppresses anchor dragging on complex paths (> 8 anchors) to avoid hijacking selection', () {
      // Build a path with 12 anchor nodes (> 8 threshold)
      final List<PathCommand> complexCommands = [
        PathCommand.moveTo(0, 0),
      ];
      for (int i = 1; i <= 11; i++) {
        complexCommands.add(PathCommand.lineTo(i * 10.0, i * 5.0));
      }
      complexCommands.add(PathCommand.close());

      final complexPath = PathObject(
        id: 'complex_icon',
        position: Offset.zero,
        path: PathCommands.toPath(complexCommands),
        commands: complexCommands,
      );

      final scene = CanvasScene(
        objects: [complexPath],
        selectedIds: {complexPath.id},
        viewport: const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      final context = _FakeToolContext(scene);
      final selectTool = SelectTool();

      final nodes = PathNodeEngine.extractNodes(complexPath);
      expect(nodes.where((n) => n.isAnchor).length, greaterThan(8));

      // Click directly on an anchor point
      final firstAnchor = nodes.firstWhere((n) => n.isAnchor);
      selectTool.onPointerDown(firstAnchor.position, context);

      // Drag 20px
      selectTool.onPointerMove(firstAnchor.position + const Offset(20, 20), context);
      selectTool.onPointerUp(firstAnchor.position + const Offset(20, 20), context);

      // The object should have translated as a whole (position updated) rather than mutating a single node
      final updated = context.currentScene.objects.first as PathObject;
      expect((updated.position.dx - 20.0).abs() < 2.0, isTrue);
      expect((updated.position.dy - 20.0).abs() < 2.0, isTrue);
    });

    test('SelectTool: clicking unselected group selects entire group, second click drills down to child', () {
      final parts = PathSubpathEngine.separateSubpaths(compoundLogo);
      final p1 = parts[0];
      final p2 = parts[1];

      final initialScene = CanvasScene(
        objects: [p1, p2],
        groups: {'logo_group': {p1.id, p2.id}},
        selectedIds: {},
        viewport: const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      final context = _FakeToolContext(initialScene);
      final selectTool = SelectTool();

      // 1. Click on part 1 when group is unselected -> selects entire group
      selectTool.onPointerDown(const Offset(100, 75), context);
      expect(context.currentScene.selectedIds, equals({p1.id, p2.id}));

      // 2. Click on part 1 again when group is already selected -> drills down to select only part 1
      selectTool.onPointerDown(const Offset(100, 75), context);
      expect(context.currentScene.selectedIds, equals({p1.id}));
    });

    test('Moving a drill-down selected child moves only that child, preserving other group members', () {
      final parts = PathSubpathEngine.separateSubpaths(compoundLogo);
      final p1 = parts[0];
      final p2 = parts[1];

      final scene = CanvasScene(
        objects: [p1, p2],
        groups: {'logo_group': {p1.id, p2.id}},
        selectedIds: {p1.id}, // Only p1 is selected
        viewport: const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      final context = _FakeToolContext(scene);
      final selectTool = SelectTool();

      // Click on p1 and drag by (30, 40)
      selectTool.onPointerDown(const Offset(100, 75), context);
      selectTool.onPointerMove(const Offset(130, 115), context);
      selectTool.onPointerUp(const Offset(130, 115), context);

      final updatedP1 = context.currentScene.objects.firstWhere((o) => o.id == p1.id);
      final updatedP2 = context.currentScene.objects.firstWhere((o) => o.id == p2.id);

      // p1 moved
      expect((updatedP1.position.dx - (p1.position.dx + 30)).abs() < 2.0, isTrue);
      // p2 remained in place!
      expect(updatedP2.position, equals(p2.position));
    });
  });
}
