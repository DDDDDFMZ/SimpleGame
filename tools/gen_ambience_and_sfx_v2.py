#!/usr/bin/env python3
"""Generate 3 seamless Ambience OGG beds + upgrade top 12 core SFX (3-4 variants)
with layered physical synthesis and formant-filtered wordless vocal cues.

Updates data/audio.json with top-level "ambience" entries and upgraded SFX paths
(source="layered_v2"), preserving all existing BGM entries untouched.
"""

from __future__ import annotations

import json
import math
import random
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

SR = 44100
ROOT = Path(__file__).resolve().parent.parent
AMB_DIR = ROOT / "assets" / "audio" / "ambience"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
MANIFEST_PATH = ROOT / "data" / "audio.json"


def clamp(x: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if x < lo else (hi if x > hi else x)


def soft_clip(x: float, drive: float = 1.35) -> float:
    return math.tanh(x * drive) / math.tanh(drive)


def lp(samples: list[float], cutoff: float) -> list[float]:
    if not samples:
        return samples
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff))
    dt = 1.0 / SR
    a = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += a * (x - y)
        out[i] = y
    return out


def hp(samples: list[float], cutoff: float) -> list[float]:
    low = lp(samples, cutoff)
    return [samples[i] - low[i] for i in range(len(samples))]


def bp(samples: list[float], f_lo: float, f_hi: float) -> list[float]:
    return lp(hp(samples, f_lo), f_hi)


def norm_peak(samples: list[float], peak: float = 0.88) -> list[float]:
    m = max((abs(s) for s in samples), default=0.0)
    if m < 1e-6:
        return samples
    g = peak / m
    return [s * g for s in samples]


def write_wav_mono(path: Path, samples: list[float], peak: float = 0.88) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    data = norm_peak(samples, peak)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(struct.pack(f"<{len(data)}h", *(int(clamp(s) * 32767.0) for s in data)))


def write_wav_stereo(path: Path, left: list[float], right: list[float], peak: float = 0.82) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    n = min(len(left), len(right))
    m = max(max((abs(s) for s in left[:n]), default=0.0), max((abs(s) for s in right[:n]), default=0.0))
    g = (peak / m) if m > 1e-6 else 1.0
    inter = []
    for i in range(n):
        inter.append(int(clamp(left[i] * g) * 32767.0))
        inter.append(int(clamp(right[i] * g) * 32767.0))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(struct.pack(f"<{len(inter)}h", *inter))


def xfade_loop_stereo(left: list[float], right: list[float], loop_s: float, xfade_s: float) -> tuple[list[float], list[float]]:
    loop_n = int(loop_s * SR)
    xfade_n = min(int(xfade_s * SR), len(left) - loop_n, loop_n)
    out_l = left[:loop_n]
    out_r = right[:loop_n]
    for i in range(xfade_n):
        th = (i / max(1, xfade_n)) * (math.pi * 0.5)
        wh = math.sin(th)
        wt = math.cos(th)
        out_l[i] = out_l[i] * wh + left[loop_n + i] * wt
        out_r[i] = out_r[i] * wh + right[loop_n + i] * wt
    return out_l, out_r


def encode_amb_ogg(wav_path: Path, ogg_path: Path, target_lufs: float = -24.0) -> None:
    ogg_path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", str(wav_path),
        "-af", f"loudnorm=I={target_lufs:.1f}:TP=-2.0:LRA=8",
        "-ar", str(SR), "-ac", "2", "-c:a", "libvorbis", "-q:a", "4",
        str(ogg_path),
    ], check=True)


# ---------------------------------------------------------------------------
# Ambience Beds (18s seamless loops)
# ---------------------------------------------------------------------------

