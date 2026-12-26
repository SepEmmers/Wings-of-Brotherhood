extends PanelContainer

const RealmChartData := preload("res://scripts/data/WorldRealmChartData.gd")
const RealmChartDraw := preload("res://scripts/ui/WorldRealmChartDraw.gd")
const WorldAtlas := preload("res://scripts/world3d/WorldAtlas3D.gd")
const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")

## Zelda-Style Unified Open-World Topographic Map, Local/Dungeon Floor Chart &
## Fast-Travel / Custom Stamp System [M].
##   Mode 0: Interactive World Map (pan/zoom, centered on Boy)
##   Mode 1: Local / Dungeon Map (Catacombs 1F/B1/B2, Ghent Interiors, or Wilds Survey)
##   Mode 2: Full Realm Charter (Flanders -> Brabant -> Meuse Overview)

signal close_requested
signal travel_requested(region_id: String)
signal fast_travel_requested(region_id: String)

var map_canvas: ForestMapCanvas
var m_title: Label
var map_zone_label: Label
var map_notes_label: Label
var view_btn: Button
var travel_btn: Button
var center_btn: Button
var zoom_in_btn: Button
var zoom_out_btn: Button
var clear_pins_btn: Button
var stamp_count_lbl: Label
var inspect_card: PanelContainer
var inspect_title_lbl: Label
var inspect_sub_lbl: Label
var floor_bar: HBoxContainer
var floor_btns: Array[Button] = []
var stamp_btns: Dictionary = {}
var view_mode_btns: Array[Button] = []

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
var map_zoom: float = 1.45
var target_zoom: float = 1.45

var hovered_node_id: String = ""
var selected_node_id: String = ""
var hovered_landmark_id: String = ""
var selected_landmark_id: String = ""
var hovered_caper_id: String = ""
var selected_caper_id: String = ""
var selected_pin_id: int = -1
var active_stamp_icon: String = "beacon"

const STAMP_SPECS := [
	["beacon", "Beacon", "Blue"],
	["sword", "Foe", "Sword"],
	["chest", "Loot", "Chest"],
	["skull", "Danger", "Skull"],
	["campfire", "Camp", "Camp"],
	["star", "Goal", "Star"],
]

const LANDMARK_SURVEY_NOTES: Dictionary = {
	"c2_zwin_postmill": "Timber post-mill overlooking the Zwin salt-meadows east of Bruges's ramparts.",
	"c2_sluice_lockhouse": "Stepped-gable brick lock-cottage guarding the Damme sluice-gates along the southern towpath.",
	"c2_crossroads_sign": "Heraldic oak fingerpost marking the coastal fork between Bruges, the Outskirts, and Ghent.",
	"c3_canal_tollhouse": "Guild tollhouse spanning the Bruges–Ghent canal causeway where wool barges declare passage.",
	"c3_bend_sign": "Weathered canal-dike post guiding travelers along the eastern turn toward Ghent.",
	"c4_brotherhood_cairn": "Highland limestone obelisk inlaid with a faint gold seam above the Sanctuary–Pines gorge.",
	"c4_gorge_sign": "Cliff-edge trail marker between the Brotherhood Sanctuary and Whispering Pines.",
	"c5_ruined_watchtower": "Crumbling stone lookout crowning the pine ridge north of Ghent's city walls.",
	"c5_woodcutter_camp": "Sheltered timber clearing with stacked pine logs and a stone wayside hearth.",
	"c5_pines_sign": "Forest crossroads post linking Whispering Pines, Ghent's north road, and the Brabant spur.",
	"c6_fen_fisherman_jetty": "Stilt-pier and wicker eel weirs jutting over the reed-choked Scheldt–Dijle marsh.",
	"c6_marsh_sign": "Causeway guidepost between Ghent's Brabantpoort and the Brabant Reed-Fens.",
	"c7_dijle_shrine": "Brick Flemish Veldkapel niche-chapel beside the Dijle dike where travelers light votive candles.",
	"c7_dike_sign": "Approach post on the Dijle dike road ascending to Louvain's Brusselsepoort.",
	"c8_abbey_cross": "Carved limestone boundary cross and covered pilgrim well south of Louvain's Naamsepoort.",
	"c8_trail_sign": "Woodland trailhead marker entering the shadowed oaks of Old Heverlee.",
	"c9_meuse_beacon": "Frontier stone watch-beacon with an iron fire-basket overlooking the Hesbaye highroad.",
	"c9_highroad_sign": "Borderland fingerpost pointing east across the gorge toward the Meuse Toll-Bridge.",
	"watermill_homestead": "Your stone Brabant water-mill homestead: crop beds, dragon hoard alcove, and weir waterwheel.",
	"mill_crossroads": "Busy mill-weir crossroads linking the reed dikes, tavern lane, and Bailiff's guildhouse.",
	"reed_tavern": "The Reed & Flagon — fenland alehouse where smugglers trade whispers and warm rye loaves.",
	"bailiff_guildhouse": "Brick guildhouse where Brabant tax bailiffs tally tithes and post bounty notices.",
	"weir_bastion": "Fortified Inquisitor weir-bastion guarding confiscated cargo and copper boiler rigs.",
	"smuggler_quay": "Hidden reed-bank timber quay where black-market barges offload fen contraband.",
	"noble_pasture": "Lord Van Dalen's walled cattle pasture overlooking the northern Brabant marsh.",
	"dymphna_ridge": "High stone ridge crowned by St. Dymphna's Wayside Shrine and golden wind-chimes.",
}


