extends PanelContainer

const RealmChartData := preload("res://scripts/data/WorldRealmChartData.gd")
const RealmChartDraw := preload("res://scripts/ui/WorldRealmChartDraw.gd")
const WorldAtlas := preload("res://scripts/world3d/WorldAtlas3D.gd")
const LeadsData := preload("res://scripts/data/WorldMapLeadsData.gd")

## RDR2-Primary + GTA 6-Polished Interactive Full-Bleed Cartographic Atlas [M].
##   - Full-bleed edge-to-edge aged calfskin parchment inside an intact 4-sided Mercator border
##   - Sleek GTA 6 dark-obsidian glass + RDR2 burnished brass floating corner controls
##   - Collapsible Left-Side RDR2/GTA6 Map Index Drawer ([L]) with colored wax-seal legend & hairline list
##   - Shrink-wrapped Bottom-Right Inspection Dossier Card (zero dead space!)
##   - Wave A4 Diegetic Wax-Seal Leads + Interactive Crimson Waypoint & Route ([Space] / Double-Click)

signal close_requested
signal travel_requested(region_id: String)
signal fast_travel_requested(region_id: String)

var map_canvas: ForestMapCanvas
var parchment_bg: ColorRect
var parchment_mat: ShaderMaterial = null

var title_lbl: Label
var subtitle_lbl: Label
var heat_pill: PanelContainer
var heat_lbl: Label
var index_toggle_btn: Button
var center_btn: Button
var zoom_in_btn: Button
var zoom_out_btn: Button
var index_drawer: PanelContainer
var index_list: VBoxContainer
var index_filter_btns: Dictionary = {}
var inspect_card: PanelContainer
var inspect_tag_lbl: Label
var inspect_title_lbl: Label
var inspect_dist_lbl: Label
var inspect_sub_lbl: Label
var waypoint_btn: Button
var travel_btn: Button
var delete_pin_btn: Button
var stamp_btns: Dictionary = {}
var stamp_count_lbl: Label

var view_mode: int = 0
var current_region_id: String = "brabant_fens"
var current_player_pos: Vector2 = Vector2.ZERO
var current_global_pos: Vector2 = Vector2(1140.0, 910.0)
var player_facing: Vector2 = Vector2.DOWN
var camera_yaw_rad: float = 0.0
var player_floor: int = 0
var dungeon_floor_view: int = 0
var current_wing_id: String = "st_bavo"
var _has_global_pos: bool = false

var cam_center_world: Vector2 = Vector2(1140.0, 910.0)
var target_cam_center: Vector2 = Vector2(1140.0, 910.0)
var map_zoom: float = 1.65
var target_zoom: float = 1.65

var hovered_node_id: String = ""
var selected_node_id: String = ""
var hovered_landmark_id: String = ""
var selected_landmark_id: String = ""
var hovered_caper_id: String = ""
var selected_caper_id: String = ""
var selected_pin_id: int = -1
var active_stamp_icon: String = "beacon"
var index_open: bool = false
var index_filter: String = "all"
var waypoint_world_pos: Vector2 = Vector2.INF

const STAMP_SPECS := [
	["beacon", "Mark"],
	["sword", "Foe"],
	["chest", "Loot"],
	["skull", "Risk"],
	["campfire", "Camp"],
	["star", "Star"],
]

const LANDMARK_SURVEY_NOTES: Dictionary = {
	"de_zwaan": "Hanseatic cog berthed along the Bruges timber slipway.",
	"vos_warehouse": "Quartermaster Vos's brick warehouse smelling of salt herring and tar.",
	"ropewalk": "Long covered hemp-twisting gallery where Clara worked before her transfer east.",
	"willem_cottage": "Uncle Willem's harbor cottage tucked behind the brick quays.",
	"korenlei_bridge": "Sint-Michielsbrug spanning the River Leie between Ghent's twin guild quays.",
	"gravensteen": "Moated stone fortress of the Counts of Flanders, garrisoned by Boudewijn's inquisitors under a copper Acoustic Ward-Bell.",
	"vrijdagmarkt": "Ghent's wide guild square, cloth-bazaar, and Bailiff De Vries's bailiwick.",
	"crooked_loom": "Dim canal-side alehouse in Ghent's Patershol weavers' quarter.",
	"korenlei_barge": "Busy river barge landing running spirits and timber up the Leie to Brabant.",
	"watermill_homestead": "Your stone Brabant water-mill homestead: crop beds, dragon hoard alcove, Kestrel's porch perch, and weir wheel.",
	"mill_crossroads": "Fenland crossroads linking the reed dikes, tavern lane, and Bailiff's guildhouse.",
	"reed_tavern": "The Reed & Flagon alehouse, with the parish noticeboard nailed right outside the porch.",
	"bailiff_guildhouse": "Brick guildhouse where Brabant tax bailiffs tally tithes and lock away seized goods.",
	"weir_bastion": "Fortified Inquisitor weir-bastion holding confiscated stills and catchpole patrols.",
	"smuggler_quay": "Hidden reed-bank timber quay where Pieter Leaky-Keel runs night barges downriver.",
	"noble_pasture": "Lord Van Dalen's walled cattle pasture overlooking the northern Brabant marsh.",
	"dymphna_ridge": "High stone ridge crowned by St. Dymphna's Shrine and pre-abbey ash carvings.",
	"heverlee_square": "Cobblestone market square at the center of Heverlee Mill-Crossroads.",
	"player_house": "Small timber cottage overlooking the eastern meadow lane.",
	"tavern": "The Golden Goose tavern, popular with millers, carters, and off-duty Watch.",
	"west_farmstead": "Western barley farmstead where Lazy Hendrik hides out from abbey bailiffs.",
	"windmill_ridge": "High timber post-mill overlooking the valley and its spare cast-iron crown gear.",
	"church_hill": "Limestone parish church crowning the northern hill above Heverlee.",
	"tithe_camp": "Guarded abbey tithe-wagon camp parked beside the South Canal Lock.",
}


