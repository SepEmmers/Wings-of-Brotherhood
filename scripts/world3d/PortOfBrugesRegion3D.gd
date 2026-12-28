class_name PortOfBrugesRegion3D
extends "res://scripts/world3d/WorldRegion3D.gd"

## Playable Full-3D Chapter 1: Port of Bruges & The Missing Night (Book I — Smoke Over Flanders).
## Canonical beats:
##   1.1 Arrival aboard merchant cog De Zwaan & Clove Hitch mooring + Salt-Herring Crate delivery
##   1.2 Bruges Harbor Errands (Clara at Ropewalk, Baker Pieter, Church Inquisitor, Noticeboard, Brass Shuttle)
##   1.3 Evening at Uncle Willem & Clara's walk-in cottage (GTA PushDoor3D, warm hearth, supper, sleep)
##   1.4 Misty Dawn missing Clara, Torn Dragon-Leather Strap clue, Dawn Watchman patrols & Brotherhood Ambush (*Virelai*)

const AssetLoaderScript := preload("res://scripts/village3d/Village3DAssetLoader.gd")
const BrugesBuilderScript := preload("res://scripts/world3d/PortOfBrugesBuilder3D.gd")
const PlayerScript := preload("res://scripts/village3d/Village3DPlayer.gd")
const NpcAIScript := preload("res://scripts/village3d/Village3DNpcAI.gd")
const DroneCamScript := preload("res://scripts/village3d/Village3DDroneCamera.gd")
const RageBridgeScript := preload("res://scripts/village3d/Village3DRageBridge.gd")
const InteriorMgrScript := preload("res://scripts/world3d/InteriorManager3D.gd")
const SandboxPhysicsScript := preload("res://scripts/world3d/SandboxPhysics3D.gd")
const WorldClock3DScript := preload("res://scripts/world3d/WorldClock3D.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")
const BurnoutDialogueDataScript := preload("res://scripts/data/BurnoutDialogueData.gd")
const NavMeshBuilderScript := preload("res://scripts/world3d/NavMeshBuilder3D.gd")
const SystemicPackScript := preload("res://scripts/world3d/SystemicRegionPack3D.gd")
const DiegeticPromptScript := preload("res://scripts/world3d/DiegeticPrompt3D.gd")
const BorderPortalScript := preload("res://scripts/world3d/BorderPortal3D.gd")

const CLEAT_POS := Vector3(-14.45, 1.38, 2.0)
const BOLLARD_POS := Vector3(-10.85, 0.85, 2.0)
const NOTICEBOARD_POS := Vector3(-5.2, 1.2, -7.2)
const SHUTTLE_POUCH_POS := Vector3(-14.2, -0.32, -5.2)
const PULPIT_POS := Vector3(9.5, 0.0, -2.5)
const COTTAGE_POS := Vector3(24.0, 0.0, 16.0)
const BED_POS := Vector3(25.2, 0.56, 13.8)
const KNOT_CLUE_POS := Vector3(21.6, 0.66, 16.0)
const BARGE_PORTAL_POS := Vector3(-9.8, 0.0, 18.0)

var asset_loader
var world_builder
var rage_bridge
var interior_mgr = null
var sandbox_physics = null
var nav_region: NavigationRegion3D = null
var systemic_pack = null
var diegetic_prompts = null
var barge_portal = null

var npcs: Array = []
var watchmen: Array = []
var dawn_watchmen: Array = []

var npc_hendrick = null
var npc_vos = null
var npc_clara_rope = null
var npc_clara_home = null
var npc_baker = null
var npc_herald = null
var npc_jan = null
var npc_piet = null
var npc_willem = null
var npc_anna = null
var npc_rider_l = null
var npc_rider_r = null
var virelai_node: Node3D = null
var _virelai_anim: AnimationPlayer = null
var _dawn_cones: Array[MeshInstance3D] = []

# Subtle bottom-center diegetic interact prompt pill (keybinds stay in HUD, never in dialogue!)
var _prompt_layer: CanvasLayer = null
var _prompt_panel: PanelContainer = null
var _prompt_lbl: Label = null
var _nearest_interact: Dictionary = {}

# Cutscene state
var _ship_intro_active: bool = false
var _ship_intro_t: float = 0.0
var _sleep_active: bool = false
var _sleep_t: float = 0.0
var _sleep_stage: int = 0
var _ambush_active: bool = false
var _ambush_stage: int = 0
var _ambush_t: float = 0.0
var _controls_enabled: bool = true
var _last_status: String = ""
var _in_cottage_last: bool = false


func _init() -> void:
	region_id = "port_of_bruges"
	region_display_name = WorldAtlas3DScript.get_region_name(region_id)
	var meta: Dictionary = WorldAtlas3DScript.get_region(region_id)
	world_origin = meta.get("world_origin", Vector3(260.0, 0.0, 380.0))
	name = "PortOfBrugesRegion3D"


