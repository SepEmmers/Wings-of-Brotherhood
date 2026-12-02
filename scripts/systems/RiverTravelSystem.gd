class_name RiverTravelSystem
extends RefCounted

## Real-Time Physical & Visual River Barge Travel Across the Unified Open World.
## Connects 6 bridge-free Flemish, Brabant & Meuse waterway landings along one
## continuous navigable river polyline:
##   0: Port of Bruges (Zwin Harbor Quay)
##   1: Bruges City (South Moat Wharf)
##   2: Ghent (Korenlei River Landing)
##   3: Brabant Reed-Fens (Mill Weir Pier)
##   4: Louvain (Dijle Vismarkt Quay)
##   5: Meuse Crossroads (Toll-Bridge Landing)
##
## Players physically hop onto the 3D timber barge deck, remain visibly standing
## beside Bargemaster Hendrik while sailing in real time across the open-world
## river system (with WorldStreamManager streaming regions seamlessly — zero
## teleport cuts!), and physically hop off onto the destination pier.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")

const PHASE_BOARD_HOP := 0
const PHASE_SAILING := 1
const PHASE_DISEMBARK_HOP := 2

const BASE_SAIL_SPEED_PX := 360.0
const BOOST_SAIL_SPEED_PX := 860.0
const HOP_DUR := 0.36

const PIERS: Array[Dictionary] = [
	{
		"idx": 0,
		"rid": "bruges",
		"name": "Port of Bruges — Zwin Harbor Quay",
		"short_name": "Port of Bruges",
		"pier_local": Vector2(268.0, 720.0),
		"dock_local": Vector2(148.0, 720.0),
		"depart_dir": Vector2(0.0, -1.0),
		"facing": Vector2.RIGHT,
		"water_y_offset": -0.78,
		"book1_accessible": true,
	},
	{
		"idx": 1,
		"rid": "bruges_city",
		"name": "Bruges — South Gate Canal Wharf",
		"short_name": "Bruges City",
		"pier_local": Vector2(1304.0, 2198.0),
		"dock_local": Vector2(1280.0, 2316.0),
		"depart_dir": Vector2(1.0, 0.0),
		"facing": Vector2.RIGHT,
		"water_y_offset": -1.18,
		"book1_accessible": true,
	},
	{
		"idx": 2,
		"rid": "ghent_city",
		"name": "Ghent — Korenlei River Landing",
		"short_name": "Ghent (Korenlei)",
		"pier_local": Vector2(2572.0, 1940.0),
		"dock_local": Vector2(2680.0, 1940.0),
		"depart_dir": Vector2(0.0, 1.0),
		"facing": Vector2.LEFT,
		"water_y_offset": -0.82,
		"book1_accessible": false,
	},
	{
		"idx": 3,
		"rid": "brabant_fens",
		"name": "Brabant Reed-Fens — Mill Weir Pier",
		"short_name": "Brabant Reed-Fens",
		"pier_local": Vector2(174.0, 708.0),
		"dock_local": Vector2(88.0, 708.0),
		"depart_dir": Vector2(0.0, 1.0),
		"facing": Vector2.RIGHT,
		"water_y_offset": -0.78,
		"book1_accessible": false,
	},
	{
		"idx": 4,
		"rid": "louvain",
		"name": "Louvain — Dijle Vismarkt Quay",
		"short_name": "Louvain (Dijle)",
		"pier_local": Vector2(582.0, 856.0),
		"dock_local": Vector2(512.0, 856.0),
		"depart_dir": Vector2(0.0, 1.0),
		"facing": Vector2.RIGHT,
		"water_y_offset": -0.80,
		"book1_accessible": false,
	},
	{
		"idx": 5,
		"rid": "meuse_crossroads",
		"name": "Meuse Crossroads — Toll-Bridge Landing",
		"short_name": "Meuse Crossroads",
		"pier_local": Vector2(1002.0, 980.0),
		"dock_local": Vector2(1124.0, 980.0),
		"depart_dir": Vector2(0.0, 1.0),
		"facing": Vector2.LEFT,
		"water_y_offset": -0.82,
		"book1_accessible": false,
	},
]

