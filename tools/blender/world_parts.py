"""Builds SPIRE's world kit (houses, trees, rocks, lamps) and exports one glTF.

Run with Blender 4.2+ (tested 5.3):
    blender --background --python tools/blender/world_parts.py
or with the `bpy` Python module:
    python tools/blender/world_parts.py

Like the character kit, everything is written in Godot coordinates (Y up,
fronts face -Z) and split into one mesh per colour, so the toon shader can
colour each one in Godot. Foliage gets normals pointing out from the canopy
centre, which gives the soft painted look under cel shading.
"""

import math
import os
import random

import bpy  # noqa: I001 (bpy must load before bmesh/mathutils)
import bmesh
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "models", "world_parts.glb")
G2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def V(x, y, z):
    return Vector((x, y, z))


class Part:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.custom_center = None

    def box(self, center, size, rot=(0, 0, 0), bevel=0.0):
        m = (Matrix.Translation(center) @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
             @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Diagonal((size[0], size[1], size[2], 1)))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        if bevel > 0:
            edges = list({e for v in res["verts"] for e in v.link_edges})
            bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=1, affect="EDGES", profile=0.5)
        return res

    def prism_x(self, x0, x1, pts2d):
        """Extrude a 2D (z, y) polygon along X from x0 to x1."""
        a = [self.bm.verts.new(V(x0, y, z)) for z, y in pts2d]
        b = [self.bm.verts.new(V(x1, y, z)) for z, y in pts2d]
        self.bm.faces.new(list(reversed(a)))
        self.bm.faces.new(b)
        n = len(pts2d)
        for i in range(n):
            j = (i + 1) % n
            self.bm.faces.new((a[i], a[j], b[j], b[i]))

    def ico(self, center, radius, subdiv=2, jitter=0.0, seed=0, scale=(1, 1, 1)):
        m = Matrix.Translation(center) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1))
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=radius, matrix=m)
        if jitter:
            for v in res["verts"]:
                d = (v.co - center)
                n = noise.noise(v.co * 1.7 + V(seed * 3.1, seed * 1.3, 0))
                v.co = v.co + d.normalized() * n * jitter * radius
        return res

    def tube(self, pts, radii, segs=8):
        rings = []
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            s = V(0, 0, 1).cross(t)
            if s.length < 1e-4:
                s = V(1, 0, 0)
            s.normalize()
            n = t.cross(s).normalized()
            ring = []
            for k in range(segs):
                a = 2 * math.pi * k / segs
                ring.append(self.bm.verts.new(p + (s * math.cos(a) + n * math.sin(a)) * radii[i]))
            rings.append(ring)
        for i in range(len(rings) - 1):
            for k in range(segs):
                k2 = (k + 1) % segs
                self.bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
        c = self.bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1] * 0.5)
        for k in range(segs):
            self.bm.faces.new((rings[-1][k], rings[-1][(k + 1) % segs], c))

    def finish(self, smooth=False, subsurf=0, foliage_center=None):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        if foliage_center is not None:
            me.shade_smooth()
            normals = []
            for v in me.vertices:
                d = v.co - foliage_center
                d.y *= 0.8
                normals.append(d.normalized())
            me.normals_split_custom_set_from_vertices(normals)
        elif smooth:
            me.shade_smooth()
        else:
            me.shade_flat()
        me.transform(G2B)
        if subsurf:
            m = ob.modifiers.new("subd", "SUBSURF")
            m.levels = subsurf
        return ob


# ------------------------------------------------------------------ houses

HOUSES = {
    # name: (width, depth, wall height, pitch degrees, chimney side)
    "house_a": (6.0, 5.5, 3.6, 38, 1),
    "house_b": (5.4, 5.0, 4.8, 44, -1),
    "house_c": (7.2, 6.0, 3.8, 34, 1),
}
FOUND = 0.55


