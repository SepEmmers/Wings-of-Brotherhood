class_name Village3DDragon
extends Node3D

## Articulated 3D Golden Dragon companion (canonical obsidian-black scale coat + royal-gold filigree).
## Supports [X] size-shifting across Stages 1-3 and [R] Golden Flame breath with crate/keg ignition.

signal stage_changed(stage: int)
signal dragon_flame_fired(impact_pos: Vector3, exploded_kegs: int)

enum MoveMode { GROUND, FLYING }

const STAGE_SCALES := {1: 0.45, 2: 0.92, 3: 1.68, 4: 2.55}
const STAGE_NAMES := {
	1: "Stage 1 — Hatchling",
	2: "Stage 2 — Fledgling",
	3: "Stage 3 — Young Drake",
	4: "Stage 4 — Awakened Golden Dragon",
}

var airlift_body: RigidBody3D = null
var _gust_cd: float = 0.0

var stage: int = 2
var move_mode: int = MoveMode.GROUND
var force_sky_orbit: bool = false
var player = null
var visual_root: Node3D
var _body: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _tail_1: Node3D
var _tail_2: Node3D
var _neck_head: Node3D

var _anim_player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _chest_bone_idx: int = -1
var _cur_anim: String = ""
var _bank_roll: float = 0.0
var _pitch_tilt: float = 0.0
var _vel: Vector3 = Vector3.ZERO
var _orbit_angle: float = 0.0
var _prev_yaw: float = 0.0
var _grounded_y: float = 0.0
var is_mounted: bool = false
var _mounted_sprint: bool = false
var _mounted_hover_blend: float = 0.0

var _flap_t: float = 0.0
var _cur_scale: float = 0.92
var _flame_particles: CPUParticles3D
var _flame_light: OmniLight3D
var _flame_timer: float = 0.0
var _flame_cooldown: float = 0.0

var props_ref: Array[RigidBody3D] = []
var npcs_ref: Array = []


func setup(asset_loader, owner_player) -> void:
	name = "GoldenDragon3D"
	player = owner_player
	visual_root = asset_loader.instantiate_glb("dragon_golden_3d")
	add_child(visual_root)

	_anim_player = _find_animation_player(visual_root)
	if _anim_player != null:
		for loop_clip in ["FlyHover", "FlyFast", "FlyGlide", "GroundIdle", "GroundWalk", "GroundRun"]:
			if _anim_player.has_animation(loop_clip):
				_anim_player.get_animation(loop_clip).loop_mode = Animation.LOOP_LINEAR
		if _anim_player.has_animation("FlameBreath"):
			_anim_player.get_animation("FlameBreath").loop_mode = Animation.LOOP_NONE
		_play_anim("GroundIdle", 0.0, 1.0)

	_skeleton = _find_skeleton(visual_root)
	if _skeleton != null:
		_chest_bone_idx = _skeleton.find_bone("Chest")

	_body = visual_root.find_child("Body", true, false) as Node3D
	_neck_head = visual_root.find_child("NeckHead", true, false) as Node3D
	_wing_l = visual_root.find_child("WingL", true, false) as Node3D
	_wing_r = visual_root.find_child("WingR", true, false) as Node3D
	_tail_1 = visual_root.find_child("Tail1", true, false) as Node3D
	_tail_2 = visual_root.find_child("Tail2", true, false) as Node3D

	# Start grounded on all four paws beside the protagonist!
	position = player.global_position + Vector3(-2.1, 0.0, 1.3)
	_grounded_y = position.y
	scale = Vector3.ONE * STAGE_SCALES[stage]

	_setup_flame_vfx()


func toggle_sky_mode() -> bool:
	force_sky_orbit = not force_sky_orbit
	if force_sky_orbit:
		move_mode = MoveMode.FLYING
		SoundManager.play_wing_beat()
	return force_sky_orbit


func _sample_ground_y(world_pos: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var ref_y: float = player.global_position.y if player != null else 0.0
	var from_pt := Vector3(world_pos.x, maxf(world_pos.y + 3.0, ref_y + 3.5), world_pos.z)
	var to_pt := Vector3(world_pos.x, -1.0, world_pos.z)
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt)
	if player != null and player is CollisionObject3D:
		q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var hy: float = (hit["position"] as Vector3).y
		# Climb hills & elevated squares smoothly while avoiding perching on tall roofs
		if hy < ref_y + 1.85:
			return maxf(0.0, hy)
	return maxf(0.0, ref_y)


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


