class_name GhentTerrainMath3D
extends RefCounted

## Single source of truth for ALL heights, River Leie canal geometry, Gravensteen moat,
## stone quays, Sint-Michielsbrug bridge, districts, cobble masks, and surface types on
## the 280m x 280m "Ghent Korenlei & Gravensteen" Full-3D map (X, Z in [-140, +140]).

const HALF_EXTENT := 140.0
const PLAYABLE_EXTENT := 132.0
const WATERLINE_Y := -0.45

# Canonical district centers
const KORENLEI_QUAY_Y := 0.75
const DISTRICT_Y := 0.85
const GRAVENSTEEN_CENTER := Vector2(-56.0, -54.0)
const GRAVENSTEEN_BAILEY_HALF := 16.5
const GRAVENSTEEN_MOAT_OUTER := 23.8
const GRAVENSTEEN_TERRACE_Y := 2.80
const VRIJDAGMARKT_CENTER := Vector2(54.0, -8.0)
const PATERSHOL_CENTER := Vector2(-44.0, 16.0)
const BRIDGE_Z_HALF := 4.5
const BRIDGE_X_HALF := 14.5
const BRIDGE_CREST_Y := 3.10
const LEIE_HALF_WIDTH := 9.0

# Recessed Korenlei River Barge Mooring Basin on west quay (z in [37.5, 54.5])
const BARGE_BASIN_RECT := Rect2(-13.8, 37.5, 9.5, 17.0)

# Winding medieval Flemish road segments: [a: Vector2, b: Vector2, half_width: float]
const ROAD_SEGMENTS := [
	# Sint-Michielsbrug & main east-west guild axis
	[Vector2(-52.0, 0.0), Vector2(46.0, 0.0), 3.6],
	# Korenlei West Quay promenade
	[Vector2(-15.0, -90.0), Vector2(-15.0, 90.0), 4.2],
	# Graslei East Quay promenade
	[Vector2(15.0, -90.0), Vector2(15.0, 90.0), 4.2],
	# Patershol artisan lane & Gravensteen drawbridge approach
	[Vector2(-32.0, 0.0), Vector2(-44.0, 16.0), 2.8],
	[Vector2(-26.0, -54.0), Vector2(-44.0, -54.0), 3.2],
	[Vector2(-22.0, 0.0), Vector2(-26.0, -54.0), 3.0],
	[Vector2(-36.0, 16.0), Vector2(-18.0, 46.0), 2.8],
	# Vrijdagmarkt -> Brabantpoort East Steenweg (continues past archway to horizon hills)
	[Vector2(20.0, 0.0), Vector2(54.0, -8.0), 3.6],
	[Vector2(34.0, 4.0), Vector2(140.0, 4.0), 3.4],
	[Vector2(54.0, -8.0), Vector2(54.0, -48.0), 3.0],
	[Vector2(22.0, -34.0), Vector2(46.0, -48.0), 2.6],
]


static func leie_center_x(z: float) -> float:
	return 4.5 * sin(z * 0.022)


static func _sd_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var denom := ba.dot(ba)
	var h := clampf(pa.dot(ba) / maxf(denom, 0.0001), 0.0, 1.0)
	return (pa - ba * h).length()


static func _sd_box_2d(p: Vector2, b: Vector2) -> float:
	var q := Vector2(absf(p.x), absf(p.y)) - b
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


static func leie_signed_dist(x: float, z: float) -> float:
	var d_riv := absf(x - leie_center_x(z)) - LEIE_HALF_WIDTH
	# Recessed barge basin on Korenlei west bank so moored barge floats at (-10.5, +46.0)
	var bc := BARGE_BASIN_RECT.get_center()
	var bh := BARGE_BASIN_RECT.size * 0.5
	var d_basin := _sd_box_2d(Vector2(x, z) - bc, bh)
	return minf(d_riv, d_basin)


static func moat_signed_dist(x: float, z: float) -> float:
	var d_center := Vector2(x, z) - GRAVENSTEEN_CENTER
	var d_inner := _sd_box_2d(d_center, Vector2(GRAVENSTEEN_BAILEY_HALF, GRAVENSTEEN_BAILEY_HALF))
	var d_outer := _sd_box_2d(d_center, Vector2(GRAVENSTEEN_MOAT_OUTER, GRAVENSTEEN_MOAT_OUTER))
	# Negative inside the moat ring, positive on island or outer ground
	return maxf(-d_inner, d_outer)


static func is_on_bridge(x: float, z: float) -> bool:
	return absf(z) <= BRIDGE_Z_HALF and absf(x - leie_center_x(0.0)) <= BRIDGE_X_HALF


static func bridge_deck_y(x: float) -> float:
	var t := clampf(absf(x - leie_center_x(0.0)) / BRIDGE_X_HALF, 0.0, 1.0)
	# Smooth cosine arch rising from 0.75m at quay to 3.10m at crown (max slope ~15 deg)
	var arch := 0.5 * (1.0 + cos(t * PI))
	return lerpf(KORENLEI_QUAY_Y, BRIDGE_CREST_Y, arch)


