"""Rigged, animated infantry (Module 17): one shared skeleton and one set of animation clips for every soldier.

Every soldier is built from rigid parts. Each part follows exactly one bone (weight 1), and all parts are joined
into one skinned mesh called "Body", so a soldier is a single draw call per material.

Skeleton (all bones stand upright in their rest pose, so a bone's local axes match the model's axes:
local X = model X (right), local Y = model Z (up), local Z = model -Y (front)):

    Root (on the ground, between the feet: whole-body falls in the death clips)
      Hips
        Spine
          Head
          Weapon (at shoulder height; rotating it about X raises / lowers the weapon)
            ArmL, ArmR (shoulders, also at shoulder height, so they follow the weapon exactly)
        ThighL - ShinL
        ThighR - ShinR

Rotation signs about local X: positive tips the front of the part DOWN (weapon down, torso leans forward,
a leg swings BACK, a shin bends the knee). Negative lifts the front.

The rest pose is the aiming pose, so the static "Muzzle" empty (which the game uses for shots) is where the
weapon tip is while the soldier shoots.

Clips (names are what the game plays; see scripts/entities/infantry_animator.gd):
    idle, walk, run, aim (looping)   fire, throw (once)   die_1, die_2, die_3 (once, hold the last frame)
"""
import math
import bpy
from common import box, cylinder, sphere

FPS = 30
HALF_PI = math.pi / 2

# bone -> (parent, head position in Blender coordinates)
BONES = {
    "Root": (None, (0, 0, 0)),
    "Hips": ("Root", (0, 0, 0.92)),
    "Spine": ("Hips", (0, 0, 0.98)),
    "Head": ("Spine", (0, 0, 1.55)),
    "Weapon": ("Spine", (0, 0.02, 1.4)),
    "ArmL": ("Weapon", (-0.27, 0.02, 1.4)),
    "ArmR": ("Weapon", (0.27, 0.02, 1.4)),
    "ThighL": ("Hips", (-0.12, 0, 0.9)),
    "ShinL": ("ThighL", (-0.12, 0, 0.48)),
    "ThighR": ("Hips", (0.12, 0, 0.9)),
    "ShinR": ("ThighR", (0.12, 0, 0.48)),
}

# clip name -> loops?
CLIPS = {"idle": True, "walk": True, "run": True, "aim": True, "fire": False, "throw": False,
         "die_1": False, "die_2": False, "die_3": False}

# Ground speed (m/s) at which the walk and run clips play at normal speed: the game scales playback by
# the unit's real speed. Keep in step with InfantryAnimator.WALK_SPEED / RUN_SPEED.
WALK_SPEED = 1.6
RUN_SPEED = 4.5


# --------------------------------------------------------------------------- model

