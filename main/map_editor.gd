extends Control

const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const TerrainDefsScript := preload("res://sim/terrain_defs.gd")
const MapRendererScript := preload("res://view/map_renderer.gd")

enum EditMode { TERRAIN, ROUTE, ECON_NODE }

const ECON_KIND_LABELS := {
	"star_lighthouse": "星灯塔",
	"salt_warehouse": "盐仓",
	"tide_caravan": "渡船",
	"soul_furnace": "魂炉",
}
const ECON_KIND_COLORS := {
	"star_lighthouse": Color("#6CE6DC"),
	"salt_warehouse": Color("#F5D46B"),
	"tide_caravan": Color("#9CE3D4"),
	"soul_furnace": Color("#E86F64"),
}

const VIEW_W := 640.0
const VIEW_H := 360.0
const TOP_H := 32.0
const BOTTOM_H := 20.0
const PANEL_W := 208.0
const DEFAULT_CP_RADIUS := 85.0
const MIN_CP_RADIUS := 35.0
const MAX_CP_RADIUS := 180.0

var map: MapData
var terrain_defs: RefCounted
var map_paths: Array = []
var map_index: int = 0
var levels: Array = []
var validation_errors: Array = []
var palette: Array = []
var selected_terrain: String = "."
var brush_size: int = 1
var edit_mode: int = EditMode.TERRAIN
var selected_enemy_spawn_id: String = ""
var selected_checkpoint_index: int = -1
var selected_econ_kind: String = "star_lighthouse"
var selected_econ_node_id: String = ""
var hover_cell: Vector2i = Vector2i(-1, -1)
var view_zoom: float = 1.0
var view_center: Vector2 = Vector2(800, 450)
var world_rect: Rect2 = Rect2(0.0, TOP_H, VIEW_W - PANEL_W - 2.0, VIEW_H - TOP_H - BOTTOM_H)
var painting: bool = false
var erasing: bool = false
var panning: bool = false
var drag_marker: Dictionary = {}
var last_paint_cell: Vector2i = Vector2i(-999, -999)
var message: String = ""

