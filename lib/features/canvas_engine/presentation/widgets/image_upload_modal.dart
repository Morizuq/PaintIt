import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:paintit/features/canvas_engine/application/canvas_image_picker.dart';
import 'package:paintit/features/canvas_engine/application/image_format_validator.dart';
import 'package:paintit/features/canvas_engine/application/svg_path_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/dart_code_generator.dart';
import 'package:paintit/features/canvas_engine/application/image_contour_tracer.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/group_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_subpath_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/reference_image.dart';
import 'package:paintit/features/canvas_engine/domain/tools/polygon_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/code_preview_viewport.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

/// Modal that lets the user:
/// 1. Import a raster image via drag-and-drop or file picker.
/// 2. Optionally crop it using a visual crop overlay.
/// 3. Preview the BG-removed result (remove.bg style — checkerboard + isolated shape).
/// 4. Auto-trace the foreground into a Flutter CustomPainter Path.
/// 5. Or place it as a semi-transparent lightbox for manual Pen-tool tracing.
class ImageUploadModal extends ConsumerStatefulWidget {
  final ui.Image? initialImage;
  final String? initialImageName;
  final int initialTab;
  final CanvasImagePicker? imagePicker;

  const ImageUploadModal({
    super.key,
    this.initialImage,
    this.initialImageName,
    this.initialTab = 0,
    this.imagePicker,
  });

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => const ImageUploadModal(),
    );
  }

  @override
  ConsumerState<ImageUploadModal> createState() => _ImageUploadModalState();
}

