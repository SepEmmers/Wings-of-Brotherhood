extends RefCounted

## GDScript bridge between Godot 4.3 regions/systems and the native C++20
## `RageEngineCore` GDExtension (`wotb_rage.gdextension`).
## Never references `RageEngineCore` as a static GDScript type annotation so
## scripts parse cleanly before runtime extension loading.

const EXT_PATH := "res://wotb_rage.gdextension"

const FACTION_MAP := {
	"civilian": 0,
	"watch": 1,
	"inquisitor": 2,
	"merchant": 3,
	"smuggler": 4,
}

const BIOME_CITY := 1 << 0
const BIOME_ROAD := 1 << 1
const BIOME_WILDS := 1 << 2
const BIOME_CANAL := 1 << 3
const BIOME_PROVING := 1 << 4

const ENC_BROKEN_WHEEL_CART := 0
const ENC_PICKPOCKET_CHASE := 1
const ENC_TAVERN_SCUFFLE := 2
const ENC_RUNAWAY_STEED := 3
const ENC_ROADSIDE_AMBUSHER := 4
const ENC_TOWN_CRIER_CROWD := 5
const ENC_STRANDED_PILGRIM_STORM := 6

const ENC_NONE := 0
const ENC_ACTIVE := 1
const ENC_RESOLVED_GOOD := 2
const ENC_RESOLVED_BAD := 3
const ENC_EXPIRED := 4

static var _shared_core: RefCounted = null
static var _load_attempted: bool = false

var region: Node2D = null
var region_id: String = ""
var actor_id_to_agent: Dictionary = {}
var agent_id_to_actor: Dictionary = {}
var actor_tex_map: Dictionary = {}
var vehicles_meta: Dictionary = {}
var destructibles_meta: Dictionary = {}
var _next_actor_id: int = 100
var _next_veh_id: int = 1
var _next_prop_id: int = 1
var driving_vehicle_id: int = -1
var _actors_snap: PackedFloat32Array = PackedFloat32Array()
var _vehicles_snap: PackedFloat32Array = PackedFloat32Array()
var _props_snap: PackedFloat32Array = PackedFloat32Array()
var _splinters_snap: PackedFloat32Array = PackedFloat32Array()
var _detached_snap: PackedFloat32Array = PackedFloat32Array()
var _fires_snap: PackedFloat32Array = PackedFloat32Array()
var _env_state: PackedFloat32Array = PackedFloat32Array()
var _social_snap: PackedFloat32Array = PackedFloat32Array()
var _enc_snap: PackedFloat32Array = PackedFloat32Array()
var _social_by_actor: Dictionary = {}
var _active_encounter: Dictionary = {}
var _fb_social: Dictionary = {}
var _fb_enc_uid: int = 0
var _fb_encounter: Dictionary = {}
var _last_social_greet_id: String = ""
var _last_social_greet_t: float = 0.0
var _actor_states: Dictionary = {}
var _last_water_splashed: Dictionary = {}
var _last_hoof_beat: int = -1
var _bridge_rects: Array[Rect2] = []
var open_world_mode: bool = false
var _mounted_regions: Dictionary = {}
var _actor_region_map: Dictionary = {}
var _curated_spawned_regions: Dictionary = {}
var _bulk_sync_buf: PackedFloat32Array = PackedFloat32Array()

const OPEN_WORLD_ACTOR_SYNC_DIST := 1400.0
const OPEN_WORLD_ACTOR_SYNC_DIST_SQ := 1400.0 * 1400.0


static func ensure_core() -> RefCounted:
	if _shared_core != null:
		return _shared_core
	if not ClassDB.class_exists("RageEngineCore") and not _load_attempted:
		_load_attempted = true
		if FileAccess.file_exists(ProjectSettings.globalize_path(EXT_PATH)):
			GDExtensionManager.load_extension(EXT_PATH)
	if ClassDB.class_exists("RageEngineCore"):
		_shared_core = ClassDB.instantiate("RageEngineCore")
	return _shared_core


func is_native_active() -> bool:
	return ensure_core() != null


func get_native_version() -> String:
	var core := ensure_core()
	return str(core.call("get_version")) if core != null else "unavailable"


func setup_for_region(reg: Node2D, rid: String) -> void:
	open_world_mode = false
	_mounted_regions.clear()
	_actor_region_map.clear()
	_curated_spawned_regions.clear()
	region = reg
	region_id = rid
	actor_id_to_agent.clear()
	agent_id_to_actor.clear()
	actor_tex_map.clear()
	vehicles_meta.clear()
	destructibles_meta.clear()
	_actor_states.clear()
	_last_water_splashed.clear()
	_social_by_actor.clear()
	_social_snap = PackedFloat32Array()
	_enc_snap = PackedFloat32Array()
	_clear_active_encounter_runtime()
	_fb_social.clear()
	_fb_encounter.clear()
	driving_vehicle_id = -1
	_next_actor_id = 100
	_next_veh_id = 1
	_next_prop_id = 1

	var core := ensure_core()
	if core == null or reg == null:
		return

	var bounds := _get_region_bounds(reg)
	core.call("begin_region", rid, bounds.x, bounds.y)
	set_encounter_region(rid)
	_upload_colliders_and_water(core, reg)
	_register_existing_agents(core, reg)
	_spawn_curated_vehicles_and_props(core, rid)
	_consume_border_transfers(core, reg)
	step(0.0)


func setup_open_world() -> void:
	open_world_mode = true
	region = null
	region_id = ""
	_mounted_regions.clear()
	_actor_region_map.clear()
	_curated_spawned_regions.clear()
	actor_id_to_agent.clear()
	agent_id_to_actor.clear()
	actor_tex_map.clear()
	vehicles_meta.clear()
	destructibles_meta.clear()
	_actor_states.clear()
	_last_water_splashed.clear()
	_social_by_actor.clear()
	_social_snap = PackedFloat32Array()
	_enc_snap = PackedFloat32Array()
	_clear_active_encounter_runtime()
	_fb_social.clear()
	_fb_encounter.clear()
	_bridge_rects.clear()
	driving_vehicle_id = -1
	_next_actor_id = 100
	_next_veh_id = 1
	_next_prop_id = 1

	var core := ensure_core()
	if core != null and core.has_method("begin_open_world"):
		core.call("begin_open_world")


func set_active_open_world_region(reg: Node2D, rid: String) -> void:
	region = reg
	region_id = rid
	set_encounter_region(rid)


func _pack_rects(rects: Array) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(rects.size() * 4)
	var out_idx := 0
	for r in rects:
		if r is Rect2 and r.size.x > 1.0 and r.size.y > 1.0:
			buf[out_idx] = r.position.x
			buf[out_idx + 1] = r.position.y
			buf[out_idx + 2] = r.size.x
			buf[out_idx + 3] = r.size.y
			out_idx += 4
	if out_idx < buf.size():
		buf.resize(out_idx)
	return buf


func _rebuild_bridge_rects_from_chunks() -> void:
	_bridge_rects.clear()
	for entry in _mounted_regions.values():
		var off: Vector2 = entry.get("offset", Vector2.ZERO)
		var bzones: Array = entry.get("bridge_zones", [])
		for br in bzones:
			if br is Rect2:
				_bridge_rects.append(Rect2(br.position + off, br.size))


func mount_region_chunk(rid: String, world_offset: Vector2, static_cols: Array, water_zones: Array, bridge_zones: Array, reg: Node2D = null) -> void:
	open_world_mode = true
	var prev_reg: Node2D = reg
	if prev_reg == null and _mounted_regions.has(rid):
		prev_reg = _mounted_regions[rid].get("region", null)
	_mounted_regions[rid] = {
		"region": prev_reg,
		"offset": world_offset,
		"static_cols": static_cols,
		"water_zones": water_zones,
		"bridge_zones": bridge_zones,
	}
	_rebuild_bridge_rects_from_chunks()

	var core := ensure_core()
	if core == null:
		return
	var cbuf := _pack_rects(static_cols)
	var wbuf := _pack_rects(water_zones)
	var bbuf := _pack_rects(bridge_zones)
	if core.has_method("mount_region_chunk"):
		core.call("mount_region_chunk", rid, world_offset.x, world_offset.y, cbuf, wbuf, bbuf)
	if prev_reg != null:
		var oc = prev_reg.get("organic_crime")
		if oc != null:
			for ag: Dictionary in oc.agents:
				register_agent_dict(ag, world_offset, rid)
	if not _curated_spawned_regions.has(rid):
		_curated_spawned_regions[rid] = true
		_spawn_curated_vehicles_and_props(core, rid, world_offset)


func register_open_world_region_node(rid: String, reg: Node2D, world_offset: Vector2 = Vector2.ZERO) -> void:
	if _mounted_regions.has(rid):
		_mounted_regions[rid]["region"] = reg
		if world_offset != Vector2.ZERO or _mounted_regions[rid].get("offset", Vector2.ZERO) == Vector2.ZERO:
			_mounted_regions[rid]["offset"] = world_offset
	else:
		_mounted_regions[rid] = {
			"region": reg,
			"offset": world_offset,
			"static_cols": [],
			"water_zones": [],
			"bridge_zones": [],
		}
	if reg != null:
		var oc = reg.get("organic_crime")
		if oc != null:
			var off: Vector2 = _mounted_regions[rid]["offset"]
			for ag: Dictionary in oc.agents:
				register_agent_dict(ag, off, rid)


