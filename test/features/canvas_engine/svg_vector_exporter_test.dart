import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/svg_vector_exporter.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

void main() {
  group('SvgVectorExporter', () {
    test('exports empty scene with standard default SVG tag', () {
      const scene = CanvasScene(objects: []);
      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, startsWith('<svg xmlns="http://www.w3.org/2000/svg"'));
      expect(svg, endsWith('</svg>'));
      expect(svg, contains('viewBox="0 0 100 100"'));
    });

    test('exports rectangle primitive with fill and stroke styling', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(20, 30),
        size: const Size(100, 50),
        paintConfig: const PaintConfig(
          color: Color(0xFFFF5722),
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 4.0,
        ),
      );

      final scene = CanvasScene(objects: [rect]);
      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, contains('<rect id="rect_1"'));
      expect(svg, contains('x="20"'));
      expect(svg, contains('y="30"'));
      expect(svg, contains('width="100"'));
      expect(svg, contains('height="50"'));
      expect(svg, contains('fill="none"'));
      expect(svg, contains('stroke="#FF5722"'));
      expect(svg, contains('stroke-width="4"'));
    });

    test('exports circle primitive with center and radius', () {
      final circle = CircleObject(
        id: 'circle_logo',
        position: const Offset(150, 150),
        radius: 60.0,
        paintConfig: const PaintConfig(
          color: Color(0xFF4CAF50),
          paintingStyle: PaintingStyle.fill,
        ),
      );

      final scene = CanvasScene(objects: [circle]);
      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, contains('<circle id="circle_logo"'));
      expect(svg, contains('cx="150"'));
      expect(svg, contains('cy="150"'));
      expect(svg, contains('r="60"'));
      expect(svg, contains('fill="#4CAF50"'));
      expect(svg, contains('stroke="none"'));
    });

    test('exports line primitive with start and end points', () {
      final line = LineObject(
        id: 'divider',
        position: const Offset(10, 20),
        end: const Offset(190, 20),
        paintConfig: const PaintConfig(
          color: Color(0xFF2196F3),
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 2.0,
        ),
      );

      final scene = CanvasScene(objects: [line]);
      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, contains('<line id="divider"'));
      expect(svg, contains('x1="10"'));
      expect(svg, contains('y1="20"'));
      expect(svg, contains('x2="190"'));
      expect(svg, contains('y2="20"'));
      expect(svg, contains('stroke="#2196F3"'));
    });

    test('exports arc primitive with SVG arc commands', () {
      final arc = ArcObject(
        id: 'smile_curve',
        position: const Offset(50, 50),
        size: const Size(100, 100),
        startAngle: 0.0,
        sweepAngle: math.pi,
        useCenter: false,
        paintConfig: const PaintConfig(
          color: Color(0xFFFFEB3B),
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 3.0,
        ),
      );

      final scene = CanvasScene(objects: [arc]);
      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, contains('<path id="smile_curve"'));
      expect(svg, contains('d="M'));
      expect(svg, contains('A 50 50 0 0 1'));
    });

    test('exports path object containing discrete PathCommands', () {
      final commands = [
        PathCommand.moveTo(10, 10),
        PathCommand.lineTo(100, 10),
        PathCommand.cubicTo(120, 20, 120, 80, 100, 90),
        PathCommand.close(),
      ];

      final path = Path();
      final pathObj = PathObject(
        id: 'badge_shape',
        position: const Offset(10, 10),
        path: path,
        commands: commands,
        paintConfig: const PaintConfig(
          color: Color(0xFF9C27B0),
          paintingStyle: PaintingStyle.fill,
          opacity: 0.85,
        ),
      );

      final scene = CanvasScene(objects: [pathObj]);
      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, contains('<path id="badge_shape"'));
      expect(svg, contains('d="M 10 10 L 100 10 C 120 20 120 80 100 90 Z"'));
      expect(svg, contains('fill="#9C27B0"'));
      expect(svg, contains('opacity="0.85"'));
    });

    test('sanitizes XML special characters in object IDs', () {
      final rect = RectangleObject(
        id: 'rect<special>&"test"',
        position: const Offset(0, 0),
        size: const Size(50, 50),
      );

      final scene = CanvasScene(objects: [rect]);
      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, contains('id="rect&lt;special&gt;&amp;&quot;test&quot;"'));
    });

    test('exports subset of targetObjects when specified', () {
      final obj1 = RectangleObject(
        id: 'first',
        position: const Offset(0, 0),
        size: const Size(50, 50),
      );
      final obj2 = RectangleObject(
        id: 'second',
        position: const Offset(100, 100),
        size: const Size(50, 50),
      );

      final scene = CanvasScene(objects: [obj1, obj2]);
      final svg = SvgVectorExporter.export(
        scene: scene,
        targetObjects: [obj1],
      );

      expect(svg, contains('id="first"'));
      expect(svg, isNot(contains('id="second"')));
    });

    test('exports grouped objects enclosed inside SVG <g> tags with group name and id', () {
      final rect1 = RectangleObject(
        id: 'rect_1',
        position: const Offset(10, 10),
        size: const Size(50, 50),
      );
      final circle1 = CircleObject(
        id: 'circle_1',
        position: const Offset(70, 70),
        radius: 25,
      );

      final scene = CanvasScene(
        objects: [rect1, circle1],
        groups: {
          'group_sh': {'rect_1', 'circle_1'},
        },
        groupNames: {
          'group_sh': 'Sharringan',
        },
      );

      final svg = SvgVectorExporter.export(scene: scene);

      expect(svg, contains('<g id="group_sh" data-name="Sharringan">'));
      expect(svg, contains('<rect id="rect_1"'));
      expect(svg, contains('<circle id="circle_1"'));
      expect(svg, contains('</g>'));
    });
  });
}
