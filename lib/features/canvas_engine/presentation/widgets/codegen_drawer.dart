import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/canvas_file_saver.dart';
import 'package:paintit/features/canvas_engine/application/dart_code_generator.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/export_tabs/png_export_view.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/export_tabs/svg_export_view.dart';
import 'package:paintit/features/canvas_engine/presentation/widgets/code_preview_viewport.dart';

/// Target export categories supported in the PaintIt Studio.
enum ExportTargetCategory { flutterCode, svgVector, pngRaster }

/// Modal sheet presenting generated Flutter CustomPainter code, SVG vector, or raster PNG.
class CodegenModal extends ConsumerStatefulWidget {
  const CodegenModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const CodegenModal(),
    );
  }

  @override
  ConsumerState<CodegenModal> createState() => _CodegenModalState();
}

class _CodegenModalState extends ConsumerState<CodegenModal> {
  bool _copied = false;
  bool _dartDownloadSuccess = false;
  double _fontSize = 12.5;

  ExportTargetCategory _activeCategory = ExportTargetCategory.flutterCode;
  late final TextEditingController _classNameController;
  VectorExportFormat _exportFormat = VectorExportFormat.fullWidget;
  String _selectedScope = 'all'; // 'all', 'selected', 'custom', or object ID
  Set<String> _customLayerIds = {};
  bool _layerTrayExpanded = false;
  bool _userEditedName = false;

  @override
  void initState() {
    super.initState();
    final scene = ref.read(canvasControllerProvider).scene;
    String defaultName = 'PaintItSceneWidget';

    if (scene.selectedIds.isNotEmpty) {
      // Check if current selection matches a group
      String? matchedGroupId;
      for (final entry in scene.groups.entries) {
        if (entry.value.length == scene.selectedIds.length &&
            entry.value.containsAll(scene.selectedIds)) {
          matchedGroupId = entry.key;
          break;
        }
      }

      if (matchedGroupId != null) {
        _selectedScope = 'group:$matchedGroupId';
        _customLayerIds = Set<String>.from(scene.resolveLeafObjectIds(matchedGroupId));
        final groupName = scene.getGroupName(matchedGroupId);
        final clean = DartCodeGenerator.sanitizeClassName(groupName);
        defaultName = clean.endsWith('Widget') ? clean : '${clean}Widget';
      } else {
        _selectedScope = 'selected';
        _customLayerIds = Set<String>.from(scene.selectedIds);
        final firstObj = scene.selectedObject;
        if (firstObj != null) {
          defaultName = DartCodeGenerator.sanitizeClassName(firstObj.id);
        }
      }
    } else {
      _selectedScope = 'all';
      _customLayerIds = scene.objects.map((o) => o.id).toSet();
      defaultName = 'PaintItSceneWidget';
    }

    _classNameController = TextEditingController(text: defaultName);
  }

  @override
  void dispose() {
    _classNameController.dispose();
    super.dispose();
  }

  String _toSnakeCase(String text) {
    if (text.isEmpty) return 'custom_painter';
    return text
        .replaceAllMapped(
          RegExp(r'([A-Z])'),
          (match) => '_${match.group(1)!.toLowerCase()}',
        )
        .replaceFirst(RegExp(r'^_'), '')
        .replaceAll(RegExp(r'_+'), '_');
  }

  List<CanvasObject> _resolveTargetObjects(
    CanvasScene scene,
    List<CanvasObject> allObjects,
    Set<String> selectedIds,
  ) {
    if (_selectedScope == 'custom') {
      final custom = allObjects
          .where((o) => _customLayerIds.contains(o.id))
          .toList();
      return custom;
    } else if (_selectedScope == 'all') {
      return allObjects;
    } else if (_selectedScope == 'selected') {
      final selected = allObjects
          .where((o) => selectedIds.contains(o.id))
          .toList();
      return selected.isNotEmpty ? selected : allObjects;
    } else if (_selectedScope.startsWith('group:')) {
      final groupId = _selectedScope.substring(6);
      final memberIds = scene.resolveLeafObjectIds(groupId);
      final groupObjects = allObjects
          .where((o) => memberIds.contains(o.id))
          .toList();
      return groupObjects.isNotEmpty ? groupObjects : allObjects;
    } else {
      final match = allObjects.where((o) => o.id == _selectedScope).toList();
      return match.isNotEmpty ? match : allObjects;
    }
  }

