# HUD Art Asset Specification — Dark-Mist Forged-Iron & Aged-Parchment

> Generator script: `tools/gen_hud_art.gd` (`SceneTree` headless)  
> Output directory: `res://assets/art/ui/` (`d:\Work\SimpleGame\assets\art\ui\`)  
> Regenerate command:
> ```powershell
> D:\Godot_v4.7\Godot_v4.7-stable_win64_console.exe --headless --path d:\Work\SimpleGame --script tools/gen_hud_art.gd
> ```

---

## 1. Asset Inventory & 9-Slice Metrics

All 9-slice textures are generated with **100% uniform stretch bands** between patch margins, **fully opaque (`alpha = 255`) forged-iron rims / gold rivets / `#14101C` ink outlines**, and **semi-transparent dark-slate interiors (`alpha = 198–234`)** for immediate readability over terrain with crisp pixel corners.

| File (`res://assets/art/ui/...`) | Size | Safe Patch Margins (L, T, R, B) | Stretchable Center | Recommended `content_margin` (L, T, R, B) | Center RGBA (approx.) | Intended Use |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| `hud_panel_9slice.png` | `24×24` | `6, 6, 6, 6` | `12×12` (`x:6..17, y:6..17`) | `6, 5, 6, 6` | `(20, 18, 30, 216)` / `#15121E @ 85%` | Top bar, modals, selection panel, checklist, tooltip |
| `hud_capsule_9slice.png` | `24×24` | `6, 6, 6, 6` | `12×12` (`x:6..17, y:6..17`) | `7, 4, 7, 4` | `(17, 14, 24, 214)` / `#110E19 @ 84%` | Floating resource bar, wave preview pill, compact HUD strips |
| `hud_btn_normal.png` | `24×24` | `5, 5, 5, 5` | `14×14` (`x:5..18, y:5..18`) | `6, 3, 6, 4` | `(37, 33, 52, 224)` / `#262234 @ 88%` | Default button / inactive tab / core action bar button |
| `hud_btn_hover.png` | `24×24` | `5, 5, 5, 5` | `14×14` (`x:5..18, y:5..18`) | `6, 3, 6, 4` | `(57, 49, 73, 229)` / `#39324A @ 90%` | Hover & focus state (`#F5D46B`/`#D9A441` gold rim highlight) |
| `hud_btn_pressed.png` | `24×24` | `5, 5, 5, 5` | `14×14` (`x:5..18, y:5..18`) | `6, 4, 6, 3` | `(29, 23, 39, 234)` / `#1D1827 @ 92%` | Pressed / active toggle / active tab (inverted sunken bevel) |
| `hud_btn_disabled.png` | `24×24` | `5, 5, 5, 5` | `14×14` (`x:5..18, y:5..18`) | `6, 3, 6, 4` | `(22, 20, 30, 198)` / `#17151E @ 78%` | Disabled / unavailable action buttons |
| `hud_card_normal.png` | `28×28` | `5, 5, 5, 5` | `18×18` (`x:5..22, y:5..22`) | `5, 6, 5, 5` | `(23, 20, 34, 219)` / `#181523 @ 86%` | Unlocked & affordable unit recruitment card (bottom bar) |
| `hud_card_locked.png` | `28×28` | `5, 5, 5, 5` | `18×18` (`x:5..22, y:5..22`) | `5, 6, 5, 5` | `(18, 16, 26, 198)` / `#12101A @ 78%` | Locked / unaffordable / cooldown recruitment card |
| `hud_icons.png` | `192×16` | N/A (atlas) | `12 × (16×16)` cells | N/A | Transparent bg (`#14101C` 1px outline) | HUD stat, button, and utility icons |

### Silhouette & State Visual Notes
- **`hud_panel_9slice.png`**: 2px chamfered medieval corners, cool forged-iron bevel lit from top-left (`#756F86` → `#544E63` → `#39324A`), recessed `#14101C` inner contour, subtle inner top-left highlight, and 4 symmetric `2×2` antique-gold corner rivets (`#F5D46B`/`#D9A441`/`#B38229`).
- **`hud_capsule_9slice.png`**: Rounded pill corners (6px radius contour), slim forged-iron rim, antique-gold top/bottom inner hairline trim with gold end-cap clasps, ultra-clean floating silhouette.
- **`hud_btn_*.png`**: Identical `24×24` 1px-chamfered footprint across all 4 states so hover/press/disable transitions produce **zero layout jitter**. `pressed` shifts `content_margin_top` +1px and `content_margin_bottom` -1px to match the sunken bevel.
- **`hud_card_*.png`**: Identical `28×28` footprint; `normal` features a gleaming gold header bar (`y:1..3`) with top corner finials and bottom bronze-pinned rivets; `locked` shifts header trim and frame to tarnished bronze/cold iron so locked vs unlocked states read cleanly without heavy dimming.

---

## 2. Icon Atlas Coordinates (`hud_icons.png`, `192×16`)

Layout: **12 columns × 1 row**, each cell `16×16`, 1px `#14101C` outline strictly inside cell bounds (matches `assets/art/vfx/projectiles.png` single-row atlas convention).

| Index | Name | Region Rect `(x, y, w, h)` | Visual Motif | Suggested `battle_hud.gd` Binding |
| :---: | :--- | :---: | :--- | :--- |
| `0` | `gold` | `(0, 0, 16, 16)` | Gleaming medieval gold coin with embossed diamond | Gold resource & stipend (`_stat_l1`, promo cost) |
| `1` | `pop` | `(16, 0, 16, 16)` | Soldier kettle helm & player-blue surcoat bust | Population cap (`_stat_l1` used/max) |
| `2` | `base_hp` | `(32, 0, 16, 16)` | Faceted crimson heart with specular glint | Base HP (`_stat_l1`) |
| `3` | `rank_star` | `(48, 0, 16, 16)` | Symmetric 5-pointed faceted antique-gold star | Reputation rank / fame / victory stars |
| `4` | `wave_horn` | `(64, 0, 16, 16)` | Curved brass warhorn with radiating call ticks | Wave counter & `_wave_panel` preview header |
| `5` | `pause` | `(80, 0, 16, 16)` | Two balanced beveled parchment/gold bars | `_btn_pause` |
| `6` | `guild` | `(96, 0, 16, 16)` | Gold-rimmed player-blue shield with upward chevron | `_btn_guild` ("协会") |
| `7` | `support` | `(112, 0, 16, 16)` | Rolled aged-parchment charter scroll + crimson wax seal | `_btn_support` ("支援") |
| `8` | `route` | `(128, 0, 16, 16)` | Crossroads wooden signpost with mist-teal arrow tips | `_btn_route` ("切路") |
| `9` | `dock_pin` | `(144, 0, 16, 16)` | Angled antique-gold & steel thumbtack pushpin | Panel pin / dock toggle (Wave B) |
| `10` | `collapse` | `(160, 0, 16, 16)` | Gold anchor bar with crisp upward fold chevron | Panel / checklist collapse toggle (Wave B) |
| `11` | `settings` | `(176, 0, 16, 16)` | Symmetric 8-tooth forged-steel & brass cogwheel | Pause menu Settings / options icon |

---

## 3. Color Palette Mapping

Harmonized directly with `assets/art/palette_master.json` (`dark_mist_master_36`) and `ui/theme/app_theme.gd`:

| Role | Hex Codes | Source Reference |
| :--- | :--- | :--- |
| Ink Outline & Deep Void | `#14101C`, `#0C0A12` | `palette_master.outline_hex`, `AppTheme.BG_HEADER` |
| Interior Slate Fills | `#15121E` (panel, 85%), `#110E19` (capsule, 84%), `#262234` (btn, 88%), `#39324A` (hover, 90%), `#1D1827` (pressed, 92%), `#17151E` (disabled, 78%), `#181523` (card, 86%), `#12101A` (locked, 78%) | `AppTheme.BG_DARK` / `BG_BUTTON*` |
| Forged-Iron Rim Ramp | `#23202E`, `#39324A`, `#544E63`, `#756F86`, `#9AA0B0` | `AppTheme.BORDER_MUTED` + cool bevel ramp |
| Steel Accents (icons) | `#343B46`, `#545C68`, `#8894A4`, `#B8C2CC`, `#E2E8F0` | `palette_master` L2 steel |
| Antique Gold & Bronze | `#3A2B22`, `#5E4427`, `#7F5A1C`, `#B38229`, `#D9A441`, `#F5D46B` | `palette_master` L2 gold, `AppTheme.BORDER_GOLD*` |
| Tarnished Locked Metals | `#201D2A`, `#2E2A38`, `#3E384A`, `#534B5E`, `#38302B`, `#4E4239`, `#695849` | `AppTheme` disabled `#2E2A38` family |
| Aged Parchment & Wood | `#9A8A6E`, `#C9B790`, `#E8D5A9`, `#FFF3CC`, `#5E4427`, `#8A6840`, `#B08B5B` | `AppTheme.TEXT_GOLD`, `palette_master` L1 wood |
| Semantic Icon Accents | Blue `#1F3F66/#3B75B8/#7AB6EB` · Crimson `#5E1A20/#B83B3B/#E86F64` · Mist Teal `#1E3336/#4E8F85/#9CE3D4` | `palette_master` `key_swap_tones` |

---

## 4. Wave B Integration Guidelines

### Pixel-Crisp Texture Filtering
- Keep `texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST` on root HUD controls (or configure `.import` `compress/mode=0` lossless & mipmaps off) so 9-slice borders, rivets, and `16×16` icons stay razor-sharp at all resolutions (`640×360` base, scaled PC & Android).

### Recommended `StyleBoxTexture` Factory (`AppTheme` in Wave B)
```gdscript
static func make_tex_style(path: String, margin: int, content_l: float, content_t: float, content_r: float, content_b: float) -> StyleBoxTexture:
	var tex := load(path) as Texture2D
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_top = margin
	sb.texture_margin_right = margin
	sb.texture_margin_bottom = margin
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = content_l
	sb.content_margin_top = content_t
	sb.content_margin_right = content_r
	sb.content_margin_bottom = content_b
	return sb
```

### Alpha Modulation Recommendation (`self_modulate` vs Separate Backing / Shader Mask)
> **Important:** Do **not** lower `NinePatchRect.self_modulate.a` or `StyleBoxTexture.modulate_color.a` directly to make HUD backgrounds more translucent — doing so dims the forged-iron rim, `#14101C` ink outline, and antique-gold corner rivets equally, washing out contrast against bright terrain.

Every panel, capsule, button, and card intentionally separates border vs. interior alpha in the PNG itself:
- **Border / bevel / rivet / outline pixels:** strictly `alpha == 255` (`1.0`).
- **Interior background pixels:** strictly `alpha <= 234` (`<= 0.92`).

Wave B therefore has three clean options:
1. **Default (zero extra nodes/shaders):** Use `StyleBoxTexture` directly at `modulate_color = Color.WHITE`. The baked `78%–92%` interior opacity already gives dark-mist translucency while keeping rims crisp.
2. **Dynamic opacity slider via layered backing (simplest):** Set `sb.draw_center = false` on the `StyleBoxTexture` (border-only 9-slice) over a `StyleBoxFlat` translucent dark fill (`Color(0.082, 0.071, 0.118, user_alpha)`). This lets Wave B modulate interior alpha independently from `0.0` to `1.0` with zero rim degradation.
3. **Dynamic opacity slider via CanvasItem shader:** Multiply `COLOR.a` by `bg_alpha_mult` only when `tex_sample.a < 0.95` (interior mask), leaving `tex_sample.a >= 0.95` (rim/rivets/ink) untouched at `1.0`.

### Icon Atlas Extraction Helper
```gdscript
static func make_hud_icon(index: int) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = load("res://assets/art/ui/hud_icons.png") as Texture2D
	at.region = Rect2(index * 16, 0, 16, 16)
	return at
```

### Suggested `battle_hud.gd` Style Mapping
- `_top_bar`: `hud_panel_9slice.png` (or `hud_capsule_9slice.png` for floating sleek bar in Wave B)
- `_wave_panel`: `hud_capsule_9slice.png` with `wave_horn` icon (`index 4`)
- `_selection_panel`, `_checklist_panel`, `_tooltip_panel`, modals: `hud_panel_9slice.png`
- Core action bar (`_btn_pause`, `_btn_guild`, `_btn_support`, `_btn_route`) & modal buttons: `hud_btn_normal` / `hud_btn_hover` / `hud_btn_pressed` / `hud_btn_disabled` paired with icons `5, 6, 7, 8`
- Recruitment cards (`card_buttons`): `hud_card_normal.png` when `unlocked && can_afford` (swap `hover`/`pressed` to subtle `modulate` or `hud_btn_hover`), `hud_card_locked.png` when locked or on cooldown — avoid harsh `modulate` darkening on top of `hud_card_locked.png` since its metal ramp is already desaturated.
- Note on `hud_icons.png`: Icons `gold (0)`, `pop (1)`, `base_hp (2)`, `rank_star (3)` work cleanly at native `16×16` (`1×`) inside `640×360` HUD rows alongside `8–9px` pixel font.
