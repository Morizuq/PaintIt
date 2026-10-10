#!/usr/bin/env bash
set -euo pipefail

echo "=============================================="
echo "Preparing Flutter SDK for Netlify CI runner..."
echo "=============================================="

FLUTTER_DIR="$PWD/flutter"

if [ ! -d "$FLUTTER_DIR" ]; then
  echo "Cloning Flutter stable channel (shallow clone)..."
  git clone --depth 1 -b stable https://github.com/flutter/flutter.git "$FLUTTER_DIR"
else
  echo "Using cached Flutter installation..."
fi

export PATH="$FLUTTER_DIR/bin:$PATH"

echo "Checking Flutter environment..."
flutter --version

echo "Building Flutter Web release bundle..."
flutter build web --release --no-tree-shake-icons

echo "=============================================="
echo "Flutter Web build completed successfully!"
echo "Publish directory ready: $PWD/build/web"
echo "=============================================="
