class_name WorldRealmChartDraw
extends RefCounted

const RealmData := preload("res://scripts/data/WorldRealmChartData.gd")
const WorldAtlas := preload("res://scripts/world3d/WorldAtlas3D.gd")
const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")
const LouvainCatacombsMap = null
const GhentInteriorsMap = null

## Zelda-style Unified Open-World Topographic Map, Fast-Travel Charter &
## Multi-Floor Dungeon Map Renderer for [M] (`ForestMapPanel.gd`).

const WORLD_MAP_BOUNDS := Rect2(0.0, 0.0, 2400.0, 1600.0)

const REGION_TO_REALM_NODE := {
	"port_of_bruges": "bruges_port",
	"bruges": "bruges_port",
	"house": "bruges_port",
	"bruges_city": "bruges_city",
	"outskirts": "bruges_sanctuary",
	"sanctuary": "bruges_sanctuary",
	"sanctuary_cliffs": "bruges_sanctuary",
	"anna_ch1_sanctuary": "bruges_sanctuary",
	"wilds": "whispering_pines",
	"hearth": "whispering_pines",
	"flight": "whispering_pines",
	"ghent_city": "ghent_city",
	"ghent_interiors": "ghent_city",
	"brabant_fens": "brabant_fens",
	"anna_ch1_raid": "brabant_fens",
	"louvain": "louvain",
	"louvain_city": "louvain",
	"louvain_catacombs": "louvain",
	"heverlee_valley": "old_heverlee",
	"old_heverlee": "old_heverlee",
	"old_heverlee_woods": "old_heverlee",
	"old_heverlee_shrine": "old_heverlee",
	"meuse_crossroads": "hesbaye_uplands",
	"hesbaye_uplands": "hesbaye_uplands",
	"namur_citadel": "namur_citadel",
}

const REALM_NODE_TO_ATLAS_REGION := {
	"bruges_port": "port_of_bruges",
	"bruges_city": "bruges_city",
	"bruges_sanctuary": "sanctuary_cliffs",
	"whispering_pines": "old_heverlee_woods",
	"ghent_city": "ghent_city",
	"brabant_fens": "brabant_fens",
	"louvain": "louvain_city",
	"old_heverlee": "heverlee_valley",
	"hesbaye_uplands": "meuse_crossroads",
	"namur_citadel": "namur_citadel",
}

const EASTERN_FRONTIER_POS := {
	"namur_citadel": Vector2(2080.0, 1260.0),
	"ardennes_ridge": Vector2(2220.0, 1380.0),
	"blood_citadel": Vector2(2280.0, 1020.0),
}

const ROAD_CHAINS := [
	["bruges_port", "bruges_city"],
	["bruges_city", "bruges_sanctuary"],
	["bruges_city", "ghent_city"],
	["ghent_city", "brabant_fens"],
	["ghent_city", "louvain"],
	["brabant_fens", "old_heverlee"],
	["old_heverlee", "louvain"],
	["old_heverlee", "whispering_pines"],
	["whispering_pines", "hesbaye_uplands"],
	["hesbaye_uplands", "namur_citadel"],
	["namur_citadel", "ardennes_ridge"],
	["ardennes_ridge", "blood_citadel"],
]

const GLOBAL_RIVERS := [
	{
		"name": "Zwin Estuary",
		"width": 3.2,
		"label_pos": Vector2(360.0, 210.0),
		"pts": [Vector2(180.0, 390.0), Vector2(310.0, 320.0), Vector2(440.0, 210.0), Vector2(560.0, 90.0)],
	},
	{
		"name": "Bruges–Ghent Canal",
		"width": 2.4,
		"label_pos": Vector2(580.0, 540.0),
		"pts": [Vector2(280.0, 410.0), Vector2(460.0, 550.0), Vector2(690.0, 590.0), Vector2(920.0, 610.0)],
	},
	{
		"name": "Scheldt & Leie",
		"width": 3.2,
		"label_pos": Vector2(960.0, 480.0),
		"pts": [Vector2(640.0, 920.0), Vector2(820.0, 720.0), Vector2(940.0, 560.0), Vector2(1090.0, 340.0)],
	},
	{
		"name": "Dijle River",
		"width": 2.8,
		"label_pos": Vector2(1260.0, 770.0),
		"pts": [Vector2(1080.0, 1020.0), Vector2(1140.0, 910.0), Vector2(1340.0, 820.0), Vector2(1480.0, 640.0), Vector2(1540.0, 460.0)],
	},
	{
		"name": "Meuse River",
		"width": 3.6,
		"label_pos": Vector2(1920.0, 1180.0),
		"pts": [Vector2(1740.0, 1340.0), Vector2(1860.0, 1120.0), Vector2(2080.0, 1240.0), Vector2(2220.0, 1020.0), Vector2(2320.0, 760.0)],
	},
]


