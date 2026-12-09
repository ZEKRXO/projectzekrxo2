"""Garments for the avatars: the base outfit every character wears and the
cosmetics that go over it. Used by avatar.py; every piece bends with the same
65-bone skeleton as the body.

Every garment vertex carries a colour the game reads as data:
  red   = piece id: (id + 0.5) / 32 (see PIECES); the outfit shader picks the
          colour and material by id and can hide pieces a cosmetic covers,
  green = ambient occlusion baked in Blender (folds, layers, belt shadows),
  blue  = 1 on trim (piping along edges, straps on a piece) else 0.
UVs are in metres (smart-projected, then rescaled) for tiling detail maps.

Building blocks:
  shell     a piece grown out of the body surface (bends exactly like the
            skin under it), trimmed with plane cuts,
  loft      a skirt / coat tail hung from the waist,
  hull      a closed piece round convex hulls of body parts (boots),
  band      a strap that follows the body between two parallel planes,
  bead      a rolled edge (piping) along a piece's open borders,
  box/stud  small rigid parts (buckle, pouch, rivets).
"""

import math

import bpy  # noqa: I001
import bmesh
from mathutils import Matrix, Vector

import avatar as av

# ------------------------------------------------------------------ piece ids

PIECES = [
    # base outfit
    "tunic", "skirt", "collar", "jerkin", "belt", "buckle", "pouch", "baldric", "pants", "boots",
    "soles", "bracers", "gloves", "rivets", "cuffs",
    # cosmetics (each also a separate mesh, see COSMETIC_MESHES)
    "coat", "coat_trim", "cloak", "hood", "mantle", "scarf", "pauldron", "breastplate", "tabard",
    "circlet", "headband", "sash",
    # base outfit again (added later; ids must never move)
    "straps", "studs",
]
PID = {n: i for i, n in enumerate(PIECES)}

# Preview colours (the game's palette lives in game_data.gd)
PREVIEW = {
    "tunic": (0.20, 0.29, 0.40), "skirt": (0.20, 0.29, 0.40), "collar": (0.16, 0.22, 0.31),
    "jerkin": (0.36, 0.22, 0.12), "belt": (0.15, 0.10, 0.07), "buckle": (0.75, 0.72, 0.62),
    "pouch": (0.30, 0.19, 0.10), "baldric": (0.17, 0.11, 0.07), "pants": (0.14, 0.14, 0.16),
    "boots": (0.27, 0.17, 0.10), "soles": (0.08, 0.07, 0.06), "bracers": (0.33, 0.21, 0.12),
    "gloves": (0.12, 0.09, 0.07), "rivets": (0.75, 0.72, 0.62), "cuffs": (0.30, 0.19, 0.11),
    "coat": (0.12, 0.14, 0.2), "coat_trim": (0.75, 0.66, 0.4), "cloak": (0.2, 0.26, 0.18),
    "hood": (0.2, 0.26, 0.18), "mantle": (0.55, 0.5, 0.42), "scarf": (0.55, 0.12, 0.12),
    "pauldron": (0.7, 0.72, 0.76), "breastplate": (0.7, 0.72, 0.76), "tabard": (0.5, 0.1, 0.12),
    "circlet": (0.85, 0.8, 0.6), "headband": (0.6, 0.12, 0.15), "sash": (0.45, 0.2, 0.5),
    "straps": (0.17, 0.11, 0.07), "studs": (0.75, 0.72, 0.62),
}


# ------------------------------------------------------------------ mesh helpers

def body_copy(body, pick):
    """A bmesh of the body faces pick(region, face, body) keeps, weights kept."""
    bm = bmesh.new()
    bm.from_mesh(body.body.data)
    bm.faces.ensure_lookup_table()
    wts = av.weights_of(bm, body.groups)
    drop = [f for f in bm.faces if not pick(av.face_region(body, bm, wts, f), f, body)]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    _drop_loose(bm)
    # close pinholes where a stray face of another region was left out
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=6)
    return bm


def _drop_loose(bm):
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")


def cut(bm, co, no, drop=None):
    """Split along a plane, then drop the faces on the +normal side (or the
    faces whose centre drop(centre) says to drop)."""
    n = Vector(no).normalized()
    c0 = Vector(co)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=c0, plane_no=n)
    bmesh.ops.dissolve_degenerate(bm, dist=2e-4, edges=bm.edges[:])
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if (drop(c) if drop is not None else (c - c0).dot(n) > 0.0):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    _drop_loose(bm)


def fill_pinholes(bm, max_len):
    """Close the small holes (border loops shorter than max_len metres) that
    cuts across a coarse mesh can leave."""
    edges = []
    for loop, closed in boundary_loops(bm):
        if not closed or len(loop) < 3:
            continue
        if sum((loop[i].co - loop[i - 1].co).length for i in range(len(loop))) < max_len:
            vs = set(loop)
            edges += [e for v in loop for e in v.link_edges if e.is_boundary and e.other_vert(v) in vs]
    if edges:
        faces = bmesh.ops.holes_fill(bm, edges=list(set(edges)), sides=0)["faces"]
        if faces:
            bmesh.ops.triangulate(bm, faces=faces)


def slice_only(bm, co, no):
    """Split along a plane without dropping anything (to give a later drop()
    a clean edge to follow)."""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=Vector(co), plane_no=Vector(no).normalized())
    bmesh.ops.dissolve_degenerate(bm, dist=2e-4, edges=bm.edges[:])


