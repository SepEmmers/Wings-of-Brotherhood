class_name WorldRealmChartDraw
extends RefCounted

const RealmData := preload("res://scripts/data/WorldRealmChartData.gd")
const WorldAtlas := preload("res://scripts/world3d/WorldAtlas3D.gd")
const LeadsData := preload("res://scripts/data/WorldMapLeadsData.gd")

## RDR2-Primary + GTA 6-Polished Flemish Cartographic Atlas Renderer for [M].
##   - Full edge-to-edge aged calfskin vellum shader with folio creases
##   - 4-sided Mercator double-ruled neatline border with degree ticks
##   - Full-bleed North Sea ocean fill + concentric RDR2 coastal wave ripples
##   - Tapered organic Catmull-Rom rivers (zero hard butt-caps!)
##   - Dense medieval walled-city town plans (Ghent ramparts, Korenlei/Graslei, bridges)
##   - Screen-space greedy label collision avoidance (zero colliding text/pills!)
##   - Dynamically shifting Compass Rose & Scale Bar (never occluded by Index Drawer!)
##   - Wave A4 Diegetic Wax-Seal Leads + RDR2/GTA6 Crimson Waypoint & Route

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

const MAIN_HIGHWAYS := [
	[Vector2(260.0, 380.0), Vector2(360.0, 470.0), Vector2(460.0, 560.0)],
	[Vector2(460.0, 560.0), Vector2(640.0, 595.0), Vector2(780.0, 585.0), Vector2(920.0, 610.0)],
	[Vector2(920.0, 610.0), Vector2(1015.0, 725.0), Vector2(1075.0, 825.0), Vector2(1140.0, 910.0)],
	[Vector2(1140.0, 910.0), Vector2(1242.0, 872.0), Vector2(1340.0, 820.0)],
	[Vector2(1340.0, 820.0), Vector2(1415.0, 725.0), Vector2(1480.0, 640.0)],
	[Vector2(920.0, 610.0), Vector2(1180.0, 595.0), Vector2(1480.0, 640.0)],
]

const SECONDARY_TRAILS := [
	[Vector2(460.0, 560.0), Vector2(370.0, 855.0), Vector2(320.0, 1180.0)],
	[Vector2(1340.0, 820.0), Vector2(1450.0, 905.0), Vector2(1540.0, 960.0)],
	[Vector2(1540.0, 960.0), Vector2(1705.0, 1025.0), Vector2(1860.0, 1080.0)],
	[Vector2(1860.0, 1080.0), Vector2(1980.0, 1165.0), Vector2(2080.0, 1260.0)],
	[Vector2(2080.0, 1260.0), Vector2(2165.0, 1330.0), Vector2(2220.0, 1380.0)],
	[Vector2(2220.0, 1380.0), Vector2(2260.0, 1210.0), Vector2(2280.0, 1020.0)],
]

# Organic tapered rivers: w_start -> w_end (tapers smoothly from headwaters to estuaries/map edges!)
const GLOBAL_RIVERS := [
	{
		"name": "Zwin Estuary",
		"w_start": 1.6,
		"w_end": 5.8,
		"label_pos": Vector2(382.0, 232.0),
		"pts": [Vector2(238.0, 398.0), Vector2(292.0, 336.0), Vector2(382.0, 250.0), Vector2(495.0, 148.0), Vector2(615.0, -40.0)],
	},
	{
		"name": "Bruges-Ghent Canal",
		"w_start": 2.0,
		"w_end": 2.5,
		"label_pos": Vector2(620.0, 514.0),
		"pts": [Vector2(276.0, 398.0), Vector2(455.0, 526.0), Vector2(685.0, 560.0), Vector2(916.0, 608.0)],
	},
	{
		"name": "River Leie & Scheldt",
		"w_start": 0.45,
		"w_end": 5.4,
		"label_pos": Vector2(1015.0, 442.0),
		"pts": [Vector2(495.0, 1220.0), Vector2(615.0, 1005.0), Vector2(745.0, 815.0), Vector2(885.0, 660.0), Vector2(916.0, 608.0), Vector2(1015.0, 455.0), Vector2(1155.0, 215.0), Vector2(1265.0, -80.0)],
	},
	{
		"name": "River Dijle",
		"w_start": 0.45,
		"w_end": 4.4,
		"label_pos": Vector2(1262.0, 732.0),
		"pts": [Vector2(920.0, 1340.0), Vector2(1015.0, 1140.0), Vector2(1092.0, 1005.0), Vector2(1134.0, 916.0), Vector2(1248.0, 845.0), Vector2(1352.0, 818.0), Vector2(1480.0, 640.0), Vector2(1570.0, 395.0), Vector2(1660.0, -60.0)],
	},
	{
		"name": "Meuse River",
		"w_start": 1.6,
		"w_end": 5.4,
		"label_pos": Vector2(1910.0, 1218.0),
		"pts": [Vector2(1615.0, 1660.0), Vector2(1745.0, 1345.0), Vector2(1855.0, 1155.0), Vector2(1980.0, 1175.0), Vector2(2085.0, 1245.0), Vector2(2215.0, 1035.0), Vector2(2365.0, 665.0), Vector2(2540.0, 360.0)],
	},
]

const COASTLINE_POINTS := [
	Vector2(760.0, -140.0), Vector2(675.0, 88.0),
	Vector2(552.0, 152.0), Vector2(432.0, 212.0), Vector2(316.0, 284.0),
	Vector2(215.0, 365.0), Vector2(152.0, 482.0), Vector2(122.0, 632.0),
	Vector2(108.0, 825.0), Vector2(128.0, 1055.0), Vector2(192.0, 1265.0),
	Vector2(142.0, 1465.0), Vector2(65.0, 1740.0),
]

# Clean, non-duplicating engraved province headers (NO duplicate BRABANT REED-FENS!)
const PROVINCE_HEADERS := [
	{"text": "C O U N T Y   O F   F L A N D E R S", "pos": Vector2(540.0, 338.0), "size": 14},
	{"text": "D U C H Y   O F   B R A B A N T", "pos": Vector2(1175.0, 488.0), "size": 14},
	{"text": "H E S B A Y E   &   N A M U R", "pos": Vector2(1705.0, 920.0), "size": 13},
	{"text": "A R D E N N E S   M A R C H", "pos": Vector2(1985.0, 1455.0), "size": 12},
]

const WOODLOT_CLUSTERS := [
	{"c": Vector2(1535.0, 945.0), "r": 125.0, "cnt": 26, "seed": 11},
	{"c": Vector2(1400.0, 995.0), "r": 88.0, "cnt": 16, "seed": 23},
	{"c": Vector2(735.0, 765.0), "r": 95.0, "cnt": 15, "seed": 37},
	{"c": Vector2(2185.0, 1345.0), "r": 145.0, "cnt": 28, "seed": 53},
	{"c": Vector2(1895.0, 770.0), "r": 110.0, "cnt": 18, "seed": 71},
	{"c": Vector2(545.0, 970.0), "r": 100.0, "cnt": 16, "seed": 89},
]

const MARSH_ZONES := [
	{"c": Vector2(1075.0, 965.0), "rx": 145.0, "ry": 82.0, "cnt": 22, "seed": 17},
	{"c": Vector2(855.0, 745.0), "rx": 92.0, "ry": 64.0, "cnt": 12, "seed": 31},
	{"c": Vector2(365.0, 445.0), "rx": 78.0, "ry": 52.0, "cnt": 10, "seed": 47},
]


static func make_parchment_shader_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;

