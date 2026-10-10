import 'package:flutter/material.dart';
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
import 'package:paintit/features/canvas_engine/domain/tools/path_edit_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/codegen_drawer.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/image_upload_modal.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/import_shape_dialog.dart';
import 'package:paintit/shared/design_system/widgets/paint_it_logo.dart';

/// Floating workbench toolbar with tool selection, undo/redo, and canvas actions.
class CanvasToolbar extends ConsumerWidget {
  final Axis orientation;

  const CanvasToolbar({super.key, this.orientation = Axis.horizontal});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTool = ref.watch(toolControllerProvider);
    final canUndo = ref.watch(
      canvasControllerProvider.select((s) => s.canUndo),
    );
    final canRedo = ref.watch(
      canvasControllerProvider.select((s) => s.canRedo),
    );
    final hasSelection = ref.watch(
      canvasControllerProvider.select((s) => s.scene.selectedIds.isNotEmpty),
    );
    final selectedCount = ref.watch(
      canvasControllerProvider.select((s) => s.scene.selectedIds.length),
    );
    final hasGroupedSelection = ref.watch(
      canvasControllerProvider.select((s) =>
          s.scene.selectedIds.any((id) => s.scene.isGrouped(id))),
    );

    final canvasController = ref.read(canvasControllerProvider.notifier);
    final toolController = ref.read(toolControllerProvider.notifier);

    const accentColor = Color(0xFFB9FF66);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isHorizontal = orientation == Axis.horizontal;

    Widget gap([double size = 4]) {
      return SizedBox(
        width: isHorizontal ? size : 0,
        height: isHorizontal ? 0 : size,
      );
    }

    Widget divider() {
      return Container(
        height: isHorizontal ? 24 : 1,
        width: isHorizontal ? 1 : 24,
        margin: isHorizontal
            ? const EdgeInsets.symmetric(horizontal: 6)
            : const EdgeInsets.symmetric(vertical: 6),
        color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
      );
    }

