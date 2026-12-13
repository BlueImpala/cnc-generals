#!/usr/bin/env bash
# Build the game's sounds (sounds/): CC0 effects and music from pinned sources, generated voices.
# Usage: tools/build_sounds.sh [sfx] [music] [voice]   (default: all). Needs ffmpeg, git, python3 (venv).
set -euo pipefail
source "$(dirname "$0")/env.sh"
export IRONFRONT_TOOLS="$TOOLS_DIR"
python3 "$ROOT/tools/audio/build_sounds.py" "$@"
