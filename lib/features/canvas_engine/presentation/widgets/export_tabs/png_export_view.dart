import 'dart:typed_data';
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/application/canvas_file_saver.dart';
import 'package:paintit/features/canvas_engine/application/raster_image_exporter.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

/// Presentation tab dedicated to rendering, previewing, and downloading raster PNG images.
class PngExportView extends StatefulWidget {
  final CanvasScene scene;
  final List<CanvasObject> targetObjects;
  final String assetName;

  const PngExportView({
    super.key,
    required this.scene,
    required this.targetObjects,
    required this.assetName,
  });

  @override
  State<PngExportView> createState() => _PngExportViewState();
}

class _PngExportViewState extends State<PngExportView> {
  double _pixelRatio = 2.0;
  Color? _backgroundColor; // null = transparent
  Uint8List? _cachedBytes;
  bool _isRendering = false;
  bool _downloadSuccess = false;

  @override
  void initState() {
    super.initState();
    _renderPngPreview();
  }

  @override
  void didUpdateWidget(covariant PngExportView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetObjects != widget.targetObjects ||
        oldWidget.scene != widget.scene) {
      _renderPngPreview();
    }
  }

  Future<void> _renderPngPreview() async {
    setState(() => _isRendering = true);
    try {
      final bytes = await RasterImageExporter.exportToPng(
        scene: widget.scene,
        targetObjects: widget.targetObjects,
        config: RasterExportConfig(
          pixelRatio: _pixelRatio,
          backgroundColor: _backgroundColor,
          padding: 16.0,
        ),
      );
      if (mounted) {
        setState(() {
          _cachedBytes = bytes;
          _isRendering = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isRendering = false);
      }
    }
  }

  Future<void> _downloadPng() async {
    if (_cachedBytes == null) return;
    final fileName = '${widget.assetName}.png';
    final ok = await CanvasFileSaver.saveBinaryFile(
      fileName: fileName,
      bytes: _cachedBytes!,
      dialogTitle: 'Export PNG Image',
    );
    if (ok && mounted) {
      setState(() => _downloadSuccess = true);
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) setState(() => _downloadSuccess = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const accent = Color(0xFFB9FF66);

    return Column(
      children: [
        // Configuration bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF161B22) : const Color(0xFFF6F8FA),
            border: Border(
              bottom: BorderSide(
                color: isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE),
              ),
            ),
          ),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              // Resolution Scale Selector
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Scale:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildScaleChip('1x (Web)', 1.0, isDark, accent),
                  const SizedBox(width: 6),
                  _buildScaleChip('2x (Retina HD)', 2.0, isDark, accent),
                  const SizedBox(width: 6),
                  _buildScaleChip('4x (Print / Ultra HD)', 4.0, isDark, accent),
                ],
              ),

              // Background Color Mode
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Background:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildBgChip('Transparent', null, isDark, accent),
                  const SizedBox(width: 6),
                  _buildBgChip('White', Colors.white, isDark, accent),
                  const SizedBox(width: 6),
                  _buildBgChip('Dark', const Color(0xFF0D1117), isDark, accent),
                ],
              ),

              // Download Button
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: const Color(0xFF0B0C0F),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: Icon(
                  _downloadSuccess ? Icons.check_circle : Icons.download_rounded,
                  size: 16,
                ),
                label: Text(
                  _downloadSuccess ? 'Downloaded!' : 'Download .png',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                onPressed: _cachedBytes != null && !_isRendering ? _downloadPng : null,
              ),
            ],
          ),
        ),

        // Live Image Preview Canvas with Transparency Checkerboard
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0D1117) : const Color(0xFFEAEEF2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE),
              ),
            ),
            child: _isRendering
                ? const Center(child: CircularProgressIndicator())
                : _cachedBytes != null
                    ? CustomPaint(
                        painter: _CheckerboardPainter(isDark: isDark),
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          constraints: const BoxConstraints(maxHeight: 480, maxWidth: 640),
                          child: Center(
                            child: Image.memory(
                              _cachedBytes!,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                      )
                    : const Center(child: Text('No objects to preview')),
          ),
        ),
      ],
    );
  }

  Widget _buildScaleChip(String label, double scale, bool isDark, Color accent) {
    final active = _pixelRatio == scale;
    return GestureDetector(
      onTap: () {
        if (!active) {
          setState(() => _pixelRatio = scale);
          _renderPngPreview();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? WorkbenchColors.selectedNeutral : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? WorkbenchColors.divider : (isDark ? Colors.white24 : Colors.black26),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
      ),
    );
  }

  Widget _buildBgChip(String label, Color? color, bool isDark, Color accent) {
    final active = _backgroundColor == color;
    return GestureDetector(
      onTap: () {
        if (!active) {
          setState(() => _backgroundColor = color);
          _renderPngPreview();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? WorkbenchColors.selectedNeutral : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? WorkbenchColors.divider : (isDark ? Colors.white24 : Colors.black26),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
      ),
    );
  }
}

/// Draws an aesthetic checkerboard grid to visualize alpha transparency.
class _CheckerboardPainter extends CustomPainter {
  final bool isDark;
  const _CheckerboardPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final double step = 12.0;
    final Paint paint1 = Paint()
      ..color = isDark ? const Color(0xFF161B22) : const Color(0xFFF0F2F5);
    final Paint paint2 = Paint()
      ..color = isDark ? const Color(0xFF0D1117) : const Color(0xFFFFFFFF);

    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        final bool isEven = ((x / step).floor() + (y / step).floor()) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, step, step),
          isEven ? paint1 : paint2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