func setup(assets_ref) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 26
	offset_top = 20
	offset_right = -26
	offset_bottom = -20
	visible = false
	assets_ref.style_parchment_panel(self)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	add_child(mv)

	# 1. Top Header Bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	mv.add_child(header)

	m_title = Label.new()
	m_title.text = "REALM ATLAS — FLANDERS & BRABANT"
	m_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_title.add_theme_font_size_override("font_size", 16)
	m_title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
	header.add_child(m_title)

	map_zone_label = Label.new()
	map_zone_label.text = "Location: Port of Bruges"
	map_zone_label.add_theme_font_size_override("font_size", 13)
	map_zone_label.add_theme_color_override("font_color", Color(0.76, 0.92, 0.80))
	header.add_child(map_zone_label)

	var close_top := _make_toolbar_btn("Close [M]", 96, func(): emit_signal("close_requested"))
	header.add_child(close_top)

	# 2. Mode & Zoom Control Row
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	mv.add_child(tab_row)

	var mode_specs := [
		[0, "World Map"],
		[1, "Local / Dungeon"],
		[2, "Full Realm"],
	]
	view_mode_btns.clear()
	for ms in mode_specs:
		var m_idx: int = int(ms[0])
		var mb := _make_toolbar_btn(str(ms[1]), 124, func(): set_view_mode(m_idx))
		tab_row.add_child(mb)
		view_mode_btns.append(mb)

	view_btn = _make_toolbar_btn("Switch [Tab]", 110, toggle_view_mode)
	tab_row.add_child(view_btn)

	var sp_mid := Control.new()
	sp_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(sp_mid)

	floor_bar = HBoxContainer.new()
	floor_bar.add_theme_constant_override("separation", 4)
	floor_bar.visible = false
	tab_row.add_child(floor_bar)
	floor_btns.clear()
	var fl_names := ["1F Nave", "B1 Crypt", "B2 Library"]
	for fi in range(3):
		var fl_idx := fi
		var fb := _make_toolbar_btn(fl_names[fi], 78, func():
			dungeon_floor_view = fl_idx
			SoundManager.play_ui_click()
			refresh()
		)
		floor_bar.add_child(fb)
		floor_btns.append(fb)

	center_btn = _make_toolbar_btn("Center [C]", 94, center_on_player)
	tab_row.add_child(center_btn)
	zoom_out_btn = _make_toolbar_btn("-", 34, func(): _adjust_zoom(-0.28))
	tab_row.add_child(zoom_out_btn)
	zoom_in_btn = _make_toolbar_btn("+", 34, func(): _adjust_zoom(0.28))
	tab_row.add_child(zoom_in_btn)

	# 3. Full-Bleed Map Viewport + Floating Zelda Inspection Card
	var canvas_wrap := Control.new()
	canvas_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_wrap.clip_contents = true
	mv.add_child(canvas_wrap)

	map_canvas = ForestMapCanvas.new()
	map_canvas.assets = assets_ref
	map_canvas.panel_ref = self
	map_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	map_canvas.mouse_exited.connect(_on_canvas_mouse_exited)
	canvas_wrap.add_child(map_canvas)

	_build_floating_inspect_card(canvas_wrap)

	# 4. Bottom Stamp Bar + Travel / Lore Strip
	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 6)
	mv.add_child(bot_row)

	var stamp_lbl := Label.new()
	stamp_lbl.text = "RMB Stamp:"
	stamp_lbl.add_theme_font_size_override("font_size", 12)
	stamp_lbl.add_theme_color_override("font_color", Color(0.92, 0.84, 0.62))
	bot_row.add_child(stamp_lbl)

	stamp_btns.clear()
	for sp in STAMP_SPECS:
		var sid: String = sp[0]
		var sb := _make_toolbar_btn(str(sp[1]), 68, func():
			active_stamp_icon = sid
			SoundManager.play_ui_click()
			_sync_stamp_buttons()
		)
		bot_row.add_child(sb)
		stamp_btns[sid] = sb

	stamp_count_lbl = Label.new()
	stamp_count_lbl.text = "0/12"
	stamp_count_lbl.add_theme_font_size_override("font_size", 12)
	stamp_count_lbl.add_theme_color_override("font_color", Color(0.84, 0.80, 0.68))
	bot_row.add_child(stamp_count_lbl)

	clear_pins_btn = _make_toolbar_btn("Clear Stamps", 104, func():
		GameState.clear_map_pins()
		selected_pin_id = -1
		SoundManager.play_ui_click()
		refresh()
	)
	bot_row.add_child(clear_pins_btn)

	map_notes_label = Label.new()
	map_notes_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	map_notes_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	map_notes_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_notes_label.custom_minimum_size = Vector2(200, 22)
	map_notes_label.add_theme_font_size_override("font_size", 11)
	map_notes_label.add_theme_color_override("font_color", Color(0.90, 0.86, 0.74))
	bot_row.add_child(map_notes_label)


