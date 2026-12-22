class_name Village3DPlayer
extends CharacterBody3D

## GTA 6 / RDR2-inspired 3rd-person protagonist controller for the Full-3D Medieval Flemish Village PoC.
## Integrates:
##   - Native C++20 `RageEngine3D` procedural pose layering (pelvis bounce, lean/bank, slope, saddle sway, stumble)
##   - Fixed ledge-line Climbing / Shimmying / Mantling with analytical 3D 2-bone hand IK clasp
##   - Canal Swimming with native RAGE buoyancy & quay climb-out
##   - Golden Dragon Mounting & Riding (grounded walk/gallop + full 3D aerial flight)
##   - Moving machinery (`AnimatableBody3D` windmill sails / watermill wheel) impact reactions

signal disturbance_created(world_pos: Vector3, kind: String, severity: float)
signal prop_grab_changed(prop_name: String)
signal move_state_changed(state_name: String)

enum MoveState { GROUND, CLIMB_HANG, MANTLE, SWIM, MOUNTING, RIDING }

const MOVE_STATE_NAMES := {
	MoveState.GROUND: "GROUND",
	MoveState.CLIMB_HANG: "CLIMB_HANG",
	MoveState.MANTLE: "MANTLE",
	MoveState.SWIM: "SWIM",
	MoveState.MOUNTING: "MOUNTING",
	MoveState.RIDING: "RIDING",
}

const WALK_SPEED := 1.85
const SPRINT_SPEED := 4.0
const CROUCH_WALK_SPEED := 1.45
const CROUCH_RUN_SPEED := 2.95
# Natural stance-foot speeds (m/s) measured from baked char_boy_3d.glb clips at speed_scale = 1.0
const ANIM_WALK_NATURAL_SPEED := 1.39
const ANIM_RUN_NATURAL_SPEED := 1.74
const ANIM_CROUCH_WALK_NATURAL_SPEED := 1.36
const ANIM_CROUCH_RUN_NATURAL_SPEED := 1.79
const ANIM_CARRY_WALK_NATURAL_SPEED := 1.15
const SWIM_SPEED := 3.4
const SWIM_SPRINT_SPEED := 5.0
const JUMP_VEL := 6.2
const GRAVITY := 18.0
const WATERLINE_Y := -0.46
const SWIM_IDLE_OFFSET := -1.48
const SWIM_FWD_OFFSET := -1.16

var loader
var visual_root: Node3D
var camera_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D

const FootIKScript := preload("res://scripts/village3d/Village3DFootIK.gd")
const RigWrapperScript := preload("res://scripts/3d/character_rig_wrapper.gd")

var rig_wrapper = null
var rage_bridge = null
var sandbox_physics_ref = null
var _foot_ik = FootIKScript.new()
var dragon_ref = null

var move_state: int = MoveState.GROUND
var _anim_t: float = 0.0
var _roll_timer: float = 0.0
var _roll_dir: Vector3 = Vector3.ZERO
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.26
var _cam_dist: float = 3.9
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0

var carried_prop: RigidBody3D = null
var _rope_mesh_inst: MeshInstance3D = null
var _rope_timer: float = 0.0
var _rope_target: Node3D = null
var _rope_hit_pos: Vector3 = Vector3.ZERO
var _splash_particles: CPUParticles3D = null

var _p_torso: Node3D = null
var _p_head: Node3D = null
var _p_cloak: Node3D = null
var _p_arm_l: Node3D = null
var _p_arm_r: Node3D = null
var _p_leg_l: Node3D = null
var _p_leg_r: Node3D = null

var _anim_player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _cur_anim: String = ""
var _action_anim_timer: float = 0.0
var _action_anim_name: String = ""
var _was_on_floor: bool = true
var _land_squash: float = 0.0
var _turn_bank: float = 0.0
var _prev_yaw: float = 0.0
var _last_pose_snap: PackedFloat32Array = PackedFloat32Array()

# Active ledge climb / mantle state
var _active_ledge: Dictionary = {}
var _mantle_start_pos: Vector3 = Vector3.ZERO
var _mantle_end_pos: Vector3 = Vector3.ZERO
var _mantle_t: float = 0.0
var _mantle_duration: float = 0.56
var _mantle_body: RigidBody3D = null
var _mantle_body_was_frozen: bool = false
var _ledge_cooldown: float = 0.0
var _climb_ik_state: Dictionary = {"active": false}

# Crouch & Swim smoothing state
var is_crouching: bool = false
var _swim_move_blend: float = 0.0

# Dragon mounting transition state
var _mount_t: float = 0.0
var _mount_start_pos: Vector3 = Vector3.ZERO
var _mount_duration: float = 0.52

# Body collision shape ref (disabled while riding so capsule never pushes dragon!)
var _body_col: CollisionShape3D = null
var _space_was_down: bool = false
var _impact_cooldown: float = 0.0
var _is_sprinting_cached: bool = false

# Automated audit override hooks
var manual_control_override: bool = false
var override_move_input: Vector2 = Vector2.ZERO
var override_sprint: bool = false
var override_ascend: bool = false
var override_descend: bool = false

var input_enabled: bool = true
var world_props_ref: Array[RigidBody3D] = []
var npcs_ref: Array = []
var water_check_cb: Callable = Callable()