static func _chart_rect(w: float, h: float) -> Rect2:
	return Rect2(14.0, 14.0, maxf(120.0, w - 28.0), maxf(120.0, h - 28.0))


static func _to_canvas(norm: Vector2, rect: Rect2) -> Vector2:
	return rect.position + Vector2(norm.x * rect.size.x, norm.y * rect.size.y)


static func get_base_fit_scale(view_rect: Rect2) -> float:
	var sx := view_rect.size.x / WORLD_MAP_BOUNDS.size.x
	var sy := view_rect.size.y / WORLD_MAP_BOUNDS.size.y
	return minf(sx, sy)


static func world_to_screen(gpos: Vector2, view_rect: Rect2, cam_center: Vector2, zoom: float) -> Vector2:
	var sc := get_base_fit_scale(view_rect) * maxf(0.25, zoom)
	return view_rect.get_center() + (gpos - cam_center) * sc


static func screen_to_world(spos: Vector2, view_rect: Rect2, cam_center: Vector2, zoom: float) -> Vector2:
	var sc := get_base_fit_scale(view_rect) * maxf(0.25, zoom)
	return cam_center + (spos - view_rect.get_center()) / sc


static func get_realm_node_global_pos(node_id: String) -> Vector2:
	if REALM_NODE_TO_ATLAS_REGION.has(node_id):
		var rid := str(REALM_NODE_TO_ATLAS_REGION[node_id])
		if WorldAtlas.REGIONS.has(rid):
			return WorldAtlas.get_region_center_global(rid)
	if EASTERN_FRONTIER_POS.has(node_id):
		return Vector2(EASTERN_FRONTIER_POS[node_id])
	for rid: String in WorldAtlas.OVERWORLD_REGION_ORDER:
		if str(REGION_TO_REALM_NODE.get(rid, "")) == node_id:
			return WorldAtlas.get_region_center_global(rid)
	return WorldAtlas.get_region_center_global(WorldAtlas.ACTIVE_REGION_ID)


static func get_caper_global_pos(caper: Dictionary) -> Vector2:
	var rid := str(caper.get("region_id", ""))
	if rid == "brabant_fens":
		return WorldAtlas.local_to_global("brabant_fens", Vector2(74.0, -84.0))
	if rid == "heverlee_valley":
		return WorldAtlas.local_to_global("heverlee_valley", Vector2(28.5, 62.0))
	if rid == "meuse_crossroads":
		return WorldAtlas.local_to_global("meuse_crossroads", Vector2(36.0, -28.0))
	if rid == "bruges_city":
		return WorldAtlas.local_to_global("bruges_city", Vector2(24.0, 18.0))
	return get_realm_node_global_pos(str(caper.get("realm_node_id", "brabant_fens")))


static func hit_test_node(local_pos: Vector2, w: float, h: float, cam_center: Vector2 = Vector2.INF, zoom: float = 1.0) -> Dictionary:
	var rect := _chart_rect(w, h)
	var use_cam := WORLD_MAP_BOUNDS.get_center() if not cam_center.is_finite() else cam_center
	var best: Dictionary = {}
	var best_d := 24.0
	for n: Dictionary in RealmData.REALM_NODES:
		var gpos := get_realm_node_global_pos(str(n["id"]))
		var pt := world_to_screen(gpos, rect, use_cam, zoom)
		var d := local_pos.distance_to(pt)
		if d < best_d:
			best_d = d
			best = n
	return best


