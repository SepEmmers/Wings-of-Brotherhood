class_name Village3DNpcAI
extends CharacterBody3D

## Living 3D Villager, Merchant, Watchman, Smuggler & Inquisitor AI.
## Features 3D line-of-sight vision cones (raycast occluded + smoke-blocked),
## 6-stage daily routines, organic witness/alarm-bell propagation, melee/dragon/rope
## combat reactions, 2-NPC gossip, and faction infighting brawls.

enum State {
	PATROL,
	CURIOUS,
	FLEE_TO_WATCH,
	PURSUE,
	SEARCH_COOLDOWN,
	GOSSIP,
	BRAWL,
	ON_FIRE,
	PINNED,
	BOUND,
	UNCONSCIOUS,
}

const GRAVITY := 18.0
const RigWrapperScript := preload("res://scripts/3d/character_rig_wrapper.gd")

var role_name: String = "Villager"
var npc_name: String = "Villager"
var is_watchman: bool = false
var faction: String = "townfolk" # "townfolk", "merchant", "watch", "smuggler", "inquisitor"
var is_hostile_zone: bool = false

var shelter_target: Vector3 = Vector3(-11.2, 0.72, -10.8)
var work_pos: Vector3 = Vector3.ZERO
var home_pos: Vector3 = Vector3.ZERO
var alarm_bell_pos: Vector3 = Vector3.INF
var water_ref_pos: Vector3 = Vector3.INF

var crime_system_ref = null
var all_npcs_ref: Array = []

var hp: float = 3.0
var max_hp: float = 3.0
var unconscious_timer: float = 0.0
var pinned_timer: float = 0.0
var bound_timer: float = 0.0
var on_fire_timer: float = 0.0

var brawl_target = null
var gossip_partner = null
var gossip_timer: float = 0.0

var rig_wrapper = null
var state: int = State.PATROL
var waypoints: Array[Vector3] = []
var _wp_idx: int = 0
var _state_timer: float = 0.0
var _speech_timer: float = 0.0
var _anim_t: float = 0.0
var _knock_vel: Vector3 = Vector3.ZERO
var _shove_cooldown: float = 0.0
var _brawl_cooldown: float = 0.0
var _vision_timer: float = 0.0
var _suspicion: float = 0.0
var _alarm_cooldown: float = 0.0
var _fire_alert_cd: float = 0.0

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
var _fire_particles: CPUParticles3D = null
var _bind_rope_mesh: MeshInstance3D = null

var player_ref = null
var watchmen_ref: Array = []
var nav_agent: NavigationAgent3D = null
var push_doors_ref: Array = []
var _nav_repath_timer: float = 0.0
var _nav_last_target: Vector3 = Vector3.INF
var _door_check_timer: float = 0.0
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
	npc_name = p_role
	is_watchman = watchman
	if is_watchman and faction == "townfolk":
		faction = "watch"
	waypoints = route
	player_ref = owner_player
	name = "NPC_%s" % p_role.replace(" ", "_")

	if not waypoints.is_empty():
		position = waypoints[0]
		if work_pos == Vector3.ZERO:
			work_pos = waypoints[0]
		if home_pos == Vector3.ZERO:
			home_pos = waypoints[waypoints.size() - 1]

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "NavAgent3D"
	nav_agent.path_desired_distance = 0.95
	nav_agent.target_desired_distance = 0.95
	nav_agent.path_max_distance = 4.0
	nav_agent.avoidance_enabled = false
	add_child(nav_agent)

	var model_name := glb_override if not glb_override.is_empty() else ("char_watchman_3d" if is_watchman else "char_villager_3d")
	var resolved_slug := ai_slug
	if resolved_slug.is_empty():
		if is_watchman:
			resolved_slug = "town_guard"
		elif p_role in ["Townswoman", "Tavernkeeper", "Baker"]:
			resolved_slug = "town_woman"
		else:
			resolved_slug = "villager_mentor"
	rig_wrapper = RigWrapperScript.new()
	visual_root = rig_wrapper.load_character(asset_loader, resolved_slug, model_name)
	add_child(visual_root)
	if is_watchman and rig_wrapper.using_external_glb:
		_attach_watchman_gear()
	asset_loader.attach_contact_shadow(self, 0.96, 0.50)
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

	if not is_watchman and (rig_wrapper == null or not rig_wrapper.using_external_glb):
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