func setup(asset_loader, spawn_pos: Vector3) -> void:
	loader = asset_loader
	name = "PlayerBoy3D"
	position = spawn_pos

	_body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.68
	_body_col.shape = cap
	_body_col.position = Vector3(0.0, 0.84, 0.0)
	add_child(_body_col)

	rig_wrapper = RigWrapperScript.new()
	visual_root = rig_wrapper.load_character(loader, "boy_protagonist", "char_boy_3d")
	add_child(visual_root)
	_cache_rig_parts()

	# Over-the-shoulder SpringArm3D camera rig
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0.0, 1.56, 0.0)
	add_child(camera_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = _cam_dist
	spring_arm.margin = 0.25
	spring_arm.position = Vector3(0.52, 0.0, 0.0)
	spring_arm.add_excluded_object(get_rid())
	camera_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.08
	camera.far = 680.0
	camera.current = true
	spring_arm.add_child(camera)

	# 3D Rope line visual
	_rope_mesh_inst = MeshInstance3D.new()
	_rope_mesh_inst.mesh = CylinderMesh.new()
	_rope_mesh_inst.visible = false
	_rope_mesh_inst.top_level = true
	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color(0.76, 0.62, 0.36)
	rope_mat.roughness = 0.9
	rope_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rope_mesh_inst.material_override = rope_mat
	add_child(_rope_mesh_inst)

	# Subtle canal swim ripple/splash particles
	_splash_particles = CPUParticles3D.new()
	_splash_particles.emitting = false
	_splash_particles.amount = 18
	_splash_particles.lifetime = 0.45
	_splash_particles.direction = Vector3(0.0, 1.0, 0.0)
	_splash_particles.spread = 58.0
	_splash_particles.initial_velocity_min = 0.9
	_splash_particles.initial_velocity_max = 1.9
	_splash_particles.gravity = Vector3(0.0, -5.0, 0.0)
	_splash_particles.scale_amount_min = 0.05
	_splash_particles.scale_amount_max = 0.11
	var sp_m := SphereMesh.new()
	sp_m.radius = 0.08
	sp_m.height = 0.16
	var sp_mat := StandardMaterial3D.new()
	sp_mat.albedo_color = Color(0.84, 0.91, 0.90, 0.72)
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.roughness = 0.25
	sp_m.material = sp_mat
	_splash_particles.mesh = sp_m
	_splash_particles.position = Vector3(0.0, 0.85, 0.0)
	add_child(_splash_particles)

	_apply_camera_rig()


func _cache_rig_parts() -> void:
	_anim_player = _find_animation_player(visual_root)
	_skeleton = _find_skeleton(visual_root)
	if _anim_player != null:
		_anim_player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for loop_clip in [
			"Idle", "Walk", "Run", "Jump", "JumpFall",
			"CrouchIdle", "CrouchWalk", "CrouchRun",
			"CarryIdle", "CarryWalk", "Flee",
			"ClimbHang", "ClimbShimmy", "SwimIdle", "SwimForward",
			"RideIdle", "RideRun", "RideAir",
		]:
			if _anim_player.has_animation(loop_clip):
				_anim_player.get_animation(loop_clip).loop_mode = Animation.LOOP_LINEAR
		for oneshot_clip in ["Roll", "Greet", "Shove", "MantleUp", "MountDragon", "JumpStart"]:
			if _anim_player.has_animation(oneshot_clip):
				_anim_player.get_animation(oneshot_clip).loop_mode = Animation.LOOP_NONE
		_play_anim("Idle", 0.0, 1.0)
	_p_torso = visual_root.find_child("Torso", true, false) as Node3D
	_p_head = visual_root.find_child("Head", true, false) as Node3D
	_p_cloak = visual_root.find_child("Cloak", true, false) as Node3D
	_p_arm_l = visual_root.find_child("ArmL", true, false) as Node3D
	_p_arm_r = visual_root.find_child("ArmR", true, false) as Node3D
	_p_leg_l = visual_root.find_child("LegL", true, false) as Node3D
	_p_leg_r = visual_root.find_child("LegR", true, false)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for c in root.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


func _find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	if root is Skeleton3D:
		return root as Skeleton3D
	for c in root.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_anim_player() -> AnimationPlayer:
	return _anim_player


func get_move_state_name() -> String:
	return str(MOVE_STATE_NAMES.get(move_state, "GROUND"))


func _set_move_state(new_state: int) -> void:
	if move_state == new_state:
		return
	move_state = new_state
	if move_state != MoveState.GROUND:
		is_crouching = false
	if move_state != MoveState.SWIM:
		_swim_move_blend = 0.0
	if _splash_particles != null:
		_splash_particles.emitting = (move_state == MoveState.SWIM)
	_update_body_collider()
	move_state_changed.emit(get_move_state_name())


func _update_body_collider() -> void:
	if _body_col == null:
		return
	_body_col.disabled = (move_state == MoveState.RIDING or move_state == MoveState.MOUNTING or move_state == MoveState.CLIMB_HANG or move_state == MoveState.MANTLE)
	var cap := _body_col.shape as CapsuleShape3D
	if cap == null:
		return
	if move_state == MoveState.SWIM:
		# Compact swim capsule keeps head safely below low bridge undersides!
		cap.radius = 0.32
		cap.height = 0.72
		_body_col.position = Vector3(0.0, 1.18, 0.0)
	elif move_state == MoveState.GROUND and is_crouching:
		cap.radius = 0.34
		cap.height = 1.08
		_body_col.position = Vector3(0.0, 0.54, 0.0)
	else:
		cap.radius = 0.34
		cap.height = 1.68
		_body_col.position = Vector3(0.0, 0.84, 0.0)


func _can_stand_up() -> bool:
	if get_world_3d() == null:
		return true
	var space := get_world_3d().direct_space_state
	var offsets := [Vector3.ZERO, Vector3(0.18, 0.0, 0.0), Vector3(-0.18, 0.0, 0.0), Vector3(0.0, 0.0, 0.18), Vector3(0.0, 0.0, -0.18)]
	for off in offsets:
		var q := PhysicsRayQueryParameters3D.create(global_position + off + Vector3(0.0, 0.92, 0.0), global_position + off + Vector3(0.0, 1.72, 0.0))
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return false
	return true


func set_crouching(enabled: bool) -> bool:
	if move_state != MoveState.GROUND:
		return is_crouching
	if enabled:
		is_crouching = true
		_update_body_collider()
		return true
	if _can_stand_up():
		is_crouching = false
		_update_body_collider()
		return true
	return false


func _play_anim(clip: String, blend: float = 0.16, speed: float = 1.0, force_restart: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(clip):
		return
	if force_restart or _cur_anim != clip:
		_cur_anim = clip
		_anim_player.play(clip, blend)
	_anim_player.speed_scale = speed


func trigger_action_anim(clip: String, duration: float, speed: float = 1.0) -> void:
	_action_anim_name = clip
	_action_anim_timer = duration
	_play_anim(clip, 0.08, speed, true)


func add_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_timer = maxf(_shake_timer, duration)


func set_camera_angles(yaw: float, pitch: float = -0.24) -> void:
	_cam_yaw = yaw
	_cam_pitch = clampf(pitch, -1.22, 0.72)
	if camera_pivot != null:
		camera_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)


func is_in_canal_water(pos: Vector3) -> bool:
	if water_check_cb.is_valid():
		return bool(water_check_cb.call(pos))
	return pos.x > 12.38 and pos.x < 19.62 and pos.y < (WATERLINE_Y + 0.05)


func handle_input_event(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion:
		var captured := (Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED)
		var rmb_drag := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if captured or rmb_drag or DisplayServer.get_name() == "headless":
			var mm := event as InputEventMouseMotion
			_cam_yaw -= mm.relative.x * 0.0032
			_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.0028, -1.22, 0.72)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist = clampf(_cam_dist - 0.35, 2.2, 8.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist = clampf(_cam_dist + 0.35, 2.2, 8.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			if is_instance_valid(carried_prop):
				_throw_carried_prop()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_B:
				toggle_mount_dragon()
			elif ke.physical_keycode == KEY_E:
				if move_state == MoveState.RIDING:
					if dragon_ref != null and (dragon_ref.airlift_body != null or dragon_ref.global_position.y > 2.2 or dragon_ref.toggle_airlift_grab() != null):
						if dragon_ref.airlift_body != null and dragon_ref.global_position.y > 2.2:
							dragon_ref.toggle_airlift_grab()
					else:
						dismount_dragon()
				elif _is_closer_to_dragon_than_prop():
					toggle_mount_dragon()
				else:
					_toggle_grab_or_throw()
			elif ke.physical_keycode == KEY_F:
				if sandbox_physics_ref == null and move_state == MoveState.GROUND:
					cast_rope_yank()
			elif ke.physical_keycode == KEY_C:
				if move_state == MoveState.CLIMB_HANG:
					_drop_from_ledge()
				elif move_state == MoveState.GROUND:
					_trigger_dodge_roll()
			elif ke.physical_keycode == KEY_CTRL:
				if move_state == MoveState.GROUND:
					set_crouching(not is_crouching)
			elif ke.physical_keycode == KEY_G:
				_social_ping(true)
			elif ke.physical_keycode == KEY_H:
				_social_ping(false)


func _is_closer_to_dragon_than_prop() -> bool:
	if dragon_ref == null or not is_instance_valid(dragon_ref) or is_instance_valid(carried_prop):
		return false
	var d_dragon := global_position.distance_to(dragon_ref.global_position)
	if d_dragon > 4.2:
		return false
	for p in world_props_ref:
		if is_instance_valid(p) and global_position.distance_to(p.global_position) < minf(2.6, d_dragon):
			return false
	return true


func toggle_mount_dragon() -> bool:
	if move_state == MoveState.RIDING or move_state == MoveState.MOUNTING:
		dismount_dragon()
		return false
	return try_mount_dragon()


func try_mount_dragon() -> bool:
	if dragon_ref == null or not is_instance_valid(dragon_ref):
		return false
	if move_state != MoveState.GROUND and move_state != MoveState.SWIM:
		return false
	if global_position.distance_to(dragon_ref.global_position) > 5.5:
		return false
	if is_instance_valid(carried_prop):
		carried_prop.freeze = false
		carried_prop.collision_layer = 1
		carried_prop.collision_mask = 1
		carried_prop = null
		prop_grab_changed.emit("")
	dragon_ref.set_mounted(true)
	_mount_start_pos = global_position
	_mount_t = 0.0
	_set_move_state(MoveState.MOUNTING)
	_play_anim("MountDragon", 0.08, 1.0, true)
	SoundManager.play_dodge()
	return true


func dismount_dragon() -> void:
	if move_state != MoveState.RIDING and move_state != MoveState.MOUNTING:
		return
	var d_pos: Vector3 = dragon_ref.global_position if (dragon_ref != null and is_instance_valid(dragon_ref)) else global_position
	var side_dir: Vector3 = -dragon_ref.global_transform.basis.x if (dragon_ref != null and is_instance_valid(dragon_ref)) else Vector3.LEFT
	side_dir.y = 0.0
	if side_dir.length_squared() < 0.01:
		side_dir = Vector3.LEFT
	else:
		side_dir = side_dir.normalized()
	if dragon_ref != null and is_instance_valid(dragon_ref):
		dragon_ref.set_mounted(false)
	global_position = d_pos + side_dir * 1.45 + Vector3(0.0, 0.25, 0.0)
	velocity = Vector3.ZERO
	_climb_ik_state = {"active": false}
	if is_in_canal_water(global_position):
		_set_move_state(MoveState.SWIM)
		_play_anim("SwimIdle", 0.14, 1.0)
	else:
		_set_move_state(MoveState.GROUND)
		_play_anim("Idle", 0.14, 1.0)


func try_grab_ledge(search_mode: int = 0) -> bool:
	if _ledge_cooldown > 0.0:
		return false
	var fwd := visual_root.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.BACK
	else:
		fwd = fwd.normalized()
	var min_h := -0.25 if search_mode == 2 else 0.30
	var max_h := 2.65 if search_mode == 2 else 2.55
	var max_d := 2.20 if search_mode == 2 else 1.45

	var res_fixed: Dictionary = {"found": false}
	if rage_bridge != null:
		res_fixed = rage_bridge.find_best_ledge(global_position, fwd, search_mode, min_h, max_h, max_d)
	var res_dyn: Dictionary = _probe_dynamic_ledge(fwd, min_h, max_h, max_d)

	var res: Dictionary = {"found": false}
	var fixed_ok := bool(res_fixed.get("found", false))
	var dyn_ok := bool(res_dyn.get("found", false))
	if fixed_ok and dyn_ok:
		var df := Vector2(global_position.x - (res_fixed["grab"] as Vector3).x, global_position.z - (res_fixed["grab"] as Vector3).z).length()
		var dd := Vector2(global_position.x - (res_dyn["grab"] as Vector3).x, global_position.z - (res_dyn["grab"] as Vector3).z).length()
		res = res_dyn if dd < df else res_fixed
	elif fixed_ok:
		res = res_fixed
	elif dyn_ok:
		res = res_dyn
	else:
		return false

	_active_ledge = res
	var grab: Vector3 = res["grab"]
	var nrm: Vector3 = res["normal"]
	var dh := grab.y - global_position.y
	# Face straight INTO the ledge wall (-normal)
	visual_root.rotation.y = atan2(-nrm.x, -nrm.z)
	velocity = Vector3.ZERO

	# Low ledges/crates (<= 1.32m) or water quay climb-outs mantle right up smoothly!
	if dh <= 1.32 or search_mode == 2 or bool(res.get("is_dynamic", false)):
		_begin_mantle()
	else:
		global_position = grab + nrm * 0.36 - Vector3(0.0, 1.62, 0.0)
		force_update_transform()
		_set_move_state(MoveState.CLIMB_HANG)
		_play_anim("ClimbHang", 0.10, 1.0)
	return true


func _probe_dynamic_ledge(fwd: Vector3, min_h: float, max_h: float, max_d: float) -> Dictionary:
	if get_world_3d() == null:
		return {"found": false}
	var space := get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
	if is_instance_valid(carried_prop):
		excl.append(carried_prop.get_rid())

	var ray_dirs := [fwd, fwd.rotated(Vector3.UP, deg_to_rad(18.0)), fwd.rotated(Vector3.UP, deg_to_rad(-18.0))]
	var heights := [0.42, 0.78, 1.18, 1.65]
	var probe_len := minf(1.25, max_d)
	var best: Dictionary = {"found": false}
	var best_d := 1e9

	for dir in ray_dirs:
		var dir_v: Vector3 = dir
		for h in heights:
			var origin := global_position + Vector3(0.0, h, 0.0)
			var end := origin + dir_v * probe_len
			var q := PhysicsRayQueryParameters3D.create(origin, end)
			q.exclude = excl
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var collider = hit.get("collider")
			if collider == null or collider is AnimatableBody3D:
				continue
			if str(collider.name) == "WorldBounds":
				continue
			var h_nrm: Vector3 = hit["normal"]
			if absf(h_nrm.y) > 0.45:
				continue
			var horiz_nrm := Vector3(h_nrm.x, 0.0, h_nrm.z)
			if horiz_nrm.length_squared() < 0.01:
				continue
			horiz_nrm = horiz_nrm.normalized()
			var h_pos: Vector3 = hit["position"]

			# Probe downward just behind the front lip to locate the exact top walkable surface
			var top_origin := Vector3(h_pos.x, global_position.y + max_h + 0.35, h_pos.z) - horiz_nrm * 0.26
			var top_end := Vector3(top_origin.x, global_position.y + min_h - 0.15, top_origin.z)
			var q_top := PhysicsRayQueryParameters3D.create(top_origin, top_end)
			q_top.exclude = excl
			var top_hit := space.intersect_ray(q_top)
			if top_hit.is_empty():
				continue
			var t_nrm: Vector3 = top_hit["normal"]
			if t_nrm.y < 0.72:
				continue
			var top_y: float = (top_hit["position"] as Vector3).y
			var dh := top_y - global_position.y
			if dh < min_h or dh > max_h:
				continue

			var grab := Vector3(h_pos.x, top_y, h_pos.z)
			var stand := Vector3(top_origin.x, top_y + 0.04, top_origin.z)

			# Ensure clear standing headroom above the target top surface
			var q_head := PhysicsRayQueryParameters3D.create(stand + Vector3(0.0, 0.15, 0.0), stand + Vector3(0.0, 1.62, 0.0))
			q_head.exclude = excl
			if not space.intersect_ray(q_head).is_empty():
				continue

			var dist := Vector2(global_position.x - grab.x, global_position.z - grab.z).length()
			if dist < best_d and dist <= max_d:
				best_d = dist
				var tang := Vector3(-horiz_nrm.z, 0.0, horiz_nrm.x).normalized()
				best = {
					"found": true,
					"id": -1,
					"is_dynamic": true,
					"body": collider,
					"t": 0.5,
					"grab": grab,
					"normal": horiz_nrm,
					"tangent": tang,
					"hand_l": grab - tang * 0.20,
					"hand_r": grab + tang * 0.20,
					"stand": stand,
					"kind": 3,
				}
	return best


func _begin_mantle() -> void:
	if not bool(_active_ledge.get("found", false)):
		return
	_mantle_start_pos = global_position
	_mantle_end_pos = _active_ledge["stand"]
	var dh := maxf(0.0, _mantle_end_pos.y - _mantle_start_pos.y)
	_mantle_duration = 0.42 if dh <= 1.05 else 0.58
	_mantle_t = 0.0
	_mantle_body = null
	var body = _active_ledge.get("body")
	if body is RigidBody3D and is_instance_valid(body):
		_mantle_body = body as RigidBody3D
		_mantle_body_was_frozen = _mantle_body.freeze
		_mantle_body.freeze = true
	_set_move_state(MoveState.MANTLE)
	_play_anim("MantleUp", 0.08, 1.15 if dh <= 1.05 else 1.0, true)


func _drop_from_ledge() -> void:
	_active_ledge = {}
	_climb_ik_state = {"active": false}
	_ledge_cooldown = 0.45
	velocity = Vector3(0.0, -1.0, 0.0)
	_set_move_state(MoveState.GROUND)


func _physics_process(delta: float) -> void:
	_ledge_cooldown = maxf(0.0, _ledge_cooldown - delta)
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)

	if _rope_timer > 0.0:
		_rope_timer -= delta
		_update_rope_visual()
		if _rope_timer <= 0.0:
			_rope_mesh_inst.visible = false

	# Keyboard camera orbit fallback
	if input_enabled and not manual_control_override:
		if Input.is_physical_key_pressed(KEY_Q):
			_cam_yaw += 1.9 * delta
		if Input.is_physical_key_pressed(KEY_Z):
			_cam_yaw -= 1.9 * delta

	var move_input := override_move_input if manual_control_override else Vector2.ZERO
	var is_sprinting := override_sprint if manual_control_override else false
	var space_down := override_ascend if manual_control_override else false
	var descend_down := override_descend if manual_control_override else false
	if input_enabled and not manual_control_override:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			move_input.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			move_input.y += 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			move_input.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			move_input.x += 1.0
		is_sprinting = Input.is_physical_key_pressed(KEY_SHIFT)
		space_down = Input.is_physical_key_pressed(KEY_SPACE)
		descend_down = Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL)
	var space_pressed := space_down and not _space_was_down
	_space_was_down = space_down
	_is_sprinting_cached = is_sprinting

	match move_state:
		MoveState.MOUNTING:
			_step_mounting(delta)
		MoveState.RIDING:
			_step_riding(delta, move_input, is_sprinting, space_down, descend_down, space_pressed)
		MoveState.CLIMB_HANG:
			_step_climb_hang(delta, move_input, space_pressed)
		MoveState.MANTLE:
			_step_mantle(delta)
		MoveState.SWIM:
			_step_swim(delta, move_input, is_sprinting, space_pressed)
		_:
			_step_ground(delta, move_input, is_sprinting, space_pressed)

	_apply_camera_rig(delta)

	# Step native C++20 3D RAGE Euphoria physics springs (zero yaw_rate when grounded so character never leans with camera!)
	var yaw_rate := 0.0 if move_state == MoveState.GROUND else (wrapf(visual_root.rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.001))
	_prev_yaw = visual_root.rotation.y
	if rage_bridge != null:
		var g_nrm := get_floor_normal() if is_on_floor() else Vector3.UP
		var sub := clampf((WATERLINE_Y - global_position.y) / 1.2, 0.0, 1.2) if move_state == MoveState.SWIM else 0.0
		_last_pose_snap = rage_bridge.step_euphoria_3d(
			delta, global_position, velocity, visual_root.rotation.y, yaw_rate,
			(is_on_floor() if move_state == MoveState.GROUND else (dragon_ref != null and not dragon_ref.is_airborne() if move_state == MoveState.RIDING else false)),
			g_nrm, sub, move_state
		)

	_update_carried_prop(delta)
	_animate_body(delta, is_sprinting)


func _step_ground(delta: float, move_input: Vector2, is_sprinting: bool, space_pressed: bool) -> void:
	_climb_ik_state = {"active": false}

	# Check canal / estuary water entry
	var in_water := false
	if water_check_cb.is_valid():
		in_water = bool(water_check_cb.call(global_position + Vector3(0.0, 0.55, 0.0)))
	else:
		in_water = (global_position.x > 12.42 and global_position.x < 19.58 and global_position.y < (WATERLINE_Y - 0.52))
	if in_water:
		velocity.y = maxf(velocity.y * 0.35, -1.5)
		_set_move_state(MoveState.SWIM)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		if space_pressed and try_grab_ledge(0):
			return
	elif space_pressed:
		if try_grab_ledge(0):
			return
		velocity.y = JUMP_VEL

	var cam_basis := Basis(Vector3.UP, _cam_yaw)
	var forward := -cam_basis.z
	var right := cam_basis.x
	var wish_dir := (right * move_input.x + forward * (-move_input.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	if _roll_timer > 0.0:
		_roll_timer -= delta
		velocity.x = _roll_dir.x * 10.2
		velocity.z = _roll_dir.z * 10.2
	else:
		var spd := (CROUCH_RUN_SPEED if is_sprinting else CROUCH_WALK_SPEED) if is_crouching else (SPRINT_SPEED if is_sprinting else WALK_SPEED)
		if wish_dir != Vector3.ZERO:
			velocity.x = lerpf(velocity.x, wish_dir.x * spd, minf(1.0, delta * 12.0))
			velocity.z = lerpf(velocity.z, wish_dir.z * spd, minf(1.0, delta * 12.0))
			var target_yaw := atan2(wish_dir.x, wish_dir.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(1.0, delta * 12.0))
		else:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 14.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 14.0))

	move_and_slide()

	# Detect moving AnimatableBody3D machinery collisions (rotating windmill blades / watermill wheel!)
	if _impact_cooldown <= 0.0:
		for i in range(get_slide_collision_count()):
			var c := get_slide_collision(i)
			var col_node := c.get_collider()
			if col_node is AnimatableBody3D:
				var kn := c.get_normal()
				var push := (kn + Vector3(0.0, 0.35, 0.0)).normalized() * 6.8
				velocity += push
				if rage_bridge != null:
					rage_bridge.apply_player_impact(push, 0.95)
				add_camera_shake(0.11, 0.24)
				_impact_cooldown = 0.45
				break


func _step_climb_hang(delta: float, move_input: Vector2, space_pressed: bool) -> void:
	if not bool(_active_ledge.get("found", false)):
		_drop_from_ledge()
		return
	if space_pressed or move_input.y < -0.45:
		_begin_mantle()
		return
	if move_input.y > 0.55:
		_drop_from_ledge()
		return

	# Shimmy cleanly along fixed ledge segment [A, B]
	var tang: Vector3 = _active_ledge["tangent"]
	var cam_right := Basis(Vector3.UP, _cam_yaw).x
	var sign_dir := 1.0 if tang.dot(cam_right) >= 0.0 else -1.0
	var lat := move_input.x * sign_dir
	if absf(lat) > 0.12 and rage_bridge != null:
		var new_t := clampf(float(_active_ledge["t"]) + lat * delta * 0.18, 0.04, 0.96)
		var updated: Dictionary = rage_bridge.evaluate_ledge_at(int(_active_ledge["id"]), new_t)
		if bool(updated.get("found", false)):
			_active_ledge = updated

	var grab: Vector3 = _active_ledge["grab"]
	var nrm: Vector3 = _active_ledge["normal"]
	visual_root.rotation.y = atan2(-nrm.x, -nrm.z)
	global_position = grab + nrm * 0.36 - Vector3(0.0, 1.62, 0.0)
	force_update_transform()
	velocity = Vector3.ZERO
	_climb_ik_state = {
		"active": true,
		"weight": 1.0,
		"hand_l": _active_ledge["hand_l"],
		"hand_r": _active_ledge["hand_r"],
		"normal": nrm,
	}
	if absf(lat) > 0.12:
		_play_anim("ClimbShimmy", 0.10, 1.1)
	else:
		_play_anim("ClimbHang", 0.12, 1.0)


func _step_mantle(delta: float) -> void:
	_mantle_t = minf(1.0, _mantle_t + delta / _mantle_duration)
	var e := _mantle_t * _mantle_t * (3.0 - 2.0 * _mantle_t)
	var arc_y := sin(_mantle_t * PI) * 0.22
	global_position = _mantle_start_pos.lerp(_mantle_end_pos, e) + Vector3(0.0, arc_y, 0.0)
	velocity = Vector3.ZERO

	# Keep hands clasped to fixed ledge line during first half of mantle pull-up, then release cleanly!
	var ik_w := clampf(1.0 - maxf(0.0, (_mantle_t - 0.35) / 0.30), 0.0, 1.0)
	if bool(_active_ledge.get("found", false)) and ik_w > 0.02:
		_climb_ik_state = {
			"active": true,
			"weight": ik_w,
			"hand_l": _active_ledge["hand_l"],
			"hand_r": _active_ledge["hand_r"],
			"normal": _active_ledge["normal"],
		}
	else:
		_climb_ik_state = {"active": false}

	if _mantle_t >= 1.0:
		global_position = _mantle_end_pos
		if _mantle_body != null and is_instance_valid(_mantle_body):
			_mantle_body.freeze = _mantle_body_was_frozen
		_mantle_body = null
		_active_ledge = {}
		_climb_ik_state = {"active": false}
		_ledge_cooldown = 0.28
		_set_move_state(MoveState.GROUND)
		_play_anim("Idle", 0.14, 1.0)


func _step_swim(delta: float, move_input: Vector2, is_sprinting: bool, space_pressed: bool) -> void:
	_climb_ik_state = {"active": false}

	# Climb straight out onto either canal quay coping kerb!
	if space_pressed:
		if try_grab_ledge(2):
			return

	# Check if exited canal onto land/stairs
	if global_position.x <= 12.15 or global_position.x >= 19.85:
		_set_move_state(MoveState.GROUND)
		return

	var cam_basis := Basis(Vector3.UP, _cam_yaw)
	var forward := -cam_basis.z
	var right := cam_basis.x
	var wish_dir := (right * move_input.x + forward * (-move_input.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var spd := SWIM_SPRINT_SPEED if is_sprinting else SWIM_SPEED
	if wish_dir != Vector3.ZERO:
		velocity.x = lerpf(velocity.x, wish_dir.x * spd, minf(1.0, delta * 6.5))
		velocity.z = lerpf(velocity.z, wish_dir.z * spd, minf(1.0, delta * 6.5))
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(wish_dir.x, wish_dir.z), minf(1.0, delta * 7.5))
	else:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 5.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 5.0))

	# Buoyancy: upright SwimIdle holds head/neck high above -0.46m; SwimForward skims surface cleanly!
	var actual_h_speed := Vector2(velocity.x, velocity.z).length()
	var swim_tgt_blend := 1.0 if actual_h_speed > 0.55 else 0.0
	_swim_move_blend = lerpf(_swim_move_blend, swim_tgt_blend, minf(1.0, delta * 6.0))
	var target_y := WATERLINE_Y + lerpf(SWIM_IDLE_OFFSET, SWIM_FWD_OFFSET, _swim_move_blend)
	var sub_err := target_y - global_position.y
	velocity.y = lerpf(velocity.y, clampf(sub_err * 9.5, -3.5, 4.5), minf(1.0, delta * 11.0))

	move_and_slide()
	if _splash_particles != null:
		_splash_particles.position = Vector3(0.0, WATERLINE_Y - global_position.y + 0.04, 0.0)