static func hit_test_landmark_world(local_pos: Vector2, w: float, h: float, cam_center: Vector2, zoom: float) -> String:
	var rect := _chart_rect(w, h)
	var best_id := ""
	var best_d := 16.0
	for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
		var lid := str(lm.get("id", ""))
		var kind := str(lm.get("kind", lm.get("icon", "landmark")))
		if not GameState.is_landmark_discovered(lid) and kind == "fingerpost":
			continue
		var lm_pos := Vector2(lm.get("pos", lm.get("global", Vector2.ZERO)))
		var pt := world_to_screen(lm_pos, rect, cam_center, zoom)
		var d := local_pos.distance_to(pt)
		if d < best_d:
			best_d = d
			best_id = lid
	return best_id


static func hit_test_caper_world(local_pos: Vector2, w: float, h: float, cam_center: Vector2, zoom: float) -> String:
	var rect := _chart_rect(w, h)
	var best_id := ""
	var best_d := 16.0
	for cp: Dictionary in WorldCaperDirectorScript.get_all_capers():
		if not WorldCaperDirectorScript.is_caper_visible_on_map(cp):
			continue
		var pt := world_to_screen(get_caper_global_pos(cp), rect, cam_center, zoom)
		var d := local_pos.distance_to(pt)
		if d < best_d:
			best_d = d
			best_id = str(cp.get("id", ""))
	return best_id


static func hit_test_custom_pin_world(local_pos: Vector2, w: float, h: float, cam_center: Vector2, zoom: float) -> int:
	var rect := _chart_rect(w, h)
	var best_id := -1
	var best_d := 16.0
	for p: Dictionary in GameState.map_custom_pins:
		var pt := world_to_screen(Vector2(p.get("global_pos", Vector2.ZERO)), rect, cam_center, zoom)
		var d := local_pos.distance_to(pt)
		if d < best_d:
			best_d = d
			best_id = int(p.get("id", -1))
	return best_id


static func draw_realm_chart(canvas, font: Font, w: float, h: float, active_region_id: String, hovered_node_id: String, selected_node_id: String) -> void:
	draw_zelda_world_map(canvas, font, w, h, {
		"active_region_id": active_region_id,
		"hovered_node_id": hovered_node_id,
		"selected_node_id": selected_node_id,
		"cam_center": WORLD_MAP_BOUNDS.get_center(),
		"zoom": 1.0,
		"player_global_pos": get_realm_node_global_pos(RealmData.node_id_for_region(active_region_id)),
		"player_facing": Vector2.DOWN,
		"camera_yaw": 0.0,
	})