def gen_tavern_hearth(tmp: Path) -> None:
    rng = random.Random(101)
    dur = 20.0
    n = int(dur * SR)
    wl = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    wr = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    # Warm hearth rumble
    rum_l = lp(wl, 180.0)
    rum_r = lp(wr, 195.0)
    # Soft wood room murmur
    mid_l = bp(wl, 220.0, 720.0)
    mid_r = bp(wr, 200.0, 680.0)
    left = [rum_l[i] * 0.65 + mid_l[i] * 0.14 for i in range(n)]
    right = [rum_r[i] * 0.65 + mid_r[i] * 0.14 for i in range(n)]
    # Gentle crackling sparks
    t = 0.25
    while t < dur - 0.1:
        idx = int(t * SR)
        pan = rng.uniform(-0.6, 0.6)
        amp = rng.uniform(0.10, 0.28)
        ln = int(rng.uniform(0.008, 0.028) * SR)
        for j in range(ln):
            if idx + j >= n:
                break
            e = math.exp(-j / (ln * 0.22))
            s = (rng.random() * 2.0 - 1.0) * amp * e
            left[idx + j] += s * (0.7 - pan * 0.35)
            right[idx + j] += s * (0.7 + pan * 0.35)
        t += rng.uniform(0.08, 0.62)
    # Slow breathing warmth
    for i in range(n):
        mod = 0.86 + 0.14 * math.sin(2.0 * math.pi * 0.18 * (i / SR))
        left[i] *= mod
        right[i] *= mod
    ol, or_ = xfade_loop_stereo(left, right, 18.0, 2.0)
    wp = tmp / "amb_tavern_hearth.wav"
    write_wav_stereo(wp, ol, or_)
    encode_amb_ogg(wp, AMB_DIR / "amb_tavern_hearth.ogg", -24.0)


def gen_mist_rain(tmp: Path) -> None:
    rng = random.Random(202)
    dur = 20.0
    n = int(dur * SR)
    wl = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    wr = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    rain_l = bp(wl, 700.0, 4600.0)
    rain_r = bp(wr, 740.0, 4800.0)
    wind_l = lp(wl, 320.0)
    wind_r = lp(wr, 300.0)
    left = [0.0] * n
    right = [0.0] * n
    for i in range(n):
        tt = i / SR
        wmod = 0.62 + 0.38 * math.sin(2.0 * math.pi * 0.11 * tt + 0.4)
        rmod = 0.88 + 0.12 * math.sin(2.0 * math.pi * 0.23 * tt)
        left[i] = wind_l[i] * 0.55 * wmod + rain_l[i] * 0.28 * rmod
        right[i] = wind_r[i] * 0.55 * wmod + rain_r[i] * 0.28 * rmod
    # Occasional muted distant raindrop plinks
    t = 0.3
    while t < dur - 0.1:
        idx = int(t * SR)
        f = rng.uniform(520.0, 1180.0)
        amp = rng.uniform(0.02, 0.05)
        pan = rng.uniform(-0.7, 0.7)
        for j in range(int(0.04 * SR)):
            if idx + j >= n:
                break
            tj = j / SR
            s = math.sin(2.0 * math.pi * f * tj) * math.exp(-tj * 95.0) * amp
            left[idx + j] += s * (0.65 - pan * 0.3)
            right[idx + j] += s * (0.65 + pan * 0.3)
        t += rng.uniform(0.18, 0.85)
    ol, or_ = xfade_loop_stereo(left, right, 18.0, 2.0)
    wp = tmp / "amb_mist_rain.wav"
    write_wav_stereo(wp, ol, or_)
    encode_amb_ogg(wp, AMB_DIR / "amb_mist_rain.ogg", -23.5)


def gen_marsh_tide(tmp: Path) -> None:
    rng = random.Random(303)
    dur = 20.0
    n = int(dur * SR)
    wl = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    wr = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    surf_l = lp(wl, 540.0)
    surf_r = lp(wr, 500.0)
    sub_l = lp(wl, 120.0)
    sub_r = lp(wr, 125.0)
    left = [0.0] * n
    right = [0.0] * n
    for i in range(n):
        tt = i / SR
        tide = 0.42 + 0.58 * (0.5 + 0.5 * math.sin(2.0 * math.pi * 0.166 * tt))
        # Subtle eerie low D2 harmonic hum from the sunken marsh
        hum = math.sin(2.0 * math.pi * 73.42 * tt) * 0.045 + math.sin(2.0 * math.pi * 110.0 * tt) * 0.025
        left[i] = surf_l[i] * 0.42 * tide + sub_l[i] * 0.48 + hum
        right[i] = surf_r[i] * 0.42 * (1.15 - tide * 0.3) + sub_r[i] * 0.48 + hum * 0.92
    # Distant marsh reeds / frogs soft chirps
    t = 0.8
    while t < dur - 0.3:
        idx = int(t * SR)
        f = rng.uniform(195.0, 265.0)
        pan = rng.uniform(-0.8, 0.8)
        for j in range(int(0.14 * SR)):
            if idx + j >= n:
                break
            tj = j / SR
            env = math.sin(math.pi * tj / 0.14) ** 2
            s = (math.sin(2.0 * math.pi * f * tj) + 0.3 * math.sin(4.0 * math.pi * f * tj)) * env * 0.03
            left[idx + j] += s * (0.6 - pan * 0.35)
            right[idx + j] += s * (0.6 + pan * 0.35)
        t += rng.uniform(1.4, 3.6)
    ol, or_ = xfade_loop_stereo(left, right, 18.0, 2.0)
    wp = tmp / "amb_marsh_tide.wav"
    write_wav_stereo(wp, ol, or_)
    encode_amb_ogg(wp, AMB_DIR / "amb_marsh_tide.ogg", -23.0)


