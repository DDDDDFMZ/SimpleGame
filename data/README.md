# data/ 快速编辑指南

数值唯一来源是 JSON；不再读取 CSV。

## 数值

- `units.json`：对象 key = 单位 id。改 `cost/hp/damage/speed/range/attack_interval` 等；`display_name_cn` 是游戏内中文名；`body_width/body_height` 是碰撞箱/美术预留空间；`station_rank` 是默认站位顺序。
- `units.json` 的 `hidden`（默认 false）不进 8 卡/站位；`enemy_pool`（默认 true）决定无尽敌方候选；`recruitable:false` 不可招募。`company_veteran` 是隐藏老兵；`royal_knight`/`court_mage` 是王冠支援单位，`free_captain`/`dock_bravo` 是自由港支援单位（`charter_faction`/`charter_rank`）。
- `guilds.json`：对象 key = 协会 id；`tiers[]` 含 `cost/cap/rank_gate`。不要写 `tiers[].units`，职业层级由 `units.json` 的 `guild + relation_tier` 推导。M8.1a 费用/cap：铁誓 28/55/100/150 cap 1/3/1/1；绿荫 34/55/110/150 cap 1/1/3/1；星环 50/60/120/160 cap 2/2/1/1。`t3_bonus`/`t3_bonus_text_cn` 是 T3 全军收益。
- `origins.json`：对象 key = 出身 id；`starting_guild`、`free_tier0`、`company_veteran`、`sort_order`、`recommended`。三出身开局协会不重复。
- `factions.json`：对象 key = 势力 id；`ranks[]` 含 `trust/gold/pop/support_slots/text`；自由港另有 `contracts[]`（`id/text/gold/pop/cost_mult`）三选一商约。当前王冠/自由港两派；信任上限 12，每委托+势力只结算一次。
- `balance.json`：扁平键（经济/声望/人情/英雄/无尽/伏击时序/编队/避让）。M8.6 新增 `ambush_*`、`formation_*`、`local_avoid_*`、`stuck_*`；旧 `road_slot_*`/`squad_*` 保留兼容。数组写 `[1, 3, 5]`。
- `terrain.json`：地形字符 → `walkable/nav_cost/speed_mult/damage_mult/concealment/color/pattern`；改地形效果优先改这里。
- 人情：`favor_level_thresholds`（当前 `[2,5,9,14,20]`）+ `favor_level_hp_damage` / `favor_level_cost`；不再按点数线性加成。
- 英雄经验：`hero_xp_base` / `hero_xp_growth` / `hero_max_level` / `hero_xp_first_base` / `hero_xp_per_star` / `hero_xp_per_tier` / `hero_xp_per_new_star`。
- `target_range_mult` 控制索敌窗口（射程×倍率）；`threat_memory` 控制受击支援记忆；`ambush_*` 控制草丛隐蔽/先手；`formation_*` 控制前后排/排宽/等阵。
- `counters.json`：攻型 → 轻/重甲倍率。
- JSON 不支持注释和尾逗号；小数用 `.`；UTF-8。

## 地图/关卡

- `campaign.json` v2：`nodes[]`（`id/path/requires/issuer_type/issuer_id/allowed_patrons/tier/x/y/title_cn`）+ `edges` + `unlock_guilds.after_node` + `factions_unlock_after` + `endless.after_nodes`。节点 1/2 用 `origin_guild`，节点 3 用 `other_guild`，节点 4 用 `faction` + `allowed_patrons`，节点 5 为终局。
- `maps/*.json` v3：`world`（width/height/cell）+ `terrain.rows` + `bases` + `spawns`（pos/rally）+ `props`；`terrain.rows` 每行等长，字符见 `terrain.json`。v1/v2 旧图会在内存中栅格化兼容。
- `levels/*.json`：`map` 引用地图；波次用 `route` 引用敌方出生口（如 `enemy_north`），不要再依赖 `lane` 索引。当前 5 个委托关卡 + 无尽；M8.6 起始金/基地：节点 2 215/28、节点 3 240、节点 4 230/22。
- 图形编辑：调试版 F3，或 `SimpleGame.exe --map-editor`。地形调色板、左画/右擦、滚轮缩放、中键平移、拖动基地/出生口、`P` 道具、F8 校验、F5 保存、F9 重载、Tab 切图。
- 改完重启游戏；运行：

```bash
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tools/validate_data.gd
```

`DATA VALID: units=13 guilds=3 maps=2 levels=5 origins=3 factions=2 nodes=5` 才算通过（13 = 8 可招募 + 老兵 + 4 支援）。

## 设置

个性化设置不在 `data/`，而在 `user://settings.json`（Windows 通常位于 `%APPDATA%\Godot\app_userdata\SimpleGame\settings.json`）。游戏内关卡选择 `O` 或暂停菜单“设置”修改。
