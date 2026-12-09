"""Synthesizes the game's swing, magic and impact sounds into assets/sfx/*.wav.
Run: python3 tools/audio/synth_sfx.py assets/sfx
Everything is generated from noise and oscillators, so it is ours to use."""
import sys, wave, numpy as np

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/sfx"
rng = np.random.default_rng(7)


def save(name, x, gain=0.9):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) or 1.0
    x = np.clip(x / peak * gain, -1, 1)
    # tiny fade in/out against clicks
    n = min(64, len(x) // 4)
    x[:n] *= np.linspace(0, 1, n)
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def onepole_lp(x, cutoff):
    """Lowpass with a time-varying cutoff (Hz array or scalar)."""
    cut = np.broadcast_to(np.asarray(cutoff, dtype=np.float64), x.shape)
    a = np.exp(-2 * np.pi * cut / SR)
    y = np.zeros_like(x)
    s = 0.0
    for i in range(len(x)):
        s = (1 - a[i]) * x[i] + a[i] * s
        y[i] = s
    return y


def bandpass(x, center, q=2.0):
    """State-variable bandpass with time-varying center."""
    c = np.broadcast_to(np.asarray(center, dtype=np.float64), x.shape)
    y = np.zeros_like(x)
    low = band = 0.0
    for i in range(len(x)):
        f = 2 * np.sin(np.pi * min(c[i], SR / 6) / SR)
        high = x[i] - low - band / q
        band += f * high
        low += f * band
        y[i] = band
    return y


def env(t, attack, decay, curve=2.0):
    e = np.where(t < attack, t / max(attack, 1e-4), np.exp(-(t - attack) / max(decay, 1e-4) * curve))
    return e


def whoosh(dur, f0, f1, peak_at, q=1.6, body=0.0):
    t = t_axis(dur)
    n = rng.standard_normal(len(t))
    # bell-shaped loudness peaking at the blade's fastest point
    shape = np.exp(-((t - peak_at) / (dur * 0.22)) ** 2)
    center = f0 + (f1 - f0) * np.clip(t / dur, 0, 1) ** 0.8
    x = bandpass(n, center, q) * shape
    if body:
        x += body * onepole_lp(n, 300) * shape
    return x


def thump(dur, f0, f1, decay):
    t = t_axis(dur)
    f = f1 + (f0 - f1) * np.exp(-t * 18)
    ph = np.cumsum(2 * np.pi * f / SR)
    return np.sin(ph) * env(t, 0.004, decay)


def noise_burst(dur, cutoff, decay):
    t = t_axis(dur)
    return onepole_lp(rng.standard_normal(len(t)), cutoff) * env(t, 0.002, decay)


def shimmer(dur, freqs, decay, vib=6.0):
    t = t_axis(dur)
    x = np.zeros_like(t)
    for i, f in enumerate(freqs):
        x += np.sin(2 * np.pi * f * t + 0.6 * np.sin(2 * np.pi * vib * t + i)) / (i + 1)
    return x * env(t, 0.02, decay)


# Blade swings: light (sword), fast (dagger), heavy (greatsword)
for i, (f0, f1) in enumerate([(900, 2600), (1100, 3000), (800, 2300)]):
    save(f"swing_{i + 1}", whoosh(0.32, f0, f1, 0.14, 1.4), 0.7)
for i, (f0, f1) in enumerate([(1500, 3800), (1700, 4200)]):
    save(f"swing_fast_{i + 1}", whoosh(0.2, f0, f1, 0.08, 1.3), 0.6)
for i, (f0, f1) in enumerate([(350, 1400), (300, 1200)]):
    save(f"swing_heavy_{i + 1}", whoosh(0.55, f0, f1, 0.26, 1.1, body=0.5), 0.85)

# Dodge roll: soft whoosh + cloth
save("dodge", whoosh(0.4, 400, 1200, 0.12, 0.9, body=0.4) + 0.3 * noise_burst(0.4, 2000, 0.08), 0.6)

# Bow: draw creak, release twang, arrow whistle
t = t_axis(0.35)
creak = bandpass(rng.standard_normal(len(t)), 700 + 300 * t / 0.35, 6.0) * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * 23 * t)))
save("bow_draw", creak * env(t, 0.15, 0.3), 0.4)
t = t_axis(0.3)
tw = np.sin(2 * np.pi * (180 + 40 * np.exp(-t * 30)) * t) * env(t, 0.002, 0.08)
save("bow_release", tw + 0.6 * whoosh(0.3, 2000, 4000, 0.03, 2.0), 0.8)
save("arrow_hit", 0.7 * thump(0.2, 300, 120, 0.05) + noise_burst(0.2, 3000, 0.03), 0.8)