func unmount_region_chunk(rid: String) -> void:
	_mounted_regions.erase(rid)
	_rebuild_bridge_rects_from_chunks()
	var core := ensure_core()
	if core != null and core.has_method("unmount_region_chunk"):
		core.call("unmount_region_chunk", rid)


func _get_region_bounds(reg: Node2D) -> Vector2:
	for k in ["MAP_SIZE", "WORLD_SIZE", "REGION_SIZE"]:
		var v = reg.get(k)
		if v is Vector2:
			return v
	var mw = reg.get("MAP_W")
	var mh = reg.get("MAP_H")
	if mw != null and mh != null:
		return Vector2(float(mw), float(mh))
	return Vector2(2880.0, 2160.0)


func _upload_colliders_and_water(core: RefCounted, reg: Node2D) -> void:
	var cbuf := PackedFloat32Array()
	for k in ["static_colliders", "solid_rects"]:
		var arr = reg.get(k)
		if arr is Array and not arr.is_empty():
			for r in arr:
				if r is Rect2:
					cbuf.append(r.position.x)
					cbuf.append(r.position.y)
					cbuf.append(r.size.x)
					cbuf.append(r.size.y)
			break
	core.call("set_static_colliders", cbuf)

	var wbuf := PackedFloat32Array()
	var wl = reg.get_node_or_null("EnvWaterLayer")
	if wl != null and wl.get("water_rects") is Array:
		for wr in wl.water_rects:
			if wr is Rect2:
				wbuf.append(wr.position.x)
				wbuf.append(wr.position.y)
				wbuf.append(wr.size.x)
				wbuf.append(wr.size.y)
	elif reg.has_method("get_water_rects"):
		for wr2 in reg.call("get_water_rects"):
			if wr2 is Rect2:
				wbuf.append(wr2.position.x)
				wbuf.append(wr2.position.y)
				wbuf.append(wr2.size.x)
				wbuf.append(wr2.size.y)
	core.call("set_water_zones", wbuf)

	_bridge_rects.clear()
	var sc_map: Dictionary = reg.get_script().get_script_constant_map() if reg.get_script() != null else {}
	if reg.has_method("get_bridge_rects"):
		for br0 in reg.call("get_bridge_rects"):
			if br0 is Rect2:
				_bridge_rects.append(br0)
	var single_br = reg.get("BRIDGE_RECT")
	if not (single_br is Rect2):
		single_br = sc_map.get("BRIDGE_RECT", null)
	if single_br is Rect2:
		_bridge_rects.append(single_br)
	for map_key in ["BrugesCityMapDataScript", "MapData"]:
		var mdata = reg.get(map_key)
		if mdata == null:
			mdata = sc_map.get(map_key, null)
		if mdata == null:
			continue
		if mdata.has_method("get_bridge_placements"):
			for bp in mdata.call("get_bridge_placements"):
				if bp is Dictionary:
					var w_r = bp.get("walk", bp.get("rect", Rect2()))
					if w_r is Rect2 and w_r.size.x > 1.0 and w_r.size.y > 1.0:
						_bridge_rects.append(w_r)
		if mdata.has_method("get_bridges"):
			for b2 in mdata.call("get_bridges"):
				if b2 is Dictionary:
					var w_r2 = b2.get("walk", b2.get("rect", Rect2()))
					if w_r2 is Rect2 and w_r2.size.x > 1.0 and w_r2.size.y > 1.0:
						_bridge_rects.append(w_r2)
		if mdata.has_method("get_ford_stones"):
			var ford_pts = mdata.call("get_ford_stones")
			if ford_pts is Array and not ford_pts.is_empty():
				var min_p := Vector2(INF, INF)
				var max_p := Vector2(-INF, -INF)
				for fp in ford_pts:
					if fp is Vector2:
						min_p.x = minf(min_p.x, fp.x)
						min_p.y = minf(min_p.y, fp.y)
						max_p.x = maxf(max_p.x, fp.x)
						max_p.y = maxf(max_p.y, fp.y)
				if min_p.x < max_p.x:
					_bridge_rects.append(Rect2(min_p - Vector2(24.0, 24.0), (max_p - min_p) + Vector2(48.0, 48.0)))
	if region_id == "brabant_fens":
		_bridge_rects.append(Rect2(1728, 652, 152, 122))
	elif region_id == "sanctuary":
		_bridge_rects.append(Rect2(694, 684, 152, 116))
	var bbuf := PackedFloat32Array()
	for br in _bridge_rects:
		bbuf.append(br.position.x)
		bbuf.append(br.position.y)
		bbuf.append(br.size.x)
		bbuf.append(br.size.y)
	core.call("set_bridge_zones", bbuf)


func _register_existing_agents(core: RefCounted, reg: Node2D) -> void:
	var oc = reg.get("organic_crime")
	if oc == null:
		return
	for ag: Dictionary in oc.agents:
		register_agent_dict(ag)


func register_agent_dict(ag: Dictionary, world_offset: Vector2 = Vector2.ZERO, owner_rid: String = "") -> int:
	var core := ensure_core()
	if core == null:
		return -1
	var ag_id := str(ag.get("id", ""))
	if ag_id.is_empty():
		return -1
	var key := ("%s:%s" % [owner_rid, ag_id]) if (open_world_mode and not owner_rid.is_empty()) else ag_id
	if agent_id_to_actor.has(key):
		return int(agent_id_to_actor[key])
	var rid := _next_actor_id
	_next_actor_id += 1
	actor_id_to_agent[rid] = ag_id
	agent_id_to_actor[key] = rid
	if not owner_rid.is_empty():
		_actor_region_map[rid] = owner_rid
	var rd = ag.get("ref_dict", null)
	var tex_name := "npc_guard_0.png"
	if rd is Dictionary and not str(rd.get("tex", "")).is_empty():
		tex_name = str(rd.get("tex"))
	elif str(ag.get("faction", "")) == "merchant":
		tex_name = "npc_city_cooper_0.png"
	elif str(ag.get("faction", "")) == "civilian":
		tex_name = "npc_city_burgher_0.png"
	actor_tex_map[rid] = tex_name
	var pos := Vector2(ag.get("pos", Vector2.ZERO)) + world_offset
	var fac := int(FACTION_MAP.get(str(ag.get("faction", "civilian")), 0))
	core.call("spawn_actor", rid, pos.x, pos.y, fac, float(ag.get("courage", 0.5)), 1.0, int(ag.get("hp", 3)))
	register_social_actor(rid, fac, float(ag.get("mood", 0.0)))
	return rid


func _spawn_curated_vehicles_and_props(core: RefCounted, rid: String, world_offset: Vector2 = Vector2.ZERO) -> void:
	match rid:
		"bruges_city":
			spawn_vehicle(3, Vector2(1415, 1810) + world_offset, -PI * 0.5, "merchant")
			spawn_vehicle(3, Vector2(1015, 1320) + world_offset, 0.0, "merchant")
			spawn_vehicle(0, Vector2(1465, 1715) + world_offset, -PI * 0.5, "merchant")
			spawn_destructible(0, Vector2(1484, 1274) + world_offset, 120.0, false)
			spawn_destructible(0, Vector2(1564, 1274) + world_offset, 120.0, false)
		"louvain":
			spawn_vehicle(3, Vector2(880, 960) + world_offset, 0.0, "merchant")
			spawn_destructible(0, Vector2(944, 916) + world_offset, 120.0, false)
			spawn_destructible(2, Vector2(1010, 916) + world_offset, 85.0, false)
		"outskirts":
			spawn_vehicle(3, Vector2(740, 488) + world_offset, 0.0, "merchant")
			spawn_destructible(2, Vector2(685, 456) + world_offset, 85.0, false)
		"brabant_fens":
			spawn_vehicle(3, Vector2(960, 680) + world_offset, 0.0, "")
			spawn_destructible(1, Vector2(1044, 650) + world_offset, 90.0, false)


