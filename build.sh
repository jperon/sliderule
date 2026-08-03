#!/bin/bash
set -e

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC="$ROOT/src"
DIST="$ROOT/dist"

mkdir -p "$DIST/icons"

# Compile Pug -> HTML
node_modules/.bin/pug "$SRC/index.pug" -o "$DIST/"
node_modules/.bin/pug "$SRC/privacy.pug" -o "$DIST/"

# Compile CoffeeScript -> JS
node_modules/.bin/coffee -c -o "$DIST" "$SRC/scales.coffee"
node_modules/.bin/coffee -c -o "$DIST" "$SRC/ruler.coffee"
node_modules/.bin/coffee -c -o "$DIST" "$SRC/app.coffee"
node_modules/.bin/coffee -c -o "$DIST" "$SRC/sw.coffee"

# Copy static assets
cp "$ROOT/manifest.json" "$DIST/"
cp "$SRC/styles.css" "$DIST/"

# Copy icons if they exist
if [ -d "$ROOT/icons" ]; then
  cp -r "$ROOT/icons/"* "$DIST/icons/" 2>/dev/null || true
fi

echo "Build complete -> $DIST"
