class_name SeamlessOverworld3D
extends "res://scripts/world3d/WorldRegion3D.gd"

## GTA-style One-Map Seamless Open World Host for Wings of the Brotherhood (Godot 4.3 Forward+).
## Hosts ONE persistent kingdom atmosphere, ONE persistent player, ONE persistent Golden Dragon,
## ONE persistent Flemish Warhorse, ONE persistent TOTK SandboxPhysics3D coordinator, ONE shared
## WorldClock3D, OverworldCorridors3D (countryside Steenweg roads & horizon proxies), and
## proximity-streamed full-detail 3D districts with ZERO loading screens or fade-to-black teardowns.

const AssetLoaderScript := preload("res://scripts/village3d/Village3DAssetLoader.gd")
const GoldenHourEnvScript := preload("res://scripts/3d/golden_hour_environment.gd")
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
const OrganicCrimeScript := preload("res://scripts/world3d/OrganicCrime3D.gd")
const LivingWorldScript := preload("res://scripts/world3d/LivingWorld3D.gd")
const WorldCapersScript := preload("res://scripts/world3d/WorldCapers3D.gd")
const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")
const FarmAndHoardScript := preload("res://scripts/world3d/FarmAndHoard3D.gd")
const TitheCaperScript := preload("res://scripts/world3d/TitheCaper3D.gd")
const NavMeshBuilderScript := preload("res://scripts/world3d/NavMeshBuilder3D.gd")
const DiegeticPromptScript := preload("res://scripts/world3d/DiegeticPrompt3D.gd")
const BorderPortalScript := preload("res://scripts/world3d/BorderPortal3D.gd")
const KnotCatalogScript := preload("res://scripts/data/KnotCatalog.gd")
const SaveManager3DScript := preload("res://scripts/systems/SaveManager3D.gd")
const BurnoutDialogueDataScript := preload("res://scripts/data/BurnoutDialogueData.gd")

const BrabantFarmScript := preload("res://scripts/world3d/BrabantFarm3D.gd")
const BrabantTerrainMathScript := preload("res://scripts/world3d/BrabantTerrainMath3D.gd")
const BrugesCh1Script := preload("res://scripts/world3d/BrugesChapter1Controller3D.gd")
const CorridorTrafficScript := preload("res://scripts/world3d/CorridorTraffic3D.gd")
const RiverBargeVoyageScript := preload("res://scripts/world3d/RiverBargeVoyage3D.gd")
const CORRIDORS_SCRIPT_PATH := "res://scripts/world3d/OverworldCorridors3D.gd"
const BRUGES_BUILDER_PATH := "res://scripts/world3d/PortOfBrugesBuilder3D.gd"
const GHENT_BUILDER_PATH := "res://scripts/world3d/GhentKorenleiBuilder3D.gd"
const BRABANT_BUILDER_PATH := "res://scripts/world3d/BrabantFensBuilder3D.gd"
const HEVERLEE_BUILDER_PATH := "res://scripts/village3d/Village3DWorldBuilder.gd"
const BRABANT_FARM_PATH := "res://scripts/world3d/BrabantFarm3D.gd"
const BRABANT_TERRAIN_MATH_PATH := "res://scripts/world3d/BrabantTerrainMath3D.gd"
const GHENT_TERRAIN_MATH_PATH := "res://scripts/world3d/GhentTerrainMath3D.gd"

const BRABANT_LAYOUT_JSON := "res://data/brabant_fens_layout.json"
const GHENT_LAYOUT_JSON := "res://data/ghent_korenlei_layout.json"

const PREWARM_GLB_DIST := 230.0
const STREAM_LOAD_DIST := 165.0
const STREAM_UNLOAD_DIST := 310.0
const STREAM_CHECK_INTERVAL := 0.25
const ASYNC_STREAM_FRAME_BUDGET_MS := 4.5
const WORLD_FLIGHT_EXTENT := 1150.0
const DEFAULT_WATERLINE_Y := -0.46

const FALLBACK_DISTRICTS: Dictionary = {
	"port_of_bruges": {"origin": Vector3(-560.0, 0.0, 0.0), "half": 60.0},
	"ghent_city": {"origin": Vector3(-200.0, 0.0, 0.0), "half": 140.0},
	"brabant_fens": {"origin": Vector3(320.0, 0.0, 0.0), "half": 192.0},
	"heverlee_valley": {"origin": Vector3(820.0, 0.0, 0.0), "half": 152.0},
}

const DISTRICT_ORDER: Array[String] = [
	"port_of_bruges",
	"ghent_city",
	"brabant_fens",
	"heverlee_valley",
]

# Shared Kingdom atmosphere (WorldClock3D binds directly to these properties on `self`)
var env_rig = null
var world_env: WorldEnvironment = null
var sun_light: DirectionalLight3D = null
var sky_mat: ProceduralSkyMaterial = null
var lantern_lights: Array = []
var physics_props: Array[RigidBody3D] = []

# Shared persistent world nodes & systems
var loader = null
var world_root: Node3D = null
var corridors = null
var corridor_traffic = null
var river_barge = null
var rage_bridge = null
var warhorse: Node3D = null
var sandbox_physics = null

# Active district state + compatibility mirrors for Main.gd / Main3DSmokeRunner.gd
var current_district_id: String = "port_of_bruges"
var world_builder = null
var interior_mgr = null
var crime_mgr = null
var living_world = null
var farm_mgr_3d = null
var capers_3d = null
var farm_hoard = null
var tithe_caper = null
var nav_region: NavigationRegion3D = null
var diegetic_prompts = null
var east_border_portal: Node3D = null
var west_border_portal: Node3D = null
var brabant_portal: Node3D = null
var barge_portal: Node3D = null
var bailiff_npc = null
var npcs: Array = []
var watchmen: Array = []
var dawn_watchmen: Array = []
var virelai_node: Node3D = null

var _streamed_slots: Dictionary = {}
var _prewarmed_districts: Dictionary = {}
var _pending_stream_jobs: Dictionary = {}
var _last_async_stream_stats: Dictionary = {}
var _stream_timer: float = 0.0
var _controls_enabled: bool = true
var _last_status: String = ""
var _dragon_awakened: bool = false
var _stealth_tool_idx: int = 0
var _campfire_signals_wired: bool = false
var _crossing_banner_cd: float = 0.0
var _pending_ambient_music_id: String = ""


func _init() -> void:
	region_id = "port_of_bruges"
	current_district_id = "port_of_bruges"
	region_display_name = WorldAtlas3DScript.get_region_name(current_district_id)
	world_origin = _get_seamless_origin(current_district_id)
	name = "SeamlessOverworld3D"


func enter_region(main_director, opts: Dictionary = {}) -> void:
	super.enter_region(main_director, opts)

	var start_district := str(opts.get("region_id", opts.get("start_region", "port_of_bruges")))
	if not FALLBACK_DISTRICTS.has(start_district):
		start_district = "port_of_bruges"
	var start_spawn := str(opts.get("spawn_id", "default"))

	current_district_id = start_district
	region_id = start_district
	region_display_name = WorldAtlas3DScript.get_region_name(start_district)
	world_origin = _get_seamless_origin(start_district)
	GameState.active_region_id = start_district
	GameState.current_region_id = start_district

	# 1. Shared GLB/texture cache across the whole kingdom
	loader = AssetLoaderScript.new()

	# 2. ONE shared Golden-Hour Forward+ Kingdom atmosphere
	env_rig = GoldenHourEnvScript.new()
	env_rig.build(self)
	world_env = env_rig.world_env
	sun_light = env_rig.sun_light
	sky_mat = env_rig.sky_mat

	# 3. Root container for streamed districts
	world_root = Node3D.new()
	world_root.name = "SeamlessWorldRoot"
	add_child(world_root)

	# 4. Always-loaded countryside corridors & distant skyline proxies
	_init_corridors()

	# 5. Stream the starting district BEFORE placing player on exact grounded coordinates
	ensure_district_streamed(start_district)

	# 6. ONE persistent protagonist
	rage_bridge = RageBridgeScript.new()
	var spawn_world := _resolve_spawn_world(start_district, start_spawn)
	player = PlayerScript.new()
	player.rage_bridge = rage_bridge
	player.region_half_extent = WORLD_FLIGHT_EXTENT
	player.water_check_cb = Callable(self, "_is_water_at_world")
	player.surface_check_cb = Callable(self, "sample_surface_type")
	player.water_current_cb = Callable(self, "sample_water_current")
	player.setup(loader, spawn_world)
	player.set_camera_angles(deg_to_rad(-18.0), -0.22)
	add_child(player)
	player.disturbance_created.connect(_on_disturbance_created)
	player.prop_grab_changed.connect(_on_prop_grab_changed)
	player.social_action_requested.connect(_on_social_action_requested)
	player.stealth_tool_requested.connect(_on_stealth_tool_requested)
	player.player_defeated.connect(_on_player_defeated)

	# 7. ONE persistent 4-stage Golden Dragon (hidden/resting in Chapter I until awakened or sandbox)
	dragon = DragonScript.new()
	dragon.setup(loader, player)
	add_child(dragon)
	player.dragon_ref = dragon
	dragon.stage_changed.connect(_on_dragon_stage_changed)
	dragon.dragon_flame_fired.connect(_on_dragon_flame_fired)
	_dragon_awakened = (start_district != "port_of_bruges") or (opts.get("show_dragon", false) == true)
	_sync_dragon_visibility()

	# 8. Persistent 6-DOF Drone Camera
	drone_cam = DroneCamScript.new()
	add_child(drone_cam)
	drone_cam.teleport_player_requested.connect(_on_drone_teleport_player)

	# 9. ONE persistent TOTK rope/fire/keg physics coordinator
	sandbox_physics = SandboxPhysicsScript.new()
	add_child(sandbox_physics)
	sandbox_physics.setup(self, player, self, null, false)
	sandbox_physics.set_water_config(DEFAULT_WATERLINE_Y, Callable(self, "_is_water_at_world"), Callable(self, "sample_water_current"))
	sandbox_physics.loot_collected.connect(func(_id, val): _emit_status("+%d Hoard Shiny!" % val))

	# 9b. Traveling Steenweg Caravans, Wandering Friars & Inquisitor Tax Patrols on Corridors A/B/C
	corridor_traffic = CorridorTrafficScript.new()
	add_child(corridor_traffic)
	corridor_traffic.setup(self, corridors, loader)
	corridor_traffic.traffic_notice.connect(_emit_status)

	# 9c. Real-Time Physical RDR-Style Flemish River Barge Voyage System
	river_barge = RiverBargeVoyageScript.new()
	add_child(river_barge)
	river_barge.setup(self, loader)
	river_barge.voyage_notice.connect(_emit_status)
	player.sandbox_physics_ref = sandbox_physics
	dragon.set_region_config(WORLD_FLIGHT_EXTENT, Callable(self, "_is_water_at_world"), sandbox_physics)
	if corridors != null and corridors.has_method("get_ash_clues") and "ash_clues_ref" in sandbox_physics:
		for c_clue in corridors.get_ash_clues():
			sandbox_physics.ash_clues_ref.append(c_clue)
	if sandbox_physics.has_signal("ash_clue_sensed"):
		sandbox_physics.ash_clue_sensed.connect(_on_corridor_ash_clue_sensed)

	# 10. ONE shared Day/Night & Weather WorldClock3D
	world_clock = WorldClock3DScript.new()
	add_child(world_clock)
	world_clock.setup(self, player)
	if start_district == "port_of_bruges":
		world_clock.time_scale_hours_per_sec = 0.0
		world_clock.set_time_and_weather(16.8, false)
	else:
		world_clock.time_scale_hours_per_sec = 1.0 / 60.0
		world_clock.set_time_and_weather(16.8, false)

	# Re-bind active district's mirrors & aggregated actor/prop refs now that player/dragon/sandbox exist
	_bind_district_mirrors(start_district)
	_wire_slot_actors_after_spawn(start_district)
	_refresh_aggregated_refs()
	_refresh_proximity_streaming(true)


func _clear_builder_refs(builder) -> void:
	if builder == null:
		return
	if "_chunk_base_state" in builder and builder._chunk_base_state is Dictionary:
		builder._chunk_base_state.clear()
	if "_chunk_state" in builder and builder._chunk_state is Dictionary:
		builder._chunk_state.clear()
	if "settlement_layout" in builder and builder.settlement_layout != null:
		if builder.settlement_layout != builder and "world_builder" in builder.settlement_layout:
			builder.settlement_layout.world_builder = null
		builder.settlement_layout = null
	if "tree_generator" in builder:
		builder.tree_generator = null
	if "procedural_trees" in builder:
		builder.procedural_trees = null
	if "foliage_system" in builder:
		if builder.foliage_system != null and builder.foliage_system.has_method("clear_chunk_state"):
			builder.foliage_system.clear_chunk_state()
		builder.foliage_system = null
	if "world_root" in builder:
		builder.world_root = null
	if "loader" in builder:
		builder.loader = null


func _exit_tree() -> void:
	for jdid in _pending_stream_jobs.keys():
		_cancel_pending_stream_job(str(jdid))
	_pending_stream_jobs.clear()
	_prewarmed_districts.clear()
	for did in _streamed_slots.keys():
		var slot: Dictionary = _streamed_slots[did]
		var nav = slot.get("nav_region", null)
		if nav != null and is_instance_valid(nav) and nav is NavigationRegion3D:
			(nav as NavigationRegion3D).navigation_mesh = null
		_clear_builder_refs(slot.get("builder", null))
	_streamed_slots.clear()
	Village3DProceduralTrees.clear_shared_pool()
	lantern_lights.clear()
	physics_props.clear()
	npcs.clear()
	watchmen.clear()
	dawn_watchmen.clear()
	if loader != null:
		if loader.has_method("clear_caches"):
			loader.clear_caches()
		else:
			if "_scene_cache" in loader:
				loader._scene_cache.clear()
			if "_tex_cache" in loader:
				loader._tex_cache.clear()
	loader = null
	corridors = null
	world_builder = null
	env_rig = null
	rage_bridge = null
	sandbox_physics = null
	world_clock = null