static func draw_zelda_world_map(canvas, font: Font, w: float, h: float, state: Dictionary) -> void:
	var rect := _chart_rect(w, h)
	var cam_center: Vector2 = Vector2(state.get("cam_center", WORLD_MAP_BOUNDS.get_center()))
	var zoom: float = float(state.get("zoom", 1.0))
	var sc := get_base_fit_scale(rect) * zoom
	var assets = canvas.assets
	var t_now := float(assets.time_elapsed) if assets != null else 0.0

	# 1. Faint Cartographic Latitude / Longitude Survey Grid
	var grid_col := Color(0.32, 0.24, 0.14, 0.12)
	var step_w := 240.0
	var gx := floorf(WORLD_MAP_BOUNDS.position.x / step_w) * step_w
	while gx <= WORLD_MAP_BOUNDS.end.x:
		var sx := world_to_screen(Vector2(gx, 0.0), rect, cam_center, zoom).x
		if sx >= rect.position.x and sx <= rect.end.x:
			canvas.draw_line(Vector2(sx, rect.position.y), Vector2(sx, rect.end.y), grid_col, 1.0)
		gx += step_w
	var gy := floorf(WORLD_MAP_BOUNDS.position.y / step_w) * step_w
	while gy <= WORLD_MAP_BOUNDS.end.y:
		var sy := world_to_screen(Vector2(0.0, gy), rect, cam_center, zoom).y
		if sy >= rect.position.y and sy <= rect.end.y:
			canvas.draw_line(Vector2(rect.position.x, sy), Vector2(rect.end.x, sy), grid_col, 1.0)
		gy += step_w

	# 2. North Sea & Zwin Coastal Wash
	var sea_world := [
		Vector2(0.0, 0.0), Vector2(680.0, 0.0), Vector2(610.0, 120.0),
		Vector2(420.0, 210.0), Vector2(280.0, 320.0), Vector2(160.0, 460.0),
		Vector2(110.0, 680.0), Vector2(0.0, 780.0),
	]
	var sea_pts := PackedVector2Array()
	for sp: Vector2 in sea_world:
		sea_pts.append(world_to_screen(sp, rect, cam_center, zoom))
	canvas.draw_colored_polygon(sea_pts, Color(0.20, 0.39, 0.54, 0.34))
	canvas.draw_polyline(sea_pts, Color(0.14, 0.29, 0.42, 0.72), 2.0, true)
	canvas._draw_ink_text(font, world_to_screen(Vector2(56.0, 140.0), rect, cam_center, zoom), "NORTH SEA", 12, Color(0.14, 0.30, 0.46))

	# 3. BOTW-style Topographic Elevation Contours
	var ridges := [
		{"c": Vector2(360.0, 1180.0), "rx": 180.0, "ry": 110.0, "rings": 3},
		{"c": Vector2(1140.0, 910.0), "rx": 240.0, "ry": 180.0, "rings": 3},
		{"c": Vector2(1540.0, 960.0), "rx": 210.0, "ry": 140.0, "rings": 3},
		{"c": Vector2(1860.0, 1080.0), "rx": 220.0, "ry": 150.0, "rings": 4},
		{"c": Vector2(2160.0, 1280.0), "rx": 240.0, "ry": 170.0, "rings": 4},
	]
	for rg: Dictionary in ridges:
		var c2 := world_to_screen(Vector2(rg["c"]), rect, cam_center, zoom)
		var rings := int(rg["rings"])
		for k in range(rings):
			var f := 1.0 - float(k) / float(rings + 1)
			var pts := PackedVector2Array()
			var rx := float(rg["rx"]) * sc * f
			var ry := float(rg["ry"]) * sc * f
			for ai in range(25):
				var ang := float(ai) / 24.0 * TAU
				var wob := 1.0 + 0.08 * sin(ang * 3.0 + float(k))
				pts.append(c2 + Vector2(cos(ang) * rx * wob, sin(ang) * ry * wob))
			canvas.draw_polyline(pts, Color(0.36, 0.27, 0.16, 0.22 + float(k) * 0.06), 1.15)

	# 4. Continuous River & Canal Network
	for rv: Dictionary in GLOBAL_RIVERS:
		var rpts := PackedVector2Array()
		for rp: Vector2 in rv["pts"]:
			rpts.append(world_to_screen(rp, rect, cam_center, zoom))
		var rw := maxf(1.8, float(rv["width"]) * clampf(zoom, 0.75, 1.8))
		canvas.draw_polyline(rpts, Color(0.15, 0.34, 0.48, 0.78), rw + 1.4, true)
		canvas.draw_polyline(rpts, Color(0.32, 0.56, 0.70, 0.72), rw * 0.72, true)
		if zoom >= 0.80:
			canvas._draw_ink_text(font, world_to_screen(Vector2(rv["label_pos"]), rect, cam_center, zoom), str(rv["name"]), 9, Color(0.14, 0.34, 0.50, 0.85))

	# 5. Overland Roads & Virelai / Kestrel Aerial Corridors
	for pair in ROAD_CHAINS:
		var n_a := RealmData.get_node_by_id(str(pair[0]))
		var n_b := RealmData.get_node_by_id(str(pair[1]))
		if n_a.is_empty() or n_b.is_empty():
			continue
		var pa := world_to_screen(get_realm_node_global_pos(str(pair[0])), rect, cam_center, zoom)
		var pb := world_to_screen(get_realm_node_global_pos(str(pair[1])), rect, cam_center, zoom)
		var st := RealmData.get_route_status({"from": pair[0], "to": pair[1]})
		var line := PackedVector2Array([pa, pb])
		if st == "charted":
			canvas.draw_polyline(line, Color(0.84, 0.74, 0.52, 0.85), 5.2, true)
			canvas.draw_polyline(line, Color(0.30, 0.19, 0.10, 0.92), 2.1, true)
		elif st == "rumored":
			canvas._draw_dashed_curve(line, Color(0.36, 0.25, 0.14, 0.58), 1.9, 6.0, 5.0)
		else:
			canvas._draw_dashed_curve(line, Color(0.42, 0.34, 0.24, 0.26), 1.2, 4.0, 6.0)

	# 6. All 10 Overworld Regions at Canonical WorldAtlasData Footprints
	var active_rid: String = str(state.get("active_region_id", "bruges"))
	var hov_nid: String = str(state.get("hovered_node_id", ""))
	var sel_nid: String = str(state.get("selected_node_id", ""))
	var pine_stamp: Texture2D = assets.get_tex("map_stamp_pines.png") if assets != null else null

	for rid: String in WorldAtlas.OVERWORLD_REGION_ORDER:
		var r_global := WorldAtlas.get_region_rect(rid)
		var p0 := world_to_screen(r_global.position, rect, cam_center, zoom)
		var p1 := world_to_screen(r_global.end, rect, cam_center, zoom)
		var srect := Rect2(p0, p1 - p0)
		var nid := str(REGION_TO_REALM_NODE.get(rid, "bruges_port"))
		var node := RealmData.get_node_by_id(nid)
		var known := node.is_empty() or RealmData.is_node_discovered(node)
		var playable := WorldAtlas.is_playable(rid)
		var fill := _region_biome_tint(rid, known or playable)
		var edge := Color(0.76, 0.56, 0.18, 0.94) if playable else (Color(0.24, 0.17, 0.10, 0.86) if known else Color(0.42, 0.34, 0.24, 0.40))

		if rid in ["louvain", "louvain_city"]:
			var lc := srect.get_center()
			var lrad := minf(srect.size.x, srect.size.y) * 0.46
			var oct := PackedVector2Array()
			for oi in range(9):
				var ang := float(oi) * (TAU / 8.0) + (PI / 8.0)
				oct.append(lc + Vector2(cos(ang), sin(ang)) * lrad)
			canvas.draw_colored_polygon(oct, fill)
			canvas.draw_polyline(oct, edge, 1.8)
		else:
			canvas.draw_rect(srect, fill)
			canvas.draw_rect(srect, edge, false, 1.6)

		# Detail features when zoomed in or large cities
		if rid in ["bruges_city", "ghent_city"] and srect.size.x >= 44.0:
			var cx := srect.get_center().x
			var cy := srect.get_center().y
			canvas.draw_line(Vector2(srect.position.x + 4, cy), Vector2(srect.end.x - 4, cy), Color(0.22, 0.45, 0.62, 0.72), 2.0)
			canvas.draw_line(Vector2(cx, srect.position.y + 4), Vector2(cx, srect.end.y - 4), Color(0.22, 0.45, 0.62, 0.72), 2.0)
		if rid in ["wilds", "old_heverlee"] and pine_stamp != null and known and srect.size.x >= 30.0:
			canvas.draw_texture_rect(pine_stamp, Rect2(srect.get_center() - Vector2(11, 9), Vector2(22, 18)), false, Color(0.86, 0.82, 0.72, 0.85))
		if not known:
			canvas.draw_circle(srect.get_center(), minf(srect.size.x, srect.size.y) * 0.42, Color(0.68, 0.60, 0.46, 0.42))

	# 7. Province Seals & Zelda Fast-Travel Medallions
	var active_nid := RealmData.node_id_for_region(active_rid)
	var anna_nid := RealmData.get_anna_anchor_node_id()
	var pulse := 0.5 + 0.5 * sin(t_now * 4.5)
	for n: Dictionary in RealmData.REALM_NODES:
		var nid := str(n["id"])
		var pt := world_to_screen(get_realm_node_global_pos(nid), rect, cam_center, zoom)
		var known := RealmData.is_node_discovered(n)
		var is_sel := (nid == sel_nid or nid == hov_nid)
		var kind := str(n["kind"])
		var r_sz := 8.5 if known else 6.0

		if is_sel:
			canvas.draw_arc(pt, r_sz + 6.0, 0.0, TAU, 24, Color(0.98, 0.82, 0.30, 0.96), 2.4)

		var atlas_rid := str(REALM_NODE_TO_ATLAS_REGION.get(nid, ""))
		var is_playable_node := (not atlas_rid.is_empty()) and WorldAtlas.is_playable(atlas_rid)
		if is_playable_node and GameState.free_travel_unlocked:
			# Zelda-style diamond Travel Gate Medallion halo for playable 3D regions
			var dia := PackedVector2Array([pt + Vector2(0, -11), pt + Vector2(11, 0), pt + Vector2(0, 11), pt + Vector2(-11, 0)])
			canvas.draw_colored_polygon(dia, Color(0.14, 0.58, 0.64, 0.35))
			canvas.draw_polyline(dia, Color(0.18, 0.78, 0.84, 0.92), 1.6, true)

		var fill := Color(0.66, 0.56, 0.38, 0.52) if not known else _node_fill_color(kind)
		var rim := Color(0.36, 0.28, 0.20, 0.55) if not known else Color(0.16, 0.10, 0.06, 0.96)
		canvas.draw_circle(pt + Vector2(1.5, 1.5), r_sz, Color(0.12, 0.08, 0.05, 0.35))
		canvas.draw_circle(pt, r_sz, fill)
		canvas.draw_arc(pt, r_sz, 0.0, TAU, 20, rim, 1.8)

		var lbl := str(n["name"]) if known else "Uncharted"
		var l_col := Color(0.16, 0.10, 0.06) if known else Color(0.38, 0.30, 0.22, 0.72)
		if kind == "citadel" and known:
			l_col = Color(0.56, 0.10, 0.10)
		var show_anna := GameState.book2_started and nid == anna_nid and nid != active_nid and GameState.active_perspective != "anna"
		var loff := Vector2(-34.0, 18.0)
		if nid == "bruges_city":
			loff = Vector2(-46.0, -16.0)
		elif nid == "bruges_sanctuary":
			loff = Vector2(-36.0, 20.0) if show_anna else Vector2(-28.0, -16.0)
		elif nid == "louvain":
			loff = Vector2(-20.0, -16.0)
		canvas._draw_ink_text(font, pt + loff, lbl, 9 if not known else 10, l_col)

		if show_anna:
			canvas._draw_ink_badge(font, pt + Vector2(0, -20), "ANNA", Color(0.18, 0.42, 0.34), Color(0.10, 0.24, 0.18), Color(0.92, 0.98, 0.92))

	# 8. Landmarks, Capers & Custom User Zelda Stamps
	_draw_world_landmarks(canvas, font, rect, cam_center, zoom, state)
	_draw_world_capers(canvas, font, rect, cam_center, zoom, state)
	_draw_custom_pins(canvas, font, rect, cam_center, zoom, state, t_now)

	# 9. Live Zelda Player Chevron + Vision Cone
	var p_gpos: Vector2 = Vector2(state.get("player_global_pos", WorldAtlas.get_region_center_global(WorldAtlas.ACTIVE_REGION_ID)))
	var pin_pt := world_to_screen(p_gpos, rect, cam_center, zoom)
	var facing: Vector2 = Vector2(state.get("player_facing", Vector2.DOWN))
	var cam_yaw: float = float(state.get("camera_yaw", 0.0))
	_draw_zelda_player_arrow(canvas, pin_pt, facing, cam_yaw, pulse)