    final children = <Widget>[
      // PaintIt Brand mark
      Padding(
        padding: isHorizontal
            ? const EdgeInsets.symmetric(horizontal: 4)
            : const EdgeInsets.symmetric(vertical: 4),
        child: const PaintItLogo(width: 22, height: 22, showBackground: false),
      ),
      Container(
        height: isHorizontal ? 18 : 1,
        width: isHorizontal ? 1 : 18,
        margin: isHorizontal
            ? const EdgeInsets.symmetric(horizontal: 6)
            : const EdgeInsets.symmetric(vertical: 6),
        color: isDark ? Colors.white12 : Colors.black12,
      ),

      // Tool: Select
      _ToolButton(
        icon: Icons.near_me_outlined,
        tooltip: 'Select (V)',
        isActive: activeTool is SelectTool,
        onPressed: () => toolController.setTool(SelectTool()),
        accentColor: accentColor,
      ),
      gap(),

      if (activeTool is PathEditTool) ...[
        _ToolButton(
          icon: Icons.gesture_rounded,
          tooltip: 'Vector Edit Mode (Esc or click to exit)',
          isActive: true,
          onPressed: () => toolController.setTool(SelectTool()),
          accentColor: accentColor,
        ),
        gap(),
      ],

      // Tool: Hand / Pan
      _ToolButton(
        icon: Icons.pan_tool_outlined,
        tooltip: 'Hand / Pan (H or Space)',
        isActive: activeTool is HandTool,
        onPressed: () => toolController.setTool(HandTool()),
        accentColor: accentColor,
      ),
      gap(),

      // Tool: Rectangle
      _ToolButton(
        icon: Icons.crop_square_rounded,
        tooltip: 'Rectangle (R)',
        isActive: activeTool is RectangleTool,
        onPressed: () => toolController.setTool(RectangleTool()),
        accentColor: accentColor,
      ),
      gap(),

      // Tool: Circle
      _ToolButton(
        icon: Icons.circle_outlined,
        tooltip: 'Circle (C)',
        isActive: activeTool is CircleTool,
        onPressed: () => toolController.setTool(CircleTool()),
        accentColor: accentColor,
      ),
      gap(),

      // Tool: Line
      _ToolButton(
        icon: Icons.horizontal_rule_rounded,
        tooltip: 'Line (L)',
        isActive: activeTool is LineTool,
        onPressed: () => toolController.setTool(LineTool()),
        accentColor: accentColor,
      ),
      gap(),

      // Tool: Arc
      _ToolButton(
        icon: Icons.incomplete_circle_rounded,
        tooltip: 'Arc (A)',
        isActive: activeTool is ArcTool,
        onPressed: () => toolController.setTool(ArcTool()),
        accentColor: accentColor,
      ),
      gap(),

      // Tool: Polygon / Pen
      _ToolButton(
        icon: Icons.polyline_rounded,
        tooltip: 'Polygon / Pen (P)',
        isActive: activeTool is PolygonTool,
        onPressed: () => toolController.setTool(PolygonTool()),
        accentColor: accentColor,
      ),

      divider(),

      // Undo
      IconButton(
        icon: const Icon(Icons.undo_rounded, size: 20),
        tooltip: 'Undo',
        onPressed: canUndo ? canvasController.undo : null,
      ),

      // Redo
      IconButton(
        icon: const Icon(Icons.redo_rounded, size: 20),
        tooltip: 'Redo',
        onPressed: canRedo ? canvasController.redo : null,
      ),

      // Delete Selected
      IconButton(
        icon: const Icon(Icons.delete_outline_rounded, size: 20),
        tooltip: 'Delete Selected',
        onPressed: hasSelection ? canvasController.deleteSelected : null,
      ),

      // Group / Ungroup Selected
      if (hasGroupedSelection) ...[
        IconButton(
          icon: const Icon(Icons.workspaces_outline, size: 20),
          tooltip: 'Ungroup (Cmd+Shift+G)',
          onPressed: canvasController.ungroupSelected,
        ),
      ] else if (selectedCount >= 2) ...[
        IconButton(
          icon: const Icon(Icons.workspaces_rounded, size: 20),
          tooltip: 'Group Selection (Cmd+G)',
          onPressed: canvasController.groupSelected,
        ),
      ],

      // Zoom to Fit All
      IconButton(
        icon: const Icon(Icons.fit_screen_rounded, size: 20),
        tooltip: 'Zoom to Fit All (F)',
        onPressed: () {
          final size = MediaQuery.sizeOf(context);
          canvasController.zoomToFitAll(size);
        },
      ),

      // Reset Viewport
      IconButton(
        icon: const Icon(Icons.center_focus_strong_outlined, size: 20),
        tooltip: 'Reset Viewport (100%)',
        onPressed: () => canvasController.updateViewport(
          const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
        ),
      ),

      divider(),

      // Import Complex Shape / SVG
      IconButton(
        icon: const Icon(Icons.auto_awesome_rounded, size: 20),
        tooltip: 'Import Complex Shape / SVG',
        onPressed: () => ImportShapeDialog.show(context),
      ),

      // Raster Image to CustomPainter / Lightbox
      IconButton(
        icon: const Icon(Icons.image_search_rounded, size: 20),
        tooltip: 'Raster Image to CustomPainter / Lightbox',
        onPressed: () => ImageUploadModal.show(context),
      ),

      // Export Studio (SVG, PNG, Flutter Code)
      IconButton(
        icon: const Icon(Icons.ios_share_rounded, size: 20),
        tooltip: 'Export Studio (SVG, PNG, Flutter Code)',
        onPressed: () => CodegenModal.show(context),
      ),
    ];

    return Container(
      padding: isHorizontal
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171920) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: isHorizontal
          ? Row(mainAxisSize: MainAxisSize.min, children: children)
          : Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final VoidCallback onPressed;
  final Color accentColor;

  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    required this.onPressed,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isActive
            ? (isDark
                  ? accentColor.withValues(alpha: 0.18)
                  : accentColor.withValues(alpha: 0.12))
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isActive
                    ? (isDark
                          ? accentColor.withValues(alpha: 0.6)
                          : accentColor.withValues(alpha: 0.45))
                    : Colors.transparent,
                width: 1,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: isActive
                  ? accentColor
                  : (isDark
                        ? const Color(0xFFA0A5B5)
                        : const Color(0xFF475569)),
            ),
          ),
        ),
      ),
    );
  }
}
