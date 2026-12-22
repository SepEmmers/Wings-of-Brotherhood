class_name Village3DNpcAI
extends CharacterBody3D

## Living 3D Villager & Watchman AI with patrol routes, organic sight/earshot witness
## propagation (no star meter), pursuit/shove response, and diegetic spoken Label3D bubbles.

enum State { PATROL, CURIOUS, FLEE_TO_WATCH, PURSUE, SEARCH_COOLDOWN }

const GRAVITY := 18.0
const RigWrapperScript := preload("res://scripts/3d/character_rig_wrapper.gd")

var role_name: String = "Villager"
var is_watchman: bool = false
var rig_wrapper = null
var state: int = State.PATROL
var waypoints: Array[Vector3] = []
var _wp_idx: int = 0
var _state_timer: float = 0.0
var _speech_timer: float = 0.0
var _anim_t: float = 0.0
var _knock_vel: Vector3 = Vector3.ZERO
var _shove_cooldown: float = 0.0

var visual_root: Node3D
var speech_label: Label3D
var _p_torso: Node3D
var _p_arm_l: Node3D
var _p_arm_r: Node3D
var _p_leg_l: Node3D
var _p_leg_r: Node3D
var _anim_player: AnimationPlayer = null
var _cur_anim: String = ""
var _action_anim_timer: float = 0.0
var _action_anim_name: String = ""

var player_ref = null
var watchmen_ref: Array = []
var _investigate_pos: Vector3 = Vector3.ZERO
var patrol_enabled: bool = true
var custom_interact_cb: Callable = Callable()


func setup(
	asset_loader,
	p_role: String,
	watchman: bool,
	route: Array[Vector3],
	tunic_tint: Color,
	owner_player,
	glb_override: String = "",
	ai_slug: String = "",
) -> void:
	role_name = p_role
	is_watchman = watchman
	waypoints = route
	player_ref = owner_player
	name = "NPC_%s" % p_role.replace(" ", "_")

	if not waypoints.is_empty():
		position = waypoints[0]

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	var model_name := glb_override if not glb_override.is_empty() else ("char_watchman_3d" if is_watchman else "char_villager_3d")
	var resolved_slug := ai_slug
	if resolved_slug.is_empty() and p_role == "Farmer Willem":
		resolved_slug = "villager_mentor"
	rig_wrapper = RigWrapperScript.new()
	visual_root = rig_wrapper.load_character(asset_loader, resolved_slug, model_name)
	add_child(visual_root)
	_anim_player = _find_animation_player(visual_root)
	if _anim_player != null:
		for loop_clip in ["Idle", "Walk", "Run", "Jump", "CarryIdle", "CarryWalk", "Flee"]:
			if _anim_player.has_animation(loop_clip):
				_anim_player.get_animation(loop_clip).loop_mode = Animation.LOOP_LINEAR
		for oneshot_clip in ["Roll", "Greet", "Shove"]:
			if _anim_player.has_animation(oneshot_clip):
				_anim_player.get_animation(oneshot_clip).loop_mode = Animation.LOOP_NONE
		_play_anim("Idle", 0.0, 1.0)
		_anim_player.seek(randf() * 1.4, true)
	_p_torso = visual_root.find_child("Torso", true, false) as Node3D
	_p_arm_l = visual_root.find_child("ArmL", true, false) as Node3D
	_p_arm_r = visual_root.find_child("ArmR", true, false) as Node3D
	_p_leg_l = visual_root.find_child("LegL", true, false) as Node3D
	_p_leg_r = visual_root.find_child("LegR", true, false) as Node3D

	if not is_watchman:
		var dress_mesh := visual_root.find_child("char_villager_mesh", true, false) as MeshInstance3D
		if dress_mesh == null and _p_torso is MeshInstance3D:
			dress_mesh = _p_torso as MeshInstance3D
		if dress_mesh != null and dress_mesh.mesh != null and dress_mesh.mesh.get_surface_count() > 0:
			var mat := dress_mesh.get_active_material(0)
			if mat is StandardMaterial3D:
				var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.albedo_color = tunic_tint
				dress_mesh.set_surface_override_material(0, dup)

	speech_label = Label3D.new()
	speech_label.position = Vector3(0.0, 2.28, 0.0)
	speech_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	speech_label.pixel_size = 0.006
	speech_label.font_size = 34
	speech_label.outline_size = 6
	speech_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech_label.width = 460.0
	speech_label.modulate = Color(1.0, 0.94, 0.78)
	speech_label.outline_modulate = Color(0.08, 0.06, 0.05)
	speech_label.visible = false
	add_child(speech_label)


func say(line: String, duration: float = 3.2) -> void:
	if speech_label == null:
		return
	# Never prepend speaker/role names in floating speech text
	speech_label.text = line
	speech_label.visible = true
	_speech_timer = duration


func on_rope_yanked(impulse: Vector3) -> void:
	_knock_vel = impulse
	if is_watchman:
		state = State.PURSUE
		_state_timer = 10.0
		say("Hey! Hands off the Watch!", 3.2)
	else:
		state = State.FLEE_TO_WATCH
		_state_timer = 7.0
		say("Help! Watchman, he's got a rope!", 3.2)


