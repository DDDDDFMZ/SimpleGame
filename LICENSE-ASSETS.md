# 素材、世界观与设计内容开源协议（CC BY-NC-SA 4.0）

本项目采用**双协议（Dual Licensing）**策略：

- **源代码与工程工具**：以 [MIT License](LICENSE) 开源（GitHub 根目录主协议识别为 `MIT`）。
- **原创美术、音频、世界观/剧情与关卡设计内容**：以 **Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International（署名-非商业性使用-相同方式共享 4.0 国际，CC BY-NC-SA 4.0）** 授权。

Copyright (c) 2026 DDDDDFMZ

---

## 协议正文链接

- 协议摘要（Human-Readable Summary）：<https://creativecommons.org/licenses/by-nc-sa/4.0/>
- 完整法务文本（Full Legal Code）：<https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode>

在遵守以下条件的前提下，您可以自由地**共享**（复制、发行）和**演绎**（修改、转换、基于本作品进行再创作）：

1. **署名（Attribution）**：必须给出适当的署名（标注原作者 `DDDDDFMZ` 及原仓库地址），提供指向本许可协议的链接，并标明是否对原作品进行了修改。
2. **非商业性使用（NonCommercial）**：不得将本协议覆盖的美术、音频、剧情或关卡设计内容用于商业目的（包括但不限于直接售卖、付费换皮发行或用于营利性产品），除非另行获得版权人的书面授权。
3. **相同方式共享（ShareAlike）**：如果您再混合、转换或基于本协议覆盖的内容进行创作，必须使用与本协议相同的 **CC BY-NC-SA 4.0** 协议分发您的贡献。

---

## 协议适用范围划分

| 路径 / 内容 | 适用协议 | 说明 |
|---|---|---|
| `autoload/`、`main/`、`scenes/`、`sim/`、`ui/`、`view/` | **MIT** | 游戏运行时代码、模拟层、渲染层、UI 与状态管理 |
| `tests/`、`tools/` | **MIT** | 自动化测试、QA 门禁、数据校验及资产生成/处理脚本 |
| `assets/art/shaders/*.gdshader` | **MIT** | 着色器程序代码 |
| `project.godot`、`default_bus_layout.tres`、`export_presets.cfg` | **MIT** | Godot 工程配置、音频总线布局与导出预设 |
| `data/*.json` 与 `data/levels/*.json` 中的**数据结构与数值平衡配置** | **MIT** | 单位属性、经济/克制/波次等可复用机制与数值字段 |
| `assets/art/`（除 `shaders/*.gdshader` 外） | **CC BY-NC-SA 4.0** | 像素单位精灵表、地形/营地道具图集、投射物图集、色板与视觉注册表 |
| `assets/audio/` | **CC BY-NC-SA 4.0** | 原创 BGM、环境音乐、过场提示音与战斗/UI 音效 |
| `Docs/` | **CC BY-NC-SA 4.0** | 游戏设计文档（GDD）、世界观设定、剧情大纲、美术/音频规范与提示词指南 |
| `data/*.json` 与 `data/levels/*.json` 中的**世界观/角色/派系/任务剧情文本** | **CC BY-NC-SA 4.0** | 《灰港契约：雾潮纪元》专有名词、简介、任务描述、风味备注等原创叙事文本 |
| `data/maps/*.json` | **CC BY-NC-SA 4.0** | 关卡地图布局、地形设计、路线与布景数据 |

> 若某个 JSON 文件同时包含机制/数值结构与原创剧情文本，则数据结构与数值部分适用 MIT，原创叙事文本与关卡设计部分适用 CC BY-NC-SA 4.0。

---

## 第三方与原创性声明

- **游戏引擎**：本项目使用 [Godot Engine 4.7](https://godotengine.org/) 构建，Godot 引擎及其组件遵循 [MIT License](https://godotengine.org/license/)（不属于本仓库分发内容，仅在导出可执行文件时包含官方运行模板）。
- **内嵌字体**：`assets/fonts/fusion-pixel-10px-proportional-zh_hans.ttf` 为开源像素字体 **Fusion Pixel Font（缝合像素字体，10px proportional zh_hans）**，遵循 [SIL Open Font License 1.1](assets/fonts/OFL-FusionPixel.txt)（来源：<https://github.com/TakWolf/fusion-pixel-font>）。
- **原创资产**：仓库内内置的像素精灵、建筑道具、投射物图集、应用图标及原型 BGM/SFX 均由本仓库工具脚本（`tools/gen_pixel_assets.gd`、`tools/gen_app_icon.gd`、`tools/gen_prototype_audio.py`）原创生成，不含第三方闭源、受限或 GPL 传染性资产。
- **商业授权联系**：如需商业授权使用本项目受 CC BY-NC-SA 4.0 保护的美术、音频、剧情或关卡内容，请通过 GitHub 仓库 Issue 联系 `DDDDDFMZ`。
