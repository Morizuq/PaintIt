import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/presentation/canvas_workbench.dart';
import 'package:paintit/main.dart';

void main() {
  testWidgets('Canvas Lab app smoke test boots into CanvasWorkbench',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pumpAndSettle();

    expect(find.byType(CanvasWorkbench), findsOneWidget);
  });
}
