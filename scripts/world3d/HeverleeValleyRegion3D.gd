class_name HeverleeValleyRegion3D
extends "res://scripts/world3d/WorldRegion3D.gd"

## Playable Full-3D Main Game Region: "Heverlee Mill-Crossroads"
## Placed inside WorldAtlas3D at Vector3(1340, 0, 820) — Brabant Valley.
## Hosts terrain, modular Lego buildings, procedural trees & grass, native C++20 RageEngine3D,
## 3rd-person player, 4-stage canonical Obsidian-Gold dragon, living NPCs, push-open doors,
## interiors, TOTK physics, day-night/weather clock, farm/hoard, and Tithe-Cart caper.

const AssetLoaderScript := preload("res://scripts/village3d/Village3DAssetLoader.gd")
const WorldBuilderScript := preload("res://scripts/village3d/Village3DWorldBuilder.gd")
const PlayerScript := preload("res://scripts/village3d/Village3DPlayer.gd")
const DragonScript := preload("res://scripts/village3d/Village3DDragon.gd")
const NpcAIScript := preload("res://scripts/village3d/Village3DNpcAI.gd")
const DroneCamScript := preload("res://scripts/village3d/Village3DDroneCamera.gd")
const RageBridgeScript := preload("res://scripts/village3d/Village3DRageBridge.gd")
const LedgeSystemScript := preload("res://scripts/village3d/Village3DLedgeSystem.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")
const InteriorMgrScript := preload("res://scripts/world3d/InteriorManager3D.gd")
const SandboxPhysicsScript := preload("res://scripts/world3d/SandboxPhysics3D.gd")
const WorldClock3DScript := preload("res://scripts/world3d/WorldClock3D.gd")
const FarmAndHoardScript := preload("res://scripts/world3d/FarmAndHoard3D.gd")
const TitheCaperScript := preload("res://scripts/world3d/TitheCaper3D.gd")
const NavMeshBuilderScript := preload("res://scripts/world3d/NavMeshBuilder3D.gd")
const SystemicPackScript := preload("res://scripts/world3d/SystemicRegionPack3D.gd")
const DiegeticPromptScript := preload("res://scripts/world3d/DiegeticPrompt3D.gd")
const BorderPortalScript := preload("res://scripts/world3d/BorderPortal3D.gd")

const WEST_PORTAL_XZ := Vector2(-71.5, 17.2)

var asset_loader
var world_builder
var rage_bridge
var ledge_system
var npcs: Array = []
var watchmen: Array = []

# Milestone 2-5 plug-in subsystems (wired cleanly when added)
var interior_mgr = null
var sandbox_physics = null
var farm_hoard = null
var tithe_caper = null
var systemic_pack = null
var nav_region: NavigationRegion3D = null
var diegetic_prompts = null
var west_border_portal = null

var _controls_enabled: bool = true
var _last_status: String = ""


func _init() -> void:
	region_id = "heverlee_valley"
	region_display_name = WorldAtlas3DScript.get_region_name(region_id)
	var meta: Dictionary = WorldAtlas3DScript.get_region(region_id)
	world_origin = meta.get("world_origin", Vector3(1340.0, 0.0, 820.0))
	name = "HeverleeValleyRegion3D"


