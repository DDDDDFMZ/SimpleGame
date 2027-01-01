#!/usr/bin/env python3
"""Generate seamless looping ambience bed amb_sunken_tide.ogg
(deep drowned tide wash + slow muffled ritual low drum pulse)
using pure Python stdlib + local ffmpeg.
"""

import math
import os
import random
import struct
import subprocess
import wave

SAMPLE_RATE = 44100
DURATION_S = 16.0
OUT_DIR = os.path.join("assets", "audio", "ambience")
TMP_WAV = os.path.join(OUT_DIR, "_tmp_sunken_tide.wav")
OUT_OGG = os.path.join(OUT_DIR, "amb_sunken_tide.ogg")


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    rng = random.Random(202704)
    n = int(SAMPLE_RATE * DURATION_S)
    # Generate periodic pink-ish water noise and wrap via crossfade
    raw_noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    lp = 0.0
    lp2 = 0.0
    buf = [0.0] * n
    drum_period = 4.0  # slow heartbeat every 4s (exact divisor of 16s loop)
    for i in range(n):
        t = i / SAMPLE_RATE
        # Two-pole lowpass noise for deep cave water wash
        lp = lp * 0.96 + raw_noise[i] * 0.04
        lp2 = lp2 * 0.92 + lp * 0.08
        swell = 0.55 + 0.45 * math.sin(2.0 * math.pi * t / 8.0)
        water = lp2 * 1.9 * swell
        # Soft resonant abyssal drone
        drone = 0.06 * math.sin(2.0 * math.pi * 55.0 * t) + 0.03 * math.sin(2.0 * math.pi * 82.5 * t)
        # Slow muffled sunken drum motif (two hits per 4s cycle)
        phase = t % drum_period
        drum = 0.0
        for hit_t, freq, amp in ((0.2, 62.0, 0.24), (0.85, 52.0, 0.14)):
            dt = phase - hit_t
            if 0.0 <= dt < 0.9:
                env = math.exp(-dt * 5.2) * (1.0 - math.exp(-dt * 90.0))
                pitch = freq * (1.0 + 0.35 * math.exp(-dt * 18.0))
                drum += amp * env * math.sin(2.0 * math.pi * pitch * dt)
        buf[i] = max(-0.92, min(0.92, water + drone + drum))

    # Seamless 1.5s boundary crossfade
    xfade = int(SAMPLE_RATE * 1.5)
    for i in range(xfade):
        a = i / xfade
        head = buf[i]
        tail = buf[n - xfade + i]
        buf[i] = head * a + tail * (1.0 - a)
    loop_len = n - xfade

    with wave.open(TMP_WAV, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for i in range(loop_len):
            frames.extend(struct.pack("<h", int(buf[i] * 32767.0)))
        wf.writeframes(bytes(frames))

    cmd = [
        "ffmpeg", "-y", "-i", TMP_WAV,
        "-c:a", "libvorbis", "-q:a", "4", "-ar", str(SAMPLE_RATE),
        OUT_OGG,
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if os.path.exists(TMP_WAV):
        os.remove(TMP_WAV)
    if res.returncode != 0:
        raise RuntimeError(f"ffmpeg failed: {res.stderr}")
    print(f"WROTE {OUT_OGG}")


if __name__ == "__main__":
    main()
