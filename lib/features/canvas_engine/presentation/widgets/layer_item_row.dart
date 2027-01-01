import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

/// Interactive row representing a single canvas layer in the hierarchy tree.
///
/// Features grab-and-drag capability for reordering layers and moving
/// into/out of groups, modifier-aware selection, and quick visibility/lock controls.
class LayerItemRow extends StatelessWidget {
  final CanvasObject object;
  final bool isIndented;
  final int depth;
  final bool isSelected;
  final bool isHidden;
  final bool isLocked;
  final bool showSelectionBox;
  final void Function(bool additive) onSelect;
  final VoidCallback onToggleVisibility;
  final VoidCallback onToggleLock;
  final void Function(String draggedId, bool placeAbove)? onReorder;

  const LayerItemRow({
    super.key,
    required this.object,
    this.isIndented = false,
    int? depth,
    required this.isSelected,
    required this.isHidden,
    required this.isLocked,
    this.showSelectionBox = false,
    required this.onSelect,
    required this.onToggleVisibility,
    required this.onToggleLock,
    this.onReorder,
  }) : depth = depth ?? (isIndented ? 1 : 0);

  String _resolveTitle(CanvasObject obj) {
    if (obj is RectangleObject) return 'Rectangle';
    if (obj is CircleObject) return 'Circle';
    if (obj is LineObject) return 'Line';
    if (obj is ArcObject) return 'Arc';
    if (obj is PathObject) return 'Vector Path';
    return 'Layer';
  }

  IconData _resolveIcon(CanvasObject obj) {
    if (obj is RectangleObject) return Icons.crop_square_rounded;
    if (obj is CircleObject) return Icons.circle_outlined;
    if (obj is LineObject) return Icons.horizontal_rule_rounded;
    if (obj is ArcObject) return Icons.pie_chart_outline_rounded;
    if (obj is PathObject) return Icons.gesture_rounded;
    return Icons.widgets_outlined;
  }

  Color _resolveColor(CanvasObject obj) {
    return obj.paintConfig.color;
  }

  /// Compact size summary so same-type layers stay distinguishable.
  String _describeSize(CanvasObject obj) {
    if (obj is CircleObject) return 'R ${obj.radius.round()}';
    if (obj is RectangleObject) {
      return '${obj.size.width.round()}×${obj.size.height.round()}';
    }
    if (obj is ArcObject) {
      return '${obj.size.width.round()}×${obj.size.height.round()}';
    }
    if (obj is LineObject) {
      return '${(obj.end - obj.position).distance.round()}px';
    }
    return '${obj.bounds.width.round()}×${obj.bounds.height.round()}';
  }

