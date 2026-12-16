class_name Village3DDragon
extends Node3D

## Articulated 3D Golden Dragon companion (canonical obsidian-black scale coat + royal-gold filigree).
## Supports [X] size-shifting across Stages 1-3 and [R] Golden Flame breath with crate/keg ignition.

signal stage_changed(stage: int)
signal dragon_flame_fired(impact_pos: Vector3, exploded_kegs: int)

const STAGE_SCALES := {1: 0.45, 2: 0.92, 3: 1.75}
const STAGE_NAMES := {1: "Stage 1 — Hatchling", 2: "Stage 2 — Fledgling", 3: "Stage 3 — Young Drake"}

var stage: int = 2
var player = null
var visual_root: Node3D
var _body: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _tail_1: Node3D
var _tail_2: Node3D
var _neck_head: Node3D

var _anim_player: AnimationPlayer = null
var _cur_anim: String = ""
var _bank_roll: float = 0.0
var _pitch_tilt: float = 0.0
var _prev_pos: Vector3 = Vector3.ZERO
var _prev_yaw: float = 0.0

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
		for loop_clip in ["FlyHover", "FlyFast", "GroundIdle"]:
			if _anim_player.has_animation(loop_clip):
				_anim_player.get_animation(loop_clip).loop_mode = Animation.LOOP_LINEAR
		if _anim_player.has_animation("FlameBreath"):
			_anim_player.get_animation("FlameBreath").loop_mode = Animation.LOOP_NONE
		_play_anim("FlyHover", 0.0, 1.0)

	_body = visual_root.find_child("Body", true, false) as Node3D
	_neck_head = visual_root.find_child("NeckHead", true, false) as Node3D
	_wing_l = visual_root.find_child("WingL", true, false) as Node3D
	_wing_r = visual_root.find_child("WingR", true, false) as Node3D
	_tail_1 = visual_root.find_child("Tail1", true, false) as Node3D
	_tail_2 = visual_root.find_child("Tail2", true, false) as Node3D

	position = player.global_position + Vector3(-1.4, 2.0, 1.2)
	_prev_pos = position
	scale = Vector3.ONE * STAGE_SCALES[stage]

	_setup_flame_vfx()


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
	stage = (stage % 3) + 1
	if stage == 1:
		SoundManager.play_hatch_chirp()
	else:
		SoundManager.play_dragon_cry()
	stage_changed.emit(stage)
	return stage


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


func _process(delta: float) -> void:
	if player == null:
		return

	_flame_cooldown = maxf(0.0, _flame_cooldown - delta)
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

	# Hover beside & slightly behind player's left shoulder
	_flap_t += delta * (4.6 if stage == 1 else (3.6 if stage == 2 else 2.8))
	var p_fwd: Vector3 = player.visual_root.global_transform.basis.z
	var p_right: Vector3 = -player.visual_root.global_transform.basis.x
	var side_dist := 1.15 if stage == 1 else (1.85 if stage == 2 else 3.0)
	var height_off := 1.55 + sin(_flap_t * 0.75) * 0.16 if stage < 3 else 2.15 + sin(_flap_t * 0.75) * 0.22
	var target_pos: Vector3 = player.global_position - p_right * side_dist - p_fwd * (0.85 * _cur_scale) + Vector3(0.0, height_off, 0.0)

	global_position = global_position.lerp(target_pos, minf(1.0, delta * 4.5))
	var vel_vec := (global_position - _prev_pos) / maxf(delta, 0.001)
	_prev_pos = global_position
	var h_spd := Vector2(vel_vec.x, vel_vec.z).length()

	if _flame_timer <= 0.0:
		var move_vec: Vector3 = target_pos - global_position
		var face_dir: Vector3 = p_fwd if move_vec.length() < 0.25 else Vector3(move_vec.x, 0.0, move_vec.z).normalized()
		if face_dir.length_squared() > 0.01:
			var target_yaw := atan2(face_dir.x, face_dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 6.0))

	# Smooth aerodynamic banking into turns & subtle climb/dive pitch!
	var yaw_rate := wrapf(rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.001)
	_prev_yaw = rotation.y
	var target_bank := clampf(-yaw_rate * 0.16, -0.42, 0.42)
	var target_pitch := clampf(-vel_vec.y * 0.06, -0.22, 0.22)
	_bank_roll = lerpf(_bank_roll, target_bank, minf(1.0, delta * 5.5))
	_pitch_tilt = lerpf(_pitch_tilt, target_pitch, minf(1.0, delta * 5.5))
	visual_root.rotation.z = _bank_roll
	visual_root.rotation.x = _pitch_tilt

	# Drive multi-joint Skeleton3D AnimationPlayer with stage-scaled wingbeat cadence!
	if _anim_player != null:
		var stage_cadence := 1.38 if stage == 1 else (1.02 if stage == 2 else 0.78)
		if _flame_timer > 0.0:
			_play_anim("FlameBreath", 0.08, 1.10)
		elif h_spd > 2.4:
			_play_anim("FlyFast", 0.24, stage_cadence * clampf(h_spd / 4.2, 0.90, 1.35))
		else:
			_play_anim("FlyHover", 0.28, stage_cadence)
		return

	# Legacy fallback if non-rigged model is loaded
	var flap := sin(_flap_t) * 0.52
	if _wing_l: _wing_l.rotation.z = -flap - 0.12
	if _wing_r: _wing_r.rotation.z = flap + 0.12
	if _tail_1: _tail_1.rotation.y = sin(_flap_t * 0.6) * 0.22
	if _tail_2: _tail_2.rotation.y = sin(_flap_t * 0.6 - 0.8) * 0.30
	if _neck_head: _neck_head.rotation.x = sin(_flap_t * 0.75) * 0.08
