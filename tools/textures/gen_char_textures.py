"""Tileable detail maps for characters: assets/textures/char/*.png.
Each is RGBA: RGB a tangent-space normal map (OpenGL, +Y up), A a 0..1
variation the shader uses for colour and roughness. Synthesized from noise
here (reuses gen_textures.py's helpers), so they are ours to use.

  cloth    linen weave with slubs (irregular threads)
  leather  pebbled grain, creases and worn patches
  metal    brushed scratches and soft dents
  strand   fine strands along V (fur trims and hair)

Run: python3 -I tools/textures/gen_char_textures.py assets/textures/char
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_textures as gt  # noqa: E402

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures/char"
S = 512


def save_rgba(name, normal_rgb, var):
    rgba = np.concatenate([normal_rgb, var[..., None]], -1)
    img = Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    path = os.path.join(OUT, name)
    img.save(path, optimize=True)
    print("wrote", path)


def cloth():
    """Plain weave: threads over and under, each thread a little uneven."""
    n = 48                                   # threads per tile each way
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S * n
    # thread irregularity: width and height wobble along each thread
    wob_x = gt.spectral(S, 1.2, 11, hi=0.08) * 0.12
    wob_y = gt.spectral(S, 1.2, 12, hi=0.08) * 0.12
    fx = np.mod(xx + wob_x, 1.0)
    fy = np.mod(yy + wob_y, 1.0)
    cx = np.floor(xx + wob_x)
    cy = np.floor(yy + wob_y)
    over = np.mod(cx + cy, 2.0)              # which thread lies on top here
    warp = np.sin(np.pi * fx) ** 0.7         # a thread running along y (across x)
    weft = np.sin(np.pi * fy) ** 0.7
    bump_w = np.sin(np.pi * fy)              # it dips where it goes under
    bump_f = np.sin(np.pi * fx)
    h = np.where(over > 0.5, warp * (0.6 + 0.4 * bump_w), weft * (0.6 + 0.4 * bump_f))
    slub = gt.norm01(gt.spectral(S, 1.6, 13, hi=0.04))
    h = h * (0.85 + 0.3 * slub)
    h = gt.blur(h, 0.6)
    nrm = gt.normal_map(h, 2.2)
    fibres = gt.spectral(S, 0.8, 14) * 0.03
    var = gt.norm01(slub * 0.7 + gt.spectral(S, 2.0, 15) * 0.3) * 0.8 + 0.1 + fibres
    save_rgba("cloth.png", nrm, np.clip(var, 0, 1))


def leather():
    f1, f2, ids, _, _ = gt.worley(S, 40, 21, jitter=0.95)
    pebble = gt.smooth(0.0, 0.55, f2 - f1)          # raised pebbles, grooves between
    fine = gt.spectral(S, 1.0, 22) * 0.08
    crease = gt.spectral(S, 2.2, 23)
    crease = 1.0 - np.abs(np.tanh(crease * 2.5))     # soft ridges
    h = pebble * 0.6 + fine + crease * 0.5
    h = gt.blur(h, 0.7)
    nrm = gt.normal_map(h, 3.0)
    wear = gt.norm01(gt.spectral(S, 2.4, 24))
    var = np.clip(wear * 0.75 + ids * 0.12 + pebble * 0.13, 0, 1)
    save_rgba("leather.png", nrm, var)


def metal():
    rng = np.random.default_rng(31)
    # brushed: noise stretched along x
    base = rng.standard_normal((S, S))
    f = np.fft.fft2(base)
    fx = np.fft.fftfreq(S)[None, :]
    fy = np.fft.fftfreq(S)[:, None]
    amp = np.exp(-(fx / 0.004) ** 2) * (1.0 / (np.abs(fy) * S + 2.0))
    brushed = np.real(np.fft.ifft2(f * amp))
    brushed = (brushed - brushed.mean()) / (brushed.std() + 1e-9)
    dents = gt.spectral(S, 2.6, 32)
    h = brushed * 0.25 + dents * 0.6
    nrm = gt.normal_map(h, 1.6)
    smudge = gt.norm01(gt.spectral(S, 2.0, 33))
    var = np.clip(smudge * 0.8 + gt.norm01(brushed) * 0.2, 0, 1)
    save_rgba("metal.png", nrm, var)


def strand():
    rng = np.random.default_rng(41)
    base = rng.standard_normal((S, S))
    f = np.fft.fft2(base)
    fx = np.fft.fftfreq(S)[None, :]
    fy = np.fft.fftfreq(S)[:, None]
    # long along V (rows = y), fine across U
    amp = np.exp(-(fy / 0.01) ** 2) * (1.0 / (np.abs(fx) * S + 1.5))
    s = np.real(np.fft.ifft2(f * amp))
    s = (s - s.mean()) / (s.std() + 1e-9)
    clumps = gt.spectral(S, 2.0, 42)
    h = s * 0.7 + clumps * 0.3
    nrm = gt.normal_map(h, 2.4)
    var = np.clip(gt.norm01(s) * 0.7 + gt.norm01(clumps) * 0.3, 0, 1)
    save_rgba("strand.png", nrm, var)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (cloth, leather, metal, strand):
        fn()
