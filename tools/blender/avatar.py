"""Builds the player avatars: assets/models/avatar_f.glb and avatar_m.glb.

Each avatar is a body skinned to the 65-bone UE-style skeleton that
Quaternius' Universal Animation Library uses, so every clip in
assets/anim/humanoid_*.res plays on it. The bodies come from Quaternius'
Universal Base Characters (CC0); everything else is built here:

* the realistic head is cut away and replaced by an anime head (face drawn
  by shaders/face.gdshader through the head's UVs) and six hair styles,
* every outfit piece is a shell grown out of the body (so it bends exactly
  like the skin under it) or a skirt/coat-tail lofted from the waist,
* every body face carries a region id in its vertex colour so the game can
  hide skin that an outfit covers.

Run (Blender 4.2+ or the `bpy` module, tested with bpy 5.3):
    python tools/blender/avatar.py <folder with Superhero_*_FullBody.gltf>
"""

import math
import os
import sys

import bpy  # noqa: I001 (bpy must load before bmesh/mathutils)
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import character_parts as cp  # noqa: E402  (hair builders, Part)

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT_DIR = os.path.join(ROOT, "assets", "models")

# ------------------------------------------------------------------ regions

# Region ids (vertex colour red = (id + 0.5) / 16). The game hides a region by
# setting its bit in the body material's hide mask.
NECK, CHEST, BELLY, HIPS, UPPERARM, FOREARM_A, FOREARM_B, HANDS, THIGH_A, THIGH_B, CALF_A, CALF_B, FEET = range(13)

FINGERS = ("thumb", "index", "middle", "ring", "pinky")


def region_of(bone, t):
    """Region for a point mostly driven by `bone`, t = 0..1 along that bone."""
    if bone.startswith("neck") or bone == "Head":
        return NECK
    if bone == "spine_03" or bone.startswith("clavicle"):
        return CHEST
    if bone.startswith("spine"):
        return BELLY
    if bone == "pelvis" or bone == "root":
        return HIPS
    if bone.startswith("upperarm"):
        return UPPERARM
    if bone.startswith("lowerarm"):
        return FOREARM_A if t < 0.5 else FOREARM_B
    if bone.startswith("hand") or bone.split("_")[0] in FINGERS:
        return HANDS
    if bone.startswith("thigh"):
        return THIGH_A if t < 0.5 else THIGH_B
    if bone.startswith("calf"):
        return CALF_A if t < 0.5 else CALF_B
    return FEET


# ------------------------------------------------------------------ helpers

class Body:
    """The imported base body and its armature, with weight lookups."""

    def __init__(self, path, sex):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=path)
        self.sex = sex
        self.arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
        self.arm.name = "Armature"
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        self.body = max(meshes, key=lambda o: len(o.data.vertices))
        for o in meshes:
            if o != self.body:
                bpy.data.objects.remove(o, do_unlink=True)
        self.body.name = "body"
        self.body.data.name = "body"
        self.body.data.materials.clear()
        for o in bpy.data.objects:
            o.select_set(False)
        self.groups = [g.name for g in self.body.vertex_groups]
        self.bones = {b.name: (self.arm.matrix_world @ b.head_local, self.arm.matrix_world @ b.tail_local)
                      for b in self.arm.data.bones}
        self.head_m = self.arm.matrix_world @ self.arm.data.bones["Head"].matrix_local

    def t_along(self, bone, p):
        h, tl = self.bones[bone]
        d = tl - h
        L2 = d.length_squared
        if L2 < 1e-9:
            return 0.0
        return max(0.0, min(1.0, (p - h).dot(d) / L2))


def weights_of(bm, groups):
    dl = bm.verts.layers.deform.active
    out = {}
    for v in bm.verts:
        out[v.index] = {groups[i]: w for i, w in v[dl].items()}
    return out


def dominant(wmap):
    best, bw = "root", -1.0
    for g, w in wmap.items():
        if w > bw:
            best, bw = g, w
    return best


def new_object(name, me, body):
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for g in body.groups:
        ob.vertex_groups.new(name=g)
    ob.parent = body.arm
    return ob


