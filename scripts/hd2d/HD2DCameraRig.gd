extends RefCounted

## Modern Dual-Mode HD-2D & Over-Shoulder 3D Camera Rig for Wings of the Brotherhood.
## Provides:
## - Seamless Octopath/Zelda tilted diorama <-> RDR2/GTA over-the-shoulder 3D framing blend
## - Critically-damped / low-pass velocity look-ahead & smooth elevation damping (zero micro-jitter)
## - Multi-stage occlusion avoidance with thin-prop immunity, quorum whisker filtering,
##   smart roofline crane-over in Diorama mode, and smooth asymmetric spring damping with hysteresis
## - Right-shoulder wall clearance so over-shoulder framing slides cleanly through narrow alleys
## - Intimate indoor room-lock envelope clamping (zero exterior void escape or spring-arm jitter)

const WALL_MARGIN_M := 0.30
const PROBE_RADIUS_DIORAMA_M := 0.34
const PROBE_RADIUS_SHOULDER_M := 0.24
const MIN_COLLISION_DIST := 2.35
const GROUND_CLEARANCE_DIORAMA_M := 0.65
const GROUND_CLEARANCE_SHOULDER_M := 0.48
const OCCLUDE_HOLD_SEC := 0.22
const CRANE_HOLD_SEC := 0.24

# Dual-mode Diorama <-> Over-Shoulder 3D thresholds
const SHOULDER_ENTER_DIST := 9.5
const SHOULDER_FULL_DIST := 5.6
const SHOULDER_MIN_DIST := 4.2
const SHOULDER_DEFAULT_DIST := 5.8
const SHOULDER_DEFAULT_PITCH_DEG := 17.5
const SHOULDER_FOV_OUTDOOR_DEG := 51.0
const SHOULDER_FOV_INDOOR_DEG := 46.5
const SHOULDER_RIGHT_OFFSET_M := 0.56
const SHOULDER_LOOK_UP_M := 0.50
const SHOULDER_LOOK_AHEAD_M := 0.45

# Frame-rate-independent exponential smoothing rates
const FOCUS_SMOOTH_RATE := 10.5
const FOCUS_SHOULDER_RATE := 14.5
const ANGLE_SMOOTH_RATE := 15.0
const ZOOM_SMOOTH_RATE := 10.0
const PULL_IN_SOFT_RATE := 10.5
const PULL_IN_HARD_RATE := 18.5
const PULL_OUT_RATE := 4.4
const CRANE_UP_RATE := 5.8
const CRANE_DOWN_RATE := 3.2
const VEL_SMOOTH_RATE := 8.5
const LEAD_SMOOTH_RATE := 5.2
const MAX_LEAD_M := 0.58
const PIVOT_Y_SMOOTH_RATE := 8.5
const SHOULDER_BLEND_RATE := 8.5
const SHOULDER_OFFSET_RATE := 12.0

var _occluders: Array[Dictionary] = []
var _arm_dist_cur: float = 15.2
var _occlude_hold_timer: float = 0.0
var _crane_pitch_cur: float = 0.0
var _crane_hold_timer: float = 0.0
var _vel_smooth: Vector3 = Vector3.ZERO
var _lead_offset: Vector3 = Vector3.ZERO
var _last_player_pos: Vector3 = Vector3.ZERO
var _has_last_player_pos: bool = false
var _last_collision_ratio: float = 1.0
var _pivot_y_cur: float = 0.0
var _has_pivot_y: bool = false
var _shoulder_blend_cur: float = 0.0
var _shoulder_right_cur: float = 0.0

# Intimate indoor room-lock state (3D world-meter XZ Rect2)
var _interior_room_active: bool = false
var _interior_room_bounds: Rect2 = Rect2()


func clear() -> void:
	_occluders.clear()
	_occlude_hold_timer = 0.0
	_crane_pitch_cur = 0.0
	_crane_hold_timer = 0.0
	_vel_smooth = Vector3.ZERO
	_lead_offset = Vector3.ZERO
	_has_last_player_pos = false
	_last_collision_ratio = 1.0
	_pivot_y_cur = 0.0
	_has_pivot_y = false
	_shoulder_blend_cur = 0.0
	_shoulder_right_cur = 0.0
	_interior_room_active = false
	_interior_room_bounds = Rect2()


func get_occluder_count() -> int:
	return _occluders.size()


func get_collision_ratio() -> float:
	return _last_collision_ratio


func get_effective_arm_dist() -> float:
	return _arm_dist_cur


func get_shoulder_blend() -> float:
	return _shoulder_blend_cur


func get_smoothed_speed_mps() -> float:
	return Vector2(_vel_smooth.x, _vel_smooth.z).length()


func set_interior_room_bounds(room_xz: Rect2) -> bool:
	var norm_r := room_xz.abs()
	if norm_r.size.x < 1.0 or norm_r.size.y < 1.0:
		return false
	var changed: bool = (not _interior_room_active) or (
		_interior_room_bounds.position.distance_squared_to(norm_r.position) > 0.0025
		or _interior_room_bounds.size.distance_squared_to(norm_r.size) > 0.0025
	)
	_interior_room_bounds = norm_r
	_interior_room_active = true
	return changed