func _play_anim(clip: String, blend: float = 0.22, speed: float = 1.0, force_restart: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(clip):
		return
	if force_restart or _cur_anim != clip:
		_cur_anim = clip
		_anim_player.play(clip, blend)
	_anim_player.speed_scale = speed


func _setup_flame_vfx() -> void:
	_flame_particles = CPUParticles3D.new()
	_flame_particles.emitting = false
	_flame_particles.amount = 46
	_flame_particles.lifetime = 0.55
	_flame_particles.direction = Vector3(0.0, 0.0, -1.0)
	_flame_particles.spread = 16.0
	_flame_particles.initial_velocity_min = 11.0
	_flame_particles.initial_velocity_max = 16.5
	_flame_particles.gravity = Vector3(0.0, 1.8, 0.0)
	_flame_particles.scale_amount_min = 0.22
	_flame_particles.scale_amount_max = 0.52

	var sm := SphereMesh.new()
	sm.radius = 0.24
	sm.height = 0.48
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.65, 0.16)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.46, 0.08)
	fmat.emission_energy_multiplier = 4.2
	fmat.roughness = 0.3
	sm.material = fmat
	_flame_particles.mesh = sm
	add_child(_flame_particles)

	_flame_light = OmniLight3D.new()
	_flame_light.light_color = Color(1.0, 0.58, 0.14)
	_flame_light.light_energy = 0.0
	_flame_light.omni_range = 11.0
	add_child(_flame_light)


func cycle_stage() -> int:
	var max_s := clampi(GameState.dragon_max_stage, 1, 4)
	stage = (stage % max_s) + 1
	GameState.dragon_stage = stage
	if stage == 1:
		SoundManager.play_hatch_chirp()
	else:
		SoundManager.play_dragon_cry()
	stage_changed.emit(stage)
	return stage


func set_stage(new_stage: int) -> void:
	stage = clampi(new_stage, 1, 4)
	GameState.dragon_stage = stage
	if stage > GameState.dragon_max_stage:
		GameState.dragon_max_stage = stage
	_cur_scale = float(STAGE_SCALES[stage])
	scale = Vector3.ONE * _cur_scale
	stage_changed.emit(stage)


func trigger_wing_gust(interior_mgr = null) -> bool:
	if stage < 2 or _gust_cd > 0.0:
		return false
	_gust_cd = 1.1
	SoundManager.play_wing_beat()
	var origin := global_position + Vector3(0.0, 0.9 * _cur_scale, 0.0)
	var radius := 6.5 + float(stage) * 2.2
	var force := 9.0 + float(stage) * 3.8
	for prop in props_ref:
		if not is_instance_valid(prop):
			continue
		var dvec := prop.global_position - origin
		var d := dvec.length()
		if d <= radius and d > 0.1:
			prop.apply_central_impulse((dvec.normalized() + Vector3(0.0, 0.35, 0.0)) * force * (1.0 - d / (radius * 1.25)))
	for npc in npcs_ref:
		if not is_instance_valid(npc):
			continue
		var dvec_n: Vector3 = npc.global_position - origin
		if dvec_n.length() <= radius and npc.has_method("notify_disturbance"):
			npc.notify_disturbance(origin, "gust", 0.9)
	if interior_mgr != null and interior_mgr.has_method("apply_blast_to_doors"):
		interior_mgr.apply_blast_to_doors(origin, radius, force * 1.2)
	return true


func toggle_airlift_grab() -> RigidBody3D:
	if airlift_body != null and is_instance_valid(airlift_body):
		var released := airlift_body
		airlift_body = null
		released.gravity_scale = 1.0
		return released
	if stage < 3:
		return null
	var grab_pt := global_position + Vector3(0.0, -0.35 * _cur_scale, 0.0)
	var best: RigidBody3D = null
	var best_d := 6.5
	for prop in props_ref:
		if not is_instance_valid(prop):
			continue
		var d := prop.global_position.distance_to(grab_pt)
		if d < best_d:
			best_d = d
			best = prop
	if best != null:
		airlift_body = best
		airlift_body.gravity_scale = 0.0
		SoundManager.play_wing_beat()
	return airlift_body


func get_stage_label() -> String:
	return STAGE_NAMES.get(stage, "Stage 2")


