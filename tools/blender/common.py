"""Shared helpers for the Blender model scripts.

Conventions (all models):
  * 1 Blender unit = 1 metre. Models stand on Z=0 and face -Y in Blender,
    which becomes +Z in Godot after the glTF exporter's Y-up conversion.
  * Material colors are LINEAR values (Blender's colour space), not sRGB.
  * Any material named "TeamColor" is recoloured per player in Godot.
  * Parts that move on their own (e.g. a tank turret) are separate objects with a clear name,
    so Godot can find them by node name.
"""
import os
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODELS_DIR = os.path.join(ROOT, "models")
TEAM_COLOR = "TeamColor"


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, metallic=0.0, roughness=0.6, emission=None, emission_strength=0.0):
    """Return a material, reusing it if it already exists in this file."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def team_material():
    """Placeholder team colour (neutral blue); replaced per player at runtime."""
    return material(TEAM_COLOR, (0.05, 0.2, 0.8), metallic=0.05, roughness=0.55)


def _finish(obj, name, mat, smooth):
    obj.name = name
    if mat:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    return obj


def box(name, location, size, mat=None):
    """Axis-aligned box; size is full width/depth/height in metres."""
    bpy.ops.mesh.primitive_cube_add(location=location)
    obj = bpy.context.active_object
    obj.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    bpy.ops.object.transform_apply(scale=True)
    return _finish(obj, name, mat, False)


def cylinder(name, location, radius, depth, mat=None, vertices=16, rotation=(0, 0, 0), smooth=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                        location=location, rotation=rotation)
    return _finish(bpy.context.active_object, name, mat, smooth)


def cone(name, location, radius1, radius2, depth, mat=None, vertices=16, rotation=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2,
                                    depth=depth, location=location, rotation=rotation)
    return _finish(bpy.context.active_object, name, mat, True)


def sphere(name, location, radius, mat=None, segments=16, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=max(segments // 2, 4),
                                         radius=radius, location=location)
    obj = bpy.context.active_object
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return _finish(obj, name, mat, True)


def parent(child, parent_obj):
    """Parent while keeping the child's world transform."""
    bpy.context.view_layer.update()
    child.parent = parent_obj
    child.matrix_parent_inverse = parent_obj.matrix_world.inverted()


def export_glb(name, subdir=""):
    out_dir = os.path.join(MODELS_DIR, subdir)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".glb")
    if os.environ.get("NO_BAKE") != "1":
        import bake
        bake.bake(name, subdir, out_dir)
    bpy.ops.object.select_all(action="SELECT")
    rigged = any(o.type == "ARMATURE" for o in bpy.data.objects)
    if rigged:
        # skinned model with animation clips: keep the armature modifier, one glTF animation per NLA track
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                                  export_yup=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                                  export_skins=True, export_def_bones=False, export_optimize_animation_size=True,
                                  export_frame_step=2, export_image_format="AUTO", export_keep_originals=True)
    else:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_apply=True, export_yup=True, export_image_format="AUTO",
                                  export_keep_originals=True)
    print(f"  exported {os.path.relpath(path, ROOT)}")
    return path
