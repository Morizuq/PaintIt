import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/dart_code_generator.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/group_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/codegen_drawer.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/syntax_highlighter.dart';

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

    test('generateVectorWidget uses PathCommand cascade without metrics sampling when commands are present', () {
      final path = Path();
      final commands = [
        PathCommand.moveTo(10, 20),
        PathCommand.lineTo(50, 60),
        PathCommand.cubicTo(60, 70, 80, 90, 100, 100),
        PathCommand.close(),
      ];

      final code = DartCodeGenerator.generateVectorWidget(
        rawName: 'curved_logo',
        viewBox: const Rect.fromLTWH(0, 0, 100, 100),
        layers: [
          VectorLayerDescriptor(
            path: path,
            commands: commands,
            color: const Color(0xFFEA3338),
            name: 'Vector Path',
          ),
        ],
        format: VectorExportFormat.fullWidget,
      );

      expect(code, contains('..moveTo(10, 20)'));
      expect(code, contains('..lineTo(50, 60)'));
      expect(code, contains('..cubicTo(60, 70, 80, 90, 100, 100)'));
      expect(code, contains('..close()'));
    });

    test('generateFullWidget encapsulates multiple path layers in scoped blocks to prevent identifier collisions', () {
      final path1 = Path()..addRect(const Rect.fromLTWH(10, 10, 50, 50));
      final path2 = Path()..addRect(const Rect.fromLTWH(70, 10, 50, 50));
      final layer0 = PathObject(
        id: 'AheadFitness_layer_0',
        position: const Offset(10, 10),
        path: path1,
        paintConfig: const PaintConfig(color: Color(0xFFEA3137)),
      );
      final layer1 = PathObject(
        id: 'AheadFitness_layer_1',
        position: const Offset(70, 10),
        path: path2,
        paintConfig: const PaintConfig(color: Color(0xFFFBFBFB)),
      );

      final scene = CanvasScene(objects: [layer0, layer1]);
      final code = DartCodeGenerator.generateFullWidget(scene, customClassName: 'AheadFitnessLogo');

      expect(code, contains('// Path: AheadFitness_layer_0'));
      expect(code, contains('// Path: AheadFitness_layer_1'));
      // Verify block scoping { ... } wraps each layer
      expect(code, contains('    // Path: AheadFitness_layer_0\n    {\n      final paint = Paint()'));
      expect(code, contains('    // Path: AheadFitness_layer_1\n    {\n      final paint = Paint()'));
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

    test('generateFullWidget preserves group hierarchy with doc comments and scoped blocks', () {
      final arc1 = RectangleObject(
        id: 'arc_1',
        position: const Offset(10, 10),
        size: const Size(40, 40),
      );
      final arc2 = RectangleObject(
        id: 'arc_2',
        position: const Offset(60, 10),
        size: const Size(40, 40),
      );
      final circle = CircleObject(
        id: 'circle_1',
        position: const Offset(50, 50),
        radius: 20,
      );

      final scene = CanvasScene(
        objects: [arc1, arc2, circle],
        groups: {
          'group_sh': {'arc_1', 'arc_2', 'circle_1'},
        },
        groupNames: {
          'group_sh': 'Sharringan',
        },
      );

      final code = DartCodeGenerator.generateFullWidget(scene);

      expect(code, contains('/// Groups: Sharringan (3 objects)'));
      expect(code, contains('// ─── Group: Sharringan (3 objects) ───'));
      expect(code, contains('// Rectangle: arc_1'));
      expect(code, contains('// Rectangle: arc_2'));
      expect(code, contains('// Circle: circle_1'));
    });

    test('generateFullWidget supports rawSnippet format with group annotations', () {
      final arc1 = RectangleObject(
        id: 'arc_1',
        position: const Offset(10, 10),
        size: const Size(40, 40),
      );
      final scene = CanvasScene(
        objects: [arc1],
        groups: {
          'group_sh': {'arc_1'},
        },
        groupNames: {
          'group_sh': 'Sharringan',
        },
      );

      final rawCode = DartCodeGenerator.generateFullWidget(
        scene,
        targetObjects: [arc1],
        format: VectorExportFormat.rawSnippet,
      );

      expect(rawCode, contains('// ─── Group: Sharringan ───'));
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

  group('CodegenModal Group Scoping Tests', () {
    testWidgets(
      'CodegenModal exposes persistent groups in scope dropdown and layer tray',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final rect1 = RectangleObject(
          id: 'arc_1',
          position: const Offset(10, 10),
          size: const Size(40, 40),
        );
        final circle1 = CircleObject(
          id: 'circle_1',
          position: const Offset(60, 60),
          radius: 20,
        );

        final container = ProviderContainer();
        final controller = container.read(canvasControllerProvider.notifier);
        controller.executeCommand(
          AddObjectsCommand(addedObjects: [rect1, circle1]),
        );
        controller.executeCommand(
          GroupObjectsCommand(
            groupId: 'group_sh',
            memberIds: {'arc_1', 'circle_1'},
          ),
        );
        controller.renameGroup('group_sh', 'Sharringan');

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: CodegenModal(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify the group was auto-selected and its name auto-populated
        expect(find.text('Sharringan (2)'), findsWidgets);
        expect(find.text('SharringanWidget'), findsOneWidget);

        // Open scope dropdown to inspect all options
        await tester.tap(find.text('Sharringan (2)').first);
        await tester.pumpAndSettle();

        // Must find All Objects option in dropdown
        expect(find.text('All Objects (2)'), findsOneWidget);

        // Select All Objects
        await tester.tap(find.text('All Objects (2)'));
        await tester.pumpAndSettle();

        // Scope changes and class name resets to PaintItSceneWidget
        expect(find.text('PaintItSceneWidget'), findsOneWidget);

        // Zero exceptions
        expect(tester.takeException(), isNull);
      },
    );
  });
}