  String _validateScopeValue(
    CanvasScene scene,
    List<CanvasObject> allObjects,
    Set<String> selectedIds,
  ) {
    if (_selectedScope == 'all') return 'all';
    if (_selectedScope == 'selected') {
      return selectedIds.isNotEmpty ? 'selected' : 'all';
    }
    if (_selectedScope.startsWith('group:')) {
      final groupId = _selectedScope.substring(6);
      if (scene.groups.containsKey(groupId)) return _selectedScope;
      return 'all';
    }
    if (_selectedScope == 'custom') return 'custom';
    final exists = allObjects.any((o) => o.id == _selectedScope);
    return exists ? _selectedScope : 'all';
  }

  Widget _buildCategoryTab({
    required ExportTargetCategory category,
    required String label,
    required String extension,
    required IconData icon,
    required Color accent,
    required bool isDark,
    required Color borderColor,
    required Color editorBg,
  }) {
    final bool active = _activeCategory == category;
    return GestureDetector(
      onTap: () => setState(() => _activeCategory = category),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        margin: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(
          color: active ? editorBg : Colors.transparent,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          border: Border.all(color: active ? borderColor : Colors.transparent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active
                  ? accent
                  : (isDark ? Colors.white60 : Colors.black54),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active
                    ? (isDark
                          ? const Color(0xFFC9D1D9)
                          : const Color(0xFF24292F))
                    : (isDark ? Colors.white54 : Colors.black45),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              extension,
              style: TextStyle(
                fontSize: 10,
                fontFamily: 'monospace',
                color: active
                    ? accent
                    : (isDark ? Colors.white38 : Colors.black38),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormatChip(
    String label,
    VectorExportFormat format,
    Color accent,
    bool isDark,
  ) {
    final bool active = _exportFormat == format;
    return GestureDetector(
      onTap: () => setState(() => _exportFormat = format),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? accent : (isDark ? Colors.white12 : Colors.black12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active
                ? const Color(0xFF0B0C0F)
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scene = ref.watch(canvasControllerProvider.select((s) => s.scene));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final targetObjects = _resolveTargetObjects(
      scene,
      scene.objects,
      scene.selectedIds,
    );
    final rawName = _classNameController.text.trim();
    final className = rawName.isNotEmpty
        ? DartCodeGenerator.sanitizeClassName(rawName)
        : (targetObjects.length == 1
              ? DartCodeGenerator.sanitizeClassName(targetObjects.first.id)
              : 'PaintItSceneWidget');

    final dartCode = DartCodeGenerator.generateFullWidget(
      scene,
      customClassName: className,
      targetObjects: targetObjects,
      format: _exportFormat,
    );

    dartCode.split('\n');
    final tabFileName = '${_toSnakeCase(className)}.dart';

    final Color editorBg = isDark
        ? const Color(0xFF0D1117)
        : const Color(0xFFF6F8FA);
    final Color gutterBg = isDark
        ? const Color(0xFF161B22)
        : const Color(0xFFEAEEF2);
    final Color borderColor = isDark
        ? const Color(0xFF30363D)
        : const Color(0xFFD0D7DE);
    final Color lineNumberColor = isDark
        ? const Color(0xFF484F58)
        : const Color(0xFF8C959F);
    final Color accent = const Color(0xFFB9FF66);

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161B22) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 24,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Window Titlebar / Actions
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Category Tabs: Flutter, SVG, PNG
                  _buildCategoryTab(
                    category: ExportTargetCategory.flutterCode,
                    label: 'Flutter Code',
                    extension: '.dart',
                    icon: Icons.flutter_dash,
                    accent: accent,
                    isDark: isDark,
                    borderColor: borderColor,
                    editorBg: editorBg,
                  ),
                  _buildCategoryTab(
                    category: ExportTargetCategory.svgVector,
                    label: 'Vector SVG',
                    extension: '.svg',
                    icon: Icons.polyline_rounded,
                    accent: accent,
                    isDark: isDark,
                    borderColor: borderColor,
                    editorBg: editorBg,
                  ),
                  _buildCategoryTab(
                    category: ExportTargetCategory.pngRaster,
                    label: 'Raster PNG',
                    extension: '.png',
                    icon: Icons.image_rounded,
                    accent: accent,
                    isDark: isDark,
                    borderColor: borderColor,
                    editorBg: editorBg,
                  ),
                  const SizedBox(width: 12),

                  if (_activeCategory == ExportTargetCategory.flutterCode) ...[
                    // Font size adjustments
                    IconButton(
                      tooltip: 'Decrease font size',
                      icon: const Icon(Icons.remove_rounded, size: 16),
                      onPressed: () {
                        if (_fontSize > 10.0) {
                          setState(() => _fontSize -= 1.0);
                        }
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
                        if (_fontSize < 20.0) {
                          setState(() => _fontSize += 1.0);
                        }
                      },
                    ),
                    const SizedBox(width: 8),

                    // Copy button
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? Colors.white : Colors.black87,
                        side: BorderSide(color: borderColor),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: Icon(
                        _copied ? Icons.check_circle : Icons.copy_rounded,
                        size: 14,
                      ),
                      label: Text(
                        _copied ? 'Copied to Clipboard!' : 'Copy Dart Code',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                        ),
                      ),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: dartCode));
                        setState(() => _copied = true);
                        await Future.delayed(const Duration(seconds: 2));
                        if (mounted) {
                          setState(() => _copied = false);
                        }
                      },
                    ),
                    const SizedBox(width: 8),

                    // Download .dart button
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: const Color(0xFF0B0C0F),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: Icon(
                        _dartDownloadSuccess
                            ? Icons.check_circle
                            : Icons.download_rounded,
                        size: 14,
                      ),
                      label: Text(
                        _dartDownloadSuccess ? 'Downloaded!' : 'Download .dart',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                        ),
                      ),
                      onPressed: () async {
                        final ok = await CanvasFileSaver.saveTextFile(
                          fileName: tabFileName,
                          content: dartCode,
                          dialogTitle: 'Export Flutter Code',
                        );
                        if (ok && mounted) {
                          setState(() => _dartDownloadSuccess = true);
                          await Future.delayed(const Duration(seconds: 2));
                          if (mounted) {
                            setState(() => _dartDownloadSuccess = false);
                          }
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Dedicated Export Options & Scoping Toolbar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            margin: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              color: editorBg.withValues(alpha: 0.5),
              border: Border(
                top: BorderSide(color: borderColor.withValues(alpha: 0.5)),
                bottom: BorderSide(color: borderColor),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Vector Class / Widget Name input (Unclipped modern bar)
                  Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0D1117)
                          : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.edit_note_rounded,
                          size: 16,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Class:',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 170,
                          child: TextField(
                            controller: _classNameController,
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFFC9D1D9)
                                  : const Color(0xFF24292F),
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 8,
                              ),
                              hintText: 'e.g. PaintItWidget',
                              hintStyle: TextStyle(
                                fontSize: 11.5,
                                fontFamily: 'monospace',
                                color: isDark ? Colors.white30 : Colors.black26,
                              ),
                              border: InputBorder.none,
                            ),
                            onChanged: (_) {
                              _userEditedName = true;
                              setState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Scope selector: All Scene vs Selected vs Individual Object
                  Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0D1117)
                          : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _validateScopeValue(
                          scene,
                          scene.objects,
                          scene.selectedIds,
                        ),
                        icon: const Icon(
                          Icons.arrow_drop_down_rounded,
                          size: 18,
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                        dropdownColor: isDark
                            ? const Color(0xFF161B22)
                            : Colors.white,
                        items: [
                          DropdownMenuItem(
                            value: 'all',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.select_all_rounded, size: 14),
                                const SizedBox(width: 6),
                                Text('All Objects (${scene.objects.length})'),
                              ],
                            ),
                          ),
                          if (scene.selectedIds.isNotEmpty)
                            DropdownMenuItem(
                              value: 'selected',
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.check_box_outlined,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Canvas Selection (${scene.selectedIds.length})',
                                  ),
                                ],
                              ),
                            ),
                          for (final entry in scene.groups.entries)
                            DropdownMenuItem(
                              value: 'group:${entry.key}',
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.folder_rounded,
                                    size: 14,
                                    color: Color(0xFFB9FF66),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${scene.getGroupName(entry.key)} (${entry.value.length})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          DropdownMenuItem(
                            value: 'custom',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.tune_rounded, size: 14),
                                const SizedBox(width: 6),
                                Text(
                                  'Custom Layers (${_customLayerIds.length})',
                                ),
                              ],
                            ),
                          ),
                          for (final obj in scene.objects)
                            DropdownMenuItem(
                              value: obj.id,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.category_outlined, size: 14),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${obj.id} (${obj.runtimeType.toString().replaceAll("Object", "")})',
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (newScope) {
                          if (newScope == null) return;
                          setState(() {
                            _selectedScope = newScope;
                            if (newScope == 'custom') {
                              _layerTrayExpanded = true;
                            } else if (newScope.startsWith('group:')) {
                              final gid = newScope.substring(6);
                              _customLayerIds = Set<String>.from(
                                scene.resolveLeafObjectIds(gid),
                              );
                            }
                            if (!_userEditedName) {
                              if (newScope == 'all') {
                                _classNameController.text =
                                    'PaintItSceneWidget';
                              } else if (newScope == 'selected') {
                                final first = scene.objects.firstWhere(
                                  (o) => scene.selectedIds.contains(o.id),
                                  orElse: () => scene.objects.first,
                                );
                                _classNameController.text =
                                    DartCodeGenerator.sanitizeClassName(
                                      first.id,
                                    );
                              } else if (newScope.startsWith('group:')) {
                                final gid = newScope.substring(6);
                                final gName = scene.getGroupName(gid);
                                final clean =
                                    DartCodeGenerator.sanitizeClassName(gName);
                                _classNameController.text =
                                    clean.endsWith('Widget')
                                    ? clean
                                    : '${clean}Widget';
                              } else if (newScope == 'custom') {
                                _classNameController.text =
                                    'CustomVectorGraphic';
                              } else {
                                _classNameController.text =
                                    DartCodeGenerator.sanitizeClassName(
                                      newScope,
                                    );
                              }
                            }
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Layers selector toggle button
                  InkWell(
                    onTap: () {
                      setState(() {
                        _layerTrayExpanded = !_layerTrayExpanded;
                        if (_layerTrayExpanded && _selectedScope != 'custom') {
                          _selectedScope = 'custom';
                          if (_customLayerIds.isEmpty) {
                            _customLayerIds = targetObjects
                                .map((o) => o.id)
                                .toSet();
                          }
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: _layerTrayExpanded
                            ? accent.withValues(alpha: 0.15)
                            : (isDark
                                  ? const Color(0xFF0D1117)
                                  : const Color(0xFFFFFFFF)),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _layerTrayExpanded ? accent : borderColor,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.layers_outlined,
                            size: 15,
                            color: _layerTrayExpanded
                                ? (isDark ? accent : const Color(0xFF1E8E3E))
                                : (isDark ? Colors.white70 : Colors.black87),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Pick Layers (${targetObjects.length}/${scene.objects.length})',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _layerTrayExpanded
                                  ? (isDark ? accent : const Color(0xFF1E8E3E))
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _layerTrayExpanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 16,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  if (_activeCategory == ExportTargetCategory.flutterCode)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildFormatChip(
                          'Full Widget',
                          VectorExportFormat.fullWidget,
                          accent,
                          isDark,
                        ),
                        const SizedBox(width: 4),
                        _buildFormatChip(
                          'CustomPainter',
                          VectorExportFormat.customPainter,
                          accent,
                          isDark,
                        ),
                        const SizedBox(width: 4),
                        _buildFormatChip(
                          'Raw Paint',
                          VectorExportFormat.rawSnippet,
                          accent,
                          isDark,
                        ),
                      ],
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _activeCategory == ExportTargetCategory.svgVector
                            ? 'W3C SVG Vector'
                            : 'Raster PNG (Lossless)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isDark ? accent : const Color(0xFF1E8E3E),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Interactive Layer Selection Tray (Figma-style)
          if (_layerTrayExpanded)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF161B22)
                    : const Color(0xFFF6F8FA),
                border: Border(bottom: BorderSide(color: borderColor)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        'SELECT LAYERS TO EXPORT',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _customLayerIds = scene.objects
                                .map((o) => o.id)
                                .toSet();
                            _selectedScope = 'custom';
                          });
                        },
                        child: Text(
                          'Select All',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark ? accent : const Color(0xFF1E8E3E),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _customLayerIds = {};
                            _selectedScope = 'custom';
                          });
                        },
                        child: Text(
                          'Clear All',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (scene.groups.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in scene.groups.entries) ...[
                          Builder(
                            builder: (context) {
                              final gid = entry.key;
                              final gName = scene.getGroupName(gid);
                              final members = entry.value;
                              final allSelected =
                                  members.isNotEmpty &&
                                  members.every(
                                    (id) => _customLayerIds.contains(id),
                                  );
                              final someSelected =
                                  !allSelected &&
                                  members.any(
                                    (id) => _customLayerIds.contains(id),
                                  );

                              return ActionChip(
                                avatar: Icon(
                                  allSelected
                                      ? Icons.folder_rounded
                                      : (someSelected
                                            ? Icons.folder_open_rounded
                                            : Icons.folder_outlined),
                                  size: 14,
                                  color: allSelected
                                      ? const Color(0xFF0B0C0F)
                                      : const Color(0xFFB9FF66),
                                ),
                                label: Text(
                                  '$gName (${members.length})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: allSelected
                                        ? const Color(0xFF0B0C0F)
                                        : null,
                                  ),
                                ),
                                backgroundColor: allSelected
                                    ? const Color(0xFFB9FF66)
                                    : const Color(
                                        0xFFB9FF66,
                                      ).withValues(alpha: 0.12),
                                onPressed: () {
                                  setState(() {
                                    final updated = Set<String>.from(
                                      _customLayerIds,
                                    );
                                    if (allSelected) {
                                      updated.removeAll(members);
                                    } else {
                                      updated.addAll(members);
                                    }
                                    _customLayerIds = updated;
                                    _selectedScope = 'custom';
                                  });
                                },
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final obj in scene.objects) ...[
                          Builder(
                            builder: (context) {
                              final groupForObj = scene.getGroupIdForObject(
                                obj.id,
                              );
                              final groupName = groupForObj != null
                                  ? scene.getGroupName(groupForObj)
                                  : null;

                              return GestureDetector(
                                onTap: () {
                                  setState(() {
                                    final updated = Set<String>.from(
                                      _customLayerIds,
                                    );
                                    if (updated.contains(obj.id)) {
                                      updated.remove(obj.id);
                                    } else {
                                      updated.add(obj.id);
                                    }
                                    _customLayerIds = updated;
                                    _selectedScope = 'custom';
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _customLayerIds.contains(obj.id)
                                        ? (isDark
                                              ? const Color(0xFF21262D)
                                              : Colors.white)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: _customLayerIds.contains(obj.id)
                                          ? accent
                                          : (isDark
                                                ? Colors.white12
                                                : Colors.black12),
                                      width: _customLayerIds.contains(obj.id)
                                          ? 1.5
                                          : 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _customLayerIds.contains(obj.id)
                                            ? Icons.check_box_rounded
                                            : Icons
                                                  .check_box_outline_blank_rounded,
                                        size: 14,
                                        color: _customLayerIds.contains(obj.id)
                                            ? (isDark
                                                  ? accent
                                                  : const Color(0xFF1E8E3E))
                                            : (isDark
                                                  ? Colors.white38
                                                  : Colors.black38),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: obj.paintConfig.color,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white24,
                                            width: 0.5,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        groupName != null
                                            ? '${obj.id} ($groupName)'
                                            : obj.id,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontFamily: 'monospace',
                                          fontWeight:
                                              _customLayerIds.contains(obj.id)
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: isDark
                                              ? Colors.white
                                              : const Color(0xFF24292F),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Scope Context / Explanation Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4.5),
            color: accent.withValues(alpha: 0.08),
            child: Row(
              children: [
                Icon(
                  _selectedScope == 'all'
                      ? Icons.auto_awesome_mosaic_outlined
                      : (_selectedScope == 'selected'
                            ? Icons.checklist_rtl_rounded
                            : (_selectedScope.startsWith('group:')
                                  ? Icons.folder_special_rounded
                                  : (_selectedScope == 'custom'
                                        ? Icons.layers
                                        : Icons.filter_center_focus_rounded))),
                  size: 13,
                  color: isDark ? accent : const Color(0xFF1E8E3E),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _selectedScope == 'all'
                        ? (scene.groups.isNotEmpty
                              ? 'Composite Scene: Combining ${scene.objects.length} objects across ${scene.groups.length} group(s) into one unified Flutter widget.'
                              : 'Composite Scene: Combining all ${scene.objects.length} canvas objects into one unified Flutter widget.')
                        : (_selectedScope == 'selected'
                              ? 'Selection Scope: Bundling ${scene.selectedIds.length} selected objects with a shared viewBox.'
                              : (_selectedScope.startsWith('group:')
                                    ? 'Group Export: Exporting group "${scene.getGroupName(_selectedScope.substring(6))}" (${targetObjects.length} objects) with its own isolated viewBox.'
                                    : (_selectedScope == 'custom'
                                          ? 'Custom Layer Selection: Bundled ${targetObjects.length} of ${scene.objects.length} layers into this export.'
                                          : 'Single Vector Isolation: Exporting only "$_selectedScope" with its own auto-scaling viewBox.'))),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          if (_activeCategory == ExportTargetCategory.flutterCode)
            // Code Editor Area with Line Number Gutter
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: CodePreviewViewport(
                  code: dartCode,
                  isDark: isDark,
                  fontSize: _fontSize,
                  language: 'dart',
                  editorBg: editorBg,
                  gutterBg: gutterBg,
                  borderColor: borderColor,
                ),
              ),
            )
          else if (_activeCategory == ExportTargetCategory.svgVector)
            Expanded(
              child: SvgExportView(
                scene: scene,
                targetObjects: targetObjects,
                assetName: className,
              ),
            )
          else
            Expanded(
              child: PngExportView(
                scene: scene,
                targetObjects: targetObjects,
                assetName: className,
              ),
            ),
        ],
      ),
    );
  }
}