func _attach_watchman_gear() -> void:
	if rig_wrapper == null:
		return
	# Sculpted medieval iron-and-oak halberd in RightHand socket
	var halberd := Node3D.new()
	halberd.name = "WatchHalberd"
	var shaft := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 0.017
	scyl.bottom_radius = 0.019
	scyl.height = 2.05
	scyl.radial_segments = 10
	shaft.mesh = scyl
	shaft.position = Vector3(0.0, 0.35, 0.0)
	var wood_m := StandardMaterial3D.new()
	wood_m.albedo_color = Color(0.24, 0.15, 0.09)
	wood_m.roughness = 0.84
	shaft.material_override = wood_m
	halberd.add_child(shaft)

	var iron_m := StandardMaterial3D.new()
	iron_m.albedo_color = Color(0.28, 0.30, 0.33)
	iron_m.metallic = 0.72
	iron_m.roughness = 0.36

	var spear := MeshInstance3D.new()
	var scone := CylinderMesh.new()
	scone.top_radius = 0.002
	scone.bottom_radius = 0.026
	scone.height = 0.34
	scone.radial_segments = 6
	spear.mesh = scone
	spear.position = Vector3(0.0, 1.50, 0.0)
	spear.material_override = iron_m
	halberd.add_child(spear)

	var blade := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(0.016, 0.24, 0.17)
	blade.mesh = bbox
	blade.position = Vector3(0.0, 1.24, 0.09)
	blade.material_override = iron_m
	halberd.add_child(blade)

	var spike := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(0.014, 0.055, 0.11)
	spike.mesh = pbox
	spike.position = Vector3(0.0, 1.26, -0.065)
	spike.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	spike.material_override = iron_m
	halberd.add_child(spike)
	rig_wrapper.attach_equipment("RightHand", halberd, Vector3(0.0, 0.03, 0.02), Vector3(-72.0, 0.0, 6.0))

	# Warm glowing medieval brass watch lantern in LeftHand socket
	var lantern := Node3D.new()
	lantern.name = "WatchLantern"
	var cage := MeshInstance3D.new()
	var ccyl := CylinderMesh.new()
	ccyl.top_radius = 0.062
	ccyl.bottom_radius = 0.052
	ccyl.height = 0.17
	ccyl.radial_segments = 6
	cage.mesh = ccyl
	cage.position = Vector3(0.0, -0.14, 0.0)
	var glow_m := StandardMaterial3D.new()
	glow_m.albedo_color = Color(1.0, 0.86, 0.45)
	glow_m.emission_enabled = true
	glow_m.emission = Color(1.0, 0.72, 0.26)
	glow_m.emission_energy_multiplier = 2.4
	glow_m.roughness = 0.28
	cage.material_override = glow_m
	lantern.add_child(cage)

	var cap := MeshInstance3D.new()
	var capc := CylinderMesh.new()
	capc.top_radius = 0.018
	capc.bottom_radius = 0.075
	capc.height = 0.06
	capc.radial_segments = 6
	cap.mesh = capc
	cap.position = Vector3(0.0, -0.03, 0.0)
	var brass_m := StandardMaterial3D.new()
	brass_m.albedo_color = Color(0.24, 0.20, 0.13)
	brass_m.metallic = 0.65
	brass_m.roughness = 0.42
	cap.material_override = brass_m
	lantern.add_child(cap)
	rig_wrapper.attach_equipment("LeftHand", lantern, Vector3(0.0, 0.0, 0.02), Vector3(0.0, 0.0, 0.0))


func _is_authority() -> bool:
	return is_watchman or faction == "watch" or faction == "inquisitor"


func _is_incapacitated() -> bool:
	return state == State.UNCONSCIOUS or state == State.PINNED or state == State.BOUND


func is_unconscious() -> bool:
	return state == State.UNCONSCIOUS


func say(line: String, duration: float = 3.2) -> void:
	if speech_label == null:
		return
	# Never prepend speaker/role names in floating speech text
	speech_label.text = line
	speech_label.visible = true
	_speech_timer = duration


func notify_disturbance(world_pos: Vector3, kind: String, severity: float) -> void:
	var p_pos := (player_ref as Node3D).global_position if is_instance_valid(player_ref) else world_pos
	on_disturbance(world_pos, kind, severity, p_pos)


func on_rope_yanked(impulse: Vector3) -> void:
	if state == State.UNCONSCIOUS:
		return
	_knock_vel = impulse
	GameState.add_npc_grudge(npc_name, 18.0)
	if _is_authority():
		state = State.PURSUE
		_state_timer = 10.0
		say("Hey! Hands off the Watch!", 3.2)
	else:
		state = State.FLEE_TO_WATCH
		_state_timer = 7.0
		say("Help! Watchman, he's got a rope!", 3.2)


func apply_knockback_impulse(impulse: Vector3) -> void:
	_knock_vel += impulse


