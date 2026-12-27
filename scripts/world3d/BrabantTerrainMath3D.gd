class_name BrabantTerrainMath3D
extends RefCounted

## Single source of truth for ALL terrain height, river, millrace, road, and district
## geometry on the 384m x 384m "Brabant Mill-Weir & Reed-Fens" flagship 3D map.
## Shared by BrabantFensBuilder3D, terrain/water shaders, foliage scatterers,
## NPC/quest actors, and interior/physics systems so every prop snaps cleanly.

const HALF_EXTENT := 192.0
const PLAYABLE_EXTENT := 182.0
const WATERLINE_Y := -0.50

# Canonical district centers & radii
const FENS_CENTER := Vector2(-62.0, 88.0)
const HOMESTEAD_CENTER := Vector2(-58.0, 14.0)
const CROSSROADS_CENTER := Vector2(34.0, 10.0)
const BASTION_CENTER := Vector2(64.0, -84.0)
const QUAY_CENTER := Vector2(38.0, -84.0)
const PASTURE_CENTER := Vector2(-90.0, -82.0)
const RIDGE_CENTER := Vector2(102.0, 86.0)

# Curving West Millrace loop branching from the river -> water-mill wheel -> rejoining river
const MILLRACE_HALF_WIDTH := 2.8
const MILLRACE_POINTS: Array[Vector2] = [
	Vector2(6.2, -22.0),
	Vector2(-4.0, -22.0),
	Vector2(-22.0, -14.0),
	Vector2(-38.0, -1.5),
	Vector2(-45.5, 14.0),
	Vector2(-38.5, 31.5),
	Vector2(-22.5, 44.5),
	Vector2(-6.0, 52.0),
]

# Winding cobble/dirt road network segments: [a: Vector2, b: Vector2, half_width: float]
const ROAD_SEGMENTS := [
	# Route 1: West Ghent Road -> Mill Island -> Mill Causeway -> Stone Bridge -> Crossroads -> East Steenweg -> East Hills
	[Vector2(-190.0, 20.0), Vector2(-152.0, 16.0), 2.0],
	[Vector2(-152.0, 16.0), Vector2(-104.0, 14.0), 2.1],
	[Vector2(-104.0, 14.0), Vector2(-54.0, 14.0), 2.2],
	[Vector2(-54.0, 14.0), Vector2(-24.0, 10.0), 2.3],
	[Vector2(-24.0, 10.0), Vector2(1.0, 6.0), 2.4],
	[Vector2(1.0, 6.0), Vector2(32.0, 10.0), 2.6],
	[Vector2(32.0, 10.0), Vector2(72.0, 10.0), 2.5],
	[Vector2(72.0, 10.0), Vector2(120.0, 10.0), 2.3],
	[Vector2(120.0, 10.0), Vector2(158.0, 14.0), 2.2],
	[Vector2(158.0, 14.0), Vector2(190.0, 20.0), 2.1],
	# Route 2: Crossroads -> North Quarry/Bastion Road -> Bastion Approach
	[Vector2(32.0, 10.0), Vector2(44.0, -14.0), 2.3],
	[Vector2(44.0, -14.0), Vector2(52.0, -34.0), 2.4],
	[Vector2(52.0, -34.0), Vector2(48.0, -52.0), 2.2],
	[Vector2(48.0, -52.0), Vector2(54.0, -64.0), 2.2],
	[Vector2(54.0, -64.0), Vector2(60.0, -76.0), 2.2],
	# Quay spur from toll gate to Blood-Barge Quay
	[Vector2(46.0, -58.0), Vector2(38.0, -74.0), 2.0],
	[Vector2(38.0, -74.0), Vector2(38.0, -84.0), 2.2],
	# Route 3: Crossroads -> SE Ridge Road -> St. Dymphna's Ridge
	[Vector2(32.0, 10.0), Vector2(52.0, 34.0), 2.2],
	[Vector2(52.0, 34.0), Vector2(76.0, 54.0), 2.2],
	[Vector2(76.0, 54.0), Vector2(96.0, 78.0), 2.1],
	[Vector2(96.0, 78.0), Vector2(102.0, 86.0), 2.2],
	# Route 4: Mill Island -> NW Pasture Track -> Noble Pasture
	[Vector2(-54.0, 14.0), Vector2(-68.0, -16.0), 2.1],
	[Vector2(-68.0, -16.0), Vector2(-82.0, -46.0), 2.0],
	[Vector2(-82.0, -46.0), Vector2(-90.0, -82.0), 2.1],
	# Route 5: Mill Island -> SW Fen Track -> Smuggler's Quay
	[Vector2(-54.0, 14.0), Vector2(-58.0, 42.0), 2.1],
	[Vector2(-58.0, 42.0), Vector2(-58.0, 62.0), 2.0],
	[Vector2(-58.0, 62.0), Vector2(-56.0, 88.0), 2.1],
]

