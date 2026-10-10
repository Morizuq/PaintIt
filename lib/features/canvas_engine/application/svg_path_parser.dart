import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Parses SVG path definition strings (`d="..."`) into Flutter [Path] instances.
///
/// Supports SVG 1.1 commands:
/// - MoveTo: `M`, `m`
/// - LineTo: `L`, `l`, `H`, `h`, `V`, `v`
/// - Cubic Bezier: `C`, `c`, `S`, `s`
/// - Quadratic Bezier: `Q`, `q`, `T`, `t`
/// - ClosePath: `Z`, `z`
class SvgPathParser {
  const SvgPathParser._();

  /// Parses raw SVG string, `<path d="..." />` element, or path data into a [Path].
  static Path parse(String svgOrPathData) {
    final String cleanData = _extractPathData(svgOrPathData);
    if (cleanData.isEmpty) {
      return Path();
    }

    final List<String> tokens = _tokenize(cleanData);
    if (tokens.isEmpty) {
      return Path();
    }

    final Path path = Path();
    double currentX = 0.0;
    double currentY = 0.0;
    double startX = 0.0;
    double startY = 0.0;
    double lastControlX = 0.0;
    double lastControlY = 0.0;
    String lastCommand = '';

    int i = 0;
    String currentCommand = 'M';

    while (i < tokens.length) {
      final token = tokens[i];
      if (_isCommand(token)) {
        currentCommand = token;
        i++;
      }

      switch (currentCommand) {
        case 'M': // Absolute MoveTo
          if (i + 1 < tokens.length) {
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.moveTo(currentX, currentY);
            startX = currentX;
            startY = currentY;
            lastControlX = currentX;
            lastControlY = currentY;
            // Subsequent pairs are treated as implicit LineTo (per SVG spec)
            currentCommand = 'L';
          }
          break;

        case 'm': // Relative MoveTo
          if (i + 1 < tokens.length) {
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.moveTo(currentX, currentY);
            startX = currentX;
            startY = currentY;
            lastControlX = currentX;
            lastControlY = currentY;
            currentCommand = 'l';
          }
          break;

        case 'L': // Absolute LineTo
          if (i + 1 < tokens.length) {
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.lineTo(currentX, currentY);
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'l': // Relative LineTo
          if (i + 1 < tokens.length) {
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.lineTo(currentX, currentY);
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'H': // Absolute Horizontal Line
          if (i < tokens.length) {
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            path.lineTo(currentX, currentY);
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'h': // Relative Horizontal Line
          if (i < tokens.length) {
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            path.lineTo(currentX, currentY);
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'V': // Absolute Vertical Line
          if (i < tokens.length) {
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.lineTo(currentX, currentY);
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'v': // Relative Vertical Line
          if (i < tokens.length) {
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.lineTo(currentX, currentY);
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'C': // Absolute Cubic Bezier (x1 y1, x2 y2, x y)
          if (i + 5 < tokens.length) {
            final x1 = double.tryParse(tokens[i++]) ?? currentX;
            final y1 = double.tryParse(tokens[i++]) ?? currentY;
            final x2 = double.tryParse(tokens[i++]) ?? currentX;
            final y2 = double.tryParse(tokens[i++]) ?? currentY;
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.cubicTo(x1, y1, x2, y2, currentX, currentY);
            lastControlX = x2;
            lastControlY = y2;
          }
          break;

        case 'c': // Relative Cubic Bezier
          if (i + 5 < tokens.length) {
            final x1 = currentX + (double.tryParse(tokens[i++]) ?? 0.0);
            final y1 = currentY + (double.tryParse(tokens[i++]) ?? 0.0);
            final x2 = currentX + (double.tryParse(tokens[i++]) ?? 0.0);
            final y2 = currentY + (double.tryParse(tokens[i++]) ?? 0.0);
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.cubicTo(x1, y1, x2, y2, currentX, currentY);
            lastControlX = x2;
            lastControlY = y2;
          }
          break;

        case 'S': // Absolute Smooth Cubic Bezier (x2 y2, x y)
          if (i + 3 < tokens.length) {
            final x1 =
                (lastCommand == 'C' ||
                    lastCommand == 'c' ||
                    lastCommand == 'S' ||
                    lastCommand == 's')
                ? 2 * currentX - lastControlX
                : currentX;
            final y1 =
                (lastCommand == 'C' ||
                    lastCommand == 'c' ||
                    lastCommand == 'S' ||
                    lastCommand == 's')
                ? 2 * currentY - lastControlY
                : currentY;
            final x2 = double.tryParse(tokens[i++]) ?? currentX;
            final y2 = double.tryParse(tokens[i++]) ?? currentY;
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.cubicTo(x1, y1, x2, y2, currentX, currentY);
            lastControlX = x2;
            lastControlY = y2;
          }
          break;

        case 's': // Relative Smooth Cubic Bezier
          if (i + 3 < tokens.length) {
            final x1 =
                (lastCommand == 'C' ||
                    lastCommand == 'c' ||
                    lastCommand == 'S' ||
                    lastCommand == 's')
                ? 2 * currentX - lastControlX
                : currentX;
            final y1 =
                (lastCommand == 'C' ||
                    lastCommand == 'c' ||
                    lastCommand == 'S' ||
                    lastCommand == 's')
                ? 2 * currentY - lastControlY
                : currentY;
            final x2 = currentX + (double.tryParse(tokens[i++]) ?? 0.0);
            final y2 = currentY + (double.tryParse(tokens[i++]) ?? 0.0);
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.cubicTo(x1, y1, x2, y2, currentX, currentY);
            lastControlX = x2;
            lastControlY = y2;
          }
          break;

        case 'Q': // Absolute Quadratic Bezier (x1 y1, x y)
          if (i + 3 < tokens.length) {
            final x1 = double.tryParse(tokens[i++]) ?? currentX;
            final y1 = double.tryParse(tokens[i++]) ?? currentY;
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.quadraticBezierTo(x1, y1, currentX, currentY);
            lastControlX = x1;
            lastControlY = y1;
          }
          break;

        case 'q': // Relative Quadratic Bezier
          if (i + 3 < tokens.length) {
            final x1 = currentX + (double.tryParse(tokens[i++]) ?? 0.0);
            final y1 = currentY + (double.tryParse(tokens[i++]) ?? 0.0);
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.quadraticBezierTo(x1, y1, currentX, currentY);
            lastControlX = x1;
            lastControlY = y1;
          }
          break;

        case 'A': // Absolute Elliptical Arc (rx ry x-axis-rotation large-arc-flag sweep-flag x y)
          if (i + 6 < tokens.length) {
            final rx = (double.tryParse(tokens[i++]) ?? 0.0).abs();
            final ry = (double.tryParse(tokens[i++]) ?? 0.0).abs();
            final rotation = double.tryParse(tokens[i++]) ?? 0.0;
            final largeArc = (int.tryParse(tokens[i++]) ?? 0) != 0;
            final sweep = (int.tryParse(tokens[i++]) ?? 0) != 0;
            final targetX = double.tryParse(tokens[i++]) ?? currentX;
            final targetY = double.tryParse(tokens[i++]) ?? currentY;

            if (rx == 0 ||
                ry == 0 ||
                (currentX == targetX && currentY == targetY)) {
              path.lineTo(targetX, targetY);
            } else {
              path.arcToPoint(
                Offset(targetX, targetY),
                radius: Radius.elliptical(rx, ry),
                rotation: rotation,
                largeArc: largeArc,
                clockwise: sweep,
              );
            }
            currentX = targetX;
            currentY = targetY;
            lastControlX = currentX;
            lastControlY = currentY;
          } else {
            i = tokens.length;
          }
          break;

        case 'a': // Relative Elliptical Arc
          if (i + 6 < tokens.length) {
            final rx = (double.tryParse(tokens[i++]) ?? 0.0).abs();
            final ry = (double.tryParse(tokens[i++]) ?? 0.0).abs();
            final rotation = double.tryParse(tokens[i++]) ?? 0.0;
            final largeArc = (int.tryParse(tokens[i++]) ?? 0) != 0;
            final sweep = (int.tryParse(tokens[i++]) ?? 0) != 0;
            final targetX = currentX + (double.tryParse(tokens[i++]) ?? 0.0);
            final targetY = currentY + (double.tryParse(tokens[i++]) ?? 0.0);

            if (rx == 0 ||
                ry == 0 ||
                (currentX == targetX && currentY == targetY)) {
              path.lineTo(targetX, targetY);
            } else {
              path.arcToPoint(
                Offset(targetX, targetY),
                radius: Radius.elliptical(rx, ry),
                rotation: rotation,
                largeArc: largeArc,
                clockwise: sweep,
              );
            }
            currentX = targetX;
            currentY = targetY;
            lastControlX = currentX;
            lastControlY = currentY;
          } else {
            i = tokens.length;
          }
          break;

        case 'Z':
        case 'z': // ClosePath
          path.close();
          currentX = startX;
          currentY = startY;
          lastControlX = currentX;
          lastControlY = currentY;
          break;

        default:
          i++;
          break;
      }
      lastCommand = currentCommand;
    }

    return path;
  }

  /// Normalizes the given [path] to fit within [targetSize], centered at [targetCenter].
  static Path normalizePath(
    Path path, {
    required Size targetSize,
    required Offset targetCenter,
  }) {
    final Rect bounds = path.getBounds();
    if (bounds.width <= 0 || bounds.height <= 0) {
      return path;
    }

    final double scaleX = targetSize.width / bounds.width;
    final double scaleY = targetSize.height / bounds.height;
    final double scale = math.min(scaleX, scaleY);

    final Matrix4 matrix =
        Matrix4.translationValues(
            targetCenter.dx - (bounds.width * scale) / 2.0,
            targetCenter.dy - (bounds.height * scale) / 2.0,
            0.0,
          )
          ..multiply(Matrix4.diagonal3Values(scale, scale, 1.0))
          ..multiply(Matrix4.translationValues(-bounds.left, -bounds.top, 0.0));

    return path.transform(matrix.storage);
  }

  static String _extractPathData(String input) {
    final String trimmed = input.trim();
    final StringBuffer combined = StringBuffer();

    // 1. Extract all SVG <path d="..." /> definitions
    final RegExp dAttrRegex = RegExp(
      r'''d\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    final pathMatches = dAttrRegex.allMatches(trimmed);
    for (final match in pathMatches) {
      if (match.groupCount >= 1) {
        combined.write(match.group(1)!);
        combined.write(' ');
      }
    }

    // 2. Extract <polygon points="..." /> elements
    final RegExp polygonRegex = RegExp(
      r'''<polygon[^>]*points\s*=\s*["']([^"']+)["'][^>]*>''',
      caseSensitive: false,
    );
    for (final match in polygonRegex.allMatches(trimmed)) {
      if (match.groupCount >= 1) {
        final pointsRaw = match.group(1)!.trim();
        final pointPairs = pointsRaw.split(RegExp(r'[\s,]+')).where((s) => s.isNotEmpty).toList();
        if (pointPairs.length >= 2) {
          combined.write('M ${pointPairs[0]} ${pointPairs[1]} ');
          for (int p = 2; p + 1 < pointPairs.length; p += 2) {
            combined.write('L ${pointPairs[p]} ${pointPairs[p + 1]} ');
          }
          combined.write('Z ');
        }
      }
    }

    final String result = combined.toString().trim();
    return result.isNotEmpty ? result : trimmed;
  }

  static bool _isCommand(String token) {
    if (token.length != 1) return false;
    return 'MmLlHhVvCcSsQqTtAaZz'.contains(token);
  }

  static List<String> _tokenize(String d) {
    final RegExp tokenRegex = RegExp(
      r'([a-zA-Z]|[-+]?(?:\d*\.\d+|\d+)(?:[eE][-+]?\d+)?)',
    );
    return tokenRegex.allMatches(d).map((m) => m.group(0)!).toList();
  }
}