# ---------------------------------------------------------------------------
# Layered SFX v2 + Formant Wordless Battle Grunts / Cries
# ---------------------------------------------------------------------------

def add_wordless_grunt(buf: list[float], start_s: float, f0: float, dur_s: float, amp: float, vowel: str, rng: random.Random) -> None:
    """Short wordless vocal grunt/cry using dual-formant glottal pulse approx."""
    formants = {"uh": (520.0, 1180.0), "ha": (680.0, 1280.0), "eh": (480.0, 1650.0)}
    f1, f2 = formants.get(vowel, (520.0, 1180.0))
    n = int(dur_s * SR)
    raw = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        p = t / max(0.01, dur_s)
        f = f0 * (1.0 - 0.24 * p + rng.uniform(-0.008, 0.008))
        ph += 2.0 * math.pi * f / SR
        # Saw-like glottal buzz + breathiness
        buzz = (
            math.sin(ph) * 0.55
            + math.sin(ph * 2.0) * 0.30
            + math.sin(ph * 3.0) * 0.18
            + math.sin(ph * 4.0) * 0.10
            + (rng.random() * 2.0 - 1.0) * 0.16
        )
        env = min(1.0, t / 0.018) * math.exp(-t * (4.8 / max(0.08, dur_s)))
        raw[i] = buzz * env
    voiced = bp(raw, max(160.0, f1 - 220.0), f2 + 320.0)
    st = int(start_s * SR)
    for i, s in enumerate(voiced):
        if st + i < len(buf):
            buf[st + i] += s * amp


def gen_sword(variant: int, rng: random.Random) -> list[float]:
    dur = 0.22 + rng.uniform(-0.02, 0.03)
    n = int(dur * SR)
    out = [0.0] * n
    # Layer 1: steel whoosh
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    whoosh = bp(noise, 1100.0 + variant * 180.0, 4200.0 + variant * 250.0)
    # Layer 2: metallic ring partials
    base_f = 920.0 + variant * 115.0 + rng.uniform(-35.0, 35.0)
    for i in range(n):
        t = i / SR
        w_env = min(1.0, t / 0.015) * math.exp(-t * 16.0)
        m_env = math.exp(-t * (20.0 + variant * 2.0)) * min(1.0, t / 0.002)
        thump = math.sin(2.0 * math.pi * (145.0 - 70.0 * t) * t) * math.exp(-t * 36.0) * 0.38
        ring = (
            math.sin(2.0 * math.pi * base_f * t) * 0.42
            + math.sin(2.0 * math.pi * base_f * 1.49 * t) * 0.24
            + math.sin(2.0 * math.pi * base_f * 2.13 * t) * 0.14
        ) * m_env
        out[i] = soft_clip(whoosh[i] * w_env * 0.55 + ring + thump)
    return out


def gen_spear(variant: int, rng: random.Random) -> list[float]:
    dur = 0.20 + rng.uniform(-0.015, 0.02)
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    swish = bp(noise, 1400.0 + variant * 140.0, 5600.0)
    f_tip = 1350.0 + variant * 140.0
    out = []
    for i in range(n):
        t = i / SR
        s_env = min(1.0, t / 0.009) * math.exp(-t * 24.0)
        tip = (math.sin(2.0 * math.pi * f_tip * t) + 0.35 * math.sin(2.0 * math.pi * f_tip * 2.2 * t)) * math.exp(-t * 30.0) * 0.36
        wood = math.sin(2.0 * math.pi * (210.0 - 80.0 * t) * t) * math.exp(-t * 28.0) * 0.34
        out.append(soft_clip(swish[i] * s_env * 0.65 + tip + wood))
    return out