uniform vec2 cam_offset = vec2(0.0);
uniform float cam_zoom = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.04;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 p_uv = uv * vec2(8.0, 4.5) + cam_offset * 0.0011;
	float broad = fbm(p_uv * 1.4);
	float fine = vnoise(uv * vec2(320.0, 180.0));
	float fibers = vnoise(vec2(uv.x * 460.0, uv.y * 42.0)) * 0.5 + vnoise(vec2(uv.x * 42.0, uv.y * 460.0)) * 0.5;

	vec3 cream = vec3(0.880, 0.812, 0.672);
	vec3 tea   = vec3(0.772, 0.674, 0.506);
	vec3 umber = vec3(0.575, 0.460, 0.312);

	vec3 col = mix(tea, cream, smoothstep(0.24, 0.78, broad));
	col += (fine - 0.5) * 0.028;
	col += (fibers - 0.5) * 0.016;

	float stain = fbm(uv * vec2(3.6, 2.2) + vec2(4.2, 1.7));
	col = mix(col, umber, smoothstep(0.68, 0.86, stain) * 0.19);

	// Delicate 4x2 folded antique folio creases
	float fx = min(abs(uv.x - 0.25), min(abs(uv.x - 0.50), abs(uv.x - 0.75)));
	float fy = abs(uv.y - 0.50);
	float crease_x = 1.0 - smoothstep(0.0, 0.0036, fx);
	float crease_y = 1.0 - smoothstep(0.0, 0.0052, fy);
	col *= 1.0 - max(crease_x, crease_y) * 0.06;

	vec2 dv = (uv - 0.5) * 2.0;
	float edge_d = max(abs(dv.x), abs(dv.y));
	float rad_d = length(dv * vec2(0.86, 1.0));
	float vig = smoothstep(0.70, 1.26, rad_d) * 0.38 + smoothstep(0.90, 1.02, edge_d) * 0.24;
	col = mix(col, vec3(0.32, 0.23, 0.14), clamp(vig, 0.0, 0.56));

	COLOR = vec4(col, 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat


static func _chart_rect(w: float, h: float) -> Rect2:
	# Symmetrical 4-sided Mercator surveyor neatline frame (bottom bar floats cleanly inside!)
	return Rect2(16.0, 16.0, maxf(160.0, w - 32.0), maxf(140.0, h - 32.0))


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


# ==============================================================================
# HIT-TESTING
# ==============================================================================

static func hit_test_story_pin(local_pos: Vector2, w: float, h: float, cam_center: Vector2, zoom: float) -> Dictionary:
	var rect := _chart_rect(w, h)
	var best: Dictionary = {}
	var best_d := 19.0
	for p: Dictionary in LeadsData.get_visible_story_pins():
		var pt := world_to_screen(Vector2(p.get("global", Vector2.ZERO)), rect, cam_center, zoom)
		var d := local_pos.distance_to(pt)
		if d < best_d:
			best_d = d
			best = p
	return best


static func hit_test_node(local_pos: Vector2, w: float, h: float, cam_center: Vector2 = Vector2.INF, zoom: float = 1.0) -> Dictionary:
	var rect := _chart_rect(w, h)
	var use_cam := WORLD_MAP_BOUNDS.get_center() if not cam_center.is_finite() else cam_center
	var best: Dictionary = {}
	var best_d := 26.0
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
		var lm_rid := str(lm.get("region", ""))
		if not GameState.is_landmark_discovered(lid) and not WorldAtlas.is_playable(lm_rid):
			continue
		var lm_pos := Vector2(lm.get("pos", lm.get("global", Vector2.ZERO)))
		var pt := world_to_screen(lm_pos, rect, cam_center, zoom)
		var d := local_pos.distance_to(pt)
		if d < best_d:
			best_d = d
			best_id = lid
	return best_id


static func hit_test_caper_world(local_pos: Vector2, w: float, h: float, cam_center: Vector2, zoom: float) -> String:
	var hit := hit_test_story_pin(local_pos, w, h, cam_center, zoom)
	return str(hit.get("id", ""))


static func hit_test_custom_pin_world(local_pos: Vector2, w: float, h: float, cam_center: Vector2, zoom: float) -> int:
	var rect := _chart_rect(w, h)
	var best_id := -1
	var best_d := 17.0
	for p: Dictionary in GameState.map_custom_pins:
		var pt := world_to_screen(Vector2(p.get("global_pos", Vector2.ZERO)), rect, cam_center, zoom)
		var d := local_pos.distance_to(pt)
		if d < best_d:
			best_d = d
			best_id = int(p.get("id", -1))
	return best_id


# ==============================================================================
# SPLINES & SCREEN-SPACE LABEL DECLUTTER HELPERS
# ==============================================================================

static func _smooth_spline(pts: Array, segs_per_span: int = 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	if n < 2:
		for p in pts:
			out.append(Vector2(p))
		return out
	for i in range(n - 1):
		var p0: Vector2 = Vector2(pts[maxi(0, i - 1)])
		var p1: Vector2 = Vector2(pts[i])
		var p2: Vector2 = Vector2(pts[i + 1])
		var p3: Vector2 = Vector2(pts[mini(n - 1, i + 2)])
		for s in range(segs_per_span):
			var t := float(s) / float(segs_per_span)
			var t2 := t * t
			var t3 := t2 * t
			var pos := 0.5 * (
				(2.0 * p1) +
				(-p0 + p2) * t +
				(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
				(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			out.append(pos)
	out.append(Vector2(pts[n - 1]))
	return out


static func _world_poly_to_screen(world_pts: PackedVector2Array, rect: Rect2, cam_center: Vector2, zoom: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(world_pts.size())
	for i in range(world_pts.size()):
		out[i] = world_to_screen(world_pts[i], rect, cam_center, zoom)
	return out


static func _try_claim_label_rect(occupied: Array[Rect2], cand: Rect2, safe_bounds: Rect2) -> bool:
	if not safe_bounds.encloses(cand):
		return false
	for r in occupied:
		if r.intersects(cand):
			return false
	occupied.append(cand)
	return true


static func _place_pill_clamped(occupied: Array[Rect2], anchor: Vector2, pill_sz: Vector2, safe_bounds: Rect2, offsets: Array[Vector2]) -> Vector2:
	for off in offsets:
		var c := anchor + off
		c.x = clampf(c.x, safe_bounds.position.x + pill_sz.x * 0.5 + 4.0, safe_bounds.end.x - pill_sz.x * 0.5 - 4.0)
		c.y = clampf(c.y, safe_bounds.position.y + pill_sz.y * 0.5 + 4.0, safe_bounds.end.y - pill_sz.y * 0.5 - 4.0)
		var cand := Rect2(c - pill_sz * 0.5, pill_sz).grow(3.0)
		var hit := false
		for r in occupied:
			if r.intersects(cand):
				hit = true
				break
		if not hit:
			occupied.append(cand)
			return c
	# Fallback clamped above anchor
	var fb := anchor + Vector2(0.0, -24.0)
	fb.x = clampf(fb.x, safe_bounds.position.x + pill_sz.x * 0.5 + 4.0, safe_bounds.end.x - pill_sz.x * 0.5 - 4.0)
	fb.y = clampf(fb.y, safe_bounds.position.y + pill_sz.y * 0.5 + 4.0, safe_bounds.end.y - pill_sz.y * 0.5 - 4.0)
	occupied.append(Rect2(fb - pill_sz * 0.5, pill_sz).grow(2.0))
	return fb


# ==============================================================================
# MAIN RDR2 + GTA 6 CARTOGRAPHIC RENDERER
# ==============================================================================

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
	var index_open: bool = bool(state.get("index_open", false))
	var dossier_open: bool = bool(state.get("dossier_open", false))
	var assets = canvas.assets
	var t_now := float(assets.time_elapsed) if assets != null else Time.get_ticks_msec() * 0.001

	# Safe screen-space bounds for map labels & pills (never clip into borders or corner HUD!)
	var left_safe := 350.0 if index_open else (rect.position.x + 22.0)
	var label_safe := Rect2(left_safe, rect.position.y + 66.0, maxf(180.0, rect.end.x - left_safe - 22.0), maxf(120.0, rect.size.y - 122.0))
	var occupied: Array[Rect2] = []
	occupied.append(Rect2(rect.position.x, rect.position.y, 384.0, 74.0))
	occupied.append(Rect2(rect.end.x - 396.0, rect.position.y, 396.0, 52.0))
	if dossier_open:
		occupied.append(Rect2(rect.end.x - 370.0, rect.end.y - 230.0, 370.0, 230.0))

	# 1. Faint Antique Survey Graticule & Portolan Rhumb Lines
	_draw_graticule_and_rhumbs(canvas, rect, cam_center, zoom)

	# 2. Full-Bleed North Sea & Zwin Estuary with RDR2 Concentric Coastal Wave-Ripples
	_draw_rdr2_coastline(canvas, font, rect, cam_center, zoom, occupied, label_safe)

	# 3. Engraved Topographic Elevation Contours, Marsh Reed-Tufts & Woodlots
	_draw_topography_and_biomes(canvas, rect, cam_center, zoom, sc)

	# 4. Soft RDR2 Red-Ink Wanted Crosshatch Aura (no hard circle border or colliding text!)
	var active_rid: String = str(state.get("active_region_id", "brabant_fens"))
	if GameState.city_heat >= 15.0:
		_draw_wanted_heat_wash(canvas, rect, cam_center, zoom, sc, active_rid)

	# 5. Smooth Tapered Catmull-Rom Rivers & Canals (ZERO abrupt butt-caps!)
	_draw_rivers(canvas, rect, cam_center, zoom)

	# 6. RDR2 Double-Ink Steenweg Highways & Dashed Secondary Trails
	_draw_roads_and_trails(canvas, rect, cam_center, zoom)

	# 7. Dense RDR2-Style Medieval Walled-City Town Plans (organic canals, bastions, bridges, city blocks)
	_draw_town_plan_blueprints(canvas, rect, cam_center, zoom, sc)

	# 8. Priority Label Pass — Step A: Active Waypoint + Focused Pill (MERGED if same pin -> ZERO overlap!)
	var p_gpos: Vector2 = Vector2(state.get("player_global_pos", WorldAtlas.get_region_center_global(WorldAtlas.ACTIVE_REGION_ID)))
	var wp_pos: Vector2 = Vector2(state.get("waypoint_pos", Vector2.INF))
	var focus_pill_info: Dictionary = _resolve_focus_pill_info(state, rect, cam_center, zoom)

	if wp_pos.is_finite():
		_draw_waypoint_and_route(canvas, font, rect, cam_center, zoom, p_gpos, wp_pos, t_now, occupied, label_safe, focus_pill_info)

	# 9. Province & Town Crests (geometry first, labels queued through declutter!)
	var deferred_labels: Array[Dictionary] = []
	_draw_town_crests(canvas, font, rect, cam_center, zoom, state, active_rid, deferred_labels, occupied)

	# 10. Detailed District Landmarks (engraved icons; labels gated to high zoom + decluttered)
	_draw_world_landmarks(canvas, font, rect, cam_center, zoom, state, deferred_labels)

	# 11. Wave A4: Diegetic Story Wax Seals (Crimson Main, Slate-Blue Ash, Verdant Syndicate, Brass Secrets)
	_draw_story_wax_seals(canvas, font, rect, cam_center, zoom, state, t_now, occupied, label_safe, wp_pos, focus_pill_info)

	# 12. Custom User Cartographer Pins
	_draw_custom_pins(canvas, font, rect, cam_center, zoom, state, t_now)

	# 13. Live Player Directional Chevron + Soft Brass FOV Cone
	var pin_pt := world_to_screen(p_gpos, rect, cam_center, zoom)
	var facing: Vector2 = Vector2(state.get("player_facing", Vector2.DOWN))
	var cam_yaw: float = float(state.get("camera_yaw", 0.0))
	var pulse := 0.5 + 0.5 * sin(t_now * 3.8)
	_draw_player_marker(canvas, pin_pt, facing, cam_yaw, pulse)
	# Reserve player arrow rect so labels don't sit directly on top of player chevron
	occupied.append(Rect2(pin_pt - Vector2(14.0, 14.0), Vector2(28.0, 28.0)))

	# 14. Priority-Sorted Decluttered Typography Pass (Towns -> Province Headers -> Rivers -> Sub-POIs)
	_emit_decluttered_labels(canvas, font, rect, cam_center, zoom, deferred_labels, occupied, label_safe)

	# 15. Symmetrical 4-Sided Mercator Neatline Border + Dynamic Compass Rose & Scale Bar
	_draw_antique_neatline_frame(canvas, font, w, h, rect, sc, index_open)


static func _resolve_focus_pill_info(state: Dictionary, rect: Rect2, cam_center: Vector2, zoom: float) -> Dictionary:
	var sp_id := str(state.get("hovered_caper_id", ""))
	if sp_id.is_empty():
		sp_id = str(state.get("selected_caper_id", ""))
	if not sp_id.is_empty():
		var p := LeadsData.get_pin_by_id(sp_id)
		if not p.is_empty():
			var cols := LeadsData.get_category_colors(str(p.get("category", "main")), bool(p.get("completed", false)))
			return {
				"id": sp_id,
				"world": Vector2(p.get("global", Vector2.ZERO)),
				"screen": world_to_screen(Vector2(p.get("global", Vector2.ZERO)), rect, cam_center, zoom),
				"label": str(p.get("title", sp_id)),
				"border": cols["rim"],
			}
	var lm_id := str(state.get("hovered_landmark_id", ""))
	if lm_id.is_empty():
		lm_id = str(state.get("selected_landmark_id", ""))
	if not lm_id.is_empty():
		for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
			if str(lm.get("id", "")) == lm_id:
				var wpos := Vector2(lm.get("pos", lm.get("global", Vector2.ZERO)))
				return {
					"id": lm_id,
					"world": wpos,
					"screen": world_to_screen(wpos, rect, cam_center, zoom),
					"label": str(lm.get("name", lm_id)),
					"border": Color(0.84, 0.70, 0.40),
				}
	return {}


static func _draw_graticule_and_rhumbs(canvas, rect: Rect2, cam_center: Vector2, zoom: float) -> void:
	var grid_col := Color(0.32, 0.23, 0.13, 0.10)
	var step_w := 240.0 if zoom < 1.9 else 120.0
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

	var rhumb_origin := world_to_screen(Vector2(150.0, 175.0), rect, cam_center, zoom)
	var rhumb_col := Color(0.22, 0.28, 0.30, 0.08)
	for i in range(16):
		var a := float(i) * (TAU / 16.0)
		canvas.draw_line(rhumb_origin, rhumb_origin + Vector2.from_angle(a) * 1100.0, rhumb_col, 1.0)


static func _draw_rdr2_coastline(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, occupied: Array[Rect2], label_safe: Rect2) -> void:
	var coast_curve := _smooth_spline(COASTLINE_POINTS, 6)
	# Extend ocean polygon WAY past left/top/bottom map edges so there is NEVER a tan parchment strip left of the sea!
	var sea_poly := PackedVector2Array()
	sea_poly.append(world_to_screen(Vector2(-2400.0, -1400.0), rect, cam_center, zoom))
	sea_poly.append(world_to_screen(Vector2(760.0, -1400.0), rect, cam_center, zoom))
	for pt in coast_curve:
		sea_poly.append(world_to_screen(pt, rect, cam_center, zoom))
	sea_poly.append(world_to_screen(Vector2(-2400.0, 2800.0), rect, cam_center, zoom))

	canvas.draw_colored_polygon(sea_poly, Color(0.46, 0.57, 0.58, 0.44))

	# Five concentric RDR2-style water-ripple contour strokes hugging the shore
	var shore_screen := _world_poly_to_screen(coast_curve, rect, cam_center, zoom)
	for k in range(1, 6):
		var off_w := float(k) * 14.0 * clampf(zoom, 0.75, 1.6)
		var rip := PackedVector2Array()
		for i in range(shore_screen.size()):
			var p := shore_screen[i]
			var prev_p := shore_screen[maxi(0, i - 1)]
			var next_p := shore_screen[mini(shore_screen.size() - 1, i + 1)]
			var tang := (next_p - prev_p).normalized()
			var nrm := Vector2(-tang.y, tang.x)
			if nrm.x > 0.0:
				nrm = -nrm
			rip.append(p + nrm * off_w)
		var alpha := clampf(0.42 - float(k) * 0.068, 0.08, 0.42)
		canvas.draw_polyline(rip, Color(0.20, 0.32, 0.36, alpha), 1.15, true)

	canvas.draw_polyline(shore_screen, Color(0.20, 0.16, 0.12, 0.88), 2.1, true)

	var sea_lbl := world_to_screen(Vector2(105.0, 165.0), rect, cam_center, zoom)
	var sea_tw: float = float(canvas._measure_text(font, "N O R T H   S E A", 13))
	var sea_r := Rect2(sea_lbl - Vector2(4.0, 14.0), Vector2(sea_tw + 8.0, 20.0))
	if _try_claim_label_rect(occupied, sea_r, label_safe):
		canvas._draw_ink_text(font, sea_lbl, "N O R T H   S E A", 13, Color(0.14, 0.24, 0.28, 0.90), true)


static func _draw_topography_and_biomes(canvas, rect: Rect2, cam_center: Vector2, zoom: float, sc: float) -> void:
	var ridges := [
		{"c": Vector2(330.0, 1185.0), "rx": 205.0, "ry": 135.0, "rings": 5, "ph": 0.4},
		{"c": Vector2(760.0, 395.0), "rx": 185.0, "ry": 115.0, "rings": 4, "ph": 1.1},
		{"c": Vector2(1140.0, 910.0), "rx": 245.0, "ry": 185.0, "rings": 4, "ph": 2.2},
		{"c": Vector2(1375.0, 775.0), "rx": 190.0, "ry": 135.0, "rings": 5, "ph": 0.9},
		{"c": Vector2(1555.0, 975.0), "rx": 225.0, "ry": 150.0, "rings": 5, "ph": 1.7},
		{"c": Vector2(1870.0, 1085.0), "rx": 245.0, "ry": 165.0, "rings": 6, "ph": 2.9},
		{"c": Vector2(2175.0, 1295.0), "rx": 270.0, "ry": 195.0, "rings": 6, "ph": 0.2},
		{"c": Vector2(2240.0, 995.0), "rx": 210.0, "ry": 155.0, "rings": 5, "ph": 1.5},
	]
	for rg: Dictionary in ridges:
		var c2 := world_to_screen(Vector2(rg["c"]), rect, cam_center, zoom)
		var rings := int(rg["rings"])
		var ph := float(rg["ph"])
		for k in range(rings):
			var f := 1.0 - float(k) / float(rings + 1)
			var pts := PackedVector2Array()
			var rx := float(rg["rx"]) * sc * f
			var ry := float(rg["ry"]) * sc * f
			if rx < 8.0:
				continue
			for ai in range(37):
				var ang := float(ai) / 36.0 * TAU
				var wob := 1.0 + 0.10 * sin(ang * 3.0 + ph + float(k) * 0.5) + 0.05 * cos(ang * 5.0 - ph)
				pts.append(c2 + Vector2(cos(ang) * rx * wob, sin(ang) * ry * wob))
			if k == 0:
				canvas.draw_colored_polygon(pts, Color(0.56, 0.44, 0.28, 0.055))
			var col := Color(0.42, 0.31, 0.19, 0.18 + float(k) * 0.042)
			canvas.draw_polyline(pts, col, 1.0 if k % 2 == 0 else 0.8, true)

	var marsh_ink := Color(0.28, 0.35, 0.26, 0.44)
	for mz: Dictionary in MARSH_ZONES:
		var mc := Vector2(mz["c"])
		var rx := float(mz["rx"])
		var ry := float(mz["ry"])
		var cnt := int(mz["cnt"])
		var sd := int(mz["seed"])
		for i in range(cnt):
			var h1 := fposmod(sin(float(i * 19 + sd) * 12.9898) * 43758.5453, 1.0)
			var h2 := fposmod(sin(float(i * 31 + sd) * 78.233) * 43758.5453, 1.0)
			var ang := h1 * TAU
			var rad := sqrt(h2)
			var wp := mc + Vector2(cos(ang) * rx * rad, sin(ang) * ry * rad)
			var sp := world_to_screen(wp, rect, cam_center, zoom)
			if not rect.grow(24.0).has_point(sp):
				continue
			var sz := clampf(4.5 * zoom, 3.0, 8.5)
			canvas.draw_line(sp + Vector2(-sz, 0.0), sp + Vector2(sz, 0.0), marsh_ink, 1.0)
			canvas.draw_line(sp + Vector2(-sz * 0.45, 0.0), sp + Vector2(-sz * 0.65, -sz * 0.72), marsh_ink, 0.9)
			canvas.draw_line(sp, sp + Vector2(0.0, -sz * 0.9), marsh_ink, 0.9)
			canvas.draw_line(sp + Vector2(sz * 0.45, 0.0), sp + Vector2(sz * 0.65, -sz * 0.72), marsh_ink, 0.9)

	var tree_fill := Color(0.38, 0.44, 0.28, 0.22)
	var tree_ink := Color(0.26, 0.28, 0.17, 0.48)
	for wc: Dictionary in WOODLOT_CLUSTERS:
		var c := Vector2(wc["c"])
		var r := float(wc["r"])
		var cnt := int(wc["cnt"])
		var sd := int(wc["seed"])
		for i in range(cnt):
			var h1 := fposmod(sin(float(i * 23 + sd) * 17.13) * 19381.43, 1.0)
			var h2 := fposmod(sin(float(i * 41 + sd) * 53.71) * 28471.19, 1.0)
			var ang := h1 * TAU
			var rad := sqrt(h2) * r
			var wp := c + Vector2(cos(ang) * rad, sin(ang) * rad * 0.76)
			var sp := world_to_screen(wp, rect, cam_center, zoom)
			if not rect.grow(24.0).has_point(sp):
				continue
			var tr := clampf((3.2 + h1 * 2.4) * zoom, 2.5, 8.5)
			canvas.draw_circle(sp, tr, tree_fill)
			canvas.draw_arc(sp, tr, PI * 0.85, TAU * 1.1, 10, tree_ink, 1.0)
			canvas.draw_line(sp + Vector2(0.0, tr * 0.75), sp + Vector2(0.0, tr * 1.35), tree_ink, 1.0)

	var frontier_nodes := ["louvain", "hesbaye_uplands", "namur_citadel", "ardennes_ridge", "blood_citadel"]
	for fnid in frontier_nodes:
		var fnode := RealmData.get_node_by_id(fnid)
		if fnode.is_empty() or RealmData.is_node_discovered(fnode):
			continue
		var fc := world_to_screen(get_realm_node_global_pos(fnid), rect, cam_center, zoom)
		var fr := 145.0 * sc
		canvas.draw_circle(fc, fr, Color(0.83, 0.75, 0.59, 0.28))


static func _draw_wanted_heat_wash(canvas, rect: Rect2, cam_center: Vector2, zoom: float, sc: float, active_rid: String) -> void:
	## Softly feathered RDR2 crimson-ink Wanted wash + organic crosshatch (no harsh circle border or colliding text!)
	var center := world_to_screen(WorldAtlas.get_region_center_global(active_rid), rect, cam_center, zoom)
	var rad := clampf(155.0 * sc, 36.0, 240.0)
	var heat_t := clampf((GameState.city_heat - 10.0) / 80.0, 0.22, 0.85)
	# Concentric feathered rings instead of a stark geometric outline
	for ring_i in range(4):
		var rr := rad * (1.0 - float(ring_i) * 0.18)
		canvas.draw_circle(center, rr, Color(0.68, 0.13, 0.11, 0.055 * heat_t))
	# Soft hand-drawn dashed crimson border
	var ring_pts := PackedVector2Array()
	for ai in range(37):
		var a := float(ai) / 36.0 * TAU
		var wob := 1.0 + 0.05 * sin(a * 5.0)
		ring_pts.append(center + Vector2.from_angle(a) * rad * wob)
	canvas._draw_dashed_curve(ring_pts, Color(0.64, 0.11, 0.09, 0.42 * heat_t), 1.4, 7.0, 5.0)
	# Diagonal RDR2 ink hatch strokes inside wanted zone
	var step := 16.0
	var x := -rad * 0.86
	while x <= rad * 0.86:
		var half_h := sqrt(maxf(0.0, (rad * 0.88) * (rad * 0.88) - x * x))
		if half_h > 6.0:
			canvas.draw_line(center + Vector2(x - half_h * 0.32, -half_h * 0.62), center + Vector2(x + half_h * 0.32, half_h * 0.62), Color(0.62, 0.10, 0.09, 0.15 * heat_t), 1.0)
		x += step


static func _draw_tapered_river(canvas, spts: PackedVector2Array, w_start: float, w_end: float) -> void:
	## Smoothly tapers river width & alpha from hair-thin headwaters to wide estuary (zero blunt butt-caps!)
	var n := spts.size()
	if n < 2:
		return
	for i in range(n - 1):
		var t := float(i) / float(maxi(1, n - 2))
		var fade := clampf(t * 5.0, 0.22, 1.0) if w_start < 1.0 else 1.0
		var rw := lerpf(w_start, w_end, pow(t, 1.15))
		var bank_col := Color(0.20, 0.25, 0.26, 0.62 * fade)
		canvas.draw_line(spts[i], spts[i + 1], bank_col, rw + 1.4, true)
		canvas.draw_circle(spts[i], (rw + 1.4) * 0.44, bank_col)
	for i in range(n - 1):
		var t := float(i) / float(maxi(1, n - 2))
		var fade := clampf(t * 5.0, 0.28, 1.0) if w_start < 1.0 else 1.0
		var rw := lerpf(w_start, w_end, pow(t, 1.15))
		var water_col := Color(0.47, 0.60, 0.61, 0.88 * fade)
		var sheen_col := Color(0.78, 0.84, 0.80, 0.32 * fade)
		canvas.draw_line(spts[i], spts[i + 1], water_col, rw, true)
		canvas.draw_circle(spts[i], rw * 0.44, water_col)
		if rw >= 2.2:
			canvas.draw_line(spts[i], spts[i + 1], sheen_col, maxf(0.9, rw * 0.26), true)


static func _draw_rivers(canvas, rect: Rect2, cam_center: Vector2, zoom: float) -> void:
	var zf := clampf(zoom, 0.72, 2.15)
	for rv: Dictionary in GLOBAL_RIVERS:
		var smooth := _smooth_spline(rv["pts"], 7)
		var rpts := _world_poly_to_screen(smooth, rect, cam_center, zoom)
		_draw_tapered_river(canvas, rpts, float(rv["w_start"]) * zf, float(rv["w_end"]) * zf)


static func _draw_roads_and_trails(canvas, rect: Rect2, cam_center: Vector2, zoom: float) -> void:
	var road_w := clampf(3.6 * clampf(zoom, 0.75, 1.9), 2.8, 7.0)
	for seg in MAIN_HIGHWAYS:
		var smooth := _smooth_spline(seg, 6)
		var spts := _world_poly_to_screen(smooth, rect, cam_center, zoom)
		canvas.draw_polyline(spts, Color(0.24, 0.16, 0.10, 0.82), road_w + 1.6, true)
		canvas.draw_polyline(spts, Color(0.87, 0.79, 0.62, 0.94), maxf(1.4, road_w - 0.8), true)

	for tr in SECONDARY_TRAILS:
		var smooth := _smooth_spline(tr, 6)
		var spts := _world_poly_to_screen(smooth, rect, cam_center, zoom)
		canvas._draw_dashed_curve(spts, Color(0.32, 0.22, 0.13, 0.62), clampf(1.5 * zoom, 1.2, 2.6), 6.5, 4.5)


static func _draw_rotated_box(canvas, center: Vector2, sz: Vector2, rot: float, fill: Color, stroke: Color, stroke_w: float) -> void:
	var hw := sz.x * 0.5
	var hh := sz.y * 0.5
	var corners := [Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)]
	var poly := PackedVector2Array()
	for c in corners:
		poly.append(center + c.rotated(rot))
	canvas.draw_colored_polygon(poly, fill)
	var closed := poly.duplicate()
	closed.append(poly[0])
	canvas.draw_polyline(closed, stroke, stroke_w, true)


static func _draw_town_plan_blueprints(canvas, rect: Rect2, cam_center: Vector2, zoom: float, sc: float) -> void:
	## Authentic RDR2 Engraved Medieval Town Blueprints (Saint Denis / Blackwater style):
	## Organic tapered moat/canal splines, bastioned outer walls, stone bridges, narrow lanes & dense clustered city blocks!
	var detail_alpha := clampf((zoom - 0.78) / 0.85, 0.24, 1.0)
	var bldg_fill := Color(0.42, 0.33, 0.22, 0.44 * detail_alpha)
	var hall_fill := Color(0.34, 0.25, 0.17, 0.56 * detail_alpha)
	var keep_fill := Color(0.26, 0.19, 0.13, 0.68 * detail_alpha)
	var bldg_ink := Color(0.18, 0.12, 0.08, 0.84 * detail_alpha)
	var wall_ink := Color(0.22, 0.15, 0.10, 0.76 * detail_alpha)
	var street_case := Color(0.28, 0.20, 0.12, 0.48 * detail_alpha)
	var street_bed := Color(0.88, 0.81, 0.66, 0.64 * detail_alpha)

	for rid: String in LeadsData.TOWN_BLUEPRINTS.keys():
		var origin := WorldAtlas.get_region_center_global(rid)
		var bp: Dictionary = LeadsData.TOWN_BLUEPRINTS[rid]

		# 1. Organic curved canal / moat / millrace branches (NEVER giant rectangles!)
		for ws: Dictionary in bp.get("water_splines", []):
			var wpts: Array = []
			for lp in ws.get("pts", []):
				wpts.append(origin + Vector2(lp))
			var smooth := _smooth_spline(wpts, 6)
			var spts := _world_poly_to_screen(smooth, rect, cam_center, zoom)
			var ww := clampf(float(ws.get("w", 2.2)) * zoom * 0.85, 1.6, 7.5)
			_draw_tapered_river(canvas, spts, ww * 0.85, ww)

		# 2. Organic Medieval Curtain Walls with Distinct Gatehouses (NO robotic decagon dots!)
		for w_arr in bp.get("walls", []):
			var w_world: Array = []
			for lp in w_arr:
				w_world.append(origin + Vector2(lp))
			var w_smooth := _smooth_spline(w_world, 5)
			var w_screen := _world_poly_to_screen(w_smooth, rect, cam_center, zoom)
			if w_screen.size() >= 2:
				canvas.draw_polyline(w_screen, Color(0.84, 0.76, 0.60, 0.36 * detail_alpha), maxf(3.2, 5.2 * sc), true)
				canvas.draw_polyline(w_screen, wall_ink, maxf(1.6, 2.4 * clampf(zoom * 0.6, 0.8, 1.5)), true)
		for gp in bp.get("gates", []):
			var g_pt := world_to_screen(origin + Vector2(gp), rect, cam_center, zoom)
			var gs := clampf(4.6 * zoom * 0.55, 3.6, 8.0)
			_draw_rotated_box(canvas, g_pt, Vector2(gs, gs * 0.8), 0.0, keep_fill, bldg_ink, 1.2)

		# 3. Cohesive Braun & Hogenberg Polygonal Urban Quarters (with subtle antique ink hatching!)
		var block_fill := Color(0.46, 0.36, 0.24, 0.36 * detail_alpha)
		var block_ink := Color(0.24, 0.17, 0.10, 0.62 * detail_alpha)
		for blk in bp.get("city_blocks", []):
			var bpoly := PackedVector2Array()
			var bmin := Vector2(INF, INF)
			var bmax := Vector2(-INF, -INF)
			for lp in blk:
				var sp := world_to_screen(origin + Vector2(lp), rect, cam_center, zoom)
				bpoly.append(sp)
				bmin.x = minf(bmin.x, sp.x)
				bmin.y = minf(bmin.y, sp.y)
				bmax.x = maxf(bmax.x, sp.x)
				bmax.y = maxf(bmax.y, sp.y)
			if bpoly.size() >= 3 and (bmax.x - bmin.x) >= 3.0 and rect.grow(36.0).intersects(Rect2(bmin, bmax - bmin)):
				canvas.draw_colored_polygon(bpoly, block_fill)
				var bcl := bpoly.duplicate()
				bcl.append(bpoly[0])
				canvas.draw_polyline(bcl, block_ink, 1.1, true)
				# Fine antique cartographic diagonal urban block hatch strokes when zoomed in
				if zoom >= 1.8:
					var h_step := 6.0
					var hx := bmin.x + 3.0
					var hcol := Color(0.26, 0.18, 0.11, 0.24 * detail_alpha)
					while hx < bmax.x - 2.0:
						var p_top := Vector2(hx, bmin.y + 2.0)
						var p_bot := Vector2(minf(bmax.x - 2.0, hx + (bmax.y - bmin.y) * 0.38), bmax.y - 2.0)
						if Geometry2D.is_point_in_polygon((p_top + p_bot) * 0.5, bpoly):
							canvas.draw_line(p_top, p_bot, hcol, 0.9, true)
						hx += h_step

		# 4. Winding Medieval Lanes & Street Network (double-inked parchment lanes)
		for st_arr in bp.get("streets", []):
			if st_arr.size() >= 2:
				var wpts: Array = []
				for lp in st_arr:
					wpts.append(origin + Vector2(lp))
				var smooth := _smooth_spline(wpts, 5)
				var sline := _world_poly_to_screen(smooth, rect, cam_center, zoom)
				var sw := clampf(2.8 * sc, 1.5, 6.2)
				canvas.draw_polyline(sline, street_case, sw + 1.4, true)
				canvas.draw_polyline(sline, street_bed, maxf(1.0, sw - 0.6), true)

		# 4. Stone Bridge Cross-Ticks where streets cross canals/rivers
		for br: Dictionary in bp.get("bridges", []):
			var bpos := world_to_screen(origin + Vector2(br["pos"]), rect, cam_center, zoom)
			var dir := Vector2(br["dir"]).normalized()
			var perp := dir.orthogonal()
			var half_l := maxf(3.5, float(br.get("len", 8.0)) * sc * 0.5)
			var half_w := maxf(2.2, 3.2 * sc)
			canvas.draw_line(bpos - dir * half_l - perp * half_w, bpos + dir * half_l - perp * half_w, bldg_ink, 1.6, true)
			canvas.draw_line(bpos - dir * half_l + perp * half_w, bpos + dir * half_l + perp * half_w, bldg_ink, 1.6, true)

		# 5. Dense Hand-Inked Architectural Building Footprints
		for b: Dictionary in bp.get("buildings", []):
			var bpos := origin + Vector2(b.get("pos", Vector2.ZERO))
			var bsz := Vector2(b.get("sz", Vector2(10.0, 10.0)))
			var kind := str(b.get("kind", "house"))
			var rot := float(b.get("rot", 0.0))
			var ctr := world_to_screen(bpos, rect, cam_center, zoom)
			var s_sz := bsz * sc
			if s_sz.x < 2.2 or not rect.grow(32.0).has_point(ctr):
				continue
			if kind == "keep":
				_draw_rotated_box(canvas, ctr + Vector2(1.4, 1.8), s_sz, rot, Color(0.14, 0.09, 0.05, 0.28 * detail_alpha), Color.TRANSPARENT, 0.0)
				_draw_rotated_box(canvas, ctr, s_sz, rot, keep_fill, bldg_ink, 1.8)
				_draw_rotated_box(canvas, ctr, s_sz * 0.62, rot, Color(0.84, 0.77, 0.62, 0.58 * detail_alpha), bldg_ink, 1.0)
			elif kind == "pen":
				_draw_rotated_box(canvas, ctr, s_sz, rot, Color(0.46, 0.50, 0.34, 0.22 * detail_alpha), bldg_ink, 1.0)
			elif kind == "shrine":
				var rad := minf(s_sz.x, s_sz.y) * 0.45
				canvas.draw_circle(ctr, rad, hall_fill)
				canvas.draw_arc(ctr, rad, 0.0, TAU, 16, bldg_ink, 1.4)
				canvas.draw_line(ctr + Vector2(-rad * 0.55, 0), ctr + Vector2(rad * 0.55, 0), bldg_ink, 1.1)
				canvas.draw_line(ctr + Vector2(0, -rad * 0.55), ctr + Vector2(0, rad * 0.55), bldg_ink, 1.1)
			elif kind == "mill":
				var mr := minf(s_sz.x, s_sz.y) * 0.44
				canvas.draw_circle(ctr, mr, hall_fill)
				canvas.draw_arc(ctr, mr, 0.0, TAU, 12, bldg_ink, 1.3)
				var s_len := mr * 1.45
				canvas.draw_line(ctr + Vector2(-s_len, -s_len * 0.4), ctr + Vector2(s_len, s_len * 0.4), bldg_ink, 1.1)
				canvas.draw_line(ctr + Vector2(-s_len * 0.4, s_len), ctr + Vector2(s_len * 0.4, -s_len), bldg_ink, 1.1)
			else:
				var use_fill := hall_fill if kind in ["hall", "tavern"] else bldg_fill
				_draw_rotated_box(canvas, ctr + Vector2(1.0, 1.2), s_sz, rot, Color(0.14, 0.09, 0.05, 0.20 * detail_alpha), Color.TRANSPARENT, 0.0)
				_draw_rotated_box(canvas, ctr, s_sz, rot, use_fill, bldg_ink, 1.15)


static func _draw_town_crests(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, state: Dictionary, active_rid: String, deferred_labels: Array[Dictionary], occupied: Array[Rect2]) -> void:
	var hov_nid: String = str(state.get("hovered_node_id", ""))
	var sel_nid: String = str(state.get("selected_node_id", ""))
	var active_nid := RealmData.node_id_for_region(active_rid)
	var anna_nid := RealmData.get_anna_anchor_node_id()

	for n: Dictionary in RealmData.REALM_NODES:
		var nid := str(n["id"])
		var pt := world_to_screen(get_realm_node_global_pos(nid), rect, cam_center, zoom)
		if not rect.grow(40.0).has_point(pt):
			continue
		var atlas_rid := str(REALM_NODE_TO_ATLAS_REGION.get(nid, ""))
		var is_playable := (not atlas_rid.is_empty()) and WorldAtlas.is_playable(atlas_rid)
		var known := RealmData.is_node_discovered(n) or is_playable
		var is_sel := (nid == sel_nid or nid == hov_nid)
		var kind := str(n["kind"])
		var r_sz := 6.5 if is_playable else (5.0 if known else 4.0)

		if is_sel:
			canvas.draw_circle(pt, r_sz + 7.5, Color(0.84, 0.62, 0.20, 0.24))
			canvas.draw_arc(pt, r_sz + 6.0, 0.0, TAU, 24, Color(0.56, 0.14, 0.10, 0.92), 1.7)

		var fill := Color(0.88, 0.80, 0.64, 0.94) if is_playable else Color(0.78, 0.70, 0.54, 0.72)
		var ink := Color(0.16, 0.10, 0.06, 0.95) if known else Color(0.38, 0.30, 0.20, 0.58)
		canvas.draw_circle(pt + Vector2(1.0, 1.3), r_sz, Color(0.14, 0.09, 0.05, 0.26))
		canvas.draw_circle(pt, r_sz, fill)
		canvas.draw_arc(pt, r_sz, 0.0, TAU, 20, ink, 1.6 if is_playable else 1.2)
		canvas.draw_circle(pt, 2.4 if is_playable else 1.8, Color(0.54, 0.16, 0.12, 0.92) if is_playable else ink)
		# Reserve the town crest dot so labels (e.g. Sanctuary Cliffs, HEVERLEE VALLEY) never touch it!
		occupied.append(Rect2(pt - Vector2(r_sz + 3.0, r_sz + 3.0), Vector2((r_sz + 3.0) * 2.0, (r_sz + 3.0) * 2.0)))

		# Queue clean town label into priority declutter pass (short crisp titles so Ghent never spans 250px!)
		var lbl := str(n["name"])
		if nid == "ghent_city":
			lbl = "GHENT"
		elif nid == "brabant_fens":
			lbl = "BRABANT MILL-WEIR"
		elif nid == "bruges_port":
			lbl = "PORT OF BRUGES"
		elif nid == "old_heverlee":
			lbl = "HEVERLEE VALLEY"
		elif is_playable:
			lbl = lbl.to_upper()
		var l_col := Color(0.15, 0.09, 0.05, 0.96) if is_playable else (Color(0.24, 0.17, 0.10, 0.82) if known else Color(0.40, 0.32, 0.22, 0.56))
		if kind == "citadel" and known:
			l_col = Color(0.52, 0.11, 0.10, 0.92)
		var l_sz := 12 if is_playable else 10
		# When deeply zoomed into Ghent, crown the title cleanly above the northern curtain wall!
		var town_offsets: Array = [Vector2(0.0, -r_sz - 14.0), Vector2(0.0, r_sz + 17.0), Vector2(r_sz + 52.0, 4.0), Vector2(-r_sz - 52.0, 4.0)]
		if nid == "ghent_city" and zoom >= 2.1:
			var north_wall := world_to_screen(get_realm_node_global_pos(nid) + Vector2(0.0, -96.0), rect, cam_center, zoom)
			pt = north_wall
			town_offsets = [Vector2(0.0, -10.0), Vector2(0.0, 14.0)]
		deferred_labels.append({
			"prio": 10 if is_playable else 20,
			"anchor": pt,
			"text": lbl,
			"sz": l_sz,
			"col": l_col,
			"offsets": town_offsets,
		})

		# Restyle Anna scout anchor into an antique emerald-and-brass RDR2 medallion (NOT a clashing green rectangle!)
		var show_anna := GameState.book2_started and nid == anna_nid and nid != active_nid and GameState.active_perspective != "anna"
		if show_anna:
			var ap := pt + Vector2(0.0, -r_sz - 14.0)
			canvas.draw_circle(ap + Vector2(1.0, 1.4), 7.5, Color(0.12, 0.08, 0.04, 0.36))
			canvas.draw_circle(ap, 7.5, Color(0.14, 0.36, 0.26, 0.96))
			canvas.draw_arc(ap, 7.5, 0.0, TAU, 16, Color(0.88, 0.76, 0.42, 0.96), 1.4)
			canvas._draw_ink_text(font, ap + Vector2(-3.6, 3.6), "A", 9, Color(0.96, 0.94, 0.82), false)


static func _draw_world_landmarks(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, state: Dictionary, deferred_labels: Array[Dictionary]) -> void:
	var hov_lm := str(state.get("hovered_landmark_id", ""))
	var sel_lm := str(state.get("selected_landmark_id", ""))
	var show_icons := zoom >= 1.50

	for lm: Dictionary in WorldAtlas.BORDERLAND_LANDMARKS:
		var lid := str(lm.get("id", ""))
		var lm_region := str(lm.get("region", ""))
		var discovered := GameState.is_landmark_discovered(lid) or WorldAtlas.is_playable(lm_region)
		var is_focus := (lid == hov_lm or lid == sel_lm)
		if not discovered:
			continue
		if not show_icons and not is_focus:
			continue
		var pt := world_to_screen(Vector2(lm.get("pos", lm.get("global", Vector2.ZERO))), rect, cam_center, zoom)
		if not rect.grow(24.0).has_point(pt):
			continue
		var kind := str(lm.get("kind", "square"))
		_draw_engraved_landmark_glyph(canvas, pt, kind, is_focus)
		# Gate sub-POI labels strictly to high zoom (>= 2.55) and pass through declutter so they NEVER pile into soup!
		if zoom >= 2.55 and not is_focus:
			deferred_labels.append({
				"prio": 40,
				"anchor": pt,
				"text": str(lm.get("name", lid)),
				"sz": 9,
				"col": Color(0.20, 0.13, 0.08, 0.88),
				"offsets": [Vector2(0.0, 15.0), Vector2(0.0, -11.0)],
			})


static func _draw_engraved_landmark_glyph(canvas, pt: Vector2, kind: String, is_focus: bool) -> void:
	var ink := Color(0.18, 0.12, 0.07, 0.94)
	var fill := Color(0.92, 0.84, 0.66, 0.92)
	var r := 6.2 if is_focus else 4.6
	if is_focus:
		canvas.draw_circle(pt, r + 4.0, Color(0.84, 0.62, 0.22, 0.32))
		canvas.draw_arc(pt, r + 4.0, 0.0, TAU, 18, Color(0.56, 0.14, 0.10, 0.92), 1.5)
	canvas.draw_circle(pt + Vector2(0.8, 1.0), r, Color(0.14, 0.09, 0.05, 0.24))
	canvas.draw_circle(pt, r, fill)
	canvas.draw_arc(pt, r, 0.0, TAU, 14, ink, 1.15)
	match kind:
		"tavern":
			canvas.draw_rect(Rect2(pt - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), ink)
		"fortress":
			var d := PackedVector2Array([pt + Vector2(0, -3.0), pt + Vector2(3.0, 0), pt + Vector2(0, 3.0), pt + Vector2(-3.0, 0)])
			canvas.draw_colored_polygon(d, Color(0.54, 0.14, 0.12))
		"harbor":
			canvas.draw_line(pt + Vector2(0, -2.8), pt + Vector2(0, 2.8), Color(0.14, 0.32, 0.42), 1.3)
			canvas.draw_line(pt + Vector2(-2.4, 0.4), pt + Vector2(2.4, 0.4), Color(0.14, 0.32, 0.42), 1.1)
		"shrine":
			canvas.draw_line(pt + Vector2(0, -2.8), pt + Vector2(0, 2.8), ink, 1.2)
			canvas.draw_line(pt + Vector2(-2.2, -0.7), pt + Vector2(2.2, -0.7), ink, 1.2)
		_:
			canvas.draw_circle(pt, 1.8, ink)


static func _draw_story_wax_seals(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, state: Dictionary, t_now: float, occupied: Array[Rect2], label_safe: Rect2, wp_pos: Vector2, focus_pill_info: Dictionary) -> void:
	var hov_id := str(state.get("hovered_caper_id", ""))
	var sel_id := str(state.get("selected_caper_id", ""))
	var pins := LeadsData.get_visible_story_pins()

	# Lightweight screen-space wax-seal repulsion pass so nearby seals (e.g. ✓/✓/H or L/star) NEVER collide!
	var screen_pts: Array[Vector2] = []
	for p: Dictionary in pins:
		screen_pts.append(world_to_screen(Vector2(p.get("global", Vector2.ZERO)), rect, cam_center, zoom))
	for _iter in range(4):
		for i in range(screen_pts.size()):
			for j in range(i + 1, screen_pts.size()):
				var dv := screen_pts[j] - screen_pts[i]
				var dist := dv.length()
				var min_sep := 26.0
				if dist < min_sep:
					var push_dir := dv.normalized() if dist > 0.1 else Vector2(1.0, 0.35).normalized()
					var delta_p := push_dir * ((min_sep - dist) * 0.54)
					screen_pts[i] -= delta_p
					screen_pts[j] += delta_p

	for idx in range(pins.size()):
		var p: Dictionary = pins[idx]
		var pid := str(p.get("id", ""))
		var pt := screen_pts[idx]
		if not rect.grow(28.0).has_point(pt):
			continue
		var cat := str(p.get("category", "main"))
		var done := bool(p.get("completed", false))
		var is_focus := (pid == hov_id or pid == sel_id)
		var cols := LeadsData.get_category_colors(cat, done)
		var wax_col: Color = cols["wax"]
		var rim_col: Color = cols["rim"]
		var seal_r := 10.0 if (cat == "main" and not done) else (8.8 if not done else 7.8)

		# Reserve seal footprint so text labels never slice across wax seals!
		occupied.append(Rect2(pt - Vector2(seal_r + 2.0, seal_r + 2.0), Vector2((seal_r + 2.0) * 2.0, (seal_r + 2.0) * 2.0)))

		if is_focus:
			var pulse := 0.5 + 0.5 * sin(t_now * 4.5)
			canvas.draw_circle(pt, seal_r + 5.5 + pulse * 1.8, Color(rim_col.r, rim_col.g, rim_col.b, 0.28))
			canvas.draw_arc(pt, seal_r + 4.8, 0.0, TAU, 24, rim_col, 1.8)

		canvas.draw_circle(pt + Vector2(1.6, 2.0), seal_r, Color(0.12, 0.08, 0.04, 0.42))

		if cat == "secret":
			var star := PackedVector2Array()
			for i in range(16):
				var ang := float(i) * (TAU / 16.0) - PI * 0.5
				var rad := seal_r if i % 2 == 0 else seal_r * 0.52
				star.append(pt + Vector2.from_angle(ang) * rad)
			canvas.draw_colored_polygon(star, wax_col)
			var closed := star.duplicate()
			closed.append(star[0])
			canvas.draw_polyline(closed, Color(0.24, 0.16, 0.06, 0.92), 1.2, true)
			canvas.draw_circle(pt, 2.2, rim_col)
		else:
			var seal_poly := PackedVector2Array()
			for i in range(18):
				var ang := float(i) * (TAU / 18.0)
				var wob := 1.0 + 0.07 * sin(ang * 5.0 + float(pid.length()))
				seal_poly.append(pt + Vector2.from_angle(ang) * (seal_r * wob))
			canvas.draw_colored_polygon(seal_poly, wax_col)
			var sc_closed := seal_poly.duplicate()
			sc_closed.append(seal_poly[0])
			canvas.draw_polyline(sc_closed, Color(0.16, 0.10, 0.06, 0.72), 1.1, true)
			canvas.draw_arc(pt, seal_r * 0.74, 0.0, TAU, 20, rim_col, 1.25)
			var glyph := "✓" if done else str(p.get("glyph", "•"))
			canvas._draw_ink_text(font, pt + Vector2(-3.8, 3.8), glyph, 10, Color(0.98, 0.95, 0.86), false)

	# Draw focused pill ONLY if it wasn't already merged into the Waypoint Pill!
	if not focus_pill_info.is_empty():
		var f_world: Vector2 = Vector2(focus_pill_info["world"])
		var merged_with_wp := wp_pos.is_finite() and f_world.distance_to(wp_pos) < 16.0
		if not merged_with_wp:
			var f_lbl := str(focus_pill_info["label"])
			var tw: float = float(canvas._measure_text(font, f_lbl, 10))
			var pill_sz := Vector2(tw + 18.0, 20.0)
			var placed := _place_pill_clamped(occupied, Vector2(focus_pill_info["screen"]), pill_sz, label_safe, [
				Vector2(0.0, -24.0), Vector2(0.0, 25.0), Vector2(pill_sz.x * 0.5 + 16.0, 0.0), Vector2(-pill_sz.x * 0.5 - 16.0, 0.0)
			])
			canvas._draw_ink_badge(font, placed, f_lbl, Color(0.07, 0.06, 0.06, 0.92), Color(focus_pill_info["border"]), Color(0.97, 0.93, 0.84))


static func _draw_custom_pins(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, state: Dictionary, t_now: float) -> void:
	var sel_pid := int(state.get("selected_pin_id", -1))
	for p: Dictionary in GameState.map_custom_pins:
		var pid := int(p.get("id", -1))
		var pt := world_to_screen(Vector2(p.get("global_pos", Vector2.ZERO)), rect, cam_center, zoom)
		if not rect.grow(20.0).has_point(pt):
			continue
		var icon := str(p.get("icon", "beacon"))
		var is_sel := (pid == sel_pid)
		if is_sel:
			canvas.draw_arc(pt, 12.5, 0.0, TAU, 20, Color(0.92, 0.74, 0.28), 2.0)
		if icon == "beacon":
			var pulse := 0.5 + 0.5 * sin(t_now * 3.8)
			canvas.draw_circle(pt, 8.0 + pulse * 2.5, Color(0.24, 0.56, 0.68, 0.24))
			canvas.draw_line(pt, pt + Vector2(0, -16), Color(0.18, 0.44, 0.58, 0.92), 2.4)
			canvas.draw_circle(pt + Vector2(0, -16), 3.2, Color(0.95, 0.92, 0.78))
		else:
			canvas.draw_circle(pt + Vector2(1.2, 1.6), 7.5, Color(0.10, 0.07, 0.04, 0.40))
			canvas.draw_circle(pt, 7.5, Color(0.14, 0.12, 0.11, 0.94))
			canvas.draw_arc(pt, 7.5, 0.0, TAU, 16, Color(0.84, 0.68, 0.34), 1.4)
			var glyph := "*"
			match icon:
				"sword": glyph = "!"
				"chest": glyph = "$"
				"skull": glyph = "X"
				"campfire": glyph = "^"
			canvas._draw_ink_text(font, pt + Vector2(-3.4, 3.8), glyph, 10, Color(0.96, 0.88, 0.58), false)


static func _draw_waypoint_and_route(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, p_world: Vector2, wp_world: Vector2, t_now: float, occupied: Array[Rect2], label_safe: Rect2, focus_pill_info: Dictionary) -> void:
	var a := world_to_screen(p_world, rect, cam_center, zoom)
	var b := world_to_screen(wp_world, rect, cam_center, zoom)
	var mid := (a + b) * 0.5
	var perp := (b - a).orthogonal().normalized() * minf(34.0, a.distance_to(b) * 0.11)
	var curve := _smooth_spline([a, mid + perp, b], 10)
	canvas._draw_dashed_curve(curve, Color(0.72, 0.12, 0.10, 0.86), 2.6, 7.0, 5.5)

	if rect.grow(24.0).has_point(b):
		var pulse := 0.5 + 0.5 * sin(t_now * 4.2)
		canvas.draw_circle(b, 12.0 + pulse * 3.0, Color(0.76, 0.14, 0.12, 0.22))
		canvas.draw_arc(b, 10.5 + pulse * 1.8, 0.0, TAU, 24, Color(0.74, 0.12, 0.10, 0.92), 1.7)
		var dia := PackedVector2Array([b + Vector2(0, -9.5), b + Vector2(7.0, 0), b + Vector2(0, 9.5), b + Vector2(-7.0, 0)])
		canvas.draw_colored_polygon(dia, Color(0.74, 0.13, 0.11, 0.96))
		var d_closed := dia.duplicate()
		d_closed.append(dia[0])
		canvas.draw_polyline(d_closed, Color(0.96, 0.86, 0.54, 0.96), 1.4, true)
		canvas.draw_circle(b, 2.2, Color(0.98, 0.93, 0.78))

		var dist_m := int(round(p_world.distance_to(wp_world)))
		var pill_txt := "WAYPOINT  •  %d m" % dist_m
		if not focus_pill_info.is_empty() and Vector2(focus_pill_info["world"]).distance_to(wp_world) < 16.0:
			pill_txt = "%s  •  %d m" % [str(focus_pill_info["label"]), dist_m]
		var tw: float = float(canvas._measure_text(font, pill_txt, 10))
		var pill_sz := Vector2(tw + 18.0, 20.0)
		var placed := _place_pill_clamped(occupied, b, pill_sz, label_safe, [
			Vector2(0.0, -24.0), Vector2(0.0, 24.0), Vector2(pill_sz.x * 0.5 + 16.0, 0.0), Vector2(-pill_sz.x * 0.5 - 16.0, 0.0)
		])
		canvas._draw_ink_badge(font, placed, pill_txt, Color(0.46, 0.10, 0.09, 0.94), Color(0.92, 0.76, 0.42), Color(0.98, 0.94, 0.84))


static func _draw_player_marker(canvas, pt: Vector2, facing: Vector2, camera_yaw: float, pulse: float) -> void:
	var look_dir := Vector2(0.0, -1.0).rotated(-camera_yaw)
	var base_a := look_dir.angle()
	var cone := PackedVector2Array([pt])
	for i in range(9):
		var a := base_a - 0.46 + 0.92 * (float(i) / 8.0)
		cone.append(pt + Vector2.from_angle(a) * 26.0)
	canvas.draw_colored_polygon(cone, Color(0.18, 0.12, 0.07, 0.16))

	canvas.draw_circle(pt, 9.5 + pulse * 2.8, Color(0.18, 0.12, 0.07, 0.15))
	canvas.draw_arc(pt, 9.0 + pulse * 1.8, 0.0, TAU, 22, Color(0.20, 0.13, 0.08, 0.62), 1.3)

	var dir := facing.normalized() if facing.length_squared() > 0.01 else Vector2.DOWN
	var perp := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([
		pt + dir * 10.2,
		pt - dir * 6.8 + perp * 6.4,
		pt - dir * 3.0,
		pt - dir * 6.8 - perp * 6.4,
	])
	canvas.draw_colored_polygon(tri, Color(0.12, 0.09, 0.06, 0.98))
	canvas.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]), Color(0.96, 0.88, 0.64, 0.98), 1.7, true)


static func _emit_decluttered_labels(canvas, font: Font, rect: Rect2, cam_center: Vector2, zoom: float, deferred: Array[Dictionary], occupied: Array[Rect2], label_safe: Rect2) -> void:
	## Greedy screen-space priority declutter pass: NEVER allows overlapping text anywhere on the map!
	var all_lbls := deferred.duplicate()

	# Add Province Headers (prio 25)
	var ph_alpha := clampf(1.32 - zoom * 0.34, 0.24, 0.72)
	for ph: Dictionary in PROVINCE_HEADERS:
		var pt := world_to_screen(Vector2(ph["pos"]), rect, cam_center, zoom)
		var sz := int(clampf(float(ph["size"]) * clampf(zoom * 0.85, 0.85, 1.2), 10.0, 17.0))
		all_lbls.append({
			"prio": 25,
			"anchor": pt,
			"text": str(ph["text"]),
			"sz": sz,
			"col": Color(0.24, 0.16, 0.09, ph_alpha),
			"offsets": [Vector2(0.0, 0.0)],
		})

	# Add River Labels (prio 32)
	if zoom >= 0.82 and zoom <= 2.4:
		for rv: Dictionary in GLOBAL_RIVERS:
			var lp := world_to_screen(Vector2(rv["label_pos"]), rect, cam_center, zoom)
			all_lbls.append({
				"prio": 32,
				"anchor": lp,
				"text": str(rv["name"]),
				"sz": 9,
				"col": Color(0.16, 0.29, 0.34, 0.84),
				"offsets": [Vector2(0.0, 0.0), Vector2(0.0, -14.0), Vector2(0.0, 14.0)],
			})

	all_lbls.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["prio"]) < int(b["prio"]))

	for item in all_lbls:
		var txt := str(item["text"])
		var sz := int(item["sz"])
		var tw: float = float(canvas._measure_text(font, txt, sz))
		var th := float(sz) + 4.0
		var anchor: Vector2 = Vector2(item["anchor"])
		var offsets: Array = item.get("offsets", [Vector2.ZERO])
		for off in offsets:
			var center := anchor + Vector2(off)
			var pos := Vector2(center.x - tw * 0.5, center.y)
			var r := Rect2(pos.x - 3.0, pos.y - th + 3.0, tw + 6.0, th + 2.0)
			if _try_claim_label_rect(occupied, r, label_safe):
				canvas._draw_ink_text(font, pos, txt, sz, Color(item["col"]), true)
				break


