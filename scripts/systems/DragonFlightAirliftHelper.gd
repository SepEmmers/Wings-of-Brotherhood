class_name DragonFlightAirliftHelper
extends RefCounted

## Phase 3+ Golden Dragon controller helper (Stages 2-4):
## - Stage 2+ Wing-Gust directional knockback (plus Fire-Fanning!) & Guard Tackle
## - Stage 3-4 True World-Y High-Altitude Rideable Flight over spires/roofs/valleys (never drops when terrain drops!)
## - 3D Building & Roof Collision Avoidance (wall slide low, updraft vault near eaves, fly cleanly over roofs)
## - Claw-Airlifting & Altitude-Scaled Meteor Drop (props, livestock/cows, NPCs, RAGE vehicles) [F/RMB]
## - Continuous & Burst Aimed Dragonfire Breath [R] (roasts farm crows, chars soil, burns & damages enemies, ignites kegs)
## - Armored Aerial Dive-Slam [X] while mounted + On-Demand Size-Shifting VFX [Z]

const FarmLivestockHoardHelperScript := preload("res://scripts/systems/FarmLivestockHoardHelper.gd")
const WorldAtlasDataScript := preload("res://scripts/world/WorldAtlasData.gd")
const TERRAIN_HEIGHT_PATH := "res://scripts/world/WorldTerrainHeight.gd"

const ALTITUDE_LEVELS: Array[float] = [0.0, 145.0, 320.0, 560.0]
const MAX_ALTITUDE_STAGE3: float = 480.0
const MAX_ALTITUDE_STAGE4: float = 820.0
const WORLD_CEILING_STAGE3_M: float = 24.0
const WORLD_CEILING_STAGE4_M: float = 36.0
const CLIMB_RATE_PX: float = 240.0

var _terrain_height_script = null
var _terrain_height_checked: bool = false
var terrain_elevation_m: float = 0.0
var _prev_terrain_elevation_m: float = 0.0

# True world-Y elevation tracking (prevents dropping when terrain drops below wings!)
var world_altitude_m: float = 0.0
var target_world_altitude_m: float = 0.0
var has_world_altitude: bool = false
var surface_floor_y_m: float = 0.0
var climb_pitch_rad: float = 0.0
var _last_synced_alt_px: float = 0.0
var _last_synced_tgt_alt_px: float = 0.0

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
var flame_sustain_active: bool = false
var flame_target_world_pos: Vector2 = Vector2.ZERO
var flame_target_y_m: float = 0.0
var tackle_anim_t: float = 0.0
var tackle_start_pos: Vector2 = Vector2.ZERO
var tackle_end_pos: Vector2 = Vector2.ZERO
var dive_anim_t: float = 0.0
var dive_anim_dur: float = 0.56
var dive_impact_done: bool = false
var dive_start_pos: Vector2 = Vector2.ZERO
var dive_target_pos: Vector2 = Vector2.ZERO
var dive_start_world_y_m: float = 0.0
var dive_target_y_m: float = 0.0
var bank_roll: float = 0.0
var is_boosting: bool = false
var _was_boosting: bool = false
var is_perched: bool = false
var perch_y_m: float = 0.0
var perch_blend: float = 0.0
var can_perch_here: bool = false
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
var _flame_tick_cd: float = 0.0
var _gust_cd: float = 0.0
var _dive_cd: float = 0.0


func _is_pos_in_world_space(reg, pos: Vector2) -> bool:
	if reg == null or not bool(reg.get("open_world_mounted")):
		return false
	var w_off: Vector2 = reg.get("world_offset") if reg.get("world_offset") is Vector2 else Vector2.ZERO
	if w_off.length_squared() < 1.0:
		return false
	var b := _get_region_bounds(reg)
	if Rect2(w_off, b).grow(420.0).has_point(pos):
		return true
	if Rect2(Vector2.ZERO, b).grow(320.0).has_point(pos):
		return false
	return true


func _to_local(reg, pos: Vector2) -> Vector2:
	if _is_pos_in_world_space(reg, pos) and reg.has_method("to_local_2d"):
		return reg.to_local_2d(pos)
	return pos


func _to_world(reg, local_pos: Vector2, ref_pos: Vector2 = Vector2.INF) -> Vector2:
	if reg == null or not bool(reg.get("open_world_mounted")) or not reg.has_method("to_world_2d"):
		return local_pos
	if ref_pos.is_finite() and not _is_pos_in_world_space(reg, ref_pos):
		return local_pos
	return reg.to_world_2d(local_pos)


func _to_rage_pos(reg, rb, pos: Vector2) -> Vector2:
	if rb != null and bool(rb.get("open_world_mode")):
		return pos
	return _to_local(reg, pos)


