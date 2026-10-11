import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/transform_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/curve_morph_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/transform_engine.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_subpath_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/path_edit_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/keyboard_shortcuts_dialog.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/rotation_dial_widget.dart';
import 'package:paintit/shared/design_system/widgets/universal_color_picker.dart';

/// Floating inspector panel displaying and editing properties of the selected object.
class InspectorPanel extends ConsumerWidget {
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;

  const InspectorPanel({
    super.key,
    this.isCollapsed = false,
    this.onToggleCollapse,
  });

  static const List<Color> _swatches = [
    Color(0xFFB9FF66), // Electric Lime (Brand Accent)
    Color(0xFF8FD8FF), // Cyan
    Color(0xFFFFD166), // Yellow
    Color(0xFFFF6B7A), // Crimson
    Colors.white,
    Color(0xFF8A8A8E), // Slate
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scene = ref.watch(canvasControllerProvider.select((s) => s.scene));
    final controller = ref.read(canvasControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isCollapsed) {
      return Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF111318) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Tooltip(
          message: 'Expand Inspector Panel',
          child: IconButton(
            icon: const Icon(Icons.tune_rounded, size: 18),
            onPressed: onToggleCollapse,
          ),
        ),
      );
    }

    final CanvasObject? selected = scene.selectedObject;
    final int selectedCount = scene.selectedIds.length;
    final bool isMulti = selectedCount > 1;
    final bool hasGrouped = scene.selectedIds.any((id) => scene.isGrouped(id));

    String headerTitle = 'Canvas';
    String? headerSubtitle;
    if (isMulti) {
      headerTitle = hasGrouped ? 'Group' : 'Selection';
      headerSubtitle = '$selectedCount objects';
    } else if (selected != null) {
      headerTitle = _getObjectName(selected);
      headerSubtitle = selected.id;
    }

    final double maxHeight = (MediaQuery.sizeOf(context).height - 100).clamp(
      200.0,
      double.infinity,
    );

    return Container(
      width: 260,
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111318) : Colors.white,
        borderRadius: BorderRadius.circular(16),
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
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Text(
                        headerTitle,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (headerSubtitle != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            headerSubtitle,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onToggleCollapse != null)
                  Tooltip(
                    message: 'Collapse Inspector',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: onToggleCollapse,
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.chevron_right_rounded, size: 18),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0x1F808080)),
            const SizedBox(height: 12),

            // Quick Selection & Group Actions Bar (When items are selected)
            if (selectedCount > 0) ...[
              Row(
                children: [
                  if (hasGrouped) ...[
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.workspaces_outline,
                        label: 'Ungroup',
                        shortcut: '⌘⇧G',
                        onTap: controller.ungroupSelected,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ] else if (selectedCount >= 2) ...[
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.workspaces_rounded,
                        label: 'Group',
                        shortcut: '⌘G',
                        onTap: controller.groupSelected,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  _QuickIconActionButton(
                    icon: Icons.select_all_rounded,
                    tooltip: 'Select All (Cmd/Ctrl + A)',
                    onTap: controller.selectAll,
                  ),
                  const SizedBox(width: 6),
                  _QuickIconActionButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Delete (Backspace)',
                    onTap: controller.deleteSelected,
                    isDestructive: true,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0x1F808080)),
              const SizedBox(height: 12),
            ],

            if (selected == null) ...[
              _PropertyRow(label: 'Objects', value: '${scene.objects.length}'),
              _PropertyRow(
                label: 'Zoom',
                value: '${(scene.viewport.zoomScale * 100).round()}%',
              ),
              _PropertyRow(
                label: 'Pan X',
                value: scene.viewport.position.dx.toStringAsFixed(1),
              ),
              _PropertyRow(
                label: 'Pan Y',
                value: scene.viewport.position.dy.toStringAsFixed(1),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: scene.objects.isNotEmpty
                      ? controller.selectAll
                      : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFF282C35)
                          : const Color(0xFFE2E4E8),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.select_all_rounded, size: 14),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Select All',
                          style: TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '⌘A',
                        style: TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => KeyboardShortcutsDialog.show(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFF282C35)
                          : const Color(0xFFE2E4E8),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.keyboard, size: 14),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Shortcuts',
                          style: TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '⌘/',
                        style: TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              // Geometry Rows
              ..._buildGeometryRows(selected),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0x1F808080)),
              const SizedBox(height: 12),

              // Transform & Inversion Section
              ..._buildTransformSection(
                context,
                selected,
                controller,
                scene,
                ref,
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0x1F808080)),
              const SizedBox(height: 12),

              // Arc specific controls: Sweep Angle & Use Center
              if (selected is ArcObject) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Sweep Angle',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    Text(
                      '${(selected.sweepAngle * 180 / math.pi).round()}°',
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: (selected.sweepAngle * 180 / math.pi).clamp(
                    15.0,
                    360.0,
                  ),
                  min: 15.0,
                  max: 360.0,
                  activeColor: const Color(0xFFB9FF66),
                  onChanged: (val) {
                    final newObject = selected.copyWith(
                      sweepAngle: val * math.pi / 180.0,
                    );
                    controller.executeCommand(
                      UpdateObjectCommand(
                        oldObject: selected,
                        newObject: newObject,
                      ),
                    );
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Pie Wedge (Use Center)',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    Switch(
                      value: selected.useCenter,
                      activeThumbColor: const Color(0xFFB9FF66),
                      onChanged: (val) {
                        final newObject = selected.copyWith(useCenter: val);
                        controller.executeCommand(
                          UpdateObjectCommand(
                            oldObject: selected,
                            newObject: newObject,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],

              // Style: Fill vs Stroke (only for shapes with fill capability)
              if (selected is! LineObject) ...[
                const Text(
                  'Style',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                    textBaseline: TextBaseline.alphabetic,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _StyleToggleButton(
                      label: 'Stroke',
                      isSelected:
                          selected.paintConfig.paintingStyle ==
                          PaintingStyle.stroke,
                      onTap: () {
                        _updatePaint(
                          controller,
                          selected,
                          selected.paintConfig.copyWith(
                            paintingStyle: PaintingStyle.stroke,
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    _StyleToggleButton(
                      label: 'Fill',
                      isSelected:
                          selected.paintConfig.paintingStyle ==
                          PaintingStyle.fill,
                      onTap: () {
                        _updatePaint(
                          controller,
                          selected,
                          selected.paintConfig.copyWith(
                            paintingStyle: PaintingStyle.fill,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              // Stroke Width (if stroke)
              if (selected.paintConfig.paintingStyle ==
                  PaintingStyle.stroke) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Stroke Width',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    Text(
                      '${selected.paintConfig.strokeWidth.round()}px',
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: selected.paintConfig.strokeWidth.clamp(1.0, 20.0),
                  min: 1.0,
                  max: 20.0,
                  activeColor: const Color(0xFFB9FF66),
                  onChanged: (val) {
                    _updatePaint(
                      controller,
                      selected,
                      selected.paintConfig.copyWith(strokeWidth: val),
                    );
                  },
                ),
              ],

              // Color Palette Swatches
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Color',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey,
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      UniversalColorPicker.show(
                        context,
                        initialColor: selected.paintConfig.color,
                        onColorChanged: (newColor) {
                          _updatePaint(
                            controller,
                            selected,
                            selected.paintConfig.copyWith(color: newColor),
                          );
                        },
                      );
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: selected.paintConfig.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark ? Colors.white38 : Colors.black26,
                                width: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '#${(selected.paintConfig.color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.tune_rounded,
                            size: 13,
                            color: Colors.grey,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ..._swatches.map((color) {
                    final isSelected =
                        selected.paintConfig.color.toARGB32() ==
                        color.toARGB32();
                    return GestureDetector(
                      onTap: () {
                        _updatePaint(
                          controller,
                          selected,
                          selected.paintConfig.copyWith(color: color),
                        );
                      },
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? (isDark
                                      ? const Color(0xFFB9FF66)
                                      : const Color(0xFF0D99FF))
                                : const Color(0x33808080),
                            width: isSelected ? 2.5 : 1.0,
                          ),
                        ),
                      ),
                    );
                  }),
                  // Custom RGB / Universal Color Picker launcher
                  Tooltip(
                    message: 'Custom RGB / Color Picker',
                    child: GestureDetector(
                      onTap: () {
                        UniversalColorPicker.show(
                          context,
                          initialColor: selected.paintConfig.color,
                          onColorChanged: (newColor) {
                            _updatePaint(
                              controller,
                              selected,
                              selected.paintConfig.copyWith(color: newColor),
                            );
                          },
                        );
                      },
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const SweepGradient(
                            colors: [
                              Colors.red,
                              Colors.amber,
                              Colors.green,
                              Colors.cyan,
                              Colors.blue,
                              Colors.purple,
                              Colors.red,
                            ],
                          ),
                          border: Border.all(
                            color: isDark ? Colors.white30 : Colors.black26,
                            width: 1.5,
                          ),
                        ),
                        child: Center(
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark
                                  ? const Color(0xFF171920)
                                  : Colors.white,
                            ),
                            child: Icon(
                              Icons.colorize_rounded,
                              size: 8,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _getObjectName(CanvasObject obj) {
    if (obj is RectangleObject) return 'Rectangle';
    if (obj is CircleObject) return 'Circle';
    if (obj is LineObject) return 'Line';
    if (obj is ArcObject) return 'Arc';
    return 'Path';
  }

  List<Widget> _buildGeometryRows(CanvasObject obj) {
    if (obj is RectangleObject) {
      return [
        _PropertyRow(label: 'X', value: obj.position.dx.toStringAsFixed(1)),
        _PropertyRow(label: 'Y', value: obj.position.dy.toStringAsFixed(1)),
        _PropertyRow(label: 'Width', value: obj.size.width.toStringAsFixed(1)),
        _PropertyRow(
          label: 'Height',
          value: obj.size.height.toStringAsFixed(1),
        ),
      ];
    } else if (obj is CircleObject) {
      return [
        _PropertyRow(
          label: 'Center X',
          value: obj.position.dx.toStringAsFixed(1),
        ),
        _PropertyRow(
          label: 'Center Y',
          value: obj.position.dy.toStringAsFixed(1),
        ),
        _PropertyRow(label: 'Radius', value: obj.radius.toStringAsFixed(1)),
      ];
    } else if (obj is ArcObject) {
      return [
        _PropertyRow(label: 'X', value: obj.position.dx.toStringAsFixed(1)),
        _PropertyRow(label: 'Y', value: obj.position.dy.toStringAsFixed(1)),
        _PropertyRow(label: 'Width', value: obj.size.width.toStringAsFixed(1)),
        _PropertyRow(
          label: 'Height',
          value: obj.size.height.toStringAsFixed(1),
        ),
        _PropertyRow(
          label: 'Sweep',
          value: '${(obj.sweepAngle * 180 / math.pi).round()}°',
        ),
      ];
    } else if (obj is LineObject) {
      final double length = (obj.end - obj.position).distance;
      return [
        _PropertyRow(
          label: 'Start',
          value:
              '(${obj.position.dx.toStringAsFixed(0)}, ${obj.position.dy.toStringAsFixed(0)})',
        ),
        _PropertyRow(
          label: 'End',
          value:
              '(${obj.end.dx.toStringAsFixed(0)}, ${obj.end.dy.toStringAsFixed(0)})',
        ),
        _PropertyRow(label: 'Length', value: '${length.round()}px'),
      ];
    }
    return [
      _PropertyRow(
        label: 'Bounds',
        value: '${obj.bounds.width.round()} x ${obj.bounds.height.round()}',
      ),
    ];
  }

  void _updatePaint(
    CanvasController controller,
    CanvasObject oldObject,
    PaintConfig newPaint,
  ) {
    final newObject = oldObject.copyWithPaintConfig(newPaint);
    controller.executeCommand(
      UpdateObjectCommand(oldObject: oldObject, newObject: newObject),
    );
  }

  List<Widget> _buildTransformSection(
    BuildContext context,
    CanvasObject selected,
    CanvasController controller,
    CanvasScene scene,
    WidgetRef ref,
  ) {
    final selectedObjects = scene.objects
        .where((obj) => scene.selectedIds.contains(obj.id))
        .toList();
    final bool isMulti = selectedObjects.length > 1;

    void applyTransform(CanvasObject Function(CanvasObject, Offset) fn) {
      if (isMulti) {
        final transformed = TransformEngine.transformGroup(
          objects: selectedObjects,
          transformFn: fn,
        );
        controller.executeCommand(
          TransformObjectsCommand(
            oldList: selectedObjects,
            newList: transformed,
          ),
        );
      } else {
        final transformed = fn(selected, selected.bounds.center);
        controller.executeCommand(
          TransformObjectsCommand.single(
            oldObject: selected,
            newObject: transformed,
          ),
        );
      }
    }

    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            isMulti
                ? 'Transform (${selectedObjects.length} selected)'
                : 'Transform & Invert',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          _ActionButton(
            icon: Icons.rotate_right,
            tooltip: 'Rotate 90° CW',
            onTap: () => applyTransform(
              (obj, pivot) =>
                  TransformEngine.rotateBy(obj, math.pi / 2.0, pivot),
            ),
          ),
          const SizedBox(width: 6),
          _ActionButton(
            icon: Icons.sync,
            tooltip: 'Rotate 180°',
            onTap: () => applyTransform(
              (obj, pivot) => TransformEngine.rotate180(obj, pivot),
            ),
          ),
          const SizedBox(width: 6),
          _ActionButton(
            icon: Icons.swap_horiz_rounded,
            tooltip: 'Flip Horizontal (Mirror X)',
            onTap: () => applyTransform(
              (obj, pivot) => TransformEngine.flipHorizontal(obj, pivot),
            ),
          ),
          const SizedBox(width: 6),
          _ActionButton(
            icon: Icons.swap_vert,
            tooltip: "Flip Vertical ('u' -> 'n')",
            onTap: () => applyTransform(
              (obj, pivot) => TransformEngine.flipVertical(obj, pivot),
            ),
          ),
          const SizedBox(width: 6),
          _ActionButton(
            icon: Icons.copy_rounded,
            tooltip: 'Duplicate (Cmd/Ctrl + D)',
            onTap: () => controller.duplicateSelection(),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _RotationDialSection(
        selectedObjects: isMulti ? selectedObjects : [selected],
        controller: controller,
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: const [
          Text(
            'Layer Order',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          _ActionButton(
            icon: Icons.vertical_align_top,
            tooltip: 'Bring to Front (Cmd/Ctrl + Shift + ])',
            onTap: () => controller.bringToFront(),
          ),
          const SizedBox(width: 6),
          _ActionButton(
            icon: Icons.keyboard_arrow_up,
            tooltip: 'Bring Forward (Cmd/Ctrl + ])',
            onTap: () => controller.bringForward(),
          ),
          const SizedBox(width: 6),
          _ActionButton(
            icon: Icons.keyboard_arrow_down,
            tooltip: 'Send Backward (Cmd/Ctrl + [)',
            onTap: () => controller.sendBackward(),
          ),
          const SizedBox(width: 6),
          _ActionButton(
            icon: Icons.vertical_align_bottom,
            tooltip: 'Send to Back (Cmd/Ctrl + Shift + [)',
            onTap: () => controller.sendToBack(),
          ),
        ],
      ),
      if (selected is LineObject && !isMulti) ...[
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(
              Icons.gesture_rounded,
              size: 14,
              color: Colors.white,
            ),
            label: const Text(
              'Curve Line (Bend to Arc)',
              style: TextStyle(
                fontSize: 11,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
              side: const BorderSide(color: Colors.white, width: 1.2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              final curved = CurveMorphEngine.curveLine(selected);
              controller.executeCommand(
                TransformObjectsCommand.single(
                  oldObject: selected,
                  newObject: curved,
                ),
              );
            },
          ),
        ),
      ],
      if (selected is ArcObject && !isMulti) ...[
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(
              Icons.polyline_rounded,
              size: 14,
              color: Colors.white,
            ),
            label: const Text(
              'Convert Arc to Curve Path',
              style: TextStyle(
                fontSize: 11,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
              side: const BorderSide(color: Colors.white, width: 1.2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              final pathObj = CurveMorphEngine.convertArcToPath(selected);
              controller.executeCommand(
                TransformObjectsCommand.single(
                  oldObject: selected,
                  newObject: pathObj,
                ),
              );
            },
          ),
        ),
      ],
      if (selected is PathObject && !isMulti) ...[
        () {
          final engineState = ref.watch(canvasControllerProvider);
          final activeTool = ref.watch(toolControllerProvider);
          final bool isVectorMode =
              activeTool is PathEditTool &&
              activeTool.targetObjectId == selected.id;
          final anchorCount = PathNodeEngine.extractNodes(
            selected,
          ).where((n) => n.isAnchor).length;
          final subpathCount = PathSubpathEngine.countSubpaths(selected);
          final isComplex = anchorCount > PathSubpathEngine.kMaxSelectModeAnchorThreshold;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0x1F808080)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Curve Vector Nodes',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey,
                    ),
                  ),
                  Text(
                    '$anchorCount Anchors',
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Color(0xFFB9FF66),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (subpathCount > 1) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: const Icon(
                      Icons.call_split_rounded,
                      size: 14,
                      color: Colors.black,
                    ),
                    label: Text(
                      'Separate Parts ($subpathCount parts)',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFB9FF66),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      controller.separatePathSubpaths(selected);
                    },
                  ),
                ),
                const SizedBox(height: 6),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: Icon(
                    isVectorMode
                        ? Icons.check_circle_outline_rounded
                        : Icons.gesture_rounded,
                    size: 14,
                    color: isVectorMode
                        ? const Color(0xFFB9FF66)
                        : Colors.white,
                  ),
                  label: Text(
                    isVectorMode ? 'Done Editing Nodes' : 'Edit Curve Tangents',
                    style: TextStyle(
                      fontSize: 11,
                      color: isVectorMode
                        ? const Color(0xFFB9FF66)
                        : Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 10,
                    ),
                    side: BorderSide(
                      color: isVectorMode
                          ? const Color(0xFFB9FF66)
                          : Colors.white,
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () {
                    if (isVectorMode) {
                      ref
                          .read(toolControllerProvider.notifier)
                          .setTool(SelectTool());
                    } else {
                      ref
                          .read(toolControllerProvider.notifier)
                          .setTool(PathEditTool(targetObjectId: selected.id));
                    }
                  },
                ),
              ),
              if (isComplex && !isVectorMode) ...[
                const SizedBox(height: 6),
                InkWell(
                  onTap: () => controller.toggleShowPathNodesInSelectMode(),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x0C808080),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0x1F808080),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              engineState.showPathNodesInSelectMode
                                  ? Icons.visibility_rounded
                                  : Icons.visibility_off_rounded,
                              size: 12,
                              color: engineState.showPathNodesInSelectMode
                                  ? const Color(0xFFB9FF66)
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              engineState.showPathNodesInSelectMode
                                  ? 'Anchors Visible'
                                  : 'Clean View (Anchors hidden)',
                              style: TextStyle(
                                fontSize: 10,
                                color: engineState.showPathNodesInSelectMode
                                    ? const Color(0xFFB9FF66)
                                    : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          engineState.showPathNodesInSelectMode ? 'Hide' : 'Show',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message:
                          'Indent top vertex downwards (creates a heart or apple dip)',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          side: const BorderSide(
                            color: Color(0x33FFFFFF),
                            width: 1.0,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: () {
                          final morphed = PathNodeEngine.deformTopApex(
                            selected,
                            25.0,
                          );
                          controller.executeCommand(
                            UpdateObjectCommand(
                              oldObject: selected,
                              newObject: morphed,
                            ),
                          );
                        },
                        child: const Text(
                          'Dent Top',
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Tooltip(
                      message:
                          'Lift top vertex upwards (creates an egg or teardrop tip)',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          side: const BorderSide(
                            color: Color(0x33FFFFFF),
                            width: 1.0,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: () {
                          final morphed = PathNodeEngine.deformTopApex(
                            selected,
                            -25.0,
                          );
                          controller.executeCommand(
                            UpdateObjectCommand(
                              oldObject: selected,
                              newObject: morphed,
                            ),
                          );
                        },
                        child: const Text(
                          'Lift Top',
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        }(),
      ],
    ];
  }
}

class _PropertyRow extends StatelessWidget {
  final String label;
  final String value;

  const _PropertyRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StyleToggleButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _StyleToggleButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const accentColor = Color(0xFFB9FF66);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha: 0.15)
                : const Color(0x14808080),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? accentColor : Colors.transparent,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isSelected ? accentColor : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0x14808080),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x1F808080)),
            ),
            child: Icon(icon, size: 16),
          ),
        ),
      ),
    );
  }
}

class _RotationDialSection extends StatefulWidget {
  final List<CanvasObject> selectedObjects;
  final CanvasController controller;

  const _RotationDialSection({
    required this.selectedObjects,
    required this.controller,
  });

  @override
  State<_RotationDialSection> createState() => _RotationDialSectionState();
}

class _RotationDialSectionState extends State<_RotationDialSection> {
  List<CanvasObject>? _snapshot;
  double _currentAngle = 0.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Rotation',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            ),
            Text(
              '${_currentAngle.round()}°',
              style: const TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color: Color(0xFFB9FF66),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Center(
          child: RotationDialWidget(
            currentAngleDegrees: _currentAngle,
            onAngleChangeStart: () {
              _snapshot = List.of(widget.selectedObjects);
            },
            onAngleChanged: (deg) {
              final snapshot = _snapshot ?? widget.selectedObjects;
              final double rad = deg * math.pi / 180.0;
              final Offset centroid = TransformEngine.calculateCentroid(
                snapshot,
              );

              final drafts = snapshot
                  .map((o) => TransformEngine.rotateBy(o, rad, centroid))
                  .toList();

              widget.controller.setDraftObjects(drafts);
              setState(() {
                _currentAngle = deg;
              });
            },
            onAngleChangeEnd: (deg) {
              final snapshot = _snapshot ?? widget.selectedObjects;
              final double rad = deg * math.pi / 180.0;
              final Offset centroid = TransformEngine.calculateCentroid(
                snapshot,
              );

              final transformed = snapshot
                  .map((o) => TransformEngine.rotateBy(o, rad, centroid))
                  .toList();

              widget.controller.executeCommand(
                TransformObjectsCommand(
                  oldList: snapshot,
                  newList: transformed,
                ),
              );
              widget.controller.setDraftObjects(null);
              _snapshot = null;
              setState(() {
                _currentAngle = deg;
              });
            },
          ),
        ),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String shortcut;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.shortcut,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const accentColor = Color(0xFFB9FF66);

    return Tooltip(
      message: '$label ($shortcut)',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E222D) : const Color(0xFFF1F3F6),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF333846) : const Color(0xFFDCE0E7),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                shortcut,
                style: const TextStyle(fontSize: 9, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickIconActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isDestructive;

  const _QuickIconActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E222D) : const Color(0xFFF1F3F6),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF333846) : const Color(0xFFDCE0E7),
            ),
          ),
          child: Icon(
            icon,
            size: 14,
            color: isDestructive ? const Color(0xFFFF5555) : null,
          ),
        ),
      ),
    );
  }
}