func _init_corridors() -> void:
	if not ResourceLoader.exists(CORRIDORS_SCRIPT_PATH):
		return
	var CorridorsScript = load(CORRIDORS_SCRIPT_PATH)
	if CorridorsScript == null:
		return
	corridors = CorridorsScript.new()
	corridors.name = "OverworldCorridors3D"
	add_child(corridors)
	if corridors.has_method("build"):
		corridors.build(loader)


# ==============================================================================
# WORLD ATLAS CONTRACT HELPERS (with safe fallbacks during parallel edits)
# ==============================================================================

func _get_seamless_origin(district_id: String) -> Vector3:
	return WorldAtlas3DScript.get_seamless_origin(district_id)


func _get_seamless_district_at(world_pos: Vector3) -> String:
	return WorldAtlas3DScript.get_seamless_district_at(world_pos)


func _distance_to_district_edge(district_id: String, world_pos: Vector3) -> float:
	return WorldAtlas3DScript.distance_to_district_edge(district_id, world_pos)


func _get_seamless_spawn_world(district_id: String, spawn_id: String = "default") -> Vector3:
	return WorldAtlas3DScript.get_seamless_spawn_world(district_id, spawn_id)


func get_district_origin(district_id: String) -> Vector3:
	return _get_seamless_origin(district_id)


func get_player_kingdom_xz() -> Vector2:
	if player != null and is_instance_valid(player):
		return WorldAtlas3DScript.seamless_world_to_kingdom_xz(player.global_position)
	return WorldAtlas3DScript.local_to_kingdom_xz(current_district_id, Vector2.ZERO)


func get_player_local_xz() -> Vector2:
	if player != null and is_instance_valid(player):
		var rel: Vector3 = player.global_position - _get_seamless_origin(current_district_id)
		return Vector2(rel.x, rel.z)
	return Vector2.ZERO


func get_streamed_district_ids() -> Array[String]:
	var out: Array[String] = []
	for k in _streamed_slots.keys():
		out.append(str(k))
	return out


func is_district_streamed(district_id: String) -> bool:
	return _streamed_slots.has(district_id)


func is_district_streaming(district_id: String) -> bool:
	return _pending_stream_jobs.has(district_id)


func get_streaming_stats() -> Dictionary:
	return {
		"streamed": get_streamed_district_ids(),
		"pending_jobs": _pending_stream_jobs.keys(),
		"prewarmed": _prewarmed_districts.keys(),
		"last_async_stats": _last_async_stream_stats.duplicate(true),
		"loader_cache": loader.get_cache_stats() if (loader != null and loader.has_method("get_cache_stats")) else {},
	}


# ==============================================================================
# UNIFIED GROUND, SURFACE & WATER SAMPLING
# ==============================================================================

func sample_ground_y(wx: float, wz: float) -> float:
	var did := _get_seamless_district_at(Vector3(wx, 0.0, wz))
	if not did.is_empty() and _streamed_slots.has(did):
		var slot: Dictionary = _streamed_slots[did]
		var origin: Vector3 = slot["origin"]
		var builder = slot.get("builder", null)
		if builder != null and builder.has_method("sample_ground_y"):
			return float(builder.sample_ground_y(wx - origin.x, wz - origin.z))
	if corridors != null and corridors.has_method("sample_corridor_ground_y"):
		return float(corridors.sample_corridor_ground_y(wx, wz))
	return 0.0


func sample_surface_type(wpos: Vector3) -> String:
	var did := _get_seamless_district_at(wpos)
	if not did.is_empty() and _streamed_slots.has(did):
		var slot: Dictionary = _streamed_slots[did]
		var origin: Vector3 = slot["origin"]
		var builder = slot.get("builder", null)
		if builder != null and builder.has_method("sample_surface_type"):
			return str(builder.sample_surface_type(Vector3(wpos.x - origin.x, wpos.y - origin.y, wpos.z - origin.z)))
	if corridors != null and corridors.has_method("sample_corridor_surface"):
		return str(corridors.sample_corridor_surface(wpos))
	return "grass"


func is_water_at(wx: float, wz: float) -> bool:
	var did := _get_seamless_district_at(Vector3(wx, 0.0, wz))
	if not did.is_empty() and _streamed_slots.has(did):
		var slot: Dictionary = _streamed_slots[did]
		var origin: Vector3 = slot["origin"]
		var lx := wx - origin.x
		var lz := wz - origin.z
		if did == "port_of_bruges":
			return lx < -12.05
		var builder = slot.get("builder", null)
		if builder != null and builder.has_method("is_water_at"):
			return (builder.is_water_at(lx, lz) == true)
		if did == "brabant_fens":
			var bt_math = slot.get("terrain_math", null)
			if bt_math != null and bt_math.has_method("river_signed_dist"):
				var in_riv: bool = float(bt_math.river_signed_dist(lx, lz)) < 0.0
				var in_mill: bool = bt_math.has_method("millrace_signed_dist") and float(bt_math.millrace_signed_dist(lx, lz)) < 0.0
				return in_riv or in_mill
	return sample_ground_y(wx, wz) < DEFAULT_WATERLINE_Y


func _is_water_at_world(pos: Vector3) -> bool:
	if pos.y >= DEFAULT_WATERLINE_Y + 0.14:
		return false
	return is_water_at(pos.x, pos.z)


func sample_water_current(wpos: Vector3) -> Vector3:
	var did := _get_seamless_district_at(wpos)
	if not did.is_empty():
		var origin := _get_seamless_origin(did)
		var lx := wpos.x - origin.x
		var lz := wpos.z - origin.z
		match did:
			"brabant_fens":
				# Stronger current below the Weir sluice and inside the curving millrace
				var weir_boost := 1.0 + 0.55 * exp(-pow((lz + 76.0) / 22.0, 2.0))
				return Vector3(-0.46, 0.0, 1.12) * weir_boost
			"ghent_city":
				return Vector3(0.0, 0.0, 0.92)
			"heverlee_valley":
				if lx > 11.5 and lx < 20.5:
					return Vector3(0.0, 0.0, 0.72)
				return Vector3.ZERO
			"port_of_bruges":
				if lx < -12.0:
					return Vector3(-0.40, 0.0, -0.32)
				return Vector3.ZERO
	if corridors != null and corridors.has_method("sample_corridor_water_current"):
		return corridors.sample_corridor_water_current(wpos)
	return Vector3.ZERO


# ==============================================================================
# GTA-STYLE PROXIMITY DISTRICT STREAMING (Async Threaded Pre-Warm + Multi-Frame)
# ==============================================================================

func _get_district_builder_script(district_id: String):
	var path := ""
	match district_id:
		"port_of_bruges":
			path = BRUGES_BUILDER_PATH
		"ghent_city":
			path = GHENT_BUILDER_PATH
		"brabant_fens":
			path = BRABANT_BUILDER_PATH
		"heverlee_valley":
			path = HEVERLEE_BUILDER_PATH
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path)


func _get_district_required_glbs(district_id: String) -> PackedStringArray:
	var seen: Dictionary = {}
	var out: PackedStringArray = PackedStringArray()
	var scr = _get_district_builder_script(district_id)
	if scr != null and scr.has_method("get_required_glb_names"):
		for g in (scr.get_required_glb_names() as PackedStringArray):
			if not g.is_empty() and not seen.has(g):
				seen[g] = true
				out.append(g)
	# Also pre-warm each district's rigged NPC character GLBs on worker threads so populate_slot never stalls!
	var npc_glbs: Array[String] = []
	match district_id:
		"port_of_bruges":
			npc_glbs = ["char_hendrick_3d", "char_vos_3d", "char_clara_3d", "char_baker_3d", "char_inquisitor_3d", "char_dockhand_3d", "char_willem_3d", "char_watchman_3d", "char_anna_3d", "char_brotherhood_rider_3d", "dragon_golden_3d"]
		"ghent_city":
			npc_glbs = ["char_clara_3d", "char_baker_3d", "char_villager_3d", "char_vos_3d", "char_hendrick_3d", "char_dockhand_3d", "char_watchman_3d", "char_inquisitor_3d"]
		"brabant_fens":
			npc_glbs = ["char_clara_3d", "char_baker_3d", "char_willem_3d", "char_villager_3d", "char_vos_3d", "char_dockhand_3d", "char_watchman_3d", "char_inquisitor_3d", "char_hendrick_3d"]
	for ng in npc_glbs:
		if not seen.has(ng):
			seen[ng] = true
			out.append(ng)
	return out


func prewarm_district_glbs(district_id: String) -> int:
	if _streamed_slots.has(district_id) or not FALLBACK_DISTRICTS.has(district_id):
		return 0
	if _prewarmed_districts.has(district_id) or loader == null:
		return 0
	var glbs := _get_district_required_glbs(district_id)
	var queued := 0
	if loader.has_method("request_glbs_preload"):
		queued = loader.request_glbs_preload(glbs)
	_prewarmed_districts[district_id] = glbs
	return queued


func begin_async_district_stream(district_id: String) -> void:
	if _streamed_slots.has(district_id) or _pending_stream_jobs.has(district_id):
		return
	if not FALLBACK_DISTRICTS.has(district_id):
		return
	prewarm_district_glbs(district_id)
	var glbs: PackedStringArray = _prewarmed_districts.get(district_id, PackedStringArray())
	_pending_stream_jobs[district_id] = {
		"id": district_id,
		"stage": "wait_glbs",
		"origin": _get_seamless_origin(district_id),
		"root": null,
		"builder": null,
		"slot": null,
		"pop_state": {},
		"glbs": glbs,
		"started_ms": Time.get_ticks_msec(),
		"frames_spent": 0,
		"peak_frame_ms": 0.0,
		"peak_stage": "",
		"top_frames": [],
		"total_main_ms": 0.0,
		"stage_ms": {},
	}


func _cancel_pending_stream_job(district_id: String) -> void:
	if not _pending_stream_jobs.has(district_id):
		return
	var job: Dictionary = _pending_stream_jobs[district_id]
	var slot_v = job.get("slot", null)
	if slot_v is Dictionary:
		var nav = (slot_v as Dictionary).get("nav_region", null)
		if nav != null and is_instance_valid(nav) and nav is NavigationRegion3D:
			(nav as NavigationRegion3D).navigation_mesh = null
	_clear_builder_refs(job.get("builder", null))
	var jroot: Node3D = job.get("root", null)
	if jroot != null and is_instance_valid(jroot):
		jroot.queue_free()
	_pending_stream_jobs.erase(district_id)


func _step_single_stream_job(job: Dictionary, sync_flush: bool = false) -> bool:
	var did: String = str(job["id"])
	var stage: String = str(job["stage"])
	var detail_label: String = stage
	var t0 := Time.get_ticks_usec()

	match stage:
		"wait_glbs":
			if loader != null and loader.has_method("poll_glb_preloads"):
				loader.poll_glb_preloads(32 if sync_flush else 6)
			var glbs: PackedStringArray = job["glbs"]
			var rem := 0
			if loader != null and loader.has_method("get_pending_preload_count"):
				rem = loader.get_pending_preload_count(glbs)
			if rem == 0 or sync_flush:
				job["stage"] = "begin_base"
		"begin_base":
			var origin: Vector3 = job["origin"]
			var slot_root := Node3D.new()
			slot_root.name = "District_" + did
			slot_root.position = origin
			slot_root.visible = false
			world_root.add_child(slot_root)
			var builder = _instantiate_district_builder(did)
			if builder != null:
				if "open_world_mode" in builder:
					builder.open_world_mode = true
				if builder.has_method("begin_chunked_base"):
					builder.begin_chunked_base(slot_root, loader)
					job["stage"] = "step_base"
				elif builder.has_method("build_base"):
					builder.build_base(slot_root, loader)
					job["stage"] = "begin_layout"
				elif builder.has_method("build"):
					builder.build(slot_root, loader)
					job["stage"] = "post_layout"
			else:
				job["stage"] = "populate_slot"
			job["root"] = slot_root
			job["builder"] = builder
		"step_base":
			var builder = job.get("builder", null)
			if builder != null and "_chunk_base_state" in builder and builder._chunk_base_state is Dictionary:
				detail_label = "step_base:%s" % str(builder._chunk_base_state.get("stage", ""))
			if builder != null and builder.has_method("step_chunked_base"):
				var base_done: bool = builder.step_chunked_base(999.0 if sync_flush else ASYNC_STREAM_FRAME_BUDGET_MS, sync_flush)
				if base_done:
					job["stage"] = "begin_layout"
			else:
				job["stage"] = "begin_layout"
		"begin_layout":
			var builder = job.get("builder", null)
			if builder != null and builder.has_method("begin_chunked_layout"):
				builder.begin_chunked_layout(loader)
				job["stage"] = "step_layout"
			else:
				job["stage"] = "post_layout"
		"step_layout":
			var builder = job.get("builder", null)
			if builder != null and "_chunk_state" in builder and builder._chunk_state is Dictionary:
				detail_label = "step_layout:%s" % str(builder._chunk_state.get("stage", ""))
			if builder != null and builder.has_method("step_chunked_layout"):
				var done: bool = builder.step_chunked_layout(999.0 if sync_flush else ASYNC_STREAM_FRAME_BUDGET_MS, sync_flush)
				if done:
					job["stage"] = "post_layout"
			else:
				job["stage"] = "post_layout"
		"post_layout":
			var builder = job.get("builder", null)
			if builder != null and builder.has_method("build_post_layout"):
				builder.build_post_layout()
			job["stage"] = "populate_slot"
		"populate_slot":
			var pop_state: Dictionary = job["pop_state"]
			if pop_state.is_empty():
				var builder = job.get("builder", null)
				var slot_root: Node3D = job.get("root", null)
				var origin: Vector3 = job["origin"]
				var slot := _make_empty_slot(did, slot_root, builder, origin)
				job["slot"] = slot
				_begin_chunked_populate(slot, pop_state)
			detail_label = "populate:%s" % str(pop_state.get("stage", ""))
			var pop_done: bool = _step_chunked_populate(job["slot"] as Dictionary, pop_state, 999.0 if sync_flush else ASYNC_STREAM_FRAME_BUDGET_MS, sync_flush)
			if pop_done:
				pop_state.clear()
				job["stage"] = "bake_navmesh"
		"bake_navmesh":
			var slot_root: Node3D = job.get("root", null)
			var slot: Dictionary = job["slot"]
			_bake_slot_navmesh(slot, not sync_flush)
			if slot_root != null and is_instance_valid(slot_root):
				slot_root.visible = true
			_commit_streamed_slot(slot)
			var dt_ms := float(Time.get_ticks_usec() - t0) * 0.001
			_record_stream_frame_metric(job, stage, detail_label, dt_ms)
			_last_async_stream_stats[did] = {
				"frames": int(job["frames_spent"]),
				"peak_frame_ms": snappedf(float(job["peak_frame_ms"]), 0.01),
				"peak_stage": str(job["peak_stage"]),
				"top_frames": (job["top_frames"] as Array).duplicate(),
				"total_main_ms": snappedf(float(job["total_main_ms"]), 0.01),
				"wall_ms": Time.get_ticks_msec() - int(job["started_ms"]),
				"sync_flushed": sync_flush,
				"stage_ms": (job["stage_ms"] as Dictionary).duplicate(),
			}
			_pending_stream_jobs.erase(did)
			return true

	var step_ms := float(Time.get_ticks_usec() - t0) * 0.001
	_record_stream_frame_metric(job, stage, detail_label, step_ms)
	return false