def add_armature(ob, body):
    """Armature last, after any solidify, so the shell thickness bends too."""
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = body.arm
    return ob


def face_region(body, bm, wts, f):
    acc = {}
    for v in f.verts:
        for g, w in wts[v.index].items():
            acc[g] = acc.get(g, 0.0) + w
    bone = dominant(acc)
    c = f.calc_center_median()
    return region_of(bone, body.t_along(bone, c) if bone in body.bones else 0.0)


def smooth(bm, verts, iters, factor=0.5):
    for _ in range(iters):
        bmesh.ops.smooth_vert(bm, verts=verts, factor=factor, use_axis_x=True, use_axis_y=True, use_axis_z=True)


def set_region_colors(me, face_regions):
    """Face-corner colour: red holds the region id."""
    for ca in list(me.color_attributes):
        me.color_attributes.remove(ca)
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for poly in me.polygons:
        r = (face_regions.get(poly.index, 0) + 0.5) / 16.0
        for li in poly.loop_indices:
            attr.data[li].color = (r, 0.0, 0.0, 1.0)
    me.color_attributes.active_color = attr
    me.color_attributes.render_color_index = me.color_attributes.active_color_index


# ------------------------------------------------------------------ body

# Radial slimming per bone (toward the bone's axis): the base bodies are
# athletic, the anime look is slender. Unlisted bones keep their girth.
SLIM = {
    "m": {"upperarm": 0.8, "lowerarm": 0.84, "hand": 0.9, "thumb": 0.9, "index": 0.9, "middle": 0.9, "ring": 0.9,
          "pinky": 0.9, "clavicle": 0.88, "spine_03": 0.9, "spine_02": 0.9, "spine_01": 0.92, "thigh": 0.92,
          "calf": 0.9, "neck": 0.88, "pelvis": 0.95},
    "f": {"upperarm": 0.92, "lowerarm": 0.94, "thigh": 0.97, "calf": 0.96, "spine_02": 0.97},
}


def closest_on_bone(body, bone, p):
    h, t = body.bones[bone]
    return h.lerp(t, body.t_along(bone, p))


def slim(body, bm, wts):
    table = SLIM[body.sex]
    moved = {}
    for v in bm.verts:
        acc = Vector((0, 0, 0))
        tot = 0.0
        for g, w in wts[v.index].items():
            if w < 0.01 or g not in body.bones:
                continue
            k = 1.0
            for pref, kk in table.items():
                if g.startswith(pref):
                    k = kk
                    break
            c = closest_on_bone(body, g, v.co)
            acc += (c + (v.co - c) * k) * w
            tot += w
        if tot > 0:
            moved[v] = acc / tot
    for v, p in moved.items():
        v.co = p
    # Soften sculpted muscle detail (not hands or feet).
    soft = [v for v in bm.verts if not v.is_boundary and
            region_of(dominant(wts[v.index]), 0.5) not in (HANDS, FEET)]
    smooth(bm, soft, 3 if body.sex == "m" else 1, 0.35)


def prepare_body(body):
    """Cut off the head, slim the body to anime proportions, tag regions."""
    me = body.body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    wts = weights_of(bm, body.groups)
    slim(body, bm, wts)
    head_z = body.bones["Head"][0].z
    kill = [v for v in bm.verts if wts[v.index].get("Head", 0.0) > 0.35 or v.co.z > head_z + 0.035]
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.verts.ensure_lookup_table()
    # Anime necks are slender: pull neck verts toward the neck's axis.
    nh, nt = body.bones["neck_01"]
    for v in bm.verts:
        w = wts[v.index].get("neck_01", 0.0) + wts[v.index].get("Head", 0.0)
        if w > 0.05 and v.co.z > nh.z - 0.06:
            t = body.t_along("neck_01", v.co)
            axis = nh.lerp(nt, t)
            off = v.co - axis
            off.z = 0.0
            k = 1.0 - 0.16 * min(w * 1.5, 1.0)
            v.co = axis + off * k + Vector((0, 0, v.co.z - axis.z))
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.update()
    # Region tags
    bm = bmesh.new()
    bm.from_mesh(me)
    wts = weights_of(bm, body.groups)
    regions = {f.index: face_region(body, bm, wts, f) for f in bm.faces}
    bm.free()
    set_region_colors(me, regions)
    for p in me.polygons:
        p.use_smooth = True
    while len(me.uv_layers) > 0:
        me.uv_layers.remove(me.uv_layers[0])
    return regions


