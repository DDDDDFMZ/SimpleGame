#!/usr/bin/env python3
"""Generate 8 core 64x64 pixel-art portraits for SimpleGame (Iteration 1C).

Attempts gemini-api image generation first (raw saved to tools/art_raw/portraits/,
gitignored), downscales with nearest-neighbor pixelization + dark-iron 2px frame to
assets/art/portraits/<id>.png. Automatically falls back to handcrafted crisp
pixel-art bust rendering if any API call fails or Pillow is unavailable.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = ROOT / "tools" / "art_raw" / "portraits"
OUT_DIR = ROOT / "assets" / "art" / "portraits"

PORTRAITS = [
    ("kyle", "Dark fantasy medieval mercenary captain man in his early 30s, short tousled dark hair, subtle scar on cheek, weathered slate cloak and iron gorget, warm dusk rim light, stoic expression, pixel art bust portrait centered, solid dark slate background #181522, no text, no watermark"),
    ("cohen", "Older rugged tavern keeper and retired veteran man with grey beard, brass eye patch, dark brown leather vest over linen shirt, warm amber hearth glow from below, gruff kind expression, dark fantasy pixel art bust portrait centered, solid dark background #1A1412, no text"),
    ("iron_rep", "Broad-shouldered blacksmith guild master man with braided iron-grey beard, heavy dark steel pauldrons, soot smudge, amber forge glow, stern reliable expression, dark fantasy pixel art bust portrait centered, solid dark background #1B1820, no text"),
    ("verdant_rep", "Sharp-eyed female forest ranger captain, dark green hooded cloak over leather armor, silver leaf clasp, cool misty moonlight, calm alert expression, dark fantasy pixel art bust portrait centered, solid dark background #121D1A, no text"),
    ("arcane_rep", "Composed scholarly astrolabe mage wearing deep indigo mantle with silver star rings, pale teal lantern glow, faint tired eyes, dark fantasy pixel art bust portrait centered, solid dark background #141626, no text"),
    ("aldrich", "Severe royal crown magistrate nobleman in dark navy wool coat with gold collar trim, crisp goatee, silver crown sigil pin, cold candlelight, authoritative expression, dark fantasy pixel art bust portrait centered, solid dark background #141824, no text"),
    ("helena", "Shrewd harbor merchant guild lady in deep teal velvet coat with brass filigree buttons, gold hoop earrings, braided chestnut hair, warm sea-lantern glow, confident faint smile, dark fantasy pixel art bust portrait centered, solid dark background #131F22, no text"),
    ("red_captain", "Menacing Red Banner tax captain mercenary wearing dented steel half-helm, crimson tattered scarf over dark chainmail, shadowy eyes glowing faintly from cold mist, grim smirk, dark fantasy pixel art bust portrait centered, solid dark background #221315, no text"),
]

# Crisp handcrafted 64x64 fallback palette definitions (if PIL/gemini-api unavailable)
FALLBACK_STYLE = {
    "kyle": {"bg": (24, 21, 34), "cloak": (62, 68, 86), "hair": (46, 36, 32), "skin": (214, 174, 144), "accent": (122, 182, 235), "metal": (150, 158, 170), "beard": False, "helm": False, "hood": False},
    "cohen": {"bg": (26, 20, 18), "cloak": (108, 72, 44), "hair": (140, 134, 128), "skin": (206, 160, 128), "accent": (224, 152, 68), "metal": (196, 162, 86), "beard": True, "helm": False, "hood": False},
    "iron_rep": {"bg": (27, 24, 32), "cloak": (78, 74, 82), "hair": (118, 114, 112), "skin": (202, 154, 122), "accent": (217, 164, 65), "metal": (166, 170, 180), "beard": True, "helm": False, "hood": False},
    "verdant_rep": {"bg": (18, 29, 26), "cloak": (48, 92, 68), "hair": (58, 42, 30), "skin": (222, 186, 160), "accent": (130, 220, 150), "metal": (160, 186, 170), "beard": False, "helm": False, "hood": True},
    "arcane_rep": {"bg": (20, 22, 38), "cloak": (48, 56, 108), "hair": (200, 204, 218), "skin": (224, 198, 178), "accent": (156, 227, 212), "metal": (192, 198, 224), "beard": False, "helm": False, "hood": True},
    "aldrich": {"bg": (20, 24, 36), "cloak": (42, 54, 92), "hair": (54, 48, 46), "skin": (218, 184, 156), "accent": (245, 212, 107), "metal": (218, 182, 92), "beard": True, "helm": False, "hood": False},
    "helena": {"bg": (19, 31, 34), "cloak": (36, 94, 102), "hair": (112, 62, 38), "skin": (226, 190, 164), "accent": (235, 190, 96), "metal": (210, 176, 92), "beard": False, "helm": False, "hood": False},
    "red_captain": {"bg": (34, 19, 21), "cloak": (148, 44, 44), "hair": (40, 32, 32), "skin": (192, 150, 126), "accent": (232, 111, 100), "metal": (122, 126, 134), "beard": False, "helm": True, "hood": False},
}


def frame_and_save_pil(raw_path: Path, out_path: Path) -> None:
    from PIL import Image
    img = Image.open(raw_path).convert("RGBA")
    w, h = img.size
    side = min(w, h)
    left = (w - side) // 2
    top = int((h - side) * 0.25)
    top = max(0, min(h - side, top))
    crop = img.crop((left, top, left + side, top + side))
    # Crisp 2-stage pixelization: 48x48 -> 64x64? Better 64x64 inner with 2px frame => 60x60 art!
    small = crop.resize((60, 60), Image.Resampling.BILINEAR)
    # Quantize slightly to crisp pixel-art palette feel
    quant = small.convert("P", palette=Image.Palette.ADAPTIVE, colors=28).convert("RGBA")
    canvas = Image.new("RGBA", (64, 64), (20, 16, 28, 255))
    canvas.paste(quant, (2, 2))
    # 2px beveled dark-iron + bronze inner rim
    px = canvas.load()
    outer = (20, 16, 28, 255)
    gold = (168, 132, 72, 255)
    hi = (224, 186, 112, 255)
    for x in range(64):
        px[x, 0] = outer
        px[x, 63] = outer
        if 1 <= x <= 62:
            px[x, 1] = hi if x < 32 else gold
            px[x, 62] = (92, 72, 46, 255)
    for y in range(64):
        px[0, y] = outer
        px[63, y] = outer
        if 1 <= y <= 62:
            px[1, y] = hi if y < 32 else gold
            px[62, y] = (92, 72, 46, 255)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def make_fallback_png(pid: str, out_path: Path) -> None:
    import struct, zlib
    st = FALLBACK_STYLE[pid]
    w, h = 64, 64
    buf = [[st["bg"] for _ in range(w)] for _ in range(h)]

    def rect(x0, y0, x1, y1, col):
        for y in range(max(0, y0), min(h, y1)):
            for x in range(max(0, x0), min(w, x1)):
                buf[y][x] = col

    def oval(cx, cy, rx, ry, col):
        for y in range(max(0, int(cy - ry)), min(h, int(cy + ry + 1))):
            for x in range(max(0, int(cx - rx)), min(w, int(cx + rx + 1))):
                dx = (x - cx) / max(0.1, rx)
                dy = (y - cy) / max(0.1, ry)
                if dx * dx + dy * dy <= 1.0:
                    buf[y][x] = col

    # Subtle vertical vignette
    br, bg, bb = st["bg"]
    for y in range(h):
        k = 0.72 + 0.45 * (y / h)
        c = (min(255, int(br * k)), min(255, int(bg * k)), min(255, int(bb * k)))
        for x in range(w):
            buf[y][x] = c

    # Shoulders & cloak
    oval(32, 58, 22, 16, st["cloak"])
    rect(16, 46, 48, 62, st["cloak"])
    # Accent scarf / collar
    rect(22, 42, 42, 48, st["accent"])
    rect(29, 44, 35, 51, st["metal"])
    # Neck
    sk = st["skin"]
    sk_sh = (max(0, sk[0] - 36), max(0, sk[1] - 32), max(0, sk[2] - 28))
    rect(28, 36, 36, 44, sk_sh)
    # Hood behind head
    if st["hood"]:
        oval(32, 26, 17, 19, st["cloak"])
    # Face
    oval(32, 27, 11, 13, sk)
    # Hair or helm
    if st["helm"]:
        oval(32, 20, 12, 9, st["metal"])
        rect(20, 18, 44, 24, st["metal"])
        rect(30, 18, 34, 29, (68, 72, 82))
    else:
        oval(32, 18, 12, 8, st["hair"])
        rect(21, 18, 24, 30, st["hair"])
        rect(40, 18, 43, 30, st["hair"])
    # Beard
    if st["beard"]:
        oval(32, 34, 10, 7, st["hair"])
    # Eyes
    rect(26, 26, 29, 28, (24, 20, 28))
    rect(35, 26, 38, 28, (24, 20, 28))
    if pid == "cohen":
        # Eye patch
        rect(24, 25, 31, 29, (34, 28, 24))
        rect(21, 23, 32, 24, (34, 28, 24))
    # Frame
    for x in range(w):
        buf[0][x] = (20, 16, 28)
        buf[63][x] = (20, 16, 28)
        if 1 <= x <= 62:
            buf[1][x] = (212, 176, 104) if x < 32 else (164, 128, 72)
            buf[62][x] = (92, 72, 46)
    for y in range(h):
        buf[y][0] = (20, 16, 28)
        buf[y][63] = (20, 16, 28)
        if 1 <= y <= 62:
            buf[y][1] = (212, 176, 104) if y < 32 else (164, 128, 72)
            buf[y][62] = (92, 72, 46)

    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            r, g, b = buf[y][x]
            raw.extend((r, g, b, 255))

    def chunk(ctype: bytes, data: bytes) -> bytes:
        c = ctype + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(png)


def main() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    has_pil = False
    try:
        from PIL import Image  # noqa: F401
        has_pil = True
    except ImportError:
        pass
    gemini_bin = shutil.which("gemini-api")
    use_ai = ("--fallback-only" not in sys.argv) and has_pil and (gemini_bin is not None)

    for pid, prompt in PORTRAITS:
        out_path = OUT_DIR / f"{pid}.png"
        raw_path = RAW_DIR / f"{pid}.jpg"
        ok = False
        if use_ai:
            if not raw_path.exists():
                print(f"[portraits] Generating {pid} via gemini-api image...")
                res = subprocess.run([
                    gemini_bin, "image", prompt,
                    "--aspect-ratio", "1:1",
                    "--image-size", "1K",
                    "--output-mime-type", "image/jpeg",
                    "--out", str(raw_path),
                ], capture_output=True, text=True)
                if res.returncode != 0:
                    print(f"[portraits] AI failed for {pid}: {res.stderr.strip()}")
            if raw_path.exists() and raw_path.stat().st_size > 1000:
                try:
                    frame_and_save_pil(raw_path, out_path)
                    ok = True
                    print(f"[portraits] OK (AI->64x64) {out_path}")
                except Exception as exc:
                    print(f"[portraits] PIL failed for {pid}: {exc}")
        if not ok:
            make_fallback_png(pid, out_path)
            print(f"[portraits] OK (fallback 64x64) {out_path}")


if __name__ == "__main__":
    main()