func setup(assets_ref) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	visible = false
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.clip_contents = true
	add_child(root)

	# 1. Procedural High-Resolution RDR2 Aged Calfskin Parchment Backdrop
	parchment_bg = ColorRect.new()
	parchment_bg.name = "RDR2ParchmentBackdrop"
	parchment_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parchment_bg.color = Color(0.84, 0.76, 0.60)
	parchment_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parchment_mat = RealmChartDraw.make_parchment_shader_material()
	parchment_bg.material = parchment_mat
	root.add_child(parchment_bg)

	# 2. Full-Bleed Cartographic Canvas (4-sided Mercator frame stays 100% intact!)
	map_canvas = ForestMapCanvas.new()
	map_canvas.assets = assets_ref
	map_canvas.panel_ref = self
	map_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	map_canvas.mouse_exited.connect(_on_canvas_mouse_exited)
	root.add_child(map_canvas)

	# 3. Sleek GTA 6 Obsidian-Glass + RDR2 Antique-Brass Floating HUD Chrome
	_build_top_left_header(root)
	_build_top_right_controls(root)
	_build_left_index_drawer(root)
	_build_bottom_right_dossier(root)
	_build_bottom_control_bar(root)


func _make_glass_card(alpha: float = 0.89, border_col: Color = Color(0.76, 0.63, 0.38, 0.68), radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.055, 0.052, alpha)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.02, 0.015, 0.01, 0.36)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _make_glass_pill_btn(txt: String, min_w: float, on_press: Callable, height: float = 28.0, is_primary: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, height)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84) if is_primary else Color(0.90, 0.87, 0.78))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.90))
	var n_sb := StyleBoxFlat.new()
	n_sb.bg_color = Color(0.46, 0.14, 0.11, 0.92) if is_primary else Color(0.07, 0.065, 0.062, 0.88)
	n_sb.border_color = Color(0.92, 0.76, 0.40, 0.88) if is_primary else Color(0.72, 0.60, 0.38, 0.45)
	n_sb.set_border_width_all(1)
	n_sb.set_corner_radius_all(5)
	n_sb.content_margin_left = 9
	n_sb.content_margin_right = 9
	n_sb.content_margin_top = 3
	n_sb.content_margin_bottom = 3
	var h_sb := n_sb.duplicate()
	h_sb.bg_color = Color(0.58, 0.18, 0.13, 0.96) if is_primary else Color(0.14, 0.125, 0.11, 0.94)
	h_sb.border_color = Color(0.98, 0.84, 0.46, 0.96)
	var p_sb := n_sb.duplicate()
	p_sb.bg_color = Color(0.32, 0.10, 0.08, 0.96)
	b.add_theme_stylebox_override("normal", n_sb)
	b.add_theme_stylebox_override("hover", h_sb)
	b.add_theme_stylebox_override("pressed", p_sb)
	b.pressed.connect(on_press)
	return b


func _make_hairline_row_btn(txt: String, text_col: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 28)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", text_col)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.88))
	var n_sb := StyleBoxFlat.new()
	n_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	n_sb.border_color = Color(0.72, 0.62, 0.42, 0.16)
	n_sb.border_width_bottom = 1
	n_sb.content_margin_left = 8
	n_sb.content_margin_right = 8
	n_sb.content_margin_top = 4
	n_sb.content_margin_bottom = 4
	var h_sb := n_sb.duplicate()
	h_sb.bg_color = Color(0.86, 0.74, 0.44, 0.14)
	h_sb.border_color = Color(0.92, 0.76, 0.40, 0.92)
	h_sb.border_width_left = 3
	h_sb.border_width_bottom = 1
	b.add_theme_stylebox_override("normal", n_sb)
	b.add_theme_stylebox_override("hover", h_sb)
	b.add_theme_stylebox_override("pressed", h_sb)
	b.pressed.connect(on_press)
	return b


func _build_top_left_header(parent: Control) -> void:
	var hdr := PanelContainer.new()
	hdr.anchor_left = 0.0
	hdr.anchor_top = 0.0
	hdr.offset_left = 26
	hdr.offset_top = 24
	hdr.custom_minimum_size = Vector2(342, 0)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_theme_stylebox_override("panel", _make_glass_card(0.86, Color(0.76, 0.63, 0.38, 0.56), 5))
	parent.add_child(hdr)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	hdr.add_child(vb)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 10)
	vb.add_child(top_line)

	title_lbl = Label.new()
	title_lbl.text = "FLANDERS & BRABANT"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.64))
	top_line.add_child(title_lbl)

	# Diegetic crimson bounty pill (replaces raw "WANTED 42" debug readout!)
	heat_pill = PanelContainer.new()
	heat_pill.visible = false
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.50, 0.11, 0.09, 0.92)
	hsb.border_color = Color(0.94, 0.68, 0.42, 0.72)
	hsb.set_border_width_all(1)
	hsb.set_corner_radius_all(4)
	hsb.content_margin_left = 7
	hsb.content_margin_right = 7
	hsb.content_margin_top = 1
	hsb.content_margin_bottom = 1
	heat_pill.add_theme_stylebox_override("panel", hsb)
	top_line.add_child(heat_pill)

	heat_lbl = Label.new()
	heat_lbl.text = "● BOUNTY 42g"
	heat_lbl.add_theme_font_size_override("font_size", 10)
	heat_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.80))
	heat_pill.add_child(heat_lbl)

	subtitle_lbl = Label.new()
	subtitle_lbl.text = "Brabant Mill-Weir  •  Chapter 1  •  16:48"
	subtitle_lbl.add_theme_font_size_override("font_size", 11)
	subtitle_lbl.add_theme_color_override("font_color", Color(0.80, 0.76, 0.66))
	vb.add_child(subtitle_lbl)


