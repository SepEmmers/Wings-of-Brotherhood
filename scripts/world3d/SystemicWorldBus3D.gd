class_name SystemicWorldBus3D
extends Node3D

## Unified per-region systemic event & spatial registry hub.
## Connects MaterialChemistry3D, SandboxPhysics3D, OrganicCrime3D, Village3DNpcAI,
## WorldToys3D, DragonPartnerController3D, WorldCleanupCrew3D, and LivingWorld3D
## so every dynamic system triggers every other system organically.

signal world_event(event_type: String, origin: Vector3, radius: float, source: Node, payload: Dictionary)
signal story_npc_killed(npc_name: String, cause: String)

const MAX_RECENT_EVENTS := 48

var region_id: String = ""
var region_ref: Node = null
var sample_ground_cb: Callable = Callable()

# Dynamic spatial registries shared across all systemic modules
var oil_puddles: Array[Dictionary] = []
var water_puddles: Array[Dictionary] = []
var flour_clouds: Array[Dictionary] = []
var active_tripwires: Array[Dictionary] = []
var hiding_spots: Array[Dictionary] = []
var boats: Array[Dictionary] = []
var stealable_horses: Array[Dictionary] = []
var wall_torches: Array[Dictionary] = []
var tossed_coins: Array[Dictionary] = []
var repair_jobs: Array[Dictionary] = []
var lockable_doors: Array[Node] = []

var lockup_cell: Dictionary = {}
var farm_drop_points: Dictionary = {}
var recent_events: Array[Dictionary] = []

var _next_job_id: int = 1
var _elapsed: float = 0.0


func setup(p_region: Node, p_region_id: String, p_sample_ground_cb: Callable = Callable()) -> void:
	name = "SystemicWorldBus3D"
	region_ref = p_region
	region_id = p_region_id
	sample_ground_cb = p_sample_ground_cb
	oil_puddles.clear()
	water_puddles.clear()
	flour_clouds.clear()
	active_tripwires.clear()
	hiding_spots.clear()
	boats.clear()
	stealable_horses.clear()
	wall_torches.clear()
	tossed_coins.clear()
	repair_jobs.clear()
	lockable_doors.clear()
	lockup_cell.clear()
	farm_drop_points.clear()
	recent_events.clear()


func sample_ground_y(x: float, z: float) -> float:
	if sample_ground_cb.is_valid():
		return float(sample_ground_cb.call(x, z))
	return 0.0


func emit_world_event(
	event_type: String,
	origin: Vector3,
	radius: float = 12.0,
	source: Node = null,
	payload: Dictionary = {}
) -> void:
	var rec := {
		"type": event_type,
		"origin": origin,
		"radius": radius,
		"source": source,
		"payload": payload,
		"time": _elapsed,
	}
	recent_events.append(rec)
	if recent_events.size() > MAX_RECENT_EVENTS:
		recent_events.pop_front()
	world_event.emit(event_type, origin, radius, source, payload)


func notify_story_npc_killed(npc_name: String, cause: String = "indirect_chaos") -> void:
	emit_world_event("STORY_NPC_KILLED", Vector3.ZERO, 999.0, null, {"npc_name": npc_name, "cause": cause})
	story_npc_killed.emit(npc_name, cause)


func register_repair_job(kind: String, pos: Vector3, target: Variant = null, meta: Dictionary = {}) -> int:
	# Deduplicate open jobs on the same target or very close spot
	for j in repair_jobs:
		if bool(j.get("done", false)):
			continue
		if str(j.get("kind", "")) == kind:
			if target != null and j.get("target") == target:
				return int(j["id"])
			if (j["pos"] as Vector3).distance_to(pos) < 1.2:
				return int(j["id"])
	var jid := _next_job_id
	_next_job_id += 1
	repair_jobs.append({
		"id": jid,
		"kind": kind, # "door_broken" | "bell_rope_cut" | "oil_spill" | "charred_debris" | "ko_citizen"
		"pos": pos,
		"target": target,
		"meta": meta,
		"progress": 0.0,
		"claimed_by": null,
		"done": false,
		"age": 0.0,
	})
	emit_world_event("REPAIR_NEEDED", pos, 18.0, null, {"job_id": jid, "kind": kind})
	return jid


