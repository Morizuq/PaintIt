import 'dart:math' as math;
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/alignment_guide.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_subpath_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/path_edit_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

/// Renders transient interaction overlays (draft previews, selection boxes, corner handles,
/// top rotation handle, marquee box, and vector path node handles) without repainting the persistent scene.
class OverlayPainter extends CustomPainter {
  final CanvasScene scene;
  final CanvasObject? draftObject;
  final List<CanvasObject>? draftObjects;
  final Rect? marqueeRect;
  final Color selectionColor;
  final CanvasTool? activeTool;
  final bool showPathNodes;

  const OverlayPainter({
    required this.scene,
    this.draftObject,
    this.draftObjects,
    this.marqueeRect,
    this.selectionColor = const Color(0xFFB9FF66),
    this.activeTool,
    this.showPathNodes = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(scene.viewport.position.dx, scene.viewport.position.dy);
    canvas.scale(scene.viewport.zoomScale);

    // 1. Render transient draft previews during creation/drag gestures
    final List<CanvasObject> activeDrafts =
        draftObjects ??
        (draftObject != null ? [draftObject!] : const <CanvasObject>[]);
    for (final draft in activeDrafts) {
      draft.render(canvas, draft.paintConfig);
    }

    // 2. Render marquee selection rectangle if active
    if (marqueeRect != null) {
      final double strokeWidth = 1.2 / scene.viewport.zoomScale;
      final Paint marqueeFill = Paint()
        ..color = selectionColor.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill;
      final Paint marqueeStroke = Paint()
        ..color = selectionColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      canvas.drawRect(marqueeRect!, marqueeFill);
      canvas.drawRect(marqueeRect!, marqueeStroke);
    }

    // Index active drafts by ID for quick O(1) coordinate resolution
    final Map<String, CanvasObject> draftMap = {
      for (final d in activeDrafts) d.id: d,
    };

    // 3. Vector Edit Mode (dedicated node editing tool active)
    if (activeTool is PathEditTool) {
      final pathTool = activeTool as PathEditTool;
      final CanvasObject? targetObj =
          draftMap[pathTool.targetObjectId] ??
          scene.objects.firstWhereOrNull(
            (o) => o.id == pathTool.targetObjectId,
          );

      if (targetObj is PathObject) {
        _paintVectorEditMode(canvas, targetObj, pathTool.activeNode);
      }
      canvas.restore();
      return;
    }

    // 4. Standard selection bounding boxes, handles, and path node anchors
    if (scene.selectedIds.isNotEmpty) {
      final double handleRadius = 4.0 / scene.viewport.zoomScale;
      final double strokeWidth = 1.5 / scene.viewport.zoomScale;

      final Paint boxPaint = Paint()
        ..color = selectionColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      final Paint handleFill = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;

      final Paint handleStroke = Paint()
        ..color = selectionColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      if (scene.selectedIds.length > 1) {
        // Multi-selection (Group) mode:
        // Calculate unified collective bounding box enclosing the entire selection group
        Rect? collectiveBounds;
        for (final obj in scene.objects) {
          if (scene.selectedIds.contains(obj.id)) {
            final CanvasObject targetObj = draftMap[obj.id] ?? obj;
            final Rect bounds = targetObj.bounds;
            collectiveBounds = collectiveBounds == null
                ? bounds
                : collectiveBounds.expandToInclude(bounds);
          }
        }

        // Draw unified collective bounding box enclosing the entire selection group
        if (collectiveBounds != null) {
          canvas.drawRect(collectiveBounds, boxPaint);

          // 4 corner handles on the unified group bounding box
          final List<Offset> groupCorners = [
            collectiveBounds.topLeft,
            collectiveBounds.topRight,
            collectiveBounds.bottomLeft,
            collectiveBounds.bottomRight,
          ];

          final double effectiveGroupHandleRadius = math.min(
            handleRadius,
            math.min(collectiveBounds.width, collectiveBounds.height) * 0.35,
          );

          for (final corner in groupCorners) {
            canvas.drawCircle(corner, effectiveGroupHandleRadius, handleFill);
            canvas.drawCircle(corner, effectiveGroupHandleRadius, handleStroke);
          }

          // Top rotation handle stalk & knob on the unified group bounding box
          final double stalkLength = 22.0 / scene.viewport.zoomScale;
          final Offset stalkStart = Offset(
            collectiveBounds.center.dx,
            collectiveBounds.top,
          );
          final Offset rotateKnob = Offset(
            collectiveBounds.center.dx,
            collectiveBounds.top - stalkLength,
          );

          canvas.drawLine(stalkStart, rotateKnob, boxPaint);
          canvas.drawCircle(rotateKnob, effectiveGroupHandleRadius, handleFill);
          canvas.drawCircle(rotateKnob, effectiveGroupHandleRadius, handleStroke);
        }
      } else {
        // Single-selection mode:
        for (final obj in scene.objects) {
          if (scene.selectedIds.contains(obj.id)) {
            final CanvasObject targetObj = draftMap[obj.id] ?? obj;
            final Rect bounds = targetObj.bounds;

            // Draw selection outline
            canvas.drawRect(bounds, boxPaint);

            // Draw 4 corner handles
            final List<Offset> corners = [
              bounds.topLeft,
              bounds.topRight,
              bounds.bottomLeft,
              bounds.bottomRight,
            ];

            final double screenMinDim =
                math.min(bounds.width, bounds.height) *
                    scene.viewport.zoomScale;
            final double effectiveHandleRadius = math.min(
              handleRadius,
              math.min(bounds.width, bounds.height) * 0.35,
            );

            for (final corner in corners) {
              canvas.drawCircle(corner, effectiveHandleRadius, handleFill);
              canvas.drawCircle(corner, effectiveHandleRadius, handleStroke);
            }

            // Draw top rotation handle stalk & knob
            final double stalkLength = 22.0 / scene.viewport.zoomScale;
            final Offset stalkStart = Offset(bounds.center.dx, bounds.top);
            final Offset rotateKnob = Offset(
              bounds.center.dx,
              bounds.top - stalkLength,
            );

            canvas.drawLine(stalkStart, rotateKnob, boxPaint);
            canvas.drawCircle(rotateKnob, effectiveHandleRadius, handleFill);
            canvas.drawCircle(rotateKnob, effectiveHandleRadius, handleStroke);

            // If the selected object is a PathObject, render its anchor nodes along the curve
            // only when explicitly enabled or for simple shapes (<= 8 anchors) when sufficiently sized on screen
            // to prevent visual clutter and green dot overload on small vector elements.
            if (targetObj is PathObject) {
              final nodes = PathNodeEngine.extractNodes(targetObj);
              final anchorCount = nodes.where((n) => n.isAnchor).length;
              if (showPathNodes ||
                  (screenMinDim >= 36.0 &&
                      anchorCount <=
                          PathSubpathEngine.kMaxSelectModeAnchorThreshold)) {
                _paintPathAnchorNodes(canvas, targetObj);
              }
            }
          }
        }
      }

      // If actively rotating on canvas in SelectTool, render radial sector and degree badge
      if (activeTool is SelectTool) {
        final selectTool = activeTool as SelectTool;
        if (selectTool.isRotating && selectTool.rotatePivot != null) {
          _paintRotationOverlay(
            canvas,
            selectTool.rotatePivot!,
            selectTool.currentRotationAngle,
          );
        }

        // 5. Render Figma-style Smart Alignment Guides when moving objects
        if (selectTool.activeGuides.isNotEmpty) {
          _paintAlignmentGuides(canvas, selectTool.activeGuides);
        }
      }
    }

    canvas.restore();
  }

  void _paintAlignmentGuides(Canvas canvas, List<AlignmentGuide> guides) {
    final double zoom = scene.viewport.zoomScale.clamp(0.05, 20.0);
    final double strokeWidth = 1.0 / zoom;
    final double crossTickLength = 4.0 / zoom;
    const Color guideColor = Color(
      0xFFFF3366,
    ); // Vibrant Figma-style snap guide pink

    final Paint guidePaint = Paint()
      ..color = guideColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final Paint glowPaint = Paint()
      ..color = guideColor.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0 / zoom;

    final Paint centerMarkerFill = Paint()
      ..color = guideColor
      ..style = PaintingStyle.fill;

    for (final guide in guides) {
      if (guide.isVertical) {
        final double x = guide.coordinate;
        final double y1 = guide.start;
        final double y2 = guide.end;

        // Subtle glow underlay
        canvas.drawLine(Offset(x, y1), Offset(x, y2), glowPaint);
        // Crisp 1px guide line
        canvas.drawLine(Offset(x, y1), Offset(x, y2), guidePaint);

        // Perpendicular cross ticks at endpoints
        canvas.drawLine(
          Offset(x - crossTickLength, y1),
          Offset(x + crossTickLength, y1),
          guidePaint,
        );
        canvas.drawLine(
          Offset(x - crossTickLength, y2),
          Offset(x + crossTickLength, y2),
          guidePaint,
        );

        // Center diamond badge if center-to-center aligned
        if (guide.isCenter) {
          final double centerY = (y1 + y2) / 2.0;
          final double d = 3.2 / zoom;
          final Path diamond = Path()
            ..moveTo(x, centerY - d)
            ..lineTo(x + d, centerY)
            ..lineTo(x, centerY + d)
            ..lineTo(x - d, centerY)
            ..close();
          canvas.drawPath(diamond, centerMarkerFill);
        }
      } else {
        final double y = guide.coordinate;
        final double x1 = guide.start;
        final double x2 = guide.end;

        // Subtle glow underlay
        canvas.drawLine(Offset(x1, y), Offset(x2, y), glowPaint);
        // Crisp 1px guide line
        canvas.drawLine(Offset(x1, y), Offset(x2, y), guidePaint);

        // Perpendicular cross ticks at endpoints
        canvas.drawLine(
          Offset(x1, y - crossTickLength),
          Offset(x1, y + crossTickLength),
          guidePaint,
        );
        canvas.drawLine(
          Offset(x2, y - crossTickLength),
          Offset(x2, y + crossTickLength),
          guidePaint,
        );

        // Center diamond badge if center-to-center aligned
        if (guide.isCenter) {
          final double centerX = (x1 + x2) / 2.0;
          final double d = 3.2 / zoom;
          final Path diamond = Path()
            ..moveTo(centerX, y - d)
            ..lineTo(centerX + d, y)
            ..lineTo(centerX, y + d)
            ..lineTo(centerX - d, y)
            ..close();
          canvas.drawPath(diamond, centerMarkerFill);
        }
      }
    }
  }

  void _paintRotationOverlay(Canvas canvas, Offset pivot, double angleRad) {
    final double zoom = scene.viewport.zoomScale.clamp(0.05, 20.0);
    final double radius = 48.0 / zoom;

    // Translucent radial segment
    if (angleRad.abs() > 0.01) {
      final Paint wedgePaint = Paint()
        ..color = selectionColor.withValues(alpha: 0.22)
        ..style = PaintingStyle.fill;

      final Path wedgePath = Path()
        ..moveTo(pivot.dx, pivot.dy)
        ..arcTo(
          Rect.fromCircle(center: pivot, radius: radius),
          -math.pi / 2.0,
          angleRad,
          false,
        )
        ..close();
      canvas.drawPath(wedgePath, wedgePaint);

      final Paint arcBorder = Paint()
        ..color = selectionColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / zoom;

      canvas.drawArc(
        Rect.fromCircle(center: pivot, radius: radius),
        -math.pi / 2.0,
        angleRad,
        false,
        arcBorder,
      );
    }

    // Floating angle badge
    final double deg = (angleRad * 180.0 / math.pi);
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: '${deg.round()}°',
        style: TextStyle(
          color: selectionColor,
          fontSize: 12.0 / zoom,
          fontWeight: FontWeight.w700,
          fontFamily: 'monospace',
          backgroundColor: const Color(0xCC111318),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    tp.paint(
      canvas,
      Offset(
        pivot.dx - tp.width / 2.0,
        pivot.dy - radius - tp.height - (6.0 / zoom),
      ),
    );
  }

  void _paintPathAnchorNodes(Canvas canvas, PathObject pathObj) {
    final double zoom = scene.viewport.zoomScale.clamp(0.05, 20.0);
    final double nodeRadius = 4.5 / zoom;
    final double strokeWidth = 1.8 / zoom;

    final Paint nodeFill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final Paint nodeStroke = Paint()
      ..color = selectionColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final nodes = PathNodeEngine.extractNodes(pathObj);
    for (final node in nodes) {
      if (node.isAnchor) {
        canvas.drawCircle(node.position, nodeRadius, nodeFill);
        canvas.drawCircle(node.position, nodeRadius, nodeStroke);
      }
    }
  }

  void _paintVectorEditMode(
    Canvas canvas,
    PathObject pathObj,
    PathNode? activeNode,
  ) {
    final double zoom = scene.viewport.zoomScale.clamp(0.05, 20.0);
    final nodes = PathNodeEngine.extractNodes(pathObj);
    final bool isDensePath = nodes.length > 16;

    // Adapt node radius to avoid overlapping visual noise on dense paths
    final double anchorRadius = (isDensePath ? 3.0 : 4.0) / zoom;
    final double controlRadius = (isDensePath ? 2.5 : 3.2) / zoom;
    final double strokeWidth = 1.2 / zoom;

    // Subtle outline of the path itself
    final Paint pathOutlinePaint = Paint()
      ..color = selectionColor.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(pathObj.path, pathOutlinePaint);

    final Paint whiskerPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / zoom;

    final Paint controlFill = Paint()
      ..color =
          const Color(0xFF8FD8FF) // Cyan for control points
      ..style = PaintingStyle.fill;

    final Paint controlStroke = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / zoom;

    final Paint anchorFill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final Paint anchorStroke = Paint()
      ..color = selectionColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final Paint activePaint = Paint()
      ..color = selectionColor
      ..style = PaintingStyle.fill;

    // Determine which control handles to display:
    // In Figma / Illustrator standard workflow, Bézier tangent handles are ONLY
    // rendered for the active/selected anchor or its associated handles.
    // For small/simple paths (<= 16 nodes), all handles are safe to display;
    // for complex paths, we only show handles for the active anchor to avoid overwhelming clutter.
    final Offset? activeAnchorPos = activeNode == null
        ? null
        : (activeNode.isAnchor ? activeNode.position : activeNode.parentAnchor);

    // 1. Draw whisker connector lines for control handles
    for (final node in nodes) {
      if (!node.isAnchor && node.parentAnchor != null) {
        final bool shouldShow =
            !isDensePath ||
            (activeAnchorPos != null && node.parentAnchor == activeAnchorPos);
        if (shouldShow) {
          canvas.drawLine(node.parentAnchor!, node.position, whiskerPaint);
        }
      }
    }

    // 2. Draw control handles (tangents)
    for (final node in nodes) {
      if (!node.isAnchor) {
        final bool shouldShow =
            !isDensePath ||
            (activeAnchorPos != null && node.parentAnchor == activeAnchorPos);
        if (shouldShow) {
          final bool isActive = activeNode == node;
          canvas.drawCircle(
            node.position,
            controlRadius,
            isActive ? activePaint : controlFill,
          );
          canvas.drawCircle(node.position, controlRadius, controlStroke);
        }
      }
    }

    // 3. Draw anchor vertices
    for (final node in nodes) {
      if (node.isAnchor) {
        final bool isActive = activeNode == node;
        canvas.drawCircle(
          node.position,
          anchorRadius,
          isActive ? activePaint : anchorFill,
        );
        canvas.drawCircle(node.position, anchorRadius, anchorStroke);
      }
    }
  }

  @override
  bool shouldRepaint(OverlayPainter oldDelegate) {
    return oldDelegate.scene != scene ||
        oldDelegate.draftObject != draftObject ||
        !listEquals(oldDelegate.draftObjects, draftObjects) ||
        oldDelegate.marqueeRect != marqueeRect ||
        oldDelegate.selectionColor != selectionColor ||
        oldDelegate.activeTool != activeTool ||
        oldDelegate.showPathNodes != showPathNodes ||
        (activeTool is PathEditTool);
  }
}
