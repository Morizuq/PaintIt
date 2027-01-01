import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/canvas_svg_picker.dart';
import 'package:paintit/features/canvas_engine/application/preset_shapes.dart';
import 'package:paintit/features/canvas_engine/application/svg_path_parser.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/group_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_subpath_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/shared/design_system/widgets/universal_color_picker.dart';
import 'package:paintit/shared/design_system/tokens/app_workbench.dart';

/// Modal dialog allowing users to import complex vector shapes via presets or raw SVG path data.
class ImportShapeDialog extends ConsumerStatefulWidget {
  final CanvasSvgPicker? svgPicker;

  const ImportShapeDialog({super.key, this.svgPicker});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (context) => const ImportShapeDialog(),
    );
  }

  @override
  ConsumerState<ImportShapeDialog> createState() => _ImportShapeDialogState();
}

class _ImportShapeDialogState extends ConsumerState<ImportShapeDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _svgTextController = TextEditingController();
  String? _uploadedSvgFileName;

  int _selectedPresetIndex = 0;
  Path? _currentPreviewPath;
  Color _selectedColor = const Color(0xFFB9FF66);
  PaintingStyle _paintingStyle = PaintingStyle.fill;
  final double _strokeWidth = 3.0;

  bool _isImporting = false;
  bool _isPickingSvg = false;
  bool _isParsingPreview = false;
  String? _errorMessage;
  Timer? _debounceTimer;

  late final CanvasSvgPicker _svgPicker;

  Future<void> _pickSvgFile() async {
    if (_isPickingSvg || _isImporting) return;
    setState(() {
      _isPickingSvg = true;
      _errorMessage = null;
    });

    try {
      final result = await _svgPicker.pickSvgFile();
      if (result != null) {
        if (!mounted) return;
        setState(() {
          _tabController.index = 1;
          _svgTextController.text = result.content;
          _uploadedSvgFileName = result.fileName;
        });
        _updatePreview();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not load SVG file: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPickingSvg = false;
          _isParsingPreview = false;
        });
      }
    }
  }

  static const List<Color> _palette = [
    Color(0xFFB9FF66), // Electric Lime
    Color(0xFF00F0FF), // Cyber Cyan
    Color(0xFFBD00FF), // Neon Purple
    Color(0xFFFF007A), // Hot Pink
    Color(0xFFFF9900), // Amber Orange
    Color(0xFFFFFFFF), // Crisp White
  ];

  @override
  void initState() {
    super.initState();
    _svgPicker = widget.svgPicker ?? const CanvasSvgPicker();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        _updatePreview();
      }
    });

    // Default to the first preset
    _updatePreview();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _tabController.dispose();
    _svgTextController.dispose();
    super.dispose();
  }

  void _onSvgTextChanged(String text) {
    _debounceTimer?.cancel();
    setState(() {
      _isParsingPreview = true;
      _errorMessage = null;
    });
    _debounceTimer = Timer(const Duration(milliseconds: 250), () {
      _updatePreview();
    });
  }

  void _updatePreview() {
    if (_tabController.index == 0) {
      if (mounted) {
        setState(() {
          _currentPreviewPath =
              PresetShapeLibrary.all[_selectedPresetIndex].pathBuilder();
          _isParsingPreview = false;
        });
      }
      return;
    }

    final text = _svgTextController.text.trim();
    if (text.isEmpty) {
      if (mounted) {
        setState(() {
          _currentPreviewPath = null;
          _isParsingPreview = false;
        });
      }
      return;
    }

    try {
      final parsed = SvgPathParser.parse(text);
      final bounds = parsed.getBounds();
      final isEmptyGeometry = bounds.width <= 0 && bounds.height <= 0;
      if (mounted) {
        setState(() {
          _currentPreviewPath = isEmptyGeometry ? null : parsed;
          _isParsingPreview = false;
          if (isEmptyGeometry) {
            _errorMessage = 'No valid vector geometry found in input.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _currentPreviewPath = null;
          _isParsingPreview = false;
          _errorMessage = 'Invalid SVG geometry: $e';
        });
      }
    }
  }

  Future<void> _importToCanvas() async {
    if (_currentPreviewPath == null || _isImporting) return;

    setState(() {
      _isImporting = true;
      _errorMessage = null;
    });

    // Critical: Yield at least one full Flutter rendering frame (32ms)
    // so the button progress spinner and dark overlay paint immediately.
    await Future<void>.delayed(const Duration(milliseconds: 32));

    try {
      final controller = ref.read(canvasControllerProvider.notifier);
      final scene = ref.read(canvasControllerProvider).scene;

      // Center in world coordinates based on current viewport
      final double zoom = scene.viewport.zoomScale;
      final Offset worldCenter = Offset(
        -scene.viewport.position.dx / zoom + 400.0 / zoom,
        -scene.viewport.position.dy / zoom + 300.0 / zoom,
      );

      final List<PathObject> rawParts = [];

      if (_tabController.index == 1) {
        final text = _svgTextController.text.trim();
        final discretePaths = SvgPathParser.extractDiscretePathData(text);

        for (int i = 0; i < discretePaths.length; i++) {
          final parsed = SvgPathParser.parseWithCommands(discretePaths[i]);
          final bounds = parsed.path.getBounds();
          if (bounds.width <= 0 && bounds.height <= 0) continue;

          final temp = PathObject(
            id: 'temp_$i',
            position: parsed.path.getBounds().topLeft,
            path: parsed.path,
            commands: parsed.commands.isNotEmpty ? parsed.commands : null,
            paintConfig: PaintConfig(
              color: _selectedColor,
              paintingStyle: _paintingStyle,
              strokeWidth: _strokeWidth,
            ),
          );
          final separated = PathSubpathEngine.separateSubpaths(temp);
          rawParts.addAll(separated);

          // Yield execution between batches so the UI remains fluid
          if (discretePaths.length > 4 && i % 4 == 0) {
            await Future<void>.delayed(Duration.zero);
          }
        }
      } else {
        final temp = PathObject(
          id: 'temp_preset',
          position: _currentPreviewPath!.getBounds().topLeft,
          path: _currentPreviewPath!,
          paintConfig: PaintConfig(
            color: _selectedColor,
            paintingStyle: _paintingStyle,
            strokeWidth: _strokeWidth,
          ),
        );
        final separated = PathSubpathEngine.separateSubpaths(temp);
        rawParts.addAll(separated);
      }

      if (rawParts.isEmpty) {
        if (mounted) {
          setState(() {
            _isImporting = false;
            _errorMessage = 'No valid vector geometry found to import.';
          });
        }
        return;
      }

      // Calculate unified collective bounding box across all parts
      Rect? collectiveBounds;
      for (final p in rawParts) {
        collectiveBounds = collectiveBounds == null
            ? p.bounds
            : collectiveBounds.expandToInclude(p.bounds);
      }
      if (collectiveBounds == null ||
          collectiveBounds.width <= 0 ||
          collectiveBounds.height <= 0) {
        if (mounted) {
          setState(() {
            _isImporting = false;
            _errorMessage = 'Imported shape has zero bounding area.';
          });
        }
        return;
      }

      final Rect nonNullBounds = collectiveBounds;
      const Size targetSize = Size(160, 160);
      final double scaleX = targetSize.width / nonNullBounds.width;
      final double scaleY = targetSize.height / nonNullBounds.height;
      final double scale = math.min(scaleX, scaleY);
      final double tx = worldCenter.dx - (nonNullBounds.width * scale) / 2.0;
      final double ty = worldCenter.dy - (nonNullBounds.height * scale) / 2.0;

      Offset mapPt(Offset o) => Offset(
        (o.dx - nonNullBounds.left) * scale + tx,
        (o.dy - nonNullBounds.top) * scale + ty,
      );

      final Matrix4 matrix = Matrix4.translationValues(tx, ty, 0.0)
        ..multiply(Matrix4.diagonal3Values(scale, scale, 1.0))
        ..multiply(Matrix4.translationValues(-nonNullBounds.left, -nonNullBounds.top, 0.0));

      final int timestamp = DateTime.now().millisecondsSinceEpoch % 10000;
      final List<PathObject> finalParts = [];

      for (int i = 0; i < rawParts.length; i++) {
        final part = rawParts[i];
        final transformedPath = part.path.transform(matrix.storage);
        final transformedCmds =
            part.commands?.map((c) => c.mapPoints(mapPt)).toList();
        final String partId = rawParts.length == 1
            ? 'shape_$timestamp'
            : 'shape_${timestamp}_part_${i + 1}';

        finalParts.add(
          PathObject(
            id: partId,
            position: transformedPath.getBounds().topLeft,
            path: transformedPath,
            commands: transformedCmds,
            paintConfig: PaintConfig(
              color: _selectedColor,
              paintingStyle: _paintingStyle,
              strokeWidth: _strokeWidth,
            ),
          ),
        );
      }

      final String baseGroupName = _uploadedSvgFileName != null
          ? _uploadedSvgFileName!.replaceAll('.svg', '')
          : 'Imported Shape';

      if (finalParts.length > 1) {
        controller.executeCommand(AddObjectsCommand(addedObjects: finalParts));

        final int nowMicros = DateTime.now().microsecondsSinceEpoch;
        final String mainGroupId = 'group_$nowMicros';

        // Robust dual vertical cluster detection (e.g. Emblem on top, Wordmark text on bottom)
        final sortedByCenterY = List<PathObject>.from(finalParts)
          ..sort((a, b) => a.bounds.center.dy.compareTo(b.bounds.center.dy));

        int bestSplit = -1;
        double maxCentroidGap = 0.0;
        for (int i = 0; i < sortedByCenterY.length - 1; i++) {
          final double gap = sortedByCenterY[i + 1].bounds.center.dy -
              sortedByCenterY[i].bounds.center.dy;
          if (gap > maxCentroidGap) {
            maxCentroidGap = gap;
            bestSplit = i + 1;
          }
        }

        final bool hasDistinctVerticalClusters = bestSplit > 0 &&
            bestSplit < sortedByCenterY.length &&
            maxCentroidGap >= math.max(8.0, nonNullBounds.height * 0.10);

        if (hasDistinctVerticalClusters) {
          final topParts = sortedByCenterY.take(bestSplit).toList();
          final bottomParts = sortedByCenterY.skip(bestSplit).toList();
          final String iconSubgroupId = 'group_${nowMicros}_emblem';
          final String textSubgroupId = 'group_${nowMicros}_wordmark';
          final Set<String> topMemberIds = {for (final p in topParts) p.id};
          final Set<String> bottomMemberIds = {for (final p in bottomParts) p.id};

          // Create Emblem subgroup
          controller.executeCommand(
            GroupObjectsCommand(
              groupId: iconSubgroupId,
              memberIds: topMemberIds,
            ),
          );
          controller.renameGroup(iconSubgroupId, 'Emblem');

          // Create Wordmark subgroup
          controller.executeCommand(
            GroupObjectsCommand(
              groupId: textSubgroupId,
              memberIds: bottomMemberIds,
            ),
          );
          controller.renameGroup(textSubgroupId, 'Wordmark');

          // Create Parent Group wrapping both subgroups
          controller.executeCommand(
            GroupObjectsCommand(
              groupId: mainGroupId,
              memberIds: {iconSubgroupId, textSubgroupId},
            ),
          );
          controller.renameGroup(mainGroupId, baseGroupName);
        } else {
          final Set<String> memberIds = {for (final p in finalParts) p.id};
          controller.executeCommand(
            GroupObjectsCommand(groupId: mainGroupId, memberIds: memberIds),
          );
          controller.renameGroup(mainGroupId, baseGroupName);
        }

        controller.setSelectedIds({for (final p in finalParts) p.id});
      } else {
        controller.executeCommand(AddObjectCommand(object: finalParts.first));
        controller.setSelectedIds({finalParts.first.id});
      }

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isImporting = false;
          _errorMessage = 'Failed to import vector shape: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgColor =
        isDark ? const Color(0xFF13161C) : const Color(0xFFF9FAFC);
    final Color borderColor =
        isDark ? const Color(0xFF282C35) : const Color(0xFFE2E4E8);
    final bool isNarrow = screenSize.width < 580;
    final double dialogWidth = math.min(screenSize.width - 24, 660);
    final double dialogHeight =
        math.min(screenSize.height - 48, isNarrow ? 600 : 520);

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 40,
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
        padding: EdgeInsets.all(isNarrow ? 16 : 20),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 22,
                          ),
                          SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'Import Vector Shape',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (isNarrow) ...[
                  // Live Shape Preview & Paint Options (Compact Card on Mobile)
                  _buildPreviewAndOptions(isDark, borderColor, isCompact: true),
                  const SizedBox(height: 12),

                  // Tabs
                  TabBar(
                    controller: _tabController,
                    dividerColor: Colors.transparent,
                    dividerHeight: 0,
                    indicatorColor: Theme.of(context).colorScheme.onSurface,
                    labelColor: Theme.of(context).colorScheme.onSurface,
                    unselectedLabelColor: Colors.grey,
                    tabs: const [
                      Tab(
                        icon: Icon(Icons.category_rounded, size: 16),
                        text: 'Preset Library',
                      ),
                      Tab(
                        icon: Icon(Icons.file_upload_outlined, size: 16),
                        text: 'Custom SVG / Path',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Tab View Body (Takes remaining space and scrolls smoothly)
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildPresetGrid(isDark, borderColor),
                        _buildSvgInput(isDark, borderColor),
                      ],
                    ),
                  ),
                ] else ...[
                  // Tabs (Desktop)
                  TabBar(
                    controller: _tabController,
                    dividerColor: Colors.transparent,
                    dividerHeight: 0,
                    indicatorColor: Theme.of(context).colorScheme.onSurface,
                    labelColor: Theme.of(context).colorScheme.onSurface,
                    unselectedLabelColor: Colors.grey,
                    tabs: const [
                      Tab(
                        icon: Icon(Icons.category_rounded, size: 16),
                        text: 'Preset Library',
                      ),
                      Tab(
                        icon: Icon(Icons.file_upload_outlined, size: 16),
                        text: 'Custom SVG / Path',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Tab View Body & Preview (Side-by-side desktop)
                  Expanded(
                    child: Row(
                      children: [
                        // Left: Selection / Input area
                        Expanded(
                          flex: 6,
                          child: TabBarView(
                            controller: _tabController,
                            children: [
                              _buildPresetGrid(isDark, borderColor),
                              _buildSvgInput(isDark, borderColor),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),

                        // Right: Live Shape Preview & Paint Options
                        Expanded(
                          flex: 5,
                          child: _buildPreviewAndOptions(
                            isDark,
                            borderColor,
                            isCompact: false,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFFFCA5A5),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => setState(() => _errorMessage = null),
                          borderRadius: BorderRadius.circular(10),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white54,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // Footer Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFB9FF66),
                          foregroundColor: const Color(0xFF0B0C0F),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: _isImporting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(WorkbenchColors.canvasBackground),
                                ),
                              )
                            : const Icon(Icons.add_rounded, size: 18),
                        label: Text(
                          _isImporting ? 'Importing Shape…' : 'Insert into Canvas',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onPressed: (_currentPreviewPath == null || _isImporting)
                            ? null
                            : _importToCanvas,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (_isImporting)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 38,
                          height: 38,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            valueColor: AlwaysStoppedAnimation(WorkbenchColors.accent),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Importing Vector Shape…',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Structuring subpaths and layer groups',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.7),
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
    );
  }

  Widget _buildPresetGrid(bool isDark, Color borderColor) {
    return ListView.separated(
      itemCount: PresetShapeLibrary.all.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final preset = PresetShapeLibrary.all[index];
        final isSelected = _selectedPresetIndex == index;

        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            setState(() {
              _selectedPresetIndex = index;
              _updatePreview();
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? WorkbenchColors.selectedNeutral
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: borderColor,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  preset.icon,
                  size: 22,
                  color: isSelected
                      ? (isDark ? Colors.white : Colors.black87)
                      : Colors.grey,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preset.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      Text(
                        preset.description,
                        style:
                            const TextStyle(fontSize: 10.5, color: Colors.grey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSvgInput(bool isDark, Color borderColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'SVG Code / Path:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: (_isPickingSvg || _isImporting) ? null : _pickSvgFile,
              icon: _isPickingSvg
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        valueColor: AlwaysStoppedAnimation(WorkbenchColors.accent),
                      ),
                    )
                  : const Icon(Icons.file_upload_outlined, size: 14),
              label: Text(
                _isPickingSvg
                    ? 'Reading file…'
                    : (_uploadedSvgFileName != null ? 'Re-upload' : 'Upload SVG'),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB9FF66),
                side: const BorderSide(color: Color(0xFFB9FF66), width: 1),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ],
        ),
        if (_uploadedSvgFileName != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, size: 13, color: Color(0xFFB9FF66)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Imported: $_uploadedSvgFileName',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFFB9FF66),
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 6),
        Expanded(
          child: TextField(
            controller: _svgTextController,
            maxLines: null,
            expands: true,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            decoration: InputDecoration(
              hintText: 'Paste SVG code or click "Upload SVG" above\ne.g. <svg>...</svg> or M 10 80 Q 52.5 10, 95 80 T 180 80 Z',
              filled: true,
              fillColor: isDark ? const Color(0xFF0C0E12) : Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: borderColor),
              ),
            ),
            onChanged: _onSvgTextChanged,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            ActionChip(
              label: const Text('Sample Wave', style: TextStyle(fontSize: 10)),
              onPressed: () {
                _svgTextController.text =
                    'M 10 80 Q 52.5 10, 95 80 T 180 80 T 265 80';
                _paintingStyle = PaintingStyle.stroke;
                _updatePreview();
              },
            ),
            ActionChip(
              label: const Text('Sample Heart', style: TextStyle(fontSize: 10)),
              onPressed: () {
                _svgTextController.text =
                    'M 10 32 A 20 20 0 0 1 50 32 A 20 20 0 0 1 90 32 Q 90 65 50 95 Q 10 65 10 32 Z';
                _paintingStyle = PaintingStyle.fill;
                _updatePreview();
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPreviewAndOptions(
    bool isDark,
    Color borderColor, {
    required bool isCompact,
  }) {
    if (isCompact) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF090A0D) : const Color(0xFFF1F3F6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            // Compact Square Preview
            SizedBox(
              width: 88,
              height: 88,
              child: ClipRect(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _ShapePreviewPainter(
                          path: _currentPreviewPath,
                          color: _selectedColor,
                          style: _paintingStyle,
                          strokeWidth: _strokeWidth,
                        ),
                      ),
                    ),
                    if (_isParsingPreview)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.35),
                          child: const Center(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                valueColor:
                                    AlwaysStoppedAnimation(WorkbenchColors.accent),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Style & Color Controls
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<PaintingStyle>(
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: PaintingStyle.fill,
                        label: Text('Fill', style: TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment(
                        value: PaintingStyle.stroke,
                        label: Text('Stroke', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                    selected: {_paintingStyle},
                    onSelectionChanged: (val) {
                      setState(() => _paintingStyle = val.first);
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final color in _palette)
                        GestureDetector(
                          onTap: () => setState(() => _selectedColor = color),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _selectedColor == color
                                    ? (isDark ? Colors.white : Colors.black87)
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      Tooltip(
                        message: 'Custom RGB / Color Picker',
                        child: GestureDetector(
                          onTap: () {
                            UniversalColorPicker.show(
                              context,
                              initialColor: _selectedColor,
                              onColorChanged: (newColor) {
                                setState(() => _selectedColor = newColor);
                              },
                            );
                          },
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: SweepGradient(
                                colors: [
                                  Colors.red,
                                  Colors.amber,
                                  Colors.green,
                                  Colors.cyan,
                                  Colors.blue,
                                  Colors.purple,
                                  Colors.red,
                                ],
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.tune_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live Preview Box
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF090A0D) : const Color(0xFFF1F3F6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: ClipRect(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _ShapePreviewPainter(
                        path: _currentPreviewPath,
                        color: _selectedColor,
                        style: _paintingStyle,
                        strokeWidth: _strokeWidth,
                      ),
                    ),
                  ),
                  if (_isParsingPreview)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.35),
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor:
                                      AlwaysStoppedAnimation(WorkbenchColors.accent),
                                ),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Rendering preview…',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Colors.white70,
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
        const SizedBox(height: 12),

        // Style selector (Fill / Stroke)
        Row(
          children: [
            Expanded(
              child: SegmentedButton<PaintingStyle>(
                segments: const [
                  ButtonSegment(
                    value: PaintingStyle.fill,
                    label: Text('Fill', style: TextStyle(fontSize: 11)),
                  ),
                  ButtonSegment(
                    value: PaintingStyle.stroke,
                    label: Text('Stroke', style: TextStyle(fontSize: 11)),
                  ),
                ],
                selected: {_paintingStyle},
                onSelectionChanged: (val) {
                  setState(() => _paintingStyle = val.first);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Color Swatches with Wrap (Prevents 27px overflow)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final color in _palette)
              GestureDetector(
                onTap: () => setState(() => _selectedColor = color),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _selectedColor == color
                          ? (isDark ? Colors.white : Colors.black87)
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
              ),
            Tooltip(
              message: 'Custom RGB / Color Picker',
              child: GestureDetector(
                onTap: () {
                  UniversalColorPicker.show(
                    context,
                    initialColor: _selectedColor,
                    onColorChanged: (newColor) {
                      setState(() => _selectedColor = newColor);
                    },
                  );
                },
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        Colors.red,
                        Colors.amber,
                        Colors.green,
                        Colors.cyan,
                        Colors.blue,
                        Colors.purple,
                        Colors.red,
                      ],
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.tune_rounded,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ShapePreviewPainter extends CustomPainter {
  final Path? path;
  final Color color;
  final PaintingStyle style;
  final double strokeWidth;

  const _ShapePreviewPainter({
    required this.path,
    required this.color,
    required this.style,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (path == null) {
      final textPainter = TextPainter(
        text: const TextSpan(
          text: 'No valid path data',
          style: TextStyle(color: Colors.grey, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(
        canvas,
        Offset(
          (size.width - textPainter.width) / 2,
          (size.height - textPainter.height) / 2,
        ),
      );
      return;
    }

    // Normalize path to fit within preview box
    final Path normalized = SvgPathParser.normalizePath(
      path!,
      targetSize: Size(size.width * 0.7, size.height * 0.7),
      targetCenter: Offset(size.width / 2, size.height / 2),
    );

    final Paint paint = Paint()
      ..color = color
      ..style = style
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(normalized, paint);
  }

  @override
  bool shouldRepaint(_ShapePreviewPainter oldDelegate) {
    return oldDelegate.path != path ||
        oldDelegate.color != color ||
        oldDelegate.style != style ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
