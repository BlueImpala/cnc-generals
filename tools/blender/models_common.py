"""Shared map markers. Also proves the Blender -> Godot pipeline end to end."""
from common import reset_scene, material, team_material, box, cylinder, export_glb


def start_flag():
    """Start-position flag: grey pole, team-coloured flag, concrete base. ~3 m tall, flag points to -Y (front)."""
    reset_scene()
    metal = material("Metal", (0.25, 0.25, 0.27), metallic=0.8, roughness=0.4)
    concrete = material("Concrete", (0.18, 0.18, 0.17), roughness=0.9)
    box("Base", (0, 0, 0.1), (1.0, 1.0, 0.2), concrete)
    cylinder("Pole", (0, 0, 1.6), 0.05, 2.8, metal, vertices=12)
    box("Flag", (0, -0.45, 2.6), (0.04, 0.8, 0.5), team_material())


def build():
    start_flag()
    export_glb("start_flag", "common")