func enter_region(main_director, opts: Dictionary = {}) -> void:
	super.enter_region(main_director, opts)

	asset_loader = AssetLoaderScript.new()
	world_builder = BrugesBuilderScript.new()
	world_builder.build(self, asset_loader)

	rage_bridge = RageBridgeScript.new()
	_register_bruges_ledges()

	player = PlayerScript.new()
	player.rage_bridge = rage_bridge
	player.water_check_cb = func(pos: Vector3) -> bool:
		return pos.x < -12.05 and pos.y < -0.41
	player.surface_check_cb = Callable(world_builder, "sample_surface_type")
	player.setup(asset_loader, Vector3(-16.8, 0.85, 5.2))
	player.set_camera_angles(deg_to_rad(-18.0), -0.22)
	add_child(player)
	player.disturbance_created.connect(_on_disturbance_created)
	player.prop_grab_changed.connect(_on_prop_grab_changed)

	drone_cam = DroneCamScript.new()
	add_child(drone_cam)
	drone_cam.teleport_player_requested.connect(_on_drone_teleport_player)

	# Wire Uncle Willem & Clara's Walk-In Cottage via shared InteriorManager3D
	interior_mgr = InteriorMgrScript.new()
	add_child(interior_mgr)
	interior_mgr.build_custom_interiors(world_builder, [
		{
			"id": "willem_cottage",
			"label": "Uncle Willem's Cottage",
			"building_pos": [COTTAGE_POS.x, COTTAGE_POS.z],
			"yaw_deg": -90.0,
			"door_local": [0.0, 0.56, 2.74],
			"door_size": [1.24, 2.28],
			"room_size": [7.2, 3.0, 4.8],
			"floor_y_local": 0.56,
			"hearth_local": [1.9, 1.38, -2.15],
		}
	])
	player.interior_mgr_ref = interior_mgr

	sandbox_physics = SandboxPhysicsScript.new()
	add_child(sandbox_physics)
	sandbox_physics.setup(self, player, world_builder, interior_mgr, false)
	player.sandbox_physics_ref = sandbox_physics

	world_clock = WorldClock3DScript.new()
	add_child(world_clock)
	world_clock.setup(world_builder, player)
	world_clock.time_scale_hours_per_sec = 0.0  # Controlled by Chapter 1 story beats
	world_clock.set_time_and_weather(16.8, false)

	_spawn_chapter1_npcs()
	_spawn_ambush_cast_and_virelai()
	player.world_props_ref = world_builder.physics_props
	player.npcs_ref = npcs

	_setup_barge_portal()
	_setup_diegetic_prompts()

	var doors_arr: Array = interior_mgr.push_doors if (interior_mgr != null and "push_doors" in interior_mgr) else []
	for n in npcs:
		if n != null and is_instance_valid(n) and ("push_doors_ref" in n):
			n.push_doors_ref = doors_arr
	nav_region = NavMeshBuilderScript.build_for_region(self, self, {
		"waterline_y": -0.45,
		"half_extent": 60.0,
		"push_doors": doors_arr,
		"cell_size": 0.45,
	})

	systemic_pack = SystemicPackScript.new()
	add_child(systemic_pack)
	systemic_pack.attach_to_region(self, {
		"region_id": region_id,
		"sample_ground_cb": Callable(world_builder, "sample_ground_y") if world_builder != null else Callable(),
		"waterline_y": -0.45,
		"boats": [{"id": "zwin_harbor_skiff", "pos": Vector3(-8.0, -0.45, 14.0), "yaw": 0.4, "is_barge": false}],
		"wall_torches": [{"id": "bruges_quay_torch", "pos": Vector3(6.0, 1.65, 8.0)}],
		"hiding_spots": [{"id": "bruges_dock_barrel", "kind": "barrel", "pos": Vector3(10.0, 0.0, 6.0)}],
		"chemistry_props": [
			{"id": "bruges_oil", "mat": "oil", "pos": Vector3(8.0, 0.0, 9.0)},
			{"id": "bruges_water", "mat": "water", "pos": Vector3(9.5, 0.0, 9.0)},
		],
		"story_protected_names": ["Uncle Willem", "Clara"],
	})

	_build_prompt_hud()

	GameState.current_region_id = region_id
	var beat := str(opts.get("beat", "ch1_ship_arrival"))
	var skip_intro: bool = (opts.get("skip_intro", true) == true)
	var spawn_id := str(opts.get("spawn_id", ""))
	if skip_intro and not spawn_id.is_empty():
		apply_beat("ch1_harbor_errands", true)
		var xf := get_spawn_transform(spawn_id)
		player.global_position = xf.origin
		player.velocity = Vector3.ZERO
	else:
		apply_beat(beat, skip_intro)


func _exit_tree() -> void:
	if _prompt_layer != null and is_instance_valid(_prompt_layer):
		_prompt_layer.queue_free()
	_prompt_layer = null
	world_builder = null
	rage_bridge = null
	interior_mgr = null
	sandbox_physics = null


func _register_bruges_ledges() -> void:
	if rage_bridge == null:
		return
	rage_bridge.clear_ledges()
	var nid := 1
	# Graspable Bruges quay lip along the entire estuary edge (normal -X into water)
	rage_bridge.register_ledge_line(nid, Vector3(-11.98, 0.14, -36.0), Vector3(-11.98, 0.14, 36.0), Vector3(-1.0, 0.0, 0.0), 0.72, 1)
	nid += 1
	# Starboard deck edge so swimmers can climb right up onto De Zwaan if desired
	rage_bridge.register_ledge_line(nid, Vector3(-14.20, 0.68, -2.5), Vector3(-14.20, 0.68, 10.5), Vector3(1.0, 0.0, 0.0), 0.65, 1)


func _build_prompt_hud() -> void:
	_prompt_layer = CanvasLayer.new()
	_prompt_layer.layer = 1
	add_child(_prompt_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -165
	_prompt_panel.offset_right = 165
	_prompt_panel.offset_top = -142
	_prompt_panel.offset_bottom = -108
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.10, 0.86)
	sb.border_color = Color(0.84, 0.66, 0.34, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_prompt_panel.add_theme_stylebox_override("panel", sb)
	_prompt_panel.visible = false

	_prompt_lbl = Label.new()
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 14)
	_prompt_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.72))
	_prompt_panel.add_child(_prompt_lbl)
	_prompt_layer.add_child(_prompt_panel)


func _make_npc(p_name: String, is_w: bool, pos: Vector3, yaw_deg: float, tint: Color, route: Array[Vector3] = [], glb: String = ""):
	var npc = NpcAIScript.new()
	var pts: Array[Vector3] = route.duplicate()
	if pts.is_empty():
		pts.append(pos)
	npc.setup(asset_loader, p_name, is_w, pts, tint, player, glb)
	npc.patrol_enabled = (route.size() > 1)
	add_child(npc)
	npc.global_position = pos
	if npc.visual_root != null:
		npc.visual_root.rotation.y = deg_to_rad(yaw_deg)
	npcs.append(npc)
	if is_w:
		watchmen.append(npc)
	return npc