func _consume_border_transfers(core: RefCounted, reg: Node2D) -> void:
	var xf: PackedFloat32Array = core.call("consume_border_transfers")
	if xf.is_empty():
		return
	var ppos: Vector2 = reg.player.position if reg.player != null else Vector2(400.0, 400.0)
	var stride := 9
	var count := xf.size() / stride
	for i in range(count):
		var base := i * stride
		var t_kind := int(xf[base])
		var sub_kind := int(xf[base + 1])
		var x := xf[base + 2]
		var y := xf[base + 3]
		var heading := xf[base + 4]
		if t_kind == 1:
			var vpos: Vector2 = Vector2(x, y) if (absf(x) > 1.0 or absf(y) > 1.0) else ppos
			var vid := spawn_vehicle(sub_kind, vpos, heading, "")
			driving_vehicle_id = vid
			core.call("set_vehicle_controls", vid, -2, 0.0, 0.0, false)
			if reg.player != null:
				reg.player.position = vpos
		elif t_kind == 0 and reg.get("organic_crime") != null:
			var gpos: Vector2 = ppos + Vector2(x, y) if (absf(x) < 250.0 and absf(y) < 250.0) else Vector2(x, y)
			var fac_str := "inquisitor" if sub_kind == 2 else "watch"
			var ag: Dictionary = reg.organic_crime.register_agent({
				"id": "border_pursuer_%d" % i,
				"name": "Pursuing Watchman",
				"faction": fac_str,
				"courage": xf[base + 7],
				"hp": int(xf[base + 8]),
				"pos": gpos,
				"state": "pursue_player",
			})
			ag["bark"] = "Right across the gate—stop him!"
			ag["bark_t"] = 2.6
			ag["chase_lose_t"] = 9.0
			register_agent_dict(ag)


func spawn_vehicle(kind: int, pos: Vector2, heading: float = 0.0, owner_faction: String = "") -> int:
	var core := ensure_core()
	if core == null:
		return -1
	var vid := _next_veh_id
	_next_veh_id += 1
	var hx := 16.0 if kind == 3 else (42.0 if kind == 2 else 38.0)
	var hy := 11.0 if kind == 3 else (20.0 if kind == 2 else 22.0)
	core.call("spawn_vehicle", vid, kind, pos.x, pos.y, heading, hx, hy)
	vehicles_meta[vid] = {"kind": kind, "owner_faction": owner_faction}
	return vid


func spawn_destructible(mat_kind: int, pos: Vector2, yield_impulse: float = 110.0, explosive: bool = false) -> int:
	var core := ensure_core()
	if core == null:
		return -1
	var pid := _next_prop_id
	_next_prop_id += 1
	core.call("spawn_destructible", pid, mat_kind, pos.x, pos.y, yield_impulse, explosive)
	destructibles_meta[pid] = {"mat_kind": mat_kind, "explosive": explosive}
	return pid


func is_player_driving() -> bool:
	return driving_vehicle_id >= 0


func _is_on_bridge_rect(cand: Vector2) -> bool:
	for br in _bridge_rects:
		if br.has_point(cand):
			return true
	return false


func _player_global_pos() -> Vector2:
	if region == null or region.player == null:
		return Vector2.ZERO
	if open_world_mode:
		return region.player.global_position
	return region.player.position


func _to_local_player_pos(global_pos: Vector2) -> Vector2:
	if open_world_mode and region != null:
		return region.to_local(global_pos)
	return global_pos


func _lookup_actor_id(agent_id: String, owner_rid: String = "") -> int:
	if open_world_mode:
		var rid_to_try := owner_rid if not owner_rid.is_empty() else region_id
		if not rid_to_try.is_empty():
			var ns_key := "%s:%s" % [rid_to_try, agent_id]
			if agent_id_to_actor.has(ns_key):
				return int(agent_id_to_actor[ns_key])
	if agent_id_to_actor.has(agent_id):
		return int(agent_id_to_actor[agent_id])
	return -1


func _is_clear_dismount_pos(cand: Vector2) -> bool:
	if open_world_mode and not _mounted_regions.is_empty():
		var on_bridge := _is_on_bridge_rect(cand)
		for entry in _mounted_regions.values():
			var off: Vector2 = entry.get("offset", Vector2.ZERO)
			var local_c := cand - off
			if not on_bridge:
				for wr in entry.get("water_zones", []):
					if wr is Rect2 and wr.has_point(local_c):
						return false
			for c in entry.get("static_cols", []):
				if c is Rect2 and c.grow(14.0).has_point(local_c):
					return false
		return true
	if region == null:
		return true
	if not _is_on_bridge_rect(cand):
		var wl = region.get_node_or_null("EnvWaterLayer")
		if wl != null and wl.get("water_rects") is Array:
			for wr in wl.water_rects:
				if wr is Rect2 and wr.has_point(cand):
					return false
		elif region.has_method("get_water_rects"):
			for wr2 in region.call("get_water_rects"):
				if wr2 is Rect2 and wr2.has_point(cand):
					return false
	var scols = region.get("static_colliders")
	if scols is Array:
		for c in scols:
			if c is Rect2 and c.grow(14.0).has_point(cand):
				return false
	return true


func toggle_drive_nearest() -> bool:
	var core := ensure_core()
	if core == null or region == null or region.player == null:
		return false
	if driving_vehicle_id >= 0:
		var exit_pos := _get_vehicle_pos(driving_vehicle_id)
		var exit_hdg := 0.0
		var vstride := 20
		for i in range(_vehicles_snap.size() / vstride):
			var b := i * vstride
			if int(_vehicles_snap[b]) == driving_vehicle_id:
				exit_hdg = _vehicles_snap[b + 4]
				var vkind := int(_vehicles_snap[b + 1])
				var seat_off := 0.0 if vkind == 3 else (-28.0 if vkind == 2 else 24.0)
				var seat2 := Vector2(_vehicles_snap[b + 2], _vehicles_snap[b + 3]) + Vector2.from_angle(exit_hdg) * seat_off
				var side_dist := 28.0 if vkind == 3 else 42.0
				var right := Vector2(-sin(exit_hdg), cos(exit_hdg))
				var side_a := seat2 + right * side_dist
				var side_b := seat2 - right * side_dist
				exit_pos = side_a if _is_clear_dismount_pos(side_a) else (side_b if _is_clear_dismount_pos(side_b) else seat2)
				break
		core.call("set_vehicle_controls", driving_vehicle_id, -1, 0.0, 0.0, false)
		driving_vehicle_id = -1
		region.player.position = _to_local_player_pos(exit_pos)
		SoundManager.play_step(false)
		return true
	var pglobal := _player_global_pos()
	var vid := int(core.call("get_nearest_vehicle", pglobal.x, pglobal.y, 96.0))
	if vid < 0:
		return false
	driving_vehicle_id = vid
	core.call("set_vehicle_controls", driving_vehicle_id, -2, 0.0, 0.0, false)
	SoundManager.play_rope()
	var meta: Dictionary = vehicles_meta.get(vid, {})
	var owner_fac := str(meta.get("owner_faction", ""))
	if not owner_fac.is_empty() and region.get("organic_crime") != null:
		region.organic_crime.report_crime(region, "theft", region.player.position, "", 32.0)
	return true


func whistle_nearest_horse() -> bool:
	var core := ensure_core()
	if core == null or region == null or region.player == null or driving_vehicle_id >= 0:
		return false
	var vid := int(core.call("whistle_horse", region.player.position.x, region.player.position.y))
	if vid >= 0:
		SoundManager.play_chime()
		return true
	return false


func cast_mounted_rope() -> bool:
	if driving_vehicle_id < 0 or region == null or region.player == null:
		return false
	var sb = region.get("sandbox_physics")
	if sb == null:
		return false
	var tel: Dictionary = get_driven_vehicle_telemetry()
	var hdg := float(tel.get("horse_heading", 0.0))
	var tip: Vector2 = Vector2(region.player.position) + Vector2.from_angle(hdg) * 120.0
	var hit := bool(sb.on_rope_cast_hit(region, tip, GameState.equipped_knot))
	if not hit and region.get("organic_crime") != null:
		var best_d := 135.0
		var best_pos := Vector2.INF
		for ag: Dictionary in region.organic_crime.agents:
			var ap := Vector2(ag["pos"])
			var d := ap.distance_to(region.player.position)
			if d < best_d:
				best_d = d
				best_pos = ap
		if best_pos.is_finite():
			hit = bool(sb.on_rope_cast_hit(region, best_pos, GameState.equipped_knot))
	if hit:
		SoundManager.play_knot_cinch()
	return hit


func trigger_mounted_kick(aim_dir: Vector2 = Vector2.ZERO) -> bool:
	var core := ensure_core()
	if core == null or driving_vehicle_id < 0 or region == null:
		return false
	if int(vehicles_meta.get(driving_vehicle_id, {}).get("kind", 0)) != 3:
		return false
	var kicked := int(core.call("trigger_horse_kick", driving_vehicle_id, aim_dir.x, aim_dir.y)) != 0
	if not kicked:
		return false
	_vehicles_snap = core.call("get_vehicles_snapshot")
	SoundManager.play_hit()
	var oc = region.get("organic_crime")
	if oc != null:
		var tel: Dictionary = get_driven_vehicle_telemetry()
		var hdg := float(tel.get("horse_heading", 0.0))
		var back := -Vector2.from_angle(hdg)
		var hpos := _get_vehicle_pos(driving_vehicle_id)
		var korigin := hpos + back * 18.0
		var hit_any := false
		for ag: Dictionary in oc.agents:
			var ap := Vector2(ag["pos"])
			if (ap - hpos).dot(back) >= -10.0 and ap.distance_to(korigin) <= 86.0:
				ag["hp"] = maxi(0, int(ag.get("hp", 3)) - 2)
				ag["stun_t"] = maxf(float(ag.get("stun_t", 0.0)), 1.1)
				hit_any = true
		if hit_any:
			oc.report_crime(region, "assault", korigin, "", 48.0)
	return true