def drop_faces(bm, drop):
    kill = [f for f in bm.faces if drop(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    _drop_loose(bm)


def push(bm, offset, smooth_iters=3, fatten=None, min_frac=0.8):
    """Smooth the body detail away and push the surface out along normals;
    never closer than min_frac of the offset to the skin it came from."""
    bm.normal_update()
    skin = {v: (v.co.copy(), v.normal.copy()) for v in bm.verts}
    av.smooth(bm, [v for v in bm.verts if not v.is_boundary], smooth_iters, 0.5)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * (offset + (fatten(v) if fatten else 0.0))
    av.smooth(bm, [v for v in bm.verts if not v.is_boundary], 1, 0.35)
    for v in bm.verts:
        p0, n0 = skin[v]
        need = (offset + (fatten(v) if fatten else 0.0)) * min_frac
        d = (v.co - p0).dot(n0)
        if d < need:
            v.co += n0 * (need - d)


def relax_border(bm, iters=3):
    """Even out the jagged border a plane cut leaves on a coarse mesh."""
    for _ in range(iters):
        border = [v for v in bm.verts if v.is_boundary]
        moves = {}
        for v in border:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                moves[v] = v.co * 0.5 + (nb[0].co + nb[1].co) * 0.25
        for v, p in moves.items():
            v.co = p


def to_object(body, bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    for ca in list(me.color_attributes):
        me.color_attributes.remove(ca)
    return av.new_object(name, me, body)


def solidify(ob, thickness, offset=-1.0, rim=True):
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness = thickness
    s.offset = offset
    s.use_rim = rim
    # (even thickness can throw a sliver vertex metres away)
    s.use_even_offset = False
    return s


def apply_mods(ob):
    for m in list(ob.modifiers):
        if m.type == "ARMATURE":
            continue
        with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
            bpy.ops.object.modifier_apply(modifier=m.name)


def transfer_weights(ob, body):
    """Copy skin weights from the nearest point on the body."""
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    for g in body.groups:
        ob.vertex_groups.new(name=g)
    m = ob.modifiers.new("dt", "DATA_TRANSFER")
    m.object = body.body
    m.use_vert_data = True
    m.data_types_verts = {"VGROUP_WEIGHTS"}
    m.vert_mapping = "POLYINTERP_NEAREST"
    m.layers_vgroup_select_src = "ALL"
    m.layers_vgroup_select_dst = "NAME"
    while ob.modifiers.find("dt") > 0:
        with bpy.context.temp_override(object=ob, active_object=ob):
            bpy.ops.object.modifier_move_up(modifier="dt")
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_apply(modifier="dt")


def set_weights(ob, body, weights):
    """Weight every vertex of a rigid part to fixed bones {bone: w}."""
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    for g in body.groups:
        ob.vertex_groups.new(name=g)
    idx = list(range(len(ob.data.vertices)))
    for bone, w in weights.items():
        ob.vertex_groups[bone].add(idx, w, "REPLACE")


def finish(ob, body, piece, trim=False):
    """Apply shaping modifiers, tag the piece id, unwrap in metres, add the
    armature. Returns the object."""
    apply_mods(ob)
    me = ob.data
    for ca in list(me.color_attributes):
        me.color_attributes.remove(ca)
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    r = (PID[piece] + 0.5) / 32.0
    b = 1.0 if trim else 0.0
    for i in range(len(col.data)):
        col.data[i].color = (r, 1.0, b, 1.0)
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = me.color_attributes.active_color_index
    unwrap_metres(ob)
    if not any(m.type == "ARMATURE" for m in ob.modifiers):
        av.add_armature(ob, body)
    ob["piece"] = piece
    return ob


def unwrap_metres(ob):
    me = ob.data
    while len(me.uv_layers) > 0:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects:
        o.select_set(o == ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = me.uv_layers[0].data
    a3 = sum(p.area for p in me.polygons)
    a2 = 0.0
    for p in me.polygons:
        pts = [uv[li].uv for li in p.loop_indices]
        for k in range(1, len(pts) - 1):
            e1 = pts[k] - pts[0]
            e2 = pts[k + 1] - pts[0]
            a2 += abs(e1.x * e2.y - e1.y * e2.x) * 0.5
    s = math.sqrt(a3 / a2) if a2 > 1e-12 else 1.0
    for d in uv:
        d.uv = d.uv * s


# ------------------------------------------------------------------ primitives

def boundary_loops(bm):
    """Ordered vertex loops along the open borders of a bmesh."""
    edges = {e for e in bm.edges if e.is_boundary}
    loops = []
    while edges:
        e = edges.pop()
        loop = [e.verts[0], e.verts[1]]
        closed = False
        while True:
            v = loop[-1]
            nxt = None
            for e2 in v.link_edges:
                if e2 in edges:
                    nxt = e2
                    break
            if nxt is None:
                break
            edges.discard(nxt)
            w = nxt.other_vert(v)
            if w == loop[0]:
                closed = True
                break
            loop.append(w)
        loops.append((loop, closed))
    return loops


def _resample(pts, nrms, verts, closed, spacing):
    """Points every `spacing` metres along a polyline (normals and the
    nearest source vertex carried along)."""
    n = len(pts)
    segs = list(range(n if closed else n - 1))
    total = sum((pts[(i + 1) % n] - pts[i]).length for i in segs)
    count = max(4 if closed else 2, int(total / spacing) + (0 if closed else 1))
    out_p, out_n, out_v = [], [], []
    step = total / (count if closed else max(count - 1, 1))
    i, acc = 0, 0.0
    for k in range(count):
        want = k * step
        while i < len(segs) - 1 and acc + (pts[(segs[i] + 1) % n] - pts[segs[i]]).length < want:
            acc += (pts[(segs[i] + 1) % n] - pts[segs[i]]).length
            i += 1
        a = pts[segs[i]]
        b = pts[(segs[i] + 1) % n]
        L = (b - a).length
        t = 0.0 if L < 1e-9 else max(0.0, min(1.0, (want - acc) / L))
        out_p.append(a.lerp(b, t))
        out_n.append(nrms[segs[i]].lerp(nrms[(segs[i] + 1) % n], t))
        out_v.append(verts[segs[i]] if t < 0.5 else verts[(segs[i] + 1) % n])
    return out_p, (out_n, out_v)


def bead(body, name, bm_src, radius, segs=6, keep=None, lift=0.0, spacing=0.012, keep_pt=None):
    """A rolled edge (tube) along the open borders of bm_src. keep(centre)
    filters which border loops get one; keep_pt(point) keeps only the runs
    of a loop whose points it passes (each run becomes its own open tube).
    Weights copy the border verts."""
    bm_src.normal_update()
    dl_src = bm_src.verts.layers.deform.active
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()

    def emit(pts, nrms, wsrc, closed):
        rings = []
        n = len(pts)
        for i in range(n):
            a = pts[i - 1] if (closed or i > 0) else pts[i]
            b = pts[(i + 1) % n] if (closed or i < n - 1) else pts[i]
            t = (b - a).normalized()
            nrm = nrms[i].copy()
            nrm = (nrm - t * nrm.dot(t)).normalized()
            bi = t.cross(nrm).normalized()
            c = pts[i] + nrm * lift
            ring = []
            for k in range(segs):
                ang = 2 * math.pi * k / segs
                p = c + (nrm * math.cos(ang) + bi * math.sin(ang)) * radius
                v = bm.verts.new(p)
                if dl_src is not None:
                    for gi, w in wsrc[i][dl_src].items():
                        v[dl][gi] = w
                ring.append(v)
            rings.append(ring)
        count = n if closed else n - 1
        for i in range(count):
            r0, r1 = rings[i], rings[(i + 1) % n]
            for k in range(segs):
                k2 = (k + 1) % segs
                bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
        if not closed:
            for ring in (rings[0], rings[-1]):
                bm.faces.new(ring)

    for loop, closed in boundary_loops(bm_src):
        if len(loop) < 3:
            continue
        cen = sum((v.co for v in loop), Vector()) / len(loop)
        if keep is not None and not keep(cen):
            continue
        if sum((loop[i].co - loop[i - 1].co).length for i in range(1, len(loop))) < 0.05:
            continue
        pts, nrms = _resample([v.co.copy() for v in loop], [v.normal.copy() for v in loop],
                              [loop[i] for i in range(len(loop))], closed, spacing)
        # relax the polyline a little so the bead runs smooth
        for _ in range(2):
            q = pts[:]
            for i in range(len(pts)):
                if not closed and (i == 0 or i == len(pts) - 1):
                    continue
                a = pts[i - 1]
                b = pts[(i + 1) % len(pts)]
                q[i] = pts[i] * 0.5 + (a + b) * 0.25
            pts = q
        runs = [(list(range(len(pts))), closed)]
        if keep_pt is not None:
            mask = [bool(keep_pt(p)) for p in pts]
            if not all(mask):
                runs, cur = [], []
                start = mask.index(False) if closed else 0
                for j in range(len(pts)):
                    i = (start + j) % len(pts)
                    if mask[i]:
                        cur.append(i)
                    elif cur:
                        runs.append((cur, False))
                        cur = []
                if cur:
                    runs.append((cur, False))
        for idx, cl in runs:
            if len(idx) < 3:
                continue
            emit([pts[i] for i in idx], [nrms[0][i] for i in idx], [nrms[1][i] for i in idx], cl)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if not bm.verts:
        bm.free()
        return None
    return to_object(body, bm, name)


def box(body, name, centre, size, rot=Matrix.Identity(3), bevel=0.004, segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = rot @ Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(centre)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segs, affect="EDGES", profile=0.5)
    return to_object(body, bm, name)


def stud(body, name, centre, radius, normal):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=radius)
    n = Vector(normal).normalized()
    rot = n.to_track_quat("Z", "Y").to_matrix()
    for v in bm.verts:
        v.co = rot @ Vector((v.co.x, v.co.y, v.co.z * 0.55)) + Vector(centre)
    return to_object(body, bm, name)


def frame(body, name, centre, w, h, bar, depth, rot):
    """A rectangular buckle frame made of four bars."""
    bm = bmesh.new()
    parts = [((0, h * 0.5 - bar * 0.5), (w, bar)), ((0, -h * 0.5 + bar * 0.5), (w, bar)),
             ((w * 0.5 - bar * 0.5, 0), (bar, h)), ((-w * 0.5 + bar * 0.5, 0), (bar, h))]
    for (x, z), (sx, sz) in parts:
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            v.co = rot @ Vector((v.co.x * sx + x, v.co.y * depth, v.co.z * sz + z)) + Vector(centre)
        me = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    # the prong across the middle
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    for v in tmp.verts:
        v.co = rot @ Vector((v.co.x * w * 0.7, v.co.y * depth * 0.8 - depth * 0.6, v.co.z * bar * 0.6)) + Vector(centre)
    me = bpy.data.meshes.new("tmp")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    return to_object(body, bm, name)


def surface_point(body, x, z, front=True, side_y=None):
    """The body surface point at (x, z) seen from the front (or back)."""
    best = None
    for v in body.body.data.vertices:
        if abs(v.co.z - z) < 0.02 and abs(v.co.x - x) < 0.02:
            if best is None or (v.co.y < best.co.y if front else v.co.y > best.co.y):
                best = v
    if best is None:
        return Vector((x, 0, z)), Vector((0, -1 if front else 1, 0))
    return best.co.copy(), best.normal.copy()


# ------------------------------------------------------------------ the base outfit

class Marks:
    """Body landmarks the garments are measured from."""

    def __init__(self, body):
        B = body.bones
        self.waist = B["spine_01"][0].z + 0.02
        self.hip = B["pelvis"][0].z
        self.knee = B["calf_l"][0].z
        self.ankle = B["foot_l"][0].z
        self.neck = B["neck_01"][0].z
        self.chest = B["spine_03"][0].z
        self.sh_x = B["upperarm_l"][0].x
        self.arm_z = B["upperarm_l"][0].z
        self.spine_y = B["spine_03"][0].y
        self.boot_top = self.knee - 0.075
        self.female = body.sex == "f"


def limb_plane(body, bone, t):
    h, tl = body.bones[bone]
    return (h.lerp(tl, t), (tl - h).normalized())


def tunic(body, mk, out):
    """Long-sleeved tunic top, waist to wrists, with a rounded neckline."""
    R = av

    def pick(reg, f, b):
        return reg in (R.CHEST, R.BELLY, R.HIPS, R.UPPERARM, R.FOREARM_A, R.FOREARM_B, R.NECK)

    def fat(v):
        for side in ("_l", "_r"):
            h, _ = body.bones["lowerarm" + side]
            if abs(v.co.x) > abs(h.x) - 0.03:
                t = body.t_along("lowerarm" + side, v.co)
                # sleeves gather into the bracer, a little fuller above it
                return 0.004 + 0.006 * math.sin(min(t, 1.0) * math.pi * 0.9)
            if abs(v.co.x) > abs(body.bones["upperarm" + side][0].x) + 0.02:
                return 0.004
        if v.co.z < mk.waist - 0.03:
            return 0.004                    # below the belt it shows: a little fuller
        return 0.0015

    bm = body_copy(body, pick)
    for s in ("lowerarm_l", "lowerarm_r"):
        cut(bm, *limb_plane(body, s, 0.93))
    cut(bm, (0, 0, mk.waist - 0.07), (0, 0, -1))
    # neckline: lower at the front
    cut(bm, (0, mk.spine_y, mk.neck - 0.012), (0, -0.42, 1))
    relax_border(bm, 2)
    push(bm, 0.0055, 5, fat)
    trim = bm.copy()
    ob = to_object(body, bm, "tunic")
    solidify(ob, 0.004)
    out.append(finish(ob, body, "tunic"))
    # rolled cuffs and neck edge
    b = bead(body, "tunic_bead", trim, 0.0042, 6, keep=lambda c: c.z > mk.waist)
    trim.free()
    if b:
        out.append(finish(b, body, "tunic", trim=True))


def skirt(body, mk, out):
    """The tunic's skirt: front and back panels to mid-thigh, slit at the sides."""
    top = mk.waist - 0.045
    bottom = mk.hip - (0.25 if not mk.female else 0.24)
    for nm, arc in (("skirt_front", (101, 259)), ("skirt_back", (-79, 79))):
        ob = av.loft_skirt(body, nm, top, bottom, 0.065, arc=arc, rings=10, segs=24, thigh_follow=0.9,
                           offset=0.026, wavy=0.018)
        # the hem: a bead along the bottom and slit edges
        apply_mods(ob)
        out.append(finish(ob, body, "skirt"))


def collar(body, mk, out):
    nz = mk.neck
    ob = av.ring_band(body, "collar", nz - 0.006, 0.034, 0.012, {"neck_01": 0.55, "spine_03": 0.45},
                      bulge=0.003, z_band=0.015, max_x=0.08)
    out.append(finish(ob, body, "collar"))


def jerkin(body, mk, out):
    """Sleeveless leather jerkin: V-neck, shoulder straps, ends at the waist."""
    R = av
    ax = mk.sh_x - (0.058 if not mk.female else 0.05)      # armhole edge (|x|)
    nx = 0.075 if not mk.female else 0.065                   # strap inner edge (|x|)
    v_low = mk.chest + (0.02 if not mk.female else 0.05)     # bottom of the V at the front
    hole_z = mk.arm_z - 0.14                                 # armhole depth

    def pick(reg, f, b):
        return reg in (R.CHEST, R.BELLY, R.HIPS, R.UPPERARM, R.NECK)

    def front(c):
        return c.y < mk.spine_y - 0.01

    def drop(c):
        ax_c = abs(c.x)
        if ax_c > ax and c.z > hole_z:
            return True                     # armholes
        if ax_c > ax + 0.02:
            return True                     # anything out on the arm
        if c.z > mk.neck + 0.03:
            return True
        if ax_c < nx:
            if front(c):
                # V: from v_low at the centre up to the strap at nx
                if c.z > v_low + (mk.neck - 0.02 - v_low) * (ax_c / nx):
                    return True
            elif c.z > mk.neck - 0.075 + 0.07 * (ax_c / nx) ** 2:
                return True                 # back of the neck, a shallow U
        return c.z < mk.waist - 0.04

    bm = body_copy(body, pick)
    for sx in (1, -1):
        slice_only(bm, (sx * ax, 0, 0), (1, 0, 0))
        slice_only(bm, (sx * nx, 0, 0), (1, 0, 0))
        # the V's two edges
        p0 = Vector((0, 0, v_low))
        p1 = Vector((sx * nx, 0, mk.neck - 0.02))
        d = (p1 - p0).normalized()
        slice_only(bm, p0, d.cross(Vector((0, 1, 0))))
    slice_only(bm, (0, 0, hole_z), (0, 0, 1))
    cut(bm, (0, 0, mk.waist - 0.04), (0, 0, -1), drop)
    relax_border(bm, 3)
    push(bm, 0.0135, 9, lambda v: 0.003 if v.co.z < mk.waist + 0.06 else 0.0, min_frac=1.0)
    trim = bm.copy()
    ob = to_object(body, bm, "jerkin")
    solidify(ob, 0.0045)
    out.append(finish(ob, body, "jerkin"))
    b = bead(body, "jerkin_bead", trim, 0.0042, 6)
    if b:
        out.append(finish(b, body, "jerkin", trim=True))
    # rivets down the V
    trim.free()
    for sx in (1, -1):
        for k in range(4):
            t = 0.12 + 0.24 * k
            x = sx * (nx * t + 0.016)
            z = v_low + (mk.neck - 0.02 - v_low) * t - 0.01
            p, n = surface_point(body, x, z)
            o = stud(body, "rivet", p + n * 0.0195, 0.0042, n)
            transfer_weights(o, body)
            out.append(finish(o, body, "rivets"))


def belt(body, mk, out):
    z = mk.waist - 0.05
    ob = av.ring_band(body, "belt", z, 0.048, 0.031, {"pelvis": 0.6, "spine_01": 0.4}, bulge=0.002, segs=48)
    out.append(finish(ob, body, "belt"))
    hw, ymin, ymax = av.ring_extent(body, z)
    fy = ymin - 0.031 - 0.009
    rot = Matrix.Identity(3)
    o = frame(body, "buckle", (0.0, fy, z), 0.056, 0.058, 0.009, 0.006, rot)
    set_weights(o, body, {"pelvis": 0.6, "spine_01": 0.4})
    out.append(finish(o, body, "buckle"))
    # the belt's tongue past the buckle
    o = box(body, "belt_end", (-0.045, fy + 0.002, z - 0.004), (0.05, 0.006, 0.036), bevel=0.003)
    set_weights(o, body, {"pelvis": 0.6, "spine_01": 0.4})
    out.append(finish(o, body, "belt"))
    # pouch on the right hip, turned to sit on the curve of the hip
    ang = math.radians(-42)
    rot = Matrix.Rotation(ang, 3, "Z")
    px = -(hw + 0.025) * math.sin(math.radians(55))
    py = (ymin + ymax) * 0.5 - (abs(ymin - (ymin + ymax) * 0.5) + 0.03) * math.cos(math.radians(55))
    pc = Vector((px, py, z - 0.075))
    o = box(body, "pouch", pc, (0.095, 0.042, 0.1), rot, bevel=0.012, segs=3)
    set_weights(o, body, {"pelvis": 0.75, "thigh_r": 0.25})
    out.append(finish(o, body, "pouch"))
    o = box(body, "pouch_flap", pc + rot @ Vector((0, -0.024, 0.028)), (0.1, 0.008, 0.055), rot, bevel=0.004)
    set_weights(o, body, {"pelvis": 0.75, "thigh_r": 0.25})
    out.append(finish(o, body, "pouch", trim=True))
    o = stud(body, "pouch_stud", pc + rot @ Vector((0, -0.03, 0.012)), 0.006, rot @ Vector((0, -1, 0)))
    set_weights(o, body, {"pelvis": 0.75, "thigh_r": 0.25})
    out.append(finish(o, body, "studs"))


def baldric(body, mk, out):
    """A strap from the right shoulder across the chest to the left hip (the
    sword on the back hangs from it)."""
    R = av
    sh = Vector((-mk.sh_x * 0.62, 0.0, mk.neck - 0.03))
    hp = Vector((mk.sh_x * 0.62, 0.0, mk.waist - 0.08))
    d = (hp - sh).normalized()
    n = d.cross(Vector((0, 1, 0))).normalized()
    w = 0.045

    def pick(reg, f, b):
        return reg in (R.CHEST, R.BELLY, R.HIPS, R.NECK, R.UPPERARM)

    bm = body_copy(body, pick)
    mid = (sh + hp) * 0.5
    cut(bm, mid + n * w * 0.5, n)
    cut(bm, mid - n * w * 0.5, -n)
    # nothing out on the arms, nothing below the belt line
    drop_faces(bm, lambda c: abs(c.x) > mk.sh_x - 0.03 or c.z < mk.waist - 0.11)
    relax_border(bm, 2)
    push(bm, 0.021, 6, None, min_frac=1.0)
    ob = to_object(body, bm, "baldric")
    solidify(ob, 0.0035)
    out.append(finish(ob, body, "baldric"))
    # a ring where the strap crosses the chest
    p, nn = surface_point(body, -0.02, mk.chest + 0.02)
    o = stud(body, "baldric_ring", p + nn * 0.03, 0.011, nn)
    transfer_weights(o, body)
    out.append(finish(o, body, "baldric", trim=True))    # (the baldric's trim colour is its metal)


def pants(body, mk, out):
    R = av

    def pick(reg, f, b):
        return reg in (R.HIPS, R.BELLY, R.THIGH_A, R.THIGH_B, R.CALF_A, R.CALF_B)

    def fat(v):
        if mk.knee + 0.04 < v.co.z < mk.hip - 0.04:
            return 0.007
        if v.co.z < mk.knee + 0.04:
            return 0.004
        return 0.003

    bm = body_copy(body, pick)
    cut(bm, (0, 0, mk.boot_top - 0.05), (0, 0, -1))
    cut(bm, (0, 0, mk.waist + 0.0), (0, 0, 1))
    relax_border(bm, 2)
    push(bm, 0.0055, 4, fat)
    ob = to_object(body, bm, "pants")
    solidify(ob, 0.003)
    out.append(finish(ob, body, "pants"))


def boots(body, mk, out):
    """Tall boots round the calf and foot: convex hulls of the lower calf and
    of the foot, merged by a voxel remesh, smoothed, opened at the top."""
    src = body.body.data
    bmb = bmesh.new()
    bmb.from_mesh(src)
    wts = av.weights_of(bmb, body.groups)
    parts = []
    for sx in (1, -1):
        side = "_l" if sx > 0 else "_r"
        calf, foot = [], []
        for v in bmb.verts:
            if v.co.x * sx <= 0.01:
                continue
            dom = av.dominant(wts[v.index])
            if dom.startswith(("foot", "ball")) or (v.co.z < mk.ankle + 0.02 and dom.startswith("calf")):
                foot.append(v.co.copy())
            elif dom.startswith("calf") and v.co.z < mk.boot_top + 0.03:
                calf.append(v.co.copy())
            elif dom.startswith("thigh") and v.co.z < mk.boot_top + 0.03:
                calf.append(v.co.copy())
        for pts in (calf, foot):
            if len(pts) >= 4:
                parts.append(pts)
    bmb.free()
    bmh = bmesh.new()
    for pts in parts:
        tmp = bmesh.new()
        for p in pts:
            tmp.verts.new(p)
        res = bmesh.ops.convex_hull(tmp, input=tmp.verts[:])
        unused = [v for v in res.get("geom_unused", []) if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.delete(tmp, geom=unused, context="VERTS")
        me_t = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me_t)
        tmp.free()
        bmh.from_mesh(me_t)
        bpy.data.meshes.remove(me_t)
    me = bpy.data.meshes.new("boots")
    bmh.to_mesh(me)
    bmh.free()
    ob = bpy.data.objects.new("boots", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = body.arm
    r = ob.modifiers.new("remesh", "REMESH")
    r.mode = "VOXEL"
    r.voxel_size = 0.0075
    apply_mods(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    av.smooth(bm, bm.verts[:], 6, 0.5)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.0045
    # decimate the voxel mesh to a sane count before cutting
    bm.to_mesh(ob.data)
    bm.free()
    dec = ob.modifiers.new("dec", "DECIMATE")
    dec.ratio = min(1.0, 1500.0 / max(len(ob.data.polygons), 1))
    apply_mods(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    cut(bm, (0, 0, mk.boot_top), (0, 0, 1))
    relax_border(bm, 2)
    # the folded cuff: a smooth band round each boot's top
    cuff = bmesh.new()
    for sx in (1, -1):
        zc = mk.boot_top - 0.03
        pts = [v.co.copy() for v in bm.verts if abs(v.co.z - zc) < 0.012 and v.co.x * sx > 0]
        if len(pts) < 8:
            continue
        cx = sum(p.x for p in pts) / len(pts)
        cy = sum(p.y for p in pts) / len(pts)
        segs = 28
        radius = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            d = Vector((math.cos(a), math.sin(a)))
            best = 0.0
            for p in pts:
                q = Vector((p.x - cx, p.y - cy))
                if q.length > 1e-6 and q.normalized().dot(d) > 0.94:
                    best = max(best, q.length)
            radius.append(best)
        for k in range(segs):          # fill gaps from the neighbours
            if radius[k] <= 0.0:
                radius[k] = max(radius[k - 1], radius[(k + 1) % segs])
        rows = []
        for j, (dz, extra) in enumerate(((-0.072, 0.004), (-0.04, 0.0085), (0.0, 0.0075), (0.006, 0.004))):
            row = []
            for k in range(segs):
                a = 2 * math.pi * k / segs
                r = radius[k] + extra
                row.append(cuff.verts.new((cx + math.cos(a) * r, cy + math.sin(a) * r, mk.boot_top + dz)))
            rows.append(row)
        for j in range(len(rows) - 1):
            for k in range(segs):
                k2 = (k + 1) % segs
                cuff.faces.new((rows[j][k], rows[j][k2], rows[j + 1][k2], rows[j + 1][k]))
    bmesh.ops.recalc_face_normals(cuff, faces=cuff.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    solidify(ob, 0.003)
    apply_mods(ob)
    transfer_weights(ob, body)
    out.append(finish(ob, body, "boots"))
    co = to_object(body, cuff, "boot_cuffs")
    solidify(co, 0.004, rim=True)
    apply_mods(co)
    transfer_weights(co, body)
    out.append(finish(co, body, "cuffs"))
    # soles: the footprint, a little wider, under each boot
    for sx in (1, -1):
        pts = [Vector((v.co.x, v.co.y, 0)) for v in ob.data.vertices if v.co.z < 0.03 and v.co.x * sx > 0]
        if len(pts) < 3:
            continue
        tmp = bmesh.new()
        for p in pts:
            tmp.verts.new(p)
        res = bmesh.ops.convex_hull(tmp, input=tmp.verts[:])
        # take the hull's outline in xy
        ring = sorted({(round(v.co.x, 5), round(v.co.y, 5)) for v in tmp.verts if v.is_valid})
        tmp.free()
        cx = sum(p[0] for p in ring) / len(ring)
        cy = sum(p[1] for p in ring) / len(ring)
        ring.sort(key=lambda p: math.atan2(p[1] - cy, p[0] - cx))
        if len(ring) > 28:
            ring = [ring[int(k * len(ring) / 28)] for k in range(28)]
        outline = []
        for (x, y) in ring:
            d = Vector((x - cx, y - cy))
            if d.length > 1e-6:
                d = d.normalized() * (d.length + 0.003)
            outline.append(Vector((cx + d.x, cy + d.y)))
        sb = bmesh.new()
        lo = [sb.verts.new((p.x, p.y, -0.006)) for p in outline]
        hi = [sb.verts.new((p.x, p.y, 0.012)) for p in outline]
        sb.faces.new(lo[::-1])
        sb.faces.new(hi)
        for i in range(len(outline)):
            j = (i + 1) % len(outline)
            sb.faces.new((lo[i], lo[j], hi[j], hi[i]))
        bmesh.ops.recalc_face_normals(sb, faces=sb.faces)
        so = to_object(body, sb, "sole")
        transfer_weights(so, body)
        out.append(finish(so, body, "soles"))


def bracers(body, mk, out):
    R = av
    for s in ("l", "r"):
        def pick(reg, f, b, s=s):
            return reg in (R.FOREARM_A, R.FOREARM_B) and (f.calc_center_median().x > 0) == (s == "l")
        p0 = limb_plane(body, "lowerarm_" + s, 0.44)
        p1 = limb_plane(body, "lowerarm_" + s, 0.97)
        bm = body_copy(body, pick)
        cut(bm, p0[0], -p0[1])
        cut(bm, *p1)
        relax_border(bm, 2)
        push(bm, 0.0165, 6, lambda v: 0.0)
        trim = bm.copy()
        ob = to_object(body, bm, "bracer_" + s)
        solidify(ob, 0.004)
        out.append(finish(ob, body, "bracers"))
        b = bead(body, "bracer_bead_" + s, trim, 0.0035, 6)
        trim.free()
        if b:
            out.append(finish(b, body, "bracers", trim=True))
        # two straps
        for t in (0.6, 0.83):
            bm = body_copy(body, pick)
            c, d = limb_plane(body, "lowerarm_" + s, t)
            cut(bm, c + d * 0.009, d)
            cut(bm, c - d * 0.009, -d)
            push(bm, 0.021, 6, None)
            o = to_object(body, bm, "strap")
            solidify(o, 0.003)
            out.append(finish(o, body, "straps"))


def gloves(body, mk, out):
    R = av

    def pick(reg, f, b):
        return reg == R.HANDS

    bm = body_copy(body, pick)
    for s in ("l", "r"):
        h, tl = body.bones["hand_" + s]
        d = (tl - h).normalized()
        cut(bm, h + d * 0.062, d)
    relax_border(bm, 1)
    push(bm, 0.0022, 1, None)
    ob = to_object(body, bm, "gloves")
    solidify(ob, 0.0015)
    out.append(finish(ob, body, "gloves"))


def base_outfit(body):
    """Every piece of the shared outfit, finished, as a list of objects."""
    mk = Marks(body)
    out = []
    tunic(body, mk, out)
    skirt(body, mk, out)
    collar(body, mk, out)
    jerkin(body, mk, out)
    belt(body, mk, out)
    baldric(body, mk, out)
    pants(body, mk, out)
    boots(body, mk, out)
    bracers(body, mk, out)
    gloves(body, mk, out)
    return out


# ------------------------------------------------------------------ baking and joining

def bake_ao(objects, distance=0.12, samples=48, isolate=False):
    """Ambient occlusion into each object's vertex colour green (the scene's
    other objects, body included, occlude it). isolate: the other objects in
    the list don't (cosmetics overlap each other, but are never worn together
    in the same place)."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = samples
    if scn.world is None:
        scn.world = bpy.data.worlds.new("W")
    scn.world.light_settings.distance = distance
    scn.render.bake.target = "VERTEX_COLORS"
    for ob in objects:
        me = ob.data
        col = me.color_attributes.get("Col")
        ao = me.color_attributes.new("AO", "FLOAT_COLOR", "CORNER")
        me.color_attributes.active_color = ao
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.view_layer.objects:
            o.select_set(o == ob)
        if isolate:
            for o in objects:
                o.hide_render = o is not ob
        bpy.ops.object.bake(type="AO")
        if isolate:
            for o in objects:
                o.hide_render = False
        if col is not None:
            for i in range(len(col.data)):
                c = col.data[i].color
                a = ao.data[i].color[0]
                col.data[i].color = (c[0], a, c[2], 1.0)
        me.color_attributes.remove(ao)
        if col is not None:
            me.color_attributes.active_color = col
            me.color_attributes.render_color_index = me.color_attributes.active_color_index


def join(objects, name):
    """Join objects into one mesh (same UV and colour layer names)."""
    objects = [o for o in objects if o is not None]
    target = objects[0]
    with bpy.context.temp_override(active_object=target, selected_editable_objects=objects,
                                   selected_objects=objects, object=target):
        bpy.ops.object.join()
    target.name = name
    target.data.name = name
    mods = [m for m in target.modifiers if m.type == "ARMATURE"]
    for m in mods[1:]:
        target.modifiers.remove(m)
    return target


# ------------------------------------------------------------------ more building blocks

def drape(body, name, rows, arc=None, segs=32, weights=None):
    """A loft through horizontal rings. rows: (z, rx, front, back, cy) with
    front/back the reach in front of / behind cy. arc=(a0, a1) in degrees
    (0 = back, 180 = front) makes an open panel. weights(t, x, z) -> {bone: w}."""
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    gi = {g: i for i, g in enumerate(body.groups)}
    grid = []
    for i, (z, rx, fr, bk, cy) in enumerate(rows):
        t = i / max(len(rows) - 1, 1)
        row = []
        count = segs if arc is None else segs + 1
        for k in range(count):
            a = 2 * math.pi * k / segs if arc is None else math.radians(arc[0] + (arc[1] - arc[0]) * k / segs)
            sx, cv = math.sin(a), math.cos(a)
            x = sx * rx
            y = cy + cv * (bk if cv > 0 else fr)
            v = bm.verts.new((x, y, z))
            if weights:
                for g, w in weights(t, x, z).items():
                    if w > 0:
                        v[dl][gi[g]] = w
            row.append(v)
        grid.append(row)
    for i in range(len(grid) - 1):
        a, b = grid[i], grid[i + 1]
        n = len(a) if arc is None else len(a) - 1
        for k in range(n):
            k2 = (k + 1) % len(a)
            bm.faces.new((a[k], b[k], b[k2], a[k2]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def path_strip(body, name, path, width, thick, side, weights, twist=None):
    """A flat strip (scarf tail, sash end, ribbon) along `path` points; its
    width lies along side(i) and its thickness along the path's normal."""
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    gi = {g: i for i, g in enumerate(body.groups)}
    rings = []
    n = len(path)
    for i, p in enumerate(path):
        a = path[max(i - 1, 0)]
        b = path[min(i + 1, n - 1)]
        t = (b - a).normalized()
        sd = side(i).normalized()
        sd = (sd - t * sd.dot(t)).normalized()
        up = t.cross(sd).normalized()
        wscale = 1.0 if twist is None else twist(i / max(n - 1, 1))
        ring = []
        for (u, w) in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)):
            q = p + sd * (u * width * wscale) + up * (w * thick)
            v = bm.verts.new(q)
            for g, wt in weights(i / max(n - 1, 1)).items():
                v[dl][gi[g]] = wt
            ring.append(v)
        rings.append(ring)
    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(4):
            k2 = (k + 1) % 4
            bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    sub = bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges], cuts=1, use_grid_fill=True)
    return to_object(body, bm, name)


def tube(body, name, path, radius, closed, weights, segs=8, squash=1.0):
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    gi = {g: i for i, g in enumerate(body.groups)}
    n = len(path)
    rings = []
    for i, p in enumerate(path):
        a = path[i - 1] if (closed or i > 0) else path[i]
        b = path[(i + 1) % n] if (closed or i < n - 1) else path[i]
        t = (b - a).normalized()
        up = Vector((0, 0, 1))
        sd = t.cross(up)
        if sd.length < 1e-4:
            sd = t.cross(Vector((0, 1, 0)))
        sd.normalize()
        up = sd.cross(t).normalized()
        ring = []
        for k in range(segs):
            ang = 2 * math.pi * k / segs
            q = p + (sd * math.cos(ang) + up * math.sin(ang) * squash) * radius
            v = bm.verts.new(q)
            for g, wt in weights(i / max(n - 1, 1), p).items():
                v[dl][gi[g]] = wt
            ring.append(v)
        rings.append(ring)
    count = n if closed else n - 1
    for i in range(count):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for k in range(segs):
            k2 = (k + 1) % segs
            bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
    if not closed:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return to_object(body, bm, name)


def paint_trim(ob, inside):
    """Mark the faces whose centre inside(centre) holds as trim (blue = 1)."""
    me = ob.data
    col = me.color_attributes.get("Col")
    for p in me.polygons:
        if inside(p.center):
            for li in p.loop_indices:
                c = col.data[li].color
                col.data[li].color = (c[0], c[1], 1.0, 1.0)


def torso_ellipse(body, z, band=0.025, max_x=0.2):
    hw, ymin, ymax = av.ring_extent(body, z, band, max_x)
    cy = (ymin + ymax) * 0.5
    return hw, cy - ymin, ymax - cy, cy


def from_bm(body, bm, name, piece, solid, trim_bead=0.0, bead_keep=None, trim=False):
    """Object from a bmesh (solidified), plus an optional trim bead."""
    out = []
    src = bm.copy() if trim_bead > 0 else None
    ob = to_object(body, bm, name)
    if solid > 0:
        solidify(ob, solid)
    out.append(finish(ob, body, piece, trim=trim))
    if src is not None:
        b = bead(body, name + "_bead", src, trim_bead, 6, keep=bead_keep)
        src.free()
        if b:
            out.append(finish(b, body, piece, trim=True))
    return out


# ------------------------------------------------------------------ cosmetics

def cos_coat(body, mk, head):
    """Long coat: 3/4 sleeves, open front, stand collar, tails to the knee."""
    R = av
    out = []

    def pick(reg, f, b):
        return reg in (R.CHEST, R.BELLY, R.HIPS, R.UPPERARM, R.FOREARM_A, R.NECK)

    def fat(v):
        for side in ("_l", "_r"):
            if abs(v.co.x) > abs(body.bones["upperarm" + side][0].x) + 0.02:
                t = body.t_along("upperarm" + side, v.co) if abs(v.co.x) < abs(body.bones["lowerarm" + side][0].x) else 1.0
                return 0.004 + 0.008 * t
        return 0.002 + (0.006 if v.co.z < mk.waist + 0.08 else 0.0)

    bm = body_copy(body, pick)
    for s in ("l", "r"):
        cut(bm, *limb_plane(body, "lowerarm_" + s, 0.4))
    cut(bm, (0, 0, mk.waist - 0.07), (0, 0, -1))
    cut(bm, (0, mk.spine_y, mk.neck - 0.0), (0, -0.3, 1))
    for sx in (1, -1):
        slice_only(bm, (sx * 0.05, 0, 0), (1, 0, 0))
    drop_faces(bm, lambda c: c.y < mk.spine_y - 0.02 and abs(c.x) < 0.05)
    relax_border(bm, 2)
    push(bm, 0.026, 8, fat, min_frac=1.0)
    out += from_bm(body, bm, "coat_top", "coat", 0.005, trim_bead=0.0055)
    # tails, open at the front, a vent at the back
    tails = av.loft_skirt(body, "coat_tails", mk.waist - 0.08, mk.knee - 0.06, 0.15, arc=(-160, 160), rings=12,
                          segs=32, thigh_follow=0.8, offset=0.05, wavy=0.02)
    tb = bmesh.new()
    tb.from_mesh(tails.data)
    b = bead(body, "coat_tails_bead", tb, 0.0055, 6, keep=lambda c: c.z < mk.waist - 0.1)
    tb.free()
    out.append(finish(tails, body, "coat"))
    if b:
        out.append(finish(b, body, "coat", trim=True))
    # stand collar, open at the front
    hw, fr, bk, cy = torso_ellipse(body, mk.neck - 0.005, 0.015, 0.09)
    rows = [(mk.neck - 0.012, hw + 0.03, fr + 0.03, bk + 0.03, cy), (mk.neck + 0.03, hw + 0.035, fr + 0.034, bk + 0.036, cy),
            (mk.neck + 0.06, hw + 0.045, fr + 0.042, bk + 0.045, cy)]
    cb = drape(body, "coat_collar", rows, arc=(-150, 150), segs=24,
               weights=lambda t, x, z: {"neck_01": 0.35 + 0.3 * t, "spine_03": 0.65 - 0.3 * t})
    out += from_bm(body, cb, "coat_collar", "coat", 0.005, trim_bead=0.005)
    return out, ["skirt", "baldric"], []


def cos_cloak(body, mk, head):
    """A cape from the shoulders to mid-calf with a hood lying behind the neck."""
    out = []
    zs = [mk.neck - 0.035, mk.arm_z + 0.02, mk.arm_z - 0.1, mk.chest - 0.12, mk.waist, mk.hip - 0.1, mk.knee,
          mk.knee - 0.17]
    rows = []
    for i, z in enumerate(zs):
        if i == 0:
            hw, fr, bk, cy = torso_ellipse(body, mk.neck - 0.03, 0.02, 0.12)
            rows.append((z, hw + 0.05, fr + 0.03, bk + 0.045, cy))
            continue
        t = i / (len(zs) - 1)
        hw, fr, bk, cy = torso_ellipse(body, min(z, mk.arm_z - 0.1), 0.03, mk.sh_x + 0.02)
        rows.append((z, max(hw, mk.sh_x * 0.9) + 0.045 + 0.1 * t, fr + 0.03 + 0.05 * t, bk + 0.07 + 0.1 * t, cy))

    def w(t, x, z):
        if z > mk.chest:
            return {"spine_03": 1.0}
        if z > mk.waist:
            k = (mk.chest - z) / max(mk.chest - mk.waist, 1e-3)
            return {"spine_03": 1.0 - k * 0.6, "spine_02": k * 0.6}
        k = min(1.0, (mk.waist - z) / 0.5)
        side = max(-1.0, min(1.0, x / 0.2))
        return {"spine_01": 0.6 * (1 - k), "pelvis": 0.4 + 0.25 * k,
                "thigh_l": 0.35 * k * (0.5 + 0.5 * side), "thigh_r": 0.35 * k * (0.5 - 0.5 * side)}

    bm = drape(body, "cloak", rows, arc=(-100, 100), segs=34, weights=w)
    out += from_bm(body, bm, "cloak", "cloak", 0.006, trim_bead=0.005)
    # the hood, lying folded behind the neck
    hw, fr, bk, cy = torso_ellipse(body, mk.neck - 0.01, 0.015, 0.1)
    path = []
    for k in range(15):
        a = math.radians(-105 + 210 * k / 14)
        path.append(Vector((math.sin(a) * (hw + 0.05), cy + math.cos(a) * ((bk if math.cos(a) > 0 else fr) + 0.055),
                            mk.neck - 0.005 + 0.01 * math.cos(a))))
    o = tube(body, "hood", path, 0.046, False, lambda t, p: {"neck_01": 0.3, "spine_03": 0.7}, segs=12, squash=0.75)
    out.append(finish(o, body, "hood"))
    for sx in (1, -1):
        a = math.radians(100 * sx)
        p = Vector((math.sin(a) * rows[0][1], rows[0][4] + math.cos(a) * rows[0][2], rows[0][0] - 0.01))
        o = stud(body, "clasp", p + Vector((0, -0.01, 0)), 0.012, Vector((0, -1, 0)))
        set_weights(o, body, {"spine_03": 1.0})
        out.append(finish(o, body, "cloak", trim=True))
    return out, [], []


def cos_mantle(body, mk, head):
    """A short capelet over the shoulders, open at the front, with a fur roll
    for a collar. It is cut from the body like the coat, so it moves with the
    shoulders, and it stands off the body more toward its hem; it stays open
    at the sides under the arms."""
    R = av
    out = []
    bm = body_copy(body, lambda reg, f, b: reg in (R.CHEST, R.BELLY, R.UPPERARM, R.NECK))
    cut(bm, (0, 0, mk.arm_z - 0.105), (0, -0.25, -1))           # hem, a little longer at the back
    # a round neck hole: the neck and head go, the tops of the shoulders stay
    hw0, fr0, bk0, cy0 = torso_ellipse(body, mk.neck + 0.015, 0.015, 0.09)

    def near_neck(c, grow):
        ry = (fr0 if c.y < cy0 else bk0) + grow
        return (c.x / (hw0 + grow)) ** 2 + ((c.y - cy0) / ry) ** 2 < 1.0

    # (sliced along tangent planes first, so the hole's edge runs clean)
    planes = []
    for k in range(20):
        a = 2 * math.pi * k / 20
        rx, ry = hw0 + 0.018, (bk0 if math.cos(a) > 0 else fr0) + 0.018
        planes.append((Vector((math.sin(a) * rx, cy0 + math.cos(a) * ry, 0)),
                       Vector((math.sin(a) / rx, math.cos(a) / ry, 0)).normalized()))
    for co, no in planes:
        slice_only(bm, co, no)
    slice_only(bm, (0, 0, mk.neck + 0.035), (0, 0, 1))
    drop_faces(bm, lambda c: c.z > mk.neck + 0.035 or all((c - co).dot(no) < 0 for co, no in planes))
    for s in ("l", "r"):
        cut(bm, *limb_plane(body, "upperarm_" + s, 0.3))        # over the arm: the shoulder cap only
    # open under the arms (T pose: below the arm's axis) and down the sides
    drop_faces(bm, lambda c: (abs(c.x) > mk.sh_x - 0.035 and c.z < mk.arm_z + 0.005)
               or (abs(c.x) > mk.sh_x - 0.075 and c.z < mk.arm_z - 0.045))
    # open at the front
    for sx in (1, -1):
        slice_only(bm, (sx * 0.055, 0, 0), (1, 0, 0))
    drop_faces(bm, lambda c: c.y < mk.spine_y - 0.02 and abs(c.x) < 0.055)
    fill_pinholes(bm, 0.2)
    relax_border(bm, 5)

    def fat(v):
        k = max(0.0, min(1.0, (mk.neck - 0.02 - v.co.z) / 0.13))
        return 0.003 + 0.028 * k * k

    push(bm, 0.02, 8, fat, min_frac=1.0)
    src = bm.copy()
    src.normal_update()
    out += from_bm(body, bm, "mantle", "mantle", 0.005)
    def collar_pt(p):      # the neck hole's edge (not the shoulder edges, which ride high on some bodies)
        return p.z >= mk.neck - 0.07 and near_neck(p, 0.06)

    o = bead(body, "mantle_hem", src, 0.0055, 6, keep_pt=lambda p: not collar_pt(p))
    if o:
        out.append(finish(o, body, "mantle", trim=True))
    o = bead(body, "mantle_fur", src, 0.015, 10, keep_pt=collar_pt, lift=0.005)
    if o:
        out.append(finish(o, body, "mantle", trim=True))
    # clasps either side of the opening, below the collar
    for sx in (1, -1):
        edge = [v for v in src.verts if v.is_boundary and v.co.x * sx > 0 and v.co.y < mk.spine_y - 0.03
                and abs(v.co.z - (mk.neck - 0.07)) < 0.025]
        if not edge:
            continue
        v = min(edge, key=lambda v: abs(v.co.x))
        o = stud(body, "mantle_clasp", v.co + v.normal * 0.004 + Vector((-sx * 0.004, 0, 0)), 0.011, v.normal)
        set_weights(o, body, {"spine_03": 1.0})
        out.append(finish(o, body, "pauldron"))
    src.free()
    return out, [], []


def cos_scarf(body, mk, head):
    out = []
    hw, fr, bk, cy = torso_ellipse(body, mk.neck + 0.01, 0.015, 0.08)
    for j, (dz, extra) in enumerate(((-0.004, 0.03), (0.03, 0.026))):
        path = []
        for k in range(20):
            a = 2 * math.pi * k / 20
            path.append(Vector((math.sin(a) * (hw + extra), cy + math.cos(a) * ((bk if math.cos(a) > 0 else fr) + extra),
                                mk.neck + dz + 0.008 * math.sin(a * 2 + j))))
        o = tube(body, "scarf_wrap", path, 0.024, True, lambda t, p: {"neck_01": 0.55, "spine_03": 0.45},
                 segs=10, squash=0.85)
        out.append(finish(o, body, "scarf"))
    # the long end over the left chest, the short end down the back
    for front, xs, zs, length in ((True, (0.05, 0.085, 0.1, 0.105), (0.0, -0.12, -0.24, -0.34), 4),
                                  (False, (-0.03, -0.05, -0.06), (0.0, -0.1, -0.2), 3)):
        path = []
        for x, dz in zip(xs, zs):
            z = mk.neck - 0.035 + dz
            p, n = surface_point(body, x, z, front=front)
            path.append(p + n * 0.045)
        o = path_strip(body, "scarf_end", path, 0.085, 0.012, lambda i: Vector((1, 0, 0)),
                       lambda t: {"spine_03": 1.0 - 0.3 * t, "spine_02": 0.3 * t})
        out.append(finish(o, body, "scarf", trim=False))
    return out, ["collar"], []


def cos_pauldron(body, mk, head):
    out = []
    o = av.dome(body, "pauldron", "upperarm_l", 0.12, (0.098, 0.092, 0.066), 0.045,
                Vector((0.4, 0, 1)).normalized(), tilt=-28, plates=3)
    apply_mods(o)
    out.append(finish(o, body, "pauldron"))
    o = av.limb_ring(body, "pauldron_strap", "upperarm_l", 0.42, 0.012, 0.026, bulge=0.002)
    apply_mods(o)
    out.append(finish(o, body, "pauldron", trim=True))
    return out, [], []


def cos_breastplate(body, mk, head):
    R = av

    def pick(reg, f, b):
        c = f.calc_center_median()
        return reg in (R.CHEST, R.BELLY) and c.y < mk.spine_y + 0.03 and abs(c.x) < mk.sh_x - 0.04

    bm = body_copy(body, pick)
    cut(bm, (0, 0, mk.waist - 0.03), (0, 0, -1))
    # a shallow scoop at the neck
    drop_faces(bm, lambda c: c.z > mk.neck - 0.075 + 0.6 * c.x * c.x / 0.01)
    for sx in (1, -1):
        cut(bm, (sx * (mk.sh_x - 0.055), 0, 0), (sx, 0, 0))
    relax_border(bm, 3)
    push(bm, 0.031, 12, lambda v: 0.007 * max(0.0, 1.0 - abs(v.co.x) / 0.035))
    out = from_bm(body, bm, "breastplate", "breastplate", 0.006, trim_bead=0.006)
    return out, ["baldric", "rivets"], []


def cos_tabard(body, mk, head):
    R = av
    out = []

    def pick(reg, f, b):
        c = f.calc_center_median()
        return reg in (R.CHEST, R.BELLY, R.NECK) and abs(c.x) < 0.15

    bm = body_copy(body, pick)
    cut(bm, (0, 0, mk.waist - 0.06), (0, 0, -1))
    cut(bm, (0, mk.spine_y, mk.neck - 0.03), (0, -0.4, 1))
    for sx in (1, -1):
        cut(bm, (sx * 0.145, 0, 0), (sx, 0, 0))
    # the emblem's edges: a diamond on the chest
    zc = mk.chest + 0.02
    for sx in (1, -1):
        for sz in (1, -1):
            slice_only(bm, (0, 0, zc + sz * 0.065), Vector((sx * 1.0, 0, sz * 1.0)))
    relax_border(bm, 2)
    push(bm, 0.028, 8, None)
    ob = to_object(body, bm, "tabard_top")
    solidify(ob, 0.004)
    out.append(finish(ob, body, "tabard"))
    paint_trim(ob, lambda c: c.y < mk.spine_y and abs(c.x) + abs(c.z - zc) < 0.064)
    # the panels below the belt, front and back
    for front in (True, False):
        zs = [mk.waist - 0.05, mk.hip - 0.06, mk.hip - 0.2, mk.knee + 0.08, mk.knee - 0.04]
        rows = []
        for i, z in enumerate(zs):
            hw, fr, bk, cy = torso_ellipse(body, max(z, mk.hip - 0.1), 0.03, 0.25)
            t = i / (len(zs) - 1)
            rows.append((z, hw + 0.05 + 0.03 * t, fr + 0.04 + 0.05 * t, bk + 0.04 + 0.05 * t, cy))
        arc = (152, 208) if front else (-28, 28)

        def w(t, x, z):
            side = max(-1.0, min(1.0, x / 0.12))
            k = 0.85 * t
            return {"pelvis": 1.0 - k, "thigh_l": k * (0.5 + 0.5 * side), "thigh_r": k * (0.5 - 0.5 * side)}

        pb = drape(body, "tabard_panel", rows, arc=arc, segs=8, weights=w)
        out += from_bm(body, pb, "tabard_panel", "tabard", 0.004, trim_bead=0.0045)
    return out, ["baldric", "skirt"], []


def head_ring(head, frac):
    """Centre, half-width and front/back reach of the head at `frac` of its
    height (0 = chin, 1 = crown), in armature space."""
    zs = [v.co.z for v in head.data.vertices]
    z0, z1 = min(zs), max(zs)
    z = z0 + (z1 - z0) * frac
    pts = [v.co for v in head.data.vertices if abs(v.co.z - z) < 0.006]
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    cx = (min(xs) + max(xs)) * 0.5
    cy = (min(ys) + max(ys)) * 0.5
    return Vector((cx, cy, z)), (max(xs) - min(xs)) * 0.5, cy - min(ys), max(ys) - cy


def _head_band(body, head, name, piece, frac, extra, height, tilt, segs=40):
    c, rx, fr, bk = head_ring(head, frac)
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    gi = body.groups.index("Head")
    rows = []
    for dz in (-height * 0.5, 0.0, height * 0.5):
        row = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            cv = math.cos(a)
            r_y = (bk if cv > 0 else fr) + extra
            # tilt: lower at the front, higher at the back
            zz = c.z + dz - tilt * (-cv)
            v = bm.verts.new((c.x + math.sin(a) * (rx + extra), c.y + cv * r_y, zz))
            v[dl][gi] = 1.0
            row.append(v)
        rows.append(row)
    for i in range(2):
        for k in range(segs):
            k2 = (k + 1) % segs
            bm.faces.new((rows[i][k], rows[i][k2], rows[i + 1][k2], rows[i + 1][k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = to_object(body, bm, name)
    solidify(ob, 0.003, offset=0.0)
    return ob, c, rx, fr, bk


def cos_circlet(body, mk, head):
    out = []
    ob, c, rx, fr, bk = _head_band(body, head, "circlet", "circlet", 0.66, 0.018, 0.009, 0.018)
    out.append(finish(ob, body, "circlet"))
    gem = stud(body, "circlet_gem", Vector((c.x, c.y - fr - 0.026, c.z - 0.018)), 0.009, Vector((0, -1, 0)))
    set_weights(gem, body, {"Head": 1.0})
    out.append(finish(gem, body, "circlet", trim=True))
    return out, [], []


def cos_headband(body, mk, head):
    out = []
    ob, c, rx, fr, bk = _head_band(body, head, "headband", "headband", 0.64, 0.018, 0.03, 0.022)
    out.append(finish(ob, body, "headband"))
    # the knot's two tails at the back
    base = Vector((c.x, c.y + bk + 0.03, c.z + 0.02))
    for sx in (1, -1):
        path = [base + Vector((sx * 0.01, 0.0, 0.0)), base + Vector((sx * 0.03, 0.03, -0.06)),
                base + Vector((sx * 0.045, 0.05, -0.14)), base + Vector((sx * 0.05, 0.06, -0.22))]
        o = path_strip(body, "headband_tail", path, 0.026, 0.004, lambda i: Vector((1, 0, 0)),
                       lambda t: {"Head": 1.0})
        out.append(finish(o, body, "headband"))
    return out, [], []


def cos_sash(body, mk, head):
    out = []
    z = mk.waist - 0.045
    ob = av.ring_band(body, "sash", z, 0.09, 0.037, {"pelvis": 0.6, "spine_01": 0.4}, bulge=0.004, segs=48)
    out.append(finish(ob, body, "sash"))
    hw, fr, bk, cy = torso_ellipse(body, z, 0.03, 0.25)
    a = math.radians(140)
    knot = Vector((math.sin(a) * (hw + 0.05), cy + math.cos(a) * (fr + 0.05), z - 0.01))
    k = stud(body, "sash_knot", knot, 0.032, Vector((math.sin(a), math.cos(a), 0)))
    set_weights(k, body, {"pelvis": 1.0})
    out.append(finish(k, body, "sash"))
    for i, (dx, length) in enumerate(((-0.02, 0.3), (0.025, 0.24))):
        path = [knot + Vector((dx, -0.01, -0.02 - length * t)) + Vector((0, -0.02 * t, 0)) for t in (0.0, 0.33, 0.66, 1.0)]
        o = path_strip(body, "sash_end", path, 0.07, 0.008, lambda i: Vector((math.cos(a - math.pi * 0.5), 0.3, 0)),
                       lambda t: {"pelvis": 1.0 - 0.5 * t, "thigh_l": 0.5 * t})
        out.append(finish(o, body, "sash"))
    return out, ["belt", "buckle"], []


# id -> builder; the game's GameData.COSMETICS names these meshes ("cos_<id>")
COSMETIC_MESHES = {
    "coat": cos_coat, "cloak": cos_cloak, "mantle": cos_mantle, "scarf": cos_scarf, "pauldron": cos_pauldron,
    "breastplate": cos_breastplate, "tabard": cos_tabard, "circlet": cos_circlet, "headband": cos_headband,
    "sash": cos_sash,
}


def cosmetics(body, head):
    """Every cosmetic mesh, joined per cosmetic ("cos_<id>"). Returns the objects."""
    mk = Marks(body)
    made = []
    for cid, fn in COSMETIC_MESHES.items():
        parts, hides, regions = fn(body, mk, head)
        ob = join(parts, "cos_" + cid)
        ob["hides"] = ",".join(hides)
        made.append(ob)
    return made