func _build_top_right_controls(parent: Control) -> void:
	var bar := HBoxContainer.new()
	bar.anchor_left = 1.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.offset_left = -396
	bar.offset_right = -26
	bar.offset_top = 24
	bar.offset_bottom = 54
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 6)
	parent.add_child(bar)

	index_toggle_btn = _make_glass_pill_btn("Index [L]", 84, toggle_index_drawer)
	bar.add_child(index_toggle_btn)

	center_btn = _make_glass_pill_btn("Center [C]", 86, func(): center_on_player(false))
	bar.add_child(center_btn)

	zoom_out_btn = _make_glass_pill_btn("−", 30, func(): _adjust_zoom(-0.34))
	bar.add_child(zoom_out_btn)

	zoom_in_btn = _make_glass_pill_btn("+", 30, func(): _adjust_zoom(0.34))
	bar.add_child(zoom_in_btn)

	var close_btn := _make_glass_pill_btn("Close [M]", 82, func(): emit_signal("close_requested"))
	bar.add_child(close_btn)


func _build_left_index_drawer(parent: Control) -> void:
	index_drawer = PanelContainer.new()
	index_drawer.anchor_left = 0.0
	index_drawer.anchor_top = 0.0
	index_drawer.anchor_bottom = 1.0
	index_drawer.offset_left = 26
	index_drawer.offset_top = 88
	index_drawer.offset_right = 336
	index_drawer.offset_bottom = -64
	index_drawer.visible = false
	index_drawer.add_theme_stylebox_override("panel", _make_glass_card(0.91, Color(0.76, 0.63, 0.38, 0.65), 6))
	parent.add_child(index_drawer)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	index_drawer.add_child(vb)

	var hdr_lbl := Label.new()
	hdr_lbl.text = "ATLAS INDEX & LEADS"
	hdr_lbl.add_theme_font_size_override("font_size", 12)
	hdr_lbl.add_theme_color_override("font_color", Color(0.96, 0.87, 0.60))
	vb.add_child(hdr_lbl)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 4)
	vb.add_child(filter_row)
	index_filter_btns.clear()
	for spec in [["all", "All"], ["leads", "Leads"], ["places", "Places"], ["secrets", "Secrets"], ["pins", "Pins"]]:
		var fid: String = spec[0]
		var fb := _make_glass_pill_btn(str(spec[1]), 44, func():
			index_filter = fid
			SoundManager.play_ui_click()
			_rebuild_index_list()
		, 24.0)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filter_row.add_child(fb)
		index_filter_btns[fid] = fb

	# Real colored wax-seal swatch key (replaces uniform grey legend text!)
	var leg_row := HBoxContainer.new()
	leg_row.add_theme_constant_override("separation", 8)
	vb.add_child(leg_row)
	for sw in [
		["●", "Main", Color(0.92, 0.38, 0.32)],
		["●", "Ash", Color(0.46, 0.76, 0.96)],
		["●", "Ally", Color(0.46, 0.84, 0.56)],
		["✦", "Secret", Color(0.96, 0.82, 0.42)],
	]:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 3)
		var dot := Label.new()
		dot.text = str(sw[0])
		dot.add_theme_font_size_override("font_size", 10)
		dot.add_theme_color_override("font_color", sw[2])
		pair.add_child(dot)
		var txt := Label.new()
		txt.text = str(sw[1])
		txt.add_theme_font_size_override("font_size", 10)
		txt.add_theme_color_override("font_color", Color(0.78, 0.75, 0.66))
		pair.add_child(txt)
		leg_row.add_child(pair)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	index_list = VBoxContainer.new()
	index_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	index_list.add_theme_constant_override("separation", 1)
	scroll.add_child(index_list)


func _build_bottom_right_dossier(parent: Control) -> void:
	# Compact fixed-height bottom-right obsidian-glass dossier card (zero runaway height, zero dead void!)
	inspect_card = PanelContainer.new()
	inspect_card.anchor_left = 1.0
	inspect_card.anchor_right = 1.0
	inspect_card.anchor_top = 1.0
	inspect_card.anchor_bottom = 1.0
	inspect_card.offset_left = -362
	inspect_card.offset_right = -26
	inspect_card.offset_top = -226
	inspect_card.offset_bottom = -64
	inspect_card.visible = false
	inspect_card.add_theme_stylebox_override("panel", _make_glass_card(0.93, Color(0.84, 0.68, 0.36, 0.80), 6))
	parent.add_child(inspect_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	inspect_card.add_child(vb)

	var top_meta := HBoxContainer.new()
	top_meta.add_theme_constant_override("separation", 8)
	vb.add_child(top_meta)

	inspect_tag_lbl = Label.new()
	inspect_tag_lbl.text = "MAIN LEAD"
	inspect_tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect_tag_lbl.add_theme_font_size_override("font_size", 10)
	inspect_tag_lbl.add_theme_color_override("font_color", Color(0.94, 0.56, 0.42))
	top_meta.add_child(inspect_tag_lbl)

	inspect_dist_lbl = Label.new()
	inspect_dist_lbl.text = "240 m E"
	inspect_dist_lbl.add_theme_font_size_override("font_size", 10)
	inspect_dist_lbl.add_theme_color_override("font_color", Color(0.82, 0.78, 0.66))
	top_meta.add_child(inspect_dist_lbl)

	inspect_title_lbl = Label.new()
	inspect_title_lbl.add_theme_font_size_override("font_size", 15)
	inspect_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.62))
	inspect_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(inspect_title_lbl)

	inspect_sub_lbl = Label.new()
	inspect_sub_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspect_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspect_sub_lbl.add_theme_font_size_override("font_size", 11)
	inspect_sub_lbl.add_theme_color_override("font_color", Color(0.88, 0.85, 0.76))
	vb.add_child(inspect_sub_lbl)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	vb.add_child(act_row)

	waypoint_btn = _make_glass_pill_btn("Waypoint [Space]", 128, _on_waypoint_btn_pressed, 28.0, true)
	waypoint_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_child(waypoint_btn)

	travel_btn = _make_glass_pill_btn("Travel [E]", 112, _on_travel_pressed, 28.0, false)
	travel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	travel_btn.visible = false
	act_row.add_child(travel_btn)

	delete_pin_btn = _make_glass_pill_btn("Remove [Del]", 92, _on_delete_pin_pressed, 28.0, false)
	delete_pin_btn.visible = false
	act_row.add_child(delete_pin_btn)