var _header: PanelContainer
var _tool_panel: PanelContainer
var _bottom_bar: PanelContainer
var _canvas_host: Control
var _map_renderer: Node2D
var _overlay: _MarkerOverlay
var _hint_lbl: Label
var _map_title_lbl: Label
var _mode_terrain_btn: Button
var _mode_route_btn: Button
var _mode_econ_btn: Button
var _terrain_section: VBoxContainer
var _route_section: VBoxContainer
var _econ_section: VBoxContainer
var _econ_kind_buttons: Dictionary = {}
var _econ_list_box: VBoxContainer
var _econ_info_lbl: Label
var _econ_name_edit: LineEdit
var _econ_cue_cap_edit: LineEdit
var _econ_cue_lost_edit: LineEdit
var _tile_info_lbl: Label
var _tile_swatch: ColorRect
var _enemy_routes_box: VBoxContainer
var _cp_info_lbl: Label
var _hover_lbl: Label
var _status_lbl: Label
var _errors_box: VBoxContainer
var _levels_lbl: Label
var _brush_lbl: Label
var _palette_buttons: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = AppThemeScript.get_theme()
	terrain_defs = TerrainDefsScript.new()
	palette = terrain_defs.as_array()
	_build_ui()
	_relayout()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_relayout):
		get_viewport().size_changed.connect(_relayout)
	_scan_maps()
	if not map_paths.is_empty():
		_load_map(String(map_paths[0]))


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = AppThemeScript.BG_DARK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# World viewport clipping container hosting MapRenderer (TileMapLayer) + marker overlay
	_canvas_host = Control.new()
	_canvas_host.position = world_rect.position
	_canvas_host.size = world_rect.size
	_canvas_host.clip_contents = true
	_canvas_host.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_host.gui_input.connect(_on_canvas_gui_input)
	_canvas_host.mouse_exited.connect(func() -> void:
		hover_cell = Vector2i(-1, -1)
		_refresh_hover_label()
		if _overlay != null:
			_overlay.queue_redraw()
	)
	add_child(_canvas_host)

	_map_renderer = MapRendererScript.new()
	_map_renderer.name = "EditorMapRenderer"
	_canvas_host.add_child(_map_renderer)

	_overlay = _MarkerOverlay.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.editor = self
	_canvas_host.add_child(_overlay)

	# Top bar
	_header = PanelContainer.new()
	_header.position = Vector2(0.0, 0.0)
	_header.size = Vector2(VIEW_W, TOP_H)
	AppThemeScript.apply_panel_frame(_header, AppThemeScript.BORDER_MUTED)
	add_child(_header)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 6)
	_header.add_child(hrow)
	var title := Label.new()
	title.text = "地图编辑器"
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	hrow.add_child(title)
	_hint_lbl = Label.new()
	_hint_lbl.add_theme_font_size_override("font_size", 8)
	_hint_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_lbl.clip_text = true
	hrow.add_child(_hint_lbl)
	_map_title_lbl = Label.new()
	_map_title_lbl.add_theme_font_size_override("font_size", 8)
	_map_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	hrow.add_child(_map_title_lbl)

	# Bottom hover readout bar
	_bottom_bar = PanelContainer.new()
	_bottom_bar.position = Vector2(0.0, VIEW_H - BOTTOM_H)
	_bottom_bar.size = Vector2(VIEW_W - PANEL_W - 2.0, BOTTOM_H)
	var bb_sb := AppThemeScript.make_panel_style(AppThemeScript.BG_HEADER, AppThemeScript.BORDER_MUTED, 1, 0)
	bb_sb.content_margin_left = 6.0
	bb_sb.content_margin_right = 6.0
	bb_sb.content_margin_top = 1.0
	bb_sb.content_margin_bottom = 1.0
	_bottom_bar.add_theme_stylebox_override("panel", bb_sb)
	add_child(_bottom_bar)
	_hover_lbl = Label.new()
	_hover_lbl.add_theme_font_size_override("font_size", 8)
	_hover_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	_hover_lbl.clip_text = true
	_hover_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bottom_bar.add_child(_hover_lbl)

	# Right tool panel (scrollable so nothing clips at 640x360)
	_tool_panel = PanelContainer.new()
	_tool_panel.position = Vector2(VIEW_W - PANEL_W, TOP_H)
	_tool_panel.size = Vector2(PANEL_W, VIEW_H - TOP_H)
	AppThemeScript.apply_panel_frame(_tool_panel, AppThemeScript.BORDER_GOLD)
	add_child(_tool_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 3)
	_tool_panel.add_child(outer_vbox)

	# Mode switcher
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 3)
	outer_vbox.add_child(mode_row)
	_mode_terrain_btn = Button.new()
	_mode_terrain_btn.name = "ModeTerrainButton"
	_mode_terrain_btn.text = "地形 [1]"
	_mode_terrain_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_terrain_btn.custom_minimum_size = Vector2(0.0, 22.0)
	_mode_terrain_btn.add_theme_font_size_override("font_size", 8)
	AppThemeScript.apply_btn_icon(_mode_terrain_btn, AppThemeScript.ICON_EDITOR_BRUSH, 12)
	_mode_terrain_btn.pressed.connect(func() -> void: set_edit_mode(EditMode.TERRAIN))
	mode_row.add_child(_mode_terrain_btn)
	_mode_route_btn = Button.new()
	_mode_route_btn.name = "ModeRouteButton"
	_mode_route_btn.text = "敌线 [2]"
	_mode_route_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_route_btn.custom_minimum_size = Vector2(0.0, 22.0)
	_mode_route_btn.add_theme_font_size_override("font_size", 8)
	AppThemeScript.apply_btn_icon(_mode_route_btn, AppThemeScript.ICON_EDITOR_ROUTE, 12)
	_mode_route_btn.pressed.connect(func() -> void: set_edit_mode(EditMode.ROUTE))
	mode_row.add_child(_mode_route_btn)
	_mode_econ_btn = Button.new()
	_mode_econ_btn.name = "ModeEconButton"
	_mode_econ_btn.text = "据点 [3]"
	_mode_econ_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_econ_btn.custom_minimum_size = Vector2(0.0, 22.0)
	_mode_econ_btn.add_theme_font_size_override("font_size", 8)
	_mode_econ_btn.pressed.connect(func() -> void: set_edit_mode(EditMode.ECON_NODE))
	mode_row.add_child(_mode_econ_btn)

	var panel_scroll := ScrollContainer.new()
	panel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vbox.add_child(panel_scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	panel_scroll.add_child(vbox)

	# --- Terrain Section ---
	_terrain_section = VBoxContainer.new()
	_terrain_section.add_theme_constant_override("separation", 3)
	vbox.add_child(_terrain_section)

	var pal_lbl := Label.new()
	pal_lbl.text = "地形调色板"
	pal_lbl.add_theme_font_size_override("font_size", 8)
	pal_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_terrain_section.add_child(pal_lbl)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	_terrain_section.add_child(grid)
	for entry in palette:
		var ch := String(entry.get("char", "."))
		var btn := Button.new()
		btn.text = "%s [%s]" % [String(entry.get("name_cn", ch)).left(4), ch]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 18.0)
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 8)
		btn.pressed.connect(func() -> void:
			selected_terrain = ch
			_refresh_palette()
		)
		grid.add_child(btn)
		_palette_buttons[ch] = btn

	# Selected tile property inspector card
	var prop_card := PanelContainer.new()
	var psb := AppThemeScript.make_panel_style(Color(0.07, 0.06, 0.10, 0.92), AppThemeScript.BORDER_MUTED, 1, 2)
	psb.content_margin_left = 4.0
	psb.content_margin_right = 4.0
	psb.content_margin_top = 3.0
	psb.content_margin_bottom = 3.0
	prop_card.add_theme_stylebox_override("panel", psb)
	_terrain_section.add_child(prop_card)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 5)
	prop_card.add_child(prow)
	_tile_swatch = ColorRect.new()
	_tile_swatch.custom_minimum_size = Vector2(12.0, 28.0)
	_tile_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(_tile_swatch)
	_tile_info_lbl = Label.new()
	_tile_info_lbl.name = "TilePropertyLabel"
	_tile_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tile_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tile_info_lbl.add_theme_font_size_override("font_size", 8)
	_tile_info_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	prow.add_child(_tile_info_lbl)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 4)
	_terrain_section.add_child(brow)
	_brush_lbl = Label.new()
	_brush_lbl.add_theme_font_size_override("font_size", 8)
	_brush_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(_brush_lbl)
	var b_dec := Button.new()
	b_dec.text = "-"
	b_dec.custom_minimum_size = Vector2(22.0, 18.0)
	b_dec.pressed.connect(func() -> void:
		brush_size = maxi(1, brush_size - 1)
		_refresh_status()
	)
	brow.add_child(b_dec)
	var b_inc := Button.new()
	b_inc.text = "+"
	b_inc.custom_minimum_size = Vector2(22.0, 18.0)
	b_inc.pressed.connect(func() -> void:
		brush_size = mini(5, brush_size + 1)
		_refresh_status()
	)
	brow.add_child(b_inc)

	# --- Enemy Route Section ---
	_route_section = VBoxContainer.new()
	_route_section.add_theme_constant_override("separation", 3)
	_route_section.visible = false
	vbox.add_child(_route_section)

	var r_lbl := Label.new()
	r_lbl.text = "敌方路线编辑（Team 1）"
	r_lbl.add_theme_font_size_override("font_size", 8)
	r_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_route_section.add_child(r_lbl)

	_enemy_routes_box = VBoxContainer.new()
	_enemy_routes_box.add_theme_constant_override("separation", 2)
	_route_section.add_child(_enemy_routes_box)

	var r_mgmt := HBoxContainer.new()
	r_mgmt.add_theme_constant_override("separation", 3)
	_route_section.add_child(r_mgmt)
	var add_route_btn := Button.new()
	add_route_btn.text = "+ 新增敌线"
	add_route_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_route_btn.custom_minimum_size = Vector2(0.0, 20.0)
	add_route_btn.add_theme_font_size_override("font_size", 8)
	add_route_btn.pressed.connect(add_enemy_route)
	r_mgmt.add_child(add_route_btn)
	var del_route_btn := Button.new()
	del_route_btn.text = "- 删除敌线"
	del_route_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del_route_btn.custom_minimum_size = Vector2(0.0, 20.0)
	del_route_btn.add_theme_font_size_override("font_size", 8)
	del_route_btn.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	del_route_btn.pressed.connect(remove_selected_enemy_route)
	r_mgmt.add_child(del_route_btn)

	_cp_info_lbl = Label.new()
	_cp_info_lbl.name = "CheckpointInfoLabel"
	_cp_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cp_info_lbl.add_theme_font_size_override("font_size", 8)
	_cp_info_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	_route_section.add_child(_cp_info_lbl)

	var rad_row := HBoxContainer.new()
	rad_row.add_theme_constant_override("separation", 3)
	_route_section.add_child(rad_row)
	var rad_lbl := Label.new()
	rad_lbl.text = "路点半径"
	rad_lbl.add_theme_font_size_override("font_size", 8)
	rad_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rad_row.add_child(rad_lbl)
	var r_dec := Button.new()
	r_dec.text = "-10"
	r_dec.custom_minimum_size = Vector2(30.0, 18.0)
	r_dec.add_theme_font_size_override("font_size", 8)
	r_dec.pressed.connect(func() -> void: adjust_selected_checkpoint_radius(-10.0))
	rad_row.add_child(r_dec)
	var r_inc := Button.new()
	r_inc.text = "+10"
	r_inc.custom_minimum_size = Vector2(30.0, 18.0)
	r_inc.add_theme_font_size_override("font_size", 8)
	r_inc.pressed.connect(func() -> void: adjust_selected_checkpoint_radius(10.0))
	rad_row.add_child(r_inc)

	var cp_btns := HBoxContainer.new()
	cp_btns.add_theme_constant_override("separation", 3)
	_route_section.add_child(cp_btns)
	var undo_cp_btn := Button.new()
	undo_cp_btn.text = "撤销末点"
	undo_cp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	undo_cp_btn.custom_minimum_size = Vector2(0.0, 18.0)
	undo_cp_btn.add_theme_font_size_override("font_size", 8)
	undo_cp_btn.pressed.connect(pop_enemy_checkpoint)
	cp_btns.add_child(undo_cp_btn)
	var clear_cp_btn := Button.new()
	clear_cp_btn.text = "清空路径"
	clear_cp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_cp_btn.custom_minimum_size = Vector2(0.0, 18.0)
	clear_cp_btn.add_theme_font_size_override("font_size", 8)
	clear_cp_btn.pressed.connect(clear_enemy_checkpoints)
	cp_btns.add_child(clear_cp_btn)

	# --- Econ Node Section ---
	_econ_section = VBoxContainer.new()
	_econ_section.add_theme_constant_override("separation", 3)
	_econ_section.visible = false
	vbox.add_child(_econ_section)

	var ec_lbl := Label.new()
	ec_lbl.text = "经济据点（regions.econ_node）"
	ec_lbl.add_theme_font_size_override("font_size", 8)
	ec_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_econ_section.add_child(ec_lbl)

	var kind_grid := GridContainer.new()
	kind_grid.columns = 2
	kind_grid.add_theme_constant_override("h_separation", 2)
	kind_grid.add_theme_constant_override("v_separation", 2)
	_econ_section.add_child(kind_grid)
	for ekind in ["star_lighthouse", "salt_warehouse", "tide_caravan", "soul_furnace"]:
		var kb := Button.new()
		kb.text = String(ECON_KIND_LABELS[ekind])
		kb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kb.custom_minimum_size = Vector2(0.0, 18.0)
		kb.add_theme_font_size_override("font_size", 8)
		var k_val: String = ekind
		kb.pressed.connect(func() -> void:
			selected_econ_kind = k_val
			_refresh_econ_ui()
		)
		kind_grid.add_child(kb)
		_econ_kind_buttons[ekind] = kb

	_econ_list_box = VBoxContainer.new()
	_econ_list_box.add_theme_constant_override("separation", 2)
	_econ_section.add_child(_econ_list_box)

	var ec_mgmt := HBoxContainer.new()
	ec_mgmt.add_theme_constant_override("separation", 3)
	_econ_section.add_child(ec_mgmt)
	var ec_add := Button.new()
	ec_add.text = "+ 新增据点"
	ec_add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ec_add.custom_minimum_size = Vector2(0.0, 20.0)
	ec_add.add_theme_font_size_override("font_size", 8)
	ec_add.pressed.connect(func() -> void:
		if map != null:
			place_econ_node(selected_econ_kind, view_center)
	)
	ec_mgmt.add_child(ec_add)
	var ec_del := Button.new()
	ec_del.text = "- 删除据点"
	ec_del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ec_del.custom_minimum_size = Vector2(0.0, 20.0)
	ec_del.add_theme_font_size_override("font_size", 8)
	ec_del.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	ec_del.pressed.connect(remove_selected_econ_node)
	ec_mgmt.add_child(ec_del)

	var ec_rad := HBoxContainer.new()
	ec_rad.add_theme_constant_override("separation", 3)
	_econ_section.add_child(ec_rad)
	var ec_rlbl := Label.new()
	ec_rlbl.text = "影响半径"
	ec_rlbl.add_theme_font_size_override("font_size", 8)
	ec_rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ec_rad.add_child(ec_rlbl)
	var er_dec := Button.new()
	er_dec.text = "-10"
	er_dec.custom_minimum_size = Vector2(30.0, 18.0)
	er_dec.add_theme_font_size_override("font_size", 8)
	er_dec.pressed.connect(func() -> void: adjust_selected_econ_radius(-10.0))
	ec_rad.add_child(er_dec)
	var er_inc := Button.new()
	er_inc.text = "+10"
	er_inc.custom_minimum_size = Vector2(30.0, 18.0)
	er_inc.add_theme_font_size_override("font_size", 8)
	er_inc.pressed.connect(func() -> void: adjust_selected_econ_radius(10.0))
	ec_rad.add_child(er_inc)

	_econ_info_lbl = Label.new()
	_econ_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_econ_info_lbl.custom_minimum_size = Vector2(180.0, 0.0)
	_econ_info_lbl.add_theme_font_size_override("font_size", 8)
	_econ_info_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	_econ_section.add_child(_econ_info_lbl)

	_econ_name_edit = LineEdit.new()
	_econ_name_edit.placeholder_text = "据点显示名"
	_econ_name_edit.add_theme_font_size_override("font_size", 8)
	_econ_name_edit.text_submitted.connect(func(txt: String) -> void:
		var en := _selected_econ_node()
		if not en.is_empty():
			en["name_cn"] = txt
			_refresh_econ_ui()
			if _overlay != null:
				_overlay.queue_redraw()
	)
	_econ_section.add_child(_econ_name_edit)

	_econ_cue_cap_edit = LineEdit.new()
	_econ_cue_cap_edit.placeholder_text = "夺取/摧毁播报台词"
	_econ_cue_cap_edit.add_theme_font_size_override("font_size", 8)
	_econ_cue_cap_edit.text_submitted.connect(func(txt: String) -> void:
		var en := _selected_econ_node()
		if not en.is_empty():
			en["story_cue_capture"] = txt
	)
	_econ_section.add_child(_econ_cue_cap_edit)

	_econ_cue_lost_edit = LineEdit.new()
	_econ_cue_lost_edit.placeholder_text = "失守/遭劫播报台词"
	_econ_cue_lost_edit.add_theme_font_size_override("font_size", 8)
	_econ_cue_lost_edit.text_submitted.connect(func(txt: String) -> void:
		var en := _selected_econ_node()
		if not en.is_empty():
			en["story_cue_lost"] = txt
	)
	_econ_section.add_child(_econ_cue_lost_edit)

	# --- Actions ---
	var actions := GridContainer.new()
	actions.columns = 2
	actions.add_theme_constant_override("h_separation", 3)
	actions.add_theme_constant_override("v_separation", 2)
	vbox.add_child(actions)
	for pair in [
		["保存 [F5]", _save_map, AppThemeScript.ICON_SAVE],
		["校验 [F8]", _validate_map, -1],
		["重载 [F9]", func() -> void: _load_map(map.source_path) if map != null else null, -1],
		["切图 [Tab]", _next_map, AppThemeScript.ICON_WORLD_MAP],
	]:
		var btn := Button.new()
		btn.text = pair[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 20.0)
		btn.add_theme_font_size_override("font_size", 8)
		if int(pair[2]) >= 0:
			AppThemeScript.apply_btn_icon(btn, int(pair[2]), 11)
		btn.pressed.connect(pair[1])
		actions.add_child(btn)

	var draft_btn := Button.new()
	draft_btn.text = "+ 新建空白草图"
	draft_btn.custom_minimum_size = Vector2(0.0, 20.0)
	draft_btn.add_theme_font_size_override("font_size", 8)
	draft_btn.pressed.connect(create_blank_draft_map)
	vbox.add_child(draft_btn)

	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 8)
	_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	vbox.add_child(_status_lbl)

	var err_lbl := Label.new()
	err_lbl.text = "校验结果"
	err_lbl.add_theme_font_size_override("font_size", 8)
	err_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	vbox.add_child(err_lbl)

	_errors_box = VBoxContainer.new()
	_errors_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_errors_box)

	_levels_lbl = Label.new()
	_levels_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_levels_lbl.add_theme_font_size_override("font_size", 8)
	_levels_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	vbox.add_child(_levels_lbl)

	var back_btn := Button.new()
	back_btn.text = "返回委托 [Esc]"
	back_btn.custom_minimum_size = Vector2(0.0, 20.0)
	back_btn.add_theme_font_size_override("font_size", 8)
	back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://main/level_select.tscn"))
	outer_vbox.add_child(back_btn)

	_refresh_mode_ui()


