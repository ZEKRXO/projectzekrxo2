"""Builds assets/models/beasts/Boar.glb from Quaternius' CC0 farm-animal pig.

The pig gets ivory tusks, a bristly mane and small eyes (skinned to its own
bones, so they follow every animation), boar materials, and new actions made
on its IK rig: Attack (a gore that tosses the head up), Paw (scrapes the
ground before a charge), Charge (the run with the head held low), HitReact
and Roar.

Run: python -I tools/blender/boar.py -- <Pig.blend> <out.glb>
"""
import math
import sys

import bpy  # noqa: I001  (bpy must load before bmesh)
import bmesh
from mathutils import Quaternion, Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]

bpy.ops.wm.open_mainfile(filepath=SRC)
arm = bpy.data.objects["Armature"]
pig = bpy.data.objects["Pig"]
scene = bpy.context.scene
FPS = scene.render.fps  # 24

# ------------------------------------------------------------------ materials
mats = pig.data.materials
mats[0].name = "Hide"
mats[1].name = "Hooves"


def new_mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1.0)
    return m


m_snout = new_mat("Snout", (0.35, 0.22, 0.2))
m_tusk = new_mat("Tusk", (0.93, 0.88, 0.75))
m_mane = new_mat("Mane", (0.12, 0.09, 0.08))
m_eye = new_mat("Eye", (0.08, 0.02, 0.02))
for m in (m_snout, m_tusk, m_mane, m_eye):
    mats.append(m)
I_SNOUT, I_TUSK, I_MANE, I_EYE = 2, 3, 4, 5

# The flat disc at the front of the snout gets its own material.
for p in pig.data.polygons:
    if all(pig.data.vertices[i].co.y < -4.95 for i in p.vertices):
        p.material_index = I_SNOUT

deps = bpy.context.evaluated_depsgraph_get()
bvh = BVHTree.FromObject(pig, deps)


def surface(origin, direction):
    loc, _n, _i, _d = bvh.ray_cast(Vector(origin), Vector(direction).normalized())
    return loc


# ------------------------------------------------------------------ extras
bm = bmesh.new()
groups = {}          # vertex index -> bone name


def add_tube(path, radii, sides, bone, mat_index, flat=1.0):
    """A tapered tube through path points (radius 0 = pointed tip)."""
    rings = []
    for k, c in enumerate(path):
        c = Vector(c)
        d = (Vector(path[min(k + 1, len(path) - 1)]) - Vector(path[max(k - 1, 0)])).normalized()
        side = d.cross(Vector((0, 0, 1)))
        if side.length < 0.01:
            side = d.cross(Vector((1, 0, 0)))
        side.normalize()
        up = side.cross(d).normalized()
        r = radii[k]
        if r <= 0.0:
            v = bm.verts.new(c)
            groups[v] = bone
            rings.append([v])
            continue
        ring = []
        for s in range(sides):
            a = 2 * math.pi * s / sides
            v = bm.verts.new(c + side * math.cos(a) * r + up * math.sin(a) * r * flat)
            groups[v] = bone
            ring.append(v)
        rings.append(ring)
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for s in range(sides):
            if len(a) == 1:
                f = bm.faces.new((a[0], b[(s + 1) % sides], b[s]))
            elif len(b) == 1:
                f = bm.faces.new((a[s], a[(s + 1) % sides], b[0]))
            else:
                f = bm.faces.new((a[s], a[(s + 1) % sides], b[(s + 1) % sides], b[s]))
            f.material_index = mat_index
    if len(rings[0]) > 1:
        cap = bm.faces.new(list(reversed(rings[0])))
        cap.material_index = mat_index


# Tusks: from the lower sides of the snout, curving out and up.
for sx in (-1.0, 1.0):
    base = Vector((0.42 * sx, -4.72, 2.08))
    path = [base,
            base + Vector((0.14 * sx, -0.22, 0.12)),
            base + Vector((0.27 * sx, -0.38, 0.42)),
            base + Vector((0.3 * sx, -0.4, 0.74)),
            base + Vector((0.24 * sx, -0.34, 0.98))]
    add_tube(path, [0.15, 0.13, 0.1, 0.06, 0.0], 6, "Head", I_TUSK)


def bone_for(y):
    if y < -3.19:
        return "Head"
    if y < -1.7:
        return "Neck"
    if y < -0.7:
        return "Shoulders"
    if y < 0.45:
        return "Torso"
    return "Hips"


