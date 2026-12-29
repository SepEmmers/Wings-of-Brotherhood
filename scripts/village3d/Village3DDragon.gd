class_name Village3DDragon
extends Node3D

## Articulated 3D Golden Dragon companion (canonical obsidian-black scale coat + royal-gold filigree).
## Supports [X] size-shifting across Stages 1-4, [R] Golden Flame breath, [Q] Wing-Gust, [V] Tactical Command,
## posture cycling (assist / stay / sling), and Stage 3-4 claw airlift.

signal stage_changed(stage: int)
signal dragon_flame_fired(impact_pos: Vector3, exploded_kegs: int)
signal gold_sense_pulsed(origin: Vector3, radius: float)
signal culvert_crawled(culvert_id: String)
signal dragon_tackled_npc(npc)

enum MoveMode { GROUND, FLYING }

const STAGE_SCALES := {1: 0.45, 2: 0.92, 3: 1.68, 4: 2.55}
const STAGE_GLBS := {
	1: "res://assets/3d/dragons/dragon_stage1_hatchling.glb",
	2: "res://assets/3d/dragons/dragon_stage2_fledgling.glb",
	3: "res://assets/3d/dragons/dragon_stage3_adolescent.glb",
	4: "res://assets/3d/dragons/dragon_stage4_sovereign.glb",
}
const STAGE_NAMES := {
	1: "Stage 1 — Hatchling",
	2: "Stage 2 — Fledgling",
	3: "Stage 3 — Young Drake",
	4: "Stage 4 — Awakened Golden Dragon",
}

var airlift_body: RigidBody3D = null
var airlift_target: Node3D = null
var _gust_cd: float = 0.0

var flight_half_extent: float = 148.0
var water_check_cb: Callable = Callable()
var sandbox_physics_ref = null
var culverts_ref: Array = []
var livestock_ref: Array = []
var perch_points: Array[Vector3] = []
var posture: String = "assist"
var _stay_anchor: Vector3 = Vector3.ZERO
var _culvert_anim: Dictionary = {}
var _tackle_anim: Dictionary = {}
var _eat_timer: float = 0.0
var _ring_vfx: Array[Dictionary] = []
var _temp_vfx: Array[Dictionary] = []

var stage: int = 2
var move_mode: int = MoveMode.GROUND
var force_sky_orbit: bool = false
var _ward_disrupt_t: float = 0.0
var _ward_disrupt_origin: Vector3 = Vector3.ZERO
var player = null
var _asset_loader = null
var _stage_visuals: Dictionary = {}
var _active_visual_stage: int = -1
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
var _wing_flap_cd: float = 0.0
var _prev_anim_cycle_pos: float = -1.0
var _dragon_step_cd: float = 0.0
var _prev_move_mode: int = MoveMode.GROUND
var _cur_scale: float = 0.92
var _flame_particles: CPUParticles3D
var _flame_light: OmniLight3D
var _flame_timer: float = 0.0
var _flame_cooldown: float = 0.0

# Radial dragon wing-downdraft state (fed into foliage shader for meadow/wheat wind rings)
var _downdraft_origin: Vector3 = Vector3(0.0, -100.0, 0.0)
var _downdraft_intensity: float = 0.0
var _downdraft_ring_r: float = 0.0
var _downdraft_ring_speed: float = 16.0
var _downdraft_ring_width: float = 3.2
var _downdraft_max_r: float = 14.0
var _downdraft_hover_wash: float = 0.0

var props_ref: Array[RigidBody3D] = []
var npcs_ref: Array = []


func setup(asset_loader, owner_player) -> void:
	name = "GoldenDragon3D"
	player = owner_player
	_asset_loader = asset_loader
	asset_loader.attach_contact_shadow(self, 2.35, 0.56)
	_apply_stage_visual(stage)

	# Start grounded on all four paws beside the protagonist!
	position = player.global_position + Vector3(-2.1, 0.0, 1.3)
	_grounded_y = position.y
	_stay_anchor = position
	_cur_scale = float(STAGE_SCALES[stage])
	scale = Vector3.ONE * _cur_scale

	_setup_flame_vfx()


func _exit_tree() -> void:
	for s_key in _stage_visuals.keys():
		var node := _stage_visuals[s_key] as Node3D
		if node != null and is_instance_valid(node) and node.get_parent() == null:
			node.queue_free()
	_stage_visuals.clear()


func _instantiate_stage_visual(target_stage: int) -> Node3D:
	var res_path := str(STAGE_GLBS.get(target_stage, ""))
	var root: Node3D = null
	if not res_path.is_empty():
		if ResourceLoader.exists(res_path):
			var packed := load(res_path) as PackedScene
			if packed != null:
				root = packed.instantiate() as Node3D
		if root == null:
			var abs_path := ProjectSettings.globalize_path(res_path)
			if FileAccess.file_exists(abs_path):
				var gltf := GLTFDocument.new()
				var st := GLTFState.new()
				if gltf.append_from_file(abs_path, st) == OK:
					root = gltf.generate_scene(st) as Node3D
	if root == null and _asset_loader != null:
		root = _asset_loader.instantiate_glb("dragon_golden_3d")
	if root != null:
		root.name = "DragonStage%dVisual" % target_stage
		_polish_dragon_materials(root)
	return root


