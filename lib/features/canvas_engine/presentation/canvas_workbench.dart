import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/tools/arc_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/circle_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/hand_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/line_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/polygon_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/rectangle_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/gesture_surface.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/grid_painter.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/overlay_painter.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/reference_image_painter.dart';
import 'package:paintit/features/canvas_engine/presentation/painters/scene_painter.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/canvas_minimap.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/canvas_toolbar.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/inspector_panel.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/keyboard_shortcuts_dialog.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/layers_panel.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/offscreen_beacon_overlay.dart';

/// The central workspace assembling isolated multi-layered CustomPainters,
/// gesture surfaces, floating tools, offscreen beacon indicators, and HUD readouts.
class CanvasWorkbench extends ConsumerStatefulWidget {
  const CanvasWorkbench({super.key});

  @override
  ConsumerState<CanvasWorkbench> createState() => _CanvasWorkbenchState();
}

class _CanvasWorkbenchState extends ConsumerState<CanvasWorkbench> {
  final FocusNode _focusNode = FocusNode();
  bool _isInspectorCollapsed = false;
  bool _isLayersCollapsed = false;
  Size _lastScreenSize = Size.zero;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _focusNode.dispose();
    super.dispose();
  }

  bool get _isTextInputFocused {
    final primaryFocus = FocusManager.instance.primaryFocus;
    if (primaryFocus == null) return false;
    final context = primaryFocus.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null ||
        context.findAncestorStateOfType<EditableTextState>() != null;
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;

    if (_isTextInputFocused) {
      return false;
    }

    final result = _handleWorkbenchKey(event, _lastScreenSize);
    return result == KeyEventResult.handled;
  }

  KeyEventResult _handleWorkbenchKey(KeyEvent event, Size screenSize) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (_isTextInputFocused) {
      return KeyEventResult.ignored;
    }

    final bool isMeta =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.metaLeft,
        ) ||
        HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.metaRight,
        );
    final bool isControl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.controlLeft,
        ) ||
        HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.controlRight,
        );
    final bool isShift =
        HardwareKeyboard.instance.isShiftPressed ||
        HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.shiftLeft,
        ) ||
        HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.shiftRight,
        );

    final canvasController = ref.read(canvasControllerProvider.notifier);
    final toolController = ref.read(toolControllerProvider.notifier);

    // Zoom to Fit All: 'F' or Shift+1
    if ((event.logicalKey == LogicalKeyboardKey.keyF &&
            !isMeta &&
            !isControl) ||
        (isShift && event.logicalKey == LogicalKeyboardKey.digit1)) {
      canvasController.zoomToFitAll(screenSize);
      return KeyEventResult.handled;
    }

    // Zoom to Selection: Shift+2
    if (isShift && event.logicalKey == LogicalKeyboardKey.digit2) {
      canvasController.zoomToSelection(screenSize);
      return KeyEventResult.handled;
    }

    // Tools
    if (!isMeta && !isControl && !isShift) {
      if (event.logicalKey == LogicalKeyboardKey.keyV) {
        toolController.setTool(SelectTool());
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyH) {
        toolController.setTool(HandTool());
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyR) {
        toolController.setTool(RectangleTool());
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyC) {
        toolController.setTool(CircleTool());
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyL) {
        toolController.setTool(LineTool());
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyA) {
        toolController.setTool(ArcTool());
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyP) {
        toolController.setTool(PolygonTool());
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.delete ||
          event.logicalKey == LogicalKeyboardKey.backspace) {
        canvasController.deleteSelected();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.equal ||
          event.logicalKey == LogicalKeyboardKey.add) {
        canvasController.zoomIn(screenSize);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.minus) {
        canvasController.zoomOut(screenSize);
        return KeyEventResult.handled;
      }
    }

    // Modifier-based Shortcuts: Cmd / Ctrl + ...
    if (isMeta || isControl) {
      // Select All: Cmd/Ctrl + A
      if (event.logicalKey == LogicalKeyboardKey.keyA) {
        canvasController.selectAll();
        return KeyEventResult.handled;
      }

      // Copy: Cmd/Ctrl + C
      if (event.logicalKey == LogicalKeyboardKey.keyC) {
        canvasController.copySelection();
        return KeyEventResult.handled;
      }

      // Paste: Cmd/Ctrl + V
      if (event.logicalKey == LogicalKeyboardKey.keyV) {
        canvasController.paste();
        return KeyEventResult.handled;
      }

      // Duplicate: Cmd/Ctrl + D
      if (event.logicalKey == LogicalKeyboardKey.keyD) {
        canvasController.duplicateSelection();
        return KeyEventResult.handled;
      }

      // Group: Cmd/Ctrl + G (without Shift)
      if (event.logicalKey == LogicalKeyboardKey.keyG && !isShift) {
        canvasController.groupSelected();
        return KeyEventResult.handled;
      }

      // Ungroup: Cmd/Ctrl + Shift + G
      if (event.logicalKey == LogicalKeyboardKey.keyG && isShift) {
        canvasController.ungroupSelected();
        return KeyEventResult.handled;
      }

      // Undo: Cmd/Ctrl + Z (without Shift)
      if (event.logicalKey == LogicalKeyboardKey.keyZ && !isShift) {
        canvasController.undo();
        return KeyEventResult.handled;
      }

      // Redo: Cmd/Ctrl + Shift + Z
      if (event.logicalKey == LogicalKeyboardKey.keyZ && isShift) {
        canvasController.redo();
        return KeyEventResult.handled;
      }

      // Bring to Front: Cmd/Ctrl + Shift + ]
      if (event.logicalKey == LogicalKeyboardKey.bracketRight && isShift) {
        canvasController.bringToFront();
        return KeyEventResult.handled;
      }

      // Bring Forward: Cmd/Ctrl + ]
      if (event.logicalKey == LogicalKeyboardKey.bracketRight && !isShift) {
        canvasController.bringForward();
        return KeyEventResult.handled;
      }

      // Send to Back: Cmd/Ctrl + Shift + [
      if (event.logicalKey == LogicalKeyboardKey.bracketLeft && isShift) {
        canvasController.sendToBack();
        return KeyEventResult.handled;
      }

      // Send Backward: Cmd/Ctrl + [
      if (event.logicalKey == LogicalKeyboardKey.bracketLeft && !isShift) {
        canvasController.sendBackward();
        return KeyEventResult.handled;
      }

      // Reset Zoom to 100%: Cmd/Ctrl + 0
      if (event.logicalKey == LogicalKeyboardKey.digit0) {
        canvasController.updateViewport(
          const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
        );
        return KeyEventResult.handled;
      }

      // Zoom In: Cmd/Ctrl + = or Cmd/Ctrl + +
      if (event.logicalKey == LogicalKeyboardKey.equal ||
          event.logicalKey == LogicalKeyboardKey.add) {
        canvasController.zoomIn(screenSize);
        return KeyEventResult.handled;
      }

      // Zoom Out: Cmd/Ctrl + -
      if (event.logicalKey == LogicalKeyboardKey.minus) {
        canvasController.zoomOut(screenSize);
        return KeyEventResult.handled;
      }

      // Keyboard Shortcuts Reference: Cmd/Ctrl + /
      if (event.logicalKey == LogicalKeyboardKey.slash) {
        KeyboardShortcutsDialog.show(context);
        return KeyEventResult.handled;
      }
    }

    // Escape or Enter exits PathEditTool back to standard SelectTool
    if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.enter) {
      final activeTool = ref.read(toolControllerProvider);
      if (activeTool.name == 'Vector Edit') {
        ref.read(toolControllerProvider.notifier).setTool(SelectTool());
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final engineState = ref.watch(canvasControllerProvider);
    final activeTool = ref.watch(toolControllerProvider);
    final scene = engineState.scene;
    final viewport = scene.viewport;

    const Color backgroundColor = Color(0xFF0B0C0F);
    const Color gridColor = Color(0x1F808080);
    const Color axisColor = Color(0x59808080);
    const Color selectionColor = Color(0xFFB9FF66);

    return LayoutBuilder(
      builder: (context, constraints) {
        final Size screenSize = Size(
          constraints.maxWidth,
          constraints.maxHeight,
        );
        _lastScreenSize = screenSize;

        final bool isMobile = constraints.maxWidth < 768;

        return Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: (node, event) => _handleWorkbenchKey(event, screenSize),
          child: Scaffold(
            backgroundColor: backgroundColor,
            body: Stack(
              children: [
                // Layer 1: Infinite Background Grid (RepaintBoundary cached)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: GridPainter(
                        viewport: viewport,
                        gridColor: gridColor,
                        axisColor: axisColor,
                      ),
                    ),
                  ),
                ),

                // Layer 1.5: Reference Lightbox Backdrop (Underlay for manual tracing)
                if (engineState.referenceImage != null)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: ReferenceImagePainter(
                        referenceImage: engineState.referenceImage,
                        viewport: viewport,
                      ),
                    ),
                  ),

                // Layer 2: Persistent Scene Geometry (RepaintBoundary cached)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: ScenePainter(
                        scene: scene,
                        hiddenObjectIds: {
                          ...scene.hiddenIds,
                          if (engineState.draftObjects != null)
                            ...engineState.draftObjects!.map((o) => o.id)
                          else if (engineState.draftObject != null)
                            engineState.draftObject!.id,
                        },
                      ),
                    ),
                  ),
                ),

                // Layer 3: High-frequency Transient Overlays (Selection & Draft Previews)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: OverlayPainter(
                        scene: scene,
                        draftObjects: engineState.draftObjects,
                        draftObject: engineState.draftObject,
                        marqueeRect: engineState.marqueeRect,
                        selectionColor: selectionColor,
                        activeTool: activeTool,
                      ),
                    ),
                  ),
                ),

                // Layer 4: Transparent Pointer & Gesture Normalization Surface
                const Positioned.fill(child: GestureSurface()),

                // Layer 5: Offscreen Object Beacon Radar (points to objects outside viewport)
                const Positioned.fill(child: OffscreenBeaconOverlay()),

                // Left Sidebar: Figma/Photoshop-style Layers & Groups Panel (Desktop/Tablet)
                if (!isMobile)
                  Positioned(
                    top: 72,
                    left: 16,
                    child: LayersPanel(
                      isCollapsed: _isLayersCollapsed,
                      onToggleCollapse: () {
                        setState(() {
                          _isLayersCollapsed = !_isLayersCollapsed;
                        });
                      },
                    ),
                  ),

                // Floating Right Inspector Panel (collapsible)
                Positioned(
                  top: 72,
                  right: 16,
                  child: InspectorPanel(
                    isCollapsed: _isInspectorCollapsed,
                    onToggleCollapse: () {
                      setState(() {
                        _isInspectorCollapsed = !_isInspectorCollapsed;
                      });
                    },
                  ),
                ),

                // Responsive Tool Rail / Toolbar
                if (isMobile)
                  // Mobile / Narrow: Vertical Left Tool Rail
                  Positioned(
                    top: 16,
                    left: 16,
                    bottom: 72,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(
                          context,
                        ).copyWith(scrollbars: false),
                        child: const SingleChildScrollView(
                          scrollDirection: Axis.vertical,
                          child: CanvasToolbar(orientation: Axis.vertical),
                        ),
                      ),
                    ),
                  )
                else
                  // Desktop / Tablet: Horizontal Top Toolbar centered across workbench
                  Positioned(
                    top: 16,
                    left: 16,
                    right: 16,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(
                          context,
                        ).copyWith(scrollbars: false),
                        child: const SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: CanvasToolbar(orientation: Axis.horizontal),
                        ),
                      ),
                    ),
                  ),

                // Floating Bottom Right: Interactive Mini-Map Navigator
                Positioned(
                  bottom: 20,
                  right: 20,
                  child: CanvasMinimap(screenSize: screenSize),
                ),

                // Mobile Floating Layers Button
                if (isMobile)
                  Positioned(
                    bottom: 76,
                    left: 16,
                    child: FloatingActionButton.small(
                      heroTag: 'mobile_layers_toggle',
                      tooltip: 'Layers',
                      backgroundColor: const Color(0xFF1B1D24),
                      foregroundColor: const Color(0xFFB9FF66),
                      child: const Icon(Icons.layers_rounded, size: 18),
                      onPressed: () {
                        showModalBottomSheet(
                          context: context,
                          backgroundColor: Colors.transparent,
                          isScrollControlled: true,
                          builder: (context) => const Padding(
                            padding: EdgeInsets.all(16),
                            child: LayersPanel(),
                          ),
                        );
                      },
                    ),
                  ),

                // Bottom Left: Viewport, Selection & Status HUD
                Positioned(
                  bottom: 20,
                  left: isMobile ? 20 : (_isLayersCollapsed ? 80 : 296),
                  child: _StatusHud(
                    zoomScale: viewport.zoomScale,
                    objectCount: scene.objects.length,
                    selectedCount: scene.selectedIds.length,
                    statusNotice: engineState.statusNotice,
                    onZoomIn: () {
                      ref
                          .read(canvasControllerProvider.notifier)
                          .zoomIn(screenSize);
                    },
                    onZoomOut: () {
                      ref
                          .read(canvasControllerProvider.notifier)
                          .zoomOut(screenSize);
                    },
                    onSetZoom: (scale) {
                      ref
                          .read(canvasControllerProvider.notifier)
                          .setZoomScale(scale, screenSize);
                    },
                    onFitAll: () {
                      ref
                          .read(canvasControllerProvider.notifier)
                          .zoomToFitAll(screenSize);
                    },
                    onFitSelection: () {
                      ref
                          .read(canvasControllerProvider.notifier)
                          .zoomToSelection(screenSize);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatusHud extends StatelessWidget {
  final double zoomScale;
  final int objectCount;
  final int selectedCount;
  final String? statusNotice;
  final VoidCallback onFitAll;
  final VoidCallback onFitSelection;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final ValueChanged<double> onSetZoom;

  const _StatusHud({
    required this.zoomScale,
    required this.objectCount,
    required this.selectedCount,
    this.statusNotice,
    required this.onFitAll,
    required this.onFitSelection,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onSetZoom,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final int zoomPercent = (zoomScale * 100).round();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xCC171920) : const Color(0xCCFFFFFF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Zoom Out (Cmd -)',
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: onZoomOut,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.remove_rounded, size: 14),
              ),
            ),
          ),
          const SizedBox(width: 4),
          PopupMenuButton<double>(
            tooltip: 'Zoom Presets',
            initialValue: zoomScale,
            onSelected: onSetZoom,
            itemBuilder: (context) => const [
              PopupMenuItem(value: 0.25, child: Text('25%')),
              PopupMenuItem(value: 0.50, child: Text('50%')),
              PopupMenuItem(value: 1.00, child: Text('100% (Reset)')),
              PopupMenuItem(value: 2.00, child: Text('200%')),
              PopupMenuItem(value: 4.00, child: Text('400%')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                '$zoomPercent%',
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: 'Zoom In (Cmd +)',
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: onZoomIn,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.add_rounded, size: 14),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Fit All to Screen (F)',
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: onFitAll,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.fit_screen_rounded, size: 14),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 14,
            color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
          ),
          const SizedBox(width: 10),
          Text(
            '$objectCount ${objectCount == 1 ? "object" : "objects"}',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          if (selectedCount > 0) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Focus Selected (Shift+2)',
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onFitSelection,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFB9FF66).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$selectedCount selected',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFB9FF66),
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.center_focus_weak_rounded,
                        size: 11,
                        color: Color(0xFFB9FF66),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (statusNotice != null) ...[
            const SizedBox(width: 8),
            Container(
              width: 1,
              height: 14,
              color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0x33B9FF66),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                statusNotice!,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB9FF66),
                ),
              ),
            ),
          ],
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 14,
            color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Keyboard Shortcuts Reference (Cmd/Ctrl + /)',
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => KeyboardShortcutsDialog.show(context),
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(
                  Icons.keyboard_command_key_rounded,
                  size: 14,
                  color: Colors.grey,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