# Mane: rows of bristle spikes along the spine, tallest over the shoulders,
# raked back.
for row, (ox, scale) in enumerate(((0.0, 1.0), (-0.32, 0.62), (0.32, 0.62))):
    y = -3.45 if row == 0 else -2.9
    while y < 1.9:
        top = surface((ox, y, 12.0), (0, 0, -1))
        if top is not None:
            t = (y + 3.45) / 5.35
            h = (0.45 + 0.75 * math.sin(math.pi * min(1.0, t * 1.25 + 0.08))) * scale
            base = Vector(top) - Vector((0, 0, 0.12))
            lean = Vector((ox * 0.5, 0.55, 1.0)).normalized()
            tip = base + lean * h
            mid = base + lean * h * 0.5 + Vector((0, 0.04, 0))
            add_tube([base, mid, tip], [0.2 * scale + 0.05, 0.11 * scale + 0.03, 0.0], 4, bone_for(y), I_MANE, 0.45)
        y += 0.36 if row == 0 else 0.48

# Eyes: small dark beads on the sides of the head.
for sx in (-1.0, 1.0):
    p = surface((3.0 * sx, -4.05, 3.12), (-sx, 0, 0))
    if p is None:
        p = Vector((0.75 * sx, -4.05, 3.12))
    c = Vector(p) - Vector((0.05 * sx, 0, 0))
    r = 0.14
    add_tube([c + Vector((0, 0.0, -r)), c + Vector((0, 0, -r * 0.4)), c + Vector((0, 0, r * 0.4)), c + Vector((0, 0, r))],
             [0.0, r * 0.9, r * 0.9, 0.0], 6, "Head", I_EYE)

extra_me = bpy.data.meshes.new("BoarExtras")
bm.to_mesh(extra_me)
# vertex -> bone weights survive bm.to_mesh in index order
order = list(groups.items())
bm.free()
extra = bpy.data.objects.new("BoarExtras", extra_me)
scene.collection.objects.link(extra)
for m in mats:
    extra_me.materials.append(m)
for idx, (_v, bone) in enumerate(order):
    g = extra.vertex_groups.get(bone) or extra.vertex_groups.new(name=bone)
    g.add([idx], 1.0, "REPLACE")
extra.parent = arm
mod = extra.modifiers.new("Armature", "ARMATURE")
mod.object = arm

# Join the extras into the pig so it stays one skinned mesh.
with bpy.context.temp_override(active_object=pig, object=pig, selected_editable_objects=[pig, extra], selected_objects=[pig, extra]):
    bpy.ops.object.join()
pig.name = "Boar"
pig.data.name = "Boar"

# ------------------------------------------------------------------ actions
bones = arm.data.bones
pbones = arm.pose.bones
FWD = Vector((0, -1, 0))
LAT = Vector((1, 0, 0))      # +rotation about this = nose down
UPV = Vector((0, 0, 1))


def sample(action_name):
    """Per-frame local loc/rot of every pose bone in an existing action."""
    act = bpy.data.actions[action_name]
    arm.animation_data.action = act
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    out = []
    for f in range(f0, f1 + 1):
        scene.frame_set(f)
        out.append({pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in pbones})
    return out


def local_rot(name, rots):
    minv = bones[name].matrix_local.to_3x3().inverted()
    q = Quaternion()
    for axis, deg in rots:
        q = Quaternion((minv @ Vector(axis)).normalized(), math.radians(deg)) @ q
    return q


def local_loc(name, off):
    return bones[name].matrix_local.to_3x3().inverted() @ Vector(off)


def make_action(name, keys, base=None, loop=False):
    """keys: list of (frame, {bone: {"rot": [(axis, deg)], "loc": (x, y, z)}}).
    base: optional per-frame samples to layer the offsets onto."""
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    for frame, spec in keys:
        for pb in pbones:
            loc, rot = Vector((0, 0, 0)), Quaternion()
            if base is not None:
                loc, rot = base[frame % len(base)][pb.name]
                loc, rot = loc.copy(), rot.copy()
            s = spec.get(pb.name)
            if s:
                if "rot" in s:
                    rot = local_rot(pb.name, s["rot"]) @ rot
                if "loc" in s:
                    loc = loc + local_loc(pb.name, s["loc"])
            pb.location = loc
            pb.rotation_quaternion = rot
            pb.keyframe_insert("location", frame=frame)
            pb.keyframe_insert("rotation_quaternion", frame=frame)
    act.use_fake_user = True
    return act


REST = {}

