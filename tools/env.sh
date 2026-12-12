#!/usr/bin/env bash
# Shared paths for the tool scripts. Tools are installed by tools/setup.sh into .tools/ (not committed).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS_DIR="${IRONFRONT_TOOLS:-$ROOT/.tools}"
GODOT_VERSION="4.5-stable"
GODOT="${GODOT:-$TOOLS_DIR/godot/Godot_v${GODOT_VERSION}_linux.x86_64}"
BLENDER_PY="${BLENDER_PY:-$TOOLS_DIR/venv/bin/python}"
