extends RefCounted

## Modern 3D third-person / HD-2D diorama camera rig with automatic architectural
## wall/building collision avoidance, multi-ray frustum whisker sweeps, asymmetric
## spring damping (fast pull-in, smooth ease-out with hysteresis), gentle crane-up
## over nearby obstacles, ground-floor clearance, and subtle velocity look-ahead.

const WALL_MARGIN_M := 0.30
const PROBE_RADIUS_M := 0.34
const MIN_COLLISION_DIST := 2.45
const GROUND_CLEARANCE_M := 0.65
const OCCLUDE_HOLD_SEC := 0.11

const FOCUS_SMOOTH_RATE := 9.5
const ANGLE_SMOOTH_RATE := 13.5
const ZOOM_SMOOTH_RATE := 9.0
const PULL_IN_RATE := 26.0
const PULL_OUT_RATE := 5.2
const LEAD_SMOOTH_RATE := 5.5
const MAX_LEAD_M := 0.38
const PIVOT_Y_SMOOTH_RATE := 8.5

var _occluders: Array[Dictionary] = []
var _arm_dist_cur: float = 15.2
var _occlude_hold_timer: float = 0.0
var _crane_pitch_cur: float = 0.0
var _lead_offset: Vector3 = Vector3.ZERO
var _last_player_pos: Vector3 = Vector3.ZERO
var _has_last_player_pos: bool = false
var _last_collision_ratio: float = 1.0
var _pivot_y_cur: float = 0.0
var _has_pivot_y: bool = false


func clear() -> void:
	_occluders.clear()
	_occlude_hold_timer = 0.0
	_crane_pitch_cur = 0.0
	_lead_offset = Vector3.ZERO
	_has_last_player_pos = false
	_last_collision_ratio = 1.0
	_pivot_y_cur = 0.0
	_has_pivot_y = false


func get_occluder_count() -> int:
	return _occluders.size()


func get_collision_ratio() -> float:
	return _last_collision_ratio


func get_effective_arm_dist() -> float:
	return _arm_dist_cur


func reset_state(init_dist: float, player_pos3: Vector3 = Vector3.ZERO) -> void:
	_arm_dist_cur = maxf(MIN_COLLISION_DIST, init_dist)
	_occlude_hold_timer = 0.0
	_crane_pitch_cur = 0.0
	_lead_offset = Vector3.ZERO
	_last_player_pos = player_pos3
	_has_last_player_pos = true
	_last_collision_ratio = 1.0
	_pivot_y_cur = player_pos3.y
	_has_pivot_y = true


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


func mark_queued_free_as_static_baked() -> void:
	for occ: Dictionary in _occluders:
		var node_ref: MeshInstance3D = occ.get("node")
		if node_ref != null and (not is_instance_valid(node_ref) or node_ref.is_queued_for_deletion()):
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
	var pad_world := Vector3.ONE * (WALL_MARGIN_M + PROBE_RADIUS_M + 0.08)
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
	})


func sample_obstacle_top_y(pos_xz: Vector2, radius_m: float = 0.85, min_top_y: float = -999.0) -> float:
	var best_y: float = min_top_y
	if _occluders.is_empty():
		return best_y
	var r := maxf(0.15, radius_m)
	for occ: Dictionary in _occluders:
		if not bool(occ.get("baked_static", false)):
			var node_ref: MeshInstance3D = occ.get("node")
			if node_ref == null or not is_instance_valid(node_ref) or not node_ref.visible:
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


func compute_velocity_lead(player_pos3: Vector3, delta: float, allow_lead: bool) -> Vector3:
	if not _has_last_player_pos or delta >= 0.5:
		_last_player_pos = player_pos3
		_has_last_player_pos = true
		_lead_offset = Vector3.ZERO
		return _lead_offset

	var target_lead := Vector3.ZERO
	if allow_lead and delta > 0.0001:
		var vel := (player_pos3 - _last_player_pos) / delta
		vel.y = 0.0
		var spd := vel.length()
		if spd > 0.42:
			var frac := clampf((spd - 0.42) / 3.1, 0.0, 1.0)
			frac = frac * frac * (3.0 - 2.0 * frac)
			target_lead = vel.normalized() * (MAX_LEAD_M * frac)
	_last_player_pos = player_pos3
	var lead_alpha := exp_alpha(LEAD_SMOOTH_RATE, delta)
	_lead_offset = _lead_offset.lerp(target_lead, lead_alpha)
	return _lead_offset