func _record_stream_frame_metric(job: Dictionary, stage: String, detail_label: String, dt_ms: float) -> void:
	var smap: Dictionary = job["stage_ms"]
	smap[stage] = snappedf(float(smap.get(stage, 0.0)) + dt_ms, 0.01)
	job["frames_spent"] = int(job["frames_spent"]) + 1
	job["total_main_ms"] = float(job["total_main_ms"]) + dt_ms
	if dt_ms > float(job["peak_frame_ms"]):
		job["peak_frame_ms"] = dt_ms
		job["peak_stage"] = detail_label
	var tops: Array = job["top_frames"]
	tops.append({"stage": detail_label, "ms": snappedf(dt_ms, 0.1)})
	tops.sort_custom(func(a, b): return float(a["ms"]) > float(b["ms"]))
	if tops.size() > 5:
		tops.resize(5)


func _step_async_district_streams() -> void:
	if loader != null and loader.has_method("poll_glb_preloads"):
		loader.poll_glb_preloads(6)
	if _pending_stream_jobs.is_empty():
		return
	# Advance the closest approaching district job by one time-budgeted slice per frame
	var best_did := ""
	var best_d := 1e9
	var ppos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else Vector3.ZERO
	for jdid in _pending_stream_jobs.keys():
		var d := _distance_to_district_edge(str(jdid), ppos)
		if d < best_d:
			best_d = d
			best_did = str(jdid)
	if best_did.is_empty():
		return
	var job: Dictionary = _pending_stream_jobs[best_did]
	_step_single_stream_job(job, false)


func ensure_district_streamed(district_id: String) -> void:
	if _streamed_slots.has(district_id):
		return
	if not FALLBACK_DISTRICTS.has(district_id):
		return

	# If an async background job is already underway for this district, flush its remaining stages cleanly!
	if _pending_stream_jobs.has(district_id):
		var guard := 0
		while _pending_stream_jobs.has(district_id) and guard < 512:
			_step_single_stream_job(_pending_stream_jobs[district_id], true)
			guard += 1
		if _streamed_slots.has(district_id):
			return
		# Safety net: if flush ever failed to complete, tear down partial job so we never spawn duplicates!
		_cancel_pending_stream_job(district_id)

	var origin := _get_seamless_origin(district_id)
	var slot_root := Node3D.new()
	slot_root.name = "District_" + district_id
	slot_root.position = origin
	world_root.add_child(slot_root)

	var builder = _instantiate_district_builder(district_id)
	if builder != null:
		if "open_world_mode" in builder:
			builder.open_world_mode = true
		if builder.has_method("build"):
			builder.build(slot_root, loader)

	_finalize_streamed_slot(district_id, slot_root, builder, origin)


func _make_empty_slot(district_id: String, slot_root: Node3D, builder, origin: Vector3) -> Dictionary:
	return {
		"id": district_id,
		"root": slot_root,
		"builder": builder,
		"origin": origin,
		"nav_region": null,
		"diegetic": null,
		"interiors": null,
		"crime_mgr": null,
		"living_world": null,
		"farm": null,
		"capers": null,
		"farm_hoard": null,
		"tithe_caper": null,
		"ledge_system": null,
		"npcs": [],
		"watchmen": [],
		"portals": [],
		"bailiff_npc": null,
		"east_portal": null,
		"west_portal": null,
		"brabant_portal": null,
		"barge_portal": null,
		"state": {},
	}


func _create_and_populate_slot(district_id: String, slot_root: Node3D, builder, origin: Vector3, bake_nav_now: bool = true) -> Dictionary:
	var slot := _make_empty_slot(district_id, slot_root, builder, origin)
	var pop_state: Dictionary = {}
	_begin_chunked_populate(slot, pop_state)
	while not _step_chunked_populate(slot, pop_state, 999.0, true):
		pass
	if bake_nav_now:
		_bake_slot_navmesh(slot, false)
	return slot


func _begin_chunked_populate(slot: Dictionary, pop_state: Dictionary) -> void:
	var did: String = str(slot["id"])
	pop_state["did"] = did
	pop_state["stage"] = "start"
	pop_state["npc_idx"] = 0
	pop_state["npc_defs"] = []