func apply_melee_hit(dmg: float, knockback: Vector3, attacker_pos: Vector3) -> bool:
	if state == State.UNCONSCIOUS:
		return true
	hp = maxf(0.0, hp - maxf(0.0, dmg))
	_knock_vel += knockback
	GameState.add_npc_grudge(npc_name, 30.0)
	_alert_nearby_allies(attacker_pos)
	if SoundManager != null:
		SoundManager.notify_combat_activity(9.5)
	if crime_system_ref != null and crime_system_ref.has_method("report_witnessed_crime"):
		crime_system_ref.call("report_witnessed_crime", global_position, "assault", 0.75, npc_name)

	if hp <= 0.0:
		state = State.UNCONSCIOUS
		unconscious_timer = 25.0
		pinned_timer = 0.0
		bound_timer = 0.0
		on_fire_timer = 0.0
		brawl_target = null
		gossip_partner = null
		_set_fire_fx(false)
		_set_bind_fx(false)
		if visual_root != null:
			visual_root.scale = Vector3.ONE
			visual_root.rotation.x = PI * 0.46
		say("Ugh...!", 2.0)
		return true

	_investigate_pos = attacker_pos
	if _is_authority() or faction == "smuggler":
		state = State.PURSUE
		_state_timer = 12.0
		say("You'll answer for that!", 2.8)
	else:
		state = State.FLEE_TO_WATCH
		_state_timer = 8.5
		say("Watch! Help! He struck me!", 3.0)
	return false


func apply_pin_tackle(duration: float = 4.5) -> void:
	if state == State.UNCONSCIOUS:
		return
	state = State.PINNED
	pinned_timer = maxf(0.5, duration)
	gossip_partner = null
	brawl_target = null
	if visual_root != null:
		visual_root.scale = Vector3(1.08, 0.72, 1.08)
		visual_root.rotation.x = 0.34
	say("Pinned by the beast!", 3.0)


func apply_rope_bind(duration: float = 5.0) -> void:
	if state == State.UNCONSCIOUS:
		return
	state = State.BOUND
	bound_timer = maxf(0.5, duration)
	gossip_partner = null
	brawl_target = null
	_set_bind_fx(true)
	say("Tied up!", 3.0)


func set_on_fire(duration: float = 3.5) -> void:
	if state == State.UNCONSCIOUS:
		return
	state = State.ON_FIRE
	on_fire_timer = maxf(0.5, duration)
	gossip_partner = null
	brawl_target = null
	_set_fire_fx(true)
	say("Fire! Put me out!", 3.0)
	_alert_nearby_allies(global_position)


func on_defuse_attempt(player_pos: Vector3) -> String:
	if _is_incapacitated() or state == State.ON_FIRE:
		return ""
	var to_p := player_pos - global_position
	to_p.y = 0.0
	if visual_root != null and to_p.length_squared() > 0.01:
		visual_root.rotation.y = atan2(to_p.x, to_p.z)
	if state == State.CURIOUS or state == State.PURSUE:
		if GameState.city_heat < 65.0:
			state = State.PATROL
			_suspicion = 0.0
			_state_timer = 0.0
			var calm_line := "Easy now — keep your nose clean."
			say(calm_line, 3.0)
			return calm_line
		var refuse_line := "Too late for smooth words! Stand down!"
		say(refuse_line, 3.0)
		return refuse_line
	return "All's quiet here."


func lure_to_position(pos: Vector3, reason: String = "chime") -> void:
	if _is_incapacitated() or state == State.ON_FIRE or state == State.PURSUE or state == State.BRAWL:
		return
	_investigate_pos = pos
	state = State.CURIOUS
	_state_timer = 7.5
	gossip_partner = null
	if reason == "chime":
		say("What's that bronze chiming?", 2.6)
	else:
		say("Hmm? What's over there?", 2.4)


func start_brawl_with(other_npc) -> void:
	if _is_incapacitated() or state == State.ON_FIRE:
		return
	if not is_instance_valid(other_npc) or other_npc == self:
		return
	if other_npc.has_method("is_unconscious") and other_npc.call("is_unconscious"):
		return
	brawl_target = other_npc
	gossip_partner = null
	state = State.BRAWL
	_state_timer = 14.0
	say("I've had enough of your lot!", 2.8)