func smooth_pivot_y(target_y: float, delta: float, snap: bool = false) -> float:
	if snap or not _has_pivot_y or delta >= 0.5:
		_pivot_y_cur = target_y
		_has_pivot_y = true
		return _pivot_y_cur
	var dy := absf(target_y - _pivot_y_cur)
	var rate := PIVOT_Y_SMOOTH_RATE * (1.45 if dy > 1.25 else 1.0)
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
	ground_y_fn: Callable
) -> Dictionary:
	# Stage 1: Test direct line of sight at user's desired yaw/pitch/dist
	var base_dir := _sphere_dir(yaw_rad, pitch_rad)
	var hit_dist := _sweep_spring_arm(pivot, base_dir, desired_dist)
	var target_crane := 0.0

	# Stage 2: Smart roofline crane-over — if a nearby building/wall blocks a mid/far
	# camera ray, try gently elevating pitch to clear the roofline before slamming zoom in
	if hit_dist < desired_dist - 0.12:
		var crane_steps: Array = [6.0, 12.0, 18.0, 24.0] if desired_dist >= 11.0 else [6.0, 11.0]
		var best_crane_dist := hit_dist
		var best_crane_rad := 0.0
		for step_deg_v in crane_steps:
			var step_deg: float = float(step_deg_v)
			var test_rad := deg_to_rad(step_deg)
			var test_pitch := minf(pitch_rad + test_rad, max_pitch_rad)
			var actual_delta := test_pitch - pitch_rad
			if actual_delta < 0.02:
				break
			var test_dir := _sphere_dir(yaw_rad, test_pitch)
			var test_hit := _sweep_spring_arm(pivot, test_dir, desired_dist)
			if test_hit > best_crane_dist + 0.75:
				best_crane_dist = test_hit
				best_crane_rad = actual_delta
				if best_crane_dist >= desired_dist - 0.15:
					break
		if best_crane_rad > 0.0:
			hit_dist = best_crane_dist
			target_crane = best_crane_rad

	# Stage 3: Spring-arm pull-in for any remaining obstruction (tall walls, interiors, low orbits)
	var safe_dist := clampf(hit_dist, minf(MIN_COLLISION_DIST, desired_dist), desired_dist)
	var occluded := safe_dist < desired_dist - 0.12

	# Asymmetric spring damping: fast pull-in so walls never clip, smooth ease-out with brief hold
	if snap:
		_arm_dist_cur = safe_dist
		_occlude_hold_timer = OCCLUDE_HOLD_SEC if occluded else 0.0
	elif safe_dist < _arm_dist_cur:
		_arm_dist_cur = lerpf(_arm_dist_cur, safe_dist, exp_alpha(PULL_IN_RATE, delta))
		if _arm_dist_cur - safe_dist < 0.05:
			_arm_dist_cur = safe_dist
		_occlude_hold_timer = OCCLUDE_HOLD_SEC
	else:
		if _occlude_hold_timer > 0.0:
			_occlude_hold_timer = maxf(0.0, _occlude_hold_timer - delta)
		else:
			_arm_dist_cur = lerpf(_arm_dist_cur, safe_dist, exp_alpha(PULL_OUT_RATE, delta))

	_arm_dist_cur = clampf(_arm_dist_cur, minf(MIN_COLLISION_DIST, desired_dist), desired_dist)
	_last_collision_ratio = clampf(_arm_dist_cur / maxf(0.1, desired_dist), 0.0, 1.0)

	# Extra slight crane bias when still squeezed close against a wall
	if target_crane <= 0.01 and _last_collision_ratio < 0.78:
		var squeeze := clampf((0.78 - _last_collision_ratio) / 0.58, 0.0, 1.0)
		target_crane = deg_to_rad(7.5) * squeeze
	if snap:
		_crane_pitch_cur = target_crane
	else:
		var crane_rate := 12.0 if target_crane > _crane_pitch_cur else 5.5
		_crane_pitch_cur = lerpf(_crane_pitch_cur, target_crane, exp_alpha(crane_rate, delta))

	var eff_pitch := clampf(pitch_rad + _crane_pitch_cur, deg_to_rad(8.0), max_pitch_rad)
	var eff_dir := _sphere_dir(yaw_rad, eff_pitch)

	# Final safety verification along the smoothed craned direction so intermediate angles never clip
	var final_hit := _sweep_spring_arm(pivot, eff_dir, _arm_dist_cur)
	_arm_dist_cur = minf(_arm_dist_cur, maxf(minf(MIN_COLLISION_DIST, desired_dist), final_hit))

	var cam_pos := pivot + eff_dir * _arm_dist_cur

	# Floor / ground clearance so low angles never clip into raised docks, bridges, or water
	if ground_y_fn.is_valid():
		var floor_y: float = float(ground_y_fn.call(cam_pos))
		var min_cam_y := floor_y + GROUND_CLEARANCE_M
		if cam_pos.y < min_cam_y:
			cam_pos.y = min_cam_y

	return {
		"cam_pos": cam_pos,
		"arm_dist": _arm_dist_cur,
		"collision_ratio": _last_collision_ratio,
		"occluded": occluded,
	}


