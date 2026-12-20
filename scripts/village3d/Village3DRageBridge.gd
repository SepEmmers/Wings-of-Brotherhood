class_name Village3DRageBridge
extends RefCounted

## GDScript bridge to the native C++20 `RageEngine3D` GDExtension class.
## Drives critically-damped 3D Euphoria procedural pose layering (pelvis bounce/squash,
## spine/chest acceleration lean, cornering bank, slope tilt, saddle sway, stumble recovery,
## water buoyancy) and exact analytical 3D 2-bone IK for GTA 6-style fixed ledge hand clasps.

var _native = null
var is_native: bool = false
var _fallback_ledges: Array[Dictionary] = []


func _init() -> void:
	if ClassDB.class_exists("RageEngine3D"):
		_native = ClassDB.instantiate("RageEngine3D")
		if _native != null:
			is_native = true


func get_engine_info() -> String:
	if is_native:
		return str(_native.call("get_engine_info_3d"))
	return "WotB-RAGE-3D-Fallback (GDScript)"


func reset() -> void:
	if is_native:
		_native.call("reset")
	else:
		_fallback_ledges.clear()


func clear_ledges() -> void:
	if is_native:
		_native.call("clear_ledges")
	else:
		_fallback_ledges.clear()


func get_ledge_count() -> int:
	if is_native:
		return int(_native.call("get_ledge_count"))
	return _fallback_ledges.size()


func register_ledge_line(id: int, a: Vector3, b: Vector3, normal: Vector3, top_depth: float = 0.9, kind: int = 0) -> int:
	if is_native:
		return int(_native.call("register_ledge_line", id, a.x, a.y, a.z, b.x, b.y, b.z, normal.x, normal.y, normal.z, top_depth, kind))
	_fallback_ledges.append({"id": id, "a": a, "b": b, "n": normal.normalized(), "d": top_depth, "k": kind})
	return _fallback_ledges.size()


func find_best_ledge(pos: Vector3, fwd: Vector3, mode: int, min_h: float, max_h: float, max_dist: float) -> Dictionary:
	if is_native:
		var res: PackedFloat32Array = _native.call("find_best_ledge", pos.x, pos.y, pos.z, fwd.x, fwd.z, mode, min_h, max_h, max_dist)
		return _unpack_ledge(res)
	# Minimal GDScript fallback
	var best: Dictionary = {"found": false}
	var best_score := 1e9
	var f2 := Vector2(fwd.x, fwd.z).normalized()
	for l in _fallback_ledges:
		var a: Vector3 = l["a"]
		var b: Vector3 = l["b"]
		var n: Vector3 = l["n"]
		var ab := b - a
		var ab2 := Vector2(ab.x, ab.z)
		if ab2.length_squared() < 1e-4:
			continue
		var t := clampf((Vector2(pos.x - a.x, pos.z - a.z).dot(ab2)) / ab2.length_squared(), 0.0, 1.0)
		var g := a.lerp(b, t)
		var dh := g.y - pos.y
		if dh < min_h or dh > max_h:
			continue
		var dist := Vector2(pos.x - g.x, pos.z - g.z).length()
		if dist > max_dist:
			continue
		var dot_f := f2.dot(Vector2(-n.x, -n.z))
		var min_f := -0.25 if mode == 2 else 0.22
		if dot_f <= min_f:
			continue
		if dist < best_score:
			best_score = dist
			var tang := ab.normalized()
			var span := minf(0.22, ab.length() * 0.42)
			best = {
				"found": true, "id": int(l["id"]), "t": t, "grab": g, "normal": n, "tangent": tang,
				"hand_l": g - tang * span, "hand_r": g + tang * span,
				"stand": g - n * clampf(float(l["d"]) * 0.5, 0.36, 0.55) + Vector3(0.0, 0.04, 0.0),
				"kind": int(l["k"]),
			}
	return best


func evaluate_ledge_at(ledge_id: int, t_param: float) -> Dictionary:
	if is_native:
		var res: PackedFloat32Array = _native.call("evaluate_ledge_at", ledge_id, t_param)
		return _unpack_ledge(res)
	for l in _fallback_ledges:
		if int(l["id"]) == ledge_id:
			var a: Vector3 = l["a"]
			var b: Vector3 = l["b"]
			var n: Vector3 = l["n"]
			var ab := b - a
			var tang := ab.normalized()
			var t := clampf(t_param, 0.05, 0.95)
			var g := a.lerp(b, t)
			var span := minf(0.22, ab.length() * 0.42)
			return {
				"found": true, "id": ledge_id, "t": t, "grab": g, "normal": n, "tangent": tang,
				"hand_l": g - tang * span, "hand_r": g + tang * span,
				"stand": g - n * clampf(float(l["d"]) * 0.5, 0.36, 0.55) + Vector3(0.0, 0.04, 0.0),
				"kind": int(l["k"]),
			}
	return {"found": false}