func _relayout() -> void:
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() and get_viewport() != null else Vector2(VIEW_W, VIEW_H)
	var vw := maxf(VIEW_W, vp.x)
	var vh := maxf(VIEW_H, vp.y)
	world_rect = Rect2(0.0, TOP_H, maxf(240.0, vw - PANEL_W - 2.0), maxf(180.0, vh - TOP_H - BOTTOM_H))
	if _header != null:
		_header.position = Vector2.ZERO
		_header.size = Vector2(vw, TOP_H)
	if _canvas_host != null:
		_canvas_host.position = world_rect.position
		_canvas_host.size = world_rect.size
	if _bottom_bar != null:
		_bottom_bar.position = Vector2(0.0, vh - BOTTOM_H)
		_bottom_bar.size = Vector2(world_rect.size.x, BOTTOM_H)
	if _tool_panel != null:
		_tool_panel.position = Vector2(vw - PANEL_W, TOP_H)
		_tool_panel.size = Vector2(PANEL_W, vh - TOP_H)
	_sync_camera_transform()


func set_edit_mode(mode: int) -> void:
	edit_mode = mode
	painting = false
	erasing = false
	drag_marker = {}
	_refresh_mode_ui()
	_refresh_enemy_routes_ui()
	_refresh_econ_ui()
	if _overlay != null:
		_overlay.queue_redraw()


