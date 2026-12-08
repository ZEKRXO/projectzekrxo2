"""Builds the modular anime character kit for SPIRE and exports it as one glTF.

Run with Blender 4.2+ (tested 5.3):
    blender --background --python tools/blender/character_parts.py
or with the `bpy` Python module:
    python tools/blender/character_parts.py

Every part is modelled in the local space of the Humanoid pivot it hangs from
(see scripts/world/humanoid.gd), written in Godot coordinates (Y up, the
character faces -Z). The glTF exporter's Y-up conversion brings them back
exactly. Godot gives each part its colour with the toon shader, so no
materials are exported.
"""

import math
import os
import sys

import bpy  # noqa: I001 (bpy must load before bmesh/mathutils)
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "models", "character_parts.glb")

# Godot (x, y, z) -> Blender (x, -z, y)
G2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

UP = Vector((0, 1, 0))
FRONT = Vector((0, 0, -1))


def V(x, y, z):
    return Vector((x, y, z))


def bezier(p0, p1, p2, n):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        pts.append(p0 * (1 - t) ** 2 + p1 * 2 * (1 - t) * t + p2 * t * t)
    return pts


def cubic(p0, p1, p2, p3, n):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        u = 1 - t
        pts.append(p0 * u ** 3 + p1 * 3 * u * u * t + p2 * 3 * u * t * t + p3 * t ** 3)
    return pts


def _sp(v, e):
    return math.copysign(abs(v) ** (2.0 / e), v)


