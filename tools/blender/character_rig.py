"""Builds SPIRE's rigged character: an armature plus the skinned body and
outfit meshes from the character kit, exported as one glTF.

Run with Blender 4.2+ (tested 5.3):
    blender --background --python tools/blender/character_rig.py
or with the `bpy` Python module:
    python tools/blender/character_rig.py

The head, hair, face and weapons stay rigid (character_parts.glb) and ride on
the head and hand bones in Godot. Everything that bends (torso, arms, legs,
coat tails, skirts) is skinned here with smooth weights at the joints, so
elbows, knees and the waist bend cleanly. Animation is done in Godot
(scripts/world/anim_*.gd), which keeps attack timing tied to gameplay.

Coordinates are written in Godot space (Y up, the character faces -Z) and
converted on the way in, like the other kit scripts.
"""

import math
import os
import sys

import bpy  # noqa: I001 (bpy must load before bmesh/mathutils)
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import character_parts as cp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "assets", "models", "character_rig.glb")

G2B = cp.G2B
B2G = G2B.inverted()

# Bone: (head, tail, parent) in Godot space. Rest pose: arms hanging down.
BONES = {
    "hips": ((0, 0.92, 0), (0, 1.0, 0), None),
    "spine": ((0, 0.98, 0), (0, 1.2, 0), "hips"),
    "chest": ((0, 1.2, 0), (0, 1.46, 0), "spine"),
    "neck": ((0, 1.48, 0), (0, 1.56, 0), "chest"),
    "head": ((0, 1.56, 0), (0, 1.78, 0), "neck"),
    "arm_r": ((0.25, 1.46, 0), (0.25, 1.19, 0), "chest"),
    "fore_r": ((0.25, 1.19, 0), (0.25, 0.99, 0), "arm_r"),
    "hand_r": ((0.25, 0.99, 0), (0.25, 0.9, 0), "fore_r"),
    "arm_l": ((-0.25, 1.46, 0), (-0.25, 1.19, 0), "chest"),
    "fore_l": ((-0.25, 1.19, 0), (-0.25, 0.99, 0), "arm_l"),
    "hand_l": ((-0.25, 0.99, 0), (-0.25, 0.9, 0), "fore_l"),
    "thigh_r": ((0.1, 0.92, 0), (0.1, 0.48, 0), "hips"),
    "shin_r": ((0.1, 0.48, 0), (0.1, 0.1, 0), "thigh_r"),
    "foot_r": ((0.1, 0.1, 0), (0.1, 0.03, -0.11), "shin_r"),
    "thigh_l": ((-0.1, 0.92, 0), (-0.1, 0.48, 0), "hips"),
    "shin_l": ((-0.1, 0.48, 0), (-0.1, 0.1, 0), "thigh_l"),
    "foot_l": ((-0.1, 0.1, 0), (-0.1, 0.03, -0.11), "shin_l"),
}

CHEST_PIVOT = Vector((0, 0.96, 0))
HIPS_PIVOT = Vector((0, 0.92, 0))
ARM_PIVOT = Vector((0.25, 1.46, 0))
LEG_PIVOT = Vector((0.1, 0.92, 0))


def s(a, b, x):
    """Smoothstep from a to b (works for a > b too)."""
    if a == b:
        return 1.0 if x >= a else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ weights
# Each returns {bone: weight} for a vertex at Godot-space position p.

def w_torso(p):
    y = p.y - CHEST_PIVOT.y
    hips = s(0.07, -0.02, y)
    chest = s(0.16, 0.3, y)
    neck = s(0.57, 0.65, y)
    w = {"hips": hips, "chest": chest * (1 - neck), "neck": neck}
    w["spine"] = max(0.0, 1.0 - hips - chest)
    return w


def w_chest_only(p):
    y = p.y - CHEST_PIVOT.y
    neck = s(0.6, 0.68, y) * 0.5
    return {"chest": 1.0 - neck, "neck": neck}


def w_belt(p):
    return {"hips": 0.65, "spine": 0.35}


def w_pelvis(p):
    y = p.y - HIPS_PIVOT.y
    side = "r" if p.x > 0 else "l"
    k = s(-0.03, -0.14, y) * s(0.015, 0.09, abs(p.x)) * 0.75
    spine = s(0.05, 0.1, y) * 0.4
    return {"hips": 1.0 - k - spine, "thigh_" + side: k, "spine": spine}


def w_skirt(depth, strength):
    def f(p):
        y = p.y - HIPS_PIVOT.y
        d = s(0.0, -depth, y) * strength
        if p.z > 0.0:
            d *= 0.55       # the back follows the legs less
        r = max(0.0, min(1.0, 0.5 + p.x / 0.26))
        return {"hips": 1.0 - d, "thigh_r": d * r, "thigh_l": d * (1 - r)}
    return f


def w_arm(side):
    def f(p):
        y = p.y - ARM_PIVOT.y
        fore = s(-0.235, -0.305, y)
        hand = s(-0.45, -0.49, y)
        chest = s(-0.0, 0.06, y) * 0.45
        w = {"chest": chest, "arm_" + side: (1 - fore) * (1 - chest), "fore_" + side: fore * (1 - hand),
             "hand_" + side: hand}
        return w
    return f


