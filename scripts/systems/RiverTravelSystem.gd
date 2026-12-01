class_name RiverTravelSystem
extends RefCounted

## Diegetic Flemish, Brabant & Meuse River/Canal Barge Travel System.
## Connects 6 historic waterway landings across the unified open world:
##   Port of Bruges <-> Bruges City <-> Ghent Korenlei <->
##   Brabant Reed-Fens <-> Louvain Dijle Vismarkt <-> Meuse Toll-Bridge.
##
## Players board a moored 3D river barge at any quay bell-post, speak with the
## Bargemaster, and ride a scenic animated barge departure & arrival glide
## (with bell chimes, oar splashes, and foam wakes) straight into the destination quay.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")

const PIERS: Array[Dictionary] = [
	{
		"rid": "bruges",
		"name": "Port of Bruges — Zwin Quay",
		"short_name": "Port of Bruges",
		"pier_local": Vector2(268.0, 560.0),
		"dock_local": Vector2(174.0, 560.0),
		"depart_dir": Vector2(0.0, -1.0),
		"facing": Vector2.RIGHT,
		"water_y_offset": -0.32,
		"book1_accessible": true,
	},
	{
		"rid": "bruges_city",
		"name": "Bruges — Kraanrei Guildhall Wharf",
		"short_name": "Bruges City",
		"pier_local": Vector2(884.0, 1244.0),
		"dock_local": Vector2(968.0, 1244.0),
		"depart_dir": Vector2(0.0, 1.0),
		"facing": Vector2.LEFT,
		"water_y_offset": -0.34,
		"book1_accessible": true,
	},
	{
		"rid": "ghent_city",
		"name": "Ghent — Korenlei River Landing",
		"short_name": "Ghent (Korenlei)",
		"pier_local": Vector2(2572.0, 1896.0),
		"dock_local": Vector2(2656.0, 1896.0),
		"depart_dir": Vector2(0.0, 1.0),
		"facing": Vector2.LEFT,
		"water_y_offset": -0.30,
		"book1_accessible": false,
	},
	{
		"rid": "brabant_fens",
		"name": "Brabant Reed-Fens — Mill Weir Pier",
		"short_name": "Brabant Reed-Fens",
		"pier_local": Vector2(182.0, 708.0),
		"dock_local": Vector2(96.0, 708.0),
		"depart_dir": Vector2(0.0, -1.0),
		"facing": Vector2.RIGHT,
		"water_y_offset": -0.32,
		"book1_accessible": false,
	},
	{
		"rid": "louvain",
		"name": "Louvain — Dijle Vismarkt Quay",
		"short_name": "Louvain (Dijle)",
		"pier_local": Vector2(582.0, 868.0),
		"dock_local": Vector2(506.0, 868.0),
		"depart_dir": Vector2(0.0, -1.0),
		"facing": Vector2.RIGHT,
		"water_y_offset": -0.28,
		"book1_accessible": false,
	},
	{
		"rid": "meuse_crossroads",
		"name": "Meuse Crossroads — Toll-Bridge Landing",
		"short_name": "Meuse Crossroads",
		"pier_local": Vector2(1002.0, 896.0),
		"dock_local": Vector2(1112.0, 896.0),
		"depart_dir": Vector2(0.0, 1.0),
		"facing": Vector2.LEFT,
		"water_y_offset": -0.34,
		"book1_accessible": false,
	},
]

# Shared active voyage state (single-player)
static var voyage: Dictionary = {
	"active": false,
	"phase": 0, # 0 = departing origin pier, 1 = arriving at dest pier
	"t": 0.0,
	"elapsed": 0.0,
	"origin_rid": "",
	"dest_rid": "",
	"from_global_2d": Vector2.ZERO,
	"to_global_2d": Vector2.ZERO,
	"cur_global_2d": Vector2.ZERO,
	"dir_2d": Vector2.DOWN,
	"water_y": -0.32,
	"director": null,
}
static var _internal_transition: bool = false


static func get_pier_for_region(rid: String) -> Dictionary:
	for p: Dictionary in PIERS:
		if String(p["rid"]) == rid:
			return p
	return {}


static func is_voyage_active() -> bool:
	return bool(voyage.get("active", false))


static func is_internal_transition() -> bool:
	return _internal_transition


static func cancel_voyage(director_override: Node = null) -> void:
	var was_active: bool = bool(voyage.get("active", false))
	var dir_ref = director_override if director_override != null else voyage.get("director")
	voyage["active"] = false
	voyage["phase"] = 0
	voyage["t"] = 0.0
	voyage["elapsed"] = 0.0
	voyage["director"] = null
	if was_active and dir_ref != null and is_instance_valid(dir_ref):
		var p = dir_ref.get("player")
		if p != null and is_instance_valid(p):
			p.cutscene_hidden = false
			p.visible = true
			p.can_move = true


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
		"radius": 78.0,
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

	var greet := "Bargemaster Hendrik taps the brass river-bell by the gunwale. \"Current's fair along the Flemish and Brabant waterways, %s. Which landing are we making for?\"" % GameState.player_name
	ui.show_dialogue([
		{
			"speaker": "Bargemaster Hendrik",
			"portrait": "portrait_shipmaster.png",
			"text": greet,
			"choices": choices,
		}
	])