# ------------------------------------------------------------------ shells

def shell(body, name, pick, offset, smooth_iters=3, solid=0.003, keep=None, fatten=None):
    """A garment grown from the body faces `pick(region, face) -> bool` picks,
    pushed out by `offset` along the normals and smoothed so muscles and
    toes melt into cloth. `fatten(v) -> extra offset` shapes it further."""
    me = body.body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    wts = weights_of(bm, body.groups)
    drop = []
    for f in bm.faces:
        reg = face_region(body, bm, wts, f)
        if not pick(reg, f, body):
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    skin = {v: (v.co.copy(), v.normal.copy()) for v in bm.verts}
    inner = [v for v in bm.verts if not v.is_boundary]
    smooth(bm, inner, smooth_iters, 0.5)
    bm.normal_update()
    for v in bm.verts:
        extra = fatten(v) if fatten else 0.0
        v.co += v.normal * (offset + extra)
    # Second light smoothing pass so the pushed shell stays even.
    smooth(bm, [v for v in bm.verts if not v.is_boundary], 1, 0.35)
    # Smoothing pulls a shell in over bulges (deltoids, calves): never let it
    # sink closer than 80% of the offset to the skin it was grown from.
    for v in bm.verts:
        p0, n0 = skin[v]
        d = (v.co - p0).dot(n0)
        need = offset * 0.8
        if d < need:
            v.co += n0 * (need - d)
    m2 = bpy.data.meshes.new(name)
    bm.to_mesh(m2)
    bm.free()
    for p in m2.polygons:
        p.use_smooth = True
    for ca in list(m2.color_attributes):
        m2.color_attributes.remove(ca)
    ob = new_object(name, m2, body)
    if solid > 0:
        s = ob.modifiers.new("solid", "SOLIDIFY")
        s.thickness = solid
        s.offset = -1.0
        s.use_rim = True
    add_armature(ob, body)
    return ob


def in_regions(*regs):
    return lambda reg, f, body: reg in regs


def bone_t_face(body, f, bone):
    return body.t_along(bone, f.calc_center_median())


def side_bone(f, base):
    return base + ("_l" if f.calc_center_median().x > 0 else "_r")


# ------------------------------------------------------------------ lofted cloth

def ring_extent(body, z, band=0.03, max_x=0.3):
    """Half-width (x) and front/back depth (y) of the body around height z,
    ignoring anything further than max_x from the centre line (arms)."""
    xs, ys = [], []
    for v in body.body.data.vertices:
        if abs(v.co.z - z) < band and abs(v.co.x) < max_x:
            xs.append(abs(v.co.x))
            ys.append(v.co.y)
    if not xs:
        return 0.15, -0.1, 0.1
    return max(xs), min(ys), max(ys)


