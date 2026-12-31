---
name: simplegame-map-level-workflow
description: >-
  Guides the collaborative workflow from a user-drawn MapEditor route draft
  (data/maps/draft_custom_*.json) to a fully dressed, balanced, storied, and
  QA-verified SimpleGame level. Use when creating Chapter 2+ levels, adding
  story-driven economic nodes, or integrating new maps into data/campaign.json.
---

# SimpleGame 路线草图 → 关卡量产工作流

## 1. 读取与体检用户草图
1. 读取用户在 `MapEditor` 保存的草图（如 `data/maps/draft_custom_NN.json`），核查：
   - 地图版本与分层（`ground` / `elevation`+`ramp` / `cover` / `regions`）、`atmosphere` 字段是否保留；
   - 玩家基地、敌方出生口与区域型检查点 `checkpoints`（半径合理避免挤点卡死）。
2. 检查地图复用约束：对照 `Docs/10-世界观与剧情.md`，每组相似底图复用不超过 `2–3` 关。

## 2. 世界观与剧情化机关校验
- 对照 `Docs/10-世界观与剧情.md` 与 `Docs/23-经济系统深度分析与演进可行性报告.md` 的物理/魔素法则：
  - 低态沉魔自高向低沉降（高地干燥视野佳，沼泽滞涩，雾隐草藏身）；
  - 若布置经济据点（方案 B），优先选用 4 类剧情化原型：`star_lighthouse`（校潮星灯塔）、`salt_warehouse`（防雾盐仓）、`tide_caravan`（暗河渡船/押镖商队）、`soul_furnace`（赤旗魂账炉/伪契祭碑）。
- 确认每张新图至少承载 1 个战术差异点（潮汐滩涂 / 据点争夺 / 窄桥控线 / 非镜像异兽）。

## 3. 场景装扮与资产接入
- 将草图重命名归档为正式地图名（`data/maps/<map_name>.json`），保留原始草图备份或记录来源。
- 补全边缘崖壁、渡口、雾隐草、高地坡道、氛围参数与地标 props；如需新增图集/瓦片 PNG，按 `simplegame-qa-art-pipeline` 技能执行 `--import --quit`。

## 4. 关卡配置、经济预算与双态叙事
1. 编写 `data/levels/level_XX.json`：
   - 配置 `starting_gold`、`stipend`、`base_hp`、`available_guilds`、`waves`（含精英/悬赏目标与机制节奏）；
   - 确保波次悬赏目标数与声望门槛 `[1, 2, 4]` 匹配（若为短局可选关，在说明中明确预期上限）。
2. 补齐叙事字段（遵循 `640×360` 简报核心悬念前置 17 字内）：
   - `briefing_cn` / `intel_cn`
   - `story_preview_cn`（通关前悬念预告）
   - `story_full_cn`（通关后解锁完整故事）
   - `story_cues`（开场/中段/据点夺失/斩首短台词，与 `Docs/novel/` 保持零吃书）
3. 挂载至 `data/campaign.json`（更新节点坐标、前置 `requires`、`edges` 与分支奖励）。

## 5. 回归验收
1. 运行 `tools/validate_data.gd` 确认 `DATA VALID`。
2. 运行 `tests/test_ui_polish_and_editor.gd`、`tests/test_m8_campaign.gd` 及 `tools/run_qa_gate.ps1 -ParallelAutoplay`（动态读取 `campaign.json` 节点数），确保全绿零泄漏。
3. 在 `Docs/24-短期迭代执行规划（v1.2至v1.4）.md` 中更新进度勾选与验证记录。