def infantry(pal, faction, weapon="rifle"):
    """~2 m soldier facing -Y with a skeleton and animation clips.
    weapon: rifle | launcher | flamer | none (pistol and pack). The vest is team-coloured."""
    parts = []    # (object, bone)

    def add(obj, bone):
        parts.append((obj, bone))
        return obj

    for s, side in ((-1, "L"), (1, "R")):
        add(box(f"Thigh{side}", (s * 0.12, 0, 0.69), (0.2, 0.23, 0.46), pal["cloth"]), "Thigh" + side)
        add(box(f"Shin{side}", (s * 0.12, 0, 0.29), (0.18, 0.21, 0.42), pal["cloth"]), "Shin" + side)
        add(box(f"Boot{side}", (s * 0.12, -0.04, 0.07), (0.2, 0.3, 0.14), pal["dark"]), "Shin" + side)
    add(box("Belt", (0, 0, 0.94), (0.52, 0.3, 0.1), pal["dark"]), "Hips")
    add(box("Torso", (0, 0, 1.22), (0.5, 0.28, 0.56), pal["cloth"]), "Spine")
    vest = add(box("Vest", (0, 0, 1.25), (0.54, 0.33, 0.42), pal["team"]), "Spine")
    _bevel(vest, 0.04)
    add(box("Neck", (0, 0, 1.53), (0.14, 0.14, 0.1), pal["skin"]), "Head")
    add(sphere("Head", (0, 0, 1.68), 0.14, pal["skin"], segments=12), "Head")
    if faction == "rebels":
        # head wrap with a team-coloured scarf
        add(sphere("Wrap", (0, 0.01, 1.73), 0.165, pal["cloth"], segments=12, scale=(1, 1.05, 0.8)), "Head")
        add(box("Scarf", (0, -0.06, 1.5), (0.32, 0.26, 0.12), pal["team"]), "Spine")
        add(box("Tail", (0, 0.17, 1.62), (0.1, 0.06, 0.28), pal["cloth"]), "Head")
    elif faction == "alliance":
        add(sphere("Helmet", (0, 0.01, 1.74), 0.17, pal["body"], segments=12, scale=(1, 1.08, 0.72)), "Head")
        add(box("Goggles", (0, -0.14, 1.72), (0.22, 0.04, 0.06), pal["glass"]), "Head")
    else:
        add(cylinder("Cap", (0, 0, 1.76), 0.165, 0.16, pal["cloth"], vertices=12), "Head")
        add(box("Brim", (0, -0.13, 1.7), (0.3, 0.14, 0.03), pal["cloth"]), "Head")
        add(box("CapBadge", (0, -0.165, 1.77), (0.06, 0.02, 0.06), pal["team"]), "Head")
    # arms: a shoulder block and a forearm reaching forward to the weapon
    for s, side in ((-1, "L"), (1, "R")):
        add(box(f"Shoulder{side}", (s * 0.27, 0.0, 1.33), (0.14, 0.15, 0.2), pal["cloth"]), "Arm" + side)
        add(box(f"Forearm{side}", (s * 0.27, -0.16, 1.22), (0.13, 0.38, 0.13), pal["cloth"]), "Arm" + side)
        add(box(f"Hand{side}", (s * 0.25, -0.37, 1.22), (0.1, 0.1, 0.1), pal["skin"]), "Arm" + side)
    if weapon == "rifle":
        add(box("Rifle", (0.08, -0.42, 1.24), (0.07, 0.85, 0.11), pal["dark"]), "Weapon")
        add(box("Mag", (0.08, -0.36, 1.13), (0.05, 0.08, 0.16), pal["dark"]), "Weapon")
        muzzle = (0.08, -0.86, 1.25)
    elif weapon == "launcher":
        add(cylinder("Launcher", (0.24, -0.15, 1.52), 0.1, 1.2, pal["body"], vertices=12,
                     rotation=(HALF_PI, 0, 0)), "Weapon")
        add(cylinder("LauncherEnd", (0.24, -0.76, 1.52), 0.12, 0.08, pal["team"], vertices=12,
                     rotation=(HALF_PI, 0, 0)), "Weapon")
        add(box("Sight", (0.13, -0.3, 1.6), (0.06, 0.12, 0.08), pal["dark"]), "Weapon")
        muzzle = (0.24, -0.8, 1.52)
    elif weapon == "none":
        add(box("Pistol", (0.27, -0.42, 1.24), (0.06, 0.22, 0.1), pal["dark"]), "Weapon")
        add(box("Pack", (0, 0.22, 1.25), (0.4, 0.18, 0.45), pal["cloth"]), "Spine")
        muzzle = (0.27, -0.54, 1.25)
    elif weapon == "flamer":
        for s in (-1, 1):
            add(cylinder(f"Tank{s}", (s * 0.12, 0.26, 1.2), 0.11, 0.6, pal["metal"], vertices=12), "Spine")
            add(sphere(f"TankTop{s}", (s * 0.12, 0.26, 1.5), 0.11, pal["metal"], segments=10), "Spine")
        add(cylinder("Hose", (0.2, 0.0, 1.05), 0.03, 0.6, pal["dark"], vertices=6, rotation=(HALF_PI, 0, 0)), "Spine")
        add(box("Flamer", (0.12, -0.45, 1.2), (0.09, 0.7, 0.12), pal["dark"]), "Weapon")
        add(box("Nozzle", (0.12, -0.82, 1.21), (0.12, 0.1, 0.12), pal["metal"]), "Weapon")
        muzzle = (0.12, -0.88, 1.21)
    else:
        raise ValueError("unknown infantry weapon: " + weapon)

    rig = _armature()
    body = _skin(parts, rig)
    _muzzle(muzzle)
    _clips(rig, weapon)
    return rig, body


def _bevel(obj, width):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = 1
    mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Bevel")


def _muzzle(location):
    """Static empty at the weapon tip in the aiming pose (not attached to a bone: shots must not depend on
    which frame of an animation is showing)."""
    obj = bpy.data.objects.new("Muzzle", None)
    obj.empty_display_size = 0.3
    obj.location = location
    bpy.context.scene.collection.objects.link(obj)