static func is_on_drawbridge(x: float, z: float) -> bool:
	return absf(z - GRAVENSTEEN_CENTER.y) <= 2.3 and x >= -40.2 and x <= -30.5


static func drawbridge_deck_y(x: float) -> float:
	var t := clampf((x - (-39.5)) / 8.8, 0.0, 1.0)
	return lerpf(GRAVENSTEEN_TERRACE_Y, DISTRICT_Y, t)


static func is_water_at(x: float, z: float) -> bool:
	if is_on_bridge(x, z) or is_on_drawbridge(x, z):
		return false
	return leie_signed_dist(x, z) < -0.25 or moat_signed_dist(x, z) < -0.25


static func is_water_edge(x: float, z: float) -> bool:
	if is_on_bridge(x, z) or is_on_drawbridge(x, z):
		return false
	var rd := leie_signed_dist(x, z)
	if rd >= -0.6 and rd <= 2.2:
		return true
	var md := moat_signed_dist(x, z)
	return md >= -0.6 and md <= 2.0


static func is_open_water(x: float, z: float) -> bool:
	return leie_signed_dist(x, z) < -1.8 or moat_signed_dist(x, z) < -1.6


static func is_cobble_at(x: float, z: float) -> bool:
	return cobble_signed_dist(x, z) <= 0.4


static func cobble_signed_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var cx := leie_center_x(z)
	# Twin quays along River Leie (x in [cx - 34, cx - 9] and [cx + 9, cx + 34])
	var d_koren := _sd_box_2d(Vector2(x - (cx - 21.5), z), Vector2(12.5, 92.0))
	var d_gras := _sd_box_2d(Vector2(x - (cx + 21.5), z), Vector2(12.5, 92.0))
	# Vrijdagmarkt Grand Square
	var d_markt := _sd_box_2d(p - VRIJDAGMARKT_CENTER, Vector2(21.0, 17.5))
	# Patershol Artisan Quarter
	var d_pater := _sd_box_2d(p - PATERSHOL_CENTER, Vector2(16.0, 14.0))
	# Gravensteen Bailey Courtyard
	var d_bailey := _sd_box_2d(p - GRAVENSTEEN_CENTER, Vector2(GRAVENSTEEN_BAILEY_HALF - 0.6, GRAVENSTEEN_BAILEY_HALF - 0.6))
	# St. Nicholas Church Yard
	var d_church := _sd_box_2d(p - Vector2(46.0, -48.0), Vector2(15.0, 12.0))
	# Brabantpoort East Steenweg (formal cobbles end around x=+96, gravel highroad continues to +140)
	var d_road := _sd_segment_2d(p, Vector2(32.0, 4.0), Vector2(96.0, 4.0)) - 3.8
	# Bridge & Patershol approaches
	var d_br := _sd_segment_2d(p, Vector2(-34.0, 0.0), Vector2(36.0, 0.0)) - 4.0
	var d_db := _sd_segment_2d(p, Vector2(-31.0, -54.0), Vector2(-18.0, -54.0)) - 3.2
	return minf(
		minf(minf(d_koren, d_gras), minf(d_markt, d_pater)),
		minf(minf(d_bailey, d_church), minf(d_road, minf(d_br, d_db)))
	)


static func road_signed_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := 9999.0
	for seg in ROAD_SEGMENTS:
		var d := _sd_segment_2d(p, seg[0] as Vector2, seg[1] as Vector2) - float(seg[2])
		if d < best:
			best = d
	return best


static func sample_height(x: float, z: float) -> float:
	return sample_ground_y(x, z)