def gen_bow(variant: int, rng: random.Random) -> list[float]:
    dur = 0.19
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    air = bp(noise, 1800.0 + variant * 160.0, 6200.0)
    f0 = 240.0 + variant * 28.0
    out = []
    for i in range(n):
        t = i / SR
        twang = (math.sin(2.0 * math.pi * f0 * t) + 0.45 * math.sin(2.0 * math.pi * f0 * 2.02 * t)) * math.exp(-t * 26.0) * 0.62
        zip_ = air[i] * min(1.0, t / 0.008) * math.exp(-t * 34.0) * 0.58
        out.append(soft_clip(twang + zip_))
    return out


def gen_dagger(variant: int, rng: random.Random) -> list[float]:
    dur = 0.13
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    slice_ = bp(noise, 2400.0 + variant * 260.0, 7400.0)
    out = []
    for i in range(n):
        t = i / SR
        e = min(1.0, t / 0.004) * math.exp(-t * 36.0)
        z = math.sin(2.0 * math.pi * (2100.0 + variant * 240.0) * t) * math.exp(-t * 48.0) * 0.25
        out.append(soft_clip(slice_[i] * e * 0.85 + z))
    return out


def gen_arcane(variant: int, rng: random.Random) -> list[float]:
    dur = 0.28
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    shimmer = bp(noise, 1500.0, 5200.0)
    f0 = 380.0 + variant * 55.0
    ph = 0.0
    out = []
    for i in range(n):
        t = i / SR
        f = f0 * (1.0 + 0.85 * math.exp(-t * 14.0))
        ph += 2.0 * math.pi * f / SR
        bell = (math.sin(ph) * 0.55 + math.sin(ph * 1.5) * 0.30 + math.sin(ph * 2.75) * 0.15) * math.exp(-t * 9.5)
        out.append(soft_clip(bell + shimmer[i] * math.exp(-t * 12.0) * 0.25))
    return out


def gen_shield_block(variant: int, rng: random.Random) -> list[float]:
    dur = 0.19
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    crunch = bp(noise, 450.0, 2600.0)
    f = 420.0 + variant * 75.0
    out = []
    for i in range(n):
        t = i / SR
        clang = (math.sin(2.0 * math.pi * f * t) + 0.52 * math.sin(2.0 * math.pi * f * 1.58 * t) + 0.25 * math.sin(2.0 * math.pi * f * 2.66 * t)) * math.exp(-t * 20.0)
        thud = math.sin(2.0 * math.pi * (120.0 - 40.0 * t) * t) * math.exp(-t * 32.0) * 0.65
        out.append(soft_clip(clang * 0.55 + thud + crunch[i] * math.exp(-t * 38.0) * 0.48))
    return out


def gen_die_ally(variant: int, rng: random.Random) -> list[float]:
    dur = 0.42
    n = int(dur * SR)
    out = [0.0] * n
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    thud_n = lp(noise, 420.0)
    for i in range(n):
        t = i / SR
        out[i] = thud_n[i] * math.exp(-t * 12.0) * 0.35 + math.sin(2.0 * math.pi * (115.0 - 50.0 * t) * t) * math.exp(-t * 10.0) * 0.35
    add_wordless_grunt(out, 0.02, 132.0 + variant * 14.0, 0.30, 0.72, "uh", rng)
    return [soft_clip(x, 1.2) for x in out]


def gen_die_enemy(variant: int, rng: random.Random) -> list[float]:
    dur = 0.34
    n = int(dur * SR)
    out = [0.0] * n
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    rust = bp(noise, 260.0, 1200.0)
    for i in range(n):
        t = i / SR
        out[i] = rust[i] * math.exp(-t * 14.0) * 0.30 + math.sin(2.0 * math.pi * (96.0 - 38.0 * t) * t) * math.exp(-t * 12.0) * 0.32
    add_wordless_grunt(out, 0.015, 112.0 + variant * 10.0, 0.24, 0.65, "eh" if variant % 2 == 0 else "uh", rng)
    return [soft_clip(x, 1.2) for x in out]


def gen_charge(variant: int, rng: random.Random) -> list[float]:
    dur = 0.48
    n = int(dur * SR)
    out = [0.0] * n
    # Hoof drum double-hit + short wordless battle cry
    for beat, amp in [(0.0, 0.55), (0.11, 0.72), (0.22, 0.90)]:
        idx = int(beat * SR)
        for j in range(int(0.11 * SR)):
            if idx + j >= n:
                break
            tj = j / SR
            out[idx + j] += math.sin(2.0 * math.pi * (150.0 - 65.0 * tj) * tj) * math.exp(-tj * 28.0) * amp
    add_wordless_grunt(out, 0.05, 165.0 + variant * 18.0, 0.32, 0.58, "ha", rng)
    return [soft_clip(x, 1.3) for x in out]