func enter_region(main_director, _opts: Dictionary = {}) -> void:
	super.enter_region(main_director, _opts)

	asset_loader = AssetLoaderScript.new()
	world_builder = WorldBuilderScript.new()
	world_builder.build(self, asset_loader)

	rage_bridge = RageBridgeScript.new()
	ledge_system = LedgeSystemScript.new()
	ledge_system.build_ledges(self, world_builder, rage_bridge)

	var spawn_id := str(_opts.get("spawn_id", "default"))
	var spawn_xf := get_spawn_transform(spawn_id)

	player = PlayerScript.new()
	player.rage_bridge = rage_bridge
	player.surface_check_cb = Callable(world_builder, "sample_surface_type")
	player.setup(asset_loader, spawn_xf.origin)
	add_child(player)
	player.disturbance_created.connect(_on_disturbance_created)
	player.prop_grab_changed.connect(_on_prop_grab_changed)

	dragon = DragonScript.new()
	dragon.setup(asset_loader, player)
	add_child(dragon)
	player.dragon_ref = dragon
	dragon.stage_changed.connect(_on_dragon_stage_changed)
	dragon.dragon_flame_fired.connect(_on_dragon_flame_fired)

	drone_cam = DroneCamScript.new()
	add_child(drone_cam)
	drone_cam.teleport_player_requested.connect(_on_drone_teleport_player)

	_spawn_npcs()

	player.world_props_ref = world_builder.physics_props
	player.npcs_ref = npcs
	dragon.props_ref = world_builder.physics_props
	dragon.npcs_ref = npcs

	# Wire Milestones 2-5 Full-3D Gameplay Subsystems
	interior_mgr = InteriorMgrScript.new()
	add_child(interior_mgr)
	interior_mgr.build_interiors(world_builder)
	player.interior_mgr_ref = interior_mgr

	sandbox_physics = SandboxPhysicsScript.new()
	add_child(sandbox_physics)
	sandbox_physics.setup(self, player, world_builder, interior_mgr)
	player.sandbox_physics_ref = sandbox_physics
	sandbox_physics.loot_collected.connect(func(_id, val): _emit_status("+%d Hoard Shiny!" % val))

	world_clock = WorldClock3DScript.new()
	add_child(world_clock)
	world_clock.setup(world_builder, player)

	farm_hoard = FarmAndHoardScript.new()
	add_child(farm_hoard)
	farm_hoard.setup(world_builder, interior_mgr)
	farm_hoard.hoard_upgraded.connect(func(_v, max_s): _emit_status("Dragon Max Stage %d unlocked!" % max_s))
	farm_hoard.crop_harvested.connect(func(cname, coins): _emit_status("Harvested %s (+%d)" % [cname, coins]))

	tithe_caper = TitheCaperScript.new()
	add_child(tithe_caper)
	tithe_caper.setup(world_builder, farm_hoard)
	tithe_caper.caper_completed.connect(_on_tithe_caper_completed)

	_setup_west_border_portal()
	_setup_diegetic_prompts()

	var doors_arr: Array = interior_mgr.push_doors if (interior_mgr != null and "push_doors" in interior_mgr) else []
	for n in npcs:
		if n != null and is_instance_valid(n) and ("push_doors_ref" in n):
			n.push_doors_ref = doors_arr
	nav_region = NavMeshBuilderScript.build_for_region(self, self, {
		"waterline_y": -0.45,
		"half_extent": 152.0,
		"push_doors": doors_arr,
		"cell_size": 0.55,
	})

	systemic_pack = SystemicPackScript.new()
	add_child(systemic_pack)
	systemic_pack.attach_to_region(self, {
		"region_id": region_id,
		"sample_ground_cb": Callable(world_builder, "sample_ground_y") if world_builder != null else Callable(),
		"waterline_y": -0.46,
		"boats": [{"id": "heverlee_canal_skiff", "pos": Vector3(16.0, -0.46, 4.0), "yaw": 0.0, "is_barge": false}],
		"stealable_horses": [{"id": "heverlee_cart_horse", "pos": Vector3(4.0, 0.0, 10.0), "yaw": 0.8, "with_cart": true}],
		"wall_torches": [{"id": "heverlee_tavern_torch", "pos": Vector3(-10.0, 1.6, -8.0)}],
		"hiding_spots": [{"id": "heverlee_hay", "kind": "haystack", "pos": Vector3(-6.0, 0.0, 8.0)}],
		"chemistry_props": [
			{"id": "hev_oil", "mat": "oil", "pos": Vector3(2.0, 0.0, 4.0)},
			{"id": "hev_water", "mat": "water", "pos": Vector3(3.5, 0.0, 4.0)},
			{"id": "hev_flour", "mat": "flour", "pos": Vector3(1.0, 0.0, 6.0)},
		],
	})

	# Ensure default GameState values for the playable 3D world
	GameState.current_region_id = region_id
	if GameState.world_clock != null:
		GameState.world_clock.enabled = true


func _on_tithe_caper_completed() -> void:
	_emit_status("Copper Boiler Still delivered! (+140 Hoard)")
	if director != null and director.ui != null and director.ui.has_method("show_parchment_note"):
		director.ui.show_parchment_note("Kestrel Dispatch: Captain Anna", tithe_caper.get_anna_letter_text())


