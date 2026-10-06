# PaintIt 🎨

> **A high-performance Vector Canvas Studio & Multi-Format Asset Exporter.**  
> Transform raster images, logos, and interactive canvas graphics into clean W3C SVG vectors, high-res PNG images, and production-ready Flutter `CustomPainter` code.

---

## Overview

**PaintIt** is an advanced Flutter-based vector graphics studio engineered for interactive design, logo customization, and multi-target asset export. It serves a dual purpose:
1. **Interactive Vector Graphic & Logo Studio**: Create, edit, and trace vector artwork with Bézier precision, hole-cutout topologies, and layer scoping.
2. **Universal Multi-Target Asset Exporter**: Export artwork across three distinct targets:
   - **Flutter Source Code (`.dart`)**: Self-scaling, responsive `CustomPainter` and `StatelessWidget` code.
   - **Scalable Vector Graphics (`.svg`)**: Standards-compliant W3C SVG markup for web, Figma, Illustrator, and icon libraries.
   - **High-Resolution Raster Images (`.png`)**: Headless GPU-accelerated PNG rasterization with alpha-channel transparency and configurable $1\times$, $2\times$, and $4\times$ retina densities.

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
- **Geometric Primitives**: Rectangles, circles, lines, and arcs with custom strokes, fills, and opacity.
- **Interactive Transform Handles**: 8-point corner/edge transform handles with live bounding box resizing.
- **Infinite Viewport**: Smooth pan, pinch-to-zoom, and canvas reset.
- **Command-Pattern Undo/Redo**: Full undo and redo history for all scene mutations.

### 4. 🚀 Universal Multi-Target Export Studio
- **Multi-Category Export Interface**: Switch seamlessly between **Flutter Code**, **Vector SVG**, and **Raster PNG** formats.
- **Flutter Code Export (`.dart`)**:
  - `Responsive Widget`: Self-contained `StatelessWidget` with aspect ratio management and painter.
  - `CustomPainter`: Standalone painter class with auto-scaling matrix mapping.
  - `Raw Paint`: Bare path and paint commands to drop into an existing `paint()` method.
  - Built-in dark-mode IDE with token syntax highlighting, line gutter, font scaling, and `.dart` file download.
- **W3C SVG Vector Export (`.svg`)**:
  - Pure, standards-compliant XML markup generated client-side with zero external dependencies.
  - Tight `viewBox` normalization so logos auto-center and scale without clipping.
  - Full support for `path`, `circle`, `rect`, `line`, and elliptical `arc` primitives with stroke/fill styles and XML escaping.
  - One-click copy and instant `.svg` file download.
- **High-Resolution PNG Rasterization (`.png`)**:
  - Headless GPU-accelerated rasterization using Flutter's native `dart:ui.PictureRecorder`.
  - Configurable pixel densities: $1\times$ (Web standard), $2\times$ (Retina HD), $4\times$ (Ultra HD / Print).
  - Background selector: Transparent alpha channel, clean White, or Dark (#0D1117).
  - Interactive live preview with a checkered transparency grid and instant `.png` download.
- **Cross-Platform Native File Saving**:
  - Seamless desktop save dialogs and web browser downloads via `CanvasFileSaver`.

### 5. ⚡ High-Performance Code Engine & Windowed Viewport
- **Windowed Code Previewing (`CodePreviewViewport`)**: Prevents UI freeze when rendering complex vectors with 5,000–50,000+ path commands by windowing interactive preview tokens while always exporting 100% complete files.
- **$O(1)$ Unified Gutter Layout**: Consolidates line numbers into a single layout pass, eliminating the allocation of thousands of individual `RenderParagraph` objects.
- **Static Syntax Highlighting**: Precompiles tokenization regular expressions and provides whitespace early-exit fast paths.
- **Memoized Path Code Generation**: Caches serialized vector code to prevent redundant re-serialization during unrelated UI re-renders.

### 6. 🌐 Web & Mobile Engine Optimization
- **Instant Zero-Dependency Boot Loader**: An inline CSS/SVG dark studio preloader renders at frame 0, completely eliminating the black screen delay while WebAssembly and JavaScript download.
- **Mobile Responsive Viewport**: Configured with `viewport-fit=cover` and touch boundaries to eliminate double-buffering and viewport recalculations on mobile devices.
- **Icon Font Tree-Shaking**: Stripped 1.88 MB of unused font bloat (`CupertinoIcons.ttf` reduced by 99.4%, `MaterialIcons-Regular.otf` by 99.0%).
- **Immutable Cache & COOP Headers**: Optimized Netlify caching headers for `.wasm` and `.js` chunks with `Cross-Origin-Opener-Policy: same-origin`.

---

## Architecture & Design

PaintIt is built according to **Clean Architecture** and **SOLID** principles:

```
lib/
├── features/canvas_engine/
│   ├── application/                # Application services & format exporters
│   │   ├── canvas_controller.dart      # Central state notifier with undo/redo
│   │   ├── canvas_file_saver.dart      # Cross-platform file saving abstraction
│   │   ├── dart_code_generator.dart    # Flutter CustomPainter code generator
│   │   ├── svg_vector_exporter.dart    # Standards-compliant W3C SVG serializer
│   │   ├── raster_image_exporter.dart  # Headless GPU PNG rasterizer (1x, 2x, 4x)
│   │   ├── image_contour_tracer.dart   # Vector contour extraction & smoothing
│   │   └── image_bg_remover.dart       # Raster background removal pipeline
│   ├── domain/                     # Pure domain entities, commands, and tools
│   │   ├── commands/               # Command pattern implementations (Add, Move, Resize)
│   │   ├── models/                 # CanvasScene, CanvasObject, Viewport, PaintConfig
│   │   │   └── primitives/         # PathObject, CircleObject, RectangleObject, ArcObject
│   │   └── tools/                  # SelectTool, PenTool, RectangleTool, CircleTool, etc.
│   └── presentation/               # UI widgets, canvas painters, and modals
│       ├── widgets/                # Export Studio, ImageUploadModal, Toolbar, Minimap
│       │   ├── code_preview_viewport.dart  # Windowed code editor with O(1) gutter
│       │   ├── syntax_highlighter.dart     # Static regex tokenizer & highlighter
│       │   └── export_tabs/        # SvgExportView, PngExportView tabs
│       └── painters/               # Active canvas, grid, and selection highlight painters
└── shared/
    └── design_system/              # Tokens, themes, typography, and color palettes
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
# Run static analysis (zero issues)
flutter analyze

# Run unit and widget test suite (125 tests passing)
flutter test
```

---

## License

This project is licensed under the MIT License - see the LICENSE file for details.
