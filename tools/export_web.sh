#!/usr/bin/env bash
# Export the Web build with the standard (non-.NET) Godot editor.
# The .NET editor refuses Web export in Godot 4.
set -euo pipefail
GODOT="${GODOT:-/home/damir/Programs/Godot_v4.8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/web"
rm -rf "$OUT" && mkdir -p "$OUT"
# Godot may crash on shutdown after a headless export (AI Bridge plugin); judge success by the output files.
"$GODOT" --headless --path "$ROOT" --export-release "Web" "$OUT/index.html" || true
for f in index.html index.js index.wasm index.pck; do
  [[ -s "$OUT/$f" ]] || { echo "Export failed: missing $f" >&2; exit 1; }
done
# itch.io zip: index.html at the root of the archive.
ZIP="$ROOT/build/rush_and_dash_web.zip"
rm -f "$ZIP"
(cd "$OUT" && python3 -I -c "import sys, zipfile, os; z = zipfile.ZipFile(sys.argv[1], 'w', zipfile.ZIP_DEFLATED); [z.write(f) for f in sorted(os.listdir('.'))]; z.close()" "$ZIP")
echo "Web build ready in $OUT"
echo "itch.io upload: $ZIP ($(du -h "$ZIP" | cut -f1))"
echo "Test locally: python3 -m http.server 8060 --directory \"$OUT\""