func _build_bottom_control_bar(parent: Control) -> void:
	# Floating pill bar neatly INSIDE the 4-sided Mercator surveyor border so all 4 frame edges stay intact!
	var bar_panel := PanelContainer.new()
	bar_panel.anchor_left = 0.0
	bar_panel.anchor_right = 1.0
	bar_panel.anchor_top = 1.0
	bar_panel.anchor_bottom = 1.0
	bar_panel.offset_left = 26
	bar_panel.offset_right = -26
	bar_panel.offset_top = -54
	bar_panel.offset_bottom = -22
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.06, 0.055, 0.052, 0.88)
	bsb.border_color = Color(0.74, 0.62, 0.38, 0.52)
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(5)
	bsb.content_margin_left = 14
	bsb.content_margin_right = 10
	bsb.content_margin_top = 3
	bsb.content_margin_bottom = 3
	bar_panel.add_theme_stylebox_override("panel", bsb)
	parent.add_child(bar_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	bar_panel.add_child(hb)

	var hints := Label.new()
	hints.text = "Drag: Pan  •  Wheel: Zoom  •  Click: Inspect  •  Space / Dbl-Click: Waypoint  •  RMB: Pin  •  L: Index  •  C: Center  •  M: Close"
	hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hints.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hints.add_theme_font_size_override("font_size", 11)
	hints.add_theme_color_override("font_color", Color(0.84, 0.80, 0.70))
	hb.add_child(hints)

	stamp_btns.clear()
	for sp in STAMP_SPECS:
		var sid: String = sp[0]
		var sb := _make_glass_pill_btn(str(sp[1]), 42, func():
			active_stamp_icon = sid
			SoundManager.play_ui_click()
			_sync_stamp_buttons()
		, 22.0)
		hb.add_child(sb)
		stamp_btns[sid] = sb

	stamp_count_lbl = Label.new()
	stamp_count_lbl.text = "Pins 0/12"
	stamp_count_lbl.add_theme_font_size_override("font_size", 10)
	stamp_count_lbl.add_theme_color_override("font_color", Color(0.76, 0.72, 0.62))
	hb.add_child(stamp_count_lbl)

	var clr := _make_glass_pill_btn("Clear", 46, func():
		GameState.clear_map_pins()
		waypoint_world_pos = Vector2.INF
		selected_pin_id = -1
		SoundManager.play_ui_click()
		refresh()
	, 22.0)
	hb.add_child(clr)


# ==============================================================================
# CAMERA MOTION, INPUT & PUBLIC API
# ==============================================================================

func _process(delta: float) -> void:
	if not visible:
		return
	var pan_v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): pan_v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): pan_v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): pan_v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): pan_v.y += 1.0
	if pan_v.length_squared() > 0.01:
		target_cam_center += pan_v.normalized() * (760.0 / maxf(0.45, map_zoom)) * delta
		_clamp_cam_target()
	if cam_center_world.distance_squared_to(target_cam_center) > 0.5:
		cam_center_world = cam_center_world.lerp(target_cam_center, minf(1.0, delta * 12.0))
	if absf(map_zoom - target_zoom) > 0.002:
		map_zoom = lerpf(map_zoom, target_zoom, minf(1.0, delta * 12.0))
	if parchment_mat != null:
		parchment_mat.set_shader_parameter("cam_offset", cam_center_world)
		parchment_mat.set_shader_parameter("cam_zoom", map_zoom)
	if map_canvas != null:
		map_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_L:
			get_viewport().set_input_as_handled()
			toggle_index_drawer()
		elif kev.keycode == KEY_C:
			get_viewport().set_input_as_handled()
			center_on_player(false)
		elif kev.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_on_waypoint_btn_pressed()
		elif kev.keycode in [KEY_EQUAL, KEY_KP_ADD]:
			get_viewport().set_input_as_handled()
			_adjust_zoom(0.34)
		elif kev.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			get_viewport().set_input_as_handled()
			_adjust_zoom(-0.34)
		elif kev.keycode in [KEY_E, KEY_ENTER] and travel_btn != null and travel_btn.visible:
			get_viewport().set_input_as_handled()
			_on_travel_pressed()
		elif kev.keycode in [KEY_BACKSPACE, KEY_DELETE] and selected_pin_id >= 0:
			get_viewport().set_input_as_handled()
			_on_delete_pin_pressed()


func on_open() -> void:
	view_mode = 0
	center_on_player(true)
	refresh()


func toggle_index_drawer() -> void:
	index_open = not index_open
	if index_drawer != null:
		index_drawer.visible = index_open
	if index_open:
		_rebuild_index_list()
	if SoundManager != null and SoundManager.has_method("play_ui_click"):
		SoundManager.play_ui_click()
	_sync_header_buttons()
	if map_canvas != null:
		map_canvas.queue_redraw()


func center_on_player(snap: bool = false) -> void:
	target_cam_center = current_global_pos
	target_zoom = clampf(target_zoom, 1.35, 2.2)
	_clamp_cam_target()
	if snap:
		cam_center_world = target_cam_center
		map_zoom = target_zoom
	if map_canvas != null:
		map_canvas.queue_redraw()


func pan_to_world_pos(wpos: Vector2, desired_zoom: float = 2.0) -> void:
	target_cam_center = wpos
	target_zoom = clampf(desired_zoom, 0.72, 4.4)
	_clamp_cam_target()


func _adjust_zoom(delta_z: float) -> void:
	target_zoom = clampf(target_zoom + delta_z, 0.72, 4.6)
	if SoundManager != null and SoundManager.has_method("play_blip"):
		SoundManager.play_blip(1.22 if delta_z > 0.0 else 1.04)


func _clamp_cam_target() -> void:
	var b := RealmChartDraw.WORLD_MAP_BOUNDS
	target_cam_center.x = clampf(target_cam_center.x, b.position.x, b.end.x)
	target_cam_center.y = clampf(target_cam_center.y, b.position.y, b.end.y)