def w_pauldron(side):
    def f(p):
        y = p.y - ARM_PIVOT.y
        chest = s(0.02, 0.09, y) * 0.35
        return {"chest": chest, "arm_" + side: 1.0 - chest}
    return f


def w_leg(side):
    def f(p):
        y = p.y - LEG_PIVOT.y
        hips = s(-0.03, 0.05, y) * 0.5
        shin = s(-0.39, -0.48, y)
        foot = s(-0.79, -0.85, y)
        if y < -0.76 and p.z < -0.035:
            foot = max(foot, s(-0.035, -0.07, p.z))
        w = {"hips": hips, "thigh_" + side: (1 - shin) * (1 - hips), "shin_" + side: shin * (1 - foot),
             "foot_" + side: foot}
        return w
    return f


# ------------------------------------------------------------------ assembly

def bake(ob):
    """Apply modifiers and return a plain mesh object."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    name = ob.name
    bpy.data.objects.remove(ob)
    new = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(new)
    return new


def place(ob, offset, mirror=False):
    me = ob.data
    if mirror:
        me.transform(B2G)
        me.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
        me.flip_normals()
        me.transform(G2B)
    me.transform(G2B @ Matrix.Translation(offset) @ B2G)


def weigh(ob, fn):
    for v in ob.data.vertices:
        p = B2G @ v.co
        w = fn(p)
        total = sum(max(x, 0.0) for x in w.values())
        if total <= 0:
            continue
        for bone, x in w.items():
            if x <= 1e-4:
                continue
            vg = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
            vg.add([v.index], x / total, "REPLACE")


def join(objs, name):
    for o in objs:
        o.select_set(False)
    base = objs[0]
    if len(objs) > 1:
        with bpy.context.temp_override(active_object=base, selected_editable_objects=objs, object=base):
            bpy.ops.object.join()
    base.name = name
    base.data.name = name
    return base


def part(builder, offset, fn, mirror=False):
    ob = bake(builder())
    place(ob, offset, mirror)
    weigh(ob, fn)
    return ob


def pair(builder, name, pivot, fn_side, mirror_builder=None):
    r = part(builder, pivot, fn_side("r"))
    left_builder = mirror_builder or builder
    l = part(left_builder, Vector((-pivot.x, pivot.y, pivot.z)), fn_side("l"), mirror=mirror_builder is None)
    return join([r, l], name)


def build_armature():
    arm_data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head, tail, parent) in BONES.items():
        b = arm_data.edit_bones.new(name)
        b.head = G2B @ Vector(head)
        b.tail = G2B @ Vector(tail)
        b.roll = 0.0
    for name, (head, tail, parent) in BONES.items():
        if parent:
            arm_data.edit_bones[name].parent = arm_data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    meshes = []
    # Torso and its outfit layers (chest space)
    for builder, fn in ((cp.build_torso, w_torso), (cp.build_chest_skin, w_torso), (cp.build_collar, w_chest_only),
                        (cp.build_lapels, w_torso), (cp.build_sash, w_torso), (cp.build_breastplate, w_torso)):
        meshes.append(part(builder, CHEST_PIVOT, fn))
    # Hips space
    for builder, fn in ((cp.build_pelvis, w_pelvis), (cp.build_belt, w_belt),
                        (cp.build_coat_tails, w_skirt(0.55, 0.7)), (cp.build_coat_hem, w_skirt(0.55, 0.7)),
                        (cp.build_skirt, w_skirt(0.27, 0.8)), (cp.build_faulds, w_skirt(0.2, 0.75))):
        meshes.append(part(builder, HIPS_PIVOT, fn))
    # Arms (both sides joined into one mesh per layer)
    meshes.append(pair(lambda: cp.build_arm("arm_upper", fore=False), "arm_upper", ARM_PIVOT, w_arm))
    meshes.append(pair(lambda: cp.build_arm("arm_fore", fore=True), "arm_fore", ARM_PIVOT, w_arm))
    meshes.append(pair(cp.build_cuff, "cuff", ARM_PIVOT, w_arm))
    meshes.append(pair(lambda: cp.build_pauldron("pauldron"), "pauldron", ARM_PIVOT, w_pauldron))
    meshes.append(pair(lambda: cp.build_pauldron("pauldron_armour", True), "pauldron_armour", ARM_PIVOT, w_pauldron))
    meshes.append(pair(lambda: cp.build_hand("hand_r", False), "hands", ARM_PIVOT, w_arm,
                       mirror_builder=lambda: cp.build_hand("hand_l", True)))
    # Legs
    meshes.append(pair(lambda: cp.build_leg("thigh", "thigh"), "thigh", LEG_PIVOT, w_leg))
    meshes.append(pair(lambda: cp.build_leg("shin", "shin"), "shin", LEG_PIVOT, w_leg))
    meshes.append(pair(cp.build_boot, "boot", LEG_PIVOT, w_leg))

    arm = build_armature()
    for ob in meshes:
        ob.parent = arm
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=False, export_yup=True,
                              export_materials="NONE", export_texcoords=False, export_animations=False,
                              export_skins=True)
    print("exported", OUT, len(meshes), "skinned parts,", len(BONES), "bones")


if __name__ == "__main__":
    main()