func _make_toolbar_btn(txt: String, min_w: float, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, 28)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(on_press)
	return b


func _build_floating_inspect_card(parent: Control) -> void:
	inspect_card = PanelContainer.new()
	inspect_card.anchor_left = 1.0
	inspect_card.anchor_right = 1.0
	inspect_card.anchor_top = 0.0
	inspect_card.anchor_bottom = 0.0
	inspect_card.offset_left = -316
	inspect_card.offset_top = 12
	inspect_card.offset_right = -12
	inspect_card.offset_bottom = 204
	inspect_card.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.11, 0.92)
	sb.border_color = Color(0.84, 0.68, 0.34, 0.94)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	inspect_card.add_theme_stylebox_override("panel", sb)
	parent.add_child(inspect_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	inspect_card.add_child(vb)

	inspect_title_lbl = Label.new()
	inspect_title_lbl.add_theme_font_size_override("font_size", 14)
	inspect_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48))
	inspect_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(inspect_title_lbl)

	inspect_sub_lbl = Label.new()
	inspect_sub_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspect_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspect_sub_lbl.add_theme_font_size_override("font_size", 12)
	inspect_sub_lbl.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78))
	vb.add_child(inspect_sub_lbl)

	travel_btn = _make_toolbar_btn("Fast Travel [E]", 0, _on_travel_pressed)
	travel_btn.visible = false
	vb.add_child(travel_btn)


func _process(delta: float) -> void:
	if not visible:
		return
	var changed := false
	if view_mode in [0, 2]:
		var pan_v := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): pan_v.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): pan_v.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): pan_v.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): pan_v.y += 1.0
		if pan_v.length_squared() > 0.01:
			target_cam_center += pan_v.normalized() * (720.0 / maxf(0.4, map_zoom)) * delta
			_clamp_cam_target()
		if cam_center_world.distance_squared_to(target_cam_center) > 1.0:
			cam_center_world = cam_center_world.lerp(target_cam_center, minf(1.0, delta * 14.0))
			changed = true
		if absf(map_zoom - target_zoom) > 0.002:
			map_zoom = lerpf(map_zoom, target_zoom, minf(1.0, delta * 14.0))
			changed = true
	if map_canvas != null and (changed or true):
		map_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			toggle_view_mode()
		elif kev.keycode == KEY_C:
			get_viewport().set_input_as_handled()
			center_on_player()
		elif kev.keycode in [KEY_EQUAL, KEY_KP_ADD]:
			get_viewport().set_input_as_handled()
			_adjust_zoom(0.28)
		elif kev.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			get_viewport().set_input_as_handled()
			_adjust_zoom(-0.28)
		elif kev.keycode in [KEY_E, KEY_ENTER] and travel_btn != null and travel_btn.visible:
			get_viewport().set_input_as_handled()
			_on_travel_pressed()
		elif kev.keycode in [KEY_BACKSPACE, KEY_DELETE] and selected_pin_id >= 0:
			get_viewport().set_input_as_handled()
			for i in range(GameState.map_custom_pins.size() - 1, -1, -1):
				if int(GameState.map_custom_pins[i].get("id", -1)) == selected_pin_id:
					GameState.map_custom_pins.remove_at(i)
					selected_pin_id = -1
					SoundManager.play_ui_click()
					refresh()
					break


func on_open() -> void:
	dungeon_floor_view = player_floor
	if current_region_id in ["louvain_catacombs", "ghent_interiors"] or (current_region_id in ["wilds", "hearth"] and GameState.has_forest_map):
		view_mode = 1
	elif view_mode == 1:
		view_mode = 0
	center_on_player(true)
	refresh()


