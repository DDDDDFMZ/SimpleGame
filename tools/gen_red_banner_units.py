#!/usr/bin/env python3
"""Generate 4x4 pixel sprite sheets for Track 2C Red-Banner enemies, altar, and boss.
Pure Python stdlib (no Pillow required).
"""

import os
import struct
import zlib

OUT_DIR = os.path.join("assets", "art", "units")
OUTLINE = (20, 16, 28, 255)


def write_png(path: str, w: int, h: int, pixels: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(pixels[y * w * 4 : (y + 1) * w * 4])
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def set_px(buf: bytearray, w: int, h: int, x: int, y: int, rgba: tuple[int, int, int, int]) -> None:
    if 0 <= x < w and 0 <= y < h:
        i = (y * w + x) * 4
        buf[i : i + 4] = bytes(rgba)


def rect(buf: bytearray, w: int, h: int, x0: int, y0: int, x1: int, y1: int, rgba: tuple[int, int, int, int]) -> None:
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            set_px(buf, w, h, x, y, rgba)


def add_outline(buf: bytearray, w: int, h: int) -> None:
    marks = []
    for y in range(h):
        for x in range(w):
            i = (y * w + x) * 4
            if buf[i + 3] == 0:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and buf[(ny * w + nx) * 4 + 3] > 0:
                        marks.append((x, y))
                        break
    for x, y in marks:
        set_px(buf, w, h, x, y, OUTLINE)


def draw_ambusher(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    bob = (1 if col in (1, 3) else 0) if row in (0, 1) else 0
    lunge = 2 if (row == 2 and col in (1, 2)) else 0
    fade = 110 if (row == 3 and col == 3) else (180 if (row == 3 and col == 2) else 255)
    cloak = (118, 36, 44, fade)
    cloak_hi = (168, 56, 62, fade)
    skin = (196, 170, 152, fade)
    blade = (190, 214, 224, fade)
    eye = (240, 210, 110, fade)
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 5, 16, 18, 21, cloak)
        rect(buf, fw, fh, 15, 17, 20, 18, blade)
        add_outline(buf, fw, fh)
        return buf
    # Legs
    step = 1 if (row == 1 and col in (1, 3)) else 0
    rect(buf, fw, fh, 9 - step, 17 + bob, 10 - step, 21, (48, 34, 42, fade))
    rect(buf, fw, fh, 13 + step, 17 + bob, 14 + step, 21, (48, 34, 42, fade))
    # Hooded cloak body
    rect(buf, fw, fh, 8 + lunge, 10 + bob, 15 + lunge, 17 + bob, cloak)
    rect(buf, fw, fh, 9 + lunge, 10 + bob, 13 + lunge, 13 + bob, cloak_hi)
    # Hood & glowing eyes
    rect(buf, fw, fh, 8 + lunge, 5 + bob, 15 + lunge, 10 + bob, cloak)
    rect(buf, fw, fh, 10 + lunge, 7 + bob, 14 + lunge, 9 + bob, skin)
    set_px(buf, fw, fh, 13 + lunge, 8 + bob, eye)
    # Twin daggers
    rect(buf, fw, fh, 16 + lunge, 12 + bob, 20 + lunge, 13 + bob, blade)
    rect(buf, fw, fh, 5 + lunge, 13 + bob, 7 + lunge, 15 + bob, blade)
    add_outline(buf, fw, fh)
    return buf


def draw_thrall(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    bob = (1 if col in (1, 3) else 0)
    pulse = 1 if col in (1, 2) else 0
    body = (62, 68, 72, 255)
    rag = (132, 42, 46, 255)
    glow = (96, 224, 198, 255) if pulse else (60, 172, 160, 255)
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 6, 15, 17, 21, body)
        rect(buf, fw, fh, 8, 13, 15, 19, glow)
        add_outline(buf, fw, fh)
        return buf
    step = 1 if (row == 1 and col in (1, 3)) else 0
    rect(buf, fw, fh, 9 - step, 17, 11 - step, 21, body)
    rect(buf, fw, fh, 13 + step, 17, 15 + step, 21, body)
    # Hunched torso + tattered banner rag
    rect(buf, fw, fh, 8, 10 + bob, 15, 17, rag)
    rect(buf, fw, fh, 7, 11 + bob, 9, 15 + bob, body)
    # Glowing blight canister on back
    rect(buf, fw, fh, 5, 8 + bob, 9, 13 + bob, glow)
    # Head
    rect(buf, fw, fh, 11, 6 + bob, 16, 10 + bob, body)
    set_px(buf, fw, fh, 15, 8 + bob, glow)
    add_outline(buf, fw, fh)
    return buf


def draw_sapper(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    bob = 1 if col in (1, 3) else 0
    swing = 2 if (row == 2 and col in (1, 2)) else 0
    armor = (146, 48, 44, 255)
    iron = (104, 108, 118, 255)
    iron_hi = (166, 172, 182, 255)
    wood = (106, 74, 46, 255)
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 5, 16, 19, 21, armor)
        rect(buf, fw, fh, 12, 14, 19, 18, iron)
        add_outline(buf, fw, fh)
        return buf
    step = 1 if (row == 1 and col in (1, 3)) else 0
    rect(buf, fw, fh, 8 - step, 17, 10 - step, 21, iron)
    rect(buf, fw, fh, 13 + step, 17, 15 + step, 21, iron)
    rect(buf, fw, fh, 7, 9 + bob, 16, 17, armor)
    rect(buf, fw, fh, 6, 9 + bob, 9, 12 + bob, iron_hi)
    rect(buf, fw, fh, 14, 9 + bob, 17, 12 + bob, iron_hi)
    # Helmet
    rect(buf, fw, fh, 9, 4 + bob, 14, 9 + bob, iron)
    rect(buf, fw, fh, 10, 4 + bob, 13, 6 + bob, iron_hi)
    # Heavy warhammer
    rect(buf, fw, fh, 16, 6 + bob + swing, 17, 18 + bob, wood)
    rect(buf, fw, fh, 14, 4 + bob + swing, 21, 9 + bob + swing, iron)
    rect(buf, fw, fh, 19, 4 + bob + swing, 21, 9 + bob + swing, iron_hi)
    add_outline(buf, fw, fh)
    return buf


def draw_altar(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    pulse = col in (1, 2)
    stone = (122, 120, 114, 255)
    stone_hi = (176, 172, 160, 255)
    dark = (42, 46, 52, 255)
    rune = (92, 232, 224, 255) if pulse else (54, 168, 176, 255)
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 6, 20, 25, 27, stone)
        rect(buf, fw, fh, 10, 18, 20, 24, dark)
        add_outline(buf, fw, fh)
        return buf
    # Stepped circular pedestal
    rect(buf, fw, fh, 5, 22, 26, 28, stone)
    rect(buf, fw, fh, 7, 16, 24, 23, stone_hi)
    rect(buf, fw, fh, 9, 12, 22, 19, dark)
    # Cracked obelisk + pulsing cyan sigil
    rect(buf, fw, fh, 12, 5, 19, 16, stone)
    rect(buf, fw, fh, 13, 6, 16, 11, stone_hi)
    rect(buf, fw, fh, 14, 8, 17, 13, rune)
    set_px(buf, fw, fh, 15, 7, rune)
    set_px(buf, fw, fh, 16, 14, rune)
    rect(buf, fw, fh, 9, 20, 22, 21, rune)
    add_outline(buf, fw, fh)
    return buf


def draw_boss(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    hover = -1 if col in (1, 2) else 0
    cast = 1 if (row == 2 and col in (1, 2)) else 0
    robe = (212, 214, 224, 255)
    robe_sh = (128, 136, 156, 255)
    crown = (245, 238, 212, 255)
    crimson = (168, 48, 56, 255)
    core = (98, 228, 232, 255)
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 8, 20, 23, 27, robe_sh)
        rect(buf, fw, fh, 12, 17, 19, 20, crown)
        add_outline(buf, fw, fh)
        return buf
    # Floating spectral mantle
    rect(buf, fw, fh, 9, 12 + hover, 22, 25 + hover, robe_sh)
    rect(buf, fw, fh, 11, 11 + hover, 20, 23 + hover, robe)
    rect(buf, fw, fh, 13, 13 + hover, 18, 22 + hover, crimson)
    # Glowing core chest sigil
    rect(buf, fw, fh, 14, 15 + hover, 17, 18 + hover, core)
    # Head + Pale Crown
    rect(buf, fw, fh, 12, 7 + hover, 19, 12 + hover, (44, 48, 60, 255))
    rect(buf, fw, fh, 14, 9 + hover, 15, 10 + hover, core)
    rect(buf, fw, fh, 17, 9 + hover, 18, 10 + hover, core)
    rect(buf, fw, fh, 11, 3 + hover, 20, 6 + hover, crown)
    set_px(buf, fw, fh, 11, 2 + hover, crown)
    set_px(buf, fw, fh, 15, 1 + hover, crown)
    set_px(buf, fw, fh, 16, 1 + hover, crown)
    set_px(buf, fw, fh, 20, 2 + hover, crown)
    # Floating scepter/aura orb
    rect(buf, fw, fh, 22 + cast, 11 + hover, 25 + cast, 14 + hover, core)
    rect(buf, fw, fh, 6 - cast, 13 + hover, 8 - cast, 16 + hover, robe)
    add_outline(buf, fw, fh)
    return buf


def build_sheet(name: str, fw: int, fh: int, draw_fn) -> None:
    w, h = fw * 4, fh * 4
    sheet = bytearray(w * h * 4)
    for r in range(4):
        for c in range(4):
            frame = draw_fn(fw, fh, r, c)
            for y in range(fh):
                dst_off = ((r * fh + y) * w + c * fw) * 4
                src_off = y * fw * 4
                sheet[dst_off : dst_off + fw * 4] = frame[src_off : src_off + fw * 4]
    write_png(os.path.join(OUT_DIR, f"{name}.png"), w, h, sheet)
    print(f"Generated {name}.png ({w}x{h})")


if __name__ == "__main__":
    build_sheet("red_ambusher", 24, 24, draw_ambusher)
    build_sheet("red_blight_thrall", 24, 24, draw_thrall)
    build_sheet("red_sapper", 24, 24, draw_sapper)
    build_sheet("outer_pact_altar", 32, 32, draw_altar)
    build_sheet("white_crown_echo", 32, 32, draw_boss)