func _step_chunked_populate(slot: Dictionary, pop_state: Dictionary, budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	var did: String = str(pop_state.get("did", ""))
	match did:
		"port_of_bruges":
			_populate_bruges_slot(slot)
			return true
		"heverlee_valley":
			_populate_heverlee_slot(slot)
			return true
		"ghent_city":
			return _step_populate_ghent_slot(slot, pop_state, budget_ms, sync_flush)
		"brabant_fens":
			return _step_populate_brabant_slot(slot, pop_state, budget_ms, sync_flush)
	return true


func _bake_slot_navmesh(slot: Dictionary, use_async: bool = true) -> void:
	var did: String = str(slot.get("id", ""))
	var root: Node3D = slot.get("root", null)
	if root == null or not is_instance_valid(root):
		return
	var interiors = slot.get("interiors", null)
	var doors: Array = interiors.push_doors if (interiors != null and "push_doors" in interiors) else []
	match did:
		"ghent_city":
			slot["nav_region"] = NavMeshBuilderScript.build_for_region(root, root, {
				"waterline_y": -0.45,
				"half_extent": 134.0,
				"push_doors": doors,
				"async_bake": use_async,
			})
		"brabant_fens":
			slot["nav_region"] = NavMeshBuilderScript.build_for_region(root, root, {
				"waterline_y": -0.50,
				"half_extent": 182.0,
				"push_doors": doors,
				"async_bake": use_async,
			})


func _commit_streamed_slot(slot: Dictionary) -> void:
	var district_id: String = str(slot["id"])
	var builder = slot.get("builder", null)
	if corridors != null and corridors.has_method("set_district_streamed"):
		corridors.set_district_streamed(district_id, true)
	_streamed_slots[district_id] = slot

	# Claim persistent warhorse once if Brabant spawns one
	if warhorse == null and builder != null and "horse_mount_node" in builder and builder.horse_mount_node != null and is_instance_valid(builder.horse_mount_node):
		var hnode: Node3D = builder.horse_mount_node
		var h_gpos := hnode.global_position
		if hnode.get_parent() != null:
			hnode.get_parent().remove_child(hnode)
		add_child(hnode)
		hnode.global_position = h_gpos
		if "_ground_cb" in hnode:
			hnode._ground_cb = Callable(self, "sample_ground_y")
		warhorse = hnode
		builder.horse_mount_node = null

	# Wire player/dragon/warhorse if already spawned (e.g. streamed while traversing!)
	if player != null and is_instance_valid(player):
		_wire_slot_actors_after_spawn(district_id)

	if district_id == current_district_id:
		_bind_district_mirrors(district_id)
	_refresh_aggregated_refs()


func _finalize_streamed_slot(district_id: String, slot_root: Node3D, builder, origin: Vector3) -> void:
	var slot := _create_and_populate_slot(district_id, slot_root, builder, origin, true)
	_commit_streamed_slot(slot)


func unload_district(district_id: String) -> void:
	if not _streamed_slots.has(district_id):
		return
	if district_id == current_district_id:
		return
	if player != null and is_instance_valid(player):
		if _distance_to_district_edge(district_id, player.global_position) < STREAM_UNLOAD_DIST:
			return
	_force_free_slot(district_id)
	if corridors != null and corridors.has_method("set_district_streamed"):
		corridors.set_district_streamed(district_id, false)
	_refresh_aggregated_refs()


func _force_free_slot(district_id: String) -> void:
	if not _streamed_slots.has(district_id):
		return
	var slot: Dictionary = _streamed_slots[district_id]
	_clear_builder_refs(slot.get("builder", null))
	var slot_root: Node3D = slot.get("root", null)
	if slot_root != null and is_instance_valid(slot_root):
		slot_root.queue_free()
	_streamed_slots.erase(district_id)


func _refresh_proximity_streaming(force_adjacent: bool = false) -> void:
	if player == null or not is_instance_valid(player):
		return
	var ppos: Vector3 = player.global_position
	for did in DISTRICT_ORDER:
		var edge_d := _distance_to_district_edge(did, ppos)
		if did == current_district_id:
			ensure_district_streamed(did)
		elif edge_d <= STREAM_LOAD_DIST:
			begin_async_district_stream(did)
		elif edge_d <= PREWARM_GLB_DIST:
			prewarm_district_glbs(did)
		elif not force_adjacent and edge_d >= STREAM_UNLOAD_DIST:
			_cancel_pending_stream_job(did)
			unload_district(did)


func _instantiate_district_builder(district_id: String):
	var ScriptRes = _get_district_builder_script(district_id)
	return ScriptRes.new() if ScriptRes != null else null


func _refresh_aggregated_refs() -> void:
	var all_props: Array[RigidBody3D] = []
	var all_npcs: Array = []
	var all_lights: Array = []
	for did in _streamed_slots.keys():
		var slot: Dictionary = _streamed_slots[did]
		var builder = slot.get("builder", null)
		if builder != null:
			if "physics_props" in builder:
				for p in builder.physics_props:
					if is_instance_valid(p):
						all_props.append(p)
			if "lantern_lights" in builder:
				for ll in builder.lantern_lights:
					if is_instance_valid(ll):
						all_lights.append(ll)
		for n in slot.get("npcs", []):
			if is_instance_valid(n):
				all_npcs.append(n)

	lantern_lights = all_lights
	physics_props = all_props
	if player != null and is_instance_valid(player):
		player.world_props_ref = all_props
		player.npcs_ref = all_npcs
		if warhorse != null and is_instance_valid(warhorse):
			player.horse_ref = warhorse
	if dragon != null and is_instance_valid(dragon):
		dragon.props_ref = all_props
		dragon.npcs_ref = all_npcs
	if sandbox_physics != null:
		if "world_props" in sandbox_physics:
			sandbox_physics.world_props = all_props
		if sandbox_physics.has_method("set_world_props"):
			sandbox_physics.set_world_props(all_props)
		if sandbox_physics.has_method("refresh_props"):
			sandbox_physics.refresh_props(all_props)


func _bind_district_mirrors(district_id: String) -> void:
	if not _streamed_slots.has(district_id):
		return
	var slot: Dictionary = _streamed_slots[district_id]
	region_id = district_id
	current_district_id = district_id
	region_display_name = WorldAtlas3DScript.get_region_name(district_id)
	world_origin = slot["origin"]
	world_builder = slot.get("builder", null)
	interior_mgr = slot.get("interiors", null)
	crime_mgr = slot.get("crime_mgr", null)
	living_world = slot.get("living_world", null)
	farm_mgr_3d = slot.get("farm", null)
	capers_3d = slot.get("capers", null)
	farm_hoard = slot.get("farm_hoard", null)
	tithe_caper = slot.get("tithe_caper", null)
	nav_region = slot.get("nav_region", null)
	diegetic_prompts = slot.get("diegetic", null)
	east_border_portal = slot.get("east_portal", null)
	west_border_portal = slot.get("west_portal", null)
	brabant_portal = slot.get("brabant_portal", null)
	barge_portal = slot.get("barge_portal", null)
	bailiff_npc = slot.get("bailiff_npc", null)
	npcs = slot.get("npcs", [])
	watchmen = slot.get("watchmen", [])

	if player != null and is_instance_valid(player):
		player.interior_mgr_ref = interior_mgr
	if sandbox_physics != null and "interior_mgr" in sandbox_physics:
		sandbox_physics.interior_mgr = interior_mgr


func _wire_slot_actors_after_spawn(district_id: String) -> void:
	if not _streamed_slots.has(district_id) or player == null or not is_instance_valid(player):
		return
	var slot: Dictionary = _streamed_slots[district_id]
	for n in slot.get("npcs", []):
		if is_instance_valid(n) and "player" in n:
			n.player = player
	var lw = slot.get("living_world", null)
	if lw != null and "player_ref" in lw:
		lw.player_ref = player
	var farm = slot.get("farm", null)
	if farm != null and "livestock_nodes" in farm and dragon != null and is_instance_valid(dragon):
		for lv in farm.livestock_nodes:
			if is_instance_valid(lv) and not dragon.livestock_ref.has(lv):
				dragon.livestock_ref.append(lv)


# ==============================================================================
# DISTRICT POPULATORS (All local children under slot.root -> clean auto-unload!)
# ==============================================================================

func _slot_grounded_local(slot: Dictionary, lx: float, lz: float, y_off: float = 0.0) -> Vector3:
	var builder = slot.get("builder", null)
	var gy := 0.0
	if builder != null and builder.has_method("sample_ground_y"):
		gy = float(builder.sample_ground_y(lx, lz))
	return Vector3(lx, gy + y_off, lz)


func _spawn_slot_npc(slot: Dictionary, p_name: String, is_w: bool, route_local: Array[Vector3], tint: Color, glb: String = "", faction: String = "townfolk", is_bailiff: bool = false):
	var root: Node3D = slot["root"]
	var npc = NpcAIScript.new()
	if "faction" in npc:
		npc.faction = faction
	var pts: Array[Vector3] = route_local.duplicate()
	if pts.is_empty():
		pts.append(Vector3.ZERO)
	npc.setup(loader, p_name, is_w, pts, tint, player, glb)
	npc.patrol_enabled = (route_local.size() > 1)
	if faction == "inquisitor" and "is_hostile_zone" in npc:
		npc.is_hostile_zone = true
	root.add_child(npc)
	npc.position = pts[0]
	var npcs_arr: Array = slot["npcs"]
	npcs_arr.append(npc)
	if is_w:
		var w_arr: Array = slot["watchmen"]
		w_arr.append(npc)
	if is_bailiff:
		slot["bailiff_npc"] = npc
	return npc


func _attach_portal(slot: Dictionary, cfg: Dictionary, local_pos: Vector3, rot_y_deg: float, is_road: bool = true) -> Node3D:
	var root: Node3D = slot["root"]
	var portal = BorderPortalScript.new()
	portal.position = local_pos
	portal.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	if is_road and "seamless_mode" in portal:
		portal.seamless_mode = true
	root.add_child(portal)
	portal.setup(cfg)
	if is_road and portal.has_signal("seamless_crossing"):
		portal.seamless_crossing.connect(_on_seamless_portal_crossing)
	portal.portal_triggered.connect(_on_portal_triggered)
	var plist: Array = slot["portals"]
	plist.append(portal)
	return portal


func _populate_bruges_slot(slot: Dictionary) -> void:
	var root: Node3D = slot["root"]
	var builder = slot["builder"]
	var interiors = InteriorMgrScript.new()
	root.add_child(interiors)
	interiors.build_custom_interiors(builder, [
		{
			"id": "willem_cottage",
			"label": "Uncle Willem's Cottage",
			"building_pos": [24.0, 16.0],
			"yaw_deg": -90.0,
			"door_local": [0.0, 0.56, 2.74],
			"door_size": [1.24, 2.28],
			"room_size": [7.2, 3.0, 4.8],
			"floor_y_local": 0.56,
			"hearth_local": [1.9, 1.38, -2.15],
		}
	])
	slot["interiors"] = interiors

	var npc_hendrick = _spawn_slot_npc(slot, "Shipmaster Hendrik", false, [Vector3(-16.2, 0.72, 1.2)], Color.WHITE, "char_hendrick_3d")
	var npc_vos = _spawn_slot_npc(slot, "Quartermaster Vos", false, [Vector3(-2.4, 0.08, -10.8)], Color.WHITE, "char_vos_3d")
	var clara_r = _spawn_slot_npc(slot, "Clara", false, [Vector3(17.5, 0.08, -11.4)], Color.WHITE, "char_clara_3d")
	var npc_baker = _spawn_slot_npc(slot, "Baker Pieter", false, [Vector3(6.2, 0.08, 8.6)], Color.WHITE, "char_baker_3d")
	var npc_herald = _spawn_slot_npc(slot, "Church Inquisitor", true, [Vector3(8.8, 0.72, -2.5)], Color.WHITE, "char_inquisitor_3d", "inquisitor")
	var npc_jan = _spawn_slot_npc(slot, "Dockhand Jan", false, [Vector3(-8.4, 0.08, 12.2)], Color(0.86, 0.94, 0.84), "char_dockhand_3d")
	var npc_piet = _spawn_slot_npc(slot, "Dockhand Piet", false, [Vector3(-5.8, 0.08, 4.2)], Color(0.94, 0.88, 0.78), "char_dockhand_3d")
	var npc_willem = _spawn_slot_npc(slot, "Uncle Willem", false, [Vector3(24.6, 0.62, 15.2)], Color.WHITE, "char_willem_3d")
	var clara_h = _spawn_slot_npc(slot, "Clara", false, [Vector3(24.2, 0.62, 17.1)], Color.WHITE, "char_clara_3d")
	slot["state"]["hendrick"] = npc_hendrick
	slot["state"]["vos"] = npc_vos
	slot["state"]["clara_rope"] = clara_r
	slot["state"]["clara_home"] = clara_h
	slot["state"]["baker"] = npc_baker
	slot["state"]["herald"] = npc_herald
	slot["state"]["jan"] = npc_jan
	slot["state"]["piet"] = npc_piet
	slot["state"]["willem"] = npc_willem

	# Brotherhood ambush cast (hidden until dawn Church Square ambush beat)
	var npc_anna = _spawn_slot_npc(slot, "Captain Anna", false, [Vector3(6.8, 0.08, -1.8)], Color.WHITE, "char_anna_3d")
	var npc_rider_l = _spawn_slot_npc(slot, "Brotherhood Rider", false, [Vector3(4.2, 0.08, 0.2)], Color.WHITE, "char_brotherhood_rider_3d")
	var npc_rider_r = _spawn_slot_npc(slot, "Brotherhood Rider", false, [Vector3(8.0, 0.08, 1.4)], Color.WHITE, "char_brotherhood_rider_3d")
	for a in [npc_anna, npc_rider_l, npc_rider_r]:
		if a != null:
			a.patrol_enabled = false
			a.visible = false
			a.set_physics_process(false)
			a.collision_layer = 0
	slot["state"]["anna"] = npc_anna
	slot["state"]["rider_l"] = npc_rider_l
	slot["state"]["rider_r"] = npc_rider_r

	# Dawn Watchmen (hidden until dawn missing-Clara clue beat) with visible ground lantern sight-cones
	var dw_list: Array = []
	var dw_cones: Array = []
	for dw_cfg in [
		["Church Watchman", [Vector3(2.0, 0.08, 5.2), Vector3(13.5, 0.08, 5.2), Vector3(13.5, 0.08, 11.2), Vector3(2.0, 0.08, 11.2)]],
		["Church Watchman", [Vector3(-3.5, 0.08, -2.5), Vector3(-3.5, 0.08, 8.0), Vector3(4.5, 0.08, 8.0), Vector3(4.5, 0.08, -2.5)]],
		["Church Watchman", [Vector3(13.5, 0.08, -8.5), Vector3(5.0, 0.08, -8.5), Vector3(5.0, 0.08, -1.5)]],
	]:
		var typed_pts: Array[Vector3] = []
		for pt in dw_cfg[1]:
			typed_pts.append(pt as Vector3)
		var dw = _spawn_slot_npc(slot, str(dw_cfg[0]), true, typed_pts, Color(0.84, 0.86, 0.94), "char_watchman_3d", "inquisitor")
		if dw != null:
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
			cone.visible = false
			if "visual_root" in dw and dw.visual_root != null:
				dw.visual_root.add_child(cone)
			else:
				dw.add_child(cone)
			dw_cones.append(cone)
			dw.visible = false
			dw.set_physics_process(false)
			dw.collision_layer = 0
			dw_list.append(dw)
	slot["state"]["dawn_watchmen"] = dw_list
	slot["state"]["dawn_cones"] = dw_cones
	dawn_watchmen = dw_list

	var vir := Node3D.new()
	vir.name = "VirelaiDragon"
	vir.position = Vector3(11.0, 22.0, -18.0)
	var vir_glb: Node3D = loader.instantiate_glb("dragon_golden_3d")
	if vir_glb != null:
		vir_glb.scale = Vector3.ONE * 1.85
		for mi in vir_glb.find_children("*", "MeshInstance3D", true, false):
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
		var ap_list := vir_glb.find_children("*", "AnimationPlayer", true, false)
		if not ap_list.is_empty():
			var vap := ap_list[0] as AnimationPlayer
			for preferred in ["Fly", "Hover", "Glide", "Idle"]:
				if vap.has_animation(preferred):
					vap.get_animation(preferred).loop_mode = Animation.LOOP_LINEAR
					vap.play(preferred)
					break
		vir.add_child(vir_glb)
	vir.visible = false
	root.add_child(vir)
	slot["state"]["virelai"] = vir
	virelai_node = vir

	var ch1 = BrugesCh1Script.new()
	root.add_child(ch1)
	ch1.setup(self, slot)
	ch1._sync_clara_location("ropewalk")
	slot["bruges_ch1"] = ch1

	# East Steenstraat Border Archway connecting seamlessly onto the Bruges-Ghent Polder Causeway
	_attach_portal(slot, {
		"portal_id": "bruges_east_causeway",
		"portal_kind": "road",
		"style": "city_gate",
		"target_region": "ghent_city",
		"target_spawn": "default",
		"banner_title": "FLANDERS CAUSEWAY",
		"banner_sub": "Bruges Polders → Grand City of Ghent",
		"sign_text": "EAST STEENWEG\nGHENT →",
		"arm_delay": 2.0,
	}, Vector3(34.5, 0.0, 4.0), 90.0, true)

	var bp = _attach_portal(slot, {
		"portal_id": "zwin_harbor_barge",
		"portal_kind": "barge",
		"target_region": "ghent_city",
		"target_spawn": "barge_landing",
		"banner_title": "GRAND CITY OF GHENT",
		"banner_sub": "Korenlei Quay • River Leie & Gravensteen",
		"sign_text": "ZWIN CANAL BARGE\nGHENT • BRABANT",
		"arm_delay": 0.0,
	}, Vector3(-9.8, 0.0, 18.0), 90.0, false)
	slot["barge_portal"] = bp

	var dp = DiegeticPromptScript.new()
	root.add_child(dp)
	dp.register_prompt("zwin_barge_bell", Vector3(-9.8, 0.0, 18.0), "barge", Callable(), 11.0, 4.2, 2.35, true)
	slot["diegetic"] = dp


func _step_populate_ghent_slot(slot: Dictionary, pop_state: Dictionary, budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	var root: Node3D = slot["root"]
	var builder = slot["builder"]
	var sample_cb := Callable(builder, "sample_ground_y") if (builder != null and builder.has_method("sample_ground_y")) else Callable(self, "sample_ground_y")
	var stage: String = str(pop_state.get("stage", "start"))
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)

	while stage != "done":
		match stage:
			"start":
				var interiors = InteriorMgrScript.new()
				root.add_child(interiors)
				interiors.build_interiors(builder, GHENT_LAYOUT_JSON)
				slot["interiors"] = interiors

				var cm = OrganicCrimeScript.new()
				root.add_child(cm)
				cm.setup({
					"sample_ground_cb": sample_cb,
					"poster_spots": [
						{"pos": _slot_grounded_local(slot, -18.5, 11.5, 1.55), "rot_y": deg_to_rad(90.0)},
						{"pos": _slot_grounded_local(slot, 55.0, -14.5, 1.55), "rot_y": deg_to_rad(-90.0)},
						{"pos": _slot_grounded_local(slot, -38.0, 18.0, 1.55), "rot_y": 0.0},
					],
					"alarm_bells": [_slot_grounded_local(slot, 52.0, -14.0, 0.0)],
					"ward_bells": [
						{"pos": _slot_grounded_local(slot, -40.5, -45.0, 0.0), "radius": 40.0, "label": "Gravensteen Acoustic Ward-Bell"},
					],
					"dye_tub_pos": _slot_grounded_local(slot, -34.0, 20.0, 0.0),
					"evidence_chest_pos": _slot_grounded_local(slot, 65.6, -10.8, 0.78),
					"bailiff_pos": _slot_grounded_local(slot, 60.0, -8.0, 0.0),
				})
				cm.alarm_rung.connect(func(_p): _emit_status("Vrijdagmarkt alarm rung! Watch converging!"))
				cm.ward_bell_disrupted_dragon.connect(_on_ward_bell_disrupted_dragon)
				cm.ward_bell_disabled.connect(func(_p, lbl): _emit_status("%s silenced! Skies above Gravensteen are clear." % lbl))
				cm.poster_torn.connect(func(rem): _emit_status("Wanted poster torn! (%d remaining)" % rem))
				slot["crime_mgr"] = cm

				pop_state["npc_defs"] = [
					{"name": "Innkeeper Greet", "faction": "townfolk", "watch": false, "glb": "char_clara_3d", "tint": Color(0.68, 0.36, 0.32), "pts": [Vector2(-44.0, 22.0), Vector2(-39.5, 22.0)]},
					{"name": "Baker Hendrik", "faction": "townfolk", "watch": false, "glb": "char_baker_3d", "tint": Color(0.84, 0.70, 0.50), "pts": [Vector2(20.0, 38.0), Vector2(18.0, 28.0)]},
					{"name": "Weaver Katlijn", "faction": "townfolk", "watch": false, "glb": "char_villager_3d", "tint": Color(0.44, 0.56, 0.42), "pts": [Vector2(-34.0, 16.0), Vector2(-28.0, 12.0)]},
					{"name": "Grain-Factor Lieven", "faction": "merchant", "watch": false, "glb": "char_vos_3d", "tint": Color(0.56, 0.40, 0.26), "pts": [Vector2(-16.0, -10.0), Vector2(-16.5, 10.0)]},
					{"name": "Silk-Master Arnout", "faction": "merchant", "watch": false, "glb": "char_hendrick_3d", "tint": Color(0.46, 0.32, 0.52), "pts": [Vector2(44.5, -12.0), Vector2(52.0, -12.0)]},
					{"name": "Craneman Jozef", "faction": "merchant", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.56, 0.44, 0.30), "pts": [Vector2(-17.5, 36.0), Vector2(-16.5, 42.0)]},
					{"name": "Bailiff De Vries", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.26, 0.34, 0.58), "is_bailiff": true, "pts": [Vector2(58.5, -8.0), Vector2(56.0, -11.5)]},
					{"name": "Watchman Maerten", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.26, 0.36, 0.54), "pts": [Vector2(-14.0, 0.0), Vector2(0.0, 0.0), Vector2(14.0, 0.0)]},
					{"name": "Watchman Stijn", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.26, 0.36, 0.54), "pts": [Vector2(86.0, 2.0), Vector2(98.0, 4.0)]},
					{"name": "Boatman Klaas", "faction": "smuggler", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.28, 0.36, 0.34), "pts": [Vector2(-16.8, 46.0), Vector2(-17.5, 50.0)]},
					{"name": "Oarsman Fons", "faction": "smuggler", "watch": false, "glb": "char_villager_3d", "tint": Color(0.30, 0.40, 0.34), "pts": [Vector2(-15.5, -28.0), Vector2(-16.5, -36.0)]},
					{"name": "Inquisitor Castellan Balthasar", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.56, 0.14, 0.14), "pts": [Vector2(-48.0, -54.0), Vector2(-52.0, -48.0)]},
				]
				pop_state["npc_idx"] = 0
				pop_state["stage"] = "npcs"
				stage = "npcs"
				if not sync_flush:
					return false
			"npcs":
				var defs: Array = pop_state["npc_defs"]
				var idx: int = int(pop_state["npc_idx"])
				var cm = slot["crime_mgr"]
				var interiors = slot["interiors"]
				var spawned := 0
				while idx < defs.size():
					var d: Dictionary = defs[idx]
					var rpts: Array[Vector3] = []
					for pt in d["pts"]:
						rpts.append(_slot_grounded_local(slot, pt.x, pt.y, 0.08))
					var n = _spawn_slot_npc(slot, str(d["name"]), (d["watch"] == true), rpts, d["tint"], str(d["glb"]), str(d["faction"]), (d.get("is_bailiff", false) == true))
					n.crime_system_ref = cm
					if "push_doors_ref" in n:
						n.push_doors_ref = interiors.push_doors
					idx += 1
					spawned += 1
					if not sync_flush and (spawned >= 3 or (Time.get_ticks_usec() - t0) >= budget_usec):
						break
				pop_state["npc_idx"] = idx
				if idx >= defs.size():
					for n in slot["npcs"]:
						n.watchmen_ref = slot["watchmen"]
						n.all_npcs_ref = slot["npcs"]
					pop_state["stage"] = "systems"
					stage = "systems"
				if not sync_flush:
					return false
			"systems":
				var cm = slot["crime_mgr"]
				var lw = LivingWorldScript.new()
				root.add_child(lw)
				lw.setup({
					"npcs_ref": slot["npcs"],
					"player_ref": player,
					"crime_ref": cm,
					"sample_ground_cb": sample_cb,
					"asset_loader": loader,
					"encounter_anchors": [
						{"pos": _slot_grounded_local(slot, -16.0, 12.0, 0.0), "tag": "quay"},
						{"pos": _slot_grounded_local(slot, 48.0, -10.0, 0.0), "tag": "market"},
						{"pos": _slot_grounded_local(slot, -42.0, 22.0, 0.0), "tag": "tavern"},
					],
				})
				lw.encounter_started.connect(func(_eid, title, _pos): _emit_status("Nearby: %s" % title))
				lw.encounter_resolved.connect(func(_eid, outcome): _emit_status(outcome))
				slot["living_world"] = lw

				var bp_east = _attach_portal(slot, {
					"portal_id": "brabantpoort_east",
					"portal_kind": "road",
					"target_region": "brabant_fens",
					"target_spawn": "west_gate",
					"banner_title": "BRABANT MILL-WEIR",
					"banner_sub": "Reed-Fens • Water-Mill & Inquisitor Bastion",
					"sign_text": "BRABANTPOORT\nBRABANT FENS →",
					"arm_delay": 1.6,
				}, _slot_grounded_local(slot, 108.0, 4.0, 0.0), 90.0, true)
				slot["brabant_portal"] = bp_east

				var barge = _attach_portal(slot, {
					"portal_id": "korenlei_barge",
					"portal_kind": "barge",
					"target_region": "brabant_fens",
					"target_spawn": "smuggler",
					"banner_title": "BRABANT MILL-WEIR",
					"banner_sub": "Smuggler's Reed Quay • River Leie Barge",
					"sign_text": "KORENLEI QUAY\nBARGE TO BRABANT",
					"arm_delay": 0.0,
				}, _slot_grounded_local(slot, -15.5, 46.0, 0.0), -90.0, false)
				slot["barge_portal"] = barge

				slot["state"] = {"toll_broken": false, "culvert_entered": false, "silk_looted": false, "caper_done": false}

				# Wire Diegetic Spatial Prompts inside the seamless overworld slot (NavMesh baked in _bake_slot_navmesh)
				var g_dp = DiegeticPromptScript.new()
				root.add_child(g_dp)
				g_dp.register_prompt("ghent_toll_winch", _slot_grounded_local(slot, 13.5, -34.0, 0.0), "winch", Callable(), 11.0, 4.2, 2.35, true)
				g_dp.register_prompt("ghent_culvert", _slot_grounded_local(slot, -44.0, -44.0, 0.0), "culvert", Callable(), 10.5, 4.0, 2.0, true)
				g_dp.register_prompt("ghent_silk_coffer", _slot_grounded_local(slot, -56.0, -56.0, 0.0), "chest", Callable(), 9.5, 3.8, 1.9, true)
				g_dp.register_prompt("ghent_alarm_bell", _slot_grounded_local(slot, 52.0, -14.0, 0.0), "bell", Callable(), 10.0, 4.0, 2.6, true)
				g_dp.register_prompt("ghent_dye_tub", _slot_grounded_local(slot, -34.0, 20.0, 0.0), "dye", Callable(), 9.5, 3.6, 1.85, true)
				g_dp.register_prompt("ghent_evidence_chest", _slot_grounded_local(slot, 65.6, -10.8, 0.78), "chest", Callable(), 9.0, 3.5, 1.85, true)
				g_dp.register_prompt("ghent_barge", _slot_grounded_local(slot, -15.5, 46.0, 0.0), "barge", Callable(), 11.0, 4.2, 2.4, true)
				g_dp.register_prompt("ghent_brabantpoort", _slot_grounded_local(slot, 108.0, 4.0, 0.0), "border", Callable(), 9.0, 4.5, 2.8, false)
				slot["diegetic"] = g_dp
				pop_state["stage"] = "done"
				return true
	return true


