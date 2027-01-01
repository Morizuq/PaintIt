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
import 'package:paintit/features/canvas_engine/presentation/widgets/rotation_dial_widget.dart';
import 'package:paintit/shared/design_system/widgets/universal_color_picker.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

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
    WorkbenchColors.accent, // Electric Lime (Brand Accent)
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
          color: isDark ? WorkbenchColors.inspectorDark : Colors.white,
          borderRadius: WorkbenchRadii.panel,
          border: Border.all(
            color: isDark ? WorkbenchColors.hairlineDark : WorkbenchColors.hairlineLight,
          ),
          boxShadow: const [
            BoxShadow(
              color: WorkbenchColors.shadow,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Tooltip(
          message: 'Expand Inspector Panel',
          child: IconButton(
            icon: Icon(Icons.tune_rounded, size: WorkbenchIcons.l),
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
      headerSubtitle = _describeObject(selected);
    }

    // Reserve the bottom-right corner for the minimap so the two floating
    // panels can never overlap at 720p and below.
    final double maxHeight = (MediaQuery.sizeOf(context).height - 268).clamp(
      220.0,
      double.infinity,
    );

    return Container(
      width: WorkbenchMetrics.panelWidth,
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: isDark ? WorkbenchColors.inspectorDark : Colors.white,
        borderRadius: WorkbenchRadii.card,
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
                        style: TextStyle(
                          fontSize: WorkbenchType.panelTitle,
                          fontWeight: AppFontWeight.bold,
                          letterSpacing: WorkbenchType.trackingTight,
                        ),
                      ),
                      if (headerSubtitle != null) ...[
                        AppSpacing.hXS,
                        Flexible(
                          child: Tooltip(
                            message: isMulti
                                ? '$selectedCount objects selected'
                                : (selected?.id ?? ''),
                            child: Text(
                              headerSubtitle,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: WorkbenchType.body,
                                fontFamily: WorkbenchType.mono,
                                color: WorkbenchColors.mutedOf(context),
                              ),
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
                      borderRadius: WorkbenchRadii.chip,
                      onTap: onToggleCollapse,
                      child: const Padding(
                        padding: EdgeInsets.all(AppSpacing.xxs),
                        child: Icon(Icons.chevron_right_rounded, size: WorkbenchIcons.l),
                      ),
                    ),
                  ),
              ],
            ),
            AppSpacing.vS,
            const Divider(height: 1, color: WorkbenchColors.divider),
            AppSpacing.vS,

            // Group actions: shown only when grouping applies.
            // Delete lives in the Layers footer; select all in its header.
            if (hasGrouped || selectedCount >= 2) ...[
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
                  ] else if (selectedCount >= 2) ...[
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.workspaces_rounded,
                        label: 'Group',
                        shortcut: '⌘G',
                        onTap: controller.groupSelected,
                      ),
                    ),
                  ],
                ],
              ),
              AppSpacing.vS,
              const Divider(height: 1, color: WorkbenchColors.divider),
              AppSpacing.vS,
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
            ] else ...[
              // Geometry (read-only facts about the selection)
              const _SectionLabel(label: 'Geometry'),
              WorkbenchGaps.vTight,
              ..._buildGeometryRows(selected),
              AppSpacing.vS,
              const Divider(height: 1, color: WorkbenchColors.divider),
              AppSpacing.vS,

              // Arc specific controls: Sweep Angle & Use Center
              if (selected is ArcObject) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sweep Angle',
                      style: TextStyle(fontSize: WorkbenchType.body, color: WorkbenchColors.mutedOf(context)),
                    ),
                    Text(
                      '${(selected.sweepAngle * 180 / math.pi).round()}°',
                      style: TextStyle(
                        fontSize: WorkbenchType.body,
                        fontFamily: WorkbenchType.mono,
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
                  activeColor: WorkbenchColors.accent,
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
                    Text(
                      'Pie Wedge (Use Center)',
                      style: TextStyle(fontSize: WorkbenchType.body, color: WorkbenchColors.mutedOf(context)),
                    ),
                    Switch(
                      value: selected.useCenter,
                      activeThumbColor: WorkbenchColors.accent,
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
                AppSpacing.vXS,
              ],

              // Style: Fill vs Stroke (only for shapes with fill capability)
              if (selected is! LineObject) ...[
                Text(
                  'Style',
                  style: TextStyle(
                    fontSize: WorkbenchType.body,
                    fontWeight: AppFontWeight.semiBold,
                    color: WorkbenchColors.mutedOf(context),
                    textBaseline: TextBaseline.alphabetic,
                  ),
                ),
                WorkbenchGaps.vTight,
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
                    AppSpacing.hXS,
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
                AppSpacing.vS,
              ],

              // Stroke Width (if stroke)
              if (selected.paintConfig.paintingStyle ==
                  PaintingStyle.stroke) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Stroke Width',
                      style: TextStyle(fontSize: WorkbenchType.body, color: WorkbenchColors.mutedOf(context)),
                    ),
                    Text(
                      '${selected.paintConfig.strokeWidth.round()}px',
                      style: TextStyle(
                        fontSize: WorkbenchType.body,
                        fontFamily: WorkbenchType.mono,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: selected.paintConfig.strokeWidth.clamp(1.0, 20.0),
                  min: 1.0,
                  max: 20.0,
                  activeColor: WorkbenchColors.accent,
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
                  Text(
                    'Color',
                    style: TextStyle(
                      fontSize: WorkbenchType.body,
                      fontWeight: AppFontWeight.semiBold,
                      color: WorkbenchColors.mutedOf(context),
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
                    borderRadius: WorkbenchRadii.chip,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: WorkbenchGaps.tight,
                        vertical: 3,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: WorkbenchMetrics.swatchCore,
                            height: WorkbenchMetrics.swatchCore,
                            decoration: BoxDecoration(
                              color: selected.paintConfig.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark ? Colors.white38 : Colors.black26,
                                width: WorkbenchBorders.thin,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '#${(selected.paintConfig.color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                            style: TextStyle(
                              fontSize: WorkbenchType.body,
                              fontFamily: WorkbenchType.mono,
                              fontWeight: AppFontWeight.semiBold,
                              color: WorkbenchColors.mutedOf(context),
                            ),
                          ),
                          AppSpacing.hXXS,
                          Icon(
                            Icons.tune_rounded,
                            size: WorkbenchIcons.s,
                            color: WorkbenchColors.mutedOf(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              WorkbenchGaps.vTight,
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
                        width: WorkbenchMetrics.swatch,
                        height: WorkbenchMetrics.swatch,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? (isDark
                                      ? WorkbenchColors.accent
                                      : WorkbenchColors.accentBlue)
                                : WorkbenchColors.ringIdle,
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
                        width: WorkbenchMetrics.swatch,
                        height: WorkbenchMetrics.swatch,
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
                            width: WorkbenchBorders.medium,
                          ),
                        ),
                        child: Center(
                          child: Container(
                            width: WorkbenchMetrics.swatchCore,
                            height: WorkbenchMetrics.swatchCore,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark
                                  ? WorkbenchColors.panelDark
                                  : Colors.white,
                            ),
                            child: Icon(
                              Icons.colorize_rounded,
                              size: WorkbenchIcons.xxs,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              AppSpacing.vS,
              const Divider(height: 1, color: WorkbenchColors.divider),
              AppSpacing.vS,

              // Transform, order & curve tools (secondary actions)
              ..._buildTransformSection(
                context,
                selected,
                controller,
                scene,
                ref,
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

  /// Friendly one-line summary shown under the object name. The internal
  /// object id stays available through the header tooltip instead.
  String _describeObject(CanvasObject obj) {
    if (obj is RectangleObject) {
      return '${obj.size.width.round()} × ${obj.size.height.round()}';
    }
    if (obj is CircleObject) return 'R ${obj.radius.round()}';
    if (obj is ArcObject) {
      return '${obj.size.width.round()} × ${obj.size.height.round()}';
    }
    if (obj is LineObject) {
      return '${(obj.end - obj.position).distance.round()} px';
    }
    return '${obj.bounds.width.round()} × ${obj.bounds.height.round()}';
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
            style: TextStyle(
              fontSize: WorkbenchType.body,
              fontWeight: AppFontWeight.semiBold,
              color: WorkbenchColors.mutedOf(context),
            ),
          ),
        ],
      ),
      AppSpacing.vXS,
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
          WorkbenchGaps.hTight,
          _ActionButton(
            icon: Icons.sync,
            tooltip: 'Rotate 180°',
            onTap: () => applyTransform(
              (obj, pivot) => TransformEngine.rotate180(obj, pivot),
            ),
          ),
          WorkbenchGaps.hTight,
          _ActionButton(
            icon: Icons.swap_horiz_rounded,
            tooltip: 'Flip Horizontal (Mirror X)',
            onTap: () => applyTransform(
              (obj, pivot) => TransformEngine.flipHorizontal(obj, pivot),
            ),
          ),
          WorkbenchGaps.hTight,
          _ActionButton(
            icon: Icons.swap_vert,
            tooltip: "Flip Vertical ('u' -> 'n')",
            onTap: () => applyTransform(
              (obj, pivot) => TransformEngine.flipVertical(obj, pivot),
            ),
          ),
          WorkbenchGaps.hTight,
          _ActionButton(
            icon: Icons.copy_rounded,
            tooltip: 'Duplicate (Cmd/Ctrl + D)',
            onTap: () => controller.duplicateSelection(),
          ),
        ],
      ),
      WorkbenchGaps.vCozy,
      _RotationDialSection(
        selectedObjects: isMulti ? selectedObjects : [selected],
        controller: controller,
      ),
      AppSpacing.vS,
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Layer Order',
            style: TextStyle(
              fontSize: WorkbenchType.body,
              fontWeight: AppFontWeight.semiBold,
              color: WorkbenchColors.mutedOf(context),
            ),
          ),
        ],
      ),
      WorkbenchGaps.vTight,
      Row(
        children: [
          _ActionButton(
            icon: Icons.vertical_align_top,
            tooltip: 'Bring to Front (Cmd/Ctrl + Shift + ])',
            onTap: () => controller.bringToFront(),
          ),
          WorkbenchGaps.hTight,
          _ActionButton(
            icon: Icons.keyboard_arrow_up,
            tooltip: 'Bring Forward (Cmd/Ctrl + ])',
            onTap: () => controller.bringForward(),
          ),
          WorkbenchGaps.hTight,
          _ActionButton(
            icon: Icons.keyboard_arrow_down,
            tooltip: 'Send Backward (Cmd/Ctrl + [)',
            onTap: () => controller.sendBackward(),
          ),
          WorkbenchGaps.hTight,
          _ActionButton(
            icon: Icons.vertical_align_bottom,
            tooltip: 'Send to Back (Cmd/Ctrl + Shift + [)',
            onTap: () => controller.sendToBack(),
          ),
        ],
      ),
      if (selected is LineObject && !isMulti) ...[
        AppSpacing.vXS,
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(
              Icons.gesture_rounded,
              size: WorkbenchIcons.s,
              color: Colors.white,
            ),
            label: const Text(
              'Curve Line (Bend to Arc)',
              style: TextStyle(
                fontSize: WorkbenchType.body,
                color: Colors.white,
                fontWeight: AppFontWeight.semiBold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, WorkbenchMetrics.touchMin),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs, horizontal: WorkbenchGaps.cozy),
              side: const BorderSide(color: Colors.white, width: WorkbenchBorders.outlineStrong),
              shape: RoundedRectangleBorder(
                borderRadius: WorkbenchRadii.field,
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
        AppSpacing.vXS,
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(
              Icons.polyline_rounded,
              size: WorkbenchIcons.s,
              color: Colors.white,
            ),
            label: const Text(
              'Convert Arc to Curve Path',
              style: TextStyle(
                fontSize: WorkbenchType.body,
                color: Colors.white,
                fontWeight: AppFontWeight.semiBold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, WorkbenchMetrics.touchMin),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs, horizontal: WorkbenchGaps.cozy),
              side: const BorderSide(color: Colors.white, width: WorkbenchBorders.outlineStrong),
              shape: RoundedRectangleBorder(
                borderRadius: WorkbenchRadii.field,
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
              WorkbenchGaps.vCozy,
              const Divider(height: 1, color: WorkbenchColors.divider),
              WorkbenchGaps.vCozy,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Curve Vector Nodes',
                    style: TextStyle(
                      fontSize: WorkbenchType.body,
                      fontWeight: AppFontWeight.semiBold,
                      color: WorkbenchColors.mutedOf(context),
                    ),
                  ),
                  Text(
                    '$anchorCount Anchors',
                    style: const TextStyle(
                      fontSize: WorkbenchType.body,
                      fontFamily: WorkbenchType.mono,
                      color: WorkbenchColors.accent,
                    ),
                  ),
                ],
              ),
              AppSpacing.vXS,
              if (subpathCount > 1) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(
                      Icons.call_split_rounded,
                      size: WorkbenchIcons.s,
                    ),
                    label: Text(
                      'Separate Parts ($subpathCount parts)',
                      style: const TextStyle(
                        fontSize: WorkbenchType.body,
                        fontWeight: AppFontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, WorkbenchMetrics.touchMin),
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                        horizontal: WorkbenchGaps.cozy,
                      ),
                      side: const BorderSide(
                        color: WorkbenchColors.divider,
                        width: WorkbenchBorders.thin,
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: WorkbenchRadii.field,
                      ),
                    ),
                    onPressed: () {
                      controller.separatePathSubpaths(selected);
                    },
                  ),
                ),
                WorkbenchGaps.vTight,
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: Icon(
                    isVectorMode
                        ? Icons.check_circle_outline_rounded
                        : Icons.gesture_rounded,
                    size: WorkbenchIcons.s,
                    color: isVectorMode
                        ? WorkbenchColors.accent
                        : Colors.white,
                  ),
                  label: Text(
                    isVectorMode ? 'Done Editing Nodes' : 'Edit Curve Tangents',
                    style: TextStyle(
                      fontSize: WorkbenchType.body,
                      color: isVectorMode
                        ? WorkbenchColors.accent
                        : Colors.white,
                      fontWeight: AppFontWeight.semiBold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, WorkbenchMetrics.touchMin),
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xs,
                      horizontal: WorkbenchGaps.cozy,
                    ),
                    side: BorderSide(
                      color: isVectorMode
                          ? WorkbenchColors.accent
                          : Colors.white,
                      width: WorkbenchBorders.outlineStrong,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: WorkbenchRadii.field,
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
                WorkbenchGaps.vTight,
                InkWell(
                  onTap: () => controller.toggleShowPathNodesInSelectMode(),
                  borderRadius: WorkbenchRadii.chip,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: WorkbenchColors.hintBar,
                      borderRadius: WorkbenchRadii.chip,
                      border: Border.all(
                        color: WorkbenchColors.divider,
                        width: WorkbenchBorders.thin,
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
                              size: WorkbenchIcons.xs,
                              color: engineState.showPathNodesInSelectMode
                                  ? WorkbenchColors.accent
                                  : WorkbenchColors.mutedOf(context),
                            ),
                            WorkbenchGaps.hTight,
                            Text(
                              engineState.showPathNodesInSelectMode
                                  ? 'Anchors Visible'
                                  : 'Clean View (Anchors hidden)',
                              style: TextStyle(
                                fontSize: WorkbenchType.body,
                                color: engineState.showPathNodesInSelectMode
                                    ? WorkbenchColors.accent
                                    : WorkbenchColors.mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          engineState.showPathNodesInSelectMode ? 'Hide' : 'Show',
                          style: TextStyle(
                            fontSize: WorkbenchType.body,
                            fontWeight: AppFontWeight.semiBold,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              WorkbenchGaps.vTight,
              Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message:
                          'Indent top vertex downwards (creates a heart or apple dip)',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, WorkbenchMetrics.touchMin),
                          padding: const EdgeInsets.symmetric(vertical: WorkbenchGaps.tight),
                          side: const BorderSide(
                            color: WorkbenchColors.kbdHint,
                            width: WorkbenchBorders.thin,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: WorkbenchRadii.chip,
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
                          style: TextStyle(fontSize: WorkbenchType.body),
                        ),
                      ),
                    ),
                  ),
                  WorkbenchGaps.hTight,
                  Expanded(
                    child: Tooltip(
                      message:
                          'Lift top vertex upwards (creates an egg or teardrop tip)',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, WorkbenchMetrics.touchMin),
                          padding: const EdgeInsets.symmetric(vertical: WorkbenchGaps.tight),
                          side: const BorderSide(
                            color: WorkbenchColors.kbdHint,
                            width: WorkbenchBorders.thin,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: WorkbenchRadii.chip,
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
                        child: Text(
                          'Lift Top',
                          style: TextStyle(fontSize: WorkbenchType.body),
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

/// Small group heading used to separate inspector sections.
class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: WorkbenchType.body,
        fontWeight: AppFontWeight.semiBold,
        color: WorkbenchColors.mutedOf(context),
      ),
    );
  }
}