func _refresh_mode_ui() -> void:
	var is_terrain := edit_mode == EditMode.TERRAIN
	var is_route := edit_mode == EditMode.ROUTE
	var is_econ := edit_mode == EditMode.ECON_NODE
	if _terrain_section != null:
		_terrain_section.visible = is_terrain
	if _route_section != null:
		_route_section.visible = is_route
	if _econ_section != null:
		_econ_section.visible = is_econ
	if _mode_terrain_btn != null:
		_mode_terrain_btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if is_terrain else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if is_terrain else AppThemeScript.BORDER_MUTED,
			2 if is_terrain else 1
		))
	if _mode_route_btn != null:
		_mode_route_btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if is_route else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if is_route else AppThemeScript.BORDER_MUTED,
			2 if is_route else 1
		))
	if _mode_econ_btn != null:
		_mode_econ_btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if is_econ else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if is_econ else AppThemeScript.BORDER_MUTED,
			2 if is_econ else 1
		))
	if _hint_lbl != null:
		if is_terrain:
			_hint_lbl.text = "左画 · 右擦 · 中拖平移 · 滚轮缩放 · 拖基地/出生口"
		elif is_route:
			_hint_lbl.text = "左点空地加路点 · 拖路点/出生口 · 右点删路点 · [/] 调半径"
		else:
			_hint_lbl.text = "左点空地放据点 · 拖动移动 · 右点删除 · [/] 调影响半径"


func format_terrain_properties(ch: String) -> String:
	var entry: Dictionary = _terrain_entry(ch)
	if entry.is_empty():
		return "未知瓦片 [%s]" % ch
	var walkable := bool(entry.get("walkable", false))
	var lines: Array = [
		"%s [%s] · %s" % [String(entry.get("name_cn", ch)), ch, "可通行" if walkable else "不可通行（阻挡）"],
	]
	if walkable:
		lines.append("移速 ×%.2f · 寻路代价 %.2f" % [float(entry.get("speed_mult", 1.0)), float(entry.get("nav_cost", 1.0))])
		var traits: Array = []
		if bool(entry.get("concealment", false)):
			traits.append("隐蔽伏击×1.35")
		if float(entry.get("damage_mult", 1.0)) > 1.0:
			traits.append("高地增伤×%.2f" % float(entry.get("damage_mult", 1.0)))
		if String(entry.get("id", "")) == "bridge":
			traits.append("窄道纵队")
		elif String(entry.get("id", "")) == "swamp":
			traits.append("重装迟滞")
		if not traits.is_empty():
			lines.append("特性：" + " · ".join(PackedStringArray(traits)))
	else:
		lines.append("用途：封堵路径、塑造咽喉与多线绕行")
	return "\n".join(PackedStringArray(lines))


func _terrain_entry(ch: String) -> Dictionary:
	for entry in palette:
		if String(entry.get("char", "")) == ch:
			return entry
	return {}


func _scan_maps() -> void:
	map_paths.clear()
	var dir := DirAccess.open("res://data/maps")
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "":
			if not dir.current_is_dir() and file.ends_with(".json"):
				map_paths.append("res://data/maps/" + file)
			file = dir.get_next()
		dir.list_dir_end()
	map_paths.sort()
	if map_paths.is_empty():
		map_paths = ["res://data/maps/greyhaven_road.json", "res://data/maps/mistmarsh_road.json"]


func _load_map(path: String) -> void:
	map = MapData.load_file(path, terrain_defs)
	map_index = maxi(0, map_paths.find(path))
	view_zoom = 1.0
	view_center = Vector2(map.world_width, map.world_height) * 0.5
	validation_errors.clear()
	_ensure_selected_enemy_spawn()
	_find_levels()
	_map_renderer.load_map(map.to_snapshot())
	_sync_camera_transform()
	_validate_map()
	message = ""
	_refresh_palette()
	_refresh_enemy_routes_ui()
	_refresh_econ_ui()
	_refresh_hover_label()
	_refresh_status()


func _next_map() -> void:
	if map_paths.is_empty():
		return
	map_index = (map_index + 1) % map_paths.size()
	_load_map(String(map_paths[map_index]))


func create_blank_draft_map() -> String:
	var n := 1
	var path := "res://data/maps/draft_custom_%02d.json" % n
	while FileAccess.file_exists(path):
		n += 1
		path = "res://data/maps/draft_custom_%02d.json" % n
	var draft := MapData.new()
	draft.set_terrain_defs(terrain_defs)
	draft.id = "draft_custom_%02d" % n
	draft.name = "Custom Draft %02d" % n
	draft.name_cn = "自定义草图 %02d" % n
	draft.source_path = path
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		message = "无法创建草图文件"
		_refresh_status()
		return ""
	file.store_string(JSON.stringify(draft.to_dict(), "\t"))
	file.close()
	_scan_maps()
	_load_map(path)
	set_edit_mode(EditMode.ROUTE)
	message = "已新建草图：" + path.get_file()
	_refresh_status()
	return path


func _ensure_selected_enemy_spawn() -> void:
	if map == null:
		selected_enemy_spawn_id = ""
		selected_checkpoint_index = -1
		return
	var found := false
	var first_id := ""
	for s in map.spawns:
		if int(s.get("team", 0)) != 1:
			continue
		var sid := String(s.get("id", ""))
		if first_id == "":
			first_id = sid
		if sid == selected_enemy_spawn_id:
			found = true
	if not found:
		selected_enemy_spawn_id = first_id
		selected_checkpoint_index = -1


func _selected_enemy_spawn() -> Dictionary:
	if map == null:
		return {}
	for s in map.spawns:
		if int(s.get("team", 0)) == 1 and String(s.get("id", "")) == selected_enemy_spawn_id:
			return s
	return {}


func _enemy_spawns() -> Array:
	var out: Array = []
	if map == null:
		return out
	for s in map.spawns:
		if int(s.get("team", 0)) == 1:
			out.append(s)
	return out


func _select_enemy_route(spawn_id: String) -> void:
	selected_enemy_spawn_id = spawn_id
	var sp := _selected_enemy_spawn()
	var cps: Array = sp.get("checkpoints", [])
	selected_checkpoint_index = cps.size() - 1 if not cps.is_empty() else -1
	_refresh_enemy_routes_ui()
	if _overlay != null:
		_overlay.queue_redraw()


func add_enemy_route() -> String:
	if map == null:
		return ""
	var idx := _enemy_spawns().size() + 1
	var sid := "enemy_lane_%d" % idx
	var existing := {}
	for s in map.spawns:
		existing[String(s.get("id", ""))] = true
	while existing.has(sid):
		idx += 1
		sid = "enemy_lane_%d" % idx
	var base_pos := Vector2(map.world_width - 140.0, map.world_height * 0.5)
	var base_id := "e_base"
	for b in map.bases:
		if int(b.get("team", 0)) == 1:
			base_pos = b.get("pos", base_pos)
			base_id = String(b.get("id", "e_base"))
			break
	var y_off := ((idx % 3) - 1) * 140.0
	var sp_pos := Vector2(clampf(base_pos.x - 80.0, 40.0, map.world_width - 40.0), clampf(base_pos.y + y_off, 60.0, map.world_height - 60.0))
	var rally_pos := Vector2(clampf(sp_pos.x - 100.0, 40.0, map.world_width - 40.0), sp_pos.y)
	var new_spawn := {
		"id": sid,
		"team": 1,
		"base": base_id,
		"pos": sp_pos,
		"has_rally": true,
		"rally": rally_pos,
		"checkpoints": [],
		"name": "Enemy Lane %d" % idx,
		"name_cn": "敌路 %d" % idx,
	}
	map.spawns.append(new_spawn)
	map.spawn_by_id[sid] = new_spawn
	selected_enemy_spawn_id = sid
	selected_checkpoint_index = -1
	message = "已新增敌线：" + sid
	_refresh_enemy_routes_ui()
	_refresh_status()
	if _overlay != null:
		_overlay.queue_redraw()
	return sid