func _step_populate_brabant_slot(slot: Dictionary, pop_state: Dictionary, budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	var root: Node3D = slot["root"]
	var builder = slot["builder"]
	var sample_cb := Callable(builder, "sample_ground_y") if (builder != null and builder.has_method("sample_ground_y")) else Callable(self, "sample_ground_y")
	var stage: String = str(pop_state.get("stage", "start"))
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)

	while stage != "done":
		match stage:
			"start":
				slot["terrain_math"] = BrabantTerrainMathScript
				var interiors = InteriorMgrScript.new()
				root.add_child(interiors)
				interiors.build_interiors(builder, BRABANT_LAYOUT_JSON)
				slot["interiors"] = interiors

				var cm = OrganicCrimeScript.new()
				root.add_child(cm)
				cm.setup({
					"sample_ground_cb": sample_cb,
					"poster_spots": [
						{"pos": _slot_grounded_local(slot, 32.0, 12.5, 1.55), "rot_y": 0.0},
						{"pos": _slot_grounded_local(slot, 28.5, -10.0, 1.55), "rot_y": deg_to_rad(45.0)},
						{"pos": _slot_grounded_local(slot, 52.5, 9.5, 1.55), "rot_y": deg_to_rad(-90.0)},
						{"pos": _slot_grounded_local(slot, 42.0, -78.0, 1.55), "rot_y": deg_to_rad(180.0)},
					],
					"alarm_bells": [
						_slot_grounded_local(slot, 46.0, 12.0, 0.0),
						_slot_grounded_local(slot, 58.0, -80.0, 0.0),
					],
					"dye_tub_pos": _slot_grounded_local(slot, 44.0, 22.0, 0.0),
					"evidence_chest_pos": _slot_grounded_local(slot, 55.0, 5.5, 0.52),
					"bailiff_pos": _slot_grounded_local(slot, 54.5, 9.2, 0.0),
				})
				cm.alarm_rung.connect(func(_p): _emit_status("Alarm bell rung! Watchmen converging!"))
				cm.poster_torn.connect(func(rem): _emit_status("Wanted poster torn! (%d remaining)" % rem))
				slot["crime_mgr"] = cm

				pop_state["npc_defs"] = [
					{"name": "Innkeeper Mieke", "faction": "townfolk", "watch": false, "glb": "char_clara_3d", "tint": Color(0.68, 0.34, 0.34), "pts": [Vector2(26.0, -9.5), Vector2(31.0, -7.5)]},
					{"name": "Baker Pieter", "faction": "townfolk", "watch": false, "glb": "char_baker_3d", "tint": Color(0.84, 0.68, 0.48), "pts": [Vector2(34.0, 14.0), Vector2(39.0, 16.0)]},
					{"name": "Miller Willem", "faction": "townfolk", "watch": false, "glb": "char_willem_3d", "tint": Color(0.62, 0.56, 0.44), "pts": [Vector2(-48.0, 14.0), Vector2(-42.0, 18.0)]},
					{"name": "Ropemaker Lotte", "faction": "townfolk", "watch": false, "glb": "char_villager_3d", "tint": Color(0.42, 0.56, 0.40), "pts": [Vector2(14.5, 21.0), Vector2(18.5, 25.0)]},
					{"name": "Quartermaster Vos", "faction": "merchant", "watch": false, "glb": "char_vos_3d", "tint": Color(0.54, 0.40, 0.28), "pts": [Vector2(37.0, 8.0), Vector2(43.0, 10.0)]},
					{"name": "Timber Mason Bram", "faction": "merchant", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.58, 0.44, 0.32), "pts": [Vector2(50.0, -31.0), Vector2(56.0, -34.0)]},
					{"name": "Bailiff Vermeer", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.28, 0.36, 0.58), "is_bailiff": true, "pts": [Vector2(54.5, 9.2), Vector2(58.0, 9.5)]},
					{"name": "Watchman Dirck", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.28, 0.36, 0.54), "pts": [Vector2(30.0, 6.0), Vector2(45.0, 6.0), Vector2(45.0, 18.0)]},
					{"name": "Watchman Koen", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.28, 0.36, 0.54), "pts": [Vector2(44.0, -10.0), Vector2(48.0, -28.0)]},
					{"name": "Fence Pieter Leaky-Keel", "faction": "smuggler", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.32, 0.36, 0.34), "pts": [Vector2(-42.5, 86.0), Vector2(-39.0, 89.5)]},
					{"name": "Reed-Runner Joris", "faction": "smuggler", "watch": false, "glb": "char_villager_3d", "tint": Color(0.30, 0.42, 0.36), "pts": [Vector2(-52.0, 76.0), Vector2(-46.0, 84.0)]},
					{"name": "Inquisitor Catchpole Roel", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.52, 0.16, 0.16), "pts": [Vector2(38.0, -80.0), Vector2(44.0, -84.0)]},
					{"name": "Inquisitor Catchpole Ward", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.52, 0.16, 0.16), "pts": [Vector2(56.0, -80.0), Vector2(64.0, -78.0)]},
					{"name": "Inquisitor Sergeant Voss", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.60, 0.14, 0.14), "pts": [Vector2(60.0, -84.0), Vector2(68.0, -84.0)]},
				]
				pop_state["npc_idx"] = 0
				pop_state["stage"] = "npcs"
				stage = "npcs"
				if not sync_flush:
					return false
			"npcs":
				var defs: Array = pop_state["npc_defs"]
				var idx: int = int(pop_state["npc_idx"])
				var cm = slot["crime_mgr"]
				var interiors = slot["interiors"]
				var spawned := 0
				while idx < defs.size():
					var d: Dictionary = defs[idx]
					var rpts: Array[Vector3] = []
					for pt in d["pts"]:
						rpts.append(_slot_grounded_local(slot, pt.x, pt.y, 0.08))
					var n = _spawn_slot_npc(slot, str(d["name"]), (d["watch"] == true), rpts, d["tint"], str(d["glb"]), str(d["faction"]), (d.get("is_bailiff", false) == true))
					n.crime_system_ref = cm
					if "push_doors_ref" in n:
						n.push_doors_ref = interiors.push_doors
					idx += 1
					spawned += 1
					if not sync_flush and (spawned >= 3 or (Time.get_ticks_usec() - t0) >= budget_usec):
						break
				pop_state["npc_idx"] = idx
				if idx >= defs.size():
					for n in slot["npcs"]:
						n.watchmen_ref = slot["watchmen"]
						n.all_npcs_ref = slot["npcs"]
					pop_state["stage"] = "farm"
					stage = "farm"
				if not sync_flush:
					return false
			"farm":
				if slot.get("farm", null) == null:
					var farm = BrabantFarmScript.new()
					root.add_child(farm)
					farm.begin_chunked_setup(builder, loader, slot["interiors"], sandbox_physics)
					if farm.has_signal("open_ledger_requested"):
						farm.open_ledger_requested.connect(_on_open_farm_ledger)
					if farm.has_signal("farm_notice"):
						farm.farm_notice.connect(_emit_status)
					slot["farm"] = farm
					if not sync_flush:
						return false
				var farm_ref = slot.get("farm", null)
				if farm_ref != null and farm_ref.has_method("step_chunked_setup"):
					if not farm_ref.step_chunked_setup(budget_ms, sync_flush):
						return false
				pop_state["stage"] = "living_world"
				stage = "living_world"
				if not sync_flush:
					return false
			"living_world":
				var cm = slot["crime_mgr"]
				var lw = LivingWorldScript.new()
				root.add_child(lw)
				lw.setup({
					"npcs_ref": slot["npcs"],
					"player_ref": player,
					"crime_ref": cm,
					"sample_ground_cb": sample_cb,
					"asset_loader": loader,
					"encounter_anchors": [
						{"pos": _slot_grounded_local(slot, 34.0, 12.0, 0.0), "tag": "square"},
						{"pos": _slot_grounded_local(slot, 44.0, -24.0, 0.0), "tag": "road"},
						{"pos": _slot_grounded_local(slot, -42.0, 82.0, 0.0), "tag": "dock"},
					],
				})
				lw.encounter_started.connect(func(_eid, title, _pos): _emit_status("Nearby: %s" % title))
				lw.encounter_resolved.connect(func(_eid, outcome): _emit_status(outcome))
				slot["living_world"] = lw
				pop_state["stage"] = "capers"
				stage = "capers"
				if not sync_flush:
					return false
			"capers":
				var capers = WorldCapersScript.new()
				root.add_child(capers)
				capers.setup(builder, slot["farm"], sandbox_physics, dragon, loader)
				capers.caper_notice.connect(_emit_status)
				capers.caper_completed.connect(func(_cid, title): _emit_status("Caper Complete: %s!" % title))
				capers.parchment_letter_ready.connect(_on_parchment_letter_ready)
				slot["capers"] = capers
				pop_state["stage"] = "portals"
				stage = "portals"
				if not sync_flush:
					return false
			"portals":
				slot["east_portal"] = _attach_portal(slot, {
					"portal_id": "brabant_east_heverlee",
					"portal_kind": "road",
					"target_region": "heverlee_valley",
					"target_spawn": "west_gate",
					"banner_title": "HEVERLEE MILL-CROSSROADS",
					"banner_sub": "Brabant Valley • Market Square & Windmill Ridge",
					"sign_text": "EAST STEENWEG\nHEVERLEE →",
					"arm_delay": 1.6,
				}, _slot_grounded_local(slot, 122.0, 10.0, 0.0), 90.0, true)

				slot["west_portal"] = _attach_portal(slot, {
					"portal_id": "brabant_west_ghent",
					"portal_kind": "road",
					"target_region": "ghent_city",
					"target_spawn": "brabant_gate",
					"banner_title": "GRAND CITY OF GHENT",
					"banner_sub": "Korenlei & Graslei • River Leie & Gravensteen",
					"sign_text": "WEST ROAD\n← GHENT KORENLEI",
					"arm_delay": 1.6,
				}, _slot_grounded_local(slot, -104.0, 14.0, 0.0), -90.0, true)

				slot["barge_portal"] = _attach_portal(slot, {
					"portal_id": "brabant_smuggler_barge",
					"portal_kind": "barge",
					"target_region": "ghent_city",
					"target_spawn": "barge_landing",
					"banner_title": "GRAND CITY OF GHENT",
					"banner_sub": "Korenlei Quay • River Leie",
					"sign_text": "REED QUAY BARGE\nGHENT • BRUGES",
					"arm_delay": 0.0,
				}, _slot_grounded_local(slot, -47.5, 84.8, 0.0), 0.0, false)

				# Wire Diegetic Spatial Prompts inside the seamless overworld slot (NavMesh baked in _bake_slot_navmesh)
				var b_dp = DiegeticPromptScript.new()
				root.add_child(b_dp)
				b_dp.register_prompt("brabant_campfire", _slot_grounded_local(slot, 18.0, 30.0, 0.0), "campfire", Callable(), 11.0, 4.2, 2.0, true)
				b_dp.register_prompt("brabant_ropewalk", _slot_grounded_local(slot, 12.0, 22.0, 0.0), "knot", Callable(), 10.5, 4.0, 2.2, true)
				b_dp.register_prompt("brabant_crane", _slot_grounded_local(slot, 52.0, -34.0, 0.0), "crane", Callable(), 11.5, 4.4, 2.6, true)
				b_dp.register_prompt("brabant_shrine", _slot_grounded_local(slot, 92.0, 74.0, 0.0), "shrine", Callable(), 12.0, 4.5, 2.8, true)
				b_dp.register_prompt("brabant_farm_ledger", _slot_grounded_local(slot, -54.0, 14.0, 0.0), "ledger", Callable(), 10.0, 3.8, 2.0, true)
				b_dp.register_prompt("brabant_alarm_1", _slot_grounded_local(slot, 46.0, 12.0, 0.0), "bell", Callable(), 10.0, 4.0, 2.6, true)
				b_dp.register_prompt("brabant_alarm_2", _slot_grounded_local(slot, 58.0, -80.0, 0.0), "bell", Callable(), 10.0, 4.0, 2.6, true)
				b_dp.register_prompt("brabant_dye_tub", _slot_grounded_local(slot, 44.0, 22.0, 0.0), "dye", Callable(), 9.5, 3.6, 1.85, true)
				b_dp.register_prompt("brabant_evidence", _slot_grounded_local(slot, 55.0, 5.5, 0.56), "chest", Callable(), 9.0, 3.5, 1.85, true)
				b_dp.register_prompt("brabant_barge", _slot_grounded_local(slot, -47.5, 84.8, 0.0), "barge", Callable(), 11.0, 4.2, 2.4, true)
				b_dp.register_prompt("brabant_east_border", _slot_grounded_local(slot, 122.0, 10.0, 0.0), "border", Callable(), 9.0, 4.5, 2.8, false)
				b_dp.register_prompt("brabant_west_border", _slot_grounded_local(slot, -104.0, 14.0, 0.0), "border", Callable(), 9.0, 4.5, 2.8, false)
				slot["diegetic"] = b_dp
				pop_state["stage"] = "done"
				return true
	return true