/// Read-only fact row. Values sit in a flat chip with no border so they
/// never look tappable; interactive controls always carry a border or fill.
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
          Text(
            label,
            style: TextStyle(
              fontSize: WorkbenchType.body,
              color: WorkbenchColors.mutedOf(context),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: WorkbenchGaps.hair,
            ),
            decoration: const BoxDecoration(
              color: WorkbenchColors.chipFill,
              borderRadius: WorkbenchRadii.chip,
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: WorkbenchType.body,
                fontFamily: WorkbenchType.mono,
                fontWeight: AppFontWeight.semiBold,
              ),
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
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: WorkbenchMetrics.touchMin,
          ),
          padding: const EdgeInsets.symmetric(vertical: WorkbenchGaps.tight),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? WorkbenchColors.selectedNeutral
                : Colors.transparent,
            borderRadius: WorkbenchRadii.field,
            border: Border.all(
              color: isSelected
                  ? Colors.transparent
                  : WorkbenchColors.divider,
              width: WorkbenchBorders.thin,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: WorkbenchType.body,
              fontWeight: AppFontWeight.semiBold,
              color: isSelected
                  ? Theme.of(context).colorScheme.onSurface
                  : WorkbenchColors.mutedOf(context),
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
          borderRadius: WorkbenchRadii.field,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: WorkbenchMetrics.touchMin,
            ),
            padding: const EdgeInsets.symmetric(vertical: WorkbenchGaps.tight),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: WorkbenchColors.chipFill,
              borderRadius: WorkbenchRadii.field,
              border: Border.all(color: WorkbenchColors.divider),
            ),
            child: Icon(icon, size: WorkbenchIcons.m),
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
            Text(
              'Rotation',
              style: TextStyle(
                fontSize: WorkbenchType.body,
                fontWeight: AppFontWeight.semiBold,
                color: WorkbenchColors.mutedOf(context),
              ),
            ),
            Text(
              '${_currentAngle.round()}°',
              style: const TextStyle(
                fontSize: WorkbenchType.body,
                fontFamily: WorkbenchType.mono,
                fontWeight: AppFontWeight.semiBold,
                color: WorkbenchColors.accent,
              ),
            ),
          ],
        ),
        WorkbenchGaps.vCozy,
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

    return Tooltip(
      message: '$label ($shortcut)',
      child: InkWell(
        borderRadius: WorkbenchRadii.field,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: WorkbenchMetrics.touchMin,
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: WorkbenchGaps.tight),
          decoration: BoxDecoration(
            color: isDark ? WorkbenchColors.actionRowDark : WorkbenchColors.actionRowLight,
            borderRadius: WorkbenchRadii.field,
            border: Border.all(
              color: isDark ? WorkbenchColors.actionRowBorderDark : WorkbenchColors.actionRowBorderLight,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: WorkbenchIcons.s),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: WorkbenchType.body,
                  fontWeight: AppFontWeight.semiBold,
                ),
              ),
              AppSpacing.hXXS,
              Text(
                shortcut,
                style: TextStyle(fontSize: WorkbenchType.micro, color: WorkbenchColors.mutedOf(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