class _ImageUploadModalState extends ConsumerState<ImageUploadModal>
    with SingleTickerProviderStateMixin {
  // ── Image state ─────────────────────────────────────────────────────────────
  ui.Image? _decodedImage;
  String? _imageName;
  final TextEditingController _vectorNameController = TextEditingController();
  bool _isDragOver = false;

  // ── Crop state (normalised 0…1) ──────────────────────────────────────────────
  Rect _cropRect = const Rect.fromLTWH(0, 0, 1, 1);
  bool _showCropOverlay = false;

  // ── Remove-BG preview ────────────────────────────────────────────────────────
  ui.Image? _removedBgImage;

  // ── Trace state ──────────────────────────────────────────────────────────────
  Path? _tracedPath;
  List<TracedColorLayer> _tracedLayers = [];
  List<PathCommand> _tracedCommands = [];
  Color _dominantColor = const Color(0xFFEA3338);
  Color _vectorColor = const Color(0xFFEA3338);
  int _vertexCount = 0;
  int _contourCount = 0;
  int _previewMode = 0; // 0 = Clean Vector, 1 = Overlay, 2 = Flutter Dart Code
  VectorExportFormat _exportFormat = VectorExportFormat.fullWidget;
  bool _isProcessing = false;
  String? _errorMessage;
  ImageValidationResult? _validationResult;
  String? _pendingSvgContent;
  String? _pendingSvgName;
  String _processingStage = 'Extracting vector paths…';
  String? _cachedVectorCode;
  String? _cachedCodeKey;

  // ── Tuning ──────────────────────────────────────────────────────────────────
  // tolerance = fraction of max RGB Euclidean distance (441.7).
  // Lower = stricter (only very-similar-to-background pixels are removed).
  double _tolerance = 0.30;
  double _simplification = 0.25;
  bool _invert = false;
  bool _hollowInteriorHoles = true;

  // ── Tabs ─────────────────────────────────────────────────────────────────────
  int _activeTab = 0; // 0 = Import & Crop, 1 = Remove BG & Trace

  // ── Pulse animation for empty drop zone ─────────────────────────────────────
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  late final CanvasImagePicker _imagePicker;

  @override
  void initState() {
    super.initState();
    _imagePicker = widget.imagePicker ?? CanvasImagePicker();
    if (widget.initialImage != null) {
      _decodedImage = widget.initialImage;
      _imageName = widget.initialImageName ?? 'sample.png';
      _activeTab = widget.initialTab;
    }
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(
      begin: 0.5,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _vectorNameController.dispose();
    super.dispose();
  }

  // ── File ingestion ───────────────────────────────────────────────────────────

  Future<void> _loadFromBytes(Uint8List bytes, String name) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
      _validationResult = null;
      _pendingSvgContent = null;
      _pendingSvgName = null;
      _imageName = name;
      _vectorNameController.text = DartCodeGenerator.sanitizeClassName(name);
      _decodedImage = null;
      _removedBgImage = null;
      _tracedPath = null;
      _tracedLayers = [];
      _tracedCommands = [];
      _cropRect = const Rect.fromLTWH(0, 0, 1, 1);
      _showCropOverlay = false;
    });

    // 1. Pre-validation: check magic bytes and file extensions before calling Skia decoder
    final validation = ImageFormatValidator.validate(bytes, fileName: name);
    if (!validation.isValid) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _validationResult = validation;
        _errorMessage = validation.errorMessage;
        if (validation.isSvg) {
          _pendingSvgContent = utf8.decode(bytes, allowMalformed: true);
          _pendingSvgName = name;
        }
      });
      return;
    }

    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) return;
      setState(() {
        _decodedImage = frame.image;
        _isProcessing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _errorMessage =
              'Could not decode "$name". Please ensure the file is a valid, uncorrupted PNG, JPG, WEBP, or BMP image.';
        });
      }
    }
  }

  Future<void> _importSvgDirectly() async {
    if (_pendingSvgContent == null || _isProcessing) return;
    setState(() {
      _isProcessing = true;
      _processingStage = 'Importing vector paths to canvas…';
    });
    await Future<void>.delayed(const Duration(milliseconds: 32));

    try {
      final discretePaths =
          SvgPathParser.extractDiscretePathData(_pendingSvgContent!);
      if (discretePaths.isEmpty) {
        setState(() {
          _isProcessing = false;
          _errorMessage =
              'No vector paths could be found in this SVG document.';
          _validationResult = null;
        });
        return;
      }

      final List<PathObject> rawParts = [];
      for (int i = 0; i < discretePaths.length; i++) {
        final parsed = SvgPathParser.parseWithCommands(discretePaths[i]);
        if (parsed.path.getBounds().isEmpty) continue;
        final temp = PathObject(
          id: 'temp_$i',
          position: parsed.path.getBounds().topLeft,
          path: parsed.path,
          commands: parsed.commands.isNotEmpty ? parsed.commands : null,
          paintConfig: const PaintConfig(
            color: Color(0xFFB9FF66),
            paintingStyle: PaintingStyle.fill,
          ),
        );
        final separated = PathSubpathEngine.separateSubpaths(temp);
        rawParts.addAll(separated);

        if (discretePaths.length > 4 && i % 4 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      if (rawParts.isEmpty) {
        setState(() {
          _isProcessing = false;
          _errorMessage =
              'No valid vector geometry could be parsed from this SVG.';
          _validationResult = null;
        });
        return;
      }

      final controller = ref.read(canvasControllerProvider.notifier);
      final int nowMicros = DateTime.now().microsecondsSinceEpoch;
      final int timestamp = DateTime.now().millisecondsSinceEpoch % 10000;
      final List<PathObject> newObjects = [];

      for (int i = 0; i < rawParts.length; i++) {
        final part = rawParts[i];
        final String partId = rawParts.length == 1
            ? 'svg_$timestamp'
            : 'svg_${timestamp}_part_${i + 1}';

        newObjects.add(
          PathObject(
            id: partId,
            position: part.path.getBounds().topLeft,
            path: part.path,
            commands: part.commands,
            paintConfig: part.paintConfig,
          ),
        );
      }

      if (newObjects.length > 1) {
        controller.executeCommand(AddObjectsCommand(addedObjects: newObjects));
        final String groupId = 'group_$nowMicros';
        controller.executeCommand(
          GroupObjectsCommand(
            groupId: groupId,
            memberIds: {for (final obj in newObjects) obj.id},
          ),
        );
        if (_pendingSvgName != null) {
          controller.renameGroup(
            groupId,
            _pendingSvgName!.replaceAll('.svg', ''),
          );
        }
      } else if (newObjects.isNotEmpty) {
        controller.executeCommand(AddObjectsCommand(addedObjects: newObjects));
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported "${_pendingSvgName ?? 'SVG'}" directly onto canvas.',
          ),
          backgroundColor: const Color(0xFF1E222A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _errorMessage = 'Failed to parse SVG: $e';
        _validationResult = null;
      });
    }
  }

  Future<void> _pickFromFileSystem() async {
    try {
      final selected = await _imagePicker.pickImage();
      if (selected == null) return;
      await _loadFromBytes(selected.bytes, selected.name);
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not load selected image: $e';
        });
      }
    }
  }

  Future<void> _onDropDone(DropDoneDetails details) async {
    setState(() => _isDragOver = false);
    if (details.files.isEmpty) return;
    final xFile = details.files.first;
    final bytes = await xFile.readAsBytes();
    await _loadFromBytes(bytes, xFile.name);
  }

  // ── Remove BG ────────────────────────────────────────────────────────────────

  Future<void> _runRemoveBg() async {
    if (_decodedImage == null) return;
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
      _removedBgImage = null;
      _tracedPath = null;
      _tracedLayers = [];
      _tracedCommands = [];
      _processingStage = 'Analyzing colors & removing background…';
    });

    // Yield frame so the loading spinners and overlays paint immediately before isolate runs
    await Future<void>.delayed(const Duration(milliseconds: 32));

    try {
      final activeCrop = _showCropOverlay
          ? _cropRect
          : const Rect.fromLTWH(0, 0, 1, 1);

      final TraceAndRemoveBgResult result =
          await ImageContourTracer.traceAndRemoveBg(
            _decodedImage!,
            tolerance: _tolerance,
            simplificationTolerance: _simplification,
            invert: _invert,
            hollowInteriorHoles: _hollowInteriorHoles,
            cropRect: activeCrop,
            onProgress: (stage) {
              if (mounted) {
                setState(() => _processingStage = stage);
              }
            },
          );

      if (mounted) {
        setState(() {
          _removedBgImage = result.removedBgImage;
          _tracedPath = result.vectorResult.path;
          _tracedLayers = result.vectorResult.layers;
          _tracedCommands = result.vectorResult.commands;
          _dominantColor = result.vectorResult.dominantColor;
          _vectorColor = result.vectorResult.dominantColor;
          _vertexCount = result.vectorResult.vertexCount;
          _contourCount = result.vectorResult.contourCount;
          _isProcessing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _errorMessage = 'Vector extraction failed: $e';
        });
      }
    }
  }

  // ── Scene insertion ──────────────────────────────────────────────────────────

  void _insertTracedPath() {
    if (_tracedPath == null) return;

    final controller = ref.read(canvasControllerProvider.notifier);
    final toolCtrl = ref.read(toolControllerProvider.notifier);
    final scene = ref.read(canvasControllerProvider).scene;

    final Rect bounds = PathCommands.bounds(_tracedCommands);
    if (bounds.width <= 0 || bounds.height <= 0) return;

    final Offset worldCenter = scene.viewport.screenToWorld(
      const Offset(350, 250),
    );

    final double scale = 160.0 / math.max(bounds.width, bounds.height);
    final double tx = worldCenter.dx - (bounds.width * scale) / 2;
    final double ty = worldCenter.dy - (bounds.height * scale) / 2;
    Offset mapPt(Offset o) => Offset(
      (o.dx - bounds.left) * scale + tx,
      (o.dy - bounds.top) * scale + ty,
    );
    List<PathCommand> mapCmds(List<PathCommand> c) =>
        c.map((e) => e.mapPoints(mapPt)).toList();

    final String baseName = DartCodeGenerator.sanitizeClassName(
      _vectorNameController.text.trim().isNotEmpty
          ? _vectorNameController.text.trim()
          : (_imageName ?? 'VectorLogo'),
    );

    if (_tracedLayers.length > 1) {
      final Set<String> insertedIds = {};
      for (int i = 0; i < _tracedLayers.length; i++) {
        final layer = _tracedLayers[i];
        final cmds = mapCmds(layer.commands);
        final Path centeredLayer = PathCommands.toPath(cmds);
        final String layerId = '${baseName}_layer_$i';
        final pathObject = PathObject(
          id: layerId,
          position: centeredLayer.getBounds().topLeft,
          path: centeredLayer,
          commands: cmds,
          paintConfig: PaintConfig(
            color: layer.color,
            paintingStyle: PaintingStyle.fill,
          ),
        );
        controller.executeCommand(AddObjectCommand(object: pathObject));
        insertedIds.add(layerId);
      }
      controller.setSelectedIds(insertedIds);
    } else {
      final cmds = mapCmds(_tracedCommands);
      final Path centered = PathCommands.toPath(cmds);
      final String id = baseName;
      final pathObject = PathObject(
        id: id,
        position: centered.getBounds().topLeft,
        path: centered,
        commands: cmds,
        paintConfig: PaintConfig(
          color: _vectorColor,
          paintingStyle: PaintingStyle.fill,
        ),
      );

      controller.executeCommand(AddObjectCommand(object: pathObject));
      controller.setSelectedIds({id});
    }

    toolCtrl.setTool(SelectTool());
    if (mounted) Navigator.of(context).pop();
  }

  void _useAsLightboxBackdrop() {
    if (_decodedImage == null) return;

    final controller = ref.read(canvasControllerProvider.notifier);
    final toolCtrl = ref.read(toolControllerProvider.notifier);
    final scene = ref.read(canvasControllerProvider).scene;

    final double zoom = scene.viewport.zoomScale;
    final Offset worldPos = Offset(
      -scene.viewport.position.dx / zoom + 200.0 / zoom,
      -scene.viewport.position.dy / zoom + 150.0 / zoom,
    );

    controller.setReferenceImage(
      ReferenceImage(
        image: _decodedImage!,
        position: worldPos,
        size: const Size(260, 260),
        opacity: 0.5,
      ),
    );
    toolCtrl.setTool(PolygonTool());
    if (mounted) Navigator.of(context).pop();
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    const accentGreen = Color(0xFFB9FF66);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgColor = isDark
        ? const Color(0xFF13161C)
        : const Color(0xFFF9FAFC);
    final Color borderColor = isDark
        ? const Color(0xFF282C35)
        : const Color(0xFFE2E4E8);

    final screenSize = MediaQuery.sizeOf(context);
    final isNarrow = screenSize.width < 720;
    final double dialogWidth = math.min(screenSize.width - 20, 740);
    final double dialogHeight = math.min(
      screenSize.height - 48,
      isNarrow ? 680 : 600,
    );

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 10 : 40,
        vertical: 20,
      ),
      backgroundColor: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: borderColor),
      ),
      child: Container(
        width: dialogWidth,
        height: dialogHeight,
        padding: EdgeInsets.all(isNarrow ? 16 : 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context),
            const SizedBox(height: 14),
            _buildTabBar(isDark, accentGreen),
            const SizedBox(height: 14),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _activeTab == 0
                    ? _buildImportTab(
                        isDark,
                        accentGreen,
                        borderColor,
                        isNarrow: isNarrow,
                      )
                    : _buildRemoveBgTab(
                        isDark,
                        accentGreen,
                        borderColor,
                        isNarrow: isNarrow,
                      ),
              ),
            ),
            if (_activeTab == 1) ...[
              const SizedBox(height: 14),
              _buildActionFooter(accentGreen, isNarrow: isNarrow),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Expanded(
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome_motion_rounded,
                size: 22,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Raster → Flutter CustomPainter',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Import · Crop · Remove Background · Extract Vector Path',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildTabBar(bool isDark, Color accent) {
    final tabs = [
      (Icons.crop_rounded, '1  Import & Crop'),
      (Icons.auto_fix_high_rounded, '2  Remove BG & Trace'),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1015) : const Color(0xFFEEF0F4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final isActive = i == _activeTab;
          final isEnabled = (i == 0 || _decodedImage != null) && !_isProcessing;
          return Expanded(
            child: GestureDetector(
              onTap: isEnabled
                  ? () {
                      setState(() => _activeTab = i);
                      if (i == 1 && _removedBgImage == null) _runRemoveBg();
                    }
                  : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isActive
                      ? (isDark ? const Color(0xFF1E222A) : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  border: isActive
                      ? Border.all(color: accent.withValues(alpha: 0.4))
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      tabs[i].$1,
                      size: 14,
                      color: isActive
                          ? accent
                          : (isEnabled
                                ? null
                                : Colors.grey.withValues(alpha: 0.3)),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        tabs[i].$2,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isActive
                              ? FontWeight.w700
                              : FontWeight.normal,
                          color: isActive
                              ? accent
                              : (isEnabled
                                    ? null
                                    : Colors.grey.withValues(alpha: 0.3)),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Tab 0: Import & Crop ─────────────────────────────────────────────────────

  Widget _buildImportTab(
    bool isDark,
    Color accent,
    Color borderColor, {
    required bool isNarrow,
  }) {
    return Column(
      children: [
        // Drop zone / image preview with optional crop overlay
        Expanded(
          child: DropTarget(
            onDragEntered: (_) => setState(() => _isDragOver = true),
            onDragExited: (_) => setState(() => _isDragOver = false),
            onDragDone: _onDropDone,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: double.infinity,
              decoration: BoxDecoration(
                color: _isDragOver
                    ? accent.withValues(alpha: 0.08)
                    : (isDark
                          ? const Color(0xFF0E1015)
                          : const Color(0xFFF0F2F5)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isDragOver ? accent : borderColor,
                  width: _isDragOver ? 2 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _decodedImage == null
                        ? _buildDropPlaceholder(isDark, accent)
                        : _buildImageWithCrop(isDark, accent, borderColor),
                    if (_isProcessing)
                      Container(
                        color: Colors.black.withValues(alpha: 0.6),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 18,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF14171F)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x44000000),
                                  blurRadius: 20,
                                  offset: Offset(0, 6),
                                ),
                              ],
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF282C35)
                                    : const Color(0xFFE2E4E8),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                const Text(
                                  'Removing background & tracing contours…',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Extracting vector shapes with sub-pixel precision',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Bottom controls row
        if (isNarrow && _decodedImage != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                icon: _isProcessing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: WorkbenchColors.canvasBackground,
                        ),
                      )
                    : const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: Text(
                  _isProcessing ? 'Removing Background…' : 'Remove BG  →',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: const Color(0xFF0B0C0F),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _isProcessing
                    ? null
                    : () {
                        setState(() => _activeTab = 1);
                        _runRemoveBg();
                      },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('Browse files…'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        side: BorderSide(color: borderColor),
                      ),
                      onPressed: _pickFromFileSystem,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: Icon(
                      _showCropOverlay
                          ? Icons.crop_free_rounded
                          : Icons.crop_rounded,
                      size: 16,
                    ),
                    label: Text(_showCropOverlay ? 'Reset Crop' : 'Crop'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      side: BorderSide(
                        color: _showCropOverlay
                            ? accent.withValues(alpha: 0.6)
                            : borderColor,
                      ),
                      foregroundColor: _showCropOverlay ? accent : null,
                    ),
                    onPressed: () {
                      setState(() {
                        if (_showCropOverlay) {
                          _cropRect = const Rect.fromLTWH(0, 0, 1, 1);
                        }
                        _showCropOverlay = !_showCropOverlay;
                        _removedBgImage = null;
                        _tracedPath = null;
                      });
                    },
                  ),
                ],
              ),
            ],
          )
        else
          Row(
            children: [
              // Browse button
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.folder_open_rounded, size: 16),
                  label: const Text('Browse files…'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    side: BorderSide(color: borderColor),
                  ),
                  onPressed: _pickFromFileSystem,
                ),
              ),
              if (_decodedImage != null) ...[
                const SizedBox(width: 10),
                // Crop toggle
                OutlinedButton.icon(
                  icon: Icon(
                    _showCropOverlay
                        ? Icons.crop_free_rounded
                        : Icons.crop_rounded,
                    size: 16,
                  ),
                  label: Text(_showCropOverlay ? 'Reset Crop' : 'Crop'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    side: BorderSide(
                      color: _showCropOverlay
                          ? accent.withValues(alpha: 0.6)
                          : borderColor,
                    ),
                    foregroundColor: _showCropOverlay ? accent : null,
                  ),
                  onPressed: () {
                    setState(() {
                      if (_showCropOverlay) {
                        _cropRect = const Rect.fromLTWH(0, 0, 1, 1);
                      }
                      _showCropOverlay = !_showCropOverlay;
                      _removedBgImage = null;
                      _tracedPath = null;
                    });
                  },
                ),
                const SizedBox(width: 10),
                // Advance to tab 2
                ElevatedButton.icon(
                  icon: _isProcessing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: WorkbenchColors.canvasBackground,
                          ),
                        )
                      : const Icon(Icons.auto_fix_high_rounded, size: 16),
                  label: Text(
                    _isProcessing ? 'Removing Background…' : 'Remove BG  →',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: const Color(0xFF0B0C0F),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _isProcessing
                      ? null
                      : () {
                          setState(() => _activeTab = 1);
                          _runRemoveBg();
                        },
                ),
              ],
            ],
          ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 10),
          _buildErrorBanner(),
        ],
        const SizedBox(height: 8),
        Text(
          'PNG · JPG · WEBP · BMP — works best on logos with solid backgrounds',
          style: TextStyle(
            fontSize: 10.5,
            color: Colors.grey.withValues(alpha: 0.6),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildErrorBanner({bool compact = false}) {
    if (_errorMessage == null) return const SizedBox.shrink();

    final isSvg = _validationResult?.isSvg == true;
    final isAvif = _validationResult?.isAvif == true;
    final isHeic = _validationResult?.isHeic == true;

    // Theme color based on error severity and format context
    final Color tintColor = isSvg
        ? const Color(0xFFB9FF66)
        : (isAvif || isHeic)
            ? const Color(0xFFF59E0B)
            : const Color(0xFFEF4444);

    final IconData iconData = isSvg
        ? Icons.polyline_rounded
        : (isAvif || isHeic)
            ? Icons.warning_amber_rounded
            : Icons.error_outline_rounded;

    final String title = isSvg
        ? 'Vector SVG Detected'
        : (isAvif
            ? 'AVIF Format Not Supported'
            : (isHeic
                ? 'HEIC Format Not Supported'
                : 'Image Decode Error'));

    final String message = _errorMessage!;
    final String? hint = _validationResult?.actionableHint;

    return Container(
      decoration: BoxDecoration(
        color: tintColor.withValues(alpha: isSvg ? 0.08 : 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: tintColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: compact ? 8 : 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(iconData, size: 18, color: tintColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: tintColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white70,
                        height: 1.3,
                      ),
                    ),
                    if (hint != null && !isSvg) ...[
                      const SizedBox(height: 4),
                      Text(
                        hint,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: tintColor.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: () => setState(() {
                  _errorMessage = null;
                  _validationResult = null;
                  _pendingSvgContent = null;
                  _pendingSvgName = null;
                }),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
          if (isSvg && _pendingSvgContent != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const SizedBox(width: 28),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFB9FF66),
                      foregroundColor: const Color(0xFF0F141C),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation(Color(0xFF0F141C)),
                            ),
                          )
                        : const Icon(Icons.download_done_rounded, size: 16),
                    label: Text(
                      _isProcessing
                          ? 'Importing…'
                          : 'Import "${_pendingSvgName ?? 'SVG'}" directly to Canvas',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: _isProcessing ? null : _importSvgDirectly,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDropPlaceholder(bool isDark, Color accent) {
    return InkWell(
      onTap: _pickFromFileSystem,
      borderRadius: BorderRadius.circular(15),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulseAnim,
              builder: (context, _) => Opacity(
                opacity: _pulseAnim.value,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: 0.1),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.4),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    Icons.upload_file_rounded,
                    size: 32,
                    color: accent.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Drop image here',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'or tap to browse files',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageWithCrop(bool isDark, Color accent, Color borderColor) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double cw = constraints.maxWidth;
        final double ch = constraints.maxHeight;

        if (!_showCropOverlay) {
          return Stack(
            children: [
              Positioned.fill(
                child: RawImage(image: _decodedImage, fit: BoxFit.contain),
              ),
              // image name badge
              if (_imageName != null)
                Positioned(
                  top: 10,
                  left: 10,
                  child: _badgeRow(accent, isDark, borderColor),
                ),
              // Replace button
              Positioned(
                top: 8,
                right: 8,
                child: _iconBtn(
                  Icons.swap_horiz_rounded,
                  _pickFromFileSystem,
                  isDark,
                  borderColor,
                ),
              ),
            ],
          );
        }

        // ── Crop overlay mode ─────────────────────────────────────────────
        final double imgW = _decodedImage!.width.toDouble();
        final double imgH = _decodedImage!.height.toDouble();
        final double scale = math.min(cw / imgW, ch / imgH);
        final double dispW = imgW * scale;
        final double dispH = imgH * scale;
        final double ox = (cw - dispW) / 2;
        final double oy = (ch - dispH) / 2;

        // Convert normalised crop rect → widget pixels
        final Rect cropPx = Rect.fromLTRB(
          ox + _cropRect.left * dispW,
          oy + _cropRect.top * dispH,
          ox + _cropRect.right * dispW,
          oy + _cropRect.bottom * dispH,
        );

        return _CropOverlay(
          imageW: imgW,
          imageH: imgH,
          containerW: cw,
          containerH: ch,
          cropPx: cropPx,
          accent: accent,
          image: _decodedImage!,
          onCropChanged: (newNorm) {
            setState(() {
              _cropRect = newNorm;
              _removedBgImage = null;
              _tracedPath = null;
            });
          },
        );
      },
    );
  }

  Widget _badgeRow(Color accent, bool isDark, Color borderColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1A1D24).withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_rounded, size: 12, color: accent),
          const SizedBox(width: 5),
          Text(
            _imageName!,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _iconBtn(
    IconData icon,
    VoidCallback onTap,
    bool isDark,
    Color borderColor,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1A1D24).withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor),
        ),
        child: Icon(icon, size: 15),
      ),
    );
  }

  // ── Tab 1: Remove BG & Trace ─────────────────────────────────────────────────

  Widget _buildRemoveBgTab(
    bool isDark,
    Color accent,
    Color borderColor, {
    required bool isNarrow,
  }) {
    if (_decodedImage == null) {
      return Center(
        child: Text(
          'Import an image first',
          style: TextStyle(color: Colors.grey.withValues(alpha: 0.5)),
        ),
      );
    }

    if (isNarrow) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPreviewHeader(isDark, accent, isNarrow: true),
            const SizedBox(height: 8),
            SizedBox(
              height: 270,
              width: double.infinity,
              child: _buildPreviewBox(isDark, accent, borderColor),
            ),
            const SizedBox(height: 16),
            _buildTuningControls(isDark, accent, borderColor),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Left: Vector / Code Preview ───────────────────────────────────
        Expanded(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPreviewHeader(isDark, accent, isNarrow: false),
              const SizedBox(height: 8),
              Expanded(child: _buildPreviewBox(isDark, accent, borderColor)),
            ],
          ),
        ),
        const SizedBox(width: 18),

        // ── Right: tuning controls ─────────────────────────────────────────
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: 6),
            child: _buildTuningControls(isDark, accent, borderColor),
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewHeader(
    bool isDark,
    Color accent, {
    required bool isNarrow,
  }) {
    final title = Text(
      _previewMode == 0
          ? 'Extracted Flutter Vector'
          : (_previewMode == 1
                ? 'Raster vs Vector Alignment'
                : 'Flutter CustomPainter Code'),
      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    final modeSwitcher = Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E222B) : const Color(0xFFE2E4E8),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildModeButton(0, '✨ Vector', isDark, accent),
          _buildModeButton(1, '🔲 Overlay', isDark, accent),
          _buildModeButton(2, '📄 Code', isDark, accent),
        ],
      ),
    );

    if (isNarrow) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [title, modeSwitcher],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: title),
        modeSwitcher,
      ],
    );
  }

  Widget _buildPreviewBox(bool isDark, Color accent, Color borderColor) {
    return Container(
      height: 330,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          children: [
            // Checkerboard background
            if (_previewMode != 2)
              Positioned.fill(
                child: CustomPaint(
                  painter: _CheckerboardPainter(
                    cellSize: 12,
                    colorA: isDark
                        ? const Color(0xFF1A1D24)
                        : const Color(0xFFD0D4DC),
                    colorB: isDark
                        ? const Color(0xFF0E1015)
                        : const Color(0xFFE8EBF0),
                  ),
                ),
              ),
            // Mode 1: Overlay shows raster image
            if (_previewMode == 1 && _removedBgImage != null)
              Positioned.fill(
                child: RawImage(image: _removedBgImage, fit: BoxFit.contain),
              ),
            // Mode 1: Vector outline over raster
            if (_previewMode == 1 &&
                _tracedPath != null &&
                _removedBgImage != null &&
                !_isProcessing)
              Positioned.fill(
                child: CustomPaint(
                  painter: _ContourOverlayOnImagePainter(
                    path: _tracedPath!,
                    imageSize: Size(
                      _removedBgImage!.width.toDouble(),
                      _removedBgImage!.height.toDouble(),
                    ),
                    outlineColor: accent,
                  ),
                ),
              ),
            // Mode 0: PURE VECTOR (Crisp Flutter CustomPainter render)
            if (_previewMode == 0 && _tracedPath != null && !_isProcessing)
              Positioned.fill(
                child: CustomPaint(
                  painter: _ContourPreviewPainter(
                    path: _tracedPath!,
                    fillColor: _vectorColor,
                    strokeColor: _vectorColor.computeLuminance() > 0.6
                        ? Colors.black26
                        : Colors.white24,
                    strokeWidth: 1.0,
                    fill: true,
                    layers: _tracedLayers,
                  ),
                ),
              ),
            // Mode 0: Vector tag
            if (_previewMode == 0 && _tracedPath != null && !_isProcessing)
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 11,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _tracedLayers.length > 1
                                ? '100% Vector • ${_tracedLayers.length} colors • $_contourCount contours'
                                : '100% Vector • $_contourCount contours • $_vertexCount vertices',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Mode 2: Live Flutter Code View
            if (_previewMode == 2)
              Positioned.fill(child: _buildCodeView(isDark, accent)),
            // Loading indicator
            if (_isProcessing)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.4),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: WorkbenchColors.accent,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _processingStage,
                          style: const TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Error message
            if (_errorMessage != null)
              Positioned(
                bottom: 10,
                left: 10,
                right: 10,
                child: _buildErrorBanner(compact: true),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTuningControls(bool isDark, Color accent, Color borderColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Vector Conversion',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Isolates shapes and converts raster pixels directly into Flutter CustomPainter paths.',
          style: TextStyle(
            fontSize: 10.5,
            color: Colors.grey.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 12),

        // Vector Fill Color
        const Text(
          'Vector Fill Color',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final Color col in [
              _dominantColor,
              const Color(0xFFEA3338),
              const Color(0xFFB9FF66),
              const Color(0xFF388E3C),
              const Color(0xFF1976D2),
              Colors.white,
              const Color(0xFF1E222B),
            ])
              GestureDetector(
                onTap: () => setState(() => _vectorColor = col),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: col,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _vectorColor == col ? accent : borderColor,
                      width: _vectorColor == col ? 2.5 : 1.0,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),

        _buildSlider(
          label: 'Tolerance',
          hint: 'Higher = removes more similar-colour pixels',
          value: _tolerance,
          min: 0.05,
          max: 0.70,
          displayValue: _tolerance.toStringAsFixed(2),
          accent: accent,
          onChanged: (val) {
            setState(() {
              _tolerance = val;
              _removedBgImage = null;
              _tracedPath = null;
            });
          },
          onChangeEnd: (_) => _runRemoveBg(),
        ),
        const SizedBox(height: 10),

        _buildSlider(
          label: 'Curve fit tolerance',
          hint:
              'Lower = tighter fit, more curve segments. 0.25 is a good default.',
          value: _simplification,
          min: 0.05,
          max: 2.0,
          displayValue: '${_simplification.toStringAsFixed(2)}px',
          accent: accent,
          onChanged: (val) {
            setState(() {
              _simplification = val;
              _tracedPath = null;
            });
          },
          onChangeEnd: (_) => _runRemoveBg(),
        ),
        const SizedBox(height: 6),

        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Cut out interior holes (letters, counters)',
            style: TextStyle(fontSize: 12),
          ),
          subtitle: Text(
            'Hollows out letters like A, D, O, P instead of filling them solid',
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey.withValues(alpha: 0.7),
            ),
          ),
          activeTrackColor: accent,
          value: _hollowInteriorHoles,
          onChanged: (val) {
            setState(() {
              _hollowInteriorHoles = val;
              _removedBgImage = null;
              _tracedPath = null;
            });
            _runRemoveBg();
          },
        ),
        const SizedBox(height: 4),

        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Invert (light logo on dark BG)',
            style: TextStyle(fontSize: 12),
          ),
          subtitle: Text(
            'Toggle if the tracer picks up the background instead of the logo',
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey.withValues(alpha: 0.7),
            ),
          ),
          activeTrackColor: accent,
          value: _invert,
          onChanged: (val) {
            setState(() {
              _invert = val;
              _removedBgImage = null;
              _tracedPath = null;
            });
            _runRemoveBg();
          },
        ),

        const SizedBox(height: 14),

        // Info card
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accent.withValues(alpha: 0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.tips_and_updates_rounded, size: 14, color: accent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Works best on logos with a solid background. If the result is imperfect, use the Crop tool in Tab 1 to trim padding, or switch to Lightbox + Pen tool for pixel-perfect tracing.',
                  style: TextStyle(fontSize: 10.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSlider({
    required String label,
    required String hint,
    required double value,
    required double min,
    required double max,
    required String displayValue,
    required Color accent,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 11.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              displayValue,
              style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          activeColor: accent,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
        Text(
          hint,
          style: TextStyle(
            fontSize: 9.5,
            color: Colors.grey.withValues(alpha: 0.55),
          ),
        ),
      ],
    );
  }

  Widget _buildModeButton(int mode, String label, bool isDark, Color accent) {
    final bool active = _previewMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _previewMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active
                ? const Color(0xFF0B0C0F)
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildCodeView(bool isDark, Color accent) {
    final String code = _generateCurrentPathCode();
    final Color borderColor = isDark
        ? const Color(0xFF282C35)
        : const Color(0xFFE2E4E8);

    return Container(
      color: isDark ? const Color(0xFF0D0E12) : const Color(0xFFF4F6F9),
      child: Column(
        children: [
          // Header toolbar with format chips and copy button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Class name input and Format switcher chips
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 150,
                        height: 28,
                        child: TextField(
                          controller: _vectorNameController,
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 5,
                            ),
                            prefixIcon: const Icon(
                              Icons.edit_note_rounded,
                              size: 14,
                            ),
                            hintText: 'Class Name',
                            hintStyle: TextStyle(
                              fontSize: 10,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF161B22)
                                : Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(color: accent, width: 1.2),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildCodeFormatChip(
                        label: 'Full Widget',
                        format: VectorExportFormat.fullWidget,
                        accent: accent,
                        isDark: isDark,
                      ),
                      const SizedBox(width: 4),
                      _buildCodeFormatChip(
                        label: 'CustomPainter',
                        format: VectorExportFormat.customPainter,
                        accent: accent,
                        isDark: isDark,
                      ),
                      const SizedBox(width: 4),
                      _buildCodeFormatChip(
                        label: 'Raw Paint',
                        format: VectorExportFormat.rawSnippet,
                        accent: accent,
                        isDark: isDark,
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 12),
                    label: const Text(
                      'Copy Code',
                      style: TextStyle(fontSize: 11),
                    ),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: code));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Flutter CustomPainter code copied to clipboard!',
                          ),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          // Format description bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            color: accent.withValues(alpha: 0.05),
            child: Text(
              _exportFormat == VectorExportFormat.fullWidget
                  ? 'Self-contained responsive widget with auto-scaling viewBox. Ready to save as a .dart file.'
                  : (_exportFormat == VectorExportFormat.customPainter
                        ? 'Standalone CustomPainter class with auto-scaling coordinate mapping.'
                        : 'Raw Path and Paint commands to embed inside any custom paint() method.'),
              style: TextStyle(
                fontSize: 9.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),

          // Code text area
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: CodePreviewViewport(
                code: code,
                isDark: isDark,
                fontSize: 11,
                language: 'dart',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeFormatChip({
    required String label,
    required VectorExportFormat format,
    required Color accent,
    required bool isDark,
  }) {
    final bool active = _exportFormat == format;
    return GestureDetector(
      onTap: () => setState(() => _exportFormat = format),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
        decoration: BoxDecoration(
          color: active ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: active ? accent : (isDark ? Colors.white12 : Colors.black12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active
                ? const Color(0xFF0B0C0F)
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  String _generateCurrentPathCode() {
    if (_tracedPath == null) return '// No vector path extracted yet';

    final String rawName = _vectorNameController.text.trim().isNotEmpty
        ? _vectorNameController.text.trim()
        : (_imageName ?? 'VectorLogo');

    final String cacheKey =
        '${rawName}_${_exportFormat.name}_${_tracedCommands.length}_${_tracedLayers.length}';
    if (_cachedVectorCode != null && _cachedCodeKey == cacheKey) {
      return _cachedVectorCode!;
    }

    final Rect bounds = PathCommands.bounds(_tracedCommands);

    final List<VectorLayerDescriptor> descriptors = [];
    if (_tracedLayers.length > 1) {
      for (int i = 0; i < _tracedLayers.length; i++) {
        final layer = _tracedLayers[i];
        descriptors.add(
          VectorLayerDescriptor(
            path: layer.path,
            commands: layer.commands,
            color: layer.color,
            name: 'Layer ${i + 1}',
          ),
        );
      }
    } else {
      descriptors.add(
        VectorLayerDescriptor(
          path: _tracedPath!,
          commands: _tracedCommands,
          color: _vectorColor,
          name: 'Vector Path',
        ),
      );
    }

    _cachedCodeKey = cacheKey;
    _cachedVectorCode = DartCodeGenerator.generateVectorWidget(
      rawName: rawName,
      viewBox: bounds,
      layers: descriptors,
      format: _exportFormat,
    );
    return _cachedVectorCode!;
  }

  // ── Action footer ─────────────────────────────────────────────────────────────

  Widget _buildActionFooter(Color accent, {required bool isNarrow}) {
    final lightboxBtn = OutlinedButton.icon(
      icon: const Icon(Icons.layers_outlined, size: 16),
      label: const Text(
        'Lightbox (Pen Tool)',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: _decodedImage == null ? null : _useAsLightboxBackdrop,
    );

    final refreshBtn = !_isProcessing
        ? IconButton(
            tooltip: 'Re-run removal',
            icon: const Icon(Icons.refresh_rounded, size: 18),
            onPressed: _runRemoveBg,
          )
        : const SizedBox.shrink();

    final insertBtn = ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: const Color(0xFF0B0C0F),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: _isProcessing
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: WorkbenchColors.canvasBackground,
              ),
            )
          : const Icon(Icons.auto_awesome_rounded, size: 16),
      label: Text(
        _isProcessing ? 'Processing…' : 'Insert Vector Path',
        style: const TextStyle(fontWeight: FontWeight.w700),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onPressed:
          (_tracedPath == null ||
              _isProcessing ||
              _tracedPath!.getBounds().isEmpty)
          ? null
          : _insertTracedPath,
    );

    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          insertBtn,
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: lightboxBtn),
              if (!_isProcessing) ...[const SizedBox(width: 8), refreshBtn],
            ],
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        lightboxBtn,
        Row(children: [refreshBtn, const SizedBox(width: 8), insertBtn]),
      ],
    );
  }
}

// ── Crop Overlay widget ──────────────────────────────────────────────────────

/// Shows the image with 8 draggable crop handles. Calls [onCropChanged] with
/// the new *normalised* (0…1) crop rect whenever a handle is dragged.
class _CropOverlay extends StatefulWidget {
  final double imageW;
  final double imageH;
  final double containerW;
  final double containerH;
  final Rect cropPx; // crop rect in widget-pixel coordinates
  final Color accent;
  final ui.Image image;
  final ValueChanged<Rect> onCropChanged;

  const _CropOverlay({
    required this.imageW,
    required this.imageH,
    required this.containerW,
    required this.containerH,
    required this.cropPx,
    required this.accent,
    required this.image,
    required this.onCropChanged,
  });

  @override
  State<_CropOverlay> createState() => _CropOverlayState();
}

class _CropOverlayState extends State<_CropOverlay> {
  late Rect _cropPx;

  @override
  void initState() {
    super.initState();
    _cropPx = widget.cropPx;
  }

  @override
  void didUpdateWidget(_CropOverlay old) {
    super.didUpdateWidget(old);
    if (old.cropPx != widget.cropPx) _cropPx = widget.cropPx;
  }

  Rect get _displayedImageRect {
    final double scale = math.min(
      widget.containerW / widget.imageW,
      widget.containerH / widget.imageH,
    );
    final double w = widget.imageW * scale;
    final double h = widget.imageH * scale;
    return Rect.fromLTWH(
      (widget.containerW - w) / 2,
      (widget.containerH - h) / 2,
      w,
      h,
    );
  }

  void _emitNormalised() {
    final Rect img = _displayedImageRect;
    final Rect norm = Rect.fromLTRB(
      ((_cropPx.left - img.left) / img.width).clamp(0.0, 1.0),
      ((_cropPx.top - img.top) / img.height).clamp(0.0, 1.0),
      ((_cropPx.right - img.left) / img.width).clamp(0.0, 1.0),
      ((_cropPx.bottom - img.top) / img.height).clamp(0.0, 1.0),
    );
    widget.onCropChanged(norm);
  }

  void _onHandleDrag(int handle, DragUpdateDetails d) {
    final Rect img = _displayedImageRect;
    final double minSize = 20.0;

    setState(() {
      double l = _cropPx.left;
      double t = _cropPx.top;
      double r = _cropPx.right;
      double b = _cropPx.bottom;

      switch (handle) {
        case 0: // TL
          l = (l + d.delta.dx).clamp(img.left, r - minSize);
          t = (t + d.delta.dy).clamp(img.top, b - minSize);
          break;
        case 1: // TC
          t = (t + d.delta.dy).clamp(img.top, b - minSize);
          break;
        case 2: // TR
          r = (r + d.delta.dx).clamp(l + minSize, img.right);
          t = (t + d.delta.dy).clamp(img.top, b - minSize);
          break;
        case 3: // ML
          l = (l + d.delta.dx).clamp(img.left, r - minSize);
          break;
        case 4: // MR
          r = (r + d.delta.dx).clamp(l + minSize, img.right);
          break;
        case 5: // BL
          l = (l + d.delta.dx).clamp(img.left, r - minSize);
          b = (b + d.delta.dy).clamp(t + minSize, img.bottom);
          break;
        case 6: // BC
          b = (b + d.delta.dy).clamp(t + minSize, img.bottom);
          break;
        case 7: // BR
          r = (r + d.delta.dx).clamp(l + minSize, img.right);
          b = (b + d.delta.dy).clamp(t + minSize, img.bottom);
          break;
      }

      _cropPx = Rect.fromLTRB(l, t, r, b);
    });
    _emitNormalised();
  }

  @override
  Widget build(BuildContext context) {
    final double cw = widget.containerW;
    final double ch = widget.containerH;
    final Rect c = _cropPx;
    const double hs = 10.0; // handle size

    final List<(int, Offset)> handles = [
      (0, c.topLeft),
      (1, Offset(c.center.dx, c.top)),
      (2, c.topRight),
      (3, Offset(c.left, c.center.dy)),
      (4, Offset(c.right, c.center.dy)),
      (5, c.bottomLeft),
      (6, Offset(c.center.dx, c.bottom)),
      (7, c.bottomRight),
    ];

    return Stack(
      children: [
        // Image underneath
        Positioned.fill(
          child: RawImage(image: widget.image, fit: BoxFit.contain),
        ),
        // Dark overlay outside crop rect (4 dark rects)
        Positioned(
          left: 0,
          top: 0,
          width: cw,
          height: c.top,
          child: _darkOverlay,
        ),
        Positioned(
          left: 0,
          top: c.bottom,
          width: cw,
          height: ch - c.bottom,
          child: _darkOverlay,
        ),
        Positioned(
          left: 0,
          top: c.top,
          width: c.left,
          height: c.height,
          child: _darkOverlay,
        ),
        Positioned(
          left: c.right,
          top: c.top,
          width: cw - c.right,
          height: c.height,
          child: _darkOverlay,
        ),
        // Crop border
        Positioned(
          left: c.left,
          top: c.top,
          width: c.width,
          height: c.height,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: widget.accent, width: 1.5),
            ),
          ),
        ),
        // Rule-of-thirds grid lines
        ...List.generate(
          2,
          (i) => [
            Positioned(
              left: c.left + c.width * (i + 1) / 3,
              top: c.top,
              width: 1,
              height: c.height,
              child: Container(color: widget.accent.withValues(alpha: 0.3)),
            ),
            Positioned(
              left: c.left,
              top: c.top + c.height * (i + 1) / 3,
              width: c.width,
              height: 1,
              child: Container(color: widget.accent.withValues(alpha: 0.3)),
            ),
          ],
        ).expand((l) => l),
        // Drag handles
        for (final (int handle, Offset pos) in handles)
          Positioned(
            left: pos.dx - hs / 2,
            top: pos.dy - hs / 2,
            width: hs,
            height: hs,
            child: GestureDetector(
              onPanUpdate: (d) => _onHandleDrag(handle, d),
              child: Container(
                decoration: BoxDecoration(
                  color: widget.accent,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: const [
                    BoxShadow(color: Colors.black45, blurRadius: 4),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget get _darkOverlay =>
      Container(color: Colors.black.withValues(alpha: 0.55));
}

// ── Painters ─────────────────────────────────────────────────────────────────

class _CheckerboardPainter extends CustomPainter {
  final double cellSize;
  final Color colorA;
  final Color colorB;

  const _CheckerboardPainter({
    required this.cellSize,
    required this.colorA,
    required this.colorB,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Paint pa = Paint()..color = colorA;
    final Paint pb = Paint()..color = colorB;
    final int cols = (size.width / cellSize).ceil();
    final int rows = (size.height / cellSize).ceil();

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final Rect cell = Rect.fromLTWH(
          c * cellSize,
          r * cellSize,
          cellSize,
          cellSize,
        );
        canvas.drawRect(cell, (r + c).isEven ? pa : pb);
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerboardPainter old) =>
      old.cellSize != cellSize || old.colorA != colorA || old.colorB != colorB;
}

class _ContourPreviewPainter extends CustomPainter {
  final Path path;
  final Color fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final bool fill;
  final List<TracedColorLayer> layers;

  const _ContourPreviewPainter({
    required this.path,
    required this.fillColor,
    this.strokeColor,
    this.strokeWidth = 1.5,
    this.fill = true,
    this.layers = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Rect bounds = path.getBounds();
    if (bounds.width <= 0 || bounds.height <= 0) return;

    final double padding = 20.0;
    final double availW = math.max(10.0, size.width - padding * 2);
    final double availH = math.max(10.0, size.height - padding * 2);
    final double scale = math.min(
      availW / bounds.width,
      availH / bounds.height,
    );

    canvas.save();
    canvas.translate(
      size.width / 2 - (bounds.width * scale) / 2,
      size.height / 2 - (bounds.height * scale) / 2,
    );
    canvas.scale(scale);
    canvas.translate(-bounds.left, -bounds.top);

    if (layers.length > 1) {
      for (final layer in layers) {
        if (fill) {
          canvas.drawPath(
            layer.path,
            Paint()
              ..color = layer.color
              ..style = PaintingStyle.fill,
          );
        }
        final Color layerStroke = layer.color.computeLuminance() > 0.6
            ? Colors.black26
            : Colors.white24;
        canvas.drawPath(
          layer.path,
          Paint()
            ..color = layerStroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0 / scale
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    } else {
      if (fill) {
        canvas.drawPath(
          path,
          Paint()
            ..color = fillColor
            ..style = PaintingStyle.fill,
        );
      }

      if (strokeColor != null) {
        canvas.drawPath(
          path,
          Paint()
            ..color = strokeColor!
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth / scale
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_ContourPreviewPainter old) =>
      old.path != path ||
      old.fillColor != fillColor ||
      old.strokeColor != strokeColor ||
      old.fill != fill;
}

class _ContourOverlayOnImagePainter extends CustomPainter {
  final Path path;
  final Size imageSize;
  final Color outlineColor;

  const _ContourOverlayOnImagePainter({
    required this.path,
    required this.imageSize,
    required this.outlineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (imageSize.width <= 0 || imageSize.height <= 0) return;

    final double scale = math.min(
      size.width / imageSize.width,
      size.height / imageSize.height,
    );
    final double dispW = imageSize.width * scale;
    final double dispH = imageSize.height * scale;
    final double ox = (size.width - dispW) / 2;
    final double oy = (size.height - dispH) / 2;

    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(scale);

    canvas.drawPath(
      path,
      Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 / scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_ContourOverlayOnImagePainter old) =>
      old.path != path ||
      old.imageSize != imageSize ||
      old.outlineColor != outlineColor;
}