func fire_flame_breath() -> void:
	if _flame_cooldown > 0.0 or player == null:
		return
	_flame_cooldown = 0.65
	_flame_timer = 0.48

	var aim_pt: Vector3 = player.get_aim_point(15.0)
	var mouth_origin := global_position + (global_transform.basis.z * (0.90 * _cur_scale)) + Vector3(0.0, 1.24 * _cur_scale, 0.0)
	var dir: Vector3 = (aim_pt - mouth_origin).normalized()
	if dir.length_squared() < 0.01:
		dir = player.get_aim_direction()

	rotation.y = atan2(dir.x, dir.z)
	_play_anim("FlameBreath", 0.08, 1.15, true)
	_flame_particles.global_position = mouth_origin
	_flame_particles.direction = Vector3(0.0, 0.0, 1.0)
	_flame_particles.emitting = true
	_flame_light.global_position = mouth_origin + dir * 2.2
	_flame_light.light_energy = 5.5

	SoundManager.play_oven_crackle()

	# Ignitions & explosive powder kegs along flame cone
	var exploded := 0
	var blast_centers: Array[Vector3] = []
	for p in props_ref:
		if not is_instance_valid(p):
			continue
		var to_p := p.global_position + Vector3(0, 0.35, 0) - mouth_origin
		var dist := to_p.length()
		if dist > 11.5:
			continue
		if dir.dot(to_p.normalized()) > 0.72 or dist < 2.2:
			if bool(p.get_meta("explosive", false)):
				exploded += 1
				blast_centers.append(p.global_position)
				_detonate_keg(p)
			else:
				_ignite_prop(p)

	for bc in blast_centers:
		_apply_radial_blast(bc, 7.5, 420.0)

	# Alert NPCs near flame impact
	var impact: Vector3 = mouth_origin + dir * minf(6.5, mouth_origin.distance_to(aim_pt))
	for npc in npcs_ref:
		if is_instance_valid(npc) and npc.has_method("on_disturbance"):
			npc.call("on_disturbance", impact, "keg_blast" if exploded > 0 else "dragon_fire", 1.0 if exploded > 0 else 0.85, player.global_position)

	dragon_flame_fired.emit(impact, exploded)


func _ignite_prop(p: RigidBody3D) -> void:
	if bool(p.get_meta("burning", false)):
		return
	p.set_meta("burning", true)
	var fire := CPUParticles3D.new()
	fire.position = Vector3(0.0, 0.55, 0.0)
	fire.amount = 14
	fire.lifetime = 0.85
	fire.direction = Vector3(0.0, 1.0, 0.0)
	fire.spread = 24.0
	fire.initial_velocity_min = 1.1
	fire.initial_velocity_max = 2.2
	fire.gravity = Vector3(0.0, 1.2, 0.0)
	fire.scale_amount_min = 0.08
	fire.scale_amount_max = 0.18
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.52, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.06)
	mat.emission_energy_multiplier = 3.6
	bm.material = mat
	fire.mesh = bm
	p.add_child(fire)


func _detonate_keg(keg: RigidBody3D) -> void:
	var pos := keg.global_position
	var boom := CPUParticles3D.new()
	boom.one_shot = true
	boom.explosiveness = 0.95
	boom.amount = 36
	boom.lifetime = 0.75
	boom.direction = Vector3(0, 1, 0)
	boom.spread = 180.0
	boom.initial_velocity_min = 6.0
	boom.initial_velocity_max = 13.0
	boom.gravity = Vector3(0, -4.0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(1.0, 0.58, 0.14)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.48, 0.1)
	bmat.emission_energy_multiplier = 4.5
	sm.material = bmat
	boom.mesh = sm
	boom.position = pos + Vector3(0, 0.4, 0)
	get_parent().add_child(boom)
	boom.emitting = true
	SoundManager.play_hatch_rumble()
	keg.queue_free()
	player.add_camera_shake(0.14, 0.35)


func _apply_radial_blast(center: Vector3, radius: float, force: float) -> void:
	for p in props_ref:
		if not is_instance_valid(p):
			continue
		var d := center.distance_to(p.global_position)
		if d < radius and d > 0.05:
			var falloff := 1.0 - (d / radius)
			var dir := (p.global_position - center).normalized()
			p.apply_central_impulse((dir + Vector3(0, 0.65, 0)).normalized() * force * falloff)
			_ignite_prop(p)
	for npc in npcs_ref:
		if is_instance_valid(npc) and npc.has_method("on_rope_yanked"):
			var np_pos := (npc as Node3D).global_position
			var d := center.distance_to(np_pos)
			if d < radius:
				var dir := (np_pos - center).normalized()
				npc.call("on_rope_yanked", (dir + Vector3(0, 0.45, 0)).normalized() * 10.0)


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