func get_nearest_vehicle_prompt(pos: Vector2) -> Dictionary:
	if driving_vehicle_id >= 0:
		var cur_k := int(vehicles_meta.get(driving_vehicle_id, {}).get("kind", 0))
		var exit_lbl := "Dismount Horse" if cur_k == 3 else "Hop Off Cart/Barge"
		return {"id": "rage_exit_veh", "name": exit_lbl, "pos": pos, "radius": 48.0, "callback": func(): toggle_drive_nearest()}
	var core := ensure_core()
	if core != null and not _vehicles_snap.is_empty():
		var vid := int(core.call("get_nearest_vehicle", pos.x, pos.y, 96.0))
		var enc_active := not _active_encounter.is_empty() and int(_active_encounter.get("state", ENC_NONE)) == ENC_ACTIVE
		var skip_broken_cart := enc_active and int(_active_encounter.get("kind", -1)) == ENC_BROKEN_WHEEL_CART and vid == int(_active_encounter.get("veh_id", -1))
		if vid >= 0 and not skip_broken_cart:
			var vpos := _get_vehicle_pos(vid)
			var kind := int(vehicles_meta.get(vid, {}).get("kind", 0))
			var label := "Steer Canal Barge" if kind == 2 else ("Mount Saddle Horse" if kind == 3 else "Drive Cargo Wagon")
			return {"id": "rage_drive_%d" % vid, "name": label, "pos": vpos, "radius": 96.0, "callback": func(): toggle_drive_nearest()}
	# When no usable vehicle is within 96px (or near active broken-cart encounter): offer encounter focal action or RDR2 quick social beat
	var enc_prompt := _get_active_encounter_prompt(pos)
	if not enc_prompt.is_empty():
		return enc_prompt
	return _get_quick_social_prompt(pos)


func _get_vehicle_pos(vid: int) -> Vector2:
	var stride := 20
	var n := _vehicles_snap.size() / stride
	for i in range(n):
		var b := i * stride
		if int(_vehicles_snap[b]) == vid:
			return Vector2(_vehicles_snap[b + 2], _vehicles_snap[b + 3])
	return Vector2.ZERO


func get_driven_vehicle_telemetry() -> Dictionary:
	if driving_vehicle_id < 0:
		return {}
	var stride := 20
	var n := _vehicles_snap.size() / stride
	for i in range(n):
		var b := i * stride
		if int(_vehicles_snap[b]) == driving_vehicle_id:
			var pmask := int(_vehicles_snap[b + 15])
			var w_ok := 0
			for wi in range(4):
				if (pmask & (1 << wi)) != 0:
					w_ok += 1
			var r_ok := (1 if (pmask & (1 << 4)) != 0 else 0) + (1 if (pmask & (1 << 5)) != 0 else 0)
			return {
				"kind": int(_vehicles_snap[b + 1]),
				"gait_level": int(_vehicles_snap[b + 10]),
				"wheels_ok": w_ok,
				"rails_ok": r_ok,
				"hitch_ok": (pmask & (1 << 7)) != 0,
				"rear_t": _vehicles_snap[b + 17],
				"kick_t": _vehicles_snap[b + 18] if int(_vehicles_snap[b + 1]) == 3 else 0.0,
				"speed": Vector2(_vehicles_snap[b + 8], _vehicles_snap[b + 9]).length(),
				"horse_heading": _vehicles_snap[b + 7],
				"wagon_heading": _vehicles_snap[b + 4],
			}
	return {}


func apply_knife_impulse(tip_pos: Vector2, dir: Vector2) -> void:
	var core := ensure_core()
	if core == null or region == null or region.get("organic_crime") == null:
		return
	var nd := dir.normalized() if dir.length_squared() > 0.01 else Vector2.DOWN
	for ag: Dictionary in region.organic_crime.agents:
		if Vector2(ag["pos"]).distance_to(tip_pos) <= 52.0:
			var rid := register_agent_dict(ag)
			if rid >= 0:
				core.call("apply_actor_impulse", rid, nd.x * 135.0, nd.y * 135.0, 58.0)


func trigger_shockwave(pos: Vector2, radius: float, impulse: float, ignite: bool = true) -> int:
	var core := ensure_core()
	if core == null:
		return 0
	var hits := int(core.call("trigger_shockwave", pos.x, pos.y, radius, impulse, ignite))
	emit_acoustic_event(3, pos, maxf(radius * 1.9, 260.0), clampf(impulse / 220.0, 0.8, 2.2))
	return hits


func apply_directional_gust(origin: Vector2, dir: Vector2, range_px: float, cone_cos: float, impulse: float) -> int:
	var core := ensure_core()
	if core == null:
		return 0
	var nd := dir.normalized() if dir.length_squared() > 0.01 else Vector2.RIGHT
	var hits := int(core.call("apply_directional_gust", origin.x, origin.y, nd.x, nd.y, range_px, cone_cos, impulse))
	emit_acoustic_event(4, origin + nd * (range_px * 0.45), maxf(range_px * 1.35, 240.0), 1.35)
	return hits


func set_actor_carried(agent_id: String, active: bool, pos: Vector2, z_px: float, vel: Vector2 = Vector2.ZERO, vz: float = 0.0) -> bool:
	var core := ensure_core()
	if core == null or region == null:
		return false
	var rid := _lookup_actor_id(agent_id)
	if rid < 0 and active and region.get("organic_crime") != null:
		var ag: Dictionary = region.organic_crime.find_agent(agent_id)
		if not ag.is_empty():
			var off: Vector2 = _mounted_regions.get(region_id, {}).get("offset", Vector2.ZERO) if open_world_mode else Vector2.ZERO
			rid = register_agent_dict(ag, off, region_id if open_world_mode else "")
	if rid < 0:
		return false
	core.call("set_actor_carried", rid, active, pos.x, pos.y, z_px, vel.x, vel.y, vz)
	return true


func set_vehicle_airlifted(veh_id: int, active: bool, pos: Vector2, z_px: float, heading: float, vel: Vector2 = Vector2.ZERO) -> bool:
	var core := ensure_core()
	if core == null or veh_id < 0:
		return false
	core.call("set_vehicle_airlifted", veh_id, active, pos.x, pos.y, z_px, heading, vel.x, vel.y)
	return true


func find_nearest_airliftable_vehicle(pos: Vector2, max_dist: float = 115.0) -> int:
	var core := ensure_core()
	if core == null:
		return -1
	var vid := int(core.call("get_nearest_vehicle", pos.x, pos.y, max_dist))
	if vid >= 0 and vid == driving_vehicle_id:
		return -1
	return vid


func set_weather_and_time(weather_kind: int, hour: float = -1.0) -> void:
	var core := ensure_core()
	if core != null:
		core.call("set_weather_and_time", weather_kind, hour)


func prepare_portal_handoff(to_region: String, spawn_pos: Vector2, dir_hint: Vector2) -> void:
	var core := ensure_core()
	if core == null or region == null or region.player == null:
		return
	core.call("prepare_border_transition", region_id, to_region, region.player.position.x, region.player.position.y, spawn_pos.x, spawn_pos.y, dir_hint.x, dir_hint.y)
	driving_vehicle_id = -1


func is_actor_ragdolling(agent_id: String) -> bool:
	var rid := _lookup_actor_id(agent_id)
	if rid < 0:
		return false
	return int(_actor_states.get(rid, 0)) != 0


func _flush_grounded_actors_bulk(core: RefCounted) -> void:
	if _bulk_sync_buf.is_empty():
		return
	if core.has_method("sync_grounded_actors_bulk"):
		core.call("sync_grounded_actors_bulk", _bulk_sync_buf)
	else:
		var n := _bulk_sync_buf.size() / 5
		for i in range(n):
			var b := i * 5
			core.call("sync_grounded_actor", int(_bulk_sync_buf[b]), _bulk_sync_buf[b + 1], _bulk_sync_buf[b + 2], _bulk_sync_buf[b + 3], _bulk_sync_buf[b + 4])


