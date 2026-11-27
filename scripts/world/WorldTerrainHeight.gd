class_name WorldTerrainHeight
extends RefCounted

## Continuous 3D Open-World Elevation & Relief Field for Medieval Flanders, Brabant & Meuse.
## Provides exact regional plateau elevations inside the 10 overworld cells, smooth C1-graded
## connector road ramps (C1..C9), sculpted Flemish hills, coastal dunes, North Sea seabed,
## and sweeping outer horizon ridges.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")

const REGION_ELEVATIONS: Dictionary = {
	"bruges": 0.0,
	"brabant_fens": 0.2,
	"bruges_city": 0.4,
	"outskirts": 0.4,
	"ghent_city": 0.8,
	"louvain": 1.6,
	"old_heverlee": 2.6,
	"sanctuary": 3.0,
	"wilds": 4.2,
	"meuse_crossroads": 4.2,
}

## Graded connector road centerlines (2D global pixels) with endpoint elevations (meters).
## Matches WorldAtlasData.BORDERLAND_CONNECTORS (C1..C9) so roads form walkable uphill/downhill ramps.
const ROAD_SEGMENTS: Array[Dictionary] = [
	# C1: Bruges City (0.4m) -> Port of Bruges (0.0m)
	{"a": Vector2(1440.0, 2160.0), "b": Vector2(1440.0, 2520.0), "ha": 0.4, "hb": 0.0, "half_w": 56.0, "blend_w": 240.0},
	{"a": Vector2(2253.0, 2320.0), "b": Vector2(2253.0, 2520.0), "ha": 0.22, "hb": 0.0, "half_w": 72.0, "blend_w": 220.0},
	# C2: Port/C1 (0.22m) -> SE Towpath -> Outskirts (0.4m) & South toward C3 (0.48m)
	{"a": Vector2(2320.0, 2396.0), "b": Vector2(3260.0, 2396.0), "ha": 0.22, "hb": 0.40, "half_w": 64.0, "blend_w": 260.0},
	{"a": Vector2(3260.0, 1884.0), "b": Vector2(3260.0, 2452.0), "ha": 0.40, "hb": 0.40, "half_w": 68.0, "blend_w": 260.0},
	{"a": Vector2(3260.0, 2452.0), "b": Vector2(3260.0, 3560.0), "ha": 0.40, "hb": 0.48, "half_w": 68.0, "blend_w": 280.0},
	# C3: Bruges-Ghent Canal Causeway (0.48m -> 0.80m Ghent)
	{"a": Vector2(3260.0, 3560.0), "b": Vector2(3260.0, 4400.0), "ha": 0.48, "hb": 0.60, "half_w": 68.0, "blend_w": 280.0},
	{"a": Vector2(3260.0, 4400.0), "b": Vector2(5040.0, 4400.0), "ha": 0.60, "hb": 0.80, "half_w": 68.0, "blend_w": 280.0},
	# C4: Sanctuary (3.0m) -> Whispering Pines (4.2m)
	{"a": Vector2(7080.0, 1264.0), "b": Vector2(7920.0, 1264.0), "ha": 3.0, "hb": 4.2, "half_w": 68.0, "blend_w": 260.0},
	# C5: Whispering Pines (4.2m) -> Ghent City (0.8m) & East Spur
	{"a": Vector2(9260.0, 2160.0), "b": Vector2(9260.0, 2880.0), "ha": 4.2, "hb": 0.8, "half_w": 70.0, "blend_w": 280.0},
	{"a": Vector2(9260.0, 2456.0), "b": Vector2(10800.0, 2456.0), "ha": 2.9, "hb": 2.2, "half_w": 64.0, "blend_w": 260.0},
	# C6: Ghent City (0.8m) -> Brabant Fens (0.2m)
	{"a": Vector2(10800.0, 4460.0), "b": Vector2(11520.0, 4460.0), "ha": 0.8, "hb": 0.2, "half_w": 68.0, "blend_w": 240.0},
	# C7: Brabant Fens (0.2m) -> Louvain (1.6m)
	{"a": Vector2(13680.0, 4460.0), "b": Vector2(14400.0, 4460.0), "ha": 0.2, "hb": 1.6, "half_w": 64.0, "blend_w": 240.0},
	# C8: Louvain (1.6m) -> Old Heverlee (2.6m)
	{"a": Vector2(15450.0, 5520.0), "b": Vector2(15450.0, 5880.0), "ha": 1.6, "hb": 2.6, "half_w": 60.0, "blend_w": 220.0},
	# C9: Old Heverlee (2.6m) -> Meuse Crossroads (4.2m)
	{"a": Vector2(16550.0, 6964.0), "b": Vector2(17270.0, 6964.0), "ha": 2.6, "hb": 4.2, "half_w": 60.0, "blend_w": 240.0},
]

