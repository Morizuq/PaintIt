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

    test('extracts and combines multiple <path> elements in a full SVG document', () {
      const fullSvg = '''
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
          <path d="M 0 0 L 50 0 L 50 50 L 0 50 Z" fill="#000" />
          <path d="M 50 50 L 100 50 L 100 100 L 50 100 Z" fill="#FFF" />
        </svg>
      ''';
      final Path path = SvgPathParser.parse(fullSvg);
      final Rect bounds = path.getBounds();
      expect(bounds.left, closeTo(0.0, 0.1));
      expect(bounds.top, closeTo(0.0, 0.1));
      expect(bounds.right, closeTo(100.0, 0.1));
      expect(bounds.bottom, closeTo(100.0, 0.1));
    });

    test('extracts and parses <polygon points="..." /> elements in an SVG document', () {
      const svgWithPolygon = '''
        <svg viewBox="0 0 100 100">
          <polygon points="10,10 90,10 90,90 10,90" />
        </svg>
      ''';
      final Path path = SvgPathParser.parse(svgWithPolygon);
      final Rect bounds = path.getBounds();
      expect(bounds.width, closeTo(80.0, 0.1));
      expect(bounds.height, closeTo(80.0, 0.1));
    });

    test('ignores id attributes and defs/metadata so preview is not distorted', () {
      const svgWithDefsAndMetadata = '''
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
          <metadata><c2pa:manifest>AAAWgmp1bWIAAAAeanVtZGMycGE...</c2pa:manifest></metadata>
          <defs>
            <linearGradient id="bg"><stop offset="0" /></linearGradient>
            <linearGradient id="nib"><stop offset="0" /></linearGradient>
            <mask id="cut">
              <path d="M 0 0 L 10 10" />
            </mask>
          </defs>
          <path d="M 100 100 L 500 100 L 500 500 L 100 500 Z" fill="#fff" />
        </svg>
      ''';

      final discrete = SvgPathParser.extractDiscretePathData(svgWithDefsAndMetadata);
      expect(discrete.length, 1);
      expect(discrete.first, 'M 100 100 L 500 100 L 500 500 L 100 500 Z');

      final Path path = SvgPathParser.parse(svgWithDefsAndMetadata);
      final Rect bounds = path.getBounds();
      expect(bounds.left, 100.0);
      expect(bounds.top, 100.0);
      expect(bounds.right, 500.0);
      expect(bounds.bottom, 500.0);
    });
  });
}
