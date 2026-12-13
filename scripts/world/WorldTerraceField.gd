class_name WorldTerraceField
extends RefCounted

## Octopath-Style Stepped Geological Terrace Relief Field for Medieval Flanders, Brabant & Meuse.
## Provides discrete 1.4m geological terrace tiers with organic domain-warped contour lines,
## crisp carved stair/ramp corridors along connector roads (C1..C9), sunken stepped river gorges
## with waterfall drop lines, region-border flush integration, and rich deep-moss biome tinting.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")

const TIER_HEIGHT_M: float = 1.4

## Canonical regional plateau elevations aligned to crisp readable terrace steps.
const REGION_ELEVATIONS: Dictionary = {
	"bruges": 0.0,
	"brabant_fens": 0.0,
	"bruges_city": 0.4,
	"outskirts": 0.4,
	"ghent_city": 0.8,
	"louvain": 1.4,
	"old_heverlee": 2.8,
	"sanctuary": 2.8,
	"wilds": 4.2,
	"meuse_crossroads": 4.2,
}

## Carved walkable stair, timber-step, and graded ramp corridors along C1..C9.
## Smoothly interpolates ha -> hb ONLY inside half_w so adjacent terrain rises cleanly
## in vertical 1.4m fluted cliff ledges right beside the staircase/road!
const STAIR_AND_RAMP_SPECS: Array[Dictionary] = [
	# C1: Bruges City (0.4m) -> Port of Bruges (0.0m)
	{"id": "C1_west", "connector": "C1", "kind": "ramp", "a": Vector2(1440.0, 2160.0), "b": Vector2(1440.0, 2520.0), "ha": 0.4, "hb": 0.0, "half_w": 96.0},
	{"id": "C1_east", "connector": "C1", "kind": "ramp", "a": Vector2(2253.0, 2340.0), "b": Vector2(2253.0, 2520.0), "ha": 0.2, "hb": 0.0, "half_w": 124.0},
	# C2: Port/C1 (0.2m) -> SE Towpath -> Outskirts (0.4m) & South toward C3 (0.4m)
	{"id": "C2_ew", "connector": "C2", "kind": "ramp", "a": Vector2(2320.0, 2452.0), "b": Vector2(3260.0, 2452.0), "ha": 0.2, "hb": 0.4, "half_w": 136.0},
	{"id": "C2_n", "connector": "C2", "kind": "ramp", "a": Vector2(3260.0, 1884.0), "b": Vector2(3260.0, 2452.0), "ha": 0.4, "hb": 0.4, "half_w": 136.0},
	{"id": "C2_s", "connector": "C2", "kind": "ramp", "a": Vector2(3260.0, 2452.0), "b": Vector2(3260.0, 3560.0), "ha": 0.4, "hb": 0.4, "half_w": 136.0},
	# C3: Bruges-Ghent Canal Causeway (0.4m -> 0.8m Ghent)
	{"id": "C3_n", "connector": "C3", "kind": "ramp", "a": Vector2(3260.0, 3560.0), "b": Vector2(3260.0, 4400.0), "ha": 0.4, "hb": 0.6, "half_w": 136.0},
	{"id": "C3_e", "connector": "C3", "kind": "ramp", "a": Vector2(3260.0, 4400.0), "b": Vector2(5040.0, 4400.0), "ha": 0.6, "hb": 0.8, "half_w": 136.0},
	# C4: Sanctuary (2.8m) -> Whispering Pines (4.2m) — crisp 1.4m stone stairs!
	{"id": "C4_main", "connector": "C4", "kind": "stone_stairs", "a": Vector2(7080.0, 1264.0), "b": Vector2(7920.0, 1264.0), "ha": 2.8, "hb": 4.2, "half_w": 68.0},
	# C5: Whispering Pines (4.2m) -> Ghent City (0.8m) & East Spur (2.8m -> 1.4m)
	{"id": "C5_main", "connector": "C5", "kind": "stone_stairs", "a": Vector2(9260.0, 2160.0), "b": Vector2(9260.0, 2880.0), "ha": 4.2, "hb": 0.8, "half_w": 70.0},
	{"id": "C5_spur", "connector": "C5", "kind": "timber_steps", "a": Vector2(9260.0, 2456.0), "b": Vector2(10800.0, 2456.0), "ha": 2.8, "hb": 1.4, "half_w": 64.0},
	# C6: Ghent City (0.8m) -> Brabant Fens (0.0m)
	{"id": "C6_main", "connector": "C6", "kind": "timber_steps", "a": Vector2(10800.0, 4460.0), "b": Vector2(11520.0, 4460.0), "ha": 0.8, "hb": 0.0, "half_w": 68.0},
	# C7: Brabant Fens (0.0m) -> Louvain (1.4m)
	{"id": "C7_main", "connector": "C7", "kind": "stone_stairs", "a": Vector2(13680.0, 4460.0), "b": Vector2(14400.0, 4460.0), "ha": 0.0, "hb": 1.4, "half_w": 64.0},
	# C8: Louvain (1.4m) -> Old Heverlee (2.8m)
	{"id": "C8_main", "connector": "C8", "kind": "timber_steps", "a": Vector2(15450.0, 5520.0), "b": Vector2(15450.0, 5880.0), "ha": 1.4, "hb": 2.8, "half_w": 60.0},
	# C9: Old Heverlee (2.8m) -> Meuse Crossroads (4.2m)
	{"id": "C9_main", "connector": "C9", "kind": "stone_stairs", "a": Vector2(16550.0, 6964.0), "b": Vector2(17270.0, 6964.0), "ha": 2.8, "hb": 4.2, "half_w": 60.0},
]

