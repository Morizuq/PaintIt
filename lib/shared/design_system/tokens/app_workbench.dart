import 'package:flutter/material.dart';

import 'app_border_radius.dart';
import 'app_border_width.dart';
import 'app_spacing.dart';

export 'app_border_radius.dart';
export 'app_border_width.dart';
export 'app_font_weight.dart';
export 'app_icon_size.dart';
export 'app_spacing.dart';

/// Single canonical theme layer for the PaintIt workbench chrome.
///
/// Holds every colour, type size, radius, border, icon size and metric used
/// by the toolbar, Layers panel, inspector, zoom bar, minimap, dialogs and
/// empty state. Values below snapshot the current dark-first look exactly;
/// visual changes happen per surface in the redesign phases, not here.
///
/// Where a role already exists in the shared tokens (spacing, radii,
/// weights, icon scale) the member below aliases it instead of duplicating
/// the value.
class WorkbenchColors {
  WorkbenchColors._();

  /// Electric lime brand accent. The one loud colour; status only elsewhere.
  static const Color accent = Color(0xFFB9FF66);

  /// Blue used only for the unselected-colour ring on light backgrounds.
  static const Color accentBlue = Color(0xFF0D99FF);

  /// 20% accent wash (status pill, selected-count chip).
  static const Color accentTint = Color(0x33B9FF66);

  /// 40% accent wash (group drop highlight edge cases).
  static const Color accentWash = Color(0x66B9FF66);

  // Surfaces ---------------------------------------------------------------
  static const Color panelDark = Color(0xFF18181B);
  static const Color panelLight = Colors.white;
  static const Color inspectorDark = Color(0xFF18181B);
  static const Color layersDark = Color(0xFF18181B);
  static const Color layersLight = Color(0xF8FFFFFF);
  static const Color dialogDark = Color(0xFF18181B);
  static const Color minimapDark = Color(0xFF18181B);
  static const Color minimapLight = Color(0xEEFFFFFF);
  static const Color navigatorDark = Color(0xFF18181B);
  static const Color hudDark = Color(0xFF18181B);
  static const Color hudLight = Color(0xCCFFFFFF);
  static const Color fabDark = Color(0xFF1B1D24);
  static const Color canvasBackground = Color(0xFF0E0E10);
  static const Color minimapCanvasDark = Color(0xFF0E0E10);
  static const Color minimapCanvasLight = Color(0xFFF0F2F5);
  static const Color minimapShapeDark = Color(0xFF5A6273);
  static const Color minimapShapeLight = Color(0xFF8B93A7);

  // Hairlines, dividers, grid ------------------------------------------------
  static const Color hairlineDark = Color(0xFF2C2C30);
  static const Color hairlineLight = Color(0xFFE2E4E8);
  static const Color divider = Color(0x1F808080);
  static const Color grid = Color(0x1F808080);
  static const Color axis = Color(0x59808080);

  // Shadows and scrims -------------------------------------------------------
  static const Color shadow = Color(0x33000000);
  static const Color shadowSoft = Color(0x24000000);
  static const Color shadowStrong = Color(0x44000000);
  static const Color shadowDeep = Color(0x66000000);
  static const Color scrim = Color(0x40000000);

  // Text and icons -----------------------------------------------------------
  static const Color muted = Colors.grey;

  /// Secondary text that passes 4.5:1 on dark panel surfaces.
  static const Color mutedDark = Color(0xFFA1A1A6);

  /// Secondary text that passes 4.5:1 on light panel surfaces.
  static const Color mutedLight = Color(0xFF66666B);

  /// Brightness-aware secondary text. Use in workbench chrome instead of
  /// [muted] wherever a [BuildContext] is in scope.
  static Color mutedOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? mutedDark
          : mutedLight;

  static const Color iconMutedDark = Color(0xFFA0A5B5);
  static const Color iconMutedLight = Color(0xFF475569);

  // Selection and drag -------------------------------------------------------
  static const Color selectionFillDark = Color(0x1CB9FF66);
  static const Color selectionFillLight = Color(0x1470E000);
  static const Color dropHoverDark = Color(0x15FFFFFF);
  static const Color dropHoverLight = Color(0x0C000000);
  static const Color groupTintDark = Color(0x10B9FF66);
  static const Color groupTintLight = Color(0x0A70E000);
  static const Color groupDropFill = Color(0x20B9FF66);
  static const Color chipFill = Color(0x14808080);

  /// The single neutral selected fill for toolbar, layers and segmented
  /// controls. Selected content uses full-strength text or icon on top.
  static const Color selectedNeutral = chipFill;
  static const Color countBadge = Color(0x22808080);
  static const Color ringIdle = Color(0x33808080);
  static const Color faintIcon = Color(0x30808080);
  static const Color checkboxIdle = Color(0x35808080);
  static const Color dotRing = Color(0x40808080);
  static const Color hintBar = Color(0x0C808080);
  static const Color kbdHint = Color(0x33FFFFFF);
  static const Color dragHint = Color(0x80808080);
  static const Color rowMenu = Color(0xE01E222B);
  static const Color selectedMenuDark = Color(0xF0181A20);