func set_mounted(active: bool) -> void:
	is_mounted = active
	if active:
		force_sky_orbit = false
		if stage < 2:
			stage = 2
			stage_changed.emit(stage)
		_vel = Vector3.ZERO
	else:
		_mounted_sprint = false


func is_airborne() -> bool:
	return move_mode == MoveMode.FLYING


func get_horizontal_speed() -> float:
	return Vector2(_vel.x, _vel.z).length()


func get_saddle_global_transform() -> Transform3D:
	# Seat rider's PELVIS/HIPS (~0.88m above player node origin) snugly between the dragon's shoulders/wings!
	if _skeleton != null and _chest_bone_idx >= 0:
		var bone_g := _skeleton.global_transform * _skeleton.get_bone_global_pose(_chest_bone_idx)
		var seat_pos := bone_g.origin + Vector3(0.0, 0.16 * _cur_scale - 0.88, 0.0) - global_transform.basis.z * (0.14 * _cur_scale)
		var rider_basis := global_transform.basis.orthonormalized()
		return Transform3D(rider_basis, seat_pos)
	var fallback_pos := global_position + Vector3(0.0, 0.88 * _cur_scale - 0.88, 0.0) - global_transform.basis.z * (0.10 * _cur_scale)
	return Transform3D(global_transform.basis.orthonormalized(), fallback_pos)