def loft_skirt(body, name, z_top, z_bottom, flare, arc=None, rings=10, segs=40, front_slit=0.0, thigh_follow=0.6,
               calf_follow=0.0, offset=0.02, wavy=0.0):
    """A skirt/robe/coat-tail loft from the waist down. arc=(a0, a1) degrees
    (0 = back, 180 = front) makes an open panel. Weights: pelvis at the top,
    shading into the nearer thigh (and calf for long robes) toward the hem."""
    bm = bmesh.new()
    hw, ymin, ymax = ring_extent(body, z_top)
    cy = (ymin + ymax) * 0.5
    rows = []
    dl = bm.verts.layers.deform.verify()
    gi = {g: i for i, g in enumerate(body.groups)}
    hip_w, hip_ymin, hip_ymax = ring_extent(body, body.bones["pelvis"][0].z - 0.06, 0.05)
    for i in range(rings + 1):
        t = i / rings
        z = z_top + (z_bottom - z_top) * t
        # Follow the hips' width near the top, then flare out.
        if z > body.bones["pelvis"][0].z - 0.1:
            w, y0, y1 = ring_extent(body, z, 0.025)
        else:
            w, y0, y1 = hip_w, hip_ymin, hip_ymax
        grow = flare * t ** 1.4
        rx = max(w, hip_w * (0.9 if z > z_top - 0.08 else 1.0)) + offset + grow
        ry0 = (cy - y0) + offset + grow * 0.9
        ry1 = (y1 - cy) + offset + grow * 0.9
        row = []
        count = segs if arc is None else segs + 1
        for k in range(count):
            if arc is None:
                a = 2 * math.pi * k / segs
            else:
                a = math.radians(arc[0] + (arc[1] - arc[0]) * k / segs)
            # a = 0 at the back (+y), pi at the front (-y)
            sx, cyv = math.sin(a), math.cos(a)
            wob = 1.0 + wavy * t * math.sin(a * 9.0)
            x = sx * rx * wob
            y = cy + (cyv * (ry1 if cyv > 0 else ry0)) * wob
            v = bm.verts.new((x, y, z))
            # Weights
            f_th = thigh_follow * (t ** 0.9)
            f_ca = calf_follow * max(0.0, (t - 0.55) / 0.45) ** 1.2
            side = max(-1.0, min(1.0, x / max(rx, 1e-3) * 1.4))
            wl = 0.5 + 0.5 * side
            wr = 1.0 - wl
            w_pel = max(0.0, 1.0 - f_th - f_ca)
            v[dl][gi["pelvis"]] = w_pel
            if f_th > 0:
                v[dl][gi["thigh_l"]] = f_th * wl
                v[dl][gi["thigh_r"]] = f_th * wr
            if f_ca > 0:
                v[dl][gi["calf_l"]] = f_ca * wl
                v[dl][gi["calf_r"]] = f_ca * wr
            row.append(v)
        rows.append(row)
    closed = arc is None
    for i in range(rings):
        a, b = rows[i], rows[i + 1]
        n = len(a) if closed else len(a) - 1
        for k in range(n):
            k2 = (k + 1) % len(a)
            bm.faces.new((a[k], b[k], b[k2], a[k2]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = new_object(name, me, body)
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.006
    s.offset = 0.0
    s.use_rim = True
    add_armature(ob, body)
    return ob


def ring_band(body, name, z, height, offset, bone_weights, segs=40, bulge=0.0, z_band=0.03, y_shift=0.0, max_x=0.3):
    """A belt / collar / cuff style band hugging the body around height z."""
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    gi = {g: i for i, g in enumerate(body.groups)}
    rows = []
    for j, dz in enumerate((-height * 0.5, 0.0, height * 0.5)):
        w, y0, y1 = ring_extent(body, z + dz, z_band, max_x)
        cy = (y0 + y1) * 0.5 + y_shift
        ry0, ry1 = cy - y0, y1 - cy
        row = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            sx, cyv = math.sin(a), math.cos(a)
            o = offset + (bulge if j == 1 else 0.0)
            x = sx * (w + o)
            y = cy + cyv * ((ry1 if cyv > 0 else ry0) + o)
            v = bm.verts.new((x, y, z + dz))
            for g, wv in bone_weights.items():
                v[dl][gi[g]] = wv
            row.append(v)
        rows.append(row)
    for i in range(2):
        a, b = rows[i], rows[i + 1]
        for k in range(segs):
            k2 = (k + 1) % segs
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = new_object(name, me, body)
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.008
    s.offset = 0.0
    s.use_rim = True
    add_armature(ob, body)
    return ob


def limb_ring(body, name, bone, t, radius_add, length, segs=20, bulge=0.004):
    """A cuff around a limb bone at t (0..1), weighted fully to that bone."""
    h, tl = body.bones[bone]
    axis = (tl - h).normalized()
    c = h.lerp(tl, t)
    # Limb radius: mean distance of nearby body verts to the axis.
    ds = []
    for v in body.body.data.vertices:
        rel = v.co - c
        along = rel.dot(axis)
        if abs(along) < 0.025:
            radial = rel - axis * along
            ds.append(radial.length)
    r = (sum(ds) / len(ds) if ds else 0.04) + radius_add
    up = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((0, 1, 0))
    s1 = axis.cross(up).normalized()
    s2 = axis.cross(s1).normalized()
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    gi = {g: i for i, g in enumerate(body.groups)}
    rows = []
    for j, d in enumerate((-length * 0.5, 0.0, length * 0.5)):
        row = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            rr = r + (bulge if j == 1 else 0.0)
            p = c + axis * d + (s1 * math.cos(a) + s2 * math.sin(a)) * rr
            v = bm.verts.new(p)
            v[dl][gi[bone]] = 1.0
            row.append(v)
        rows.append(row)
    for i in range(2):
        a, b = rows[i], rows[i + 1]
        for k in range(segs):
            k2 = (k + 1) % segs
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = new_object(name, me, body)
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.006
    s.use_rim = True
    add_armature(ob, body)
    return ob


def dome(body, name, bone, t, size, lift, out_dir, tilt=0.0, segs=16, rings=6, plates=1):
    """Rigid shoulder plate(s): a squashed half-shell over a bone point."""
    h, tl = body.bones[bone]
    c = h.lerp(tl, t)
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    gi = {g: i for i, g in enumerate(body.groups)}
    axis = (tl - h).normalized()
    for pi in range(plates):
        sc = 1.0 - pi * 0.18
        off = Vector((0, 0, -pi * size[2] * 0.55)) + axis * (pi * 0.02)
        grid = []
        for i in range(rings + 1):
            el = math.radians(90.0 * i / rings)   # 0 = rim, 90 = top
            row = []
            for k in range(segs + 1):
                az = math.radians(-100 + 200 * k / segs)
                x = math.cos(el) * math.sin(az) * size[0] * sc
                y = math.cos(el) * math.cos(az) * size[1] * sc
                z = math.sin(el) * size[2] * sc
                local = Vector((x, -y, z))
                local = Matrix.Rotation(math.radians(tilt), 3, "Y") @ local
                p = c + out_dir * lift + local + off
                v = bm.verts.new(p)
                v[dl][gi[bone]] = 1.0
                row.append(v)
            grid.append(row)
        for i in range(rings):
            for k in range(segs):
                bm.faces.new((grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = new_object(name, me, body)
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.008
    s.use_rim = True
    add_armature(ob, body)
    return ob


# ------------------------------------------------------------------ outfits

def build_outfits(body):
    B = body.bones
    female = body.sex == "f"
    waist_z = B["spine_01"][0].z + 0.02
    knee_z = B["calf_l"][0].z
    ankle_z = B["foot_l"][0].z
    hip_z = B["pelvis"][0].z

    # --- shared pieces
    def sleeve_to(t_end):
        def pick(reg, f, body):
            if reg in (CHEST, BELLY, UPPERARM, FOREARM_A):
                return True
            if reg == FOREARM_B:
                return bone_t_face(body, f, side_bone(f, "lowerarm")) < t_end
            return False
        return pick

    # Long-sleeved shirt (under coats and armour)
    shell(body, "shirt", sleeve_to(0.92), 0.004, smooth_iters=4)
    # Short-sleeved tunic top: sleeves to mid upper arm
    shell(body, "tunic", lambda reg, f, b: reg in (CHEST, BELLY) or
          (reg == UPPERARM and bone_t_face(b, f, side_bone(f, "upperarm")) < 0.55), 0.006, smooth_iters=4)
    # Coat body: thicker, sleeves to the wrist
    shell(body, "coat", sleeve_to(0.97), 0.011, smooth_iters=6,
          fatten=lambda v: 0.004 if v.co.z < waist_z else 0.0)
    # Robe top: loose sleeves that flare toward the wrist
    def robe_fat(v):
        for side in ("_l", "_r"):
            h, tl = B["lowerarm" + side]
            if (v.co - h).length < (tl - h).length + 0.05 and abs(v.co.x) > abs(h.x) - 0.02:
                t = body.t_along("lowerarm" + side, v.co)
                return 0.004 + 0.03 * t * t
        return 0.006 if v.co.z < waist_z else 0.002
    shell(body, "robe", sleeve_to(1.0), 0.008, smooth_iters=6, fatten=robe_fat)

    # Trousers: hips to ankle
    shell(body, "pants", in_regions(HIPS, THIGH_A, THIGH_B, CALF_A, CALF_B), 0.005, smooth_iters=4,
          fatten=lambda v: 0.003 if v.co.z < knee_z else 0.0)
    # Boots: foot + lower calf, chunky and toe-less
    def boot_pick(reg, f, b):
        if reg == FEET:
            return True
        if reg in (CALF_A, CALF_B):
            return bone_t_face(b, f, side_bone(f, "calf")) > 0.38
        return False
    shell(body, "boots", boot_pick, 0.012, smooth_iters=10,
          fatten=lambda v: 0.006 if v.co.z < ankle_z + 0.03 else 0.002)
    # Gloves and fingerless wraps
    shell(body, "gloves", in_regions(HANDS), 0.0025, smooth_iters=1, solid=0.0)
    def bracer_pick(reg, f, b):
        if reg == FOREARM_B:
            return bone_t_face(b, f, side_bone(f, "lowerarm")) > 0.6
        return False
    shell(body, "bracers", bracer_pick, 0.014, smooth_iters=3)
    # Breastplate: chest and belly, rigid-looking thick shell
    shell(body, "breastplate", lambda reg, f, b: reg in (CHEST, BELLY) and f.calc_center_median().z > waist_z - 0.03,
          0.022, smooth_iters=12)
    # Greaves over the shins
    def greave_pick(reg, f, b):
        if reg in (CALF_A, CALF_B):
            c = f.calc_center_median()
            t = bone_t_face(b, f, side_bone(f, "calf"))
            return 0.12 < t < 0.75 and c.y < b.bones[side_bone(f, "calf")][0].y + 0.02
        return False
    shell(body, "greaves", greave_pick, 0.02, smooth_iters=6)

    # --- lofted pieces
    loft_skirt(body, "coat_tails", waist_z - 0.02, knee_z - 0.04, 0.10, arc=(-150, 150), thigh_follow=0.75, wavy=0.0)
    loft_skirt(body, "tunic_skirt", waist_z - 0.02, hip_z - 0.26, 0.08, thigh_follow=0.88, wavy=0.04, offset=0.03)
    loft_skirt(body, "robe_skirt", waist_z - 0.02, ankle_z + 0.03, 0.2, thigh_follow=0.55, calf_follow=0.25, wavy=0.03)

    # --- bands and plates
    ring_band(body, "belt", waist_z - 0.035, 0.045, 0.02, {"pelvis": 0.6, "spine_01": 0.4}, bulge=0.004)
    ring_band(body, "sash", waist_z + 0.015, 0.07, 0.016, {"spine_01": 0.7, "pelvis": 0.3}, bulge=0.006)
    nh = B["neck_01"][0]
    ring_band(body, "collar", nh.z + 0.01, 0.045, 0.01, {"neck_01": 0.6, "spine_03": 0.4}, bulge=0.004, z_band=0.015,
              max_x=0.075)
    for side in ("l", "r"):
        limb_ring(body, "cuff_" + side, "lowerarm_" + side, 0.88, 0.016, 0.04)
        sx = 1.0 if side == "l" else -1.0
        dome(body, "pauldron_" + side, "upperarm_" + side, 0.12, (0.085, 0.08, 0.06), 0.035,
             Vector((sx * 0.4, 0, 1)).normalized(), tilt=-28 * sx, plates=2)
    return


# ------------------------------------------------------------------ head and hair

HEAD_SCALE = Vector((0.62, 0.80, 0.74))   # old head-space units -> metres (x, y up, z depth), Godot axes


def head_space_matrix(body):
    """Old head space (Godot axes: y up, -z forward) -> Blender armature space,
    seated on the Head bone. The body faces -Y in Blender."""
    hm = body.bones["Head"][0]
    # Godot (x, y, z) -> Blender (x, -z, y), then turn to face -Y: (x, y, z)_B -> (-x, -y, z)
    g2b = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    turn = Matrix.Rotation(math.pi, 4, "Z")
    scale = Matrix.Diagonal((HEAD_SCALE.x, HEAD_SCALE.y, HEAD_SCALE.z, 1.0))
    # Seat the chin just below the neck joint and the skull over the spine.
    seat = Matrix.Translation(hm + Vector((0, -0.012, -0.062)))
    return seat @ turn @ g2b @ scale


def anime_head():
    p = cp.Part("head")
    p.vertical([
        (0.028, 0.010, 0.008, 0.010, -0.084),
        (0.045, 0.034, 0.020, 0.028, -0.076),
        (0.070, 0.066, 0.042, 0.060, -0.056),
        (0.100, 0.100, 0.072, 0.096, -0.034),
        (0.130, 0.128, 0.104, 0.126, -0.017),
        (0.160, 0.144, 0.126, 0.146, -0.007),
        (0.195, 0.152, 0.136, 0.158, 0.000),
        (0.230, 0.152, 0.136, 0.162, 0.004),
        (0.265, 0.143, 0.126, 0.156, 0.009),
        (0.298, 0.120, 0.102, 0.131, 0.012),
        (0.326, 0.080, 0.066, 0.088, 0.014),
        (0.342, 0.030, 0.024, 0.032, 0.014),
    ], segs=32, expo=2.2)
    # Small nose ridge and a hint of ears
    p.sweep([V(0, 0.118, -0.135), V(0, 0.105, -0.142), V(0, 0.096, -0.137)],
            [(0.006, 0.004, 0.004), (0.009, 0.006, 0.006), (0.006, 0.003, 0.003)], V(0, 0, -1), 8)
    for sx in (-1, 1):
        p.sweep([V(0.136 * sx, 0.125, 0.018), V(0.148 * sx, 0.155, 0.022), V(0.144 * sx, 0.185, 0.026)],
                [(0.010, 0.006, 0.006), (0.014, 0.008, 0.008), (0.006, 0.004, 0.004)], V(sx, 0, 0), segs=8)
    return p


def V(x, y, z):
    return Vector((x, y, z))


def finalize_rigid(ob, body, bone, uv_from_head_space=None):
    """Apply modifiers, move into armature space, weight to one bone."""
    bpy.context.view_layer.objects.active = ob
    for o in bpy.data.objects:
        o.select_set(o == ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    me = ob.data
    if uv_from_head_space:
        # Head-space coordinates for the face and hair shaders. The mesh is
        # still in Blender-converted head space: (x, -z, y) of Godot head space.
        uv = me.uv_layers.new(name="UVMap")
        uv2 = me.uv_layers.new(name="UV2")
        for poly in me.polygons:
            for li in poly.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                uv.data[li].uv = (co.x + 0.5, co.z)
                uv2.data[li].uv = (-co.y, 0.0)
    me.transform(head_space_matrix(body) @ cp.G2B.inverted())
    me.update()
    ob.parent = body.arm
    for g in body.groups:
        ob.vertex_groups.new(name=g)
    ob.vertex_groups[bone].add(list(range(len(me.vertices))), 1.0, "REPLACE")
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = body.arm
    for p in me.polygons:
        p.use_smooth = True
    return ob


def build_head_and_hair(body):
    hp = anime_head()
    head = hp.finish(1)
    finalize_rigid(head, body, "Head", uv_from_head_space=True)
    for s in range(6):
        h = cp.build_hair(s)
        finalize_rigid(h, body, "Head", uv_from_head_space=True)


# ------------------------------------------------------------------ main

def export(body, path):
    for o in bpy.data.objects:
        o.select_set(o.type in ("MESH", "ARMATURE"))
    bpy.context.view_layer.objects.active = body.arm
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
              export_skins=True, export_animations=False, export_morph=False, export_materials="NONE",
              export_texcoords=True, export_normals=True)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(export_colors=True, **kw)
    print("exported", path)


def main():
    src = sys.argv[-1]
    os.makedirs(OUT_DIR, exist_ok=True)
    for sex, fname in (("f", "Superhero_Female_FullBody.gltf"), ("m", "Superhero_Male_FullBody.gltf")):
        body = Body(os.path.join(src, fname), sex)
        prepare_body(body)
        build_outfits(body)
        build_head_and_hair(body)
        export(body, os.path.join(OUT_DIR, "avatar_%s.glb" % sex))


if __name__ == "__main__":
    main()
