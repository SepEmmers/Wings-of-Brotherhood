class_name Village3DFootIK
extends RefCounted

## RDR2-style runtime Grounded Foot / Terrain Adaptation IK for Full-3D Village characters.
## Raycasts downward under FootL and FootR when grounded; stays completely dormant (0.0 weight)
## on flat terrain so flat-ground animation clips remain pure, and smoothly sinks Hips + solves
## analytical 2-bone leg IK on slopes, stairs, hill paths, and stone curbs.

const RAY_UP_OFFSET := 0.52
const RAY_DOWN_OFFSET := 0.36
const FLAT_DEADZONE := 0.025
const MAX_PELVIS_SINK := 0.22
const MAX_FOOT_LIFT := 0.24
const ANKLE_SOLE_OFFSET := 0.105

var _pelvis_offset: float = 0.0
var _weight: float = 0.0
var _foot_l_dy: float = 0.0
var _foot_r_dy: float = 0.0


func apply(player: CharacterBody3D, skel: Skeleton3D, rage_bridge, delta: float, is_grounded: bool) -> void:
	if skel == null or rage_bridge == null or not is_instance_valid(player):
		return
	var space := player.get_world_3d().direct_space_state if player.get_world_3d() != null else null
	if space == null:
		return

	var i_hips := skel.find_bone("Hips")
	var i_ft_l := skel.find_bone("FootL")
	var i_ft_r := skel.find_bone("FootR")
	if i_hips < 0 or i_ft_l < 0 or i_ft_r < 0:
		return

	var want_w := 0.0
	var tgt_pelvis := 0.0
	var tgt_l := 0.0
	var tgt_r := 0.0

	if is_grounded:
		var base_y := player.global_position.y
		var skel_xf := skel.global_transform
		var fl_w := skel_xf * skel.get_bone_global_pose(i_ft_l).origin
		var fr_w := skel_xf * skel.get_bone_global_pose(i_ft_r).origin

		var hit_l := _raycast_ground(space, player.get_rid(), fl_w, base_y)
		var hit_r := _raycast_ground(space, player.get_rid(), fr_w, base_y)

		if bool(hit_l["hit"]) and bool(hit_r["hit"]):
			var dh_l := clampf(float(hit_l["y"]) - base_y, -MAX_PELVIS_SINK, MAX_FOOT_LIFT)
			var dh_r := clampf(float(hit_r["y"]) - base_y, -MAX_PELVIS_SINK, MAX_FOOT_LIFT)
			if absf(dh_l) > FLAT_DEADZONE or absf(dh_r) > FLAT_DEADZONE:
				want_w = 1.0
				tgt_pelvis = clampf(minf(dh_l, dh_r), -MAX_PELVIS_SINK, 0.02)
				tgt_l = clampf(dh_l - tgt_pelvis, 0.0, MAX_FOOT_LIFT)
				tgt_r = clampf(dh_r - tgt_pelvis, 0.0, MAX_FOOT_LIFT)

	var k := minf(1.0, delta * 14.0)
	_weight = lerpf(_weight, want_w, k)
	_pelvis_offset = lerpf(_pelvis_offset, tgt_pelvis, k)
	_foot_l_dy = lerpf(_foot_l_dy, tgt_l, k)
	_foot_r_dy = lerpf(_foot_r_dy, tgt_r, k)

	if _weight < 0.02:
		return

	if absf(_pelvis_offset) > 0.001:
		var hp := skel.get_bone_pose_position(i_hips)
		skel.set_bone_pose_position(i_hips, hp + Vector3(0.0, _pelvis_offset * _weight, 0.0))

	if _foot_l_dy > 0.008:
		_solve_leg_ik(skel, rage_bridge, "L", _foot_l_dy * _weight, _weight)
	if _foot_r_dy > 0.008:
		_solve_leg_ik(skel, rage_bridge, "R", _foot_r_dy * _weight, _weight)


func _raycast_ground(space: PhysicsDirectSpaceState3D, exclude_rid: RID, foot_world: Vector3, base_y: float) -> Dictionary:
	var from_p := Vector3(foot_world.x, base_y + RAY_UP_OFFSET, foot_world.z)
	var to_p := Vector3(foot_world.x, base_y - RAY_DOWN_OFFSET, foot_world.z)
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
	q.exclude = [exclude_rid]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return {"hit": false, "y": base_y}
	return {"hit": true, "y": (hit["position"] as Vector3).y, "normal": hit["normal"]}


func _solve_leg_ik(skel: Skeleton3D, rage_bridge, tag: String, lift_y: float, weight: float) -> void:
	var i_th := skel.find_bone("Thigh" + tag)
	var i_sh := skel.find_bone("Shin" + tag)
	var i_ft := skel.find_bone("Foot" + tag)
	if i_th < 0 or i_sh < 0 or i_ft < 0:
		return

	var p_hip := skel.get_bone_global_pose(i_th).origin
	var p_kn := skel.get_bone_global_pose(i_sh).origin
	var p_ft := skel.get_bone_global_pose(i_ft).origin

	var len_u := maxf(0.15, p_hip.distance_to(p_kn))
	var len_l := maxf(0.15, p_kn.distance_to(p_ft))
	var tgt := p_ft + Vector3(0.0, lift_y, 0.0)
	# Knee bends forward along +Z in glTF/Godot character space
	var pole := p_kn + Vector3(0.0, 0.05, 0.65)

	var solved: Dictionary = rage_bridge.solve_two_bone_ik_3d(p_hip, tgt, pole, len_u, len_l)
	var kn_tgt: Vector3 = solved["elbow"]
	var ft_tgt: Vector3 = solved["hand"]

	_aim_bone_local(skel, i_th, p_hip, p_kn, kn_tgt, weight)
	var p_kn2 := skel.get_bone_global_pose(i_sh).origin
	var p_ft2 := skel.get_bone_global_pose(i_ft).origin
	_aim_bone_local(skel, i_sh, p_kn2, p_ft2, ft_tgt, weight)


func _aim_bone_local(skel: Skeleton3D, bone_idx: int, p_start: Vector3, p_cur_end: Vector3, p_des_end: Vector3, weight: float) -> void:
	var cur_d := (p_cur_end - p_start).normalized()
	var des_d := (p_des_end - p_start).normalized()
	if cur_d.length_squared() < 0.01 or des_d.length_squared() < 0.01:
		return
	var q_rot := _quat_from_to(cur_d, des_d)
	var g_b := skel.get_bone_global_pose(bone_idx)
	var q_new := (q_rot * g_b.basis.get_rotation_quaternion()).normalized()
	var q_blend := g_b.basis.get_rotation_quaternion().slerp(q_new, weight)
	var par := skel.get_bone_parent(bone_idx)
	var q_par := skel.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
	skel.set_bone_pose_rotation(bone_idx, (q_par.inverse() * q_blend).normalized())


func _quat_from_to(from_dir: Vector3, to_dir: Vector3) -> Quaternion:
	var f := from_dir.normalized()
	var t := to_dir.normalized()
	var d := clampf(f.dot(t), -1.0, 1.0)
	if d > 0.9999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var orth := Vector3.RIGHT if absf(f.x) < 0.8 else Vector3.UP
		return Quaternion(f.cross(orth).normalized(), PI)
	return Quaternion(f, t)