# Continuous interconnected open-world river legs (global 2D coordinates)
# Leg k connects PIERS[k] -> PIERS[k + 1] along real canals, moats, fens & borderland rivers.
const RIVER_LEGS: Array[Array] = [
	# Leg 0: Port of Bruges (868, 3240) -> clear west of De Zwaan hull (768) -> C1 Canal -> Bruges South Gate Wharf (1260, 2310)
	[
		Vector2(868.0, 3240.0),
		Vector2(768.0, 3180.0),
		Vector2(768.0, 2310.0),
		Vector2(1260.0, 2310.0),
	],
	# Leg 1: Bruges South Gate Wharf (1260, 2310) -> C1/C2 Drawbridges -> C3 Grand Canal -> Ghent West Watergate (Rabot) -> West Canal -> Kraanlei -> Korenlei (7720, 4820)
	[
		Vector2(1260.0, 2310.0),
		Vector2(3010.0, 2310.0),
		Vector2(3010.0, 4212.0),
		Vector2(5040.0, 4212.0),
		Vector2(7520.0, 4212.0),
		Vector2(7720.0, 4212.0),
		Vector2(7720.0, 4820.0),
	],
	# Leg 2: Ghent Korenlei (7720, 4820) -> Brabant Reed-Fens Pier (11608, 4458)
	[
		Vector2(7720.0, 4820.0),
		Vector2(7720.0, 4250.0),
		Vector2(10800.0, 4250.0),
		Vector2(10800.0, 4920.0),
		Vector2(11608.0, 4920.0),
		Vector2(11608.0, 4458.0),
	],
	# Leg 3: Brabant Reed-Fens Pier (11608, 4458) -> Louvain Dijle Vismarkt (14912, 4276)
	[
		Vector2(11608.0, 4458.0),
		Vector2(11608.0, 4920.0),
		Vector2(14040.0, 4920.0),
		Vector2(14040.0, 4276.0),
		Vector2(14912.0, 4276.0),
	],
	# Leg 4: Louvain Dijle Vismarkt (14912, 4276) -> Meuse Crossroads Landing (18394, 7192)
	[
		Vector2(14912.0, 4276.0),
		Vector2(14896.0, 5520.0),
		Vector2(14896.0, 7192.0),
		Vector2(18394.0, 7192.0),
	],
]

static var voyage: Dictionary = {
	"active": false,
	"phase": PHASE_BOARD_HOP,
	"t": 0.0,
	"origin_rid": "",
	"dest_rid": "",
	"origin_pier_2d": Vector2.ZERO,
	"dest_pier_2d": Vector2.ZERO,
	"path": [],
	"cum_len": [],
	"total_len": 1.0,
	"dist": 0.0,
	"cur_global_2d": Vector2.ZERO,
	"boy_global_2d": Vector2.ZERO,
	"hop_height_m": 0.0,
	"dir_2d": Vector2.DOWN,
	"water_y": -0.32,
	"director": null,
}


static func get_pier_for_region(rid: String) -> Dictionary:
	for p: Dictionary in PIERS:
		if String(p["rid"]) == rid:
			return p
	return {}


static func is_voyage_active() -> bool:
	return bool(voyage.get("active", false))


static func is_internal_transition() -> bool:
	return false


static func cancel_voyage(director_override: Node = null) -> void:
	var was_active: bool = bool(voyage.get("active", false))
	var dir_ref = director_override if director_override != null else voyage.get("director")
	voyage["active"] = false
	voyage["phase"] = PHASE_BOARD_HOP
	voyage["t"] = 0.0
	voyage["hop_height_m"] = 0.0
	voyage["director"] = null
	if was_active and dir_ref != null and is_instance_valid(dir_ref):
		var p = dir_ref.get("player")
		if p != null and is_instance_valid(p):
			p.cutscene_hidden = false
			p.visible = true
			p.can_move = true
			p.collision_layer = 1
			p.collision_mask = 1
			p.z_index = 10


