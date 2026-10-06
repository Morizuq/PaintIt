import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/code_preview_viewport.dart';

void main() {
  group('CodePreviewViewport', () {
    testWidgets('renders short code without truncation banner', (tester) async {
      const code = 'void main() {\n  print("Hello PaintIt");\n}';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 400,
              width: 500,
              child: CodePreviewViewport(
                code: code,
                isDark: true,
                maxPreviewLines: 10,
              ),
            ),
          ),
        ),
      );

      // Verify code and line numbers
      expect(find.textContaining('Hello PaintIt'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);

      // No truncation banner
      expect(find.textContaining('Previewing first'), findsNothing);
      expect(find.text('Show all lines'), findsNothing);
    });

    testWidgets('windows long code to maxPreviewLines and allows expanding', (tester) async {
      // Generate 50 lines of code
      final lines = List.generate(50, (i) => 'final x$i = $i;');
      final code = lines.join('\n');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 500,
              width: 500,
              child: CodePreviewViewport(
                code: code,
                isDark: true,
                maxPreviewLines: 20,
              ),
            ),
          ),
        ),
      );

      // Truncation banner should be visible
      expect(find.textContaining('Previewing first 20 of 50 lines'), findsOneWidget);
      expect(find.text('Show all lines'), findsOneWidget);

      // Tap 'Show all lines'
      await tester.tap(find.text('Show all lines'));
      await tester.pumpAndSettle();

      // Banner should be removed after expanding
      expect(find.text('Show all lines'), findsNothing);
      expect(find.textContaining('Previewing first'), findsNothing);
    });

    testWidgets('renders SVG language mode cleanly', (tester) async {
      const svg = '<svg width="100" height="100">\n  <circle cx="50" cy="50" r="40"/>\n</svg>';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 300,
              width: 500,
              child: CodePreviewViewport(
                code: svg,
                isDark: true,
                language: 'svg',
                maxPreviewLines: 10,
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('<circle cx="50"'), findsOneWidget);
    });
  });
}
