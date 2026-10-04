import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

/// Overlay that renders directional radar beacons at the screen edges
/// for any scene objects that are currently scrolled outside the viewport.
class OffscreenBeaconOverlay extends ConsumerWidget {
  const OffscreenBeaconOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engineState = ref.watch(canvasControllerProvider);
    final scene = engineState.scene;
    final viewport = scene.viewport;
    final controller = ref.read(canvasControllerProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final Size screenSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (screenSize.width <= 100 || screenSize.height <= 100) {
          return const SizedBox.shrink();
        }

        final Rect visibleWorldRect = viewport.getVisibleWorldRect(screenSize);
        final List<CanvasObject> offscreenObjects = scene.objects
            .where((obj) => !visibleWorldRect.overlaps(obj.bounds))
            .toList();

        if (offscreenObjects.isEmpty) {
          return const SizedBox.shrink();
        }

        final Offset screenCenter =
            Offset(screenSize.width / 2, screenSize.height / 2);

        // Define margin boundary to prevent overlapping with top toolbar / edge
        final double minX = 64.0;
        final double maxX = screenSize.width - 64.0;
        final double minY = 80.0;
        final double maxY = screenSize.height - 64.0;

        // Take up to 6 offscreen objects (prioritizing selected objects)
        offscreenObjects.sort((a, b) {
          final bool aSelected = scene.selectedIds.contains(a.id);
          final bool bSelected = scene.selectedIds.contains(b.id);
          if (aSelected && !bSelected) return -1;
          if (!aSelected && bSelected) return 1;
          return 0;
        });

        final List<CanvasObject> displayObjects =
            offscreenObjects.take(6).toList();

        return Stack(
          children: displayObjects.map((obj) {
            final Offset screenTarget =
                viewport.worldToScreen(obj.bounds.center);
            final double dx = screenTarget.dx - screenCenter.dx;
            final double dy = screenTarget.dy - screenCenter.dy;
            final double angle = math.atan2(dy, dx);
            final double distanceWorld =
                (obj.bounds.center - visibleWorldRect.center).distance;

            final Offset edgePos = _calculateEdgePosition(
              screenCenter: screenCenter,
              angle: angle,
              minX: minX,
              maxX: maxX,
              minY: minY,
              maxY: maxY,
            );

            final bool isSelected = scene.selectedIds.contains(obj.id);

            return Positioned(
              left: edgePos.dx - 48,
              top: edgePos.dy - 16,
              child: _BeaconPill(
                object: obj,
                angle: angle,
                distancePx: distanceWorld.round(),
                isSelected: isSelected,
                onTap: () {
                  controller.centerOnObject(obj, screenSize);
                  controller.setSelectedIds({obj.id});
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Offset _calculateEdgePosition({
    required Offset screenCenter,
    required double angle,
    required double minX,
    required double maxX,
    required double minY,
    required double maxY,
  }) {
    final double cosA = math.cos(angle);
    final double sinA = math.sin(angle);

    double tX = double.infinity;
    if (cosA > 0.0001) {
      tX = (maxX - screenCenter.dx) / cosA;
    } else if (cosA < -0.0001) {
      tX = (minX - screenCenter.dx) / cosA;
    }

    double tY = double.infinity;
    if (sinA > 0.0001) {
      tY = (maxY - screenCenter.dy) / sinA;
    } else if (sinA < -0.0001) {
      tY = (minY - screenCenter.dy) / sinA;
    }

    final double t = math.min(tX, tY);
    return Offset(
      (screenCenter.dx + t * cosA).clamp(minX, maxX),
      (screenCenter.dy + t * sinA).clamp(minY, maxY),
    );
  }
}

class _BeaconPill extends StatefulWidget {
  final CanvasObject object;
  final double angle;
  final int distancePx;
  final bool isSelected;
  final VoidCallback onTap;

  const _BeaconPill({
    required this.object,
    required this.angle,
    required this.distancePx,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_BeaconPill> createState() => _BeaconPillState();
}

class _BeaconPillState extends State<_BeaconPill> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    const accentColor = Color(0xFFB9FF66);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final IconData shapeIcon = _resolveShapeIcon(widget.object);
    final String distanceLabel = widget.distancePx > 999
        ? '${(widget.distancePx / 1000).toStringAsFixed(1)}k px'
        : '${widget.distancePx} px';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Tooltip(
        message: 'Click to locate ${widget.object.id} ($distanceLabel away)',
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? accentColor.withValues(alpha: 0.9)
                  : _isHovered
                      ? (isDark ? const Color(0xFF282C35) : Colors.white)
                      : (isDark
                          ? const Color(0xDD171920)
                          : const Color(0xEEFFFFFF)),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: widget.isSelected
                    ? accentColor
                    : _isHovered
                        ? accentColor
                        : (isDark
                            ? const Color(0xFF383C45)
                            : const Color(0xFFD0D4DC)),
                width: widget.isSelected || _isHovered ? 1.5 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: widget.isSelected || _isHovered
                      ? accentColor.withValues(alpha: 0.3)
                      : const Color(0x33000000),
                  blurRadius: _isHovered ? 12 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.rotate(
                  // The navigation icon points up (angle -pi/2), so add pi/2 to align with 0-rad east vector
                  angle: widget.angle + math.pi / 2,
                  child: Icon(
                    Icons.navigation_rounded,
                    size: 13,
                    color: widget.isSelected ? Colors.black : accentColor,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  shapeIcon,
                  size: 13,
                  color: widget.isSelected
                      ? Colors.black
                      : (isDark ? Colors.white70 : Colors.black87),
                ),
                const SizedBox(width: 4),
                Text(
                  distanceLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                    color: widget.isSelected
                        ? Colors.black
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _resolveShapeIcon(CanvasObject obj) {
    if (obj is RectangleObject) return Icons.crop_square_rounded;
    if (obj is CircleObject) return Icons.circle_outlined;
    if (obj is LineObject) return Icons.horizontal_rule_rounded;
    if (obj is ArcObject) return Icons.incomplete_circle_rounded;
    if (obj is PathObject) return Icons.polyline_rounded;
    return Icons.category_outlined;
  }
}
