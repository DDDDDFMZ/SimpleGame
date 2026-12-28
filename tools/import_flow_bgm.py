#!/usr/bin/env python3
"""Import a Google Flow Music (Lyria 4) track into SimpleGame.

Normalizes loudness to -14 LUFS via ffmpeg, optionally trims and applies a
seamless circular equal-power crossfade for loop tracks, encodes 44.1 kHz
stereo OGG Vorbis directly to assets/audio/bgm/<id>.ogg, and marks
"source": "google_flow" in data/audio.json.

Example:
  python tools/import_flow_bgm.py --id bgm_battle_standard --input raw_flow.wav --trim-start 0 --duration 64 --crossfade 2.0
"""

from __future__ import annotations

import argparse
import json
import math
import subprocess
import sys
import tempfile
import wave
import struct
from pathlib import Path

SR = 44100
ROOT = Path(__file__).resolve().parent.parent
BGM_DIR = ROOT / "assets" / "audio" / "bgm"
MANIFEST_PATH = ROOT / "data" / "audio.json"


def _run(cmd: list[str]) -> None:
    subprocess.run(cmd, check=True)


def _decode_to_wav(src: Path, dst: Path, trim_start: float, duration: float | None) -> None:
    cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error"]
    if trim_start > 0.0:
        cmd += ["-ss", f"{trim_start:.3f}"]
    cmd += ["-i", str(src)]
    if duration is not None and duration > 0.0:
        cmd += ["-t", f"{duration:.3f}"]
    cmd += ["-ar", str(SR), "-ac", "2", "-c:a", "pcm_s16le", str(dst)]
    _run(cmd)


def _apply_circular_crossfade(src_wav: Path, dst_wav: Path, crossfade_s: float) -> None:
    with wave.open(str(src_wav), "rb") as wf:
        n_ch = wf.getnchannels()
        sw = wf.getsampwidth()
        sr = wf.getframerate()
        n_frames = wf.getnframes()
        raw = wf.readframes(n_frames)
    if n_ch != 2 or sw != 2 or sr != SR:
        raise RuntimeError(f"Expected 44.1kHz stereo s16le WAV, got {sr}Hz ch={n_ch} sw={sw}")
    xfade_n = int(crossfade_s * sr)
    if xfade_n <= 0 or xfade_n * 2 >= n_frames:
        dst_wav.write_bytes(src_wav.read_bytes())
        return
    samples = list(struct.unpack(f"<{n_frames * 2}h", raw))
    loop_n = n_frames - xfade_n
    out = samples[: loop_n * 2]
    for i in range(xfade_n):
        theta = (i / max(1, xfade_n)) * (math.pi * 0.5)
        w_head = math.sin(theta)
        w_tail = math.cos(theta)
        h_idx = i * 2
        t_idx = (loop_n + i) * 2
        lv = out[h_idx] * w_head + samples[t_idx] * w_tail
        rv = out[h_idx + 1] * w_head + samples[t_idx + 1] * w_tail
        out[h_idx] = max(-32768, min(32767, int(lv)))
        out[h_idx + 1] = max(-32768, min(32767, int(rv)))
    with wave.open(str(dst_wav), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(struct.pack(f"<{len(out)}h", *out))


def _encode_ogg_loudnorm(src_wav: Path, dst_ogg: Path) -> None:
    dst_ogg.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", str(src_wav),
        "-af", "loudnorm=I=-14:TP=-1.5:LRA=11",
        "-ar", str(SR),
        "-ac", "2",
        "-c:a", "libvorbis",
        "-q:a", "5",
        str(dst_ogg),
    ]
    _run(cmd)


def _update_manifest(bgm_id: str) -> None:
    if not MANIFEST_PATH.exists():
        raise FileNotFoundError(f"Manifest not found: {MANIFEST_PATH}")
    data = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    bgm = data.setdefault("bgm", {})
    if bgm_id not in bgm:
        raise KeyError(f"Unknown BGM id '{bgm_id}'. Known IDs: {sorted(bgm.keys())}")
    bgm[bgm_id]["source"] = "google_flow"
    bgm[bgm_id]["path"] = f"res://assets/audio/bgm/{bgm_id}.ogg"
    MANIFEST_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Import Google Flow Music (Lyria 4) track into SimpleGame.")
    parser.add_argument("--id", required=True, help="BGM ID in data/audio.json (e.g. bgm_battle_standard)")
    parser.add_argument("--input", required=True, type=Path, help="Path to exported WAV/MP3/OGG from Google Flow")
    parser.add_argument("--trim-start", type=float, default=0.0, help="Trim start offset in seconds")
    parser.add_argument("--duration", type=float, default=None, help="Optional trim duration in seconds")
    parser.add_argument("--crossfade", type=float, default=0.0, help="Optional seamless loop crossfade seconds (0 for stingers)")
    args = parser.parse_args()

    src = args.input.resolve()
    if not src.exists():
        print(f"[import-flow] ERROR: Input file not found: {src}", file=sys.stderr)
        sys.exit(1)

    dst_ogg = BGM_DIR / f"{args.id}.ogg"
    with tempfile.TemporaryDirectory(prefix="flow_import_") as td:
        tmp = Path(td)
        decoded = tmp / "decoded.wav"
        processed = tmp / "processed.wav"
        _decode_to_wav(src, decoded, args.trim_start, args.duration)
        if args.crossfade > 0.0:
            _apply_circular_crossfade(decoded, processed, args.crossfade)
        else:
            processed = decoded
        _encode_ogg_loudnorm(processed, dst_ogg)

    _update_manifest(args.id)
    print(f"[import-flow] Imported {args.id} -> {dst_ogg} ({dst_ogg.stat().st_size} bytes), source=google_flow")


if __name__ == "__main__":
    main()