func _sweep_spring_arm(pivot: Vector3, dir_unit: Vector3, max_dist: float) -> float:
	if _occluders.is_empty() or max_dist <= 0.1:
		return max_dist

	var end_pt := pivot + dir_unit * max_dist
	var seg_min := Vector3(minf(pivot.x, end_pt.x), minf(pivot.y, end_pt.y), minf(pivot.z, end_pt.z))
	var seg_max := Vector3(maxf(pivot.x, end_pt.x), maxf(pivot.y, end_pt.y), maxf(pivot.z, end_pt.z))

	# Build orthonormal basis around ray for 5-ray frustum whisker bundle
	var up_ref := Vector3.UP if absf(dir_unit.y) < 0.96 else Vector3.FORWARD
	var right_v := dir_unit.cross(up_ref).normalized()
	var up_v := right_v.cross(dir_unit).normalized()
	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		right_v * PROBE_RADIUS_M,
		-right_v * PROBE_RADIUS_M,
		up_v * (PROBE_RADIUS_M * 0.75),
		-up_v * (PROBE_RADIUS_M * 0.75),
	]

	var best_t := 1.0
	var ray_vec := dir_unit * max_dist

	for occ: Dictionary in _occluders:
		if not bool(occ.get("baked_static", false)):
			var node_ref: MeshInstance3D = occ.get("node")
			if node_ref == null or not is_instance_valid(node_ref) or not node_ref.visible:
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

		# Anti-trap: if the player pivot itself is inside the real solid box (e.g. archway/overhang), skip it
		var local_pivot := inv_xf * pivot
		if _point_inside_box(local_pivot, lmin, lmax):
			continue

		var local_delta := inv_xf.basis * ray_vec
		for off: Vector3 in offsets:
			var local_orig := inv_xf * (pivot + off)
			var t := _ray_box_hit_t(local_orig, local_delta, emin, emax, best_t)
			if t >= 0.0 and t < best_t:
				best_t = t
			elif _point_inside_box(local_orig, emin, emax):
				# Probe starts within wall margin (player standing right against wall):
				# test the actual unexpanded wall so orbiting *into* the wall still pulls in cleanly
				var t_real := _ray_box_hit_t(local_orig, local_delta, lmin, lmax, best_t)
				if t_real >= 0.0:
					var margin_t := WALL_MARGIN_M / maxf(0.1, max_dist)
					var pulled_t := maxf(0.02, t_real - margin_t)
					if pulled_t < best_t:
						best_t = pulled_t

	return max_dist * best_t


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