func _step_mounting(delta: float) -> void:
	_climb_ik_state = {"active": false}
	if dragon_ref == null or not is_instance_valid(dragon_ref):
		_set_move_state(MoveState.GROUND)
		return
	_mount_t = minf(1.0, _mount_t + delta / _mount_duration)
	var saddle_xf: Transform3D = dragon_ref.get_saddle_global_transform()
	var e := _mount_t * _mount_t * (3.0 - 2.0 * _mount_t)
	var arc := Vector3(0.0, sin(_mount_t * PI) * 0.45, 0.0)
	global_position = _mount_start_pos.lerp(saddle_xf.origin, e) + arc
	visual_root.rotation.y = lerp_angle(visual_root.rotation.y, dragon_ref.rotation.y, minf(1.0, delta * 12.0))
	if _mount_t >= 1.0:
		_set_move_state(MoveState.RIDING)


func _step_riding(delta: float, move_input: Vector2, is_sprinting: bool, ascend: bool, descend: bool, takeoff_pressed: bool) -> void:
	_climb_ik_state = {"active": false}
	if dragon_ref == null or not is_instance_valid(dragon_ref):
		_set_move_state(MoveState.GROUND)
		return
	dragon_ref.control_mounted(delta, move_input, _cam_yaw, _cam_pitch, is_sprinting, ascend, descend, takeoff_pressed)
	var saddle_xf: Transform3D = dragon_ref.get_saddle_global_transform()
	global_position = saddle_xf.origin
	visual_root.rotation.y = dragon_ref.rotation.y
	velocity = dragon_ref._vel


