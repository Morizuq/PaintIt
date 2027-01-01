import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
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
import 'package:paintit/features/canvas_engine/presentation/widgets/keyboard_shortcuts_dialog.dart';
import 'package:paintit/shared/design_system/widgets/paint_it_logo.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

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

    final canvasController = ref.read(canvasControllerProvider.notifier);
    final toolController = ref.read(toolControllerProvider.notifier);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isHorizontal = orientation == Axis.horizontal;

    Widget gap([double size = AppSpacing.xxs]) {
      return SizedBox(
        width: isHorizontal ? size : 0,
        height: isHorizontal ? 0 : size,
      );
    }

    final children = <Widget>[
      // PaintIt Brand mark
      Padding(
        padding: isHorizontal
            ? const EdgeInsets.symmetric(horizontal: AppSpacing.xxs)
            : const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: const PaintItLogo(width: 22, height: 22, showBackground: false),
      ),
      gap(AppSpacing.s),

      // Tool: Select
      _ToolButton(
        icon: Icons.near_me_outlined,
        tooltip: 'Select (V)',
        isActive: activeTool is SelectTool,
        onPressed: () => toolController.setTool(SelectTool()),
      ),
      gap(),

      if (activeTool is PathEditTool) ...[
        _ToolButton(
          icon: Icons.gesture_rounded,
          tooltip: 'Vector Edit Mode (Esc or click to exit)',
          isActive: true,
          onPressed: () => toolController.setTool(SelectTool()),
          ),
        gap(),
      ],

      // Tool: Hand / Pan
      _ToolButton(
        icon: Icons.pan_tool_outlined,
        tooltip: 'Hand / Pan (H or Space)',
        isActive: activeTool is HandTool,
        onPressed: () => toolController.setTool(HandTool()),
      ),
      gap(),

      // Tool: Rectangle
      _ToolButton(
        icon: Icons.crop_square_rounded,
        tooltip: 'Rectangle (R)',
        isActive: activeTool is RectangleTool,
        onPressed: () => toolController.setTool(RectangleTool()),
      ),
      gap(),

      // Tool: Circle
      _ToolButton(
        icon: Icons.circle_outlined,
        tooltip: 'Circle (C)',
        isActive: activeTool is CircleTool,
        onPressed: () => toolController.setTool(CircleTool()),
      ),
      gap(),

      // Tool: Line
      _ToolButton(
        icon: Icons.horizontal_rule_rounded,
        tooltip: 'Line (L)',
        isActive: activeTool is LineTool,
        onPressed: () => toolController.setTool(LineTool()),
      ),
      gap(),

      // Tool: Arc
      _ToolButton(
        icon: Icons.incomplete_circle_rounded,
        tooltip: 'Arc (A)',
        isActive: activeTool is ArcTool,
        onPressed: () => toolController.setTool(ArcTool()),
      ),
      gap(),

      // Tool: Polygon / Pen
      _ToolButton(
        icon: Icons.polyline_rounded,
        tooltip: 'Polygon / Pen (P)',
        isActive: activeTool is PolygonTool,
        onPressed: () => toolController.setTool(PolygonTool()),
      ),

      gap(AppSpacing.s),

      // Undo
      IconButton(
        icon: const Icon(Icons.undo_rounded, size: WorkbenchIcons.xl),
        tooltip: 'Undo (⌘Z)',
        onPressed: canUndo ? canvasController.undo : null,
      ),

      // Redo
      IconButton(
        icon: const Icon(Icons.redo_rounded, size: WorkbenchIcons.xl),
        tooltip: 'Redo (⇧⌘Z)',
        onPressed: canRedo ? canvasController.redo : null,
      ),

      gap(AppSpacing.s),

      // Import Complex Shape / SVG
      IconButton(
        icon: const Icon(Icons.auto_awesome_rounded, size: WorkbenchIcons.xl),
        tooltip: 'Import Complex Shape / SVG',
        onPressed: () => ImportShapeDialog.show(context),
      ),

      // Raster Image to CustomPainter / Lightbox
      IconButton(
        icon: const Icon(Icons.image_search_rounded, size: WorkbenchIcons.xl),
        tooltip: 'Raster Image to CustomPainter / Lightbox',
        onPressed: () => ImageUploadModal.show(context),
      ),

      // Export Studio (SVG, PNG, Flutter Code): the one solid accent in the chrome
      Tooltip(
        message: 'Export Studio (SVG, PNG, Flutter Code)',
        child: Material(
          color: WorkbenchColors.accent,
          borderRadius: WorkbenchRadii.field,
          child: InkWell(
            borderRadius: WorkbenchRadii.field,
            onTap: () => CodegenModal.show(context),
            child: const Padding(
              padding: EdgeInsets.all(WorkbenchGaps.tight),
              child: Icon(
                Icons.ios_share_rounded,
                size: WorkbenchIcons.xl,
                color: Colors.black,
              ),
            ),
          ),
        ),
      ),

      gap(AppSpacing.s),

      // Keyboard Shortcuts Reference (Cmd/Ctrl + /)
      IconButton(
        icon: const Icon(Icons.keyboard, size: WorkbenchIcons.xl),
        tooltip: 'Keyboard Shortcuts Reference (Cmd/Ctrl + /)',
        onPressed: () => KeyboardShortcutsDialog.show(context),
      ),
    ];

    return Container(
      padding: isHorizontal
          ? const EdgeInsets.symmetric(horizontal: WorkbenchGaps.cozy, vertical: WorkbenchGaps.tight)
          : const EdgeInsets.symmetric(horizontal: WorkbenchGaps.tight, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? WorkbenchColors.panelDark : Colors.white,
        borderRadius: WorkbenchRadii.panel,
        border: Border.all(
          color: isDark ? WorkbenchColors.hairlineDark : WorkbenchColors.hairlineLight,
          width: WorkbenchBorders.thin,
        ),
        boxShadow: const [
          BoxShadow(
            color: WorkbenchColors.shadow,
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

  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Single neutral selected state: filled surface plus full-strength icon.
    // Lime stays reserved for the selection on the canvas.
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isActive
            ? WorkbenchColors.selectedNeutral
            : Colors.transparent,
        borderRadius: WorkbenchRadii.field,
        child: InkWell(
          borderRadius: WorkbenchRadii.field,
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(
              minWidth: WorkbenchMetrics.rowCompact,
              minHeight: WorkbenchMetrics.rowCompact,
            ),
            padding: const EdgeInsets.all(WorkbenchGaps.tight),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: WorkbenchIcons.xl,
              color: isActive
                  ? Theme.of(context).colorScheme.onSurface
                  : (isDark
                        ? WorkbenchColors.iconMutedDark
                        : WorkbenchColors.iconMutedLight),
            ),
          ),
        ),
      ),
    );
  }
}
