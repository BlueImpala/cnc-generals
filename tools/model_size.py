#!/usr/bin/env python3
"""Bytes the models add to an exported game (Module 22 size budget): Godot's imported files for everything
under models/ (meshes, materials, textures). Run after an import. Usage: python3 tools/model_size.py"""
import glob, os, re, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
total, by_kind = 0, {}
for imp in glob.glob(os.path.join(root, "models", "**", "*.import"), recursive=True):
    text = open(imp).read()
    m = re.search(r'dest_files=\["res://(.*?)"', text)
    if not m:
        continue
    path = os.path.join(root, m.group(1))
    if os.path.exists(path):
        size = os.path.getsize(path)
        total += size
        kind = os.path.splitext(imp[:-7])[1]
        by_kind[kind] = by_kind.get(kind, 0) + size
for k, v in sorted(by_kind.items()):
    print(f"  {k:6s} {v / 1024:8.1f} KB")
print(f"models in the game: {total / 1024:.1f} KB")