func set_player_global_location(global_pos: Vector2, active_region_id: String, params: Dictionary = {}) -> void:
	current_region_id = active_region_id
	current_global_pos = global_pos
	_has_global_pos = true
	if params.has("facing") and params["facing"] is Vector2:
		player_facing = Vector2(params["facing"])
	if params.has("camera_yaw"):
		camera_yaw_rad = float(params["camera_yaw"])
	if params.has("floor"):
		player_floor = int(params["floor"])
	if params.has("wing_id"):
		current_wing_id = str(params["wing_id"])
	if WorldAtlas.is_overworld_region(active_region_id):
		current_player_pos = WorldAtlas.global_to_local(active_region_id, current_global_pos)
	var realm_node: String = RealmChartData.node_id_for_region(active_region_id)
	if realm_node != "":
		GameState.unlock_realm_node(realm_node)
	if visible and map_canvas != null:
		map_canvas.queue_redraw()


func set_player_location(region_id: String, player_pos: Vector2) -> void:
	current_region_id = region_id
	current_player_pos = player_pos
	if player_pos.x > 200.0 or player_pos.y > 200.0:
		current_global_pos = player_pos
		_has_global_pos = true
	elif WorldAtlas.is_overworld_region(region_id):
		current_global_pos = WorldAtlas.local_to_global(region_id, player_pos)
		_has_global_pos = true
	else:
		current_global_pos = RealmChartDraw.get_realm_node_global_pos(RealmChartData.node_id_for_region(region_id))
	var realm_node: String = RealmChartData.node_id_for_region(region_id)
	if realm_node != "":
		GameState.unlock_realm_node(realm_node)
	if visible and map_canvas != null:
		map_canvas.queue_redraw()


func set_view_mode(new_mode: int) -> void:
	view_mode = posmod(new_mode, 3)
	if view_mode == 2:
		target_cam_center = RealmChartDraw.WORLD_MAP_BOUNDS.get_center()
		target_zoom = 0.92
	else:
		center_on_player(false)
	refresh()


func toggle_view_mode() -> void:
	set_view_mode(2 if view_mode == 0 else 0)


func _on_canvas_mouse_exited() -> void:
	if hovered_node_id != "" or hovered_landmark_id != "" or hovered_caper_id != "":
		hovered_node_id = ""
		hovered_landmark_id = ""
		hovered_caper_id = ""
		if visible:
			refresh()


func _sync_header_buttons() -> void:
	if index_toggle_btn != null:
		index_toggle_btn.modulate = Color(1.14, 0.98, 0.68) if index_open else Color(1.0, 1.0, 1.0)


func _sync_stamp_buttons() -> void:
	for sid: String in stamp_btns.keys():
		var b: Button = stamp_btns[sid]
		b.modulate = Color(1.16, 0.96, 0.56) if sid == active_stamp_icon else Color(0.84, 0.80, 0.72)
	if stamp_count_lbl != null:
		stamp_count_lbl.text = "Pins %d/12" % GameState.map_custom_pins.size()


func _region_display_name(rid: String) -> String:
	var meta := WorldAtlas.get_region_meta(rid)
	if not meta.is_empty():
		return str(meta.get("name", rid))
	return "Flanders & Brabant"


func _get_landmark_by_id(lid: String) -> Dictionary:
	for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
		if str(lm.get("id", "")) == lid:
			return lm
	return {}


func _region_id_for_realm_node(node_id: String) -> String:
	return str(RealmChartDraw.REALM_NODE_TO_ATLAS_REGION.get(node_id, ""))


func _format_distance_and_bearing(target_pos: Vector2) -> String:
	var dv := target_pos - current_global_pos
	var dist := int(round(dv.length()))
	if dist < 12:
		return "HERE"
	var ang := rad_to_deg(atan2(dv.y, dv.x))
	var dirs := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	var idx := posmod(int(round(ang / 45.0)), 8)
	return "%d m %s" % [dist, dirs[idx]]


func _get_selected_focus_pos() -> Vector2:
	var sp_id := hovered_caper_id if hovered_caper_id != "" else selected_caper_id
	if sp_id != "":
		var sp := LeadsData.get_pin_by_id(sp_id)
		if not sp.is_empty():
			return Vector2(sp.get("global", Vector2.INF))
	var lm_id := hovered_landmark_id if hovered_landmark_id != "" else selected_landmark_id
	if lm_id != "":
		var lm := _get_landmark_by_id(lm_id)
		if not lm.is_empty():
			return Vector2(lm.get("global", Vector2.INF))
	var nd_id := hovered_node_id if hovered_node_id != "" else selected_node_id
	if nd_id != "":
		return RealmChartDraw.get_realm_node_global_pos(nd_id)
	if selected_pin_id >= 0:
		for p: Dictionary in GameState.map_custom_pins:
			if int(p.get("id", -1)) == selected_pin_id:
				return Vector2(p.get("global_pos", Vector2.INF))
	return Vector2.INF