func step(delta: float, mounted_regions_override: Dictionary = {}) -> void:
	var core := ensure_core()
	if core == null:
		return
	if not open_world_mode and region == null:
		return

	var ppos: Vector2 = _player_global_pos()
	var pvel: Vector2 = region.player.velocity if (region != null and region.player != null) else Vector2.ZERO

	_bulk_sync_buf.clear()
	var oc = region.get("organic_crime") if region != null else null
	if open_world_mode:
		var active_map: Dictionary = mounted_regions_override if not mounted_regions_override.is_empty() else _mounted_regions
		for chunk_rid in active_map.keys():
			var entry = active_map[chunk_rid]
			var reg_node: Node2D = null
			var off := Vector2.ZERO
			if entry is Dictionary:
				reg_node = entry.get("region", null)
				off = entry.get("offset", Vector2.ZERO)
			elif entry is Node2D:
				reg_node = entry
				off = _mounted_regions.get(chunk_rid, {}).get("offset", reg_node.position)
			if reg_node == null or not is_instance_valid(reg_node):
				continue
			var chunk_oc = reg_node.get("organic_crime")
			if chunk_oc == null:
				continue
			for ag: Dictionary in chunk_oc.agents:
				var gpos := Vector2(ag["pos"]) + off
				if gpos.distance_squared_to(ppos) > OPEN_WORLD_ACTOR_SYNC_DIST_SQ:
					continue
				var rid := register_agent_dict(ag, off, str(chunk_rid))
				if rid >= 0 and int(_actor_states.get(rid, 0)) == 0:
					_bulk_sync_buf.append(float(rid))
					_bulk_sync_buf.append(gpos.x)
					_bulk_sync_buf.append(gpos.y)
					_bulk_sync_buf.append(0.0)
					_bulk_sync_buf.append(0.0)
	elif oc != null:
		for ag: Dictionary in oc.agents:
			var rid := register_agent_dict(ag)
			if rid >= 0 and int(_actor_states.get(rid, 0)) == 0:
				var apos := Vector2(ag["pos"])
				_bulk_sync_buf.append(float(rid))
				_bulk_sync_buf.append(apos.x)
				_bulk_sync_buf.append(apos.y)
				_bulk_sync_buf.append(0.0)
				_bulk_sync_buf.append(0.0)
	_flush_grounded_actors_bulk(core)

	# Forward SandboxPhysicsHelper rope tethers involving NPCs & vehicles
	var sb = region.get("sandbox_physics") if region != null else null
	if sb != null:
		var active_off: Vector2 = _mounted_regions.get(region_id, {}).get("offset", Vector2.ZERO) if open_world_mode else Vector2.ZERO
		for t: Dictionary in sb.tethers:
			var ea: Dictionary = t["a"]
			var eb: Dictionary = t["b"]
			var max_l := float(t.get("max_len", 84.0))
			if str(ea.get("kind", "")) == "npc":
				var aid := _lookup_actor_id(str(ea.get("id", "")))
				if aid >= 0:
					var pb := Vector2(sb._get_endpoint_pos(region, eb))
					if pb.is_finite():
						pb += active_off
						core.call("apply_rope_tether_force", aid, pb.x, pb.y, max_l, 340.0)
			elif str(eb.get("kind", "")) == "npc":
				var bid := _lookup_actor_id(str(eb.get("id", "")))
				if bid >= 0:
					var pa := Vector2(sb._get_endpoint_pos(region, ea))
					if pa.is_finite():
						pa += active_off
						core.call("apply_rope_tether_force", bid, pa.x, pa.y, max_l, 340.0)

	# Drive vehicle if mounted
	if driving_vehicle_id >= 0 and region != null and region.player != null:
		var blocked: bool = region.ui != null and region.ui.is_blocking_gameplay()
		var thr := 0.0
		var st := 0.0
		var hb := false
		if not blocked:
			var sprint_held := Input.is_action_pressed("sprint") or Input.is_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_SHIFT) or Input.get_action_strength("sprint") > 0.35
			var vkind := int(vehicles_meta.get(driving_vehicle_id, {}).get("kind", 0))
			if vkind == 3:
				var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
				var yaw: float = float(region.player.camera_yaw_rad)
				if absf(yaw) > 0.001 and mv.length_squared() > 0.01:
					mv = mv.rotated(-yaw)
				if sprint_held and mv.length_squared() <= 0.01:
					var hdg := float(get_driven_vehicle_telemetry().get("horse_heading", 0.0))
					mv = Vector2.from_angle(hdg)
				var mult := 2.0 if sprint_held else 1.0
				thr = mv.x * mult
				st = mv.y * mult
			else:
				thr = Input.get_axis("move_down", "move_up")
				if sprint_held and thr >= 0.0:
					thr = 2.0
				st = Input.get_axis("move_left", "move_right")
			hb = Input.is_action_pressed("dodge")
		core.call("set_vehicle_controls", driving_vehicle_id, -2, thr, st, hb)

	core.call("step_simulation", delta, ppos.x, ppos.y, pvel.x, pvel.y)

	_actors_snap = core.call("get_actors_snapshot")
	_vehicles_snap = core.call("get_vehicles_snapshot")
	_props_snap = core.call("get_destructibles_snapshot")
	_splinters_snap = core.call("get_splinters_snapshot")
	_detached_snap = core.call("get_detached_parts_snapshot")
	_fires_snap = core.call("get_fire_zones_snapshot")
	_env_state = core.call("get_world_env_state")
	if core.has_method("get_social_snapshot"):
		_social_snap = core.call("get_social_snapshot")
		_rebuild_social_cache()
	if core.has_method("get_active_encounter_snapshot"):
		_enc_snap = core.call("get_active_encounter_snapshot")

	var imp := float(core.call("consume_impact_event"))
	if imp > 45.0:
		if imp > 130.0:
			SoundManager.play_ballista()
		else:
			SoundManager.play_hit()
		emit_acoustic_event(2, ppos, clampf(160.0 + imp * 0.7, 160.0, 320.0), clampf(imp / 110.0, 0.7, 2.0))
		if region != null and region.get("director") != null:
			region.director.trigger_camera_shake(clampf(imp * 0.05, 3.0, 10.0), 0.24)

	_sync_back_to_region(oc, mounted_regions_override)
	_step_living_encounters(delta, ppos)


func _sync_back_to_region(oc, mounted_regions_override: Dictionary = {}) -> void:
	_actor_states.clear()
	var a_stride := 24
	var a_count := _actors_snap.size() / a_stride
	var active_map: Dictionary = mounted_regions_override if not mounted_regions_override.is_empty() else _mounted_regions
	for i in range(a_count):
		var b := i * a_stride
		var rid := int(_actors_snap[b])
		var st := int(_actors_snap[b + 1])
		_actor_states[rid] = st
		if st == 0 or not actor_id_to_agent.has(rid):
			continue
		var target_reg: Node2D = region
		var target_oc = oc
		var off := Vector2.ZERO
		if open_world_mode and _actor_region_map.has(rid):
			var owner_rid := str(_actor_region_map[rid])
			if active_map.has(owner_rid):
				var entry = active_map[owner_rid]
				if entry is Dictionary:
					target_reg = entry.get("region", null)
					off = entry.get("offset", Vector2.ZERO)
				elif entry is Node2D:
					target_reg = entry
					off = _mounted_regions.get(owner_rid, {}).get("offset", target_reg.position)
				target_oc = target_reg.get("organic_crime") if (target_reg != null and is_instance_valid(target_reg)) else null
			else:
				continue
		if target_oc == null:
			continue
		var ag: Dictionary = target_oc.find_agent(str(actor_id_to_agent[rid]))
		if ag.is_empty():
			continue
		var nx := _actors_snap[b + 2] - off.x
		var ny := _actors_snap[b + 3] - off.y
		ag["pos"] = Vector2(nx, ny)
		if st == 5:  # IN_WATER
			if not bool(_last_water_splashed.get(rid, false)):
				_last_water_splashed[rid] = true
				SoundManager.play_splash()
			ag["in_water"] = true
			ag["hp"] = 0
			ag["state"] = "in_water"
		elif st in [1, 2, 3, 4, 6]:
			ag["stun_t"] = maxf(float(ag.get("stun_t", 0.0)), 0.15)
		elif st == 7:
			ag["hp"] = 0
			ag["state"] = "downed"
		target_oc._sync_to_ref(ag, target_reg)

	if driving_vehicle_id >= 0 and region != null and region.player != null:
		var v_stride := 20
		var v_count := _vehicles_snap.size() / v_stride
		for vi in range(v_count):
			var vb := vi * v_stride
			if int(_vehicles_snap[vb]) == driving_vehicle_id:
				var vkind := int(_vehicles_snap[vb + 1])
				var vx := _vehicles_snap[vb + 2]
				var vy := _vehicles_snap[vb + 3]
				var hdg := _vehicles_snap[vb + 4]
				var g_lv := int(_vehicles_snap[vb + 10])
				var beat_mul := 0.95 if absf(float(g_lv)) >= 4.0 else 0.65
				var beat := int(floorf(_vehicles_snap[vb + 11] * beat_mul))
				if absf(float(g_lv)) >= 1.0 and beat != _last_hoof_beat:
					_last_hoof_beat = beat
					SoundManager.play_step(absf(float(g_lv)) >= 3.0)
				var seat_off := 0.0 if vkind == 3 else (-28.0 if vkind == 2 else 24.0)
				var seat2 := Vector2(vx, vy) + Vector2.from_angle(hdg) * seat_off
				region.player.position = _to_local_player_pos(seat2)
				region.player.facing = Vector2.from_angle(hdg)
				if region.player.has_method("_update_sprite"):
					region.player.call("_update_sprite")
				break


func get_actors_snapshot() -> PackedFloat32Array: return _actors_snap
func get_vehicles_snapshot() -> PackedFloat32Array: return _vehicles_snap
func get_props_snapshot() -> PackedFloat32Array: return _props_snap
func get_splinters_snapshot() -> PackedFloat32Array: return _splinters_snap
func get_detached_parts_snapshot() -> PackedFloat32Array: return _detached_snap
func get_fire_zones_snapshot() -> PackedFloat32Array: return _fires_snap
func get_env_state() -> PackedFloat32Array: return _env_state
func get_social_snapshot() -> PackedFloat32Array: return _social_snap
func get_active_encounter_snapshot() -> PackedFloat32Array: return _enc_snap