  bool _isAdditiveModifierPressed() {
    try {
      final kb = HardwareKeyboard.instance;
      return kb.isShiftPressed ||
          kb.isMetaPressed ||
          kb.isControlPressed ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.shiftLeft) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.shiftRight) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.metaLeft) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.metaRight) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.controlLeft) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.controlRight);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color previewColor = _resolveColor(object);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget rowContent(bool isDropHovered) {
      // Single neutral selected marking. Lime marks the drop target only.
      final Color activeFill = isSelected
          ? WorkbenchColors.selectedNeutral
          : (isDropHovered
                ? (isDark ? WorkbenchColors.dropHoverDark : WorkbenchColors.dropHoverLight)
                : Colors.transparent);

      return Container(
        margin: EdgeInsets.fromLTRB(
          depth > 0 ? (8.0 + depth * 14.0) : 6.0,
          1,
          6,
          1,
        ),
        constraints: const BoxConstraints(
          minHeight: WorkbenchMetrics.rowCompact,
        ),
        decoration: BoxDecoration(
          color: activeFill,
          borderRadius: WorkbenchRadii.chip,
          border: isDropHovered
              ? const Border(
                  bottom: BorderSide(color: WorkbenchColors.accent, width: WorkbenchBorders.selectionEdge),
                )
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: WorkbenchRadii.chip,
            onTap: () => onSelect(_isAdditiveModifierPressed()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: WorkbenchGaps.tight, vertical: AppSpacing.xxs),
              child: Row(
                children: [
                  // Multi-select Checkbox button: only while selecting
                  if (showSelectionBox) ...[
                    Tooltip(
                      message: isSelected ? 'Deselect Layer' : 'Add to Selection',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelect(true),
                        child: Padding(
                          padding: const EdgeInsets.all(WorkbenchGaps.hair),
                          child: Icon(
                            isSelected
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: WorkbenchIcons.s,
                            color: isSelected
                                ? Theme.of(context).colorScheme.onSurface
                                : WorkbenchColors.checkboxIdle,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: WorkbenchBorders.selectionRail),
                  ],

                  // Shape type icon
                  Icon(
                    _resolveIcon(object),
                    size: WorkbenchIcons.s,
                    color: isHidden ? WorkbenchColors.muted : null,
                  ),
                  WorkbenchGaps.hTight,

                  // Color Preview Dot
                  Container(
                    width: WorkbenchMetrics.layerDot,
                    height: WorkbenchMetrics.layerDot,
                    decoration: BoxDecoration(
                      color: previewColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: WorkbenchColors.dotRing),
                    ),
                  ),
                  WorkbenchGaps.hTight,

                  // Layer Label
                  Expanded(
                    child: Text(
                      '${_resolveTitle(object)} · ${_describeSize(object)}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: WorkbenchType.subtitle,
                        fontWeight: isSelected
                            ? AppFontWeight.semiBold
                            : AppFontWeight.regular,
                        color: isHidden ? WorkbenchColors.muted : null,
                        decoration: isHidden
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),

                  // Drag indicator affordance (subtle handle)
                  const Icon(
                    Icons.drag_indicator_rounded,
                    size: WorkbenchIcons.s,
                    color: WorkbenchColors.faintIcon,
                  ),
                  AppSpacing.hXXS,

                  // Visibility Toggle
                  Tooltip(
                    message: isHidden ? 'Show Layer' : 'Hide Layer',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggleVisibility,
                      child: Padding(
                        padding: const EdgeInsets.all(WorkbenchGaps.hair),
                        child: Icon(
                          isHidden
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: WorkbenchIcons.s,
                          color: isHidden ? WorkbenchColors.muted : null,
                        ),
                      ),
                    ),
                  ),
                  AppSpacing.hXXS,

                  // Lock Toggle
                  Tooltip(
                    message: isLocked ? 'Unlock Layer' : 'Lock Layer',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggleLock,
                      child: Padding(
                        padding: const EdgeInsets.all(WorkbenchGaps.hair),
                        child: Icon(
                          isLocked
                              ? Icons.lock_outline_rounded
                              : Icons.lock_open_rounded,
                          size: WorkbenchIcons.s,
                          color: isLocked ? Colors.amberAccent : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Draggable feedback pill
    final feedbackWidget = Material(
      elevation: 10,
      borderRadius: WorkbenchRadii.field,
      color: isDark ? WorkbenchColors.selectedMenuDark : Colors.white,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: AppSpacing.xs),
        decoration: BoxDecoration(
          borderRadius: WorkbenchRadii.field,
          border: Border.all(color: WorkbenchColors.divider, width: WorkbenchBorders.medium),
          boxShadow: const [
            BoxShadow(
              color: WorkbenchColors.scrim,
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _resolveIcon(object),
              size: WorkbenchIcons.m,
            ),
            AppSpacing.hXS,
            Text(
              _resolveTitle(object),
              style: TextStyle(
                fontSize: WorkbenchType.body,
                fontWeight: AppFontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );

    return Draggable<String>(
      data: object.id,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: feedbackWidget,
      childWhenDragging: Opacity(opacity: 0.3, child: rowContent(false)),
      child: DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != object.id,
        onAcceptWithDetails: (details) {
          onReorder?.call(details.data, false);
        },
        builder: (context, candidateData, rejectedData) {
          final isHovered = candidateData.isNotEmpty;
          return rowContent(isHovered);
        },
      ),
    );
  }
}