func complete_repair_job(job_id: int) -> void:
	for j in repair_jobs:
		if int(j.get("id", -1)) == job_id:
			j["done"] = true
			return


func register_hiding_spot(spot_id: String, kind: String, pos: Vector3, radius: float, node: Node3D) -> void:
	hiding_spots.append({
		"id": spot_id,
		"kind": kind, # "haystack" | "barrel" | "bush"
		"pos": pos,
		"radius": radius,
		"node": node,
		"occupant": null,
		"hidden_bodies": [],
		"burning": false,
	})


func find_nearest_hiding_spot(pos: Vector3, max_dist: float = 2.6) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for sp in hiding_spots:
		if bool(sp.get("burning", false)):
			continue
		var d := (sp["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = sp
	return best


func is_point_in_oil(pos: Vector3, extra_margin: float = 0.0) -> Dictionary:
	for p in oil_puddles:
		var pp: Vector3 = p["pos"]
		var r := float(p.get("radius", 1.8)) + extra_margin
		var flat_d := Vector2(pos.x - pp.x, pos.z - pp.z).length()
		if flat_d <= r and absf(pos.y - pp.y) < 1.35:
			return p
	return {}


func is_point_in_water_puddle(pos: Vector3, extra_margin: float = 0.0) -> Dictionary:
	for p in water_puddles:
		var pp: Vector3 = p["pos"]
		var r := float(p.get("radius", 1.8)) + extra_margin
		var flat_d := Vector2(pos.x - pp.x, pos.z - pp.z).length()
		if flat_d <= r and absf(pos.y - pp.y) < 1.35:
			return p
	return {}


func find_nearest_coin(pos: Vector3, max_dist: float = 11.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for c in tossed_coins:
		if bool(c.get("claimed", false)):
			continue
		var d := (c["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = c
	return best


func find_nearest_unhidden_body(pos: Vector3, max_dist: float, npcs: Array, exclude_npc: Node = null) -> Node:
	var best: Node = null
	var best_d := max_dist
	for npc in npcs:
		if not is_instance_valid(npc) or npc == exclude_npc or not (npc is Node3D):
			continue
		if npc.has_method("is_unhidden_body") and bool(npc.call("is_unhidden_body")):
			var d := (npc as Node3D).global_position.distance_to(pos)
			if d < best_d:
				best_d = d
				best = npc
	return best


func has_recent_event(event_type: String, within_sec: float = 5.0) -> bool:
	for i in range(recent_events.size() - 1, -1, -1):
		var ev := recent_events[i]
		if _elapsed - float(ev["time"]) > within_sec:
			break
		if str(ev["type"]) == event_type:
			return true
	return false


func step_bus(delta: float) -> void:
	_elapsed += delta
	for j in repair_jobs:
		if not bool(j.get("done", false)):
			j["age"] = float(j.get("age", 0.0)) + delta
	# Prune finished repair jobs
	if repair_jobs.size() > 24:
		var open_jobs: Array[Dictionary] = []
		for j in repair_jobs:
			if not bool(j.get("done", false)):
				open_jobs.append(j)
		repair_jobs = open_jobs
	# Step tossed coins
	for i in range(tossed_coins.size() - 1, -1, -1):
		var c := tossed_coins[i]
		c["life"] = float(c.get("life", 0.0)) - delta
		var cn = c.get("node", null)
		if is_instance_valid(cn) and cn is Node3D:
			(cn as Node3D).rotation.y += delta * 5.0
		if float(c["life"]) <= 0.0 or bool(c.get("claimed", false)):
			if is_instance_valid(cn):
				(cn as Node).queue_free()
			tossed_coins.remove_at(i)