func step_timers(delta: float) -> void:
	gust_fx_t = maxf(0.0, gust_fx_t - delta)
	shift_fx_t = maxf(0.0, shift_fx_t - delta)
	mount_anim_t = maxf(0.0, mount_anim_t - delta)
	grab_anim_t = maxf(0.0, grab_anim_t - delta)
	drop_anim_t = maxf(0.0, drop_anim_t - delta)
	flame_anim_t = maxf(0.0, flame_anim_t - delta)
	tackle_anim_t = maxf(0.0, tackle_anim_t - delta)
	dive_anim_t = maxf(0.0, dive_anim_t - delta)
	if not mounted:
		bank_roll = lerpf(bank_roll, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		climb_pitch_rad = lerpf(climb_pitch_rad, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		perch_blend = lerpf(perch_blend, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		is_boosting = false
		_was_boosting = false
		is_perched = false
		can_perch_here = false
		hover_grab_ready = false
		flame_sustain_active = false
	_strafe_cd = maxf(0.0, _strafe_cd - delta)
	_flame_tick_cd = maxf(0.0, _flame_tick_cd - delta)
	_gust_cd = maxf(0.0, _gust_cd - delta)
	_dive_cd = maxf(0.0, _dive_cd - delta)


func on_stage_shifted(comp, new_stage: int) -> void:
	if mounted and new_stage < 3:
		toggle_mount(comp)
	shift_fx_t = 0.55
	shift_fx_color = Color(0.45, 0.96, 0.78) if new_stage == 1 else Color(1.0, 0.84, 0.30)
	if new_stage >= 3 and comp != null and comp.region != null and comp.region.get("sandbox_physics") != null:
		var origin_loc: Vector2 = _to_local(comp.region, comp.global_position)
		for p: Dictionary in comp.region.sandbox_physics.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var diff := Vector2(p["pos"]) - origin_loc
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
	_gust_cd = 0.58

	var reg = comp.region
	var stage := GameState.active_companion_stage
	var c_face := Vector2(comp.facing)
	var dir: Vector2 = Vector2.from_angle(heading) if mounted else (c_face.normalized() if c_face.length_squared() > 0.01 else Vector2.DOWN)
	var origin_world: Vector2 = comp.global_position + dir * 10.0
	var origin_loc: Vector2 = _to_local(reg, origin_world)
	var range_px := 190.0 + float(stage) * 32.0
	var cone_cos := 0.40
	var impulse := 235.0 + float(stage) * 56.0

	var affected := 0
	var rb = reg.get("rage_bridge")
	if rb != null and rb.is_native_active():
		affected += rb.apply_directional_gust(_to_rage_pos(reg, rb, origin_world), dir, range_px, cone_cos, impulse)

	var sb = reg.get("sandbox_physics")
	if sb != null:
		for p: Dictionary in sb.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var diff := Vector2(p["pos"]) - origin_loc
			var d := diff.length()
			if d <= range_px:
				var dnorm := diff / maxf(1.0, d)
				if d < 28.0 or dnorm.dot(dir) >= cone_cos:
					var falloff := clampf(1.0 - (d / range_px) * 0.52, 0.38, 1.0)
					p["vel"] = Vector2(p.get("vel", Vector2.ZERO)) + dir * (235.0 + float(stage) * 58.0) * falloff
					p["z_vel"] = maxf(float(p.get("z_vel", 0.0)), 125.0 * falloff)
					p["thrown_t"] = maxf(float(p.get("thrown_t", 0.0)), 0.60)
					if bool(p.get("explosive", false)) and float(p.get("burning_t", 0.0)) > 0.0:
						p["burn_age"] = maxf(float(p.get("burn_age", 0.0)), 1.05)
					affected += 1
		# Wing-Gust Fire-Fanning: blows active fire patches forward into roaring firestorms!
		var fanned_pts: Array[Vector2] = []
		for fp: Dictionary in sb.fire_patches:
			var fpos := Vector2(fp.get("pos", Vector2.ZERO))
			var diff_f := fpos - origin_loc
			var df := diff_f.length()
			if df <= range_px and (df < 30.0 or (diff_f / maxf(1.0, df)).dot(dir) >= cone_cos):
				fp["t"] = minf(7.5, float(fp.get("t", 3.0)) + 2.2)
				fp["radius"] = minf(48.0, float(fp.get("radius", 24.0)) + 10.0)
				fanned_pts.append(fpos + dir * 64.0)
		for fpt in fanned_pts:
			if sb.fire_patches.size() < 14:
				sb.ignite_at(reg, fpt, 62.0)

	var oc = reg.get("organic_crime")
	if oc != null:
		for ag: Dictionary in oc.agents:
			if bool(ag.get("in_water", false)) or int(ag.get("hp", 1)) <= 0:
				continue
			var diff := Vector2(ag["pos"]) - origin_loc
			var d := diff.length()
			if d <= range_px and (d < 28.0 or (diff / maxf(1.0, d)).dot(dir) >= cone_cos):
				ag["stun_t"] = maxf(float(ag.get("stun_t", 0.0)), 1.8)
				if rb == null or not rb.is_actor_ragdolling(str(ag["id"])):
					var empty_cols: Array[Rect2] = []
					var np: Vector2 = reg.steer_and_move_actor(Vector2(ag["pos"]), dir, impulse * 0.70, 0.13, empty_cols, 10.0)
					ag["pos"] = np
					oc._sync_to_ref(ag, reg)
				affected += 1
		oc.on_dragon_display(reg, origin_loc + dir * 70.0, stage)

	# Shoo farm crows if wing-gust sweeps over Brabant crops
	var fm = reg.get("farm_mgr")
	if fm != null and fm.has_method("shoo_crows_near"):
		fm.shoo_crows_near(reg, origin_loc + dir * 75.0, 96.0)

	gust_fx_t = 0.62
	gust_fx_origin = origin_world
	gust_fx_dir = dir
	gust_fx_range = range_px
	SoundManager.play_wing_beat()
	if reg.get("director") != null:
		reg.director.trigger_camera_shake(3.8 + float(stage) * 1.15, 0.24)
	return {"ok": true, "affected": affected}


func execute_stage2_guard_tackle(comp) -> bool:
	if comp == null or comp.region == null or GameState.active_companion_stage < 2:
		return false
	var reg = comp.region
	var oc = reg.get("organic_crime")
	if oc == null:
		return false

	var origin_loc: Vector2 = _to_local(reg, comp.global_position)
	var aim: Vector2 = comp.facing.normalized() if comp.facing.length_squared() > 0.01 else Vector2.DOWN
	var best_ag: Dictionary = {}
	var best_score := 9999.0
	for ag: Dictionary in oc.agents:
		if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0:
			continue
		var ap := Vector2(ag["pos"])
		var d := origin_loc.distance_to(ap)
		if d > 175.0:
			continue
		var fac := str(ag.get("faction", ""))
		var bias := -45.0 if fac in ["watch", "inquisitor", "bandit"] else 0.0
		var align := (ap - origin_loc).normalized().dot(aim)
		var sc := d + bias - align * 28.0
		if sc < best_score:
			best_score = sc
			best_ag = ag
	if best_ag.is_empty():
		return false

	var tgt_loc := Vector2(best_ag["pos"])
	var dir := (tgt_loc - origin_loc).normalized() if origin_loc.distance_to(tgt_loc) > 1.0 else aim
	tackle_start_pos = comp.global_position
	tackle_end_pos = _to_world(reg, tgt_loc - dir * 20.0, comp.global_position)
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
	oc.report_crime(reg, "assault", tgt_loc, str(best_ag["id"]), 40.0)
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
		_last_synced_alt_px = 0.0
		_last_synced_tgt_alt_px = 0.0
		altitude_tier = 0
		has_world_altitude = false
		world_altitude_m = sample_ground_y_m(reg, land_pos)
		target_world_altitude_m = world_altitude_m
		surface_floor_y_m = world_altitude_m
		climb_pitch_rad = 0.0
		flight_vel = Vector2.ZERO
		flame_sustain_active = false
		dive_anim_t = 0.0
		is_perched = false
		perch_blend = 0.0
		can_perch_here = false
		_was_boosting = false
		SoundManager.set_flight_wind_intensity(0.0, 0.0, false)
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
	_last_synced_alt_px = 0.0
	_last_synced_tgt_alt_px = 0.0
	terrain_elevation_m = sample_ground_y_m(reg, p.position)
	_prev_terrain_elevation_m = terrain_elevation_m
	world_altitude_m = terrain_elevation_m
	target_world_altitude_m = terrain_elevation_m
	surface_floor_y_m = terrain_elevation_m
	has_world_altitude = true
	climb_pitch_rad = 0.0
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
	_last_synced_alt_px = 0.0
	_last_synced_tgt_alt_px = 0.0
	altitude_tier = 0
	has_world_altitude = false
	climb_pitch_rad = 0.0
	flight_vel = Vector2.ZERO
	mount_anim_t = 0.0
	grab_anim_t = 0.0
	drop_anim_t = 0.0
	flame_anim_t = 0.0
	flame_sustain_active = false
	dive_anim_t = 0.0
	is_perched = false
	perch_blend = 0.0
	can_perch_here = false
	_was_boosting = false
	bank_roll = 0.0
	SoundManager.set_flight_wind_intensity(0.0, 0.0, false)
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


func sample_ground_y_m(reg, global_p2d: Vector2) -> float:
	if reg == null:
		return 0.0
	var is_ow: bool = bool(reg.get("open_world_mounted"))
	if is_ow:
		var dir = reg.get("director")
		var wh = dir.get("hd2d_world_host") if dir != null else null
		if wh != null and wh.has_method("_ground_y_at"):
			var gy: float = float(wh.call("_ground_y_at", global_p2d))
			if is_finite(gy):
				return gy
		return sample_terrain_elevation_m(reg, global_p2d)
	var st = reg.get("hd2d_stage")
	if st != null and st.has_method("_ground_y_at"):
		var sy: float = float(st.call("_ground_y_at", global_p2d))
		if is_finite(sy):
			return sy
	return 0.0


func sample_building_roof_y_m(reg, global_p2d: Vector2, radius_m: float = 0.90) -> float:
	if reg == null:
		return -999.0
	var roof_y: float = -999.0
	var is_ow: bool = bool(reg.get("open_world_mounted"))
	if is_ow:
		var dir = reg.get("director")
		var wh = dir.get("hd2d_world_host") if dir != null else null
		if wh != null and wh.has_method("sample_building_roof_y"):
			roof_y = float(wh.call("sample_building_roof_y", global_p2d, radius_m))
	else:
		var st = reg.get("hd2d_stage")
		if st != null and st.has_method("sample_building_roof_y"):
			roof_y = float(st.call("sample_building_roof_y", global_p2d, radius_m))

	# Fallback for headless / 2D / unbatched colliders so roof clearance works everywhere
	if roof_y <= -900.0 and reg.has_method("point_hits_colliders"):
		var cols := _get_typed_colliders(reg)
		var loc_p := _to_local(reg, global_p2d)
		if not cols.is_empty() and reg.point_hits_colliders(loc_p, cols, 12.0):
			roof_y = sample_ground_y_m(reg, global_p2d) + 5.8
	return roof_y


func get_world_altitude_m() -> float:
	if has_world_altitude:
		return world_altitude_m
	return terrain_elevation_m + (altitude_px / WorldAtlasDataScript.CANONICAL_PX_PER_M)


func _max_agl_px(stage: int) -> float:
	return MAX_ALTITUDE_STAGE4 if stage >= 4 else MAX_ALTITUDE_STAGE3


func _world_ceiling_m(stage: int, cur_ground_m: float) -> float:
	var px_m: float = WorldAtlasDataScript.CANONICAL_PX_PER_M
	var stage_ceil: float = WORLD_CEILING_STAGE4_M if stage >= 4 else WORLD_CEILING_STAGE3_M
	return maxf(stage_ceil, cur_ground_m + _max_agl_px(stage) / px_m)


func _reconcile_external_altitude_writes(cur_ground_m: float) -> void:
	var px_m: float = WorldAtlasDataScript.CANONICAL_PX_PER_M
	if not has_world_altitude:
		world_altitude_m = cur_ground_m + altitude_px / px_m
		target_world_altitude_m = cur_ground_m + target_altitude_px / px_m
		has_world_altitude = true
		_last_synced_alt_px = altitude_px
		_last_synced_tgt_alt_px = target_altitude_px
		return
	if absf(altitude_px - _last_synced_alt_px) > 0.75:
		world_altitude_m = cur_ground_m + altitude_px / px_m
		_last_synced_alt_px = altitude_px
	if absf(target_altitude_px - _last_synced_tgt_alt_px) > 0.75:
		target_world_altitude_m = cur_ground_m + target_altitude_px / px_m
		_last_synced_tgt_alt_px = target_altitude_px


func _sync_agl_from_world(cur_ground_m: float) -> void:
	var px_m: float = WorldAtlasDataScript.CANONICAL_PX_PER_M
	altitude_px = maxf(0.0, (world_altitude_m - cur_ground_m) * px_m)
	target_altitude_px = maxf(0.0, (target_world_altitude_m - cur_ground_m) * px_m)
	_last_synced_alt_px = altitude_px
	_last_synced_tgt_alt_px = target_altitude_px
	altitude_tier = 0 if target_altitude_px < 24.0 else (1 if target_altitude_px < 210.0 else (2 if target_altitude_px < 430.0 else 3))


func apply_climb_input(comp, climb_in: float, delta: float) -> void:
	if not mounted or comp == null or comp.region == null or absf(climb_in) <= 0.001:
		return
	var reg = comp.region
	var stage := GameState.active_companion_stage
	var px_m: float = WorldAtlasDataScript.CANONICAL_PX_PER_M
	var cur_ground_m: float = sample_ground_y_m(reg, comp.global_position)
	terrain_elevation_m = cur_ground_m
	_reconcile_external_altitude_writes(cur_ground_m)

	var max_world_m: float = _world_ceiling_m(stage, cur_ground_m)
	var min_world_m: float = cur_ground_m

	# Never descend into roofs, buildings, water, or rising hillsides directly ahead.
	# Holding [E] right down onto a roof transitions cleanly into a Rooftop Perch!
	if climb_in < 0.0:
		var roof_m: float = sample_building_roof_y_m(reg, comp.global_position, 0.92)
		if roof_m > cur_ground_m + 0.55:
			if world_altitude_m <= roof_m + 1.15 and flight_vel.length() <= 210.0 and airlift_kind.is_empty():
				try_perch_on_roof(comp, roof_m)
				return
			min_world_m = maxf(min_world_m, roof_m + 0.85)
		var ahead_g: float = sample_ground_y_m(reg, comp.global_position + Vector2.from_angle(heading) * 44.0)
		if ahead_g > cur_ground_m + 0.35:
			min_world_m = maxf(min_world_m, ahead_g + 0.75)
	elif climb_in > 0.0 and is_perched:
		launch_from_perch(comp, 2.2)

	var boost_mult: float = 1.35 if is_boosting else 1.0
	var rate_m: float = (CLIMB_RATE_PX / px_m) * boost_mult
	target_world_altitude_m = clampf(target_world_altitude_m + climb_in * rate_m * delta, min_world_m, max_world_m)
	_sync_agl_from_world(cur_ground_m)


func try_perch_on_roof(comp, roof_override_m: float = -999.0) -> bool:
	if not mounted or comp == null or comp.region == null:
		return false
	var reg = comp.region
	var cur_g: float = sample_ground_y_m(reg, comp.global_position)
	var roof_m: float = roof_override_m if roof_override_m > -900.0 else sample_building_roof_y_m(reg, comp.global_position, 0.92)
	if roof_m <= cur_g + 0.55:
		return false
	is_perched = true
	perch_y_m = roof_m
	world_altitude_m = roof_m
	target_world_altitude_m = roof_m
	surface_floor_y_m = roof_m
	has_world_altitude = true
	flight_vel = Vector2.ZERO
	is_boosting = false
	bank_roll = 0.0
	climb_pitch_rad = 0.0
	_sync_agl_from_world(cur_g)
	SoundManager.play_perch_land()
	SoundManager.set_flight_wind_intensity(0.0, 0.0, false)
	return true


func launch_from_perch(comp, lift_m: float = 2.2) -> void:
	if not is_perched:
		return
	is_perched = false
	var cur_g: float = sample_ground_y_m(comp.region, comp.global_position) if (comp != null and comp.region != null) else 0.0
	world_altitude_m = perch_y_m + 0.55
	target_world_altitude_m = perch_y_m + maxf(1.2, lift_m)
	has_world_altitude = true
	_sync_agl_from_world(cur_g)
	SoundManager.play_wing_beat()


func cycle_altitude(comp) -> int:
	if not mounted:
		return 0
	if is_perched:
		launch_from_perch(comp, 2.8)
		altitude_tier = 2
		return altitude_tier
	var max_tier := 3 if GameState.active_companion_stage >= 4 else 2
	altitude_tier = (altitude_tier + 1) % (max_tier + 1)
	var desired_agl := ALTITUDE_LEVELS[altitude_tier]
	var cur_ground_m: float = sample_ground_y_m(comp.region, comp.global_position) if (comp != null and comp.region != null) else 0.0
	terrain_elevation_m = cur_ground_m
	if comp != null and comp.region != null and comp.region.player != null and altitude_tier == 0:
		var safe := _find_safe_landing_pos(comp.region, comp.global_position)
		comp.global_position = safe
		comp.region.player.position = safe
		cur_ground_m = sample_ground_y_m(comp.region, safe)
		terrain_elevation_m = cur_ground_m
		target_world_altitude_m = cur_ground_m
		world_altitude_m = cur_ground_m
	else:
		var px_m: float = WorldAtlasDataScript.CANONICAL_PX_PER_M
		var roof_m: float = sample_building_roof_y_m(comp.region, comp.global_position, 0.90) if (comp != null and comp.region != null) else -999.0
		var floor_m: float = maxf(cur_ground_m, roof_m + 0.90 if roof_m > cur_ground_m + 0.55 else cur_ground_m)
		target_world_altitude_m = maxf(floor_m, cur_ground_m + desired_agl / px_m)
	has_world_altitude = true
	_sync_agl_from_world(cur_ground_m)
	SoundManager.play_wing_beat()
	return altitude_tier


func trigger_claw_grab_or_drop(comp) -> bool:
	if not mounted or comp == null or comp.region == null:
		return false
	if not airlift_kind.is_empty():
		release_airlift(comp, true)
		return true

	var reg = comp.region
	var pos_world: Vector2 = comp.global_position
	var pos_loc: Vector2 = _to_local(reg, pos_world)
	var stage := GameState.active_companion_stage
	var sb = reg.get("sandbox_physics")
	var oc = reg.get("organic_crime")
	var rb = reg.get("rage_bridge")

	var grab_range := 130.0
	var best_kind := ""
	var best_score := grab_range
	var best_prop: Dictionary = {}
	var best_ag: Dictionary = {}
	var best_vid := -1

	if sb != null:
		for p: Dictionary in sb.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var d := pos_loc.distance_to(Vector2(p["pos"]))
			if d > grab_range:
				continue
			var sc := d
			if str(p.get("kind", "")) == "livestock":
				sc -= 24.0
			elif int(p.get("shiny_value", 0)) > 0 or bool(p.get("explosive", false)):
				sc -= 14.0
			if sc < best_score:
				best_score = sc
				best_kind = "prop"
				best_prop = p

	if oc != null:
		for ag: Dictionary in oc.agents:
			if bool(ag.get("in_water", false)):
				continue
			var d := pos_loc.distance_to(Vector2(ag["pos"]))
			if d < best_score:
				best_score = d
				best_kind = "npc"
				best_ag = ag

	if stage >= 4 and rb != null and rb.is_native_active():
		var rpos := _to_rage_pos(reg, rb, pos_world)
		var vid: int = rb.find_nearest_airliftable_vehicle(rpos, 132.0)
		if vid >= 0:
			var vd := rpos.distance_to(Vector2(rb._get_vehicle_pos(vid)))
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
		_lift_on_grab(comp, _to_world(reg, Vector2(best_prop["pos"]), pos_world))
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
		var ag_loc := Vector2(best_ag["pos"])
		var ag_world := _to_world(reg, ag_loc, pos_world)
		if rb != null and rb.is_native_active():
			rb.set_actor_carried(airlift_id, true, _to_rage_pos(reg, rb, ag_world), 0.0, Vector2.ZERO, 0.0)
		if oc != null:
			oc.report_crime(reg, "assault", ag_loc, airlift_id, 42.0)
		_lift_on_grab(comp, ag_world)
		SoundManager.play_wing_beat()
		return true

	if best_kind == "vehicle" and best_vid >= 0:
		airlift_kind = "vehicle"
		airlift_veh_id = best_vid
		airlift_label = "Airlifted Vehicle"
		var veh_rpos := Vector2(rb._get_vehicle_pos(best_vid))
		var veh_world := veh_rpos if bool(rb.get("open_world_mode")) else _to_world(reg, veh_rpos)
		rb.set_vehicle_airlifted(best_vid, true, veh_rpos, 0.0, heading, Vector2.ZERO)
		_lift_on_grab(comp, veh_world)
		SoundManager.play_wing_beat()
		SoundManager.play_dragon_cry()
		return true

	return false


func _lift_on_grab(comp, tgt_world_pos: Vector2) -> void:
	grab_anim_dur = 0.64
	grab_anim_t = grab_anim_dur
	grab_origin_pos = comp.global_position if comp != null else tgt_world_pos
	grab_target_pos = tgt_world_pos
	grab_start_alt_px = altitude_px
	if altitude_tier < 1:
		var cur_g: float = sample_ground_y_m(comp.region, comp.global_position) if (comp != null and comp.region != null) else 0.0
		altitude_tier = 1
		target_world_altitude_m = maxf(target_world_altitude_m, cur_g + ALTITUDE_LEVELS[1] / WorldAtlasDataScript.CANONICAL_PX_PER_M)
		has_world_altitude = true
		_sync_agl_from_world(cur_g)


func release_airlift(comp, throw_forward: bool = true) -> void:
	if airlift_kind.is_empty() or comp == null or comp.region == null:
		airlift_kind = ""
		airlift_id = ""
		airlift_veh_id = -1
		airlift_tex = ""
		return

	var reg = comp.region
	var rb = reg.get("rage_bridge")
	var drop_world: Vector2 = comp.global_position
	var drop_loc: Vector2 = _to_local(reg, drop_world)
	var drop_vel: Vector2 = flight_vel * 0.85 + (Vector2.from_angle(heading) * 155.0 if throw_forward else Vector2.ZERO)
	var drop_z := maxf(12.0, altitude_px - 18.0)
	var meteor_mult := clampf(1.0 + drop_z / 260.0, 1.0, 2.4)

	match airlift_kind:
		"prop":
			var sb = reg.get("sandbox_physics")
			if sb != null:
				var p: Dictionary = sb.find_prop(airlift_id)
				if not p.is_empty():
					p["carried"] = false
					p["pos"] = drop_loc
					p["vel"] = drop_vel
					p["z_height"] = drop_z
					p["z_vel"] = -55.0
					p["thrown_t"] = 0.85
					if reg.get("livestock_mgr") != null and str(p.get("kind", "")) == "livestock" and not str(p.get("animal_kind", "")).is_empty():
						if FarmLivestockHoardHelperScript.add_livestock(str(p["animal_kind"]), true):
							p["detonated"] = true
							SoundManager.play_chime()
							if reg.has_method("_spawn_fx"):
								reg._spawn_fx(drop_loc, Color(1.0, 0.86, 0.36), 18)
					elif drop_z >= 36.0:
						if bool(p.get("explosive", false)):
							p["burning_t"] = 1.0
							p["burn_age"] = 0.95
						if rb != null and rb.is_native_active():
							rb.trigger_shockwave(_to_rage_pos(reg, rb, drop_world + drop_vel * 0.18), 95.0 * meteor_mult, 210.0 * meteor_mult, drop_z >= 140.0)
		"npc":
			var oc = reg.get("organic_crime")
			if oc != null:
				var ag: Dictionary = oc.find_agent(airlift_id)
				if not ag.is_empty():
					ag["pos"] = drop_loc
					ag["stun_t"] = 2.8 * meteor_mult
					if drop_z >= 90.0:
						ag["hp"] = maxi(0, int(ag.get("hp", 3)) - int(round(meteor_mult)))
					oc._sync_to_ref(ag, reg)
			if rb != null and rb.is_native_active():
				rb.set_actor_carried(airlift_id, false, _to_rage_pos(reg, rb, drop_world), drop_z, drop_vel, -55.0)
		"vehicle":
			if rb != null and rb.is_native_active() and airlift_veh_id >= 0:
				rb.set_vehicle_airlifted(airlift_veh_id, false, _to_rage_pos(reg, rb, drop_world), drop_z, heading, drop_vel)
				if drop_z >= 60.0:
					rb.trigger_shockwave(_to_rage_pos(reg, rb, drop_world + drop_vel * 0.22), 115.0 * meteor_mult, 260.0 * meteor_mult, false)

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


func _find_mounted_flame_target_world(reg, origin_world: Vector2, dir: Vector2, base_reach: float) -> Vector2:
	var loc_orig: Vector2 = _to_local(reg, origin_world)
	var max_reach: float = base_reach + 150.0
	var best_loc: Vector2 = Vector2.ZERO
	var best_score: float = 99999.0

	# Priority 1: Crow-infested farm plots (so roasting crows from dragonback snaps cleanly!)
	if GameState.post_leuven_flipped and reg != null and reg.get("farm_mgr") != null:
		GameState.ensure_farm_initialized()
		for plot: Dictionary in GameState.farm_plots:
			var pp := Vector2(plot.get("pos", Vector2.ZERO))
			var diff := pp - loc_orig
			var d := diff.length()
			if d > max_reach:
				continue
			var align := (diff / maxf(1.0, d)).dot(dir) if d > 6.0 else 1.0
			if d > 48.0 and align < 0.62:
				continue
			if bool(plot.get("has_crow", false)):
				var sc := d - 160.0 - align * 45.0
				if sc < best_score:
					best_score = sc
					best_loc = pp
			elif str(plot.get("state", "")) in ["tilled", "planted"] and not bool(plot.get("charred", false)):
				var sc2 := d - 55.0 - align * 35.0
				if sc2 < best_score:
					best_score = sc2
					best_loc = pp

	# Priority 2: Hostile NPCs / guards / bandits / inquisitors
	var oc = reg.get("organic_crime") if reg != null else null
	if oc != null:
		for ag: Dictionary in oc.agents:
			if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0:
				continue
			var ap := Vector2(ag["pos"])
			var diff := ap - loc_orig
			var d := diff.length()
			if d > max_reach:
				continue
			var align := (diff / maxf(1.0, d)).dot(dir) if d > 6.0 else 1.0
			if d > 44.0 and align < 0.65:
				continue
			var fac := str(ag.get("faction", ""))
			var pri := -125.0 if fac in ["watch", "inquisitor", "bandit"] else -35.0
			var sc := d + pri - align * 45.0
			if sc < best_score:
				best_score = sc
				best_loc = ap

	# Priority 3: Region enemies array (hunters, wardens, patrols)
	var r_enemies = reg.get("enemies") if reg != null else null
	if r_enemies is Array:
		for e in (r_enemies as Array):
			if not (e is Dictionary) or int(e.get("hp", 0)) <= 0:
				continue
			var ep := Vector2(e.get("pos", Vector2.ZERO))
			var diff := ep - loc_orig
			var d := diff.length()
			if d > max_reach:
				continue
			var align := (diff / maxf(1.0, d)).dot(dir) if d > 6.0 else 1.0
			if d > 44.0 and align < 0.65:
				continue
			var sc := d - 130.0 - align * 45.0
			if sc < best_score:
				best_score = sc
				best_loc = ep

	# Priority 4: Explosive kegs / flammable crates
	var sb = reg.get("sandbox_physics") if reg != null else null
	if sb != null:
		for p: Dictionary in sb.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			if not bool(p.get("flammable", false)) and not bool(p.get("explosive", false)):
				continue
			var pp := Vector2(p["pos"])
			var diff := pp - loc_orig
			var d := diff.length()
			if d > max_reach:
				continue
			var align := (diff / maxf(1.0, d)).dot(dir) if d > 6.0 else 1.0
			if d > 44.0 and align < 0.78:
				continue
			var sc := d - (95.0 if bool(p.get("explosive", false)) else 20.0) - align * 40.0
			if sc < best_score:
				best_score = sc
				best_loc = pp

	if best_loc != Vector2.ZERO:
		return _to_world(reg, best_loc, origin_world)
	return origin_world + dir * base_reach


func _apply_dragonfire_impact(reg, origin_world: Vector2, impact_world: Vector2, dir: Vector2, stage: int, radius_px: float, is_sustain_tick: bool) -> void:
	if reg == null:
		return
	var loc_orig: Vector2 = _to_local(reg, origin_world)
	var loc_pt: Vector2 = _to_local(reg, impact_world)
	var sb = reg.get("sandbox_physics")
	var rb = reg.get("rage_bridge")
	var oc = reg.get("organic_crime")

	if sb != null:
		sb.ignite_at(reg, loc_pt, radius_px)
		if sb.fire_patches.size() > 14:
			sb.fire_patches.pop_front()

	if rb != null and rb.is_native_active():
		rb.trigger_shockwave(_to_rage_pos(reg, rb, impact_world), radius_px * 1.35, 190.0 if is_sustain_tick else 255.0, true)

	# Direct fire damage + panic to organic_crime agents (guards, inquisitors, bandits)
	var dmg: int = 1 if is_sustain_tick else (3 if stage >= 4 else 2)
	if oc != null:
		var hit_any_agent := false
		for ag: Dictionary in oc.agents:
			if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0:
				continue
			var ap := Vector2(ag["pos"])
			if ap.distance_to(loc_pt) <= radius_px + 12.0:
				ag["hp"] = maxi(0, int(ag.get("hp", 3)) - dmg)
				ag["burning_t"] = maxf(float(ag.get("burning_t", 0.0)), 5.0)
				ag["stun_t"] = maxf(float(ag.get("stun_t", 0.0)), 1.4)
				ag["state"] = "downed" if int(ag["hp"]) <= 0 else "burning_panic"
				ag["bark"] = "DRAGONFIRE! FALL BACK!" if int(ag["hp"]) > 0 else "Agh—scorched..."
				ag["bark_t"] = 2.6
				oc._sync_to_ref(ag, reg)
				hit_any_agent = true
		if hit_any_agent:
			SoundManager.play_hit()

	# Direct fire damage to region-specific enemy arrays
	var r_enemies = reg.get("enemies")
	if r_enemies is Array:
		for e in (r_enemies as Array):
			if not (e is Dictionary) or int(e.get("hp", 0)) <= 0:
				continue
			var ep := Vector2(e.get("pos", Vector2.ZERO))
			if ep.distance_to(loc_pt) <= radius_px + 14.0:
				e["hp"] = maxi(0, int(e.get("hp", 3)) - dmg)
				e["hurt_flash"] = 0.25
				e["stun"] = maxf(float(e.get("stun", 0.0)), 1.5)
				SoundManager.play_hit()

	# Farm crow roasting & soil charring (works reliably from dragonback at any altitude!)
	var fm = reg.get("farm_mgr")
	if fm != null and fm.has_method("apply_dragon_ember"):
		fm.apply_dragon_ember(reg, loc_orig, loc_pt)
		# Also sweep slightly wider around the flame impact for crow-infested plots when soaring overhead
		if GameState.post_leuven_flipped:
			var extra_roasted := false
			for plot: Dictionary in GameState.farm_plots:
				var pp := Vector2(plot.get("pos", Vector2.ZERO))
				if pp.distance_to(loc_pt) <= radius_px + 38.0:
					if bool(plot.get("has_crow", false)):
						fm.apply_dragon_ember(reg, pp, pp)
						extra_roasted = true
					elif str(plot.get("state", "")) in ["tilled", "planted"] and not bool(plot.get("charred", false)):
						fm.apply_dragon_ember(reg, pp, pp)
			if extra_roasted and reg.has_method("_spawn_fx"):
				reg._spawn_fx(loc_pt, Color(1.0, 0.72, 0.24), 16)

	# Region-specific fire puzzles (briars, braziers, barricades)
	if reg.has_method("on_dragon_command"):
		reg.on_dragon_command(loc_orig, loc_pt, dir, stage)


func trigger_mounted_flame(comp, is_sustain_tick: bool = false) -> bool:
	if not mounted or comp == null or comp.region == null:
		return false
	if is_sustain_tick:
		if _flame_tick_cd > 0.0:
			return false
	else:
		if _strafe_cd > 0.0:
			return false

	var reg = comp.region
	var stage := GameState.active_companion_stage
	var dir := Vector2.from_angle(heading)
	var origin_world: Vector2 = comp.global_position
	var base_reach: float = clampf(105.0 + altitude_px * 0.42, 105.0, 295.0)
	var aim_world: Vector2 = _find_mounted_flame_target_world(reg, origin_world, dir, base_reach)
	var aim_dir: Vector2 = (aim_world - origin_world).normalized() if origin_world.distance_to(aim_world) > 8.0 else dir

	flame_target_world_pos = aim_world
	var roof_at_tgt: float = sample_building_roof_y_m(reg, aim_world, 0.55)
	var ground_at_tgt: float = sample_ground_y_m(reg, aim_world)
	flame_target_y_m = maxf(ground_at_tgt, roof_at_tgt if roof_at_tgt > ground_at_tgt + 0.5 else ground_at_tgt)

	if is_sustain_tick:
		_flame_tick_cd = 0.22
		flame_anim_t = maxf(flame_anim_t, 0.34)
		_apply_dragonfire_impact(reg, origin_world, aim_world, aim_dir, stage, 86.0 if stage >= 4 else 72.0, true)
		comp._spawn_aimed_ember_stream(aim_dir, aim_world, 10 if stage >= 4 else 7)
		comp._active_pulse_t = maxf(comp._active_pulse_t, 0.30)
		SoundManager.play_oven_crackle()
		return true

	if stage >= 4:
		_strafe_cd = 0.52
		_flame_tick_cd = 0.24
		flame_anim_t = 0.72
		var sweep_len: float = clampf(origin_world.distance_to(aim_world), 90.0, 280.0)
		for frac: float in [0.55, 0.92, 1.24]:
			var sp := origin_world + aim_dir * (sweep_len * frac)
			_apply_dragonfire_impact(reg, origin_world, sp, aim_dir, stage, 88.0, false)
		comp._spawn_aimed_ember_stream(aim_dir, aim_world, 18)
		comp._active_pulse_t = 0.65
		SoundManager.play_dragon_cry()
		SoundManager.play_oven_crackle()
		if reg.get("director") != null:
			reg.director.trigger_camera_shake(6.8, 0.30)
		return true

	_strafe_cd = 0.45
	_flame_tick_cd = 0.24
	flame_anim_t = 0.62
	_apply_dragonfire_impact(reg, origin_world, aim_world, aim_dir, stage, 78.0, false)
	comp._spawn_aimed_ember_stream(aim_dir, aim_world, 14)
	comp._active_pulse_t = 0.52
	SoundManager.play_oven_crackle()
	SoundManager.play_chime()
	if reg.get("director") != null:
		reg.director.trigger_camera_shake(4.2, 0.22)
	return true


func trigger_dive_slam(comp) -> bool:
	if not mounted or comp == null or comp.region == null or _dive_cd > 0.0 or dive_anim_t > 0.0:
		return false
	if is_perched:
		is_perched = false
	var reg = comp.region
	var dir := Vector2.from_angle(heading)
	var reach := clampf(120.0 + altitude_px * 0.50, 120.0, 310.0)
	var tgt_world := _find_mounted_flame_target_world(reg, comp.global_position, dir, reach)
	dive_anim_dur = 0.54
	dive_anim_t = dive_anim_dur
	dive_impact_done = false
	dive_start_pos = comp.global_position
	dive_target_pos = tgt_world
	dive_start_world_y_m = get_world_altitude_m()
	var g_tgt := sample_ground_y_m(reg, tgt_world)
	var r_tgt := sample_building_roof_y_m(reg, tgt_world, 0.85)
	dive_target_y_m = maxf(g_tgt, r_tgt + 0.85 if r_tgt > g_tgt + 0.55 else g_tgt)
	_dive_cd = 1.25
	heading = (tgt_world - comp.global_position).angle() if comp.global_position.distance_to(tgt_world) > 6.0 else heading
	SoundManager.play_dragon_cry()
	SoundManager.play_sonic_dive_whoosh(true)
	return true


func _execute_dive_slam_impact(comp) -> void:
	if comp == null or comp.region == null:
		return
	var reg = comp.region
	var stage := GameState.active_companion_stage
	var impact_world := dive_target_pos
	var impact_loc := _to_local(reg, impact_world)
	var radius := 165.0 if stage >= 4 else 130.0
	var sb = reg.get("sandbox_physics")
	var oc = reg.get("organic_crime")
	var rb = reg.get("rage_bridge")

	if sb != null:
		sb.blast_fx.append({"pos": impact_loc, "t": 0.48, "max_t": 0.48, "r": radius, "radius": radius, "col": Color(1.0, 0.78, 0.28)})
		for p: Dictionary in sb.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var diff := Vector2(p["pos"]) - impact_loc
			var d := diff.length()
			if d <= radius:
				var push := diff.normalized() if d > 2.0 else Vector2.from_angle(heading)
				p["vel"] = Vector2(p.get("vel", Vector2.ZERO)) + push * 280.0
				p["z_vel"] = maxf(float(p.get("z_vel", 0.0)), 140.0)
				p["thrown_t"] = maxf(float(p.get("thrown_t", 0.0)), 0.65)
				if bool(p.get("explosive", false)):
					p["burning_t"] = maxf(float(p.get("burning_t", 0.0)), 1.0)
					p["burn_age"] = maxf(float(p.get("burn_age", 0.0)), 1.0)
		if stage >= 4:
			sb.ignite_at(reg, impact_loc, 86.0)

	if oc != null:
		oc.apply_blast_at(reg, impact_loc, radius)
		oc.on_dragon_display(reg, impact_loc, stage)

	var r_enemies = reg.get("enemies")
	if r_enemies is Array:
		for e in (r_enemies as Array):
			if not (e is Dictionary) or int(e.get("hp", 0)) <= 0:
				continue
			if Vector2(e.get("pos", Vector2.ZERO)).distance_to(impact_loc) <= radius:
				e["hp"] = maxi(0, int(e.get("hp", 3)) - (3 if stage >= 4 else 2))
				e["hurt_flash"] = 0.30
				e["stun"] = maxf(float(e.get("stun", 0.0)), 2.2)

	if rb != null and rb.is_native_active():
		rb.trigger_shockwave(_to_rage_pos(reg, rb, impact_world), radius * 1.1, 310.0, stage >= 4)

	var fm = reg.get("farm_mgr")
	if fm != null and fm.has_method("apply_dragon_ember"):
		fm.apply_dragon_ember(reg, impact_loc, impact_loc)

	SoundManager.play_hit()
	SoundManager.play_ballista()
	if reg.get("director") != null:
		reg.director.trigger_camera_shake(9.0, 0.36)


func _is_blocked_at_height(reg, pos_world: Vector2, cur_world_y_m: float, is_airborne: bool) -> bool:
	var g_m: float = sample_ground_y_m(reg, pos_world)
	var roof_m: float = sample_building_roof_y_m(reg, pos_world, 0.85)
	if roof_m > g_m + 0.55 and cur_world_y_m < roof_m - 1.85:
		return true
	if not is_airborne and reg.has_method("point_hits_colliders"):
		var cols := _get_typed_colliders(reg)
		var loc_p := _to_local(reg, pos_world)
		if not cols.is_empty() and reg.point_hits_colliders(loc_p, cols, 12.0):
			return true
	return false


func step_mounted(comp, delta: float) -> void:
	if not mounted or comp == null or comp.region == null or comp.player == null:
		return
	var reg = comp.region
	var p = comp.player
	var px_m: float = WorldAtlasDataScript.CANONICAL_PX_PER_M
	var stage := GameState.active_companion_stage
	var cur_pos: Vector2 = comp.global_position
	var cur_ground_m: float = sample_ground_y_m(reg, cur_pos)
	terrain_elevation_m = cur_ground_m
	_reconcile_external_altitude_writes(cur_ground_m)

	# Continuous dragonfire stream while holding [R]
	var flame_held: bool = Input.is_action_pressed("dragon_command")
	flame_sustain_active = flame_held
	if flame_held and _flame_tick_cd <= 0.0 and _strafe_cd <= 0.28:
		trigger_mounted_flame(comp, true)

	# Active Armored Dive-Slam animation override
	if dive_anim_t > 0.0:
		var prog := clampf(1.0 - (dive_anim_t / maxf(0.01, dive_anim_dur)), 0.0, 1.0)
		var next_dive_pos: Vector2
		if prog < 0.55:
			var u := prog / 0.55
			next_dive_pos = dive_start_pos.lerp(dive_target_pos, u * u)
			world_altitude_m = lerpf(dive_start_world_y_m, dive_target_y_m + 0.55, u * u)
			climb_pitch_rad = lerpf(climb_pitch_rad, -0.45, clampf(delta * 14.0, 0.0, 1.0))
		else:
			if not dive_impact_done:
				dive_impact_done = true
				_execute_dive_slam_impact(comp)
			var u2 := (prog - 0.55) / 0.45
			var pullout_pos := dive_target_pos + Vector2.from_angle(heading) * (88.0 * u2)
			next_dive_pos = dive_target_pos.lerp(pullout_pos, u2)
			var climb_back_y := maxf(dive_start_world_y_m, dive_target_y_m + 3.6)
			world_altitude_m = lerpf(dive_target_y_m + 0.55, climb_back_y, sin(u2 * PI * 0.5))
			target_world_altitude_m = climb_back_y
			climb_pitch_rad = lerpf(climb_pitch_rad, 0.34, clampf(delta * 10.0, 0.0, 1.0))
		var g_d := sample_ground_y_m(reg, next_dive_pos)
		var r_d := sample_building_roof_y_m(reg, next_dive_pos, 0.85)
		surface_floor_y_m = maxf(g_d, r_d if r_d > g_d + 0.5 else g_d)
		terrain_elevation_m = g_d
		_prev_terrain_elevation_m = g_d
		_sync_agl_from_world(g_d)
		comp.global_position = next_dive_pos
		comp.facing = Vector2.from_angle(heading)
		p.position = next_dive_pos
		p.facing = comp.facing
		wing_flap_phase += delta * 11.5
		if p.get("mounted_on_dragon") != null:
			p.set("mounted_on_dragon", true)
			p.set("dragon_mount_lift_px", altitude_px + (22.0 if stage == 3 else 28.0))
		if p.has_method("_update_sprite"):
			p.call("_update_sprite")
		_update_ground_indicators(reg, next_dive_pos)
		_sync_carried_airlift(comp)
		return

	var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var yaw: float = float(p.camera_yaw_rad)
	if absf(yaw) > 0.001 and mv.length_squared() > 0.01:
		mv = mv.rotated(-yaw)

	var climb_in := (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0)

	# Rooftop Perch idle loop — folded wings atop tower/roof; pressing [Q] or moving launches effortlessly back into flight!
	if is_perched:
		if climb_in > 0.01 or mv.length_squared() > 0.04:
			launch_from_perch(comp, 2.2)
		else:
			perch_blend = minf(1.0, perch_blend + delta * 3.4)
			world_altitude_m = perch_y_m
			target_world_altitude_m = perch_y_m
			surface_floor_y_m = perch_y_m
			flight_vel = Vector2.ZERO
			is_boosting = false
			_was_boosting = false
			bank_roll = lerpf(bank_roll, 0.0, clampf(delta * 10.0, 0.0, 1.0))
			climb_pitch_rad = lerpf(climb_pitch_rad, 0.0, clampf(delta * 10.0, 0.0, 1.0))
			comp.is_moving = false
			p.collision_layer = 0
			p.collision_mask = 0
			_sync_agl_from_world(cur_ground_m)
			SoundManager.set_flight_wind_intensity(0.08, 0.0, false)
			if flame_anim_t > 0.0:
				var base_reach_p: float = clampf(105.0 + altitude_px * 0.42, 105.0, 295.0)
				var live_p: Vector2 = _find_mounted_flame_target_world(reg, cur_pos, Vector2.from_angle(heading), base_reach_p)
				flame_target_world_pos = live_p if flame_target_world_pos == Vector2.ZERO else flame_target_world_pos.lerp(live_p, clampf(delta * 10.0, 0.0, 1.0))
				flame_target_y_m = sample_ground_y_m(reg, flame_target_world_pos)
			else:
				flame_target_world_pos = Vector2.ZERO
			p.position = cur_pos
			p.facing = comp.facing
			p.velocity = Vector2.ZERO
			if p.get("mounted_on_dragon") != null:
				p.set("mounted_on_dragon", true)
				p.set("dragon_mount_lift_px", altitude_px + (22.0 if stage == 3 else 28.0))
			if p.has_method("_update_sprite"):
				p.call("_update_sprite")
			_update_ground_indicators(reg, cur_pos)
			return

	perch_blend = maxf(0.0, perch_blend - delta * 4.5)
	var sprint_held := Input.is_action_pressed("sprint") or Input.is_key_pressed(KEY_SHIFT)
	is_boosting = sprint_held and mv.length_squared() > 0.01
	if is_boosting and not _was_boosting and (world_altitude_m - cur_ground_m) > 0.6:
		SoundManager.play_sonic_dive_whoosh(false)
	_was_boosting = is_boosting

	if absf(climb_in) > 0.01:
		apply_climb_input(comp, climb_in, delta)
		if is_perched:
			return

	var was_grounded := (target_world_altitude_m <= cur_ground_m + 0.30) and (world_altitude_m <= cur_ground_m + 0.40) and climb_in <= 0.0
	var prev_world_y := world_altitude_m
	world_altitude_m = lerpf(world_altitude_m, target_world_altitude_m, clampf(delta * 7.8, 0.0, 1.0))
	var climb_vel_m: float = (world_altitude_m - prev_world_y) / maxf(0.004, delta)
	climb_pitch_rad = lerpf(climb_pitch_rad, clampf(climb_vel_m * 0.055, -0.34, 0.34), clampf(delta * 8.0, 0.0, 1.0))

	var airborne := (world_altitude_m - cur_ground_m) >= (14.0 / px_m)
	p.collision_layer = 0 if airborne else _saved_col_layer
	p.collision_mask = 0 if airborne else _saved_col_mask

	var alt_speed_bonus := clampf((world_altitude_m - cur_ground_m) * 0.024, 0.0, 0.25)
	var base_spd := (250.0 if stage >= 4 else 218.0) if not airborne else ((415.0 if stage >= 4 else 350.0) * (1.0 + alt_speed_bonus))
	if sprint_held:
		base_spd *= 1.36

	var tgt_vel := mv.normalized() * base_spd if mv.length_squared() > 0.01 else Vector2.ZERO
	flight_vel = flight_vel.lerp(tgt_vel, clampf(delta * 9.5, 0.0, 1.0))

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

	# 3D Building / Wall / Roof Collision Avoidance!
	if _is_blocked_at_height(reg, next_pos, world_altitude_m, airborne):
		var try_x := Vector2(next_pos.x, cur_pos.y)
		var try_y := Vector2(cur_pos.x, next_pos.y)
		if not _is_blocked_at_height(reg, try_x, world_altitude_m, airborne):
			next_pos = try_x
			flight_vel.y *= 0.2
		elif not _is_blocked_at_height(reg, try_y, world_altitude_m, airborne):
			next_pos = try_y
			flight_vel.x *= 0.2
		else:
			next_pos = cur_pos
			flight_vel *= 0.15

	var prev_heading := heading
	if flight_vel.length_squared() > 16.0:
		heading = lerp_angle(heading, flight_vel.angle(), clampf(delta * 11.5, 0.0, 1.0))
		comp.is_moving = true
	else:
		comp.is_moving = false

	var turn_rate := angle_difference(prev_heading, heading) / maxf(0.004, delta)
	var tgt_bank := clampf(turn_rate * 0.036, -0.24, 0.24) if airborne else 0.0
	bank_roll = lerpf(bank_roll, tgt_bank, clampf(delta * 8.0, 0.0, 1.0))

	var carry_mult := 0.88 if not airlift_kind.is_empty() else 1.0
	var flap_spd := (10.2 if is_boosting else (7.4 if airborne else 4.5)) * carry_mult
	wing_flap_phase += delta * flap_spd
	comp.walk_phase += delta * 10.0
	comp.global_position = next_pos
	comp.facing = Vector2.from_angle(heading)

	# True World-Y elevation update:
	# - When grounded, stick smoothly to ground elevation.
	# - When airborne and terrain DROPS, STAY LEVEL at world_altitude_m (epic valley glide!).
	# - When airborne and terrain or a roof RISES near us, smoothly vault over it with clearance!
	var next_ground_m: float = sample_ground_y_m(reg, next_pos)
	var ahead_pos: Vector2 = next_pos + flight_vel * 0.24
	var ahead_ground_m: float = sample_ground_y_m(reg, ahead_pos)
	var roof_at_next_m: float = sample_building_roof_y_m(reg, next_pos, 0.88)
	var roof_ahead_m: float = sample_building_roof_y_m(reg, ahead_pos, 0.72)

	terrain_elevation_m = next_ground_m
	surface_floor_y_m = maxf(next_ground_m, roof_at_next_m if roof_at_next_m > next_ground_m + 0.50 else next_ground_m)

	if was_grounded and climb_in <= 0.0:
		world_altitude_m = next_ground_m
		target_world_altitude_m = next_ground_m
	else:
		var floor_req_m: float = next_ground_m
		# Smooth terrain climb clearance when flying toward a rising cliff/hill
		if ahead_ground_m > next_ground_m + 0.15:
			floor_req_m = maxf(floor_req_m, ahead_ground_m + 0.80)
		# Smooth roof clearance so you NEVER clip into shingles when flying over or vaulting eaves
		if roof_at_next_m > next_ground_m + 0.50:
			floor_req_m = maxf(floor_req_m, roof_at_next_m + 0.90)
		if roof_ahead_m > ahead_ground_m + 0.50 and world_altitude_m >= roof_ahead_m - 1.95:
			floor_req_m = maxf(floor_req_m, roof_ahead_m + 0.95)

		var max_ceil_m: float = _world_ceiling_m(stage, next_ground_m)
		if target_world_altitude_m < floor_req_m:
			target_world_altitude_m = lerpf(target_world_altitude_m, floor_req_m, clampf(delta * 9.0, 0.0, 1.0))
		if world_altitude_m < floor_req_m:
			world_altitude_m = maxf(floor_req_m - 0.08, lerpf(world_altitude_m, floor_req_m, clampf(delta * 14.0, 0.0, 1.0)))
		target_world_altitude_m = clampf(target_world_altitude_m, next_ground_m, max_ceil_m)
		world_altitude_m = clampf(world_altitude_m, next_ground_m, max_ceil_m)

	_prev_terrain_elevation_m = next_ground_m
	_sync_agl_from_world(next_ground_m)

	# High-altitude wind-rush ambience swelling smoothly above ~8m (plus boost/dive pitch shift!)
	var cur_agl_m: float = maxf(0.0, world_altitude_m - next_ground_m)
	var spd_ratio: float = clampf(flight_vel.length() / 560.0, 0.0, 1.0)
	var wind_int: float = clampf((cur_agl_m - 6.0) / 14.0, 0.0, 0.78) + (0.28 if is_boosting and cur_agl_m > 0.5 else 0.0)
	SoundManager.set_flight_wind_intensity(wind_int if airborne else 0.0, spd_ratio, false)

	# Keep live flame aim target updated while flaming so the 3D breath stream tracks targets cleanly
	if flame_anim_t > 0.0:
		var base_reach: float = clampf(105.0 + altitude_px * 0.42, 105.0, 295.0)
		var live_tgt: Vector2 = _find_mounted_flame_target_world(reg, next_pos, Vector2.from_angle(heading), base_reach)
		if flame_target_world_pos == Vector2.ZERO or flame_target_world_pos.distance_to(next_pos) > 480.0:
			flame_target_world_pos = live_tgt
		else:
			flame_target_world_pos = flame_target_world_pos.lerp(live_tgt, clampf(delta * 10.0, 0.0, 1.0))
		var rt_m := sample_building_roof_y_m(reg, flame_target_world_pos, 0.55)
		var gt_m := sample_ground_y_m(reg, flame_target_world_pos)
		flame_target_y_m = maxf(gt_m, rt_m if rt_m > gt_m + 0.5 else gt_m)
	else:
		flame_target_world_pos = Vector2.ZERO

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


func _update_ground_indicators(reg, pos_world: Vector2) -> void:
	var loc_pos: Vector2 = _to_local(reg, pos_world)
	var cols := _get_typed_colliders(reg)
	var sb = reg.get("sandbox_physics")
	var blocked := false
	var roof_m := sample_building_roof_y_m(reg, pos_world, 0.85)
	var g_m := sample_ground_y_m(reg, pos_world)
	can_perch_here = roof_m > g_m + 0.55 and airlift_kind.is_empty()
	if roof_m > g_m + 0.55:
		blocked = true
	elif not cols.is_empty() and reg.has_method("point_hits_colliders") and reg.point_hits_colliders(loc_pos, cols, 12.0):
		blocked = true
	elif sb != null and sb.is_point_in_water(reg, loc_pos):
		blocked = true
	can_land_here = not blocked

	hover_grab_ready = false
	if not airlift_kind.is_empty():
		return
	if sb != null:
		for p: Dictionary in sb.props:
			if not bool(p.get("carried", false)) and not bool(p.get("detonated", false)) and loc_pos.distance_to(Vector2(p["pos"])) <= 130.0:
				hover_grab_ready = true
				return
	var oc = reg.get("organic_crime")
	if oc != null:
		for ag: Dictionary in oc.agents:
			if not bool(ag.get("in_water", false)) and loc_pos.distance_to(Vector2(ag["pos"])) <= 130.0:
				hover_grab_ready = true
				return
	var rb = reg.get("rage_bridge")
	if GameState.active_companion_stage >= 4 and rb != null and rb.is_native_active():
		if rb.find_nearest_airliftable_vehicle(_to_rage_pos(reg, rb, pos_world), 132.0) >= 0:
			hover_grab_ready = true


func _sync_carried_airlift(comp) -> void:
	if airlift_kind.is_empty() or comp == null or comp.region == null:
		return
	var reg = comp.region
	var pos_world: Vector2 = comp.global_position
	var pos_loc: Vector2 = _to_local(reg, pos_world)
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
		p["pos"] = pos_loc
		p["z_height"] = carry_z
	elif airlift_kind == "npc" and reg.get("organic_crime") != null:
		var ag: Dictionary = reg.organic_crime.find_agent(airlift_id)
		if ag.is_empty():
			airlift_kind = ""
			airlift_id = ""
			return
		ag["pos"] = pos_loc
		if rb != null and rb.is_native_active():
			rb.set_actor_carried(airlift_id, true, _to_rage_pos(reg, rb, pos_world), carry_z, flight_vel, 0.0)
	elif airlift_kind == "vehicle" and rb != null and rb.is_native_active():
		rb.set_vehicle_airlifted(airlift_veh_id, true, _to_rage_pos(reg, rb, pos_world), carry_z, heading, flight_vel)


func _find_safe_landing_pos(reg, around: Vector2) -> Vector2:
	var is_ow: bool = bool(reg.get("open_world_mounted"))
	var bounds := _get_region_bounds(reg)
	var fb: Rect2 = WorldAtlasDataScript.OVERWORLD_FLIGHT_BOUNDS
	var cols := _get_typed_colliders(reg)
	var sb = reg.get("sandbox_physics")
	for rad: float in [0.0, 32.0, 64.0, 102.0, 148.0, 196.0]:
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
			var loc_cand: Vector2 = _to_local(reg, cand)
			if not cols.is_empty() and reg.has_method("point_hits_colliders") and reg.point_hits_colliders(loc_cand, cols, 12.0):
				continue
			var roof_c := sample_building_roof_y_m(reg, cand, 0.85)
			var g_c := sample_ground_y_m(reg, cand)
			if roof_c > g_c + 0.55:
				continue
			if sb != null and sb.is_point_in_water(reg, loc_cand):
				continue
			if is_ow and rad < 110.0:
				var max_step: float = maxf(
					maxf(absf(sample_ground_y_m(reg, cand + Vector2(24.0, 0.0)) - g_c), absf(sample_ground_y_m(reg, cand + Vector2(-24.0, 0.0)) - g_c)),
					maxf(absf(sample_ground_y_m(reg, cand + Vector2(0.0, 24.0)) - g_c), absf(sample_ground_y_m(reg, cand + Vector2(0.0, -24.0)) - g_c))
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