func _populate_heverlee_slot(slot: Dictionary) -> void:
	var root: Node3D = slot["root"]
	var builder = slot["builder"]
	var interiors = InteriorMgrScript.new()
	root.add_child(interiors)
	interiors.build_interiors(builder)
	slot["interiors"] = interiors

	var fh = FarmAndHoardScript.new()
	root.add_child(fh)
	fh.setup(builder, interiors)
	fh.hoard_upgraded.connect(func(_v, max_s): _emit_status("Dragon Max Stage %d unlocked!" % max_s))
	fh.crop_harvested.connect(func(cname, coins): _emit_status("Harvested %s (+%d)" % [cname, coins]))
	slot["farm_hoard"] = fh

	var tc = TitheCaperScript.new()
	root.add_child(tc)
	tc.setup(builder, fh)
	tc.caper_completed.connect(func(): _emit_status("Copper Boiler Still delivered! (+140 Hoard)"))
	slot["tithe_caper"] = tc

	var defs: Array[Dictionary] = [
		{"name": "Baker Pieter", "watch": false, "tint": Color(0.76, 0.44, 0.28), "pts": [Vector2(-12, 5), Vector2(-6, 8), Vector2(-18, 11)]},
		{"name": "Smith Hendrik", "watch": false, "tint": Color(0.42, 0.36, 0.34), "pts": [Vector2(5, -4), Vector2(1, -10)]},
		{"name": "Innkeeper Mieke", "watch": false, "tint": Color(0.58, 0.26, 0.32), "pts": [Vector2(-13.5, -2.0), Vector2(-9.5, 2.5)]},
		{"name": "Miller Jan", "watch": false, "tint": Color(0.68, 0.62, 0.48), "pts": [Vector2(68, -16), Vector2(76, -14)]},
		{"name": "Farmhand Lotte", "watch": false, "tint": Color(0.36, 0.54, 0.38), "pts": [Vector2(-92, 16), Vector2(-86, 22)]},
		{"name": "Watchman Dirck", "watch": true, "tint": Color(0.28, 0.36, 0.54), "pts": [Vector2(-4, -14), Vector2(4, -14), Vector2(4, 8)]},
		{"name": "Watchman Koen", "watch": true, "tint": Color(0.28, 0.36, 0.54), "pts": [Vector2(14, 2), Vector2(14, 22)]},
	]
	for d in defs:
		var rpts: Array[Vector3] = []
		for pt in d["pts"]:
			rpts.append(_slot_grounded_local(slot, pt.x, pt.y, 0.08))
		var n = _spawn_slot_npc(slot, str(d["name"]), (d["watch"] == true), rpts, d["tint"])
		if "push_doors_ref" in n:
			n.push_doors_ref = interiors.push_doors
	for n in slot["npcs"]:
		n.watchmen_ref = slot["watchmen"]
		n.all_npcs_ref = slot["npcs"]

	slot["west_portal"] = _attach_portal(slot, {
		"portal_id": "west_steenweg",
		"portal_kind": "road",
		"target_region": "brabant_fens",
		"target_spawn": "east_gate",
		"banner_title": "BRABANT MILL-WEIR",
		"banner_sub": "Reed-Fens • Water-Mill & Inquisitor Bastion",
		"sign_text": "WEST STEENWEG\n← BRABANT FENS",
		"arm_delay": 1.6,
	}, _slot_grounded_local(slot, -71.5, 17.2, 0.0), 73.0, true)


# ==============================================================================
# PER-FRAME STEPPING, CROSSING DETECTION & STREAMING
# ==============================================================================

func step_region(delta: float) -> void:
	var t_sec := Time.get_ticks_msec() * 0.001
	if _crossing_banner_cd > 0.0:
		_crossing_banner_cd = maxf(0.0, _crossing_banner_cd - delta)

	if corridors != null and corridors.has_method("update_ambient_motion"):
		corridors.update_ambient_motion(t_sec)

	var ppos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else Vector3.ZERO
	var dpos: Vector3 = dragon.global_position if (dragon != null and is_instance_valid(dragon)) else ppos
	var dscale: float = float(dragon.scale.x) if (dragon != null and is_instance_valid(dragon)) else 1.0

	if corridors != null and corridors.has_method("update_foliage_actors"):
		corridors.update_foliage_actors(ppos, dpos, dscale)

	if river_barge != null and is_instance_valid(river_barge):
		river_barge.step_voyage(delta)
	if corridors != null and corridors.has_method("update_water_wake") and (river_barge == null or not river_barge.is_voyaging):
		var p_in_water: bool = (player != null and is_instance_valid(player) and int(player.move_state) == int(PlayerScript.MoveState.SWIM))
		var p_vel: Vector3 = player.velocity if (player != null and is_instance_valid(player)) else Vector3.ZERO
		corridors.update_water_wake(ppos, p_vel, p_in_water, 0.0)

	if corridor_traffic != null and is_instance_valid(corridor_traffic):
		var d_stage: int = int(GameState.dragon_stage) if GameState != null else 1
		corridor_traffic.step_traffic(delta, player, dragon, d_stage)

	for did in _streamed_slots.keys():
		var slot: Dictionary = _streamed_slots[did]
		var origin: Vector3 = slot["origin"]
		var builder = slot.get("builder", null)
		if builder != null:
			var lp: Vector3 = ppos - origin
			var ld: Vector3 = dpos - origin
			if builder.has_method("step_environment"):
				builder.step_environment(delta, lp, ld, dscale)
			else:
				if builder.has_method("update_physics_machinery"):
					builder.update_physics_machinery(t_sec)
				if builder.has_method("update_ambient_motion"):
					builder.update_ambient_motion(t_sec)
				if builder.has_method("update_foliage_actors"):
					builder.update_foliage_actors(lp, ld, dscale)
		var interiors = slot.get("interiors", null)
		if interiors != null and interiors.has_method("step_interiors"):
			interiors.step_interiors(delta, player)
		var cm = slot.get("crime_mgr", null)
		if cm != null and cm.has_method("step_crime"):
			cm.step_crime(delta, slot.get("npcs", []), dragon)
		var lw = slot.get("living_world", null)
		if lw != null and lw.has_method("step_living_world"):
			lw.step_living_world(delta)
		var farm = slot.get("farm", null)
		if farm != null and farm.has_method("step_farm"):
			farm.step_farm(delta, player, dragon)
		var capers = slot.get("capers", null)
		if capers != null and capers.has_method("step_capers"):
			capers.step_capers(delta, player, dragon)
		var fh = slot.get("farm_hoard", null)
		if fh != null and fh.has_method("step_farm"):
			fh.step_farm(delta, player, dragon)
		var tc = slot.get("tithe_caper", null)
		if tc != null and tc.has_method("step_caper"):
			tc.step_caper(delta, player, dragon)
		var dp = slot.get("diegetic", null)
		if dp != null and dp.has_method("step_prompts"):
			dp.step_prompts(delta, ppos - origin, not _controls_enabled)
		var ch1 = slot.get("bruges_ch1", null)
		if ch1 != null and ch1.has_method("step_chapter1"):
			ch1.step_chapter1(delta)

	if world_clock != null:
		world_clock.step_clock(delta)
	if sandbox_physics != null:
		sandbox_physics.step_physics(delta)

	_step_async_district_streams()

	_stream_timer += delta
	if _stream_timer >= STREAM_CHECK_INTERVAL:
		_stream_timer = 0.0
		_refresh_proximity_streaming(false)

	_update_active_district()