func on_player_social(is_greet: bool, player_pos: Vector3) -> void:
	if state == State.PURSUE or _is_incapacitated() or state == State.ON_FIRE:
		return
	var to_p := player_pos - global_position
	to_p.y = 0.0
	if visual_root != null and to_p.length_squared() > 0.01:
		visual_root.rotation.y = atan2(to_p.x, to_p.z)
	if is_greet:
		_trigger_action_anim("Greet", 0.85, 1.0)
		if SoundManager != null:
			SoundManager.play_npc_greet(0.92 if _is_authority() else randf_range(0.94, 1.08))
		if _is_authority():
			say("Keep the peace in the square, lad.", 2.8)
		else:
			var lines := [
				"Fine afternoon by the well.",
				"De Gouden Gans has fresh ale.",
				"Mind that golden drake near the stalls!",
			]
			say(lines[randi() % lines.size()], 2.8)
	else:
		if _is_authority():
			_trigger_action_anim("Shove", 0.55, 1.1)
			state = State.PURSUE
			_state_timer = 7.0
			say("Watch your tongue, boy! Move along!", 3.0)
		else:
			state = State.FLEE_TO_WATCH
			_state_timer = 6.0
			say("Watch! This hooligan's picking fights!", 3.0)


func on_disturbance(pos: Vector3, kind: String, severity: float, player_pos: Vector3 = Vector3.INF) -> void:
	if _is_incapacitated() or state == State.ON_FIRE:
		return
	var resolved_player_pos := player_pos
	if resolved_player_pos == Vector3.INF:
		resolved_player_pos = (player_ref as Node3D).global_position if is_instance_valid(player_ref) else pos
	var dist := global_position.distance_to(pos)
	var earshot := 13.0 if kind in ["keg_blast", "dragon_fire"] else 9.5
	if dist > earshot:
		return
	_investigate_pos = resolved_player_pos
	gossip_partner = null
	if _is_authority():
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
	_suspicion = 0.0
	_knock_vel = Vector3.ZERO
	hp = max_hp
	unconscious_timer = 0.0
	pinned_timer = 0.0
	bound_timer = 0.0
	on_fire_timer = 0.0
	brawl_target = null
	gossip_partner = null
	gossip_timer = 0.0
	_set_fire_fx(false)
	_set_bind_fx(false)
	if visual_root != null:
		visual_root.scale = Vector3.ONE
		visual_root.rotation.x = 0.0
	if not waypoints.is_empty():
		position = waypoints[0]
	_wp_idx = 0
	if speech_label:
		speech_label.visible = false


func _can_see_player() -> bool:
	if not is_instance_valid(player_ref) or visual_root == null:
		return false
	var p_node := player_ref as Node3D
	if p_node == null:
		return false
	var p_pos := p_node.global_position
	if crime_system_ref != null and crime_system_ref.has_method("is_in_smoke"):
		if bool(crime_system_ref.call("is_in_smoke", p_pos)):
			return false

	var stealth_factor := 1.0
	if player_ref.has_method("get_stealth_factor"):
		stealth_factor = clampf(float(player_ref.call("get_stealth_factor")), 0.25, 1.5)
	elif "is_crouching" in player_ref and bool(player_ref.get("is_crouching")):
		stealth_factor = 0.42

	var max_range := 14.0 * stealth_factor
	var to_p := p_pos - global_position
	var flat_dist := Vector2(to_p.x, to_p.z).length()
	if flat_dist > max_range or flat_dist < 0.05:
		return flat_dist <= 1.25

	var forward := Vector3(sin(visual_root.rotation.y), 0.0, cos(visual_root.rotation.y)).normalized()
	var dir_flat := Vector3(to_p.x, 0.0, to_p.z).normalized()
	if forward.dot(dir_flat) <= 0.42:
		return false

	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var from_pt := global_position + Vector3(0.0, 1.48, 0.0)
	var to_pt := p_pos + Vector3(0.0, 1.15, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from_pt, to_pt)
	var excl: Array[RID] = [get_rid()]
	if player_ref is CollisionObject3D:
		excl.append((player_ref as CollisionObject3D).get_rid())
	query.exclude = excl
	var hit := space.intersect_ray(query)
	return hit.is_empty()