def build_house(name, w, d, h, pitch, chim):
    wall, timber, roof, stone, glass, door = (Part(name + s) for s in ("_wall", "_timber", "_roof", "_stone", "_glass", "_door"))
    top = FOUND + h
    # Foundation and plaster walls
    stone.box(V(0, FOUND * 0.5, 0), (w + 0.35, FOUND, d + 0.35), bevel=0.06)
    wall.box(V(0, FOUND + h * 0.5, 0), (w, h, d))
    # Gable ends (plaster) on the X sides
    rise = (d * 0.5) * math.tan(math.radians(pitch))
    for sx in (-1, 1):
        x0 = sx * w * 0.5
        wall.prism_x(x0 - 0.05 * sx if sx > 0 else x0, x0 if sx > 0 else x0 + 0.05,
                     [(-d * 0.5, top), (d * 0.5, top), (0, top + rise)])
    # Timber frame: corner posts, sill and top beams, mid rail, braces
    t = 0.2
    out = 0.07
    for sx in (-1, 1):
        for sz in (-1, 1):
            timber.box(V(sx * (w * 0.5 + out * 0.3), FOUND + h * 0.5, sz * (d * 0.5 + out * 0.3)), (t + 0.06, h, t + 0.06))
    for y in (FOUND + 0.1, top - 0.1, FOUND + h * 0.55):
        for sz in (-1, 1):
            timber.box(V(0, y, sz * (d * 0.5 + out * 0.5)), (w + 0.1, 0.16, t * 0.6))
        for sx in (-1, 1):
            timber.box(V(sx * (w * 0.5 + out * 0.5), y, 0), (t * 0.6, 0.16, d + 0.1))
    # Diagonal braces in the lower panels of the front and back
    lower = h * 0.55
    for sz in (-1, 1):
        for sx in (-1, 1):
            cx = sx * w * 0.34
            ln = math.hypot(w * 0.22, lower)
            ang = math.atan2(w * 0.22, lower) * -sx
            timber.box(V(cx, FOUND + lower * 0.5, sz * (d * 0.5 + out * 0.5)), (0.14, ln, t * 0.5), rot=(0, 0, ang))
    # Gable timber: ridge king post and rafters
    for sx in (-1, 1):
        x = sx * (w * 0.5 + 0.06)
        timber.box(V(x, top + rise * 0.5, 0), (0.12, rise, 0.16))
    # Roof: overlapping tile rows on both slopes, plus a ridge cap
    over = 0.55
    D = d * 0.5 + over
    p = math.radians(pitch)
    L = D / math.cos(p)
    rows = 6
    ridge_y = top + rise + 0.12
    for sz in (-1, 1):
        for r in range(rows):
            u0 = (r / rows) * L
            u1 = ((r + 1) / rows) * L + 0.12
            mid = (u0 + u1) * 0.5
            c = V(0, ridge_y - math.sin(p) * mid + 0.04 * (r % 2), sz * math.cos(p) * mid)
            roof.box(c, (w + 1.1, 0.13, (u1 - u0)), rot=(p * sz, 0, 0), bevel=0.03)
    roof.box(V(0, ridge_y + 0.04, 0), (w + 1.2, 0.2, 0.32), bevel=0.05)
    # Chimney
    cx = chim * w * 0.28
    cz = d * 0.18
    ch_base = top + rise * (1 - cz / (d * 0.5)) - 0.4
    stone.box(V(cx, ch_base + 1.1, cz), (0.75, 2.2, 0.75), bevel=0.04)
    stone.box(V(cx, ch_base + 2.25, cz), (0.9, 0.18, 0.9), bevel=0.03)
    # Door with frame and a small awning
    fz = -d * 0.5
    door.box(V(0, FOUND + 1.05, fz - 0.04), (1.15, 2.1, 0.12))
    for k in range(4):
        door.box(V(-0.43 + k * 0.29, FOUND + 1.05, fz - 0.11), (0.04, 2.0, 0.03))
    timber.box(V(0, FOUND + 2.18, fz - 0.1), (1.5, 0.18, 0.2))
    for sx in (-1, 1):
        timber.box(V(sx * 0.66, FOUND + 1.08, fz - 0.1), (0.16, 2.16, 0.2))
    roof.box(V(0, FOUND + 2.55, fz - 0.42), (1.9, 0.1, 0.9), rot=(math.radians(-22), 0, 0), bevel=0.02)
    stone.box(V(0, FOUND - 0.1, fz - 0.55), (1.6, 0.2, 0.7), bevel=0.04)
    # Windows: glowing panes, frames, cross bars, shutters
    wins = [(sx * w * 0.3, FOUND + h * 0.62, fz, 0) for sx in (-1, 1)]
    wins += [(sx * (w * 0.5), FOUND + h * 0.62, 0, sx) for sx in (-1, 1)]
    if h > 4.2:
        wins += [(0, FOUND + h * 0.82, fz, 0)]
    for x, y, z, side in wins:
        ws = 0.9
        if side == 0:
            glass.box(V(x, y, z - 0.03), (ws, ws, 0.06))
            for dx, dy, sw, sh in ((0, ws * 0.5 + 0.06, ws + 0.3, 0.12), (0, -ws * 0.5 - 0.06, ws + 0.36, 0.14),
                                   (ws * 0.5 + 0.06, 0, 0.12, ws + 0.12), (-ws * 0.5 - 0.06, 0, 0.12, ws + 0.12),
                                   (0, 0, 0.05, ws), (0, 0, ws, 0.05)):
                timber.box(V(x + dx, y + dy, z - 0.09), (sw, sh, 0.1))
            for sx in (-1, 1):
                door.box(V(x + sx * (ws * 0.5 + 0.35), y, z - 0.2), (0.5, ws + 0.1, 0.05), rot=(0, sx * 0.35, 0))
        else:
            glass.box(V(x + side * 0.03, y, z), (0.06, ws, ws))
            for dz, dy, sz_, sh in ((0, ws * 0.5 + 0.06, ws + 0.3, 0.12), (0, -ws * 0.5 - 0.06, ws + 0.36, 0.14),
                                    (ws * 0.5 + 0.06, 0, 0.12, ws + 0.12), (-ws * 0.5 - 0.06, 0, 0.12, ws + 0.12),
                                    (0, 0, 0.05, ws), (0, 0, ws, 0.05)):
                timber.box(V(x + side * 0.09, y + dy, z + dz), (0.1, sh, sz_))
    # Flower boxes under the front windows
    for x, y, z, side in wins[:2]:
        timber.box(V(x, y - 0.62, z - 0.2), (1.1, 0.22, 0.3))
    for prt in (wall, timber, roof, stone, glass, door):
        prt.finish()
    flowers = Part(name + "_flowers")
    for x, y, z, side in wins[:2]:
        for k in range(5):
            flowers.ico(V(x - 0.42 + k * 0.21, y - 0.42, z - 0.22), 0.11, 1, 0.3, k)
    flowers.finish(foliage_center=None, smooth=True)