func _process(delta: float) -> void:
	if _anim_player != null:
		_anim_player.advance(delta)
	if rage_bridge != null and _skeleton != null:
		rage_bridge.apply_pose_layer(_skeleton, _last_pose_snap, _climb_ik_state)
		if _foot_ik != null:
			_foot_ik.apply(self, _skeleton, rage_bridge, delta, move_state == MoveState.GROUND and is_on_floor())


func _apply_camera_rig(delta: float = 0.016) -> void:
	if camera_pivot == null or spring_arm == null or camera == null:
		return
	var target_dist := _cam_dist
	var target_pivot_y := 1.56
	if move_state == MoveState.RIDING and dragon_ref != null:
		target_dist = 6.8 if dragon_ref.is_airborne() else 4.9
		target_pivot_y = 1.85
	elif move_state == MoveState.SWIM:
		target_pivot_y = 1.44
	elif move_state == MoveState.GROUND and is_crouching:
		target_pivot_y = 1.14
	camera_pivot.position.y = lerpf(camera_pivot.position.y, target_pivot_y, minf(1.0, delta * 8.0))
	camera_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_dist, minf(1.0, delta * 10.0))
	if _shake_timer > 0.0:
		_shake_timer -= delta
		camera.h_offset = randf_range(-_shake_strength, _shake_strength)
		camera.v_offset = randf_range(-_shake_strength, _shake_strength)
		if _shake_timer <= 0.0:
			_shake_strength = 0.0
			camera.h_offset = 0.0
			camera.v_offset = 0.0


