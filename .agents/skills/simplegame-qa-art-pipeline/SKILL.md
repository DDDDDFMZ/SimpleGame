---
name: simplegame-qa-art-pipeline
description: >-
  Runs SimpleGame's Godot 4.7 art/icon reimport, data validation, full headless
  QA gate, and Win64 export smoke check. Use when regenerating UI/sprite PNGs,
  editing data/*.json or sim/view/autoload scripts, diagnosing stale .ctex
  textures, or verifying release readiness on Windows PowerShell 5.1.
---

# SimpleGame QA 与美术导入管线

> Godot 控制台路径：`D:\Godot_v4.7\Godot_v4.7-stable_win64_console.exe`（Windows PowerShell 5.1，勿用 `&&`/`||`）。

## 1. 美术 / 图集重新生成与 `.ctex` 缓存同步
无头脚本改写 `assets/art/` PNG 后，`.godot/imported/*.ctex` 不会自动更新，必须按顺序执行：

```powershell
$g = "D:\Godot_v4.7\Godot_v4.7-stable_win64_console.exe"
& $g --headless --path . --script tools/gen_hud_art.gd
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $g --headless --path . --import --quit
```

- 检查 `hud_icons.png` 索引 `0..11` 未被偏移破坏（新图标只向后追加）。
- 确认 `ui/theme/app_theme.gd` 中的 `load_ui_texture()` 保留了磁盘 PNG 与 `.ctex` 尺寸核对兜底。

## 2. 快速校验（仅改文档 / 数据 / 单项测试）
```powershell
$g = "D:\Godot_v4.7\Godot_v4.7-stable_win64_console.exe"
& $g --headless --path . --script tools/validate_data.gd
# 示例：单独运行 UI/编辑器测试
& $g --headless --path . --script tests/test_ui_polish_and_editor.gd
```

- 预期输出：`DATA VALID: ...` 且退出码 `0`。
- 若同时修改 `data/balance.json` 新字段，确认已在 `sim/game_data.gd` `BALANCE_SCHEMA` 注册 `"required": false`。
- 编写战斗无头测试（统计单位/尸体/金币）时，始终先记录开局基数再做相对断言（不同出身开局自带隐藏 `company_veteran` 单位，避免硬编码从 `0` 开始）。

## 3. 全量 QA 门禁（改动代码 / 数据 / 合并前必跑）
```powershell
powershell -ExecutionPolicy Bypass -File tools/run_qa_gate.ps1 -ParallelAutoplay
```

- 覆盖内容：数据校验 + 全部无头单元测试 + 三出身并行 `autoplay.gd` + 严格日志扫描（零 `SCRIPT ERROR` / 零 `Leaked` / 零 `resources still in use`）。
- 额外注意：检查三出身无尽波次结果，若在未做故意加强时异常偏高（如 `>30` 波），提示经济/乘区通胀风险。

## 4. Win64 本地导出与冒烟（发行前）
- 导出前核对 `export_presets.cfg` Windows 预设 `exclude_filter` 已排除 `Docs/*`、`tests/*`、`tools/*`。
- 导出后对比 `windows_release_x86_64.exe` 模板基线体积，并快速扫描确认敏感/文档目录未打入内嵌 PCK：
```powershell
python -c "d=open('SimpleGame.exe','rb').read(); print({k:(k.encode() in d) for k in ['Docs/world_maps','tests/test_data.gd','tools/run_qa_gate.ps1','data/levels/level_01.json']})"
```
- 运行冒烟检查：
```powershell
powershell -ExecutionPolicy Bypass -File tools/run_qa_gate.ps1 -SkipAutoplay -WithExportSmoke
```
- 严禁将导出的 `SimpleGame.exe` 或 `*.pck` 提交 Git。