func clear_interior_room_bounds() -> void:
	_interior_room_active = false
	_interior_room_bounds = Rect2()


func has_interior_room_bounds() -> bool:
	return _interior_room_active


func get_interior_room_bounds() -> Rect2:
	return _interior_room_bounds


func get_room_max_dist(fallback_max: float) -> float:
	if not _interior_room_active:
		return fallback_max
	var span := maxf(_interior_room_bounds.size.x, _interior_room_bounds.size.y)
	return clampf(span * 0.90, 9.5, minf(fallback_max, 22.0))


func clamp_interior_focus(focus: Vector3, shoulder_blend: float) -> Vector3:
	if not _interior_room_active:
		return focus
	var r := _interior_room_bounds
	var inset_scale := lerpf(1.0, 0.22, clampf(shoulder_blend, 0.0, 1.0))
	var inset_x := minf(r.size.x * 0.24, 2.2) * inset_scale
	var inset_z := minf(r.size.y * 0.24, 2.2) * inset_scale
	var min_x := r.position.x + inset_x
	var max_x := r.end.x - inset_x
	var min_z := r.position.y + inset_z
	var max_z := r.end.y - inset_z
	var out := focus
	out.x = r.get_center().x if min_x >= max_x else clampf(out.x, min_x, max_x)
	out.z = r.get_center().y if min_z >= max_z else clampf(out.z, min_z, max_z)
	return out


func clamp_interior_cam_pos(cam_pos: Vector3, pivot: Vector3, desired_dist: float, shoulder_blend: float) -> Vector3:
	if not _interior_room_active:
		return cam_pos
	var r := _interior_room_bounds
	var span := maxf(r.size.x, r.size.y)
	# In Diorama mode, allow clean cutaway vantage slightly past the open front wall;
	# in Over-Shoulder 3D, tighten smoothly inside the room walls so the interior stays enclosed.
	var diorama_pad := clampf(minf(span * 0.36, desired_dist * 0.42), 1.6, 5.4)
	var shoulder_pad := -0.35
	var pad := lerpf(diorama_pad, shoulder_pad, smoothstep_unit(shoulder_blend))
	var min_x := r.position.x - pad
	var max_x := r.end.x + pad
	var min_z := r.position.y - pad
	var max_z := r.end.y + pad
	var out := cam_pos
	if min_x < max_x:
		out.x = clampf(out.x, min_x, max_x)
	else:
		out.x = r.get_center().x
	if min_z < max_z:
		out.z = clampf(out.z, min_z, max_z)
	else:
		out.z = r.get_center().y
	# Never drop below the room floor plane into the dark under-skirt
	var min_y := lerpf(pivot.y + 1.15, pivot.y - 0.10, clampf(shoulder_blend, 0.0, 1.0))
	out.y = maxf(out.y, min_y)
	return out


func reset_state(init_dist: float, player_pos3: Vector3 = Vector3.ZERO) -> void:
	_arm_dist_cur = maxf(MIN_COLLISION_DIST, init_dist)
	_occlude_hold_timer = 0.0
	_crane_pitch_cur = 0.0
	_crane_hold_timer = 0.0
	_vel_smooth = Vector3.ZERO
	_lead_offset = Vector3.ZERO
	_last_player_pos = player_pos3
	_has_last_player_pos = true
	_last_collision_ratio = 1.0
	_pivot_y_cur = player_pos3.y
	_has_pivot_y = true
	_shoulder_blend_cur = compute_shoulder_blend(init_dist)
	_shoulder_right_cur = SHOULDER_RIGHT_OFFSET_M * _shoulder_blend_cur


