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
flutter build web --release

# Cache-bust MaterialIcons font to guarantee browsers with cached assets download updated glyphs
echo "Applying cache-busting to MaterialIcons font..."
python3 -c "
import json, time, os, shutil
build_id = int(time.time())
font_dir = 'build/web/assets/fonts'
manifest_path = 'build/web/assets/FontManifest.json'
orig_font = os.path.join(font_dir, 'MaterialIcons-Regular.otf')
new_font_name = f'MaterialIcons-Regular-{build_id}.otf'
new_font_path = os.path.join(font_dir, new_font_name)

if os.path.exists(orig_font) and os.path.exists(manifest_path):
    shutil.copyfile(orig_font, new_font_path)
    with open(manifest_path, 'r') as f:
        manifest = json.load(f)
    for item in manifest:
        if item.get('family') == 'MaterialIcons':
            for font in item.get('fonts', []):
                font['asset'] = f'fonts/{new_font_name}'
    with open(manifest_path, 'w') as f:
        json.dump(manifest, f)
    print(f'Successfully cache-busted MaterialIcons to {new_font_name}')
"

echo "=============================================="
echo "Flutter Web build completed successfully!"
echo "Publish directory ready: $PWD/build/web"
echo "=============================================="