func _update_active_district() -> void:
	if player == null or not is_instance_valid(player):
		return
	var detected := _get_seamless_district_at(player.global_position)
	if detected.is_empty() or detected == current_district_id:
		return
	ensure_district_streamed(detected)
	var meta: Dictionary = WorldAtlas3DScript.get_region(detected)
	_announce_district_crossing(detected, str(meta.get("name", detected)).to_upper(), str(meta.get("subtitle", "")))


func _announce_district_crossing(district_id: String, banner_title: String, banner_sub: String) -> void:
	current_district_id = district_id
	region_id = district_id
	region_display_name = WorldAtlas3DScript.get_region_name(district_id)
	world_origin = _get_seamless_origin(district_id)
	GameState.active_region_id = district_id
	GameState.current_region_id = district_id
	if director != null:
		director.current_region_id = district_id

	_bind_district_mirrors(district_id)

	if district_id != "port_of_bruges" and not _dragon_awakened:
		_dragon_awakened = true
		_sync_dragon_visibility()

	_crossfade_district_music(district_id)

	if _crossing_banner_cd <= 0.0:
		_crossing_banner_cd = 3.0
		if director != null and director.ui != null and DisplayServer.get_name() != "headless":
			if director.ui.has_method("play_border_transition"):
				director.ui.play_border_transition(banner_title, banner_sub)
		_emit_status("Entered %s" % region_display_name)


func _crossfade_district_music(district_id: String) -> void:
	if SoundManager == null:
		return
	if _pending_ambient_music_id == district_id:
		return
	_pending_ambient_music_id = district_id
	SoundManager.clear_dynamic_music_state()
	match district_id:
		"port_of_bruges", "ghent_city":
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)
		_:
			SoundManager.set_region_music("mus_heverlee_valley", "amb_wilds", 2.0)


func _on_seamless_portal_crossing(target_region: String, banner_title: String, banner_sub: String) -> void:
	if target_region.is_empty():
		return
	ensure_district_streamed(target_region)
	_announce_district_crossing(target_region, banner_title, banner_sub)


func _on_portal_triggered(target_region: String, target_spawn: String, banner_title: String, banner_sub: String) -> void:
	teleport_to_district(target_region, target_spawn, {
		"banner_title": banner_title,
		"banner_sub": banner_sub,
	})


# ==============================================================================
# ZERO-RELOAD TELEPORT FOR [F1] PRESETS, [M] FAST TRAVEL & BARGE TRIPS
# ==============================================================================

func teleport_to_district(district_id: String, spawn_id: String = "default", opts: Dictionary = {}) -> void:
	if not FALLBACK_DISTRICTS.has(district_id):
		return
	if river_barge != null and is_instance_valid(river_barge) and river_barge.is_voyaging:
		river_barge._end_voyage_state()
	ensure_district_streamed(district_id)
	var dest := _resolve_spawn_world(district_id, spawn_id)
	if player != null and is_instance_valid(player):
		player.global_position = dest
		player.velocity = Vector3.ZERO
	if dragon != null and is_instance_valid(dragon) and not dragon.is_mounted:
		dragon.global_position = dest + Vector3(-2.4, 0.0, 1.8)
	if warhorse != null and is_instance_valid(warhorse) and (opts.get("bring_horse", false) == true):
		var hpos := dest + Vector3(2.8, 0.0, 2.2)
		hpos.y = sample_ground_y(hpos.x, hpos.z) + 0.06
		warhorse.global_position = hpos

	if district_id == "brabant_fens" or district_id == "ghent_city":
		GameState.init_brabant_sandbox()
		_dragon_awakened = true
	elif district_id == "heverlee_valley":
		_dragon_awakened = true
	elif district_id == "port_of_bruges" and (opts.get("show_dragon", false) != true):
		_dragon_awakened = false
	_sync_dragon_visibility()

	var b_title := str(opts.get("banner_title", ""))
	var b_sub := str(opts.get("banner_sub", ""))
	var meta: Dictionary = WorldAtlas3DScript.get_region(district_id)
	if b_title.is_empty():
		b_title = str(meta.get("name", district_id)).to_upper()
	if b_sub.is_empty():
		b_sub = str(meta.get("subtitle", ""))

	_crossing_banner_cd = 0.0
	var show_banner: bool = (opts.get("silent", false) != true)
	if show_banner:
		_announce_district_crossing(district_id, b_title, b_sub)
	else:
		current_district_id = district_id
		region_id = district_id
		region_display_name = WorldAtlas3DScript.get_region_name(district_id)
		world_origin = _get_seamless_origin(district_id)
		GameState.active_region_id = district_id
		GameState.current_region_id = district_id
		if director != null:
			director.current_region_id = district_id
		_bind_district_mirrors(district_id)
		_crossfade_district_music(district_id)

	_refresh_proximity_streaming(false)


func teleport_player(spawn_id: String) -> void:
	teleport_to_district(current_district_id, spawn_id, {"silent": true})


func _resolve_spawn_world(district_id: String, spawn_id: String) -> Vector3:
	var raw := _get_seamless_spawn_world(district_id, spawn_id)
	var gy := sample_ground_y(raw.x, raw.z)
	if district_id == "port_of_bruges" and spawn_id in ["default", "ship"]:
		return Vector3(raw.x, maxf(raw.y, 0.85), raw.z)
	return Vector3(raw.x, gy + 0.22, raw.z)


func _get_local_spawn_xz(district_id: String, spawn_id: String) -> Vector2:
	match district_id:
		"port_of_bruges":
			match spawn_id:
				"wharf": return Vector2(-8.4, 4.0)
				"cottage": return Vector2(19.4, 16.0)
				"barge_landing": return Vector2(-7.4, 16.5)
				_: return Vector2(-16.2, 4.6)
		"ghent_city":
			match spawn_id:
				"brabant_gate": return Vector2(98.0, 4.0)
				"barge_landing": return Vector2(-18.5, 44.0)
				"gravensteen": return Vector2(-30.0, -54.0)
				"vrijdagmarkt": return Vector2(50.0, -4.0)
				"tavern": return Vector2(-44.0, 24.0)
				_: return Vector2(-18.0, 6.0)
		"brabant_fens":
			match spawn_id:
				"farm": return Vector2(-54.0, 14.0)
				"bastion": return Vector2(64.0, -84.0)
				"pasture": return Vector2(-90.0, -82.0)
				"ridge": return Vector2(92.0, 74.0)
				"guildhouse": return Vector2(50.0, 10.0)
				"campfire": return Vector2(18.0, 30.0)
				"smuggler": return Vector2(-44.0, 82.0)
				"west_gate": return Vector2(-96.0, 14.0)
				"east_gate": return Vector2(114.0, 10.0)
				_: return Vector2(22.0, 10.0)
		"heverlee_valley":
			match spawn_id:
				"cottage": return Vector2(22.2, -16.2)
				"tavern": return Vector2(-11.2, -2.5)
				"farm": return Vector2(-86.0, 14.0)
				"tithe_camp": return Vector2(28.5, 52.0)
				"windmill": return Vector2(72.0, -18.0)
				"kerkstraat": return Vector2(-2.0, -14.0)
				"west_gate": return Vector2(-60.5, 14.0)
				_: return Vector2(-3.4, 3.6)
	return Vector2.ZERO


# ==============================================================================
# CONTROLS, CAMERA, TIME/WEATHER & PLAYTEST HELPERS
# ==============================================================================

func set_dragon_awakened(awakened: bool) -> void:
	_dragon_awakened = awakened
	_sync_dragon_visibility()


func _sync_dragon_visibility() -> void:
	if dragon == null or not is_instance_valid(dragon):
		return
	if not _dragon_awakened and ("is_mounted" in dragon) and dragon.is_mounted:
		if dragon.has_method("set_mounted"):
			dragon.set_mounted(false)
		else:
			dragon.is_mounted = false
		if player != null and is_instance_valid(player) and ("riding_dragon" in player):
			player.riding_dragon = false
	dragon.visible = _dragon_awakened
	dragon.set_physics_process(_dragon_awakened)
	dragon.set_process(_dragon_awakened)


func set_time_of_day(hour: float) -> void:
	if world_clock != null:
		world_clock.set_time_and_weather(hour, world_clock.is_raining)


func set_weather_mode(is_rain: bool) -> void:
	if world_clock != null:
		world_clock.set_time_and_weather(world_clock.hour, is_rain)


func set_time_mood(mood: String) -> void:
	match mood:
		"dawn": set_time_of_day(6.5)
		"noon": set_time_of_day(12.2)
		"golden", "afternoon": set_time_of_day(16.8)
		"sunset", "dusk": set_time_of_day(19.3)
		"night": set_time_of_day(22.4)


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if player != null and is_instance_valid(player):
		player.input_enabled = enabled
		if not enabled and player.has_method("reset_to_idle_pose"):
			player.reset_to_idle_pose()
		elif enabled and ("_jump_suppress_timer" in player):
			player._jump_suppress_timer = maxf(float(player._jump_suppress_timer), 0.20)
		player.set_physics_process(enabled)
		player.set_process_unhandled_input(enabled)
		player.set_process_input(enabled)
	if dragon != null and is_instance_valid(dragon):
		dragon.set_physics_process(_dragon_awakened)
		dragon.set_process(_dragon_awakened)


func get_camera_orbit_target() -> Vector3:
	var o := _get_seamless_origin(current_district_id)
	match current_district_id:
		"port_of_bruges":
			return o + Vector3(-7.5, 3.8, -4.5)
		"ghent_city":
			return o + Vector3(0.0, 4.5, -4.0)
		"brabant_fens":
			return o + Vector3(12.0, 4.2, 4.0)
		"heverlee_valley":
			return o + Vector3(-1.5, 2.8, -2.0)
		_:
			return o + Vector3(0.0, 3.5, 0.0)


func reload_layout_json() -> int:
	if world_builder == null:
		return 0
	if world_builder.has_method("hot_reload_layout"):
		var count: int = int(world_builder.hot_reload_layout(loader))
		_emit_status("Reloaded layout JSON (%d entries)" % count)
		return count
	if "settlement_layout" in world_builder and world_builder.settlement_layout != null and world_builder.settlement_layout.has_method("reload_from_json"):
		var count: int = int(world_builder.settlement_layout.reload_from_json())
		_emit_status("Reloaded layout JSON (%d entries)" % count)
		return count
	return 0


func apply_beat(beat_id: String, skip_intro: bool = false) -> void:
	if current_district_id != "port_of_bruges":
		teleport_to_district("port_of_bruges", "default", {"silent": true})
	var slot: Dictionary = _streamed_slots.get("port_of_bruges", {})
	var ch1 = slot.get("bruges_ch1", null)
	if ch1 != null and ch1.has_method("apply_beat"):
		ch1.apply_beat(beat_id, skip_intro)
		return
	match beat_id:
		"ch1_harbor_errands":
			GameState.current_step = GameState.QuestStep.EXPLORE_BRUGES
			GameState.ship_docked = true
			GameState.ship_moored = true
			if world_builder != null and world_builder.has_method("set_ship_arrival_progress"):
				world_builder.set_ship_arrival_progress(1.0)
				world_builder.set_gangplank_deployed(true)
			teleport_player("wharf")
		"ch1_willem_cottage":
			GameState.current_step = GameState.QuestStep.EVENING_HOME
			if world_clock != null:
				world_clock.set_time_and_weather(19.2, false)
			teleport_player("cottage")
		"ch1_dawn_missing_clara":
			GameState.current_step = GameState.QuestStep.DAWN_MISSING_CLARA
			if world_clock != null:
				world_clock.set_time_and_weather(6.05, false)
			if world_builder != null and "knot_clue_node" in world_builder and world_builder.knot_clue_node != null:
				world_builder.knot_clue_node.visible = true
			if virelai_node != null and is_instance_valid(virelai_node):
				virelai_node.visible = false
			teleport_player("cottage")
		"ch1_brotherhood_ambush":
			GameState.current_step = GameState.QuestStep.BROTHERHOOD_AMBUSH
			if world_clock != null:
				world_clock.set_time_and_weather(6.35, false)
			for dw in dawn_watchmen:
				if is_instance_valid(dw):
					dw.visible = true
			if virelai_node != null and is_instance_valid(virelai_node):
				virelai_node.visible = true
			teleport_player("wharf")
		_:
			GameState.current_step = GameState.QuestStep.ON_THE_SHIP
			if world_builder != null and world_builder.has_method("set_ship_arrival_progress"):
				world_builder.set_ship_arrival_progress(1.0)
				world_builder.set_gangplank_deployed(false)
			if world_clock != null:
				world_clock.set_time_and_weather(16.8, false)
			teleport_player("default")


