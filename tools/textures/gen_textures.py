"""Generates the tileable ground textures (albedo + normal) the terrain uses,
plus the grass-blade and leaf cut-outs: assets/textures/*.
Everything is synthesized here from noise, Voronoi cells and painted strokes,
so it is ours to use.

Run: python3 -I tools/textures/gen_textures.py assets/textures
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures"
S = 1024


# ------------------------------------------------------------ noise helpers

def spectral(size, beta, seed, lo=0.0, hi=1.0):
    """Tileable fractal noise by spectral synthesis (1/f^beta), optionally
    band-limited to frequencies in [lo, hi] (cycles per pixel * size)."""
    rng = np.random.default_rng(seed)
    white = rng.standard_normal((size, size))
    f = np.fft.fft2(white)
    fx = np.fft.fftfreq(size)[:, None]
    fy = np.fft.fftfreq(size)[None, :]
    r = np.sqrt(fx * fx + fy * fy)
    r[0, 0] = 1.0
    amp = 1.0 / r ** beta
    if lo > 0.0 or hi < 1.0:
        rc = r * size
        amp *= np.clip((rc - lo * size) / max(lo * size * 0.5, 1.0) + 1.0, 0.0, 1.0) if lo > 0.0 else 1.0
        amp *= np.clip((hi * size - rc) / max(hi * size * 0.25, 1.0) + 1.0, 0.0, 1.0) if hi < 1.0 else 1.0
    amp[0, 0] = 0.0
    n = np.real(np.fft.ifft2(f * amp))
    return (n - n.mean()) / (n.std() + 1e-9)


def norm01(a):
    lo, hi = np.percentile(a, 0.5), np.percentile(a, 99.5)
    return np.clip((a - lo) / (hi - lo + 1e-9), 0.0, 1.0)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def worley(size, cells, seed, jitter=0.9, warp=None):
    """Tileable Voronoi: F1, F2 (in cell units), a random id per cell and the
    nearest feature point. `warp` = (wx, wy) offsets in cell units bend the
    cell edges. A 5 x 5 search keeps F2 exact at full jitter."""
    rng = np.random.default_rng(seed)
    pts = (rng.random((cells, cells, 2)) - 0.5) * jitter + 0.5
    ids = rng.random((cells, cells))
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) * (cells / size)
    if warp is not None:
        xx = xx + warp[0]
        yy = yy + warp[1]
    cx = np.floor(xx).astype(int)
    cy = np.floor(yy).astype(int)
    f1 = np.full((size, size), 99.0, np.float32)
    f2 = np.full((size, size), 99.0, np.float32)
    fid = np.zeros((size, size), np.float32)
    fpx = np.zeros((size, size), np.float32)
    fpy = np.zeros((size, size), np.float32)
    for dy in (-2, -1, 0, 1, 2):
        for dx in (-2, -1, 0, 1, 2):
            nx = cx + dx
            ny = cy + dy
            px = pts[ny % cells, nx % cells, 0] + nx
            py = pts[ny % cells, nx % cells, 1] + ny
            d = np.sqrt((px - xx) ** 2 + (py - yy) ** 2)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            fid = np.where(closer, ids[ny % cells, nx % cells], fid)
            fpx = np.where(closer, px - xx, fpx)
            fpy = np.where(closer, py - yy, fpy)
            f1 = np.where(closer, d, f1)
    return f1, f2, fid, fpx, fpy


def blur(a, sigma):
    """Tileable Gaussian blur through the FFT (sigma in pixels)."""
    n = a.shape[0]
    f = np.fft.fftfreq(n)
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    if a.ndim == 3:
        return np.stack([np.real(np.fft.ifft2(np.fft.fft2(a[..., c]) * g)) for c in range(a.shape[2])], -1)
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def normal_map(h, strength):
    """Tangent-space normal map (OpenGL, +Y up) from a tileable height."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    nx = -dx * strength
    ny = dy * strength
    nz = np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([nx / ln, ny / ln, nz / ln], -1) * 0.5 + 0.5
    return rgb