func on_player_social(is_greet: bool, player_pos: Vector3) -> void:
	if state == State.PURSUE:
		return
	var to_p := player_pos - global_position
	to_p.y = 0.0
	if to_p.length_squared() > 0.01:
		visual_root.rotation.y = atan2(to_p.x, to_p.z)
	if is_greet:
		_trigger_action_anim("Greet", 0.85, 1.0)
		if is_watchman:
			say("Keep the peace in Heverlee, lad.", 2.8)
		else:
			var lines := [
				"Fine afternoon by the well.",
				"De Gouden Gans has fresh ale.",
				"Mind that golden drake near the stalls!",
			]
			say(lines[randi() % lines.size()], 2.8)
	else:
		if is_watchman:
			_trigger_action_anim("Shove", 0.55, 1.1)
			state = State.PURSUE
			_state_timer = 7.0
			say("Watch your tongue, boy! Move along!", 3.0)
		else:
			state = State.FLEE_TO_WATCH
			_state_timer = 6.0
			say("Watch! This hooligan's picking fights!", 3.0)


func on_disturbance(pos: Vector3, kind: String, severity: float, player_pos: Vector3) -> void:
	var dist := global_position.distance_to(pos)
	var earshot := 13.0 if kind in ["keg_blast", "dragon_fire"] else 9.5
	if dist > earshot:
		return
	_investigate_pos = player_pos
	if is_watchman:
		if severity >= 0.75 or kind in ["keg_blast", "dragon_fire", "rope_yank"]:
			state = State.PURSUE
			_state_timer = 10.0
			say("Halt! Put out that fire!", 3.4)
		else:
			state = State.CURIOUS
			_state_timer = 4.5
			say("What racket was that?", 2.5)
	else:
		if severity >= 0.65:
			state = State.FLEE_TO_WATCH
			_state_timer = 7.5
			say("Watchman! Trouble in the square!", 3.2)
		else:
			state = State.CURIOUS
			_state_timer = 3.5
			say("Oi! Mind the crates!", 2.4)


func reset_to_patrol() -> void:
	state = State.PATROL
	_state_timer = 0.0
	_knock_vel = Vector3.ZERO
	if not waypoints.is_empty():
		position = waypoints[0]
	_wp_idx = 0
	if speech_label:
		speech_label.visible = false


func _physics_process(delta: float) -> void:
	_shove_cooldown = maxf(0.0, _shove_cooldown - delta)
	if _speech_timer > 0.0:
		_speech_timer -= delta
		if _speech_timer <= 0.0 and speech_label:
			speech_label.visible = false

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var target := global_position
	var move_spd := 2.1

	match state:
		State.PATROL:
			var shelter_active := false
			var night_active := false
			if GameState.world_clock != null:
				var h: float = float(GameState.world_clock.hour)
				var rain: bool = GameState.world_clock.is_raining()
				night_active = (h >= 21.0 or h < 5.5)
				shelter_active = (not is_watchman) and (rain or (h >= 18.5 and h < 22.0))
			if is_watchman:
				var ln := get_node_or_null("PatrolLantern") as OmniLight3D
				if night_active and ln == null:
					ln = OmniLight3D.new()
					ln.name = "PatrolLantern"
					ln.light_color = Color(1.0, 0.72, 0.34)
					ln.light_energy = 1.65
					ln.omni_range = 7.5
					ln.position = Vector3(0.28, 1.15, 0.36)
					ln.shadow_enabled = false
					add_child(ln)
				elif ln != null:
					ln.visible = night_active
			if shelter_active:
				# Head straight through the Golden Goose Tavern PushDoor3D!
				target = Vector3(-11.2, 0.72, -10.8)
				move_spd = 2.6
			elif patrol_enabled and not waypoints.is_empty():
				target = waypoints[_wp_idx]
				if Vector2(global_position.x - target.x, global_position.z - target.z).length() < 0.7:
					_wp_idx = (_wp_idx + 1) % waypoints.size()
					target = waypoints[_wp_idx]
				move_spd = 1.85
		State.CURIOUS:
			target = _investigate_pos
			move_spd = 2.4
			_state_timer -= delta
			if _state_timer <= 0.0 or global_position.distance_to(target) < 2.2:
				state = State.PATROL
		State.FLEE_TO_WATCH:
			move_spd = 4.6
			_state_timer -= delta
			var nearest_w = _find_nearest_watchman()
			if nearest_w != null:
				target = nearest_w.global_position
				if global_position.distance_to(target) < 2.6 and player_ref != null:
					nearest_w.alert_from_witness(player_ref.global_position)
					state = State.SEARCH_COOLDOWN
					_state_timer = 5.0
			elif player_ref != null:
				target = global_position + (global_position - player_ref.global_position).normalized() * 6.0
			if _state_timer <= 0.0:
				state = State.PATROL
		State.PURSUE:
			move_spd = 4.85
			_state_timer -= delta
			if player_ref != null:
				target = player_ref.global_position
				var dist_p := global_position.distance_to(target)
				if dist_p < 1.55 and _shove_cooldown <= 0.0:
					_shove_cooldown = 2.0
					_trigger_action_anim("Shove", 0.60, 1.15)
					var push: Vector3 = (player_ref.global_position - global_position).normalized()
					player_ref.velocity += Vector3(push.x * 7.5, 3.0, push.z * 7.5)
					player_ref.add_camera_shake(0.08, 0.2)
					say("Watch yourself in Heverlee!", 2.6)
					SoundManager.play_hit()
				if dist_p > 18.0 and _state_timer <= 0.0:
					state = State.SEARCH_COOLDOWN
					_state_timer = 4.0
			if _state_timer <= 0.0:
				state = State.SEARCH_COOLDOWN
				_state_timer = 3.5
		State.SEARCH_COOLDOWN:
			move_spd = 2.0
			_state_timer -= delta
			if not waypoints.is_empty():
				target = waypoints[_wp_idx]
			if _state_timer <= 0.0:
				state = State.PATROL

	var to_t := target - global_position
	to_t.y = 0.0
	if _knock_vel.length() > 0.3:
		velocity.x = _knock_vel.x
		velocity.z = _knock_vel.z
		velocity.y = maxf(velocity.y, _knock_vel.y)
		_knock_vel = _knock_vel.lerp(Vector3.ZERO, minf(1.0, delta * 5.0))
	elif to_t.length() > 0.45:
		var dir := to_t.normalized()
		velocity.x = lerpf(velocity.x, dir.x * move_spd, minf(1.0, delta * 8.0))
		velocity.z = lerpf(velocity.z, dir.z * move_spd, minf(1.0, delta * 8.0))
		var target_yaw := atan2(dir.x, dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(1.0, delta * 9.0))
	else:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 10.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 10.0))

	move_and_slide()
	_animate_npc(delta)


