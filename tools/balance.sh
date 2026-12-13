#!/usr/bin/env bash
# Computer-vs-computer balance runs: see tools/balance.gd for the options (name=value arguments).
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
"$GODOT" --headless --path "$ROOT" --script res://tools/balance.gd -- "$@" 2>&1 | grep -E "^(GAME|PAIR|ERROR|SCRIPT)"