func _animate_body(delta: float, is_sprinting: bool) -> void:
	var h_speed := Vector2(velocity.x, velocity.z).length()
	var carry_pose := is_instance_valid(carried_prop)
	var on_floor := is_on_floor()

	if move_state == MoveState.GROUND:
		if on_floor and not _was_on_floor:
			_land_squash = 1.0
		_was_on_floor = on_floor
		_land_squash = maxf(0.0, _land_squash - delta * 6.5)
		var sq := sin(_land_squash * PI) * 0.09
		visual_root.scale = Vector3(1.0 + sq * 0.65, 1.0 - sq, 1.0 + sq * 0.65)
		_turn_bank = 0.0
		visual_root.rotation.z = 0.0
	else:
		visual_root.scale = visual_root.scale.lerp(Vector3.ONE, minf(1.0, delta * 12.0))
		visual_root.rotation.z = lerpf(visual_root.rotation.z, 0.0, minf(1.0, delta * 10.0))

	if _action_anim_timer > 0.0:
		_action_anim_timer = maxf(0.0, _action_anim_timer - delta)

	if _anim_player != null:
		if move_state == MoveState.MOUNTING:
			_play_anim("MountDragon", 0.08, 1.05)
		elif move_state == MoveState.RIDING:
			if dragon_ref != null and dragon_ref.is_airborne():
				_play_anim("RideAir", 0.20, 1.0)
			elif dragon_ref != null and dragon_ref.get_horizontal_speed() > 6.5:
				_play_anim("RideRun", 0.16, 1.08)
			else:
				_play_anim("RideIdle", 0.20, 1.0)
		elif move_state == MoveState.CLIMB_HANG or move_state == MoveState.MANTLE:
			return  # Driven explicitly by _step_climb_hang / _step_mantle
		elif move_state == MoveState.SWIM:
			if h_speed > 0.55:
				_play_anim("SwimForward", 0.20, clampf(h_speed / 3.2, 0.80, 1.35))
			else:
				_play_anim("SwimIdle", 0.24, 1.0)
		elif _roll_timer > 0.0:
			_play_anim("Roll", 0.06, 1.20)
		elif _action_anim_timer > 0.0 and _anim_player.has_animation(_action_anim_name):
			_play_anim(_action_anim_name, 0.08, 1.05)
		elif not on_floor:
			if velocity.y > 0.85 and _anim_player.has_animation("JumpStart"):
				_play_anim("JumpStart", 0.08, 1.05)
			elif _anim_player.has_animation("JumpFall"):
				_play_anim("JumpFall", 0.14, 1.0)
			else:
				_play_anim("Jump", 0.12, 1.0)
		elif carry_pose:
			if h_speed > 0.35:
				_play_anim("CarryWalk", 0.16, clampf(h_speed / ANIM_CARRY_WALK_NATURAL_SPEED, 0.45, 2.40))
			else:
				_play_anim("CarryIdle", 0.18, 1.0)
		elif is_crouching:
			if h_speed > 0.25:
				if is_sprinting and h_speed > CROUCH_WALK_SPEED * 1.15:
					_play_anim("CrouchRun", 0.14, clampf(h_speed / ANIM_CROUCH_RUN_NATURAL_SPEED, 0.60, 2.40))
				else:
					_play_anim("CrouchWalk", 0.16, clampf(h_speed / ANIM_CROUCH_WALK_NATURAL_SPEED, 0.45, 2.00))
			else:
				_play_anim("CrouchIdle", 0.20, 1.0)
		elif h_speed > 0.35:
			if is_sprinting and h_speed > WALK_SPEED * 1.15:
				_play_anim("Run", 0.14, clampf(h_speed / ANIM_RUN_NATURAL_SPEED, 0.65, 2.60))
			else:
				_play_anim("Walk", 0.16, clampf(h_speed / ANIM_WALK_NATURAL_SPEED, 0.45, 2.00))
		else:
			_play_anim("Idle", 0.22, 1.0)


