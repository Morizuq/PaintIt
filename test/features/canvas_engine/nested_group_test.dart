import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/group_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/ungroup_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/group_header_row.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/layers_panel.dart';

void main() {
  group('Hierarchical Nested Groups & Subgroups', () {
    late CircleObject dagger;
    late RectangleObject crossbar;
    late RectangleObject letterT;
    late RectangleObject letterE;
    late RectangleObject letterS;

    setUp(() {
      crossbar = RectangleObject(
        id: 'crossbar',
        position: const Offset(100, 50),
        size: const Size(80, 15),
      );
      dagger = const CircleObject(
        id: 'dagger',
        position: Offset(140, 80),
        radius: 12,
      );
      letterT = RectangleObject(
        id: 'letter_t',
        position: const Offset(80, 140),
        size: const Size(20, 20),
      );
      letterE = RectangleObject(
        id: 'letter_e',
        position: const Offset(110, 140),
        size: const Size(20, 20),
      );
      letterS = RectangleObject(
        id: 'letter_s',
        position: const Offset(140, 140),
        size: const Size(20, 20),
      );
    });

    test(
      'CanvasScene recursively resolves leaf objects across arbitrary subgroup depth',
      () {
        final scene = CanvasScene(
          objects: [crossbar, dagger, letterT, letterE, letterS],
          groups: {
            'emblem_group': {'crossbar', 'dagger'},
            'wordmark_group': {'letter_t', 'letter_e', 'letter_s'},
            'tesla_root_group': {'emblem_group', 'wordmark_group'},
          },
        );

        expect(scene.isSubgroup('emblem_group'), isTrue);
        expect(scene.isSubgroup('wordmark_group'), isTrue);
        expect(scene.isTopLevelGroup('tesla_root_group'), isTrue);
        expect(scene.isSubgroup('tesla_root_group'), isFalse);

        expect(
          scene.resolveLeafObjectIds('emblem_group'),
          equals({'crossbar', 'dagger'}),
        );
        expect(
          scene.resolveLeafObjectIds('wordmark_group'),
          equals({'letter_t', 'letter_e', 'letter_s'}),
        );
        expect(
          scene.resolveLeafObjectIds('tesla_root_group'),
          equals({'crossbar', 'dagger', 'letter_t', 'letter_e', 'letter_s'}),
        );
        expect(scene.getRootGroupId('letter_s'), equals('tesla_root_group'));
        expect(scene.getParentGroupId('letter_s'), equals('wordmark_group'));
      },
    );

    test(
      'Hierarchical multi-level drill-down selection operates smoothly on canvas',
      () {
        final scene = CanvasScene(
          objects: [crossbar, dagger, letterT, letterE, letterS],
          groups: {
            'emblem_group': {'crossbar', 'dagger'},
            'wordmark_group': {'letter_t', 'letter_e', 'letter_s'},
            'tesla_root_group': {'emblem_group', 'wordmark_group'},
          },
          selectedIds: {},
          viewport: const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
        );

        // 1. Initial click on unselected leaf: selects entire root group
        final unselectedMembers = scene.getGroupMembers('letter_t');
        expect(
          unselectedMembers,
          equals({'crossbar', 'dagger', 'letter_t', 'letter_e', 'letter_s'}),
        );

        // 2. Root group is selected: second click drills down to immediate subgroup (wordmark)
        final sceneWithRootSelected = scene.copyWith(
          selectedIds: unselectedMembers,
        );
        final drilledMembers = sceneWithRootSelected.getGroupMembers(
          'letter_t',
        );
        expect(drilledMembers, equals({'letter_t', 'letter_e', 'letter_s'}));

        // 3. Subgroup is selected: third click isolates individual leaf letter
        final sceneWithSubgroupSelected = scene.copyWith(
          selectedIds: drilledMembers,
        );
        final leafIsolatedMembers = sceneWithSubgroupSelected.getGroupMembers(
          'letter_t',
        );
        expect(leafIsolatedMembers, equals({'letter_t'}));
      },
    );

    test(
      'GroupObjectsCommand nests into common parent group and supports undo/redo',
      () {
        final initialScene = CanvasScene(
          objects: [crossbar, dagger, letterT, letterE, letterS],
          groups: {
            'tesla_root_group': {
              'crossbar',
              'dagger',
              'letter_t',
              'letter_e',
              'letter_s',
            },
          },
        );

        // Group the 3 wordmark letters into a subgroup
        const command = GroupObjectsCommand(
          groupId: 'wordmark_subgroup',
          memberIds: {'letter_t', 'letter_e', 'letter_s'},
        );

        final executedScene = command.execute(initialScene);
        expect(executedScene.groups.length, equals(2));
        expect(
          executedScene.groups['wordmark_subgroup'],
          equals({'letter_t', 'letter_e', 'letter_s'}),
        );
        expect(
          executedScene.groups['tesla_root_group'],
          equals({'crossbar', 'dagger', 'wordmark_subgroup'}),
        );

        // Undo restores members back directly into tesla_root_group
        final undoneScene = command.undo(executedScene);
        expect(undoneScene.groups.length, equals(1));
        expect(
          undoneScene.groups['tesla_root_group'],
          equals({'crossbar', 'dagger', 'letter_t', 'letter_e', 'letter_s'}),
        );
      },
    );

    test(
      'UngroupObjectsCommand dissolves subgroup and hoists members to parent group',
      () {
        final nestedScene = CanvasScene(
          objects: [crossbar, dagger, letterT, letterE, letterS],
          groups: {
            'wordmark_subgroup': {'letter_t', 'letter_e', 'letter_s'},
            'tesla_root_group': {'crossbar', 'dagger', 'wordmark_subgroup'},
          },
        );

        final ungroupCommand = UngroupObjectsCommand(
          removedGroups: {
            'wordmark_subgroup': {'letter_t', 'letter_e', 'letter_s'},
          },
        );

        final executedScene = ungroupCommand.execute(nestedScene);
        expect(executedScene.groups.length, equals(1));
        expect(
          executedScene.groups['tesla_root_group'],
          equals({'crossbar', 'dagger', 'letter_t', 'letter_e', 'letter_s'}),
        );

        // Undo restores the subgroup
        final undoneScene = ungroupCommand.undo(executedScene);
        expect(undoneScene.groups.length, equals(2));
        expect(
          undoneScene.groups['tesla_root_group'],
          equals({'crossbar', 'dagger', 'wordmark_subgroup'}),
        );
      },
    );

    testWidgets('LayersPanel renders nested subgroups with indentation depth', (
      tester,
    ) async {
      final container = ProviderContainer();
      final controller = container.read(canvasControllerProvider.notifier);

      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [crossbar, dagger, letterT, letterE, letterS],
        ),
      );

      // Build 2-tier hierarchy
      controller.executeCommand(
        const GroupObjectsCommand(
          groupId: 'wordmark_subgroup',
          memberIds: {'letter_t', 'letter_e', 'letter_s'},
        ),
      );
      controller.renameGroup('wordmark_subgroup', 'Wordmark');

      controller.executeCommand(
        const GroupObjectsCommand(
          groupId: 'emblem_subgroup',
          memberIds: {'crossbar', 'dagger'},
        ),
      );
      controller.renameGroup('emblem_subgroup', 'Emblem');

      controller.executeCommand(
        const GroupObjectsCommand(
          groupId: 'tesla_main',
          memberIds: {'emblem_subgroup', 'wordmark_subgroup'},
        ),
      );
      controller.renameGroup('tesla_main', 'Tesla');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: LayersPanel())),
        ),
      );
      await tester.pumpAndSettle();

      // Top-level folder "Tesla" should be present
      expect(find.textContaining('Tesla'), findsOneWidget);
      // Subgroup folders "Emblem" and "Wordmark" should be rendered
      expect(find.textContaining('Emblem'), findsOneWidget);
      expect(find.textContaining('Wordmark'), findsOneWidget);

      final groupHeaders = tester
          .widgetList<GroupHeaderRow>(find.byType(GroupHeaderRow))
          .toList();
      expect(groupHeaders.length, equals(3));

      // Root header has depth 0, child headers have depth 1
      final rootHeader = groupHeaders.firstWhere(
        (h) => h.groupId == 'tesla_main',
      );
      expect(rootHeader.depth, equals(0));

      final emblemHeader = groupHeaders.firstWhere(
        (h) => h.groupId == 'emblem_subgroup',
      );
      expect(emblemHeader.depth, equals(1));

      final wordmarkHeader = groupHeaders.firstWhere(
        (h) => h.groupId == 'wordmark_subgroup',
      );
      expect(wordmarkHeader.depth, equals(1));

      // Test moveGroupToGroup: nest a free group into another group
      controller.executeCommand(
        AddObjectsCommand(
          addedObjects: [
            RectangleObject(
              id: 'badge_bg',
              position: Offset.zero,
              size: const Size(100, 100),
            ),
          ],
        ),
      );
      controller.executeCommand(
        const GroupObjectsCommand(
          groupId: 'badge_container',
          memberIds: {'badge_bg'},
        ),
      );
      controller.moveGroupToGroup('tesla_main', 'badge_container');
      expect(
        controller.state.scene.groups['badge_container'],
        contains('tesla_main'),
      );
      expect(controller.state.scene.isSubgroup('tesla_main'), isTrue);

      // Test removeEntityFromGroup: promote tesla_main back to top level
      controller.removeEntityFromGroup('group:tesla_main');
      expect(
        controller.state.scene.groups['badge_container'],
        isNot(contains('tesla_main')),
      );
      expect(controller.state.scene.isTopLevelGroup('tesla_main'), isTrue);

      // Test idempotency: selecting an existing group's exact members rejects creating redundant wrapper
      controller.selectGroup('wordmark_subgroup');
      final groupCountBefore = controller.state.scene.groups.length;
      final success = controller.groupSelected();
      expect(success, isFalse);
      expect(controller.state.scene.groups.length, equals(groupCountBefore));
      expect(
        controller.state.statusNotice,
        contains('Selection is already grouped'),
      );

      container.dispose();
    });
  });
}