static func ensure_pier_registered(region_node: Node2D, rid: String) -> void:
	if region_node == null or not is_instance_valid(region_node):
		return
	var pier := get_pier_for_region(rid)
	if pier.is_empty():
		return
	var inters = region_node.get("interactables")
	if not (inters is Array):
		return
	var pid := "river_barge_%s" % rid
	for item in inters:
		if item is Dictionary and String((item as Dictionary).get("id", "")) == pid:
			return
	var region_ref: Node2D = region_node
	(inters as Array).append({
		"id": pid,
		"name": "River Barge — %s" % String(pier["short_name"]),
		"pos": Vector2(pier["pier_local"]),
		"radius": 82.0,
		"callback": func(): on_interact_pier(region_ref, rid),
	})


static func _is_dest_unlocked(dest_pier: Dictionary) -> bool:
	if GameState.book2_started or GameState.free_travel_unlocked:
		return true
	return bool(dest_pier.get("book1_accessible", false))


static func on_interact_pier(region_node: Node2D, origin_rid: String) -> void:
	if is_voyage_active():
		return
	if region_node == null or not is_instance_valid(region_node):
		return
	var ui = region_node.get("ui")
	var director = region_node.get("director")
	if ui == null:
		return

	var choices: Array = []
	for p: Dictionary in PIERS:
		var drid: String = String(p["rid"])
		if drid == origin_rid:
			continue
		if not _is_dest_unlocked(p):
			continue
		var dest_copy: Dictionary = p
		choices.append({
			"label": "Sail to %s" % String(p["name"]),
			"callback": func(): start_voyage(director, origin_rid, String(dest_copy["rid"])),
			"reply": [],
		})
	choices.append({
		"label": "Stay on the quay",
		"reply": [],
	})

	var greet := "Bargemaster Willem taps the brass river-bell by the gunwale. \"Step aboard, %s — the canals and rivers are open. Which landing shall we sail to?\"" % GameState.player_name
	ui.show_dialogue([
		{
			"speaker": "Bargemaster Willem",
			"portrait": "portrait_shipmaster.png",
			"text": greet,
			"choices": choices,
		}
	])


static func _smooth_corners(raw_pts: Array[Vector2], fillet_px: float = 72.0) -> Array[Vector2]:
	if raw_pts.size() < 3:
		return raw_pts
	var out: Array[Vector2] = [raw_pts[0]]
	for i in range(1, raw_pts.size() - 1):
		var prev_p: Vector2 = raw_pts[i - 1]
		var cur_p: Vector2 = raw_pts[i]
		var next_p: Vector2 = raw_pts[i + 1]
		var v_in: Vector2 = cur_p - prev_p
		var v_out: Vector2 = next_p - cur_p
		var l_in: float = v_in.length()
		var l_out: float = v_out.length()
		if l_in < 16.0 or l_out < 16.0:
			out.append(cur_p)
			continue
		var d_in: Vector2 = v_in / l_in
		var d_out: Vector2 = v_out / l_out
		if d_in.dot(d_out) > 0.96:
			out.append(cur_p)
			continue
		var r: float = minf(fillet_px, minf(l_in * 0.36, l_out * 0.36))
		var p_start: Vector2 = cur_p - d_in * r
		var p_end: Vector2 = cur_p + d_out * r
		for s in range(5):
			var t: float = float(s) / 4.0
			var omt: float = 1.0 - t
			var q: Vector2 = omt * omt * p_start + 2.0 * omt * t * cur_p + t * t * p_end
			if out[out.size() - 1].distance_squared_to(q) > 4.0:
				out.append(q)
	if out[out.size() - 1].distance_squared_to(raw_pts[raw_pts.size() - 1]) > 4.0:
		out.append(raw_pts[raw_pts.size() - 1])
	return out