func _unpack_ledge(res: PackedFloat32Array) -> Dictionary:
	if res.size() < 22 or res[0] < 0.5:
		return {"found": false}
	return {
		"found": true,
		"id": int(res[1]),
		"t": res[2],
		"grab": Vector3(res[3], res[4], res[5]),
		"normal": Vector3(res[6], res[7], res[8]),
		"tangent": Vector3(res[9], res[10], res[11]),
		"hand_l": Vector3(res[12], res[13], res[14]),
		"hand_r": Vector3(res[15], res[16], res[17]),
		"stand": Vector3(res[18], res[19], res[20]),
		"kind": int(res[21]),
	}


func solve_two_bone_ik_3d(sh: Vector3, tgt: Vector3, pole: Vector3, len_upper: float, len_lower: float) -> Dictionary:
	if is_native:
		var r: PackedFloat32Array = _native.call("solve_two_bone_ik_3d", sh.x, sh.y, sh.z, tgt.x, tgt.y, tgt.z, pole.x, pole.y, pole.z, len_upper, len_lower)
		if r.size() >= 7:
			return {
				"elbow": Vector3(r[0], r[1], r[2]),
				"hand": Vector3(r[3], r[4], r[5]),
				"reach_ratio": r[6],
			}
	return {"elbow": (sh + tgt) * 0.5, "hand": tgt, "reach_ratio": 1.0}


func apply_player_impact(impulse: Vector3, severity: float) -> void:
	if is_native:
		_native.call("apply_player_impact", impulse.x, impulse.y, impulse.z, severity)


func step_euphoria_3d(
	dt: float,
	pos: Vector3,
	vel: Vector3,
	yaw: float,
	yaw_rate: float,
	on_floor: bool,
	ground_normal: Vector3,
	submersion: float,
	loco_state: int
) -> PackedFloat32Array:
	if is_native:
		_native.call(
			"step_euphoria_3d",
			dt, pos.x, pos.y, pos.z, vel.x, vel.y, vel.z,
			yaw, yaw_rate, on_floor,
			ground_normal.x, ground_normal.y, ground_normal.z,
			submersion, loco_state
		)
		return _native.call("get_pose_snapshot_3d") as PackedFloat32Array
	var z := PackedFloat32Array()
	z.resize(16)
	return z


func apply_pose_layer(skel: Skeleton3D, pose_snap: PackedFloat32Array, climb_ik: Dictionary) -> void:
	if skel == null or pose_snap.size() < 16:
		return

	var pelvis_dy := pose_snap[0]
	var sp_pitch := pose_snap[1]
	var sp_roll := pose_snap[2]
	var sp_yaw := pose_snap[3]
	var ch_pitch := pose_snap[4]
	var ch_roll := pose_snap[5]
	var hd_pitch := pose_snap[6]
	var hd_yaw := pose_snap[7]
	var arm_abd := pose_snap[8]
	var arm_l_p := pose_snap[9]
	var arm_r_p := pose_snap[10]

	var idx_hips := skel.find_bone("Hips")
	if idx_hips >= 0 and absf(pelvis_dy) > 0.0005:
		var hp := skel.get_bone_pose_position(idx_hips)
		skel.set_bone_pose_position(idx_hips, hp + Vector3(0.0, pelvis_dy, 0.0))

	# Keep spine/chest strictly upright during normal camera steering; only apply roll on real impact stumbles!
	var stumble_w := pose_snap[12]
	var roll_scale := 1.0 if stumble_w > 0.05 else 0.0
	_add_bone_local_euler(skel, "Spine", Vector3(sp_pitch, sp_yaw, sp_roll * roll_scale))
	_add_bone_local_euler(skel, "Chest", Vector3(ch_pitch, 0.0, ch_roll * roll_scale))
	_add_bone_local_euler(skel, "Head", Vector3(hd_pitch, hd_yaw, 0.0))

	# Only layer subtle arm flare during real stumble/impact reactions so normal locomotion arms stay pure!
	if stumble_w > 0.05 and (absf(arm_abd) > 0.002 or absf(arm_l_p) > 0.002):
		_add_bone_local_euler(skel, "UpperArmL", Vector3(arm_l_p * 0.5, 0.0, 0.0))
	if stumble_w > 0.05 and (absf(arm_abd) > 0.002 or absf(arm_r_p) > 0.002):
		_add_bone_local_euler(skel, "UpperArmR", Vector3(arm_r_p * 0.5, 0.0, 0.0))

	# Exact analytical 3D 2-bone IK clasp when hanging on or mantling up a fixed ledge line!
	if bool(climb_ik.get("active", false)):
		var weight := clampf(float(climb_ik.get("weight", 1.0)), 0.0, 1.0)
		var wall_n: Vector3 = climb_ik.get("normal", Vector3.BACK)
		if weight > 0.02:
			_apply_arm_ik_world(skel, "L", climb_ik.get("hand_l", Vector3.ZERO), wall_n, weight)
			_apply_arm_ik_world(skel, "R", climb_ik.get("hand_r", Vector3.ZERO), wall_n, weight)


