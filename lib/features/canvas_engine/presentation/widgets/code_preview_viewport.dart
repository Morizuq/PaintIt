import 'package:flutter/material.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/syntax_highlighter.dart';

/// High-performance windowed code preview viewport with unified gutter layout.
///
/// Prevents main-thread UI hangs when previewing massive vector graphics
/// (which can contain 5,000–50,000+ path commands) by windowing syntax
/// tokenization to a safe maximum line count, while preserving 100% of the
/// complete code for export, copying, and download.
class CodePreviewViewport extends StatefulWidget {
  final String code;
  final bool isDark;
  final double fontSize;
  final String language;
  final int maxPreviewLines;
  final Color? editorBg;
  final Color? gutterBg;
  final Color? borderColor;

  const CodePreviewViewport({
    super.key,
    required this.code,
    required this.isDark,
    this.fontSize = 11.5,
    this.language = 'dart',
    this.maxPreviewLines = 350,
    this.editorBg,
    this.gutterBg,
    this.borderColor,
  });

  @override
  State<CodePreviewViewport> createState() => _CodePreviewViewportState();
}

class _CodePreviewViewportState extends State<CodePreviewViewport> {
  bool _forceShowAll = false;
  late List<String> _cachedLines;
  late TextSpan _cachedSpans;
  late String _cachedGutterText;
  int _cachedLineCount = 0;

  @override
  void initState() {
    super.initState();
    _recomputePreview();
  }

  @override
  void didUpdateWidget(covariant CodePreviewViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code ||
        oldWidget.isDark != widget.isDark ||
        oldWidget.fontSize != widget.fontSize ||
        oldWidget.language != widget.language ||
        oldWidget.maxPreviewLines != widget.maxPreviewLines) {
      _recomputePreview();
    }
  }

  void _recomputePreview() {
    _cachedLines = widget.code.split('\n');
    _cachedLineCount = _cachedLines.length;

    final bool isTruncated =
        !_forceShowAll && _cachedLineCount > widget.maxPreviewLines;
    final int displayCount =
        isTruncated ? widget.maxPreviewLines : _cachedLineCount;

    // Single unified gutter string: O(1) RenderParagraph instead of O(N) Text widgets
    final gutterBuffer = StringBuffer();
    for (int i = 1; i <= displayCount; i++) {
      gutterBuffer.write(i);
      if (i < displayCount) gutterBuffer.write('\n');
    }
    _cachedGutterText = gutterBuffer.toString();

    // Syntax tokenize only visible lines
    final List<TextSpan> children = [];
    for (int i = 0; i < displayCount; i++) {
      final line = _cachedLines[i];
      if (widget.language == 'dart') {
        children.addAll(
          DartSyntaxHighlighter.highlightLine(line, isDark: widget.isDark),
        );
      } else {
        children.add(TextSpan(text: line));
      }
      if (i < displayCount - 1) {
        children.add(const TextSpan(text: '\n'));
      }
    }

    _cachedSpans = TextSpan(
      children: children,
      style: TextStyle(
        fontFamily: 'monospace',
        fontSize: widget.fontSize,
        height: 1.5,
        color: widget.isDark
            ? const Color(0xFFC9D1D9)
            : const Color(0xFF24292F),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isTruncated =
        !_forceShowAll && _cachedLineCount > widget.maxPreviewLines;

    final Color effectiveEditorBg = widget.editorBg ??
        (widget.isDark ? const Color(0xFF0F1117) : const Color(0xFFF6F8FA));
    final Color effectiveGutterBg = widget.gutterBg ??
        (widget.isDark ? const Color(0xFF0B0D13) : const Color(0xFFEEF0F4));
    final Color effectiveBorder = widget.borderColor ??
        (widget.isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8));
    final Color lineNumberColor =
        widget.isDark ? Colors.white30 : Colors.black38;

    return Container(
      decoration: BoxDecoration(
        color: effectiveEditorBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: effectiveBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Gutter rendered as a single optimized Text layout pass
                    Container(
                      color: effectiveGutterBg,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 10,
                      ),
                      child: Text(
                        _cachedGutterText,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: widget.fontSize,
                          height: 1.5,
                          color: lineNumberColor,
                        ),
                      ),
                    ),

                    // Code content with tokenized spans
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 14,
                      ),
                      child: SelectableText.rich(_cachedSpans),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Windowed preview notification banner when large vector file is truncated
          if (isTruncated)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: widget.isDark
                    ? const Color(0xFF161B22)
                    : const Color(0xFFEAEFF5),
                border: Border(top: BorderSide(color: effectiveBorder)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.speed_rounded,
                    size: 14,
                    color: widget.isDark
                        ? const Color(0xFFB9FF66)
                        : const Color(0xFF2E7D32),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Previewing first ${widget.maxPreviewLines} of $_cachedLineCount lines. Copy & Export actions include the full file.',
                      style: TextStyle(
                        fontSize: 11,
                        color: widget.isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () {
                      setState(() {
                        _forceShowAll = true;
                        _recomputePreview();
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        'Show all lines',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: widget.isDark
                              ? const Color(0xFFB9FF66)
                              : const Color(0xFF1B5E20),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
