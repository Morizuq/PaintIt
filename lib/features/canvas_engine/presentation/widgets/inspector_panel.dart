import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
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
                        selected == null ? 'Canvas' : _getObjectName(selected),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (selected != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            selected.id,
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
              // Geometry Rows
              ..._buildGeometryRows(selected),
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