static func smoothstep_unit(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func compute_shoulder_blend(dist: float) -> float:
	if dist >= SHOULDER_ENTER_DIST:
		return 0.0
	if dist <= SHOULDER_FULL_DIST:
		return 1.0
	var t := (SHOULDER_ENTER_DIST - dist) / maxf(0.01, SHOULDER_ENTER_DIST - SHOULDER_FULL_DIST)
	return smoothstep_unit(t)


func smooth_shoulder_blend(target_blend: float, delta: float, snap: bool = false) -> float:
	if snap or delta >= 0.5:
		_shoulder_blend_cur = clampf(target_blend, 0.0, 1.0)
	else:
		_shoulder_blend_cur = lerpf(_shoulder_blend_cur, clampf(target_blend, 0.0, 1.0), exp_alpha(SHOULDER_BLEND_RATE, delta))
	return _shoulder_blend_cur


## Computes cohesive Octopath-style HD-2D tilt-shift, warmth, bloom lift & vignette
## parameters from live sun color, sun energy, weather wetness & framing state.
static func compute_diorama_grade(
	sun_col: Color,
	sun_energy: float,
	wetness: float = 0.0,
	fog_disabled: bool = false
) -> Dictionary:
	# Golden-hour warmth peaks when sunlight is warm amber (dawn/dusk) and eases at bright noon/night.
	var sun_warmth_idx: float = clampf((sun_col.r - sun_col.b) * 2.2, 0.0, 1.0)
	var day_factor: float = clampf((sun_energy - 0.42) / 0.78, 0.0, 1.0)
	var night_factor: float = 1.0 - day_factor
	var wet: float = clampf(wetness, 0.0, 1.0)

	var warmth: float = lerpf(0.032, 0.072, day_factor) + sun_warmth_idx * 0.048 * (0.45 + 0.55 * day_factor)
	warmth = clampf(warmth * (1.0 - wet * 0.45), 0.018, 0.135)

	# Bloom lift breathes higher during dusk/night/golden hour so warm street lanterns & glints sing.
	var bloom_lift: float = clampf(0.15 + night_factor * 0.12 + sun_warmth_idx * 0.06 - wet * 0.03, 0.10, 0.30)

	# Gentle cinema vignette: lighter in bright midday, deeper & moodier at night or during storms.
	var vignette: float = clampf(0.24 + night_factor * 0.11 + wet * 0.07, 0.20, 0.40)
	if fog_disabled:
		vignette = minf(vignette, 0.20)

	# Keep the central diorama focal band crisp so mid-ground Flemish gables never over-blur.
	var focus_y: float = 0.50
	var focus_band: float = 0.26 if not fog_disabled else 0.34
	var blur_cap: float = 0.0 if fog_disabled else (1.72 if day_factor > 0.35 else 1.55)

	return {
		"warmth": warmth,
		"bloom_lift": bloom_lift,
		"vignette_strength": vignette,
		"focus_y": focus_y,
		"focus_band": focus_band,
		"blur_cap": blur_cap,
	}


func rebuild_occluders(world_root: Node3D) -> void:
	_occluders.clear()
	if world_root == null:
		return
	_collect_occluders_recursive(world_root, Transform3D.IDENTITY)


static func _resolve_live_occ_node(occ: Dictionary) -> MeshInstance3D:
	var raw = occ.get("node")
	if raw == null or not is_instance_valid(raw) or not (raw is MeshInstance3D):
		return null
	return raw as MeshInstance3D


func mark_queued_free_as_static_baked() -> void:
	for occ: Dictionary in _occluders:
		var raw = occ.get("node")
		if raw != null and (not is_instance_valid(raw) or (raw is Node and (raw as Node).is_queued_for_deletion())):
			occ["baked_static"] = true
			occ["node"] = null


func _collect_occluders_recursive(node: Node, parent_xform: Transform3D) -> void:
	var cur_xform := parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if _is_camera_occluder_mesh(mi, cur_xform):
			_register_occluder(mi, cur_xform)

	for child in node.get_children():
		_collect_occluders_recursive(child, cur_xform)


func _is_camera_occluder_mesh(mi: MeshInstance3D, world_xform: Transform3D) -> bool:
	if mi == null or mi.mesh == null or not mi.visible:
		return false
	# Cutaway interior walls drop down automatically when between camera and player
	if mi.has_meta("cutaway_dir"):
		return false
	# Skip giant merged static chunk containers if rebuilt post-bake
	if mi.name.begins_with("StaticChunk_") or mi.name.begins_with("StaticBatched"):
		return false
	# Skip non-shadow-casting decals, glow bulbs, halos, glass panes, shadows, vision cones, fx
	if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return false
	# Skip water planes / flat quads / particle passes
	if mi.mesh is PlaneMesh or mi.mesh is QuadMesh or mi.mesh is TorusMesh or mi.mesh is SphereMesh:
		return false
	# Check material for transparency / unshaded / shader water
	var mat: Material = mi.material_override
	if mat == null and mi.mesh.get_surface_count() > 0:
		mat = mi.mesh.surface_get_material(0)
	if mat is ShaderMaterial:
		return false
	if mat is BaseMaterial3D:
		var bmat := mat as BaseMaterial3D
		if bmat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			return false
		if bmat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			return false

	var local_aabb := mi.mesh.get_aabb()
	if local_aabb.size.length_squared() < 0.001:
		return false
	var world_aabb := _transform_aabb(world_xform, local_aabb)

	# Ignore ground slabs, roads, carpets, low cutaway cottage south walls, beds, chests, tables
	if world_aabb.end.y < 0.88:
		return false
	if world_aabb.size.y < 0.22:
		return false
	var max_horiz := maxf(world_aabb.size.x, world_aabb.size.z)
	var min_horiz := minf(world_aabb.size.x, world_aabb.size.z)
	if max_horiz < 0.36:
		return false
	# Ignore ultra-thin fence posts / portcullis bars / window mullions
	if min_horiz < 0.14 and max_horiz < 0.55:
		return false
	return true


func _register_occluder(mi: MeshInstance3D, world_xform: Transform3D) -> void:
	var local_aabb := mi.mesh.get_aabb()
	var world_aabb := _transform_aabb(world_xform, local_aabb)
	var scale_vec := world_xform.basis.get_scale()
	var margin_local := Vector3(
		WALL_MARGIN_M / maxf(0.05, absf(scale_vec.x)),
		WALL_MARGIN_M / maxf(0.05, absf(scale_vec.y)),
		WALL_MARGIN_M / maxf(0.05, absf(scale_vec.z))
	)
	var pad_world := Vector3.ONE * (WALL_MARGIN_M + PROBE_RADIUS_DIORAMA_M + 0.08)
	var min_h := minf(world_aabb.size.x, world_aabb.size.z)
	var max_h := maxf(world_aabb.size.x, world_aabb.size.z)
	_occluders.append({
		"node": mi,
		"local_min": local_aabb.position,
		"local_max": local_aabb.end,
		"exp_min": local_aabb.position - margin_local,
		"exp_max": local_aabb.end + margin_local,
		"inv_xform": world_xform.affine_inverse(),
		"raw_min": world_aabb.position,
		"raw_max": world_aabb.end,
		"world_min": world_aabb.position - pad_world,
		"world_max": world_aabb.end + pad_world,
		"min_horiz": min_h,
		"max_horiz": max_h,
		"height_y": world_aabb.size.y,
	})


func sample_obstacle_top_y(pos_xz: Vector2, radius_m: float = 0.85, min_top_y: float = -999.0) -> float:
	var best_y: float = min_top_y
	if _occluders.is_empty():
		return best_y
	var r := maxf(0.15, radius_m)
	for occ: Dictionary in _occluders:
		if not bool(occ.get("baked_static", false)):
			var node_ref: MeshInstance3D = _resolve_live_occ_node(occ)
			if node_ref == null or not node_ref.visible:
				continue
		var rmin: Vector3 = occ["raw_min"]
		var rmax: Vector3 = occ["raw_max"]
		if rmax.y <= best_y:
			continue
		if pos_xz.x + r < rmin.x or pos_xz.x - r > rmax.x:
			continue
		if pos_xz.y + r < rmin.z or pos_xz.y - r > rmax.z:
			continue
		# Skip ultra-wide ground/terrace slabs (> 34m wide and < 1.8m thick)
		var sx := rmax.x - rmin.x
		var sz := rmax.z - rmin.z
		var sy := rmax.y - rmin.y
		if maxf(sx, sz) > 34.0 and sy < 1.8:
			continue
		best_y = rmax.y
	return best_y


func compute_velocity_lead(player_pos3: Vector3, delta: float, allow_lead: bool, max_lead_override: float = -1.0) -> Vector3:
	if not _has_last_player_pos or delta >= 0.5:
		_last_player_pos = player_pos3
		_has_last_player_pos = true
		_vel_smooth = Vector3.ZERO
		_lead_offset = Vector3.ZERO
		return _lead_offset

	if delta > 0.0001:
		var disp := player_pos3 - _last_player_pos
		disp.y = 0.0
		# Teleport / large jump guard so velocity never spikes on region warps
		if disp.length_squared() > 144.0:
			_vel_smooth = Vector3.ZERO
			_lead_offset = Vector3.ZERO
		else:
			var raw_vel := disp / delta
			var raw_spd := raw_vel.length()
			if raw_spd > 28.0:
				raw_vel = raw_vel * (28.0 / raw_spd)
			_vel_smooth = _vel_smooth.lerp(raw_vel, exp_alpha(VEL_SMOOTH_RATE, delta))
	_last_player_pos = player_pos3

	var target_lead := Vector3.ZERO
	if allow_lead:
		var spd := _vel_smooth.length()
		if spd > 0.35:
			var max_lead := max_lead_override if max_lead_override >= 0.0 else MAX_LEAD_M
			var frac := smoothstep_unit((spd - 0.35) / 3.6)
			target_lead = (_vel_smooth / spd) * (max_lead * frac)
	var lead_rate := LEAD_SMOOTH_RATE if target_lead.length_squared() > _lead_offset.length_squared() else (LEAD_SMOOTH_RATE * 0.72)
	_lead_offset = _lead_offset.lerp(target_lead, exp_alpha(lead_rate, delta))
	if _lead_offset.length_squared() < 0.0001 and target_lead == Vector3.ZERO:
		_lead_offset = Vector3.ZERO
	return _lead_offset


func smooth_pivot_y(target_y: float, delta: float, snap: bool = false) -> float:
	if snap or not _has_pivot_y or delta >= 0.5:
		_pivot_y_cur = target_y
		_has_pivot_y = true
		return _pivot_y_cur
	var dy := absf(target_y - _pivot_y_cur)
	var rate := PIVOT_Y_SMOOTH_RATE * (1.55 if dy > 1.25 else (0.85 if dy < 0.18 else 1.0))
	_pivot_y_cur = lerpf(_pivot_y_cur, target_y, exp_alpha(rate, delta))
	return _pivot_y_cur


func resolve_camera_placement(
	pivot: Vector3,
	yaw_rad: float,
	pitch_rad: float,
	desired_dist: float,
	max_pitch_rad: float,
	delta: float,
	snap: bool,
	ground_y_fn: Callable,
	opts: Dictionary = {}
) -> Dictionary:
	var shoulder_blend: float = clampf(float(opts.get("shoulder_blend", _shoulder_blend_cur)), 0.0, 1.0)
	var skip_collision: bool = bool(opts.get("skip_collision", _interior_room_active))
	var allow_crane: bool = bool(opts.get("allow_crane", true)) and (not _interior_room_active) and shoulder_blend < 0.65
	var right_offset_want: float = float(opts.get("right_offset_m", 0.0))
	var sweep_fn: Callable = opts.get("sweep_fn", Callable())
	var use_ext_sweep: bool = sweep_fn.is_valid()

	# Stage 0: Right-shoulder wall clearance so Over-Shoulder framing never clips alley walls
	var right_xz := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	var eff_right_want := right_offset_want
	if not skip_collision and absf(right_offset_want) > 0.01:
		var side_dir := right_xz if right_offset_want > 0.0 else -right_xz
		var side_len := absf(right_offset_want) + 0.34
		var side_res: Dictionary = _run_sweep(pivot, side_dir, side_len, 1.0, use_ext_sweep, sweep_fn)
		var side_clear := maxf(0.0, float(side_res["dist"]) - 0.34)
		eff_right_want = signf(right_offset_want) * minf(absf(right_offset_want), side_clear)
	if snap or delta >= 0.5:
		_shoulder_right_cur = eff_right_want
	else:
		_shoulder_right_cur = lerpf(_shoulder_right_cur, eff_right_want, exp_alpha(SHOULDER_OFFSET_RATE, delta))
	var eff_pivot := pivot + right_xz * _shoulder_right_cur

	# Fast path for room-locked interiors or collision-disabled regions: zero exterior spring-arm jitter
	if skip_collision:
		var target_arm := maxf(minf(MIN_COLLISION_DIST, desired_dist), desired_dist)
		if snap or delta >= 0.5:
			_arm_dist_cur = target_arm
			_crane_pitch_cur = 0.0
		else:
			_arm_dist_cur = lerpf(_arm_dist_cur, target_arm, exp_alpha(ZOOM_SMOOTH_RATE, delta))
			_crane_pitch_cur = lerpf(_crane_pitch_cur, 0.0, exp_alpha(CRANE_DOWN_RATE, delta))
		_occlude_hold_timer = 0.0
		_crane_hold_timer = 0.0
		_last_collision_ratio = 1.0
		var eff_pitch_sc := clampf(pitch_rad + _crane_pitch_cur, deg_to_rad(5.0), max_pitch_rad)
		var eff_dir_sc := _sphere_dir(yaw_rad, eff_pitch_sc)
		var cam_pos_sc := eff_pivot + eff_dir_sc * _arm_dist_cur
		if _interior_room_active:
			cam_pos_sc = clamp_interior_cam_pos(cam_pos_sc, eff_pivot, _arm_dist_cur, shoulder_blend)
		elif ground_y_fn.is_valid():
			var floor_sc: float = float(ground_y_fn.call(cam_pos_sc))
			var min_y_sc := floor_sc + lerpf(GROUND_CLEARANCE_DIORAMA_M, GROUND_CLEARANCE_SHOULDER_M, shoulder_blend)
			if cam_pos_sc.y < min_y_sc:
				cam_pos_sc.y = min_y_sc
		return {
			"cam_pos": cam_pos_sc,
			"arm_dist": _arm_dist_cur,
			"collision_ratio": 1.0,
			"occluded": false,
			"shoulder_right": _shoulder_right_cur,
			"crane_pitch_rad": _crane_pitch_cur,
		}

	# Stage 1: Test line of sight at user's desired yaw/pitch/dist (with quorum thin-prop filtering)
	var base_dir := _sphere_dir(yaw_rad, pitch_rad)
	var base_sweep: Dictionary = _run_sweep(eff_pivot, base_dir, desired_dist, shoulder_blend, use_ext_sweep, sweep_fn)
	var hit_dist: float = float(base_sweep["dist"])
	var center_hit: float = float(base_sweep["center_dist"])
	var target_crane := 0.0

	# Stage 2: Smart roofline crane-over in Diorama mode — gracefully glide up over Flemish roofs
	# instead of violently slamming camera distance into Boy's back
	if allow_crane and hit_dist < desired_dist - 0.22:
		var crane_steps: Array = [6.0, 12.0, 18.0, 24.0] if desired_dist >= 11.0 else [6.0, 11.0]
		var best_crane_dist := hit_dist
		var best_crane_rad := 0.0
		for step_deg_v in crane_steps:
			var test_rad := deg_to_rad(float(step_deg_v))
			var test_pitch := minf(pitch_rad + test_rad, max_pitch_rad)
			var actual_delta := test_pitch - pitch_rad
			if actual_delta < 0.02:
				break
			var test_dir := _sphere_dir(yaw_rad, test_pitch)
			var test_sw: Dictionary = _run_sweep(eff_pivot, test_dir, desired_dist, shoulder_blend, use_ext_sweep, sweep_fn)
			var test_hit: float = float(test_sw["dist"])
			if test_hit > best_crane_dist + 0.90:
				best_crane_dist = test_hit
				best_crane_rad = actual_delta
				if best_crane_dist >= desired_dist - 0.25:
					break
		if best_crane_rad > 0.0:
			hit_dist = best_crane_dist
			target_crane = best_crane_rad * (1.0 - shoulder_blend)

	# Stage 3: Smooth multi-stage asymmetric spring-arm with hysteresis (zero 1-frame snap-ins)
	var min_arm := minf(MIN_COLLISION_DIST, desired_dist)
	var safe_dist := clampf(hit_dist, min_arm, desired_dist)
	var occluded := safe_dist < desired_dist - 0.20

	if snap or delta >= 0.5:
		_arm_dist_cur = safe_dist
		_occlude_hold_timer = OCCLUDE_HOLD_SEC if occluded else 0.0
	elif safe_dist < _arm_dist_cur:
		# Deep center-ray obstruction pulls in faster to prevent near-plane wall clip;
		# grazing / mid-distance occluders glide smoothly without jarring jolts.
		var deep_block: bool = center_hit < _arm_dist_cur * 0.72
		var pull_rate := PULL_IN_HARD_RATE if deep_block else PULL_IN_SOFT_RATE
		_arm_dist_cur = lerpf(_arm_dist_cur, safe_dist, exp_alpha(pull_rate, delta))
		_occlude_hold_timer = OCCLUDE_HOLD_SEC
	else:
		if _occlude_hold_timer > 0.0:
			_occlude_hold_timer = maxf(0.0, _occlude_hold_timer - delta)
		else:
			_arm_dist_cur = lerpf(_arm_dist_cur, safe_dist, exp_alpha(PULL_OUT_RATE, delta))

	_arm_dist_cur = clampf(_arm_dist_cur, min_arm, desired_dist)
	_last_collision_ratio = clampf(_arm_dist_cur / maxf(0.1, desired_dist), 0.0, 1.0)

	# Subtle crane bias when still squeezed in Diorama mode, with hold hysteresis so roofs don't bob
	if allow_crane and target_crane <= 0.01 and _last_collision_ratio < 0.72:
		var squeeze := clampf((0.72 - _last_collision_ratio) / 0.52, 0.0, 1.0)
		target_crane = deg_to_rad(7.0) * squeeze * (1.0 - shoulder_blend)
	if snap or delta >= 0.5:
		_crane_pitch_cur = target_crane
		_crane_hold_timer = CRANE_HOLD_SEC if target_crane > 0.01 else 0.0
	elif target_crane > _crane_pitch_cur:
		_crane_pitch_cur = lerpf(_crane_pitch_cur, target_crane, exp_alpha(CRANE_UP_RATE, delta))
		_crane_hold_timer = CRANE_HOLD_SEC
	else:
		if _crane_hold_timer > 0.0:
			_crane_hold_timer = maxf(0.0, _crane_hold_timer - delta)
		else:
			_crane_pitch_cur = lerpf(_crane_pitch_cur, target_crane, exp_alpha(CRANE_DOWN_RATE, delta))

	var min_eff_pitch := deg_to_rad(lerpf(8.0, 5.0, shoulder_blend))
	var eff_pitch := clampf(pitch_rad + _crane_pitch_cur, min_eff_pitch, max_pitch_rad)
	var eff_dir := _sphere_dir(yaw_rad, eff_pitch)

	# Final soft safety guard along the smoothed craned direction (only clamps if genuinely inside solid wall)
	var final_sw: Dictionary = _run_sweep(eff_pivot, eff_dir, _arm_dist_cur, shoulder_blend, use_ext_sweep, sweep_fn)
	var final_center: float = float(final_sw["center_dist"])
	if final_center < _arm_dist_cur - 0.15:
		var guard_target := maxf(min_arm, final_center)
		_arm_dist_cur = guard_target if (snap or delta >= 0.5) else lerpf(_arm_dist_cur, guard_target, exp_alpha(PULL_IN_HARD_RATE, delta))

	var cam_pos := eff_pivot + eff_dir * _arm_dist_cur

	# Ground / bridge / dock floor clearance
	if ground_y_fn.is_valid():
		var floor_y: float = float(ground_y_fn.call(cam_pos))
		var min_cam_y := floor_y + lerpf(GROUND_CLEARANCE_DIORAMA_M, GROUND_CLEARANCE_SHOULDER_M, shoulder_blend)
		if cam_pos.y < min_cam_y:
			cam_pos.y = min_cam_y

	return {
		"cam_pos": cam_pos,
		"arm_dist": _arm_dist_cur,
		"collision_ratio": _last_collision_ratio,
		"occluded": occluded,
		"shoulder_right": _shoulder_right_cur,
		"crane_pitch_rad": _crane_pitch_cur,
	}


func _run_sweep(
	pivot: Vector3,
	dir_unit: Vector3,
	max_dist: float,
	shoulder_blend: float,
	use_ext_sweep: bool,
	sweep_fn: Callable
) -> Dictionary:
	if use_ext_sweep:
		var res = sweep_fn.call(pivot, dir_unit, max_dist, shoulder_blend)
		if res is Dictionary:
			return res
	return sweep_spring_arm_detailed(pivot, dir_unit, max_dist, shoulder_blend)


func sweep_spring_arm_detailed(
	pivot: Vector3,
	dir_unit: Vector3,
	max_dist: float,
	shoulder_blend: float = 0.0
) -> Dictionary:
	if _occluders.is_empty() or max_dist <= 0.1:
		return {"dist": max_dist, "center_dist": max_dist, "blocked_rays": 0}

	var end_pt := pivot + dir_unit * max_dist
	var seg_min := Vector3(minf(pivot.x, end_pt.x), minf(pivot.y, end_pt.y), minf(pivot.z, end_pt.z))
	var seg_max := Vector3(maxf(pivot.x, end_pt.x), maxf(pivot.y, end_pt.y), maxf(pivot.z, end_pt.z))

	var probe_r := lerpf(PROBE_RADIUS_DIORAMA_M, PROBE_RADIUS_SHOULDER_M, clampf(shoulder_blend, 0.0, 1.0))
	var up_ref := Vector3.UP if absf(dir_unit.y) < 0.96 else Vector3.FORWARD
	var right_v := dir_unit.cross(up_ref).normalized()
	var up_v := right_v.cross(dir_unit).normalized()
	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		right_v * probe_r,
		-right_v * probe_r,
		up_v * (probe_r * 0.72),
		-up_v * (probe_r * 0.72),
	]

	var ray_t: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
	var ray_vec := dir_unit * max_dist
	var is_diorama := shoulder_blend < 0.50

	for occ: Dictionary in _occluders:
		if not bool(occ.get("baked_static", false)):
			var node_ref: MeshInstance3D = _resolve_live_occ_node(occ)
			if node_ref == null or not node_ref.visible:
				continue

		# Thin-prop & lamppost immunity: never bump camera on streetlamps, signposts, or doorway trim
		var min_h: float = float(occ.get("min_horiz", 1.0))
		var max_h: float = float(occ.get("max_horiz", 1.0))
		var h_y: float = float(occ.get("height_y", 2.0))
		if is_diorama:
			if (min_h < 0.48 and max_h < 1.35) or h_y < 1.55:
				continue
		else:
			if min_h < 0.22 and max_h < 0.65:
				continue

		var wmin: Vector3 = occ["world_min"]
		var wmax: Vector3 = occ["world_max"]
		if seg_max.x < wmin.x or seg_min.x > wmax.x:
			continue
		if seg_max.y < wmin.y or seg_min.y > wmax.y:
			continue
		if seg_max.z < wmin.z or seg_min.z > wmax.z:
			continue

		var inv_xf: Transform3D = occ["inv_xform"]
		var lmin: Vector3 = occ["local_min"]
		var lmax: Vector3 = occ["local_max"]
		var emin: Vector3 = occ["exp_min"]
		var emax: Vector3 = occ["exp_max"]

		# Anti-trap: if the player pivot itself is inside the real solid box (archway/overhang), skip it
		var local_pivot := inv_xf * pivot
		if _point_inside_box(local_pivot, lmin, lmax):
			continue

		var local_delta := inv_xf.basis * ray_vec
		for ri in range(5):
			var cur_best := ray_t[ri]
			var local_orig := inv_xf * (pivot + offsets[ri])
			var t := _ray_box_hit_t(local_orig, local_delta, emin, emax, cur_best)
			if t >= 0.0 and t < cur_best:
				ray_t[ri] = t
			elif _point_inside_box(local_orig, emin, emax):
				var t_real := _ray_box_hit_t(local_orig, local_delta, lmin, lmax, cur_best)
				if t_real >= 0.0:
					var margin_t := WALL_MARGIN_M / maxf(0.1, max_dist)
					var pulled_t := maxf(0.02, t_real - margin_t)
					if pulled_t < cur_best:
						ray_t[ri] = pulled_t

	var center_t := ray_t[0]
	var blocked_outer := 0
	var min1 := 1.0
	var min2 := 1.0
	for ri in range(1, 5):
		var rt := ray_t[ri]
		if rt < 0.985:
			blocked_outer += 1
		if rt < min1:
			min2 = min1
			min1 = rt
		elif rt < min2:
			min2 = rt

	var eff_t := 1.0
	if is_diorama:
		# Quorum filter in Diorama: ignore single outer whisker grazing a roof corner/doorframe
		if center_t < 0.985:
			eff_t = minf(center_t, min2)
		elif blocked_outer >= 2:
			eff_t = min2
		else:
			eff_t = 1.0
	else:
		# Over-Shoulder 3D: protect near plane cleanly while shrugging off 1-ray edge dust
		if center_t < 0.985:
			eff_t = minf(center_t, min1)
		elif blocked_outer >= 2:
			eff_t = min1
		else:
			eff_t = lerpf(1.0, min1, 0.35)

	return {
		"dist": max_dist * eff_t,
		"center_dist": max_dist * center_t,
		"blocked_rays": blocked_outer + (1 if center_t < 0.985 else 0),
	}


