import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Data class representing a ready-to-import complex vector shape.
class PresetShape {
  final String name;
  final String description;
  final IconData icon;
  final Path Function() pathBuilder;

  const PresetShape({
    required this.name,
    required this.description,
    required this.icon,
    required this.pathBuilder,
  });
}

/// Catalog of complex vector presets for Flutter Canvas demonstrations.
class PresetShapeLibrary {
  const PresetShapeLibrary._();

  static final List<PresetShape> all = [
    PresetShape(
      name: '5-Point Star',
      description: 'Geometric star with alternating outer and inner vertices',
      icon: Icons.star_rounded,
      pathBuilder: _buildStar,
    ),
    PresetShape(
      name: 'Smooth Heart',
      description: 'Organic cubic bezier curve heart',
      icon: Icons.favorite_rounded,
      pathBuilder: _buildHeart,
    ),
    PresetShape(
      name: 'Fluffy Cloud',
      description: 'Continuous compound cubic bezier arcs',
      icon: Icons.cloud_rounded,
      pathBuilder: _buildCloud,
    ),
    PresetShape(
      name: 'Mechanical Gear',
      description: '12-tooth mechanical cog with center bore',
      icon: Icons.settings_rounded,
      pathBuilder: _buildGear,
    ),
    PresetShape(
      name: 'Heraldic Shield',
      description: 'Crest with smooth curved bottom point',
      icon: Icons.shield_rounded,
      pathBuilder: _buildShield,
    ),
    PresetShape(
      name: 'Lightning Bolt',
      description: 'Dynamic angular polygon with acute vertex points',
      icon: Icons.bolt_rounded,
      pathBuilder: _buildLightning,
    ),
    PresetShape(
      name: 'Speech Bubble',
      description: 'Rounded chat bubble with indicator tail',
      icon: Icons.chat_bubble_rounded,
      pathBuilder: _buildSpeechBubble,
    ),
  ];

  static Path _buildStar() {
    final Path path = Path();
    const int points = 5;
    const double outerRadius = 80.0;
    const double innerRadius = 36.0;
    const double angleStep = math.pi / points;

    for (int i = 0; i < points * 2; i++) {
      final double r = (i % 2 == 0) ? outerRadius : innerRadius;
      final double angle = i * angleStep - math.pi / 2;
      final double x = 100.0 + r * math.cos(angle);
      final double y = 100.0 + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  static Path _buildHeart() {
    final Path path = Path();
    // Centered, organic cubic-bezier heart with smooth continuous curvature
    path.moveTo(80, 50);
    // Left lobe
    path.cubicTo(74, 30, 48, 16, 30, 36);
    path.cubicTo(10, 58, 20, 96, 80, 144);
    // Right lobe
    path.cubicTo(140, 96, 150, 58, 130, 36);
    path.cubicTo(112, 16, 86, 30, 80, 50);
    path.close();
    return path;
  }

  static Path _buildCloud() {
    final Path path = Path();
    path.moveTo(40, 110);
    path.cubicTo(15, 110, 15, 80, 40, 80);
    path.cubicTo(30, 50, 65, 40, 80, 60);
    path.cubicTo(95, 30, 135, 40, 130, 70);
    path.cubicTo(155, 70, 160, 100, 140, 110);
    path.close();
    return path;
  }

  static Path _buildGear() {
    final Path path = Path();
    const int teeth = 8;
    const double outerR = 80.0;
    const double innerR = 60.0;
    const double center = 100.0;
    const double step = (math.pi * 2) / (teeth * 4);

    for (int i = 0; i < teeth * 4; i++) {
      final double r = (i % 4 == 0 || i % 4 == 1) ? outerR : innerR;
      final double angle = i * step;
      final double x = center + r * math.cos(angle);
      final double y = center + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    // Add center bore hole
    path.addOval(Rect.fromCircle(center: const Offset(100, 100), radius: 25));
    path.fillType = PathFillType.evenOdd;
    return path;
  }

  static Path _buildShield() {
    final Path path = Path();
    // Authentic heraldic heater shield with crested top, straight flanks, and gothic pointed base
    path.moveTo(40, 36);
    // Arched crest across the top
    path.quadraticBezierTo(100, 24, 160, 36);
    // Right vertical flank
    path.lineTo(160, 92);
    // Lower right gothic curvature to bottom point
    path.cubicTo(160, 132, 130, 160, 100, 174);
    // Lower left gothic curvature from bottom point
    path.cubicTo(70, 160, 40, 132, 40, 92);
    // Left vertical flank
    path.lineTo(40, 36);
    path.close();
    return path;
  }

  static Path _buildLightning() {
    final Path path = Path();
    path.moveTo(90, 20);
    path.lineTo(40, 100);
    path.lineTo(85, 100);
    path.lineTo(60, 160);
    path.lineTo(130, 80);
    path.lineTo(85, 80);
    path.close();
    return path;
  }

  static Path _buildSpeechBubble() {
    final Path path = Path();
    final Rect r = const Rect.fromLTWH(30, 30, 140, 90);
    final RRect rrect = RRect.fromRectAndRadius(r, const Radius.circular(16));
    path.addRRect(rrect);
    // Bubble pointer tail
    path.moveTo(60, 120);
    path.lineTo(50, 150);
    path.lineTo(85, 120);
    path.close();
    return path;
  }
}
