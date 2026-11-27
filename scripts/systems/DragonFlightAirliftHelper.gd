class_name DragonFlightAirliftHelper
extends RefCounted

## Phase 3 Golden Dragon controller helper (Stages 2-4):
## - Stage 2+ Wing-Gust directional knockback (into canals / off bridges) & Guard Tackle
## - Stage 3-4 In-Map Rideable Flight over city walls/canals with multi-tier altitude [C]
## - Claw-Airlifting & Dropping props, livestock/cows, NPCs (Euphoria dangle), & RAGE vehicles [F]
## - Stage 4 Sweeping Napalm Strafe [R] & On-Demand Size-Shifting VFX [Z]

const FarmLivestockHoardHelperScript := preload("res://scripts/systems/FarmLivestockHoardHelper.gd")
const WorldAtlasDataScript := preload("res://scripts/world/WorldAtlasData.gd")
const TERRAIN_HEIGHT_PATH := "res://scripts/world/WorldTerrainHeight.gd"

const ALTITUDE_LEVELS: Array[float] = [0.0, 62.0, 108.0]
const MAX_ALTITUDE_STAGE3: float = 96.0
const MAX_ALTITUDE_STAGE4: float = 152.0
const CLIMB_RATE_PX: float = 132.0

var _terrain_height_script = null
var _terrain_height_checked: bool = false
var terrain_elevation_m: float = 0.0
var _prev_terrain_elevation_m: float = 0.0

var mounted: bool = false
var altitude_px: float = 0.0
var target_altitude_px: float = 0.0
var altitude_tier: int = 0
var flight_vel: Vector2 = Vector2.ZERO
var heading: float = 0.0
var wing_flap_phase: float = 0.0

var gust_fx_t: float = 0.0
var gust_fx_origin: Vector2 = Vector2.ZERO
var gust_fx_dir: Vector2 = Vector2.RIGHT
var gust_fx_range: float = 185.0

var shift_fx_t: float = 0.0
var shift_fx_color: Color = Color(1.0, 0.84, 0.32)

# Action & Riding Animation State
var mount_anim_t: float = 0.0
var mount_anim_dir: int = 1
var mount_start_pos: Vector2 = Vector2.ZERO
var grab_anim_t: float = 0.0
var grab_anim_dur: float = 0.64
var grab_origin_pos: Vector2 = Vector2.ZERO
var grab_target_pos: Vector2 = Vector2.ZERO
var grab_start_alt_px: float = 0.0
var drop_anim_t: float = 0.0
var flame_anim_t: float = 0.0
var tackle_anim_t: float = 0.0
var tackle_start_pos: Vector2 = Vector2.ZERO
var tackle_end_pos: Vector2 = Vector2.ZERO
var bank_roll: float = 0.0
var is_boosting: bool = false
var hover_grab_ready: bool = false
var can_land_here: bool = true

var airlift_kind: String = "" # "" | "prop" | "npc" | "vehicle"
var airlift_id: String = ""
var airlift_veh_id: int = -1
var airlift_label: String = ""
var airlift_tex: String = ""

var _saved_col_layer: int = 1
var _saved_col_mask: int = 1
var _strafe_cd: float = 0.0
var _gust_cd: float = 0.0


