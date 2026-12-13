extends PanelContainer

const RealmChartData := preload("res://scripts/data/WorldRealmChartData.gd")
const RealmChartDraw := preload("res://scripts/ui/WorldRealmChartDraw.gd")
const WorldAtlas := preload("res://scripts/world/WorldAtlasData.gd")
const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")

## Cartographic Connected World Map, Frontier Survey & Kingdom Realm Chart [M].
## Mode 0: Interconnected Coastal Bruges (Port, Walled City, Outskirts, Sanctuary, Pines).
## Mode 1: Anna's Border Survey Map of Whispering Pines.
## Mode 2: Full Realm Charter of Flanders, Brabant & the Meuse Borderlands (Belgium).

signal close_requested
signal travel_requested(region_id: String)

var map_canvas: ForestMapCanvas
var m_title: Label
var map_zone_label: Label
var map_notes_label: Label
var view_btn: Button
var travel_btn: Button
var view_mode_btns: Array[Button] = []

var view_mode: int = 0
var current_region_id: String = "bruges"
var current_player_pos: Vector2 = Vector2.ZERO
var current_global_pos: Vector2 = Vector2.ZERO
var _has_global_pos: bool = false
var _last_region_mode_check: String = ""
var hovered_node_id: String = ""
var selected_node_id: String = ""
var hovered_landmark_id: String = ""
var selected_landmark_id: String = ""
var hovered_caper_id: String = ""
var selected_caper_id: String = ""

const LANDMARK_REALM_NORM_POS: Dictionary = {
	"c2_zwin_postmill": Vector2(0.242, 0.278),
	"c2_sluice_lockhouse": Vector2(0.214, 0.308),
	"c2_crossroads_sign": Vector2(0.232, 0.258),
	"c3_canal_tollhouse": Vector2(0.286, 0.332),
	"c3_bend_sign": Vector2(0.264, 0.346),
	"c4_brotherhood_cairn": Vector2(0.324, 0.230),
	"c4_gorge_sign": Vector2(0.334, 0.256),
	"c5_ruined_watchtower": Vector2(0.338, 0.312),
	"c5_woodcutter_camp": Vector2(0.402, 0.320),
	"c5_pines_sign": Vector2(0.382, 0.344),
	"c6_fen_fisherman_jetty": Vector2(0.405, 0.378),
	"c6_marsh_sign": Vector2(0.416, 0.406),
	"c7_dijle_shrine": Vector2(0.506, 0.418),
	"c7_dike_sign": Vector2(0.495, 0.448),
	"c8_abbey_cross": Vector2(0.550, 0.504),
	"c8_trail_sign": Vector2(0.580, 0.506),
	"c9_meuse_beacon": Vector2(0.606, 0.554),
	"c9_highroad_sign": Vector2(0.616, 0.584),
}

const LANDMARK_WORLD_MODE0_POS: Dictionary = {
	"c2_zwin_postmill": Vector2(368.0, 224.0),
	"c2_sluice_lockhouse": Vector2(328.0, 250.0),
	"c2_crossroads_sign": Vector2(352.0, 206.0),
	"c4_brotherhood_cairn": Vector2(596.0, 146.0),
	"c4_gorge_sign": Vector2(598.0, 174.0),
}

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
}


