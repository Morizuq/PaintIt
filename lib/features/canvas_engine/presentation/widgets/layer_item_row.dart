import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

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
      final Color activeFill = isSelected
          ? (isDark ? const Color(0x1CB9FF66) : const Color(0x1470E000))
          : (isDropHovered
                ? (isDark ? const Color(0x15FFFFFF) : const Color(0x0C000000))
                : Colors.transparent);

      return Container(
        margin: EdgeInsets.fromLTRB(
          depth > 0 ? (8.0 + depth * 14.0) : 6.0,
          1,
          6,
          1,
        ),
        decoration: BoxDecoration(
          color: activeFill,
          borderRadius: BorderRadius.circular(6),
          border: isDropHovered
              ? const Border(
                  bottom: BorderSide(color: Color(0xFFB9FF66), width: 2),
                )
              : (isSelected
                    ? const Border(
                        left: BorderSide(color: Color(0xFFB9FF66), width: 3),
                      )
                    : null),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => onSelect(_isAdditiveModifierPressed()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: [
                  // Multi-select Checkbox button
                  Tooltip(
                    message: isSelected ? 'Deselect Layer' : 'Add to Selection',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(true),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          isSelected
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 14,
                          color: isSelected
                              ? const Color(0xFFB9FF66)
                              : const Color(0x35808080),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),

                  // Shape type icon
                  Icon(
                    _resolveIcon(object),
                    size: 14,
                    color: isHidden ? Colors.grey : null,
                  ),
                  const SizedBox(width: 6),

                  // Color Preview Dot
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: previewColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0x40808080)),
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Layer Label
                  Expanded(
                    child: Text(
                      _resolveTitle(object),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: isHidden ? Colors.grey : null,
                        decoration: isHidden
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),

                  // Drag indicator affordance (subtle handle)
                  const Icon(
                    Icons.drag_indicator_rounded,
                    size: 13,
                    color: Color(0x30808080),
                  ),
                  const SizedBox(width: 4),

                  // Visibility Toggle
                  Tooltip(
                    message: isHidden ? 'Show Layer' : 'Hide Layer',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggleVisibility,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          isHidden
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 13,
                          color: isHidden ? Colors.grey : null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),

                  // Lock Toggle
                  Tooltip(
                    message: isLocked ? 'Unlock Layer' : 'Lock Layer',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggleLock,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          isLocked
                              ? Icons.lock_outline_rounded
                              : Icons.lock_open_rounded,
                          size: 13,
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
      borderRadius: BorderRadius.circular(8),
      color: isDark ? const Color(0xF0181A20) : Colors.white,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFB9FF66), width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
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
              size: 15,
              color: const Color(0xFFB9FF66),
            ),
            const SizedBox(width: 8),
            Text(
              _resolveTitle(object),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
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