func _spawn_chapter1_npcs() -> void:
	npc_hendrick = _make_npc("Shipmaster Hendrik", false, Vector3(-16.2, 0.72, 1.2), 18.0, Color.WHITE, [], "char_hendrick_3d")
	npc_vos = _make_npc("Quartermaster Vos", false, Vector3(-2.4, 0.08, -10.8), 16.0, Color.WHITE, [], "char_vos_3d")
	npc_clara_rope = _make_npc("Clara", false, Vector3(17.5, 0.08, -11.4), -12.0, Color.WHITE, [], "char_clara_3d")
	npc_baker = _make_npc("Baker Pieter", false, Vector3(6.2, 0.08, 8.6), 175.0, Color.WHITE, [], "char_baker_3d")
	npc_herald = _make_npc("Church Inquisitor", true, Vector3(8.8, 0.72, -2.5), -90.0, Color.WHITE, [], "char_inquisitor_3d")
	npc_herald.patrol_enabled = false
	npc_jan = _make_npc("Dockhand Jan", false, Vector3(-8.4, 0.08, 12.2), 95.0, Color(0.86, 0.94, 0.84), [], "char_dockhand_3d")
	npc_piet = _make_npc("Dockhand Piet", false, Vector3(-5.8, 0.08, 4.2), 62.0, Color(0.94, 0.88, 0.78), [], "char_dockhand_3d")
	npc_willem = _make_npc("Uncle Willem", false, Vector3(24.6, 0.62, 15.2), -90.0, Color.WHITE, [], "char_willem_3d")
	npc_clara_home = _make_npc("Clara", false, Vector3(24.2, 0.62, 17.1), -120.0, Color.WHITE, [], "char_clara_3d")

	# Dawn Church Watchmen (hidden until SNITCH_TO_CHURCH!) with visible ground lantern sight-cones!
	var w1 = _make_npc("Church Watchman", true, Vector3(2.0, 0.08, 5.2), -90.0, Color(0.22, 0.28, 0.42), [
		Vector3(2.0, 0.08, 5.2), Vector3(13.5, 0.08, 5.2), Vector3(13.5, 0.08, 11.2), Vector3(2.0, 0.08, 11.2)
	])
	var w2 = _make_npc("Church Watchman", true, Vector3(-3.5, 0.08, -2.5), 0.0, Color(0.22, 0.28, 0.42), [
		Vector3(-3.5, 0.08, -2.5), Vector3(-3.5, 0.08, 8.0), Vector3(4.5, 0.08, 8.0), Vector3(4.5, 0.08, -2.5)
	])
	var w3 = _make_npc("Church Watchman", true, Vector3(13.5, 0.08, -8.5), 180.0, Color(0.22, 0.28, 0.42), [
		Vector3(13.5, 0.08, -8.5), Vector3(5.0, 0.08, -8.5), Vector3(5.0, 0.08, -1.5)
	])
	dawn_watchmen = [w1, w2, w3]
	_dawn_cones.clear()
	for w in dawn_watchmen:
		var cone := MeshInstance3D.new()
		cone.name = "watch_lantern_cone_prop"
		var cm := PlaneMesh.new()
		cm.size = Vector2(3.6, 5.6)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(1.0, 0.78, 0.34, 0.24)
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cm.material = cmat
		cone.mesh = cm
		cone.position = Vector3(0.0, 0.08, 2.8)
		if w.visual_root != null:
			w.visual_root.add_child(cone)
		else:
			w.add_child(cone)
		_dawn_cones.append(cone)
	_set_dawn_watchmen_active(false)


func _spawn_ambush_cast_and_virelai() -> void:
	npc_anna = _make_npc("Captain Anna", false, Vector3(6.8, 0.08, -1.8), 42.0, Color.WHITE, [], "char_anna_3d")
	npc_rider_l = _make_npc("Brotherhood Rider", false, Vector3(4.2, 0.08, 0.2), 75.0, Color.WHITE, [], "char_brotherhood_rider_3d")
	npc_rider_r = _make_npc("Brotherhood Rider", false, Vector3(8.0, 0.08, 1.4), -125.0, Color.WHITE, [], "char_brotherhood_rider_3d")
	for a in [npc_anna, npc_rider_l, npc_rider_r]:
		a.patrol_enabled = false
		a.visible = false
		a.set_physics_process(false)

	# Emerald-jade dragon *Virelai* (reuses rigged 37-bone dragon_golden_3d.glb tinted luminous emerald-jade + wing-beat loop!)
	virelai_node = asset_loader.instantiate_glb("dragon_golden_3d")
	virelai_node.name = "VirelaiDragon"
	virelai_node.scale = Vector3.ONE * 1.95
	virelai_node.position = Vector3(12.0, 26.0, -18.0)
	virelai_node.visible = false
	for mi in virelai_node.find_children("*", "MeshInstance3D", true, false):
		var m_inst := mi as MeshInstance3D
		if m_inst.mesh == null:
			continue
		for s in range(m_inst.mesh.get_surface_count()):
			var mat := m_inst.get_active_material(s)
			if mat is StandardMaterial3D:
				var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				var mname := dup.resource_name.to_lower()
				if "gold" in mname or "brass" in mname or "amber" in mname or "eye" in mname:
					dup.albedo_color = Color(0.88, 0.74, 0.30)
					dup.metallic = 0.60
				else:
					dup.albedo_texture = null
					dup.albedo_color = Color(0.11, 0.48, 0.28)
					dup.roughness = 0.38
					dup.emission_enabled = true
					dup.emission = Color(0.03, 0.18, 0.09)
					dup.emission_energy_multiplier = 0.22
				m_inst.set_surface_override_material(s, dup)
	var ap_list := virelai_node.find_children("*", "AnimationPlayer", true, false)
	if not ap_list.is_empty():
		_virelai_anim = ap_list[0] as AnimationPlayer
		for preferred in ["Fly", "Hover", "Glide", "Idle"]:
			if _virelai_anim.has_animation(preferred):
				_virelai_anim.get_animation(preferred).loop_mode = Animation.LOOP_LINEAR
				_virelai_anim.play(preferred)
				break
	add_child(virelai_node)