# ------------------------------------------------------------------ trees

def build_tree(name, seed, height, crown_r, pine=False):
    rnd = random.Random(seed)
    trunk = Part(name + "_trunk")
    leaves = Part(name + "_leaves")
    base = V(0, 0, 0)
    if pine:
        trunk.tube([V(0, -0.2, 0), V(0, height * 0.5, 0), V(0, height, 0)], [0.32, 0.2, 0.06], 8)
        tiers = 4
        for i in range(tiers):
            y = height * 0.3 + i * height * 0.19
            r = crown_r * (1.0 - i * 0.2)
            # A cone tier with a lumpy hem
            m = Matrix.Translation(V(0, y, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
            res = bmesh.ops.create_cone(leaves.bm, cap_ends=True, segments=10, radius1=r, radius2=0.05,
                                        depth=height * 0.32, matrix=m)
            for v in res["verts"]:
                if v.co.y < y:
                    v.co.y -= 0.18 * (0.5 + 0.5 * math.sin(math.atan2(v.co.z, v.co.x) * 5 + i))
        trunk.finish(smooth=True)
        leaves.finish(foliage_center=V(0, height * 0.55, 0))
        return
    # Broadleaf: a curved trunk that forks into three limbs
    top = V(rnd.uniform(-0.2, 0.2), height * 0.55, rnd.uniform(-0.2, 0.2))
    trunk.tube([V(0, -0.2, 0), V(0, height * 0.2, 0), V(top.x * 0.5, height * 0.4, top.z * 0.5), top],
               [0.38, 0.3, 0.25, 0.22], 9)
    # Root flare
    for k in range(4):
        a = k * math.pi / 2 + 0.4
        trunk.tube([V(0, 0.5, 0), V(math.cos(a) * 0.35, 0.15, math.sin(a) * 0.35), V(math.cos(a) * 0.6, -0.1, math.sin(a) * 0.6)],
                   [0.16, 0.13, 0.06], 6)
    centers = []
    for k in range(3):
        a = k * 2 * math.pi / 3 + rnd.uniform(-0.3, 0.3)
        end = top + V(math.cos(a) * crown_r * 0.55, height * rnd.uniform(0.22, 0.32), math.sin(a) * crown_r * 0.55)
        mid = (top + end) * 0.5 + V(0, -0.2, 0)
        trunk.tube([top, mid, end], [0.2, 0.15, 0.08], 7)
        centers.append(end)
    trunk.finish(smooth=True)
    cc = V(top.x, height * 0.8, top.z)
    # Canopy: a cloud of lumpy blobs around the limb ends and the crown centre
    blobs = [(cc + V(0, 0.2, 0), crown_r * 0.85)]
    for c in centers:
        blobs.append((c, crown_r * rnd.uniform(0.55, 0.7)))
    for k in range(5):
        a = rnd.uniform(0, 2 * math.pi)
        r = crown_r * rnd.uniform(0.5, 0.8)
        blobs.append((cc + V(math.cos(a) * r, rnd.uniform(-0.5, 0.9), math.sin(a) * r), crown_r * rnd.uniform(0.4, 0.55)))
    for i, (c, r) in enumerate(blobs):
        leaves.ico(c, r, 2, 0.28, seed * 10 + i, (1, 0.82, 1))
    leaves.finish(foliage_center=cc)


# ------------------------------------------------------------------ rocks, lamp

def build_rock(name, seed):
    p = Part(name)
    rnd = random.Random(seed)
    res = p.ico(V(0, 0, 0), 1.0, 1, 0.0)
    for v in res["verts"]:
        n = noise.noise(v.co * 1.3 + V(seed, seed * 0.7, 0))
        v.co = v.co * (1.0 + n * 0.35 + rnd.uniform(-0.05, 0.05))
        if v.co.y < -0.2:
            v.co.y = -0.2 + (v.co.y + 0.2) * 0.3
    # A smaller rock leaning on the side
    res2 = p.ico(V(0.9, -0.25, 0.3), 0.45, 1, 0.0)
    for v in res2["verts"]:
        v.co = v.co + (v.co - V(0.9, -0.25, 0.3)) * noise.noise(v.co * 2.0) * 0.3
    p.finish()


def build_ruin_wall(name, height, seed):
    """A 2.0 x height x 0.8 wall section of stacked, slightly uneven stone blocks."""
    rnd = random.Random(seed)
    p = Part(name)
    course = 0.45
    rows = max(2, round(height / course))
    for r in range(rows):
        y0 = r * height / rows
        bh = height / rows
        x = -1.0 + (0.0 if r % 2 == 0 else -0.35)
        while x < 1.0:
            bw = rnd.uniform(0.55, 0.85)
            x0, x1 = max(x, -1.0), min(x + bw, 1.0)
            if x1 - x0 > 0.12:
                # Top courses crumble away toward one end
                if r == rows - 1 and rnd.random() < 0.35:
                    x += bw
                    continue
                c = V((x0 + x1) * 0.5, y0 + bh * 0.5, rnd.uniform(-0.03, 0.03))
                p.box(c, (x1 - x0 - 0.04, bh - 0.04, 0.8 + rnd.uniform(-0.04, 0.06)),
                      rot=(0, rnd.uniform(-0.03, 0.03), rnd.uniform(-0.02, 0.02)), bevel=0.05)
            x += bw
    p.finish()
    moss = Part(name + "_moss")
    for k in range(4):
        moss.ico(V(rnd.uniform(-0.8, 0.8), rnd.uniform(0.0, 0.3), rnd.uniform(-0.45, 0.45)), rnd.uniform(0.18, 0.3), 1, 0.3, seed + k,
                 (1.4, 0.5, 1.0))
    moss.finish(smooth=True)


def build_pillar():
    """A 1.6-wide, 8 m standing stone pillar with a base, flutes and a broken crown."""
    p = Part("pillar")
    p.box(V(0, 0.25, 0), (2.0, 0.5, 2.0), bevel=0.06)
    p.box(V(0, 0.6, 0), (1.75, 0.2, 1.75), bevel=0.04)
    m = Matrix.Translation(V(0, 4.0, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    res = bmesh.ops.create_cone(p.bm, cap_ends=True, segments=16, radius1=0.72, radius2=0.66, depth=6.8, matrix=m)
    for v in res["verts"]:
        a = math.atan2(v.co.z, v.co.x)
        k = 0.92 if int(round(a / (2 * math.pi) * 16)) % 2 else 1.0
        v.co.x *= k
        v.co.z *= k
        if v.co.y > 7.0:
            v.co.y += 0.35 * math.sin(a * 3) + 0.2
    p.box(V(0, 7.55, 0), (1.6, 0.3, 1.6), rot=(0.06, 0.2, 0.08), bevel=0.05)
    p.finish()


def build_lamp():
    iron = Part("lamp_iron")
    glow = Part("lamp_glow")
    iron.box(V(0, 0.15, 0), (0.42, 0.3, 0.42), bevel=0.04)
    iron.tube([V(0, 0.2, 0), V(0, 1.8, 0), V(0, 3.0, 0)], [0.09, 0.07, 0.06], 8)
    iron.tube([V(0, 2.9, 0), V(0.25, 3.25, 0), V(0.55, 3.2, 0)], [0.045, 0.04, 0.035], 6)
    iron.box(V(0.6, 3.12, 0), (0.36, 0.06, 0.36), bevel=0.02)
    iron.box(V(0.6, 2.72, 0), (0.3, 0.05, 0.3))
    for sx in (-1, 1):
        for sz in (-1, 1):
            iron.box(V(0.6 + sx * 0.14, 2.92, sz * 0.14), (0.03, 0.4, 0.03))
    m = Matrix.Translation(V(0.6, 3.25, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    bmesh.ops.create_cone(iron.bm, cap_ends=True, segments=4, radius1=0.28, radius2=0.02, depth=0.22, matrix=m)
    glow.box(V(0.6, 2.92, 0), (0.24, 0.36, 0.24))
    iron.finish()
    glow.finish()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (w, d, h, pitch, chim) in HOUSES.items():
        build_house(name, w, d, h, pitch, chim)
    build_tree("tree_a", 3, 5.4, 2.0)
    build_tree("tree_b", 11, 6.2, 2.3)
    build_tree("tree_c", 7, 7.0, 2.1, pine=True)
    for k in range(3):
        build_rock("rock_%d" % k, 5 + k * 13)
    build_lamp()
    for k, hgt in enumerate((1.4, 2.4, 3.4)):
        build_ruin_wall("ruin_wall_%d" % k, hgt, 40 + k)
    build_pillar()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True,
                              export_materials="NONE", export_texcoords=False, export_animations=False)
    print("exported", OUT, len(bpy.data.objects), "parts")


if __name__ == "__main__":
    main()
