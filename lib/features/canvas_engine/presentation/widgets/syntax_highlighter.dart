import 'package:flutter/material.dart';

/// Lightweight syntax tokenizer and highlighter for Dart code snippets.
class DartSyntaxHighlighter {
  const DartSyntaxHighlighter._();

  static const _keywords = {
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'bool',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'default',
    'deferred',
    'do',
    'double',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'false',
    'final',
    'finally',
    'for',
    'Function',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'int',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'null',
    'num',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'true',
    'try',
    'typedef',
    'var',
    'void',
    'while',
    'with',
    'yield',
    '@override',
  };

  static const _types = {
    'Canvas',
    'Paint',
    'Path',
    'Rect',
    'Size',
    'Offset',
    'Color',
    'PaintingStyle',
    'StrokeCap',
    'StrokeJoin',
    'CustomPainter',
    'Widget',
    'BuildContext',
    'StatelessWidget',
    'StatefulWidget',
    'PathMetrics',
    'PathMetric',
    'Tangent',
    'RRect',
    'Radius',
  };

  static const _methods = {
    'drawRect',
    'drawCircle',
    'drawPath',
    'drawLine',
    'drawRRect',
    'moveTo',
    'lineTo',
    'cubicTo',
    'quadraticBezierTo',
    'close',
    'withValues',
    'save',
    'restore',
    'translate',
    'scale',
    'rotate',
    'shouldRepaint',
    'paint',
    'addOval',
    'addRRect',
    'computeMetrics',
  };

  static final RegExp _tokenPattern = RegExp(
    r'''('(?:\\.|[^'])*'|"(?:\\.|[^"])*"|0x[0-9a-fA-F]+|\b\d+(?:\.\d+)?\b|[a-zA-Z_$][a-zA-Z0-9_$]*|[.,;(){}\[\]+\-*/=<>!&|^~?:]|\s+)''',
  );

  /// Tokenizes a single line of Dart code into styled [TextSpan]s.
  static List<TextSpan> highlightLine(String line, {required bool isDark}) {
    if (line.isEmpty) return const [];

    // Early exit for pure whitespace lines
    if (line.trim().isEmpty) {
      return [TextSpan(text: line)];
    }

    // Comments check
    final int commentIdx = line.indexOf('//');
    if (commentIdx != -1) {
      final codePart = line.substring(0, commentIdx);
      final commentPart = line.substring(commentIdx);

      final List<TextSpan> spans = [];
      if (codePart.isNotEmpty) {
        spans.addAll(_tokenizeCode(codePart, isDark: isDark));
      }
      spans.add(
        TextSpan(
          text: commentPart,
          style: TextStyle(
            color: isDark ? const Color(0xFF8B949E) : const Color(0xFF6E7781),
            fontStyle: FontStyle.italic,
          ),
        ),
      );
      return spans;
    }

    return _tokenizeCode(line, isDark: isDark);
  }

  static List<TextSpan> _tokenizeCode(String code, {required bool isDark}) {
    final List<TextSpan> spans = [];

    final Color keywordColor = isDark
        ? const Color(0xFFFF7B72)
        : const Color(0xFFCF222E);
    final Color typeColor = isDark
        ? const Color(0xFF79C0FF)
        : const Color(0xFF0550AE);
    final Color methodColor = isDark
        ? const Color(0xFFD2A8FF)
        : const Color(0xFF8250DF);
    final Color stringColor = isDark
        ? const Color(0xFF7EE787)
        : const Color(0xFF116329);
    final Color numberColor = isDark
        ? const Color(0xFFFFA657)
        : const Color(0xFF953800);
    final Color defaultColor = isDark
        ? const Color(0xFFC9D1D9)
        : const Color(0xFF24292F);

    for (final match in _tokenPattern.allMatches(code)) {
      final token = match.group(0)!;

      Color? tokenColor;
      FontWeight? weight;

      if (token.startsWith("'") || token.startsWith('"')) {
        tokenColor = stringColor;
      } else if (token.startsWith('0x') ||
          double.tryParse(token) != null ||
          int.tryParse(token) != null) {
        tokenColor = numberColor;
      } else if (_keywords.contains(token)) {
        tokenColor = keywordColor;
        weight = FontWeight.w600;
      } else if (_types.contains(token)) {
        tokenColor = typeColor;
        weight = FontWeight.w600;
      } else if (_methods.contains(token)) {
        tokenColor = methodColor;
      } else {
        tokenColor = defaultColor;
      }

      spans.add(
        TextSpan(
          text: token,
          style: TextStyle(color: tokenColor, fontWeight: weight),
        ),
      );
    }

    return spans;
  }
}
