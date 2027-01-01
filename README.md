# SimpleGame — 《灰港契约：雾潮纪元》

俯视网格地形自动推兵 + 冒险者公会经营游戏（Godot 4.7，`640×360` 像素视口）。完整设计文档见 [Docs/README.md](Docs/README.md)。

## 当前版本：v1.2.0（第一章 7 关重构 + 经济/HUD/编辑器升级）

在 `v1.1.0`（Android 横屏移植与双端自适应）基础上，`v1.2.0` 完成 Wave A–D 迭代与发行清债：第一章《灰港魂账》重构为 **7 关分支战役**（5 主线 + 2 支线）并配套世界图/区域图、局内经济/声望/锻造/号令系统重构、卷轴旗帜委托板与统一暗石板 HUD、支持路线编辑与瓦片属性预览的地图编辑器、分步教学引导与镜头焦点，以及导出包瘦身与全量 **34 项** CI 无头门禁。后续迭代见 [Docs/24-短期迭代执行规划（v1.2至v1.4）.md](Docs/24-短期迭代执行规划（v1.2至v1.4）.md)。

### 核心特性

- **v1.3–v1.4 演进（工作区已实现，待盲测/推送）**：视听沉浸脱胎（死亡留尸/震屏跳字/雾潮与形状感知噪波水面、7 首 Lyria 4 BGM + 4 条环境音 + 52 个分层 SFX、8 张 `64×64` 人物像素头像与数据驱动 `story_cues`）；右下角 `4×2` 纯图标招募栏（4 维属性排序 + Pull-Up FIFO 部署队列）；经济方案 A/B/C1（叠加收口、锻造 Lv3 六大分支、提前召波、无尽三选一契约、`hero_level` 赋能、3 种赤旗专属敌兵 + `1-4` 伪契祭坛与两阶段 Boss）；纯本地脱敏盲测日志 `PlaytestLog` 与 [Docs/25-v1.3盲测指南与3分钟反馈问卷.md](Docs/25-v1.3盲测指南与3分钟反馈问卷.md)；**经济方案 B 四类剧情化据点**（校潮星灯塔 / 防雾盐仓 / 暗河渡船 / 赤旗魂账炉）、动态潮汐滩涂 `tidal_shoal`、`MapEditor` `[3] 据点` 模式、3 种第二章雾沼异兽与 **第二章《沉都雾渊》首批 3 张样板图/关（`2-1..2-3`）**。

- **v1.2.0 第一章 7 关、经济与编辑器升级**：第一幕重构为 7 关分支结构（含 `1-2S`、`1-3S` 可选支线）与 6 张分层地图；落地声望/锻造/战术令等局内经济循环；升级卷轴/旗帜委托板、暗石板 HUD、分步教学与镜头焦点；地图编辑器支持瓦片属性预览与敌方路线编辑；Windows/Android 导出排除 `Docs/*`/`tests/*`/`tools/*` 瘦身，CI 补全全量 34 项无头测试与 Win64 构建作业。

- **双端自适应与 Android 移植（v1.1.0）**：`window/stretch/aspect="expand"` + `PlatformUI` 安全区映射；`CameraRig`、`MinimapWidget`、`BattleHUD`、委托板与全部弹窗响应式重排；PC 与安卓共享核心入口条（暂停/协会/支援/切路）与选中指令行（驻守/回集结/取消），移动端专享左侧触控栏（框选/集结/跟随/回基）；支持系统返回键分层退出与切后台自动暂停/静音。
- **内嵌像素字体与图标**：随包内置 **Fusion Pixel 10px proportional zh_hans**（SIL OFL 1.1）与像素风灰港盾徽图标（含 Android Adaptive Icon 前景/背景）。