func _trigger_dodge_roll() -> void:
	if _roll_timer > 0.0 or not is_on_floor():
		return
	var fwd := visual_root.global_transform.basis.z
	fwd.y = 0.0
	_roll_dir = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	_roll_timer = 0.42
	_play_anim("Roll", 0.05, 1.20, true)
	SoundManager.play_dodge()


func _toggle_grab_or_throw() -> void:
	if is_instance_valid(carried_prop):
		_throw_carried_prop()
		return
	var best: RigidBody3D = null
	var best_d := 2.8
	for p in world_props_ref:
		if not is_instance_valid(p):
			continue
		var d := global_position.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	if best != null:
		carried_prop = best
		carried_prop.freeze = true
		carried_prop.collision_layer = 0
		carried_prop.collision_mask = 0
		SoundManager.play_crate_pickup()
		prop_grab_changed.emit(str(carried_prop.get_meta("prop_kind", "crate")))


func _update_carried_prop(delta: float) -> void:
	if not is_instance_valid(carried_prop):
		return
	var fwd := visual_root.global_transform.basis.z
	var hold_pos := global_position + Vector3(0.0, 1.15, 0.0) + fwd * 0.85
	carried_prop.global_position = carried_prop.global_position.lerp(hold_pos, minf(1.0, delta * 18.0))
	carried_prop.rotation.y = visual_root.rotation.y