func control_mounted(
	delta: float,
	move_input: Vector2,
	cam_yaw: float,
	_cam_pitch: float,
	sprint: bool,
	ascend: bool,
	descend: bool,
	takeoff_pressed: bool
) -> void:
	_mounted_sprint = sprint
	var cam_basis := Basis(Vector3.UP, cam_yaw)
	var fwd := -cam_basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.001:
		fwd = fwd.normalized()
	else:
		fwd = Vector3.FORWARD
	var right := cam_basis.x
	right.y = 0.0
	if right.length_squared() > 0.001:
		right = right.normalized()
	else:
		right = Vector3.RIGHT

	var wish_dir := right * move_input.x + fwd * (-move_input.y)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var stage_cadence := 1.02 if stage == 2 else 0.78
	var world_space := get_world_3d().direct_space_state

	if move_mode == MoveMode.GROUND:
		if takeoff_pressed or ascend:
			move_mode = MoveMode.FLYING
			_vel.y = 7.2
			SoundManager.play_wing_beat()
		else:
			var g_spd := (10.5 if sprint else 5.2) * (1.12 if stage >= 3 else 1.0)
			var target_v := wish_dir * g_spd
			_vel.x = lerpf(_vel.x, target_v.x, minf(1.0, delta * 7.5))
			_vel.z = lerpf(_vel.z, target_v.z, minf(1.0, delta * 7.5))
			_vel.y = 0.0

			# Forward obstacle probe so mounted dragon collides cleanly with walls/buildings!
			var step_xz := Vector3(_vel.x, 0.0, _vel.z) * delta
			if world_space != null and step_xz.length_squared() > 1e-6:
				var probe_from := global_position + Vector3(0.0, 0.85 * _cur_scale, 0.0)
				var probe_to := probe_from + step_xz.normalized() * (step_xz.length() + 0.95 * _cur_scale)
				var q := PhysicsRayQueryParameters3D.create(probe_from, probe_to)
				if player != null and player is CollisionObject3D:
					q.exclude = [player.get_rid()]
				var hit := world_space.intersect_ray(q)
				if not hit.is_empty():
					var n: Vector3 = hit["normal"]
					if absf(n.y) < 0.65:
						var slide := Vector3(_vel.x, 0.0, _vel.z).slide(Vector3(n.x, 0.0, n.z).normalized())
						_vel.x = slide.x * 0.5
						_vel.z = slide.z * 0.5
						step_xz = Vector3(_vel.x, 0.0, _vel.z) * delta

			global_position.x = clampf(global_position.x + step_xz.x, -148.0, 148.0)
			global_position.z = clampf(global_position.z + step_xz.z, -148.0, 148.0)
			_grounded_y = lerpf(_grounded_y, _sample_ground_y(global_position), minf(1.0, delta * 14.0))
			global_position.y = _grounded_y

			var h_spd := Vector2(_vel.x, _vel.z).length()
			if _flame_timer <= 0.0 and wish_dir.length_squared() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(wish_dir.x, wish_dir.z), minf(1.0, delta * 6.5))

			var yaw_rate := wrapf(rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.001)
			_prev_yaw = rotation.y
			_bank_roll = lerpf(_bank_roll, clampf(-yaw_rate * 0.06 * clampf(h_spd / 8.0, 0.0, 1.0), -0.18, 0.18), minf(1.0, delta * 7.0))
			_pitch_tilt = lerpf(_pitch_tilt, 0.0, minf(1.0, delta * 8.0))
			visual_root.rotation.z = _bank_roll
			visual_root.rotation.x = _pitch_tilt

			if _anim_player != null:
				if _flame_timer > 0.0:
					_play_anim("FlameBreath", 0.08, 1.15)
				elif h_spd > 6.8 and _anim_player.has_animation("GroundRun"):
					_play_anim("GroundRun", 0.18, clampf(h_spd / 8.5, 0.85, 1.35) * stage_cadence)
				elif h_spd > 0.45:
					_play_anim("GroundWalk", 0.20, clampf(h_spd / 3.2, 0.80, 1.45) * stage_cadence)
				else:
					_play_anim("GroundIdle", 0.26, 0.95)
			return

	# AIRBORNE MOUNTED FLIGHT
	var air_spd := (18.5 if sprint else 11.2) * (1.10 if stage >= 3 else 1.0)
	var target_vx := wish_dir.x * air_spd
	var target_vz := wish_dir.z * air_spd
	var target_vy := 0.0
	if ascend:
		target_vy = 7.8 if sprint else 5.6
	elif descend:
		target_vy = -7.2 if sprint else -5.2

	_vel.x = lerpf(_vel.x, target_vx, minf(1.0, delta * 4.5))
	_vel.z = lerpf(_vel.z, target_vz, minf(1.0, delta * 4.5))
	_vel.y = lerpf(_vel.y, target_vy, minf(1.0, delta * 5.2))

	var move_step := _vel * delta
	if world_space != null and move_step.length_squared() > 1e-6:
		var q_air := PhysicsRayQueryParameters3D.create(
			global_position + Vector3(0.0, 0.7 * _cur_scale, 0.0),
			global_position + Vector3(0.0, 0.7 * _cur_scale, 0.0) + move_step.normalized() * (move_step.length() + 1.2 * _cur_scale)
		)
		if player != null and player is CollisionObject3D:
			q_air.exclude = [player.get_rid()]
		var hit_air := world_space.intersect_ray(q_air)
		if not hit_air.is_empty():
			var na: Vector3 = hit_air["normal"]
			_vel = _vel.slide(na) * 0.65
			move_step = _vel * delta

	global_position.x = clampf(global_position.x + move_step.x, -148.0, 148.0)
	global_position.z = clampf(global_position.z + move_step.z, -148.0, 148.0)
	global_position.y = clampf(global_position.y + move_step.y, -0.2, 68.0)

	var floor_y := _sample_ground_y(global_position)
	if global_position.y <= floor_y + 0.05:
		global_position.y = floor_y
		if descend or _vel.y < -0.5:
			move_mode = MoveMode.GROUND
			_grounded_y = floor_y
			_vel.y = 0.0
	elif global_position.y - floor_y < 0.75 and descend and _vel.y < -1.0:
		move_mode = MoveMode.GROUND
		_grounded_y = floor_y
		global_position.y = floor_y
		_vel.y = 0.0

	var ah_spd := Vector2(_vel.x, _vel.z).length()
	if _flame_timer <= 0.0 and wish_dir.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(wish_dir.x, wish_dir.z), minf(1.0, delta * 5.0))

	var yaw_rate_a := wrapf(rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.001)
	_prev_yaw = rotation.y
	_bank_roll = lerpf(_bank_roll, clampf(-yaw_rate_a * 0.22, -0.52, 0.52), minf(1.0, delta * 5.5))
	_pitch_tilt = lerpf(_pitch_tilt, clampf(-_vel.y * 0.065, -0.28, 0.28), minf(1.0, delta * 5.5))
	visual_root.rotation.z = _bank_roll
	visual_root.rotation.x = _pitch_tilt

	if _anim_player != null:
		if _flame_timer > 0.0:
			_play_anim("FlameBreath", 0.08, 1.15)
		elif sprint and ah_spd > 8.5:
			_play_anim("FlyFast", 0.22, stage_cadence * clampf(ah_spd / 12.0, 0.95, 1.35))
		elif ah_spd > 4.2 and _vel.y <= 1.2 and _anim_player.has_animation("FlyGlide"):
			_play_anim("FlyGlide", 0.26, stage_cadence)
		else:
			_play_anim("FlyHover", 0.26, stage_cadence)


