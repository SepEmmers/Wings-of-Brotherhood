class_name Village3DPlayer
extends CharacterBody3D

## GTA / RDR2-style over-the-shoulder 3rd-person protagonist controller for the 3D Village PoC.
## Supports camera-relative WASD + sprint + jump + dodge-roll, [E] grab/throw RigidBody3D props,
## [F] 3D rope yank, and [G]/[H] Greet/Antagonize social actions.

signal disturbance_created(world_pos: Vector3, kind: String, severity: float)
signal prop_grab_changed(prop_name: String)

const WALK_SPEED := 4.8
const SPRINT_SPEED := 9.5
const JUMP_VEL := 6.2
const GRAVITY := 18.0

var loader
var visual_root: Node3D
var camera_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D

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

var _p_torso: Node3D = null
var _p_head: Node3D = null
var _p_cloak: Node3D = null
var _p_arm_l: Node3D = null
var _p_arm_r: Node3D = null
var _p_leg_l: Node3D = null
var _p_leg_r: Node3D = null

var _anim_player: AnimationPlayer = null
var _cur_anim: String = ""
var _action_anim_timer: float = 0.0
var _action_anim_name: String = ""
var _was_on_floor: bool = true
var _land_squash: float = 0.0
var _turn_bank: float = 0.0
var _prev_yaw: float = 0.0

var input_enabled: bool = true
var world_builder_ref = null
var world_props_ref: Array[RigidBody3D] = []
var npcs_ref: Array = []


func setup(asset_loader, spawn_pos: Vector3) -> void:
	loader = asset_loader
	name = "PlayerBoy3D"
	position = spawn_pos
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.68
	col.shape = cap
	col.position = Vector3(0.0, 0.84, 0.0)
	add_child(col)

	visual_root = loader.instantiate_glb("char_boy_3d")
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
	spring_arm.position = Vector3(0.52, 0.0, 0.0)  # Subtle RDR2/GTA right-shoulder offset
	spring_arm.add_excluded_object(get_rid())
	camera_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.08
	camera.far = 1400.0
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

	_apply_camera_rig()


func _cache_rig_parts() -> void:
	_anim_player = _find_animation_player(visual_root)
	if _anim_player != null:
		for loop_clip in ["Idle", "Walk", "Run", "Jump", "CarryIdle", "CarryWalk", "Flee"]:
			if _anim_player.has_animation(loop_clip):
				_anim_player.get_animation(loop_clip).loop_mode = Animation.LOOP_LINEAR
		for oneshot_clip in ["Roll", "Greet", "Shove"]:
			if _anim_player.has_animation(oneshot_clip):
				_anim_player.get_animation(oneshot_clip).loop_mode = Animation.LOOP_NONE
		_play_anim("Idle", 0.0, 1.0)
	_p_torso = visual_root.find_child("Torso", true, false) as Node3D
	_p_head = visual_root.find_child("Head", true, false) as Node3D
	_p_cloak = visual_root.find_child("Cloak", true, false) as Node3D
	_p_arm_l = visual_root.find_child("ArmL", true, false) as Node3D
	_p_arm_r = visual_root.find_child("ArmR", true, false) as Node3D
	_p_leg_l = visual_root.find_child("LegL", true, false) as Node3D
	_p_leg_r = visual_root.find_child("LegR", true, false) as Node3D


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