func try_interact() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if systemic_pack != null and systemic_pack.has_method("try_interact") and bool(systemic_pack.try_interact(player.global_position)):
		return true
	return false


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if player != null and is_instance_valid(player):
		player.input_enabled = enabled
		player.set_physics_process(enabled)
		player.set_process_unhandled_input(enabled)
		player.set_process_input(enabled)
	if dragon != null and is_instance_valid(dragon):
		dragon.set_physics_process(true)


func _exit_tree() -> void:
	if world_builder != null:
		if world_builder.settlement_layout != null:
			world_builder.settlement_layout.world_builder = null
		world_builder.settlement_layout = null
		world_builder.tree_generator = null
		world_builder.foliage_system = null
	world_builder = null
	rage_bridge = null
	ledge_system = null


func step_region(delta: float) -> void:
	var t_sec := Time.get_ticks_msec() * 0.001
	if world_builder != null:
		world_builder.update_physics_machinery(t_sec)
		world_builder.update_ambient_motion(t_sec)
		if player != null and is_instance_valid(player) and dragon != null and is_instance_valid(dragon):
			world_builder.update_foliage_actors(player.global_position, dragon.global_position, dragon.scale.x)
	if world_clock != null:
		world_clock.step_clock(delta)
	if sandbox_physics != null:
		sandbox_physics.step_physics(delta)
	if interior_mgr != null:
		interior_mgr.step_interiors(delta, player)
	if farm_hoard != null:
		farm_hoard.step_farm(delta, player, dragon)
	if tithe_caper != null:
		tithe_caper.step_caper(delta, player, dragon)
	if diegetic_prompts != null and player != null and is_instance_valid(player):
		diegetic_prompts.step_prompts(delta, player.global_position, not _controls_enabled)
	_update_dynamic_soundtrack()


func _update_dynamic_soundtrack() -> void:
	if SoundManager == null or not SoundManager.is_music_director_enabled():
		return
	var flying_mounted: bool = (dragon != null and is_instance_valid(dragon) and bool(dragon.is_mounted) and bool(dragon.is_airborne()))
	SoundManager.set_flight_music_active(flying_mounted)

	var is_night := false
	if GameState.world_clock != null and "hour" in GameState.world_clock:
		var hr := float(GameState.world_clock.hour)
		is_night = (hr < 5.8 or hr >= 20.5)
	var heat := float(GameState.city_heat) if "city_heat" in GameState else 0.0

	if heat >= 55.0:
		SoundManager.notify_combat_activity(3.5)
	elif is_night or heat >= 20.0 or (player != null and is_instance_valid(player) and player.is_crouching):
		SoundManager.notify_stealth_tension(2.0)


func get_spawn_transform(spawn_id: String = "default") -> Transform3D:
	var pos := Vector3(-3.4, 0.15, 3.6)
	var yaw := 0.0
	match spawn_id:
		"cottage":
			pos = Vector3(22.2, world_builder.sample_ground_y(22.2, -16.2) + 0.18, -16.2)
			yaw = deg_to_rad(-65.0)
		"tavern":
			pos = Vector3(-11.2, world_builder.sample_ground_y(-11.2, -2.5) + 0.18, -2.5)
			yaw = deg_to_rad(90.0)
		"farm":
			pos = Vector3(-86.0, world_builder.sample_ground_y(-86.0, 14.0) + 0.20, 14.0)
			yaw = deg_to_rad(90.0)
		"tithe_camp":
			pos = Vector3(28.5, world_builder.sample_ground_y(28.5, 52.0) + 0.20, 52.0)
			yaw = PI
		"windmill":
			pos = Vector3(72.0, world_builder.sample_ground_y(72.0, -18.0) + 0.22, -18.0)
			yaw = deg_to_rad(-90.0)
		"kerkstraat":
			pos = Vector3(-2.0, world_builder.sample_ground_y(-2.0, -14.0) + 0.18, -14.0)
			yaw = 0.0
		"west_gate":
			pos = Vector3(-60.5, world_builder.sample_ground_y(-60.5, 14.0) + 0.20, 14.0)
			yaw = deg_to_rad(90.0)
		_:
			pos = Vector3(-3.4, 0.15, 3.6)
			yaw = 0.0
	return Transform3D(Basis(Vector3.UP, yaw), pos)