# Golden wheat crop rectangles on the Homestead Island (shared by terrain shader & foliage)
static func get_wheat_rects() -> Array[Rect2]:
	return [
		Rect2(-77.0, 29.0, 19.0, 14.0),
		Rect2(-106.0, 12.0, 15.0, 16.0),
	]


static func river_center_x(z: float) -> float:
	return -0.42 * z + 14.0 * sin(z * 0.019) + 2.0


static func river_half_width(z: float) -> float:
	# Base 7.2m, widening smoothly to 15.5m in the SW Reed-Fens estuary (z in [64, 120]),
	# and narrowing slightly to 5.8m at the Weir throat (z ≈ -84).
	var estuary_in := smoothstep(30.0, 66.0, z)
	var estuary_out := 1.0 - smoothstep(118.0, 156.0, z)
	var estuary_bump := estuary_in * estuary_out * 8.3
	var weir_pinch := exp(-pow((z + 84.0) / 24.0, 2.0)) * 1.4
	return 7.2 + estuary_bump - weir_pinch


static func river_signed_dist(x: float, z: float) -> float:
	return absf(x - river_center_x(z)) - river_half_width(z)


static func _sd_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var denom := ba.dot(ba)
	var h := clampf(pa.dot(ba) / maxf(denom, 0.0001), 0.0, 1.0)
	return (pa - ba * h).length()


static func _sd_round_box_2d(p: Vector2, b: Vector2, r: float) -> float:
	var q := Vector2(absf(p.x), absf(p.y)) - b + Vector2(r, r)
	return minf(maxf(q.x, q.y), 0.0) + Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() - r


static func millrace_signed_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := 9999.0
	for i in range(MILLRACE_POINTS.size() - 1):
		var d := _sd_segment_2d(p, MILLRACE_POINTS[i], MILLRACE_POINTS[i + 1])
		if d < best:
			best = d
	return best - MILLRACE_HALF_WIDTH


static func is_on_stone_bridge(x: float, z: float) -> bool:
	return absf(z - 6.0) < 3.6 and absf(x - river_center_x(6.0)) < 11.5


static func is_on_mill_footbridge(x: float, z: float) -> bool:
	return absf(z - 10.0) < 3.4 and x >= -48.0 and x <= -42.0


static func is_in_water_xz(x: float, z: float) -> bool:
	if is_on_stone_bridge(x, z) or is_on_mill_footbridge(x, z):
		return false
	return river_signed_dist(x, z) < -0.6 or millrace_signed_dist(x, z) < -0.5


static func is_in_water_3d(pos: Vector3) -> bool:
	return pos.y < WATERLINE_Y + 0.14 and is_in_water_xz(pos.x, pos.z)


