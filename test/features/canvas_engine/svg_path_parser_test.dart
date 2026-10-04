import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/svg_path_parser.dart';

void main() {
  group('SvgPathParser', () {
    test('parses simple MoveTo and LineTo commands with close', () {
      const data = 'M 10 10 L 90 10 L 90 90 L 10 90 Z';
      final Path path = SvgPathParser.parse(data);

      final Rect bounds = path.getBounds();
      expect(bounds.left, 10.0);
      expect(bounds.top, 10.0);
      expect(bounds.right, 90.0);
      expect(bounds.bottom, 90.0);
    });

    test('extracts d attribute from <path ... /> element', () {
      const svgTag = '<path fill="#FF0000" d="M 0 0 L 100 100 Z" />';
      final Path path = SvgPathParser.parse(svgTag);

      final Rect bounds = path.getBounds();
      expect(bounds.width, 100.0);
      expect(bounds.height, 100.0);
    });

    test(
      'parses Cubic Bezier and Quadratic Bezier curves without crashing',
      () {
        const complexPath =
            'M 10 80 Q 52.5 10, 95 80 T 180 80 C 190 20, 230 40, 250 80 Z';
        final Path path = SvgPathParser.parse(complexPath);

        final Rect bounds = path.getBounds();
        expect(bounds.width > 0, isTrue);
        expect(bounds.height > 0, isTrue);
      },
    );

    test('normalizePath centers and scales path to target dimensions', () {
      const data = 'M 0 0 L 200 100 Z';
      final Path path = SvgPathParser.parse(data);

      final Path normalized = SvgPathParser.normalizePath(
        path,
        targetSize: const Size(100, 100),
        targetCenter: const Offset(300, 300),
      );

      final Rect bounds = normalized.getBounds();
      expect(bounds.center.dx, closeTo(300.0, 1.0));
      expect(bounds.center.dy, closeTo(300.0, 1.0));
      expect(bounds.width, closeTo(100.0, 1.0));
    });

    test('parses absolute and relative Arc commands (A and a)', () {
      const arcPath =
          'M 10 32 A 20 20 0 0 1 50 32 A 20 20 0 0 1 90 32 Q 90 65 50 95 Q 10 65 10 32 Z';
      final Path path = SvgPathParser.parse(arcPath);

      final Rect bounds = path.getBounds();
      expect(bounds.width, closeTo(80.0, 2.0));
      expect(bounds.height, greaterThan(60.0));
      expect(bounds.left, closeTo(10.0, 1.0));
    });

    test('parses relative arc commands (a)', () {
      const relArc = 'M 0 50 a 25 25 0 0 1 50 0 a 25 25 0 0 1 -50 0 Z';
      final Path path = SvgPathParser.parse(relArc);

      final Rect bounds = path.getBounds();
      expect(bounds.width, closeTo(50.0, 1.0));
      expect(bounds.height, greaterThan(20.0));
    });
  });
}