class Part:
    """One exported mesh, built from several swept tubes."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()

    def sweep(self, pts, prof, up=FRONT, segs=16, cap0=True, cap1=True, expo=2.0, arc=None, radial=None):
        """Sweep cross-sections along pts.

        prof[i] = (rx, r_front, r_back[, ox, oy]) where "front" is the up
        direction (default -Z). arc=(a0, a1) in degrees makes an open sheet.
        radial(theta, i) -> multiplier lets a ring be shaped (pleats, spikes).
        """
        n = len(pts)
        ups = up if isinstance(up, list) else [up] * n
        rings = []
        for i, p in enumerate(pts):
            if i == 0:
                t = pts[1] - pts[0]
            elif i == n - 1:
                t = pts[-1] - pts[-2]
            else:
                t = pts[i + 1] - pts[i - 1]
            t.normalize()
            s = ups[i].cross(t)
            if s.length < 1e-6:
                s = Vector((1, 0, 0))
            s.normalize()
            nn = t.cross(s).normalized()
            pr = prof[i]
            rx, rf, rb = pr[0], pr[1], pr[2]
            ox = pr[3] if len(pr) > 3 else 0.0
            oy = pr[4] if len(pr) > 4 else 0.0
            ring = []
            count = segs if arc is None else segs + 1
            for k in range(count):
                if arc is None:
                    th = 2 * math.pi * k / segs
                else:
                    th = math.radians(arc[0] + (arc[1] - arc[0]) * k / segs)
                c, sn = math.cos(th), math.sin(th)
                m = radial(th, i) if radial else 1.0
                x = rx * _sp(c, expo) * m + ox
                y = (rf if sn >= 0 else rb) * _sp(sn, expo) * m + oy
                ring.append(self.bm.verts.new(p + s * x + nn * y))
            rings.append(ring)
        closed = arc is None
        for i in range(n - 1):
            a, b = rings[i], rings[i + 1]
            cnt = len(a) if closed else len(a) - 1
            for k in range(cnt):
                k2 = (k + 1) % len(a)
                self.bm.faces.new((a[k], a[k2], b[k2], b[k]))
        if closed:
            if cap0:
                c0 = self.bm.verts.new(pts[0])
                for k in range(segs):
                    self.bm.faces.new((rings[0][(k + 1) % segs], rings[0][k], c0))
            if cap1:
                c1 = self.bm.verts.new(pts[-1])
                for k in range(segs):
                    self.bm.faces.new((rings[-1][k], rings[-1][(k + 1) % segs], c1))
        return rings

    def vertical(self, rows, segs=20, expo=2.0, cap0=True, cap1=True, center=(0.0, 0.0), arc=None, radial=None):
        """Loft along +Y. rows = [(y, rx, r_front, r_back, z_offset), ...]."""
        pts = [V(center[0], r[0], center[1] + (r[4] if len(r) > 4 else 0.0)) for r in rows]
        prof = [(r[1], r[2], r[3]) for r in rows]
        return self.sweep(pts, prof, FRONT, segs, cap0, cap1, expo, arc, radial)

    def ellipsoid(self, c, r, segs=16, rings=10):
        pts, prof = [], []
        for i in range(rings + 1):
            a = -math.pi / 2 + math.pi * i / rings
            pts.append(c + V(0, math.sin(a) * r[1], 0))
            w = max(math.cos(a), 0.0)
            prof.append((r[0] * w, r[2] * w, r[2] * w))
        self.sweep(pts, prof, FRONT, segs, False, False)

    def strand(self, pts, width, thick, out, segs=8, taper=1.0, root_scale=1.0):
        """A tapered, flattened lock of hair (or any spike) along pts.
        out: outward direction(s) the flat side faces."""
        n = len(pts)
        prof = []
        for i in range(n):
            t = i / (n - 1)
            f = (1.0 - t ** 1.6) ** taper
            f = max(f, 0.0)
            grow = root_scale + (1 - root_scale) * min(t * 4, 1.0)
            prof.append((width * f * grow + 0.0006, thick * f * grow + 0.0006, thick * f * grow + 0.0006))
        self.sweep(pts, prof, out, segs, True, True)

    def ribbon(self, pts, width, thick, out):
        prof = [(width, thick, thick)] * len(pts)
        self.sweep(pts, prof, out, 4, True, True, expo=8.0)

    def finish(self, subsurf=1, solidify=0.0, smooth=True, mirror_x=False):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        if mirror_x:
            me.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
            me.flip_normals()
        me.transform(G2B)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        if smooth:
            me.shade_smooth()
        else:
            me.shade_flat()
        if solidify > 0:
            m = ob.modifiers.new("solid", "SOLIDIFY")
            m.thickness = solidify
            m.offset = 1.0
        if subsurf:
            m = ob.modifiers.new("subd", "SUBSURF")
            m.levels = subsurf
            m.render_levels = subsurf
        # Recalculate normals outward
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        return ob


# ------------------------------------------------------------------ body

def build_head():
    p = Part("head")
    p.vertical([
        (0.030, 0.012, 0.010, 0.012, -0.082),
        (0.050, 0.040, 0.022, 0.030, -0.072),
        (0.080, 0.080, 0.050, 0.070, -0.050),
        (0.110, 0.114, 0.082, 0.105, -0.028),
        (0.145, 0.138, 0.118, 0.135, -0.012),
        (0.180, 0.150, 0.135, 0.152, -0.004),
        (0.220, 0.153, 0.138, 0.160, 0.002),
        (0.260, 0.145, 0.128, 0.155, 0.008),
        (0.300, 0.118, 0.100, 0.128, 0.012),
        (0.330, 0.072, 0.060, 0.080, 0.014),
        (0.343, 0.020, 0.016, 0.022, 0.014),
    ], segs=24, expo=2.25)
    # Neck
    p.vertical([(-0.06, 0.046, 0.044, 0.044), (0.04, 0.043, 0.040, 0.042, 0.005), (0.11, 0.045, 0.038, 0.05, 0.02)],
               segs=14, cap0=True, cap1=True)
    # Ears
    for sx in (-1, 1):
        p.sweep([V(0.138 * sx, 0.125, 0.012), V(0.152 * sx, 0.16, 0.018), V(0.148 * sx, 0.19, 0.022)],
                [(0.012, 0.006, 0.006), (0.016, 0.008, 0.008), (0.006, 0.004, 0.004)],
                V(sx, 0, 0), segs=8)
    return p.finish(1)


def torso_rows(scale=1.0, grow=0.0):
    rows = [
        (-0.03, 0.150, 0.100, 0.100),
        (0.08, 0.142, 0.098, 0.098),
        (0.20, 0.158, 0.112, 0.105),
        (0.32, 0.178, 0.128, 0.112),
        (0.42, 0.188, 0.122, 0.112),
        (0.50, 0.186, 0.106, 0.106),
        (0.555, 0.140, 0.080, 0.082),
        (0.59, 0.070, 0.052, 0.056),
    ]
    return [(y, rx * scale + grow, rf * scale + grow, rb * scale + grow) for y, rx, rf, rb in rows]


def build_torso():
    p = Part("torso")
    p.vertical(torso_rows(), segs=24, expo=2.3)
    return p.finish(1)


def build_chest_skin():
    # Collarbone / neck base that shows inside the collar.
    p = Part("neckline")
    p.vertical([(0.48, 0.07, 0.07, 0.05, -0.02), (0.56, 0.085, 0.07, 0.06, -0.02), (0.62, 0.055, 0.05, 0.05, -0.005)],
               segs=16)
    return p.finish(1)


def build_collar():
    p = Part("collar")
    p.vertical([(0.53, 0.105, 0.085, 0.095, 0.005), (0.60, 0.098, 0.08, 0.09, 0.012), (0.67, 0.104, 0.09, 0.098, 0.02)],
               segs=20, arc=(130, 410))
    return p.finish(1, solidify=0.012)


def build_lapels():
    p = Part("lapels")
    for sx in (-1, 1):
        pts = cubic(V(0.085 * sx, 0.56, -0.095), V(0.09 * sx, 0.46, -0.135), V(0.04 * sx, 0.3, -0.135),
                    V(0.0, 0.08, -0.102), 10)
        p.ribbon(pts, 0.03, 0.006, FRONT)
    return p.finish(1)


def build_belt():
    p = Part("belt")
    p.vertical([(0.045, 0.158, 0.108, 0.108), (0.115, 0.152, 0.104, 0.104)], segs=24, expo=2.3, cap0=False, cap1=False)
    p.sweep([V(0, 0.08, -0.108), V(0, 0.08, -0.118)], [(0.03, 0.024, 0.024)] * 2, UP, segs=4, expo=8)
    return p.finish(0, solidify=0.008)


def build_pelvis():
    p = Part("pelvis")
    p.vertical([
        (0.10, 0.148, 0.098, 0.100),
        (0.00, 0.163, 0.104, 0.116),
        (-0.09, 0.158, 0.092, 0.112),
        (-0.14, 0.120, 0.070, 0.085),
        (-0.165, 0.050, 0.030, 0.040),
    ], segs=22, expo=2.3)
    return p.finish(1)


def build_coat_tails():
    p = Part("coat_tails")
    rows = [
        (0.06, 0.168, 0.118, 0.118),
        (-0.06, 0.19, 0.13, 0.14),
        (-0.25, 0.235, 0.17, 0.185),
        (-0.45, 0.275, 0.21, 0.225),
        (-0.60, 0.30, 0.235, 0.25),
    ]
    p.vertical(rows, segs=28, expo=2.2, arc=(108, 432), cap0=False, cap1=False)
    return p.finish(1, solidify=0.014)


def build_coat_hem():
    p = Part("coat_hem")
    rows = [(-0.555, 0.297, 0.232, 0.247), (-0.615, 0.307, 0.242, 0.257)]
    p.vertical(rows, segs=28, expo=2.2, arc=(108, 432), cap0=False, cap1=False)
    return p.finish(1, solidify=0.016)


def build_skirt():
    p = Part("skirt")
    rows = [(0.07, 0.166, 0.112, 0.114), (-0.05, 0.2, 0.14, 0.145), (-0.2, 0.25, 0.19, 0.195), (-0.27, 0.27, 0.21, 0.215)]

    def pleat(th, i):
        return 1.0 + (0.0 if i == 0 else 0.05 * min(i, 2) / 2) * math.cos(th * 14)

    p.vertical(rows, segs=56, expo=2.2, cap0=False, cap1=False, radial=pleat)
    return p.finish(1, solidify=0.012)


def build_sash():
    p = Part("sash")
    pts = []
    rot = Matrix.Rotation(math.radians(32), 4, "Z")
    for i in range(33):
        a = 2 * math.pi * i / 32
        x = math.cos(a) * 0.205
        z = math.sin(a) * 0.142
        v = rot @ V(x, 0, z)
        pts.append(V(v.x, v.y + 0.33, v.z))
    p.sweep(pts, [(0.038, 0.009, 0.009)] * len(pts), [ (pt - V(0, 0.33, 0)).normalized() for pt in pts], 4, False, False, 8.0)
    # Knot at the hip and the hanging ends
    p.ellipsoid(V(0.13, 0.05, -0.1), (0.035, 0.03, 0.022))
    for k, (dx, dz) in enumerate(((0.02, -0.02), (-0.01, -0.03))):
        pts = bezier(V(0.13, 0.04, -0.105), V(0.15 + dx, -0.08, -0.12 + dz), V(0.14 + dx, -0.22 - k * 0.05, -0.1 + dz), 8)
        p.ribbon(pts, 0.026, 0.005, FRONT)
    return p.finish(1)


def build_breastplate():
    p = Part("breastplate")
    rows = torso_rows(1.0, 0.02)[2:6]
    p.vertical(rows, segs=24, expo=2.3, arc=(-10, 190), cap0=False, cap1=False)
    # Centre ridge
    p.sweep([V(0, 0.2, -0.135), V(0, 0.33, -0.152), V(0, 0.47, -0.13)], [(0.008, 0.006, 0.004)] * 3, UP, 6)
    return p.finish(1, solidify=0.016)


def build_faulds():
    p = Part("faulds")
    for k in range(8):
        a0 = 90 - 20 + k * 45
        p.vertical([(0.06, 0.172, 0.118, 0.12), (-0.18, 0.225, 0.165, 0.17)], segs=4, expo=2.2,
                   arc=(a0, a0 + 40), cap0=False, cap1=False)
    return p.finish(1, solidify=0.014)


def build_arm(name, sleeve_end=-0.30, fore=True):
    p = Part(name)
    if fore:
        p.vertical([(-0.25, 0.051, 0.051, 0.051), (-0.33, 0.054, 0.052, 0.054), (-0.40, 0.046, 0.044, 0.044),
                    (-0.47, 0.037, 0.034, 0.034)], segs=14)
    else:
        p.vertical([(0.035, 0.03, 0.03, 0.03), (0.0, 0.066, 0.064, 0.064), (-0.12, 0.064, 0.062, 0.062),
                    (-0.24, 0.056, 0.055, 0.055), (-0.29, 0.054, 0.052, 0.052)], segs=14)
    return p.finish(1)


def build_cuff():
    p = Part("cuff")
    p.vertical([(-0.415, 0.05, 0.05, 0.05), (-0.45, 0.056, 0.056, 0.056), (-0.465, 0.055, 0.055, 0.055)],
               segs=16, cap0=False, cap1=False)
    return p.finish(1, solidify=0.008)


def build_pauldron(name, armour=False):
    p = Part(name)
    if armour:
        for k in range(3):
            y = 0.06 - k * 0.055
            r = 0.115 - k * 0.012
            p.vertical([(y + 0.03, r * 0.55, r * 0.55, r * 0.55, 0), (y, r, r * 0.9, r * 0.95), (y - 0.05, r * 1.02, r * 0.92, r * 0.96)],
                       segs=20, arc=(-110, 110), cap0=False, cap1=False)
        return p.finish(1, solidify=0.012)
    p.vertical([(0.072, 0.02, 0.02, 0.02, 0.0), (0.058, 0.064, 0.06, 0.064), (0.02, 0.088, 0.08, 0.084),
                (-0.035, 0.084, 0.076, 0.08), (-0.062, 0.066, 0.064, 0.064)], segs=18, cap1=False)
    return p.finish(1, solidify=0.008)


def build_hand(name, mirror):
    p = Part(name)
    # Palm and fingers as a relaxed fist
    p.vertical([(-0.47, 0.03, 0.021, 0.021), (-0.505, 0.038, 0.024, 0.022), (-0.55, 0.04, 0.027, 0.024),
                (-0.588, 0.036, 0.027, 0.024, -0.006), (-0.61, 0.027, 0.02, 0.018, -0.01), (-0.62, 0.011, 0.009, 0.009, -0.01)],
               segs=12, expo=2.4)
    # Thumb
    p.sweep(bezier(V(-0.028, -0.5, -0.016), V(-0.04, -0.54, -0.04), V(-0.02, -0.565, -0.05), 6),
            [(0.013, 0.012, 0.012)] * 5 + [(0.008, 0.007, 0.007)], UP, segs=8)
    return p.finish(1, mirror_x=mirror)


def build_leg(name, part):
    p = Part(name)
    if part == "thigh":
        p.vertical([(0.06, 0.07, 0.07, 0.07), (0.0, 0.088, 0.086, 0.092), (-0.18, 0.08, 0.082, 0.082),
                    (-0.36, 0.064, 0.064, 0.064), (-0.46, 0.058, 0.058, 0.058)], segs=16)
    else:
        p.vertical([(-0.42, 0.058, 0.058, 0.058), (-0.52, 0.056, 0.05, 0.062, 0.004), (-0.66, 0.046, 0.044, 0.046),
                    (-0.74, 0.044, 0.04, 0.044)], segs=16)
    return p.finish(1)


def build_boot():
    p = Part("boot")
    # Shaft with a folded cuff
    p.vertical([(-0.85, 0.056, 0.058, 0.06), (-0.72, 0.058, 0.058, 0.06), (-0.6, 0.064, 0.064, 0.064),
                (-0.53, 0.074, 0.074, 0.074), (-0.5, 0.074, 0.074, 0.074)], segs=18, cap1=False)
    # Foot from heel to toe
    foot = [V(0, -0.86, 0.055), V(0, -0.87, 0.0), V(0, -0.875, -0.07), V(0, -0.885, -0.13), V(0, -0.89, -0.155)]
    prof = [(0.045, 0.035, 0.02), (0.056, 0.04, 0.035), (0.058, 0.03, 0.04), (0.05, 0.02, 0.028), (0.025, 0.012, 0.012)]
    p.sweep(foot, prof, V(0, -1, 0), segs=16, expo=2.6)
    # Sole
    p.sweep([V(0, -0.905, 0.07), V(0, -0.905, -0.16)], [(0.058, 0.012, 0.012)] * 2, V(0, -1, 0), segs=12, expo=4)
    return p.finish(1)


# ------------------------------------------------------------------ hair

C = V(0, 0.195, 0.012)  # skull centre in head space
CAP_R = (0.164, 0.166, 0.172)


def on_cap(yaw, pitch, lift=0.0):
    """Point on the hair cap. yaw 0 = front (-Z), 90 = +X side; pitch 90 = top."""
    yw, pt = math.radians(yaw), math.radians(pitch)
    d = V(math.sin(yw) * math.cos(pt), math.sin(pt), -math.cos(yw) * math.cos(pt))
    return C + V(d.x * (CAP_R[0] + lift), d.y * (CAP_R[1] + lift), d.z * (CAP_R[2] + lift)), d


def cap(p, hairline=0.255, nape=0.06):
    segs, rings = 28, 16
    bm = p.bm
    grid = []
    for i in range(rings + 1):
        pitch = -50 + 140 * i / rings  # -50 .. 90
        row = []
        for k in range(segs):
            yaw = 360 * k / segs
            pos, d = on_cap(yaw, min(pitch, 89.9))
            row.append(pos)
        grid.append(row)

    def keep(pos):
        z = pos.z
        if z < -0.03 and pos.y < hairline + (abs(pos.x) * 0.25):
            return False
        if z < 0.06 and pos.y < 0.12:
            return False
        if pos.y < nape:
            return False
        return True

    vs = [[bm.verts.new(pos) for pos in row] for row in grid]
    for i in range(rings):
        for k in range(segs):
            k2 = (k + 1) % segs
            quad = (vs[i][k], vs[i][k2], vs[i + 1][k2], vs[i + 1][k])
            if all(keep(v.co) for v in quad):
                bm.faces.new(quad)
    top = bm.verts.new(C + V(0, CAP_R[1], 0))
    for k in range(segs):
        bm.faces.new((vs[rings][k], vs[rings][(k + 1) % segs], top))
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")


def lock(p, yaw, pitch, tip, ctrl=None, width=0.03, thick=0.012, n=10, lift=0.004, taper=1.0, curl=None):
    root, d = on_cap(yaw, pitch, lift)
    if ctrl is None:
        ctrl = root + d * 0.06 + (tip - root) * 0.4
    if curl is not None:
        pts = cubic(root, ctrl, curl, tip, n)
    else:
        pts = bezier(root, ctrl, tip, n)
    outs = []
    for pt in pts:
        o = pt - C
        o.y *= 0.4
        outs.append(o.normalized() if o.length > 1e-4 else d)
    p.strand(pts, width, thick, outs, segs=8, taper=taper)


def bangs(p, count=7, length=0.13, spread=1.0, sweep=0.0, top=78):
    for i in range(count):
        t = i / (count - 1) - 0.5
        yaw = t * 100 * spread
        root, d = on_cap(yaw, top - abs(t) * 20)
        tipdir = on_cap(yaw * 1.15 + sweep * 30, 8 + abs(t) * 18, 0.03)[0]
        tip = V(tipdir.x + sweep * 0.03, max(0.17, root.y - length - abs(t) * 0.05) + (0.02 if i % 2 else 0.0), tipdir.z)
        ctrl = root + d * 0.07 + V(0, 0.0, -0.03)
        w = 0.05 if i % 2 == 0 else 0.042
        lock(p, yaw, top - abs(t) * 20, tip, ctrl, width=w, thick=0.016)


def side_locks(p, length=0.15, width=0.042):
    for sx in (-1, 1):
        root, d = on_cap(72 * sx, 40)
        tip = V(0.142 * sx, 0.2 - length, -0.075)
        lock(p, 72 * sx, 40, tip, root + V(0.04 * sx, -0.04, -0.03), width=width, thick=0.016)
        root2, d2 = on_cap(95 * sx, 30)
        lock(p, 95 * sx, 30, V(0.16 * sx, 0.2 - length * 0.75, -0.01), root2 + V(0.05 * sx, -0.03, 0), width=0.045, thick=0.018)


def back_fringe(p, y_tip=0.06, count=9, out=0.03, width=0.055):
    for i in range(count):
        yaw = 120 + 120 * i / (count - 1)
        root, d = on_cap(yaw, 35)
        dirx, dirz = math.sin(math.radians(yaw)), -math.cos(math.radians(yaw))
        tip = V(dirx * (0.15 + out), y_tip - (0.015 if i % 2 else 0), C.z + dirz * (0.16 + out))
        lock(p, yaw, 35, tip, root + d * 0.05 + V(0, -0.04, 0), width=width, thick=0.02)


def build_hair(style):
    p = Part("hair_%d" % style)
    if style == 5:
        cap(p, hairline=0.3)
    else:
        cap(p)
    if style == 0:  # Short spikes
        bangs(p, 7, 0.12, sweep=0.25)
        side_locks(p, 0.13)
        spikes = [(150, 70), (180, 66), (210, 70), (120, 55), (240, 55), (135, 30), (180, 35), (225, 30),
                  (90, 62), (270, 62), (160, 10), (200, 10), (180, 85)]
        for yaw, pitch in spikes:
            root, d = on_cap(yaw, pitch)
            tip = root + d * 0.12 + V(0, -0.03, 0.04)
            lock(p, yaw, pitch, tip, root + d * 0.08, width=0.065, thick=0.028, n=8)
    elif style == 1:  # Long straight
        bangs(p, 7, 0.14)
        for sx in (-1, 1):
            for k in range(3):
                yaw = (70 + k * 15) * sx
                root, d = on_cap(yaw, 40 - k * 6)
                tip = V((0.15 + k * 0.03) * sx, -0.28 - k * 0.04, -0.05 + k * 0.04)
                lock(p, yaw, 40 - k * 6, tip, root + V(0.06 * sx, -0.08, 0), width=0.05, thick=0.018, n=12)
        for i in range(11):
            yaw = 112 + 136 * i / 10
            root, d = on_cap(yaw, 50)
            dirx, dirz = math.sin(math.radians(yaw)), -math.cos(math.radians(yaw))
            tip = V(dirx * 0.2, -0.46 + (0.04 if i % 2 else 0), C.z + dirz * 0.12 + 0.12)
            lock(p, yaw, 50, tip, root + d * 0.07 + V(0, -0.06, 0.02), curl=V(dirx * 0.21, -0.15, C.z + dirz * 0.2 + 0.06),
                 width=0.065, thick=0.022, n=14)
    elif style == 2:  # High ponytail
        bangs(p, 5, 0.12, spread=0.9)
        side_locks(p, 0.16, 0.036)
        tie = V(0, 0.33, 0.14)
        p.sweep([tie + V(0, 0.0, -0.02), tie + V(0, 0.0, 0.03)], [(0.035, 0.035, 0.035)] * 2, UP, 12)
        for k in range(6):
            a = 2 * math.pi * k / 6
            o = V(math.cos(a) * 0.018, math.sin(a) * 0.018, 0)
            tip = V(o.x * 3, -0.24 + (k % 3) * 0.03, 0.27 + o.y * 2)
            pts = cubic(tie + o, tie + V(o.x, 0.08 + o.y, 0.12), V(o.x * 2, 0.0, 0.32), tip, 14)
            outs = [((pt - V(0, 0, 0.1)).normalized()) for pt in pts]
            p.strand(pts, 0.05, 0.036, outs, 8, 1.0)
    elif style == 3:  # Bob
        bangs(p, 9, 0.13, spread=1.05)
        for i in range(15):
            yaw = 62 + 236 * i / 14
            root, d = on_cap(yaw, 40)
            dirx, dirz = math.sin(math.radians(yaw)), -math.cos(math.radians(yaw))
            tip = V(dirx * 0.15, 0.035 + (0.012 if i % 2 else 0), C.z + dirz * 0.15)
            lock(p, yaw, 40, tip, root + d * 0.06 + V(0, -0.02, 0), curl=V(dirx * 0.21, 0.08, C.z + dirz * 0.21),
                 width=0.062, thick=0.022, n=12)
    elif style == 4:  # Twin tails
        bangs(p, 7, 0.13)
        side_locks(p, 0.14, 0.038)
        back_fringe(p, 0.08, 7, 0.0, 0.05)
        for sx in (-1, 1):
            tie = V(0.155 * sx, 0.27, 0.07)
            p.sweep([tie + V(-0.02 * sx, 0, 0), tie + V(0.025 * sx, 0, 0)], [(0.032, 0.032, 0.032)] * 2, FRONT, 12)
            for k in range(4):
                a = 2 * math.pi * k / 4
                o = V(0, math.cos(a) * 0.014, math.sin(a) * 0.014)
                tip = V((0.3 + k * 0.02) * sx, -0.32 + k * 0.03, 0.12 + o.z * 3)
                pts = cubic(tie + o, tie + V(0.12 * sx, 0.04, 0.02) + o, V(0.3 * sx, -0.08, 0.1), tip, 14)
                outs = [V(sx, 0, 0.3).normalized()] * len(pts)
                p.strand(pts, 0.05, 0.032, outs, 8, 1.0)
    elif style == 5:  # Swept back
        for i in range(9):
            t = i / 8 - 0.5
            yaw = t * 110
            root, d = on_cap(yaw, 25 + abs(t) * 10)
            back_pt, _ = on_cap(180 + t * 40, 20, 0.04)
            top_pt, _ = on_cap(yaw * 0.5, 80, 0.05)
            pts = cubic(root, root + V(0, 0.07, -0.02), top_pt, back_pt + V(0, -0.02, 0.05), 14)
            outs = [((pt - C).normalized()) for pt in pts]
            p.strand(pts, 0.052, 0.02, outs, 8, 0.6, root_scale=0.6)
        back_fringe(p, 0.05, 9, 0.05, 0.06)
        side_locks(p, 0.08, 0.04)
    return p.finish(1)


# ------------------------------------------------------------------ weapons

def blade(p, base, length, width, thick, tip_len, curve=0.0, serrate=0):
    n = 12
    pts, prof = [], []
    for i in range(n + 1):
        t = i / n
        y = base + length * t
        w = width * (1.0 - 0.18 * t)
        if serrate and 0.15 < t < 0.85:
            w *= 1.0 + 0.25 * (i % 2)
        pts.append(V(curve * t * t, y, 0))
        prof.append((w * 0.5, thick, thick))
    tip_base = pts[-1]
    for k in range(1, 4):
        t = k / 3
        pts.append(tip_base + V(curve * 0.3 * t, tip_len * t, 0))
        w = width * 0.82 * (1 - t ** 1.3)
        prof.append((w * 0.5 + 0.0008, thick * (1 - t) + 0.0008, thick * (1 - t) + 0.0008))
    # Diamond cross-section: expo 1 makes a rhombus.
    p.sweep(pts, prof, V(0, 0, -1), segs=4, expo=1.0)


def build_weapon(kind):
    sizes = {
        "sword": (0.95, 0.065, 0.24, 0.2),
        "dagger": (0.38, 0.05, 0.12, 0.13),
        "greatsword": (1.35, 0.12, 0.36, 0.34),
        "husk": (0.95, 0.065, 0.18, 0.2),
        "warden": (1.25, 0.16, 0.3, 0.2),
    }
    blade_len, blade_w, guard_w, grip_len = sizes[kind]
    base = grip_len * 0.5 + 0.02
    b = Part("w_%s_blade" % kind)
    if kind == "warden":
        # Broad cleaver with a hooked back
        pts = [V(0, base, 0), V(0.01, base + blade_len * 0.5, 0), V(0.03, base + blade_len, 0), V(0.0, base + blade_len + 0.16, 0)]
        prof = [(0.07, 0.012, 0.012), (0.085, 0.012, 0.012), (0.1, 0.01, 0.01), (0.02, 0.003, 0.003)]
        b.sweep(pts, prof, V(0, 0, -1), segs=4, expo=1.0)
    else:
        blade(b, base - 0.01, blade_len - 0.06, blade_w, 0.011 if kind != "greatsword" else 0.016, 0.16 if kind != "dagger" else 0.09,
              serrate=1 if kind == "husk" else 0)
    b.finish(0, smooth=False)
    g = Part("w_%s_guard" % kind)
    gy = grip_len * 0.5 + 0.005
    if kind in ("sword", "greatsword", "dagger"):
        # Swept cross-guard with curled ends and a central block
        pts = cubic(V(-guard_w * 0.5, gy + 0.04, 0), V(-guard_w * 0.25, gy - 0.01, 0), V(guard_w * 0.25, gy - 0.01, 0),
                    V(guard_w * 0.5, gy + 0.04, 0), 12)
        g.sweep(pts, [(0.016, 0.018, 0.018)] * 4 + [(0.02, 0.02, 0.02)] * 4 + [(0.016, 0.018, 0.018)] * 4, V(0, 0, -1), 8)
        g.vertical([(gy - 0.02, 0.034, 0.022, 0.022), (gy + 0.035, 0.03, 0.02, 0.02)], segs=8, expo=3)
    else:
        g.sweep([V(-guard_w * 0.5, gy, 0), V(guard_w * 0.5, gy, 0)], [(0.025, 0.02, 0.02)] * 2, V(0, 0, -1), 6, expo=3)
    # Pommel
    g.ellipsoid(V(0, -grip_len * 0.5 - 0.022, 0), (0.03, 0.03, 0.03), 12, 8)
    g.finish(1)
    gr = Part("w_%s_grip" % kind)
    n = 9
    pts = [V(0, -grip_len * 0.5 + grip_len * i / (n - 1), 0) for i in range(n)]
    prof = [((0.021 if i % 2 else 0.024),) * 3 for i in range(n)]
    gr.sweep(pts, prof, FRONT, 10)
    gr.finish(1)


def build_bow():
    """Recurve bow in the left palm's frame: grip at the origin, limbs along
    +-Z, the string side toward +Y (the archer). Tips at (0, 0.1, +-0.61)."""
    limbs = Part("w_bow_limbs")
    for sz in (-1.0, 1.0):
        pts = cubic(V(0, 0.0, 0.05 * sz), V(0, -0.05, 0.3 * sz), V(0, -0.03, 0.5 * sz), V(0, 0.1, 0.61 * sz), 14)
        n = len(pts)
        prof = []
        for i in range(n):
            t = i / (n - 1)
            prof.append((0.024 - 0.012 * t, 0.013 - 0.005 * t, 0.013 - 0.005 * t))
        limbs.sweep(pts, prof, V(0, 1, 0), 8)
        # Horn nock at the tip
        limbs.ellipsoid(V(0, 0.1, 0.612 * sz), (0.011, 0.011, 0.016), 8, 6)
    limbs.finish(1)
    grip = Part("w_bow_grip")
    pts = [V(0, 0.0, -0.08 + 0.16 * i / 6) for i in range(7)]
    prof = [(0.024, 0.03, 0.026)] * 7
    grip.sweep(pts, prof, V(0, 1, 0), 10)
    # Arrow shelf
    grip.ellipsoid(V(0.022, 0.012, -0.075), (0.012, 0.01, 0.02), 8, 6)
    grip.finish(1)


def build_arrow():
    """Arrow along +Y from the nock (y = 0) to the point (y = 0.8)."""
    a = Part("w_arrow")
    a.vertical([(0.0, 0.008, 0.008, 0.008), (0.012, 0.007, 0.007, 0.007), (0.72, 0.0065, 0.0065, 0.0065)], segs=6)
    # Head: flat leaf point
    a.sweep([V(0, 0.71, 0), V(0, 0.74, 0), V(0, 0.8, 0)], [(0.012, 0.004, 0.004), (0.02, 0.005, 0.005), (0.001, 0.001, 0.001)],
            V(0, 0, -1), 4, expo=1.0)
    # Fletching: three vanes
    for k in range(3):
        ang = math.radians(90 + 120 * k)
        d = (math.cos(ang), math.sin(ang))
        pts = [V(d[0] * 0.008, 0.03, d[1] * 0.008), V(d[0] * 0.03, 0.07, d[1] * 0.03), V(d[0] * 0.012, 0.16, d[1] * 0.012)]
        a.sweep(pts, [(0.002, 0.004, 0.004), (0.002, 0.012, 0.012), (0.002, 0.003, 0.003)],
                V(-d[1], 0, d[0]), 4, expo=1.0)
    a.finish(0, smooth=False)


# ------------------------------------------------------------------ main

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_head()
    build_torso()
    build_chest_skin()
    build_collar()
    build_lapels()
    build_belt()
    build_pelvis()
    build_coat_tails()
    build_coat_hem()
    build_skirt()
    build_sash()
    build_breastplate()
    build_faulds()
    build_arm("arm_upper", fore=False)
    build_arm("arm_fore", fore=True)
    build_cuff()
    build_pauldron("pauldron")
    build_pauldron("pauldron_armour", True)
    build_hand("hand_r", False)
    build_hand("hand_l", True)
    build_leg("thigh", "thigh")
    build_leg("shin", "shin")
    build_boot()
    for s in range(6):
        build_hair(s)
    for k in ("sword", "dagger", "greatsword", "husk", "warden"):
        build_weapon(k)
    build_bow()
    build_arrow()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True,
                              export_materials="NONE", export_texcoords=False, export_animations=False)
    print("exported", OUT, len(bpy.data.objects), "parts")


if __name__ == "__main__":
    main()