func remove_selected_enemy_route() -> bool:
	if map == null:
		return false
	if _enemy_spawns().size() <= 1:
		message = "至少保留 1 条敌方出生线"
		_refresh_status()
		return false
	for i in range(map.spawns.size()):
		var s: Dictionary = map.spawns[i]
		if int(s.get("team", 0)) == 1 and String(s.get("id", "")) == selected_enemy_spawn_id:
			map.spawn_by_id.erase(selected_enemy_spawn_id)
			map.spawns.remove_at(i)
			message = "已删除敌线：" + selected_enemy_spawn_id
			_ensure_selected_enemy_spawn()
			_refresh_enemy_routes_ui()
			_refresh_status()
			if _overlay != null:
				_overlay.queue_redraw()
			return true
	return false


func append_enemy_checkpoint(world_pos: Vector2, radius: float = DEFAULT_CP_RADIUS) -> int:
	var sp := _selected_enemy_spawn()
	if sp.is_empty():
		return -1
	var cps: Array = sp.get("checkpoints", [])
	var clamped := Vector2(clampf(world_pos.x, 20.0, map.world_width - 20.0), clampf(world_pos.y, 20.0, map.world_height - 20.0))
	cps.append({"pos": clamped, "radius": clampf(radius, MIN_CP_RADIUS, MAX_CP_RADIUS)})
	sp["checkpoints"] = cps
	selected_checkpoint_index = cps.size() - 1
	message = "已添加路点 #%d" % (selected_checkpoint_index + 1)
	_refresh_enemy_routes_ui()
	_refresh_status()
	if _overlay != null:
		_overlay.queue_redraw()
	return selected_checkpoint_index


func adjust_selected_checkpoint_radius(delta: float) -> bool:
	var sp := _selected_enemy_spawn()
	if sp.is_empty():
		return false
	var cps: Array = sp.get("checkpoints", [])
	if selected_checkpoint_index < 0 or selected_checkpoint_index >= cps.size():
		return false
	var cp: Dictionary = cps[selected_checkpoint_index]
	cp["radius"] = clampf(float(cp.get("radius", DEFAULT_CP_RADIUS)) + delta, MIN_CP_RADIUS, MAX_CP_RADIUS)
	_refresh_enemy_routes_ui()
	if _overlay != null:
		_overlay.queue_redraw()
	return true


func remove_enemy_checkpoint(spawn_id: String, cp_idx: int) -> bool:
	for s in map.spawns:
		if int(s.get("team", 0)) == 1 and String(s.get("id", "")) == spawn_id:
			var cps: Array = s.get("checkpoints", [])
			if cp_idx >= 0 and cp_idx < cps.size():
				cps.remove_at(cp_idx)
				s["checkpoints"] = cps
				selected_enemy_spawn_id = spawn_id
				selected_checkpoint_index = mini(cp_idx, cps.size() - 1)
				message = "已删除路点"
				_refresh_enemy_routes_ui()
				_refresh_status()
				if _overlay != null:
					_overlay.queue_redraw()
				return true
	return false


func pop_enemy_checkpoint() -> bool:
	var sp := _selected_enemy_spawn()
	if sp.is_empty():
		return false
	var cps: Array = sp.get("checkpoints", [])
	if cps.is_empty():
		return false
	return remove_enemy_checkpoint(selected_enemy_spawn_id, cps.size() - 1)


func clear_enemy_checkpoints() -> void:
	var sp := _selected_enemy_spawn()
	if sp.is_empty():
		return
	sp["checkpoints"] = []
	selected_checkpoint_index = -1
	message = "已清空当前敌线路点"
	_refresh_enemy_routes_ui()
	_refresh_status()
	if _overlay != null:
		_overlay.queue_redraw()


func _refresh_enemy_routes_ui() -> void:
	if _enemy_routes_box == null:
		return
	for c in _enemy_routes_box.get_children():
		c.queue_free()
	var espawns := _enemy_spawns()
	for sp in espawns:
		var sid := String(sp.get("id", ""))
		var label_name := String(sp.get("name_cn", sid))
		var cps: Array = sp.get("checkpoints", [])
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0.0, 20.0)
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 8)
		btn.text = "%s · %d点" % [label_name, cps.size()]
		var is_sel := sid == selected_enemy_spawn_id
		btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if is_sel else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if is_sel else AppThemeScript.BORDER_MUTED,
			2 if is_sel else 1
		))
		btn.pressed.connect(func() -> void: _select_enemy_route(sid))
		_enemy_routes_box.add_child(btn)
	if _cp_info_lbl != null:
		var cur := _selected_enemy_spawn()
		if cur.is_empty():
			_cp_info_lbl.text = "当前无敌方出生线"
		else:
			var cps: Array = cur.get("checkpoints", [])
			if selected_checkpoint_index >= 0 and selected_checkpoint_index < cps.size():
				var cp: Dictionary = cps[selected_checkpoint_index]
				var p: Vector2 = cp.get("pos", Vector2.ZERO)
				_cp_info_lbl.text = "选中路点 #%d (%.0f, %.0f) · 半径 r=%.0f\n提示：左点空地追加，右点路点删除" % [
					selected_checkpoint_index + 1, p.x, p.y, float(cp.get("radius", DEFAULT_CP_RADIUS))
				]
			else:
				_cp_info_lbl.text = "敌线 %s 共 %d 个路点\n点击地图空白处追加区域路点" % [selected_enemy_spawn_id, cps.size()]


func econ_node_count() -> int:
	if map == null:
		return 0
	return map.econ_nodes().size()


func _selected_econ_node() -> Dictionary:
	if map == null:
		return {}
	for r in map.regions:
		if String(r.get("type", "")) == "econ_node" and String(r.get("id", "")) == selected_econ_node_id:
			return r
	return {}


func place_econ_node(kind: String, world_pos: Vector2) -> Dictionary:
	if map == null:
		return {}
	var k := kind if ECON_KIND_LABELS.has(kind) else "star_lighthouse"
	var idx := 1
	var nid := "%s_%d" % [k, idx]
	var exists := true
	while exists:
		exists = false
		for r in map.regions:
			if String(r.get("id", "")) == nid:
				exists = true
				idx += 1
				nid = "%s_%d" % [k, idx]
				break
	var wp := Vector2(clampf(world_pos.x, 20.0, map.world_width - 20.0), clampf(world_pos.y, 20.0, map.world_height - 20.0))
	var node := {
		"id": nid,
		"type": "econ_node",
		"kind": k,
		"name_cn": String(ECON_KIND_LABELS[k]),
		"x": wp.x,
		"y": wp.y,
		"radius": 64.0,
		"owner": "enemy" if k == "soul_furnace" else "neutral",
		"capture_time": 4.0,
		"income_per_sec": 1.2 if k == "star_lighthouse" else 0.0,
		"reveal_radius": 180.0 if k == "star_lighthouse" else 0.0,
		"payout_gold": 45.0 if k == "salt_warehouse" else (80.0 if k == "tide_caravan" else (90.0 if k == "soul_furnace" else 0.0)),
		"payout_interval": 25.0 if k == "salt_warehouse" else (42.0 if k == "tide_caravan" else 0.0),
		"cost_discount": 0.05 if k == "salt_warehouse" else 0.0,
		"reward_fame": 1 if (k == "tide_caravan" or k == "soul_furnace") else 0,
		"story_cue_capture": "",
		"story_cue_lost": "",
	}
	map.regions.append(node)
	selected_econ_node_id = nid
	_refresh_econ_ui()
	if _overlay != null:
		_overlay.queue_redraw()
	return node