- **世界观与第一幕战役**：三幕长篇叙事框架（第一幕《灰港魂账》5 关 + 无尽悬赏，为第二幕《沉都雾渊》预留伏笔）；三旧职出身（铁誓旧部 / 绿荫巡林客 / 星环游学者）、三大协会（T0–T3 进阶 + 全军 T3 加成）、两大派系委托方（王冠派 / 自由港同盟 + 商约与派系支援预选/局内召唤）。
- **分层网格与三路新图**：v4 分层地图架构（`ground` / `elevation`+`ramp` / `cover` / `regions` + 可选 `splines`，兼容 v1/v2/v3），包含 `greyhaven_road.json`、`mistmarsh_road.json` 与节点 4 专属三路双渡口地图 `ledger_causeway.json`（《界港魂账堤道》）；`MapRenderer` 基于 `TileMapLayer` + 实时崖壁/岸线/路缘/桥栏过渡层渲染。
- **双轨寻路与编队修复**：`AStarGrid2D`（玩家整组大路径）+ 缓存 Dijkstra `FlowField`（敌军/多路线检查点），64px `SpatialGrid` 空间哈希，自动/自定义编队与窄桥纵队/宽地展开；`v1.0.0` 包含**窄桥拐角防卡死修复**（`MapNav.sample_flow_target()` 狭窄通道中心漏斗引导、`_try_step()` 最小位移校验、前瞻避让抑制与净空优先角度扫描）。
- **沉浸式像素美术与 VFX**：13 个兵种 `4×4` 原创像素精灵表、`unit_sprite.gdshader`（四色阶阵营换色/受击闪白/草丛隐蔽半透）、地形 4 变体、`64×64` 像素营地与受损态、池化 `VfxLayer`（投射物与战斗特效对象池 + 镜头微震）、倒角中世纪暗石板 UI 主题。
- **音频系统与 Google Flow Music 管线**：`AudioService`（Deck A/B 交叉淡入、暂停 LowPass 与闪避、16 SFX + 4 UI 对象池与节流）、`default_bus_layout.tres`（Master Limiter / BGM LowPass / SFX Compressor）、7 首无缝循环 OGG BGM/过场音 + 34 组（39 个）WAV 音效，设置面板新增 **`音频`** 页签；附 Google Flow Music (Lyria 4) 分轨提示词 [Docs/audio_google_flow_prompts.md](Docs/audio_google_flow_prompts.md) 与 `tools/import_flow_bgm.py` 一键响度标准化导入脚本。在 `--headless` 无头模式下自动切换 `MODE_HEADLESS` 安全静音，无 WASAPI 报错或资源泄漏。
- **模块化模拟层与 QA 门禁**：零 SceneTree 的 `sim/models/` 与 `sim/systems/` 五子系统（经济/波次/编队/战斗/快照）、`InputMap` 动作绑定、原生 `Control` UI、原子写入存档与迁移链、以及 `tools/run_qa_gate.ps1` 一键严格回归门禁。

## 运行与构建

### Windows 桌面端

直接运行 Release 压缩包或根目录导出的独立程序（不纳入 Git）：

```bash
.\SimpleGame.exe
.\SimpleGame.exe --map-editor
.\SimpleGame.exe --touch-ui   # 在 PC 端预览触控界面布局
```

### Android 移动端（APK）

- **云端构建**：项目已配置 GitHub Actions 工作流 `.github/workflows/android-apk.yml`。推送 `v*` 标签或手动触发 `Build Android APK` 即可自动构建 `arm64-v8a` APK（默认 Debug 签名可直装；配置 `ANDROID_KEYSTORE_B64` / `ANDROID_KEYSTORE_PASS` / `ANDROID_KEY_ALIAS` / `ANDROID_KEY_PASS` Secrets 后自动切换 Release 正式签名）。
- **包信息**：显示名 `灰港契约`、包名 `com.dddddfmz.simplegame`、最低 Android 7.0 (API 24)、目标 API 35。

### 触控操作（Android / `--touch-ui`）