func _polish_dragon_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var smat := mat as StandardMaterial3D
					smat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					smat.cull_mode = BaseMaterial3D.CULL_DISABLED
					if mi.mesh is ArrayMesh:
						var fmt := (mi.mesh as ArrayMesh).surface_get_format(si)
						if (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0:
							smat.vertex_color_use_as_albedo = true
							smat.vertex_color_is_srgb = true
					var mname := smat.resource_name.to_lower()
					if mname.find("wing") != -1 or mname.find("membrane") != -1:
						smat.metallic_specular = minf(smat.metallic_specular, 0.16)
						smat.roughness = maxf(smat.roughness, 0.78)
						smat.rim_enabled = true
						smat.rim = 0.22
						smat.rim_tint = 0.50
						smat.backlight_enabled = true
						smat.backlight = Color(0.24, 0.15, 0.08)
					elif mname.find("obsidian") != -1 or mname.find("ventral") != -1:
						smat.metallic_specular = minf(smat.metallic_specular, 0.22)
						smat.roughness = maxf(smat.roughness, 0.50)
	for ch in node.get_children():
		_polish_dragon_materials(ch)


func _apply_stage_visual(target_stage: int) -> void:
	var clamped := clampi(target_stage, 1, 4)
	if _active_visual_stage == clamped and visual_root != null and is_instance_valid(visual_root):
		return

	var prev_anim := _cur_anim if not _cur_anim.is_empty() else "GroundIdle"
	if visual_root != null and is_instance_valid(visual_root) and visual_root.get_parent() == self:
		remove_child(visual_root)

	var next_root := _stage_visuals.get(clamped, null) as Node3D
	if next_root == null or not is_instance_valid(next_root):
		next_root = _instantiate_stage_visual(clamped)
		_stage_visuals[clamped] = next_root

	visual_root = next_root
	_active_visual_stage = clamped
	if visual_root != null:
		add_child(visual_root)
		visual_root.rotation.z = _bank_roll
		visual_root.rotation.x = _pitch_tilt

	_anim_player = _find_animation_player(visual_root)
	_cur_anim = ""
	if _anim_player != null:
		for loop_clip in ["FlyHover", "FlyFast", "FlyGlide", "GroundIdle", "GroundWalk", "GroundRun"]:
			if _anim_player.has_animation(loop_clip):
				_anim_player.get_animation(loop_clip).loop_mode = Animation.LOOP_LINEAR
		if _anim_player.has_animation("FlameBreath"):
			_anim_player.get_animation("FlameBreath").loop_mode = Animation.LOOP_NONE
		_play_anim(prev_anim, 0.0, 1.0, true)

	_skeleton = _find_skeleton(visual_root)
	_chest_bone_idx = _skeleton.find_bone("Chest") if _skeleton != null else -1

	_body = visual_root.find_child("Body", true, false) as Node3D if visual_root != null else null
	_neck_head = visual_root.find_child("NeckHead", true, false) as Node3D if visual_root != null else null
	_wing_l = visual_root.find_child("WingL", true, false) as Node3D if visual_root != null else null
	_wing_r = visual_root.find_child("WingR", true, false) as Node3D if visual_root != null else null
	_tail_1 = visual_root.find_child("Tail1", true, false) as Node3D if visual_root != null else null
	_tail_2 = visual_root.find_child("Tail2", true, false) as Node3D if visual_root != null else null
	_set_wings_visible(posture != "sling")


func set_region_config(half_extent: float, water_cb: Callable = Callable(), sandbox_ref = null) -> void:
	flight_half_extent = maxf(16.0, half_extent)
	water_check_cb = water_cb
	sandbox_physics_ref = sandbox_ref


func _is_over_water(pos: Vector3) -> bool:
	if water_check_cb.is_valid():
		return bool(water_check_cb.call(pos))
	return pos.x > 12.1 and pos.x < 19.9 and absf(pos.z) > 2.4


func _set_wings_visible(vis: bool) -> void:
	if _wing_l != null:
		_wing_l.visible = vis
	if _wing_r != null:
		_wing_r.visible = vis


func cycle_posture() -> String:
	if posture == "assist":
		posture = "stay"
		_stay_anchor = global_position
		var best_d := 8.0
		for pp in perch_points:
			var d := global_position.distance_to(pp)
			if d < best_d:
				best_d = d
				_stay_anchor = pp
		_set_wings_visible(true)
	elif posture == "stay":
		if stage == 1 or GameState.dragon_stage_swap_unlocked:
			posture = "sling"
			force_sky_orbit = false
			if stage != 1:
				GameState._pre_sling_stage = stage
				stage = 1
				_apply_stage_visual(stage)
				GameState.set_dragon_stage(1)
				stage_changed.emit(stage)
			_set_wings_visible(false)
			SoundManager.play_hatch_chirp()
		else:
			posture = "assist"
			_set_wings_visible(true)
	else:
		posture = "assist"
		if GameState.dragon_stage_swap_unlocked and GameState._pre_sling_stage > stage:
			set_stage(GameState._pre_sling_stage)
		_set_wings_visible(true)
	GameState.dragon_posture = posture
	return posture


func play_eat_reaction() -> void:
	_eat_timer = 0.65
	SoundManager.play_dragon_chomp()
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.explosiveness = 0.85
	burst.amount = 14
	burst.lifetime = 0.48
	burst.direction = Vector3(0.0, 1.0, 0.0)
	burst.spread = 65.0
	burst.initial_velocity_min = 1.6
	burst.initial_velocity_max = 3.4
	burst.gravity = Vector3(0.0, -2.5, 0.0)
	var sm := SphereMesh.new()
	sm.radius = 0.08
	sm.height = 0.16
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.22)
	sm.material = mat
	burst.mesh = sm
	var host: Node = get_parent() if get_parent() != null else self
	host.add_child(burst)
	burst.global_position = global_position + Vector3(0.0, 0.85 * _cur_scale, 0.0)
	burst.emitting = true
	_temp_vfx.append({"node": burst, "life": 0.75})