static func _build_river_path(orig_idx: int, dest_idx: int) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	if orig_idx == dest_idx:
		return pts
	if orig_idx < dest_idx:
		for k in range(orig_idx, dest_idx):
			var leg: Array = RIVER_LEGS[k]
			for j in range(leg.size()):
				var v := Vector2(leg[j])
				if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(v) > 4.0:
					pts.append(v)
	else:
		for k in range(orig_idx - 1, dest_idx - 1, -1):
			var leg: Array = RIVER_LEGS[k]
			for j in range(leg.size() - 1, -1, -1):
				var v := Vector2(leg[j])
				if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(v) > 4.0:
					pts.append(v)
	return _smooth_corners(pts, 72.0)


static func _sample_path(path: Array, cum_len: Array, dist_px: float) -> Dictionary:
	if path.is_empty():
		return {"pos": Vector2.ZERO, "dir": Vector2.RIGHT}
	if path.size() == 1:
		return {"pos": Vector2(path[0]), "dir": Vector2.RIGHT}
	var total: float = float(cum_len[cum_len.size() - 1])
	var d: float = clampf(dist_px, 0.0, total)
	for i in range(1, path.size()):
		if d <= float(cum_len[i]) or i == path.size() - 1:
			var seg_len: float = maxf(0.001, float(cum_len[i]) - float(cum_len[i - 1]))
			var frac: float = clampf((d - float(cum_len[i - 1])) / seg_len, 0.0, 1.0)
			var p0: Vector2 = Vector2(path[i - 1])
			var p1: Vector2 = Vector2(path[i])
			return {"pos": p0.lerp(p1, frac), "dir": (p1 - p0).normalized()}
	return {"pos": Vector2(path[0]), "dir": Vector2.RIGHT}


static var _city_bridges_cache: Array[Rect2] = []
static var _city_bridges_loaded: bool = false


static func _get_city_bridge_rects_global() -> Array[Rect2]:
	if _city_bridges_loaded:
		return _city_bridges_cache
	_city_bridges_loaded = true
	_city_bridges_cache.clear()
	# Ghent City inner stone bridges (global coords)
	var ghent_md = load("res://scripts/regions/GhentCityMapData.gd")
	if ghent_md != null and ghent_md.has_method("get_bridges"):
		var goff: Vector2 = Atlas.get_region_offset("ghent_city")
		for br_v in ghent_md.call("get_bridges"):
			if br_v is Dictionary and (br_v as Dictionary).has("rect"):
				var r: Rect2 = Rect2((br_v as Dictionary)["rect"])
				_city_bridges_cache.append(Rect2(r.position + goff, r.size))
	# Louvain City inner Dijle bridges (global coords)
	var louv_md = load("res://scripts/regions/LouvainMapData.gd")
	if louv_md != null and louv_md.has_method("get_bridges"):
		var loff: Vector2 = Atlas.get_region_offset("louvain")
		for br_v in louv_md.call("get_bridges"):
			if br_v is Dictionary and (br_v as Dictionary).has("rect"):
				var r: Rect2 = Rect2((br_v as Dictionary)["rect"])
				_city_bridges_cache.append(Rect2(r.position + loff, r.size))
	return _city_bridges_cache


static func get_city_bridge_vault_state(g2d: Vector2) -> Dictionary:
	# Returns Venetian-style bridge-vault arc for the Boy & mast-fold factor when passing under a city bridge
	var best_vault := 0.0
	var best_fold := 0.0
	for br: Rect2 in _get_city_bridge_rects_global():
		var expanded := br.grow(72.0)
		if not expanded.has_point(g2d):
			continue
		var ctr := br.get_center()
		var half_span := maxf(48.0, minf(br.size.x, br.size.y) * 0.5 + 56.0)
		var dist := g2d.distance_to(ctr)
		if dist < half_span:
			var frac := clampf(1.0 - dist / half_span, 0.0, 1.0)
			# Smooth bell curve: 0 at approach/exit, 1.0 over bridge crown
			var arch := sin(frac * PI * 0.5)
			best_vault = maxf(best_vault, arch * 1.95)
			best_fold = maxf(best_fold, clampf(frac * 1.45, 0.0, 1.0))
	return {"active": best_vault > 0.02, "vault_h": best_vault, "mast_fold": best_fold}