func adjust_selected_econ_radius(delta: float) -> void:
	var en := _selected_econ_node()
	if en.is_empty():
		return
	en["radius"] = clampf(float(en.get("radius", 64.0)) + delta, 24.0, 200.0)
	_refresh_econ_ui()
	if _overlay != null:
		_overlay.queue_redraw()


func remove_selected_econ_node() -> void:
	if map == null or selected_econ_node_id == "":
		return
	for i in range(map.regions.size() - 1, -1, -1):
		var r: Dictionary = map.regions[i]
		if String(r.get("type", "")) == "econ_node" and String(r.get("id", "")) == selected_econ_node_id:
			map.regions.remove_at(i)
			break
	selected_econ_node_id = ""
	_refresh_econ_ui()
	if _overlay != null:
		_overlay.queue_redraw()


func _hit_econ_node(world: Vector2) -> Dictionary:
	if map == null:
		return {}
	for i in range(map.regions.size() - 1, -1, -1):
		var r: Dictionary = map.regions[i]
		if String(r.get("type", "")) != "econ_node":
			continue
		var ep := Vector2(float(r.get("x", 0.0)), float(r.get("y", 0.0)))
		if world.distance_to(ep) <= maxf(20.0, 18.0 / maxf(0.2, _view_scale())):
			return r
	return {}


func _refresh_econ_ui() -> void:
	for k in _econ_kind_buttons:
		var kb: Button = _econ_kind_buttons[k]
		var is_sel := String(k) == selected_econ_kind
		kb.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if is_sel else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if is_sel else AppThemeScript.BORDER_MUTED,
			2 if is_sel else 1
		))
	if _econ_list_box == null:
		return
	for c in _econ_list_box.get_children():
		c.queue_free()
	var list: Array = map.econ_nodes() if map != null else []
	for en in list:
		var eid := String(en.get("id", ""))
		var b := Button.new()
		var kname := String(ECON_KIND_LABELS.get(String(en.get("kind", "")), String(en.get("kind", ""))))
		b.text = "%s (%s)" % [String(en.get("name_cn", eid)), kname]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0.0, 18.0)
		b.add_theme_font_size_override("font_size", 8)
		var is_cur := eid == selected_econ_node_id
		b.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if is_cur else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if is_cur else AppThemeScript.BORDER_MUTED,
			2 if is_cur else 1
		))
		b.pressed.connect(func() -> void:
			selected_econ_node_id = eid
			_refresh_econ_ui()
			if _overlay != null:
				_overlay.queue_redraw()
		)
		_econ_list_box.add_child(b)
	var cur := _selected_econ_node()
	if _econ_info_lbl != null:
		if cur.is_empty():
			_econ_info_lbl.text = "共 %d 个据点 · 左点空地放置" % list.size()
		else:
			_econ_info_lbl.text = "选中：%s (%.0f, %.0f)\n半径 r=%.0f · 类型 %s" % [
				String(cur.get("id", "")), float(cur.get("x", 0.0)), float(cur.get("y", 0.0)),
				float(cur.get("radius", 64.0)), String(cur.get("kind", ""))
			]
	if _econ_name_edit != null:
		_econ_name_edit.text = String(cur.get("name_cn", "")) if not cur.is_empty() else ""
	if _econ_cue_cap_edit != null:
		_econ_cue_cap_edit.text = String(cur.get("story_cue_capture", "")) if not cur.is_empty() else ""
	if _econ_cue_lost_edit != null:
		_econ_cue_lost_edit.text = String(cur.get("story_cue_lost", "")) if not cur.is_empty() else ""


func _find_levels() -> void:
	levels.clear()
	if map == null or GameState.game_data == null:
		return
	var data := GameState.game_data
	for contract_id in data.campaign_order:
		var path := data.get_level_path(int(contract_id))
		var level: Dictionary = data.level_defs.get(path, {})
		if String(level.get("map", "")) == map.source_path:
			levels.append({"contract": int(contract_id), "endless": false, "name": String(level.get("name_cn", ""))})
	for ch2_id in data.chapter2_order:
		var ch2_path := data.level_path_for(int(ch2_id))
		var ch2_level: Dictionary = data.chapter2_level_defs.get(ch2_path, {})
		if String(ch2_level.get("map", "")) == map.source_path:
			levels.append({"contract": int(ch2_id), "endless": false, "name": String(ch2_level.get("name_cn", ""))})
	var endless: Dictionary = data.level_defs.get(data.endless_path, {})
	if String(endless.get("map", "")) == map.source_path:
		levels.append({"contract": 0, "endless": true, "name": "无尽悬赏"})


func _view_scale() -> float:
	if map == null:
		return 1.0
	return minf(world_rect.size.x / maxf(1.0, map.world_width), world_rect.size.y / maxf(1.0, map.world_height)) * view_zoom


func _sync_camera_transform() -> void:
	if _map_renderer == null or map == null:
		return
	var sc := _view_scale()
	var center := world_rect.size * 0.5
	_map_renderer.scale = Vector2(sc, sc)
	_map_renderer.position = center - view_center * sc
	if _overlay != null:
		_overlay.queue_redraw()


func _world_to_local(world: Vector2) -> Vector2:
	return world_rect.size * 0.5 + (world - view_center) * _view_scale()


func _local_to_world(local: Vector2) -> Vector2:
	return view_center + (local - world_rect.size * 0.5) / maxf(0.01, _view_scale())


func _set_cell(cell: Vector2i, ch: String) -> void:
	if map == null or cell.y < 0 or cell.y >= map.terrain_rows.size():
		return
	var row := String(map.terrain_rows[cell.y])
	if cell.x < 0 or cell.x >= row.length():
		return
	map.terrain_rows[cell.y] = row.substr(0, cell.x) + ch + row.substr(cell.x + 1)
	if _map_renderer != null:
		_map_renderer.set_cell_char(cell, ch)


func _paint_at(world: Vector2, ch: String) -> void:
	if map == null:
		return
	var center := map.world_to_cell(world)
	if center == last_paint_cell:
		return
	last_paint_cell = center
	var r := brush_size - 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			_set_cell(Vector2i(center.x + dx, center.y + dy), ch)


func _validate_map() -> void:
	validation_errors.clear()
	if map == null:
		return
	var copy := MapData.new()
	copy.set_terrain_defs(terrain_defs)
	copy.apply_dict(map.to_dict())
	validation_errors = copy.errors.duplicate()
	_refresh_errors()


func _save_map() -> void:
	if map == null or map.source_path == "":
		message = "无保存路径"
		_refresh_status()
		return
	_validate_map()
	if not validation_errors.is_empty():
		message = "校验未通过，未保存"
		_refresh_status()
		return
	var file := FileAccess.open(map.source_path, FileAccess.WRITE)
	if file == null:
		message = "无法写入文件"
		_refresh_status()
		return
	file.store_string(JSON.stringify(map.to_dict(), "\t"))
	file.close()
	message = "已保存：" + map.source_path.get_file()
	_refresh_status()


