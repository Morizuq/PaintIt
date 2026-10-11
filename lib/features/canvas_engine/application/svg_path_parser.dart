import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';

/// Container representing parsed SVG geometry with both real Flutter [Path]
/// and granular [PathCommand] instructions.
class SvgParsedResult {
  final Path path;
  final List<PathCommand> commands;

  const SvgParsedResult({required this.path, required this.commands});
}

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
    return parseWithCommands(svgOrPathData).path;
  }

  /// Parses raw SVG string, `<path d="..." />` element, or path data into
  /// a Flutter [Path] and corresponding [PathCommand] instructions.
  static SvgParsedResult parseWithCommands(String svgOrPathData) {
    final List<String> discrete = extractDiscretePathData(svgOrPathData);
    if (discrete.isEmpty) {
      return SvgParsedResult(path: Path(), commands: const <PathCommand>[]);
    }

    if (discrete.length == 1) {
      return _parseSinglePathWithCommands(discrete.first);
    }

    final Path compositePath = Path();
    final List<PathCommand> compositeCommands = <PathCommand>[];

    for (final pathData in discrete) {
      final singleResult = _parseSinglePathWithCommands(pathData);
      final bounds = singleResult.path.getBounds();
      if (singleResult.commands.isNotEmpty ||
          bounds.width > 0 ||
          bounds.height > 0) {
        compositePath.addPath(singleResult.path, Offset.zero);
        compositeCommands.addAll(singleResult.commands);
      }
    }

    return SvgParsedResult(path: compositePath, commands: compositeCommands);
  }

  static SvgParsedResult _parseSinglePathWithCommands(String cleanData) {
    final List<String> tokens = _tokenize(cleanData);
    if (tokens.isEmpty) {
      return SvgParsedResult(path: Path(), commands: const <PathCommand>[]);
    }

    final Path path = Path();
    final List<PathCommand> commands = <PathCommand>[];
    double currentX = 0.0;
    double currentY = 0.0;
    double startX = 0.0;
    double startY = 0.0;
    double lastControlX = 0.0;
    double lastControlY = 0.0;
    String lastCommand = '';

    int i = 0;
    String currentCommand = '';

    while (i < tokens.length) {
      final int startIndex = i;
      final token = tokens[i];
      if (_isCommand(token)) {
        currentCommand = token;
        i++;
      } else if (currentCommand.isEmpty) {
        // SVG paths must start with a valid command (e.g. M/m).
        i++;
        continue;
      }

      switch (currentCommand) {
        case 'M': // Absolute MoveTo
          if (i + 1 < tokens.length) {
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.moveTo(currentX, currentY);
            commands.add(PathCommand.moveTo(currentX, currentY));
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
            commands.add(PathCommand.moveTo(currentX, currentY));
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
            commands.add(PathCommand.lineTo(currentX, currentY));
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'l': // Relative LineTo
          if (i + 1 < tokens.length) {
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.lineTo(currentX, currentY);
            commands.add(PathCommand.lineTo(currentX, currentY));
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'H': // Absolute Horizontal Line
          if (i < tokens.length) {
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            path.lineTo(currentX, currentY);
            commands.add(PathCommand.lineTo(currentX, currentY));
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'h': // Relative Horizontal Line
          if (i < tokens.length) {
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            path.lineTo(currentX, currentY);
            commands.add(PathCommand.lineTo(currentX, currentY));
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'V': // Absolute Vertical Line
          if (i < tokens.length) {
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.lineTo(currentX, currentY);
            commands.add(PathCommand.lineTo(currentX, currentY));
            lastControlX = currentX;
            lastControlY = currentY;
          }
          break;

        case 'v': // Relative Vertical Line
          if (i < tokens.length) {
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.lineTo(currentX, currentY);
            commands.add(PathCommand.lineTo(currentX, currentY));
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
            commands.add(
              PathCommand.cubicTo(x1, y1, x2, y2, currentX, currentY),
            );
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
            commands.add(
              PathCommand.cubicTo(x1, y1, x2, y2, currentX, currentY),
            );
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
            commands.add(
              PathCommand.cubicTo(x1, y1, x2, y2, currentX, currentY),
            );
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
            commands.add(
              PathCommand.cubicTo(x1, y1, x2, y2, currentX, currentY),
            );
            lastControlX = x2;
            lastControlY = y2;
          }
          break;

        case 'Q': // Absolute Quadratic Bezier (x1 y1, x y)
          if (i + 3 < tokens.length) {
            final prevX = currentX;
            final prevY = currentY;
            final x1 = double.tryParse(tokens[i++]) ?? currentX;
            final y1 = double.tryParse(tokens[i++]) ?? currentY;
            currentX = double.tryParse(tokens[i++]) ?? currentX;
            currentY = double.tryParse(tokens[i++]) ?? currentY;
            path.quadraticBezierTo(x1, y1, currentX, currentY);
            commands.add(
              PathCommand.cubicTo(
                prevX + (2.0 / 3.0) * (x1 - prevX),
                prevY + (2.0 / 3.0) * (y1 - prevY),
                currentX + (2.0 / 3.0) * (x1 - currentX),
                currentY + (2.0 / 3.0) * (y1 - currentY),
                currentX,
                currentY,
              ),
            );
            lastControlX = x1;
            lastControlY = y1;
          }
          break;

        case 'q': // Relative Quadratic Bezier
          if (i + 3 < tokens.length) {
            final prevX = currentX;
            final prevY = currentY;
            final x1 = currentX + (double.tryParse(tokens[i++]) ?? 0.0);
            final y1 = currentY + (double.tryParse(tokens[i++]) ?? 0.0);
            currentX += double.tryParse(tokens[i++]) ?? 0.0;
            currentY += double.tryParse(tokens[i++]) ?? 0.0;
            path.quadraticBezierTo(x1, y1, currentX, currentY);
            commands.add(
              PathCommand.cubicTo(
                prevX + (2.0 / 3.0) * (x1 - prevX),
                prevY + (2.0 / 3.0) * (y1 - prevY),
                currentX + (2.0 / 3.0) * (x1 - currentX),
                currentY + (2.0 / 3.0) * (y1 - currentY),
                currentX,
                currentY,
              ),
            );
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
            commands.add(PathCommand.lineTo(targetX, targetY));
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
            commands.add(PathCommand.lineTo(targetX, targetY));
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
          commands.add(PathCommand.close());
          currentX = startX;
          currentY = startY;
          lastControlX = currentX;
          lastControlY = currentY;
          break;

        default:
          i++;
          break;
      }

      // Safeguard against infinite loops: ensure pointer advances
      if (i <= startIndex) {
        i++;
      }
      lastCommand = currentCommand;
    }

    return SvgParsedResult(path: path, commands: commands);
  }

  /// Extracts discrete path/shape definition strings from an SVG XML document
  /// or raw path string.
  ///
  /// If the input contains multiple `<path>` or `<polygon>` elements, returns each
  /// element's path definition separately. Otherwise, returns a single-item list.
  static List<String> extractDiscretePathData(String input) {
    final String trimmed = input.trim();
    if (trimmed.isEmpty) return const [];

    String cleaned = trimmed;
    // 1. Strip non-rendering XML definitions: <metadata> and <defs>
    cleaned = cleaned.replaceAll(
      RegExp(r'<metadata[\s\S]*?<\/metadata>', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'<defs[\s\S]*?<\/defs>', caseSensitive: false),
      '',
    );

    final List<String> paths = [];

    // 2. Extract <path ... d="..." ...> definitions (scoped strictly to <path> tags)
    final RegExp pathTagRegex = RegExp(
      r'''<path\b[^>]*?\bd\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final match in pathTagRegex.allMatches(cleaned)) {
      if (match.groupCount >= 1) {
        final dVal = match.group(1)!.trim();
        if (dVal.isNotEmpty) {
          paths.add(dVal);
        }
      }
    }

    // 3. Extract <polygon points="..." /> elements
    final RegExp polygonRegex = RegExp(
      r'''<polygon\b[^>]*?\bpoints\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final match in polygonRegex.allMatches(cleaned)) {
      if (match.groupCount >= 1) {
        final pointsRaw = match.group(1)!.trim();
        final pointPairs = pointsRaw
            .split(RegExp(r'[\s,]+'))
            .where((s) => s.isNotEmpty)
            .toList();
        if (pointPairs.length >= 2) {
          final StringBuffer sb = StringBuffer();
          sb.write('M ${pointPairs[0]} ${pointPairs[1]} ');
          for (int p = 2; p + 1 < pointPairs.length; p += 2) {
            sb.write('L ${pointPairs[p]} ${pointPairs[p + 1]} ');
          }
          sb.write('Z');
          paths.add(sb.toString().trim());
        }
      }
    }

    // 4. Extract <polyline points="..." /> elements
    final RegExp polylineRegex = RegExp(
      r'''<polyline\b[^>]*?\bpoints\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final match in polylineRegex.allMatches(cleaned)) {
      if (match.groupCount >= 1) {
        final pointsRaw = match.group(1)!.trim();
        final pointPairs = pointsRaw
            .split(RegExp(r'[\s,]+'))
            .where((s) => s.isNotEmpty)
            .toList();
        if (pointPairs.length >= 2) {
          final StringBuffer sb = StringBuffer();
          sb.write('M ${pointPairs[0]} ${pointPairs[1]} ');
          for (int p = 2; p + 1 < pointPairs.length; p += 2) {
            sb.write('L ${pointPairs[p]} ${pointPairs[p + 1]} ');
          }
          paths.add(sb.toString().trim());
        }
      }
    }

    if (paths.isNotEmpty) {
      return paths;
    }

    // If input is XML/SVG document but contained no path definitions
    if (trimmed.startsWith('<') || trimmed.contains('<svg')) {
      return const [];
    }

    // Check if raw string is formatted like d="..."
    final RegExp dAttrRegex = RegExp(
      r'''^\s*d\s*=\s*["']([^"']+)["']\s*$''',
      caseSensitive: false,
    );
    final dMatch = dAttrRegex.firstMatch(trimmed);
    if (dMatch != null && dMatch.groupCount >= 1) {
      return [dMatch.group(1)!.trim()];
    }

    return [trimmed];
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