func _set_dawn_watchmen_active(active: bool) -> void:
	for w in dawn_watchmen:
		if is_instance_valid(w):
			w.visible = active
			w.set_physics_process(active)
			w.collision_layer = 1 if active else 0
	for c in _dawn_cones:
		if is_instance_valid(c):
			c.visible = active


func apply_beat(beat_id: String, skip_intro: bool = false) -> void:
	_ship_intro_active = false
	_sleep_active = false
	_ambush_active = false
	if npc_anna != null:
		for a in [npc_anna, npc_rider_l, npc_rider_r]:
			a.visible = false
	if virelai_node != null:
		virelai_node.visible = false

	match beat_id:
		"ch1_harbor_errands":
			GameState.current_step = GameState.QuestStep.EXPLORE_BRUGES
			GameState.ship_docked = true
			GameState.ship_moored = true
			world_builder.set_ship_arrival_progress(1.0)
			world_builder.set_gangplank_deployed(true)
			world_builder.knot_clue_node.visible = false
			_set_dawn_watchmen_active(false)
			if npc_clara_rope != null: npc_clara_rope.visible = true
			if npc_clara_home != null: npc_clara_home.visible = true
			world_clock.set_time_and_weather(16.8, false)
			player.global_position = Vector3(-8.4, 0.15, 4.0)
			player.velocity = Vector3.ZERO
			player.set_camera_angles(deg_to_rad(-88.0), -0.18)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)
		"ch1_willem_cottage":
			GameState.current_step = GameState.QuestStep.EVENING_HOME
			GameState.ship_docked = true
			GameState.ship_moored = true
			GameState.cargo_delivered = true
			world_builder.set_ship_arrival_progress(1.0)
			world_builder.set_gangplank_deployed(true)
			world_builder.knot_clue_node.visible = false
			_set_dawn_watchmen_active(false)
			if npc_clara_home != null: npc_clara_home.visible = true
			world_clock.set_time_and_weather(19.2, false)
			player.global_position = Vector3(19.4, 0.18, 16.0)
			player.velocity = Vector3.ZERO
			player.set_camera_angles(deg_to_rad(-90.0), -0.16)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)
			SoundManager.set_interior_acoustics(true)
		"ch1_dawn_missing_clara":
			GameState.current_step = GameState.QuestStep.DAWN_MISSING_CLARA
			GameState.ship_docked = true
			GameState.ship_moored = true
			GameState.cargo_delivered = true
			GameState.inspected_knot_clue = false
			world_builder.set_ship_arrival_progress(1.0)
			world_builder.set_gangplank_deployed(true)
			world_builder.knot_clue_node.visible = true
			_set_dawn_watchmen_active(false)
			if npc_clara_rope != null: npc_clara_rope.visible = false
			if npc_clara_home != null: npc_clara_home.visible = false
			var door = interior_mgr.get_door_by_id("willem_cottage") if interior_mgr != null else null
			if door != null:
				door.apply_blast_impulse(door.global_position + Vector3(-1.0, 1.0, 0.0), 8.0)
			world_clock.set_time_and_weather(6.05, false)
			player.global_position = Vector3(23.2, 0.66, 16.0)
			player.velocity = Vector3.ZERO
			player.set_camera_angles(deg_to_rad(90.0), -0.22)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_stealth_night", "amb_dawn_tension", 2.0)
		"ch1_brotherhood_ambush":
			GameState.current_step = GameState.QuestStep.SNITCH_TO_CHURCH
			GameState.ship_docked = true
			GameState.ship_moored = true
			GameState.inspected_knot_clue = true
			world_builder.set_ship_arrival_progress(1.0)
			world_builder.set_gangplank_deployed(true)
			world_builder.knot_clue_node.visible = false
			if npc_clara_rope != null: npc_clara_rope.visible = false
			if npc_clara_home != null: npc_clara_home.visible = false
			_set_dawn_watchmen_active(true)
			world_clock.set_time_and_weather(6.2, false)
			player.global_position = Vector3(6.2, 0.15, 0.8)
			player.velocity = Vector3.ZERO
			player.set_camera_angles(deg_to_rad(15.0), -0.08)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_stealth_night", "amb_dawn_tension", 1.6)
			SoundManager.notify_combat_activity(16.0)
			_trigger_brotherhood_ambush(true)
		_:  # ch1_ship_arrival
			GameState.current_step = GameState.QuestStep.ON_THE_SHIP
			GameState.ship_docked = skip_intro
			GameState.ship_moored = false
			GameState.cargo_delivered = false
			world_builder.knot_clue_node.visible = false
			_set_dawn_watchmen_active(false)
			if npc_clara_rope != null: npc_clara_rope.visible = true
			if npc_clara_home != null: npc_clara_home.visible = true
			world_clock.set_time_and_weather(16.8, false)
			world_builder.set_gangplank_deployed(false)
			if skip_intro:
				world_builder.set_ship_arrival_progress(1.0)
				player.global_position = Vector3(-16.2, 0.82, 4.6)
			else:
				world_builder.set_ship_arrival_progress(0.0)
				player.global_position = Vector3(-16.2, 0.82, -21.4)
				_ship_intro_active = true
				_ship_intro_t = 0.0
			player.velocity = Vector3.ZERO
			player.set_camera_angles(deg_to_rad(-18.0), -0.22)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if player != null and is_instance_valid(player):
		player.input_enabled = enabled
		player.set_physics_process(enabled)
		player.set_process_unhandled_input(enabled)
		player.set_process_input(enabled)