static func sample_ground_y(x: float, z: float) -> float:
	# Gentle Flanders base meadow undulation
	var h := 0.45 + 0.25 * sin(x * 0.024) * cos(z * 0.022)
	var p := Vector2(x, z)

	# Tier 1 — SW Reed-Fens (-62, +88): flattened to +0.45m (r = 24m)
	var d_fens := p.distance_to(FENS_CENTER)
	var w_fens := 1.0 - smoothstep(24.0, 44.0, d_fens)
	h = lerpf(h, 0.45, w_fens)

	# Tier 2 — Brabant Water-Mill Homestead Island (-58, +14): flattened to +0.95m (r = 38m)
	var d_home := p.distance_to(HOMESTEAD_CENTER)
	var w_home := 1.0 - smoothstep(38.0, 56.0, d_home)
	h = lerpf(h, 0.95, w_home)

	# Tier 3 — Mill-Weir Crossroads Hamlet (+34, +10): flattened to +1.55m (r = 34m)
	var d_cross := p.distance_to(CROSSROADS_CENTER)
	var w_cross := 1.0 - smoothstep(34.0, 52.0, d_cross)
	h = lerpf(h, 1.55, w_cross)

	# Quarry & Warehouse Yard apron (+52, -34) -> gently terraced at +1.55m so crane & toll road sit flat
	var d_quarry := _sd_round_box_2d(p - Vector2(50.0, -40.0), Vector2(14.0, 18.0), 4.0)
	var w_quarry := 1.0 - smoothstep(0.0, 14.0, maxf(d_quarry, 0.0))
	h = lerpf(h, 1.55, w_quarry)

	# Tier 4 — Inquisitor Weir-Bastion Cliff (+64, -84): dramatic +4.60m plateau
	# Tapering sharply toward the Blood-Barge Quay (+38, -84) at +0.90m!
	var d_bastion := _sd_round_box_2d(p - Vector2(68.0, -86.0), Vector2(18.0, 18.0), 5.5)
	var w_bastion := 1.0 - smoothstep(0.0, 11.5, maxf(d_bastion, 0.0))
	h = lerpf(h, 4.60, w_bastion)

	var d_quay := _sd_round_box_2d(p - Vector2(36.0, -84.0), Vector2(6.5, 11.0), 2.5)
	var w_quay := 1.0 - smoothstep(0.0, 6.0, maxf(d_quay, 0.0))
	h = lerpf(h, 0.90, w_quay)

	# Tier 5A — NW Noble Pasture Knoll (-90, -82): scenic +5.20m hill (r = 26m)
	var d_pasture := p.distance_to(PASTURE_CENTER)
	var w_pasture := 1.0 - smoothstep(26.0, 48.0, d_pasture)
	h = lerpf(h, 5.20, w_pasture)

	# Tier 5B — SE St. Dymphna's Church & Windmill Ridge (+102, +86): iconic +9.60m plateau (r = 28m)
	var d_ridge := p.distance_to(RIDGE_CENTER)
	var w_ridge := 1.0 - smoothstep(28.0, 56.0, d_ridge)
	h = lerpf(h, 9.60, w_ridge)

	# River & Millrace Carving: smooth banks over 5.5m (river) and 4.0m (millrace)
	var rd := river_signed_dist(x, z)
	if rd < 5.5:
		var bank_t := smoothstep(-1.4, 5.5, rd)
		var bed_y := -2.30
		h = lerpf(bed_y, h, bank_t)

	var md := millrace_signed_dist(x, z)
	if md < 4.0:
		var mb_t := smoothstep(-1.0, 4.0, md)
		var m_bed_y := -1.55
		h = lerpf(m_bed_y, h, mb_t)

	return h


static func sample_ground_normal(x: float, z: float, eps: float = 0.6) -> Vector3:
	var hl := sample_ground_y(x - eps, z)
	var hr := sample_ground_y(x + eps, z)
	var hd := sample_ground_y(x, z - eps)
	var hu := sample_ground_y(x, z + eps)
	var n := Vector3(hl - hr, 2.0 * eps, hd - hu)
	return n.normalized() if n.length_squared() > 0.0001 else Vector3.UP


static func road_signed_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := 9999.0
	for seg in ROAD_SEGMENTS:
		var d := _sd_segment_2d(p, seg[0] as Vector2, seg[1] as Vector2) - float(seg[2])
		if d < best:
			best = d
	# Packed earth / ash clearings under Campfire & Ropewalk Mooring Post
	best = minf(best, p.distance_to(Vector2(18.0, 30.0)) - 3.6)
	best = minf(best, p.distance_to(Vector2(12.0, 22.0)) - 2.4)
	return best