static func start_voyage(director: Node, origin_rid: String, dest_rid: String) -> void:
	var orig := get_pier_for_region(origin_rid)
	var dest := get_pier_for_region(dest_rid)
	if orig.is_empty() or dest.is_empty():
		return
	var orig_off: Vector2 = Atlas.get_region_offset(origin_rid)
	var orig_dock: Vector2 = orig_off + Vector2(orig["dock_local"])
	var depart_dir: Vector2 = Vector2(orig["depart_dir"]).normalized()
	var orig_base_y: float = float(Atlas.get_region_meta(origin_rid).get("base_elevation_m", 0.0))

	voyage = {
		"active": true,
		"phase": 0,
		"t": 0.0,
		"elapsed": 0.0,
		"origin_rid": origin_rid,
		"dest_rid": dest_rid,
		"from_global_2d": orig_dock,
		"to_global_2d": orig_dock + depart_dir * 210.0,
		"cur_global_2d": orig_dock,
		"dir_2d": depart_dir,
		"water_y": orig_base_y + float(orig["water_y_offset"]),
		"director": director,
	}

	if director != null and is_instance_valid(director):
		var p = director.get("player")
		if p != null and is_instance_valid(p):
			p.can_move = false
			p.cutscene_hidden = true
			p.visible = true

	if SoundManager != null:
		if SoundManager.has_method("play_distant_bell"):
			SoundManager.play_distant_bell(-6.0)
		if SoundManager.has_method("play_splash"):
			SoundManager.play_splash()


static func step_voyage(delta: float) -> void:
	if not bool(voyage.get("active", false)):
		return
	var elapsed: float = float(voyage.get("elapsed", 0.0)) + delta
	voyage["elapsed"] = elapsed
	# Hard failsafe: never allow camera/player to stay locked > 4.5s
	if elapsed > 4.5:
		cancel_voyage()
		return

	# Keep Boy safely aboard during active voyage (overrides post-dialogue _sync_player_can_move)
	var dir_now = voyage.get("director")
	if dir_now != null and is_instance_valid(dir_now):
		var p_now = dir_now.get("player")
		if p_now != null and is_instance_valid(p_now):
			p_now.can_move = false
			p_now.cutscene_hidden = true

	var phase: int = int(voyage.get("phase", 0))
	var dur: float = 1.05 if phase == 0 else 0.90
	var nt: float = minf(1.0, float(voyage.get("t", 0.0)) + delta / dur)
	voyage["t"] = nt
	var ease_t: float = nt * nt * (3.0 - 2.0 * nt)
	var p0: Vector2 = Vector2(voyage["from_global_2d"])
	var p1: Vector2 = Vector2(voyage["to_global_2d"])
	voyage["cur_global_2d"] = p0.lerp(p1, ease_t)

	if nt >= 1.0:
		var director = voyage.get("director")
		var dest_rid: String = String(voyage.get("dest_rid", ""))
		var dest := get_pier_for_region(dest_rid)
		if dest.is_empty() or director == null or not is_instance_valid(director):
			cancel_voyage()
			return
		if phase == 0:
			# Update voyage to destination arrival glide BEFORE load_region so snap_camera lands on destination barge!
			var dest_off: Vector2 = Atlas.get_region_offset(dest_rid)
			var dest_dock: Vector2 = dest_off + Vector2(dest["dock_local"])
			var arrive_from: Vector2 = dest_dock + Vector2(dest["depart_dir"]).normalized() * 190.0
			var dest_base_y: float = float(Atlas.get_region_meta(dest_rid).get("base_elevation_m", 0.0))

			voyage["phase"] = 1
			voyage["t"] = 0.0
			voyage["from_global_2d"] = arrive_from
			voyage["to_global_2d"] = dest_dock
			voyage["cur_global_2d"] = arrive_from
			voyage["dir_2d"] = (dest_dock - arrive_from).normalized()
			voyage["water_y"] = dest_base_y + float(dest["water_y_offset"])

			_internal_transition = true
			if director.has_method("load_region"):
				director.load_region(dest_rid, {
					"mode": "free",
					"spawn": Vector2(dest["pier_local"]),
					"facing": Vector2(dest["facing"]),
					"hatched_state": GameState.egg_hatched,
				})
			_internal_transition = false

			# Keep player hidden & aboard barge during arrival glide
			var p = director.get("player")
			if p != null and is_instance_valid(p):
				p.can_move = false
				p.cutscene_hidden = true
				p.visible = true
			if SoundManager != null and SoundManager.has_method("play_splash"):
				SoundManager.play_splash()
		else:
			# Docked! Step Boy cleanly onto the destination pier
			cancel_voyage(director)
			if SoundManager != null and SoundManager.has_method("play_distant_bell"):
				SoundManager.play_distant_bell(-9.0)