func center_on_player(snap: bool = false) -> void:
	if view_mode == 2:
		target_cam_center = RealmChartDraw.WORLD_MAP_BOUNDS.get_center()
		target_zoom = 1.0
	else:
		target_cam_center = current_global_pos
		if target_zoom < 1.15:
			target_zoom = 1.65
	_clamp_cam_target()
	if snap:
		cam_center_world = target_cam_center
		map_zoom = target_zoom
	if map_canvas != null:
		map_canvas.queue_redraw()


func _adjust_zoom(delta_z: float) -> void:
	if view_mode == 1:
		return
	target_zoom = clampf(target_zoom + delta_z, 0.72, 3.8)
	if view_mode == 2 and target_zoom > 1.25:
		view_mode = 0
	refresh()


func _clamp_cam_target() -> void:
	var b := RealmChartDraw.WORLD_MAP_BOUNDS
	target_cam_center.x = clampf(target_cam_center.x, b.position.x, b.end.x)
	target_cam_center.y = clampf(target_cam_center.y, b.position.y, b.end.y)


func set_player_global_location(global_pos: Vector2, active_region_id: String, params: Dictionary = {}) -> void:
	var eff_rid := active_region_id
	if WorldAtlas.is_interior_region(eff_rid):
		current_global_pos = WorldAtlas.get_interior_anchor_global(eff_rid, params)
	elif WorldAtlas.is_overworld_region(eff_rid):
		current_global_pos = global_pos
	else:
		current_global_pos = RealmChartDraw.get_realm_node_global_pos(RealmChartData.node_id_for_region(eff_rid))
	_has_global_pos = true
	if params.has("facing") and params["facing"] is Vector2:
		player_facing = Vector2(params["facing"])
	if params.has("camera_yaw"):
		camera_yaw_rad = float(params["camera_yaw"])
	if params.has("floor"):
		player_floor = int(params["floor"])
	if params.has("wing_id"):
		current_wing_id = str(params["wing_id"])
	var local_pos := WorldAtlas.global_to_local(eff_rid, current_global_pos) if WorldAtlas.is_overworld_region(eff_rid) else current_player_pos
	set_player_location(eff_rid, local_pos)


func set_player_location(region_id: String, player_pos: Vector2) -> void:
	current_region_id = region_id
	current_player_pos = player_pos
	if not _has_global_pos:
		if WorldAtlas.is_overworld_region(region_id):
			current_global_pos = WorldAtlas.local_to_global(region_id, player_pos)
		elif WorldAtlas.is_interior_region(region_id):
			current_global_pos = WorldAtlas.get_interior_anchor_global(region_id, {"wing_id": current_wing_id})
		else:
			current_global_pos = RealmChartDraw.get_realm_node_global_pos(RealmChartData.node_id_for_region(region_id))
	var realm_node: String = RealmChartData.node_id_for_region(region_id)
	if realm_node != "":
		GameState.unlock_realm_node(realm_node)
	if visible and map_canvas != null:
		map_canvas.queue_redraw()


func set_view_mode(new_mode: int) -> void:
	view_mode = posmod(new_mode, 3)
	hovered_node_id = ""
	hovered_landmark_id = ""
	hovered_caper_id = ""
	if view_mode == 2:
		target_cam_center = RealmChartDraw.WORLD_MAP_BOUNDS.get_center()
		target_zoom = 1.0
	elif view_mode == 0:
		target_cam_center = current_global_pos
		if target_zoom < 1.2:
			target_zoom = 1.65
		_clamp_cam_target()
	elif view_mode == 1:
		dungeon_floor_view = player_floor
	SoundManager.play_ui_click()
	refresh()


func toggle_view_mode() -> void:
	if view_mode == 1:
		set_view_mode(0)
	elif view_mode == 0:
		set_view_mode(1)
	else:
		set_view_mode(0)


func _on_canvas_mouse_exited() -> void:
	var changed := (hovered_node_id != "" or hovered_landmark_id != "" or hovered_caper_id != "")
	hovered_node_id = ""
	hovered_landmark_id = ""
	hovered_caper_id = ""
	if changed and visible:
		refresh()


func _sync_stamp_buttons() -> void:
	for sid: String in stamp_btns.keys():
		var b: Button = stamp_btns[sid]
		b.modulate = Color(1.08, 0.94, 0.56) if sid == active_stamp_icon else Color(0.84, 0.80, 0.72)
	if stamp_count_lbl != null:
		stamp_count_lbl.text = "%d/12" % GameState.map_custom_pins.size()


func _region_display_name(rid: String) -> String:
	var meta := WorldAtlas.get_region_meta(rid)
	if not meta.is_empty():
		return str(meta.get("name", meta.get("display_name", rid)))
	return "Kingdom of Flanders & Brabant"


