# SimpleGame

俯视网格地形自动推兵 + 冒险者公会经营原型。设计文档在 [Docs/README.md](Docs/README.md)。

## 当前状态

M8.6（源码 0.8.8）：v3 网格地形 + 整组寻路编队 + 全关卡出征面板 + 网格地图编辑器（存档仍 v7，设置 v2）；不生成试玩包。

- v3 地形地图：80×45 格（cell=20），道路/草丛/沼泽/高地/林地/密林/水域/岩壁/桥/小道具；两张现有地图迁移，v1/v2 旧图内存栅格化
- 整组寻路：一个选择=一个组，共享一条 A* 大路径；单位局部避让小障碍/静止友军；卡住时短程 rejoin；1 格桥全组可通过
- 自动编队：前排近战/重甲，后排按射程/甲型；第一排无后排硬约束；窄路收成纵队，宽路展开矩形/近似方阵；移动中成阵，组头可减速但不停，速度上限=最低单位
- 自动/自定义编队可在出征面板或设置切换；自定义允许远程第一排；后续才做局内队形切换
- 地形战斗：草丛双方停驻隐蔽+首次伏击 ×1.35；沼泽速度 ×0.65；高地对非高地伤害 ×1.10；均不涉及 2.5D 遮挡
- 地图编辑器：地形调色板、左右键绘制、滚轮缩放、中键平移、拖动基地/出生口、`P` 道具、F5/F8/F9/Tab
- 所有委托节点 + 无尽先打开统一出征面板：节点 1/2/3/5 只确认固定发布方/地图/波次/起始金；节点 4 选王冠/自由港 + 商约 + 支援；无尽为确认形态
- 结果“下一关”回到关卡选择并自动打开下一节点准备；重试/暂停重开沿用当前配置
- 5 节点委托树 + 发布方加权人情 + 英雄经验 + 旧职/免费 T0/灰鸦老兵；存档 v7
- 8 职业、3 协会；协会 cap/T3；节点 2 后开放其他协会/势力；王冠=秩序、自由港=繁荣
- 派系支援：R1 1 位、R2+ 2 位，每型每场 1 个，开局预选或战斗内 `T` 补召；不进 8 卡/图鉴/站位/无尽池
- 自由港三商约：起始金 +20 / 招募费用 -8% / 兵力上限 +1；只对当前委托生效
- 相机 2D 平移/缩放 0.5–1.5×；地形小地图与相机框同步；框选锚点可在任意地形
- 索敌：全兵种仅在自身射程 120% 内获取目标；隐蔽单位需进入潜伏探测半径；不再无限追击
- 远程支援/近战反击：附近友军受击时共享攻击者，仅在自身射程内开火，不改变路线/不无限追击
- 移动优先：右键移动期间单位边移动边攻击射程内目标；到达后保持阵列并恢复自动战斗
- 统一设置（`O`）：默认缩放、窗口缩放/全屏、站位顺序、编队模式；独立 `user://settings.json` v2
- 数值唯一来源为 `data/*.json`（含 `terrain.json`）；CSV 已移除；validator 严格校验地图/地形/波次
- 暂停菜单：继续/指南/备份进度/设置/重开确认/返回确认；主档+轮换备份+恢复+新档
- 全中文 HUD/卡牌/协会/结算/指南/关卡选择/出征面板/地图编辑器
- 自动试玩（M8.6，所有出生口，节点 4 选王冠，未用支援/商约）：铁誓 12/28/2/10/13、绿荫 11/24/13/14/10、星环 10/15/11/10/9（节点 1-5 基地剩余）；三者完成 5 节点；无尽 24/23/22 波。真人待验证
- 占位程序化纹理美术；音频驱动 Dummy（无 WASAPI 报错）；玩家地图库/多基地/2.5D/英雄上场留后续

## 运行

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
sim/                   纯逻辑模拟层 + GameData/MapData/MapNav/Formation
ui/settings_panel.*    共享设置模态
ui/expedition_panel.*  出征准备面板
ui/ui_text.gd          攻/甲/职业/被动中文标签
view/                  HUD/2D 地图/相机/单位
scenes/battle.tscn     战斗场景
tests/                 数据/图/路径/编队/设置/存档/暂停/试玩/截图
Docs/                  完整 GDD
```

## 下一步（M8.6+）

中期地图/弧线/多交汇、英雄凯尔上场、战斗内每路线独立派系、多基地/玩家编辑器、2.5D 装饰高度、晋升数值与契约事件、0.9.0 试玩包。