func _spawn_ring_vfx(origin: Vector3, start_r: float, end_r: float, duration: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "DragonRingVFX"
	mi.set_meta("zfight_ignore", true)
	mi.set_meta("col_audit_exempt", true)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.84
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 10
	mi.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	var host: Node = get_parent() if get_parent() != null else self
	host.add_child(mi)
	mi.global_position = origin
	mi.scale = Vector3(start_r, 0.28, start_r)
	_ring_vfx.append({
		"node": mi,
		"mat": mat,
		"elapsed": 0.0,
		"duration": maxf(0.05, duration),
		"start_r": start_r,
		"end_r": end_r,
		"base_alpha": col.a,
	})


func toggle_sky_mode() -> bool:
	# Stage 1 Hatchling cannot fly; Stage 2+ unlocks unmounted flight & rooftop scouting!
	if stage < 2 or _ward_disrupt_t > 0.0:
		force_sky_orbit = false
		return false
	force_sky_orbit = not force_sky_orbit
	if force_sky_orbit:
		move_mode = MoveMode.FLYING
		SoundManager.play_wing_beat(stage >= 3, stage)
	return force_sky_orbit


func apply_ward_bell_disruption(bell_pos: Vector3, delta: float) -> void:
	## Wave A2: Gravensteen Acoustic Ward-Bell rattles the dragon's inner ear,
	## cancelling sky orbit and forcing controlled descent until the bell is silenced.
	_ward_disrupt_t = maxf(_ward_disrupt_t, 0.45)
	_ward_disrupt_origin = bell_pos
	force_sky_orbit = false
	if move_mode == MoveMode.FLYING:
		_vel.y = minf(_vel.y, -4.6)
		var g_y := _sample_ground_y(global_position)
		if not is_mounted:
			global_position.y = maxf(g_y, global_position.y - 4.8 * delta)
		if global_position.y <= g_y + 0.55:
			global_position.y = g_y
			_vel.y = 0.0
			move_mode = MoveMode.GROUND
		if visual_root != null:
			visual_root.rotation.z = sin(Time.get_ticks_msec() * 0.022) * 0.24


func is_ward_disrupted() -> bool:
	return _ward_disrupt_t > 0.0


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


func cycle_stage(force: bool = false) -> int:
	# Dragon Stage Progression is a main pillar: on-demand stage swapping unlocks later via
	# GameState.dragon_stage_swap_unlocked (or forced via [F1] Playtest Presets).
	if not force and not GameState.dragon_stage_swap_unlocked:
		return stage
	var max_s := clampi(GameState.dragon_max_stage, 1, 4)
	stage = (stage % max_s) + 1
	if stage > 1 and posture == "sling":
		posture = "assist"
		GameState.dragon_posture = posture
		_set_wings_visible(true)
	_apply_stage_visual(stage)
	GameState.set_dragon_stage(stage)
	if stage == 1:
		SoundManager.play_hatch_chirp()
	else:
		SoundManager.play_dragon_cry()
	stage_changed.emit(stage)
	return stage


func set_stage(new_stage: int) -> void:
	stage = clampi(new_stage, 1, 4)
	if stage > 1 and posture == "sling":
		posture = "assist"
		GameState.dragon_posture = posture
		_set_wings_visible(true)
	_apply_stage_visual(stage)
	GameState.set_dragon_stage(stage)
	_cur_scale = float(STAGE_SCALES[stage])
	scale = Vector3.ONE * _cur_scale
	stage_changed.emit(stage)


func trigger_wing_gust(interior_mgr = null) -> int:
	if stage < 2 or _gust_cd > 0.0:
		return 0
	_gust_cd = 1.1
	SoundManager.play_wing_beat(true, stage)
	_emit_downdraft_pulse(1.55, 24.0, 4.4, 14.0 + float(stage) * 4.2)
	var origin := global_position + Vector3(0.0, 0.9 * _cur_scale, 0.0)
	var radius := 6.5 + float(stage) * 2.2
	var force := 9.0 + float(stage) * 3.8
	var affected := 0
	var p_pos: Vector3 = player.global_position if player != null else origin

	_spawn_ring_vfx(global_position + Vector3(0.0, 0.55, 0.0), 0.7, radius, 0.35, Color(1.0, 0.86, 0.42, 0.72))

	for prop in props_ref:
		if not is_instance_valid(prop):
			continue
		var dvec := prop.global_position - origin
		var d := dvec.length()
		if d <= radius and d > 0.1:
			prop.apply_central_impulse((dvec.normalized() + Vector3(0.0, 0.35, 0.0)) * force * (1.0 - d / (radius * 1.25)))
			affected += 1
	for npc in npcs_ref:
		if not is_instance_valid(npc):
			continue
		var dvec_n: Vector3 = npc.global_position - origin
		var dn := dvec_n.length()
		if dn <= radius:
			if npc.has_method("on_disturbance"):
				npc.on_disturbance(global_position, "gust", 0.85, p_pos)
			if npc.has_method("apply_knockback_impulse"):
				var flat := Vector3(dvec_n.x, 0.0, dvec_n.z)
				var push_dir := (flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD)
				push_dir = (push_dir + Vector3(0.0, 0.32, 0.0)).normalized()
				npc.apply_knockback_impulse(push_dir * (9.5 + float(stage) * 2.4))
			affected += 1
	if interior_mgr != null and interior_mgr.has_method("apply_blast_to_doors"):
		interior_mgr.apply_blast_to_doors(origin, radius, force * 1.2)
	# Systemic Wind Chemistry: fan fires downwind & propel untied river boats!
	if sandbox_physics_ref != null and "chemistry" in sandbox_physics_ref and sandbox_physics_ref.chemistry != null:
		var fwd := global_transform.basis.z
		if player != null and player.has_method("get_aim_direction"):
			fwd = player.call("get_aim_direction")
		sandbox_physics_ref.chemistry.apply_wind_gust(origin, fwd, radius + 2.0, force, self)
	return affected


func trigger_roar_intimidate() -> int:
	## Stage 2+ Dragon Roar: intimidates nearby civilians & fleeing witnesses (dropping their crime report!).
	## Stage 3-4 also intimidates armed Watchmen!
	if stage < 2:
		return 0
	SoundManager.play_dragon_cry()
	var rad := 9.0 + float(stage) * 3.0
	_spawn_ring_vfx(global_position + Vector3(0.0, 0.85, 0.0), 0.6, rad * 0.7, 0.45, Color(1.0, 0.72, 0.18, 0.72))
	var scared := 0
	for npc in npcs_ref:
		if not is_instance_valid(npc) or not (npc is Node3D):
			continue
		if (npc as Node3D).global_position.distance_to(global_position) <= rad:
			if npc.has_method("on_dragon_intimidated") and bool(npc.call("on_dragon_intimidated", global_position, stage)):
				scared += 1
	if sandbox_physics_ref != null and "bus" in sandbox_physics_ref and sandbox_physics_ref.bus != null:
		sandbox_physics_ref.bus.emit_world_event("DRAGON_ROAR", global_position, rad, self, {"stage": stage, "scared": scared})
	return scared


func trigger_tactical_command() -> String:
	var ref_pos: Vector3 = player.global_position if player != null else global_position
	# 1. Stage 1: Lockup Cell Key-Fetch OR Culvert/Vent crawl & door unbolt!
	if stage == 1:
		# 1a. If imprisoned in Lockup Cell, Stage-1 Hatchling slips through the bars to grab the cell key!
		if GameState.is_imprisoned and sandbox_physics_ref != null and "crime_mgr_ref" in sandbox_physics_ref and sandbox_physics_ref.crime_mgr_ref != null:
			var cm = sandbox_physics_ref.crime_mgr_ref
			if cm.has_method("grant_lockup_cell_key"):
				cm.call("grant_lockup_cell_key", "dragon_stage1_vent")
				SoundManager.play_hatch_chirp()
				culvert_crawled.emit("lockup_cell_bars")
				return "lockup_key"
		# 1b. Unbolt nearby locked doors that have an adjacent vent!
		if sandbox_physics_ref != null and "bus" in sandbox_physics_ref and sandbox_physics_ref.bus != null:
			for d in sandbox_physics_ref.bus.lockable_doors:
				if is_instance_valid(d) and "is_locked" in d and bool(d.get("is_locked")):
					var vp: Vector3 = d.get("vent_pos") if "vent_pos" in d else Vector3.INF
					if vp != Vector3.INF and minf(ref_pos.distance_to(vp), global_position.distance_to(vp)) <= 6.5:
						if d.has_method("unlock_door"):
							d.call("unlock_door", "dragon_stage1_vent")
							SoundManager.play_hatch_chirp()
							culvert_crawled.emit(str(d.name))
							return "vent_unbolt"
		var best_c: Dictionary = {}
		var best_cd := 6.5
		for c in culverts_ref:
			if bool(c.get("unbolted", false)):
				continue
			var entry_pt: Vector3 = c.get("entry", Vector3.ZERO)
			var d := minf(ref_pos.distance_to(entry_pt), global_position.distance_to(entry_pt))
			if d <= best_cd:
				best_cd = d
				best_c = c
		if not best_c.is_empty():
			var cid := str(best_c.get("id", "culvert"))
			var entry_pt: Vector3 = best_c.get("entry", global_position)
			var exit_pt: Vector3 = best_c.get("exit", entry_pt + Vector3(0.0, 0.0, 2.5))
			best_c["unbolted"] = true
			if posture == "sling":
				posture = "assist"
				GameState.dragon_posture = posture
				_set_wings_visible(true)
			_culvert_anim = {
				"from": entry_pt,
				"to": exit_pt,
				"elapsed": 0.0,
				"duration": 1.1,
			}
			global_position = entry_pt
			var cb = best_c.get("on_unbolt", Callable())
			if cb is Callable and (cb as Callable).is_valid():
				(cb as Callable).call()
			SoundManager.play_hatch_chirp()
			culvert_crawled.emit(cid)
			return "culvert"

	# 2. Stage 2+: Roar-Intimidate fleeing witnesses OR Pin-tackle nearest hostile/watch/inquisitor NPC
	elif stage >= 2:
		var has_fleeing_witness := false
		for npc in npcs_ref:
			if is_instance_valid(npc) and npc is Node3D and "state" in npc:
				if int(npc.get("state")) == Village3DNpcAI.State.FLEE_TO_WATCH and (npc as Node3D).global_position.distance_to(global_position) <= 16.0:
					has_fleeing_witness = true
					break
		if has_fleeing_witness and trigger_roar_intimidate() > 0:
			return "roar_intimidate"
		var best_npc = null
		var best_nd := 14.5
		for npc in npcs_ref:
			if not is_instance_valid(npc):
				continue
			if npc.has_method("is_unconscious") and npc.is_unconscious():
				continue
			var is_target: bool = (npc.get("is_watchman") == true) or (npc.get("is_hostile") == true) or (npc.get("is_inquisitor") == true)
			if not is_target and npc.has_method("is_hostile"):
				is_target = bool(npc.is_hostile())
			if not is_target:
				var n_lower := (str(npc.name) + " " + str(npc.get("role"))).to_lower()
				if n_lower.find("watch") != -1 or n_lower.find("inquisit") != -1 or n_lower.find("guard") != -1 or n_lower.find("hostile") != -1:
					is_target = true
			if not is_target:
				continue
			var d := minf(global_position.distance_to(npc.global_position), ref_pos.distance_to(npc.global_position))
			if d <= best_nd:
				best_nd = d
				best_npc = npc
		if best_npc != null:
			_tackle_anim = {
				"from": global_position,
				"target": best_npc,
				"elapsed": 0.0,
				"duration": 0.38,
			}
			if best_npc.has_method("apply_pin_tackle"):
				best_npc.apply_pin_tackle(4.5)
			SoundManager.play_dragon_cry()
			dragon_tackled_npc.emit(best_npc)
			return "tackle"

	# 3. Fallback (any stage): Gold-Sense Pulse
	_spawn_ring_vfx(global_position + Vector3(0.0, 0.45, 0.0), 0.5, 22.0, 0.8, Color(0.98, 0.78, 0.18, 0.75))
	if sandbox_physics_ref != null and sandbox_physics_ref.has_method("pulse_gold_sense"):
		sandbox_physics_ref.pulse_gold_sense(global_position, 22.0)
	if SoundManager != null and SoundManager.has_method("play_gold_sense"):
		SoundManager.play_gold_sense()
	elif SoundManager != null and SoundManager.has_method("play_blip"):
		SoundManager.play_blip(1.55)
	gold_sense_pulsed.emit(global_position, 22.0)
	return "gold_sense"


func toggle_airlift_grab() -> String:
	if airlift_target != null and is_instance_valid(airlift_target):
		var released := airlift_target
		airlift_target = null
		airlift_body = null
		if released is RigidBody3D:
			(released as RigidBody3D).gravity_scale = 1.0
		released.set_meta("airlifted", false)
		return "released"
	airlift_target = null
	airlift_body = null
	if stage < 3:
		return ""
	var grab_pt := global_position + Vector3(0.0, -0.35 * _cur_scale, 0.0)
	var best: Node3D = null
	var best_d := 7.5
	# Stage 4 Awakened Golden Dragon unlocks HEAVY BOAT & BARGE AIRLIFTING!
	var best_boat_rec: Dictionary = {}
	if stage >= 4 and sandbox_physics_ref != null and "bus" in sandbox_physics_ref and sandbox_physics_ref.bus != null:
		for b in sandbox_physics_ref.bus.boats:
			var bn = b.get("node", null)
			if is_instance_valid(bn) and bn is Node3D:
				var bd := (bn as Node3D).global_position.distance_to(grab_pt)
				if bd < best_d + 2.0:
					best_d = bd
					best = bn as Node3D
					best_boat_rec = b
	for prop in props_ref:
		if not is_instance_valid(prop) or bool(prop.get_meta("_shattered", false)):
			continue
		var wt := int(prop.get_meta("weight_tier", 2))
		if wt > stage:
			continue
		var d := prop.global_position.distance_to(grab_pt)
		if d < best_d:
			best_d = d
			best = prop
	for animal in livestock_ref:
		if not is_instance_valid(animal) or not (animal is Node3D):
			continue
		var d := (animal as Node3D).global_position.distance_to(grab_pt)
		if d < best_d:
			best_d = d
			best = animal as Node3D
	# Stage 3+ can airlift ANY non-story NPC (even live watchmen!) or unconscious NPCs!
	for npc in npcs_ref:
		if not is_instance_valid(npc) or not (npc is Node3D):
			continue
		if "story_protected" in npc and bool(npc.get("story_protected")):
			continue
		var d := (npc as Node3D).global_position.distance_to(grab_pt)
		if d < best_d:
			best_d = d
			best = npc as Node3D
	if best != null:
		if not best_boat_rec.is_empty() and best_boat_rec.get("node") == best:
			best_boat_rec["moored"] = false
			var rmesh = best_boat_rec.get("rope_mesh", null)
			if is_instance_valid(rmesh):
				(rmesh as Node3D).visible = false
		airlift_target = best
		if best is RigidBody3D:
			airlift_body = best as RigidBody3D
			airlift_body.gravity_scale = 0.0
		best.set_meta("airlifted", true)
		SoundManager.play_wing_beat(stage >= 3, stage)
		return "grabbed:" + str(best.name)
	return ""


func get_stage_label() -> String:
	return STAGE_NAMES.get(stage, "Stage 2")


func fire_flame_breath() -> void:
	if _flame_cooldown > 0.0 or player == null:
		return
	_flame_cooldown = 0.65
	_flame_timer = 0.42 if stage == 1 else (0.50 if stage == 2 else 0.62)

	var flame_range := 6.5 if stage == 1 else (10.5 if stage == 2 else 15.5)
	var ignite_radius := 2.2 if stage == 1 else (2.8 if stage == 2 else 3.8)

	var aim_pt: Vector3 = player.get_aim_point(flame_range)
	var mouth_origin := global_position + (global_transform.basis.z * (0.90 * _cur_scale)) + Vector3(0.0, 1.24 * _cur_scale, 0.0)
	var dir: Vector3 = (aim_pt - mouth_origin).normalized()
	if dir.length_squared() < 0.01:
		dir = player.get_aim_direction()

	rotation.y = atan2(dir.x, dir.z)
	_play_anim("FlameBreath", 0.08, 1.15, true)
	_flame_particles.global_position = mouth_origin
	_flame_particles.direction = Vector3(0.0, 0.0, 1.0)
	_flame_particles.initial_velocity_min = 7.5 if stage == 1 else (11.5 if stage == 2 else 15.5)
	_flame_particles.initial_velocity_max = 11.0 if stage == 1 else (16.5 if stage == 2 else 22.0)
	_flame_particles.spread = 11.0 if stage == 1 else (16.0 if stage == 2 else 24.0)
	_flame_particles.emitting = true
	_flame_light.global_position = mouth_origin + dir * minf(2.4, flame_range * 0.4)
	_flame_light.light_energy = 3.6 if stage == 1 else (5.5 if stage == 2 else 7.2)

	SoundManager.play_dragon_fire(stage)

	var impact_pos: Vector3 = mouth_origin + dir * minf(flame_range, mouth_origin.distance_to(aim_pt))
	var exploded := 0

	if sandbox_physics_ref != null and sandbox_physics_ref.has_method("ignite_sphere"):
		sandbox_physics_ref.ignite_sphere(impact_pos, ignite_radius, stage)
		for p in props_ref:
			if not is_instance_valid(p):
				continue
			var pname := str(p.name).to_lower()
			if (bool(p.get_meta("explosive", false)) or pname.find("keg") != -1 or pname.find("powder") != -1) and p.global_position.distance_to(impact_pos) <= ignite_radius:
				exploded += 1
	else:
		# Fallback ignition & explosive powder kegs along flame cone when no SandboxPhysics3D is attached
		var blast_centers: Array[Vector3] = []
		for p in props_ref:
			if not is_instance_valid(p):
				continue
			var to_p := p.global_position + Vector3(0, 0.35, 0) - mouth_origin
			var dist := to_p.length()
			if dist > flame_range:
				continue
			if dir.dot(to_p.normalized()) > 0.72 or dist < ignite_radius:
				if bool(p.get_meta("explosive", false)):
					exploded += 1
					blast_centers.append(p.global_position)
					_detonate_keg(p)
				else:
					_ignite_prop(p)

		for bc in blast_centers:
			_apply_radial_blast(bc, 7.5, 420.0)

	# Alert NPCs near flame impact
	for npc in npcs_ref:
		if is_instance_valid(npc) and npc.has_method("on_disturbance"):
			npc.on_disturbance(impact_pos, "dragon_fire", 1.0, player.global_position)

	dragon_flame_fired.emit(impact_pos, exploded)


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
	SoundManager.play_explosion_keg()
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
	if active and stage < 3:
		# Mounted dragon flight & riding unlocks at Stage 3 (Young Drake)!
		return
	is_mounted = active
	if active:
		force_sky_orbit = false
		if posture == "sling":
			posture = "assist"
			GameState.dragon_posture = posture
			_set_wings_visible(true)
		_vel = Vector3.ZERO
	if not active:
		_mounted_sprint = false
		if SoundManager != null:
			SoundManager.set_flight_wind_intensity(0.0, 0.0, false)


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
		if (takeoff_pressed or ascend) and _ward_disrupt_t <= 0.0:
			move_mode = MoveMode.FLYING
			_vel.y = 7.2
			_wing_flap_cd = 0.28
			SoundManager.play_wing_beat(stage >= 3, stage)
			_emit_downdraft_pulse(1.22, 17.5, 3.6, 11.5 + float(stage) * 3.0)
		else:
			if SoundManager != null:
				SoundManager.set_flight_wind_intensity(0.0, 0.0, false)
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

			global_position.x = clampf(global_position.x + step_xz.x, -flight_half_extent, flight_half_extent)
			global_position.z = clampf(global_position.z + step_xz.z, -flight_half_extent, flight_half_extent)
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
			if h_spd > 0.85 and _dragon_step_cd <= 0.0:
				SoundManager.play_dragon_step(stage, h_spd > 6.5)
				_dragon_step_cd = 0.24 if h_spd > 6.5 else 0.40
			_prev_move_mode = MoveMode.GROUND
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

	global_position.x = clampf(global_position.x + move_step.x, -flight_half_extent, flight_half_extent)
	global_position.z = clampf(global_position.z + move_step.z, -flight_half_extent, flight_half_extent)
	global_position.y = clampf(global_position.y + move_step.y, -0.2, 68.0)

	var floor_y := _sample_ground_y(global_position)
	if global_position.y <= floor_y + 0.05:
		global_position.y = floor_y
		if descend or _vel.y < -0.5:
			move_mode = MoveMode.GROUND
			_grounded_y = floor_y
			_vel.y = 0.0
			SoundManager.play_dragon_land(stage)
			SoundManager.set_flight_wind_intensity(0.0, 0.0, false)
			_emit_downdraft_pulse(1.38, 19.0, 4.0, 12.5 + float(stage) * 3.4)
	elif global_position.y - floor_y < 0.75 and descend and _vel.y < -1.0:
		move_mode = MoveMode.GROUND
		_grounded_y = floor_y
		global_position.y = floor_y
		_vel.y = 0.0
		SoundManager.play_dragon_land(stage)
		SoundManager.set_flight_wind_intensity(0.0, 0.0, false)
		_emit_downdraft_pulse(1.38, 19.0, 4.0, 12.5 + float(stage) * 3.4)

	var ah_spd := Vector2(_vel.x, _vel.z).length()
	if move_mode == MoveMode.FLYING and SoundManager != null:
		var spd_ratio := clampf(ah_spd / 18.5, 0.0, 1.0)
		var is_diving := _vel.y < -3.5
		SoundManager.set_flight_wind_intensity(clampf(0.28 + spd_ratio * 0.72, 0.0, 1.0), spd_ratio, is_diving)
		if is_diving and sprint:
			SoundManager.play_sonic_dive_whoosh(stage >= 3)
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
	_step_wingbeat_audio(delta, true, ah_spd)
	_prev_move_mode = move_mode


func _step_wingbeat_audio(delta: float, mounted: bool, horiz_speed: float) -> void:
	if SoundManager == null or move_mode != MoveMode.FLYING:
		_prev_anim_cycle_pos = -1.0
		return
	# Silent during smooth soaring glide (wind rush carries the feel)
	if _cur_anim == "FlyGlide":
		_prev_anim_cycle_pos = -1.0
		return
	var triggered := false
	if _anim_player != null and (_cur_anim == "FlyFast" or _cur_anim == "FlyHover") and _anim_player.has_animation(_cur_anim):
		var anim_len := maxf(0.15, _anim_player.current_animation_length)
		var norm_pos := fmod(maxf(0.0, _anim_player.current_animation_position), anim_len) / anim_len
		# Downstroke power peak around 0.28 of the flap cycle
		if _prev_anim_cycle_pos >= 0.0:
			if (_prev_anim_cycle_pos < 0.28 and norm_pos >= 0.28) or (norm_pos < _prev_anim_cycle_pos and norm_pos >= 0.28):
				triggered = true
		_prev_anim_cycle_pos = norm_pos
	else:
		# Fallback rhythmic cadence when no AnimationPlayer clip is active
		var beat_period := 0.56 if stage == 1 else (0.74 if stage == 2 else (0.94 if stage == 3 else 1.12))
		if horiz_speed > 8.0:
			beat_period *= 0.80
		if _wing_flap_cd <= 0.0:
			triggered = true
			_wing_flap_cd = beat_period
	if triggered and _wing_flap_cd <= 0.0:
		var min_cd := 0.34 if stage == 1 else (0.48 if stage == 2 else 0.64)
		_wing_flap_cd = min_cd
		var agl_beat := maxf(0.0, global_position.y - _sample_ground_y(global_position))
		if agl_beat < 18.0:
			var alt_w := clampf(1.0 - agl_beat / 18.0, 0.0, 1.0)
			var beat_str := (0.68 + float(stage) * 0.16) * alt_w
			_emit_downdraft_pulse(beat_str, 15.5 + float(stage) * 1.4, 3.0 + float(stage) * 0.35, 10.0 + float(stage) * 2.6)
		if mounted:
			SoundManager.play_wing_beat(stage >= 3 or _mounted_sprint, stage)
		else:
			var dist := global_position.distance_to(player.global_position) if player != null else 0.0
			if dist <= 32.0:
				var bank := "sfx_dragon_wing_heavy" if stage >= 3 else "sfx_wing_beat"
				var pitch := 1.18 if stage <= 1 else (1.0 if stage == 2 else (0.88 if stage == 3 else 0.78))
				var vol := -3.5 if stage >= 2 else -7.5
				SoundManager.play_sfx_3d(bank, global_position, self, vol, 36.0, pitch)


func _step_transient_vfx(delta: float) -> void:
	if not _ring_vfx.is_empty():
		var keep_rings: Array[Dictionary] = []
		for r in _ring_vfx:
			var mi: MeshInstance3D = r["node"]
			if not is_instance_valid(mi):
				continue
			r["elapsed"] = float(r["elapsed"]) + delta
			var u := clampf(float(r["elapsed"]) / float(r["duration"]), 0.0, 1.0)
			if u >= 1.0:
				mi.queue_free()
			else:
				var cur_r := lerpf(float(r["start_r"]), float(r["end_r"]), 1.0 - pow(1.0 - u, 2.0))
				mi.scale = Vector3(cur_r, 0.28, cur_r)
				var mat: StandardMaterial3D = r["mat"]
				mat.albedo_color.a = float(r["base_alpha"]) * (1.0 - u)
				keep_rings.append(r)
		_ring_vfx = keep_rings
	if not _temp_vfx.is_empty():
		var keep_tmp: Array[Dictionary] = []
		for tv in _temp_vfx:
			tv["life"] = float(tv["life"]) - delta
			var n: Node = tv["node"]
			if float(tv["life"]) <= 0.0:
				if is_instance_valid(n):
					n.queue_free()
			elif is_instance_valid(n):
				keep_tmp.append(tv)
		_temp_vfx = keep_tmp


func _emit_downdraft_pulse(strength: float, speed: float, width: float, max_r: float) -> void:
	var gy := _sample_ground_y(global_position)
	_downdraft_origin = Vector3(global_position.x, gy, global_position.z)
	_downdraft_intensity = maxf(_downdraft_intensity * 0.45, strength)
	_downdraft_ring_r = 0.6
	_downdraft_ring_speed = speed
	_downdraft_ring_width = width
	_downdraft_max_r = max_r


func _step_downdraft(delta: float) -> void:
	if _downdraft_intensity > 0.002:
		_downdraft_ring_r += _downdraft_ring_speed * delta
		var progress := clampf(_downdraft_ring_r / maxf(_downdraft_max_r, 1.0), 0.0, 1.0)
		_downdraft_intensity = maxf(0.0, _downdraft_intensity - delta * (1.15 + progress * 1.65))
		if progress >= 1.0:
			_downdraft_intensity = 0.0

	var target_wash := 0.0
	if move_mode == MoveMode.FLYING and _cur_anim != "FlyGlide":
		var gy := _sample_ground_y(global_position)
		var agl := maxf(0.0, global_position.y - gy)
		if agl < 14.0:
			var alt_w := clampf(1.0 - agl / 14.0, 0.0, 1.0)
			target_wash = alt_w * (0.42 + float(stage) * 0.16)
			if _downdraft_intensity <= 0.05:
				_downdraft_origin = Vector3(global_position.x, gy, global_position.z)
				_downdraft_max_r = maxf(_downdraft_max_r, 9.5 + float(stage) * 2.5)
	_downdraft_hover_wash = lerpf(_downdraft_hover_wash, target_wash, minf(1.0, delta * 5.5))


func get_downdraft_state() -> Dictionary:
	return {
		"origin": _downdraft_origin,
		"max_radius": _downdraft_max_r,
		"intensity": _downdraft_intensity,
		"ring_radius": _downdraft_ring_r,
		"ring_width": _downdraft_ring_width,
		"hover_wash": _downdraft_hover_wash,
	}


func _process(delta: float) -> void:
	_ward_disrupt_t = maxf(0.0, _ward_disrupt_t - delta)
	_step_transient_vfx(delta)
	_step_downdraft(delta)
	if player == null:
		return

	_flame_cooldown = maxf(0.0, _flame_cooldown - delta)
	_gust_cd = maxf(0.0, _gust_cd - delta)
	_wing_flap_cd = maxf(0.0, _wing_flap_cd - delta)
	_dragon_step_cd = maxf(0.0, _dragon_step_cd - delta)
	if _eat_timer > 0.0:
		_eat_timer = maxf(0.0, _eat_timer - delta)
		if visual_root != null:
			visual_root.position.y = absf(sin(_eat_timer * 18.0)) * 0.22
	elif visual_root != null and visual_root.position.y != 0.0:
		visual_root.position.y = lerpf(visual_root.position.y, 0.0, minf(1.0, delta * 12.0))

	if airlift_target != null and is_instance_valid(airlift_target):
		var target_hold := global_position + Vector3(0.0, -0.55 * _cur_scale, 0.0)
		airlift_target.global_position = airlift_target.global_position.lerp(target_hold, minf(1.0, delta * 14.0))
		if airlift_target is RigidBody3D:
			(airlift_target as RigidBody3D).linear_velocity = Vector3.ZERO
		elif airlift_target is CharacterBody3D:
			(airlift_target as CharacterBody3D).velocity = Vector3.ZERO
	elif airlift_target != null:
		airlift_target = null
		airlift_body = null

	if _flame_timer > 0.0:
		_flame_timer -= delta
		if _flame_timer <= 0.0:
			_flame_particles.emitting = false
			_flame_light.light_energy = 0.0
	else:
		_flame_light.light_energy = lerpf(_flame_light.light_energy, 0.0, minf(1.0, delta * 12.0))

	# Smooth size-shift spring (sling posture tucks dragon smaller onto boy's cloak)
	var target_s := 0.26 if (posture == "sling" and not is_mounted) else float(STAGE_SCALES[stage])
	_cur_scale = lerpf(_cur_scale, target_s, minf(1.0, delta * 6.5))
	scale = Vector3.ONE * _cur_scale

	if is_mounted:
		# Movement & animation are driven directly by Village3DPlayer via control_mounted()!
		return

	# Culvert crawl animation (Stage 1 [V])
	if not _culvert_anim.is_empty():
		_culvert_anim["elapsed"] = float(_culvert_anim["elapsed"]) + delta
		var u := clampf(float(_culvert_anim["elapsed"]) / float(_culvert_anim["duration"]), 0.0, 1.0)
		var from_pt: Vector3 = _culvert_anim["from"]
		var to_pt: Vector3 = _culvert_anim["to"]
		global_position = from_pt.lerp(to_pt, u)
		var cdir := Vector3(to_pt.x - from_pt.x, 0.0, to_pt.z - from_pt.z)
		if cdir.length_squared() > 0.001:
			rotation.y = atan2(cdir.x, cdir.z)
		if _anim_player != null:
			_play_anim("GroundWalk", 0.10, 1.8)
		if u >= 1.0:
			_culvert_anim.clear()
		return

	# Pin-tackle lunge animation (Stage 2+ [V])
	if not _tackle_anim.is_empty():
		_tackle_anim["elapsed"] = float(_tackle_anim["elapsed"]) + delta
		var u := clampf(float(_tackle_anim["elapsed"]) / float(_tackle_anim["duration"]), 0.0, 1.0)
		var from_pt: Vector3 = _tackle_anim["from"]
		var t_node = _tackle_anim["target"]
		var to_pt: Vector3 = t_node.global_position if is_instance_valid(t_node) else from_pt
		var arc_y := sin(u * PI) * 1.15
		global_position = from_pt.lerp(to_pt, u) + Vector3(0.0, arc_y, 0.0)
		var tdir := Vector3(to_pt.x - from_pt.x, 0.0, to_pt.z - from_pt.z)
		if tdir.length_squared() > 0.001:
			rotation.y = atan2(tdir.x, tdir.z)
		if _anim_player != null:
			_play_anim("FlyFast", 0.08, 1.5)
		if u >= 1.0:
			_tackle_anim.clear()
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

	# Sling posture: tucked snugly onto the boy's shoulder / back cloak
	if posture == "sling":
		move_mode = MoveMode.GROUND
		_vel = Vector3.ZERO
		var sling_spot := p_pos + Vector3(0.0, 1.24, 0.0) - p_fwd * 0.24 + p_left * 0.22
		global_position = global_position.lerp(sling_spot, minf(1.0, delta * 18.0))
		rotation.y = lerp_angle(rotation.y, atan2(p_fwd.x, p_fwd.z), minf(1.0, delta * 12.0))
		_bank_roll = lerpf(_bank_roll, 0.0, minf(1.0, delta * 10.0))
		_pitch_tilt = lerpf(_pitch_tilt, 0.0, minf(1.0, delta * 10.0))
		visual_root.rotation.z = _bank_roll
		visual_root.rotation.x = _pitch_tilt
		if _anim_player != null:
			_play_anim("GroundIdle", 0.22, 0.65)
		return

	# Stay posture: perch & wait at current spot or nearest perch point
	if posture == "stay":
		move_mode = MoveMode.GROUND
		var to_anchor := _stay_anchor - global_position
		if to_anchor.length() > 0.35:
			global_position = global_position.lerp(_stay_anchor, minf(1.0, delta * 5.0))
		_vel = Vector3.ZERO
		var look_p := Vector3(p_pos.x - global_position.x, 0.0, p_pos.z - global_position.z)
		if look_p.length_squared() > 0.01 and _flame_timer <= 0.0:
			rotation.y = lerp_angle(rotation.y, atan2(look_p.x, look_p.z), minf(1.0, delta * 4.5))
		_bank_roll = lerpf(_bank_roll, 0.0, minf(1.0, delta * 8.0))
		_pitch_tilt = lerpf(_pitch_tilt, 0.0, minf(1.0, delta * 8.0))
		visual_root.rotation.z = _bank_roll
		visual_root.rotation.x = _pitch_tilt
		if _anim_player != null:
			if _flame_timer > 0.0:
				_play_anim("FlameBreath", 0.08, 1.10)
			else:
				_play_anim("GroundIdle", 0.28, 0.85)
		return

	var follow_radius := 1.65 if stage == 1 else (2.35 if stage == 2 else 3.35)
	var to_player_xz := Vector3(p_pos.x - global_position.x, 0.0, p_pos.z - global_position.z)
	var dist_player := to_player_xz.length()
	var p_speed := Vector2(player.velocity.x, player.velocity.z).length()

	# Natural companion state transitions: walk on ground beside player, take flight when sprinting far or crossing obstacles!
	var over_canal := _is_over_water(global_position)
	if move_mode == MoveMode.GROUND:
		if stage >= 2 and (force_sky_orbit or dist_player > 7.8 or over_canal or absf(p_pos.y - global_position.y) > 1.5):
			move_mode = MoveMode.FLYING
			if _prev_move_mode == MoveMode.GROUND and dist_player < 26.0:
				_wing_flap_cd = 0.35
				SoundManager.play_sfx_3d("sfx_dragon_wing_heavy" if stage >= 3 else "sfx_wing_beat", global_position, self, -4.0, 32.0, 1.12 if stage == 1 else (0.98 if stage == 2 else 0.86))
				_emit_downdraft_pulse(0.95 + float(stage) * 0.14, 16.5, 3.2, 10.5 + float(stage) * 2.6)
	else:
		if not force_sky_orbit and dist_player < follow_radius + 1.1 and p_speed < 3.6 and not over_canal and global_position.y < 2.2:
			move_mode = MoveMode.GROUND
			if _prev_move_mode == MoveMode.FLYING and dist_player < 22.0:
				SoundManager.play_sfx_3d("sfx_dragon_land", global_position, self, -6.0, 26.0, 1.15 if stage == 1 else (1.0 if stage == 2 else 0.86))
				_emit_downdraft_pulse(1.10 + float(stage) * 0.15, 17.5, 3.6, 11.5 + float(stage) * 2.8)
	_prev_move_mode = move_mode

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
			_step_wingbeat_audio(delta, false, h_spd)
			return

	# Legacy fallback if non-rigged model is loaded
	var flap := sin(_flap_t) * 0.52
	if _wing_l: _wing_l.rotation.z = -flap - 0.12
	if _wing_r: _wing_r.rotation.z = flap + 0.12
	if _tail_1: _tail_1.rotation.y = sin(_flap_t * 0.6) * 0.22
	if _tail_2: _tail_2.rotation.y = sin(_flap_t * 0.6 - 0.8) * 0.30
	if _neck_head: _neck_head.rotation.x = sin(_flap_t * 0.75) * 0.08
