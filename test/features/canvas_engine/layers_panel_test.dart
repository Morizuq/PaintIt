import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/group_header_row.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/layers_panel.dart';

void main() {
  group('LayersPanel Widget Tests', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    Widget createTestWidget({bool isCollapsed = false}) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: LayersPanel(
              isCollapsed: isCollapsed,
            ),
          ),
        ),
      );
    }

    testWidgets('renders empty state when scene contains no objects', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Layers'), findsOneWidget);
      expect(find.text('No Layers'), findsOneWidget);
      expect(find.text('Draw shapes to create layers'), findsOneWidget);
    });

    testWidgets('renders layers in reverse z-order and displays correct labels', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
            const CircleObject(
              id: 'circle-1',
              position: Offset(200, 200),
              radius: 40,
            ),
          ],
        ),
      );

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Rectangle'), findsOneWidget);
      expect(find.text('Circle'), findsOneWidget);

      // Verify reverse z-order: circle (added 2nd) should appear before rectangle in tree
      final circleFinder = find.text('Circle');
      final rectFinder = find.text('Rectangle');
      expect(tester.getTopLeft(circleFinder).dy, lessThan(tester.getTopLeft(rectFinder).dy));
    });

    testWidgets('groups selected items and renders group folder with member count', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
            const CircleObject(
              id: 'circle-1',
              position: Offset(200, 200),
              radius: 40,
            ),
          ],
        ),
      );

      // Select both
      controller.setSelectedIds({'rect-1', 'circle-1'});

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Find the group button in header and tap it
      final groupButton = find.byTooltip('Group Selection (⌘G)');
      expect(groupButton, findsOneWidget);
      await tester.tap(groupButton);
      await tester.pumpAndSettle();

      // Verify scene now has 1 group
      final scene = container.read(canvasControllerProvider).scene;
      expect(scene.groups.length, equals(1));

      // Verify group header row exists in the panel
      expect(find.text('Group 1 (2)'), findsOneWidget);
      expect(find.byIcon(Icons.folder_open_rounded), findsOneWidget);
    });

    testWidgets('tapping group header row selects all group members', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
            const CircleObject(
              id: 'circle-1',
              position: Offset(200, 200),
              radius: 40,
            ),
          ],
        ),
      );

      controller.setSelectedIds({'rect-1', 'circle-1'});
      controller.groupSelected();

      // Deselect all
      controller.setSelectedIds({});
      expect(container.read(canvasControllerProvider).scene.selectedIds, isEmpty);

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Tap on group row
      await tester.tap(find.text('Group 1 (2)'));
      await tester.pumpAndSettle();

      expect(container.read(canvasControllerProvider).scene.selectedIds, equals({'rect-1', 'circle-1'}));
    });

    testWidgets('toggling visibility hides object from active scene', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
          ],
        ),
      );

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(container.read(canvasControllerProvider).scene.hiddenIds, isEmpty);

      // Tap visibility toggle icon
      final eyeIcon = find.byTooltip('Hide Layer');
      expect(eyeIcon, findsOneWidget);
      await tester.tap(eyeIcon);
      await tester.pumpAndSettle();

      expect(container.read(canvasControllerProvider).scene.hiddenIds, contains('rect-1'));
    });

    testWidgets('toggling lock locks object in active scene', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
          ],
        ),
      );

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(container.read(canvasControllerProvider).scene.lockedIds, isEmpty);

      final lockIcon = find.byTooltip('Lock Layer');
      expect(lockIcon, findsOneWidget);
      await tester.tap(lockIcon);
      await tester.pumpAndSettle();

      expect(container.read(canvasControllerProvider).scene.lockedIds, contains('rect-1'));
    });

    testWidgets('renders collapsed pill when isCollapsed is true', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
          ],
        ),
      );

      await tester.pumpWidget(createTestWidget(isCollapsed: true));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Expand Layers Panel'), findsOneWidget);
      expect(find.text('1'), findsOneWidget); // object count badge
      expect(find.text('No Layers'), findsNothing);
    });

    testWidgets('tapping checkbox on layer items selects multiple objects additively', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
            const CircleObject(
              id: 'circle-1',
              position: Offset(200, 200),
              radius: 40,
            ),
          ],
        ),
      );

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      controller.setSelectedIds({});
      await tester.pumpAndSettle();
      expect(container.read(canvasControllerProvider).scene.selectedIds, isEmpty);

      // Find the checkbox buttons
      final checkboxFinder = find.byTooltip('Add to Selection');
      expect(checkboxFinder, findsNWidgets(2));

      // Tap first checkbox (selects circle-1)
      await tester.tap(checkboxFinder.first);
      await tester.pumpAndSettle();
      expect(container.read(canvasControllerProvider).scene.selectedIds.length, equals(1));

      // Tap second checkbox (adds rect-1 to selection)
      await tester.tap(find.byTooltip('Add to Selection').first);
      await tester.pumpAndSettle();
      expect(container.read(canvasControllerProvider).scene.selectedIds, equals({'circle-1', 'rect-1'}));
    });

    testWidgets('tapping select all button in header selects all objects', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'rect-1',
              position: const Offset(50, 50),
              size: const Size(100, 100),
            ),
            const CircleObject(
              id: 'circle-1',
              position: Offset(200, 200),
              radius: 40,
            ),
          ],
        ),
      );

      controller.setSelectedIds({});
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      final selectAllBtn = find.byTooltip('Select All (⌘A)').first;
      await tester.tap(selectAllBtn);
      await tester.pumpAndSettle();

      expect(container.read(canvasControllerProvider).scene.selectedIds, equals({'rect-1', 'circle-1'}));
    });

    testWidgets('renaming group via controller updates display name and supports undo/redo', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(id: 'rect-1', position: const Offset(50, 50), size: const Size(100, 100)),
            const CircleObject(id: 'circle-1', position: Offset(200, 200), radius: 40),
          ],
        ),
      );

      controller.setSelectedIds({'rect-1', 'circle-1'});
      controller.groupSelected();

      final groupId = container.read(canvasControllerProvider).scene.groups.keys.first;

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Group 1 (2)'), findsOneWidget);

      // Rename group
      controller.renameGroup(groupId, 'My Shapes');
      await tester.pumpAndSettle();

      expect(find.text('My Shapes (2)'), findsOneWidget);
      expect(container.read(canvasControllerProvider).scene.groupNames[groupId], equals('My Shapes'));

      // Undo rename
      controller.undo();
      await tester.pumpAndSettle();
      expect(find.text('Group 1 (2)'), findsOneWidget);

      // Redo rename
      controller.redo();
      await tester.pumpAndSettle();
      expect(find.text('My Shapes (2)'), findsOneWidget);
    });

    testWidgets('moving layer into existing group adds member and supports undo/redo', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(id: 'rect-1', position: const Offset(50, 50), size: const Size(100, 100)),
            const CircleObject(id: 'circle-1', position: Offset(200, 200), radius: 40),
            const ArcObject(
              id: 'arc-1',
              position: Offset(300, 300),
              size: Size(80, 80),
              startAngle: 0,
              sweepAngle: 3.14,
            ),
          ],
        ),
      );

      // Group rect and circle
      controller.setSelectedIds({'rect-1', 'circle-1'});
      controller.groupSelected();

      final groupId = container.read(canvasControllerProvider).scene.groups.keys.first;

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Group 1 (2)'), findsOneWidget);
      expect(find.text('Arc'), findsOneWidget);

      // Move arc-1 into the group
      controller.moveObjectToGroup('arc-1', groupId);
      await tester.pumpAndSettle();

      final updatedScene = container.read(canvasControllerProvider).scene;
      expect(updatedScene.groups[groupId], contains('arc-1'));
      expect(updatedScene.groups[groupId]?.length, equals(3));
      expect(find.text('Group 1 (3)'), findsOneWidget);

      // Undo move
      controller.undo();
      await tester.pumpAndSettle();
      expect(container.read(canvasControllerProvider).scene.groups[groupId]?.contains('arc-1'), isFalse);
      expect(find.text('Group 1 (2)'), findsOneWidget);

      // Redo move
      controller.redo();
      await tester.pumpAndSettle();
      expect(container.read(canvasControllerProvider).scene.groups[groupId]?.contains('arc-1'), isTrue);
      expect(find.text('Group 1 (3)'), findsOneWidget);
    });

    testWidgets('editing group name in UI through edit action button commits new name', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(id: 'rect-1', position: const Offset(50, 50), size: const Size(100, 100)),
            const CircleObject(id: 'circle-1', position: Offset(200, 200), radius: 40),
          ],
        ),
      );

      controller.setSelectedIds({'rect-1', 'circle-1'});
      controller.groupSelected();

      final groupId = container.read(canvasControllerProvider).scene.groups.keys.first;

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Tap rename edit pencil icon
      final editButton = find.byTooltip('Rename Group (Double-click)');
      expect(editButton, findsOneWidget);
      await tester.tap(editButton);
      await tester.pumpAndSettle();

      // Find the TextField and enter new name
      final textField = find.byType(TextField);
      expect(textField, findsOneWidget);
      await tester.enterText(textField, 'Header Icons');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(container.read(canvasControllerProvider).scene.getGroupName(groupId), equals('Header Icons'));
      expect(find.text('Header Icons (2)'), findsOneWidget);
    });

    testWidgets('dragging layer onto group header drops it into the group', (tester) async {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(id: 'rect-1', position: const Offset(50, 50), size: const Size(100, 100)),
            const CircleObject(id: 'circle-1', position: Offset(200, 200), radius: 40),
            const ArcObject(
              id: 'arc-1',
              position: Offset(300, 300),
              size: Size(80, 80),
              startAngle: 0,
              sweepAngle: 3.14,
            ),
          ],
        ),
      );

      controller.setSelectedIds({'rect-1', 'circle-1'});
      controller.groupSelected();

      final groupId = container.read(canvasControllerProvider).scene.groups.keys.first;

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Group 1 (2)'), findsOneWidget);

      // Drag the Arc layer onto the Group header
      final arcFinder = find.text('Arc');
      final groupHeaderFinder = find.byType(GroupHeaderRow);

      final gesture = await tester.startGesture(tester.getCenter(arcFinder));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(tester.getCenter(groupHeaderFinder));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();

      // Verify arc-1 was added to the group
      final scene = container.read(canvasControllerProvider).scene;
      expect(scene.groups[groupId], contains('arc-1'));
      expect(find.text('Group 1 (3)'), findsOneWidget);
    });
  });
}
