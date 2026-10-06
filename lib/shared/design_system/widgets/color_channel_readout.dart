import 'package:flutter/material.dart';

/// Row component displaying the Hex input field alongside RGBA channel badges.
class ColorChannelReadout extends StatelessWidget {
  final TextEditingController hexController;
  final ValueChanged<String> onHexChanged;
  final int red;
  final int green;
  final int blue;
  final double alpha;
  final Color borderColor;

  const ColorChannelReadout({
    super.key,
    required this.hexController,
    required this.onHexChanged,
    required this.red,
    required this.green,
    required this.blue,
    required this.alpha,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        // Hex text input field
        Container(
          width: 95,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0D1117) : const Color(0xFFF6F8FA),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Text(
                '#',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white38 : Colors.black38,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: TextField(
                  controller: hexController,
                  maxLength: 6,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    counterText: '',
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: onHexChanged,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),

        // R, G, B, A numerical badges
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: _buildBadge('R', red, const Color(0xFFFF5252), isDark),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildBadge('G', green, const Color(0xFF69F0AE), isDark),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildBadge('B', blue, const Color(0xFF448AFF), isDark),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildBadge(
                  'A',
                  (alpha * 100).round(),
                  isDark ? Colors.white70 : Colors.black87,
                  isDark,
                  unit: '%',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(
    String label,
    int value,
    Color accent,
    bool isDark, {
    String unit = '',
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D1117) : const Color(0xFFF6F8FA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
                color: accent,
              ),
            ),
            const SizedBox(width: 2),
            Text(
              '$value$unit',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
