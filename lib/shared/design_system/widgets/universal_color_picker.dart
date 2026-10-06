import 'package:flutter/material.dart';
import 'package:paintit/shared/design_system/widgets/checkerboard_painter.dart';
import 'package:paintit/shared/design_system/widgets/color_channel_readout.dart';
import 'package:paintit/shared/design_system/widgets/color_preview_header.dart';
import 'package:paintit/shared/design_system/widgets/saturation_value_box.dart';
import 'package:paintit/shared/design_system/widgets/vertical_color_slider.dart';

/// Production-ready Universal Color Picker featuring:
/// - 2D Saturation-Value spectrum canvas with smooth thumb navigation
/// - Vertical Hue rainbow slider (0° to 360°)
/// - Vertical Alpha / Opacity slider (0% to 100%) with checkerboard underlay
/// - Live Flutter `Color.fromARGB(a, r, g, b)` header preview
/// - Hex input (#RRGGBB) with two-way synchronization
/// - Quick preset palette swatches
class UniversalColorPicker extends StatefulWidget {
  final Color initialColor;
  final ValueChanged<Color> onColorChanged;

  const UniversalColorPicker({
    super.key,
    required this.initialColor,
    required this.onColorChanged,
  });

  /// Displays the picker as a modern modal dialog.
  static Future<Color?> show(
    BuildContext context, {
    required Color initialColor,
    required ValueChanged<Color> onColorChanged,
  }) {
    return showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.transparent,
        contentPadding: EdgeInsets.zero,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        content: UniversalColorPicker(
          initialColor: initialColor,
          onColorChanged: onColorChanged,
        ),
      ),
    );
  }

  @override
  State<UniversalColorPicker> createState() => _UniversalColorPickerState();
}

class _UniversalColorPickerState extends State<UniversalColorPicker> {
  late HSVColor _hsvColor;
  late Color _currentColor;
  late TextEditingController _hexController;
  bool _isHexEditing = false;

  static const List<Color> _quickSwatches = [
    Color(0xFFB9FF66), // Electric Lime (Brand Accent)
    Color(0xFF0D99FF), // Figma Blue
    Color(0xFF7B61FF), // Purple
    Color(0xFFFF5722), // Crimson / Orange
    Color(0xFFFFD166), // Yellow
    Color(0xFF00E676), // Green
    Color(0xFFFFFFFF), // Pure White
    Color(0xFF8A8A8E), // Neutral Gray
    Color(0xFF161922), // Deep Charcoal
    Color(0xFF000000), // Pure Black
  ];