func _setup_west_border_portal() -> void:
	west_border_portal = BorderPortalScript.new()
	var py: float = world_builder.sample_ground_y(WEST_PORTAL_XZ.x, WEST_PORTAL_XZ.y) if world_builder != null else 0.0
	west_border_portal.position = Vector3(WEST_PORTAL_XZ.x, py, WEST_PORTAL_XZ.y)
	west_border_portal.rotation_degrees = Vector3(0.0, 73.0, 0.0)
	add_child(west_border_portal)
	west_border_portal.setup({
		"portal_id": "west_steenweg",
		"portal_kind": "road",
		"target_region": "brabant_fens",
		"target_spawn": "east_gate",
		"banner_title": "BRABANT MILL-WEIR",
		"banner_sub": "Reed-Fens • Water-Mill & Inquisitor Bastion",
		"sign_text": "WEST STEENWEG\n← BRABANT FENS",
	})
	west_border_portal.portal_triggered.connect(_on_portal_triggered)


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


func _setup_diegetic_prompts() -> void:
	diegetic_prompts = DiegeticPromptScript.new()
	add_child(diegetic_prompts)
	if west_border_portal != null and is_instance_valid(west_border_portal):
		diegetic_prompts.register_prompt(
			"west_border_arch",
			west_border_portal.position,
			"border",
			Callable(),
			12.5,
			4.5,
			2.6,
			true
		)
	var tithe_y: float = world_builder.sample_ground_y(28.5, 62.0) if world_builder != null else 0.0
	diegetic_prompts.register_prompt(
		"tithe_cart_camp",
		Vector3(28.5, tithe_y, 62.0),
		"chest",
		Callable(),
		10.5,
		4.0,
		1.8,
		true
	)
	var farm_y: float = world_builder.sample_ground_y(-98.0, 16.0) if world_builder != null else 0.0
	diegetic_prompts.register_prompt(
		"west_farm_crops",
		Vector3(-98.0, farm_y, 16.0),
		"crop",
		Callable(),
		11.0,
		4.2,
		1.7,
		true
	)
	if interior_mgr != null and "push_doors" in interior_mgr:
		var idx := 0
		for d in interior_mgr.push_doors:
			if d != null and is_instance_valid(d) and (d is Node3D):
				diegetic_prompts.register_prompt(
					"push_door_%d" % idx,
					(d as Node3D).global_position,
					"door",
					Callable(),
					7.5,
					2.8,
					1.85,
					false
				)
				idx += 1


func teleport_player(spawn_id: String) -> void:
	if player == null or not is_instance_valid(player):
		return
	var xf := get_spawn_transform(spawn_id)
	player.global_position = xf.origin
	player.velocity = Vector3.ZERO
	if dragon != null and is_instance_valid(dragon) and not dragon.is_mounted:
		dragon.global_position = xf.origin + Vector3(-2.4, 0.0, 1.8)


func get_camera_orbit_target() -> Vector3:
	return Vector3(-1.5, 2.8, -2.0)


func reload_layout_json() -> int:
	if world_builder != null and world_builder.settlement_layout != null:
		var count: int = world_builder.settlement_layout.reload_from_json()
		_emit_status("Reloaded village_poc_layout.json (%d entries)" % count)
		return count
	return 0