func step_region(delta: float) -> void:
	var t_sec := Time.get_ticks_msec() * 0.001
	if world_builder != null:
		world_builder.update_ambient_motion(t_sec)
	if sandbox_physics != null:
		sandbox_physics.step_physics(delta)
	if interior_mgr != null:
		interior_mgr.step_interiors(delta, player)
		var in_cottage: bool = (interior_mgr.get_inside_zone_id() == "willem_cottage")
		if in_cottage != _in_cottage_last:
			_in_cottage_last = in_cottage
			var is_dawn := GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA
			SoundManager.set_region_music(
				"mus_stealth_night" if is_dawn else "mus_bruges_harbor",
				"amb_dawn_tension" if is_dawn else "amb_harbor",
				2.0
			)

	if npc_hendrick != null and is_instance_valid(npc_hendrick) and world_builder != null and world_builder.de_zwaan_root != null:
		npc_hendrick.global_position = world_builder.de_zwaan_root.global_position + Vector3(0.6, 0.72, -2.8)
	if _ship_intro_active:
		_ship_intro_t += delta
		var prog := clampf(_ship_intro_t / 2.4, 0.0, 1.0)
		var smooth := prog * prog * (3.0 - 2.0 * prog)
		world_builder.set_ship_arrival_progress(smooth)
		if player != null and is_instance_valid(player):
			player.global_position = world_builder.de_zwaan_root.position + Vector3(0.6, 0.82, 0.6)
		if prog >= 1.0:
			_finish_ship_arrival()

	if _sleep_active:
		_step_sleep_cutscene(delta)

	if _ambush_active:
		_step_ambush_virelai(delta)

	# Auto-collect Brass Shuttle Pouch if player swims up to it!
	if not GameState.shuttle_pouch_recovered and player != null and is_instance_valid(player):
		if player.global_position.distance_to(SHUTTLE_POUCH_POS) < 2.2:
			_collect_shuttle_pouch()

	# Auto-advance from ship to Bruges harbor once walking across gangplank
	if GameState.current_step == GameState.QuestStep.ON_THE_SHIP and GameState.ship_moored and player != null:
		if player.global_position.x > -11.4:
			GameState.current_step = GameState.QuestStep.EXPLORE_BRUGES
			GameState.emit_signal("state_updated")

	# Auto-trigger Brotherhood Ambush when slipping toward Church Pulpit during Dawn
	if (
		GameState.current_step == GameState.QuestStep.SNITCH_TO_CHURCH
		and not _ambush_active
		and player != null
		and player.global_position.distance_to(PULPIT_POS) < 6.5
		and (director == null or director.ui == null or not director.ui.is_blocking_gameplay())
	):
		_trigger_brotherhood_ambush(false)

	if diegetic_prompts != null and player != null and is_instance_valid(player):
		diegetic_prompts.step_prompts(delta, player.global_position, not _controls_enabled)

	_update_interact_prompt()


func _finish_ship_arrival() -> void:
	_ship_intro_active = false
	GameState.ship_docked = true
	world_builder.set_ship_arrival_progress(1.0)
	if world_builder.herring_crate != null and is_instance_valid(world_builder.herring_crate):
		world_builder.herring_crate.freeze = false
	SoundManager.play_ship_bell()
	if director != null and director.ui != null:
		director.ui.show_dialogue([
			{"speaker": "Shipmaster Hendrik", "portrait": "portrait_shipmaster.png", "text": "Way enough! Tie the bow line at the forward cleat so I can drop the plank, then heave that salt-herring crate up to Vos."}
		])
		if director.has_method("_sync_mouse_and_controls"):
			director._sync_mouse_and_controls()


func complete_mooring() -> void:
	if GameState.ship_moored:
		return
	GameState.ship_moored = true
	world_builder.set_gangplank_deployed(true)
	SoundManager.play_knot_cinch()
	_emit_status("Gangplank lowered!")


func deliver_herring_crate() -> void:
	if GameState.cargo_delivered:
		return
	GameState.cargo_delivered = true
	GameState.carrying_crate = false
	GameState.current_step = maxi(GameState.current_step, GameState.QuestStep.EXPLORE_BRUGES)
	SoundManager.play_chime()
	if world_builder.herring_crate != null and is_instance_valid(world_builder.herring_crate):
		world_builder.herring_crate.global_position = Vector3(-1.4, 0.45, -11.4)
		world_builder.herring_crate.freeze = true
	if director != null and director.ui != null:
		director.ui.show_dialogue([
			{"speaker": "Quartermaster Vos", "portrait": "portrait_quartermaster.png", "text": "Sharp haul, %s. Three copper groats for your shoulders—go see your sister at the Ropewalk." % GameState.player_name, "choices": BurnoutDialogueDataScript.get_port_vos_choices()}
		])
		if director.has_method("_sync_mouse_and_controls"):
			director._sync_mouse_and_controls()


func _collect_shuttle_pouch() -> void:
	if GameState.shuttle_pouch_recovered:
		return
	GameState.shuttle_pouch_recovered = true
	GameState.add_item("Clara's Brass Shuttle")
	if world_builder.shuttle_pouch_node != null:
		world_builder.shuttle_pouch_node.visible = false
	SoundManager.play_splash()
	SoundManager.play_chime()
	_emit_status("Found Clara's Brass Shuttle!")


func inspect_knot_clue() -> void:
	if GameState.inspected_knot_clue:
		return
	GameState.inspected_knot_clue = true
	GameState.add_item("Dragon-Leather Strap (Ropewalk Knot)")
	GameState.current_step = GameState.QuestStep.SNITCH_TO_CHURCH
	if world_builder.knot_clue_node != null:
		world_builder.knot_clue_node.visible = false
	_set_dawn_watchmen_active(true)
	SoundManager.play_chime()
	if director != null and director.ui != null:
		director.ui.show_dialogue([
			{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "A dragon-harness strap—snapped with Clara's own whipping knot! Stay clear of the Church Watchmen's lanterns in the square!"}
		])
		if director.has_method("_sync_mouse_and_controls"):
			director._sync_mouse_and_controls()