| 手势 / 按钮 | 行为 |
|---|---|
| 单指拖动地图 | 平移镜头 |
| 双指捏合 | 连续缩放视野（同时支持双指中点平移） |
| 单指轻点己方单位 | 选中单位；再点已选单位可快选周边同路线小队 |
| 选中后轻点地面 | 移动选中单位（边走边打） |
| 长按地面（0.45s） | 设置当前路线集结点（带轻震反馈） |
| 长按底部招募卡（0.35s） | 查看兵种详情且不触发招募；短按直接招募 |
| 顶部栏 / 左侧工具栏 | 暂停 / 协会 / 支援 / 切路 / 框选 / 集结 / 跟随 / 回基地 |
| 选中面板底部 | 驻守 / 回集结 / 取消选中 |
| 系统返回键 | 分层关闭弹窗 → 战斗暂停菜单 → 委托板双击退出 |

从源码运行（Godot 4.7）：

```bash
"D:/Godot_v4.7/Godot_v4.7-stable_win64.exe" --path .
```

打开网格地图编辑器：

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
| 右键地面（点击） | 移动选中单位（移动优先，途中可攻击射程内目标） |
| 右键按住拖动 | 锚点拖动地图（不包含小地图） |
| Shift+右键 | 设置当前出生口集结点 |
| H / R | 驻守 / 返回集结点 |
| 滚轮 / - / = | 缩放镜头 |
| F / A-D-W-S / Home | 跟随 / 平移 / 回基地 |
| B / T / Space / Esc | 协会 / 派系支援 / 暂停菜单 / 打开暂停菜单 |
| F1 / F2 | 战地指南（←/→ 翻页）/ 首局步骤 |
| O（关卡选择/暂停菜单） | 设置：默认缩放、窗口缩放/全屏、站位顺序、自动/自定义编队、**音频**（总音量/BGM/SFX/静音） |
| S（关卡选择） | 存档 / 备份 / 新存档 |
| F3（调试版） | 地图编辑器 |

**先做**：首次启动选旧职 -> 委托树节点 1（旧职工会）-> `B` 打开协会（出身协会已免费 T0）-> `1` 招募 -> `Shift+右键` 设集结点 -> 击杀悬赏目标 -> 功勋达标后晋级声望。每个节点先在出征面板确认委托方/商约/支援；节点 2 后开放其余协会与贵族势力；节点 4 选择王冠派或自由港同盟；委托方 R1+ 战斗内按 `T` 召唤本派系支援。

## 测试与 QA 门禁

一键运行完整 QA 门禁（数据校验 + 全量 34 项无头测试 + 三出身自动试玩 + 零错误/零泄漏扫描 + 可选导出冒烟）：

```powershell
powershell -ExecutionPolicy Bypass -File tools/run_qa_gate.ps1 -WithExportSmoke
```

单独校验数据或跑自动试玩：

```bash
"D:/Godot_v4.7/Godot_v4.7-stable_win64_console.exe" --headless --path . --script tools/validate_data.gd
"D:/Godot_v4.7/Godot_v4.7-stable_win64_console.exe" --headless --path . --script tests/autoplay.gd -- --origin=iron_veteran
```

自动试玩基线（v1.0.0，节点 4 选王冠，未用支援/商约）：
- 铁誓旧部：节点 1–5 基地剩余 `14 / 24 / 20 / 16 / 20`，无尽 `22` 波
- 绿荫巡林客：节点 1–5 基地剩余 `13 / 23 / 14 / 17 / 20`，无尽 `22` 波
- 星环游学者：节点 1–5 基地剩余 `14 / 23 / 7 / 12 / 10`，无尽 `22` 波

音频驱动说明：工程已配置真实音频总线 `default_bus_layout.tres`（`44100 Hz`）；在无头/CI 环境（`--headless`）下 `AudioService` 会自动切换 `MODE_HEADLESS`，若在无声卡环境下运行带界面版本，可追加 `--audio-driver Dummy`。

