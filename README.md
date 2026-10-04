# PaintIt 🎨

> **A high-performance Vector Canvas Engine and Flutter CustomPainter Code Generator.**  
> Transform raster images, logos, and canvas drawings into clean, self-scaling, production-ready Flutter code.

---

## Overview

**PaintIt** is an advanced Flutter-based vector design environment engineered to bridge the gap between static raster assets and native Flutter code. Rather than bundling heavy SVGs or raster PNGs with multiple density buckets into your Flutter apps, PaintIt converts graphics directly into optimized, responsive `CustomPainter` and `StatelessWidget` source code that you can copy and paste straight into your project.

---

## Key Features

### 1. 🖼️ Raster-to-Vector Tracing & Color Layer Decomposition
- **Multi-Layer Vectorization**: Isolates distinct foreground color layers (e.g. symbols, text) into discrete vector paths.
- **Catmull-Rom Spline Smoothing**: Transforms rough pixel edges into smooth, continuous Bézier curves.
- **Orthogonal Stem Regularization**: Snaps nearly horizontal or vertical glyph segments to crisp, pixel-perfect edges.
- **Hole Cutout Topology Detection**: Automatically identifies inner negative spaces (e.g. inside letters like `O`, `A`, `P` or hollow symbols) and applies `PathFillType.evenOdd` cutouts.

### 2. ✂️ Interactive Background Removal & Cropping
- **Dual-Pass Background Isolation**: Uses adaptive color-clustering and RGB-Euclidean distance thresholding to isolate subjects from solid, noisy, or transparent backgrounds.
- **Interactive Crop Box**: Focus on logos, icons, or specific regions before processing.
- **Side-by-Side Verification**: Real-time comparative preview of original raster, alpha-masked cutouts, and traced vector overlays.

### 3. 🖋️ Full-Featured Vector Canvas Studio
- **Pen & Polygon Tool**: Click-to-place vector paths with live vertex previews and closed-path filling.
- **Geometric Primitives**: Rectangles, circles, and lines with custom strokes, fills, and opacity.
- **Interactive Transform Handles**: 8-point corner/edge transform handles with live bounding box resizing.
- **Infinite Viewport**: Smooth pan, pinch-to-zoom, and canvas reset.
- **Command-Pattern Undo/Redo**: Full undo and redo history for all scene mutations.

### 4. ⚡ Intelligent Flutter Code Export
- **Custom Class Naming**: Provide any custom identifier (e.g. `PaintItLogo`, `CheckoutIcon`); PaintIt automatically sanitizes and formats it into valid Dart PascalCase class and painter identifiers.
- **Individual Vector Isolation**: When multiple vectors exist on the canvas, export any single vector in isolation with its own dedicated bounding box (`viewBox`).
- **Composite Scene Export**: Bundle all canvas objects together into one unified, responsive graphic widget.
- **Responsive ViewBox Auto-Scaling**: Computes canonical coordinates ($x, y, w, h$) and applies matrix transformations (`canvas.translate` and `canvas.scale`) so your widget auto-scales to any parent `SizedBox(width: w, height: h)` container without clipping or distortion.
- **Multi-Format Output**:
  - `Responsive Widget`: Self-contained `StatelessWidget` with aspect ratio management and painter.
  - `CustomPainter`: Standalone painter class with auto-scaling matrix mapping.
  - `Raw Paint`: Bare path and paint commands to drop into an existing `paint()` method.
- **In-App IDE UI**: Dark-mode editor with syntax token highlighting, gutter line numbering, font scaling, and instant clipboard copy.

---

## Architecture & Design

PaintIt is built according to **Clean Architecture** and **SOLID** principles:

```
lib/
├── features/canvas_engine/
│   ├── application/        # Application services & code generators
│   │   ├── canvas_controller.dart      # Central state notifier with undo/redo
│   │   ├── dart_code_generator.dart    # Flutter source code generator
│   │   ├── image_contour_tracer.dart   # Vector contour extraction & smoothing
│   │   └── image_bg_remover.dart       # Raster background removal pipeline
│   ├── domain/             # Pure domain entities, commands, and tools
│   │   ├── commands/       # Command pattern implementations (Add, Move, Resize)
│   │   ├── models/         # CanvasScene, CanvasObject, Viewport, PaintConfig
│   │   └── tools/          # SelectTool, PenTool, RectangleTool, CircleTool
│   └── presentation/       # UI widgets, canvas painters, and modals
│       ├── widgets/        # CodegenModal, ImageUploadModal, Workbench HUD
│       └── painters/       # Active canvas, grid, and selection highlight painters
└── shared/
    └── design_system/      # Tokens, themes, typography, and color palettes
```

---

## Getting Started

### Prerequisites
- [Flutter SDK](https://flutter.dev/docs/get-started/install) (3.24.0 or newer)
- Chrome or any modern web browser / desktop target

### Installation & Run

1. **Clone the repository**:
   ```bash
   git clone https://github.com/your-username/paintIt.git
   cd paintIt
   ```

2. **Install dependencies**:
   ```bash
   flutter pub get
   ```

3. **Run on Chrome**:
   ```bash
   flutter run -d chrome
   ```

4. **Run on macOS Desktop** (optional):
   ```bash
   flutter run -d macos
   ```

---

## Running Tests & Static Analysis

Ensure code quality and test coverage:

```bash
# Run static analysis
flutter analyze

# Run unit and widget tests
flutter test
```

---

## License

This project is licensed under the MIT License - see the LICENSE file for details.