def gen_wave_horn(rng: random.Random) -> list[float]:
    dur = 1.05
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    breath = bp(noise, 320.0, 1400.0)
    out = []
    ph1 = 0.0
    ph2 = 0.0
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.12) * (1.0 if t < 0.72 else max(0.0, (dur - t) / 0.33))
        vib = 1.0 + 0.005 * math.sin(2.0 * math.pi * 5.2 * t)
        ph1 += 2.0 * math.pi * 146.83 * vib / SR  # D3
        ph2 += 2.0 * math.pi * 220.00 * vib / SR  # A3
        horn = (
            0.52 * math.sin(ph1) + 0.34 * math.sin(ph1 * 2.0) + 0.18 * math.sin(ph1 * 3.0) + 0.08 * math.sin(ph1 * 4.0)
            + 0.32 * math.sin(ph2) + 0.20 * math.sin(ph2 * 2.0) + 0.10 * math.sin(ph2 * 3.0)
        ) * env
        out.append(soft_clip(horn + breath[i] * env * 0.12, 1.4))
    return out


def gen_base_hit(rng: random.Random) -> list[float]:
    dur = 0.45
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    wood = bp(noise, 140.0, 920.0)
    out = []
    for i in range(n):
        t = i / SR
        boom = math.sin(2.0 * math.pi * (95.0 - 52.0 * t) * t) * math.exp(-t * 9.0) * 0.85
        crack = wood[i] * math.exp(-t * 24.0) * 0.80
        out.append(soft_clip(boom + crack, 1.5))
    return out


def gen_contract_sign(rng: random.Random) -> list[float]:
    dur = 0.36
    n = int(dur * SR)
    noise = [rng.random() * 2.0 - 1.0 for _ in range(n)]
    paper = bp(noise, 900.0, 3800.0)
    out = []
    for i in range(n):
        t = i / SR
        stamp = math.sin(2.0 * math.pi * (165.0 - 80.0 * t) * t) * math.exp(-t * 26.0) * 0.72
        scratch = paper[i] * (math.exp(-((t - 0.12) ** 2) / 0.002) * 0.55)
        chime = math.sin(2.0 * math.pi * 587.33 * max(0.0, t - 0.06)) * (0.28 * math.exp(-max(0.0, t - 0.06) * 8.5) if t >= 0.06 else 0.0)
        out.append(soft_clip(stamp + scratch + chime, 1.25))
    return out


def gen_guild_upgrade(rng: random.Random) -> list[float]:
    dur = 0.58
    n = int(dur * SR)
    out = [0.0] * n
    # Anvil strike + rising D-F#-A harmonic shine
    for i in range(n):
        t = i / SR
        anvil = (math.sin(2.0 * math.pi * 1120.0 * t) * 0.45 + math.sin(2.0 * math.pi * 1890.0 * t) * 0.30 + math.sin(2.0 * math.pi * 2740.0 * t) * 0.16) * math.exp(-t * 14.0)
        ch1 = math.sin(2.0 * math.pi * 587.33 * max(0.0, t - 0.08)) * (0.28 * math.exp(-max(0.0, t - 0.08) * 6.0) if t >= 0.08 else 0.0)
        ch2 = math.sin(2.0 * math.pi * 880.00 * max(0.0, t - 0.16)) * (0.26 * math.exp(-max(0.0, t - 0.16) * 5.0) if t >= 0.16 else 0.0)
        out[i] = soft_clip(anvil + ch1 + ch2, 1.3)
    return out


def gen_bounty_kill(rng: random.Random) -> list[float]:
    dur = 0.46
    n = int(dur * SR)
    out = []
    for i in range(n):
        t = i / SR
        c1 = math.sin(2.0 * math.pi * 1318.5 * t) * math.exp(-t * 10.0) * 0.34
        c2 = math.sin(2.0 * math.pi * 1760.0 * max(0.0, t - 0.055)) * (0.40 * math.exp(-max(0.0, t - 0.055) * 9.0) if t >= 0.055 else 0.0)
        c3 = math.sin(2.0 * math.pi * 2349.3 * max(0.0, t - 0.11)) * (0.36 * math.exp(-max(0.0, t - 0.11) * 7.5) if t >= 0.11 else 0.0)
        out.append(soft_clip(c1 + c2 + c3, 1.2))
    return out


