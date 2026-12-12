#!/usr/bin/env bash
# Regenerate docs/STATS.md from the data files.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
"$GODOT" --headless --path "$ROOT" --script res://tools/stats_report.gd 2>&1 | grep -vE "^Godot Engine|^$"