const REGION_BLEND_DIST: float = 250.0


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
	# Multi-octave deterministic noise in [0, 1] with visible local hill frequencies
	var v: float = 0.0
	var amp: float = 0.50
	var freq: float = 1.0 / 1350.0
	for _i in range(3):
		v += amp * _vnoise(p.x * freq + 17.3, p.y * freq - 9.1)
		freq *= 2.15
		amp *= 0.48
	return v


static func _ridge_noise(p: Vector2) -> float:
	var n1: float = _vnoise(p.x / 920.0 - 4.2, p.y / 920.0 + 11.7)
	var n2: float = _vnoise(p.x / 420.0 + 23.1, p.y / 420.0 - 6.4)
	var r1: float = 1.0 - absf(n1 * 2.0 - 1.0)
	var r2: float = 1.0 - absf(n2 * 2.0 - 1.0)
	return r1 * r1 * 0.68 + r2 * r2 * 0.32


static func _dist_to_rect(p: Vector2, r: Rect2) -> float:
	var cx: float = clampf(p.x, r.position.x, r.end.x)
	var cy: float = clampf(p.y, r.position.y, r.end.y)
	return p.distance_to(Vector2(cx, cy))


static func _sample_road_influence(p: Vector2) -> Dictionary:
	var best_w: float = 0.0
	var best_h: float = 0.0
	var w_sum: float = 0.0
	var h_sum: float = 0.0
	for seg: Dictionary in ROAD_SEGMENTS:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var ab: Vector2 = b - a
		var len_sq: float = ab.length_squared()
		if len_sq < 0.001:
			continue
		var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var proj: Vector2 = a + ab * t
		var d: float = p.distance_to(proj)
		var half_w: float = float(seg["half_w"])
		var blend_w: float = float(seg["blend_w"])
		if d >= half_w + blend_w:
			continue
		var w: float = 1.0 - _smoothstep01(half_w, half_w + blend_w, d)
		var ts: float = t * t * (3.0 - 2.0 * t)
		var h_seg: float = lerpf(float(seg["ha"]), float(seg["hb"]), ts)
		w_sum += w
		h_sum += h_seg * w
		if w > best_w:
			best_w = w
			best_h = h_seg
	if w_sum <= 0.0001:
		return {"w": 0.0, "h": 0.0}
	return {"w": clampf(best_w, 0.0, 1.0), "h": h_sum / w_sum}


static func _sample_ocean_factor(p: Vector2) -> float:
	# North Sea to the West (x < 0), NW Zwin estuary (y < 0 and x < 7920), and SW bay (x < 720, y in 2160..4800)
	var west_sea: float = 1.0 - _smoothstep01(-320.0, 120.0, p.x)
	var nw_coast_x: float = 1.0 - _smoothstep01(6800.0, 8100.0, p.x)
	var nw_sea: float = (1.0 - _smoothstep01(-360.0, 90.0, p.y)) * nw_coast_x
	var sw_bay_x: float = 1.0 - _smoothstep01(480.0, 740.0, p.x)
	var sw_bay_y: float = _smoothstep01(2120.0, 2320.0, p.y) * (1.0 - _smoothstep01(4200.0, 4950.0, p.y))
	var sw_sea: float = sw_bay_x * sw_bay_y
	return clampf(maxf(west_sea, maxf(nw_sea, sw_sea)), 0.0, 1.0)


