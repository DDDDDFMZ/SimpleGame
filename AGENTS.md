---
description: SimpleGame（《灰港契约：雾潮纪元》）项目级硬约束、Godot 4.7 防坑指南与协作规范
---

# SimpleGame 工作区规则

## 1. 架构与兼容性硬红线
- **模拟层纯净**：`sim/` 下所有代码必须保持零 SceneTree / Node 依赖，可调数值与文案统一写入 `data/*.json`（新增 `balance.json` 键必须在 `sim/game_data.gd` 的 `BALANCE_SCHEMA` 中注册为 `"required": false`）。
- **版本与接口契约**：严禁破坏 `v7` 存档迁移、`v2` 设置、`MapData` v1–v4 兼容、PC + Android 同源 `main` 分支，以及 `BattleSim.squads` 镜像、8 张常规招募卡上限、`MINIMAP_RECT`（`640×360`）、`_node_rect(1).size == Vector2(138, 56)`、`hud_icons.png` 索引 `0..11` 与中文显示名契约（`swordsman="剑士"` / `iron="铁誓会"` / `crown="王冠派"` / `endless="无尽悬赏"`）。
- **字体与音频契约**：`AppTheme.get_font()` 必须保持返回 `SystemFont`（`test_android_port.gd` 强断言），国产 Android 字体清晰度通过扩展 `font_names` 回退链改善；`data/audio.json` 必须保持 `bgm == 7` 与 `sfx == 34`（新增变体仅扩充 `paths` 数组），`ambience` 独立放在顶层键。
- **发行与 Git 红线**：严禁提交 `SimpleGame.exe`、`*.pck`、`*.apk`、`*.aab`、`*.keystore`、`*.jks`、`build/` 与 `tools/art_raw/`。未经用户明确请求，不得创建 GitHub Release、Tag、PR 或 Issue。

## 2. 策划、叙事与协作原则
- **唯一短期蓝图**：`v1.2.0 → v1.4.0` 迭代以 `Docs/24-短期迭代执行规划（v1.2至v1.4）.md` 为唯一执行清单，完成条目后同步勾选状态与 `Docs/07-路线图.md` / `Docs/08-待办清单.md` / `README.md`。
- **不擅自替用户关门**：对于有争议的备选设计（如经济方案 D），除非用户明确否决，否则以“保留候选 + 决策门指标”记录，不直接定性为永久否决。
- **世界观一致性**：新机制（如经济据点、新地貌、敌军生态）必须绑定 `Docs/10-世界观与剧情.md` 的双态魔素法则与地缘设定；配套小说严格隔离在 `Docs/novel/`，不得吃书（改动既有 `00-前传` / `01-第一章` 设定）；相似/相同底图复用严控 `≤ 2–3` 关/组。
- **沟通偏好**：回复保持简洁中文，引用文件使用 `file:///` 可点击链接（正斜杠路径）。

## 3. Godot 4.7 高频避坑铁律
- **Label 换行与裁剪陷阱**：Godot 4.7 中 `autowrap_mode != AUTOWRAP_OFF` 与 `clip_text = true` 或 `max_lines_visible > 0` 同时启用会导致文字完全不渲染。修复方式：保持 `clip_text = false`、`max_lines_visible = -1`、`OVERRUN_NO_TRIMMING`，改用父容器 `clip_contents = true` + 安全字符截断；放在 `PanelContainer` 内的换行 `Label` 必须显式设置 `custom_minimum_size.x`，防止按 1px 宽折叠撑爆高度。
- **无头改图必刷缓存**：通过脚本无头覆盖/扩展 `assets/art/` 下的 PNG 后，必须执行 `godot --headless --path . --import --quit` 刷新 `.godot/imported/*.ctex`，并保留 `AppTheme.load_ui_texture()` 的磁盘与 `.ctex` 尺寸一致性兜底。
- **无头测试隔离与视口**：编写 UI/集成测试时必须同时隔离 `SaveService` 与 `SettingsService` 路径（防止污染或读取开发者本地 `user://`）；注意 `--headless --script` 默认视口为 `640×640`，涉及镜头夹紧断言时需基于 `root.get_visible_rect().size` 计算。
- **音频与无头安全**：改动渲染或音频后，`--headless` 下不得出现 `SCRIPT ERROR:`、`Leaked`、`resources still in use` 或非预期 `ERROR:`。
- **编队与动态水面准则**：地形通道宽探测禁止再用对称 `clearance * 2` 误判单侧贴障宽路，须按行进法线分测左右净空并对缩列/扩列加双向迟滞；水面等连续环境动画优先使用 `GL Compatibility` 兼容的噪波/距离场 Shader 与场景 `atmosphere` 参数驱动，避免机械 2 帧短线循环。
- **紧凑 HUD 与手势互斥**：`640×360` 下新增高频操作栏优先采用纯图标 + 角标 + Tooltip 布局（不挤占主视野）；触控/指针新增拖拽手势（如上拉批量入队）必须与既有的“原地长按 `0.35s` 查看详情”严格互斥。

## 4. Windows PowerShell 5.1 环境约束
- 本工作区使用 Windows PowerShell 5.1，禁止使用 `&&`、`||` 或 bash 工具/语法；顺序执行用 `;` 并检查 `$LASTEXITCODE`。
- 调用 `git` 与 `gh.cmd` 时拆分为独立命令。
- 本机 Godot 4.7 控制台路径：`D:\Godot_v4.7\Godot_v4.7-stable_win64_console.exe`。
- 本机系统 Python 未安装 `PyYAML` 与 `Pillow`：处理图像/音频/配置校验脚本时优先使用 Python 标准库 + 本机 `ffmpeg` / `ffprobe` 或 Godot `Image` API。