func _throw_carried_prop() -> void:
	if not is_instance_valid(carried_prop):
		return
	var prop := carried_prop
	carried_prop = null
	prop.freeze = false
	prop.collision_layer = 1
	prop.collision_mask = 1
	var aim_dir := get_aim_direction()
	prop.linear_velocity = velocity * 0.4 + (aim_dir * 12.5 + Vector3(0.0, 3.8, 0.0))
	prop.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	SoundManager.play_slash()
	trigger_action_anim("Shove", 0.42, 1.35)
	prop_grab_changed.emit("")
	disturbance_created.emit(prop.global_position, "crate_throw", 0.65)


func get_aim_direction() -> Vector3:
	if camera != null:
		var dir := -camera.global_transform.basis.z
		return dir.normalized()
	return (visual_root.global_transform.basis.z).normalized()


func get_aim_point(max_dist: float = 16.0) -> Vector3:
	if camera == null:
		return global_position + Vector3(0, 1.2, -5.0)
	var origin := camera.global_position + (-camera.global_transform.basis.z) * 1.8
	var end := origin + (-camera.global_transform.basis.z) * max_dist
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, end)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return hit["position"] as Vector3
	return end


func cast_rope_yank() -> bool:
	var best_node: Node3D = null
	var best_score := 11.0
	var aim_dir := get_aim_direction()
	var origin := global_position + Vector3(0.0, 1.25, 0.0)

	for p in world_props_ref:
		if not is_instance_valid(p) or p == carried_prop:
			continue
		var to_p := p.global_position - origin
		var d := to_p.length()
		if d > 10.5 or d < 0.8:
			continue
		var align := aim_dir.dot(to_p.normalized())
		if align > 0.68 and d * (1.5 - align) < best_score:
			best_score = d * (1.5 - align)
			best_node = p

	for npc in npcs_ref:
		if not is_instance_valid(npc):
			continue
		var to_n := (npc as Node3D).global_position + Vector3(0, 1.0, 0) - origin
		var d := to_n.length()
		if d > 10.5 or d < 0.8:
			continue
		var align := aim_dir.dot(to_n.normalized())
		if align > 0.68 and d * (1.5 - align) < best_score:
			best_score = d * (1.5 - align)
			best_node = npc as Node3D

	if best_node == null:
		return false

	_rope_target = best_node
	_rope_timer = 0.28
	_rope_hit_pos = best_node.global_position + Vector3(0, 0.6, 0)
	var pull_dir := (origin - _rope_hit_pos).normalized()
	if best_node is RigidBody3D:
		(best_node as RigidBody3D).apply_central_impulse(pull_dir * 135.0 + Vector3(0, 55.0, 0))
		disturbance_created.emit(best_node.global_position, "rope_yank", 0.5)
	elif best_node.has_method("on_rope_yanked"):
		best_node.call("on_rope_yanked", pull_dir * 8.5 + Vector3(0, 3.2, 0))
		disturbance_created.emit(best_node.global_position, "rope_yank", 0.9)
	SoundManager.play_rope()
	trigger_action_anim("Shove", 0.38, 1.45)
	_update_rope_visual()
	return true


