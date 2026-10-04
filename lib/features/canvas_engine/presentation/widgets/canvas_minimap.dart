import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';

/// Floating interactive mini-map widget showing scene overview and camera viewport box.
class CanvasMinimap extends ConsumerStatefulWidget {
  final Size screenSize;

  const CanvasMinimap({super.key, required this.screenSize});

  @override
  ConsumerState<CanvasMinimap> createState() => _CanvasMinimapState();
}

class _CanvasMinimapState extends ConsumerState<CanvasMinimap> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final engineState = ref.watch(canvasControllerProvider);
    final scene = engineState.scene;
    final controller = ref.read(canvasControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    const accentColor = Color(0xFFB9FF66);

    if (!_isExpanded) {
      return Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xDD171920) : const Color(0xEEFFFFFF),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Tooltip(
          message: 'Show Mini-Map Navigator',
          child: IconButton(
            icon: const Icon(Icons.map_outlined, size: 18),
            onPressed: () => setState(() => _isExpanded = true),
          ),
        ),
      );
    }

    // Determine world boundary for minimap projection
    final Rect visibleRect =
        scene.viewport.getVisibleWorldRect(widget.screenSize);
    final Rect sceneBounds = scene.contentBounds ??
        Rect.fromCenter(center: Offset.zero, width: 800, height: 600);
    final Rect totalWorldRect = sceneBounds.expandToInclude(visibleRect).inflate(100);

    return Container(
      width: 200,
      height: 160,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xEE111318) : const Color(0xF8FFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x44000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header Bar
          Padding(
            padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.explore_outlined, size: 14, color: Colors.grey),
                    SizedBox(width: 4),
                    Text(
                      'Navigator',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Fit All to View (F)',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => controller.zoomToFitAll(widget.screenSize),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.fit_screen_rounded, size: 15),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: 'Collapse',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => setState(() => _isExpanded = false),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.close_rounded, size: 15),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0x1F808080)),

          // Minimap View Canvas
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(13),
                bottomRight: Radius.circular(13),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final Size mapSize =
                      Size(constraints.maxWidth, constraints.maxHeight);

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      _navigateMinimap(
                        details.localPosition,
                        mapSize,
                        totalWorldRect,
                        controller,
                      );
                    },
                    onPanUpdate: (details) {
                      _navigateMinimap(
                        details.localPosition,
                        mapSize,
                        totalWorldRect,
                        controller,
                      );
                    },
                    child: CustomPaint(
                      size: mapSize,
                      painter: _MinimapPainter(
                        objects: scene.objects,
                        selectedIds: scene.selectedIds,
                        visibleWorldRect: visibleRect,
                        totalWorldRect: totalWorldRect,
                        isDark: isDark,
                        accentColor: accentColor,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _navigateMinimap(
    Offset localPoint,
    Size mapSize,
    Rect worldRect,
    CanvasController controller,
  ) {
    if (mapSize.isEmpty || worldRect.isEmpty) return;
    final double normX = (localPoint.dx / mapSize.width).clamp(0.0, 1.0);
    final double normY = (localPoint.dy / mapSize.height).clamp(0.0, 1.0);

    final double worldX = worldRect.left + normX * worldRect.width;
    final double worldY = worldRect.top + normY * worldRect.height;

    final CanvasViewport current =
        ref.read(canvasControllerProvider).scene.viewport;
    final CanvasViewport newViewport = current.centerOnPoint(
      Offset(worldX, worldY),
      widget.screenSize,
    );
    controller.updateViewport(newViewport);
  }
}

class _MinimapPainter extends CustomPainter {
  final List<CanvasObject> objects;
  final Set<String> selectedIds;
  final Rect visibleWorldRect;
  final Rect totalWorldRect;
  final bool isDark;
  final Color accentColor;

  _MinimapPainter({
    required this.objects,
    required this.selectedIds,
    required this.visibleWorldRect,
    required this.totalWorldRect,
    required this.isDark,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (totalWorldRect.isEmpty || size.isEmpty) return;

    // Background fill
    final Paint bgPaint = Paint()
      ..color = isDark ? const Color(0xFF090A0D) : const Color(0xFFF0F2F5);
    canvas.drawRect(Offset.zero & size, bgPaint);

    Offset worldToMap(Offset worldPoint) {
      final double nx =
          (worldPoint.dx - totalWorldRect.left) / totalWorldRect.width;
      final double ny =
          (worldPoint.dy - totalWorldRect.top) / totalWorldRect.height;
      return Offset(nx * size.width, ny * size.height);
    }

    Rect worldRectToMap(Rect worldRect) {
      final Offset tl = worldToMap(worldRect.topLeft);
      final Offset br = worldToMap(worldRect.bottomRight);
      return Rect.fromPoints(tl, br);
    }

    // Render mini object shapes
    for (final obj in objects) {
      final Rect objMapRect = worldRectToMap(obj.bounds);
      final bool isSelected = selectedIds.contains(obj.id);

      final Paint shapePaint = Paint()
        ..color = isSelected
            ? accentColor
            : (isDark ? const Color(0xFF5A6273) : const Color(0xFF8B93A7))
        ..style = PaintingStyle.fill;

      // Draw minimum 2x2 px dot so even small shapes remain visible
      final double w = math.max(objMapRect.width, 3.0);
      final double h = math.max(objMapRect.height, 3.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: objMapRect.center, width: w, height: h),
          const Radius.circular(1.5),
        ),
        shapePaint,
      );
    }

    // Render Camera Viewport Frustum Box
    final Rect viewportMapRect = worldRectToMap(visibleWorldRect);
    final Paint frustumFill = Paint()
      ..color = accentColor.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    final Paint frustumStroke = Paint()
      ..color = accentColor.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawRect(viewportMapRect, frustumFill);
    canvas.drawRect(viewportMapRect, frustumStroke);
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter oldDelegate) {
    return oldDelegate.objects.length != objects.length ||
        oldDelegate.visibleWorldRect != visibleWorldRect ||
        oldDelegate.totalWorldRect != totalWorldRect ||
        oldDelegate.selectedIds != selectedIds ||
        oldDelegate.isDark != isDark;
  }
}
