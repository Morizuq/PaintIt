import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

/// Interactive header row for a logical group in the Layers Panel.
///
/// Supports inline renaming (via double-click or edit action button)
/// and acts as a drag target to accept incoming layer drops.
class GroupHeaderRow extends StatefulWidget {
  final String groupId;
  final String groupName;
  final int memberCount;
  final bool isSelected;
  final bool isPartiallySelected;
  final bool isCollapsed;
  final bool isHidden;
  final bool isLocked;
  final bool showSelectionBox;
  final int depth;
  final VoidCallback onToggleCollapse;
  final VoidCallback onSelect;
  final VoidCallback onToggleVisibility;
  final VoidCallback onToggleLock;
  final VoidCallback onUngroup;
  final ValueChanged<String> onRename;
  final ValueChanged<String> onAcceptDrop;

  const GroupHeaderRow({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.memberCount,
    this.depth = 0,
    required this.isSelected,
    required this.isPartiallySelected,
    required this.isCollapsed,
    required this.isHidden,
    required this.isLocked,
    this.showSelectionBox = false,
    required this.onToggleCollapse,
    required this.onSelect,
    required this.onToggleVisibility,
    required this.onToggleLock,
    required this.onUngroup,
    required this.onRename,
    required this.onAcceptDrop,
  });

  @override
  State<GroupHeaderRow> createState() => _GroupHeaderRowState();
}