func get_foreground_occluded_meshes(pivot: Vector3, cam_pos: Vector3, shoulder_blend: float = 0.0) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if _occluders.is_empty() or shoulder_blend >= 0.60:
		return out
	var dir_vec := cam_pos - pivot
	var dist := dir_vec.length()
	if dist < 2.2:
		return out
	var dir_unit := dir_vec / dist
	# Check a tightened corridor strictly between Boy and camera so nearby foreground gables fade cleanly
	var seg_min := Vector3(minf(pivot.x, cam_pos.x), minf(pivot.y, cam_pos.y), minf(pivot.z, cam_pos.z))
	var seg_max := Vector3(maxf(pivot.x, cam_pos.x), maxf(pivot.y, cam_pos.y), maxf(pivot.z, cam_pos.z))
	var lateral := dir_unit.cross(Vector3.UP)
	if lateral.length_squared() < 0.01:
		lateral = Vector3.RIGHT
	else:
		lateral = lateral.normalized()
	var offsets: Array[Vector3] = [Vector3.ZERO, lateral * 0.45, -lateral * 0.45]

	for occ: Dictionary in _occluders:
		if bool(occ.get("baked_static", false)):
			continue
		var node_ref: MeshInstance3D = _resolve_live_occ_node(occ)
		if node_ref == null or not node_ref.visible:
			continue
		if float(occ.get("height_y", 0.0)) < 1.65:
			continue
		# Only lower individual building walls/roofs (skip huge terrain/floor slabs or non-uniformly rotated roofs)
		var min_h: float = float(occ.get("min_horiz", 0.0))
		var max_h: float = float(occ.get("max_horiz", 0.0))
		if max_h > 24.0 or min_h < 0.30:
			continue
		if not node_ref.rotation.is_zero_approx():
			continue
		var wmin: Vector3 = occ["raw_min"]
		var wmax: Vector3 = occ["raw_max"]
		if seg_max.x < wmin.x or seg_min.x > wmax.x or seg_max.y < wmin.y or seg_min.y > wmax.y or seg_max.z < wmin.z or seg_min.z > wmax.z:
			continue
		var inv_xf: Transform3D = occ["inv_xform"]
		var lmin: Vector3 = occ["local_min"]
		var lmax: Vector3 = occ["local_max"]
		if _point_inside_box(inv_xf * pivot, lmin, lmax):
			continue
		var local_delta := inv_xf.basis * dir_vec
		var hit_found := false
		for off: Vector3 in offsets:
			var t := _ray_box_hit_t(inv_xf * (pivot + off), local_delta, lmin, lmax, 0.94)
			if t > 0.04 and t < 0.94:
				hit_found = true
				break
		if hit_found:
			out.append(node_ref)
	return out