数值编辑见 [Docs/11-数值表与调参.md](Docs/11-数值表与调参.md)；地图格式/编辑器见 [Docs/12-地图格式与编辑器.md](Docs/12-地图格式与编辑器.md)。

## 目录

```text
LICENSE                  MIT License（源代码与工程工具）
LICENSE-ASSETS.md        CC BY-NC-SA 4.0（原创美术、音频、剧情与关卡设计）
default_bus_layout.tres  Godot 音频总线布局（Master/BGM/SFX/UI）
assets/art/              像素精灵、营地道具、投射物、色板、注册表与 shader
assets/audio/            7 首 OGG BGM/过场音 + 39 个 WAV SFX
autoload/                GameState + SaveService + SettingsService + AudioService
data/                    units/guilds/balance/terrain/counters/audio/origins/factions/campaign JSON
data/maps/               v4 网格地形（6 张：greyhaven_road / greyhaven_docks / mistmarsh_road / ledger_causeway / outer_altar_ruin / endless_altar_night）
data/levels/             第一幕 7 委托（level_01..07）+ 无尽（endless）
main/                    关卡选择/存档备份/设置入口、调试网格地图编辑器
scenes/battle.*          战斗场景与控制器
sim/                     纯逻辑模拟层 + GameData/MapData/MapNav/Formation/SpatialGrid
sim/models/              类型化模型（BaseState/SquadState/UnitModifier/BattleEvent/BattleCommand）
sim/systems/             五个零 SceneTree 子系统（经济/波次/编队/战斗/快照）
tools/                   数据校验、run_qa_gate.ps1、像素/音频生成与 Google Flow BGM 导入工具
ui/                      AppTheme 全局主题、设置（含音频页签）/出身/出征面板、中文标签
view/                    HUD、TileMapLayer 地图渲染、池化 VFX 层、小地图组件、相机/单位视图
tests/                   34 项无头自动化测试 + 三出身自动试玩
Docs/                    完整 GDD、世界观与剧情、Google Flow 音频提示词、项目组协作规范
```

## 开源协议 / License

本项目采用**双协议（Dual Licensing）**开源，详见 [LICENSE](LICENSE) 与 [LICENSE-ASSETS.md](LICENSE-ASSETS.md)：

- **源代码与工程工具**：**MIT License**（见 [LICENSE](LICENSE)）— 可自由使用、修改与分发（含商用），需保留版权声明。
- **原创美术、音频、世界观/剧情与关卡设计**：**CC BY-NC-SA 4.0**（署名-非商业性使用-相同方式共享 4.0 国际，见 [LICENSE-ASSETS.md](LICENSE-ASSETS.md)）— 允许非商业分享与二创，需署名并沿用相同协议共享。

Copyright (c) 2026 DDDDDFMZ. 本项目使用 Godot Engine 4.7（MIT License）构建；内嵌像素字体 **Fusion Pixel Font** 遵循 [SIL Open Font License 1.1](assets/fonts/OFL-FusionPixel.txt)。

## 后续路线图（v1.2.0 → v1.4.0）

唯一短期执行蓝图见 [Docs/24-短期迭代执行规划（v1.2至v1.4）.md](Docs/24-短期迭代执行规划（v1.2至v1.4）.md)：

- **迭代 1（`v1.3-A`）**：视听与叙事沉浸感脱胎（死亡帧留尸/震屏/雾潮 Shader/Google Flow BGM/人物像素头像）
- **迭代 2（`v1.3-B`）**：第一幕玩法闭环 + 经济方案 A & C1（叠加收口/锻造 Lv3 分支/提前召波/敌军生态与 `1-4` 两阶段 Boss）
- **迭代 3（`v1.3-C`）**：首次真人盲测、安卓真机验证与决策门 D（方案 D 评估）
- **迭代 4（`v1.4.0`）**：经济方案 B 剧情化据点 + 第二章《沉都雾渊》协同首期（3–4 关）
