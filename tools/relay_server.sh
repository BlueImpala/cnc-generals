#!/usr/bin/env bash
# Run the online lobby/relay server (headless). Options: port=9080 delay=0 cert=file.crt key=file.key quiet
set -euo pipefail
source "$(dirname "$0")/env.sh"
"$GODOT" --headless --path "$ROOT" --script res://tools/relay_main.gd -- "$@"