func _process(delta: float) -> void:
	if player == null:
		return

	_flame_cooldown = maxf(0.0, _flame_cooldown - delta)
	_gust_cd = maxf(0.0, _gust_cd - delta)
	if airlift_body != null and is_instance_valid(airlift_body):
		var target_hold := global_position + Vector3(0.0, -0.55 * _cur_scale, 0.0)
		airlift_body.global_position = airlift_body.global_position.lerp(target_hold, minf(1.0, delta * 14.0))
		airlift_body.linear_velocity = Vector3.ZERO
	if _flame_timer > 0.0:
		_flame_timer -= delta
		if _flame_timer <= 0.0:
			_flame_particles.emitting = false
			_flame_light.light_energy = 0.0
	else:
		_flame_light.light_energy = lerpf(_flame_light.light_energy, 0.0, minf(1.0, delta * 12.0))

	# Smooth size-shift spring
	var target_s := float(STAGE_SCALES[stage])
	_cur_scale = lerpf(_cur_scale, target_s, minf(1.0, delta * 6.5))
	scale = Vector3.ONE * _cur_scale

	if is_mounted:
		# Movement & animation are driven directly by Village3DPlayer via control_mounted()!
		return

	_flap_t += delta * (4.6 if stage == 1 else (3.6 if stage == 2 else 2.8))
	var p_pos: Vector3 = player.global_position
	var p_fwd: Vector3 = player.visual_root.global_transform.basis.z
	p_fwd.y = 0.0
	if p_fwd.length_squared() > 0.001:
		p_fwd = p_fwd.normalized()
	else:
		p_fwd = Vector3.BACK
	var p_left: Vector3 = player.visual_root.global_transform.basis.x
	p_left.y = 0.0
	if p_left.length_squared() > 0.001:
		p_left = p_left.normalized()
	else:
		p_left = Vector3.RIGHT

	var follow_radius := 1.65 if stage == 1 else (2.35 if stage == 2 else 3.35)
	var to_player_xz := Vector3(p_pos.x - global_position.x, 0.0, p_pos.z - global_position.z)
	var dist_player := to_player_xz.length()
	var p_speed := Vector2(player.velocity.x, player.velocity.z).length()

	# Natural companion state transitions: walk on ground beside player, take flight when sprinting far or crossing obstacles!
	var over_canal := (global_position.x > 12.1 and global_position.x < 19.9 and absf(global_position.z) > 2.4)
	if move_mode == MoveMode.GROUND:
		if force_sky_orbit or dist_player > 7.8 or over_canal or absf(p_pos.y - global_position.y) > 1.5:
			move_mode = MoveMode.FLYING
	else:
		if not force_sky_orbit and dist_player < follow_radius + 1.1 and p_speed < 3.6 and not over_canal and global_position.y < 2.2:
			move_mode = MoveMode.GROUND

	var stage_cadence := 1.38 if stage == 1 else (1.02 if stage == 2 else 0.78)

	if move_mode == MoveMode.GROUND:
		# Desired companion perch spot slightly to the left & slightly behind player's flank (never blocking camera!)
		var flank_spot := p_pos + p_left * follow_radius - p_fwd * (0.65 * _cur_scale)
		var to_spot := Vector3(flank_spot.x - global_position.x, 0.0, flank_spot.z - global_position.z)
		var spot_dist := to_spot.length()

		var desired_vel := Vector3.ZERO
		if spot_dist > 0.65 and _flame_timer <= 0.0:
			var trot_spd := clampf(spot_dist * 1.95, 1.8, 6.2)
			desired_vel = to_spot.normalized() * trot_spd

		_vel = _vel.lerp(desired_vel, minf(1.0, delta * 6.5))
		global_position.x += _vel.x * delta
		global_position.z += _vel.z * delta
		_grounded_y = lerpf(_grounded_y, _sample_ground_y(global_position), minf(1.0, delta * 12.0))
		global_position.y = _grounded_y

		var h_spd := Vector2(_vel.x, _vel.z).length()
		if _flame_timer <= 0.0:
			var face_dir := Vector3(_vel.x, 0.0, _vel.z).normalized() if h_spd > 0.35 else (to_player_xz.normalized() if dist_player > 2.8 else p_fwd)
			if face_dir.length_squared() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(face_dir.x, face_dir.z), minf(1.0, delta * 6.0))

		# Keep torso upright & grounded (zero weird aerial tilt on the cobbles!)
		_bank_roll = lerpf(_bank_roll, 0.0, minf(1.0, delta * 8.0))
		_pitch_tilt = lerpf(_pitch_tilt, 0.0, minf(1.0, delta * 8.0))
		visual_root.rotation.z = _bank_roll
		visual_root.rotation.x = _pitch_tilt

		if _anim_player != null:
			if _flame_timer > 0.0:
				_play_anim("FlameBreath", 0.08, 1.10)
			elif h_spd > 0.38:
				_play_anim("GroundWalk", 0.22, clampf(h_spd / 2.8, 0.72, 1.55) * stage_cadence)
			else:
				_play_anim("GroundIdle", 0.30, 0.95)
			return
	else:
		# Graceful swooping aerial flight / circling overhead when called to sky or catching up!
		var target_fly := Vector3.ZERO
		if force_sky_orbit:
			_orbit_angle += delta * (0.68 if stage < 3 else 0.50)
			var orb_r := 4.4 if stage < 3 else 6.2
			var orb_h := 3.6 if stage < 3 else 4.8
			target_fly = p_pos + Vector3(cos(_orbit_angle) * orb_r, orb_h + sin(_orbit_angle * 2.0) * 0.45, sin(_orbit_angle) * orb_r)
		else:
			# Smooth swoop arc toward player's flank, descending cleanly as we approach to land!
			var flank_spot := p_pos + p_left * follow_radius - p_fwd * (0.75 * _cur_scale)
			var cruise_h := clampf((dist_player - follow_radius) * 0.48, 0.0, 3.2) + (0.25 if dist_player > follow_radius + 1.0 else 0.0)
			target_fly = Vector3(flank_spot.x, maxf(_sample_ground_y(flank_spot), p_pos.y) + cruise_h, flank_spot.z)

		var to_fly := target_fly - global_position
		var fly_dist := to_fly.length()
		var fly_spd := clampf(fly_dist * 1.9, 2.2, 9.8)
		var desired_vel := to_fly.normalized() * fly_spd if fly_dist > 0.15 else Vector3.ZERO
		_vel = _vel.lerp(desired_vel, minf(1.0, delta * 3.8))
		global_position += _vel * delta
		global_position.y = maxf(global_position.y, _sample_ground_y(global_position))

		var h_spd := Vector2(_vel.x, _vel.z).length()
		if _flame_timer <= 0.0 and h_spd > 0.25:
			rotation.y = lerp_angle(rotation.y, atan2(_vel.x, _vel.z), minf(1.0, delta * 5.2))

		var yaw_rate := wrapf(rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.001)
		_prev_yaw = rotation.y
		_bank_roll = lerpf(_bank_roll, clampf(-yaw_rate * 0.20, -0.48, 0.48), minf(1.0, delta * 5.0))
		_pitch_tilt = lerpf(_pitch_tilt, clampf(-_vel.y * 0.08, -0.26, 0.26), minf(1.0, delta * 5.0))
		visual_root.rotation.z = _bank_roll
		visual_root.rotation.x = _pitch_tilt

		if _anim_player != null:
			if _flame_timer > 0.0:
				_play_anim("FlameBreath", 0.08, 1.10)
			elif h_spd > 3.2:
				_play_anim("FlyFast", 0.24, stage_cadence * clampf(h_spd / 5.0, 0.90, 1.35))
			else:
				_play_anim("FlyHover", 0.26, stage_cadence)
			return

	# Legacy fallback if non-rigged model is loaded
	var flap := sin(_flap_t) * 0.52
	if _wing_l: _wing_l.rotation.z = -flap - 0.12
	if _wing_r: _wing_r.rotation.z = flap + 0.12
	if _tail_1: _tail_1.rotation.y = sin(_flap_t * 0.6) * 0.22
	if _tail_2: _tail_2.rotation.y = sin(_flap_t * 0.6 - 0.8) * 0.30
	if _neck_head: _neck_head.rotation.x = sin(_flap_t * 0.75) * 0.08
