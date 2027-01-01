#!/usr/bin/env python3
"""Generate 3 distinct Chapter 2 maps (80x45, cell=20, 1600x900) featuring:
- Guaranteed non-tidal main road/bridge connectivity (never deadlocks at high tide)
- tidal_shoal ('t') flank shortcuts and estuary flats
- regions.econ_node strongpoints (star_lighthouse, salt_warehouse, tide_caravan, soul_furnace)
"""

import json
import os

W, H, CELL = 80, 45, 20
OUT_DIR = os.path.join("data", "maps")


def blank_grid(ch: str = ",") -> list[list[str]]:
    return [[ch for _ in range(W)] for _ in range(H)]


def fill_rect(g: list[list[str]], x0: int, y0: int, x1: int, y1: int, ch: str) -> None:
    for y in range(max(0, y0), min(H, y1 + 1)):
        for x in range(max(0, x0), min(W, x1 + 1)):
            g[y][x] = ch


def rows_of(g: list[list[str]]) -> list[str]:
    return ["".join(r) for r in g]


def write_map(filename: str, payload: dict) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent="\t")
    print(f"WROTE {path}")


def build_star_shoal() -> None:
    g = blank_grid(",")
    # Frame forest borders
    fill_rect(g, 0, 0, W - 1, 2, "#")
    fill_rect(g, 0, H - 3, W - 1, H - 1, "#")
    # Coastal river split with two safe stone bridges + wide tidal shoal central basin
    fill_rect(g, 37, 3, 41, H - 4, "~")
    fill_rect(g, 37, 13, 41, 16, "b")  # north permanent bridge
    fill_rect(g, 37, 29, 41, 32, "b")  # south permanent bridge
    # Tidal shoal shortcut between bridges + side flats
    fill_rect(g, 34, 18, 44, 27, "t")
    fill_rect(g, 22, 16, 27, 28, "t")
    fill_rect(g, 52, 17, 57, 27, "t")
    # Main roads connecting bases through bridges
    fill_rect(g, 4, 21, 16, 24, ".")
    fill_rect(g, 14, 13, 17, 32, ".")
    fill_rect(g, 14, 13, 66, 16, ".")
    fill_rect(g, 14, 29, 66, 32, ".")
    fill_rect(g, 63, 13, 66, 32, ".")
    fill_rect(g, 63, 21, 75, 24, ".")
    # High ground & ambush reeds flanking strongpoints
    fill_rect(g, 26, 7, 32, 11, "h")
    fill_rect(g, 47, 34, 53, 38, "h")
    fill_rect(g, 28, 34, 34, 37, "g")
    fill_rect(g, 46, 7, 53, 10, "g")
    fill_rect(g, 18, 22, 21, 26, "s")
    fill_rect(g, 58, 19, 61, 25, "s")
    # Clear bases
    fill_rect(g, 5, 19, 10, 26, ".")
    fill_rect(g, 69, 19, 74, 26, ".")

    write_map("ch2_star_shoal.json", {
        "version": 3,
        "id": "ch2_star_shoal",
        "name": "Starlight Shoal",
        "name_cn": "潮汐星灯浅滩",
        "atmosphere": "sunken_tide",
        "world": {"width": float(W * CELL), "height": float(H * CELL), "cell": float(CELL)},
        "terrain": {"rows": rows_of(g)},
        "bases": [
            {"id": "p_base", "team": 0, "pos": [140.0, 450.0], "radius": 32.0, "name": "Player Camp", "name_cn": "前哨灯营"},
            {"id": "e_base", "team": 1, "pos": [1460.0, 450.0], "radius": 32.0, "name": "Enemy Camp", "name_cn": "雾渊兽巢"},
        ],
        "spawns": [
            {"id": "north", "team": 0, "base": "p_base", "pos": [240.0, 290.0], "rally": [420.0, 290.0], "name": "North", "name_cn": "北渡"},
            {"id": "south", "team": 0, "base": "p_base", "pos": [240.0, 610.0], "rally": [420.0, 610.0], "name": "South", "name_cn": "南渡"},
            {"id": "enemy_north", "team": 1, "base": "e_base", "pos": [1320.0, 290.0], "rally": [1140.0, 290.0], "name": "Enemy North", "name_cn": "雾北道"},
            {"id": "enemy_south", "team": 1, "base": "e_base", "pos": [1320.0, 610.0], "rally": [1140.0, 610.0], "name": "Enemy South", "name_cn": "雾南道"},
        ],
        "props": [
            {"id": "shoal_stake_1", "type": "stake", "pos": [700.0, 340.0], "radius": 8.0, "blocking": False},
            {"id": "shoal_crate_1", "type": "crate", "pos": [590.0, 610.0], "radius": 10.0, "blocking": False},
        ],
        "regions": [
            {
                "id": "north_lighthouse",
                "type": "econ_node",
                "kind": "star_lighthouse",
                "name_cn": "北渡校潮星灯",
                "x": 580.0,
                "y": 280.0,
                "radius": 68.0,
                "owner": "neutral",
                "capture_time": 3.5,
                "income_per_sec": 1.4,
                "reveal_radius": 180.0,
                "story_cue_capture": "星灯复燃！北渡沉雾退散，引灯津贴开始入账。",
                "story_cue_lost": "星灯熄灭！沉雾反扑，北渡津贴中断！",
            },
            {
                "id": "south_salt_store",
                "type": "econ_node",
                "kind": "salt_warehouse",
                "name_cn": "浅滩防雾盐仓",
                "x": 620.0,
                "y": 610.0,
                "radius": 68.0,
                "owner": "neutral",
                "capture_time": 3.5,
                "payout_gold": 45.0,
                "payout_interval": 22.0,
                "cost_discount": 0.05,
                "story_cue_capture": "夺下防雾盐仓！全军征募折减 5%，每 22 秒结算盐税。",
                "story_cue_lost": "盐仓失守！盐路补给线被截断！",
            },
        ],
    })