func _spawn_npcs() -> void:
	var defs: Array[Dictionary] = [
		{"name": "Baker Pieter", "role": "villager", "tint": Color(0.76, 0.44, 0.28), "speed": 1.48, "pts": [Vector3(-12, 0, 5), Vector3(-6, 0, 8), Vector3(-18, 0, 11)]},
		{"name": "Smith Hendrik", "role": "villager", "tint": Color(0.42, 0.36, 0.34), "speed": 1.42, "pts": [Vector3(5, 0, -4), Vector3(1, 0, -10), Vector3(8, 0, -10)]},
		{"name": "Innkeeper Mieke", "role": "villager", "tint": Color(0.58, 0.26, 0.32), "speed": 1.38, "pts": [Vector3(-13.5, 0, -2.0), Vector3(-9.5, 0, 2.5), Vector3(-13.5, 0, 1.5)]},
		{"name": "Miller Jan", "role": "villager", "tint": Color(0.68, 0.62, 0.48), "speed": 1.45, "pts": [Vector3(68, 0, -16), Vector3(76, 0, -14), Vector3(72, 0, -22)]},
		{"name": "Farmhand Lotte", "role": "villager", "tint": Color(0.36, 0.54, 0.38), "speed": 1.46, "pts": [Vector3(-92, 0, 16), Vector3(-86, 0, 22), Vector3(-98, 0, 24)]},
		{"name": "Sexton Willem", "role": "villager", "tint": Color(0.30, 0.28, 0.36), "speed": 1.35, "pts": [Vector3(-16, 0, -96), Vector3(-12, 0, -106), Vector3(-22, 0, -104)]},
		{"name": "Watchman Dirck", "role": "watchman", "tint": Color(0.28, 0.36, 0.54), "speed": 1.58, "pts": [Vector3(-4, 0, -14), Vector3(4, 0, -14), Vector3(4, 0, 8), Vector3(-4, 0, 8)]},
		{"name": "Watchman Koen", "role": "watchman", "tint": Color(0.28, 0.36, 0.54), "speed": 1.55, "pts": [Vector3(14, 0, 2), Vector3(14, 0, 22), Vector3(24, 0, 18), Vector3(24, 0, 2)]},
		{"name": "Tithe Guard Roel", "role": "watchman", "tint": Color(0.46, 0.22, 0.20), "speed": 1.50, "pts": [Vector3(24.5, 0, 58.0), Vector3(33.0, 0, 58.0), Vector3(33.0, 0, 66.0), Vector3(24.5, 0, 66.0)]},
		{"name": "Tithe Guard Bram", "role": "watchman", "tint": Color(0.46, 0.22, 0.20), "speed": 1.48, "pts": [Vector3(34.0, 0, 61.5), Vector3(31.0, 0, 68.0), Vector3(25.0, 0, 65.0)]},
		{"name": "Tithe Captain", "role": "watchman", "tint": Color(0.54, 0.18, 0.18), "speed": 1.44, "pts": [Vector3(27.0, 0, 59.5), Vector3(30.5, 0, 59.5)]},
	]
	for d in defs:
		var npc = NpcAIScript.new()
		var is_w: bool = str(d["role"]) == "watchman"
		var route: Array[Vector3] = []
		for pt in d["pts"]:
			var pv: Vector3 = pt
			var gy: float = world_builder.sample_ground_y(pv.x, pv.z)
			route.append(Vector3(pv.x, gy + 0.08, pv.z))
		npc.setup(asset_loader, str(d["name"]), is_w, route, d["tint"], player)
		add_child(npc)
		npcs.append(npc)
		if is_w:
			watchmen.append(npc)
	for npc in npcs:
		npc.watchmen_ref = watchmen
		npc.all_npcs_ref = npcs


func _on_disturbance_created(world_pos: Vector3, kind: String, severity: float) -> void:
	var ppos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else world_pos
	for npc in npcs:
		if is_instance_valid(npc) and npc.has_method("on_disturbance"):
			npc.on_disturbance(world_pos, kind, severity, ppos)
	if kind == "flame" or kind == "blast":
		_emit_status("Witnesses alerted!")


func _on_prop_grab_changed(prop_name: String) -> void:
	if prop_name.is_empty():
		_emit_status("")
	else:
		_emit_status("Holding: %s" % prop_name)


func _on_dragon_stage_changed(stage: int) -> void:
	var sname: String = str(DragonScript.STAGE_NAMES.get(stage, "Stage %d" % stage))
	_emit_status(sname)


func _on_dragon_flame_fired(impact_pos: Vector3, exploded_kegs: int) -> void:
	if sandbox_physics != null and sandbox_physics.has_method("ignite_sphere"):
		sandbox_physics.ignite_sphere(impact_pos, 3.2)
	if exploded_kegs > 0:
		_emit_status("Powder keg chain blast!")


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
	var clk_txt := "14:30"
	var weather := "clear"
	if GameState.world_clock != null:
		clk_txt = GameState.world_clock.format_clock_text()
		weather = "rain" if GameState.world_clock.is_raining() else "clear"
	var d_stage: int = dragon.stage if (dragon != null and is_instance_valid(dragon)) else 2
	return {
		"region_name": region_display_name,
		"clock_text": clk_txt,
		"weather": weather,
		"dragon_name": "Golden Drake",
		"dragon_stage": d_stage,
		"status": _last_status,
	}