  static const Gradient _hueGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFFF0000), // Red
      Color(0xFFFFFF00), // Yellow
      Color(0xFF00FF00), // Green
      Color(0xFF00FFFF), // Cyan
      Color(0xFF0000FF), // Blue
      Color(0xFFFF00FF), // Magenta
      Color(0xFFFF0000), // Red
    ],
  );

  @override
  void initState() {
    super.initState();
    _currentColor = widget.initialColor;
    _hsvColor = HSVColor.fromColor(_currentColor);
    _hexController = TextEditingController(text: _colorToHex(_currentColor));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _updateHsv(HSVColor newHsv) {
    setState(() {
      _hsvColor = newHsv;
      _currentColor = newHsv.toColor();
      if (!_isHexEditing) {
        _hexController.text = _colorToHex(_currentColor);
      }
    });
    widget.onColorChanged(_currentColor);
  }

  String _colorToHex(Color c) {
    final int argb = c.toARGB32();
    final r = ((argb >> 16) & 0xFF).toRadixString(16).padLeft(2, '0');
    final g = ((argb >> 8) & 0xFF).toRadixString(16).padLeft(2, '0');
    final b = (argb & 0xFF).toRadixString(16).padLeft(2, '0');
    return '$r$g$b'.toUpperCase();
  }

  void _handleHexChanged(String val) {
    final String clean = val.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final int? parsed = int.tryParse(clean, radix: 16);
      if (parsed != null) {
        final r = (parsed >> 16) & 0xFF;
        final g = (parsed >> 8) & 0xFF;
        final b = parsed & 0xFF;
        final newColor = Color.fromARGB(
          (_hsvColor.alpha * 255).round(),
          r,
          g,
          b,
        );
        _isHexEditing = true;
        setState(() {
          _currentColor = newColor;
          _hsvColor = HSVColor.fromColor(newColor);
        });
        widget.onColorChanged(newColor);
        _isHexEditing = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF161922) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8);
    const brandAccent = Color(0xFFB9FF66);

    final int argb = _currentColor.toARGB32();
    final int r = (argb >> 16) & 0xFF;
    final int g = (argb >> 8) & 0xFF;
    final int b = argb & 0xFF;

    final baseHueColor =
        HSVColor.fromAHSV(1.0, _hsvColor.hue, 1.0, 1.0).toColor();

    return Container(
      width: 360,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Code readout badge matching standard IDE / graphic tool format
          ColorPreviewHeader(
            color: _currentColor,
            onClose: () => Navigator.of(context).pop(_currentColor),
          ),
          const SizedBox(height: 12),

          // Main 2D Spectrum & Vertical Sliders Row
          SizedBox(
            height: 160,
            child: Row(
              children: [
                // 1. 2D Saturation-Value Canvas
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SaturationValueBox(
                      hue: _hsvColor.hue,
                      saturation: _hsvColor.saturation,
                      value: _hsvColor.value,
                      onChanged: (newS, newV) {
                        _updateHsv(
                          _hsvColor.withSaturation(newS).withValue(newV),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // 2. Alpha Vertical Slider (Top: 100% Opaque, Bottom: 0% Transparent)
                VerticalColorSlider(
                  width: 20,
                  value: 1.0 - _hsvColor.alpha,
                  onChanged: (val) {
                    final newAlpha = (1.0 - val).clamp(0.0, 1.0);
                    _updateHsv(_hsvColor.withAlpha(newAlpha));
                  },
                  background: const CustomPaint(
                    painter: CheckerboardPainter(step: 4.0),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      baseHueColor,
                      baseHueColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // 3. Hue Vertical Rainbow Slider (0° to 360°)
                VerticalColorSlider(
                  width: 20,
                  value: (_hsvColor.hue / 360.0).clamp(0.0, 1.0),
                  onChanged: (val) {
                    final newHue = (val * 360.0).clamp(0.0, 360.0);
                    _updateHsv(_hsvColor.withHue(newHue));
                  },
                  gradient: _hueGradient,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Hex input & RGB Channel Summary Chips
          ColorChannelReadout(
            hexController: _hexController,
            onHexChanged: _handleHexChanged,
            red: r,
            green: g,
            blue: b,
            alpha: _hsvColor.alpha,
            borderColor: borderColor,
          ),
          const SizedBox(height: 12),

          // Quick Preset Swatches
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickSwatches.map((swatch) {
              final bool active = swatch.toARGB32() == _currentColor.toARGB32();
              return GestureDetector(
                key: Key('quick_swatch_${swatch.toARGB32()}'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final newColor = swatch.withValues(alpha: _hsvColor.alpha);
                  setState(() {
                    _currentColor = newColor;
                    _hsvColor = HSVColor.fromColor(newColor);
                    _hexController.text = _colorToHex(newColor);
                  });
                  widget.onColorChanged(newColor);
                },
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: active
                          ? (isDark ? Colors.white : Colors.black87)
                          : borderColor,
                      width: active ? 2.5 : 1.0,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),

          // Apply Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? brandAccent : const Color(0xFF161922),
                foregroundColor: isDark ? const Color(0xFF0B0C0F) : Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => Navigator.of(context).pop(_currentColor),
              child: const Text(
                'Apply Color',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