static func get_drawbridge_open_amount(bridge_center_2d: Vector2) -> float:
	if not is_voyage_active():
		return 0.0
	var cur_2d: Vector2 = Vector2(voyage.get("cur_global_2d", Vector2.ZERO))
	var d: float = cur_2d.distance_to(bridge_center_2d)
	if d <= 165.0:
		return 1.0
	if d >= 360.0:
		return 0.0
	return clampf(1.0 - (d - 165.0) / 195.0, 0.0, 1.0)


static func _water_y_for_global_2d(g2d: Vector2) -> float:
	# Exact region & connector water plane elevation (zero abrupt Voronoi jumps)
	var rid: String = Atlas.get_region_at_global_pos(g2d)
	match rid:
		"bruges":
			return -0.78
		"bruges_city":
			return -0.78 if g2d.y >= 2140.0 else -0.42
		"ghent_city":
			return -0.02
		"brabant_fens":
			return -0.34
		"louvain":
			return 0.60
		"meuse_crossroads":
			return 2.85

	var conn: Dictionary = Atlas.get_connector_at_global_pos(g2d)
	if not conn.is_empty():
		var cid: String = str(conn.get("id", ""))
		match cid:
			"C1", "C2":
				return -0.78
			"C3":
				# Smooth ramp from -0.78 up to Ghent's -0.02 approaching the West Watergate lock (x: 4720..5040)
				if g2d.x >= 4720.0:
					var t3: float = clampf((g2d.x - 4720.0) / 320.0, 0.0, 1.0)
					return lerpf(-0.78, -0.02, t3)
				return -0.78
			"C6":
				var t6: float = clampf((g2d.x - 10800.0) / 720.0, 0.0, 1.0)
				return lerpf(-0.02, -0.34, t6)
			"C7":
				var t7: float = clampf((g2d.x - 13680.0) / 720.0, 0.0, 1.0)
				return lerpf(-0.34, 0.60, t7)
			"C8", "C9":
				return 1.80
	return -0.78


static func start_voyage(director: Node, origin_rid: String, dest_rid: String) -> void:
	var orig := get_pier_for_region(origin_rid)
	var dest := get_pier_for_region(dest_rid)
	if orig.is_empty() or dest.is_empty() or origin_rid == dest_rid:
		return
	var path := _build_river_path(int(orig["idx"]), int(dest["idx"]))
	if path.size() < 2:
		return

	var cum_len: Array[float] = [0.0]
	var total: float = 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
		cum_len.append(total)

	var orig_off: Vector2 = Atlas.get_region_offset(origin_rid)
	var dest_off: Vector2 = Atlas.get_region_offset(dest_rid)
	var orig_pier_2d: Vector2 = orig_off + Vector2(orig["pier_local"])
	var dest_pier_2d: Vector2 = dest_off + Vector2(dest["pier_local"])
	var orig_dock_2d: Vector2 = path[0]
	var init_dir: Vector2 = (path[1] - path[0]).normalized()

	var boy_start := orig_pier_2d
	if director != null and is_instance_valid(director):
		var p = director.get("player")
		if p != null and is_instance_valid(p):
			boy_start = p.position
			p.can_move = false
			p.cutscene_hidden = false
			p.visible = true
			p.collision_layer = 0
			p.collision_mask = 0
			p.z_index = 14

	voyage = {
		"active": true,
		"phase": PHASE_BOARD_HOP,
		"t": 0.0,
		"origin_rid": origin_rid,
		"dest_rid": dest_rid,
		"origin_pier_2d": boy_start,
		"dest_pier_2d": dest_pier_2d,
		"path": path,
		"cum_len": cum_len,
		"total_len": maxf(1.0, total),
		"dist": 0.0,
		"cur_global_2d": orig_dock_2d,
		"boy_global_2d": boy_start,
		"hop_height_m": 0.0,
		"dir_2d": init_dir,
		"water_y": _water_y_for_global_2d(orig_dock_2d),
		"director": director,
	}

	if SoundManager != null:
		if SoundManager.has_method("play_distant_bell"):
			SoundManager.play_distant_bell(-6.0)
		if SoundManager.has_method("play_splash"):
			SoundManager.play_splash()