func handle_input_event(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_cam_yaw -= mm.relative.x * 0.0032
		_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.0028, -1.10, 0.55)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist = clampf(_cam_dist - 0.35, 2.2, 7.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist = clampf(_cam_dist + 0.35, 2.2, 7.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			if is_instance_valid(carried_prop):
				_throw_carried_prop()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_E:
				_toggle_grab_or_throw()
			elif ke.physical_keycode == KEY_F:
				cast_rope_yank()
			elif ke.physical_keycode == KEY_C:
				_trigger_dodge_roll()
			elif ke.physical_keycode == KEY_G:
				_social_ping(true)
			elif ke.physical_keycode == KEY_H:
				_social_ping(false)


func _physics_process(delta: float) -> void:
	if _rope_timer > 0.0:
		_rope_timer -= delta
		_update_rope_visual()
		if _rope_timer <= 0.0:
			_rope_mesh_inst.visible = false

	# Keyboard camera orbit fallback (Q/Z or Left/Right arrow keys when not using WASD)
	if input_enabled:
		if Input.is_physical_key_pressed(KEY_Q):
			_cam_yaw += 1.9 * delta
		if Input.is_physical_key_pressed(KEY_Z):
			_cam_yaw -= 1.9 * delta

	_apply_camera_rig(delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif input_enabled and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = JUMP_VEL

	var move_input := Vector2.ZERO
	if input_enabled:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			move_input.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			move_input.y += 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			move_input.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			move_input.x += 1.0

	var cam_basis := Basis(Vector3.UP, _cam_yaw)
	var forward := -cam_basis.z
	var right := cam_basis.x
	var wish_dir := (right * move_input.x + forward * (-move_input.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var is_sprinting := input_enabled and Input.is_physical_key_pressed(KEY_SHIFT)
	if _roll_timer > 0.0:
		_roll_timer -= delta
		velocity.x = _roll_dir.x * 10.2
		velocity.z = _roll_dir.z * 10.2
	else:
		var spd := SPRINT_SPEED if is_sprinting else WALK_SPEED
		if wish_dir != Vector3.ZERO:
			velocity.x = lerpf(velocity.x, wish_dir.x * spd, minf(1.0, delta * 12.0))
			velocity.z = lerpf(velocity.z, wish_dir.z * spd, minf(1.0, delta * 12.0))
			var target_yaw := atan2(wish_dir.x, wish_dir.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(1.0, delta * 12.0))
		else:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 14.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 14.0))

	move_and_slide()
	if global_position.y < -15.0 and world_builder_ref != null and world_builder_ref.has_method("get_player_spawn"):
		global_position = world_builder_ref.get_player_spawn()
		velocity = Vector3.ZERO
	_update_carried_prop(delta)
	_animate_body(delta, is_sprinting)


func _apply_camera_rig(delta: float = 0.016) -> void:
	if camera_pivot == null or spring_arm == null or camera == null:
		return
	camera_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, _cam_dist, minf(1.0, delta * 14.0))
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

	# Crisp landing squash-and-stretch spring
	if on_floor and not _was_on_floor:
		_land_squash = 1.0
	_was_on_floor = on_floor
	_land_squash = maxf(0.0, _land_squash - delta * 6.5)
	var sq := sin(_land_squash * PI) * 0.09
	visual_root.scale = Vector3(1.0 + sq * 0.65, 1.0 - sq, 1.0 + sq * 0.65)

	# Smooth turning lean/bank into corners while running
	var yaw_delta := wrapf(visual_root.rotation.y - _prev_yaw, -PI, PI)
	_prev_yaw = visual_root.rotation.y
	var target_bank := clampf(yaw_delta * 2.2 * clampf(h_speed / SPRINT_SPEED, 0.0, 1.0), -0.14, 0.14)
	_turn_bank = lerpf(_turn_bank, target_bank, minf(1.0, delta * 10.0))
	visual_root.rotation.z = _turn_bank

	if _action_anim_timer > 0.0:
		_action_anim_timer = maxf(0.0, _action_anim_timer - delta)

	if _anim_player != null:
		if _roll_timer > 0.0:
			_play_anim("Roll", 0.06, 1.20)
		elif _action_anim_timer > 0.0 and _anim_player.has_animation(_action_anim_name):
			_play_anim(_action_anim_name, 0.08, 1.05)
		elif not on_floor:
			_play_anim("Jump", 0.12, 1.0)
		elif carry_pose:
			if h_speed > 0.35:
				_play_anim("CarryWalk", 0.16, clampf(h_speed / 3.8, 0.75, 1.35))
			else:
				_play_anim("CarryIdle", 0.18, 1.0)
		elif h_speed > 0.35:
			if is_sprinting and h_speed > 5.4:
				_play_anim("Run", 0.14, clampf(h_speed / 6.8, 0.85, 1.32))
			else:
				_play_anim("Walk", 0.16, clampf(h_speed / 3.9, 0.72, 1.42))
		else:
			_play_anim("Idle", 0.22, 1.0)
		return

	# Legacy fallback if a non-rigged model is ever loaded
	if h_speed > 0.35:
		_anim_t += delta * (11.5 if is_sprinting else 7.8)
		var swing := sin(_anim_t) * (0.68 if is_sprinting else 0.48)
		if _p_leg_l: _p_leg_l.rotation.x = swing
		if _p_leg_r: _p_leg_r.rotation.x = -swing
		if _p_arm_l: _p_arm_l.rotation.x = 1.15 if carry_pose else -swing * 0.85
		if _p_arm_r: _p_arm_r.rotation.x = 1.15 if carry_pose else swing * 0.85
		if _p_torso:
			_p_torso.position.y = 0.86 + absf(sin(_anim_t)) * 0.045
			_p_torso.rotation.x = -0.14 if is_sprinting else -0.05
	else:
		_anim_t += delta * 2.2
		if _p_leg_l: _p_leg_l.rotation.x = lerpf(_p_leg_l.rotation.x, 0.0, delta * 10.0)
		if _p_leg_r: _p_leg_r.rotation.x = lerpf(_p_leg_r.rotation.x, 0.0, delta * 10.0)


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