static func _sample_wild_height(p: Vector2) -> float:
	# Regional elevation gradient: low Flemish coast in West -> Brabant -> elevated hills in NE/E/SE
	var east_t: float = _smoothstep01(1600.0, 18800.0, p.x)
	var north_high: float = _smoothstep01(4800.0, 8200.0, p.x) * (1.0 - _smoothstep01(1400.0, 3200.0, p.y))
	var south_east_high: float = _smoothstep01(13400.0, 18500.0, p.x) * _smoothstep01(4800.0, 7400.0, p.y)
	var fen_dip: float = (1.0 - _smoothstep01(900.0, 2100.0, p.distance_to(Vector2(12400.0, 4460.0))))

	var macro_base: float = 0.65 + east_t * 2.4 + north_high * 2.5 + south_east_high * 1.4 - fen_dip * 1.35

	var fbm: float = _fbm(p)
	var ridge: float = _ridge_noise(p)
	var fine: float = _vnoise(p.x / 360.0 + 3.7, p.y / 360.0 - 8.2) - 0.5

	# Coastal dunes & rocky headlands near Bruges/Outskirts (x < 5600, y < 3800)
	var dune_mask: float = (1.0 - _smoothstep01(3400.0, 6200.0, p.x)) * (1.0 - _smoothstep01(2800.0, 4600.0, p.y))
	var dune_h: float = 1.5 + fbm * 4.2 + ridge * 2.4 + sin(p.x * 0.0085 + p.y * 0.0065) * 0.65

	# Rolling Flemish hills, forested ridges & Hesbaye escarpment
	var hill_amp: float = lerpf(3.4, 6.2, east_t * 0.65 + north_high * 0.35)
	hill_amp *= (1.0 - fen_dip * 0.72)
	var inland_h: float = macro_base + fbm * hill_amp + ridge * (2.2 + east_t * 2.0) * (1.0 - fen_dip * 0.8) + fine * 0.85

	var h: float = lerpf(inland_h, dune_h, dune_mask * 0.68)

	# Outer horizon mountain/hill rim (N/NE/E/SE borders) for sweeping aerial vistas
	var east_rim: float = _smoothstep01(19200.0, 22400.0, p.x)
	var south_rim: float = _smoothstep01(7400.0, 10400.0, p.y) * _smoothstep01(1400.0, 5600.0, p.x)
	var ne_rim: float = (1.0 - _smoothstep01(-2400.0, 200.0, p.y)) * _smoothstep01(7800.0, 10800.0, p.x)
	var rim_mask: float = clampf(maxf(east_rim, maxf(south_rim, ne_rim)), 0.0, 1.0)
	if rim_mask > 0.001:
		var rim_h: float = 6.0 + ridge * 9.5 + fbm * 4.5
		h += rim_mask * rim_h

	# Dip smoothly below sea level in West/NW North Sea & Zwin bay
	var ocean: float = _sample_ocean_factor(p)
	if ocean > 0.001:
		h = lerpf(h, -1.45, ocean)

	return h


static func sample_height(global_p2d: Vector2) -> float:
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
		if d < REGION_BLEND_DIST:
			var w: float = 1.0 / (d * d + 12.0)
			near_w_sum += w
			near_h_sum += get_region_base_elevation(rid) * w

	# 2. Natural sculpted countryside / dune / mountain / ocean height
	var h: float = _sample_wild_height(global_p2d)

	# 3. Blend smoothly to connector road corridors (C1..C9)
	var road_info: Dictionary = _sample_road_influence(global_p2d)
	var road_w: float = float(road_info["w"])
	var road_h: float = float(road_info["h"])
	if road_w > 0.0001:
		h = lerpf(h, road_h, road_w)

	# 4. Blend smoothly into nearby region borders so terrain meets every city edge without cracks
	if min_reg_dist < REGION_BLEND_DIST and near_w_sum > 0.0:
		var reg_h: float = near_h_sum / near_w_sum
		var reg_blend: float = 1.0 - _smoothstep01(0.0, REGION_BLEND_DIST, min_reg_dist)
		# Keep road grading authoritative on road centerlines; both converge to reg_h at border
		var eff_reg_blend: float = reg_blend * (1.0 - road_w * 0.75)
		h = lerpf(h, reg_h, eff_reg_blend)

	return h


static func sample_terrain_mesh_height(global_p2d: Vector2) -> float:
	## Height function for the continuous borderland terrain mesh:
	## - Outside all 10 regions: exact sample_height(p)
	## - Inside any region rect: smoothly tucked 4cm below the region floor at the border edge
	##   and depressed to region_base_y - 1.25m inward so ZERO grass pokes through cobbles/moats
	##   and ZERO rectangular seam cracks appear at region perimeters.
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		var r: Rect2 = Atlas.get_region_rect(rid)
		if r.has_point(global_p2d):
			var base_y: float = get_region_base_elevation(rid)
			var dx: float = minf(global_p2d.x - r.position.x, r.end.x - global_p2d.x)
			var dy: float = minf(global_p2d.y - r.position.y, r.end.y - global_p2d.y)
			var inward: float = minf(dx, dy)
			var drop_t: float = _smoothstep01(18.0, 120.0, inward)
			return base_y - lerpf(0.05, 1.25, drop_t)

	var h: float = sample_height(global_p2d)

	# Carve shallow canal/river beds under connector water_rects (except under bridges)
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var crect: Rect2 = Rect2(conn["rect"])
		if not crect.grow(140.0).has_point(global_p2d):
			continue
		var on_bridge := false
		for br_var in conn.get("bridge_rects", []):
			if Rect2(br_var).grow(24.0).has_point(global_p2d):
				on_bridge = true
				break
		if on_bridge:
			continue
		for wr_var in conn.get("water_rects", []):
			var wr: Rect2 = Rect2(wr_var)
			var dw: float = _dist_to_rect(global_p2d, wr)
			if dw < 90.0:
				var carve: float = 1.0 - _smoothstep01(0.0, 90.0, dw)
				h -= carve * 0.95
				break

	return h


