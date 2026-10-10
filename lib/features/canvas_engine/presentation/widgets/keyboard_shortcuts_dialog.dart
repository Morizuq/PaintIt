import 'package:flutter/material.dart';

/// Modal dialog providing users with a comprehensive, categorized reference
/// of all keyboard shortcuts and gestures in PaintIt.
class KeyboardShortcutsDialog extends StatelessWidget {
  const KeyboardShortcutsDialog({super.key});

  /// Displays the keyboard shortcuts dialog.
  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => const KeyboardShortcutsDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const accentColor = Color(0xFFB9FF66);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Container(
        width: 620,
        constraints: const BoxConstraints(maxHeight: 680),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF14171E) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
            width: 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 32,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.keyboard_command_key_rounded,
                      size: 20,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Keyboard Shortcuts & Controls',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Master PaintIt canvas workflows with quick keys',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Close (Esc)',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0x1F808080)),

            // Content Categories
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSection(
                      context,
                      title: 'Selection & Grouping',
                      icon: Icons.select_all_rounded,
                      shortcuts: const [
                        _ShortcutItem(
                          action: 'Select All Objects',
                          keys: ['⌘', 'A'],
                          description: 'Selects every shape on the canvas',
                        ),
                        _ShortcutItem(
                          action: 'Group Selection',
                          keys: ['⌘', 'G'],
                          description:
                              'Binds selected items into a unified group',
                        ),
                        _ShortcutItem(
                          action: 'Ungroup Selection',
                          keys: ['⌘', '⇧', 'G'],
                          description:
                              'Dissolves group back into individual layers',
                        ),
                        _ShortcutItem(
                          action: 'Multi-Select',
                          keys: ['Shift', 'Click'],
                          description:
                              'Adds or removes shapes from selection set',
                        ),
                        _ShortcutItem(
                          action: 'Marquee Drag',
                          keys: ['Click', 'Drag'],
                          description:
                              'Enclose multiple shapes with rubber-band',
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildSection(
                      context,
                      title: 'Canvas Tools',
                      icon: Icons.handyman_rounded,
                      shortcuts: const [
                        _ShortcutItem(action: 'Select Tool', keys: ['V']),
                        _ShortcutItem(action: 'Hand / Pan Canvas', keys: ['H']),
                        _ShortcutItem(action: 'Rectangle Tool', keys: ['R']),
                        _ShortcutItem(
                          action: 'Circle / Ellipse Tool',
                          keys: ['C'],
                        ),
                        _ShortcutItem(action: 'Line Tool', keys: ['L']),
                        _ShortcutItem(action: 'Arc Tool', keys: ['A']),
                        _ShortcutItem(
                          action: 'Polygon / Pen Tool',
                          keys: ['P'],
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildSection(
                      context,
                      title: 'Arrange & Layer Z-Order',
                      icon: Icons.layers_rounded,
                      shortcuts: const [
                        _ShortcutItem(
                          action: 'Bring to Front',
                          keys: ['⌘', '⇧', ']'],
                        ),
                        _ShortcutItem(
                          action: 'Bring Forward',
                          keys: ['⌘', ']'],
                        ),
                        _ShortcutItem(
                          action: 'Send Backward',
                          keys: ['⌘', '['],
                        ),
                        _ShortcutItem(
                          action: 'Send to Back',
                          keys: ['⌘', '⇧', '['],
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildSection(
                      context,
                      title: 'Clipboard, History & Transform',
                      icon: Icons.content_copy_rounded,
                      shortcuts: const [
                        _ShortcutItem(
                          action: 'Duplicate In-Place',
                          keys: ['⌘', 'D'],
                        ),
                        _ShortcutItem(
                          action: 'Copy Selection',
                          keys: ['⌘', 'C'],
                        ),
                        _ShortcutItem(
                          action: 'Paste Clipboard',
                          keys: ['⌘', 'V'],
                        ),
                        _ShortcutItem(
                          action: 'Undo Last Action',
                          keys: ['⌘', 'Z'],
                        ),
                        _ShortcutItem(
                          action: 'Redo Action',
                          keys: ['⌘', '⇧', 'Z'],
                        ),
                        _ShortcutItem(
                          action: 'Delete Selected',
                          keys: ['⌫', 'or', 'Del'],
                        ),
                        _ShortcutItem(action: 'Zoom to Fit All', keys: ['F']),
                        _ShortcutItem(
                          action: 'Zoom to Selection',
                          keys: ['⇧', '2'],
                        ),
                        _ShortcutItem(
                          action: 'Reset Zoom (100%)',
                          keys: ['⌘', '0'],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Footer note
            const Divider(height: 1, color: Color(0x1F808080)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'On Windows & Linux, use Ctrl instead of ⌘ (Command).',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: accentColor,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    child: const Text('Got It'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<_ShortcutItem> shortcuts,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1E27) : const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: Colors.grey),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: shortcuts.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = shortcuts[index];
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.action,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (item.description != null) ...[
                          const SizedBox(height: 1),
                          Text(
                            item.description!,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: item.keys.map((k) {
                      final bool isSeparator = k == 'or';
                      if (isSeparator) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            'or',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        );
                      }
                      return Container(
                        margin: const EdgeInsets.only(left: 3),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF252936)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF383D4D)
                                : const Color(0xFFD2D5DC),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          k,
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ShortcutItem {
  final String action;
  final List<String> keys;
  final String? description;

  const _ShortcutItem({
    required this.action,
    required this.keys,
    this.description,
  });
}