static func step_voyage(delta: float) -> void:
	if not bool(voyage.get("active", false)):
		return
	var director = voyage.get("director")
	if director == null or not is_instance_valid(director):
		cancel_voyage()
		return
	var p = director.get("player")
	if p == null or not is_instance_valid(p):
		cancel_voyage(director)
		return

	# Keep player physically aboard & non-colliding while riding the barge
	p.can_move = false
	p.cutscene_hidden = false
	p.visible = true
	p.collision_layer = 0
	p.collision_mask = 0

	var phase: int = int(voyage.get("phase", PHASE_BOARD_HOP))
	var path: Array = voyage.get("path", [])
	var cum_len: Array = voyage.get("cum_len", [])

	if phase == PHASE_BOARD_HOP:
		var nt: float = minf(1.0, float(voyage["t"]) + delta / HOP_DUR)
		voyage["t"] = nt
		var from_p: Vector2 = Vector2(voyage["origin_pier_2d"])
		var dock_p: Vector2 = Vector2(path[0])
		var cur_boy: Vector2 = from_p.lerp(dock_p, nt)
		voyage["boy_global_2d"] = cur_boy
		voyage["cur_global_2d"] = dock_p
		voyage["hop_height_m"] = sin(nt * PI) * 1.15
		p.position = cur_boy
		if nt >= 1.0:
			voyage["phase"] = PHASE_SAILING
			voyage["t"] = 0.0
			voyage["hop_height_m"] = 0.0
			if SoundManager != null and SoundManager.has_method("play_splash"):
				SoundManager.play_splash()

	elif phase == PHASE_SAILING:
		var boost: bool = Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE)
		var spd: float = BOOST_SAIL_SPEED_PX if boost else BASE_SAIL_SPEED_PX
		var nd: float = minf(float(voyage["total_len"]), float(voyage["dist"]) + spd * delta)
		voyage["dist"] = nd
		var samp := _sample_path(path, cum_len, nd)
		var pos2: Vector2 = Vector2(samp["pos"])
		var dir2: Vector2 = Vector2(samp["dir"])
		voyage["cur_global_2d"] = pos2
		voyage["boy_global_2d"] = pos2
		voyage["dir_2d"] = dir2
		voyage["hop_height_m"] = 0.0
		voyage["water_y"] = lerpf(float(voyage["water_y"]), _water_y_for_global_2d(pos2), minf(1.0, delta * 3.5))
		p.position = pos2
		if p.get("facing_dir") is Vector2:
			p.facing_dir = dir2
		# Keep companion dragon gliding along with the barge
		var comp = director.get("companion")
		if comp != null and is_instance_valid(comp) and comp.visible:
			if comp.position.distance_to(pos2) > 260.0:
				comp.position = comp.position.lerp(pos2 - dir2 * 64.0, minf(1.0, delta * 4.5))
		if nd >= float(voyage["total_len"]) - 1.0:
			voyage["phase"] = PHASE_DISEMBARK_HOP
			voyage["t"] = 0.0
			if SoundManager != null and SoundManager.has_method("play_distant_bell"):
				SoundManager.play_distant_bell(-8.0)

	elif phase == PHASE_DISEMBARK_HOP:
		var nt: float = minf(1.0, float(voyage["t"]) + delta / HOP_DUR)
		voyage["t"] = nt
		var dock_p: Vector2 = Vector2(path[path.size() - 1])
		var pier_p: Vector2 = Vector2(voyage["dest_pier_2d"])
		var cur_boy: Vector2 = dock_p.lerp(pier_p, nt)
		voyage["cur_global_2d"] = dock_p
		voyage["boy_global_2d"] = cur_boy
		voyage["hop_height_m"] = sin(nt * PI) * 1.15
		p.position = cur_boy
		if nt >= 1.0:
			p.position = pier_p
			var dest := get_pier_for_region(String(voyage.get("dest_rid", "")))
			if not dest.is_empty() and p.get("facing_dir") is Vector2:
				p.facing_dir = Vector2(dest["facing"])
			cancel_voyage(director)