def main() -> None:
    rng = random.Random(2027)
    with tempfile.TemporaryDirectory(prefix="sg_audio_v2_") as td:
        tmp = Path(td)
        print("[audio-v2] Generating 3 ambience loops...")
        gen_tavern_hearth(tmp)
        gen_mist_rain(tmp)
        gen_marsh_tide(tmp)

    print("[audio-v2] Generating layered SFX v2 variants...")
    sfx_updates: dict[str, list[str]] = {}

    def emit(sfx_id: str, subdir: str, files: list[tuple[str, list[float]]]) -> None:
        paths = []
        for fname, samples in files:
            out_path = SFX_DIR / subdir / fname
            write_wav_mono(out_path, samples)
            paths.append(f"res://assets/audio/sfx/{subdir}/{fname}")
        sfx_updates[sfx_id] = paths

    emit("atk_sword", "combat", [(f"atk_sword_0{i}.wav", gen_sword(i, rng)) for i in range(1, 5)])
    emit("atk_spear", "combat", [(f"atk_spear_0{i}.wav", gen_spear(i, rng)) for i in range(1, 4)])
    emit("atk_bow", "combat", [(f"atk_bow_0{i}.wav", gen_bow(i, rng)) for i in range(1, 4)])
    emit("atk_dagger", "combat", [(f"atk_dagger_0{i}.wav", gen_dagger(i, rng)) for i in range(1, 4)])
    emit("atk_arcane", "combat", [(f"atk_arcane_0{i}.wav", gen_arcane(i, rng)) for i in range(1, 4)])
    emit("hit_shield_block", "combat", [(f"hit_shield_block_0{i}.wav", gen_shield_block(i, rng)) for i in range(1, 4)])
    emit("unit_die_ally", "combat", [(f"unit_die_ally_0{i}.wav", gen_die_ally(i, rng)) for i in range(1, 4)])
    emit("unit_die_enemy", "combat", [(f"unit_die_enemy_0{i}.wav", gen_die_enemy(i, rng)) for i in range(1, 4)])
    emit("skill_charge", "combat", [(f"skill_charge_0{i}.wav", gen_charge(i, rng)) for i in range(1, 3)])
    emit("wave_horn", "tactical", [("wave_horn.wav", gen_wave_horn(rng))])
    emit("base_hit", "tactical", [("base_hit.wav", gen_base_hit(rng))])
    emit("contract_sign", "economy", [("contract_sign.wav", gen_contract_sign(rng))])
    emit("guild_upgrade", "economy", [("guild_upgrade.wav", gen_guild_upgrade(rng))])
    emit("bounty_kill", "economy", [("bounty_kill.wav", gen_bounty_kill(rng))])

    data = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    data["ambience"] = {
        "amb_tavern_hearth": {
            "path": "res://assets/audio/ambience/amb_tavern_hearth.ogg",
            "bus": "Ambience",
            "volume_db": -6.0,
            "loop": True,
            "source": "layered_v2",
        },
        "amb_mist_rain": {
            "path": "res://assets/audio/ambience/amb_mist_rain.ogg",
            "bus": "Ambience",
            "volume_db": -5.5,
            "loop": True,
            "source": "layered_v2",
        },
        "amb_marsh_tide": {
            "path": "res://assets/audio/ambience/amb_marsh_tide.ogg",
            "bus": "Ambience",
            "volume_db": -5.0,
            "loop": True,
            "source": "layered_v2",
        },
    }
    sfx = data.get("sfx", {})
    for sid, paths in sfx_updates.items():
        if sid in sfx:
            sfx[sid]["paths"] = paths
            sfx[sid]["source"] = "layered_v2"
    MANIFEST_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Cleanup superseded single-file v1 WAVs that were replaced by _01/_02/_03 variants
    for old_rel in [
        "combat/hit_shield_block.wav",
        "combat/unit_die_ally.wav",
        "combat/unit_die_enemy.wav",
        "combat/skill_charge.wav",
    ]:
        old_p = SFX_DIR / old_rel
        if old_p.exists():
            old_p.unlink()
            imp_p = Path(str(old_p) + ".import")
            if imp_p.exists():
                imp_p.unlink()

    print(f"[audio-v2] Done. Updated {len(sfx_updates)} SFX groups and 3 ambience beds.")


if __name__ == "__main__":
    main()