func _sync_inspect_card() -> void:
	if inspect_card == null:
		return
	var sp_id := hovered_caper_id if hovered_caper_id != "" else selected_caper_id
	var lm_id := hovered_landmark_id if hovered_landmark_id != "" else selected_landmark_id
	var nd_id := hovered_node_id if hovered_node_id != "" else selected_node_id
	var target_rid := ""
	var focus_pos := Vector2.INF
	var is_custom_pin := false

	if sp_id != "":
		var sp := LeadsData.get_pin_by_id(sp_id)
		if not sp.is_empty():
			var cat := str(sp.get("category", "main"))
			var done := bool(sp.get("completed", false))
			var cols := LeadsData.get_category_colors(cat, done)
			inspect_tag_lbl.text = LeadsData.get_category_label(cat, done)
			inspect_tag_lbl.add_theme_color_override("font_color", cols["tag"])
			inspect_title_lbl.text = str(sp.get("title", sp_id))
			inspect_sub_lbl.text = str(sp.get("display_note", ""))
			target_rid = str(sp.get("region_id", ""))
			focus_pos = Vector2(sp.get("global", Vector2.INF))
			inspect_card.visible = true
	elif lm_id != "":
		var lm := _get_landmark_by_id(lm_id)
		if not lm.is_empty():
			inspect_tag_lbl.text = "LANDMARK  •  %s" % _region_display_name(str(lm.get("region", ""))).to_upper()
			inspect_tag_lbl.add_theme_color_override("font_color", Color(0.86, 0.78, 0.56))
			inspect_title_lbl.text = str(lm.get("name", lm_id))
			inspect_sub_lbl.text = str(LANDMARK_SURVEY_NOTES.get(lm_id, "Charted Flemish landmark."))
			target_rid = str(lm.get("region", ""))
			focus_pos = Vector2(lm.get("global", Vector2.INF))
			inspect_card.visible = true
	elif nd_id != "":
		var node := RealmChartData.get_node_by_id(nd_id)
		if not node.is_empty():
			var mapped_rid := _region_id_for_realm_node(nd_id)
			var playable := (not mapped_rid.is_empty()) and WorldAtlas.is_playable(mapped_rid)
			inspect_tag_lbl.text = "PLAYABLE DISTRICT" if playable else "FRONTIER PROVINCE"
			inspect_tag_lbl.add_theme_color_override("font_color", Color(0.92, 0.78, 0.44) if playable else Color(0.72, 0.68, 0.58))
			inspect_title_lbl.text = _region_display_name(mapped_rid) if playable else str(node["name"])
			inspect_sub_lbl.text = "%s\n%s" % [str(node["subtitle"]), str(node["lore"])]
			target_rid = mapped_rid
			focus_pos = RealmChartDraw.get_realm_node_global_pos(nd_id)
			inspect_card.visible = true
	elif selected_pin_id >= 0:
		var found_pin: Dictionary = {}
		for p: Dictionary in GameState.map_custom_pins:
			if int(p.get("id", -1)) == selected_pin_id:
				found_pin = p
				break
		if not found_pin.is_empty():
			inspect_tag_lbl.text = "CARTOGRAPHER STAMP"
			inspect_tag_lbl.add_theme_color_override("font_color", Color(0.64, 0.84, 0.90))
			inspect_title_lbl.text = str(found_pin.get("label", "Custom Stamp"))
			inspect_sub_lbl.text = "Personal wax-ink mark placed on your folio. Press [Del] or right-click pin to lift."
			focus_pos = Vector2(found_pin.get("global_pos", Vector2.INF))
			is_custom_pin = true
			inspect_card.visible = true
		else:
			inspect_card.visible = false
	else:
		inspect_card.visible = false

	if inspect_dist_lbl != null:
		inspect_dist_lbl.text = _format_distance_and_bearing(focus_pos) if focus_pos.is_finite() else ""

	if waypoint_btn != null:
		var same_wp := focus_pos.is_finite() and waypoint_world_pos.is_finite() and focus_pos.distance_to(waypoint_world_pos) < 12.0
		waypoint_btn.text = "Clear Waypoint" if same_wp else "Waypoint [Space]"
		waypoint_btn.visible = focus_pos.is_finite()

	if travel_btn != null:
		var can_travel := target_rid != "" and WorldAtlas.is_playable(target_rid) and target_rid != current_region_id and GameState.free_travel_unlocked
		travel_btn.visible = can_travel
		if can_travel:
			travel_btn.text = "Travel [E]"

	if delete_pin_btn != null:
		delete_pin_btn.visible = is_custom_pin


func _rebuild_index_list() -> void:
	if index_list == null:
		return
	for ch in index_list.get_children():
		ch.queue_free()
	for fid: String in index_filter_btns.keys():
		var fb: Button = index_filter_btns[fid]
		fb.modulate = Color(1.16, 0.96, 0.56) if fid == index_filter else Color(0.82, 0.78, 0.70)

	var entries: Array[Dictionary] = []

	if index_filter in ["all", "leads", "secrets"]:
		for p in LeadsData.get_visible_story_pins():
			var cat := str(p.get("category", "main"))
			if index_filter == "leads" and cat == "secret":
				continue
			if index_filter == "secrets" and cat != "secret":
				continue
			var done := bool(p.get("completed", false))
			var cols := LeadsData.get_category_colors(cat, done)
			var prefix := "✦" if cat == "secret" else ("✓" if done else "●")
			entries.append({
				"kind": "story",
				"id": str(p.get("id", "")),
				"label": "%s  %s" % [prefix, str(p.get("title", ""))],
				"color": cols["tag"],
				"pos": Vector2(p.get("global", Vector2.ZERO)),
				"zoom": 2.2,
			})

	if index_filter in ["all", "places"]:
		for rid in WorldAtlas.SEAMLESS_DISTRICT_ORDER:
			var nid := RealmChartData.node_id_for_region(rid)
			entries.append({
				"kind": "node",
				"id": nid,
				"label": "◆  %s" % _region_display_name(rid),
				"color": Color(0.94, 0.84, 0.58),
				"pos": WorldAtlas.get_region_center_global(rid),
				"zoom": 1.9,
			})

	if index_filter in ["all", "pins"]:
		for cp in GameState.map_custom_pins:
			entries.append({
				"kind": "pin",
				"id": str(cp.get("id", -1)),
				"label": "⚑  %s" % str(cp.get("label", "Map Pin")),
				"color": Color(0.64, 0.84, 0.90),
				"pos": Vector2(cp.get("global_pos", Vector2.ZERO)),
				"zoom": 2.1,
			})

	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No charted entries in this category yet."
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", Color(0.68, 0.64, 0.56))
		index_list.add_child(empty_lbl)
		return

	for e in entries:
		var item_e := e
		var btn := _make_hairline_row_btn(str(item_e["label"]), item_e["color"], func():
			selected_caper_id = ""
			selected_landmark_id = ""
			selected_node_id = ""
			selected_pin_id = -1
			match str(item_e["kind"]):
				"story": selected_caper_id = str(item_e["id"])
				"node": selected_node_id = str(item_e["id"])
				"pin": selected_pin_id = int(item_e["id"])
			pan_to_world_pos(Vector2(item_e["pos"]), float(item_e["zoom"]))
			SoundManager.play_ui_click()
			refresh()
		)
		index_list.add_child(btn)