static func _draw_world_landmarks(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, state: Dictionary) -> void:
	var hov_lm := str(state.get("hovered_landmark_id", ""))
	var sel_lm := str(state.get("selected_landmark_id", ""))
	var focus_badge: Dictionary = {}
	for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
		var lid := str(lm.get("id", ""))
		var kind := str(lm.get("kind", lm.get("icon", "landmark")))
		var lm_pos := Vector2(lm.get("pos", lm.get("global", Vector2.ZERO)))
		var pt := world_to_screen(lm_pos, rect, cam_center, zoom)
		var lm_region := str(lm.get("region", ""))
		var discovered := GameState.is_landmark_discovered(lid) or WorldAtlas.is_playable(lm_region)
		var is_focus := (lid == hov_lm or lid == sel_lm)
		if not discovered:
			if kind != "fingerpost":
				canvas._draw_dotted_mystery_mark(pt, is_focus)
				if is_focus:
					focus_badge = {"pos": pt, "label": "Uncharted Landmark"}
			continue
		var is_lit := GameState.is_wayside_stop_lit(lid)
		canvas._draw_landmark_woodcut_icon(pt, kind, is_lit, is_focus)
		if is_focus:
			focus_badge = {"pos": pt, "label": str(lm.get("name", lid))}
	if not focus_badge.is_empty():
		var bp := Vector2(focus_badge["pos"]) + Vector2(0.0, -18.0)
		canvas._draw_ink_badge(font, bp, str(focus_badge["label"]), Color(0.92, 0.84, 0.64), Color(0.28, 0.18, 0.09), Color(0.16, 0.10, 0.06))