func _step_vision_scan(delta: float) -> void:
	if _is_incapacitated() or state == State.ON_FIRE or state == State.BRAWL:
		return
	var has_grudge := GameState.get_npc_grudge(npc_name) >= 20.0
	if not _is_authority() and not has_grudge:
		return
	_vision_timer -= delta
	if _vision_timer > 0.0:
		return
	_vision_timer = 0.22

	var player_committing := false
	if is_instance_valid(player_ref) and player_ref.has_method("is_committing_crime"):
		player_committing = bool(player_ref.call("is_committing_crime"))

	var should_react := GameState.city_heat >= 25.0 or is_hostile_zone or has_grudge or player_committing
	if should_react and _can_see_player():
		var rate := 1.45 if (GameState.city_heat >= 55.0 or player_committing or is_hostile_zone) else 0.85
		_suspicion = minf(1.25, _suspicion + 0.22 * rate)
		if is_instance_valid(player_ref):
			_investigate_pos = (player_ref as Node3D).global_position
		if _suspicion >= 1.0:
			if _is_authority():
				if state != State.PURSUE:
					state = State.PURSUE
					_state_timer = 11.0
					say("Halt! You're wanted by the Watch!", 3.0)
					if SoundManager != null:
						SoundManager.notify_combat_activity(9.0)
				else:
					_state_timer = maxf(_state_timer, 6.0)
			elif state != State.FLEE_TO_WATCH:
				state = State.FLEE_TO_WATCH
				_state_timer = 8.0
				say("Watchman! There's the scoundrel!", 3.0)
				if SoundManager != null:
					SoundManager.notify_stealth_tension(6.0)
		elif _suspicion >= 0.45 and (state == State.PATROL or state == State.GOSSIP):
			state = State.CURIOUS
			_state_timer = 4.8
			gossip_partner = null
			say("Hold on... who's skulking there?", 2.4)
			if SoundManager != null:
				SoundManager.notify_stealth_tension(5.0)
	else:
		_suspicion = maxf(0.0, _suspicion - 0.16 * 0.22)