class _GroupHeaderRowState extends State<GroupHeaderRow> {
  bool _isEditing = false;
  late final TextEditingController _textController;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.groupName);
    _focusNode = FocusNode();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus && _isEditing) {
        _commitRename();
      }
    });
  }

  @override
  void didUpdateWidget(covariant GroupHeaderRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditing && oldWidget.groupName != widget.groupName) {
      _textController.text = widget.groupName;
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  int _lastTapMillis = 0;

  void _handleGroupTap() {
    if (_isEditing) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastTapMillis < 350) {
      _startEditing();
    } else {
      widget.onSelect();
    }
    _lastTapMillis = now;
  }

  void _startEditing() {
    setState(() {
      _isEditing = true;
      _textController.text = widget.groupName;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
        _textController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _textController.text.length,
        );
      }
    });
  }

  void _commitRename() {
    final trimmed = _textController.text.trim();
    if (mounted) {
      setState(() => _isEditing = false);
    }
    if (trimmed.isNotEmpty && trimmed != widget.groupName) {
      widget.onRename(trimmed);
    } else {
      _textController.text = widget.groupName;
    }
  }

  void _cancelEditing() {
    if (mounted) {
      setState(() {
        _isEditing = false;
        _textController.text = widget.groupName;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget rowWidget = DragTarget<String>(
      onWillAcceptWithDetails: (details) =>
          details.data.isNotEmpty &&
          details.data != widget.groupId &&
          details.data != 'group:${widget.groupId}',
      onAcceptWithDetails: (details) {
        widget.onAcceptDrop(details.data);
      },
      builder: (context, candidateData, rejectedData) {
        final bool isHovered = candidateData.isNotEmpty;
        final bool isDark = Theme.of(context).brightness == Brightness.dark;

        // Single neutral selected marking for full and partial selection.
        // The lime underline stays reserved for the drop target.
        final Color highlightColor = isHovered
            ? (isDark ? WorkbenchColors.dropHoverDark : WorkbenchColors.dropHoverLight)
            : ((widget.isSelected || widget.isPartiallySelected)
                  ? WorkbenchColors.selectedNeutral
                  : Colors.transparent);

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: WorkbenchGaps.tight, vertical: WorkbenchGaps.hair),
          constraints: const BoxConstraints(
            minHeight: WorkbenchMetrics.rowCompact,
          ),
          decoration: BoxDecoration(
            color: highlightColor,
            borderRadius: WorkbenchRadii.chip,
            border: isHovered
                ? const Border(
                    bottom: BorderSide(color: WorkbenchColors.accent, width: WorkbenchBorders.selectionEdge),
                  )
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: WorkbenchRadii.chip,
              onTap: _isEditing ? null : _handleGroupTap,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 6 + (widget.depth * 14.0),
                  right: 6,
                  top: 4,
                  bottom: 4,
                ),
                child: Row(
                  children: [
                    // Multi-select Checkbox button for group: only while selecting
                    if (widget.showSelectionBox) ...[
                      Tooltip(
                        message: widget.isSelected
                            ? 'Deselect Group'
                            : 'Add Group to Selection',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onSelect,
                          child: Padding(
                            padding: const EdgeInsets.all(WorkbenchGaps.hair),
                            child: Icon(
                              widget.isSelected
                                  ? Icons.check_box_rounded
                                  : (widget.isPartiallySelected
                                        ? Icons.indeterminate_check_box_rounded
                                        : Icons.check_box_outline_blank_rounded),
                              size: WorkbenchIcons.s,
                              color:
                                  (widget.isSelected ||
                                      widget.isPartiallySelected)
                                  ? Theme.of(context).colorScheme.onSurface
                                  : WorkbenchColors.checkboxIdle,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: WorkbenchBorders.selectionRail),
                    ],

                    // Expand/Collapse Chevron
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onToggleCollapse,
                      child: Padding(
                        padding: const EdgeInsets.all(WorkbenchGaps.hair),
                        child: Icon(
                          widget.isCollapsed
                              ? Icons.chevron_right_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: WorkbenchIcons.m,
                        ),
                      ),
                    ),
                    AppSpacing.hXXS,

                    Icon(
                      widget.isCollapsed
                          ? Icons.folder_rounded
                          : Icons.folder_open_rounded,
                      size: WorkbenchIcons.m,
                    ),
                    WorkbenchGaps.hTight,

                    // Editable Group Title
                    Expanded(
                      child: _isEditing
                          ? Focus(
                              onKeyEvent: (node, event) {
                                if (event is KeyDownEvent &&
                                    event.logicalKey ==
                                        LogicalKeyboardKey.escape) {
                                  _cancelEditing();
                                  return KeyEventResult.handled;
                                }
                                return KeyEventResult.ignored;
                              },
                              child: SizedBox(
                                height: 22,
                                child: TextField(
                                  controller: _textController,
                                  focusNode: _focusNode,
                                  style: const TextStyle(
                                    fontSize: WorkbenchType.body,
                                    fontWeight: AppFontWeight.semiBold,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: WorkbenchGaps.tight,
                                      vertical: WorkbenchGaps.hair,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: WorkbenchRadii.base,
                                      borderSide: const BorderSide(
                                        color: WorkbenchColors.divider,
                                        width: WorkbenchBorders.thin,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: WorkbenchRadii.base,
                                      borderSide: const BorderSide(
                                        color: WorkbenchColors.accent,
                                        width: WorkbenchBorders.medium,
                                      ),
                                    ),
                                  ),
                                  onSubmitted: (_) => _commitRename(),
                                ),
                              ),
                            )
                          : Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '${widget.groupName} (${widget.memberCount})',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: WorkbenchType.subtitle,
                                      fontWeight: widget.isSelected
                                          ? AppFontWeight.bold
                                          : AppFontWeight.semiBold,
                                    ),
                                  ),
                                ),
                                if (isHovered) ...[
                                  WorkbenchGaps.hTight,
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: WorkbenchColors.selectedNeutral,
                                      borderRadius: WorkbenchRadii.base,
                                    ),
                                    child: const Text(
                                      '+ Drop',
                                      style: TextStyle(
                                        fontSize: WorkbenchType.hint,
                                        fontWeight: AppFontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),

                    // Rename action button
                    if (!_isEditing) ...[
                      Tooltip(
                        message: 'Rename Group (Double-click)',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _startEditing,
                          child: const Padding(
                            padding: EdgeInsets.all(WorkbenchGaps.hair),
                            child: Icon(
                              Icons.edit_outlined,
                              size: WorkbenchIcons.s,
                              color: WorkbenchColors.dragHint,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: WorkbenchBorders.selectionEdge),
                    ],

                    // Visibility Toggle
                    Tooltip(
                      message: widget.isHidden ? 'Show Group' : 'Hide Group',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleVisibility,
                        child: Padding(
                          padding: const EdgeInsets.all(WorkbenchGaps.hair),
                          child: Icon(
                            widget.isHidden
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: WorkbenchIcons.s,
                            color: widget.isHidden ? WorkbenchColors.muted : null,
                          ),
                        ),
                      ),
                    ),
                    AppSpacing.hXXS,

                    // Lock Toggle
                    Tooltip(
                      message: widget.isLocked ? 'Unlock Group' : 'Lock Group',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleLock,
                        child: Padding(
                          padding: const EdgeInsets.all(WorkbenchGaps.hair),
                          child: Icon(
                            widget.isLocked
                                ? Icons.lock_outline_rounded
                                : Icons.lock_open_rounded,
                            size: WorkbenchIcons.s,
                            color: widget.isLocked ? Colors.amberAccent : null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    return Draggable<String>(
      data: 'group:${widget.groupId}',
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: WorkbenchGaps.cozy, vertical: WorkbenchGaps.tight),
          decoration: BoxDecoration(
            color: WorkbenchColors.rowMenu,
            borderRadius: WorkbenchRadii.chip,
            border: Border.all(color: WorkbenchColors.divider, width: WorkbenchBorders.medium),
            boxShadow: const [
              BoxShadow(
                color: WorkbenchColors.scrim,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder, size: WorkbenchIcons.s),
              WorkbenchGaps.hTight,
              Text(
                widget.groupName,
                style: const TextStyle(
                  fontSize: WorkbenchType.body,
                  fontWeight: AppFontWeight.semiBold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: rowWidget),
      child: rowWidget,
    );
  }
}
