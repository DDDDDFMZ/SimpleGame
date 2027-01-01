#!/usr/bin/env python3
"""Generate 4x4 pixel sprite sheets (128x128) for Chapter 2 mist-marsh beasts:
- soul_wolf (backline pouncer)
- mud_troll (heavy swamp regenerator)
- sunken_drowned (mist frost ranged with death burst)
Pure Python stdlib (no Pillow required).
"""

import os
import struct
import zlib

OUT_DIR = os.path.join("assets", "art", "units")
OUTLINE = (18, 16, 26, 255)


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


def draw_soul_wolf(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    bob = (1 if col in (1, 3) else 0) if row in (0, 1) else 0
    lunge = 3 if (row == 2 and col in (1, 2)) else 0
    fade = 100 if (row == 3 and col == 3) else (175 if (row == 3 and col == 2) else 255)
    fur = (54, 72, 86, fade)
    fur_hi = (98, 134, 152, fade)
    mane = (42, 54, 68, fade)
    eye = (110, 240, 214, fade)
    mist = (130, 232, 224, min(fade, 190))
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 6, 18, 22, 23, fur)
        rect(buf, fw, fh, 18, 17, 25, 21, mane)
        add_outline(buf, fw, fh)
        return buf
    stride = 2 if (row == 1 and col in (1, 3)) else 0
    # Tail wisp
    rect(buf, fw, fh, 3, 13 + bob, 8, 15 + bob, mist)
    # Legs
    rect(buf, fw, fh, 8 - stride, 19, 10 - stride, 25, mane)
    rect(buf, fw, fh, 11 + stride, 19, 13 + stride, 25, fur)
    rect(buf, fw, fh, 16 - stride, 19, 18 - stride, 25, mane)
    rect(buf, fw, fh, 19 + stride, 19, 21 + stride, 25, fur)
    # Sleek body
    rect(buf, fw, fh, 7 + lunge, 13 + bob, 21 + lunge, 19 + bob, fur)
    rect(buf, fw, fh, 9 + lunge, 13 + bob, 19 + lunge, 15 + bob, fur_hi)
    # Head & ears & glowing soul eyes
    rect(buf, fw, fh, 19 + lunge, 9 + bob, 25 + lunge, 15 + bob, mane)
    rect(buf, fw, fh, 24 + lunge, 12 + bob, 28 + lunge, 15 + bob, fur)
    rect(buf, fw, fh, 19 + lunge, 6 + bob, 21 + lunge, 9 + bob, fur_hi)
    rect(buf, fw, fh, 22 + lunge, 7 + bob, 23 + lunge, 9 + bob, fur_hi)
    set_px(buf, fw, fh, 23 + lunge, 11 + bob, eye)
    set_px(buf, fw, fh, 24 + lunge, 11 + bob, eye)
    add_outline(buf, fw, fh)
    return buf


def draw_mud_troll(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    bob = (1 if col in (1, 3) else 0) if row in (0, 1) else 0
    slam = 3 if (row == 2 and col in (1, 2)) else 0
    fade = 110 if (row == 3 and col == 3) else (180 if (row == 3 and col == 2) else 255)
    mud = (72, 64, 52, fade)
    mud_hi = (106, 94, 72, fade)
    moss = (62, 112, 74, fade)
    eye = (226, 178, 72, fade)
    stone = (128, 132, 122, fade)
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 4, 17, 26, 26, mud)
        rect(buf, fw, fh, 8, 16, 18, 20, moss)
        add_outline(buf, fw, fh)
        return buf
    step = 1 if (row == 1 and col in (1, 3)) else 0
    # Heavy legs
    rect(buf, fw, fh, 8 - step, 21, 13 - step, 28, mud)
    rect(buf, fw, fh, 17 + step, 21, 22 + step, 28, mud)
    # Bulky torso + mossy shell
    rect(buf, fw, fh, 6, 9 + bob, 24, 22 + bob, mud)
    rect(buf, fw, fh, 8, 8 + bob, 22, 13 + bob, moss)
    rect(buf, fw, fh, 10, 10 + bob, 19, 12 + bob, mud_hi)
    # Shoulder boulders
    rect(buf, fw, fh, 4, 10 + bob, 8, 16 + bob, stone)
    rect(buf, fw, fh, 22, 10 + bob, 26, 16 + bob, stone)
    # Club arm
    rect(buf, fw, fh, 22 + slam, 14 + bob, 28 + slam, 21 + bob, mud_hi)
    rect(buf, fw, fh, 25 + slam, 11 + bob, 29 + slam, 19 + bob, stone)
    # Low brow head
    rect(buf, fw, fh, 11, 5 + bob, 19, 11 + bob, mud)
    rect(buf, fw, fh, 12, 5 + bob, 18, 7 + bob, moss)
    set_px(buf, fw, fh, 13, 9 + bob, eye)
    set_px(buf, fw, fh, 17, 9 + bob, eye)
    add_outline(buf, fw, fh)
    return buf