func _get_landmark_by_id(lid: String) -> Dictionary:
	for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
		if str(lm.get("id", "")) == lid:
			return lm
	return {}


func _region_id_for_realm_node(node_id: String) -> String:
	match node_id:
		"bruges_port", "port_of_bruges": return "port_of_bruges"
		"bruges_city": return "bruges_city"
		"bruges_sanctuary", "sanctuary_cliffs": return "sanctuary_cliffs"
		"whispering_pines", "old_heverlee_woods": return "old_heverlee_woods"
		"ghent_city": return "ghent_city"
		"brabant_fens": return "brabant_fens"
		"louvain", "louvain_city": return "louvain_city"
		"old_heverlee", "heverlee_valley": return "heverlee_valley"
		"hesbaye_uplands", "meuse_crossroads": return "meuse_crossroads"
		"namur_citadel": return "namur_citadel"
		_: return ""


func _sync_inspect_card() -> void:
	if inspect_card == null:
		return
	var cp_id := hovered_caper_id if hovered_caper_id != "" else selected_caper_id
	var lm_id := hovered_landmark_id if hovered_landmark_id != "" else selected_landmark_id
	var nd_id := hovered_node_id if hovered_node_id != "" else selected_node_id
	var target_rid := ""

	if cp_id != "":
		var cp := WorldCaperDirectorScript.get_caper(cp_id)
		if not cp.is_empty():
			inspect_title_lbl.text = str(cp.get("title", cp_id))
			inspect_sub_lbl.text = WorldCaperDirectorScript.format_map_parchment_note(cp_id)
			target_rid = str(cp.get("region_id", ""))
			inspect_card.visible = true
	elif lm_id != "":
		var lm := _get_landmark_by_id(lm_id)
		if not lm.is_empty():
			var lm_rid := str(lm.get("region", ""))
			if GameState.is_landmark_discovered(lm_id) or WorldAtlas.is_playable(lm_rid):
				inspect_title_lbl.text = str(lm.get("name", lm_id))
				inspect_sub_lbl.text = str(LANDMARK_SURVEY_NOTES.get(lm_id, "Charted borderland landmark."))
				target_rid = lm_rid
			else:
				inspect_title_lbl.text = "Uncharted Landmark"
				inspect_sub_lbl.text = "Explore the borderland roads to chart this landmark in ink."
			inspect_card.visible = true
	elif nd_id != "":
		var node := RealmChartData.get_node_by_id(nd_id)
		if not node.is_empty():
			var mapped_rid := _region_id_for_realm_node(nd_id)
			var is_playable_region := (not mapped_rid.is_empty()) and WorldAtlas.is_playable(mapped_rid)
			if RealmChartData.is_node_discovered(node) or is_playable_region:
				inspect_title_lbl.text = _region_display_name(mapped_rid) if is_playable_region else str(node["name"])
				inspect_sub_lbl.text = "%s\n%s" % [str(node["subtitle"]), str(node["lore"])]
				target_rid = mapped_rid
			else:
				inspect_title_lbl.text = "Uncharted Province"
				inspect_sub_lbl.text = "Journey further inland across the borderlands to lift the parchment mist."
			inspect_card.visible = true
	elif selected_pin_id >= 0:
		var found_pin: Dictionary = {}
		for p: Dictionary in GameState.map_custom_pins:
			if int(p.get("id", -1)) == selected_pin_id:
				found_pin = p
				break
		if not found_pin.is_empty():
			inspect_title_lbl.text = str(found_pin.get("label", "Map Marker"))
			inspect_sub_lbl.text = "Custom cartographer stamp. Press [Backspace] or right-click pin to remove."
			inspect_card.visible = true
		else:
			inspect_card.visible = false
	else:
		inspect_card.visible = false

	if travel_btn != null:
		var can_travel := target_rid != "" and WorldAtlas.is_playable(target_rid) and target_rid != current_region_id and GameState.free_travel_unlocked
		travel_btn.visible = can_travel
		if can_travel:
			travel_btn.text = "Fast Travel to %s [E]" % _region_display_name(target_rid)


func _on_travel_pressed() -> void:
	var target_rid := _region_id_for_realm_node(selected_node_id if selected_node_id != "" else hovered_node_id)
	if target_rid == "" and (selected_landmark_id != "" or hovered_landmark_id != ""):
		var lm := _get_landmark_by_id(selected_landmark_id if selected_landmark_id != "" else hovered_landmark_id)
		target_rid = str(lm.get("region", ""))
	if target_rid == "" and (selected_caper_id != "" or hovered_caper_id != ""):
		var cp := WorldCaperDirectorScript.get_caper(selected_caper_id if selected_caper_id != "" else hovered_caper_id)
		target_rid = str(cp.get("region_id", ""))
	if target_rid != "" and WorldAtlas.is_playable(target_rid) and GameState.free_travel_unlocked:
		emit_signal("fast_travel_requested", target_rid)
		emit_signal("travel_requested", target_rid)