func _update_rope_visual() -> void:
	if _rope_mesh_inst == null or not is_instance_valid(_rope_target):
		return
	var p0 := global_position + Vector3(0.0, 1.15, 0.0)
	var p1 := _rope_target.global_position + Vector3(0.0, 0.75, 0.0)
	var delta := p1 - p0
	var dist := delta.length()
	if dist < 0.05:
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.022
	cyl.bottom_radius = 0.022
	cyl.height = dist
	_rope_mesh_inst.mesh = cyl
	_rope_mesh_inst.global_position = (p0 + p1) * 0.5
	var up_dir := delta.normalized()
	var ref_x := Vector3.RIGHT if absf(up_dir.y) > 0.9 else Vector3.UP
	var z_ax := up_dir.cross(ref_x).normalized()
	var x_ax := z_ax.cross(up_dir).normalized()
	_rope_mesh_inst.global_basis = Basis(x_ax, up_dir, z_ax)
	_rope_mesh_inst.visible = true


func _social_ping(is_greet: bool) -> void:
	trigger_action_anim("Greet" if is_greet else "Shove", 0.78 if is_greet else 0.56, 1.10)
	var nearest: Node = null
	var best_d := 4.8
	for npc in npcs_ref:
		if not is_instance_valid(npc):
			continue
		var d := global_position.distance_to((npc as Node3D).global_position)
		if d < best_d:
			best_d = d
			nearest = npc
	if nearest != null and nearest.has_method("on_player_social"):
		nearest.call("on_player_social", is_greet, global_position)
		if not is_greet:
			disturbance_created.emit(global_position, "antagonize", 0.7)