def draw_sunken_drowned(fw: int, fh: int, row: int, col: int) -> bytearray:
    buf = bytearray(fw * fh * 4)
    bob = (1 if col in (1, 3) else 0) if row in (0, 1) else 0
    cast = 2 if (row == 2 and col in (1, 2)) else 0
    fade = 95 if (row == 3 and col == 3) else (165 if (row == 3 and col == 2) else 255)
    robe = (36, 74, 86, fade)
    robe_hi = (68, 128, 142, fade)
    skin = (142, 186, 182, fade)
    glow = (128, 242, 236, fade)
    kelp = (46, 94, 72, fade)
    if row == 3 and col >= 2:
        rect(buf, fw, fh, 6, 19, 24, 25, robe)
        rect(buf, fw, fh, 10, 17, 20, 21, glow)
        add_outline(buf, fw, fh)
        return buf
    # Floating tattered hem
    rect(buf, fw, fh, 10, 20 + bob, 20, 26 + bob, robe)
    rect(buf, fw, fh, 9, 24 + bob, 12, 27 + bob, kelp)
    rect(buf, fw, fh, 18, 24 + bob, 21, 27 + bob, kelp)
    # Torso
    rect(buf, fw, fh, 10, 11 + bob, 20, 20 + bob, robe)
    rect(buf, fw, fh, 12, 12 + bob, 17, 17 + bob, robe_hi)
    # Hooded drowned head
    rect(buf, fw, fh, 11, 5 + bob, 19, 11 + bob, robe)
    rect(buf, fw, fh, 13, 7 + bob, 18, 10 + bob, skin)
    set_px(buf, fw, fh, 16, 8 + bob, glow)
    set_px(buf, fw, fh, 14, 8 + bob, glow)
    # Spectral lantern orb
    rect(buf, fw, fh, 21 + cast, 11 + bob, 24 + cast, 19 + bob, kelp)
    rect(buf, fw, fh, 21 + cast, 9 + bob, 25 + cast, 13 + bob, glow)
    add_outline(buf, fw, fh)
    return buf


def build_sheet(name: str, drawer) -> None:
    fw, fh = 32, 32
    sheet = bytearray((fw * 4) * (fh * 4) * 4)
    for row in range(4):
        for col in range(4):
            frame = drawer(fw, fh, row, col)
            for y in range(fh):
                dst_off = ((row * fh + y) * (fw * 4) + col * fw) * 4
                src_off = y * fw * 4
                sheet[dst_off : dst_off + fw * 4] = frame[src_off : src_off + fw * 4]
    out_path = os.path.join(OUT_DIR, f"{name}.png")
    write_png(out_path, fw * 4, fh * 4, sheet)
    print(f"WROTE {out_path} (128x128)")


def main() -> None:
    build_sheet("soul_wolf", draw_soul_wolf)
    build_sheet("mud_troll", draw_mud_troll)
    build_sheet("sunken_drowned", draw_sunken_drowned)


if __name__ == "__main__":
    main()