func _refresh_palette() -> void:
	for ch in _palette_buttons:
		var btn: Button = _palette_buttons[ch]
		btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if ch == selected_terrain else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if ch == selected_terrain else AppThemeScript.BORDER_MUTED,
			2 if ch == selected_terrain else 1
		))
	if _tile_info_lbl != null:
		_tile_info_lbl.text = format_terrain_properties(selected_terrain)
	if _tile_swatch != null:
		var entry := _terrain_entry(selected_terrain)
		_tile_swatch.color = Color(String(entry.get("color", "#6E6453")))


func _refresh_hover_label() -> void:
	if _hover_lbl == null:
		return
	if map == null or hover_cell.x < 0 or hover_cell.y < 0 or hover_cell.y >= map.terrain_rows.size():
		_hover_lbl.text = "移动鼠标到地图查看格坐标与地形性质"
		return
	var row := String(map.terrain_rows[hover_cell.y])
	if hover_cell.x >= row.length():
		_hover_lbl.text = "悬停格越界"
		return
	var ch := row.substr(hover_cell.x, 1)
	var entry := _terrain_entry(ch)
	var walkable := bool(entry.get("walkable", false))
	var traits := "可通行 · 移速×%.2f · 代价%.2f" % [float(entry.get("speed_mult", 1.0)), float(entry.get("nav_cost", 1.0))] if walkable else "不可通行"
	if bool(entry.get("concealment", false)):
		traits += " · 隐蔽"
	if float(entry.get("damage_mult", 1.0)) > 1.0:
		traits += " · 高地"
	_hover_lbl.text = "格 (%d,%d)：%s [%s] · %s" % [hover_cell.x, hover_cell.y, String(entry.get("name_cn", ch)), ch, traits]


func _refresh_status() -> void:
	if _map_title_lbl != null and map != null:
		_map_title_lbl.text = "%s [Tab]" % map.name_cn
	if _brush_lbl != null:
		_brush_lbl.text = "画笔：%d 格" % brush_size
	if _status_lbl != null:
		_status_lbl.text = message
	if _levels_lbl != null:
		var names: Array = []
		for entry in levels:
			names.append(String(entry.get("name", "")))
		_levels_lbl.text = "关联关卡：" + ("、".join(PackedStringArray(names)) if not names.is_empty() else "无")


func _refresh_errors() -> void:
	if _errors_box == null:
		return
	for c in _errors_box.get_children():
		c.queue_free()
	if validation_errors.is_empty():
		var ok := Label.new()
		ok.text = "✓ 地图校验通过"
		ok.add_theme_font_size_override("font_size", 8)
		ok.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
		_errors_box.add_child(ok)
	else:
		for err in validation_errors:
			var l := Label.new()
			l.text = "• " + String(err)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", 8)
			l.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
			_errors_box.add_child(l)


func _on_canvas_gui_input(event: InputEvent) -> void:
	if map == null:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			view_zoom = clampf(view_zoom + 0.15, 0.5, 4.0)
			_sync_camera_transform()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			view_zoom = clampf(view_zoom - 0.15, 0.5, 4.0)
			_sync_camera_transform()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var world := _local_to_world(event.position)
				if edit_mode == EditMode.ECON_NODE:
					var hit_en := _hit_econ_node(world)
					if not hit_en.is_empty():
						selected_econ_node_id = String(hit_en.get("id", ""))
						drag_marker = {"ref": hit_en, "field": "xy"}
						_refresh_econ_ui()
						_overlay.queue_redraw()
					else:
						place_econ_node(selected_econ_kind, world)
				elif edit_mode == EditMode.ROUTE:
					var cp_hit := _hit_checkpoint(world)
					if not cp_hit.is_empty():
						selected_enemy_spawn_id = String(cp_hit["spawn_id"])
						selected_checkpoint_index = int(cp_hit["index"])
						drag_marker = cp_hit
						_refresh_enemy_routes_ui()
						_overlay.queue_redraw()
					else:
						var marker := _hit_marker(world)
						if not marker.is_empty():
							drag_marker = marker
							var sp_id := String(marker.get("spawn_id", ""))
							if sp_id != "" and int(marker.get("team", 0)) == 1:
								selected_enemy_spawn_id = sp_id
								selected_checkpoint_index = -1
								_refresh_enemy_routes_ui()
								_overlay.queue_redraw()
						else:
							append_enemy_checkpoint(world)
				else:
					var marker := _hit_marker(world)
					if not marker.is_empty():
						drag_marker = marker
					else:
						painting = true
						last_paint_cell = Vector2i(-999, -999)
						_paint_at(world, selected_terrain)
			else:
				painting = false
				drag_marker = {}
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if edit_mode == EditMode.ECON_NODE:
				if event.pressed:
					var hit_en := _hit_econ_node(_local_to_world(event.position))
					if not hit_en.is_empty():
						selected_econ_node_id = String(hit_en.get("id", ""))
						remove_selected_econ_node()
			elif edit_mode == EditMode.ROUTE:
				if event.pressed:
					var cp_hit := _hit_checkpoint(_local_to_world(event.position))
					if not cp_hit.is_empty():
						remove_enemy_checkpoint(String(cp_hit["spawn_id"]), int(cp_hit["index"]))
			else:
				erasing = event.pressed
				if erasing:
					last_paint_cell = Vector2i(-999, -999)
					_paint_at(_local_to_world(event.position), ",")
	elif event is InputEventMouseMotion:
		var world_hover := _local_to_world(event.position)
		hover_cell = map.world_to_cell(world_hover)
		_refresh_hover_label()
		if panning:
			view_center -= event.relative / maxf(0.01, _view_scale())
			_sync_camera_transform()
		elif not drag_marker.is_empty():
			var wp := world_hover
			wp.x = clampf(wp.x, 10.0, map.world_width - 10.0)
			wp.y = clampf(wp.y, 10.0, map.world_height - 10.0)
			var obj: Dictionary = drag_marker["ref"]
			var fld := String(drag_marker["field"])
			if fld == "xy":
				obj["x"] = wp.x
				obj["y"] = wp.y
				_refresh_econ_ui()
			else:
				obj[fld] = wp
				if edit_mode == EditMode.ROUTE:
					_refresh_enemy_routes_ui()
			_overlay.queue_redraw()
		elif edit_mode == EditMode.TERRAIN and painting:
			_paint_at(world_hover, selected_terrain)
		elif edit_mode == EditMode.TERRAIN and erasing:
			_paint_at(world_hover, ",")
		else:
			_overlay.queue_redraw()


func _hit_checkpoint(world: Vector2) -> Dictionary:
	# Check selected enemy spawn first for easier editing on overlapping routes
	var ordered: Array = []
	var sel := _selected_enemy_spawn()
	if not sel.is_empty():
		ordered.append(sel)
	for s in _enemy_spawns():
		if String(s.get("id", "")) != selected_enemy_spawn_id:
			ordered.append(s)
	for sp in ordered:
		var cps: Array = sp.get("checkpoints", [])
		for i in range(cps.size()):
			var cp: Dictionary = cps[i]
			var cp_pos: Vector2 = cp.get("pos", Vector2.ZERO)
			var hit_r := maxf(18.0, 14.0 / maxf(0.2, _view_scale()))
			if world.distance_to(cp_pos) <= hit_r:
				return {"ref": cp, "field": "pos", "spawn_id": String(sp.get("id", "")), "index": i}
	return {}


