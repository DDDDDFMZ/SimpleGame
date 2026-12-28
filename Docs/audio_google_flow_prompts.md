# Google Flow Music (Lyria 4) 配乐替换与 Stem 分层工作流

本文件为《灰港委托》（SimpleGame）提供 **Google Flow Music（Lyria 4）** 的 7 首 BGM / 音效提示词与垂直混音分层（Stem Editing）生产流程。当前仓库已内置由 `tools/gen_prototype_audio.py` 生成的离线原型 `.ogg`，可直接运行游戏；后续只需导出 Google Flow 音频并用 `tools/import_flow_bgm.py` 一键替换即可。

---

## 一、核心设计：Stem Editing 垂直分层工作流

为确保战斗张力在 `calm` → `battle` → `climax` 之间切换时**同调、同速、无缝衔接**，请严格遵循以下生成顺序：

1. **先生成锚点母版 `bgm_battle_standard`**（**122 BPM · D minor / D Dorian · 64s**，纯器乐无歌词）。
2. **向上/向下拆解 Stem（使用 Lyria 4 Stem Editing）**：
   - 从 `bgm_battle_standard` **静音/减弱军鼓与铜管（mute snare & brass）** → 导出为 `bgm_battle_calm`（低频心跳鼓 + 稀疏木管 + 雾气铺底）。
   - 在 `bgm_battle_standard` 基础上 **叠加双战鼓（double war-drums）与低沉雾地合唱（haunting low mist-choir）** → 导出为 `bgm_battle_intense`。
3. 导出为 **44.1 kHz / 48 kHz WAV**，然后运行本仓库的导入脚本进行 `-14 LUFS` 响度标准化、无缝循环交叉淡化与 `data/audio.json` 来源标记更新。

> **为什么这样设计？** Lyria 4 在同一工程里通过 Stem Editing 派生三层战斗音轨，可以 100% 锁定调式（D minor）、速度（122 BPM）与小节对齐点，在 `AudioService` Deck A/B 交叉淡化时听不出任何“跳曲”感。

---

## 二、7 首曲目双语提示词（可直接复制粘贴到 Google Flow Music）

### 1. `bgm_title_hub` — 灰港酒馆 / 委托板主界面（循环）
- **参数建议**：Instrumental · ~80 BPM · D minor / D Dorian · 60–90s · Seamless loop
- **English Prompt**：
  > Dark-fantasy medieval harbor tavern courtyard at dusk, instrumental only, no vocals, 80 BPM, D minor / D Dorian. Warm plucked lute and harp arpeggios, intimate low cello drone, gentle misty wind pad, subtle wooden room ambience. Reflective, slightly gritty mercenary guild atmosphere, calm enough for long menu reading, seamless looping ending with unresolved warm D minor chord.
- **中文意图**：傍晚雾港酒馆与委托板，温暖拨弦鲁特琴 + 低音大提琴长音 + 柔和雾气铺底，克制耐听，不抢 UI 注意力。

### 2. `bgm_expedition_prep` — 出征准备面板（循环）
- **参数建议**：Instrumental · ~120 BPM · D minor · 48–64s · Seamless loop
- **English Prompt**：
  > Pre-battle mercenary contract briefing, instrumental only, no vocals, 120 BPM, D minor. Driving yet restrained plucked string ostinato, soft marching frame-drum pulse, muted low brass pedal, crisp parchment tension. Focused tactical anticipation before deploying squads, seamless loop.
- **中文意图**：出征契约确认界面，D 小调持续低音短句 + 轻柔行军皮鼓律动，营造战前整备的克制紧张感。

### 3. `bgm_battle_standard` — 战斗标准层【锚点母版】（循环）
- **参数建议**：Instrumental · **122 BPM · D minor / D Dorian · 64s** · 生成后先保存此工程作为母版
- **English Prompt**：
  > Gritty dark-fantasy tactical battle theme, instrumental only, no vocals, strictly 122 BPM, D minor / D Dorian, 64 seconds seamless loop. Driving snare and low tom percussion, tight plucked lute/string rhythmic motif, restrained French horn melody, firm cello bassline. Grounded medieval mercenary skirmish feel, heroic yet weathered, clean mix leaving headroom for sword and bow SFX.
- **中文意图**：战斗主力背景乐（锚点母版），122 BPM、D 小调，推进感军鼓/通鼓 + 拨弦动机 + 克制圆号，给武器音效留出中高频空间。

### 4. `bgm_battle_calm` — 战斗低张力层【由母版 Stem 编辑派生】（循环）
- **操作方式**：打开 `bgm_battle_standard` 工程 → **Mute snare, bright percussion, and brass horn stems** → 保留低频鼓点与大提琴/木管铺底，并补充微弱环境感。
- **补充 Prompt（若需要局部重绘）**：
  > Stem edit of the 122 BPM D minor battle track: mute snare drum, sharp percussion, and brass melody. Keep only sparse low heartbeat tom drum, deep cello drone, and distant hollow wooden flute ambience. Quiet, watchful calm before enemies clash, seamless loop.