func _physics_process(delta: float) -> void:
	_shove_cooldown = maxf(0.0, _shove_cooldown - delta)
	_brawl_cooldown = maxf(0.0, _brawl_cooldown - delta)
	_alarm_cooldown = maxf(0.0, _alarm_cooldown - delta)
	_fire_alert_cd = maxf(0.0, _fire_alert_cd - delta)
	if _speech_timer > 0.0:
		_speech_timer -= delta
		if _speech_timer <= 0.0 and speech_label:
			speech_label.visible = false

	_step_vision_scan(delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var target := global_position
	var move_spd := 2.1
	var allow_move := true

	match state:
		State.UNCONSCIOUS:
			allow_move = false
			unconscious_timer -= delta
			if visual_root != null:
				visual_root.rotation.x = lerpf(visual_root.rotation.x, PI * 0.46, minf(1.0, delta * 8.0))
			if unconscious_timer <= 0.0:
				hp = max_hp
				if visual_root != null:
					visual_root.rotation.x = 0.0
				state = State.PATROL
		State.PINNED:
			allow_move = false
			pinned_timer -= delta
			if pinned_timer <= 0.0:
				if visual_root != null:
					visual_root.scale = Vector3.ONE
					visual_root.rotation.x = 0.0
				state = State.PURSUE if _is_authority() else State.FLEE_TO_WATCH
				_state_timer = 7.0
		State.BOUND:
			allow_move = false
			bound_timer -= delta
			if bound_timer <= 0.0:
				_set_bind_fx(false)
				state = State.SEARCH_COOLDOWN
				_state_timer = 3.5
		State.ON_FIRE:
			move_spd = 5.2
			on_fire_timer -= delta
			if water_ref_pos != Vector3.INF:
				target = water_ref_pos
				if global_position.distance_to(water_ref_pos) < 2.2:
					on_fire_timer = 0.0
					say("Ah! Water!", 2.2)
			elif is_instance_valid(player_ref):
				var away := (global_position - (player_ref as Node3D).global_position)
				away.y = 0.0
				target = global_position + (away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD) * 8.0
			if _fire_alert_cd <= 0.0:
				_fire_alert_cd = 1.6
				_alert_nearby_allies(global_position)
			if on_fire_timer <= 0.0:
				_set_fire_fx(false)
				state = State.SEARCH_COOLDOWN if _is_authority() else State.FLEE_TO_WATCH
				_state_timer = 5.0
		State.GOSSIP:
			allow_move = false
			gossip_timer -= delta
			if is_instance_valid(gossip_partner) and visual_root != null:
				var to_g := (gossip_partner as Node3D).global_position - global_position
				to_g.y = 0.0
				if to_g.length_squared() > 0.01:
					visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(to_g.x, to_g.z), minf(1.0, delta * 7.0))
			if gossip_timer <= 0.0 or not is_instance_valid(gossip_partner):
				gossip_partner = null
				state = State.PATROL
		State.BRAWL:
			move_spd = 4.1
			_state_timer -= delta
			if not is_instance_valid(brawl_target) or (brawl_target.has_method("is_unconscious") and bool(brawl_target.call("is_unconscious"))) or _state_timer <= 0.0:
				brawl_target = null
				state = State.PATROL
			else:
				target = (brawl_target as Node3D).global_position
				if global_position.distance_to(target) < 1.75 and _brawl_cooldown <= 0.0:
					_brawl_cooldown = 1.65
					_trigger_action_anim("Shove", 0.55, 1.15)
					var push_dir := (target - global_position)
					push_dir.y = 0.0
					push_dir = push_dir.normalized() if push_dir.length_squared() > 0.001 else Vector3.FORWARD
					if brawl_target.has_method("apply_knockback_impulse"):
						brawl_target.call("apply_knockback_impulse", push_dir * 5.2 + Vector3(0.0, 1.6, 0.0))
					if "hp" in brawl_target:
						brawl_target.set("hp", maxf(0.5, float(brawl_target.get("hp")) - 0.5))
					SoundManager.play_hit()
		State.PATROL:
			var routine := _compute_daily_routine_target()
			target = routine["target"]
			move_spd = float(routine["speed"])
		State.CURIOUS:
			target = _investigate_pos
			move_spd = 2.45
			_state_timer -= delta
			if _state_timer <= 0.0 or global_position.distance_to(target) < 2.2:
				state = State.PATROL
		State.FLEE_TO_WATCH:
			move_spd = 4.6
			_state_timer -= delta
			var nearest_w = _find_nearest_watchman()
			var use_bell := false
			if alarm_bell_pos != Vector3.INF and _alarm_cooldown <= 0.0:
				var bell_d := global_position.distance_to(alarm_bell_pos)
				var w_d := global_position.distance_to((nearest_w as Node3D).global_position) if nearest_w != null else 999.0
				if bell_d <= w_d + 2.0:
					use_bell = true
			if use_bell:
				target = alarm_bell_pos
				if global_position.distance_to(alarm_bell_pos) < 2.4:
					_alarm_cooldown = 25.0
					if crime_system_ref != null and crime_system_ref.has_method("ring_alarm_bell"):
						crime_system_ref.call("ring_alarm_bell", alarm_bell_pos, all_npcs_ref)
					say("Sound the alarm bell!", 3.0)
					state = State.SEARCH_COOLDOWN
					_state_timer = 5.0
			elif nearest_w != null:
				target = (nearest_w as Node3D).global_position
				if global_position.distance_to(target) < 2.6 and is_instance_valid(player_ref):
					nearest_w.alert_from_witness((player_ref as Node3D).global_position)
					state = State.SEARCH_COOLDOWN
					_state_timer = 5.0
			elif is_instance_valid(player_ref):
				target = global_position + (global_position - (player_ref as Node3D).global_position).normalized() * 6.0
			if _state_timer <= 0.0:
				state = State.PATROL
		State.PURSUE:
			move_spd = 4.85
			_state_timer -= delta
			if is_instance_valid(player_ref):
				target = (player_ref as Node3D).global_position
				var dist_p := global_position.distance_to(target)
				if dist_p < 26.0 and SoundManager != null:
					SoundManager.notify_combat_activity(4.5)
				if dist_p < 1.65 and _shove_cooldown <= 0.0:
					_shove_cooldown = 1.85
					_trigger_action_anim("Shove", 0.60, 1.15)
					var push: Vector3 = (target - global_position)
					push.y = 0.0
					push = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
					if player_ref.has_method("take_damage"):
						player_ref.call("take_damage", 1, push * 7.5, faction)
					else:
						player_ref.velocity += Vector3(push.x * 7.5, 3.0, push.z * 7.5)
						if player_ref.has_method("add_camera_shake"):
							player_ref.call("add_camera_shake", 0.08, 0.2)
					say("Halt in the name of the Watch!" if _is_authority() else "Stay back!", 2.6)
					SoundManager.play_hit()
					SoundManager.notify_combat_activity(9.5)
				if dist_p > 18.0 and _state_timer <= 0.0:
					state = State.SEARCH_COOLDOWN
					_state_timer = 4.0
					if SoundManager != null:
						SoundManager.notify_stealth_tension(5.0)
			if _state_timer <= 0.0:
				state = State.SEARCH_COOLDOWN
				_state_timer = 3.5
				if SoundManager != null:
					SoundManager.notify_stealth_tension(4.5)
		State.SEARCH_COOLDOWN:
			move_spd = 2.0
			_state_timer -= delta
			if not waypoints.is_empty():
				target = waypoints[_wp_idx]
			if _state_timer <= 0.0:
				state = State.PATROL

	var horiz_goal_dist := Vector2(target.x - global_position.x, target.z - global_position.z).length()
	var steer_target := target
	if allow_move and _knock_vel.length() <= 0.3 and horiz_goal_dist > 0.45:
		steer_target = _get_nav_steer_point(target, delta)
		_check_nearby_push_doors(delta, move_spd)

	var to_t := steer_target - global_position
	to_t.y = 0.0
	if _knock_vel.length() > 0.3:
		velocity.x = _knock_vel.x
		velocity.z = _knock_vel.z
		velocity.y = maxf(velocity.y, _knock_vel.y)
		_knock_vel = _knock_vel.lerp(Vector3.ZERO, minf(1.0, delta * 5.0))
	elif allow_move and horiz_goal_dist > 0.45 and to_t.length() > 0.12:
		var dir := to_t.normalized()
		velocity.x = lerpf(velocity.x, dir.x * move_spd, minf(1.0, delta * 8.0))
		velocity.z = lerpf(velocity.z, dir.z * move_spd, minf(1.0, delta * 8.0))
		if visual_root != null:
			var target_yaw := atan2(dir.x, dir.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(1.0, delta * 9.0))
	else:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 10.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 10.0))

	move_and_slide()
	_animate_npc(delta)


