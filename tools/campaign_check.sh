#!/usr/bin/env bash
# Play every campaign mission (or the ones named) with the autopilot and report the results (Module 30).
# Usage: tools/campaign_check.sh [alliance_1 rebels_5 ...]
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
"$GODOT" --headless --path "$ROOT" --script res://tools/campaign/check.gd -- "$@" 2>&1 | grep -vE "built in .* ms, navigation baked"
