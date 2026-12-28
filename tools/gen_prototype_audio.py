#!/usr/bin/env python3
"""Offline prototype audio generator for SimpleGame (Greyhaven Contracts).

Generates:
  - 7 musical dark-fantasy BGM / stinger .ogg files (44.1 kHz stereo,
    loudnorm -14 LUFS, zero-pop circular crossfade for loops)
  - 34 distinct SFX IDs (39 mono 16-bit 44.1 kHz .wav files including
    _01/_02 combat hit variants)

Uses pure Python 3.13 stdlib + local ffmpeg.
"""

from __future__ import annotations

import math
import os
import random
import struct
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

SR = 44100
ROOT = Path(__file__).resolve().parent.parent
BGM_DIR = ROOT / "assets" / "audio" / "bgm"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"

# Note frequencies (Hz), D minor / D Dorian dark-fantasy palette
NOTES = {
    "D2": 73.42, "E2": 82.41, "F2": 87.31, "G2": 98.00, "A2": 110.00,
    "Bb2": 116.54, "B2": 123.47, "C3": 130.81, "D3": 146.83, "E3": 164.81,
    "F3": 174.61, "F#3": 185.00, "G3": 196.00, "A3": 220.00, "Bb3": 233.08,
    "B3": 246.94, "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23,
    "F#4": 369.99, "G4": 392.00, "A4": 440.00, "Bb4": 466.16, "B4": 493.88,
    "C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46, "F#5": 739.99,
    "G5": 783.99, "A5": 880.00, "D6": 1174.66,
}


def check_ffmpeg() -> None:
    try:
        res = subprocess.run(
            ["ffmpeg", "-version"],
            capture_output=True,
            text=True,
            check=True,
        )
        first = res.stdout.splitlines()[0] if res.stdout else "ffmpeg ok"
        print(f"[audio-gen] {first}")
    except Exception as exc:
        print(f"[audio-gen] ERROR: ffmpeg not available: {exc}", file=sys.stderr)
        sys.exit(1)