func _start_sleep_cutscene() -> void:
	if _sleep_active or GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA:
		return
	_sleep_active = true
	_sleep_stage = 0
	_sleep_t = 0.0
	if director != null and director.ui != null:
		director.ui.set_cinematic_mode(true)
		director.ui.set_fade(1.0, false)


func _step_sleep_cutscene(delta: float) -> void:
	_sleep_t += delta
	if _sleep_stage == 0 and _sleep_t >= 0.75:
		_sleep_stage = 1
		SoundManager.play_door()
	elif _sleep_stage == 1 and _sleep_t >= 1.55:
		_sleep_stage = 2
		SoundManager.play_hit()
	elif _sleep_stage == 2 and _sleep_t >= 2.25:
		_sleep_stage = 3
		SoundManager.play_door()
		apply_beat("ch1_dawn_missing_clara")
		if director != null and director.ui != null:
			director.ui.set_fade(0.0, false)
	elif _sleep_stage == 3 and _sleep_t >= 3.05:
		_sleep_active = false
		if director != null and director.ui != null:
			director.ui.set_cinematic_mode(false)
			director.ui.show_dialogue([
				{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "%s! Up—get up now! Clara's pallet hasn't been touched, and the front latch is unbarred!" % GameState.player_name}
			])
			if director.has_method("_sync_mouse_and_controls"):
				director._sync_mouse_and_controls()


