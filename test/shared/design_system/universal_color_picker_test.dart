import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/shared/design_system/widgets/color_preview_header.dart';
import 'package:paintit/shared/design_system/widgets/saturation_value_box.dart';
import 'package:paintit/shared/design_system/widgets/universal_color_picker.dart';
import 'package:paintit/shared/design_system/widgets/vertical_color_slider.dart';

void main() {
  group('UniversalColorPicker Widget Tests', () {
    testWidgets('renders 2D spectrum box, vertical sliders, and Color.fromARGB header', (
      tester,
    ) async {
      Color pickedColor = const Color(0xFFFF5722);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UniversalColorPicker(
              initialColor: pickedColor,
              onColorChanged: (c) => pickedColor = c,
            ),
          ),
        ),
      );

      // Verify ColorPreviewHeader displays exact Flutter code format
      expect(find.byType(ColorPreviewHeader), findsOneWidget);
      expect(find.text('Color.fromARGB(255, 255, 87, 34)'), findsOneWidget);

      // Verify 2D Saturation-Value box and vertical sliders
      expect(find.byType(SaturationValueBox), findsOneWidget);
      expect(find.byType(VerticalColorSlider), findsNWidgets(2)); // Alpha and Hue sliders

      // Verify Hex code display contains initial hex FF5722
      expect(find.text('FF5722'), findsOneWidget);

      // Verify RGB and Alpha labels
      expect(find.text('R'), findsOneWidget);
      expect(find.text('G'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);

      // Verify numeric channel readouts
      expect(find.text('255'), findsWidgets); // Red is 255
      expect(find.text('87'), findsOneWidget); // Green 0x57 = 87
      expect(find.text('34'), findsOneWidget); // Blue 0x22 = 34
    });

    testWidgets('dragging inside 2D SaturationValueBox updates color and header', (
      tester,
    ) async {
      Color pickedColor = const Color(0xFFFF0000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UniversalColorPicker(
              initialColor: pickedColor,
              onColorChanged: (c) => pickedColor = c,
            ),
          ),
        ),
      );

      final spectrumBox = find.byType(SaturationValueBox);
      expect(spectrumBox, findsOneWidget);

      // Tap near top-left (Saturation -> 0.0, Value -> 1.0, which is White)
      await tester.tapAt(tester.getTopLeft(spectrumBox) + const Offset(5, 5));
      await tester.pumpAndSettle();

      final r = (pickedColor.r * 255.0).round();
      final g = (pickedColor.g * 255.0).round();
      final b = (pickedColor.b * 255.0).round();

      expect(r, greaterThan(240));
      expect(g, greaterThan(240));
      expect(b, greaterThan(240));
    });

    testWidgets('dragging Hue slider updates base hue', (tester) async {
      Color pickedColor = const Color(0xFFFF0000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UniversalColorPicker(
              initialColor: pickedColor,
              onColorChanged: (c) => pickedColor = c,
            ),
          ),
        ),
      );

      // Second VerticalColorSlider is the Hue slider
      final hueSlider = find.byType(VerticalColorSlider).at(1);
      expect(hueSlider, findsOneWidget);

      // Tap at the vertical midpoint of the Hue slider (~180° Cyan)
      await tester.tapAt(tester.getCenter(hueSlider));
      await tester.pumpAndSettle();

      // With Cyan hue, Green and Blue are dominant
      final b = (pickedColor.b * 255.0).round();
      expect(b, greaterThan(150));
    });

    testWidgets('tapping quick preset swatch updates color and fires onColorChanged', (
      tester,
    ) async {
      Color pickedColor = const Color(0xFF000000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UniversalColorPicker(
              initialColor: pickedColor,
              onColorChanged: (c) => pickedColor = c,
            ),
          ),
        ),
      );

      // Tap on the pure white preset swatch (0xFFFFFFFF)
      final whiteSwatchKey = Key(
        'quick_swatch_${const Color(0xFFFFFFFF).toARGB32()}',
      );
      expect(find.byKey(whiteSwatchKey), findsOneWidget);

      await tester.tap(find.byKey(whiteSwatchKey));
      await tester.pumpAndSettle();

      expect(pickedColor.toARGB32(), equals(const Color(0xFFFFFFFF).toARGB32()));
      expect(find.text('FFFFFF'), findsOneWidget);
    });

    testWidgets('entering valid hex string updates color', (tester) async {
      Color pickedColor = const Color(0xFF000000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UniversalColorPicker(
              initialColor: pickedColor,
              onColorChanged: (c) => pickedColor = c,
            ),
          ),
        ),
      );

      final hexField = find.byType(TextField);
      expect(hexField, findsOneWidget);

      await tester.enterText(hexField, 'B9FF66');
      await tester.pumpAndSettle();

      expect(
        (pickedColor.toARGB32() & 0x00FFFFFF),
        equals(0x00B9FF66),
      );
    });

    testWidgets('UniversalColorPicker.show displays dialog and closes on Done', (
      tester,
    ) async {
      Color pickedColor = const Color(0xFF123456);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    UniversalColorPicker.show(
                      context,
                      initialColor: pickedColor,
                      onColorChanged: (c) => pickedColor = c,
                    );
                  },
                  child: const Text('Open Picker'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      expect(find.byType(UniversalColorPicker), findsOneWidget);
      expect(find.text('Apply Color'), findsOneWidget);

      await tester.tap(find.text('Apply Color'));
      await tester.pumpAndSettle();

      expect(find.byType(UniversalColorPicker), findsNothing);
    });
  });
}