func _add_bone_local_euler(skel: Skeleton3D, bone_name: String, euler_rad: Vector3) -> void:
	var idx := skel.find_bone(bone_name)
	if idx < 0:
		return
	var q_cur := skel.get_bone_pose_rotation(idx)
	var q_delta := Quaternion.from_euler(euler_rad)
	skel.set_bone_pose_rotation(idx, (q_cur * q_delta).normalized())


func _apply_arm_ik_world(skel: Skeleton3D, tag: String, target_world: Vector3, wall_normal: Vector3, weight: float) -> void:
	var i_up := skel.find_bone("UpperArm" + tag)
	var i_fo := skel.find_bone("Forearm" + tag)
	var i_ha := skel.find_bone("Hand" + tag)
	if i_up < 0 or i_fo < 0 or i_ha < 0:
		return

	var skel_xf := skel.global_transform
	var skel_inv := skel_xf.affine_inverse()
	var tgt_local := skel_inv * target_world
	var n_local := (skel_inv.basis * wall_normal).normalized()

	var p_sh := skel.get_bone_global_pose(i_up).origin
	var p_el := skel.get_bone_global_pose(i_fo).origin
	var p_ha := skel.get_bone_global_pose(i_ha).origin

	var len_u := maxf(0.10, p_sh.distance_to(p_el))
	var len_l := maxf(0.10, p_el.distance_to(p_ha))

	# Elbow bends naturally outward/downward away from the wall so forearms clear stone coping!
	var side_dir := Vector3.RIGHT if tag == "L" else Vector3.LEFT
	var pole_local := p_sh + n_local * 0.45 + Vector3.DOWN * 0.55 + side_dir * 0.25

	var solved := solve_two_bone_ik_3d(p_sh, tgt_local, pole_local, len_u, len_l)
	var el_tgt: Vector3 = solved["elbow"]
	var ha_tgt: Vector3 = solved["hand"]

	# Aim UpperArm{tag} from shoulder -> solved elbow
	var cur_u_dir := (p_el - p_sh).normalized()
	var des_u_dir := (el_tgt - p_sh).normalized()
	if cur_u_dir.length_squared() > 0.01 and des_u_dir.length_squared() > 0.01:
		var q_rot_u := _quat_from_to(cur_u_dir, des_u_dir)
		var g_up := skel.get_bone_global_pose(i_up)
		var q_new_g_u := (q_rot_u * g_up.basis.get_rotation_quaternion()).normalized()
		var q_blended_u := g_up.basis.get_rotation_quaternion().slerp(q_new_g_u, weight)
		var parent_u := skel.get_bone_parent(i_up)
		var q_par_u := skel.get_bone_global_pose(parent_u).basis.get_rotation_quaternion() if parent_u >= 0 else Quaternion.IDENTITY
		skel.set_bone_pose_rotation(i_up, (q_par_u.inverse() * q_blended_u).normalized())

	# Re-read updated forearm origin, then aim Forearm{tag} from elbow -> solved hand!
	var p_el2 := skel.get_bone_global_pose(i_fo).origin
	var p_ha2 := skel.get_bone_global_pose(i_ha).origin
	var cur_f_dir := (p_ha2 - p_el2).normalized()
	var des_f_dir := (ha_tgt - p_el2).normalized()
	if cur_f_dir.length_squared() > 0.01 and des_f_dir.length_squared() > 0.01:
		var q_rot_f := _quat_from_to(cur_f_dir, des_f_dir)
		var g_fo := skel.get_bone_global_pose(i_fo)
		var q_new_g_f := (q_rot_f * g_fo.basis.get_rotation_quaternion()).normalized()
		var q_blended_f := g_fo.basis.get_rotation_quaternion().slerp(q_new_g_f, weight)
		var q_par_f := skel.get_bone_global_pose(i_up).basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(i_fo, (q_par_f.inverse() * q_blended_f).normalized())


func _quat_from_to(from_dir: Vector3, to_dir: Vector3) -> Quaternion:
	var f := from_dir.normalized()
	var t := to_dir.normalized()
	var d := clampf(f.dot(t), -1.0, 1.0)
	if d > 0.9999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var orth := Vector3.RIGHT if absf(f.x) < 0.8 else Vector3.UP
		var axis := f.cross(orth).normalized()
		return Quaternion(axis, PI)
	return Quaternion(f, t)