static func _draw_antique_neatline_frame(canvas, font: Font, _w: float, _h: float, rect: Rect2, sc: float, index_open: bool) -> void:
	## 100% intact 4-sided Mercator surveyor border + dynamically shifted Compass Rose & Scale Bar!
	var ink := Color(0.20, 0.14, 0.09, 0.88)
	var ink_soft := Color(0.32, 0.23, 0.14, 0.56)
	var outer := Rect2(rect.position - Vector2(6.0, 6.0), rect.size + Vector2(12.0, 12.0))
	canvas.draw_rect(outer, ink, false, 2.0)
	canvas.draw_rect(rect, ink, false, 1.3)

	var tick := 44.0
	var x := rect.position.x
	var idx := 0
	while x < rect.end.x:
		var seg := minf(tick, rect.end.x - x)
		if idx % 2 == 0:
			canvas.draw_rect(Rect2(x, outer.position.y + 1.0, seg, 4.5), Color(0.22, 0.15, 0.09, 0.68))
			canvas.draw_rect(Rect2(x, rect.end.y + 0.5, seg, 4.5), Color(0.22, 0.15, 0.09, 0.68))
		x += tick
		idx += 1
	var y := rect.position.y
	idx = 0
	while y < rect.end.y:
		var seg := minf(tick, rect.end.y - y)
		if idx % 2 == 0:
			canvas.draw_rect(Rect2(outer.position.x + 1.0, y, 4.5, seg), Color(0.22, 0.15, 0.09, 0.68))
			canvas.draw_rect(Rect2(rect.end.x + 0.5, y, 4.5, seg), Color(0.22, 0.15, 0.09, 0.68))
		y += tick
		idx += 1

	# Dynamically shift Compass Rose & Scale Bar right with generous breathing room when Index Drawer is open!
	var base_x := (rect.position.x + 398.0) if index_open else (rect.position.x + 58.0)
	var cc := Vector2(base_x, rect.end.y - 82.0)
	var cr := 28.0
	canvas.draw_circle(cc, cr + 3.0, Color(0.86, 0.78, 0.62, 0.78))
	canvas.draw_arc(cc, cr, 0.0, TAU, 32, ink, 1.4)
	canvas.draw_arc(cc, cr - 4.0, 0.0, TAU, 32, ink_soft, 1.0)
	for i in range(8):
		var a := float(i) * (TAU / 8.0) - PI * 0.5
		var is_card := (i % 2 == 0)
		var len_r := (cr - 2.0) if is_card else (cr * 0.68)
		var half_w := 5.2 if is_card else 3.4
		var tip := cc + Vector2.from_angle(a) * len_r
		var left := cc + Vector2.from_angle(a - 0.36) * half_w
		var right := cc + Vector2.from_angle(a + 0.36) * half_w
		canvas.draw_colored_polygon(PackedVector2Array([cc, tip, right]), Color(0.62, 0.14, 0.11, 0.94) if i == 0 else ink)
		canvas.draw_colored_polygon(PackedVector2Array([cc, tip, left]), Color(0.93, 0.86, 0.70, 0.94))
		canvas.draw_polyline(PackedVector2Array([cc, left, tip, right, cc]), ink, 0.9, true)
	canvas.draw_circle(cc, 2.8, Color(0.84, 0.66, 0.30))
	canvas._draw_ink_text(font, cc + Vector2(-4.0, -cr - 6.0), "N", 11, Color(0.56, 0.12, 0.10), true)
	canvas._draw_ink_text(font, cc + Vector2(-3.5, cr + 12.0), "S", 9, ink, true)
	canvas._draw_ink_text(font, cc + Vector2(cr + 5.0, 3.5), "E", 9, ink, true)
	canvas._draw_ink_text(font, cc + Vector2(-cr - 13.0, 3.5), "W", 9, ink, true)

	# Engraved Scale Bar cleanly beside Compass Rose with parchment-haloed numerals
	var bar_x := cc.x + 48.0
	var bar_y := rect.end.y - 60.0
	var bar_m := 200.0 if sc >= 0.45 else 400.0
	var bar_px := clampf(bar_m * sc, 58.0, 136.0)
	canvas.draw_rect(Rect2(bar_x - 2.0, bar_y - 16.0, bar_px + 20.0, 26.0), Color(0.86, 0.78, 0.62, 0.62))
	canvas.draw_rect(Rect2(bar_x, bar_y, bar_px * 0.5, 4.5), ink)
	canvas.draw_rect(Rect2(bar_x + bar_px * 0.5, bar_y, bar_px * 0.5, 4.5), Color(0.93, 0.87, 0.74, 0.94))
	canvas.draw_rect(Rect2(bar_x, bar_y, bar_px, 4.5), ink, false, 1.1)
	canvas._draw_ink_text(font, Vector2(bar_x, bar_y - 4.0), "0", 9, ink, true)
	canvas._draw_ink_text(font, Vector2(bar_x + bar_px - 20.0, bar_y - 4.0), "%d m" % int(bar_m), 9, ink, true)


static func draw_dungeon_map(canvas, font: Font, w: float, h: float, _state: Dictionary) -> void:
	canvas._draw_ink_text(font, Vector2(w * 0.5 - 120.0, h * 0.5), "Subterranean Survey Chart", 14, Color(0.24, 0.16, 0.08), true)