func _get_nav_steer_point(goal: Vector3, delta: float) -> Vector3:
	if nav_agent == null or not is_inside_tree():
		return goal
	_nav_repath_timer = maxf(0.0, _nav_repath_timer - delta)
	if _nav_repath_timer <= 0.0 or not _nav_last_target.is_finite() or _nav_last_target.distance_squared_to(goal) > 1.8:
		nav_agent.target_position = goal
		_nav_last_target = goal
		_nav_repath_timer = 0.32
	var map_rid: RID = nav_agent.get_navigation_map()
	if map_rid.is_valid() and NavigationServer3D.map_get_iteration_id(map_rid) > 0 and not nav_agent.is_navigation_finished():
		var next_pt: Vector3 = nav_agent.get_next_path_position()
		if next_pt.is_finite() and Vector2(next_pt.x - global_position.x, next_pt.z - global_position.z).length() > 0.15 and next_pt.distance_to(global_position) < 48.0:
			return next_pt
	return goal


func _check_nearby_push_doors(delta: float, move_spd: float) -> void:
	_door_check_timer = maxf(0.0, _door_check_timer - delta)
	if _door_check_timer > 0.0 or move_spd <= 0.5 or push_doors_ref.is_empty():
		return
	_door_check_timer = 0.14
	for d in push_doors_ref:
		if d == null or not is_instance_valid(d) or not (d is Node3D):
			continue
		var door := d as Node3D
		if Vector2(door.global_position.x - global_position.x, door.global_position.z - global_position.z).length() < 2.35 and absf(door.global_position.y - global_position.y) < 2.2:
			if door.has_method("nudge_open_from"):
				door.call("nudge_open_from", global_position, move_spd)


func _compute_daily_routine_target() -> Dictionary:
	var h := 11.0
	var rain := false
	if GameState.world_clock != null:
		h = float(GameState.world_clock.hour)
		rain = GameState.world_clock.is_raining()

	var night_active := (h >= 22.0 or h < 5.0)
	if _is_authority():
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

	# Rain drives non-authority civilians to shelter
	if (not _is_authority()) and rain:
		return {"target": shelter_target, "speed": 2.7}

	# 6-stage daily schedule:
	# dawn (5-8), morning/midday (8-15), golden_hour (15-18.5), dusk (18.5-22), night (22-5)
	if not _is_authority():
		if night_active:
			var rest_pt := home_pos if home_pos != Vector3.ZERO else shelter_target
			return {"target": rest_pt, "speed": 2.0}
		if h >= 18.5 and h < 22.0:
			return {"target": shelter_target, "speed": 2.4}
		if h >= 5.0 and h < 8.0 and work_pos != Vector3.ZERO:
			return {"target": work_pos, "speed": 1.9}
		if h >= 8.0 and h < 15.0 and work_pos != Vector3.ZERO and waypoints.size() <= 1:
			return {"target": work_pos, "speed": 1.85}

	if patrol_enabled and not waypoints.is_empty():
		var wp := waypoints[_wp_idx]
		if Vector2(global_position.x - wp.x, global_position.z - wp.z).length() < 0.75:
			_wp_idx = (_wp_idx + 1) % waypoints.size()
			wp = waypoints[_wp_idx]
		var pace := 1.75 if (h >= 15.0 and h < 18.5 and not _is_authority()) else 1.9
		return {"target": wp, "speed": pace}
	return {"target": global_position, "speed": 1.8}


func _alert_nearby_allies(threat_pos: Vector3) -> void:
	var pool: Array = all_npcs_ref if not all_npcs_ref.is_empty() else watchmen_ref
	for other in pool:
		if not is_instance_valid(other) or other == self:
			continue
		var o_node := other as Node3D
		if o_node == null or global_position.distance_to(o_node.global_position) > 14.0:
			continue
		if "faction" in other and str(other.get("faction")) == faction:
			if other.has_method("alert_from_witness"):
				other.call("alert_from_witness", threat_pos)
			elif other.has_method("on_disturbance"):
				other.call("on_disturbance", threat_pos, "assault", 0.85, threat_pos)


