# SimpleGame

俯视网格地形自动推兵 + 冒险者公会经营原型。设计文档在 [Docs/README.md](Docs/README.md)。

## 当前状态

M8.6+ 架构重构（源码 0.8.9）：保留全部 M8.6 玩法与向后兼容性（存档 v7、设置 v2、v1/v2/v3 地图），完成分层网格地图、模块化模拟层、可替换渲染层与原生 `Control` UI 重构。

- 分层网格与曲线扩展（v4 地图）：支持 `ground` / `elevation`+`ramp` / `cover` / `regions` 分层与可选 `splines` 样条（同时兼容 v1/v2/v3 地图），`MapRenderer` 基于 `TileMapLayer` + `Line2D` 可替换渲染，配套 `tools/bake_tilemap_to_json.gd`
- 双轨寻路与整组编队：`AStarGrid2D`（玩家整组大路径）+ 缓存 Dijkstra `FlowField`（敌军/推线），高地优势判定，64px `SpatialGrid` 空间哈希；保留自动/自定义编队与窄桥纵队/宽地展开
- 模块化 `BattleSim`：`sim/models/` 类型化模型 + `sim/systems/` 五个零 SceneTree 子系统（经济/波次/编队/战斗/快照），支持 `UnitModifier`、多基地胜负、`BattleEvent` 结构化事件队列与低频快照脏标记缓存
- 表现层与输入：`InputMap` 动作绑定（含显式 `keycode`）、随机战斗种子（可覆写）、`SIM_CODES` 结构化消息码、单位与投射物 60Hz+ 帧间插值
- 原生 `Control` UI：`ui/theme/app_theme.gd` 全局主题、`view/minimap_widget.gd` 独立小地图组件；关卡选择、出身、设置、出征、战斗 HUD 与地图编辑器均迁移至原生控件布局
- 基础设施加固：`SaveService` 原子写入（临时文件+校验+备份轮换）、`GameState` 分版本迁移链、`MapPalette` LRU 缓存上限、`GameData` 统一 schema 校验

## 运行

直接运行根目录导出的独立程序（不纳入 Git）：

```bash
.\SimpleGame.exe
.\SimpleGame.exe --map-editor
```

从源码运行：

```bash
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --path .
```

地图编辑器：

```bash
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --path . --map-editor
```

## 操作

| 输入 | 行为 |
|---|---|
| 1-8 | 当前出生口招募职业 |
| Alt+1-8 | 下一出生口招募 |
| Q/E | 切换出生口 |
| 左键/拖框 | 选择单位；Shift 加选 |
| 右键地面 | 移动选中单位（移动优先，途中可攻击射程内目标） |
| Shift+右键 | 设置当前出生口集结点 |
| H / R | 驻守 / 返回集结点 |
| 滚轮 / - / = | 缩放镜头 |
| F / A-D-W-S / Home | 跟随/平移/回基地 |
| B / T / Space / Esc | 协会 / 派系支援 / 暂停菜单 / 打开暂停菜单 |
| F1 / F2 | 战地指南（←/→ 翻页）/ 首局步骤 |
| O（关卡选择/暂停菜单） | 设置：默认缩放、窗口缩放/全屏、站位顺序、自动/自定义编队 |
| S（关卡选择） | 存档/备份/新存档 |
| F3（调试版） | 地图编辑器 |

**先做**：首次启动选旧职 -> 委托树节点 1（旧职工会）-> B 打开协会（出身协会已免费 T0）-> 1 招募 -> Shift+右键设集结点 -> 击杀悬赏目标 -> 功勋达标后晋级声望。每个节点先确认/配置出征；节点 2 后开其他协会/贵族；节点 4 选王冠/自由港；委托方 R1+ 战斗内按 `T` 召唤本派系支援。

## 测试

```bash
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_data.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m4_sim.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_sim.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_meta.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m6.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m7_capacity.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m7_camera.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m7_pause.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m7_save.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_settings.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m7_squad.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m7_focus.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_origin.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_factions.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_charter.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_contracts.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_campaign.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_progression.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_mapdata.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_nav.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_formation.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_movement.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_terrain.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m8_prep.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_m9_architecture.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_flow.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/autoplay.gd -- --origin=iron_veteran
```

自动试玩（M8.6，所有出生口，节点 4 选王冠，未用支援/商约）：铁誓 12/28/2/10/13、绿荫 11/24/13/14/10、星环 10/15/11/10/9（节点 1-5 基地剩余）；无尽 24/23/22 波。真人待验证。
参数：`--origin=iron_veteran|verdant_ranger|arcane_scholar`；`--patron=crown|freeports|none`；`--term=gold|supply|dock`（自由港）。

音频：项目驱动已设为 `Dummy`（当前无音频），不会再触发 Windows WASAPI 的 GetBufferSize/Start failed；外部若强制真实驱动可加 `--audio-driver Dummy`。

数据校验：

```bash
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tools/validate_data.gd
```

数值编辑见 [Docs/11-数值表与调参.md](Docs/11-数值表与调参.md)；地图格式/编辑器见 [Docs/12-地图格式与编辑器.md](Docs/12-地图格式与编辑器.md)。

## 目录

```text
autoload/              GameState + SaveService + SettingsService
data/units.json        职业数值/中文名/碰撞箱/站位顺序
data/guilds.json       协会定位/解锁/T0-T3
data/balance.json      经济/声望/编队/伏击/支援/索敌全局数值
data/terrain.json      地形字符/可走/代价/速度/伤害/隐蔽
data/counters.json     攻型×甲型克制
data/maps/*.json       v3 网格地形（terrain/bases/spawns/props）
data/campaign.json     5 节点委托树/发布方/协会解锁
data/levels/           5 委托 + 无尽
main/level_select.*    关卡选择/存档备份/设置入口
main/map_editor.*      调试网格地图编辑器
sim/                   纯逻辑模拟层 + GameData/MapData/MapNav/Formation/SpatialGrid
sim/models/            类型化模型（BaseState/SquadState/UnitModifier/BattleEvent/BattleCommand）
sim/systems/           五个零 SceneTree 子系统（经济/波次/编队/战斗/快照）
tools/                 data 校验与 bake_tilemap_to_json.gd
ui/theme/              全局 AppTheme 字体与配色主题
ui/settings_panel.*    共享设置模态
ui/expedition_panel.*  出征准备面板
ui/ui_text.gd          攻/甲/职业/被动/SIM_CODES 中文标签
view/                  HUD/2D 地图/相机/单位
view/map_renderer.gd   可替换 TileMapLayer + Line2D 地图渲染器
view/minimap_widget.gd 独立地形小地图组件
scenes/battle.tscn     战斗场景
tests/                 数据/图/路径/编队/设置/存档/暂停/试玩/截图
Docs/                  完整 GDD
```

## 下一步（M8.6+）

中期地图/弧线/多交汇、英雄凯尔上场、战斗内每路线独立派系、多基地/玩家编辑器、2.5D 装饰高度、晋升数值与契约事件、0.9.0 试玩包。