static func _draw_world_capers(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, state: Dictionary) -> void:
	var hov_cp := str(state.get("hovered_caper_id", ""))
	var sel_cp := str(state.get("selected_caper_id", ""))
	var focus_badge: Dictionary = {}
	for cp: Dictionary in WorldCaperDirectorScript.get_all_capers():
		if not WorldCaperDirectorScript.is_caper_visible_on_map(cp):
			continue
		var cid := str(cp.get("id", ""))
		var pt := world_to_screen(get_caper_global_pos(cp), rect, cam_center, zoom)
		var is_focus := (cid == hov_cp or cid == sel_cp)
		canvas._draw_wax_seal_caper_pin(font, pt, cp, is_focus)
		if is_focus:
			focus_badge = {"pos": pt, "label": str(cp.get("short_title", cid))}
	if not focus_badge.is_empty():
		canvas._draw_ink_badge(font, Vector2(focus_badge["pos"]) + Vector2(0.0, -18.0), str(focus_badge["label"]), Color(0.95, 0.84, 0.48), Color(0.46, 0.28, 0.06), Color(0.14, 0.09, 0.05))


static func _draw_custom_pins(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, state: Dictionary, t_now: float) -> void:
	var sel_pid := int(state.get("selected_pin_id", -1))
	for p: Dictionary in GameState.map_custom_pins:
		var pid := int(p.get("id", -1))
		var pt := world_to_screen(Vector2(p.get("global_pos", Vector2.ZERO)), rect, cam_center, zoom)
		var icon := str(p.get("icon", "beacon"))
		var is_sel := (pid == sel_pid)
		if is_sel:
			canvas.draw_arc(pt, 13.0, 0.0, TAU, 20, Color(0.98, 0.84, 0.30), 2.0)
		if icon == "beacon":
			var pulse := 0.5 + 0.5 * sin(t_now * 4.0)
			canvas.draw_circle(pt, 9.0 + pulse * 3.0, Color(0.28, 0.86, 0.92, 0.28))
			canvas.draw_line(pt, pt + Vector2(0, -18), Color(0.28, 0.88, 0.96, 0.85), 2.6)
			canvas.draw_circle(pt + Vector2(0, -18), 3.4, Color(0.96, 0.98, 1.0))
		else:
			canvas.draw_circle(pt + Vector2(1, 1.5), 7.5, Color(0.08, 0.05, 0.03, 0.45))
			canvas.draw_circle(pt, 7.5, Color(0.14, 0.16, 0.20, 0.94))
			canvas.draw_arc(pt, 7.5, 0.0, TAU, 16, Color(0.94, 0.78, 0.34), 1.5)
			var glyph := "*"
			match icon:
				"sword": glyph = "!"
				"chest": glyph = "$"
				"skull": glyph = "X"
				"campfire": glyph = "^"
			canvas._draw_ink_text(font, pt + Vector2(-3.5, 4.0), glyph, 10, Color(0.98, 0.88, 0.44))