def _armature():
    data = bpy.data.armatures.new("Rig")
    rig = bpy.data.objects.new("Rig", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    edit = data.edit_bones
    for name, (parent_name, head) in BONES.items():
        b = edit.new(name)
        b.head = head
        b.tail = (head[0], head[1], head[2] + 0.15)   # upright: local axes = model axes (see module docs)
        b.roll = 0.0
        if parent_name:
            b.parent = edit[parent_name]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in rig.pose.bones:
        pb.rotation_mode = "XYZ"
    return rig


def _skin(parts, rig):
    """Give every part a vertex group for its bone, join them into 'Body' and bind it to the rig."""
    for obj, bone in parts:
        g = obj.vertex_groups.new(name=bone)
        g.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    bpy.ops.object.select_all(action="DESELECT")
    objs = [o for o, _ in parts]
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "Body"
    body.data.name = "Body"
    body.parent = rig
    mod = body.modifiers.new("Rig", "ARMATURE")
    mod.object = rig
    return body


# --------------------------------------------------------------------------- animation clips

def _key(rig, frame, pose):
    """Key every bone at `frame`. pose: bone -> (rx, ry, rz) in radians, and 'Bone.loc' -> (x, y, z) offsets in
    the bone's local axes (y is up). Bones left out are at rest, so every clip holds a full pose."""
    for pb in rig.pose.bones:
        pb.rotation_euler = pose.get(pb.name, (0.0, 0.0, 0.0))
        pb.location = pose.get(pb.name + ".loc", (0.0, 0.0, 0.0))
        pb.keyframe_insert("rotation_euler", frame=frame)
        pb.keyframe_insert("location", frame=frame)


def _merge(*poses):
    out = {}
    for p in poses:
        out.update(p)
    return out


def _clips(rig, weapon):
    launcher = weapon == "launcher"
    # how the weapon is carried when not aiming (a launcher stays on the shoulder, tipped up a little)
    carry = {"Weapon": (-0.25, 0, 0)} if launcher else {"Weapon": (0.55, 0.0, -0.35)}
    clips = {}

    # idle: weapon carried, slow breathing, the head looks around a little
    clips["idle"] = [
        (0, _merge(carry, {"Spine": (0.0, 0, 0), "Head": (0, 0, 0)})),
        (30, _merge(carry, {"Spine": (-0.03, 0, 0), "Head": (0.05, 0.25, 0), "Hips.loc": (0, -0.01, 0)})),
        (60, _merge(carry, {"Spine": (0.0, 0, 0), "Head": (0, -0.2, 0)})),
        (90, _merge(carry, {"Spine": (0.0, 0, 0), "Head": (0, 0, 0)})),
    ]

    # walk: one full cycle (two steps) per second
    def stride(swing, knee, lean, bob, frames, arms):
        half = frames // 2
        q = frames // 4

        def step(sign):
            return {
                "ThighL": (-swing * sign, 0, 0), "ThighR": (swing * sign, 0, 0),
                "ShinL": (knee * 0.25 if sign > 0 else knee, 0, 0),
                "ShinR": (knee if sign > 0 else knee * 0.25, 0, 0),
                "Spine": (lean, 0.06 * sign, 0), "Hips": (0, -0.06 * sign, 0),
                "Weapon": (carry["Weapon"][0] + arms * sign * 0.3, carry["Weapon"][1], carry["Weapon"][2]),
            }

        def passing(sign):
            # legs under the body, the swinging knee lifted, body at its highest
            return {
                "ThighL": (-swing * 0.3 * sign, 0, 0), "ThighR": (swing * 0.3 * sign, 0, 0),
                "ShinL": (knee * 1.1 if sign < 0 else 0.1, 0, 0), "ShinR": (knee * 1.1 if sign > 0 else 0.1, 0, 0),
                "Spine": (lean, 0, 0), "Hips.loc": (0, bob, 0), "Weapon": carry["Weapon"],
            }

        return [(0, step(1)), (q, passing(1)), (half, step(-1)), (half + q, passing(-1)), (frames, step(1))]

    clips["walk"] = stride(0.42, 0.55, 0.06, 0.04, 30, 0.08)
    clips["run"] = stride(0.75, 1.25, 0.3, 0.08, 20, 0.15)

    # aim: weapon level (the rest pose), feet apart, leaning into the shot
    stance = {"ThighL": (-0.22, 0, 0.05), "ThighR": (0.2, 0, -0.05), "ShinL": (0.12, 0, 0), "ShinR": (0.25, 0, 0),
              "Hips.loc": (0, -0.03, 0), "Spine": (0.06, 0, 0), "Head": (0.04, 0, 0)}
    aim = dict(stance)
    clips["aim"] = [
        (0, aim),
        (30, _merge(aim, {"Spine": (0.08, 0.02, 0), "Hips.loc": (0, -0.04, 0)})),
        (60, aim),
    ]

    # fire: recoil kick and back (the game plays it on every shot)
    kick = 0.25 if launcher else 0.12
    clips["fire"] = [
        (0, aim),
        (2, _merge(aim, {"Weapon": (-kick, 0, 0), "Spine": (-0.06, 0, 0), "Weapon.loc": (0, 0, -0.06)})),
        (8, aim),
    ]

    # throw: wind the right arm back over the head, then throw forward
    clips["throw"] = [
        (0, _merge(stance, carry)),
        (9, _merge(stance, carry, {"ArmR": (-2.6, 0, 0.3), "Spine": (-0.2, -0.3, 0), "ThighL": (-0.4, 0, 0)})),
        (14, _merge(stance, carry, {"ArmR": (-0.3, 0, 0), "Spine": (0.35, 0.25, 0), "ThighL": (-0.3, 0, 0)})),
        (24, _merge(stance, carry)),
    ]

    # deaths: hold the last frame (the game sinks the body into the ground afterwards)
    clips["die_1"] = [           # shot backwards
        (0, aim),
        (5, {"Root": (-0.25, 0, 0), "Weapon": (-0.9, 0, 0), "Spine": (-0.3, 0, 0), "Head": (-0.4, 0, 0),
             "ThighL": (-0.4, 0, 0)}),
        (18, {"Root": (-1.5, 0, 0), "Weapon": (-1.4, 0, 0.3), "Spine": (-0.1, 0, 0), "Head": (-0.2, 0, 0),
              "ThighL": (-0.5, 0, 0), "ShinL": (0.6, 0, 0)}),
        (24, {"Root": (-1.56, 0, 0), "Weapon": (-1.5, 0, 0.35), "Head": (-0.1, 0.4, 0),
              "ThighL": (-0.45, 0, 0), "ShinL": (0.5, 0, 0)}),
    ]
    clips["die_2"] = [           # knees buckle, falls forward
        (0, aim),
        (8, {"Hips.loc": (0, -0.4, 0), "ThighL": (-1.3, 0, 0), "ThighR": (-1.2, 0, 0), "ShinL": (1.8, 0, 0),
             "ShinR": (1.7, 0, 0), "Spine": (0.4, 0, 0), "Weapon": (0.9, 0, 0), "Head": (0.3, 0, 0)}),
        (20, {"Root": (1.45, 0, 0), "Hips.loc": (0, -0.3, 0), "ThighL": (-0.5, 0, 0), "ThighR": (-0.4, 0, 0),
              "ShinL": (0.6, 0, 0), "ShinR": (0.4, 0, 0), "Spine": (0.1, 0, 0), "Weapon": (1.2, 0, 0),
              "Head": (-0.4, 0.5, 0)}),
        (28, {"Root": (1.52, 0, 0), "Hips.loc": (0, -0.3, 0), "ThighL": (-0.15, 0, 0.1), "ThighR": (-0.05, 0, -0.1),
              "ShinL": (0.25, 0, 0), "ShinR": (0.1, 0, 0), "Weapon": (1.3, 0, 0.4), "Head": (-0.5, 0.6, 0)}),
    ]
    clips["die_3"] = [           # spun round, falls on the side
        (0, aim),
        (8, {"Root": (0, 1.2, -0.3), "Spine": (0, 0.3, -0.3), "Weapon": (-0.5, 0, 0.6), "ThighR": (-0.4, 0, 0),
             "ShinR": (0.5, 0, 0)}),
        (20, {"Root": (0, 1.9, -1.5), "Spine": (0.2, 0.2, -0.1), "Weapon": (0.2, 0, 1.0), "ThighR": (-0.6, 0, 0),
              "ShinR": (0.9, 0, 0), "Head": (0, 0, 0.3)}),
        (26, {"Root": (0, 1.95, -1.57), "Spine": (0.25, 0.2, -0.05), "Weapon": (0.3, 0, 1.1),
              "ThighR": (-0.6, 0, 0), "ShinR": (0.9, 0, 0), "Head": (0, 0, 0.35)}),
    ]

    assert set(clips) == set(CLIPS), "every clip in CLIPS needs keys"
    rig.animation_data_create()
    scene = bpy.context.scene
    scene.render.fps = FPS
    for name, keys in clips.items():
        action = bpy.data.actions.new(name)
        rig.animation_data.action = action
        for frame, pose in keys:
            _key(rig, frame, pose)
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        if hasattr(strip, "action_slot") and len(action.slots):
            strip.action_slot = action.slots[0]
        track.mute = False
        rig.animation_data.action = None
    # leave the rig in its rest (aiming) pose
    for pb in rig.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