def save_rgb(name, rgb, quality=None):
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    path = os.path.join(OUT, name)
    if name.endswith(".jpg"):
        img.save(path, quality=quality or 90, subsampling=0)
    else:
        img.save(path, optimize=True)
    print("wrote", path)


def lerp(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return np.asarray(a) * (1.0 - t) + np.asarray(b) * t


def strokes(size, count, seed, length, width, palette, angle_spread=np.pi, base=None, height=None, hgain=1.0):
    """Paint short anti-aliased strokes that wrap round the tile edges.
    Returns (rgb, height) at `size`."""
    ss = 2
    big = size * ss
    rng = np.random.default_rng(seed)
    img = Image.new("RGB", (big, big), (0, 0, 0))
    hmap = Image.new("L", (big, big), 0)
    if base is not None:
        img = Image.fromarray((np.clip(base, 0, 1) * 255).astype(np.uint8), "RGB").resize((big, big), Image.BILINEAR)
    if height is not None:
        hmap = Image.fromarray((np.clip(height, 0, 1) * 255).astype(np.uint8), "L").resize((big, big), Image.BILINEAR)
    d = ImageDraw.Draw(img)
    dh = ImageDraw.Draw(hmap)
    pal = np.asarray(palette)
    for _ in range(count):
        x = rng.random() * big
        y = rng.random() * big
        a = rng.normal(-np.pi / 2, angle_spread)
        ln = rng.uniform(length[0], length[1]) * ss
        w = max(1, int(round(rng.uniform(width[0], width[1]) * ss)))
        col = pal[rng.integers(len(pal))] * rng.uniform(0.85, 1.12)
        c = tuple(int(v) for v in np.clip(col * 255, 0, 255))
        hv = int(np.clip(rng.uniform(0.55, 1.0) * 255 * hgain, 0, 255))
        x2 = x + np.cos(a) * ln
        y2 = y + np.sin(a) * ln
        for ox in (-big, 0, big):
            for oy in (-big, 0, big):
                if (min(x, x2) + ox > big + 4 or max(x, x2) + ox < -4 or min(y, y2) + oy > big + 4 or max(y, y2) + oy < -4):
                    continue
                d.line([(x + ox, y + oy), (x2 + ox, y2 + oy)], fill=c, width=w)
                dh.line([(x + ox, y + oy), (x2 + ox, y2 + oy)], fill=hv, width=w)
    img = img.resize((size, size), Image.LANCZOS)
    hmap = hmap.resize((size, size), Image.LANCZOS)
    return np.asarray(img).astype(np.float32) / 255.0, np.asarray(hmap).astype(np.float32) / 255.0


# ------------------------------------------------------------ materials

def grass_ground():
    """A meadow seen from above: dense blades over dark soil, mottled with
    patches of fresher and drier grass. Used where the grass clumps thin
    out and in the distance."""
    macro = norm01(spectral(S, 1.6, 11, hi=0.02))
    mid = norm01(spectral(S, 1.2, 12, hi=0.08))
    soil = lerp([0.2, 0.17, 0.1], [0.27, 0.23, 0.13], mid)
    soil_h = mid * 0.2
    rgb, h = strokes(S, 52000, 13, (5, 13), (0.8, 1.6),
        [[0.2, 0.33, 0.09], [0.26, 0.4, 0.11], [0.32, 0.45, 0.13], [0.38, 0.5, 0.16], [0.44, 0.5, 0.2],
         [0.5, 0.52, 0.25], [0.24, 0.36, 0.12]], angle_spread=1.8, base=soil, height=soil_h)
    # Fresh and dry patches.
    rgb = rgb * lerp([0.92, 0.96, 0.9], [1.08, 1.04, 0.92], macro)
    dry = smooth(0.62, 0.85, norm01(spectral(S, 1.4, 14, hi=0.03)))
    rgb = lerp(rgb, rgb * np.array([1.22, 1.06, 0.78]), dry * 0.55)
    save_rgb("ground_grass_albedo.jpg", rgb)
    save_rgb("ground_grass_normal.png", normal_map(h, 3.0))


def dirt():
    """Packed path dirt: fine grit, damp patches, pebbles that sit in it."""
    mid = norm01(spectral(S, 1.4, 23, hi=0.06))
    macro = norm01(spectral(S, 1.7, 25, hi=0.02))
    grit = spectral(S, 0.5, 22)
    base = lerp([0.3, 0.23, 0.16], [0.44, 0.35, 0.25], mid * 0.7 + macro * 0.3)
    base = lerp(base, base * 0.78, smooth(0.6, 0.85, norm01(spectral(S, 1.5, 26, hi=0.03))))
    base = base * (1.0 + grit[..., None] * 0.07)
    h = 0.3 * mid + grit * 0.05
    rgb = base
    for cells, seed, frac, rmin, rmax, hh in ((40, 21, 0.1, 0.16, 0.3, 0.6), (110, 24, 0.16, 0.18, 0.34, 0.3)):
        wob = spectral(S, 1.0, seed + 100, hi=0.25) * 0.05
        f1, _, fid, _, _ = worley(S, cells, seed, 0.9)
        f1 = f1 + wob
        on = fid < frac
        rad = rmin + (rmax - rmin) * ((fid * 37.0) % 1.0)
        peb = on * smooth(rad, rad * 0.75, f1)
        tone = (fid * 53.0) % 1.0
        pcol = lerp(base, lerp([0.4, 0.36, 0.31], [0.52, 0.47, 0.41], tone), 0.45)
        dome = np.sqrt(np.clip(1.0 - (f1 / np.maximum(rad, 1e-3)) ** 2, 0.0, 1.0))
        rgb = lerp(rgb, pcol * (0.92 + 0.1 * dome)[..., None], peb * 0.9)
        h = h + peb * dome * hh
    save_rgb("ground_dirt_albedo.jpg", rgb)
    save_rgb("ground_dirt_normal.png", normal_map(h, 5.0))


def rock():
    """Weathered rock face: faceted, split by a few winding cracks, banded,
    stained and spotted with lichen. Rows run horizontal in the world."""
    wx = spectral(S, 2.0, 301, hi=0.03) * 0.35
    wy = spectral(S, 2.0, 302, hi=0.03) * 0.35
    f1, f2, fid, fpx, fpy = worley(S, 6, 33, 1.0, (wx * 1.0, wy * 1.0))
    # Each fracture plate leans its own way: faceted shading in the normal map.
    gx = ((fid * 17.0) % 1.0 - 0.5) * 0.7
    gy = ((fid * 31.0) % 1.0 - 0.5) * 0.7
    facet = -(fpx * gx + fpy * gy)
    edge = f2 - f1
    show = norm01(spectral(S, 1.6, 303, hi=0.04)) > 0.35
    def pixel_dist(e):
        gy_, gx_ = np.gradient(e)
        return e / np.maximum(np.sqrt(gx_ * gx_ + gy_ * gy_), 1e-4)
    crack = smooth(3.0, 0.6, pixel_dist(edge)) * show
    f1b, f2b, fidb, _, _ = worley(S, 18, 34, 1.0, (wx * 3.0, wy * 3.0))
    crack2 = smooth(1.8, 0.4, pixel_dist(f2b - f1b)) * (norm01(spectral(S, 1.5, 304, hi=0.06)) > 0.55) * 0.7
    ridge = norm01(1.0 - np.abs(spectral(S, 1.7, 31)))
    yy = np.mgrid[0:S, 0:S][0].astype(np.float32)
    strata = 0.5 + 0.5 * np.sin((yy / S) * np.pi * 2 * 7 + spectral(S, 1.8, 32, hi=0.03) * 2.0)
    fine = spectral(S, 0.8, 35)
    h = facet * 0.5 + ridge * 0.35 + strata * 0.12 + fine * 0.03 + (fidb - 0.5) * 0.06
    h = h - np.maximum(crack, crack2) * 0.45
    tone = norm01(spectral(S, 1.3, 36, hi=0.05))
    base = lerp([0.33, 0.32, 0.3], [0.55, 0.53, 0.5], tone * 0.55 + strata * 0.2 + (fid - 0.5) * 0.25 + 0.12)
    stain = smooth(0.55, 0.85, norm01(spectral(S, 1.5, 37, hi=0.04)))
    base = lerp(base, base * np.array([1.1, 0.96, 0.8]), stain * 0.7)
    streak = smooth(0.6, 0.9, norm01(spectral(S, 1.2, 39, hi=0.2) * 0.3 + np.repeat(spectral(S, 1.0, 40)[:1], S, 0) * 0.7))
    base = lerp(base, base * 0.82, streak * 0.5)
    base = base * (1.0 + fine[..., None] * 0.06)
    cav = np.clip((blur(h, 4.0) - h) * 2.0, 0.0, 0.6)
    rgb = base * (1.0 - 0.4 * cav)[..., None]
    rgb = rgb * (1.0 - 0.6 * np.maximum(crack, crack2))[..., None]
    # Crusty lichen: pale grey-green crusts on the exposed faces.
    lich_zone = smooth(0.55, 0.8, norm01(spectral(S, 1.4, 41, hi=0.05)))
    lnoise = norm01(spectral(S, 1.1, 43, hi=0.12))
    lich = smooth(0.55, 0.7, lnoise) * lich_zone * (1.0 - cav)
    lcol = lerp([0.6, 0.62, 0.5], [0.7, 0.7, 0.6], norm01(spectral(S, 0.9, 44)))
    rgb = lerp(rgb, lcol, lich * 0.6)
    moss = smooth(0.15, 0.5, cav) * smooth(0.5, 0.75, norm01(spectral(S, 1.4, 42, hi=0.05)))
    rgb = lerp(rgb, np.array([0.24, 0.28, 0.14]), moss * 0.7)
    save_rgb("ground_rock_albedo.jpg", rgb)
    save_rgb("ground_rock_normal.png", normal_map(h, 9.0))


def sand():
    grain = spectral(S, 0.3, 41)
    mid = norm01(spectral(S, 1.5, 42, hi=0.05))
    xx = np.mgrid[0:S, 0:S][1].astype(np.float32)
    warp = spectral(S, 1.8, 43, hi=0.02)
    ripple = 0.5 + 0.5 * np.sin((xx / S) * np.pi * 2 * 22 + warp * 3.0)
    base = lerp([0.66, 0.6, 0.47], [0.8, 0.74, 0.6], mid)
    rgb = base * (1.0 + grain[..., None] * 0.05 + (ripple[..., None] - 0.5) * 0.05)
    f1, _, fid, _, _ = worley(S, 90, 44)
    peb = (fid > 0.86) * smooth(0.35, 0.1, f1)
    rgb = lerp(rgb, np.array([0.5, 0.47, 0.42]), peb * 0.8)
    h = ripple * 0.25 + grain * 0.03 + peb * 0.5 + mid * 0.2
    save_rgb("ground_sand_albedo.jpg", rgb)
    save_rgb("ground_sand_normal.png", normal_map(h, 3.0))


def forest_floor():
    """Dark humus under trees: layered fallen leaves that shade each other,
    needles, twigs and moss."""
    mid = norm01(spectral(S, 1.3, 51, hi=0.06))
    base = lerp([0.11, 0.085, 0.06], [0.2, 0.15, 0.1], mid)
    moss = smooth(0.62, 0.82, norm01(spectral(S, 1.4, 52, hi=0.04)))
    base = lerp(base, np.array([0.17, 0.22, 0.09]), moss * 0.75)
    rgb, h = strokes(S, 7000, 53, (3, 8), (0.5, 0.9),
        [[0.27, 0.2, 0.12], [0.32, 0.23, 0.12], [0.2, 0.15, 0.09], [0.36, 0.27, 0.15]],
        angle_spread=3.2, base=base, height=mid * 0.2, hgain=0.6)
    rng = np.random.default_rng(54)
    ss = 2
    big = S * ss
    pal = np.array([[0.36, 0.25, 0.13], [0.42, 0.3, 0.16], [0.3, 0.21, 0.12], [0.47, 0.36, 0.19],
                    [0.33, 0.29, 0.15], [0.4, 0.23, 0.12], [0.26, 0.2, 0.12]])
    cur = np.clip(rgb, 0, 1)
    hcur = h
    t = np.linspace(0, 2 * np.pi, 16)
    for layer in range(3):
        leaf_img = Image.new("RGB", (big, big), (0, 0, 0))
        mask = Image.new("L", (big, big), 0)
        dl = ImageDraw.Draw(leaf_img)
        dm = ImageDraw.Draw(mask)
        for _ in range(1500):
            x, y = rng.random() * big, rng.random() * big
            r1 = rng.uniform(6, 12) * ss
            r2 = r1 * rng.uniform(0.38, 0.55)
            a = rng.random() * np.pi
            col = pal[rng.integers(len(pal))] * rng.uniform(0.82, 1.12) * (0.88 + 0.08 * layer)
            c = tuple(int(v) for v in np.clip(col * 255, 0, 255))
            cd = tuple(int(v * 0.72) for v in c)
            for ox in (-big, 0, big):
                for oy in (-big, 0, big):
                    if not (-30 < x + ox < big + 30 and -30 < y + oy < big + 30):
                        continue
                    pts = [(x + ox + np.cos(a) * r1 * np.cos(q) - np.sin(a) * r2 * np.sin(q),
                            y + oy + np.sin(a) * r1 * np.cos(q) + np.cos(a) * r2 * np.sin(q)) for q in t]
                    dl.polygon(pts, fill=c, outline=cd)
                    dl.line([(x + ox - np.cos(a) * r1 * 1.15, y + oy - np.sin(a) * r1 * 1.15),
                             (x + ox + np.cos(a) * r1 * 0.9, y + oy + np.sin(a) * r1 * 0.9)], fill=cd, width=ss)
                    dm.polygon(pts, fill=255)
        L = np.asarray(leaf_img.resize((S, S), Image.LANCZOS)).astype(np.float32) / 255.0
        M = np.asarray(mask.resize((S, S), Image.LANCZOS)).astype(np.float32) / 255.0
        # Shadow of this layer on what lies below, then the leaves on top.
        sh = np.roll(blur(M, 2.5), (3, 2), (0, 1))
        cur = cur * (1.0 - 0.45 * np.clip(sh, 0, 1))[..., None]
        cur = cur * (1.0 - M[..., None]) + L  # L is already coverage-weighted
        hcur = hcur * (1.0 - M) + (0.35 + 0.2 * layer) * M
    rgb = cur
    h = blur(hcur, 0.8)
    save_rgb("ground_forest_albedo.jpg", rgb)
    save_rgb("ground_forest_normal.png", normal_map(h, 4.0))


def cobbles():
    """Town cobbles: rounded, worn stones in muted greys, dark grit between."""
    wx = spectral(S, 2.0, 64, hi=0.04) * 0.12
    wy = spectral(S, 2.0, 65, hi=0.04) * 0.12
    f1, f2, fid, _, _ = worley(S, 16, 61, 0.75, (wx, wy))
    edge = f2 - f1
    dome = smooth(0.0, 0.34, edge)
    tone = (fid * 13.0) % 1.0
    stone = lerp([0.4, 0.39, 0.37], [0.56, 0.54, 0.5], tone)
    warm = ((fid * 29.0) % 1.0 > 0.75) * 1.0
    stone = lerp(stone, stone * np.array([1.07, 1.0, 0.9]), warm)
    fine = spectral(S, 0.7, 62)
    wear = norm01(spectral(S, 1.4, 63, hi=0.08))
    stone = stone * (0.82 + 0.22 * dome + fine * 0.05)[..., None] * (0.95 + 0.1 * wear)[..., None]
    gap = smooth(0.1, 0.03, edge)
    grit = lerp([0.13, 0.12, 0.1], [0.22, 0.2, 0.16], norm01(spectral(S, 0.9, 66)))
    mossy = smooth(0.6, 0.8, norm01(spectral(S, 1.5, 67, hi=0.05)))
    grit = lerp(grit, np.array([0.16, 0.2, 0.09]), mossy * 0.8)
    rgb = lerp(stone, grit, gap)
    h = dome * 0.8 + fine * 0.02 - gap * 0.3
    save_rgb("ground_cobble_albedo.jpg", rgb)
    save_rgb("ground_cobble_normal.png", normal_map(h, 6.0))


def snow():
    mid = norm01(spectral(S, 1.6, 71, hi=0.05))
    grain = spectral(S, 0.4, 72)
    rgb = lerp([0.8, 0.84, 0.9], [0.95, 0.96, 0.98], mid)[...] * (1.0 + grain[..., None] * 0.02)
    h = mid * 0.4 + grain * 0.02
    save_rgb("ground_snow_albedo.jpg", rgb)
    save_rgb("ground_snow_normal.png", normal_map(h, 2.0))


# ------------------------------------------------------------ cut-outs

def grass_blades():
    """An atlas of grass blades for the clump cards: RGBA, blades rising from
    the bottom edge, darker at the root. 512 x 512."""
    W, H = 512, 512
    ss = 3
    img = Image.new("RGBA", (W * ss, H * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(81)
    pal = np.array([[0.27, 0.42, 0.13], [0.33, 0.48, 0.15], [0.4, 0.53, 0.18], [0.46, 0.55, 0.22],
                    [0.55, 0.56, 0.28], [0.3, 0.45, 0.16]])
    for i in range(150):
        x0 = rng.uniform(0.03, 0.97) * W * ss
        hgt = rng.uniform(0.45, 0.98) * H * ss
        lean = rng.normal(0.0, 0.18) * hgt
        w0 = rng.uniform(2.2, 4.5) * ss
        col = pal[rng.integers(len(pal))] * rng.uniform(0.85, 1.12)
        n = 12
        left = []
        right = []
        for k in range(n + 1):
            t = k / n
            cx = x0 + lean * t * t
            cy = H * ss - hgt * t
            w = w0 * (1.0 - t) ** 0.8
            left.append((cx - w, cy))
            right.append((cx + w, cy))
        poly = left + right[::-1]
        # Darker at the root, lighter toward the tip.
        for k in range(n):
            t = (k + 0.5) / n
            shade = 0.45 + 0.65 * t
            c = tuple(int(v) for v in np.clip(col * shade * 255, 0, 255)) + (255,)
            d.polygon([left[k], left[k + 1], right[k + 1], right[k]], fill=c)
    img = img.resize((W, H), Image.LANCZOS)
    path = os.path.join(OUT, "grass_blades.png")
    img.save(path, optimize=True)
    print("wrote", path)


def leaf():
    """A single leaf cut-out for falling-leaf particles (white, tinted in game)."""
    W = 64
    ss = 4
    img = Image.new("RGBA", (W * ss, W * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    t = np.linspace(0, np.pi, 40)
    cx, cy = W * ss / 2, W * ss / 2
    L = W * ss * 0.44
    left = [(cx - np.sin(q) * L * 0.42 * (1 - 0.3 * np.cos(q)), cy - np.cos(q) * L) for q in t]
    right = [(cx + np.sin(q) * L * 0.42 * (1 - 0.3 * np.cos(q)), cy - np.cos(q) * L) for q in t[::-1]]
    d.polygon(left + right, fill=(235, 235, 235, 255))
    d.line([(cx, cy - L), (cx, cy + L * 1.12)], fill=(190, 190, 190, 255), width=ss * 2)
    for k in range(5):
        y = cy - L * 0.6 + k * L * 0.32
        d.line([(cx, y), (cx - L * 0.28, y - L * 0.18)], fill=(205, 205, 205, 255), width=ss)
        d.line([(cx, y), (cx + L * 0.28, y - L * 0.18)], fill=(205, 205, 205, 255), width=ss)
    img = img.resize((W, W), Image.LANCZOS)
    path = os.path.join(OUT, "leaf.png")
    img.save(path, optimize=True)
    print("wrote", path)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    which = sys.argv[2:] if len(sys.argv) > 2 else ["grass", "dirt", "rock", "sand", "forest", "cobble", "snow", "blades", "leaf"]
    jobs = {"grass": grass_ground, "dirt": dirt, "rock": rock, "sand": sand, "forest": forest_floor,
            "cobble": cobbles, "snow": snow, "blades": grass_blades, "leaf": leaf}
    for w in which:
        jobs[w]()