func complete_mooring() -> void:
	var slot: Dictionary = _streamed_slots.get("port_of_bruges", {})
	var ch1 = slot.get("bruges_ch1", null)
	if ch1 != null and ch1.has_method("complete_mooring"):
		ch1.complete_mooring()
		return
	GameState.ship_docked = true
	GameState.ship_moored = true
	if world_builder != null and world_builder.has_method("set_gangplank_deployed"):
		world_builder.set_gangplank_deployed(true)
	_emit_status("De Zwaan moored! Gangplank lowered.")


func deliver_herring_crate() -> void:
	var slot: Dictionary = _streamed_slots.get("port_of_bruges", {})
	var ch1 = slot.get("bruges_ch1", null)
	if ch1 != null and ch1.has_method("deliver_herring_crate"):
		ch1.deliver_herring_crate()
		return
	GameState.cargo_delivered = true
	GameState.player_coins += 12
	GameState.emit_signal("state_updated")
	_emit_status("Salt-herring crate delivered to Vos (+12 Groats).")


func inspect_knot_clue() -> void:
	var slot: Dictionary = _streamed_slots.get("port_of_bruges", {})
	var ch1 = slot.get("bruges_ch1", null)
	if ch1 != null and ch1.has_method("inspect_knot_clue"):
		ch1.inspect_knot_clue()
		return
	GameState.inspected_knot_clue = true
	for dw in dawn_watchmen:
		if is_instance_valid(dw):
			dw.visible = true
	_emit_status("Found torn dragon-leather strap — Dawn Watchmen patrol the square!")


# ==============================================================================
# INTERACT & EVENT ROUTING
# ==============================================================================

func try_interact() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if river_barge != null and is_instance_valid(river_barge) and river_barge.is_voyaging:
		return true
	var ppos: Vector3 = player.global_position

	# Open-corridor traveling Steenweg caravans & wandering friars work anywhere on the 1.6km map
	if corridor_traffic != null and is_instance_valid(corridor_traffic):
		if corridor_traffic.try_interact(ppos, director):
			return true

	var slot: Dictionary = _streamed_slots.get(current_district_id, {})
	if slot.is_empty():
		return false
	if current_district_id == "port_of_bruges":
		var ch1 = slot.get("bruges_ch1", null)
		if ch1 != null and ch1.has_method("try_interact") and ch1.try_interact():
			return true
	var local_p := ppos - (slot["origin"] as Vector3)

	var cm = slot.get("crime_mgr", null)
	if cm != null and cm.try_tear_nearest_poster(local_p):
		return true
	if cm != null and cm.cut_alarm_bell_rope_near(local_p, 3.4):
		return true

	# Wave A2: Corridor storytelling hotspots (Bartel's Crashed Ash-Cage Wreck & Wayside Toll-Barriers)
	if corridors != null and corridors.has_method("get_story_hotspots"):
		for hs in corridors.get_story_hotspots():
			var hpos: Vector3 = hs.get("pos", Vector3.ZERO)
			if ppos.distance_to(hpos) <= float(hs.get("radius", 4.8)):
				return _trigger_corridor_discovery(str(hs.get("id", "")))

	var barge = slot.get("barge_portal", null)
	if barge != null and is_instance_valid(barge) and barge.is_player_near(ppos, 3.6):
		if river_barge != null and is_instance_valid(river_barge):
			return river_barge.open_barge_menu(current_district_id, director)
		barge.trigger_now()
		return true

	var lw = slot.get("living_world", null)
	if lw != null:
		var enc_res: Dictionary = lw.interact_active_encounter(ppos)
		if (enc_res.get("ok", false) == true):
			return true

	if current_district_id == "brabant_fens":
		var farm = slot.get("farm", null)
		if farm != null and farm.has_method("try_interact"):
			var f_res = farm.try_interact(ppos)
			if (f_res is bool and f_res) or (f_res is String and not f_res.is_empty()):
				if f_res is String:
					_emit_status(f_res)
				return true
		var capers = slot.get("capers", null)
		if capers != null and capers.try_coax_prize_bull(ppos):
			return true
		if Vector2(local_p.x - 18.0, local_p.z - 30.0).length() < 3.4:
			if director != null and director.ui != null and director.ui.has_method("open_campfire_roost"):
				_wire_campfire_panel_signals()
				director.ui.open_campfire_roost(current_district_id, Vector2(18.0, 30.0), "Brabant Mill-Weir Campfire", true, "Read Anna's Kestrel Dispatch")
				return true

	return false


func _wire_campfire_panel_signals() -> void:
	if _campfire_signals_wired or director == null or director.ui == null:
		return
	var cp = director.ui.campfire_panel if "campfire_panel" in director.ui else null
	if cp == null:
		return
	_campfire_signals_wired = true
	if cp.has_signal("fed_hatchling") and not cp.fed_hatchling.is_connected(_on_campfire_fed_dragon):
		cp.fed_hatchling.connect(_on_campfire_fed_dragon)
	if cp.has_signal("rested_at_fire") and not cp.rested_at_fire.is_connected(_on_campfire_rested):
		cp.rested_at_fire.connect(_on_campfire_rested)


func _on_campfire_fed_dragon(_new_bond: int) -> void:
	if dragon != null and is_instance_valid(dragon) and dragon.has_method("play_eat_reaction"):
		dragon.play_eat_reaction()
	_emit_status("%s enjoyed the roast! (+Bond)" % GameState.gold_dragon_name)


func _on_campfire_rested() -> void:
	if player != null and is_instance_valid(player):
		SaveManager3DScript.save_game(current_district_id, player.global_position)
	_emit_status("Rested by the campfire & saved 3D expedition.")


func _on_disturbance_created(world_pos: Vector3, kind: String, severity: float) -> void:
	var ppos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else world_pos
	var witness_name := ""
	for n in npcs:
		if not is_instance_valid(n):
			continue
		if n.has_method("on_disturbance"):
			n.on_disturbance(world_pos, kind, severity, ppos)
		if witness_name.is_empty() and (n as Node3D).global_position.distance_to(world_pos) < 18.0:
			witness_name = str(n.npc_name) if "npc_name" in n else ""
	if crime_mgr != null and (not witness_name.is_empty() or severity >= 0.85):
		crime_mgr.report_witnessed_crime(world_pos, kind, severity, witness_name)


func _on_prop_grab_changed(prop_name: String) -> void:
	_emit_status("" if prop_name.is_empty() else "Holding: %s" % prop_name)


func _on_social_action_requested(kind: String) -> void:
	if player == null or not is_instance_valid(player):
		return
	var ppos: Vector3 = player.global_position
	var npc = null
	var best_d := 6.0
	for n in npcs:
		if is_instance_valid(n):
			var d: float = (n as Node3D).global_position.distance_to(ppos)
			if d < best_d:
				best_d = d
				npc = n
	if npc == null:
		return
	if kind == "greet" and npc.has_method("say"):
		npc.say("Fair day across the realm, %s." % GameState.player_name, 3.0)
	elif kind == "antagonize":
		GameState.add_npc_grudge(str(npc.npc_name) if "npc_name" in npc else "Villager", 24.0)


func _on_stealth_tool_requested(tool_kind: String) -> void:
	if crime_mgr == null or player == null or not is_instance_valid(player):
		return
	var ppos: Vector3 = player.global_position
	var chosen := tool_kind.to_lower()
	if chosen.is_empty() or chosen == "cycle" or chosen == "use":
		chosen = "chime" if (_stealth_tool_idx % 2 == 0) else "smoke"
		_stealth_tool_idx += 1
	if chosen == "smoke" or chosen == "smoke_pellet":
		if crime_mgr.has_method("throw_smoke_pellet"):
			crime_mgr.throw_smoke_pellet(ppos)
	elif crime_mgr.has_method("drop_resonance_chime"):
		crime_mgr.drop_resonance_chime(ppos)


func _on_player_defeated(_reason: String = "", knocked_out_by_watch: bool = false) -> void:
	if knocked_out_by_watch and crime_mgr != null:
		crime_mgr.confiscate_player_loot()
	GameState.player_hp = GameState.player_max_hp
	GameState.emit_signal("state_updated")
	teleport_to_district(current_district_id, "default", {"silent": true})


func _on_dragon_stage_changed(stage: int) -> void:
	_dragon_awakened = true
	_sync_dragon_visibility()
	_emit_status(str(DragonScript.STAGE_NAMES.get(stage, "Stage %d" % stage)))


func _on_dragon_flame_fired(impact_pos: Vector3, exploded_kegs: int) -> void:
	if sandbox_physics != null and sandbox_physics.has_method("ignite_sphere"):
		sandbox_physics.ignite_sphere(impact_pos, 3.4)
	if farm_mgr_3d != null and farm_mgr_3d.has_method("on_dragon_flame_at"):
		farm_mgr_3d.on_dragon_flame_at(impact_pos)
	for did in _streamed_slots.keys():
		var cm = _streamed_slots[did].get("crime_mgr", null)
		if cm != null and cm.has_method("disable_ward_bell_near"):
			cm.disable_ward_bell_near(impact_pos, 8.5)
	if exploded_kegs > 0:
		_emit_status("Powder keg chain blast!")


func _on_ward_bell_disrupted_dragon(_bell_pos: Vector3, _label: String) -> void:
	_emit_status("Gravensteen Acoustic Ward-Bell rattles %s out of the sky!" % GameState.gold_dragon_name)
	if director != null and director.ui != null and director.ui.has_method("show_dialogue"):
		director.ui.show_dialogue([{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Copper resonance! That ward-bell on Gravensteen's wall is rattling my skull, %s. Cut its rope or blast it before I drop!" % GameState.player_name,
		}])


func _on_corridor_ash_clue_sensed(clue: Dictionary) -> void:
	var mv := str(clue.get("mind_voice", "")).replace("{BOY}", GameState.player_name).replace("{DRAGON}", GameState.gold_dragon_name)
	if mv.is_empty():
		return
	if director != null and director.ui != null and director.ui.has_method("show_dialogue"):
		director.ui.show_dialogue([{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": mv,
		}])
	else:
		_emit_status("%s senses cold ash: %s" % [GameState.gold_dragon_name, str(clue.get("title", ""))])


func _trigger_corridor_discovery(disc_id: String) -> bool:
	if disc_id.is_empty():
		return false
	var StoryDirScript = load("res://scripts/world3d/StoryDirector3D.gd")
	if StoryDirScript == null:
		return false
	var data: Dictionary = StoryDirScript.get_campaign_data()
	var discs: Dictionary = data.get("discoveries", {})
	var ddef: Dictionary = discs.get(disc_id, {})
	if ddef.is_empty():
		return false
	var already := GameState.is_secret_discovered(disc_id)
	var lines: Array = []
	for raw in ddef.get("lines", []):
		if raw is Dictionary:
			var d: Dictionary = raw
			var port_key := str(d.get("portrait", "portrait_uncle.png"))
			var port := port_key
			if port_key == "boy_neutral":
				port = GameState.get_boy_portrait(false)
			elif port_key == "boy_angry":
				port = GameState.get_boy_portrait(true)
			elif port_key == "dragon":
				port = GameState.get_hatchling_portrait()
			var item := {
				"speaker": str(d.get("speaker", "")).replace("{BOY}", GameState.player_name).replace("{DRAGON}", GameState.gold_dragon_name),
				"portrait": port,
				"text": str(d.get("text", "")).replace("{BOY}", GameState.player_name).replace("{DRAGON}", GameState.gold_dragon_name),
			}
			if bool(d.get("telepathic", false)):
				item["telepathic"] = true
			lines.append(item)
	var on_done := func():
		if not already:
			GameState.record_secret_discovery(disc_id)
			var hr := int(ddef.get("hoard_reward", 35))
			var gr := int(ddef.get("gold_reward", 15))
			var lbl := str(ddef.get("item_label", ""))
			GameState.farm_hoard_value += hr
			GameState.player_coins += gr
			if not lbl.is_empty() and not GameState.farm_hoard_items.has(lbl):
				GameState.farm_hoard_items.append(lbl)
			GameState.emit_signal("state_updated")
			_emit_status("Corridor Discovery: %s! (+%d Hoard)" % [str(ddef.get("title", disc_id)), hr])
	if director != null and director.ui != null and director.ui.has_method("show_dialogue") and not lines.is_empty():
		director.ui.show_dialogue(lines, on_done)
	else:
		on_done.call()
	return true


func _on_open_farm_ledger() -> void:
	if director != null and director.ui != null and director.ui.has_method("open_farm_ledger"):
		director.ui.open_farm_ledger(0)


func _on_parchment_letter_ready(title: String, body: String) -> void:
	if director != null and director.ui != null and director.ui.has_method("show_parchment_note"):
		director.ui.show_parchment_note(title, body)


func _on_drone_teleport_player(pos: Vector3) -> void:
	if river_barge != null and river_barge.is_voyaging:
		river_barge._end_voyage_state()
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
	var weather := "clear"
	if GameState.world_clock != null:
		clk_txt = GameState.world_clock.format_clock_text()
		weather = "rain" if GameState.world_clock.is_raining() else "clear"
	var d_stage: int = dragon.stage if (dragon != null and is_instance_valid(dragon) and _dragon_awakened) else 0
	return {
		"region_name": region_display_name,
		"clock_text": clk_txt,
		"weather": weather,
		"dragon_name": GameState.gold_dragon_name if _dragon_awakened else "",
		"dragon_stage": d_stage,
		"status": _last_status,
	}
