"""Build every model. Each tools/blender/models_*.py module exposes build() -> None.

Usage:  python tools/blender/build_all.py [name_filter]
"""
import importlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)


def main():
    name_filter = sys.argv[1] if len(sys.argv) > 1 else ""
    modules = sorted(f[:-3] for f in os.listdir(HERE) if f.startswith("models_") and f.endswith(".py"))
    for mod_name in modules:
        if name_filter and name_filter not in mod_name:
            continue
        print(f">> {mod_name}")
        importlib.import_module(mod_name).build()


if __name__ == "__main__":
    main()