func _trigger_brotherhood_ambush(instant_pose: bool = false) -> void:
	_ambush_active = true
	_ambush_stage = 0
	_ambush_t = 0.0
	GameState.current_step = GameState.QuestStep.BROTHERHOOD_AMBUSH
	for a in [npc_anna, npc_rider_l, npc_rider_r]:
		if is_instance_valid(a):
			a.visible = true
	if virelai_node != null:
		virelai_node.visible = true
		virelai_node.position = Vector3(11.0, 6.2 if instant_pose else 22.0, -7.0 if instant_pose else -18.0)
		virelai_node.rotation_degrees = Vector3(0.0, -140.0, 0.0)
	SoundManager.play_wing_beat()
	if not instant_pose and director != null and director.ui != null:
		director.ui.show_dialogue([
			{"speaker": "Brotherhood Rider", "portrait": "portrait_brotherhood.png", "text": "Hold it, boy. Turn around and walk away from the square."},
			{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Let go of me! You took Clara—I found your strap!"},
			{"speaker": "Captain Anna", "portrait": "portrait_anna.png", "text": "Put the blade away. I'm not slitting a twelve-year-old's throat over a scrap of leather—bring him aboard Virelai."},
		], func():
			_ambush_stage = 1
			_ambush_t = 0.0
			SoundManager.play_wing_beat()
			if player != null:
				player.add_camera_shake(0.14, 0.45)
		)
		if director.has_method("_sync_mouse_and_controls"):
			director._sync_mouse_and_controls()


func _step_ambush_virelai(delta: float) -> void:
	if virelai_node == null or not is_instance_valid(virelai_node):
		return
	var t_now := Time.get_ticks_msec() * 0.001
	var target_pos := Vector3(11.0, 5.2 + sin(t_now * 2.1) * 0.28, -5.8)
	virelai_node.position = virelai_node.position.lerp(target_pos, minf(1.0, delta * 1.8))
	virelai_node.rotation_degrees.z = sin(t_now * 1.4) * 3.5
	if _ambush_stage == 1:
		_ambush_t += delta
		if _ambush_t >= 1.65:
			_ambush_stage = 2
			_ambush_active = false
			if director != null and director.ui != null:
				director.ui.show_chapter_checkpoint(
					"Chapter I Complete — Smoke Over Flanders",
					"Bound for the Brotherhood Sanctuary atop Virelai.",
					"Continue to Heverlee Valley (3D Sandbox)",
					func():
						if director != null:
							director.load_region("heverlee_valley")
							if director.ui != null:
								director.ui.hide_all_overlays()
								director.ui.set_hud_visible(true)
							director._sync_mouse_and_controls()
				)


func _get_nearest_interactable() -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {}
	var ppos: Vector3 = player.global_position
	var candidates: Array[Dictionary] = []
	if not GameState.ship_moored and (ppos.distance_to(CLEAT_POS) < 3.4 or ppos.distance_to(BOLLARD_POS) < 3.2):
		candidates.append({"id": "moor", "label": "Moor De Zwaan"})
	if ppos.distance_to(NOTICEBOARD_POS) < 3.4:
		candidates.append({"id": "noticeboard", "label": "Read Harbor Ordinance"})
	if GameState.current_step == GameState.QuestStep.DAWN_MISSING_CLARA and not GameState.inspected_knot_clue and ppos.distance_to(KNOT_CLUE_POS) < 3.2:
		candidates.append({"id": "knot_clue", "label": "Inspect Torn Leather Strap"})
	if GameState.current_step < GameState.QuestStep.DAWN_MISSING_CLARA and ppos.distance_to(BED_POS) < 3.0:
		candidates.append({"id": "bed", "label": "Rest on Straw Pallet"})
	if not GameState.shuttle_pouch_recovered and ppos.distance_to(SHUTTLE_POUCH_POS) < 3.0:
		candidates.append({"id": "shuttle", "label": "Recover Brass Shuttle"})
	if barge_portal != null and is_instance_valid(barge_portal) and barge_portal.is_player_near(ppos, 4.2):
		candidates.append({"id": "barge", "label": "Hail Zwin Canal Barge"})
	for pair in [
		[npc_hendrick, "hendrick", "Speak"],
		[npc_vos, "vos", "Deliver Cargo" if not GameState.cargo_delivered else "Speak"],
		[npc_clara_rope, "clara", "Speak"],
		[npc_clara_home, "clara_home", "Speak"],
		[npc_baker, "baker", "Speak"],
		[npc_herald, "herald", "Listen"],
		[npc_jan, "jan", "Speak"],
		[npc_piet, "piet", "Speak"],
		[npc_willem, "willem", "Speak"],
	]:
		var n = pair[0]
		if n != null and is_instance_valid(n) and n.visible and ppos.distance_to(n.global_position) < 3.3:
			candidates.append({"id": str(pair[1]), "label": str(pair[2]), "npc": n})
	if candidates.is_empty():
		return {}
	return candidates[0]


func _update_interact_prompt() -> void:
	var blocked: bool = (director != null and director.ui != null and director.ui.is_blocking_gameplay())
	if blocked or _ship_intro_active or _sleep_active:
		if _prompt_panel != null:
			_prompt_panel.visible = false
		_nearest_interact = {}
		return
	_nearest_interact = _get_nearest_interactable()
	if _prompt_panel != null and _prompt_lbl != null:
		if _nearest_interact.is_empty():
			_prompt_panel.visible = false
		else:
			_prompt_lbl.text = "[E] %s" % str(_nearest_interact["label"])
			_prompt_panel.visible = true


func try_interact() -> bool:
	if _nearest_interact.is_empty():
		if player != null and is_instance_valid(player) and systemic_pack != null and systemic_pack.has_method("try_interact"):
			return bool(systemic_pack.try_interact(player.global_position))
		return false
	var id := str(_nearest_interact["id"])
	var ui = director.ui if director != null else null
	match id:
		"moor":
			if ui != null and ui.has_method("open_knot_minigame"):
				ui.open_knot_minigame("clove_hitch", func(_kid): complete_mooring())
			else:
				complete_mooring()
			return true
		"noticeboard":
			GameState.bruges_noticeboard_read = true
			SoundManager.play_journal()
			if ui != null:
				ui.show_parchment_note(
					"Bruges Harbor Ordinance & Bounties",
					"[b]BY ORDER OF THE HOLY INQUISITION[/b]\n\n"
					+ "• Five silver groats for any slain wyrm-hide brought to Steenstraat.\n"
					+ "• [b]TWENTY gold florins[/b] for any living dragon delivered in iron chains.\n"
					+ "• Severe penalties for Ropewalk spinners supplying greased hemp to outlawed riders.\n\n"
					+ "[i]Tacked beside the decree on faded grey paper:[/i]\n"
					+ "\"Missing near Old Heverlee, four winters past — two Hunter Guilders of Louvain.\"",
					"Magistrate's Wax Seal — Port of Bruges"
				)
			return true
		"shuttle":
			_collect_shuttle_pouch()
			return true
		"knot_clue":
			inspect_knot_clue()
			return true
		"bed":
			_start_sleep_cutscene()
			return true
		"barge":
			_open_zwin_barge_dialogue()
			return true
		"hendrick":
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Shipmaster Hendrik", "portrait": "portrait_shipmaster.png", "text": "Mind that bow cleat first, then haul the herring crate up to Quartermaster Vos by the crane."}
				])
			return true
		"vos":
			if not GameState.cargo_delivered:
				deliver_herring_crate()
			elif ui != null:
				ui.show_dialogue([
					{"speaker": "Quartermaster Vos", "portrait": "portrait_quartermaster.png", "text": "Warehouse is tallied for the night. Safe walk home to Willem's, boy."}
				])
			return true
		"clara", "clara_home":
			if GameState.shuttle_pouch_recovered and not GameState.clara_gift_received:
				GameState.clara_gift_received = true
				GameState.add_item("Louvain Beeswax & Thimble")
				SoundManager.play_chime()
				if ui != null:
					ui.show_dialogue([
						{"speaker": GameState.player_name, "portrait": "portrait_boy_neutral.png", "text": "Here—fished this out of the eddy by the north pilings. Yours?"},
						{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "My oilskin pouch! Mother's Louvain brass thimble was still inside. Keep it, %s, and rub this beeswax into your hemp." % GameState.player_name},
					])
			elif id == "clara" and ui != null:
				GameState.visited_clara = true
				ui.show_dialogue([
					{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "You smell like salt herring, %s. Swing by Baker Pieter's for a warm loaf before you head home to Willem." % GameState.player_name, "choices": BurnoutDialogueDataScript.get_port_clara_choices()}
				])
			elif ui != null:
				GameState.talked_to_sister_home = true
				ui.show_dialogue([
					{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "Sit by the fire a spell—pottage is still hot. Dawn tide doesn't wait for sore shoulders, %s." % GameState.player_name}
				])
			return true
		"baker":
			if not GameState.bought_bread:
				GameState.bought_bread = true
				GameState.add_item("Warm Rye Loaf")
				SoundManager.play_chime()
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Baker Pieter", "portrait": "portrait_baker.png", "text": "Fresh from the brick oven. Tell Willem I cut the crust thick for you two."}
				])
			return true
		"herald":
			GameState.heard_herald = true
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Church Inquisitor", "portrait": "portrait_inquisitor.png", "text": "Twenty gold florins for any living wyrm chained and brought to the Steenstraat gate! Turn your eyes to the dunes, citizens!"}
				])
			return true
		"jan":
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Dockhand Jan", "portrait": "portrait_quartermaster.png", "text": "Current sucked a coil of Clara's brass shuttles off the north piling earlier today. Mind the quay edge."}
				])
			return true
		"piet":
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Dockhand Piet", "portrait": "portrait_uncle.png", "text": "Seen iron-helmeted Watchmen unloading fresh ballista bolts on the east pier. Something's flying past the dunes at night."}
				])
			return true
		"willem":
			if ui != null:
				if GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA:
					ui.show_dialogue([
						{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Check by the threshold—something caught on the sill when the door swung open!"}
					])
				else:
					GameState.talked_to_uncle_home = true
					ui.show_dialogue([
						{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Saw the Church herald whipping up a crowd by the square again. Keep clear of his pulpit, %s." % GameState.player_name},
						{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Folks in Louvain swore a dragon caught your parents in Old Heverlee, yet your father's iron quiver came home sheared by forged steel."}
					])
			return true
	return false


func get_spawn_transform(spawn_id: String = "default") -> Transform3D:
	match spawn_id:
		"wharf":
			return Transform3D(Basis.IDENTITY, Vector3(-8.4, 0.15, 4.0))
		"cottage":
			return Transform3D(Basis.IDENTITY, Vector3(19.4, 0.18, 16.0))
		"barge_landing":
			return Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(-7.4, 0.15, 16.5))
		_:
			return Transform3D(Basis.IDENTITY, Vector3(-16.2, 0.85, 4.6))


func _setup_barge_portal() -> void:
	barge_portal = BorderPortalScript.new()
	barge_portal.position = BARGE_PORTAL_POS
	barge_portal.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(barge_portal)
	barge_portal.setup({
		"portal_id": "zwin_harbor_barge",
		"portal_kind": "barge",
		"target_region": "ghent_city",
		"target_spawn": "barge_landing",
		"banner_title": "GRAND CITY OF GHENT",
		"banner_sub": "Korenlei Quay • River Leie & Gravensteen",
		"sign_text": "ZWIN CANAL BARGE\nGHENT • BRABANT",
		"arm_delay": 0.0,
	})
	barge_portal.portal_triggered.connect(_on_portal_triggered)


func _on_portal_triggered(target_region: String, target_spawn: String, banner_title: String, banner_sub: String) -> void:
	if director == null:
		return
	if director.has_method("transition_to_region"):
		director.transition_to_region(target_region, target_spawn, banner_title, banner_sub)
		return
	if director.ui != null and director.ui.has_method("play_border_transition"):
		director.ui.play_border_transition(banner_title, banner_sub)
	if director.has_method("load_region"):
		director.load_region(target_region, {"spawn_id": target_spawn, "skip_intro": true})


func _open_zwin_barge_dialogue() -> void:
	if director == null or director.ui == null or not director.ui.has_method("show_dialogue"):
		if barge_portal != null and is_instance_valid(barge_portal):
			barge_portal.trigger_now()
		return
	var lines: Array = [
		{
			"speaker": "Zwin Bargeman",
			"text": "Tide's turning up the canal, %s. Where are you booking passage today?" % GameState.player_name,
			"choices": [
				{
					"label": "Sail east to Ghent Korenlei",
					"callback": func(): _on_portal_triggered("ghent_city", "barge_landing", "GRAND CITY OF GHENT", "Korenlei Quay • River Leie & Gravensteen"),
				},
				{
					"label": "Pole inland to Brabant Mill-Weir",
					"callback": func(): _on_portal_triggered("brabant_fens", "smuggler", "BRABANT MILL-WEIR", "Smuggler's Reed Quay • Water-Mill"),
				},
				{
					"label": "Stay in Bruges",
					"callback": Callable(),
				},
			],
		}
	]
	director.ui.show_dialogue(lines)
	if director.has_method("_sync_mouse_and_controls"):
		director._sync_mouse_and_controls()


func _setup_diegetic_prompts() -> void:
	diegetic_prompts = DiegeticPromptScript.new()
	add_child(diegetic_prompts)
	diegetic_prompts.register_prompt(
		"de_zwaan_cleat",
		CLEAT_POS,
		"knot",
		func() -> bool: return not GameState.ship_moored and GameState.current_step == GameState.QuestStep.ON_THE_SHIP,
		9.0,
		3.6,
		1.35,
		false
	)
	diegetic_prompts.register_prompt(
		"harbor_noticeboard",
		NOTICEBOARD_POS,
		"poster",
		Callable(),
		9.0,
		3.6,
		1.85,
		true
	)
	diegetic_prompts.register_prompt(
		"shuttle_pouch",
		SHUTTLE_POUCH_POS,
		"chest",
		func() -> bool: return not GameState.shuttle_pouch_recovered,
		10.0,
		3.8,
		1.25,
		false
	)
	diegetic_prompts.register_prompt(
		"dawn_knot_clue",
		KNOT_CLUE_POS,
		"poster",
		func() -> bool: return GameState.current_step == GameState.QuestStep.DAWN_MISSING_CLARA and not GameState.inspected_knot_clue,
		8.5,
		3.2,
		1.25,
		true
	)
	diegetic_prompts.register_prompt(
		"zwin_barge_bell",
		BARGE_PORTAL_POS,
		"barge",
		Callable(),
		11.0,
		4.2,
		2.35,
		true
	)


func get_camera_orbit_target() -> Vector3:
	return Vector3(-7.5, 3.8, -4.5)


func _on_disturbance_created(world_pos: Vector3, kind: String, severity: float) -> void:
	var ppos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else world_pos
	for n in npcs:
		if is_instance_valid(n) and n.visible and n.has_method("on_disturbance"):
			n.on_disturbance(world_pos, kind, severity, ppos)


func _on_prop_grab_changed(prop_name: String) -> void:
	if prop_name.is_empty():
		_emit_status("")
	else:
		_emit_status("Holding: %s" % prop_name)


func _on_drone_teleport_player(pos: Vector3) -> void:
	if player != null and is_instance_valid(player):
		player.global_position = pos + Vector3(0.0, 0.25, 0.0)
		player.velocity = Vector3.ZERO
		if drone_cam != null and drone_cam.active:
			drone_cam.deactivate(player.camera)
		if director != null and director.has_method("_sync_mouse_and_controls"):
			director._sync_mouse_and_controls()


func _emit_status(msg: String) -> void:
	_last_status = msg
	region_status_changed.emit(msg)


func get_hud_summary() -> Dictionary:
	var clk_txt := "16:48"
	if GameState.world_clock != null:
		clk_txt = GameState.world_clock.format_clock_text()
	return {
		"region_name": region_display_name,
		"clock_text": clk_txt,
		"weather": "clear",
		"dragon_name": "",
		"dragon_stage": 0,
		"status": _last_status,
	}
