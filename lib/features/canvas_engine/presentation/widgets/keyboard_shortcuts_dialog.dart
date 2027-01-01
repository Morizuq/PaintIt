import 'package:flutter/material.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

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

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.l, vertical: 32),
      child: Container(
        width: WorkbenchMetrics.dialogWidth,
        constraints: BoxConstraints(maxHeight: WorkbenchMetrics.dialogMaxHeight),
        decoration: BoxDecoration(
          color: isDark ? WorkbenchColors.dialogDark : Colors.white,
          borderRadius: WorkbenchRadii.sheet,
          border: Border.all(
            color: isDark ? WorkbenchColors.hairlineDark : WorkbenchColors.hairlineLight,
            width: WorkbenchBorders.thin,
          ),
          boxShadow: const [
            BoxShadow(
              color: WorkbenchColors.shadowDeep,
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
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    decoration: const BoxDecoration(
                      color: WorkbenchColors.selectedNeutral,
                      borderRadius: WorkbenchRadii.control,
                    ),
                    child: const Icon(
                      Icons.keyboard,
                      size: WorkbenchIcons.xl,
                    ),
                  ),
                  AppSpacing.hS,
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Keyboard Shortcuts & Controls',
                          style: TextStyle(
                            fontSize: WorkbenchType.display,
                            fontWeight: AppFontWeight.bold,
                            letterSpacing: WorkbenchType.trackingDisplay,
                          ),
                        ),
                        WorkbenchGaps.vHair,
                        Text(
                          'Master PaintIt canvas workflows with quick keys',
                          style: TextStyle(fontSize: WorkbenchType.body, color: WorkbenchColors.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: WorkbenchIcons.xl),
                    tooltip: 'Close (Esc)',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: WorkbenchColors.divider),

            // Content Categories
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.l),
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
                      icon: Icons.layers,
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
            const Divider(height: 1, color: WorkbenchColors.divider),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l, vertical: 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: WorkbenchIcons.m,
                    color: WorkbenchColors.muted,
                  ),
                  AppSpacing.hXS,
                  const Expanded(
                    child: Text(
                      'On Windows & Linux, use Ctrl instead of ⌘ (Command).',
                      style: TextStyle(fontSize: WorkbenchType.body, color: WorkbenchColors.muted),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.m,
                        vertical: AppSpacing.xs,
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
        color: isDark ? WorkbenchColors.shortcutRowDark : WorkbenchColors.shortcutRowLight,
        borderRadius: WorkbenchRadii.overlay,
        border: Border.all(
          color: isDark ? WorkbenchColors.hairlineDark : WorkbenchColors.hairlineLight,
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: WorkbenchIcons.m, color: WorkbenchColors.muted),
              AppSpacing.hXS,
              Text(
                title,
                style: const TextStyle(
                  fontSize: WorkbenchType.subtitle,
                  fontWeight: AppFontWeight.bold,
                  letterSpacing: WorkbenchType.trackingTight,
                ),
              ),
            ],
          ),
          AppSpacing.vS,
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: shortcuts.length,
            separatorBuilder: (context, index) => AppSpacing.vXS,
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
                            fontSize: WorkbenchType.body,
                            fontWeight: AppFontWeight.medium,
                          ),
                        ),
                        if (item.description != null) ...[
                          const SizedBox(height: 1),
                          Text(
                            item.description!,
                            style: const TextStyle(
                              fontSize: WorkbenchType.caption,
                              color: WorkbenchColors.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  AppSpacing.hS,
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: item.keys.map((k) {
                      final bool isSeparator = k == 'or';
                      if (isSeparator) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                          child: Text(
                            'or',
                            style: TextStyle(fontSize: WorkbenchType.caption, color: WorkbenchColors.muted),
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
                              ? WorkbenchColors.shortcutKeyDark
                              : Colors.white,
                          borderRadius: WorkbenchRadii.chip,
                          border: Border.all(
                            color: isDark
                                ? WorkbenchColors.keyCapDark
                                : WorkbenchColors.keyCapLight,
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
                            fontSize: WorkbenchType.caption,
                            fontFamily: WorkbenchType.mono,
                            fontWeight: AppFontWeight.semiBold,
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