static func cobble_signed_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d_sq := _sd_round_box_2d(p - Vector2(33.5, 9.5), Vector2(16.5, 13.5), 4.0)
	var d_bridge_e := _sd_round_box_2d(p - Vector2(13.5, 7.5), Vector2(8.0, 2.6), 1.0)
	var d_bridge_w := _sd_round_box_2d(p - Vector2(-11.0, 8.2), Vector2(7.0, 2.5), 1.0)
	var d_quay := _sd_round_box_2d(p - Vector2(37.5, -84.0), Vector2(5.5, 9.0), 1.5)
	var d_bastion := _sd_round_box_2d(p - Vector2(64.0, -84.0), Vector2(14.5, 13.0), 2.5)
	var d_church := _sd_round_box_2d(p - Vector2(102.0, 86.0), Vector2(10.0, 9.0), 3.0)
	return minf(minf(minf(d_sq, d_bridge_e), minf(d_bridge_w, d_quay)), minf(d_bastion, d_church))


static func is_foliage_excluded(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if river_signed_dist(x, z) < 2.4:
		return true
	if millrace_signed_dist(x, z) < 2.0:
		return true
	if road_signed_dist(x, z) < 3.8:
		return true
	if cobble_signed_dist(x, z) < 1.2:
		return true
	if p.distance_to(CROSSROADS_CENTER) < 24.0:
		return true
	if p.distance_to(HOMESTEAD_CENTER) < 26.0:
		return true
	if p.distance_to(BASTION_CENTER) < 26.0:
		return true
	if p.distance_to(RIDGE_CENTER) < 22.0:
		return true
	if p.distance_to(FENS_CENTER) < 14.0:
		return true
	if p.distance_to(Vector2(50.0, -40.0)) < 18.0:
		return true
	# Keep interactive props & border archways clear of tall grass and flowers
	if p.distance_to(Vector2(18.0, 30.0)) < 5.0:
		return true
	if p.distance_to(Vector2(12.0, 22.0)) < 3.8:
		return true
	if p.distance_to(Vector2(122.0, 10.0)) < 6.2:
		return true
	if p.distance_to(Vector2(-104.0, 14.0)) < 6.2:
		return true
	return false


static func is_water_edge(x: float, z: float) -> bool:
	if is_on_stone_bridge(x, z) or is_on_mill_footbridge(x, z):
		return false
	var rd := river_signed_dist(x, z)
	if rd >= -1.2 and rd <= 3.4:
		return true
	var md := millrace_signed_dist(x, z)
	return md >= -0.9 and md <= 2.4


static func is_open_water(x: float, z: float) -> bool:
	return river_signed_dist(x, z) < -2.2 and z > 25.0


static func is_woodland(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if p.length() < 95.0:
		return false
	if p.distance_to(PASTURE_CENTER) < 36.0:
		return false
	if p.distance_to(RIDGE_CENTER) < 38.0:
		return false
	if river_signed_dist(x, z) < 6.0:
		return false
	return true


static func sample_surface_type(x: float, z: float) -> String:
	if is_on_stone_bridge(x, z) or cobble_signed_dist(x, z) < 0.6:
		return "cobble"
	if road_signed_dist(x, z) < 0.8 or is_on_mill_footbridge(x, z):
		return "dirt"
	return "grass"


static func sample_horizon_hill_y(x: float, z: float) -> float:
	# Smooth seamless rolling Flanders hills beyond the 384m x 384m playable square
	var cheb := maxf(absf(x), absf(z))
	var t := clampf((cheb - 196.0) / 280.0, 0.0, 1.0)
	var edge_blend := smoothstep(0.0, 0.28, t)
	var ang := atan2(z, x)
	var r_dip := 1.0 - exp(-pow(river_signed_dist(x, z) / 22.0, 2.0)) * 0.72
	var hills := (
		14.0
		+ sin(x * 0.012 + 0.4) * cos(z * 0.011 - 0.5) * 16.0
		+ sin(x * 0.026 - z * 0.021) * 6.5
		+ cos(ang * 4.0 + 0.8) * 5.2
	) * r_dip
	var inner_y := clampf(sample_ground_y(clampf(x, -192.0, 192.0), clampf(z, -192.0, 192.0)) - 0.35, -1.8, 12.0)
	return lerpf(inner_y, hills + 4.0, edge_blend)
