---
name: simplegame-gemini-media-pipeline
description: >-
  Produces SimpleGame production BGM/stingers via gemini-api music (Lyria 4)
  with tools/import_flow_bgm.py and 64x64 framed pixel-art portraits via
  gemini-api image (Nano Banana 3) using stdlib + ffmpeg. Use when replacing
  prototype music, retrying blocked audio prompts, generating new character
  portraits, or importing external Flow audio on Windows PowerShell 5.1.
---

# SimpleGame Gemini 媒体生产管线（BGM & 人物头像）

> 中间原稿统一写入已忽略的 `tools/art_raw/`（严禁提交 Git）；本机 Python 无 `Pillow`，图像缩放统一走 `ffmpeg`。

## 1. BGM / Stinger 生成与导入（Lyria 4）
1. 先检查认证与工具：`gemini-api whoami` 与 `Get-Command ffmpeg`。
2. 参照 `Docs/audio_google_flow_prompts.md` 提示词生成至 `tools/art_raw/flow_bgm/<id>.mp3`：
   ```powershell
   gemini-api music "<instrumental prompt, key, BPM, seamless loop>" --out "tools\art_raw\flow_bgm\bgm_battle_standard.mp3" -o json
   ```
3. **常见异常处理**：
   - 若返回 `400 recitation`（版权/复述拦截）：保留调式（D minor）与 BPM，改写为纯描述性原创配器/氛围词（避免套话与疑似曲名关键词）后重试。
   - 若短曲（Stinger）生成过长（如 >10s）：先用 `ffmpeg` 裁剪并做尾部淡出，再交给导入脚本：
     ```powershell
     ffmpeg -y -hide_banner -loglevel error -i "tools\art_raw\flow_bgm\stinger_defeat.mp3" -t 4.5 -af "afade=t=out:st=3.2:d=1.3" "tools\art_raw\flow_bgm\stinger_defeat_trim.wav"
     ```
4. 查验时长（`ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 <file>`）后，统一调用 `tools/import_flow_bgm.py`（`-14 LUFS` 标准化 + 44.1 kHz OGG Vorbis + 自动写 `source=google_flow`）：
   - 循环曲加 `--crossfade 2.0`（如 `--duration 62` 或 `64`）；
   - 短曲不加 `--crossfade`。

## 2. 核心人物 `64×64` 像素头像（Nano Banana 3 + `ffmpeg`）
1. 生成 `1:1` 暗底半身像 JPG 至 `tools/art_raw/portraits/<id>.jpg`（提示词明确居中、纯深色背景、`no text, no watermark`）：
   ```powershell
   gemini-api image "<character bust prompt>" --aspect-ratio "1:1" --image-size "1K" --output-mime-type "image/jpeg" --out "tools\art_raw\portraits\kyle.jpg"
   ```
2. 使用 `ffmpeg`（`scale=60:60:flags=area` + raw RGBA）配合纯 Python 写入 `64×64` PNG 并加装 `2px` 深铁古铜斜角框至 `assets/art/portraits/<id>.png`（参考 `tools/gen_portraits.py`；若 API 不可用可加 `--fallback-only`）。
3. 抽检至少 2–3 张成图确认构图与色温统一。

## 3. 缓存刷新与验收
1. 必须执行 `D:\Godot_v4.7\Godot_v4.7-stable_win64_console.exe --headless --path . --import --quit` 刷新 `.godot/imported/`。
2. 运行 `& "D:\Godot_v4.7\Godot_v4.7-stable_win64_console.exe" --headless --path . --script tests/test_audio.gd` 与 `tests/test_v13a_immersion.gd`。
3. 确认 `git status --short` 未包含 `tools/art_raw/`。