func setup(assets_ref) -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -410
	offset_top = -308
	offset_right = 410
	offset_bottom = 308
	visible = false
	assets_ref.style_parchment_panel(self)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	add_child(mv)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	mv.add_child(header)

	m_title = Label.new()
	m_title.text = "CONNECTED REALM CHART — BRUGES TO SANCTUARY"
	m_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_title.add_theme_font_size_override("font_size", 15)
	m_title.add_theme_color_override("font_color", Color(0.96, 0.84, 0.50))
	header.add_child(m_title)

	map_zone_label = Label.new()
	map_zone_label.text = "Region: Port of Bruges"
	map_zone_label.add_theme_font_size_override("font_size", 13)
	map_zone_label.add_theme_color_override("font_color", Color(0.75, 0.90, 0.78))
	header.add_child(map_zone_label)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	mv.add_child(tab_row)

	var mode_specs := [
		[0, "1. Coastal Bruges"],
		[1, "2. Wilds Survey"],
		[2, "3. Kingdom Charter (Flanders → Meuse)"],
	]
	view_mode_btns.clear()
	for ms in mode_specs:
		var m_idx: int = int(ms[0])
		var mb := Button.new()
		mb.text = str(ms[1])
		mb.custom_minimum_size = Vector2(0, 26)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL if m_idx == 2 else 0
		mb.pressed.connect(func(): set_view_mode(m_idx))
		tab_row.add_child(mb)
		view_mode_btns.append(mb)

	view_btn = Button.new()
	view_btn.text = "Cycle Chart [Tab]"
	view_btn.custom_minimum_size = Vector2(138, 26)
	view_btn.pressed.connect(toggle_view_mode)
	tab_row.add_child(view_btn)

	map_canvas = ForestMapCanvas.new()
	map_canvas.assets = assets_ref
	map_canvas.panel_ref = self
	map_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	map_canvas.custom_minimum_size = Vector2(764, 384)
	map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_canvas.mouse_exited.connect(_on_canvas_mouse_exited)
	mv.add_child(map_canvas)

	map_notes_label = Label.new()
	map_notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_notes_label.custom_minimum_size = Vector2(740, 48)
	map_notes_label.add_theme_font_size_override("font_size", 13)
	map_notes_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.76))
	mv.add_child(map_notes_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	mv.add_child(footer)

	travel_btn = Button.new()
	travel_btn.text = "Travel to Selected Province"
	travel_btn.custom_minimum_size = Vector2(0, 30)
	travel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	travel_btn.visible = false
	travel_btn.pressed.connect(_on_travel_pressed)
	footer.add_child(travel_btn)

	var m_close := Button.new()
	m_close.text = "Fold Chart [M / Esc]"
	m_close.custom_minimum_size = Vector2(180, 30)
	m_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_close.pressed.connect(func(): emit_signal("close_requested"))
	footer.add_child(m_close)


func set_player_global_location(global_pos: Vector2, active_region_id: String, params: Dictionary = {}) -> void:
	var eff_rid: String = active_region_id
	if WorldAtlas.is_interior_region(eff_rid):
		current_global_pos = WorldAtlas.get_interior_anchor_global(eff_rid, params)
	else:
		current_global_pos = global_pos
		if eff_rid == "":
			eff_rid = WorldAtlas.get_nearest_overworld_region(current_global_pos)
	_has_global_pos = true
	var local_pos: Vector2 = WorldAtlas.global_to_local(eff_rid, current_global_pos) if WorldAtlas.is_overworld_region(eff_rid) else current_player_pos
	set_player_location(eff_rid, local_pos)


func set_player_location(region_id: String, player_pos: Vector2) -> void:
	current_region_id = region_id
	current_player_pos = player_pos
	var realm_node := RealmChartData.node_id_for_region(region_id)
	if realm_node != "":
		GameState.unlock_realm_node(realm_node)
	if _last_region_mode_check != region_id:
		_last_region_mode_check = region_id
		if int(GameState.current_step) >= int(GameState.QuestStep.BOOK2_BRABANT_FENS) or region_id in [
			"ghent_city", "ghent_interiors", "brabant_fens", "louvain", "louvain_catacombs", "old_heverlee", "old_heverlee_shrine", "meuse_crossroads", "anna_ch1_sanctuary", "anna_ch1_raid", "hesbaye_uplands", "namur_citadel", "ardennes_ridge", "blood_citadel"
		]:
			view_mode = 2
		elif region_id in ["wilds", "hearth"] and GameState.has_forest_map:
			view_mode = 1
		else:
			view_mode = 0
	if visible and map_canvas != null:
		map_canvas.queue_redraw()


func set_view_mode(new_mode: int) -> void:
	view_mode = posmod(new_mode, 3)
	if view_mode != 2:
		hovered_node_id = ""
	hovered_landmark_id = ""
	selected_landmark_id = ""
	hovered_caper_id = ""
	selected_caper_id = ""
	SoundManager.play_ui_click()
	refresh()


func toggle_view_mode() -> void:
	set_view_mode((view_mode + 1) % 3)


func _on_canvas_mouse_exited() -> void:
	var changed := false
	if hovered_node_id != "":
		hovered_node_id = ""
		changed = true
	if hovered_landmark_id != "":
		hovered_landmark_id = ""
		changed = true
	if hovered_caper_id != "":
		hovered_caper_id = ""
		changed = true
	if changed and visible and (view_mode == 0 or view_mode == 2):
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		toggle_view_mode()


func _region_display_name(rid: String) -> String:
	match rid:
		"bruges": return "Port of Bruges"
		"house": return "Uncle Willem's Cottage (Port Quarter)"
		"bruges_city": return "Walled City of Bruges"
		"outskirts": return "Bruges Coastal Outskirts"
		"sanctuary": return "Brotherhood Sanctuary"
		"wilds": return "Whispering Pines — %s" % GameState.active_wilds_zone
		"hearth": return "Frontier Watchtower Hearth"
		"flight": return "Aerial Sortie over Flanders"
		"ghent_city": return "Grand Metropolis of Ghent"
		"ghent_interiors": return "Ghent — Notable Interior"
		"brabant_fens": return "Brabant Mill Farmstead" if GameState.post_leuven_flipped else "Brabant Reed-Fens"
		"louvain": return "Louvain — Dijle Cloth-Quarter"
		"louvain_catacombs": return "Louvain — Cathedral & Catacombs"
		"old_heverlee": return "Old Heverlee Woods"
		"old_heverlee_shrine": return "Old Heverlee — First Golden Shrine"
		"meuse_crossroads": return "Meuse Toll-Bridge & Noble Crossroads"
		"anna_ch1_sanctuary": return "Sanctuary — Anna's Council"
		"anna_ch1_raid": return "Brabant River — Blood-Barge Raid"
		"hesbaye_uplands": return "Hesbaye Uplands"
		"namur_citadel": return "Namur Cliff-Citadel"
		"ardennes_ridge": return "Ardennes Mist-Gorges"
		"blood_citadel": return "Meuse Blood-Citadel"
		_: return "Kingdom of Flanders & Brabant"


func _get_landmark_by_id(lid: String) -> Dictionary:
	if lid.is_empty():
		return {}
	for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
		if str(lm.get("id", "")) == lid:
			return lm
	return {}


func _format_landmark_note(lid: String) -> String:
	var lm := _get_landmark_by_id(lid)
	if lm.is_empty():
		return ""
	if not GameState.is_landmark_discovered(lid):
		return "[ Uncharted Wayside Landmark ] — Explore the borderland roads to chart this site in ink."
	var lname: String = str(lm.get("name", lid))
	var conn_id: String = str(lm.get("connector", ""))
	var note: String = str(LANDMARK_SURVEY_NOTES.get(lid, "Charted borderland landmark along the kingdom roads."))
	var lit_tag := "  •  Hearth Lit" if GameState.is_wayside_stop_lit(lid) else ""
	return "%s (%s%s) — %s" % [lname, conn_id, lit_tag, note]


func _format_realm_notes() -> String:
	var inspect_caper := hovered_caper_id if hovered_caper_id != "" else selected_caper_id
	if inspect_caper != "":
		var cp_note := WorldCaperDirectorScript.format_map_parchment_note(inspect_caper)
		if cp_note != "":
			return cp_note
	var inspect_lm := hovered_landmark_id if hovered_landmark_id != "" else selected_landmark_id
	if inspect_lm != "":
		var lm_note := _format_landmark_note(inspect_lm)
		if lm_note != "":
			return lm_note
	var inspect_id := hovered_node_id if hovered_node_id != "" else selected_node_id
	if inspect_id != "":
		var node := RealmChartData.get_node_by_id(inspect_id)
		if not node.is_empty():
			if not RealmChartData.is_node_discovered(node):
				return "[ Uncharted Frontier ] — Advance further inland by foot or dragon-wing sorties to survey this province."
			var feat_str := ", ".join(node.get("features", []))
			return "%s (%s) — %s  [%s]" % [str(node["name"]), str(node["subtitle"]), str(node["lore"]), feat_str]
	var cur_node := RealmChartData.get_node_by_id(RealmChartData.node_id_for_region(current_region_id))
	var cur_name := str(cur_node.get("name", _region_display_name(current_region_id)))
	if GameState.post_leuven_flipped:
		return "Open-World Farmstead Era: %s & %s retired to %s; Captain Anna fuming via Kestrel from %s. Select any charted province to fly/travel!" % [
			GameState.player_name, GameState.gold_dragon_name, cur_name, str(RealmChartData.get_node_by_id(RealmChartData.get_anna_anchor_node_id()).get("name", "Sanctuary Cliffs"))
		]
	if GameState.book2_started or int(GameState.current_step) >= int(GameState.QuestStep.BOOK2_BRABANT_FENS):
		var anna_n := RealmChartData.get_node_by_id(RealmChartData.get_anna_anchor_node_id())
		return "Theater Overview: Boy & %s currently at %s; Captain Anna & Virelai operating near %s. Hover or click any province seal to read survey notes." % [
			GameState.gold_dragon_name, cur_name, str(anna_n.get("name", "Sanctuary Cliffs"))
		]
	return "Kingdom Realm Charter: Charted provinces from Flanders' North Sea coast inland through Brabant to the Meuse borderlands (currently at %s). Hover or click any seal to inspect." % cur_name


func refresh() -> void:
	if map_canvas == null:
		return
	map_zone_label.text = "Location: %s" % _region_display_name(current_region_id)
	for bi in range(view_mode_btns.size()):
		var b: Button = view_mode_btns[bi]
		b.modulate = Color(1.08, 0.94, 0.62) if bi == view_mode else Color(0.84, 0.80, 0.72)
	if view_mode == 0:
		m_title.text = "CONNECTED WORLD CHART — BRUGES TO BROTHERHOOD SANCTUARY"
		var inspect_cp0 := hovered_caper_id if hovered_caper_id != "" else selected_caper_id
		var inspect_lm0 := hovered_landmark_id if hovered_landmark_id != "" else selected_landmark_id
		if inspect_cp0 != "":
			map_notes_label.text = WorldCaperDirectorScript.format_map_parchment_note(inspect_cp0)
		elif inspect_lm0 != "":
			map_notes_label.text = _format_landmark_note(inspect_lm0)
		else:
			var charted_cnt: int = GameState.get_discovered_landmark_count()
			var total_lm: int = WorldAtlas.BORDERLAND_LANDMARKS.size()
			map_notes_label.text = (
				"Walk seamlessly between every gate and quay: Port of Bruges docks directly south of the Walled City's "
				+ "South Port Gate. Head east through Bruges's East Outskirts Gate across the Zwin canal to reach the Brotherhood Sanctuary cliffs. "
				+ "[Borderland Landmarks Charted: %d / %d]" % [charted_cnt, total_lm]
			)
	elif view_mode == 1:
		m_title.text = "BROTHERHOOD BORDER SURVEY — WHISPERING PINES"
		if not GameState.has_forest_map:
			map_notes_label.text = "You have not yet recovered Anna's Border Survey Map. Switch tabs or press [Tab] for Coastal Bruges or the Kingdom Charter."
		elif GameState.carrying_egg:
			map_notes_label.text = (
				"Anna's Margin Note: \"North-central gorge past Cairn I ends in a sheer frost cliff. Trail skirts SOUTH past Split-Oak & Watch-Fire Alpha "
				+ "toward Two-Horn Boulder and Hemlock Bend, then follows the creek bend north past Cairn II toward the Watchtower Gate.\""
			)
		else:
			map_notes_label.text = "Tracks wind north through Fallen Hemlock Glade into the sunken western ravine—ridges lock the eastern Watchtower pass until you find Obsidian Hollow."
	else:
		m_title.text = "KINGDOM REALM CHARTER — FLANDERS, BRABANT & MEUSE"
		map_notes_label.text = _format_realm_notes()
	_sync_travel_button()
	map_canvas.queue_redraw()


func _region_id_for_realm_node(node_id: String) -> String:
	match node_id:
		"bruges_port": return "bruges"
		"bruges_city": return "bruges_city"
		"bruges_sanctuary": return "sanctuary"
		"whispering_pines": return "wilds"
		"ghent_city": return "ghent_city"
		"brabant_fens": return "brabant_fens"
		"louvain": return "louvain"
		"old_heverlee": return "old_heverlee"
		"hesbaye_uplands": return "meuse_crossroads"
		_: return ""


func _sync_travel_button() -> void:
	if travel_btn == null:
		return
	var target_nid := selected_node_id
	var target_rid := _region_id_for_realm_node(target_nid)
	var caper_title := ""
	if target_rid == "" and selected_caper_id != "":
		var cp := WorldCaperDirectorScript.get_caper(selected_caper_id)
		if not cp.is_empty():
			target_rid = str(cp.get("region_id", ""))
			caper_title = str(cp.get("short_title", target_rid))
	var show_t := (view_mode == 2 and GameState.free_travel_unlocked and target_rid != "")
	travel_btn.visible = show_t
	if show_t:
		if caper_title != "":
			travel_btn.text = "Fly / Travel to %s (%s)" % [_region_display_name(target_rid), caper_title]
		else:
			var node := RealmChartData.get_node_by_id(target_nid)
			travel_btn.text = "Fly / Travel to %s" % str(node.get("name", target_rid))


func _on_travel_pressed() -> void:
	var target_rid := _region_id_for_realm_node(selected_node_id)
	if target_rid == "" and selected_caper_id != "":
		var cp := WorldCaperDirectorScript.get_caper(selected_caper_id)
		target_rid = str(cp.get("region_id", ""))
	if target_rid != "" and GameState.free_travel_unlocked:
		emit_signal("travel_requested", target_rid)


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
		if assets != null:
			return assets.get_ui_font()
		return font

	func _draw_ink_text(font: Font, pos: Vector2, text: String, sz: int, ink: Color) -> void:
		_pending_labels.append({
			"font": _ink_font(font),
			"pos": pos,
			"text": text,
			"sz": sz,
			"col": ink,
			"shadow": true,
		})

	func _draw_ink_badge(font: Font, center: Vector2, label: String, fill_col: Color, border_col: Color, text_col: Color) -> void:
		var use_f := _ink_font(font)
		var tw := use_f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var rect := Rect2(center - Vector2(tw * 0.5 + 5.0, 8.0), Vector2(tw + 10.0, 15.0))
		draw_rect(Rect2(rect.position + Vector2(1, 1), rect.size), Color(0.18, 0.12, 0.08, 0.35))
		draw_rect(rect, fill_col)
		draw_rect(rect, border_col, false, 1.5)
		_pending_labels.append({
			"font": use_f,
			"pos": Vector2(rect.position.x + 5.0, rect.position.y + 11.5),
			"text": label,
			"sz": 10,
			"col": text_col,
			"shadow": false,
		})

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

	func _draw_vellum_frame(font: Font, w: float, h: float) -> void:
		var vellum: Texture2D = assets.get_tex("ui_map_vellum.png") if assets != null else null
		if vellum != null:
			draw_texture_rect(vellum, Rect2(0, 0, w, h), true)
		else:
			draw_rect(Rect2(0, 0, w, h), Color(0.79, 0.71, 0.54))
		draw_rect(Rect2(0, 0, w, 12), Color(0.32, 0.22, 0.12, 0.16))
		draw_rect(Rect2(0, h - 12, w, 12), Color(0.32, 0.22, 0.12, 0.16))
		draw_rect(Rect2(0, 12, 12, h - 24), Color(0.32, 0.22, 0.12, 0.16))
		draw_rect(Rect2(w - 12, 12, 12, h - 24), Color(0.32, 0.22, 0.12, 0.16))
		draw_rect(Rect2(3, 3, w - 6, h - 6), Color(0.24, 0.17, 0.10), false, 2.0)
		draw_rect(Rect2(9, 9, w - 18, h - 18), Color(0.46, 0.34, 0.20), false, 1.0)
		var tick_w := 32.0
		var tx := 9.0
		var toggle := false
		while tx + tick_w <= w - 9.0:
			if toggle:
				draw_rect(Rect2(tx, 4, tick_w, 4), Color(0.30, 0.21, 0.12, 0.75))
				draw_rect(Rect2(tx, h - 8, tick_w, 4), Color(0.30, 0.21, 0.12, 0.75))
			toggle = not toggle
			tx += tick_w
		var ty := 9.0
		toggle = false
		while ty + tick_w <= h - 9.0:
			if toggle:
				draw_rect(Rect2(4, ty, 4, tick_w), Color(0.30, 0.21, 0.12, 0.75))
				draw_rect(Rect2(w - 8, ty, 4, tick_w), Color(0.30, 0.21, 0.12, 0.75))
			toggle = not toggle
			ty += tick_w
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
		var vm: int = int(panel_ref.view_mode) if panel_ref != null else 0
		if vm == 0:
			_draw_world_map(font, w, h)
		elif vm == 1:
			_draw_wilds_survey(font, w, h)
		else:
			var rid: String = str(panel_ref.current_region_id) if panel_ref != null else "bruges"
			var hov: String = str(panel_ref.hovered_node_id) if panel_ref != null else ""
			var sel: String = str(panel_ref.selected_node_id) if panel_ref != null else ""
			RealmChartDraw.draw_realm_chart(self, font, w, h, rid, hov, sel)
			_draw_realm_borderland_landmarks(font, w, h)
			_draw_caper_pins_for_mode(font, 2, w, h)
		var ov := _ensure_label_overlay()
		ov.commands = _pending_labels.duplicate()
		ov.queue_redraw()

	func _landmark_canvas_pos(lid: String, vm: int, w: float, h: float) -> Vector2:
		if vm == 0:
			if panel_ref != null and panel_ref.LANDMARK_WORLD_MODE0_POS.has(lid):
				return Vector2(panel_ref.LANDMARK_WORLD_MODE0_POS[lid])
			return Vector2(-1000.0, -1000.0)
		if vm == 2:
			if panel_ref != null and panel_ref.LANDMARK_REALM_NORM_POS.has(lid):
				var norm: Vector2 = Vector2(panel_ref.LANDMARK_REALM_NORM_POS[lid])
				var rect := Rect2(20.0, 18.0, w - 40.0, h - 36.0)
				return rect.position + Vector2(norm.x * rect.size.x, norm.y * rect.size.y)
		return Vector2(-1000.0, -1000.0)

	func _hit_test_landmark(local_pos: Vector2, vm: int, w: float, h: float) -> String:
		if vm != 0 and vm != 2:
			return ""
		var best_id := ""
		var best_d := 13.0 if vm == 2 else 15.0
		for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
			var lid: String = str(lm.get("id", ""))
			var kind: String = str(lm.get("kind", ""))
			var discovered: bool = GameState.is_landmark_discovered(lid)
			if not discovered and kind == "fingerpost":
				continue
			var pt := _landmark_canvas_pos(lid, vm, w, h)
			if pt.x < 0.0:
				continue
			var d := local_pos.distance_to(pt)
			if d < best_d:
				best_d = d
				best_id = lid
		return best_id

	func _draw_dotted_mystery_mark(pt: Vector2, highlight: bool) -> void:
		var col := Color(0.36, 0.26, 0.16, 0.62 if highlight else 0.34)
		var rad := 5.0 if highlight else 4.2
		for i in range(6):
			var ang := float(i) * (TAU / 6.0) + 0.25
			var dp := pt + Vector2(cos(ang), sin(ang)) * rad
			draw_circle(dp, 1.1, col)
		draw_circle(pt, 1.1, col)

	func _draw_landmark_woodcut_icon(pt: Vector2, kind: String, is_lit: bool, is_focus: bool) -> void:
		var ink := Color(0.17, 0.11, 0.06, 0.96)
		var wash := Color(0.95, 0.80, 0.42, 0.42) if is_lit else Color(0.88, 0.78, 0.56, 0.36)
		var rim_r := 8.5 if kind != "fingerpost" else 6.0
		if is_focus:
			draw_circle(pt, rim_r + 3.0, Color(0.96, 0.78, 0.28, 0.36))
			draw_arc(pt, rim_r + 3.0, 0.0, TAU, 18, Color(0.76, 0.48, 0.12, 0.95), 1.6)
		draw_circle(pt, rim_r, wash)
		draw_arc(pt, rim_r, 0.0, TAU, 16, Color(0.32, 0.22, 0.12, 0.55), 1.0)

		match kind:
			"windmill":
				# Miniature Flemish post-mill body + crossed X sails
				draw_rect(Rect2(pt + Vector2(-2.2, -1.5), Vector2(4.4, 5.5)), Color(0.58, 0.42, 0.24, 0.85))
				draw_rect(Rect2(pt + Vector2(-2.2, -1.5), Vector2(4.4, 5.5)), ink, false, 1.1)
				draw_line(pt + Vector2(-4.5, 4.2), pt + Vector2(4.5, 4.2), ink, 1.2)
				draw_line(pt + Vector2(-5.5, -5.8), pt + Vector2(5.5, 2.2), ink, 1.4)
				draw_line(pt + Vector2(5.5, -5.8), pt + Vector2(-5.5, 2.2), ink, 1.4)
			"lockhouse":
				# Stepped-gable cottage + canal water wave
				draw_rect(Rect2(pt + Vector2(-4.0, -2.0), Vector2(8.0, 5.0)), Color(0.68, 0.34, 0.24, 0.78))
				draw_rect(Rect2(pt + Vector2(-4.0, -2.0), Vector2(8.0, 5.0)), ink, false, 1.1)
				draw_polyline(PackedVector2Array([pt + Vector2(-4.5, -2.0), pt + Vector2(0.0, -5.8), pt + Vector2(4.5, -2.0)]), ink, 1.3)
				draw_line(pt + Vector2(-5.5, 4.8), pt + Vector2(5.5, 4.8), Color(0.18, 0.40, 0.56, 0.90), 1.4)
			"tollhouse":
				# Gatehouse + horizontal toll-beam bar
				draw_rect(Rect2(pt + Vector2(-4.2, -2.5), Vector2(8.4, 5.5)), Color(0.64, 0.34, 0.22, 0.80))
				draw_rect(Rect2(pt + Vector2(-4.2, -2.5), Vector2(8.4, 5.5)), ink, false, 1.1)
				draw_polyline(PackedVector2Array([pt + Vector2(-4.8, -2.5), pt + Vector2(0.0, -6.0), pt + Vector2(4.8, -2.5)]), ink, 1.3)
				draw_line(pt + Vector2(-6.0, 4.5), pt + Vector2(6.0, 4.5), Color(0.56, 0.16, 0.12, 0.95), 1.6)
			"signal_cairn":
				# Tapered obelisk + golden Brotherhood diamond spark
				var ob := PackedVector2Array([pt + Vector2(-3.2, 4.5), pt + Vector2(-1.6, -4.5), pt + Vector2(1.6, -4.5), pt + Vector2(3.2, 4.5)])
				draw_colored_polygon(ob, Color(0.54, 0.52, 0.46, 0.88))
				draw_polyline(ob, ink, 1.1, true)
				draw_line(pt + Vector2(-4.5, 4.5), pt + Vector2(4.5, 4.5), ink, 1.3)
				draw_circle(pt + Vector2(0.0, -5.2), 1.8, Color(0.95, 0.78, 0.24))
			"ruined_tower":
				# Notched broken watchtower keep
				var tw := PackedVector2Array([
					pt + Vector2(-3.5, 4.8), pt + Vector2(-3.5, -5.2), pt + Vector2(-1.0, -5.2),
					pt + Vector2(-1.0, -2.8), pt + Vector2(1.4, -2.8), pt + Vector2(1.4, -4.2),
					pt + Vector2(3.5, -4.2), pt + Vector2(3.5, 4.8),
				])
				draw_colored_polygon(tw, Color(0.52, 0.50, 0.46, 0.88))
				draw_polyline(tw, ink, 1.2, true)
				draw_line(pt + Vector2(-4.8, 4.8), pt + Vector2(4.8, 4.8), ink, 1.2)
			"woodcutter_camp":
				# Triangular lean-to shelter + glowing hearth ember dot
				var tent := PackedVector2Array([pt + Vector2(-5.2, 3.8), pt + Vector2(0.0, -4.8), pt + Vector2(5.2, 3.8)])
				draw_colored_polygon(tent, Color(0.56, 0.40, 0.24, 0.85))
				draw_polyline(tent, ink, 1.3, true)
				draw_line(pt + Vector2(-5.5, 3.8), pt + Vector2(5.5, 3.8), ink, 1.2)
				var flame_c := Color(0.98, 0.52, 0.14) if is_lit else Color(0.76, 0.28, 0.14)
				draw_circle(pt + Vector2(0.0, 2.2), 2.3 if is_lit else 1.7, flame_c)
			"fisherman_jetty":
				# Timber stilt-pier + blue-ink marsh water ripples
				draw_line(pt + Vector2(-5.2, -1.2), pt + Vector2(5.2, -1.2), ink, 1.8)
				draw_line(pt + Vector2(-3.6, -1.2), pt + Vector2(-3.6, 3.2), ink, 1.2)
				draw_line(pt + Vector2(0.0, -1.2), pt + Vector2(0.0, 3.2), ink, 1.2)
				draw_line(pt + Vector2(3.6, -1.2), pt + Vector2(3.6, 3.2), ink, 1.2)
				draw_line(pt + Vector2(-5.2, 4.0), pt + Vector2(5.2, 4.0), Color(0.18, 0.42, 0.58, 0.92), 1.4)
			"wayside_shrine":
				# Gabled Veldkapel niche-chapel + votive candle dot
				draw_rect(Rect2(pt + Vector2(-3.6, -1.6), Vector2(7.2, 5.6)), Color(0.68, 0.34, 0.24, 0.84))
				draw_rect(Rect2(pt + Vector2(-3.6, -1.6), Vector2(7.2, 5.6)), ink, false, 1.1)
				draw_polyline(PackedVector2Array([pt + Vector2(-4.4, -1.6), pt + Vector2(0.0, -5.6), pt + Vector2(4.4, -1.6)]), ink, 1.3)
				draw_line(pt + Vector2(0.0, -5.6), pt + Vector2(0.0, -7.6), ink, 1.1)
				draw_line(pt + Vector2(-1.4, -6.6), pt + Vector2(1.4, -6.6), ink, 1.1)
				var candle_c := Color(1.0, 0.84, 0.28) if is_lit else Color(0.86, 0.64, 0.24)
				draw_circle(pt + Vector2(0.0, 1.6), 2.1 if is_lit else 1.5, candle_c)
			"abbey_cross":
				# Stepped plinth + medieval Latin cross
				draw_line(pt + Vector2(-4.2, 4.6), pt + Vector2(4.2, 4.6), ink, 1.6)
				draw_line(pt + Vector2(-2.6, 3.0), pt + Vector2(2.6, 3.0), ink, 1.4)
				draw_line(pt + Vector2(0.0, -5.6), pt + Vector2(0.0, 3.0), ink, 1.8)
				draw_line(pt + Vector2(-3.6, -2.4), pt + Vector2(3.6, -2.4), ink, 1.6)
			"watch_beacon":
				# Stone watch-plinth + iron fire-basket + beacon flame
				draw_rect(Rect2(pt + Vector2(-3.2, 0.2), Vector2(6.4, 4.4)), Color(0.48, 0.46, 0.42, 0.88))
				draw_rect(Rect2(pt + Vector2(-3.2, 0.2), Vector2(6.4, 4.4)), ink, false, 1.1)
				draw_line(pt + Vector2(-3.8, -0.4), pt + Vector2(3.8, -0.4), ink, 1.5)
				var f_h := -6.8 if is_lit else -4.8
				var fl := PackedVector2Array([pt + Vector2(-2.8, -0.6), pt + Vector2(0.0, f_h), pt + Vector2(2.8, -0.6)])
				draw_colored_polygon(fl, Color(0.98, 0.56, 0.16) if is_lit else Color(0.80, 0.30, 0.14))
				draw_polyline(fl, ink, 1.0, true)
			"fingerpost":
				# Crisp miniature crossed crossroads signpost
				draw_line(pt + Vector2(0.0, -4.6), pt + Vector2(0.0, 4.4), ink, 1.5)
				draw_line(pt + Vector2(-4.2, -2.0), pt + Vector2(3.4, -2.0), ink, 1.4)
				draw_line(pt + Vector2(-2.8, 0.6), pt + Vector2(4.2, 0.6), ink, 1.4)
			_:
				draw_circle(pt, 3.2, ink)

	func _draw_borderland_landmarks_for_mode(font: Font, vm: int, w: float, h: float) -> void:
		var hov_lm: String = str(panel_ref.hovered_landmark_id) if panel_ref != null else ""
		var sel_lm: String = str(panel_ref.selected_landmark_id) if panel_ref != null else ""
		var focus_badge: Dictionary = {}
		for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
			var lid: String = str(lm.get("id", ""))
			var kind: String = str(lm.get("kind", ""))
			var pt := _landmark_canvas_pos(lid, vm, w, h)
			if pt.x < 0.0:
				continue
			var discovered: bool = GameState.is_landmark_discovered(lid)
			var is_focus: bool = (lid == hov_lm or lid == sel_lm)
			if not discovered:
				if kind != "fingerpost":
					_draw_dotted_mystery_mark(pt, is_focus)
					if is_focus:
						focus_badge = {"pos": pt, "label": "Uncharted Landmark"}
				continue
			var is_lit: bool = GameState.is_wayside_stop_lit(lid)
			_draw_landmark_woodcut_icon(pt, kind, is_lit, is_focus)
			if is_focus:
				focus_badge = {"pos": pt, "label": str(lm.get("name", lid))}
		if not focus_badge.is_empty():
			var bp: Vector2 = Vector2(focus_badge["pos"]) + Vector2(0.0, -18.0)
			bp.x = clampf(bp.x, 86.0, w - 86.0)
			bp.y = clampf(bp.y, 26.0, h - 26.0)
			_draw_ink_badge(font, bp, str(focus_badge["label"]), Color(0.92, 0.84, 0.64), Color(0.28, 0.18, 0.09), Color(0.16, 0.10, 0.06))

	func _draw_realm_borderland_landmarks(font: Font, w: float, h: float) -> void:
		_draw_borderland_landmarks_for_mode(font, 2, w, h)
		var charted_cnt: int = GameState.get_discovered_landmark_count()
		var total_lm: int = WorldAtlas.BORDERLAND_LANDMARKS.size()
		_draw_ink_text(font, Vector2(w - 208.0, 30.0), "Landmarks Charted: %d / %d" % [charted_cnt, total_lm], 10, Color(0.24, 0.16, 0.10))

	func _caper_canvas_pos(caper: Dictionary, vm: int, w: float, h: float) -> Vector2:
		if not WorldCaperDirectorScript.is_caper_visible_on_map(caper):
			return Vector2(-1000.0, -1000.0)
		if vm == 0:
			return Vector2(caper.get("world_mode0_pos", Vector2(-1000.0, -1000.0)))
		if vm == 2:
			var r_node := RealmChartData.get_node_by_id(str(caper.get("realm_node_id", "")))
			if r_node.is_empty():
				return Vector2(-1000.0, -1000.0)
			var norm := Vector2(r_node["pos"]) + Vector2(caper.get("realm_pin_offset", Vector2.ZERO))
			var rect := Rect2(20.0, 18.0, w - 40.0, h - 36.0)
			return rect.position + Vector2(norm.x * rect.size.x, norm.y * rect.size.y)
		return Vector2(-1000.0, -1000.0)

	func _hit_test_caper(local_pos: Vector2, vm: int, w: float, h: float) -> String:
		if vm != 0 and vm != 2:
			return ""
		var best_id := ""
		var best_d := 14.0
		for cp: Dictionary in WorldCaperDirectorScript.get_all_capers():
			var pt := _caper_canvas_pos(cp, vm, w, h)
			if pt.x < 0.0:
				continue
			var d := local_pos.distance_to(pt)
			if d < best_d:
				best_d = d
				best_id = str(cp.get("id", ""))
		return best_id

	func _draw_wax_seal_caper_pin(font: Font, pt: Vector2, caper: Dictionary, is_focus: bool) -> void:
		var cid := str(caper.get("id", ""))
		var is_main := str(caper.get("kind", "side")) == "main"
		var is_done := GameState.is_caper_complete(cid)
		var is_active := (not is_done) and GameState.get_caper_stage(cid) > 0
		var wax_col := Color(0.84, 0.62, 0.16) if is_main else Color(0.36, 0.44, 0.56)
		var rim_col := Color(0.98, 0.88, 0.46) if is_main else Color(0.76, 0.80, 0.86)
		if is_done:
			wax_col = Color(0.42, 0.48, 0.36, 0.86)
			rim_col = Color(0.72, 0.82, 0.58)
		elif is_active and not is_main:
			wax_col = Color(0.76, 0.48, 0.18)
			rim_col = Color(0.96, 0.78, 0.40)

		var seal_r := 8.5 if is_main else 7.5
		if is_focus:
			draw_circle(pt, seal_r + 4.0, Color(0.98, 0.82, 0.30, 0.36))
			draw_arc(pt, seal_r + 4.0, 0.0, TAU, 20, Color(0.72, 0.46, 0.10), 1.7)
		draw_circle(pt + Vector2(1.4, 1.6), seal_r, Color(0.14, 0.09, 0.05, 0.42))
		for li in range(8):
			var ang := float(li) * (TAU / 8.0)
			draw_circle(pt + Vector2(cos(ang), sin(ang)) * (seal_r * 0.66), seal_r * 0.42, wax_col.darkened(0.16))
		draw_circle(pt, seal_r, wax_col)
		draw_arc(pt, seal_r - 1.2, 0.0, TAU, 18, rim_col, 1.2)
		var glyph := str(caper.get("seal_code", "*")) if not is_done else "✓"
		var use_f := _ink_font(font)
		_pending_labels.append({
			"font": use_f,
			"pos": pt + Vector2(-3.5, 3.6),
			"text": glyph,
			"sz": 9,
			"col": Color(0.16, 0.09, 0.04) if is_main and not is_done else Color(0.98, 0.94, 0.84),
			"shadow": false,
		})

	func _draw_caper_pins_for_mode(font: Font, vm: int, w: float, h: float) -> void:
		var hov_cp: String = str(panel_ref.hovered_caper_id) if panel_ref != null else ""
		var sel_cp: String = str(panel_ref.selected_caper_id) if panel_ref != null else ""
		var any_drawn := false
		var focus_badge: Dictionary = {}
		for cp: Dictionary in WorldCaperDirectorScript.get_all_capers():
			var pt := _caper_canvas_pos(cp, vm, w, h)
			if pt.x < 0.0:
				continue
			any_drawn = true
			var cid := str(cp.get("id", ""))
			var is_focus := (cid == hov_cp or cid == sel_cp)
			_draw_wax_seal_caper_pin(font, pt, cp, is_focus)
			if is_focus:
				focus_badge = {"pos": pt, "label": str(cp.get("short_title", cid)), "is_main": str(cp.get("kind", "")) == "main"}
		if vm == 2 and any_drawn:
			_draw_ink_text(font, Vector2(w - 252.0, 44.0), "Wax Seals: Gold = Main Caper | Slate = Side", 10, Color(0.32, 0.20, 0.10))
		if not focus_badge.is_empty():
			var bp: Vector2 = Vector2(focus_badge["pos"]) + Vector2(0.0, -18.0)
			bp.x = clampf(bp.x, 86.0, w - 86.0)
			bp.y = clampf(bp.y, 26.0, h - 26.0)
			var is_m: bool = bool(focus_badge.get("is_main", false))
			var fill_c := Color(0.95, 0.84, 0.48) if is_m else Color(0.84, 0.86, 0.90)
			var bord_c := Color(0.46, 0.28, 0.06) if is_m else Color(0.22, 0.28, 0.36)
			_draw_ink_badge(font, bp, str(focus_badge["label"]), fill_c, bord_c, Color(0.14, 0.09, 0.05))

	func _gui_input(event: InputEvent) -> void:
		if panel_ref == null:
			return
		var vm: int = int(panel_ref.view_mode)
		if vm != 0 and vm != 2:
			return
		if event is InputEventMouseMotion:
			var hit_cp := _hit_test_caper(event.position, vm, size.x, size.y)
			var hit_lm := "" if hit_cp != "" else _hit_test_landmark(event.position, vm, size.x, size.y)
			var next_hov := ""
			if vm == 2 and hit_cp == "" and hit_lm == "":
				var hit := RealmChartDraw.hit_test_node(event.position, size.x, size.y)
				next_hov = str(hit.get("id", ""))
			if hit_cp != panel_ref.hovered_caper_id or hit_lm != panel_ref.hovered_landmark_id or next_hov != panel_ref.hovered_node_id:
				panel_ref.hovered_caper_id = hit_cp
				panel_ref.hovered_landmark_id = hit_lm
				panel_ref.hovered_node_id = next_hov
				panel_ref.refresh()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var hit_cp := _hit_test_caper(event.position, vm, size.x, size.y)
			if hit_cp != "":
				panel_ref.selected_caper_id = "" if hit_cp == panel_ref.selected_caper_id else hit_cp
				panel_ref.selected_landmark_id = ""
				panel_ref.selected_node_id = ""
				SoundManager.play_ui_click()
				panel_ref.refresh()
				return
			var hit_lm := _hit_test_landmark(event.position, vm, size.x, size.y)
			if hit_lm != "":
				panel_ref.selected_caper_id = ""
				panel_ref.selected_landmark_id = "" if hit_lm == panel_ref.selected_landmark_id else hit_lm
				panel_ref.selected_node_id = ""
				SoundManager.play_ui_click()
				panel_ref.refresh()
				return
			if vm == 2:
				var hit := RealmChartDraw.hit_test_node(event.position, size.x, size.y)
				var cid := str(hit.get("id", ""))
				panel_ref.selected_caper_id = ""
				panel_ref.selected_landmark_id = ""
				panel_ref.selected_node_id = "" if (cid == "" or cid == panel_ref.selected_node_id) else cid
				SoundManager.play_ui_click()
				panel_ref.refresh()
			elif panel_ref.selected_landmark_id != "" or panel_ref.selected_caper_id != "":
				panel_ref.selected_caper_id = ""
				panel_ref.selected_landmark_id = ""
				SoundManager.play_ui_click()
				panel_ref.refresh()

	func _player_pin_world_map() -> Vector2:
		var rid: String = str(panel_ref.current_region_id) if panel_ref != null else "bruges"
		var p: Vector2 = panel_ref.current_player_pos if panel_ref != null else Vector2.ZERO
		if panel_ref != null and bool(panel_ref.get("_has_global_pos")):
			var gpos: Vector2 = Vector2(panel_ref.get("current_global_pos"))
			var conn: Dictionary = WorldAtlas.get_connector_at_global_pos(gpos)
			if not conn.is_empty():
				var cid: String = str(conn.get("id", ""))
				if cid == "C1":
					var t1 := clampf((gpos.y - 2160.0) / 360.0, 0.0, 1.0)
					return Vector2(256.0, lerpf(200.0, 212.0, t1))
				elif cid == "C2":
					var t2 := clampf((gpos.x - 2320.0) / 1440.0, 0.0, 1.0)
					return Vector2(lerpf(304.0, 363.0, t2), lerpf(212.0, 206.0, t2))
				elif cid == "C4":
					var t4 := clampf((gpos.x - 7080.0) / 840.0, 0.0, 1.0)
					return Vector2(lerpf(578.0, 616.0, t4), 160.0)
				elif cid in ["C3", "C5", "C6", "C7", "C8", "C9"]:
					return Vector2(746.0, 212.0)
		match rid:
			"bruges":
				return Vector2(212.0 + clampf(p.x / 1600.0, 0.0, 1.0) * 98.0, 212.0 + clampf(p.y / 1040.0, 0.0, 1.0) * 86.0)
			"house":
				return Vector2(292, 276)
			"bruges_city":
				return Vector2(185.0 + clampf(p.x / 2880.0, 0.0, 1.0) * 145.0, 76.0 + clampf(p.y / 2160.0, 0.0, 1.0) * 124.0)
			"outskirts":
				return Vector2(342.0 + clampf(p.x / 2400.0, 0.0, 1.0) * 134.0, 128.0 + clampf(p.y / 1140.0, 0.0, 1.0) * 86.0)
			"sanctuary":
				return Vector2(488.0 + clampf(p.x / 1800.0, 0.0, 1.0) * 90.0, 122.0 + clampf(p.y / 1140.0, 0.0, 1.0) * 78.0)
			"wilds":
				return Vector2(616.0 + clampf(p.x / 2880.0, 0.0, 1.0) * 116.0, 68.0 + clampf(p.y / 2160.0, 0.0, 1.0) * 166.0)
			"hearth":
				return Vector2(722, 96)
			"flight":
				return Vector2(544, 72)
			"anna_ch1_sanctuary":
				return Vector2(532, 160)
			"ghent_city":
				return Vector2(616.0 + clampf(p.x / 5760.0, 0.0, 1.0) * 118.0, 246.0 + clampf(p.y / 4320.0, 0.0, 1.0) * 76.0)
			"ghent_interiors":
				return Vector2(675.0, 284.0)
			"anna_ch1_raid", "brabant_fens", "louvain", "louvain_catacombs", "old_heverlee", "old_heverlee_shrine", "meuse_crossroads":
				return Vector2(746, 212)
			_:
				return Vector2(258, 252)

	func _draw_world_map(font: Font, w: float, h: float) -> void:
		# 1. North Sea & Zwin Harbor Estuary along the west flank
		var sea_poly := PackedVector2Array([
			Vector2(14, 14), Vector2(160, 14), Vector2(154, 118), Vector2(174, 214),
			Vector2(218, 232), Vector2(218, 302), Vector2(168, 344), Vector2(14, 344)
		])
		draw_colored_polygon(sea_poly, Color(0.24, 0.42, 0.56, 0.34))
		draw_polyline(sea_poly, Color(0.16, 0.30, 0.42, 0.72), 2.0)
		_draw_ink_text(font, Vector2(42, 112), "ZWIN", 12, Color(0.16, 0.30, 0.44))
		_draw_ink_text(font, Vector2(30, 128), "ESTUARY", 11, Color(0.16, 0.30, 0.44))

		# 2. Region parchment zones & architectural footprints
		var city_box := Rect2(185, 76, 145, 124)
		var port_box := Rect2(212, 212, 98, 86)
		var out_box := Rect2(342, 128, 134, 86)
		var sanc_box := Rect2(488, 122, 90, 78)
		var wilds_box := Rect2(616, 68, 118, 174)

		for box_info in [
			[city_box, Color(0.46, 0.40, 0.34, 0.28), Color(0.26, 0.19, 0.14)],
			[port_box, Color(0.52, 0.44, 0.32, 0.26), Color(0.30, 0.22, 0.14)],
			[out_box, Color(0.40, 0.52, 0.32, 0.24), Color(0.24, 0.32, 0.18)],
			[sanc_box, Color(0.32, 0.50, 0.34, 0.28), Color(0.18, 0.34, 0.20)],
			[wilds_box, Color(0.28, 0.42, 0.30, 0.28), Color(0.16, 0.28, 0.20)],
		]:
			draw_rect(box_info[0], box_info[1])
			draw_rect(box_info[0], box_info[2], false, 2.0)

		# Reien Canals inside Bruges + Zwin Feeder Canal in Outskirts
		draw_line(Vector2(185, 142), Vector2(330, 142), Color(0.22, 0.44, 0.62, 0.85), 3.0)
		draw_line(Vector2(246, 76), Vector2(246, 200), Color(0.22, 0.44, 0.62, 0.85), 3.0)
		draw_line(Vector2(408, 118), Vector2(408, 224), Color(0.22, 0.44, 0.62, 0.85), 4.0)

		# Pine stamps across Outskirts, Sanctuary Cliffs & Whispering Pines
		var pine_stamp: Texture2D = assets.get_tex("map_stamp_pines.png") if assets != null else null
		for pt in [Vector2(370, 146), Vector2(448, 196), Vector2(548, 142), Vector2(648, 112), Vector2(692, 168), Vector2(654, 212)]:
			if pine_stamp != null:
				draw_texture_rect(pine_stamp, Rect2(pt - Vector2(12, 10), Vector2(24, 20)), false, Color(0.86, 0.82, 0.72, 0.90))

		# 3. Interconnected Walkable Roads (solid dark ink) vs Sortie Air Corridor (dashed teal)
		var links := [
			PackedVector2Array([Vector2(256, 196), Vector2(256, 216)]),
			PackedVector2Array([Vector2(326, 152), Vector2(492, 160)]),
			PackedVector2Array([Vector2(304, 214), Vector2(304, 206), Vector2(363, 206), Vector2(363, 168)]),
		]
		for ln in links:
			draw_polyline(ln, Color(0.76, 0.66, 0.46, 0.65), 6.5, true)
			draw_polyline(ln, Color(0.32, 0.20, 0.10, 0.95), 2.5, true)

		_draw_dashed_curve(PackedVector2Array([Vector2(534, 122), Vector2(576, 70), Vector2(646, 110)]), Color(0.14, 0.44, 0.38, 0.90), 2.2, 6.0, 4.0)

		# 4. Crisp Landmark Dots & Inked Calligraphy Labels
		_draw_ink_text(font, Vector2(204, 68), "WALLED CITY OF BRUGES", 12, Color(0.18, 0.12, 0.08))
		_draw_ink_text(font, Vector2(202, 104), "Citadel", 9, Color(0.28, 0.18, 0.14))
		_draw_ink_text(font, Vector2(266, 102), "St. Donatian", 9, Color(0.28, 0.18, 0.14))
		_draw_ink_text(font, Vector2(254, 148), "Grote Markt", 9, Color(0.22, 0.14, 0.10))
		_draw_ink_text(font, Vector2(276, 178), "Beguinage", 9, Color(0.24, 0.22, 0.14))

		_draw_ink_badge(font, Vector2(256, 206), "South Gate", Color(0.86, 0.78, 0.56), Color(0.32, 0.22, 0.12), Color(0.18, 0.12, 0.08))
		_draw_ink_badge(font, Vector2(334, 206), "NE Towpath", Color(0.86, 0.78, 0.56), Color(0.32, 0.22, 0.12), Color(0.18, 0.12, 0.08))
		_draw_ink_badge(font, Vector2(334, 152), "East Gate", Color(0.86, 0.78, 0.56), Color(0.32, 0.22, 0.12), Color(0.18, 0.12, 0.08))
		_draw_ink_text(font, Vector2(218, 232), "PORT OF BRUGES", 11, Color(0.18, 0.12, 0.08))
		_draw_ink_text(font, Vector2(226, 250), "Quay & Ropewalk", 9, Color(0.28, 0.20, 0.14))
		_draw_ink_text(font, Vector2(246, 286), "Willem's Cottage", 9, Color(0.28, 0.20, 0.14))

		_draw_ink_text(font, Vector2(350, 120), "BRUGES OUTSKIRTS", 11, Color(0.18, 0.12, 0.08))
		_draw_ink_text(font, Vector2(352, 182), "Tollhouse", 9, Color(0.24, 0.18, 0.12))
		_draw_ink_badge(font, Vector2(408, 155), "Zwin Bridge", Color(0.76, 0.84, 0.88), Color(0.18, 0.34, 0.44), Color(0.12, 0.22, 0.30))

		_draw_ink_text(font, Vector2(490, 114), "SANCTUARY", 11, Color(0.14, 0.26, 0.16))
		_draw_ink_text(font, Vector2(498, 174), "Outpost Ridge", 9, Color(0.16, 0.28, 0.16))
		_draw_ink_text(font, Vector2(548, 62), "Aerial Wing Route", 9, Color(0.14, 0.40, 0.36))

		_draw_ink_text(font, Vector2(616, 60), "WHISPERING PINES", 11, Color(0.16, 0.22, 0.14))
		_draw_ink_text(font, Vector2(624, 156), "Obsidian Hollow", 9, Color(0.24, 0.16, 0.24))
		_draw_ink_text(font, Vector2(674, 92), "Watchtower", 9, Color(0.14, 0.34, 0.18))
		_draw_ink_text(font, Vector2(674, 104), "Hearth", 9, Color(0.14, 0.34, 0.18))

		# 4b. Discovered coastal borderland landmarks & caper wax-seal pins
		_draw_borderland_landmarks_for_mode(font, 0, w, h)
		_draw_caper_pins_for_mode(font, 0, w, h)

		# 5. Live Pulsing Player Pin
		var pin := _player_pin_world_map()
		var pulse := 0.5 + 0.5 * sin(float(assets.time_elapsed) * 5.0 if assets != null else 0.0)
		draw_circle(pin, 11.0 + pulse * 4.0, Color(0.96, 0.32, 0.22, 0.28))
		draw_arc(pin, 11.0 + pulse * 4.0, 0.0, TAU, 20, Color(0.82, 0.18, 0.14, 0.85), 1.8)
		draw_circle(pin, 5.2, Color(0.20, 0.08, 0.06))
		draw_circle(pin, 3.6, Color(0.98, 0.78, 0.24))
		_draw_ink_badge(font, pin + Vector2(0, -16), "YOU", Color(0.76, 0.18, 0.14), Color(0.26, 0.08, 0.06), Color(0.98, 0.94, 0.84))

		# 6. Bottom-Right Cartographer Legend
		_draw_ink_text(font, Vector2(w - 230, h - 34), "Solid Ink: Connected Roads & Gates", 10, Color(0.26, 0.18, 0.12))
		_draw_ink_text(font, Vector2(w - 230, h - 20), "Dashed Teal: Virelai Wing Sorties", 10, Color(0.14, 0.40, 0.36))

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

		for wash in [
			[Vector2(1635, 240), 42.0, Color(0.34, 0.52, 0.62, 0.16), Color(0.26, 0.44, 0.56, 0.48)],
			[Vector2(2040, 1845), 40.0, Color(0.34, 0.52, 0.62, 0.16), Color(0.26, 0.44, 0.56, 0.48)],
			[Vector2(2565, 1790), 40.0, Color(0.34, 0.52, 0.62, 0.16), Color(0.26, 0.44, 0.56, 0.48)],
			[Vector2(265, 300), 36.0, Color(0.28, 0.22, 0.28, 0.15), Color(0.32, 0.22, 0.20, 0.50)],
			[Vector2(2620, 255), 36.0, Color(0.34, 0.52, 0.30, 0.16), Color(0.22, 0.44, 0.24, 0.52)]
		]:
			var wp_c: Vector2 = to_m.call(wash[0])
			var rad := float(wash[1])
			draw_circle(wp_c, rad, wash[2])
			draw_arc(wp_c, rad, 0.0, TAU, 24, wash[3], 1.2)
			draw_arc(wp_c, rad * 0.72, 0.0, TAU, 20, Color(wash[3].r, wash[3].g, wash[3].b, wash[3].a * 0.65), 1.0)

		var pine_stamp: Texture2D = assets.get_tex("map_stamp_pines.png") if assets != null else null
		for tree_cluster in [
			Vector2(620, 1680), Vector2(460, 1120), Vector2(960, 1520), Vector2(940, 560),
			Vector2(1420, 560), Vector2(1420, 1120), Vector2(1880, 740), Vector2(2460, 960),
			Vector2(2480, 1340), Vector2(1420, 1850)
		]:
			var tp: Vector2 = to_m.call(tree_cluster)
			if pine_stamp != null:
				draw_texture_rect(pine_stamp, Rect2(tp - Vector2(14, 11), Vector2(28, 22)), false, Color(0.86, 0.82, 0.72, 0.88))

		for river in [
			[
				Vector2(545, 0), Vector2(525, 110), Vector2(532, 310), Vector2(490, 500),
				Vector2(510, 825), Vector2(492, 995), Vector2(545, 1345),
				Vector2(515, 1560), Vector2(475, 1790), Vector2(510, 2160)
			],
			[
				Vector2(1870, 0), Vector2(1855, 135), Vector2(1832, 345), Vector2(1885, 512),
				Vector2(2155, 532), Vector2(2385, 502), Vector2(2620, 558), Vector2(2880, 530)
			]
		]:
			var rpts := PackedVector2Array()
			for wp2 in river:
				rpts.append(to_m.call(wp2))
			draw_polyline(rpts, Color(0.14, 0.28, 0.40, 0.90), 6.0, true)
			draw_polyline(rpts, Color(0.38, 0.58, 0.70, 0.92), 3.0, true)
			_draw_dashed_curve(rpts, Color(0.76, 0.88, 0.94, 0.72), 1.2, 4.0, 8.0)

		var routes := [
			[Vector2(270, 1890), Vector2(215, 1650), Vector2(305, 1410), "path"],
			[Vector2(305, 1410), Vector2(560, 1345), Vector2(845, 1285), "briar"],
			[Vector2(845, 1285), Vector2(810, 1560), Vector2(765, 1815), "path"],
			[Vector2(845, 1285), Vector2(745, 1070), Vector2(675, 845), "path"],
			[Vector2(675, 845), Vector2(500, 825), Vector2(335, 805), "winch"],
			[Vector2(335, 805), Vector2(290, 560), Vector2(265, 300), "path"],
			[Vector2(265, 300), Vector2(530, 312), Vector2(760, 275), "ridge"],
			[Vector2(760, 275), Vector2(935, 255), Vector2(1110, 305), "path"],
			[Vector2(1110, 305), Vector2(1380, 295), Vector2(1635, 240), "cold"],
			[Vector2(1110, 305), Vector2(1145, 580), Vector2(1185, 845), "path"],
			[Vector2(1185, 845), Vector2(1465, 825), Vector2(1720, 860), "briar"],
			[Vector2(1185, 845), Vector2(1145, 1110), Vector2(1195, 1365), "path"],
			[Vector2(1195, 1365), Vector2(1430, 1445), Vector2(1685, 1390), "path"],
			[Vector2(1720, 860), Vector2(1755, 1135), Vector2(1685, 1390), "path"],
			[Vector2(1685, 1390), Vector2(1875, 1630), Vector2(2040, 1845), "cold"],
			[Vector2(1685, 1390), Vector2(1895, 1320), Vector2(2110, 1315), "path"],
			[Vector2(2110, 1315), Vector2(2360, 1580), Vector2(2565, 1790), "cold"],
			[Vector2(2110, 1315), Vector2(2200, 1005), Vector2(2155, 700), "path"],
			[Vector2(2155, 700), Vector2(2150, 505), Vector2(2165, 315), "winch"],
			[Vector2(2165, 315), Vector2(2415, 235), Vector2(2620, 255), "path"]
		]
		for rt in routes:
			var a: Vector2 = to_m.call(rt[0])
			var c: Vector2 = to_m.call(rt[1])
			var b: Vector2 = to_m.call(rt[2])
			var kind: String = rt[3]
			var pts := PackedVector2Array()
			for si in range(13):
				var t := float(si) / 12.0
				var omt := 1.0 - t
				pts.append((omt * omt) * a + (2.0 * omt * t) * c + (t * t) * b)
			draw_polyline(pts, Color(0.56, 0.45, 0.30, 0.30), 6.0, true)
			if kind == "cold":
				_draw_dashed_curve(pts, Color(0.22, 0.44, 0.58), 2.5, 6.0, 4.0)
			elif kind == "briar":
				_draw_dashed_curve(pts, Color(0.58, 0.20, 0.14), 2.5, 5.0, 3.0)
			elif kind == "winch":
				draw_polyline(pts, Color(0.14, 0.44, 0.36), 2.8, true)
			else:
				_draw_dashed_curve(pts, Color(0.28, 0.20, 0.12), 2.5, 8.0, 3.0)

			var mid: Vector2 = to_m.call(rt[1])
			if kind == "briar":
				_draw_ink_badge(font, mid, "Cut", Color(0.62, 0.22, 0.14), Color(0.28, 0.10, 0.06), Color(0.98, 0.94, 0.80))
			elif kind == "winch":
				var badge_pos := mid + (Vector2(-26, -2) if rt[0].x > 2000.0 else Vector2(0, 0))
				_draw_ink_badge(font, badge_pos, "Rope", Color(0.16, 0.45, 0.38), Color(0.08, 0.24, 0.20), Color(0.96, 0.96, 0.86))

		var ridge_line := PackedVector2Array()
		for rp: Vector2 in [
			Vector2(540, 495), Vector2(770, 500), Vector2(1015, 480),
			Vector2(1018, 860), Vector2(1022, 1290), Vector2(1008, 1740), Vector2(1012, 2145)
		]:
			ridge_line.append(to_m.call(rp))
		draw_polyline(ridge_line, Color(0.30, 0.22, 0.16, 0.85), 2.5, true)
		for ri in range(ridge_line.size() - 1):
			var p0 := ridge_line[ri]
			var p1 := ridge_line[ri + 1]
			var slen := p0.distance_to(p1)
			var steps := maxi(2, int(slen / 16.0))
			for s in range(1, steps):
				var t := float(s) / float(steps)
				var q := p0.lerp(p1, t)
				draw_polyline(PackedVector2Array([q + Vector2(-4, 2), q + Vector2(0, -5), q + Vector2(4, 2)]), Color(0.28, 0.20, 0.14), 1.4)
				draw_line(q + Vector2(0, -4), q + Vector2(3, 2), Color(0.32, 0.24, 0.18, 0.65), 1.0)

		var nodes := [
			[Vector2(270, 1890), "crash", "Crash Ravine", Color(0.32, 0.24, 0.16), "", Vector2(-32, 16)],
			[Vector2(305, 1410), "hemlock", "Hemlock Clue", Color(0.32, 0.24, 0.16), "", Vector2(-36, 17)],
			[Vector2(845, 1285), "cart", "Shattered Cart", Color(0.45, 0.22, 0.16), "map_stamp_wreck.png", Vector2(-32, 20)],
			[Vector2(765, 1815), "fire0", "Fire 0", Color(0.76, 0.34, 0.12), "map_stamp_fire.png", Vector2(-14, 16)],
			[Vector2(265, 300), "hollow", "Obsidian Hollow", Color(0.22, 0.18, 0.28), "map_stamp_hollow.png", Vector2(-40, 19)],
			[Vector2(1110, 305), "cairn1", "Cairn I", Color(0.32, 0.28, 0.24), "", Vector2(-18, -12)],
			[Vector2(1635, 240), "frost_dead", "Frost Cliff\nDEAD END", Color(0.20, 0.42, 0.58), "map_stamp_crag.png", Vector2(-26, 17)],
			[Vector2(1185, 845), "fire1", "Split-Oak\nFire Alpha", Color(0.78, 0.34, 0.12), "map_stamp_fire.png", Vector2(-62, 6)],
			[Vector2(1720, 860), "boulder", "Two-Horn\nBoulder", Color(0.32, 0.28, 0.24), "", Vector2(8, 13)],
			[Vector2(1195, 1365), "patrol1", "Hunter\nBend", Color(0.68, 0.18, 0.18), "", Vector2(-22, 15)],
			[Vector2(1685, 1390), "cart_fork", "Old Cart\nFork", Color(0.55, 0.24, 0.18), "", Vector2(-42, 15)],
			[Vector2(2040, 1845), "cold_south", "Mist Brook\nDEAD END", Color(0.20, 0.42, 0.58), "map_stamp_crag.png", Vector2(-26, 16)],
			[Vector2(2110, 1315), "fire2", "Cairn II\nFire Beta", Color(0.78, 0.34, 0.12), "map_stamp_fire.png", Vector2(12, -4)],
			[Vector2(2565, 1790), "cold_east", "Briar Crag\nDEAD END", Color(0.20, 0.42, 0.58), "map_stamp_crag.png", Vector2(-26, 16)],
			[Vector2(2155, 700), "creek_winch", "Creek Winch", Color(0.16, 0.46, 0.38), "map_stamp_winch.png", Vector2(12, 4)],
			[Vector2(2165, 315), "causeway", "Ridge Watch", Color(0.68, 0.18, 0.18), "", Vector2(-34, -13)],
			[Vector2(2620, 255), "watchtower", "OUTPOST\nHEARTH", Color(0.16, 0.46, 0.26), "map_stamp_outpost.png", Vector2(-26, 19)]
		]
		for nd in nodes:
			var pt: Vector2 = to_m.call(nd[0])
			var nid: String = nd[1]
			var lbl: String = nd[2]
			var col: Color = nd[3]
			var stamp_name: String = nd[4]
			var loff: Vector2 = nd[5]
			if GameState.discovered_wilds_landmarks.has(nid):
				draw_circle(pt, 12.0, Color(0.92, 0.72, 0.24, 0.42))
				draw_arc(pt, 12.0, 0.0, TAU, 18, Color(0.56, 0.32, 0.08), 1.6)
			var stex: Texture2D = assets.get_tex(stamp_name) if (assets != null and stamp_name != "") else null
			if stex != null:
				var ssz := Vector2(stex.get_width(), stex.get_height())
				draw_texture_rect(stex, Rect2(pt - ssz * 0.5, ssz), false)
			else:
				draw_circle(pt, 5.2, Color(0.20, 0.14, 0.09))
				draw_circle(pt, 3.6, col)
			var llines := lbl.split("\n")
			for li in range(llines.size()):
				_draw_ink_text(font, pt + loff + Vector2(0, li * 10.5), llines[li], 10, Color(0.15, 0.10, 0.06))