func _hit_marker(world: Vector2) -> Dictionary:
	for b in map.bases:
		if world.distance_to(b.get("pos", Vector2.ZERO)) <= maxf(18.0, float(b.get("radius", 24.0))):
			return {"ref": b, "field": "pos"}
	for s in map.spawns:
		if world.distance_to(s.get("pos", Vector2.ZERO)) <= 16.0:
			return {"ref": s, "field": "pos", "spawn_id": String(s.get("id", "")), "team": int(s.get("team", 0))}
		if world.distance_to(s.get("rally", Vector2.ZERO)) <= 14.0:
			return {"ref": s, "field": "rally", "spawn_id": String(s.get("id", "")), "team": int(s.get("team", 0))}
	return {}


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1: set_edit_mode(EditMode.TERRAIN)
		KEY_2: set_edit_mode(EditMode.ROUTE)
		KEY_3: set_edit_mode(EditMode.ECON_NODE)
		KEY_BRACKETLEFT:
			if edit_mode == EditMode.ECON_NODE:
				adjust_selected_econ_radius(-10.0)
			else:
				adjust_selected_checkpoint_radius(-10.0)
		KEY_BRACKETRIGHT:
			if edit_mode == EditMode.ECON_NODE:
				adjust_selected_econ_radius(10.0)
			else:
				adjust_selected_checkpoint_radius(10.0)
		KEY_F5: _save_map()
		KEY_F8: _validate_map()
		KEY_F9:
			if map != null:
				_load_map(map.source_path)
		KEY_TAB: _next_map()
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://main/level_select.tscn")


class _MarkerOverlay extends Control:
	var editor: Control

	func _draw_arrow(from_p: Vector2, to_p: Vector2, col: Color, width: float) -> void:
		draw_line(from_p, to_p, col, width)
		var dir := to_p - from_p
		var len_d := dir.length()
		if len_d < 12.0:
			return
		var n := dir / len_d
		var mid := from_p + dir * 0.55
		var perp := Vector2(-n.y, n.x)
		draw_line(mid, mid - n * 6.0 + perp * 3.5, col, width)
		draw_line(mid, mid - n * 6.0 - perp * 3.5, col, width)

	func _draw() -> void:
		if editor == null or editor.map == null:
			return
		var sc: float = editor._view_scale()
		var font := AppThemeScript.get_font()
		var player_base_pos := Vector2(140.0, 450.0)
		for base in editor.map.bases:
			var bp: Vector2 = base.get("pos", Vector2.ZERO)
			if int(base.get("team", 0)) == 0:
				player_base_pos = bp
			var p: Vector2 = editor._world_to_local(bp)
			var col := Color("#6FA8DC") if int(base.get("team", 0)) == 0 else Color("#E06666")
			draw_circle(p, float(base.get("radius", 24.0)) * sc, Color(col, 0.35))
			draw_circle(p, float(base.get("radius", 24.0)) * sc, col, false, 1.5)

		for spawn in editor.map.spawns:
			var sid := String(spawn.get("id", ""))
			var is_enemy := int(spawn.get("team", 0)) == 1
			var is_sel: bool = is_enemy and sid == editor.selected_enemy_spawn_id
			var p: Vector2 = editor._world_to_local(spawn.get("pos", Vector2.ZERO))
			var r: Vector2 = editor._world_to_local(spawn.get("rally", Vector2.ZERO))
			var col := Color("#6FA8DC") if not is_enemy else (Color("#FF9B6B") if is_sel else Color("#C85C5C"))
			var alpha_mult := 1.0 if (is_sel or editor.edit_mode == editor.EditMode.TERRAIN) else 0.42
			var prev_p := p
			var cps: Array = spawn.get("checkpoints", [])
			for i in range(cps.size()):
				var cp: Dictionary = cps[i]
				var cp_pos: Vector2 = editor._world_to_local(cp.get("pos", Vector2.ZERO))
				var cp_rad := float(cp.get("radius", 85.0)) * sc
				_draw_arrow(prev_p, cp_pos, Color(col, 0.72 * alpha_mult), 1.8 if is_sel else 1.0)
				draw_circle(cp_pos, cp_rad, Color(col, (0.20 if is_sel else 0.08) * alpha_mult))
				var is_sel_cp: bool = is_sel and i == editor.selected_checkpoint_index
				draw_circle(cp_pos, cp_rad, Color("#F5D46B") if is_sel_cp else Color(col, 0.65 * alpha_mult), false, 1.8 if is_sel_cp else 1.0)
				draw_circle(cp_pos, 6.5 if is_sel else 4.5, Color("#14101C", 0.9 * alpha_mult))
				draw_circle(cp_pos, 5.5 if is_sel else 3.5, Color("#F5D46B" if is_sel_cp else col, alpha_mult))
				if is_sel and font != null:
					draw_string(font, cp_pos + Vector2(-3.0, 3.0), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#14101C"))
					if is_sel_cp:
						draw_string(font, cp_pos + Vector2(8.0, -6.0), "r=%d" % int(round(float(cp.get("radius", 85.0)))), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#F5D46B"))
				prev_p = cp_pos
			if is_enemy and (is_sel or not cps.is_empty()):
				var pb_local: Vector2 = editor._world_to_local(player_base_pos)
				draw_dashed_line(prev_p, pb_local, Color(col, 0.45 * alpha_mult), 1.2 if is_sel else 0.9, 5.0)
			draw_line(p, r, Color(col, 0.5 * alpha_mult), 1.0)
			draw_circle(p, 5.5 if is_sel else 4.0, Color(col, alpha_mult))
			if is_sel:
				draw_circle(p, 7.5, Color("#F5D46B"), false, 1.4)
			draw_circle(r, 3.0, Color("#D9A441", alpha_mult), false, 1.0)

		# Econ nodes overlay (always visible, highlighted in ECON_NODE mode)
		for en in editor.map.econ_nodes():
			var eid := String(en.get("id", ""))
			var ekind := String(en.get("kind", "star_lighthouse"))
			var ep: Vector2 = editor._world_to_local(Vector2(float(en.get("x", 0.0)), float(en.get("y", 0.0))))
			var er := float(en.get("radius", 64.0)) * sc
			var is_sel_en: bool = eid == editor.selected_econ_node_id
			var base_col: Color = editor.ECON_KIND_COLORS.get(ekind, Color("#6CE6DC"))
			var draw_col := Color("#F5D46B") if is_sel_en else base_col
			draw_circle(ep, er, Color(draw_col.r, draw_col.g, draw_col.b, 0.14 if is_sel_en else 0.07))
			draw_circle(ep, er, Color(draw_col.r, draw_col.g, draw_col.b, 0.80), false, 1.8 if is_sel_en else 1.0)
			if ekind == "star_lighthouse":
				var rr := float(en.get("reveal_radius", 180.0)) * sc
				draw_circle(ep, rr, Color("#7CF0EA", 0.25), false, 1.0)
			elif ekind == "tide_caravan":
				draw_dashed_line(ep, editor._world_to_local(player_base_pos), Color("#9CE3D4", 0.55), 1.1, 4.0)
			var pts := PackedVector2Array([ep + Vector2(0, -6), ep + Vector2(6, 0), ep + Vector2(0, 6), ep + Vector2(-6, 0)])
			draw_colored_polygon(pts, draw_col)
			if font != null:
				draw_string(font, ep + Vector2(8, -4), String(en.get("name_cn", eid)), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, draw_col)

		# Subtle cell hover highlight in terrain mode
		if editor.edit_mode == editor.EditMode.TERRAIN and editor.hover_cell.x >= 0 and editor.hover_cell.y >= 0:
			var cs: float = editor.map.cell_size
			var tl: Vector2 = editor._world_to_local(Vector2(editor.hover_cell.x * cs, editor.hover_cell.y * cs))
			var sz := Vector2(cs * sc, cs * sc)
			draw_rect(Rect2(tl, sz), Color("#F5D46B", 0.75), false, 1.0)