func step_timers(delta: float) -> void:
	gust_fx_t = maxf(0.0, gust_fx_t - delta)
	shift_fx_t = maxf(0.0, shift_fx_t - delta)
	mount_anim_t = maxf(0.0, mount_anim_t - delta)
	grab_anim_t = maxf(0.0, grab_anim_t - delta)
	drop_anim_t = maxf(0.0, drop_anim_t - delta)
	flame_anim_t = maxf(0.0, flame_anim_t - delta)
	tackle_anim_t = maxf(0.0, tackle_anim_t - delta)
	if not mounted:
		bank_roll = lerpf(bank_roll, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		is_boosting = false
		hover_grab_ready = false
	_strafe_cd = maxf(0.0, _strafe_cd - delta)
	_gust_cd = maxf(0.0, _gust_cd - delta)


func on_stage_shifted(comp, new_stage: int) -> void:
	if mounted and new_stage < 3:
		toggle_mount(comp)
	shift_fx_t = 0.55
	shift_fx_color = Color(0.45, 0.96, 0.78) if new_stage == 1 else Color(1.0, 0.84, 0.30)
	if new_stage >= 3 and comp != null and comp.region != null and comp.region.get("sandbox_physics") != null:
		var origin: Vector2 = comp.global_position
		for p: Dictionary in comp.region.sandbox_physics.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var diff := Vector2(p["pos"]) - origin
			var d := diff.length()
			if d > 1.0 and d <= 68.0:
				p["vel"] = Vector2(p.get("vel", Vector2.ZERO)) + diff.normalized() * 145.0


func compress_to_hatchling(comp) -> int:
	if mounted:
		toggle_mount(comp)
	GameState._pre_sling_stage = 1
	GameState.active_companion_stage = 1
	GameState.emit_signal("state_updated")
	on_stage_shifted(comp, 1)
	SoundManager.play_dragon_purr()
	return 1


func expand_to_max_stage(comp) -> int:
	var tgt := maxi(1, GameState.max_companion_stage)
	GameState._pre_sling_stage = 1
	GameState.active_companion_stage = tgt
	if tgt > 1 and GameState.companion_posture == "sling":
		GameState.companion_posture = "assist"
	GameState.emit_signal("state_updated")
	on_stage_shifted(comp, tgt)
	SoundManager.play_dragon_cry()
	return tgt


func trigger_wing_gust(comp) -> Dictionary:
	if comp == null or comp.region == null or GameState.active_companion_stage < 2:
		return {"ok": false, "affected": 0}
	if _gust_cd > 0.0:
		return {"ok": false, "affected": 0}
	_gust_cd = 0.65

	var reg = comp.region
	var stage := GameState.active_companion_stage
	var c_face := Vector2(comp.facing)
	var dir: Vector2 = Vector2.from_angle(heading) if mounted else (c_face.normalized() if c_face.length_squared() > 0.01 else Vector2.DOWN)
	var origin: Vector2 = comp.global_position + dir * 10.0
	var range_px := 175.0 + float(stage) * 28.0
	var cone_cos := 0.42
	var impulse := 225.0 + float(stage) * 52.0

	var affected := 0
	var rb = reg.get("rage_bridge")
	if rb != null and rb.is_native_active():
		affected += rb.apply_directional_gust(origin, dir, range_px, cone_cos, impulse)

	var sb = reg.get("sandbox_physics")
	if sb != null:
		for p: Dictionary in sb.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var diff := Vector2(p["pos"]) - origin
			var d := diff.length()
			if d <= range_px:
				var dnorm := diff / maxf(1.0, d)
				if d < 26.0 or dnorm.dot(dir) >= cone_cos:
					var falloff := clampf(1.0 - (d / range_px) * 0.55, 0.35, 1.0)
					p["vel"] = Vector2(p.get("vel", Vector2.ZERO)) + dir * (220.0 + float(stage) * 55.0) * falloff
					p["z_vel"] = maxf(float(p.get("z_vel", 0.0)), 110.0 * falloff)
					p["thrown_t"] = maxf(float(p.get("thrown_t", 0.0)), 0.55)
					affected += 1

	var oc = reg.get("organic_crime")
	if oc != null:
		for ag: Dictionary in oc.agents:
			if bool(ag.get("in_water", false)) or int(ag.get("hp", 1)) <= 0:
				continue
			var diff := Vector2(ag["pos"]) - origin
			var d := diff.length()
			if d <= range_px and (d < 24.0 or (diff / maxf(1.0, d)).dot(dir) >= cone_cos):
				ag["stun_t"] = maxf(float(ag.get("stun_t", 0.0)), 1.6)
				if rb == null or not rb.is_actor_ragdolling(str(ag["id"])):
					var empty_cols: Array[Rect2] = []
					var np: Vector2 = reg.steer_and_move_actor(Vector2(ag["pos"]), dir, impulse * 0.65, 0.12, empty_cols, 10.0)
					ag["pos"] = np
					oc._sync_to_ref(ag, reg)
				affected += 1
		oc.on_dragon_display(reg, origin + dir * 70.0, stage)

	gust_fx_t = 0.62
	gust_fx_origin = origin
	gust_fx_dir = dir
	gust_fx_range = range_px
	SoundManager.play_wing_beat()
	if reg.get("director") != null:
		reg.director.trigger_camera_shake(3.5 + float(stage) * 1.1, 0.22)
	return {"ok": true, "affected": affected}


func execute_stage2_guard_tackle(comp) -> bool:
	if comp == null or comp.region == null or GameState.active_companion_stage < 2:
		return false
	var reg = comp.region
	var oc = reg.get("organic_crime")
	if oc == null:
		return false

	var origin: Vector2 = comp.global_position
	var aim: Vector2 = comp.facing.normalized() if comp.facing.length_squared() > 0.01 else Vector2.DOWN
	var best_ag: Dictionary = {}
	var best_score := 9999.0
	for ag: Dictionary in oc.agents:
		if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0:
			continue
		var ap := Vector2(ag["pos"])
		var d := origin.distance_to(ap)
		if d > 175.0:
			continue
		var fac := str(ag.get("faction", ""))
		var bias := -45.0 if fac in ["watch", "inquisitor", "bandit"] else 0.0
		var align := (ap - origin).normalized().dot(aim)
		var sc := d + bias - align * 28.0
		if sc < best_score:
			best_score = sc
			best_ag = ag
	if best_ag.is_empty():
		return false

	var tgt_pos := Vector2(best_ag["pos"])
	var dir := (tgt_pos - origin).normalized() if origin.distance_to(tgt_pos) > 1.0 else aim
	tackle_start_pos = origin
	tackle_end_pos = tgt_pos - dir * 20.0
	tackle_anim_t = 0.34
	comp.global_position = tackle_end_pos
	comp.facing = dir
	best_ag["hp"] = maxi(0, int(best_ag.get("hp", 3)) - 1)
	best_ag["stun_t"] = maxf(float(best_ag.get("stun_t", 0.0)), 2.4)
	best_ag["bark"] = "Agh! The wyrm pinned me!"
	best_ag["bark_t"] = 2.4

	var rb = reg.get("rage_bridge")
	if rb != null and rb.is_native_active():
		var rid: int = rb.register_agent_dict(best_ag)
		if rid >= 0:
			var core = rb.ensure_core()
			core.call("apply_actor_impulse", rid, dir.x * 235.0, dir.y * 235.0, 108.0)

	oc._sync_to_ref(best_ag, reg)
	oc.report_crime(reg, "assault", tgt_pos, str(best_ag["id"]), 40.0)
	SoundManager.play_hit()
	SoundManager.play_dragon_cry()
	return true


func toggle_mount(comp) -> bool:
	if comp == null or comp.region == null or comp.player == null:
		return false
	var reg = comp.region
	var p = comp.player
	if mounted:
		release_airlift(comp, false)
		var land_pos := _find_safe_landing_pos(reg, comp.global_position)
		mounted = false
		altitude_px = 0.0
		target_altitude_px = 0.0
		altitude_tier = 0
		flight_vel = Vector2.ZERO
		p.collision_layer = _saved_col_layer
		p.collision_mask = _saved_col_mask
		p.position = land_pos
		p.velocity = Vector2.ZERO
		if p.get("mounted_on_dragon") != null:
			p.set("mounted_on_dragon", false)
			p.set("dragon_mount_lift_px", 0.0)
		mount_anim_t = 0.24
		mount_anim_dir = -1
		mount_start_pos = comp.global_position
		var fdir := Vector2.from_angle(heading)
		p.facing = fdir
		comp.global_position = land_pos - fdir * 34.0
		comp.facing = fdir
		if GameState.companion_posture == "stay":
			comp.stay_pos = comp.global_position
		SoundManager.play_wing_beat()
		return true

	if GameState.active_companion_stage < 3:
		return false
	if reg.has_method("is_rage_driving") and reg.is_rage_driving():
		return false
	if GameState.companion_posture == "sling":
		GameState.set_companion_posture("assist")

	var sb = reg.get("sandbox_physics")
	if sb != null and sb.is_player_carrying_prop():
		sb.throw_carried_prop(reg, p.facing)

	_saved_col_layer = p.collision_layer
	_saved_col_mask = p.collision_mask
	mounted = true
	mount_anim_t = 0.28
	mount_anim_dir = 1
	mount_start_pos = p.position
	heading = p.facing.angle() if p.facing.length_squared() > 0.01 else 0.0
	altitude_tier = 0
	target_altitude_px = 0.0
	altitude_px = 0.0
	flight_vel = Vector2.ZERO
	comp.global_position = p.position
	comp.facing = Vector2.from_angle(heading)
	if p.get("mounted_on_dragon") != null:
		p.set("mounted_on_dragon", true)
		p.set("dragon_mount_lift_px", 22.0 if GameState.active_companion_stage == 3 else 28.0)
	SoundManager.play_dragon_cry()
	return true


func force_clear_mount(comp) -> void:
	if not mounted:
		return
	release_airlift(comp, false)
	mounted = false
	altitude_px = 0.0
	target_altitude_px = 0.0
	altitude_tier = 0
	flight_vel = Vector2.ZERO
	mount_anim_t = 0.0
	grab_anim_t = 0.0
	drop_anim_t = 0.0
	flame_anim_t = 0.0
	bank_roll = 0.0
	if comp != null and comp.player != null:
		comp.player.collision_layer = _saved_col_layer
		comp.player.collision_mask = _saved_col_mask
		if comp.player.get("mounted_on_dragon") != null:
			comp.player.set("mounted_on_dragon", false)
			comp.player.set("dragon_mount_lift_px", 0.0)


func sample_terrain_elevation_m(reg, global_p2d: Vector2) -> float:
	if reg == null or reg.get("open_world_mounted") != true:
		return 0.0
	if not _terrain_height_checked:
		_terrain_height_checked = true
		if ResourceLoader.exists(TERRAIN_HEIGHT_PATH):
			_terrain_height_script = load(TERRAIN_HEIGHT_PATH)
	if _terrain_height_script != null and _terrain_height_script.has_method("sample_height"):
		var h: float = float(_terrain_height_script.call("sample_height", global_p2d))
		if is_finite(h):
			return h
	return 0.0


func get_world_altitude_m() -> float:
	return terrain_elevation_m + (altitude_px / WorldAtlasDataScript.CANONICAL_PX_PER_M)


func apply_climb_input(comp, climb_in: float, delta: float) -> void:
	if not mounted or comp == null or comp.region == null or absf(climb_in) <= 0.001:
		return
	var reg = comp.region
	var max_alt := MAX_ALTITUDE_STAGE4 if GameState.active_companion_stage >= 4 else MAX_ALTITUDE_STAGE3
	var min_alt := 0.0
	var is_ow: bool = bool(reg.get("open_world_mounted"))
	if climb_in < 0.0 and reg.has_method("point_hits_colliders"):
		var cols := _get_typed_colliders(reg)
		var loc_p: Vector2 = reg.to_local_2d(comp.global_position) if is_ow else comp.global_position
		if not cols.is_empty() and reg.point_hits_colliders(loc_p, cols, 12.0):
			min_alt = 22.0
	if climb_in < 0.0 and is_ow:
		var cur_h: float = sample_terrain_elevation_m(reg, comp.global_position)
		var ahead_h: float = sample_terrain_elevation_m(reg, comp.global_position + Vector2.from_angle(heading) * 36.0)
		if ahead_h - cur_h > 0.45:
			min_alt = maxf(min_alt, clampf((ahead_h - cur_h) * WorldAtlasDataScript.CANONICAL_PX_PER_M + 18.0, 22.0, max_alt))
	target_altitude_px = clampf(target_altitude_px + climb_in * CLIMB_RATE_PX * delta, min_alt, max_alt)
	altitude_tier = 0 if target_altitude_px < 20.0 else (1 if target_altitude_px < 85.0 else 2)


func cycle_altitude(comp) -> int:
	if not mounted:
		return 0
	var max_tier := 2 if GameState.active_companion_stage >= 4 else 1
	altitude_tier = (altitude_tier + 1) % (max_tier + 1)
	target_altitude_px = ALTITUDE_LEVELS[altitude_tier]
	if comp != null and comp.region != null and comp.region.player != null and altitude_tier == 0:
		var safe := _find_safe_landing_pos(comp.region, comp.global_position)
		comp.global_position = safe
		comp.region.player.position = safe
	SoundManager.play_wing_beat()
	return altitude_tier


func trigger_claw_grab_or_drop(comp) -> bool:
	if not mounted or comp == null or comp.region == null:
		return false
	if not airlift_kind.is_empty():
		release_airlift(comp, true)
		return true

	var reg = comp.region
	var pos: Vector2 = comp.global_position
	var stage := GameState.active_companion_stage
	var sb = reg.get("sandbox_physics")
	var oc = reg.get("organic_crime")
	var rb = reg.get("rage_bridge")

	var best_kind := ""
	var best_score := 115.0
	var best_prop: Dictionary = {}
	var best_ag: Dictionary = {}
	var best_vid := -1

	if sb != null:
		for p: Dictionary in sb.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var d := pos.distance_to(Vector2(p["pos"]))
			if d > 115.0:
				continue
			var sc := d
			if str(p.get("kind", "")) == "livestock":
				sc -= 22.0
			elif int(p.get("shiny_value", 0)) > 0 or bool(p.get("explosive", false)):
				sc -= 12.0
			if sc < best_score:
				best_score = sc
				best_kind = "prop"
				best_prop = p

	if oc != null:
		for ag: Dictionary in oc.agents:
			if bool(ag.get("in_water", false)):
				continue
			var d := pos.distance_to(Vector2(ag["pos"]))
			if d < best_score:
				best_score = d
				best_kind = "npc"
				best_ag = ag

	if stage >= 4 and rb != null and rb.is_native_active():
		var vid: int = rb.find_nearest_airliftable_vehicle(pos, 118.0)
		if vid >= 0:
			var vd := pos.distance_to(Vector2(rb._get_vehicle_pos(vid)))
			if vd < best_score:
				best_score = vd
				best_kind = "vehicle"
				best_vid = vid

	if best_kind == "prop" and not best_prop.is_empty():
		best_prop["carried"] = true
		best_prop["vel"] = Vector2.ZERO
		best_prop["boarded_boat"] = -1
		airlift_kind = "prop"
		airlift_id = str(best_prop["id"])
		airlift_label = str(best_prop.get("name", "Cargo"))
		airlift_tex = str(best_prop.get("tex", ""))
		if str(best_prop.get("owner_faction", "")) != "" and oc != null:
			oc.report_crime(reg, "theft", Vector2(best_prop["pos"]), str(best_prop.get("owner_id", "")), 38.0)
		_lift_on_grab(comp, Vector2(best_prop["pos"]))
		SoundManager.play_wing_beat()
		SoundManager.play_dragon_cry()
		return true

	if best_kind == "npc" and not best_ag.is_empty():
		airlift_kind = "npc"
		airlift_id = str(best_ag["id"])
		airlift_label = str(best_ag.get("name", "Watchman"))
		airlift_tex = ""
		best_ag["stun_t"] = 999.0
		best_ag["bark"] = "PUT ME DOWN YOU MANIAC!"
		best_ag["bark_t"] = 2.6
		var ag_pos := Vector2(best_ag["pos"])
		if rb != null and rb.is_native_active():
			rb.set_actor_carried(airlift_id, true, ag_pos, 0.0, Vector2.ZERO, 0.0)
		if oc != null:
			oc.report_crime(reg, "assault", ag_pos, airlift_id, 42.0)
		_lift_on_grab(comp, ag_pos)
		SoundManager.play_wing_beat()
		return true

	if best_kind == "vehicle" and best_vid >= 0:
		airlift_kind = "vehicle"
		airlift_veh_id = best_vid
		airlift_label = "Airlifted Vehicle"
		var veh_pos := Vector2(rb._get_vehicle_pos(best_vid))
		rb.set_vehicle_airlifted(best_vid, true, veh_pos, 0.0, heading, Vector2.ZERO)
		_lift_on_grab(comp, veh_pos)
		SoundManager.play_wing_beat()
		SoundManager.play_dragon_cry()
		return true

	return false


func _lift_on_grab(comp, tgt_pos: Vector2) -> void:
	grab_anim_dur = 0.64
	grab_anim_t = grab_anim_dur
	grab_origin_pos = comp.global_position if comp != null else tgt_pos
	grab_target_pos = tgt_pos
	grab_start_alt_px = altitude_px
	if altitude_tier < 1:
		altitude_tier = 1
		target_altitude_px = ALTITUDE_LEVELS[1]


func release_airlift(comp, throw_forward: bool = true) -> void:
	if airlift_kind.is_empty() or comp == null or comp.region == null:
		airlift_kind = ""
		airlift_id = ""
		airlift_veh_id = -1
		airlift_tex = ""
		return

	var reg = comp.region
	var rb = reg.get("rage_bridge")
	var drop_pos: Vector2 = comp.global_position
	var drop_vel: Vector2 = flight_vel * 0.85 + (Vector2.from_angle(heading) * 145.0 if throw_forward else Vector2.ZERO)
	var drop_z := maxf(12.0, altitude_px - 20.0)

	match airlift_kind:
		"prop":
			var sb = reg.get("sandbox_physics")
			if sb != null:
				var p: Dictionary = sb.find_prop(airlift_id)
				if not p.is_empty():
					p["carried"] = false
					p["pos"] = drop_pos
					p["vel"] = drop_vel
					p["z_height"] = drop_z
					p["z_vel"] = -45.0
					p["thrown_t"] = 0.75
					if reg.get("livestock_mgr") != null and str(p.get("kind", "")) == "livestock" and not str(p.get("animal_kind", "")).is_empty():
						if FarmLivestockHoardHelperScript.add_livestock(str(p["animal_kind"]), true):
							p["detonated"] = true
							SoundManager.play_chime()
							if reg.has_method("_spawn_fx"):
								reg._spawn_fx(drop_pos, Color(1.0, 0.86, 0.36), 18)
					elif drop_z >= 36.0:
						if bool(p.get("explosive", false)):
							p["burning_t"] = 1.0
							p["burn_age"] = 0.95
						if rb != null and rb.is_native_active():
							rb.trigger_shockwave(drop_pos + drop_vel * 0.18, 95.0, 195.0, false)
		"npc":
			var oc = reg.get("organic_crime")
			if oc != null:
				var ag: Dictionary = oc.find_agent(airlift_id)
				if not ag.is_empty():
					ag["pos"] = drop_pos
					ag["stun_t"] = 2.6
					oc._sync_to_ref(ag, reg)
			if rb != null and rb.is_native_active():
				rb.set_actor_carried(airlift_id, false, drop_pos, drop_z, drop_vel, -45.0)
		"vehicle":
			if rb != null and rb.is_native_active() and airlift_veh_id >= 0:
				rb.set_vehicle_airlifted(airlift_veh_id, false, drop_pos, drop_z, heading, drop_vel)

	airlift_kind = ""
	airlift_id = ""
	airlift_veh_id = -1
	airlift_label = ""
	airlift_tex = ""
	drop_anim_t = 0.26
	SoundManager.play_wing_beat()


func harvest_airlift_on_region_exit(reg) -> void:
	if airlift_kind != "prop" or airlift_id.is_empty() or reg == null or reg.get("sandbox_physics") == null:
		return
	var p: Dictionary = reg.sandbox_physics.find_prop(airlift_id)
	if p.is_empty():
		return
	if str(p.get("kind", "")) == "livestock" and not str(p.get("animal_kind", "")).is_empty():
		GameState.farm_towed_livestock.append(str(p["animal_kind"]))
	elif int(p.get("shiny_value", 0)) > 0:
		GameState.farm_carried_shinies.append({"name": str(p.get("name", "Loot")), "value": int(p["shiny_value"])})


func trigger_mounted_flame(comp) -> bool:
	if not mounted or comp == null or comp.region == null or _strafe_cd > 0.0:
		return false
	var reg = comp.region
	var stage := GameState.active_companion_stage
	var dir := Vector2.from_angle(heading)
	var origin: Vector2 = comp.global_position
	var sb = reg.get("sandbox_physics")
	var rb = reg.get("rage_bridge")

	if stage >= 4:
		_strafe_cd = 0.85
		flame_anim_t = 0.58
		for dist_d: float in [80.0, 145.0, 210.0]:
			var sp := origin + dir * dist_d
			if sb != null:
				sb.ignite_at(reg, sp, 78.0)
			if rb != null and rb.is_native_active():
				rb.trigger_shockwave(sp, 118.0, 250.0, true)
		comp._spawn_aimed_ember_stream(dir, origin + dir * 145.0, 14)
		comp._active_pulse_t = 0.55
		SoundManager.play_dragon_cry()
		SoundManager.play_oven_crackle()
		if reg.get("director") != null:
			reg.director.trigger_camera_shake(7.5, 0.34)
		return true

	_strafe_cd = 0.65
	flame_anim_t = 0.50
	var tgt := origin + dir * 125.0
	if sb != null:
		sb.ignite_at(reg, tgt, 72.0)
	if rb != null and rb.is_native_active():
		rb.trigger_shockwave(tgt, 110.0, 225.0, true)
	comp._spawn_aimed_ember_stream(dir, tgt, 10)
	comp._active_pulse_t = 0.45
	SoundManager.play_oven_crackle()
	SoundManager.play_chime()
	return true


func step_mounted(comp, delta: float) -> void:
	if not mounted or comp == null or comp.region == null or comp.player == null:
		return
	var reg = comp.region
	var p = comp.player

	var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var yaw: float = float(p.camera_yaw_rad)
	if absf(yaw) > 0.001 and mv.length_squared() > 0.01:
		mv = mv.rotated(-yaw)

	var climb_in := (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0)
	if absf(climb_in) > 0.01:
		apply_climb_input(comp, climb_in, delta)

	var sprint_held := Input.is_action_pressed("sprint") or Input.is_key_pressed(KEY_SHIFT)
	is_boosting = sprint_held and mv.length_squared() > 0.01
	altitude_px = lerpf(altitude_px, target_altitude_px, clampf(delta * 8.5, 0.0, 1.0))

	var airborne := altitude_px >= 14.0
	p.collision_layer = 0 if airborne else _saved_col_layer
	p.collision_mask = 0 if airborne else _saved_col_mask

	var stage := GameState.active_companion_stage
	var base_spd := (240.0 if stage >= 4 else 210.0) if not airborne else (380.0 if stage >= 4 else 320.0)
	if sprint_held:
		base_spd *= 1.32

	var tgt_vel := mv.normalized() * base_spd if mv.length_squared() > 0.01 else Vector2.ZERO
	flight_vel = flight_vel.lerp(tgt_vel, clampf(delta * 10.5, 0.0, 1.0))

	var cur_pos: Vector2 = comp.global_position
	var next_pos: Vector2 = cur_pos + flight_vel * delta
	var is_ow: bool = bool(reg.get("open_world_mounted"))
	if is_ow:
		var fb: Rect2 = WorldAtlasDataScript.OVERWORLD_FLIGHT_BOUNDS
		next_pos.x = clampf(next_pos.x, fb.position.x + 36.0, fb.end.x - 36.0)
		next_pos.y = clampf(next_pos.y, fb.position.y + 36.0, fb.end.y - 36.0)
	else:
		var bounds := _get_region_bounds(reg)
		next_pos.x = clampf(next_pos.x, 36.0, maxf(128.0, bounds.x - 36.0))
		next_pos.y = clampf(next_pos.y, 36.0, maxf(128.0, bounds.y - 36.0))

	if not airborne and reg.has_method("point_hits_colliders"):
		var cols := _get_typed_colliders(reg)
		var loc_next: Vector2 = reg.to_local_2d(next_pos) if is_ow else next_pos
		var loc_cur: Vector2 = reg.to_local_2d(cur_pos) if is_ow else cur_pos
		if not cols.is_empty() and reg.point_hits_colliders(loc_next, cols, 12.0):
			var try_x := Vector2(loc_next.x, loc_cur.y)
			var try_y := Vector2(loc_cur.x, loc_next.y)
			if not reg.point_hits_colliders(try_x, cols, 12.0):
				next_pos = reg.to_world_2d(try_x) if is_ow else try_x
			elif not reg.point_hits_colliders(try_y, cols, 12.0):
				next_pos = reg.to_world_2d(try_y) if is_ow else try_y
			else:
				next_pos = cur_pos
				flight_vel = Vector2.ZERO

	var prev_heading := heading
	if flight_vel.length_squared() > 16.0:
		heading = lerp_angle(heading, flight_vel.angle(), clampf(delta * 12.0, 0.0, 1.0))
		comp.is_moving = true
	else:
		comp.is_moving = false

	var turn_rate := angle_difference(prev_heading, heading) / maxf(0.004, delta)
	var tgt_bank := clampf(turn_rate * 0.032, -0.18, 0.18) if airborne else 0.0
	bank_roll = lerpf(bank_roll, tgt_bank, clampf(delta * 8.0, 0.0, 1.0))

	var carry_mult := 0.88 if not airlift_kind.is_empty() else 1.0
	var flap_spd := (9.5 if is_boosting else (7.2 if airborne else 4.5)) * carry_mult
	wing_flap_phase += delta * flap_spd
	comp.walk_phase += delta * 10.0
	comp.global_position = next_pos
	comp.facing = Vector2.from_angle(heading)
	if is_ow:
		var next_elev_m: float = sample_terrain_elevation_m(reg, next_pos)
		var ahead_pos: Vector2 = next_pos + flight_vel * 0.25
		var ahead_elev_m: float = sample_terrain_elevation_m(reg, ahead_pos)
		terrain_elevation_m = next_elev_m
		if airborne:
			var max_alt_px: float = MAX_ALTITUDE_STAGE4 if stage >= 4 else MAX_ALTITUDE_STAGE3
			var rise_m: float = maxf(ahead_elev_m - next_elev_m, next_elev_m - _prev_terrain_elevation_m)
			if rise_m > 0.12:
				var min_clearance_px: float = clampf(rise_m * WorldAtlasDataScript.CANONICAL_PX_PER_M + 26.0, 26.0, max_alt_px)
				if target_altitude_px < min_clearance_px:
					target_altitude_px = lerpf(target_altitude_px, min_clearance_px, clampf(delta * 6.0, 0.0, 1.0))
				if altitude_px < min_clearance_px:
					altitude_px = lerpf(altitude_px, min_clearance_px, clampf(delta * 8.0, 0.0, 1.0))
		_prev_terrain_elevation_m = next_elev_m
	else:
		terrain_elevation_m = 0.0
		_prev_terrain_elevation_m = 0.0
	p.position = next_pos
	p.facing = comp.facing
	p.velocity = flight_vel
	if p.get("mounted_on_dragon") != null:
		p.set("mounted_on_dragon", true)
		p.set("dragon_mount_lift_px", altitude_px + (22.0 if stage == 3 else 28.0))
	if p.has_method("_update_sprite"):
		p.call("_update_sprite")

	_update_ground_indicators(reg, next_pos)
	_sync_carried_airlift(comp)


func _update_ground_indicators(reg, pos: Vector2) -> void:
	var is_ow: bool = bool(reg.get("open_world_mounted"))
	var loc_pos: Vector2 = reg.to_local_2d(pos) if is_ow else pos
	var cols := _get_typed_colliders(reg)
	var sb = reg.get("sandbox_physics")
	var blocked := false
	if not cols.is_empty() and reg.has_method("point_hits_colliders") and reg.point_hits_colliders(loc_pos, cols, 12.0):
		blocked = true
	elif sb != null and sb.is_point_in_water(reg, loc_pos):
		blocked = true
	can_land_here = not blocked

	hover_grab_ready = false
	if not airlift_kind.is_empty():
		return
	if sb != null:
		for p: Dictionary in sb.props:
			if not bool(p.get("carried", false)) and not bool(p.get("detonated", false)) and loc_pos.distance_to(Vector2(p["pos"])) <= 115.0:
				hover_grab_ready = true
				return
	var oc = reg.get("organic_crime")
	if oc != null:
		for ag: Dictionary in oc.agents:
			if not bool(ag.get("in_water", false)) and loc_pos.distance_to(Vector2(ag["pos"])) <= 115.0:
				hover_grab_ready = true
				return
	var rb = reg.get("rage_bridge")
	if GameState.active_companion_stage >= 4 and rb != null and rb.is_native_active():
		if rb.find_nearest_airliftable_vehicle(loc_pos, 118.0) >= 0:
			hover_grab_ready = true


func _sync_carried_airlift(comp) -> void:
	if airlift_kind.is_empty() or comp == null or comp.region == null:
		return
	var reg = comp.region
	var pos: Vector2 = comp.global_position
	var rb = reg.get("rage_bridge")
	var carry_z := maxf(14.0, altitude_px - 8.0)

	if airlift_kind == "prop" and reg.get("sandbox_physics") != null:
		var p: Dictionary = reg.sandbox_physics.find_prop(airlift_id)
		if p.is_empty() or bool(p.get("detonated", false)):
			airlift_kind = ""
			airlift_id = ""
			airlift_label = ""
			airlift_tex = ""
			return
		p["pos"] = pos
		p["z_height"] = carry_z
	elif airlift_kind == "npc" and reg.get("organic_crime") != null:
		var ag: Dictionary = reg.organic_crime.find_agent(airlift_id)
		if ag.is_empty():
			airlift_kind = ""
			airlift_id = ""
			return
		ag["pos"] = pos
		if rb != null and rb.is_native_active():
			rb.set_actor_carried(airlift_id, true, pos, carry_z, flight_vel, 0.0)
	elif airlift_kind == "vehicle" and rb != null and rb.is_native_active():
		rb.set_vehicle_airlifted(airlift_veh_id, true, pos, carry_z, heading, flight_vel)


func _find_safe_landing_pos(reg, around: Vector2) -> Vector2:
	var is_ow: bool = bool(reg.get("open_world_mounted"))
	var bounds := _get_region_bounds(reg)
	var fb: Rect2 = WorldAtlasDataScript.OVERWORLD_FLIGHT_BOUNDS
	var cols := _get_typed_colliders(reg)
	var sb = reg.get("sandbox_physics")
	for rad: float in [0.0, 28.0, 56.0, 88.0, 124.0]:
		var steps := 1 if rad < 1.0 else 12
		for si in range(steps):
			var ang := float(si) * (TAU / float(steps))
			var cand := around + Vector2(cos(ang), sin(ang)) * rad
			if is_ow:
				cand.x = clampf(cand.x, fb.position.x + 42.0, fb.end.x - 42.0)
				cand.y = clampf(cand.y, fb.position.y + 42.0, fb.end.y - 42.0)
			else:
				cand.x = clampf(cand.x, 42.0, maxf(128.0, bounds.x - 42.0))
				cand.y = clampf(cand.y, 42.0, maxf(128.0, bounds.y - 42.0))
			var loc_cand: Vector2 = reg.to_local_2d(cand) if is_ow else cand
			if not cols.is_empty() and reg.has_method("point_hits_colliders") and reg.point_hits_colliders(loc_cand, cols, 12.0):
				continue
			if sb != null and sb.is_point_in_water(reg, loc_cand):
				continue
			if is_ow and rad < 90.0:
				var h_c: float = sample_terrain_elevation_m(reg, cand)
				var max_step: float = maxf(
					maxf(absf(sample_terrain_elevation_m(reg, cand + Vector2(24.0, 0.0)) - h_c), absf(sample_terrain_elevation_m(reg, cand + Vector2(-24.0, 0.0)) - h_c)),
					maxf(absf(sample_terrain_elevation_m(reg, cand + Vector2(0.0, 24.0)) - h_c), absf(sample_terrain_elevation_m(reg, cand + Vector2(0.0, -24.0)) - h_c))
				)
				if max_step > 1.25:
					continue
			return cand
	if is_ow:
		return Vector2(clampf(around.x, fb.position.x + 48.0, fb.end.x - 48.0), clampf(around.y, fb.position.y + 48.0, fb.end.y - 48.0))
	return Vector2(clampf(around.x, 48.0, bounds.x - 48.0), clampf(around.y, 48.0, bounds.y - 48.0))


func _get_typed_colliders(reg) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var sc = reg.get("static_colliders") if reg != null else null
	if sc is Array:
		out.assign(sc)
	return out


func _get_region_bounds(reg) -> Vector2:
	for k in ["MAP_SIZE", "WORLD_SIZE", "REGION_SIZE"]:
		var v = reg.get(k)
		if v is Vector2:
			return v
	return Vector2(2400.0, 1800.0)