func refresh() -> void:
	if map_canvas == null:
		return
	map_zone_label.text = "Location: %s" % _region_display_name(current_region_id)
	for bi in range(view_mode_btns.size()):
		view_mode_btns[bi].modulate = Color(1.08, 0.94, 0.56) if bi == view_mode else Color(0.84, 0.80, 0.72)

	var in_catacombs := (view_mode == 1 and current_region_id == "louvain_catacombs")
	floor_bar.visible = in_catacombs
	if in_catacombs:
		for fi in range(floor_btns.size()):
			floor_btns[fi].modulate = Color(1.08, 0.94, 0.56) if fi == dungeon_floor_view else Color(0.84, 0.80, 0.72)

	var charted_cnt := GameState.get_discovered_landmark_count()
	var total_lm := WorldAtlas.BORDERLAND_LANDMARKS.size()
	if view_mode == 1:
		if current_region_id == "louvain_catacombs":
			m_title.text = "DUNGEON ATLAS — LOUVAIN ABBEY & CATACOMBS"
			map_notes_label.text = "Switch 1F / B1 / B2 above to inspect chambers, crypt slabs & library ledgers."
		elif current_region_id == "ghent_interiors":
			m_title.text = "INTERIOR FLOOR PLAN — GHENT CUTAWAY SUITE"
			map_notes_label.text = "Press [Tab] to return to the unified open-world topographic map."
		else:
			m_title.text = "BORDER SURVEY — WHISPERING PINES"
			map_notes_label.text = "Anna's frontier trail survey. Press [Tab] to view the full Kingdom Atlas."
	elif view_mode == 2:
		m_title.text = "KINGDOM REALM CHARTER — FLANDERS, BRABANT & MEUSE"
		map_notes_label.text = "Drag: Pan • Wheel: Zoom • Click: Inspect/Travel • RMB: Stamp • Landmarks: %d/%d" % [charted_cnt, total_lm]
	else:
		m_title.text = "REALM ATLAS — SEAMLESS OPEN WORLD (ZELDA SURVEY)"
		map_notes_label.text = "Drag: Pan • Wheel: Zoom • [C] Center • RMB: Stamp • Landmarks: %d/%d" % [charted_cnt, total_lm]

	_sync_stamp_buttons()
	_sync_inspect_card()
	map_canvas.queue_redraw()


class _MapLabelOverlay extends Control:
	var commands: Array[Dictionary] = []

	func _draw() -> void:
		for cmd in commands:
			var f: Font = cmd["font"]
			var p: Vector2 = cmd["pos"]
			var txt: String = cmd["text"]
			var sz: int = cmd["sz"]
			var col: Color = cmd["col"]
			if bool(cmd.get("shadow", true)):
				draw_string(f, p + Vector2(1, 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0.86, 0.79, 0.62, 0.85))
			draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