## Sunken stepped river gorge channels & waterfall drop lines on C6, C4, and C9.
const WATERFALL_GORGES: Array[Dictionary] = [
	{
		"id": "gorge_c6_marsh",
		"connector": "C6",
		"channel_rect": Rect2(11080.0, 3750.0, 160.0, 1440.0),
		"bridge_rect": Rect2(11060.0, 4388.0, 200.0, 144.0),
		"bed_drop_m": 1.1,
		"waterfall_drops": [
			{"p_a": Vector2(11084.0, 4120.0), "p_b": Vector2(11236.0, 4120.0), "y_top": 0.16, "y_bot": -0.22},
			{"p_a": Vector2(11084.0, 4740.0), "p_b": Vector2(11236.0, 4740.0), "y_top": -0.22, "y_bot": -0.44},
		],
	},
	{
		"id": "gorge_c4_cliff_creek",
		"connector": "C4",
		"channel_rect": Rect2(7460.0, 744.0, 150.0, 1140.0),
		"bridge_rect": Rect2(7440.0, 1196.0, 190.0, 136.0),
		"bed_drop_m": 1.4,
		"waterfall_drops": [
			{"p_a": Vector2(7468.0, 1080.0), "p_b": Vector2(7602.0, 1080.0), "y_top": 2.8, "y_bot": 1.4},
			{"p_a": Vector2(7468.0, 1520.0), "p_b": Vector2(7602.0, 1520.0), "y_top": 1.4, "y_bot": 0.0},
		],
	},
	{
		"id": "gorge_c9_meuse_tributary",
		"connector": "C9",
		"channel_rect": Rect2(16840.0, 5880.0, 156.0, 1932.0),
		"bridge_rect": Rect2(16820.0, 6904.0, 196.0, 120.0),
		"bed_drop_m": 1.4,
		"waterfall_drops": [
			{"p_a": Vector2(16848.0, 6660.0), "p_b": Vector2(16988.0, 6660.0), "y_top": 4.2, "y_bot": 2.8},
			{"p_a": Vector2(16848.0, 7220.0), "p_b": Vector2(16988.0, 7220.0), "y_top": 2.8, "y_bot": 1.4},
		],
	},
]

const REGION_PULL_DIST: float = 175.0


static func get_region_base_elevation(rid: String) -> float:
	return float(REGION_ELEVATIONS.get(rid, 0.0))


