import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';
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

    return Container(
      width: WorkbenchMetrics.panelWidth,
      constraints: BoxConstraints(maxHeight: WorkbenchMetrics.layersMaxHeight),
      decoration: BoxDecoration(
        color: isDark ? WorkbenchColors.layersDark : WorkbenchColors.layersLight,
        borderRadius: WorkbenchRadii.panel,
        border: Border.all(
          color: isDark ? WorkbenchColors.hairlineDark : WorkbenchColors.hairlineLight,
        ),
        boxShadow: const [
          BoxShadow(
            color: WorkbenchColors.shadow,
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
            onSelectAll: controller.selectAll,
            onToggleCollapse: widget.onToggleCollapse,
          ),
          const Divider(height: 1, color: WorkbenchColors.divider),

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
          const Divider(height: 1, color: WorkbenchColors.divider),
          _LayersFooter(
            canReorder: scene.selectedIds.isNotEmpty,
            onBringForward: controller.bringForward,
            onSendBackward: controller.sendBackward,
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
        color: isDark ? WorkbenchColors.inspectorDark : Colors.white,
        borderRadius: WorkbenchRadii.panel,
        border: Border.all(
          color: isDark ? WorkbenchColors.hairlineDark : WorkbenchColors.hairlineLight,
        ),
        boxShadow: const [
          BoxShadow(
            color: WorkbenchColors.shadowSoft,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Tooltip(
        message: 'Expand Layers Panel',
        child: InkWell(
          borderRadius: WorkbenchRadii.panel,
          onTap: onExpand,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: WorkbenchGaps.cozy, vertical: AppSpacing.s),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.layers, size: WorkbenchIcons.xl),

                if (objectCount > 0) ...[
                  WorkbenchGaps.vTight,
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: WorkbenchGaps.hair,
                    ),
                    decoration: const BoxDecoration(
                      color: WorkbenchColors.selectedNeutral,
                      borderRadius: WorkbenchRadii.control,
                    ),
                    child: Text(
                      '$objectCount',
                      style: const TextStyle(
                        fontSize: WorkbenchType.micro,
                        fontWeight: AppFontWeight.bold,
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
  final VoidCallback onSelectAll;
  final VoidCallback? onToggleCollapse;

  const _LayersHeader({
    required this.objectCount,
    required this.onSelectAll,
    this.onToggleCollapse,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasObjects = objectCount > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          const Icon(Icons.layers, size: WorkbenchIcons.m),
          WorkbenchGaps.hTight,
          const Text(
            'Layers',
            style: TextStyle(
              fontSize: WorkbenchType.subtitle,
              fontWeight: AppFontWeight.bold,
              letterSpacing: WorkbenchType.trackingTight,
            ),
          ),
          if (hasObjects) ...[
            WorkbenchGaps.hTight,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: const BoxDecoration(
                color: WorkbenchColors.countBadge,
                borderRadius: WorkbenchRadii.field,
              ),
              child: Text(
                '$objectCount',
                style: const TextStyle(
                  fontSize: WorkbenchType.micro,
                  fontWeight: AppFontWeight.semiBold,
                ),
              ),
            ),
          ],
          const Spacer(),
          // Select All Button (⌘A): the one home for select all
          _CompactHeaderButton(
            tooltip: 'Select All (⌘A)',
            icon: Icons.select_all_rounded,
            iconColor: hasObjects
                ? Theme.of(context).colorScheme.onSurface
                : WorkbenchColors.faintIcon,
            onTap: hasObjects ? onSelectAll : null,
          ),
          if (onToggleCollapse != null) ...[
            const SizedBox(width: WorkbenchGaps.tight),
            _CompactHeaderButton(
              tooltip: 'Collapse Layers Panel',
              icon: Icons.chevron_left_rounded,
              iconColor: WorkbenchColors.muted,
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
        borderRadius: WorkbenchRadii.base,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minWidth: WorkbenchMetrics.rowCompact,
            minHeight: WorkbenchMetrics.rowCompact,
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(AppSpacing.xxs),
          child: Icon(icon, size: WorkbenchIcons.m, color: iconColor),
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
        showSelectionBox: scene.selectedIds.isNotEmpty,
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
            showSelectionBox: scene.selectedIds.isNotEmpty,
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
            showSelectionBox: scene.selectedIds.isNotEmpty,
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
              margin: const EdgeInsets.symmetric(horizontal: WorkbenchGaps.cozy, vertical: WorkbenchGaps.tight),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              decoration: BoxDecoration(
                color: WorkbenchColors.groupDropFill,
                borderRadius: WorkbenchRadii.chip,
                border: Border.all(color: WorkbenchColors.accent, width: WorkbenchBorders.medium),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.arrow_downward_rounded,
                    size: WorkbenchIcons.s,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  AppSpacing.hXXS,
                  Text(
                    'Drop here to move out of group',
                    style: TextStyle(
                      fontSize: WorkbenchType.body,
                      fontWeight: AppFontWeight.bold,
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

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      itemCount: items.length,
      itemBuilder: (context, index) => items[index],
    );
  }
}

class _EmptyLayersNotice extends StatelessWidget {
  const _EmptyLayersNotice();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(WorkbenchGaps.roomy),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.layers_clear_outlined,
              size: WorkbenchIcons.feature,
              color: WorkbenchColors.dotRing,
            ),
            WorkbenchGaps.vCozy,
            Text(
              'No Layers',
              style: TextStyle(fontSize: WorkbenchType.subtitle, fontWeight: AppFontWeight.semiBold),
            ),
            AppSpacing.vXXS,
            Text(
              'Draw shapes to create layers',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: WorkbenchType.body, color: WorkbenchColors.muted),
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
  final VoidCallback onDelete;

  const _LayersFooter({
    required this.canReorder,
    required this.onBringForward,
    required this.onSendBackward,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: WorkbenchGaps.tight),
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