# ==============================================================================
# Living World Social Matrix, Acoustic Bus & Spatial Random Encounter Director
# ==============================================================================

func _biome_mask_for_region(rid: String) -> int:
	match rid:
		"bruges_city", "ghent_city", "louvain", "bruges":
			return BIOME_CITY | BIOME_CANAL
		"meuse_crossroads", "outskirts":
			return BIOME_ROAD | BIOME_CITY
		"brabant_fens", "wilds", "old_heverlee":
			return BIOME_WILDS | BIOME_ROAD
		"rage_proving_grounds":
			return BIOME_PROVING
		_:
			return 0


func set_encounter_region(rid: String, biome_override: int = 0) -> void:
	var mask := biome_override if biome_override != 0 else _biome_mask_for_region(rid)
	var core := ensure_core()
	if core != null and core.has_method("set_encounter_region"):
		core.call("set_encounter_region", rid, mask)


func emit_acoustic_event(kind: int, pos: Vector2, radius: float, intensity: float = 1.0) -> void:
	var core := ensure_core()
	if core != null and core.has_method("emit_acoustic_event"):
		core.call("emit_acoustic_event", kind, pos.x, pos.y, radius, intensity)
	if region != null and region.get("organic_crime") != null and region.organic_crime.has_method("on_acoustic_chaos"):
		var local_pos := _to_local_player_pos(pos)
		region.organic_crime.on_acoustic_chaos(region, kind, local_pos, radius)


func register_social_actor(actor_id: int, faction: int, base_mood: float = 0.0) -> void:
	var core := ensure_core()
	if core != null and core.has_method("register_social_actor"):
		core.call("register_social_actor", actor_id, faction, base_mood)
	else:
		_fb_social[actor_id] = {"mood": base_mood, "fear": 0.0, "familiarity": 0.0, "mem_flags": 0, "follow_alert": false, "routine_phase": 1}


func record_social_action(agent_id: String, action_kind: int, delta_mood: float, mem_bit: int) -> void:
	var rid := _lookup_actor_id(agent_id)
	if rid < 0:
		return
	var core := ensure_core()
	if core != null and core.has_method("record_social_action"):
		core.call("record_social_action", rid, action_kind, delta_mood, mem_bit)
		if core.has_method("get_social_snapshot"):
			_social_snap = core.call("get_social_snapshot")
			_rebuild_social_cache()
	else:
		var st: Dictionary = _fb_social.get(rid, {"mood": 0.0, "fear": 0.0, "familiarity": 0.0, "mem_flags": 0, "follow_alert": false, "routine_phase": 1})
		st["mood"] = clampf(float(st["mood"]) + delta_mood, -1.0, 1.0)
		st["mem_flags"] = int(st["mem_flags"]) | mem_bit
		_fb_social[rid] = st


func propagate_gossip(agent_id: String, radius: float = 180.0) -> int:
	var rid := _lookup_actor_id(agent_id)
	if rid < 0:
		return 0
	var core := ensure_core()
	if core != null and core.has_method("propagate_gossip"):
		var reached := int(core.call("propagate_gossip", rid, radius))
		if core.has_method("get_social_snapshot"):
			_social_snap = core.call("get_social_snapshot")
			_rebuild_social_cache()
		return reached
	return 0


func _rebuild_social_cache() -> void:
	_social_by_actor.clear()
	var stride := 8
	var n := _social_snap.size() / stride
	for i in range(n):
		var b := i * stride
		var aid := int(_social_snap[b])
		_social_by_actor[aid] = {
			"actor_id": aid,
			"mood": _social_snap[b + 1],
			"fear": _social_snap[b + 2],
			"familiarity": _social_snap[b + 3],
			"mem_flags": int(_social_snap[b + 4]),
			"follow_alert": _social_snap[b + 5] >= 0.5,
			"routine_phase": int(_social_snap[b + 6]),
			"gossip_cd": _social_snap[b + 7],
		}


func get_actor_social(agent_id: String) -> Dictionary:
	var rid := _lookup_actor_id(agent_id)
	if rid < 0:
		return {}
	if _social_by_actor.has(rid):
		return _social_by_actor[rid]
	return _fb_social.get(rid, {})


func force_trigger_encounter(kind: int, pos: Vector2) -> int:
	_clear_active_encounter_runtime()
	var core := ensure_core()
	var uid := 0
	if core != null and core.has_method("force_trigger_encounter"):
		uid = int(core.call("force_trigger_encounter", kind, pos.x, pos.y))
		if core.has_method("get_active_encounter_snapshot"):
			_enc_snap = core.call("get_active_encounter_snapshot")
	else:
		_fb_enc_uid += 1
		uid = _fb_enc_uid
		_fb_encounter = {"uid": uid, "kind": kind, "state": ENC_ACTIVE, "pos": pos, "timer": 0.0, "max_timer": 75.0}
	if uid > 0:
		_materialize_encounter(uid, kind, pos)
	return uid


func resolve_active_encounter(outcome_state: int = ENC_RESOLVED_GOOD, reason: String = "") -> bool:
	if _active_encounter.is_empty():
		return false
	var uid := int(_active_encounter.get("uid", 0))
	var kind := int(_active_encounter.get("kind", 0))
	var epos := Vector2(_active_encounter.get("pos", Vector2.ZERO))
	var oc = region.get("organic_crime") if region != null else null
	var rid := region_id

	var core := ensure_core()
	if core != null and core.has_method("resolve_encounter"):
		core.call("resolve_encounter", uid, outcome_state)
		if core.has_method("get_active_encounter_snapshot"):
			_enc_snap = core.call("get_active_encounter_snapshot")
	elif not _fb_encounter.is_empty():
		_fb_encounter["state"] = outcome_state

	if outcome_state == ENC_RESOLVED_GOOD:
		var coin_reward := 0
		var thank_line := "Bless you, lad—Flanders needs more like you!"
		match kind:
			ENC_BROKEN_WHEEL_CART:
				coin_reward = 4
				thank_line = "Axle's straight! Take four groschen, lad!"
				if not rid.is_empty():
					GameState.add_district_notoriety(rid, -5.0)
			ENC_PICKPOCKET_CHASE:
				coin_reward = 5
				thank_line = "You stopped the cutpurse! Five groschen for you!"
				if not rid.is_empty():
					GameState.add_district_notoriety(rid, -6.0)
			ENC_TAVERN_SCUFFLE:
				coin_reward = 2
				thank_line = "Fair enough, boy—we'll cool our heads over ale."
				if oc != null:
					for aid: String in _active_encounter.get("agent_ids", []):
						var ag: Dictionary = oc.find_agent(aid)
						if not ag.is_empty():
							ag["state"] = "normal"
							ag["bark"] = thank_line
							ag["bark_t"] = 2.8
			ENC_RUNAWAY_STEED:
				coin_reward = 4
				thank_line = "Easy, lad—you've got calm hands! Four groschen!"
			ENC_ROADSIDE_AMBUSHER:
				if reason == "toll":
					GameState.player_coins = maxi(0, GameState.player_coins - 3)
					thank_line = "Smart boy. Walk on down the lane."
				else:
					coin_reward = 6
					thank_line = "Keep the coin—we're running!"
			ENC_TOWN_CRIER_CROWD:
				if GameState.player_coins >= 1:
					GameState.player_coins -= 1
				thank_line = "A generous hand! Hear it all—good fortune on this lad!"
				if not rid.is_empty():
					GameState.add_district_notoriety(rid, -4.0)
			ENC_STRANDED_PILGRIM_STORM:
				coin_reward = 3
				thank_line = "Warmth at last! Heaven guard your wings and road, lad."
		if coin_reward > 0:
			GameState.player_coins += coin_reward
		GameState.emit_signal("state_updated")
		SoundManager.play_chime()
		if region != null and region.get("ui") != null:
			region.ui.refresh_hud()
		if oc != null:
			var lead_id := str(_active_encounter.get("lead_agent_id", ""))
			var lead_ag: Dictionary = oc.find_agent(lead_id)
			if not lead_ag.is_empty():
				lead_ag["bark"] = thank_line
				lead_ag["bark_t"] = 3.2
			if oc.has_method("spread_rumor"):
				oc.spread_rumor(region, epos, 1, 0.55, 260.0)
	elif outcome_state == ENC_RESOLVED_BAD:
		if oc != null and oc.has_method("spread_rumor"):
			oc.spread_rumor(region, epos, 8, -0.35, 220.0)

	_active_encounter["state"] = outcome_state
	_active_encounter["cleanup_t"] = 4.5
	return true


func _clear_active_encounter_runtime() -> void:
	if not _active_encounter.is_empty():
		var uid := int(_active_encounter.get("uid", 0))
		if region != null and region.get("organic_crime") != null and region.organic_crime.has_method("remove_encounter_agents"):
			region.organic_crime.remove_encounter_agents(uid)
	_active_encounter.clear()


