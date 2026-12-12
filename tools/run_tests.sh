#!/usr/bin/env bash
# Import the project and run all automated tests headless. Exit code is non-zero on any failure.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
"$GODOT" --headless --path "$ROOT" --script res://tests/run_tests.gd "$@"
