import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

        final Color highlightColor = isHovered
            ? (isDark ? const Color(0x15FFFFFF) : const Color(0x0C000000))
            : (widget.isSelected
                  ? (isDark ? const Color(0x1CB9FF66) : const Color(0x1470E000))
                  : (widget.isPartiallySelected
                        ? (isDark
                              ? const Color(0x10B9FF66)
                              : const Color(0x0A70E000))
                        : Colors.transparent));

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: highlightColor,
            borderRadius: BorderRadius.circular(6),
            border: isHovered
                ? const Border(
                    bottom: BorderSide(color: Color(0xFFB9FF66), width: 2),
                  )
                : (widget.isSelected
                      ? const Border(
                          left: BorderSide(color: Color(0xFFB9FF66), width: 3),
                        )
                      : (widget.isPartiallySelected
                            ? const Border(
                                left: BorderSide(
                                  color: Color(0x66B9FF66),
                                  width: 3,
                                ),
                              )
                            : null)),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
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
                    // Multi-select Checkbox button for group
                    Tooltip(
                      message: widget.isSelected
                          ? 'Deselect Group'
                          : 'Add Group to Selection',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onSelect,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            widget.isSelected
                                ? Icons.check_box_rounded
                                : (widget.isPartiallySelected
                                      ? Icons.indeterminate_check_box_rounded
                                      : Icons.check_box_outline_blank_rounded),
                            size: 14,
                            color:
                                (widget.isSelected ||
                                    widget.isPartiallySelected)
                                ? const Color(0xFFB9FF66)
                                : const Color(0x35808080),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),

                    // Expand/Collapse Chevron
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onToggleCollapse,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          widget.isCollapsed
                              ? Icons.chevron_right_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),

                    Icon(
                      widget.isCollapsed
                          ? Icons.folder_rounded
                          : Icons.folder_open_rounded,
                      size: 16,
                      color: const Color(0xFFB9FF66),
                    ),
                    const SizedBox(width: 6),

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
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(4),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFB9FF66),
                                        width: 1,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(4),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFB9FF66),
                                        width: 1.5,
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
                                      fontSize: 12,
                                      fontWeight: widget.isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (isHovered) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFB9FF66),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      '+ Drop',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black,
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
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.edit_outlined,
                              size: 13,
                              color: Color(0x80808080),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                    ],

                    // Visibility Toggle
                    Tooltip(
                      message: widget.isHidden ? 'Show Group' : 'Hide Group',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleVisibility,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            widget.isHidden
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 14,
                            color: widget.isHidden ? Colors.grey : null,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),

                    // Lock Toggle
                    Tooltip(
                      message: widget.isLocked ? 'Unlock Group' : 'Lock Group',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleLock,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            widget.isLocked
                                ? Icons.lock_outline_rounded
                                : Icons.lock_open_rounded,
                            size: 14,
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xE01E222B),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFB9FF66), width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder, size: 14, color: Color(0xFFB9FF66)),
              const SizedBox(width: 6),
              Text(
                widget.groupName,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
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