func _set_fire_fx(active: bool) -> void:
	if active:
		if _fire_particles == null:
			_fire_particles = CPUParticles3D.new()
			_fire_particles.name = "OnFireFX"
			_fire_particles.position = Vector3(0.0, 1.05, 0.0)
			_fire_particles.amount = 18
			_fire_particles.lifetime = 0.55
			_fire_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			_fire_particles.emission_sphere_radius = 0.35
			_fire_particles.direction = Vector3(0.0, 1.0, 0.0)
			_fire_particles.spread = 22.0
			_fire_particles.initial_velocity_min = 1.4
			_fire_particles.initial_velocity_max = 2.6
			_fire_particles.gravity = Vector3(0.0, 1.5, 0.0)
			var mesh := SphereMesh.new()
			mesh.radius = 0.12
			mesh.height = 0.24
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(1.0, 0.48, 0.12)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.42, 0.08)
			mat.emission_energy_multiplier = 2.6
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh.material = mat
			_fire_particles.mesh = mesh
			add_child(_fire_particles)
		_fire_particles.emitting = true
	elif _fire_particles != null:
		_fire_particles.emitting = false


func _set_bind_fx(active: bool) -> void:
	if active:
		if _bind_rope_mesh == null:
			_bind_rope_mesh = MeshInstance3D.new()
			_bind_rope_mesh.name = "BoundRopeRing"
			var torus := TorusMesh.new()
			torus.inner_radius = 0.32
			torus.outer_radius = 0.42
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.68, 0.52, 0.30)
			mat.roughness = 0.92
			torus.material = mat
			_bind_rope_mesh.mesh = torus
			_bind_rope_mesh.position = Vector3(0.0, 0.98, 0.0)
			add_child(_bind_rope_mesh)
		_bind_rope_mesh.visible = true
	elif _bind_rope_mesh != null:
		_bind_rope_mesh.visible = false


func alert_from_witness(suspect_pos: Vector3) -> void:
	if not _is_authority() or state == State.PURSUE or _is_incapacitated():
		return
	_investigate_pos = suspect_pos
	state = State.PURSUE
	_state_timer = 10.0
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_guard_alert", global_position + Vector3(0.0, 1.6, 0.0), self, -4.5, 34.0)
	say("Witnesses pointed you out! Halt!", 3.2)


func _find_nearest_watchman():
	var best = null
	var best_d := 999.0
	for w in watchmen_ref:
		if not is_instance_valid(w) or w == self:
			continue
		if w.has_method("is_unconscious") and bool(w.call("is_unconscious")):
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
		if state == State.UNCONSCIOUS or state == State.PINNED or state == State.BOUND:
			_play_anim("Idle", 0.15, 0.2)
		elif _action_anim_timer > 0.0 and _anim_player.has_animation(_action_anim_name):
			_play_anim(_action_anim_name, 0.08, 1.05)
		elif (state == State.FLEE_TO_WATCH or state == State.ON_FIRE) and h_spd > 0.6:
			_play_anim("Flee", 0.14, clampf(h_spd / 1.74, 0.70, 2.50))
		elif (state == State.PURSUE or state == State.BRAWL) and h_spd > 2.8:
			_play_anim("Run", 0.14, clampf(h_spd / 1.74, 0.65, 2.50))
		elif h_spd > 0.25:
			_play_anim("Walk", 0.18, clampf(h_spd / 1.39, 0.55, 2.00))
		else:
			_play_anim("Idle", 0.24, 0.95)
		return

	if h_spd > 0.25 and not _is_incapacitated():
		_anim_t += delta * (h_spd * 2.2)
		var sw := sin(_anim_t) * 0.48
		if _p_leg_l: _p_leg_l.rotation.x = sw
		if _p_leg_r: _p_leg_r.rotation.x = -sw
		if _p_arm_l: _p_arm_l.rotation.x = -sw * 0.75
		if _p_arm_r: _p_arm_r.rotation.x = 0.25 if _is_authority() else sw * 0.75
	else:
		if _p_leg_l: _p_leg_l.rotation.x = lerpf(_p_leg_l.rotation.x, 0.0, delta * 8.0)
		if _p_leg_r: _p_leg_r.rotation.x = lerpf(_p_leg_r.rotation.x, 0.0, delta * 8.0)
		if _p_arm_l: _p_arm_l.rotation.x = lerpf(_p_arm_l.rotation.x, 0.0, delta * 8.0)
		if _p_arm_r: _p_arm_r.rotation.x = lerpf(_p_arm_r.rotation.x, 0.0, delta * 8.0)