def build_salt_ferry() -> None:
    g = blank_grid(",")
    fill_rect(g, 0, 0, W - 1, 2, "#")
    fill_rect(g, 0, H - 3, W - 1, H - 1, "#")
    # Winding underground river crossing with 3 permanent bridges + tidal shoal mid-channel
    fill_rect(g, 28, 3, 31, 21, "~")
    fill_rect(g, 46, 23, 49, H - 4, "~")
    fill_rect(g, 28, 12, 31, 15, "b")
    fill_rect(g, 46, 31, 49, 34, "b")
    fill_rect(g, 33, 19, 44, 25, "t")
    # Roads linking player camp, caravan ferry dock, and enemy side
    fill_rect(g, 4, 21, 75, 24, ".")
    fill_rect(g, 14, 12, 66, 15, ".")
    fill_rect(g, 14, 31, 66, 34, ".")
    fill_rect(g, 14, 12, 17, 34, ".")
    fill_rect(g, 63, 12, 66, 34, ".")
    fill_rect(g, 37, 9, 43, 11, "h")
    fill_rect(g, 20, 26, 25, 30, "s")
    fill_rect(g, 54, 16, 60, 20, "s")
    fill_rect(g, 52, 26, 59, 30, "g")
    fill_rect(g, 19, 16, 25, 20, "g")
    fill_rect(g, 5, 19, 10, 26, ".")
    fill_rect(g, 69, 19, 74, 26, ".")

    write_map("ch2_salt_ferry.json", {
        "version": 3,
        "id": "ch2_salt_ferry",
        "name": "Salt Ferry Crossing",
        "name_cn": "暗河盐渡",
        "atmosphere": "sunken_tide",
        "world": {"width": float(W * CELL), "height": float(H * CELL), "cell": float(CELL)},
        "terrain": {"rows": rows_of(g)},
        "bases": [
            {"id": "p_base", "team": 0, "pos": [140.0, 450.0], "radius": 32.0, "name": "Player Camp", "name_cn": "盐港护营"},
            {"id": "e_base", "team": 1, "pos": [1460.0, 450.0], "radius": 32.0, "name": "Enemy Camp", "name_cn": "溺渊暗坞"},
        ],
        "spawns": [
            {"id": "north", "team": 0, "base": "p_base", "pos": [240.0, 270.0], "rally": [400.0, 270.0], "name": "North", "name_cn": "北栈"},
            {"id": "mid", "team": 0, "base": "p_base", "pos": [240.0, 450.0], "rally": [420.0, 450.0], "name": "Mid", "name_cn": "中渡"},
            {"id": "south", "team": 0, "base": "p_base", "pos": [240.0, 650.0], "rally": [400.0, 650.0], "name": "South", "name_cn": "南闸"},
            {"id": "enemy_north", "team": 1, "base": "e_base", "pos": [1320.0, 270.0], "rally": [1120.0, 270.0], "name": "Enemy North", "name_cn": "暗北"},
            {"id": "enemy_mid", "team": 1, "base": "e_base", "pos": [1320.0, 450.0], "rally": [1120.0, 450.0], "name": "Enemy Mid", "name_cn": "暗中"},
            {"id": "enemy_south", "team": 1, "base": "e_base", "pos": [1320.0, 650.0], "rally": [1120.0, 650.0], "name": "Enemy South", "name_cn": "暗南"},
        ],
        "props": [
            {"id": "ferry_crate_1", "type": "crate", "pos": [760.0, 430.0], "radius": 10.0, "blocking": False},
            {"id": "ferry_wagon_1", "type": "wagon", "pos": [480.0, 650.0], "radius": 12.0, "blocking": False},
        ],
        "regions": [
            {
                "id": "mid_ferry_caravan",
                "type": "econ_node",
                "kind": "tide_caravan",
                "name_cn": "暗河押盐渡船",
                "x": 960.0,
                "y": 450.0,
                "radius": 64.0,
                "owner": "neutral",
                "payout_gold": 80.0,
                "payout_interval": 38.0,
                "reward_fame": 1,
                "waypoints": [[660.0, 450.0], [380.0, 450.0], [140.0, 450.0]],
                "story_cue_capture": "暗河盐船平安抵港！入账 +80金 · 功勋 +1。",
                "story_cue_lost": "盐船遭劫！赤旗伏兵从沉雾中现身！",
            },
            {
                "id": "north_star_beacon",
                "type": "econ_node",
                "kind": "star_lighthouse",
                "name_cn": "北栈航标星灯",
                "x": 760.0,
                "y": 270.0,
                "radius": 64.0,
                "owner": "neutral",
                "capture_time": 3.5,
                "income_per_sec": 1.2,
                "reveal_radius": 180.0,
                "story_cue_capture": "北栈星灯点亮，照破暗河雾隐！",
                "story_cue_lost": "北栈星灯熄灭！",
            },
            {
                "id": "south_salt_depot",
                "type": "econ_node",
                "kind": "salt_warehouse",
                "name_cn": "南闸盐税栈",
                "x": 640.0,
                "y": 650.0,
                "radius": 64.0,
                "owner": "neutral",
                "capture_time": 3.5,
                "payout_gold": 45.0,
                "payout_interval": 24.0,
                "cost_discount": 0.05,
                "story_cue_capture": "南闸盐栈接管成功！补给税银定时入库。",
                "story_cue_lost": "南闸盐栈失守！",
            },
        ],
    })