# Attack: a gore. Weight back and head down (wind-up), drive forward low,
# toss the tusks up through the target, settle.  Impact ~ frame 10.
make_action("Attack", [
    (0, REST),
    (6, {"Body": {"loc": (0, 0.55, -0.25)},
         "Shoulders": {"rot": [(LAT, 6)]},
         "Neck": {"rot": [(LAT, 18)]}, "Head": {"rot": [(LAT, 16)]}}),
    (9, {"Body": {"loc": (0, -0.95, -0.2)},
         "Shoulders": {"rot": [(LAT, 4)]},
         "Neck": {"rot": [(LAT, 24)]}, "Head": {"rot": [(LAT, 10)]},
         "BackFoot.R": {"loc": (0, -0.25, 0.0)}, "BackFoot.L": {"loc": (0, -0.25, 0.0)}}),
    (11, {"Body": {"loc": (0, -1.15, 0.12)},
          "Shoulders": {"rot": [(LAT, -6)]},
          "Neck": {"rot": [(LAT, -26)]}, "Head": {"rot": [(LAT, -18), (UPV, 6)]},
          "FrontFoot.R": {"loc": (0, -0.3, 0.35)},
          "BackFoot.R": {"loc": (0, -0.35, 0.0)}, "BackFoot.L": {"loc": (0, -0.35, 0.0)}}),
    (15, {"Body": {"loc": (0, -0.6, 0.0)},
          "Neck": {"rot": [(LAT, -10)]}, "Head": {"rot": [(LAT, -6)]},
          "FrontFoot.R": {"loc": (0, -0.3, 0.0)},
          "BackFoot.R": {"loc": (0, -0.35, 0.0)}, "BackFoot.L": {"loc": (0, -0.35, 0.0)}}),
    (24, REST),
])

# Paw: head low, the right forefoot scrapes back twice (charge wind-up).
paw_down = {"Body": {"loc": (0, 0.3, -0.25)}, "Neck": {"rot": [(LAT, 22)]}, "Head": {"rot": [(LAT, 10)]}}


def paw(foot_off):
    d = {k: v for k, v in paw_down.items()}
    d["FrontFoot.R"] = {"loc": foot_off}
    return d


make_action("Paw", [
    (0, REST),
    (5, paw((0, -0.35, 0.45))),
    (9, paw((0, 0.55, 0.05))),
    (13, paw((0, -0.35, 0.45))),
    (17, paw((0, 0.55, 0.05))),
    (21, paw((0, 0.0, 0.0))),
    (24, paw((0, 0.0, 0.0))),
])

# Charge: the run with the head held low and the body dipped.
run = sample("Run")
make_action("Charge", [(f, {"Neck": {"rot": [(LAT, 20)]}, "Head": {"rot": [(LAT, 8)]},
                           "Body": {"loc": (0, 0, -0.15)}}) for f in range(len(run))], base=run)

# HitReact: knocked back, head jerks up and to the side.
make_action("HitReact", [
    (0, REST),
    (3, {"Body": {"loc": (0, 0.45, 0.1)}, "Shoulders": {"rot": [(FWD, 7)]},
         "Neck": {"rot": [(LAT, -16), (UPV, 10)]}, "Head": {"rot": [(LAT, -8)]}}),
    (10, REST),
])

# Roar: rear back and squeal, head high.
make_action("Roar", [
    (0, REST),
    (8, {"Body": {"loc": (0, 0.5, 0.35)}, "Shoulders": {"rot": [(LAT, -10)]},
         "Neck": {"rot": [(LAT, -30)]}, "Head": {"rot": [(LAT, -20)]},
         "FrontFoot.R": {"loc": (0, 0.2, 0.6)}, "FrontFoot.L": {"loc": (0, 0.2, 0.6)}}),
    (16, {"Body": {"loc": (0, 0.45, 0.3)}, "Shoulders": {"rot": [(LAT, -8)]},
          "Neck": {"rot": [(LAT, -26), (UPV, 8)]}, "Head": {"rot": [(LAT, -22)]},
          "FrontFoot.R": {"loc": (0, 0.2, 0.5)}, "FrontFoot.L": {"loc": (0, 0.2, 0.55)}}),
    (22, {"Body": {"loc": (0, 0.0, -0.1)}, "Neck": {"rot": [(LAT, 6)]}}),
    (30, REST),
])

arm.animation_data.action = None
for pb in pbones:
    pb.location = (0, 0, 0)
    pb.rotation_quaternion = (1, 0, 0, 0)

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=True,
                          export_animation_mode="ACTIONS", export_force_sampling=True,
                          export_yup=True, export_apply=False)
print("wrote", OUT)