func _spawn_enc_agent(uid: int, suffix: String, cname: String, faction: String, tex: String, pos: Vector2, role: String, bark: String, courage: float = 0.45, state: String = "normal") -> Dictionary:
	if region == null or region.get("organic_crime") == null:
		return {}
	var off: Vector2 = _mounted_regions.get(region_id, {}).get("offset", Vector2.ZERO) if open_world_mode else Vector2.ZERO
	var local_p := pos - off
	var ag: Dictionary = region.organic_crime.register_agent({
		"id": "enc_%d_%s" % [uid, suffix],
		"name": cname,
		"faction": faction,
		"tex": tex,
		"courage": courage,
		"pos": local_p,
		"dir": Vector2.DOWN,
		"hp": 3,
		"state": state,
		"bark": bark,
		"bark_t": 3.8,
		"encounter_uid": uid,
		"encounter_role": role,
	})
	register_agent_dict(ag, off, region_id if open_world_mode else "")
	return ag


func _materialize_encounter(uid: int, kind: int, pos: Vector2) -> void:
	var core := ensure_core()
	var agent_ids: Array[String] = []
	var prop_ids: Array[int] = []
	var veh_id: int = -1
	var lead_id := ""
	var target_id := ""
	var prompt_name := "Investigate"

	match kind:
		ENC_BROKEN_WHEEL_CART:
			prompt_name = "Right Broken Cart"
			veh_id = spawn_vehicle(0, pos, 0.25, "merchant")
			if core != null and veh_id >= 0:
				core.call("damage_vehicle_part", veh_id, 1)  # PART_WHEEL_FL -> rolling wheel!
			prop_ids.append(spawn_destructible(1, pos + Vector2(-46.0, 22.0), 95.0, false))
			prop_ids.append(spawn_destructible(1, pos + Vector2(44.0, 26.0), 95.0, false))
			var carter := _spawn_enc_agent(uid, "carter", "Stranded Carter", "merchant", "npc_city_cooper", pos + Vector2(0.0, 42.0), "carter", "Curse these cobbles—my axle's jammed!", 0.55)
			if not carter.is_empty():
				lead_id = str(carter["id"])
				agent_ids.append(lead_id)
			emit_acoustic_event(2, pos, 220.0, 0.9)

		ENC_PICKPOCKET_CHASE:
			prompt_name = "Stop Pickpocket"
			var merch := _spawn_enc_agent(uid, "merch", "Robbed Merchant", "merchant", "npc_city_burgher", pos + Vector2(-38.0, 0.0), "victim", "Stop him! He's got my silver!", 0.45)
			var thief := _spawn_enc_agent(uid, "thief", "Fleet Cutpurse", "smuggler", "npc_city_sailor", pos + Vector2(28.0, -8.0), "thief", "Catch me if you can, fat purse!", 0.35)
			if not merch.is_empty():
				lead_id = str(merch["id"])
				agent_ids.append(lead_id)
			if not thief.is_empty():
				target_id = str(thief["id"])
				agent_ids.append(target_id)
			emit_acoustic_event(0, pos, 240.0, 1.0)

		ENC_TAVERN_SCUFFLE:
			prompt_name = "Break Up Scuffle"
			var b1 := _spawn_enc_agent(uid, "brawler1", "Tipsy Dockhand", "smuggler", "npc_dockhand", pos + Vector2(-24.0, 0.0), "brawler", "That's my groschen, you cheat!", 0.65, "fight_faction")
			var b2 := _spawn_enc_agent(uid, "brawler2", "Rowdy Cooper", "merchant", "npc_city_cooper", pos + Vector2(24.0, 0.0), "brawler", "Say that again and lose a tooth!", 0.65, "fight_faction")
			if not b1.is_empty():
				b1["target_id"] = "merchant"
				lead_id = str(b1["id"])
				agent_ids.append(lead_id)
			if not b2.is_empty():
				b2["target_id"] = "smuggler"
				agent_ids.append(str(b2["id"]))
			emit_acoustic_event(1, pos, 220.0, 1.1)

		ENC_RUNAWAY_STEED:
			prompt_name = "Calm Runaway Steed"
			veh_id = spawn_vehicle(3, pos + Vector2(30.0, 0.0), 0.15, "merchant")
			var hand := _spawn_enc_agent(uid, "stablehand", "Stablehand", "civilian", "npc_villager_herdsman", pos + Vector2(-34.0, 10.0), "owner", "Whoa! Catch that gelding before he bolts!", 0.42)
			if not hand.is_empty():
				lead_id = str(hand["id"])
				agent_ids.append(lead_id)
			emit_acoustic_event(0, pos, 220.0, 1.1)

		ENC_ROADSIDE_AMBUSHER:
			prompt_name = "Pay Toll (3g)"
			prop_ids.append(spawn_destructible(2, pos + Vector2(0.0, -28.0), 85.0, false))
			prop_ids.append(spawn_destructible(3, pos + Vector2(44.0, -18.0), 75.0, true))
			var h1 := _spawn_enc_agent(uid, "bandit1", "Roadside Cutthroat", "smuggler", "npc_church_hunter", pos + Vector2(-28.0, 12.0), "bandit", "Empty your pockets, boy—quietly.", 0.62)
			var h2 := _spawn_enc_agent(uid, "bandit2", "Toll-Waylayer", "smuggler", "npc_city_sailor", pos + Vector2(32.0, 16.0), "bandit", "No silver, no passage down this road.", 0.58)
			if not h1.is_empty():
				lead_id = str(h1["id"])
				agent_ids.append(lead_id)
			if not h2.is_empty():
				agent_ids.append(str(h2["id"]))

		ENC_TOWN_CRIER_CROWD:
			prompt_name = "Tip Town Crier"
			var news := _compose_town_crier_news()
			var crier := _spawn_enc_agent(uid, "crier", "Town Crier", "civilian", "npc_louvain_scholar", pos, "crier", news, 0.40)
			var l1 := _spawn_enc_agent(uid, "listener1", "Fishwife", "civilian", "npc_city_fishwife", pos + Vector2(-32.0, 26.0), "listener", "Did you hear that?!", 0.35)
			var l2 := _spawn_enc_agent(uid, "listener2", "Apprentice", "civilian", "npc_city_apprentice", pos + Vector2(32.0, 24.0), "listener", "Saints preserve Flanders...", 0.35)
			if not crier.is_empty():
				lead_id = str(crier["id"])
				agent_ids.append(lead_id)
			if not l1.is_empty():
				agent_ids.append(str(l1["id"]))
			if not l2.is_empty():
				agent_ids.append(str(l2["id"]))

		ENC_STRANDED_PILGRIM_STORM:
			prompt_name = "Share Tinder"
			prop_ids.append(spawn_destructible(1, pos + Vector2(28.0, 8.0), 90.0, false))
			var pilg := _spawn_enc_agent(uid, "pilgrim", "Stranded Pilgrim", "civilian", "npc_city_monk", pos, "pilgrim", "Saints preserve us—my lantern died in this squall!", 0.38)
			if not pilg.is_empty():
				lead_id = str(pilg["id"])
				agent_ids.append(lead_id)

	_active_encounter = {
		"uid": uid,
		"kind": kind,
		"state": ENC_ACTIVE,
		"pos": pos,
		"veh_id": veh_id,
		"prop_ids": prop_ids,
		"agent_ids": agent_ids,
		"lead_agent_id": lead_id,
		"target_agent_id": target_id,
		"prompt_name": prompt_name,
		"cleanup_t": -1.0,
		"flee_dir": Vector2(1.0, 0.15).normalized(),
	}


func _compose_town_crier_news() -> String:
	var not_v := float(GameState.get_district_notoriety(region_id)) if not region_id.is_empty() else 0.0
	if not_v >= 25.0:
		return "Hear ye! Watch captains seek a young troublemaker on the cobbles!"
	if GameState.active_companion_stage >= 2:
		return "Hear ye! Travellers swear a black-and-gold winged shadow crossed the belfry!"
	return "Hear ye! Wool from Ghent and salt from Port of Bruges hold fair weight today!"