func alert_from_witness(suspect_pos: Vector3) -> void:
	if not is_watchman or state == State.PURSUE:
		return
	_investigate_pos = suspect_pos
	state = State.PURSUE
	_state_timer = 10.0
	say("Witnesses pointed you out! Halt!", 3.2)


func _find_nearest_watchman():
	var best = null
	var best_d := 999.0
	for w in watchmen_ref:
		if not is_instance_valid(w) or w == self:
			continue
		var d := global_position.distance_to((w as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = w
	return best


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


func _play_anim(clip: String, blend: float = 0.18, speed: float = 1.0, force_restart: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(clip):
		return
	if force_restart or _cur_anim != clip:
		_cur_anim = clip
		_anim_player.play(clip, blend)
	_anim_player.speed_scale = speed


func _trigger_action_anim(clip: String, duration: float, speed: float = 1.0) -> void:
	_action_anim_name = clip
	_action_anim_timer = duration
	_play_anim(clip, 0.08, speed, true)


func _animate_npc(delta: float) -> void:
	var h_spd := Vector2(velocity.x, velocity.z).length()
	if _action_anim_timer > 0.0:
		_action_anim_timer = maxf(0.0, _action_anim_timer - delta)

	if _anim_player != null:
		if _action_anim_timer > 0.0 and _anim_player.has_animation(_action_anim_name):
			_play_anim(_action_anim_name, 0.08, 1.05)
		elif state == State.FLEE_TO_WATCH and h_spd > 0.6:
			_play_anim("Flee", 0.14, clampf(h_spd / 1.74, 0.70, 2.50))
		elif state == State.PURSUE and h_spd > 2.8:
			_play_anim("Run", 0.14, clampf(h_spd / 1.74, 0.65, 2.50))
		elif h_spd > 0.25:
			_play_anim("Walk", 0.18, clampf(h_spd / 1.39, 0.55, 2.00))
		else:
			_play_anim("Idle", 0.24, 0.95)
		return

	if h_spd > 0.25:
		_anim_t += delta * (h_spd * 2.2)
		var sw := sin(_anim_t) * 0.48
		if _p_leg_l: _p_leg_l.rotation.x = sw
		if _p_leg_r: _p_leg_r.rotation.x = -sw
		if _p_arm_l: _p_arm_l.rotation.x = -sw * 0.75
		if _p_arm_r: _p_arm_r.rotation.x = 0.25 if is_watchman else sw * 0.75
	else:
		if _p_leg_l: _p_leg_l.rotation.x = lerpf(_p_leg_l.rotation.x, 0.0, delta * 8.0)
		if _p_leg_r: _p_leg_r.rotation.x = lerpf(_p_leg_r.rotation.x, 0.0, delta * 8.0)
		if _p_arm_l: _p_arm_l.rotation.x = lerpf(_p_arm_l.rotation.x, 0.0, delta * 8.0)
		if _p_arm_r: _p_arm_r.rotation.x = lerpf(_p_arm_r.rotation.x, 0.0, delta * 8.0)