  // Action rows and keycaps --------------------------------------------------
  static const Color actionRowDark = Color(0xFF1E222D);
  static const Color actionRowLight = Color(0xFFF1F3F6);
  static const Color actionRowBorderDark = Color(0xFF333846);
  static const Color actionRowBorderLight = Color(0xFFDCE0E7);
  static const Color shortcutRowDark = Color(0xFF1B1E27);
  static const Color shortcutRowLight = Color(0xFFF7F8FA);
  static const Color shortcutKeyDark = Color(0xFF252936);
  static const Color keyCapDark = Color(0xFF383D4D);
  static const Color keyCapLight = Color(0xFFD2D5DC);

  // Status -------------------------------------------------------------------
  static const Color destructive = Color(0xFFFF5555);
}

/// Type scale for workbench chrome. Sizes snapshot current values; the
/// redesign raises secondary text to the readable minimums per surface.
class WorkbenchType {
  WorkbenchType._();

  static const double display = 16.0;
  static const double panelTitle = 14.0;
  static const double subtitle = 13.0;
  static const double body = 12.0;
  static const double caption = 11.0;
  static const double micro = 10.0;
  static const double hint = 9.0;

  static const String mono = 'monospace';

  static const double trackingTight = -0.2;
  static const double trackingDisplay = -0.3;
}

/// Icon sizes for workbench chrome. Odd legacy sizes collapse up to the
/// nearest step (11 to 12, 13 and 15 to 14 and 16).
class WorkbenchIcons {
  WorkbenchIcons._();

  static const double xxs = 8.0;
  static const double xs = 12.0;
  static const double s = 14.0;
  static const double m = 16.0;
  static const double l = 18.0;
  static const double xl = 20.0;
  static const double feature = 32.0;
}

/// Corner radii for workbench chrome. Shared steps alias [AppBorderRadius].
class WorkbenchRadii {
  WorkbenchRadii._();

  static const double sheetValue = 20.0;
  static const double cardValue = 16.0;
  static const double overlayValue = 14.0;
  static const double panelValue = 12.0;
  static const double controlValue = 10.0;
  static const double fieldValue = 8.0;
  static const double chipValue = 6.0;
  static const double baseValue = 4.0;

  static const BorderRadius sheet = BorderRadius.all(
    Radius.circular(sheetValue),
  );
  static const BorderRadius card = AppBorderRadius.allXL;
  static const BorderRadius overlay = BorderRadius.all(
    Radius.circular(overlayValue),
  );
  static const BorderRadius panel = AppBorderRadius.allL;
  static const BorderRadius control = BorderRadius.all(
    Radius.circular(controlValue),
  );
  static const BorderRadius field = AppBorderRadius.allM;
  static const BorderRadius chip = BorderRadius.all(
    Radius.circular(chipValue),
  );
  static const BorderRadius base = AppBorderRadius.allS;
  static const BorderRadius pill = AppBorderRadius.allCircular;
}

/// Border widths for workbench chrome.
class WorkbenchBorders {
  WorkbenchBorders._();

  static const double thin = 1.0;
  static const double outlineStrong = 1.2;
  static const double medium = 1.5;
  static const double emphasis = AppBorderWidth.accent;
  static const double selectionEdge = 2.0;
  static const double ring = 2.5;
  static const double selectionRail = 3.0;
}

/// Fixed chrome metrics. Layout oddities keep their values here until the
/// per-surface redesign normalises them.
class WorkbenchMetrics {
  WorkbenchMetrics._();

  static const double panelWidth = 260.0;
  static const double layersMaxHeight = 580.0;
  static const double minimapWidth = 200.0;
  static const double minimapHeight = 160.0;
  static const double dialogWidth = 620.0;
  static const double dialogMaxHeight = 680.0;

  /// Minimum touch target. Touch layouts use the platform minimums.
  static const double touchMin = 44.0;

  /// Minimum control size for compact mouse layouts.
  static const double rowCompact = 32.0;

  static const double swatch = 32.0;
  static const double swatchCore = 12.0;
  static const double layerDot = 8.0;
}

/// Gap steps missing from [AppSpacing], plus ready-made boxes.
class WorkbenchGaps {
  WorkbenchGaps._();

  static const double hair = 2.0;
  static const double tight = 6.0;
  static const double cozy = 10.0;
  static const double roomy = 20.0;

  static const SizedBox hHair = SizedBox(width: hair);
  static const SizedBox vHair = SizedBox(height: hair);
  static const SizedBox hTight = SizedBox(width: tight);
  static const SizedBox vTight = SizedBox(height: tight);
  static const SizedBox hCozy = SizedBox(width: cozy);
  static const SizedBox vCozy = SizedBox(height: cozy);
  static const SizedBox hRoomy = SizedBox(width: roomy);
  static const SizedBox vRoomy = SizedBox(height: roomy);
}