func _on_waypoint_btn_pressed() -> void:
	var fp := _get_selected_focus_pos()
	if not fp.is_finite():
		fp = cam_center_world
	if waypoint_world_pos.is_finite() and fp.distance_to(waypoint_world_pos) < 14.0:
		waypoint_world_pos = Vector2.INF
	else:
		waypoint_world_pos = fp
	SoundManager.play_ui_click()
	refresh()


func _on_delete_pin_pressed() -> void:
	if selected_pin_id < 0:
		return
	for i in range(GameState.map_custom_pins.size() - 1, -1, -1):
		if int(GameState.map_custom_pins[i].get("id", -1)) == selected_pin_id:
			GameState.map_custom_pins.remove_at(i)
			selected_pin_id = -1
			SoundManager.play_ui_click()
			refresh()
			break


func _on_travel_pressed() -> void:
	var target_rid := _region_id_for_realm_node(selected_node_id if selected_node_id != "" else hovered_node_id)
	if target_rid == "" and (selected_landmark_id != "" or hovered_landmark_id != ""):
		var lm := _get_landmark_by_id(selected_landmark_id if selected_landmark_id != "" else hovered_landmark_id)
		target_rid = str(lm.get("region", ""))
	if target_rid == "" and (selected_caper_id != "" or hovered_caper_id != ""):
		var sp := LeadsData.get_pin_by_id(selected_caper_id if selected_caper_id != "" else hovered_caper_id)
		target_rid = str(sp.get("region_id", ""))
	if target_rid != "" and WorldAtlas.is_playable(target_rid) and GameState.free_travel_unlocked:
		emit_signal("fast_travel_requested", target_rid)
		emit_signal("travel_requested", target_rid)


func refresh() -> void:
	if map_canvas == null:
		return
	var clk := "16:48"
	if GameState.world_clock != null and GameState.world_clock.has_method("format_clock_text"):
		clk = GameState.world_clock.format_clock_text()
	subtitle_lbl.text = "%s  •  Chapter %d  •  %s" % [_region_display_name(current_region_id), maxi(1, GameState.story_chapter), clk]
	if heat_pill != null:
		heat_pill.visible = GameState.city_heat >= 15.0
		if heat_lbl != null:
			heat_lbl.text = "● BOUNTY %dg" % int(round(GameState.city_heat))
	_sync_header_buttons()
	_sync_stamp_buttons()
	_sync_inspect_card()
	if index_open:
		_rebuild_index_list()
	map_canvas.queue_redraw()


# ==============================================================================
# CRISP LINEAR ANTIALIASED INK LABEL OVERLAY + INTERACTIVE MAP CANVAS
# ==============================================================================

class _MapLabelOverlay extends Control:
	var commands: Array[Dictionary] = []

	func _draw() -> void:
		for cmd in commands:
			var f: Font = cmd["font"]
			var p: Vector2 = cmd["pos"]
			var txt: String = cmd["text"]
			var sz: int = cmd["sz"]
			var col: Color = cmd["col"]
			if bool(cmd.get("halo", true)):
				var halo_col := Color(0.90, 0.84, 0.69, 0.94 * col.a)
				for off in [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(0, -1.6), Vector2(0, 1.6), Vector2(-1.2, -1.2), Vector2(1.2, -1.2), Vector2(-1.2, 1.2), Vector2(1.2, 1.2)]:
					draw_string(f, p + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, halo_col)
			draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