static func sample_normal(global_p2d: Vector2) -> Vector3:
	var eps_px: float = Atlas.CANONICAL_PX_PER_M
	var hx0: float = sample_height(global_p2d + Vector2(-eps_px, 0.0))
	var hx1: float = sample_height(global_p2d + Vector2(eps_px, 0.0))
	var hz0: float = sample_height(global_p2d + Vector2(0.0, -eps_px))
	var hz1: float = sample_height(global_p2d + Vector2(0.0, eps_px))
	var dh_dx: float = (hx1 - hx0) * 0.5
	var dh_dz: float = (hz1 - hz0) * 0.5
	return Vector3(-dh_dx, 1.0, -dh_dz).normalized()


static func sample_terrain_mesh_normal(global_p2d: Vector2) -> Vector3:
	var eps_px: float = Atlas.CANONICAL_PX_PER_M * 1.5
	var hx0: float = sample_terrain_mesh_height(global_p2d + Vector2(-eps_px, 0.0))
	var hx1: float = sample_terrain_mesh_height(global_p2d + Vector2(eps_px, 0.0))
	var hz0: float = sample_terrain_mesh_height(global_p2d + Vector2(0.0, -eps_px))
	var hz1: float = sample_terrain_mesh_height(global_p2d + Vector2(0.0, eps_px))
	var dh_dx: float = (hx1 - hx0) / 3.0
	var dh_dz: float = (hz1 - hz0) / 3.0
	return Vector3(-dh_dx, 1.0, -dh_dz).normalized()


static func sample_biome_color(global_p2d: Vector2, h: float, normal: Vector3) -> Color:
	# Seabed / tidal flats
	if h < -0.25:
		return Color(0.16, 0.22, 0.24)

	var n_var: float = _vnoise(global_p2d.x / 380.0 + 5.1, global_p2d.y / 380.0 - 3.9)
	# Rich earthy Flemish moss/meadow tones matching region HD2DTerrainSplat grass under ACES
	var meadow := Color(0.28, 0.37, 0.22).lerp(Color(0.21, 0.30, 0.17), n_var)
	var pine_moss := Color(0.19, 0.28, 0.17).lerp(Color(0.15, 0.23, 0.14), n_var)
	var peat := Color(0.22, 0.26, 0.18).lerp(Color(0.17, 0.21, 0.14), n_var)
	var dune_sand := Color(0.50, 0.45, 0.33).lerp(Color(0.41, 0.38, 0.27), n_var)
	var cliff_rock := Color(0.32, 0.31, 0.29).lerp(Color(0.24, 0.23, 0.22), n_var)
	var highland_heather := Color(0.26, 0.29, 0.19)

	# Biome weights
	var dune_w: float = (1.0 - _smoothstep01(2400.0, 5200.0, global_p2d.x)) * (1.0 - _smoothstep01(1800.0, 3600.0, global_p2d.y))
	dune_w *= (1.0 - _smoothstep01(2.2, 4.8, h))
	var fen_w: float = 1.0 - _smoothstep01(800.0, 2100.0, global_p2d.distance_to(Vector2(12400.0, 4460.0)))
	var pine_w: float = clampf(
		_smoothstep01(5800.0, 8800.0, global_p2d.x) * (1.0 - _smoothstep01(2000.0, 3600.0, global_p2d.y))
		+ _smoothstep01(14000.0, 17400.0, global_p2d.x) * _smoothstep01(4800.0, 6800.0, global_p2d.y),
		0.0, 1.0
	)

	var col: Color = meadow
	col = col.lerp(pine_moss, pine_w * 0.80)
	col = col.lerp(peat, fen_w * 0.85)
	col = col.lerp(dune_sand, dune_w * 0.52)

	# High elevation rocky heather tint
	var alt_t: float = _smoothstep01(6.5, 14.0, h)
	col = col.lerp(highland_heather, alt_t * 0.45)

	# Steep slope & cliff rock (normal.y < 0.92 starts rock blend, full weathered limestone by 0.78)
	var slope_t: float = 1.0 - _smoothstep01(0.78, 0.92, normal.y)
	col = col.lerp(cliff_rock, clampf(slope_t, 0.0, 1.0))

	return col
