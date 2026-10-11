import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/hand_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/path_edit_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

/// Transparent interaction layer that normalizes raw pointer events from screen space
/// into world coordinates and dispatches them to the active [CanvasTool],
/// while supporting natural multi-modal canvas navigation (trackpad, spacebar drag, hand tool, mouse wheel).
class GestureSurface extends ConsumerStatefulWidget {
  const GestureSurface({super.key});

  @override
  ConsumerState<GestureSurface> createState() => _GestureSurfaceState();
}

class _GestureSurfaceState extends ConsumerState<GestureSurface> {
  Offset? _lastPanScreenPoint;
  bool _isSpacePressed = false;
  DateTime? _lastPointerDownTime;
  Offset? _lastPointerDownWorldPoint;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.space) {
      final bool isDown = event is KeyDownEvent || event is KeyRepeatEvent;
      if (_isSpacePressed != isDown) {
        setState(() {
          _isSpacePressed = isDown;
        });
      }
    }
    return false;
  }

  MouseCursor _resolveCursor(CanvasTool activeTool) {
    if (_lastPanScreenPoint != null) {
      return SystemMouseCursors.grabbing;
    }
    if (_isSpacePressed || activeTool is HandTool) {
      return SystemMouseCursors.grab;
    }
    if (activeTool is SelectTool) {
      return SystemMouseCursors.basic;
    }
    return SystemMouseCursors.precise;
  }

  @override
  Widget build(BuildContext context) {
    final viewport = ref.watch(
      canvasControllerProvider.select((s) => s.scene.viewport),
    );
    final controller = ref.read(canvasControllerProvider.notifier);
    final activeTool = ref.watch(toolControllerProvider);

    return MouseRegion(
      cursor: _resolveCursor(activeTool),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          FocusScope.of(context).unfocus();

          final bool isPanTrigger =
              event.buttons == kMiddleMouseButton ||
              event.buttons == kSecondaryMouseButton ||
              _isSpacePressed ||
              activeTool is HandTool;

          if (isPanTrigger) {
            _lastPanScreenPoint = event.localPosition;
            setState(() {});
            return;
          }

          final Offset worldPoint = viewport.screenToWorld(event.localPosition);
          final now = DateTime.now();

          // Double-click detection:
          // 1. If double-clicking a member of an already selected group/multi-selection,
          //    drill down to select ONLY that child object.
          // 2. If double-clicking an already isolated PathObject, enter PathEditTool.
          if (activeTool is SelectTool &&
              _lastPointerDownTime != null &&
              _lastPointerDownWorldPoint != null &&
              now.difference(_lastPointerDownTime!).inMilliseconds <= 350 &&
              (worldPoint - _lastPointerDownWorldPoint!).distance <= 8.0) {
            final hit = controller.currentScene.findTopmostObjectAt(worldPoint);
            if (hit != null) {
              final bool isGroupSelected =
                  controller.currentScene.selectedIds.length > 1 &&
                  controller.currentScene.selectedIds.contains(hit.id);
              if (isGroupSelected) {
                controller.setSelectedIds({hit.id});
                _lastPointerDownTime = null;
                _lastPointerDownWorldPoint = null;
                return;
              } else if (hit is PathObject) {
                ref
                    .read(toolControllerProvider.notifier)
                    .setTool(PathEditTool(targetObjectId: hit.id));
                _lastPointerDownTime = null;
                _lastPointerDownWorldPoint = null;
                return;
              }
            }
          }

          _lastPointerDownTime = now;
          _lastPointerDownWorldPoint = worldPoint;
          activeTool.onPointerDown(worldPoint, controller);
        },
        onPointerMove: (event) {
          if (_lastPanScreenPoint != null) {
            final Offset delta = event.localPosition - _lastPanScreenPoint!;
            _lastPanScreenPoint = event.localPosition;
            controller.panBy(delta);
            return;
          }

          final Offset worldPoint = viewport.screenToWorld(event.localPosition);
          activeTool.onPointerMove(worldPoint, controller);
        },
        onPointerUp: (event) {
          if (_lastPanScreenPoint != null) {
            _lastPanScreenPoint = null;
            setState(() {});
            return;
          }

          final Offset worldPoint = viewport.screenToWorld(event.localPosition);
          activeTool.onPointerUp(worldPoint, controller);
        },
        onPointerCancel: (_) {
          _lastPanScreenPoint = null;
          setState(() {});
          activeTool.onCancel(controller);
        },
        onPointerPanZoomUpdate: (event) {
          if (event.scale != 1.0) {
            controller.zoomAtScreenPoint(event.localPosition, event.scale);
          }
          if (event.panDelta != Offset.zero) {
            controller.panBy(event.panDelta);
          }
        },
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            final bool isZoomModifier =
                HardwareKeyboard.instance.isControlPressed ||
                HardwareKeyboard.instance.isMetaPressed ||
                HardwareKeyboard.instance.isAltPressed ||
                HardwareKeyboard.instance.isLogicalKeyPressed(
                  LogicalKeyboardKey.altLeft,
                ) ||
                HardwareKeyboard.instance.isLogicalKeyPressed(
                  LogicalKeyboardKey.altRight,
                );

            if (isZoomModifier) {
              // Explicit zoom via Ctrl/Cmd/Alt + Scroll
              final double zoomFactor = event.scrollDelta.dy > 0 ? 0.9 : 1.1;
              controller.zoomAtScreenPoint(event.localPosition, zoomFactor);
              return;
            }

            final bool isShift =
                HardwareKeyboard.instance.isShiftPressed ||
                HardwareKeyboard.instance.isLogicalKeyPressed(
                  LogicalKeyboardKey.shiftLeft,
                ) ||
                HardwareKeyboard.instance.isLogicalKeyPressed(
                  LogicalKeyboardKey.shiftRight,
                );

            if (isShift) {
              // Shift + mouse wheel -> Horizontal pan
              controller.panBy(Offset(-event.scrollDelta.dy, 0));
              return;
            }

            final bool isTrackpadSwipe =
                event.kind == PointerDeviceKind.trackpad ||
                (event.scrollDelta.dx != 0);

            if (isTrackpadSwipe) {
              // Continuous 2D trackpad swipe -> Pan canvas
              controller.panBy(-event.scrollDelta);
            } else {
              // Standard mouse wheel scroll -> Smooth zoom centered at cursor
              final double zoomFactor = event.scrollDelta.dy > 0 ? 0.9 : 1.1;
              controller.zoomAtScreenPoint(event.localPosition, zoomFactor);
            }
          }
        },
        child: const SizedBox.expand(),
      ),
    );
  }
}