def build_drowned_furnace() -> None:
    g = blank_grid(",")
    fill_rect(g, 0, 0, W - 1, 2, "r")
    fill_rect(g, 0, H - 3, W - 1, H - 1, "r")
    # Ruined sunken basin with central island road + flooded flank channels
    fill_rect(g, 33, 3, 36, 15, "~")
    fill_rect(g, 33, 29, 36, H - 4, "~")
    fill_rect(g, 33, 9, 36, 11, "b")
    fill_rect(g, 33, 33, 36, 35, "b")
    fill_rect(g, 24, 16, 32, 28, "t")
    fill_rect(g, 48, 16, 56, 28, "t")
    # Permanent stone causeways
    fill_rect(g, 4, 21, 75, 24, ".")
    fill_rect(g, 14, 9, 66, 12, ".")
    fill_rect(g, 14, 32, 66, 35, ".")
    fill_rect(g, 14, 9, 17, 35, ".")
    fill_rect(g, 63, 9, 66, 35, ".")
    # High ground terrace around furnace ruins
    fill_rect(g, 40, 17, 46, 27, "h")
    fill_rect(g, 52, 6, 58, 8, "h")
    fill_rect(g, 18, 28, 23, 31, "s")
    fill_rect(g, 56, 28, 61, 31, "s")
    fill_rect(g, 22, 13, 28, 15, "g")
    fill_rect(g, 50, 13, 56, 15, "g")
    fill_rect(g, 5, 19, 10, 26, ".")
    fill_rect(g, 69, 19, 74, 26, ".")

    write_map("ch2_drowned_furnace.json", {
        "version": 3,
        "id": "ch2_drowned_furnace",
        "name": "Drowned Soul Furnace",
        "name_cn": "沉都魂炉遗址",
        "atmosphere": "altar_storm",
        "world": {"width": float(W * CELL), "height": float(H * CELL), "cell": float(CELL)},
        "terrain": {"rows": rows_of(g)},
        "bases": [
            {"id": "p_base", "team": 0, "pos": [140.0, 450.0], "radius": 32.0, "name": "Player Camp", "name_cn": "断潮营垒"},
            {"id": "e_base", "team": 1, "pos": [1460.0, 450.0], "radius": 32.0, "name": "Enemy Camp", "name_cn": "白冠沉坛"},
        ],
        "spawns": [
            {"id": "north", "team": 0, "base": "p_base", "pos": [240.0, 210.0], "rally": [420.0, 210.0], "name": "North", "name_cn": "北堤"},
            {"id": "mid", "team": 0, "base": "p_base", "pos": [240.0, 450.0], "rally": [420.0, 450.0], "name": "Mid", "name_cn": "中道"},
            {"id": "south", "team": 0, "base": "p_base", "pos": [240.0, 670.0], "rally": [420.0, 670.0], "name": "South", "name_cn": "南堤"},
            {"id": "enemy_north", "team": 1, "base": "e_base", "pos": [1320.0, 210.0], "rally": [1100.0, 210.0], "name": "Enemy North", "name_cn": "沉北"},
            {"id": "enemy_mid", "team": 1, "base": "e_base", "pos": [1320.0, 450.0], "rally": [1100.0, 450.0], "name": "Enemy Mid", "name_cn": "沉中"},
            {"id": "enemy_south", "team": 1, "base": "e_base", "pos": [1320.0, 670.0], "rally": [1100.0, 670.0], "name": "Enemy South", "name_cn": "沉南"},
        ],
        "props": [
            {"id": "furnace_stake_1", "type": "stake", "pos": [820.0, 360.0], "radius": 8.0, "blocking": False},
            {"id": "furnace_altar_ring", "type": "altar", "pos": [860.0, 450.0], "radius": 18.0, "blocking": False},
        ],
        "regions": [
            {
                "id": "ruin_soul_furnace",
                "type": "econ_node",
                "kind": "soul_furnace",
                "name_cn": "赤旗魂账炉",
                "x": 860.0,
                "y": 450.0,
                "radius": 64.0,
                "owner": "enemy",
                "payout_gold": 90.0,
                "reward_fame": 1,
                "story_cue_capture": "赤旗魂账炉熄灭崩塌！缴获黑账 +90金 · 功勋 +1。",
                "story_cue_lost": "魂炉仍在泵送沉雾！",
            },
            {
                "id": "north_ruin_lighthouse",
                "type": "econ_node",
                "kind": "star_lighthouse",
                "name_cn": "北堤校潮星灯",
                "x": 560.0,
                "y": 210.0,
                "radius": 64.0,
                "owner": "neutral",
                "capture_time": 3.5,
                "income_per_sec": 1.3,
                "reveal_radius": 180.0,
                "story_cue_capture": "北堤星灯复燃！驱散魂炉外围黑雾。",
                "story_cue_lost": "北堤星灯失守！",
            },
            {
                "id": "south_ruin_caravan",
                "type": "econ_node",
                "kind": "tide_caravan",
                "name_cn": "南堤急救渡船",
                "x": 880.0,
                "y": 670.0,
                "radius": 60.0,
                "owner": "neutral",
                "payout_gold": 80.0,
                "payout_interval": 40.0,
                "reward_fame": 1,
                "waypoints": [[600.0, 670.0], [320.0, 670.0], [140.0, 450.0]],
                "story_cue_capture": "急救渡船靠岸！入账 +80金 · 功勋 +1。",
                "story_cue_lost": "急救渡船遭伏击！",
            },
        ],
    })


if __name__ == "__main__":
    build_star_shoal()
    build_salt_ferry()
    build_drowned_furnace()