class ForestMapCanvas extends Control:
	var assets = null
	var panel_ref = null
	var _label_overlay: _MapLabelOverlay = null
	var _pending_labels: Array[Dictionary] = []
	var _dragging: bool = false
	var _drag_moved_px: float = 0.0
	var _last_drag_pos: Vector2 = Vector2.ZERO

	func _ensure_label_overlay() -> _MapLabelOverlay:
		if _label_overlay == null:
			_label_overlay = _MapLabelOverlay.new()
			_label_overlay.name = "MapLabelOverlay"
			_label_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			_label_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_label_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
			add_child(_label_overlay)
		return _label_overlay

	func _ink_font(font: Font) -> Font:
		return assets.get_ui_font() if assets != null else font

	func _measure_text(font: Font, text: String, sz: int) -> float:
		return _ink_font(font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x

	func _draw_ink_text(font: Font, pos: Vector2, text: String, sz: int, ink: Color, halo: bool = true) -> void:
		_pending_labels.append({"font": _ink_font(font), "pos": pos, "text": text, "sz": sz, "col": ink, "halo": halo})

	func _draw_ink_badge(font: Font, center: Vector2, label: String, fill_col: Color, border_col: Color, text_col: Color) -> void:
		var use_f := _ink_font(font)
		var tw := use_f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var rect := Rect2(center - Vector2(tw * 0.5 + 8.0, 9.5), Vector2(tw + 16.0, 19.0))
		draw_rect(Rect2(rect.position + Vector2(1.5, 2.2), rect.size), Color(0.05, 0.04, 0.03, 0.40))
		draw_rect(rect, fill_col)
		draw_rect(rect, border_col, false, 1.2)
		_pending_labels.append({"font": use_f, "pos": Vector2(rect.position.x + 8.0, rect.position.y + 13.5), "text": label, "sz": 10, "col": text_col, "halo": false})

	func _draw_dashed_curve(pts: PackedVector2Array, col: Color, width: float, dash_len: float, gap_len: float) -> void:
		if pts.size() < 2:
			return
		var total_step := dash_len + gap_len
		var accum := 0.0
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var seg_len := a.distance_to(b)
			if seg_len < 0.5:
				continue
			var dir := (b - a) / seg_len
			var t := 0.0
			while t < seg_len:
				var cycle := fmod(accum + t, total_step)
				if cycle < dash_len:
					var seg_end := minf(seg_len, t + (dash_len - cycle))
					draw_line(a + dir * t, a + dir * seg_end, col, width, true)
					t = seg_end
				else:
					t += total_step - cycle
			accum += seg_len

	func _draw() -> void:
		_pending_labels.clear()
		var font: Font = assets.get_ui_font() if assets != null else get_theme_default_font()
		var w := size.x
		var h := size.y
		if panel_ref == null:
			return
		RealmChartDraw.draw_zelda_world_map(self, font, w, h, {
			"active_region_id": panel_ref.current_region_id,
			"hovered_node_id": panel_ref.hovered_node_id,
			"selected_node_id": panel_ref.selected_node_id,
			"hovered_landmark_id": panel_ref.hovered_landmark_id,
			"selected_landmark_id": panel_ref.selected_landmark_id,
			"hovered_caper_id": panel_ref.hovered_caper_id,
			"selected_caper_id": panel_ref.selected_caper_id,
			"selected_pin_id": panel_ref.selected_pin_id,
			"cam_center": panel_ref.cam_center_world,
			"zoom": panel_ref.map_zoom,
			"player_global_pos": panel_ref.current_global_pos,
			"player_facing": panel_ref.player_facing,
			"camera_yaw": panel_ref.camera_yaw_rad,
			"waypoint_pos": panel_ref.waypoint_world_pos,
			"index_open": panel_ref.index_open,
			"dossier_open": panel_ref.inspect_card != null and panel_ref.inspect_card.visible,
		})
		var ov := _ensure_label_overlay()
		ov.commands = _pending_labels.duplicate()
		ov.queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if panel_ref == null:
			return
		var rect := RealmChartDraw._chart_rect(size.x, size.y)
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				var before_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_zoom = clampf(panel_ref.target_zoom + 0.30, 0.72, 4.6)
				var after_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_cam_center += (before_w - after_w)
				panel_ref._clamp_cam_target()
				SoundManager.play_blip(1.26)
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				var before_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_zoom = clampf(panel_ref.target_zoom - 0.30, 0.72, 4.6)
				var after_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_cam_center += (before_w - after_w)
				panel_ref._clamp_cam_target()
				SoundManager.play_blip(1.04)
				return
			if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				var w_click := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.cam_center_world, panel_ref.map_zoom)
				var hit_pin := RealmChartDraw.hit_test_custom_pin_world(mb.position, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
				if hit_pin >= 0:
					for i in range(GameState.map_custom_pins.size() - 1, -1, -1):
						if int(GameState.map_custom_pins[i].get("id", -1)) == hit_pin:
							GameState.map_custom_pins.remove_at(i)
							break
					if panel_ref.selected_pin_id == hit_pin:
						panel_ref.selected_pin_id = -1
				else:
					var pin := GameState.add_map_pin(w_click, panel_ref.active_stamp_icon)
					panel_ref.selected_pin_id = int(pin.get("id", -1))
				SoundManager.play_ui_click()
				panel_ref.refresh()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed and mb.double_click:
					var w_click := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.cam_center_world, panel_ref.map_zoom)
					if panel_ref.waypoint_world_pos.is_finite() and w_click.distance_to(panel_ref.waypoint_world_pos) < 28.0:
						panel_ref.waypoint_world_pos = Vector2.INF
					else:
						panel_ref.waypoint_world_pos = w_click
					SoundManager.play_ui_click()
					panel_ref.refresh()
					return
				if mb.pressed:
					_dragging = true
					_drag_moved_px = 0.0
					_last_drag_pos = mb.position
				else:
					var was_click := _dragging and _drag_moved_px < 6.0
					_dragging = false
					if was_click:
						_handle_left_click(mb.position)
				return
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _dragging:
				var d := mm.position - _last_drag_pos
				_drag_moved_px += d.length()
				_last_drag_pos = mm.position
				var sc: float = RealmChartDraw.get_base_fit_scale(rect) * float(panel_ref.map_zoom)
				panel_ref.target_cam_center -= d / maxf(0.001, sc)
				panel_ref._clamp_cam_target()
				panel_ref.cam_center_world = panel_ref.target_cam_center
				queue_redraw()
			else:
				_update_hover(mm.position)

	func _update_hover(pos: Vector2) -> void:
		var sp := RealmChartDraw.hit_test_story_pin(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
		var cp := str(sp.get("id", ""))
		var lm := "" if cp != "" else RealmChartDraw.hit_test_landmark_world(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
		var nid := ""
		if cp == "" and lm == "":
			var hit := RealmChartDraw.hit_test_node(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
			nid = str(hit.get("id", ""))
		if cp != panel_ref.hovered_caper_id or lm != panel_ref.hovered_landmark_id or nid != panel_ref.hovered_node_id:
			panel_ref.hovered_caper_id = cp
			panel_ref.hovered_landmark_id = lm
			panel_ref.hovered_node_id = nid
			panel_ref.refresh()

	func _handle_left_click(pos: Vector2) -> void:
		var sp := RealmChartDraw.hit_test_story_pin(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
		var cp := str(sp.get("id", ""))
		var lm := "" if cp != "" else RealmChartDraw.hit_test_landmark_world(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
		var pin_id := -1
		var nid := ""
		if cp == "" and lm == "":
			pin_id = RealmChartDraw.hit_test_custom_pin_world(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
			if pin_id < 0:
				var hit := RealmChartDraw.hit_test_node(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
				nid = str(hit.get("id", ""))
		panel_ref.selected_caper_id = cp if cp != panel_ref.selected_caper_id else ""
		panel_ref.selected_landmark_id = lm if lm != panel_ref.selected_landmark_id else ""
		panel_ref.selected_pin_id = pin_id if pin_id != panel_ref.selected_pin_id else -1
		panel_ref.selected_node_id = nid if nid != panel_ref.selected_node_id else ""
		SoundManager.play_ui_click()
		panel_ref.refresh()