class ForestMapCanvas extends Control:
	const WORLD_W := 2880.0
	const WORLD_H := 2160.0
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

	func _draw_ink_text(font: Font, pos: Vector2, text: String, sz: int, ink: Color) -> void:
		_pending_labels.append({"font": _ink_font(font), "pos": pos, "text": text, "sz": sz, "col": ink, "shadow": true})

	func _draw_ink_badge(font: Font, center: Vector2, label: String, fill_col: Color, border_col: Color, text_col: Color) -> void:
		var use_f := _ink_font(font)
		var tw := use_f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var rect := Rect2(center - Vector2(tw * 0.5 + 5.0, 8.0), Vector2(tw + 10.0, 15.0))
		draw_rect(Rect2(rect.position + Vector2(1, 1), rect.size), Color(0.18, 0.12, 0.08, 0.35))
		draw_rect(rect, fill_col)
		draw_rect(rect, border_col, false, 1.5)
		_pending_labels.append({"font": use_f, "pos": Vector2(rect.position.x + 5.0, rect.position.y + 11.5), "text": label, "sz": 10, "col": text_col, "shadow": false})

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
					draw_line(a + dir * t, a + dir * seg_end, col, width)
					t = seg_end
				else:
					t += total_step - cycle
			accum += seg_len

	func _draw_dotted_mystery_mark(pt: Vector2, highlight: bool) -> void:
		var col := Color(0.36, 0.26, 0.16, 0.65 if highlight else 0.36)
		for i in range(6):
			var ang := float(i) * (TAU / 6.0) + 0.25
			draw_circle(pt + Vector2(cos(ang), sin(ang)) * (5.0 if highlight else 4.2), 1.1, col)
		draw_circle(pt, 1.1, col)

	func _draw_landmark_woodcut_icon(pt: Vector2, kind: String, is_lit: bool, is_focus: bool) -> void:
		var ink := Color(0.17, 0.11, 0.06, 0.96)
		var wash := Color(0.95, 0.80, 0.42, 0.45) if is_lit else Color(0.88, 0.78, 0.56, 0.38)
		var rim_r := 8.5 if kind != "fingerpost" else 6.0
		if is_focus:
			draw_circle(pt, rim_r + 3.0, Color(0.96, 0.78, 0.28, 0.38))
			draw_arc(pt, rim_r + 3.0, 0.0, TAU, 18, Color(0.76, 0.48, 0.12, 0.95), 1.6)
		draw_circle(pt, rim_r, wash)
		draw_arc(pt, rim_r, 0.0, TAU, 16, Color(0.32, 0.22, 0.12, 0.55), 1.0)
		draw_circle(pt, 2.5 if kind == "fingerpost" else 3.5, Color(0.96, 0.62, 0.18) if is_lit else ink)

	func _draw_wax_seal_caper_pin(font: Font, pt: Vector2, caper: Dictionary, is_focus: bool) -> void:
		var cid := str(caper.get("id", ""))
		var is_main := str(caper.get("kind", "side")) == "main"
		var is_done := GameState.is_caper_complete(cid)
		var wax_col := Color(0.42, 0.48, 0.36) if is_done else (Color(0.84, 0.62, 0.16) if is_main else Color(0.36, 0.44, 0.56))
		var rim_col := Color(0.72, 0.82, 0.58) if is_done else (Color(0.98, 0.88, 0.46) if is_main else Color(0.76, 0.80, 0.86))
		var seal_r := 8.5 if is_main else 7.5
		if is_focus:
			draw_circle(pt, seal_r + 4.0, Color(0.98, 0.82, 0.30, 0.38))
			draw_arc(pt, seal_r + 4.0, 0.0, TAU, 20, Color(0.72, 0.46, 0.10), 1.7)
		draw_circle(pt + Vector2(1.4, 1.6), seal_r, Color(0.14, 0.09, 0.05, 0.42))
		draw_circle(pt, seal_r, wax_col)
		draw_arc(pt, seal_r - 1.2, 0.0, TAU, 18, rim_col, 1.2)
		var glyph := str(caper.get("seal_code", "*")) if not is_done else "✓"
		_pending_labels.append({"font": _ink_font(font), "pos": pt + Vector2(-3.5, 3.6), "text": glyph, "sz": 9, "col": Color(0.98, 0.94, 0.84), "shadow": false})

	func _draw_vellum_frame(font: Font, w: float, h: float) -> void:
		var vellum: Texture2D = assets.get_tex("ui_map_vellum.png") if assets != null else null
		if vellum != null:
			draw_texture_rect(vellum, Rect2(0, 0, w, h), true)
		else:
			draw_rect(Rect2(0, 0, w, h), Color(0.79, 0.71, 0.54))
		draw_rect(Rect2(3, 3, w - 6, h - 6), Color(0.24, 0.17, 0.10), false, 2.0)
		draw_rect(Rect2(9, 9, w - 18, h - 18), Color(0.46, 0.34, 0.20), false, 1.0)
		var comp_tex: Texture2D = assets.get_tex("ui_map_compass.png") if assets != null else null
		if comp_tex != null:
			draw_texture_rect(comp_tex, Rect2(Vector2(18, 18), Vector2(36, 36)), false)
			_draw_ink_text(font, Vector2(32, 16), "N", 10, Color(0.55, 0.14, 0.10))
		var bh_emblem: Texture2D = assets.get_tex("ui_brotherhood_emblem.png") if assets != null else null
		if bh_emblem != null:
			draw_texture_rect(bh_emblem, Rect2(Vector2(18, h - 58), Vector2(40, 40)), false, Color(1.0, 1.0, 1.0, 0.88))

	func _draw() -> void:
		_pending_labels.clear()
		var font: Font = assets.get_ui_font() if assets != null else get_theme_default_font()
		var w := size.x
		var h := size.y
		_draw_vellum_frame(font, w, h)
		if panel_ref == null:
			return
		var vm := int(panel_ref.view_mode)
		if vm == 1:
			if str(panel_ref.current_region_id) in ["louvain_catacombs", "ghent_interiors"]:
				RealmChartDraw.draw_dungeon_map(self, font, w, h, {
					"active_region_id": panel_ref.current_region_id,
					"dungeon_floor": panel_ref.dungeon_floor_view,
					"player_floor": panel_ref.player_floor,
					"wing_id": panel_ref.current_wing_id,
					"current_player_pos": panel_ref.current_player_pos,
					"player_facing": panel_ref.player_facing,
				})
			else:
				_draw_wilds_survey(font, w, h)
		else:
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
			})
		var ov := _ensure_label_overlay()
		ov.commands = _pending_labels.duplicate()
		ov.queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if panel_ref == null or int(panel_ref.view_mode) == 1:
			return
		var rect := RealmChartDraw._chart_rect(size.x, size.y)
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				var before_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_zoom = clampf(panel_ref.target_zoom + 0.24, 0.72, 3.8)
				var after_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_cam_center += (before_w - after_w)
				panel_ref._clamp_cam_target()
				SoundManager.play_blip(1.3)
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				var before_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_zoom = clampf(panel_ref.target_zoom - 0.24, 0.72, 3.8)
				var after_w := RealmChartDraw.screen_to_world(mb.position, rect, panel_ref.target_cam_center, panel_ref.target_zoom)
				panel_ref.target_cam_center += (before_w - after_w)
				panel_ref._clamp_cam_target()
				SoundManager.play_blip(1.05)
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
		var cp := RealmChartDraw.hit_test_caper_world(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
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
		var cp := RealmChartDraw.hit_test_caper_world(pos, size.x, size.y, panel_ref.cam_center_world, panel_ref.map_zoom)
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

	func _draw_wilds_survey(font: Font, w: float, h: float) -> void:
		if not GameState.has_forest_map:
			var seal: Texture2D = assets.get_tex("ui_wax_seal.png") if assets != null else null
			if seal != null:
				draw_texture_rect(seal, Rect2(w * 0.5 - 24, h * 0.5 - 52, 48, 48), false)
			_draw_ink_text(font, Vector2(w * 0.5 - 140, h * 0.5 + 14), "[ No Border Survey Map Recovered Yet ]", 15, Color(0.26, 0.18, 0.12))
			return
		var pad_x := 36.0
		var pad_y := 24.0
		var map_w := w - pad_x * 2.0
		var map_h := h - pad_y * 2.0
		var to_m := func(wp: Vector2) -> Vector2:
			return Vector2(pad_x + (wp.x / WORLD_W) * map_w, pad_y + (wp.y / WORLD_H) * map_h)
		var pine_stamp: Texture2D = assets.get_tex("map_stamp_pines.png") if assets != null else null
		for tc in [Vector2(620, 1680), Vector2(460, 1120), Vector2(960, 1520), Vector2(1420, 560), Vector2(2460, 960)]:
			if pine_stamp != null:
				var tp: Vector2 = to_m.call(tc)
				draw_texture_rect(pine_stamp, Rect2(tp - Vector2(14, 11), Vector2(28, 22)), false, Color(0.86, 0.82, 0.72, 0.88))
		var routes := [
			[Vector2(270, 1890), Vector2(305, 1410)], [Vector2(305, 1410), Vector2(845, 1285)],
			[Vector2(845, 1285), Vector2(675, 845)], [Vector2(675, 845), Vector2(265, 300)],
			[Vector2(265, 300), Vector2(1110, 305)], [Vector2(1110, 305), Vector2(1185, 845)],
			[Vector2(1185, 845), Vector2(1685, 1390)], [Vector2(1685, 1390), Vector2(2110, 1315)],
			[Vector2(2110, 1315), Vector2(2155, 700)], [Vector2(2155, 700), Vector2(2620, 255)],
		]
		for rt in routes:
			_draw_dashed_curve(PackedVector2Array([to_m.call(rt[0]), to_m.call(rt[1])]), Color(0.28, 0.20, 0.12), 2.4, 7.0, 4.0)
		for nd in [
			[Vector2(270, 1890), "Crash Ravine"], [Vector2(265, 300), "Obsidian Hollow"],
			[Vector2(1185, 845), "Fire Alpha"], [Vector2(2110, 1315), "Cairn II"],
			[Vector2(2620, 255), "Watchtower Hearth"],
		]:
			var pt: Vector2 = to_m.call(nd[0])
			draw_circle(pt, 5.0, Color(0.32, 0.22, 0.14))
			_draw_ink_text(font, pt + Vector2(-24, 15), nd[1], 10, Color(0.16, 0.10, 0.06))
		if str(panel_ref.current_region_id) in ["wilds", "hearth"]:
			var p_loc := Vector2(2620, 255) if str(panel_ref.current_region_id) == "hearth" else Vector2(panel_ref.current_player_pos)
			RealmChartDraw._draw_zelda_player_arrow(self, to_m.call(p_loc), panel_ref.player_facing, panel_ref.camera_yaw_rad, 0.5)