def clamp(x: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if x < lo else (hi if x > hi else x)


def soft_clip(x: float, drive: float = 1.2) -> float:
    return math.tanh(x * drive) / math.tanh(drive)


def adsr(t: float, dur: float, a: float = 0.005, d: float = 0.05, s: float = 0.5, r: float = 0.08) -> float:
    if t < 0.0 or t > dur:
        return 0.0
    if t < a:
        return t / max(1e-6, a)
    t2 = t - a
    if t2 < d:
        return 1.0 - (1.0 - s) * (t2 / max(1e-6, d))
    if t > dur - r:
        return s * max(0.0, (dur - t) / max(1e-6, r))
    return s


def one_pole_lp(samples: list[float], cutoff_hz: float) -> list[float]:
    if not samples:
        return samples
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    dt = 1.0 / SR
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += alpha * (x - y)
        out[i] = y
    return out


def one_pole_hp(samples: list[float], cutoff_hz: float) -> list[float]:
    lp = one_pole_lp(samples, cutoff_hz)
    return [samples[i] - lp[i] for i in range(len(samples))]


def normalize_peak(samples: list[float], peak: float = 0.88) -> list[float]:
    m = max((abs(s) for s in samples), default=0.0)
    if m < 1e-6:
        return samples
    g = peak / m
    return [s * g for s in samples]


def write_wav_mono(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    norm = normalize_peak(samples, 0.86)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        buf = bytearray()
        for s in norm:
            buf.extend(struct.pack("<h", int(clamp(s) * 32767.0)))
        wf.writeframes(buf)


def write_wav_stereo(path: Path, left: list[float], right: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max(
        max((abs(s) for s in left), default=0.0),
        max((abs(s) for s in right), default=0.0),
    )
    g = (0.90 / peak) if peak > 1e-6 else 1.0
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        n = min(len(left), len(right))
        buf = bytearray()
        for i in range(n):
            lv = int(clamp(left[i] * g) * 32767.0)
            rv = int(clamp(right[i] * g) * 32767.0)
            buf.extend(struct.pack("<hh", lv, rv))
        wf.writeframes(buf)


def crossfade_loop_stereo(left: list[float], right: list[float], loop_n: int, xfade_n: int) -> tuple[list[float], list[float]]:
    out_l = left[:loop_n]
    out_r = right[:loop_n]
    tail_avail = min(xfade_n, len(left) - loop_n, len(right) - loop_n, loop_n)
    if tail_avail <= 0:
        return out_l, out_r
    for i in range(tail_avail):
        theta = (i / max(1, tail_avail)) * (math.pi * 0.5)
        w_head = math.sin(theta)
        w_tail = math.cos(theta)
        out_l[i] = out_l[i] * w_head + left[loop_n + i] * w_tail
        out_r[i] = out_r[i] * w_head + right[loop_n + i] * w_tail
    return out_l, out_r


def encode_ogg_loudnorm(wav_path: Path, ogg_path: Path) -> None:
    ogg_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", str(wav_path),
        "-af", "loudnorm=I=-14:TP=-1.5:LRA=11",
        "-ar", str(SR),
        "-ac", "2",
        "-c:a", "libvorbis",
        "-q:a", "4",
        str(ogg_path),
    ]
    subprocess.run(cmd, check=True)


# ---------------------------------------------------------------------------
# Musical instrument helpers for BGM synthesis
# ---------------------------------------------------------------------------

def add_pluck(left: list[float], right: list[float], start_s: float, freq: float, dur_s: float, amp: float, pan: float = 0.0, bright: float = 0.55) -> None:
    start = int(start_s * SR)
    n = int(dur_s * SR)
    total = len(left)
    lg = amp * math.cos((pan + 1.0) * math.pi * 0.25)
    rg = amp * math.sin((pan + 1.0) * math.pi * 0.25)
    for i in range(n):
        idx = start + i
        if idx >= total:
            break
        t = i / SR
        env = math.exp(-t * (2.6 + (1.0 - bright) * 2.0)) * min(1.0, t / 0.004)
        s = (
            math.sin(2.0 * math.pi * freq * t)
            + 0.45 * bright * math.sin(2.0 * math.pi * freq * 2.0 * t) * math.exp(-t * 4.5)
            + 0.22 * bright * math.sin(2.0 * math.pi * freq * 3.0 * t) * math.exp(-t * 7.0)
            + 0.10 * bright * math.sin(2.0 * math.pi * freq * 4.0 * t) * math.exp(-t * 9.5)
        ) * env
        left[idx] += s * lg
        right[idx] += s * rg


def add_bowed_drone(left: list[float], right: list[float], start_s: float, freq: float, dur_s: float, amp: float, pan: float = 0.0, vibrato: float = 0.004) -> None:
    start = int(start_s * SR)
    n = int(dur_s * SR)
    total = len(left)
    lg = amp * math.cos((pan + 1.0) * math.pi * 0.25)
    rg = amp * math.sin((pan + 1.0) * math.pi * 0.25)
    att = min(0.65, dur_s * 0.28)
    rel = min(0.75, dur_s * 0.30)
    phase = 0.0
    for i in range(n):
        idx = start + i
        if idx >= total:
            break
        t = i / SR
        env = adsr(t, dur_s, att, 0.25, 0.85, rel)
        f = freq * (1.0 + vibrato * math.sin(2.0 * math.pi * 4.6 * t))
        phase += 2.0 * math.pi * f / SR
        # Warm bowed cello / string timbre
        s = (
            math.sin(phase) * 0.65
            + math.sin(phase * 2.0) * 0.24
            + math.sin(phase * 3.0) * 0.11
            + math.sin(phase * 4.0) * 0.04
        ) * env
        left[idx] += s * lg
        right[idx] += s * rg


def add_horn(left: list[float], right: list[float], start_s: float, freq: float, dur_s: float, amp: float, pan: float = 0.0, bright: float = 0.65) -> None:
    start = int(start_s * SR)
    n = int(dur_s * SR)
    total = len(left)
    lg = amp * math.cos((pan + 1.0) * math.pi * 0.25)
    rg = amp * math.sin((pan + 1.0) * math.pi * 0.25)
    phase = 0.0
    for i in range(n):
        idx = start + i
        if idx >= total:
            break
        t = i / SR
        env = adsr(t, dur_s, min(0.14, dur_s * 0.18), 0.18, 0.78, min(0.32, dur_s * 0.30))
        f = freq * (1.0 + 0.0025 * math.sin(2.0 * math.pi * 5.0 * t))
        phase += 2.0 * math.pi * f / SR
        s = (
            0.55 * math.sin(phase)
            + 0.35 * bright * math.sin(phase * 2.0)
            + 0.24 * bright * math.sin(phase * 3.0)
            + 0.12 * bright * math.sin(phase * 4.0)
            + 0.07 * bright * math.sin(phase * 5.0)
        ) * env
        left[idx] += s * lg
        right[idx] += s * rg


def add_pad_chord(left: list[float], right: list[float], start_s: float, freqs: list[float], dur_s: float, amp: float) -> None:
    for idx, f in enumerate(freqs):
        pan = -0.5 + (idx / max(1, len(freqs) - 1)) if len(freqs) > 1 else 0.0
        add_bowed_drone(left, right, start_s, f, dur_s, amp / math.sqrt(len(freqs)), pan=pan * 0.65, vibrato=0.002)


def add_drum_hit(left: list[float], right: list[float], start_s: float, f0: float, f1: float, dur_s: float, amp: float, noise_amt: float, rng: random.Random, pan: float = 0.0) -> None:
    start = int(start_s * SR)
    n = int(dur_s * SR)
    total = len(left)
    lg = amp * math.cos((pan + 1.0) * math.pi * 0.25)
    rg = amp * math.sin((pan + 1.0) * math.pi * 0.25)
    phase = 0.0
    for i in range(n):
        idx = start + i
        if idx >= total:
            break
        t = i / SR
        env = math.exp(-t * (6.5 / max(0.08, dur_s * 3.2))) * min(1.0, t / 0.003)
        f = f1 + (f0 - f1) * math.exp(-t * 28.0)
        phase += 2.0 * math.pi * f / SR
        body = math.sin(phase) * env
        n_env = math.exp(-t * 24.0)
        noise = (rng.random() * 2.0 - 1.0) * noise_amt * n_env
        s = body + noise
        left[idx] += s * lg
        right[idx] += s * rg


def add_snare(left: list[float], right: list[float], start_s: float, amp: float, rng: random.Random, pan: float = 0.08) -> None:
    add_drum_hit(left, right, start_s, 210.0, 125.0, 0.14, amp * 0.72, 0.75, rng, pan=pan)


def add_chime(left: list[float], right: list[float], start_s: float, freq: float, dur_s: float, amp: float, pan: float = 0.0) -> None:
    start = int(start_s * SR)
    n = int(dur_s * SR)
    total = len(left)
    lg = amp * math.cos((pan + 1.0) * math.pi * 0.25)
    rg = amp * math.sin((pan + 1.0) * math.pi * 0.25)
    for i in range(n):
        idx = start + i
        if idx >= total:
            break
        t = i / SR
        env = math.exp(-t * 1.9) * min(1.0, t / 0.004)
        s = (
            math.sin(2.0 * math.pi * freq * t)
            + 0.42 * math.sin(2.0 * math.pi * freq * 2.0 * t) * math.exp(-t * 2.5)
            + 0.20 * math.sin(2.0 * math.pi * freq * 3.01 * t) * math.exp(-t * 4.0)
        ) * env
        left[idx] += s * lg
        right[idx] += s * rg


def apply_simple_reverb(left: list[float], right: list[float], mix: float = 0.20) -> tuple[list[float], list[float]]:
    n = len(left)
    delays_l = [int(0.031 * SR), int(0.053 * SR), int(0.089 * SR)]
    delays_r = [int(0.037 * SR), int(0.061 * SR), int(0.097 * SR)]
    gains = [0.42, 0.28, 0.18]
    out_l = left[:]
    out_r = right[:]
    for i in range(n):
        wl = 0.0
        wr = 0.0
        for d, g in zip(delays_l, gains):
            if i >= d:
                wl += left[i - d] * g
        for d, g in zip(delays_r, gains):
            if i >= d:
                wr += right[i - d] * g
        out_l[i] = left[i] * (1.0 - mix) + wl * mix
        out_r[i] = right[i] * (1.0 - mix) + wr * mix
    return out_l, out_r


# ---------------------------------------------------------------------------
# BGM generators (D minor / D Dorian dark fantasy)
# ---------------------------------------------------------------------------

def gen_bgm_title_hub(tmp: Path) -> None:
    """~24s seamless loop: warm plucked lute + low cello drone + mist pad."""
    rng = random.Random(1001)
    loop_s = 24.0
    xfade_s = 1.6
    total_n = int((loop_s + xfade_s) * SR)
    loop_n = int(loop_s * SR)
    xfade_n = int(xfade_s * SR)
    left = [0.0] * total_n
    right = [0.0] * total_n

    # 8 bars at 80 BPM -> 24.0s exact (3.0s per bar)
    prog = [
        (["D3", "F3", "A3"], "D2", ["D4", "A4", "F4", "D4", "G4", "A4"]),  # Dm
        (["C3", "E3", "G3"], "C3", ["C4", "G4", "E4", "G4", "C5", "G4"]),  # C
        (["Bb2", "D3", "F3"], "Bb2", ["Bb3", "F4", "D4", "F4", "A4", "F4"]),  # Bb
        (["A2", "D3", "F3"], "A2", ["A3", "D4", "F4", "A4", "G4", "E4"]),  # Dm/A -> A feel
        (["D3", "F3", "A3"], "D2", ["D4", "F4", "A4", "C5", "A4", "F4"]),  # Dm7
        (["G2", "B2", "D3"], "G2", ["G3", "D4", "B3", "D4", "G4", "F4"]),  # G (Dorian color!)
        (["F2", "A2", "C3"], "F2", ["F3", "C4", "A3", "C4", "F4", "E4"]),  # F
        (["A2", "E3", "G3"], "A2", ["A3", "E4", "D4", "E4", "G4", "F4"]),  # A7sus4
    ]
    bar_s = 3.0
    for b in range(9):  # extra bar tail for crossfade
        chord, bass, arp = prog[b % len(prog)]
        t0 = b * bar_s
        add_pad_chord(left, right, t0, [NOTES[n] for n in chord], bar_s + 0.6, 0.24)
        add_bowed_drone(left, right, t0, NOTES[bass], bar_s + 0.5, 0.26, pan=-0.15)
        for j, note in enumerate(arp):
            pan = -0.35 if j % 2 == 0 else 0.35
            add_pluck(left, right, t0 + j * 0.5, NOTES[note], 1.15, 0.28 + 0.03 * rng.random(), pan=pan, bright=0.62)

    left = one_pole_lp(left, 3600.0)
    right = one_pole_lp(right, 3600.0)
    left, right = apply_simple_reverb(left, right, 0.26)
    out_l, out_r = crossfade_loop_stereo(left, right, loop_n, xfade_n)
    wav = tmp / "bgm_title_hub.wav"
    write_wav_stereo(wav, out_l, out_r)
    encode_ogg_loudnorm(wav, BGM_DIR / "bgm_title_hub.ogg")


def gen_bgm_expedition_prep(tmp: Path) -> None:
    """~16s seamless loop: D minor ostinato + soft marching pulse."""
    rng = random.Random(1002)
    loop_s = 16.0
    xfade_s = 1.2
    total_n = int((loop_s + xfade_s) * SR)
    loop_n = int(loop_s * SR)
    xfade_n = int(xfade_s * SR)
    left = [0.0] * total_n
    right = [0.0] * total_n

    # 8 bars at 120 BPM -> 2.0s per bar -> 16.0s exact
    bar_s = 2.0
    beat_s = 0.5
    prog = [
        (["D3", "A3"], "D2", ["D3", "F3", "A3", "F3"]),
        (["D3", "A3"], "D2", ["D3", "G3", "A3", "G3"]),
        (["Bb2", "F3"], "Bb2", ["Bb2", "D3", "F3", "D3"]),
        (["C3", "G3"], "C3", ["C3", "E3", "G3", "E3"]),
        (["D3", "A3"], "D2", ["D3", "F3", "A3", "C4"]),
        (["G2", "D3"], "G2", ["G2", "Bb2", "D3", "F3"]),
        (["Bb2", "F3"], "Bb2", ["Bb2", "D3", "F3", "A3"]),
        (["A2", "E3"], "A2", ["A2", "E3", "G3", "E3"]),
    ]
    for b in range(9):
        chord, bass, ost = prog[b % len(prog)]
        t0 = b * bar_s
        add_pad_chord(left, right, t0, [NOTES[n] for n in chord], bar_s + 0.3, 0.18)
        add_bowed_drone(left, right, t0, NOTES[bass], bar_s + 0.35, 0.25, pan=-0.1)
        for j, note in enumerate(ost):
            add_pluck(left, right, t0 + j * beat_s, NOTES[note], 0.68, 0.26, pan=-0.25 if j % 2 == 0 else 0.25, bright=0.7)
            if j in (0, 2):
                add_drum_hit(left, right, t0 + j * beat_s, 125.0, 56.0, 0.22, 0.30 if j == 0 else 0.20, 0.18, rng, pan=0.0)
            if j == 3:
                add_drum_hit(left, right, t0 + j * beat_s + beat_s * 0.5, 165.0, 92.0, 0.12, 0.14, 0.25, rng, pan=0.2)

    left = one_pole_lp(left, 3900.0)
    right = one_pole_lp(right, 3900.0)
    left, right = apply_simple_reverb(left, right, 0.20)
    out_l, out_r = crossfade_loop_stereo(left, right, loop_n, xfade_n)
    wav = tmp / "bgm_expedition_prep.wav"
    write_wav_stereo(wav, out_l, out_r)
    encode_ogg_loudnorm(wav, BGM_DIR / "bgm_expedition_prep.ogg")


def gen_battle_layer(tmp: Path, name: str, bars: int, intensity: int, seed: int) -> None:
    """Matching D minor 122 BPM battle tension layers (calm/standard/intense)."""
    rng = random.Random(seed)
    bpm = 122.0
    beat_s = 60.0 / bpm
    bar_s = beat_s * 4.0
    loop_s = bars * bar_s
    xfade_s = beat_s * 2.0
    total_n = int((loop_s + xfade_s) * SR)
    loop_n = int(loop_s * SR)
    xfade_n = int(xfade_s * SR)
    left = [0.0] * total_n
    right = [0.0] * total_n

    # Shared 4-bar D minor harmonic cycle (guarantees vertical stem compatibility!)
    cycle = [
        (["D3", "F3", "A3"], "D2", "D4", ["D3", "A3", "F3", "A3", "D4", "A3", "F3", "E3"]),
        (["Bb2", "D3", "F3"], "Bb2", "F4", ["Bb2", "F3", "D3", "F3", "Bb3", "F3", "D3", "F3"]),
        (["G2", "B2", "D3"], "G2", "D4", ["G2", "D3", "B2", "D3", "G3", "D3", "F3", "D3"]),  # Dorian IV
        (["A2", "E3", "G3"], "A2", "E4", ["A2", "E3", "C3", "E3", "A3", "E3", "G3", "E3"]),
    ]

    for b in range(bars + 1):
        chord, bass, horn_note, motif = cycle[b % len(cycle)]
        t0 = b * bar_s
        # Calm foundation: dark drone + heartbeat
        add_bowed_drone(left, right, t0, NOTES[bass], bar_s + 0.35, 0.28 + 0.04 * intensity, pan=0.0)
        add_pad_chord(left, right, t0, [NOTES[n] for n in chord], bar_s + 0.25, 0.16 + 0.04 * intensity)

        if intensity == 0:
            # Sparse heartbeat drum & woodwind whisper
            add_drum_hit(left, right, t0, 92.0, 44.0, 0.28, 0.36, 0.08, rng)
            add_drum_hit(left, right, t0 + beat_s * 0.75, 86.0, 42.0, 0.22, 0.22, 0.06, rng)
            if b % 2 == 0:
                add_bowed_drone(left, right, t0 + beat_s * 0.5, NOTES[horn_note], bar_s * 1.4, 0.14, pan=0.25, vibrato=0.005)
        else:
            # Standard & Intense: driving rhythmic pluck + snare/tom
            eighth = beat_s * 0.5
            for e in range(8):
                n_name = motif[e]
                vel = 0.22 if e % 2 == 0 else 0.15
                add_pluck(left, right, t0 + e * eighth, NOTES[n_name], 0.36, vel * (1.0 + 0.15 * intensity), pan=-0.3 if e % 2 == 0 else 0.3, bright=0.78)
            for beat in range(4):
                bt = t0 + beat * beat_s
                if beat in (0, 2):
                    add_drum_hit(left, right, bt, 118.0, 48.0, 0.24, 0.42 if beat == 0 else 0.32, 0.15, rng)
                if beat in (1, 3):
                    add_snare(left, right, bt, 0.24 if intensity == 1 else 0.34, rng, pan=0.08)
                if intensity >= 2:
                    # Double war-drums & galloping offbeat toms
                    add_drum_hit(left, right, bt + eighth, 108.0, 52.0, 0.16, 0.26, 0.20, rng, pan=-0.18 if beat % 2 == 0 else 0.18)

            # Restrained horn on standard; brass fifths + high string tension on intense
            if b % 2 == 0:
                add_horn(left, right, t0, NOTES[horn_note] * 0.5, bar_s * 0.9, 0.20 if intensity == 1 else 0.30, pan=-0.15, bright=0.55 if intensity == 1 else 0.80)
            if intensity >= 2:
                fifth = NOTES[horn_note] * 0.75  # lower fifth power interval
                add_horn(left, right, t0, fifth, bar_s * 0.85, 0.22, pan=0.22, bright=0.82)
                # Tense high string tremolo
                trem = beat_s * 0.25
                for s in range(16):
                    add_pluck(left, right, t0 + s * trem, NOTES["D5"] if b % 2 == 0 else NOTES["A4"], 0.16, 0.08, pan=0.4 if s % 2 == 0 else -0.4, bright=0.92)

    cutoff = 2600.0 if intensity == 0 else (4400.0 if intensity == 1 else 5800.0)
    left = one_pole_lp(left, cutoff)
    right = one_pole_lp(right, cutoff)
    left, right = apply_simple_reverb(left, right, 0.22 if intensity < 2 else 0.18)
    out_l, out_r = crossfade_loop_stereo(left, right, loop_n, xfade_n)
    wav = tmp / f"{name}.wav"
    write_wav_stereo(wav, out_l, out_r)
    encode_ogg_loudnorm(wav, BGM_DIR / f"{name}.ogg")


def gen_stinger_victory(tmp: Path) -> None:
    """~4.5s one-shot bright D major brass fanfare + chime tail."""
    rng = random.Random(1006)
    dur_s = 4.5
    n = int(dur_s * SR)
    left = [0.0] * n
    right = [0.0] * n

    # Fanfare: D4 - A4 - D5 -> F#5 chord swell
    add_horn(left, right, 0.02, NOTES["D4"], 0.36, 0.34, pan=-0.2, bright=0.78)
    add_horn(left, right, 0.28, NOTES["A4"], 0.34, 0.36, pan=0.2, bright=0.82)
    add_horn(left, right, 0.56, NOTES["D5"], 2.30, 0.40, pan=0.0, bright=0.85)
    add_horn(left, right, 0.56, NOTES["F#4"], 2.40, 0.28, pan=-0.35, bright=0.75)
    add_horn(left, right, 0.56, NOTES["A4"], 2.40, 0.28, pan=0.35, bright=0.75)
    add_bowed_drone(left, right, 0.54, NOTES["D3"], 3.20, 0.26, pan=0.0)
    add_drum_hit(left, right, 0.02, 130.0, 56.0, 0.32, 0.36, 0.16, rng)
    add_drum_hit(left, right, 0.56, 145.0, 58.0, 0.45, 0.48, 0.22, rng)
    # Bright chime tail
    for idx, note in enumerate(["D5", "F#5", "A5", "D6"]):
        add_chime(left, right, 0.58 + idx * 0.11, NOTES[note], 3.3, 0.18 - idx * 0.02, pan=-0.4 + idx * 0.26)

    left, right = apply_simple_reverb(left, right, 0.28)
    wav = tmp / "stinger_victory.wav"
    write_wav_stereo(wav, left, right)
    encode_ogg_loudnorm(wav, BGM_DIR / "stinger_victory.ogg")


def gen_stinger_defeat(tmp: Path) -> None:
    """~4.0s one-shot sombre descending cello + muted horn."""
    rng = random.Random(1007)
    dur_s = 4.0
    n = int(dur_s * SR)
    left = [0.0] * n
    right = [0.0] * n

    # Descending D -> C -> Bb -> A sombre cadence
    add_bowed_drone(left, right, 0.04, NOTES["F3"], 0.95, 0.34, pan=-0.18, vibrato=0.006)
    add_bowed_drone(left, right, 0.72, NOTES["E3"], 0.95, 0.32, pan=-0.12, vibrato=0.006)
    add_bowed_drone(left, right, 1.40, NOTES["D3"], 2.35, 0.38, pan=0.0, vibrato=0.005)
    add_bowed_drone(left, right, 1.40, NOTES["D2"], 2.40, 0.32, pan=0.0, vibrato=0.003)
    add_horn(left, right, 0.06, NOTES["A3"], 1.30, 0.22, pan=0.22, bright=0.35)
    add_horn(left, right, 1.40, NOTES["A2"], 2.20, 0.26, pan=0.20, bright=0.30)
    add_drum_hit(left, right, 0.04, 88.0, 38.0, 0.45, 0.38, 0.08, rng)
    add_drum_hit(left, right, 1.40, 74.0, 32.0, 0.65, 0.42, 0.06, rng)

    left = one_pole_lp(left, 1900.0)
    right = one_pole_lp(right, 1900.0)
    left, right = apply_simple_reverb(left, right, 0.30)
    wav = tmp / "stinger_defeat.wav"
    write_wav_stereo(wav, left, right)
    encode_ogg_loudnorm(wav, BGM_DIR / "stinger_defeat.ogg")


# ---------------------------------------------------------------------------
# SFX synthesis (34 IDs, 39 mono 16-bit 44.1kHz WAV files)
# ---------------------------------------------------------------------------

def _noise(n: int, rng: random.Random) -> list[float]:
    return [rng.random() * 2.0 - 1.0 for _ in range(n)]


def sfx_sword(seed: int, pitch: float) -> list[float]:
    rng = random.Random(seed)
    dur = 0.21
    n = int(dur * SR)
    ns = one_pole_hp(one_pole_lp(_noise(n, rng), 5200.0 * pitch), 900.0)
    out = []
    for i in range(n):
        t = i / SR
        whoosh = ns[i] * math.exp(-((t - 0.045) ** 2) / 0.0014) * 0.9
        ring = (
            math.sin(2.0 * math.pi * 1650.0 * pitch * t) * 0.35
            + math.sin(2.0 * math.pi * 2420.0 * pitch * t) * 0.25
        ) * math.exp(-t * 22.0) * (1.0 if t > 0.02 else t / 0.02)
        thump = math.sin(2.0 * math.pi * 170.0 * pitch * t) * math.exp(-t * 36.0) * 0.45
        out.append(soft_clip(whoosh + ring + thump))
    return out


def sfx_spear(seed: int, pitch: float) -> list[float]:
    rng = random.Random(seed)
    dur = 0.20
    n = int(dur * SR)
    ns = one_pole_hp(one_pole_lp(_noise(n, rng), 4200.0), 1200.0)
    out = []
    for i in range(n):
        t = i / SR
        thrust = ns[i] * math.exp(-t * 24.0) * 0.72
        snap = math.sin(2.0 * math.pi * (420.0 - 200.0 * t * 4.0) * pitch * t) * math.exp(-t * 28.0) * 0.55
        tip = math.sin(2.0 * math.pi * 2180.0 * pitch * t) * math.exp(-t * 32.0) * 0.28
        out.append(soft_clip(thrust + snap + tip))
    return out


def sfx_charge(seed: int) -> list[float]:
    rng = random.Random(seed)
    dur = 0.42
    n = int(dur * SR)
    ns = one_pole_lp(_noise(n, rng), 2600.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = 95.0 + 110.0 * math.exp(-t * 6.0)
        phase += 2.0 * math.pi * f / SR
        impact = math.sin(phase) * math.exp(-t * 9.0) * 0.95
        crunch = ns[i] * math.exp(-t * 14.0) * 0.65
        brass = math.sin(2.0 * math.pi * 293.66 * t) * math.exp(-t * 6.0) * 0.22
        out.append(soft_clip(impact + crunch + brass, 1.4))
    return out


def sfx_bow(seed: int, pitch: float) -> list[float]:
    rng = random.Random(seed)
    dur = 0.19
    n = int(dur * SR)
    ns = one_pole_hp(one_pole_lp(_noise(n, rng), 6000.0), 1800.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = 290.0 * pitch * (1.0 - 0.35 * min(1.0, t * 8.0))
        phase += 2.0 * math.pi * f / SR
        twang = math.sin(phase) * math.exp(-t * 26.0) * 0.72
        flight = ns[i] * math.exp(-((t - 0.05) ** 2) / 0.0018) * 0.58
        out.append(soft_clip(twang + flight))
    return out


def sfx_dagger(seed: int, pitch: float) -> list[float]:
    rng = random.Random(seed)
    dur = 0.14
    n = int(dur * SR)
    ns = one_pole_hp(one_pole_lp(_noise(n, rng), 7500.0), 2200.0)
    out = []
    for i in range(n):
        t = i / SR
        snick = ns[i] * math.exp(-t * 38.0) * 0.85
        glint = math.sin(2.0 * math.pi * 3200.0 * pitch * t) * math.exp(-t * 44.0) * 0.35
        out.append(soft_clip(snick + glint))
    return out


def sfx_ballista(seed: int) -> list[float]:
    rng = random.Random(seed)
    dur = 0.36
    n = int(dur * SR)
    ns = one_pole_lp(_noise(n, rng), 2400.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = 150.0 * math.exp(-t * 7.5) + 46.0
        phase += 2.0 * math.pi * f / SR
        thud = math.sin(phase) * math.exp(-t * 10.5) * 0.95
        wood = ns[i] * math.exp(-t * 20.0) * 0.58
        twang = math.sin(2.0 * math.pi * 112.0 * t) * math.exp(-t * 8.0) * 0.32
        out.append(soft_clip(thud + wood + twang, 1.35))
    return out


def sfx_arcane(seed: int, pitch: float) -> list[float]:
    rng = random.Random(seed)
    dur = 0.30
    n = int(dur * SR)
    ns = one_pole_hp(one_pole_lp(_noise(n, rng), 5200.0), 1400.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = (660.0 + 360.0 * math.sin(t * 26.0) * math.exp(-t * 5.0)) * pitch
        phase += 2.0 * math.pi * f / SR
        zap = (math.sin(phase) * 0.55 + math.sin(phase * 1.5) * 0.30) * math.exp(-t * 10.0) * min(1.0, t / 0.008)
        shimmer = ns[i] * math.exp(-t * 16.0) * 0.25
        out.append(soft_clip(zap + shimmer))
    return out


def sfx_heal(seed: int) -> list[float]:
    _ = seed
    dur = 0.48
    n = int(dur * SR)
    out = [0.0] * n
    chord = [NOTES["D5"], NOTES["F#5"], NOTES["A5"]]
    for idx, f in enumerate(chord):
        delay = idx * 0.055
        for i in range(n):
            t = i / SR - delay
            if t < 0.0:
                continue
            env = math.exp(-t * 6.2) * min(1.0, t / 0.02)
            out[i] += (math.sin(2.0 * math.pi * f * t) + 0.3 * math.sin(2.0 * math.pi * f * 2.0 * t)) * env * 0.36
    return out


def sfx_shield_block(seed: int) -> list[float]:
    rng = random.Random(seed)
    dur = 0.18
    n = int(dur * SR)
    ns = one_pole_lp(_noise(n, rng), 2800.0)
    out = []
    for i in range(n):
        t = i / SR
        clank = (
            math.sin(2.0 * math.pi * 540.0 * t) * 0.55
            + math.sin(2.0 * math.pi * 920.0 * t) * 0.35
            + math.sin(2.0 * math.pi * 1410.0 * t) * 0.22
        ) * math.exp(-t * 24.0)
        thud = ns[i] * math.exp(-t * 32.0) * 0.35
        out.append(soft_clip(clank + thud))
    return out


def sfx_unit_die(seed: int, ally: bool) -> list[float]:
    rng = random.Random(seed)
    dur = 0.34 if ally else 0.28
    n = int(dur * SR)
    ns = one_pole_lp(_noise(n, rng), 1500.0 if ally else 1900.0)
    out = []
    phase = 0.0
    start_f = 220.0 if ally else 260.0
    end_f = 78.0 if ally else 92.0
    for i in range(n):
        t = i / SR
        f = start_f * ((end_f / start_f) ** (t / dur))
        phase += 2.0 * math.pi * f / SR
        body = math.sin(phase) * math.exp(-t * (8.5 if ally else 11.0)) * 0.72
        drop = ns[i] * math.exp(-t * 15.0) * 0.35
        out.append(soft_clip(body + drop))
    return out


def sfx_ambush(seed: int) -> list[float]:
    rng = random.Random(seed)
    dur = 0.44
    n = int(dur * SR)
    ns = one_pole_hp(one_pole_lp(_noise(n, rng), 4800.0), 600.0)
    out = []
    for i in range(n):
        t = i / SR
        stab = (math.sin(2.0 * math.pi * 155.0 * t) + 0.5 * math.sin(2.0 * math.pi * 233.08 * t)) * math.exp(-t * 7.5)
        flash = ns[i] * math.exp(-t * 14.0) * 0.55
        ping = math.sin(2.0 * math.pi * 880.0 * t) * math.exp(-t * 16.0) * 0.28
        out.append(soft_clip(stab * 0.6 + flash + ping))
    return out


def sfx_wave_horn(seed: int) -> list[float]:
    _ = seed
    dur = 1.05
    n = int(dur * SR)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        env = adsr(t, dur, 0.09, 0.12, 0.80, 0.36)
        f = NOTES["D3"] * (1.0 + 0.008 * math.sin(2.0 * math.pi * 4.0 * t))
        if t < 0.06:
            f *= 0.96 + 0.04 * (t / 0.06)
        phase += 2.0 * math.pi * f / SR
        s = (
            0.50 * math.sin(phase)
            + 0.32 * math.sin(phase * 2.0)
            + 0.22 * math.sin(phase * 3.0)
            + 0.10 * math.sin(phase * 4.0)
        ) * env
        out.append(soft_clip(s))
    return one_pole_lp(out, 2100.0)


def sfx_base_hit(seed: int, critical: bool) -> list[float]:
    rng = random.Random(seed)
    dur = 0.72 if critical else 0.38
    n = int(dur * SR)
    ns = one_pole_lp(_noise(n, rng), 1800.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = (95.0 if critical else 110.0) * math.exp(-t * 6.0) + 34.0
        phase += 2.0 * math.pi * f / SR
        boom = math.sin(phase) * math.exp(-t * (4.8 if critical else 8.5)) * 0.95
        crumble = ns[i] * math.exp(-t * 10.0) * 0.45
        alarm = 0.0
        if critical:
            pulse = 0.55 if (t < 0.22 or (0.30 < t < 0.58)) else 0.15
            alarm = (math.sin(2.0 * math.pi * NOTES["D4"] * t) + 0.4 * math.sin(2.0 * math.pi * NOTES["F4"] * t)) * pulse * math.exp(-t * 1.9) * 0.42
        out.append(soft_clip(boom + crumble + alarm, 1.3))
    return out


def sfx_order(seed: int, freqs: list[float], dur_step: float = 0.065) -> list[float]:
    _ = seed
    dur = dur_step * len(freqs) + 0.18
    n = int(dur * SR)
    out = [0.0] * n
    for idx, f in enumerate(freqs):
        start = idx * dur_step
        for i in range(n):
            t = i / SR - start
            if t < 0.0:
                continue
            env = math.exp(-t * 16.0) * min(1.0, t / 0.004)
            out[i] += (math.sin(2.0 * math.pi * f * t) + 0.25 * math.sin(2.0 * math.pi * f * 2.0 * t)) * env * 0.5
    return out


def sfx_coin(seed: int, freqs: list[float], step: float = 0.06, tail: float = 0.28) -> list[float]:
    _ = seed
    dur = step * len(freqs) + tail
    n = int(dur * SR)
    out = [0.0] * n
    for idx, f in enumerate(freqs):
        start = idx * step
        for i in range(n):
            t = i / SR - start
            if t < 0.0:
                continue
            env = math.exp(-t * 9.5) * min(1.0, t / 0.003)
            out[i] += (
                math.sin(2.0 * math.pi * f * t)
                + 0.35 * math.sin(2.0 * math.pi * f * 2.0 * t) * math.exp(-t * 14.0)
                + 0.15 * math.sin(2.0 * math.pi * f * 3.0 * t) * math.exp(-t * 18.0)
            ) * env * 0.42
    return out


def sfx_guild_chord(seed: int, notes: list[str], dur: float = 0.58) -> list[float]:
    _ = seed
    n = int(dur * SR)
    out = [0.0] * n
    for idx, nm in enumerate(notes):
        f = NOTES[nm]
        start = idx * 0.055
        for i in range(n):
            t = i / SR - start
            if t < 0.0:
                continue
            env = math.exp(-t * 4.5) * min(1.0, t / 0.012)
            out[i] += (math.sin(2.0 * math.pi * f * t) + 0.28 * math.sin(2.0 * math.pi * f * 2.0 * t)) * env * 0.32
    return out


def sfx_contract_sign(seed: int) -> list[float]:
    rng = random.Random(seed)
    dur = 0.36
    n = int(dur * SR)
    ns = one_pole_hp(one_pole_lp(_noise(n, rng), 3400.0), 800.0)
    out = []
    for i in range(n):
        t = i / SR
        scratch = ns[i] * math.exp(-((t - 0.07) ** 2) / 0.0025) * 0.52
        stamp = math.sin(2.0 * math.pi * 125.0 * t) * math.exp(-max(0.0, t - 0.16) * 26.0) * (1.0 if t >= 0.16 else 0.0) * 0.80
        seal = math.sin(2.0 * math.pi * NOTES["D4"] * t) * math.exp(-max(0.0, t - 0.16) * 14.0) * (1.0 if t >= 0.16 else 0.0) * 0.28
        out.append(soft_clip(scratch + stamp + seal))
    return out


def sfx_ui_click(seed: int) -> list[float]:
    _ = seed
    dur = 0.075
    n = int(dur * SR)
    return [
        (math.sin(2.0 * math.pi * 760.0 * (i / SR)) + 0.3 * math.sin(2.0 * math.pi * 1520.0 * (i / SR)))
        * math.exp(-(i / SR) * 58.0) * min(1.0, (i / SR) / 0.002)
        for i in range(n)
    ]


def sfx_ui_panel(seed: int, opening: bool) -> list[float]:
    rng = random.Random(seed)
    dur = 0.16
    n = int(dur * SR)
    ns = one_pole_lp(_noise(n, rng), 2600.0)
    f0, f1 = (320.0, 560.0) if opening else (540.0, 290.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = f0 + (f1 - f0) * (t / dur)
        phase += 2.0 * math.pi * f / SR
        tone = math.sin(phase) * math.exp(-t * 18.0) * min(1.0, t / 0.005) * 0.45
        swish = ns[i] * math.exp(-((t - 0.04) ** 2) / 0.0022) * 0.30
        out.append(soft_clip(tone + swish))
    return out


def sfx_ui_error(seed: int) -> list[float]:
    _ = seed
    dur = 0.24
    n = int(dur * SR)
    out = [0.0] * n
    for start, f in ((0.0, 196.0), (0.10, 155.56)):
        for i in range(n):
            t = i / SR - start
            if t < 0.0 or t > 0.11:
                continue
            env = math.exp(-t * 22.0) * min(1.0, t / 0.004)
            out[i] += (math.sin(2.0 * math.pi * f * t) + 0.35 * math.sin(2.0 * math.pi * f * 2.0 * t)) * env * 0.55
    return out


def generate_all_sfx() -> int:
    files: dict[str, list[float]] = {
        # Combat (11 IDs, 16 files)
        "combat/atk_sword_01.wav": sfx_sword(2001, 1.00),
        "combat/atk_sword_02.wav": sfx_sword(2002, 1.12),
        "combat/atk_spear_01.wav": sfx_spear(2003, 1.00),
        "combat/atk_spear_02.wav": sfx_spear(2004, 1.10),
        "combat/skill_charge.wav": sfx_charge(2005),
        "combat/atk_bow_01.wav": sfx_bow(2006, 1.00),
        "combat/atk_bow_02.wav": sfx_bow(2007, 1.11),
        "combat/atk_dagger_01.wav": sfx_dagger(2008, 1.00),
        "combat/atk_dagger_02.wav": sfx_dagger(2009, 1.15),
        "combat/atk_ballista.wav": sfx_ballista(2010),
        "combat/atk_arcane_01.wav": sfx_arcane(2011, 1.00),
        "combat/atk_arcane_02.wav": sfx_arcane(2012, 1.14),
        "combat/skill_heal.wav": sfx_heal(2013),
        "combat/hit_shield_block.wav": sfx_shield_block(2014),
        "combat/unit_die_ally.wav": sfx_unit_die(2015, True),
        "combat/unit_die_enemy.wav": sfx_unit_die(2016, False),
        # Tactical (9 IDs, 9 files)
        "tactical/ambush_trigger.wav": sfx_ambush(2101),
        "tactical/wave_horn.wav": sfx_wave_horn(2102),
        "tactical/base_hit.wav": sfx_base_hit(2103, False),
        "tactical/base_critical.wav": sfx_base_hit(2104, True),
        "tactical/order_move.wav": sfx_order(2105, [NOTES["D4"], NOTES["F4"]], 0.055),
        "tactical/order_rally.wav": sfx_order(2106, [NOTES["D4"], NOTES["A4"], NOTES["D5"]], 0.065),
        "tactical/order_hold.wav": sfx_order(2107, [NOTES["A3"], NOTES["D4"]], 0.065),
        "tactical/order_return.wav": sfx_order(2108, [NOTES["F4"], NOTES["D4"]], 0.06),
        "tactical/select_unit.wav": sfx_order(2109, [NOTES["A4"]], 0.04),
        # Economy (9 IDs, 9 files)
        "economy/bounty_kill.wav": sfx_coin(2201, [NOTES["A4"], NOTES["D5"], NOTES["F#5"]], 0.055, 0.32),
        "economy/elite_kill.wav": sfx_coin(2202, [NOTES["G4"], NOTES["D5"]], 0.06, 0.28),
        "economy/charter_summon.wav": sfx_guild_chord(2203, ["D4", "A4", "D5"], 0.62),
        "economy/recruit_unit.wav": sfx_order(2204, [NOTES["D4"], NOTES["G4"]], 0.05),
        "economy/guild_contact.wav": sfx_guild_chord(2205, ["D4", "F4", "A4"], 0.50),
        "economy/guild_upgrade.wav": sfx_guild_chord(2206, ["D4", "F#4", "A4"], 0.58),
        "economy/guild_t3_max.wav": sfx_guild_chord(2207, ["D4", "F#4", "A4", "D5", "F#5"], 0.85),
        "economy/rank_promote.wav": sfx_guild_chord(2208, ["D4", "A4", "D5", "F#5"], 0.90),
        "economy/contract_sign.wav": sfx_contract_sign(2209),
        # UI (5 IDs, 5 files)
        "ui/route_switch.wav": sfx_order(2301, [NOTES["E4"], NOTES["A4"]], 0.035),
        "ui/ui_click.wav": sfx_ui_click(2302),
        "ui/ui_panel_open.wav": sfx_ui_panel(2303, True),
        "ui/ui_panel_close.wav": sfx_ui_panel(2304, False),
        "ui/ui_error.wav": sfx_ui_error(2305),
    }
    for rel, samples in files.items():
        write_wav_mono(SFX_DIR / rel, samples)
    return len(files)


def main() -> None:
    check_ffmpeg()
    BGM_DIR.mkdir(parents=True, exist_ok=True)
    SFX_DIR.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="simplegame_audio_") as td:
        tmp = Path(td)
        print("[audio-gen] Synthesizing 7 BGM/stinger tracks...")
        gen_bgm_title_hub(tmp)
        gen_bgm_expedition_prep(tmp)
        gen_battle_layer(tmp, "bgm_battle_calm", bars=8, intensity=0, seed=1003)
        gen_battle_layer(tmp, "bgm_battle_standard", bars=12, intensity=1, seed=1004)
        gen_battle_layer(tmp, "bgm_battle_intense", bars=12, intensity=2, seed=1005)
        gen_stinger_victory(tmp)
        gen_stinger_defeat(tmp)

    print("[audio-gen] Synthesizing 34 SFX IDs (39 WAV files)...")
    sfx_count = generate_all_sfx()

    bgm_files = sorted(BGM_DIR.glob("*.ogg"))
    print(f"[audio-gen] DONE: {len(bgm_files)} BGM OGG + {sfx_count} SFX WAV written.")
    for p in bgm_files:
        print(f"  BGM: {p.name} ({p.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