static func _draw_zelda_player_arrow(canvas, pt: Vector2, facing: Vector2, camera_yaw: float, pulse: float) -> void:
	# Soft golden camera FOV vision wedge oriented by camera yaw
	var look_dir := Vector2(0.0, -1.0).rotated(-camera_yaw)
	var base_a := look_dir.angle()
	var cone := PackedVector2Array([pt])
	for i in range(9):
		var a := base_a - 0.52 + 1.04 * (float(i) / 8.0)
		cone.append(pt + Vector2.from_angle(a) * 26.0)
	canvas.draw_colored_polygon(cone, Color(0.98, 0.82, 0.30, 0.24))

	canvas.draw_circle(pt, 11.0 + pulse * 4.0, Color(0.96, 0.32, 0.22, 0.26))
	canvas.draw_arc(pt, 11.0 + pulse * 4.0, 0.0, TAU, 22, Color(0.86, 0.20, 0.14, 0.82), 1.6)

	var dir := facing.normalized() if facing.length_squared() > 0.01 else Vector2.DOWN
	var perp := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([
		pt + dir * 9.5,
		pt - dir * 6.5 + perp * 6.2,
		pt - dir * 3.0,
		pt - dir * 6.5 - perp * 6.2,
	])
	canvas.draw_colored_polygon(tri, Color(0.94, 0.24, 0.16))
	canvas.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]), Color(0.99, 0.92, 0.62), 1.6)


