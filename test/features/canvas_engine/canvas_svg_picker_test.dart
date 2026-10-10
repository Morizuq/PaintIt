import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/features/canvas_engine/application/canvas_svg_picker.dart';

void main() {
  group('CanvasSvgPicker Tests', () {
    test('SelectedSvgData model encapsulates fileName and content immutably', () {
      const data = SelectedSvgData(
        fileName: 'star_icon.svg',
        content: '<svg><path d="M 0 0 L 10 10" /></svg>',
      );

      expect(data.fileName, equals('star_icon.svg'));
      expect(data.content, contains('<path d='));
    });

    test('CanvasSvgPicker instantiation is const and callable', () {
      const picker = CanvasSvgPicker();
      expect(picker, isNotNull);
    });
  });
}