func _sweep_spring_arm(pivot: Vector3, dir_unit: Vector3, max_dist: float) -> float:
	var res := sweep_spring_arm_detailed(pivot, dir_unit, max_dist, _shoulder_blend_cur)
	return float(res["dist"])


static func exp_alpha(rate: float, delta: float) -> float:
	if delta >= 0.95:
		return 1.0
	return 1.0 - exp(-rate * maxf(0.0, delta))


static func _sphere_dir(yaw_rad: float, pitch_rad: float) -> Vector3:
	var horiz := cos(pitch_rad)
	var vert := sin(pitch_rad)
	return Vector3(sin(yaw_rad) * horiz, vert, cos(yaw_rad) * horiz).normalized()


static func _point_inside_box(p: Vector3, bmin: Vector3, bmax: Vector3) -> bool:
	return (
		p.x >= bmin.x and p.x <= bmax.x
		and p.y >= bmin.y and p.y <= bmax.y
		and p.z >= bmin.z and p.z <= bmax.z
	)


static func _ray_box_hit_t(origin: Vector3, delta_vec: Vector3, bmin: Vector3, bmax: Vector3, max_t: float) -> float:
	var t_min := 0.0
	var t_max := max_t

	if absf(delta_vec.x) < 1e-6:
		if origin.x < bmin.x or origin.x > bmax.x:
			return -1.0
	else:
		var inv_x := 1.0 / delta_vec.x
		var t1 := (bmin.x - origin.x) * inv_x
		var t2 := (bmax.x - origin.x) * inv_x
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return -1.0

	if absf(delta_vec.y) < 1e-6:
		if origin.y < bmin.y or origin.y > bmax.y:
			return -1.0
	else:
		var inv_y := 1.0 / delta_vec.y
		var t1 := (bmin.y - origin.y) * inv_y
		var t2 := (bmax.y - origin.y) * inv_y
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return -1.0

	if absf(delta_vec.z) < 1e-6:
		if origin.z < bmin.z or origin.z > bmax.z:
			return -1.0
	else:
		var inv_z := 1.0 / delta_vec.z
		var t1 := (bmin.z - origin.z) * inv_z
		var t2 := (bmax.z - origin.z) * inv_z
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return -1.0

	if t_min <= 0.0001:
		return -1.0
	return t_min


static func _transform_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
	var p := local_aabb.position
	var s := local_aabb.size
	var corners: Array[Vector3] = [
		xf * Vector3(p.x, p.y, p.z),
		xf * Vector3(p.x + s.x, p.y, p.z),
		xf * Vector3(p.x, p.y + s.y, p.z),
		xf * Vector3(p.x, p.y, p.z + s.z),
		xf * Vector3(p.x + s.x, p.y + s.y, p.z),
		xf * Vector3(p.x + s.x, p.y, p.z + s.z),
		xf * Vector3(p.x, p.y + s.y, p.z + s.z),
		xf * Vector3(p.x + s.x, p.y + s.y, p.z + s.z),
	]
	var out_min := corners[0]
	var out_max := corners[0]
	for i in range(1, corners.size()):
		var c := corners[i]
		out_min = Vector3(minf(out_min.x, c.x), minf(out_min.y, c.y), minf(out_min.z, c.z))
		out_max = Vector3(maxf(out_max.x, c.x), maxf(out_max.y, c.y), maxf(out_max.z, c.z))
	return AABB(out_min, out_max - out_min)