static func draw_dungeon_map(canvas, font: Font, w: float, h: float, state: Dictionary) -> void:
	var rid := str(state.get("active_region_id", ""))
	if rid == "louvain_catacombs":
		_draw_louvain_catacombs_floor_map(canvas, font, w, h, state)
		return
	if rid == "ghent_interiors":
		_draw_ghent_interior_map(canvas, font, w, h, state)
		return


static func _draw_louvain_catacombs_floor_map(canvas, font: Font, w: float, h: float, _state: Dictionary) -> void:
	canvas._draw_ink_text(font, Vector2(w * 0.5 - 120.0, h * 0.5), "Louvain Catacombs — Coming in 3D", 14, Color(0.24, 0.16, 0.08))


static func _draw_ghent_interior_map(canvas, font: Font, w: float, h: float, _state: Dictionary) -> void:
	canvas._draw_ink_text(font, Vector2(w * 0.5 - 110.0, h * 0.5), "Ghent Interiors — Coming in 3D", 14, Color(0.24, 0.16, 0.08))


static func _region_biome_tint(rid: String, known: bool) -> Color:
	if not known:
		return Color(0.58, 0.50, 0.38, 0.34)
	match rid:
		"bruges_city", "ghent_city", "louvain":
			return Color(0.54, 0.45, 0.34, 0.44)
		"bruges":
			return Color(0.58, 0.49, 0.34, 0.40)
		"outskirts", "sanctuary":
			return Color(0.38, 0.54, 0.36, 0.38)
		"wilds", "old_heverlee":
			return Color(0.26, 0.44, 0.28, 0.42)
		"brabant_fens":
			return Color(0.32, 0.48, 0.44, 0.40)
		_:
			return Color(0.46, 0.50, 0.34, 0.38)


static func _node_fill_color(kind: String) -> Color:
	match kind:
		"port": return Color(0.68, 0.54, 0.34)
		"city": return Color(0.76, 0.62, 0.38)
		"sanctuary": return Color(0.24, 0.54, 0.38)
		"wilds": return Color(0.32, 0.48, 0.30)
		"camp": return Color(0.84, 0.54, 0.22)
		"shrine": return Color(0.88, 0.72, 0.26)
		"citadel": return Color(0.62, 0.16, 0.16)
		_: return Color(0.72, 0.60, 0.40)