# Magic
t = t_axis(0.45)
save("cast", shimmer(0.45, [880, 1320, 1760], 0.25) * 0.6 + 0.4 * whoosh(0.45, 1200, 3000, 0.1, 2.5), 0.6)
t = t_axis(0.6)
bolt = np.sin(2 * np.pi * (600 + 900 * np.exp(-t * 6)) * t) * env(t, 0.005, 0.2) + 0.4 * whoosh(0.6, 2500, 5000, 0.05, 3.0)
save("bolt", bolt, 0.6)
fire = onepole_lp(rng.standard_normal(len(t_axis(0.8))), 900) * env(t_axis(0.8), 0.05, 0.6) * (1 + 0.5 * np.sin(2 * np.pi * 13 * t_axis(0.8)))
save("fire_cast", fire + 0.5 * whoosh(0.8, 300, 1400, 0.2, 1.0, body=0.5), 0.8)
boom = thump(1.2, 120, 38, 0.45) + 0.8 * noise_burst(1.2, 1200, 0.35) + 0.3 * noise_burst(1.2, 5000, 0.08)
save("explosion", boom, 0.95)
t = t_axis(1.0)
frost = shimmer(1.0, [1568, 2093, 2637, 3136], 0.5, 9.0) * 0.5 + bandpass(rng.standard_normal(len(t)), 5000, 4.0) * env(t, 0.01, 0.4) * 0.6
save("frost", frost + 0.4 * thump(1.0, 200, 60, 0.2), 0.8)
save("heal", shimmer(1.2, [523, 659, 784, 1047], 0.7, 4.0), 0.6)
t = t_axis(0.7)
crack = np.sign(rng.standard_normal(len(t))) * (rng.random(len(t)) < 0.15) * env(t, 0.001, 0.15)
save("lightning", onepole_lp(crack, 6000) + 0.6 * noise_burst(0.7, 4000, 0.1) + 0.5 * thump(0.7, 90, 40, 0.3), 0.9)

# Ground slam and earth crack
save("slam", thump(0.9, 160, 40, 0.35) + 0.7 * noise_burst(0.9, 700, 0.3) + 0.3 * noise_burst(0.9, 3500, 0.05), 0.95)

# Parry ring: bright metallic partials
t = t_axis(1.0)
ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, d in [(1870, 4), (2710, 5), (3960, 7), (5230, 9)])
save("parry", ring * env(t, 0.001, 1.0) + noise_burst(1.0, 8000, 0.01), 0.8)

# Art charged ping
t = t_axis(0.5)
save("art_ready", np.sin(2 * np.pi * 1320 * t) * np.exp(-t * 9) + 0.5 * np.sin(2 * np.pi * 1980 * t) * np.exp(-t * 12), 0.5)

# Beasts: boar grunt, wolf snarl, golem rumble
t = t_axis(0.45)
pulse = (np.sin(2 * np.pi * 34 * t) > 0.2).astype(float)
grunt = onepole_lp(rng.standard_normal(len(t)) * pulse, 500) + 0.5 * np.sin(2 * np.pi * 95 * t) * pulse
save("boar", grunt * env(t, 0.03, 0.3), 0.8)
t = t_axis(0.7)
snarl = bandpass(rng.standard_normal(len(t)), 500 + 200 * np.sin(2 * np.pi * 3 * t), 3.0) * (0.6 + 0.4 * np.sin(2 * np.pi * 41 * t))
save("wolf", snarl * env(t, 0.06, 0.5), 0.8)
save("golem", thump(1.0, 70, 30, 0.5) + 0.8 * onepole_lp(rng.standard_normal(len(t_axis(1.0))), 250) * env(t_axis(1.0), 0.1, 0.6), 0.9)
print("done")