func _step_living_encounters(delta: float, ppos: Vector2) -> void:
	_last_social_greet_t = maxf(0.0, _last_social_greet_t - delta)
	# Detect organically spawned C++ encounter from snapshot
	if _enc_snap.size() >= 7:
		var snap_uid := int(_enc_snap[0])
		var snap_kind := int(_enc_snap[1])
		var snap_state := int(_enc_snap[2])
		var snap_pos := Vector2(_enc_snap[3], _enc_snap[4])
		if snap_state == ENC_ACTIVE and int(_active_encounter.get("uid", 0)) != snap_uid:
			_clear_active_encounter_runtime()
			_materialize_encounter(snap_uid, snap_kind, snap_pos)
		elif snap_state == ENC_EXPIRED and int(_active_encounter.get("uid", 0)) == snap_uid and int(_active_encounter.get("state", 0)) == ENC_ACTIVE:
			_active_encounter["state"] = ENC_EXPIRED
			_active_encounter["cleanup_t"] = 2.0

	if _active_encounter.is_empty():
		return

	var est := int(_active_encounter.get("state", ENC_NONE))
	if est != ENC_ACTIVE:
		var ct := float(_active_encounter.get("cleanup_t", 0.0)) - delta
		_active_encounter["cleanup_t"] = ct
		if ct <= 0.0:
			_clear_active_encounter_runtime()
		return

	var oc = region.get("organic_crime") if region != null else null
	var kind := int(_active_encounter.get("kind", 0))
	var epos := Vector2(_active_encounter.get("pos", Vector2.ZERO))

	match kind:
		ENC_BROKEN_WHEEL_CART:
			# Check if crates were smashed by player
			var smashed := 0
			for pid: int in _active_encounter.get("prop_ids", []):
				if _is_destructible_broken(pid):
					smashed += 1
			if smashed >= 2:
				if oc != null:
					oc.report_crime(region, "theft", _to_local_player_pos(epos), str(_active_encounter.get("lead_agent_id", "")), 28.0)
				resolve_active_encounter(ENC_RESOLVED_BAD, "crates_smashed")

		ENC_PICKPOCKET_CHASE:
			if oc != null:
				var tid := str(_active_encounter.get("target_agent_id", ""))
				var thief: Dictionary = oc.find_agent(tid)
				if not thief.is_empty():
					if is_actor_ragdolling(tid) or int(thief.get("hp", 3)) <= 1 or float(thief.get("stun_t", 0.0)) > 0.0 or bool(thief.get("in_water", false)):
						resolve_active_encounter(ENC_RESOLVED_GOOD, "thief_stopped")
					else:
						var fdir := Vector2(_active_encounter.get("flee_dir", Vector2.RIGHT))
						thief["pos"] = Vector2(thief["pos"]) + fdir * 52.0 * delta
						thief["dir"] = fdir
						if Vector2(thief["pos"]).distance_to(_to_local_player_pos(epos)) > 420.0:
							resolve_active_encounter(ENC_RESOLVED_BAD, "thief_escaped")

		ENC_RUNAWAY_STEED:
			var vid := int(_active_encounter.get("veh_id", -1))
			if vid >= 0 and driving_vehicle_id == vid:
				var hpos := _get_vehicle_pos(vid)
				if hpos.distance_to(epos) <= 95.0:
					resolve_active_encounter(ENC_RESOLVED_GOOD, "steed_returned")
				elif hpos.distance_to(epos) > 340.0:
					if oc != null:
						oc.report_crime(region, "theft", _to_local_player_pos(hpos), str(_active_encounter.get("lead_agent_id", "")), 30.0)
					resolve_active_encounter(ENC_RESOLVED_BAD, "steed_stolen")

		ENC_ROADSIDE_AMBUSHER:
			if oc != null:
				var dragon_scare := GameState.active_companion_stage >= 2 and GameState.companion_posture != "sling" and ppos.distance_to(epos) <= 150.0
				var all_neutralized := true
				for aid: String in _active_encounter.get("agent_ids", []):
					var ag: Dictionary = oc.find_agent(aid)
					if not ag.is_empty() and int(ag.get("hp", 0)) > 0 and not bool(ag.get("in_water", false)) and not is_actor_ragdolling(aid):
						all_neutralized = false
				if dragon_scare or all_neutralized:
					resolve_active_encounter(ENC_RESOLVED_GOOD, "ambush_broken")

		ENC_STRANDED_PILGRIM_STORM:
			# Auto-resolve if a FireZone is burning right beside the pilgrim!
			var fstride := 5
			for fi in range(_fires_snap.size() / fstride):
				var fb := fi * fstride
				if Vector2(_fires_snap[fb], _fires_snap[fb + 1]).distance_to(epos) <= 95.0 and _fires_snap[fb + 3] > 0.1:
					resolve_active_encounter(ENC_RESOLVED_GOOD, "fire_lit")
					break


func _is_destructible_broken(pid: int) -> bool:
	var stride := 8
	for i in range(_props_snap.size() / stride):
		var b := i * stride
		if int(_props_snap[b]) == pid:
			return _props_snap[b + 5] < 0.5
	return false


func _get_active_encounter_prompt(pos: Vector2) -> Dictionary:
	if _active_encounter.is_empty() or int(_active_encounter.get("state", ENC_NONE)) != ENC_ACTIVE:
		return {}
	var kind := int(_active_encounter.get("kind", 0))
	var focal := Vector2(_active_encounter.get("pos", Vector2.ZERO))
	if kind == ENC_PICKPOCKET_CHASE and region != null and region.get("organic_crime") != null:
		var thief: Dictionary = region.organic_crime.find_agent(str(_active_encounter.get("target_agent_id", "")))
		if not thief.is_empty():
			focal = Vector2(thief["pos"])
	var off: Vector2 = _mounted_regions.get(region_id, {}).get("offset", Vector2.ZERO) if open_world_mode else Vector2.ZERO
	var focal_local := focal - off if (open_world_mode and kind != ENC_PICKPOCKET_CHASE) else focal
	if pos.distance_to(focal_local) > 76.0:
		return {}
	var uid := int(_active_encounter.get("uid", 0))
	var pname := str(_active_encounter.get("prompt_name", "Help"))
	return {
		"id": "rage_enc_%d" % uid,
		"name": pname,
		"pos": focal_local,
		"radius": 76.0,
		"callback": func(): _interact_active_encounter(),
	}


func _interact_active_encounter() -> void:
	if _active_encounter.is_empty() or int(_active_encounter.get("state", ENC_NONE)) != ENC_ACTIVE:
		return
	var kind := int(_active_encounter.get("kind", 0))
	if kind == ENC_PICKPOCKET_CHASE:
		var tid := str(_active_encounter.get("target_agent_id", ""))
		var aid := _lookup_actor_id(tid)
		var core := ensure_core()
		if core != null and aid >= 0:
			core.call("apply_actor_impulse", aid, 110.0, -40.0, 52.0)
		resolve_active_encounter(ENC_RESOLVED_GOOD, "intercepted")
	elif kind == ENC_ROADSIDE_AMBUSHER:
		if GameState.player_coins >= 3:
			resolve_active_encounter(ENC_RESOLVED_GOOD, "toll")
		else:
			if region != null and region.get("organic_crime") != null:
				for aid_s: String in _active_encounter.get("agent_ids", []):
					var ag: Dictionary = region.organic_crime.find_agent(aid_s)
					if not ag.is_empty():
						ag["state"] = "brawl_player"
						ag["bark"] = "Empty pockets? Then bleed!"
						ag["bark_t"] = 2.6
	else:
		resolve_active_encounter(ENC_RESOLVED_GOOD, "helped")


func _get_quick_social_prompt(pos: Vector2) -> Dictionary:
	if region == null or region.get("organic_crime") == null or not region.organic_crime.has_method("find_nearest_social_npc"):
		return {}
	var ag: Dictionary = region.organic_crime.find_nearest_social_npc(pos, 54.0)
	if ag.is_empty():
		return {}
	var aid := str(ag["id"])
	var cname := str(ag.get("name", "Townsfolk"))
	var st := str(ag.get("state", "normal"))
	var mode := "greet"
	var lbl := "Greet " + cname
	if st in ["brawl_player", "pursue_player"] or int(ag.get("antag_strikes", 0)) > 0:
		mode = "defuse"
		lbl = "Defuse " + cname
	elif aid == _last_social_greet_id and _last_social_greet_t > 0.0:
		mode = "antagonize"
		lbl = "Press " + cname
	return {
		"id": "rage_social_%s" % aid,
		"name": lbl,
		"pos": Vector2(ag["pos"]),
		"radius": 54.0,
		"callback": func(): _do_quick_social(aid, mode),
	}


func _do_quick_social(agent_id: String, mode: String) -> void:
	if region == null or region.get("organic_crime") == null:
		return
	region.organic_crime.social_interact(region, agent_id, mode)
	if mode == "greet":
		_last_social_greet_id = agent_id
		_last_social_greet_t = 6.0
	else:
		_last_social_greet_id = ""
		_last_social_greet_t = 0.0


func get_encounter_actors_render_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _active_encounter.is_empty() or region == null or region.get("organic_crime") == null:
		return out
	var oc = region.get("organic_crime")
	var off: Vector2 = _mounted_regions.get(region_id, {}).get("offset", Vector2.ZERO) if open_world_mode else Vector2.ZERO
	for aid: String in _active_encounter.get("agent_ids", []):
		if is_actor_ragdolling(aid):
			continue
		var ag: Dictionary = oc.find_agent(aid)
		if ag.is_empty() or bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0:
			continue
		out.append({
			"id": aid,
			"pos": Vector2(ag["pos"]) + off,
			"dir": Vector2(ag.get("dir", Vector2.DOWN)),
			"tex": str(ag.get("tex", "npc_city_burgher")),
			"moving": str(ag.get("state", "normal")) != "normal" or str(ag.get("encounter_role", "")) == "thief",
		})
	return out
