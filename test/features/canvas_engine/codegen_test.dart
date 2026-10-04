import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/dart_code_generator.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/syntax_highlighter.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

void main() {
  group('DartCodeGenerator', () {
    test('generates valid code structure for empty scene', () {
      const scene = CanvasScene(objects: []);
      final code = DartCodeGenerator.generateFullWidget(scene);

      expect(code, contains('class PaintItSceneWidget extends StatelessWidget'));
      expect(code, contains('class PaintItScenePainter extends CustomPainter'));
      expect(code, contains('// Scene is empty'));
    });

    test('generates complete executable painter with multiple primitives', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(50, 50),
        size: const Size(120, 80),
        paintConfig: const PaintConfig(
          color: Color(0xFFB9FF66),
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 3.0,
        ),
      );

      final circle = CircleObject(
        id: 'circle_1',
        position: const Offset(200, 200),
        radius: 45.0,
        paintConfig: const PaintConfig(
          color: Color(0xFF8FD8FF),
          paintingStyle: PaintingStyle.fill,
        ),
      );

      final line = LineObject(
        id: 'line_1',
        position: const Offset(10, 10),
        end: const Offset(100, 100),
        paintConfig: const PaintConfig(
          color: Colors.white,
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 2.0,
        ),
      );

      final scene = CanvasScene(objects: [rect, circle, line]);
      final code = DartCodeGenerator.generateFullWidget(scene);

      expect(code, contains('// Rectangle: rect_1'));
      expect(code, contains('canvas.drawRect(const Rect.fromLTWH(50.0, 50.0, 120.0, 80.0), paint);'));
      expect(code, contains('// Circle: circle_1'));
      expect(code, contains('canvas.drawCircle(const Offset(200.0, 200.0), 45.0, paint);'));
      expect(code, contains('// Line: line_1'));
      expect(code, contains('canvas.drawLine(const Offset(10.0, 10.0), const Offset(100.0, 100.0), paint);'));
    });

    test('generateVectorWidget produces self-contained responsive Flutter widget', () {
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(100, 0)
        ..lineTo(100, 50)
        ..close();

      final code = DartCodeGenerator.generateVectorWidget(
        rawName: 'paint_it_logo.png',
        viewBox: const Rect.fromLTWH(0, 0, 100, 50),
        layers: [
          VectorLayerDescriptor(
            path: path,
            color: const Color(0xFFEA3338),
            name: 'Logo',
          ),
        ],
        format: VectorExportFormat.fullWidget,
      );

      expect(code, contains('class PaintItLogo extends StatelessWidget'));
      expect(code, contains('class _PaintItLogoPainter extends CustomPainter'));
      expect(code, contains('aspectRatio: 2.000'));
      expect(code, contains('const double viewBoxWidth = 100.0'));
      expect(code, contains('const double viewBoxHeight = 50.0'));
      expect(code, contains('canvas.scale(scale);'));
      expect(code, contains('Color(0xFFEA3338)'));
    });

    test('generateVectorWidget supports multi-layer assets with distinct colors', () {
      final path1 = Path()..addRect(const Rect.fromLTWH(0, 0, 50, 50));
      final path2 = Path()..addRect(const Rect.fromLTWH(50, 0, 50, 50));

      final code = DartCodeGenerator.generateVectorWidget(
        rawName: 'paint_it_logo',
        viewBox: const Rect.fromLTWH(0, 0, 100, 50),
        layers: [
          VectorLayerDescriptor(
            path: path1,
            color: const Color(0xFFEA3338),
            name: 'Red Symbol',
          ),
          VectorLayerDescriptor(
            path: path2,
            color: Colors.white,
            name: 'White Text',
          ),
        ],
        format: VectorExportFormat.fullWidget,
      );

      expect(code, contains('class PaintItLogo extends StatelessWidget'));
      expect(code, contains('Color(0xFFEA3338)'));
      expect(code, contains('Color(0xFFFFFFFF)'));
      expect(code, contains('Layer 1: Red Symbol'));
      expect(code, contains('Layer 2: White Text'));
    });

    test('generateFullWidget allows manual class renaming to PaintItLogo', () {
      final rect = RectangleObject(
        id: 'vector_8627_0',
        position: const Offset(100, 100),
        size: const Size(80, 80),
        paintConfig: const PaintConfig(
          color: Color(0xFFEA3137),
          paintingStyle: PaintingStyle.fill,
        ),
      );
      final scene = CanvasScene(objects: [rect]);

      final code = DartCodeGenerator.generateFullWidget(
        scene,
        customClassName: 'PaintItLogo',
      );

      expect(code, contains('class PaintItLogo extends StatelessWidget'));
      expect(code, contains('class _PaintItLogoPainter extends CustomPainter'));
      expect(code, contains('viewBoxX = 100.0'));
      expect(code, contains('viewBoxY = 100.0'));
      expect(code, contains('viewBoxWidth = 80.0'));
      expect(code, contains('viewBoxHeight = 80.0'));
    });

    test('exports individual vector isolated when multiple vectors exist on scene', () {
      final logoVector = RectangleObject(
        id: 'paint_it_logo',
        position: const Offset(50, 50),
        size: const Size(100, 60),
        paintConfig: const PaintConfig(
          color: Color(0xFFEA3137),
          paintingStyle: PaintingStyle.fill,
        ),
      );

      final secondVector = CircleObject(
        id: 'second_icon_vector',
        position: const Offset(400, 400),
        radius: 30,
        paintConfig: const PaintConfig(color: Colors.blue),
      );

      final scene = CanvasScene(objects: [logoVector, secondVector]);

      // Export only the first vector individually
      final isolatedCode = DartCodeGenerator.generateFullWidget(
        scene,
        customClassName: 'PaintItLogo',
        targetObjects: [logoVector],
        format: VectorExportFormat.fullWidget,
      );

      expect(isolatedCode, contains('class PaintItLogo extends StatelessWidget'));
      expect(isolatedCode, contains('// Rectangle: paint_it_logo'));
      expect(isolatedCode, isNot(contains('second_icon_vector')));
      expect(isolatedCode, contains('viewBoxX = 50.0'));
      expect(isolatedCode, contains('viewBoxWidth = 100.0'));

      // Export only the second vector individually
      final secondCode = DartCodeGenerator.generateFullWidget(
        scene,
        customClassName: 'SecondIcon',
        targetObjects: [secondVector],
        format: VectorExportFormat.customPainter,
      );

      expect(secondCode, contains('class SecondIconPainter extends CustomPainter'));
      expect(secondCode, contains('// Circle: second_icon_vector'));
      expect(secondCode, isNot(contains('paint_it_logo')));
    });

    test('generateFullWidget supports rawSnippet format without widget boilerplate', () {
      final rect = RectangleObject(
        id: 'rect_snippet',
        position: const Offset(0, 0),
        size: const Size(50, 50),
      );
      final scene = CanvasScene(objects: [rect]);

      final rawCode = DartCodeGenerator.generateFullWidget(
        scene,
        targetObjects: [rect],
        format: VectorExportFormat.rawSnippet,
      );

      expect(rawCode, isNot(contains('class ')));
      expect(rawCode, isNot(contains('StatelessWidget')));
      expect(rawCode, contains('canvas.drawRect('));
    });
  });

  group('DartSyntaxHighlighter', () {
    test('tokenizes keywords, types, and comments into styled TextSpans', () {
      const line = 'final Paint paint = Paint(); // Initialize paint';
      final spans = DartSyntaxHighlighter.highlightLine(line, isDark: true);

      expect(spans, isNotEmpty);
      final fullText = spans.map((s) => s.text).join();
      expect(fullText, line);

      // Check comment span styling
      final commentSpan = spans.firstWhere((s) => s.text?.contains('//') ?? false);
      expect(commentSpan.style?.fontStyle, FontStyle.italic);
    });
  });
}
