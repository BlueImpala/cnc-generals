#!/usr/bin/env bash
# Build release exports for Linux, Windows and Web into export/ and zip them into export/dist/.
# Needs the Godot 4.5 export templates in ~/.local/share/godot/export_templates/4.5.stable
# (from Godot_v4.5-stable_export_templates.tpz on the Godot GitHub releases page).
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
rm -rf export && mkdir -p export/linux export/windows export/web export/dist
for preset in Linux Windows Web; do
  echo "== $preset"
  "$GODOT" --headless --path "$ROOT" --export-release "$preset" 2>&1 | grep -E "ERROR|error|savepack|Exporting" | grep -v "^$" || true
done
(cd export/linux && zip -q -r ../dist/IronFront-linux-x86_64.zip .)
(cd export/windows && zip -q -r ../dist/IronFront-windows-x86_64.zip .)
(cd export/web && zip -q -r ../dist/IronFront-web.zip .)
ls -la export/dist
