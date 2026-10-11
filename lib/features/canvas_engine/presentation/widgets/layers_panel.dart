import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'group_header_row.dart';
import 'layer_item_row.dart';

/// Floating side panel presenting a Figma/Photoshop-style layer hierarchy tree,
/// drag-and-drop layer reordering and reparenting, group management and renaming,
/// z-ordering, layer visibility toggles, and lock controls.
class LayersPanel extends ConsumerStatefulWidget {
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;

  const LayersPanel({
    super.key,
    this.isCollapsed = false,
    this.onToggleCollapse,
  });

  @override
  ConsumerState<LayersPanel> createState() => _LayersPanelState();
}

class _LayersPanelState extends ConsumerState<LayersPanel> {
  final Set<String> _collapsedGroupIds = {};

  void _toggleGroupExpansion(String groupId) {
    setState(() {
      if (_collapsedGroupIds.contains(groupId)) {
        _collapsedGroupIds.remove(groupId);
      } else {
        _collapsedGroupIds.add(groupId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scene = ref.watch(canvasControllerProvider.select((s) => s.scene));
    final controller = ref.read(canvasControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (widget.isCollapsed) {
      return _CollapsedLayersPill(
        objectCount: scene.objects.length,
        onExpand: widget.onToggleCollapse,
      );
    }

    final bool canGroup = scene.selectedIds.length >= 2;
    final bool canUngroup = scene.groups.values.any(
      (members) => members.any(scene.selectedIds.contains),
    );

    return Container(
      width: 260,
      constraints: const BoxConstraints(maxHeight: 580),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xF0111318) : const Color(0xF8FFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar
          _LayersHeader(
            objectCount: scene.objects.length,
            groupCount: scene.groups.length,
            canGroup: canGroup,
            canUngroup: canUngroup,
            onGroup: controller.groupSelected,
            onUngroup: controller.ungroupSelected,
            onSelectAll: controller.selectAll,
            onToggleCollapse: widget.onToggleCollapse,
          ),
          if (scene.objects.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              color: const Color(0x0C808080),
              child: const Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 11,
                    color: Colors.grey,
                  ),
                  SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Drag layers into groups or to reorder',
                      style: TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 1, color: Color(0x1F808080)),

          // Layer Tree List
          Expanded(
            child: scene.objects.isEmpty
                ? const _EmptyLayersNotice()
                : _LayerHierarchyTree(
                    scene: scene,
                    collapsedGroupIds: _collapsedGroupIds,
                    onToggleGroupExpansion: _toggleGroupExpansion,
                    onSelectGroup: controller.selectGroup,
                    onSelectLayer: controller.selectLayer,
                    onToggleVisibility: controller.toggleVisibility,
                    onToggleLock: controller.toggleLock,
                    onToggleGroupVisibility: controller.toggleGroupVisibility,
                    onToggleGroupLock: controller.toggleGroupLock,
                    onUngroup: controller.ungroupSelected,
                    onRenameGroup: controller.renameGroup,
                    onMoveToGroup: (draggedId, targetGroupId) {
                      controller.moveEntityToGroup(draggedId, targetGroupId);
                      setState(() {
                        _collapsedGroupIds.remove(targetGroupId);
                      });
                    },
                    onRemoveFromGroup: controller.removeEntityFromGroup,
                    onReorderLayer: (draggedId, targetId, placeAbove) {
                      controller.reorderLayer(
                        draggedId: draggedId,
                        targetId: targetId,
                        placeAbove: placeAbove,
                      );
                    },
                  ),
          ),

          // Footer Quick Ordering Actions
          const Divider(height: 1, color: Color(0x1F808080)),
          _LayersFooter(
            canReorder: scene.selectedIds.isNotEmpty,
            onBringForward: controller.bringForward,
            onSendBackward: controller.sendBackward,
            onSelectAll: controller.selectAll,
            onDelete: controller.deleteSelected,
          ),
        ],
      ),
    );
  }
}

class _CollapsedLayersPill extends StatelessWidget {
  final int objectCount;
  final VoidCallback? onExpand;

  const _CollapsedLayersPill({required this.objectCount, this.onExpand});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111318) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Tooltip(
        message: 'Expand Layers Panel',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onExpand,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.layers, size: 20),

                if (objectCount > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFB9FF66),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$objectCount',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LayersHeader extends StatelessWidget {
  final int objectCount;
  final int groupCount;
  final bool canGroup;
  final bool canUngroup;
  final VoidCallback onGroup;
  final VoidCallback onUngroup;
  final VoidCallback onSelectAll;
  final VoidCallback? onToggleCollapse;

  const _LayersHeader({
    required this.objectCount,
    required this.groupCount,
    required this.canGroup,
    required this.canUngroup,
    required this.onGroup,
    required this.onUngroup,
    required this.onSelectAll,
    this.onToggleCollapse,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          const Icon(Icons.layers, size: 15, color: Color(0xFFB9FF66)),
          const SizedBox(width: 6),
          const Text(
            'Layers',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          if (objectCount > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: const Color(0x22808080),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$objectCount',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const Spacer(),
          // Select All Button (⌘A)
          _CompactHeaderButton(
            tooltip: 'Select All (⌘A)',
            icon: Icons.select_all_rounded,
            iconColor: objectCount > 0
                ? const Color(0xFFB9FF66)
                : const Color(0x30808080),
            onTap: objectCount > 0 ? onSelectAll : null,
          ),
          const SizedBox(width: 2),
          // Group Selection Button (⌘G)
          _CompactHeaderButton(
            tooltip: 'Group Selection (⌘G)',
            icon: Icons.workspaces_rounded,
            iconColor: canGroup
                ? const Color(0xFFB9FF66)
                : const Color(0x30808080),
            onTap: canGroup ? onGroup : null,
          ),
          const SizedBox(width: 2),
          // Ungroup Selection Button (⌘⇧G)
          _CompactHeaderButton(
            tooltip: 'Ungroup (⌘⇧G)',
            icon: Icons.workspaces_outline,
            iconColor: canUngroup
                ? Colors.amberAccent
                : const Color(0x30808080),
            onTap: canUngroup ? onUngroup : null,
          ),
          if (onToggleCollapse != null) ...[
            const SizedBox(width: 2),
            _CompactHeaderButton(
              tooltip: 'Collapse Layers Panel',
              icon: Icons.chevron_left_rounded,
              iconColor: Colors.grey,
              onTap: onToggleCollapse,
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactHeaderButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color iconColor;
  final VoidCallback? onTap;

  const _CompactHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.iconColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 16, color: iconColor),
        ),
      ),
    );
  }
}

class _LayerHierarchyTree extends StatelessWidget {
  final CanvasScene scene;
  final Set<String> collapsedGroupIds;
  final ValueChanged<String> onToggleGroupExpansion;
  final ValueChanged<String> onSelectGroup;
  final void Function(String objectId, {bool additive}) onSelectLayer;
  final ValueChanged<String> onToggleVisibility;
  final ValueChanged<String> onToggleLock;
  final ValueChanged<String> onToggleGroupVisibility;
  final ValueChanged<String> onToggleGroupLock;
  final VoidCallback onUngroup;
  final void Function(String groupId, String newName) onRenameGroup;
  final void Function(String objectId, String targetGroupId) onMoveToGroup;
  final ValueChanged<String> onRemoveFromGroup;
  final void Function(String draggedId, String targetId, bool placeAbove)
  onReorderLayer;

  const _LayerHierarchyTree({
    required this.scene,
    required this.collapsedGroupIds,
    required this.onToggleGroupExpansion,
    required this.onSelectGroup,
    required this.onSelectLayer,
    required this.onToggleVisibility,
    required this.onToggleLock,
    required this.onToggleGroupVisibility,
    required this.onToggleGroupLock,
    required this.onUngroup,
    required this.onRenameGroup,
    required this.onMoveToGroup,
    required this.onRemoveFromGroup,
    required this.onReorderLayer,
  });

  void _renderGroup(
    String groupId,
    int depth,
    List<Widget> items,
    List<CanvasObject> reversedObjects,
    Map<String, int> groupNumberMap,
    Set<String> renderedGroupIds,
  ) {
    if (renderedGroupIds.contains(groupId)) return;
    renderedGroupIds.add(groupId);

    final Set<String> groupDirectMembers = scene.groups[groupId] ?? const {};
    final Set<String> leafIds = scene.resolveLeafObjectIds(groupId);

    final bool isGroupSelected =
        leafIds.isNotEmpty && leafIds.every(scene.selectedIds.contains);
    final bool isGroupPartiallySelected =
        !isGroupSelected && leafIds.any(scene.selectedIds.contains);
    final bool isGroupCollapsed = collapsedGroupIds.contains(groupId);
    final bool isGroupHidden =
        leafIds.isNotEmpty && leafIds.every(scene.hiddenIds.contains);
    final bool isGroupLocked =
        leafIds.isNotEmpty && leafIds.every(scene.lockedIds.contains);

    items.add(
      GroupHeaderRow(
        key: ValueKey(groupId),
        groupId: groupId,
        groupName: scene.getGroupName(
          groupId,
          groupNumberMap[groupId] ?? 1,
        ),
        memberCount: leafIds.length,
        depth: depth,
        isSelected: isGroupSelected,
        isPartiallySelected: isGroupPartiallySelected,
        isCollapsed: isGroupCollapsed,
        isHidden: isGroupHidden,
        isLocked: isGroupLocked,
        onToggleCollapse: () => onToggleGroupExpansion(groupId),
        onSelect: () => onSelectGroup(groupId),
        onToggleVisibility: () => onToggleGroupVisibility(groupId),
        onToggleLock: () => onToggleGroupLock(groupId),
        onUngroup: onUngroup,
        onRename: (newName) => onRenameGroup(groupId, newName),
        onAcceptDrop: (draggedId) => onMoveToGroup(draggedId, groupId),
      ),
    );

    if (!isGroupCollapsed) {
      // 1. Render child subgroups first
      for (final memberId in groupDirectMembers) {
        if (scene.groups.containsKey(memberId)) {
          _renderGroup(
            memberId,
            depth + 1,
            items,
            reversedObjects,
            groupNumberMap,
            renderedGroupIds,
          );
        }
      }

      // 2. Render direct member objects
      final List<CanvasObject> directObjects = reversedObjects
          .where((o) =>
              groupDirectMembers.contains(o.id) &&
              !scene.groups.containsKey(o.id))
          .toList();

      for (final member in directObjects) {
        items.add(
          LayerItemRow(
            key: ValueKey(member.id),
            object: member,
            isIndented: true,
            depth: depth + 1,
            isSelected: scene.selectedIds.contains(member.id),
            isHidden: scene.hiddenIds.contains(member.id),
            isLocked: scene.lockedIds.contains(member.id),
            onSelect: (additive) =>
                onSelectLayer(member.id, additive: additive),
            onToggleVisibility: () => onToggleVisibility(member.id),
            onToggleLock: () => onToggleLock(member.id),
            onReorder: (draggedId, placeAbove) =>
                onReorderLayer(draggedId, member.id, placeAbove),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Reverse z-order: highest z-index object rendered at the top of the list
    final List<CanvasObject> reversedObjects = scene.objects.reversed.toList();
    final Set<String> renderedGroupIds = {};
    final List<Widget> items = [];

    int groupDisplayIndex = 1;
    final Map<String, int> groupNumberMap = {};
    for (final key in scene.groups.keys) {
      groupNumberMap[key] = groupDisplayIndex++;
    }

    for (final object in reversedObjects) {
      if (scene.isGrouped(object.id)) {
        final String rootGroupId = scene.getRootGroupId(object.id);
        if (!renderedGroupIds.contains(rootGroupId)) {
          _renderGroup(
            rootGroupId,
            0,
            items,
            reversedObjects,
            groupNumberMap,
            renderedGroupIds,
          );
        }
      } else {
        // Ungrouped layer item
        items.add(
          LayerItemRow(
            key: ValueKey(object.id),
            object: object,
            isIndented: false,
            depth: 0,
            isSelected: scene.selectedIds.contains(object.id),
            isHidden: scene.hiddenIds.contains(object.id),
            isLocked: scene.lockedIds.contains(object.id),
            onSelect: (additive) =>
                onSelectLayer(object.id, additive: additive),
            onToggleVisibility: () => onToggleVisibility(object.id),
            onToggleLock: () => onToggleLock(object.id),
            onReorder: (draggedId, placeAbove) =>
                onReorderLayer(draggedId, object.id, placeAbove),
          ),
        );
      }
    }

    // Bottom drop zone for moving items out of groups (ungrouping)
    items.add(
      DragTarget<String>(
        onWillAcceptWithDetails: (details) {
          final id = details.data;
          final cleanId = id.startsWith('group:') ? id.substring(6) : id;
          if (cleanId.isEmpty) return false;
          if (scene.groups.containsKey(cleanId)) {
            return scene.isSubgroup(cleanId);
          }
          return scene.isGrouped(cleanId);
        },
        onAcceptWithDetails: (details) {
          onRemoveFromGroup(details.data);
        },
        builder: (context, candidateData, rejectedData) {
          if (candidateData.isNotEmpty) {
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0x20B9FF66),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFB9FF66), width: 1.5),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.arrow_downward_rounded,
                    size: 14,
                    color: Color(0xFFB9FF66),
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Drop here to move out of group',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB9FF66),
                    ),
                  ),
                ],
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: items,
    );
  }
}

class _EmptyLayersNotice extends StatelessWidget {
  const _EmptyLayersNotice();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.layers_clear_outlined,
              size: 32,
              color: Color(0x40808080),
            ),
            SizedBox(height: 10),
            Text(
              'No Layers',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            SizedBox(height: 4),
            Text(
              'Draw shapes to create layers',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

class _LayersFooter extends StatelessWidget {
  final bool canReorder;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;
  final VoidCallback onSelectAll;
  final VoidCallback onDelete;

  const _LayersFooter({
    required this.canReorder,
    required this.onBringForward,
    required this.onSendBackward,
    required this.onSelectAll,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Tooltip(
            message: 'Bring Forward (⌘])',
            child: IconButton(
              iconSize: 16,
              splashRadius: 14,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.arrow_upward_rounded),
              onPressed: canReorder ? onBringForward : null,
            ),
          ),
          Tooltip(
            message: 'Send Backward (⌘[)',
            child: IconButton(
              iconSize: 16,
              splashRadius: 14,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.arrow_downward_rounded),
              onPressed: canReorder ? onSendBackward : null,
            ),
          ),
          Tooltip(
            message: 'Select All (⌘A)',
            child: IconButton(
              iconSize: 16,
              splashRadius: 14,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.select_all_rounded),
              onPressed: onSelectAll,
            ),
          ),
          Tooltip(
            message: 'Delete Selected (Backspace)',
            child: IconButton(
              iconSize: 16,
              splashRadius: 14,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: canReorder ? onDelete : null,
            ),
          ),
        ],
      ),
    );
  }
}
