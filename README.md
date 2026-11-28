# SimpleGame

俯视双线/多路自动推兵 + 冒险者公会经营原型。设计文档在 [Docs/README.md](Docs/README.md)。

## 当前状态

M8.5（源码 0.8.7）：5 节点委托树 + 发布方加权人情 + 英雄经验 + 旧职/免费 T0/灰鸦老兵 + 协会 cap/T3 + 势力信任/节点 4 出征面板 + 派系支援/开局预选 + 自由港商约（存档 v7）；不生成试玩包。

- 5 节点委托树 + 无尽；关卡选择/星级/存档 v7
- 3 旧职出身：铁誓旧部/绿荫巡林客/星环游学者；出身协会开局免费 T0 且 C1 可用，其他协会仍可解锁
- 每局 1 名隐藏“灰鸦老兵”，非可招募、不进图鉴/站位/无尽池，保证任何出身都有前排
- 8 职业、3 协会；关内金币/声望/协会；局外委托/协会解锁/人情；协会费用+cap 已差异化
- T3 全军收益：铁誓生命+10%、绿荫伤害+10%、星环伤害+8%/治疗+15%；不新增常规卡
- 节点 2 后解锁其他协会/势力；节点 4 选王冠派/自由港同盟；信任 R1-R3，王冠=秩序、自由港=繁荣
- 发布方加权人情：发布协会 `2+stars+tier`，其他协会少量；人情 Lv0-5 阈值 2/5/9/14/20
- 英雄经验管线：`40×1.35^(Lv-1)`，首次通关/星级刷新发放；本阶段不改战斗数值
- 势力等级给起始金/兵力上限；结算 HUD 显示信任/人情变化；战斗内每路线独立派系仍未做
- 出征准备面板：节点 4 合并委托方/商约/支援预选；支援开局生成或战斗内 `T` 补召；R1 1 位、R2+ 2 位，每型每场 1 个，不进 8 卡
- 自由港在节点 4 三选一商约：起始金 +20 / 招募费用 -8% / 兵力上限 +1；支援低人口/中成本，不配高人口精英
- 俯视 2D 节点图：单玩家/单敌方基地，多出生路线与交汇；单位沿道路寻路并可反向
- 相机 2D 平移/缩放 0.5–1.5×；2D 小地图与相机框同步；框选锚点可在道路外
- 索敌：全兵种仅在自身射程 120% 内获取目标；不再无限同边追击，远程跨边只打射程内
- 路径容纳无上限：单位不会因路面宽度满而在节点排队；同行并排上限由路宽决定，超出的单位自动排到后一排
- 单位默认道路中线；同纵向位置多单位并排时才横向展开，形成战线/方阵；友方相向行进时左右让位，敌方经过不触发横向避让
- 小队编队：同路线最低速度、队首/队尾跟随、间距/等待/反向、跨路线分组、队长死亡提升
- 远程支援/近战反击：附近友军受击时共享攻击者，仅在自身射程内开火，不改变路线/不无限追击
- 移动优先：右键移动期间单位边移动边攻击射程内目标，不再被接敌打断；到达后恢复自动战斗
- 统一设置界面（关卡选择 `O` / 暂停菜单）：默认缩放、窗口缩放/全屏、站位顺序；独立 `user://settings.json`
- 数值唯一来源为 `data/*.json`，CSV 已移除；地图编辑器只追加缺失出生口，不重排已有 id
- 暂停菜单：继续/指南/备份进度/设置/重开确认/返回确认
- 存档：主档 + 轮换备份 + 恢复 + 新存档（新档前自动备份）；恢复/新档不改设置
- 全中文战斗 HUD、卡牌、tooltip、协会、结算、指南、关卡选择、地图编辑器
- 调试节点图编辑器：F3（调试版）或 `--map-editor`；节点/边/基地/宽度/校验/保存
- 自动试玩（M8.5，节点 4 选王冠，未用支援/商约）：铁誓 9/7/3/2/5、绿荫 16/10/11/7/3、星环 20/9/4/9/5（节点 1-5）；三者完成 5 节点；无尽 15 波。真人待验证
- 占位矩形美术；音频驱动设为 Dummy（无音频，避免 WASAPI GetBufferSize/Start failed 报错）；玩家地图编辑器/多基地/2.5D 高度留后续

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
| 1-8 | 当前路线招募职业 |
| Alt+1-8 | 下一路线招募 |
| Q/E | 切换出生路线 |
| 左键/拖框 | 选择单位；Shift 加选 |
| 右键地面 | 移动选中单位（移动优先，途中可攻击射程内目标） |
| Shift+右键 | 设置当前路线集结点 |
| H / R | 驻守 / 返回集结点 |
| 滚轮 / - / = | 缩放镜头 |
| F / A-D-W-S / Home | 跟随/平移/回基地 |
| B / T / Space / Esc | 协会 / 派系支援 / 暂停菜单 / 打开暂停菜单 |
| F1 / F2 | 战地指南（←/→ 翻页）/ 首局步骤 |
| O（关卡选择/暂停菜单） | 设置：默认缩放、窗口缩放/全屏、站位顺序 |
| S（关卡选择） | 存档/备份/新存档 |
| F3（调试版） | 地图编辑器 |

**先做**：首次启动选旧职 -> 委托树节点 1（旧职工会）-> B 打开协会（出身协会已免费 T0）-> 1 招募 -> Shift+右键设集结点 -> 击杀悬赏目标 -> 功勋达标后晋级声望。节点 2 后开其他协会/贵族；节点 4 选王冠/自由港；委托方 R1+ 战斗内按 `T` 召唤本派系支援。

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
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/test_flow.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --headless --path . --script tests/autoplay.gd -- --origin=iron_veteran
```

自动试玩（M8.5，单局脚本，节点 4 选王冠，未用支援/商约）：铁誓 9/7/3/2/5、绿荫 16/10/11/7/3、星环 20/9/4/9/5（节点 1-5 基地剩余）；无尽 15 波（第 15 波失守）。真人待验证。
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
data/balance.json      经济/声望/编队/支援/索敌全局数值
data/counters.json     攻型×甲型克制
data/maps/*.json       节点图地图（nodes/edges/spawns）
data/campaign.json     5 节点委托树/发布方/协会解锁
data/levels/           5 委托 + 无尽
main/level_select.*    关卡选择/存档备份/设置入口
main/map_editor.*      调试节点图编辑器
sim/                   纯逻辑模拟层 + GameData/MapData/MapGraph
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