static func sample_ground_y(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var cx := leie_center_x(z)

	# Gentle Flemish meadow base around city outskirts
	var h := 0.85 + 0.14 * sin(x * 0.032) * cos(z * 0.028)

	# Flatten city core districts cleanly
	var city_d := _sd_box_2d(p, Vector2(96.0, 86.0))
	var w_city := 1.0 - smoothstep(0.0, 20.0, maxf(city_d, 0.0))
	h = lerpf(h, DISTRICT_Y, w_city)

	# Subtle outer Brabant meadow rise near corners (keeps edges grounded & lush)
	var corner_r := maxf(absf(x), absf(z))
	if corner_r > 106.0:
		var ct := smoothstep(106.0, 140.0, corner_r)
		h += ct * (1.2 + 0.9 * sin(x * 0.045 + z * 0.038))

	# Twin Stone Quays slightly stepped down near River Leie (y = +0.75m)
	var q_dist := absf(x - cx) - 34.0
	if q_dist < 4.0 and absf(z) < 96.0:
		var w_quay := 1.0 - smoothstep(-2.0, 4.0, q_dist)
		h = lerpf(h, KORENLEI_QUAY_Y, w_quay)

	# Gravensteen Keep elevated terrace (y = +2.80m inside bailey)
	var bd := _sd_box_2d(p - GRAVENSTEEN_CENTER, Vector2(GRAVENSTEEN_BAILEY_HALF - 0.5, GRAVENSTEEN_BAILEY_HALF - 0.5))
	var w_bailey := 1.0 - smoothstep(-0.6, 1.4, bd)
	h = lerpf(h, GRAVENSTEEN_TERRACE_Y, w_bailey)

	# Carve River Leie canal sharply along quay embankment walls
	var rd := leie_signed_dist(x, z)
	if rd < 1.6:
		var bank_t := smoothstep(-1.8, 1.2, rd)
		h = lerpf(-2.15, h, bank_t)

	# Carve Gravensteen Moat cleanly around the fortress island
	var md := moat_signed_dist(x, z)
	if md < 1.6:
		var mb_t := smoothstep(-1.5, 1.3, md)
		h = lerpf(-1.95, h, mb_t)

	return h


static func sample_ground_normal(x: float, z: float, eps: float = 0.65) -> Vector3:
	var hl := sample_ground_y(x - eps, z)
	var hr := sample_ground_y(x + eps, z)
	var hd := sample_ground_y(x, z - eps)
	var hu := sample_ground_y(x, z + eps)
	var n := Vector3(hl - hr, 2.0 * eps, hd - hu)
	return n.normalized() if n.length_squared() > 0.0001 else Vector3.UP


static func sample_surface_type(pos: Vector3) -> String:
	if is_on_drawbridge(pos.x, pos.z):
		return "wood"
	if is_on_bridge(pos.x, pos.z):
		return "stone"
	if is_water_at(pos.x, pos.z) and pos.y < WATERLINE_Y + 0.14:
		return "water"
	if is_cobble_at(pos.x, pos.z):
		return "stone"
	if road_signed_dist(pos.x, pos.z) < 0.8:
		return "dirt"
	return "grass"


static func get_road_segments() -> Array:
	return ROAD_SEGMENTS


static func get_district_name(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	if _sd_box_2d(p - GRAVENSTEEN_CENTER, Vector2(GRAVENSTEEN_MOAT_OUTER + 4.0, GRAVENSTEEN_MOAT_OUTER + 4.0)) <= 0.0:
		return "Gravensteen Keep"
	if absf(pos.z) <= 6.5 and absf(pos.x - leie_center_x(0.0)) <= 16.0:
		return "Sint-Michielsbrug"
	if _sd_box_2d(p - VRIJDAGMARKT_CENTER, Vector2(24.0, 20.0)) <= 0.0:
		return "Vrijdagmarkt"
	if _sd_box_2d(p - PATERSHOL_CENTER, Vector2(19.0, 17.0)) <= 0.0:
		return "Patershol"
	if pos.x >= 78.0 and absf(pos.z - 4.0) <= 22.0:
		return "Brabantpoort"
	var cx := leie_center_x(pos.z)
	if absf(pos.x - cx) <= 36.0:
		return "Korenlei Quay" if pos.x < cx else "Graslei Quay"
	return "Ghent Outskirts"


static func is_foliage_excluded(x: float, z: float) -> bool:
	if leie_signed_dist(x, z) < 2.5:
		return true
	if moat_signed_dist(x, z) < 2.2:
		return true
	if cobble_signed_dist(x, z) < 2.4:
		return true
	if road_signed_dist(x, z) < 3.4:
		return true
	var p := Vector2(x, z)
	if _sd_box_2d(p - GRAVENSTEEN_CENTER, Vector2(GRAVENSTEEN_BAILEY_HALF + 2.0, GRAVENSTEEN_BAILEY_HALF + 2.0)) < 0.0:
		return true
	if x > 76.0 and absf(z - 4.0) < 12.0:
		return true
	return false


static func is_woodland(x: float, z: float) -> bool:
	return maxf(absf(x), absf(z)) > 104.0 and not is_foliage_excluded(x, z)


static func get_wheat_rects() -> Array[Rect2]:
	return []


static func sample_horizon_hill_y(x: float, z: float) -> float:
	var cheb := maxf(absf(x), absf(z))
	var t := clampf((cheb - 142.0) / 220.0, 0.0, 1.0)
	var edge_blend := smoothstep(0.0, 0.30, t)
	var r_dip := 1.0 - exp(-pow(leie_signed_dist(x, z) / 20.0, 2.0)) * 0.72
	var hills := (
		9.0
		+ sin(x * 0.015 + 0.3) * cos(z * 0.013 - 0.6) * 11.0
		+ sin(x * 0.032 - z * 0.025) * 4.5
	) * r_dip
	var inner_y := clampf(sample_ground_y(clampf(x, -140.0, 140.0), clampf(z, -140.0, 140.0)) - 0.25, -1.6, 5.0)
	return lerpf(inner_y, hills + 2.5, edge_blend)