- **中文意图**：敌人未接战或波次间隙，只留心跳低鼓、大提琴长音与稀疏木管呼吸感。

### 5. `bgm_battle_intense` — 战斗高张力层【由母版 Stem 编辑派生】（循环）
- **操作方式**：打开 `bgm_battle_standard` 工程 → **Add double war-drums, brass fifths, tense tremolo high strings, and haunting low mist-choir stem**。
- **补充 Prompt（若需要局部重绘）**：
  > Stem edit of the 122 BPM D minor battle track: escalate intensity for final wave climax. Add heavy double war-drums, punchy low brass fifths, tense trembling high strings ostinato, and a distant haunting low wordless mist-choir pad. Urgent siege atmosphere while staying tightly locked to 122 BPM D minor, seamless loop.
- **中文意图**：最终波 / 基地血量告急时切入，双战鼓 + 铜管五度 + 高音弦乐颤音 + 远景无词低沉合唱，压迫感拉满。

### 6. `stinger_victory` — 胜利短曲（单次 One-Shot）
- **参数建议**：Instrumental · ~4.5s · D major · Non-looping
- **English Prompt**：
  > Short triumphant medieval fantasy victory stinger, 4.5 seconds, instrumental only, no vocals, bright D major resolution. Punchy brass fanfare chord (D-F#-A-D), crisp timpani roll hit, sparkling harp/chime decay tail fading cleanly to silence.
- **中文意图**：明快的 D 大调铜管凯旋号角 + 竖琴/钟铃余韵尾音，4.5 秒自然衰减至静音。

### 7. `stinger_defeat` — 失败短曲（单次 One-Shot）
- **参数建议**：Instrumental · ~4.0s · D minor · Non-looping
- **English Prompt**：
  > Short sombre dark-fantasy defeat stinger, 4 seconds, instrumental only, no vocals, D minor. Descending solo cello line into low muffled horn and single deep distant drum thud, fading cleanly to silence. Heavy, dignified mercenary loss.
- **中文意图**：沉重而克制的大提琴下行落音 + 弱音圆号 + 单记低鼓，4 秒自然衰减至静音。

---

## 三、一键导入命令（`tools/import_flow_bgm.py`）

将 Google Flow 导出的 `.wav` / `.mp3` / `.ogg` 放到任意临时目录后运行：

```powershell
# 循环曲目（建议加 --crossfade 2.0 做等功率无缝循环）
python tools/import_flow_bgm.py --id bgm_title_hub       --input path/to/title_hub.wav       --trim-start 0 --duration 64 --crossfade 2.0
python tools/import_flow_bgm.py --id bgm_expedition_prep --input path/to/expedition_prep.wav --trim-start 0 --duration 48 --crossfade 2.0
python tools/import_flow_bgm.py --id bgm_battle_standard --input path/to/battle_std.wav      --trim-start 0 --duration 64 --crossfade 2.0
python tools/import_flow_bgm.py --id bgm_battle_calm     --input path/to/battle_calm.wav     --trim-start 0 --duration 64 --crossfade 2.0
python tools/import_flow_bgm.py --id bgm_battle_intense  --input path/to/battle_intense.wav  --trim-start 0 --duration 64 --crossfade 2.0

# 单次短曲（不需要 crossfade）
python tools/import_flow_bgm.py --id stinger_victory     --input path/to/victory.wav         --trim-start 0 --duration 4.5
python tools/import_flow_bgm.py --id stinger_defeat      --input path/to/defeat.wav          --trim-start 0 --duration 4.0
```

脚本会自动完成：
1. `ffmpeg` 解码并裁剪（可选 `--trim-start` / `--duration`）
2. 可选等功率环形交叉淡化（消除循环接缝爆音）
3. `loudnorm=I=-14:TP=-1.5:LRA=11` 响度标准化
4. 输出 `44.1 kHz` 立体声 OGG Vorbis 到 `assets/audio/bgm/<id>.ogg`
5. 自动将 `data/audio.json` 对应条目的 `"source"` 更新为 `"google_flow"`

---

## 四、SynthID 与合规披露说明

- **SynthID 水印**：Google Flow Music（Lyria 4）生成的音频默认嵌入不可听 **SynthID** 数字水印；使用 `ffmpeg` 响度标准化与 OGG Vorbis 转码不会破坏其合法来源标识。**请勿尝试去除或混淆水印。**
- **商业/发布披露**：对外发布（Steam / itch.io / 演示视频）前，建议保留原始工程 ID、生成日期与 `data/audio.json` 中的 `"source": "google_flow"` 字段，并在商店页或 Credits 中按平台规范披露 AI 辅助生成配乐。
- **版权与核验**：确认当前 Google Flow 订阅条款允许游戏内嵌与分发，并避免在 Prompt 中提及真实作曲家或受版权保护的游戏原声名称。
