import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:paintit/features/canvas_engine/application/canvas_file_saver.dart';
import 'package:paintit/features/canvas_engine/application/svg_vector_exporter.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Presentation tab dedicated to viewing, copying, and downloading W3C SVG vector files.
class SvgExportView extends StatefulWidget {
  final CanvasScene scene;
  final List<CanvasObject> targetObjects;
  final String assetName;

  const SvgExportView({
    super.key,
    required this.scene,
    required this.targetObjects,
    required this.assetName,
  });

  @override
  State<SvgExportView> createState() => _SvgExportViewState();
}

class _SvgExportViewState extends State<SvgExportView> {
  bool _copied = false;
  bool _downloadSuccess = false;
  double _fontSize = 12.5;

  Future<void> _copySvg(String svg) async {
    await Clipboard.setData(ClipboardData(text: svg));
    setState(() => _copied = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  Future<void> _downloadSvg(String svg) async {
    final fileName = '${widget.assetName}.svg';
    final ok = await CanvasFileSaver.saveTextFile(
      fileName: fileName,
      content: svg,
      dialogTitle: 'Export SVG Vector',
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

    final svg = SvgVectorExporter.export(
      scene: widget.scene,
      targetObjects: widget.targetObjects,
    );
    final lines = svg.split('\n');

    final Color editorBg =
        isDark ? const Color(0xFF0D1117) : const Color(0xFFF6F8FA);
    final Color gutterBg =
        isDark ? const Color(0xFF161B22) : const Color(0xFFEAEEF2);
    final Color borderColor =
        isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE);
    final Color lineNumberColor =
        isDark ? const Color(0xFF484F58) : const Color(0xFF8C959F);

    return Column(
      children: [
        // Action toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF161B22) : const Color(0xFFF6F8FA),
            border: Border(
              bottom: BorderSide(color: borderColor),
            ),
          ),
          child: Row(
            children: [
              // Font size controls
              IconButton(
                tooltip: 'Decrease font size',
                icon: const Icon(Icons.remove_rounded, size: 16),
                onPressed: () {
                  if (_fontSize > 10.0) setState(() => _fontSize -= 1.0);
                },
              ),
              Text(
                '${_fontSize.toInt()}pt',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: lineNumberColor,
                ),
              ),
              IconButton(
                tooltip: 'Increase font size',
                icon: const Icon(Icons.add_rounded, size: 16),
                onPressed: () {
                  if (_fontSize < 20.0) setState(() => _fontSize += 1.0);
                },
              ),
              const Spacer(),

              // Copy button
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? Colors.white : Colors.black87,
                  side: BorderSide(color: borderColor),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: Icon(
                  _copied ? Icons.check_circle : Icons.copy_rounded,
                  size: 14,
                ),
                label: Text(
                  _copied ? 'Copied SVG!' : 'Copy SVG',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 11.5),
                ),
                onPressed: () => _copySvg(svg),
              ),
              const SizedBox(width: 8),

              // Download button
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: const Color(0xFF0B0C0F),
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: Icon(
                  _downloadSuccess
                      ? Icons.check_circle
                      : Icons.download_rounded,
                  size: 14,
                ),
                label: Text(
                  _downloadSuccess ? 'Downloaded!' : 'Download .svg',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 11.5),
                ),
                onPressed: () => _downloadSvg(svg),
              ),
            ],
          ),
        ),

        // SVG Code Editor with line gutter
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: editorBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Gutter
                    Container(
                      color: gutterBg,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (int i = 1; i <= lines.length; i++)
                            Text(
                              '$i',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: _fontSize,
                                height: 1.5,
                                color: lineNumberColor,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // SVG content
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 14,
                      ),
                      child: SelectableText(
                        svg,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: _fontSize,
                          height: 1.5,
                          color: isDark
                              ? const Color(0xFF7EE787)
                              : const Color(0xFF116329),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