static func _smoothstep01(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 1.0 if x >= edge1 else 0.0
	var t: float = clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _hash2(ix: int, iy: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263) ^ 1442695041
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 2147483647.0


static func _vnoise(x: float, y: float) -> float:
	var ix: int = int(floor(x))
	var iy: int = int(floor(y))
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash2(ix, iy)
	var b: float = _hash2(ix + 1, iy)
	var c: float = _hash2(ix, iy + 1)
	var d: float = _hash2(ix + 1, iy + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


static func _fbm(p: Vector2) -> float:
	var v: float = 0.0
	var amp: float = 0.52
	var freq: float = 1.0 / 1280.0
	for _i in range(3):
		v += amp * _vnoise(p.x * freq + 19.7, p.y * freq - 11.3)
		freq *= 2.12
		amp *= 0.47
	return v


static func _ridge_noise(p: Vector2) -> float:
	var n1: float = _vnoise(p.x / 880.0 - 5.4, p.y / 880.0 + 13.1)
	var n2: float = _vnoise(p.x / 410.0 + 21.8, p.y / 410.0 - 7.6)
	var r1: float = 1.0 - absf(n1 * 2.0 - 1.0)
	var r2: float = 1.0 - absf(n2 * 2.0 - 1.0)
	return r1 * r1 * 0.66 + r2 * r2 * 0.34


static func _dist_to_rect(p: Vector2, r: Rect2) -> float:
	var cx: float = clampf(p.x, r.position.x, r.end.x)
	var cy: float = clampf(p.y, r.position.y, r.end.y)
	return p.distance_to(Vector2(cx, cy))


static func _sample_ocean_factor(p: Vector2) -> float:
	var west_sea: float = 1.0 - _smoothstep01(-280.0, 140.0, p.x)
	var nw_coast_x: float = 1.0 - _smoothstep01(6800.0, 8100.0, p.x)
	var nw_sea: float = (1.0 - _smoothstep01(-340.0, 110.0, p.y)) * nw_coast_x
	var sw_bay_x: float = 1.0 - _smoothstep01(480.0, 740.0, p.x)
	var sw_bay_y: float = _smoothstep01(2120.0, 2320.0, p.y) * (1.0 - _smoothstep01(4200.0, 4950.0, p.y))
	var sw_sea: float = sw_bay_x * sw_bay_y
	return clampf(maxf(west_sea, maxf(nw_sea, sw_sea)), 0.0, 1.0)


static func _sample_stair_or_ramp_hit(p: Vector2) -> Dictionary:
	var best_d: float = INF
	var best_h: float = 0.0
	var hit: bool = false
	for spec: Dictionary in STAIR_AND_RAMP_SPECS:
		var a: Vector2 = spec["a"]
		var b: Vector2 = spec["b"]
		var ab: Vector2 = b - a
		var len_sq: float = ab.length_squared()
		if len_sq < 0.001:
			continue
		var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var proj: Vector2 = a + ab * t
		var d: float = p.distance_to(proj)
		var half_w: float = float(spec["half_w"])
		if d <= half_w and d < best_d:
			best_d = d
			hit = true
			var ts: float = t * t * (3.0 - 2.0 * t)
			best_h = lerpf(float(spec["ha"]), float(spec["hb"]), ts)
	return {"hit": hit, "h": best_h}


static func is_on_stair_or_ramp(global_p2d: Vector2) -> bool:
	for spec: Dictionary in STAIR_AND_RAMP_SPECS:
		var a: Vector2 = spec["a"]
		var b: Vector2 = spec["b"]
		var ab: Vector2 = b - a
		var len_sq: float = ab.length_squared()
		if len_sq < 0.001:
			continue
		var t: float = clampf((global_p2d - a).dot(ab) / len_sq, 0.0, 1.0)
		var proj: Vector2 = a + ab * t
		if global_p2d.distance_to(proj) <= float(spec["half_w"]):
			return true
	return false


static func _is_near_gate_throat(global_p2d: Vector2) -> bool:
	for spec: Dictionary in STAIR_AND_RAMP_SPECS:
		var half_w: float = float(spec["half_w"]) + 28.0
		var a: Vector2 = spec["a"]
		var b: Vector2 = spec["b"]
		if global_p2d.distance_to(a) <= half_w or global_p2d.distance_to(b) <= half_w:
			return true
	return false


static func _sample_raw_wild_height(p: Vector2) -> float:
	# Organic domain warp so geological contour lines undulate naturally (never rectangular)
	var warp_x: float = (_vnoise(p.x / 760.0 + 4.3, p.y / 760.0 - 9.2) - 0.5) * 420.0
	var warp_y: float = (_vnoise(p.x / 760.0 - 12.7, p.y / 760.0 + 6.8) - 0.5) * 420.0
	var wp := Vector2(p.x + warp_x, p.y + warp_y)

	# Macro regional elevation gradient (West coast -> Ghent -> Brabant Fen -> Louvain -> Ardennes/Meuse)
	var east_t: float = _smoothstep01(1400.0, 18600.0, wp.x)
	var north_high: float = _smoothstep01(4800.0, 8200.0, wp.x) * (1.0 - _smoothstep01(1400.0, 3200.0, wp.y))
	var se_high: float = _smoothstep01(13400.0, 18500.0, wp.x) * _smoothstep01(4800.0, 7400.0, wp.y)
	var fen_dip: float = 1.0 - _smoothstep01(900.0, 2200.0, p.distance_to(Vector2(12400.0, 4460.0)))

	var macro_base: float = 0.55 + east_t * 2.55 + north_high * 2.35 + se_high * 1.45 - fen_dip * 1.65

	var fbm: float = _fbm(wp)
	var ridge: float = _ridge_noise(wp)
	var detail: float = (_vnoise(wp.x / 340.0 + 3.1, wp.y / 340.0 - 8.7) - 0.5) * 0.75

	# Coastal dunes & stepped headlands near Bruges/Outskirts
	var dune_mask: float = (1.0 - _smoothstep01(3400.0, 6200.0, p.x)) * (1.0 - _smoothstep01(2800.0, 4600.0, p.y))
	var dune_h: float = 0.8 + fbm * 3.2 + ridge * 1.8

	# Inland terraced hills (2-4 crisp tiers: 0.0 -> 1.4 -> 2.8 -> 4.2 -> 5.6m)
	var hill_amp: float = lerpf(2.8, 5.2, east_t * 0.65 + north_high * 0.35) * (1.0 - fen_dip * 0.78)
	var inland_h: float = macro_base + (fbm - 0.32) * hill_amp + ridge * (1.6 + east_t * 1.7) * (1.0 - fen_dip * 0.82) + detail
	var h: float = lerpf(inland_h, dune_h, dune_mask * 0.55)

	# Outer horizon terraced mountain/forest backdrops (N/NE/E/SE borders: 7.0m .. 14.0m)
	var east_rim: float = _smoothstep01(19000.0, 22400.0, p.x)
	var south_rim: float = _smoothstep01(7350.0, 10400.0, p.y) * _smoothstep01(1600.0, 5600.0, p.x)
	var ne_rim: float = (1.0 - _smoothstep01(-2400.0, 260.0, p.y)) * _smoothstep01(7600.0, 10800.0, p.x)
	var rim_mask: float = clampf(maxf(east_rim, maxf(south_rim, ne_rim)), 0.0, 1.0)
	if rim_mask > 0.001:
		var rim_h: float = 5.6 + ridge * 6.8 + fbm * 3.4
		h += rim_mask * rim_h

	return h


static func _sample_gorge_drop(p: Vector2) -> float:
	for gorge: Dictionary in WATERFALL_GORGES:
		var crect: Rect2 = Rect2(gorge["channel_rect"])
		if not crect.has_point(p):
			continue
		var brect: Rect2 = Rect2(gorge["bridge_rect"])
		if brect.has_point(p):
			return 0.0
		return float(gorge.get("bed_drop_m", TIER_HEIGHT_M))
	return 0.0


static func sample_terrace_height(global_p2d: Vector2) -> float:
	# 1. Exact regional plateau elevation inside any of the 10 overworld region rects
	var near_w_sum: float = 0.0
	var near_h_sum: float = 0.0
	var min_reg_dist: float = INF

	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		var r: Rect2 = Atlas.get_region_rect(rid)
		if r.has_point(global_p2d):
			return get_region_base_elevation(rid)
		var d: float = _dist_to_rect(global_p2d, r)
		if d < min_reg_dist:
			min_reg_dist = d
		if d < REGION_PULL_DIST:
			var w: float = 1.0 / (d * d + 16.0)
			near_w_sum += w
			near_h_sum += get_region_base_elevation(rid) * w

	# 1b. Exact architectural elevation inside handcrafted C1 Bruges-Port Canal Basin
	if global_p2d.x >= 720.0 and global_p2d.x <= 2320.0 and global_p2d.y >= 2160.0 and global_p2d.y <= 2520.0:
		# Bruges South Gate Stone Bridge linear ramp (+0.48m flush with Bruges moat bridge -> 0.00m)
		if global_p2d.x >= 1392.0 and global_p2d.x <= 1488.0:
			return lerpf(0.48, 0.00, clampf((global_p2d.y - 2160.0) / 360.0, 0.0, 1.0))
		# Port East Stone Bridge linear ramp (+0.40m -> 0.00m)
		if global_p2d.x >= 2186.0 and global_p2d.x <= 2320.0 and global_p2d.y >= 2224.0 and global_p2d.y <= 2404.0:
			return lerpf(0.40, 0.00, clampf((global_p2d.y - 2224.0) / 180.0, 0.0, 1.0))
		# North Bank & Bruges South Gate Oak River Barge Wharf (+0.40m flush)
		if global_p2d.y < 2240.0:
			return 0.40
		# South Bank (Port of Bruges side, 0.00m flush)
		return 0.00

	# 2. Carved walkable stair/ramp corridors (C1..C9) interpolate smoothly ONLY inside half_w
	var stair_hit: Dictionary = _sample_stair_or_ramp_hit(global_p2d)
	if bool(stair_hit["hit"]):
		return float(stair_hit["h"])

	# 3. Clean stepped North Sea seabed in West/NW ocean
	var ocean: float = _sample_ocean_factor(global_p2d)
	if ocean >= 0.52:
		return -TIER_HEIGHT_M

	# 4. Organic undulating raw elevation pulled gently toward nearby region perimeters
	var raw_h: float = _sample_raw_wild_height(global_p2d)
	if min_reg_dist < REGION_PULL_DIST and near_w_sum > 0.0:
		var reg_h: float = near_h_sum / near_w_sum
		var pull: float = 1.0 - _smoothstep01(0.0, REGION_PULL_DIST, min_reg_dist)
		raw_h = lerpf(raw_h, reg_h, pull)

	# 5. Quantize into crisp Octopath geological terrace steps (multiples of 1.4m)
	var q_h: float = floor(raw_h / TIER_HEIGHT_M + 0.5) * TIER_HEIGHT_M
	if ocean > 0.28:
		q_h = minf(q_h, 0.0)

	# 5b. Keep C6 Scheldt-Dijle Marsh Causeway flush between Ghent (0.8m) and Brabant Fens (0.0m)
	#     so quantization never creates 1.4m blocky mud plateaus towering over Ghent's east wall or the fen bridge.
	if global_p2d.x >= 10800.0 and global_p2d.x <= 11520.0 and global_p2d.y >= 3750.0 and global_p2d.y <= 5190.0:
		if global_p2d.x < 11080.0:
			q_h = minf(q_h, 0.8)
		else:
			q_h = minf(q_h, 0.0)

	# 6. Carve sunken stepped river gorge channels (outside bridges)
	var gorge_drop: float = _sample_gorge_drop(global_p2d)
	if gorge_drop > 0.0:
		q_h -= gorge_drop

	return q_h


static func sample_terrace_mesh_height(global_p2d: Vector2) -> float:
	## Height function for the stepped overworld borderland mesh:
	## - Outside all 10 regions: exact sample_terrace_height(p) with canal bed carving
	## - Inside any region rect: keeps gate/road throats flush while depressing cleanly
	##   to region_base_y - 1.35m well inside region rects so zero turf pokes through floors.
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		var r: Rect2 = Atlas.get_region_rect(rid)
		if r.has_point(global_p2d):
			var base_y: float = get_region_base_elevation(rid)
			if _is_near_gate_throat(global_p2d):
				return base_y - 0.04
			var dx: float = minf(global_p2d.x - r.position.x, r.end.x - global_p2d.x)
			var dy: float = minf(global_p2d.y - r.position.y, r.end.y - global_p2d.y)
			var inward: float = minf(dx, dy)
			var drop_t: float = _smoothstep01(18.0, 115.0, inward)
			return base_y - lerpf(0.05, 1.35, drop_t)

	var h: float = sample_terrace_height(global_p2d)

	# Carve canal/river beds under ALL connector water_rects & bridge_rects down to -1.35m so
	# coastal/canal water at -0.78m sits solidly inside recessed channels with zero floating sheets
	# and zero green terrace mounds poking through stone bridges!
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var crect: Rect2 = Rect2(conn["rect"])
		if not crect.grow(140.0).has_point(global_p2d):
			continue
		for wr_var in conn.get("water_rects", []):
			var wr: Rect2 = Rect2(wr_var)
			var dw: float = _dist_to_rect(global_p2d, wr)
			if dw < 64.0:
				h = minf(h, -1.35)
		for br_var in conn.get("bridge_rects", []):
			var br: Rect2 = Rect2(br_var)
			if br.grow(-6.0).has_point(global_p2d):
				h = minf(h, -1.35)
				break

	# Carve Ghent Rabot West Watergate seam (C3 -> Ghent West Canal) so zero OctoTerrace lips poke into the watergate
	if Rect2(4920.0, 4110.0, 320.0, 200.0).has_point(global_p2d):
		h = minf(h, -1.35)

	# Carve recessed Dijle-Meuse river barge channels across C8 & C9 (outside roads/bridges)
	if not is_on_stair_or_ramp(global_p2d):
		if Rect2(14808.0, 5520.0, 176.0, 360.0).has_point(global_p2d):
			h = minf(h, 0.55)
		elif Rect2(16550.0, 7104.0, 720.0, 176.0).has_point(global_p2d):
			h = minf(h, 0.90)

	return h


static func sample_tier_index(global_p2d: Vector2) -> int:
	return int(round(sample_terrace_height(global_p2d) / TIER_HEIGHT_M))


static func is_cliff_edge(global_p2d: Vector2, sample_step_px: float = 72.0) -> bool:
	if is_on_stair_or_ramp(global_p2d):
		return false
	var t0: int = sample_tier_index(global_p2d)
	var step: float = maxf(16.0, sample_step_px)
	var dirs: Array[Vector2] = [
		Vector2(step, 0.0),
		Vector2(-step, 0.0),
		Vector2(0.0, step),
		Vector2(0.0, -step),
	]
	for d: Vector2 in dirs:
		var np: Vector2 = global_p2d + d
		if is_on_stair_or_ramp(np):
			continue
		if absi(sample_tier_index(np) - t0) >= 1:
			return true
	return false


static func sample_normal(global_p2d: Vector2) -> Vector3:
	var eps_px: float = Atlas.CANONICAL_PX_PER_M
	var hx0: float = sample_terrace_height(global_p2d + Vector2(-eps_px, 0.0))
	var hx1: float = sample_terrace_height(global_p2d + Vector2(eps_px, 0.0))
	var hz0: float = sample_terrace_height(global_p2d + Vector2(0.0, -eps_px))
	var hz1: float = sample_terrace_height(global_p2d + Vector2(0.0, eps_px))
	var dh_dx: float = (hx1 - hx0) * 0.5
	var dh_dz: float = (hz1 - hz0) * 0.5
	return Vector3(-dh_dx, 1.0, -dh_dz).normalized()


static func sample_terrace_mesh_normal(global_p2d: Vector2) -> Vector3:
	var eps_px: float = Atlas.CANONICAL_PX_PER_M * 1.5
	var hx0: float = sample_terrace_mesh_height(global_p2d + Vector2(-eps_px, 0.0))
	var hx1: float = sample_terrace_mesh_height(global_p2d + Vector2(eps_px, 0.0))
	var hz0: float = sample_terrace_mesh_height(global_p2d + Vector2(0.0, -eps_px))
	var hz1: float = sample_terrace_mesh_height(global_p2d + Vector2(0.0, eps_px))
	var dh_dx: float = (hx1 - hx0) / 3.0
	var dh_dz: float = (hz1 - hz0) / 3.0
	return Vector3(-dh_dx, 1.0, -dh_dz).normalized()


static func sample_biome_color(global_p2d: Vector2, h: float, normal: Vector3 = Vector3.UP) -> Color:
	# Seabed / dark North Sea tidal flats
	if h < -0.45:
		return Color(0.14, 0.21, 0.23)

	var n_var: float = _vnoise(global_p2d.x / 340.0 + 5.1, global_p2d.y / 340.0 - 3.9)
	var n_patch: float = _vnoise(global_p2d.x / 780.0 - 8.4, global_p2d.y / 780.0 + 4.2)

	# Deep rich Octopath mossy greens, warm ochre earth, dark pine moss, warm coastal dune tones
	# (NEVER washed-out pale mint!)
	var deep_meadow := Color(0.24, 0.34, 0.16).lerp(Color(0.17, 0.26, 0.12), n_var)
	var warm_ochre_grass := Color(0.35, 0.36, 0.18).lerp(Color(0.28, 0.28, 0.14), n_var)
	var pine_moss := Color(0.14, 0.24, 0.13).lerp(Color(0.10, 0.19, 0.10), n_var)
	var peat_fen := Color(0.19, 0.24, 0.14).lerp(Color(0.14, 0.18, 0.10), n_var)
	var coastal_dune := Color(0.48, 0.41, 0.27).lerp(Color(0.38, 0.33, 0.21), n_var)
	var hesbaye_loam := Color(0.32, 0.31, 0.16).lerp(Color(0.24, 0.23, 0.13), n_var)
	var highland_heather := Color(0.26, 0.25, 0.16).lerp(Color(0.21, 0.21, 0.14), n_var)
	var river_silt := Color(0.18, 0.24, 0.15).lerp(Color(0.14, 0.19, 0.12), n_var)
	var road_verge := Color(0.33, 0.28, 0.18).lerp(Color(0.26, 0.22, 0.15), n_var)
	var cliff_stone := Color(0.30, 0.28, 0.24).lerp(Color(0.22, 0.20, 0.18), n_var)

	var dune_w: float = (1.0 - _smoothstep01(2200.0, 5000.0, global_p2d.x)) * (1.0 - _smoothstep01(1800.0, 3600.0, global_p2d.y))
	dune_w *= (1.0 - _smoothstep01(1.8, 4.2, h))
	var fen_w: float = 1.0 - _smoothstep01(800.0, 2400.0, global_p2d.distance_to(Vector2(12100.0, 4460.0)))
	var pine_w: float = clampf(
		_smoothstep01(5600.0, 8600.0, global_p2d.x) * (1.0 - _smoothstep01(2000.0, 3600.0, global_p2d.y)),
		0.0, 1.0
	)
	var hesbaye_w: float = _smoothstep01(13800.0, 16600.0, global_p2d.x) * _smoothstep01(5100.0, 6600.0, global_p2d.y)

	var col: Color = deep_meadow.lerp(warm_ochre_grass, n_patch * 0.42)
	col = col.lerp(pine_moss, pine_w * 0.82)
	col = col.lerp(hesbaye_loam, hesbaye_w * 0.68)
	col = col.lerp(peat_fen, fen_w * 0.88)
	col = col.lerp(coastal_dune, dune_w * 0.56)

	# Subtle damp moss/silt tint right along waterfall gorges & low marsh banks
	for gorge: Dictionary in WATERFALL_GORGES:
		var gr: Rect2 = Rect2(gorge["channel_rect"])
		var dg: float = _dist_to_rect(global_p2d, gr)
		if dg < 130.0:
			var gw: float = (1.0 - _smoothstep01(0.0, 130.0, dg)) * 0.52
			col = col.lerp(river_silt, gw)
			break

	# Warm worn-earth verge feathering just outside borderland connector roads/stairs
	for spec: Dictionary in STAIR_AND_RAMP_SPECS:
		var a: Vector2 = spec["a"]
		var b: Vector2 = spec["b"]
		var ab: Vector2 = b - a
		var lsq: float = ab.length_squared()
		if lsq < 0.001:
			continue
		var t: float = clampf((global_p2d - a).dot(ab) / lsq, 0.0, 1.0)
		var dr: float = global_p2d.distance_to(a + ab * t)
		var hw: float = float(spec["half_w"])
		if dr < hw + 56.0:
			var rw: float = (1.0 - _smoothstep01(hw * 0.65, hw + 56.0, dr)) * 0.34
			col = col.lerp(road_verge, rw)
			break

	# Upper terrace warm sunlit moss / heather contrast
	var alt_t: float = _smoothstep01(5.6, 12.6, h)
	col = col.lerp(highland_heather, alt_t * 0.48)

	# Steep slope tint if caller passes non-flat normal
	if normal.y < 0.92:
		var slope_t: float = 1.0 - _smoothstep01(0.76, 0.92, normal.y)
		col = col.lerp(cliff_stone, clampf(slope_t, 0.0, 1.0))

	return col
