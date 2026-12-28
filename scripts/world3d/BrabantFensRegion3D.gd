class_name BrabantFensRegion3D
extends "res://scripts/world3d/WorldRegion3D.gd"

## Flagship Playable Full-3D Sandbox Region: "Brabant Mill-Weir & Reed-Fens" (384m x 384m).
## Unites EVERY 3D system:
##   - BrabantFensBuilder3D terrain, river, millrace, buildings, bridges, foliage & landmarks
##   - Village3DPlayer (combat, climbing, swimming, carry, dragon riding) + Village3DDragon (4-stage)
##   - InteriorManager3D (3 walk-in interiors from res://data/brabant_fens_layout.json)
##   - SandboxPhysics3D (TOTK ropes, 4 knots, fire/keg chemistry, 7 regional shiny trinkets)
##   - WorldClock3D (dynamic day/night & weather)
##   - OrganicCrime3D (4 Wanted Posters, 2 Alarm Bells, Cloak Dye Tub, Evidence Chest, Bailiff)
##   - LivingWorld3D (14 NPCs across 5 factions, 2-NPC gossip, faction brawls, 7 random encounters)
##   - BrabantFarm3D (homestead crops, livestock, automation, hoard, traps, tax raids)
##   - WorldCapers3D (Copper Boiler & Blood-Barge Heist, Prize Bull, Fen-Moonshine Smuggler Run)
##   - Campfire & Butcher Roost, Ropewalk Knot Post, Timber Hoist Crane, Dragon Shrine, River Barge Travel

const AssetLoaderScript := preload("res://scripts/village3d/Village3DAssetLoader.gd")
const PlayerScript := preload("res://scripts/village3d/Village3DPlayer.gd")
const DragonScript := preload("res://scripts/village3d/Village3DDragon.gd")
const NpcAIScript := preload("res://scripts/village3d/Village3DNpcAI.gd")
const DroneCamScript := preload("res://scripts/village3d/Village3DDroneCamera.gd")
const RageBridgeScript := preload("res://scripts/village3d/Village3DRageBridge.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")
const InteriorMgrScript := preload("res://scripts/world3d/InteriorManager3D.gd")
const SandboxPhysicsScript := preload("res://scripts/world3d/SandboxPhysics3D.gd")
const WorldClock3DScript := preload("res://scripts/world3d/WorldClock3D.gd")
const OrganicCrimeScript := preload("res://scripts/world3d/OrganicCrime3D.gd")
const LivingWorldScript := preload("res://scripts/world3d/LivingWorld3D.gd")
const WorldCapersScript := preload("res://scripts/world3d/WorldCapers3D.gd")
const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")
const SaveManagerScript := preload("res://scripts/systems/SaveManager3D.gd")
const KnotCatalogScript := preload("res://scripts/data/KnotCatalog.gd")
const NavMeshBuilderScript := preload("res://scripts/world3d/NavMeshBuilder3D.gd")
const DiegeticPromptScript := preload("res://scripts/world3d/DiegeticPrompt3D.gd")
const BorderPortalScript := preload("res://scripts/world3d/BorderPortal3D.gd")
const SystemicPackScript := preload("res://scripts/world3d/SystemicRegionPack3D.gd")

const LAYOUT_JSON_PATH := "res://data/brabant_fens_layout.json"
const BUILDER_SCRIPT_PATH := "res://scripts/world3d/BrabantFensBuilder3D.gd"
const FARM_SCRIPT_PATH := "res://scripts/world3d/BrabantFarm3D.gd"
const TERRAIN_MATH_PATH := "res://scripts/world3d/BrabantTerrainMath3D.gd"

const HALF_EXTENT := 192.0
const FLIGHT_EXTENT := 184.0
const WATERLINE_Y := -0.50

# Shared Coordinate Contract
const SPAWN_DEFAULT_XZ := Vector2(22.0, 10.0)
const HOMESTEAD_XZ := Vector2(-54.0, 14.0)
const STILL_PAD_XZ := Vector2(-44.0, 24.0)
const CATTLE_PEN_XZ := Vector2(-84.0, 8.0)
const HAMLET_XZ := Vector2(34.0, 10.0)
const TAVERN_SHELTER := Vector3(26.0, 1.55, -14.0)
const GUILDHOUSE_XZ := Vector2(56.0, 6.0)
const ALARM_BELL_1_XZ := Vector2(46.0, 12.0)
const ALARM_BELL_2_XZ := Vector2(58.0, -80.0)
const DYE_TUB_XZ := Vector2(44.0, 22.0)
const EVIDENCE_CHEST_XZ := Vector2(55.0, 5.5)
const CAMPFIRE_XZ := Vector2(18.0, 30.0)
const ROPEWALK_POST_XZ := Vector2(12.0, 22.0)
const TIMBER_CRANE_XZ := Vector2(52.0, -34.0)
const BASTION_XZ := Vector2(64.0, -84.0)
const PASTURE_XZ := Vector2(-90.0, -82.0)
const SMUGGLER_BELL_XZ := Vector2(-44.0, 88.0)
const SMUGGLER_BARGE_XZ := Vector2(-34.0, 88.0)
const SHRINE_XZ := Vector2(92.0, 74.0)
const EAST_BORDER_XZ := Vector2(122.0, 10.0)
const WEST_BORDER_XZ := Vector2(-104.0, 14.0)
const BARGE_PORTAL_XZ := Vector2(-47.5, 84.8)

var asset_loader = null
var world_builder = null
var rage_bridge = null
var interior_mgr = null
var sandbox_physics = null
var crime_mgr = null
var living_world = null
var farm_mgr_3d = null
var capers_3d = null
var nav_region: NavigationRegion3D = null
var diegetic_prompts = null
var systemic_pack = null
var east_border_portal: Node3D = null
var west_border_portal: Node3D = null
var barge_portal: Node3D = null

var npcs: Array = []
var watchmen: Array = []
var bailiff_npc = null

var _terrain_math = null
var _controls_enabled: bool = true
var _last_status: String = ""
var _stealth_tool_idx: int = 0
var _shrine_blessed: bool = false
var _campfire_signals_wired: bool = false


func _init() -> void:
	region_id = "brabant_fens"
	region_display_name = WorldAtlas3DScript.get_region_name(region_id)
	var meta: Dictionary = WorldAtlas3DScript.get_region(region_id)
	world_origin = meta.get("world_origin", Vector3(1140.0, 0.0, 910.0))
	name = "BrabantFensRegion3D"


func enter_region(main_director, opts: Dictionary = {}) -> void:
	super.enter_region(main_director, opts)

	if ResourceLoader.exists(TERRAIN_MATH_PATH):
		_terrain_math = load(TERRAIN_MATH_PATH)

	asset_loader = AssetLoaderScript.new()

	# 1. Build 384m x 384m Brabant Mill-Weir & Reed-Fens terrain, waterways & architecture
	if ResourceLoader.exists(BUILDER_SCRIPT_PATH):
		var BuilderScript = load(BUILDER_SCRIPT_PATH)
		if BuilderScript != null:
			world_builder = BuilderScript.new()
			world_builder.build(self, asset_loader)

	rage_bridge = RageBridgeScript.new()
	var water_cb := Callable(self, "_is_water_at")

	# 2. Player (default spawn (+22.0, +10.0) or requested spawn_id)
	var spawn_id := str(opts.get("spawn_id", "default"))
	var spawn_xf := get_spawn_transform(spawn_id)
	player = PlayerScript.new()
	player.rage_bridge = rage_bridge
	player.region_half_extent = FLIGHT_EXTENT
	player.water_check_cb = water_cb
	if world_builder != null and world_builder.has_method("sample_surface_type"):
		player.surface_check_cb = Callable(world_builder, "sample_surface_type")
	player.setup(asset_loader, spawn_xf.origin)
	add_child(player)
	if world_builder != null and "horse_mount_node" in world_builder and world_builder.horse_mount_node != null:
		player.horse_ref = world_builder.horse_mount_node
	player.disturbance_created.connect(_on_disturbance_created)
	player.prop_grab_changed.connect(_on_prop_grab_changed)
	player.social_action_requested.connect(_on_social_action_requested)
	player.stealth_tool_requested.connect(_on_stealth_tool_requested)
	player.player_defeated.connect(_on_player_defeated)

	# 3. 4-Stage Canonical Obsidian-Gold Dragon
	dragon = DragonScript.new()
	dragon.setup(asset_loader, player)
	add_child(dragon)
	player.dragon_ref = dragon
	dragon.stage_changed.connect(_on_dragon_stage_changed)
	dragon.dragon_flame_fired.connect(_on_dragon_flame_fired)
	var perches: Array[Vector3] = [
		_grounded_v3(HOMESTEAD_XZ.x, HOMESTEAD_XZ.y, 4.8),
		_grounded_v3(HAMLET_XZ.x, HAMLET_XZ.y, 5.2),
		_grounded_v3(BASTION_XZ.x, BASTION_XZ.y, 6.4),
		_grounded_v3(SHRINE_XZ.x, SHRINE_XZ.y, 4.5),
		_grounded_v3(SMUGGLER_BELL_XZ.x, SMUGGLER_BELL_XZ.y, 3.8),
		_grounded_v3(PASTURE_XZ.x, PASTURE_XZ.y, 3.5),
	]
	dragon.perch_points = perches

	# 4. Drone Camera
	drone_cam = DroneCamScript.new()
	add_child(drone_cam)
	drone_cam.teleport_player_requested.connect(_on_drone_teleport_player)

	# 5. Walk-In Interiors from data/brabant_fens_layout.json
	interior_mgr = InteriorMgrScript.new()
	add_child(interior_mgr)
	interior_mgr.build_interiors(world_builder, LAYOUT_JSON_PATH)
	player.interior_mgr_ref = interior_mgr

	# 6. TOTK Sandbox Physics + 7 Regional Shiny Trinkets
	sandbox_physics = SandboxPhysicsScript.new()
	add_child(sandbox_physics)
	sandbox_physics.setup(self, player, world_builder, interior_mgr, false)
	sandbox_physics.set_water_config(WATERLINE_Y, water_cb)
	sandbox_physics.spawn_trinkets([
		{"id": "brabant_mill_goblet", "label": "Miller's Silver Goblet", "value": 45, "pos": _grounded_v3(-50.0, 18.0, 0.35), "col": Color(0.86, 0.88, 0.94)},
		{"id": "weir_brass_astrolabe", "label": "Weir Brass Astrolabe", "value": 55, "pos": _grounded_v3(40.0, -78.0, 0.35), "col": Color(0.92, 0.72, 0.24)},
		{"id": "guild_seal_ring", "label": "Bailiff's Gold Seal", "value": 65, "pos": _grounded_v3(53.0, 9.5, 0.35), "col": Color(0.98, 0.78, 0.22)},
		{"id": "smuggler_amber_flask", "label": "Baltic Amber Flask", "value": 50, "pos": _grounded_v3(-40.0, 84.0, 0.35), "col": Color(0.96, 0.58, 0.16)},
		{"id": "pasture_gold_brooch", "label": "Van Dalen Gold Brooch", "value": 60, "pos": _grounded_v3(-86.0, -76.0, 0.35), "col": Color(0.96, 0.80, 0.26)},
		{"id": "dymphna_reliquary_coin", "label": "St. Dymphna Medallion", "value": 80, "pos": _grounded_v3(95.0, 72.0, 0.35), "col": Color(0.98, 0.86, 0.34)},
		{"id": "crane_yard_compass", "label": "Mason's Brass Compass", "value": 45, "pos": _grounded_v3(50.0, -31.0, 0.35), "col": Color(0.88, 0.68, 0.28)},
	])
	player.sandbox_physics_ref = sandbox_physics
	dragon.set_region_config(FLIGHT_EXTENT, water_cb, sandbox_physics)
	sandbox_physics.loot_collected.connect(func(_id, val): _emit_status("+%d Hoard Shiny!" % val))

	# 7. WorldClock3D
	world_clock = WorldClock3DScript.new()
	add_child(world_clock)
	world_clock.setup(world_builder, player)

	# 8. OrganicCrime3D (4 Wanted Posters, 2 Alarm Bells, Cloak Dye Tub, Evidence Chest, Bailiff)
	crime_mgr = OrganicCrimeScript.new()
	add_child(crime_mgr)
	var sample_cb := Callable(self, "_sample_ground_y")
	crime_mgr.setup({
		"sample_ground_cb": sample_cb,
		"poster_spots": [
			{"pos": _grounded_v3(32.0, 12.5, 1.55), "rot_y": 0.0},
			{"pos": _grounded_v3(28.5, -10.0, 1.55), "rot_y": deg_to_rad(45.0)},
			{"pos": _grounded_v3(52.5, 9.5, 1.55), "rot_y": deg_to_rad(-90.0)},
			{"pos": _grounded_v3(42.0, -78.0, 1.55), "rot_y": deg_to_rad(180.0)},
		],
		"alarm_bells": [
			_grounded_v3(ALARM_BELL_1_XZ.x, ALARM_BELL_1_XZ.y, 0.0),
			_grounded_v3(ALARM_BELL_2_XZ.x, ALARM_BELL_2_XZ.y, 0.0),
		],
		"dye_tub_pos": _grounded_v3(DYE_TUB_XZ.x, DYE_TUB_XZ.y, 0.0),
		"evidence_chest_pos": _grounded_v3(EVIDENCE_CHEST_XZ.x, EVIDENCE_CHEST_XZ.y, 0.56),
		"bailiff_pos": _grounded_v3(GUILDHOUSE_XZ.x - 1.5, GUILDHOUSE_XZ.y + 3.2, 0.0),
	})
	crime_mgr.alarm_rung.connect(func(_pos): _emit_status("Alarm bell rung! Watchmen converging!"))
	crime_mgr.poster_torn.connect(func(rem): _emit_status("Wanted poster torn! (%d remaining)" % rem))
	crime_mgr.evidence_recovered.connect(func(items, coins): _emit_status("Recovered confiscated loot! (%d items, +%d coins)" % [items, coins]))

	# 9. Spawn 14 Living NPCs across 5 factions
	_spawn_brabant_npcs()

	# Wire world_props & NPC arrays into player & dragon
	if world_builder != null and "physics_props" in world_builder:
		player.world_props_ref = world_builder.physics_props
		dragon.props_ref = world_builder.physics_props
	player.npcs_ref = npcs
	dragon.npcs_ref = npcs

	# 10. LivingWorld3D (2-NPC Gossip, Faction Brawls, 7 Dynamic Encounters)
	living_world = LivingWorldScript.new()
	add_child(living_world)
	living_world.setup({
		"npcs_ref": npcs,
		"player_ref": player,
		"crime_ref": crime_mgr,
		"sample_ground_cb": sample_cb,
		"asset_loader": asset_loader,
		"encounter_anchors": [
			{"pos": _grounded_v3(34.0, 12.0, 0.0), "tag": "square"},
			{"pos": _grounded_v3(26.0, -10.0, 0.0), "tag": "tavern"},
			{"pos": _grounded_v3(44.0, -24.0, 0.0), "tag": "road"},
			{"pos": _grounded_v3(-42.0, 82.0, 0.0), "tag": "dock"},
			{"pos": _grounded_v3(-76.0, -40.0, 0.0), "tag": "pasture"},
			{"pos": _grounded_v3(68.0, 48.0, 0.0), "tag": "ridge"},
			{"pos": _grounded_v3(-14.0, 8.0, 0.0), "tag": "bridge"},
		],
	})
	living_world.encounter_started.connect(func(_eid, title, _pos): _emit_status("Nearby: %s" % title))
	living_world.encounter_resolved.connect(func(_eid, outcome): _emit_status(outcome))

	# 11. BrabantFarm3D (Homestead Crops, Livestock, Automation, Hoard, Traps & Tax Raids)
	if ResourceLoader.exists(FARM_SCRIPT_PATH):
		var FarmScript = load(FARM_SCRIPT_PATH)
		if FarmScript != null:
			farm_mgr_3d = FarmScript.new()
			add_child(farm_mgr_3d)
			if farm_mgr_3d.has_method("setup"):
				farm_mgr_3d.setup(world_builder, asset_loader, interior_mgr, sandbox_physics)
			if "livestock_nodes" in farm_mgr_3d:
				for lv in farm_mgr_3d.livestock_nodes:
					dragon.livestock_ref.append(lv)
			if farm_mgr_3d.has_signal("open_ledger_requested"):
				farm_mgr_3d.open_ledger_requested.connect(_on_open_farm_ledger)
			if farm_mgr_3d.has_signal("farm_notice"):
				farm_mgr_3d.farm_notice.connect(_emit_status)
			if farm_mgr_3d.has_signal("hoard_upgraded"):
				farm_mgr_3d.hoard_upgraded.connect(func(_v, max_s): _emit_status("Dragon Max Stage %d unlocked!" % max_s))
			if farm_mgr_3d.has_signal("raid_repelled"):
				farm_mgr_3d.raid_repelled.connect(_on_farm_raid_repelled)

	# 12. WorldCapers3D (All 3 Canonical Open-World Capers)
	capers_3d = WorldCapersScript.new()
	add_child(capers_3d)
	capers_3d.setup(world_builder, farm_mgr_3d, sandbox_physics, dragon, asset_loader)
	capers_3d.caper_notice.connect(_emit_status)
	capers_3d.caper_completed.connect(func(_cid, title): _emit_status("Caper Complete: %s!" % title))
	capers_3d.parchment_letter_ready.connect(_on_parchment_letter_ready)

	# 13. Seamless Overworld BorderPortals (East Steenweg, West Ghent Road, Smuggler's Quay Barge)
	_build_border_portals()

	# 14. Runtime 3D NavigationMesh + PushDoor3D links & dynamic NPC door opening
	var doors_arr: Array = interior_mgr.push_doors if (interior_mgr != null and "push_doors" in interior_mgr) else []
	nav_region = NavMeshBuilderScript.build_for_region(self, self, {
		"waterline_y": WATERLINE_Y,
		"half_extent": HALF_EXTENT,
		"push_doors": doors_arr,
		"cell_size": 0.50,
		"cell_height": 0.25,
	})
	for n in npcs:
		if is_instance_valid(n) and "push_doors_ref" in n:
			n.push_doors_ref = doors_arr

	# 15. 3D Spatial Diegetic Affordance Prompts (zero words / zero keycaps)
	_setup_diegetic_prompts()

	# 16. Unified GTA6 / RDR2 / TOTK Systemic Freedom Pack (Chemistry, Toys, GTA6 Partner AI, Lockup & Repair Crew)
	systemic_pack = SystemicPackScript.new()
	add_child(systemic_pack)
	systemic_pack.attach_to_region(self, {
		"region_id": region_id,
		"sample_ground_cb": sample_cb,
		"waterline_y": WATERLINE_Y,
		"water_check_cb": water_cb,
		"farm_paddock_pos": _grounded_v3(-74.0, 10.0, 0.0),
		"handyman_home": _grounded_v3(38.0, 14.0, 0.0),
		"farm_drop_points": {
			"hoard_pos": _grounded_v3(HOMESTEAD_XZ.x, HOMESTEAD_XZ.y, 0.0),
			"livestock_pos": _grounded_v3(CATTLE_PEN_XZ.x, CATTLE_PEN_XZ.y, 0.0),
			"horse_paddock_pos": _grounded_v3(-74.0, 10.0, 0.0),
			"fence_pos": _grounded_v3(SMUGGLER_BELL_XZ.x, SMUGGLER_BELL_XZ.y, 0.0),
		},
		"boats": [
			{"id": "dijle_skiff", "pos": Vector3(-6.5, WATERLINE_Y, 15.0), "yaw": 0.2, "is_barge": false},
			{"id": "smuggler_praam", "pos": Vector3(-34.0, WATERLINE_Y, 82.0), "yaw": -0.4, "is_barge": true},
		],
		"stealable_horses": [
			{"id": "steenweg_draft", "pos": _grounded_v3(28.0, 16.0, 0.0), "yaw": 1.2, "with_cart": true},
			{"id": "pasture_mare", "pos": _grounded_v3(-78.0, -68.0, 0.0), "yaw": -0.6, "with_cart": false},
		],
		"wall_torches": [
			{"id": "tavern_torch", "pos": _grounded_v3(27.0, -8.0, 1.55)},
			{"id": "guild_torch", "pos": _grounded_v3(52.0, 8.5, 1.55)},
			{"id": "mill_torch", "pos": _grounded_v3(-49.0, 14.0, 1.55)},
		],
		"hiding_spots": [
			{"id": "square_hay", "kind": "haystack", "pos": _grounded_v3(31.5, 15.5, 0.0)},
			{"id": "guild_barrel", "kind": "barrel", "pos": _grounded_v3(50.5, 11.0, 0.0)},
			{"id": "bastion_hay", "kind": "haystack", "pos": _grounded_v3(47.0, -76.0, 0.0)},
		],
		"chemistry_props": [
			{"id": "crossroads_oil", "mat": "oil", "pos": _grounded_v3(25.5, 11.5, 0.0)},
			{"id": "crossroads_water", "mat": "water", "pos": _grounded_v3(27.0, 11.5, 0.0)},
			{"id": "crossroads_flour", "mat": "flour", "pos": _grounded_v3(24.5, 13.0, 0.0)},
			{"id": "crossroads_apple", "mat": "food_raw", "pos": _grounded_v3(26.2, 13.2, 0.0)},
			{"id": "bastion_oil", "mat": "oil", "pos": _grounded_v3(54.0, -78.0, 0.0)},
			{"id": "bastion_keg", "mat": "powder", "pos": _grounded_v3(56.0, -79.0, 0.0)},
		],
		"story_protected_names": ["Bailiff Vermeer", "Miller Willem"],
	})

	# Wire CampfirePanel callbacks cleanly (once)
	_wire_campfire_panel_signals()

	# Ensure canonical GameState flags
	GameState.current_region_id = region_id
	GameState.post_leuven_flipped = true
	if GameState.world_clock != null:
		GameState.world_clock.enabled = true

	# Border entry banner (skipped in headless or while Title Screen is up)
	if DisplayServer.get_name() != "headless" and director != null and director.ui != null:
		var title_up: bool = director.ui.has_method("is_title_visible") and director.ui.is_title_visible()
		if not title_up and director.ui.has_method("play_border_transition"):
			director.ui.play_border_transition("BRABANT MILL-WEIR", "Reed-Fens • Water-Mill & Inquisitor Bastion")


func _exit_tree() -> void:
	if world_builder != null:
		if "settlement_layout" in world_builder and world_builder.settlement_layout != null:
			if world_builder.settlement_layout != world_builder and "world_builder" in world_builder.settlement_layout:
				world_builder.settlement_layout.world_builder = null
			world_builder.settlement_layout = null
		if "tree_generator" in world_builder:
			world_builder.tree_generator = null
		if "foliage_system" in world_builder:
			world_builder.foliage_system = null
	world_builder = null
	rage_bridge = null


func _sample_ground_y(x: float, z: float) -> float:
	if world_builder != null and world_builder.has_method("sample_ground_y"):
		return float(world_builder.sample_ground_y(x, z))
	if _terrain_math != null and _terrain_math.has_method("sample_ground_y"):
		return float(_terrain_math.sample_ground_y(x, z))
	return 0.0


func _grounded_v3(x: float, z: float, y_off: float = 0.0) -> Vector3:
	return Vector3(x, _sample_ground_y(x, z) + y_off, z)


func _is_water_at(pos: Vector3) -> bool:
	if world_builder != null and world_builder.has_method("is_water_at"):
		return bool(world_builder.is_water_at(pos.x, pos.z)) and pos.y < WATERLINE_Y + 0.12
	if _terrain_math != null and _terrain_math.has_method("river_signed_dist"):
		var in_riv: bool = float(_terrain_math.river_signed_dist(pos.x, pos.z)) < 0.0
		var in_mill: bool = _terrain_math.has_method("millrace_signed_dist") and float(_terrain_math.millrace_signed_dist(pos.x, pos.z)) < 0.0
		return (in_riv or in_mill) and pos.y < WATERLINE_Y + 0.12
	return pos.y < WATERLINE_Y


# ==============================================================================
# 14 LIVING NPCS ACROSS 5 FACTIONS
# ==============================================================================

func _spawn_brabant_npcs() -> void:
	npcs.clear()
	watchmen.clear()
	bailiff_npc = null

	var bell_1 := _grounded_v3(ALARM_BELL_1_XZ.x, ALARM_BELL_1_XZ.y, 0.0)
	var bell_2 := _grounded_v3(ALARM_BELL_2_XZ.x, ALARM_BELL_2_XZ.y, 0.0)
	var river_water_ref := Vector3(0.0, WATERLINE_Y, 10.0)

	var defs: Array[Dictionary] = [
		# Townfolk (4)
		{"name": "Innkeeper Mieke", "faction": "townfolk", "watch": false, "glb": "char_clara_3d", "tint": Color(0.68, 0.34, 0.34), "pts": [Vector2(26.0, -9.5), Vector2(31.0, -7.5), Vector2(28.0, -12.5)]},
		{"name": "Baker Pieter", "faction": "townfolk", "watch": false, "glb": "char_baker_3d", "tint": Color(0.84, 0.68, 0.48), "pts": [Vector2(34.0, 14.0), Vector2(39.0, 16.0), Vector2(30.0, 17.0)]},
		{"name": "Miller Willem", "faction": "townfolk", "watch": false, "glb": "char_willem_3d", "tint": Color(0.62, 0.56, 0.44), "pts": [Vector2(-48.0, 14.0), Vector2(-42.0, 18.0), Vector2(-50.0, 20.0)]},
		{"name": "Ropemaker Lotte", "faction": "townfolk", "watch": false, "glb": "char_villager_3d", "tint": Color(0.42, 0.56, 0.40), "pts": [Vector2(14.5, 21.0), Vector2(18.5, 25.0), Vector2(11.0, 26.0)]},
		# Merchants (2)
		{"name": "Quartermaster Vos", "faction": "merchant", "watch": false, "glb": "char_vos_3d", "tint": Color(0.54, 0.40, 0.28), "pts": [Vector2(37.0, 8.0), Vector2(43.0, 10.0), Vector2(36.0, 4.0)]},
		{"name": "Timber Mason Bram", "faction": "merchant", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.58, 0.44, 0.32), "pts": [Vector2(50.0, -31.0), Vector2(56.0, -34.0), Vector2(48.0, -38.0)]},
		# Watch (3 — including Bailiff!)
		{"name": "Bailiff Vermeer", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.28, 0.36, 0.58), "is_bailiff": true, "pts": [Vector2(54.5, 9.2), Vector2(58.0, 9.5)]},
		{"name": "Watchman Dirck", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.28, 0.36, 0.54), "pts": [Vector2(30.0, 6.0), Vector2(45.0, 6.0), Vector2(45.0, 18.0), Vector2(30.0, 18.0)]},
		{"name": "Watchman Koen", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.28, 0.36, 0.54), "pts": [Vector2(44.0, -10.0), Vector2(48.0, -28.0), Vector2(42.0, -22.0)]},
		# Smugglers (2)
		{"name": "Fence Pieter Leaky-Keel", "faction": "smuggler", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.32, 0.36, 0.34), "pts": [Vector2(-42.5, 86.0), Vector2(-39.0, 89.5), Vector2(-46.0, 85.0)]},
		{"name": "Reed-Runner Joris", "faction": "smuggler", "watch": false, "glb": "char_villager_3d", "tint": Color(0.30, 0.42, 0.36), "pts": [Vector2(-52.0, 76.0), Vector2(-46.0, 84.0), Vector2(-56.0, 82.0)]},
		# Inquisitors (3)
		{"name": "Inquisitor Catchpole Roel", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.52, 0.16, 0.16), "pts": [Vector2(38.0, -80.0), Vector2(44.0, -84.0), Vector2(38.0, -88.0)]},
		{"name": "Inquisitor Catchpole Ward", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.52, 0.16, 0.16), "pts": [Vector2(56.0, -80.0), Vector2(64.0, -78.0), Vector2(64.0, -88.0), Vector2(56.0, -88.0)]},
		{"name": "Inquisitor Sergeant Voss", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.60, 0.14, 0.14), "pts": [Vector2(60.0, -84.0), Vector2(68.0, -84.0)]},
	]

	for d in defs:
		var npc = NpcAIScript.new()
		var route: Array[Vector3] = []
		for pt in d["pts"]:
			var p2: Vector2 = pt
			route.append(_grounded_v3(p2.x, p2.y, 0.08))
		var is_w: bool = bool(d["watch"])
		npc.faction = str(d["faction"])
		npc.setup(asset_loader, str(d["name"]), is_w, route, d["tint"], player, str(d["glb"]))
		npc.shelter_target = TAVERN_SHELTER
		npc.crime_system_ref = crime_mgr
		npc.water_ref_pos = river_water_ref
		var first_pt: Vector3 = route[0]
		npc.alarm_bell_pos = bell_2 if first_pt.distance_to(bell_2) < first_pt.distance_to(bell_1) else bell_1
		if npc.faction == "inquisitor":
			npc.is_hostile_zone = true
		add_child(npc)
		npcs.append(npc)
		if is_w:
			watchmen.append(npc)
		if bool(d.get("is_bailiff", false)):
			bailiff_npc = npc

	# Wire shared refs after full roster is built
	for npc in npcs:
		npc.watchmen_ref = watchmen
		npc.all_npcs_ref = npcs


# ==============================================================================
# PER-FRAME STEPPING
# ==============================================================================

func step_region(delta: float) -> void:
	var t_sec := Time.get_ticks_msec() * 0.001
	if world_builder != null:
		if world_builder.has_method("step_environment") and player != null and is_instance_valid(player) and dragon != null and is_instance_valid(dragon):
			world_builder.step_environment(delta, player.global_position, dragon.global_position, dragon.scale.x)
		else:
			if world_builder.has_method("update_physics_machinery"):
				world_builder.update_physics_machinery(t_sec)
			if world_builder.has_method("update_ambient_motion"):
				world_builder.update_ambient_motion(t_sec)
			if world_builder.has_method("update_foliage_actors") and player != null and is_instance_valid(player) and dragon != null and is_instance_valid(dragon):
				world_builder.update_foliage_actors(player.global_position, dragon.global_position, dragon.scale.x)
	if world_clock != null:
		world_clock.step_clock(delta)
	if sandbox_physics != null:
		sandbox_physics.step_physics(delta)
	if interior_mgr != null:
		interior_mgr.step_interiors(delta, player)
	if crime_mgr != null:
		crime_mgr.step_crime(delta, npcs)
	if living_world != null:
		living_world.step_living_world(delta)
	if farm_mgr_3d != null and farm_mgr_3d.has_method("step_farm"):
		farm_mgr_3d.step_farm(delta, player, dragon)
	if capers_3d != null:
		capers_3d.step_capers(delta, player, dragon)
	if diegetic_prompts != null and is_instance_valid(diegetic_prompts) and player != null and is_instance_valid(player):
		if world_builder != null and "horse_mount_node" in world_builder and world_builder.horse_mount_node != null and is_instance_valid(world_builder.horse_mount_node):
			diegetic_prompts.update_prompt_pos("warhorse_mount", world_builder.horse_mount_node.global_position)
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


# ==============================================================================
# SIGNAL HANDLERS (CRIME, SOCIAL, STEALTH, DEFEAT, DRAGON, FARM, CAPERS)
# ==============================================================================

func _on_disturbance_created(world_pos: Vector3, kind: String, severity: float) -> void:
	var ppos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else world_pos
	var witness_name := ""
	for npc in npcs:
		if not is_instance_valid(npc):
			continue
		if npc.has_method("on_disturbance"):
			npc.on_disturbance(world_pos, kind, severity, ppos)
		if witness_name.is_empty() and (npc as Node3D).global_position.distance_to(world_pos) < 18.0:
			witness_name = str(npc.npc_name)
	if crime_mgr != null and (not witness_name.is_empty() or severity >= 0.85):
		crime_mgr.report_witnessed_crime(world_pos, kind, severity, witness_name)
	if kind == "flame" or kind == "blast" or kind == "keg_blast":
		_emit_status("Witnesses alerted!")


func _on_prop_grab_changed(prop_name: String) -> void:
	if prop_name.is_empty():
		_emit_status("")
	else:
		_emit_status("Holding: %s" % prop_name)


func _find_nearest_npc(max_dist: float = 5.5):
	if player == null or not is_instance_valid(player):
		return null
	var ppos: Vector3 = player.global_position
	var best = null
	var best_d := max_dist
	for npc in npcs:
		if not is_instance_valid(npc):
			continue
		if npc.has_method("is_unconscious") and npc.is_unconscious():
			continue
		var d: float = (npc as Node3D).global_position.distance_to(ppos)
		if d < best_d:
			best_d = d
			best = npc
	return best


func _on_social_action_requested(kind: String) -> void:
	var npc = _find_nearest_npc(6.0)
	if npc == null:
		_emit_status("No one nearby to %s." % kind)
		return
	match kind:
		"greet":
			if npc.has_method("say"):
				var greet_line := "Fair day on the Brabant fen, %s." % GameState.player_name
				if npc.faction == "smuggler":
					greet_line = "Keep your voice low — the barge runs at dusk."
				elif npc.faction == "inquisitor":
					greet_line = "Step back from the weir, peasant."
				elif npc.faction == "watch":
					greet_line = "Keep the peace in Mill-Weir Crossroads."
				npc.say(greet_line, 3.2)
			_emit_status("Greeted %s." % npc.npc_name)
		"antagonize":
			GameState.add_npc_grudge(npc.npc_name, 24.0)
			if npc.has_method("say"):
				npc.say("Watch your tongue, whelp!", 2.8)
			# Spark a faction brawl if another opposing NPC is within 14m!
			var rival = null
			for other in npcs:
				if not is_instance_valid(other) or other == npc:
					continue
				if other.faction != npc.faction and (other as Node3D).global_position.distance_to((npc as Node3D).global_position) < 14.0:
					rival = other
					break
			if rival != null and living_world != null:
				var count: int = living_world.spark_faction_brawl(npc, rival)
				_emit_status("Antagonized %s — sparked a %d-person faction brawl!" % [npc.npc_name, count])
			else:
				_emit_status("Antagonized %s!" % npc.npc_name)
		"defuse":
			if npc.has_method("on_defuse_attempt"):
				var ok: bool = bool(npc.on_defuse_attempt())
				_emit_status(("Defused %s." if ok else "%s isn't buying it!") % npc.npc_name)
			else:
				_emit_status("Tried to calm %s." % npc.npc_name)


func _on_stealth_tool_requested(tool_kind: String) -> void:
	if crime_mgr == null or player == null or not is_instance_valid(player):
		return
	var ppos: Vector3 = player.global_position
	var chosen := tool_kind.to_lower()
	if chosen.is_empty() or chosen == "cycle" or chosen == "use":
		chosen = "chime" if (_stealth_tool_idx % 2 == 0) else "smoke"
		_stealth_tool_idx += 1
	if chosen == "smoke" or chosen == "smoke_pellet":
		if crime_mgr.throw_smoke_pellet(ppos):
			_emit_status("Smoke Pellet deployed! (%d left)" % GameState.smoke_pellets)
		else:
			_emit_status("Out of Smoke Pellets!")
	else:
		if crime_mgr.drop_resonance_chime(ppos):
			_emit_status("Resonance Chime placed! (%d left)" % GameState.resonance_chimes)
		else:
			_emit_status("Out of Resonance Chimes!")


func _on_player_defeated(reason: String, knocked_out_by_watch: bool) -> void:
	if knocked_out_by_watch:
		if systemic_pack != null and systemic_pack.has_method("handle_watch_capture"):
			systemic_pack.handle_watch_capture()
		elif crime_mgr != null and crime_mgr.has_method("imprison_player"):
			crime_mgr.imprison_player(player)
		GameState.city_heat = minf(GameState.city_heat, 15.0)
		GameState.emit_signal("state_updated")
		for npc in npcs:
			if is_instance_valid(npc) and "state" in npc and int(npc.get("state")) == Village3DNpcAI.State.PURSUE:
				npc.set("state", Village3DNpcAI.State.PATROL)
		return

	if director != null and director.ui != null and director.ui.has_method("show_death_screen"):
		director.ui.show_death_screen(reason, Callable(self, "_respawn_after_death"))
	else:
		_respawn_after_death()


func _respawn_after_death() -> void:
	GameState.player_hp = GameState.player_max_hp
	GameState.emit_signal("state_updated")
	teleport_player("campfire")
	_emit_status("Woke by the Mill-Weir Campfire.")


func _on_dragon_stage_changed(stage: int) -> void:
	var sname: String = str(DragonScript.STAGE_NAMES.get(stage, "Stage %d" % stage))
	_emit_status(sname)


func _on_dragon_flame_fired(impact_pos: Vector3, exploded_kegs: int) -> void:
	if sandbox_physics != null and sandbox_physics.has_method("ignite_sphere"):
		sandbox_physics.ignite_sphere(impact_pos, 3.4)
	if farm_mgr_3d != null and farm_mgr_3d.has_method("on_dragon_flame_at"):
		farm_mgr_3d.on_dragon_flame_at(impact_pos)
	if exploded_kegs > 0:
		_emit_status("Powder keg chain blast!")


func _on_open_farm_ledger() -> void:
	if director != null and director.ui != null and director.ui.has_method("open_farm_ledger"):
		director.ui.open_farm_ledger(0)


func _on_farm_raid_repelled(bonus_coins: int) -> void:
	_emit_status("Inquisitor Tax Raid repelled! (+%d groats)" % bonus_coins)
	if systemic_pack != null and systemic_pack.story_director != null and systemic_pack.story_director.has_method("trigger_chapter1_finale"):
		if GameState.is_caper_complete("copper_boiler_heist") and not GameState.is_story_beat_complete("ch1_finale_weir"):
			systemic_pack.story_director.trigger_chapter1_finale()


func _on_parchment_letter_ready(title: String, body: String) -> void:
	if director != null and director.ui != null and director.ui.has_method("show_parchment_note"):
		director.ui.show_parchment_note(title, body)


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
	if cp.has_signal("kestrel_handoff_requested") and not cp.kestrel_handoff_requested.is_connected(_on_campfire_kestrel):
		cp.kestrel_handoff_requested.connect(_on_campfire_kestrel)


func _on_campfire_fed_dragon(_new_bond: int) -> void:
	if dragon != null and is_instance_valid(dragon) and dragon.has_method("play_eat_reaction"):
		dragon.play_eat_reaction()
	_emit_status("%s enjoyed the roast! (+Bond)" % GameState.gold_dragon_name)


func _on_campfire_rested() -> void:
	if player != null and is_instance_valid(player):
		SaveManagerScript.save_game(region_id, player.global_position)
	_emit_status("Rested by the campfire & saved 3D expedition.")


func _on_campfire_kestrel() -> void:
	var done := GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER)
	var dispatch: Dictionary = WorldCaperDirectorScript.get_anna_copper_boiler_dispatch(done)
	_on_parchment_letter_ready(
		str(dispatch.get("title", "Kestrel Dispatch — Captain Anna")),
		str(dispatch.get("body", "")) + "\n\n— " + str(dispatch.get("seal", "Captain Anna")),
	)


# ==============================================================================
# INTERACT DISPATCH ([E] — CALLED BY Main.gd BEFORE PROP GRAB!)
# ==============================================================================

func try_interact() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var ppos: Vector3 = player.global_position

	# 1. Tear nearby Wanted Poster
	if crime_mgr != null and crime_mgr.try_tear_nearest_poster(ppos):
		return true

	# 2. Cloak Dye Tub (<3.0m of (+44, +22))
	if crime_mgr != null and Vector2(ppos.x - DYE_TUB_XZ.x, ppos.z - DYE_TUB_XZ.y).length() < 3.0:
		crime_mgr.use_cloak_dye_tub()
		_emit_status("Dyed your cloak fresh — Watch heat cleared!")
		return true

	# 3. Confiscated Evidence Chest (<3.0m inside Guildhouse (+55, +5.5))
	if crime_mgr != null and Vector2(ppos.x - EVIDENCE_CHEST_XZ.x, ppos.z - EVIDENCE_CHEST_XZ.y).length() < 3.0:
		var rec: Dictionary = crime_mgr.recover_evidence_chest()
		if int(rec.get("items", 0)) > 0 or int(rec.get("coins", 0)) > 0:
			return true
		_emit_status("Evidence Chest is empty.")
		return true

	# 4. Bailiff Bribe (<3.2m of Bailiff NPC when city_heat > 0)
	if crime_mgr != null and bailiff_npc != null and is_instance_valid(bailiff_npc) and GameState.city_heat > 0.0:
		if ppos.distance_to((bailiff_npc as Node3D).global_position) < 3.2:
			var res: Dictionary = crime_mgr.bribe_bailiff()
			_emit_status(str(res.get("msg", "")))
			return true

	# 5. Campfire & Butcher Roost (<3.4m of (+18, +30))
	if Vector2(ppos.x - CAMPFIRE_XZ.x, ppos.z - CAMPFIRE_XZ.y).length() < 3.4:
		if director != null and director.ui != null and director.ui.has_method("open_campfire_roost"):
			_wire_campfire_panel_signals()
			director.ui.open_campfire_roost(region_id, CAMPFIRE_XZ, "Brabant Mill-Weir Campfire", true, "Read Anna's Kestrel Dispatch")
			return true

	# 6. Ropewalk Mooring Post (<3.2m of (+12, +22)) -> KnotMinigame for all 4 knots
	if Vector2(ppos.x - ROPEWALK_POST_XZ.x, ppos.z - ROPEWALK_POST_XZ.y).length() < 3.2:
		if director != null and director.ui != null and director.ui.has_method("open_knot_minigame"):
			var order := KnotCatalogScript.KNOT_ORDER
			var kid: String = order[clampi(GameState.active_knot_index, 0, order.size() - 1)]
			director.ui.open_knot_minigame(kid, func():
				GameState.active_knot_index = (GameState.active_knot_index + 1) % order.size()
				GameState.equipped_knot = order[GameState.active_knot_index]
				GameState.player_coins += 12
				GameState.emit_signal("state_updated")
				_emit_status("Mastered %s! (+12 coins)" % kid)
			)
			return true

	# 7. Timber Hoist Crane Yard (<3.8m of (+52, -34)) -> MasonCraneMinigamePanel
	if Vector2(ppos.x - TIMBER_CRANE_XZ.x, ppos.z - TIMBER_CRANE_XZ.y).length() < 3.8:
		if director != null and director.ui != null and director.ui.has_method("open_mason_minigame"):
			director.ui.open_mason_minigame(func():
				GameState.player_coins += 22
				GameState.emit_signal("state_updated")
				_emit_status("Timber hoist balanced! (+22 coins)")
			)
			return true

	# 8. Ancient Golden Dragon Shrine (<4.2m of (+92, +74))
	if Vector2(ppos.x - SHRINE_XZ.x, ppos.z - SHRINE_XZ.y).length() < 4.2:
		_interact_dragon_shrine()
		return true

	# 9. Smuggler's River Barge Bell-Post (<3.8m of (-44, +88) or Barge Portal) -> River Barge Travel
	if Vector2(ppos.x - SMUGGLER_BELL_XZ.x, ppos.z - SMUGGLER_BELL_XZ.y).length() < 3.8 or (barge_portal != null and is_instance_valid(barge_portal) and barge_portal.is_player_near(ppos, 4.2)):
		_open_river_barge_travel_dialogue()
		return true

	# 10. Active Random Encounter interactable
	if living_world != null:
		var enc_res: Dictionary = living_world.interact_active_encounter(ppos)
		if bool(enc_res.get("ok", false)):
			return true

	# 11. Farmstead interactables, Prize Bull coax & StoryDirector3D (Kestrel Porch, Noticeboards, Secrets)
	if farm_mgr_3d != null and farm_mgr_3d.has_method("try_interact") and bool(farm_mgr_3d.try_interact(ppos)):
		return true
	if capers_3d != null and capers_3d.try_coax_prize_bull(ppos):
		return true
	if systemic_pack != null and systemic_pack.has_method("try_interact") and bool(systemic_pack.try_interact(ppos)):
		return true

	# 12. Return false so Village3DPlayer's [E] prop/unconscious-NPC pickup runs normally!
	return false


func _interact_dragon_shrine() -> void:
	if not _shrine_blessed:
		_shrine_blessed = true
		GameState.dragon_bond = mini(100, GameState.dragon_bond + 20)
		GameState.dragon_hoard_value += 100
		GameState.emit_signal("state_updated")
		if SoundManager != null and SoundManager.has_method("play_gold_sense"):
			SoundManager.play_gold_sense()
		_emit_status("St. Dymphna's Ancient Shrine resonates! (+20 Dragon Bond, +100 Hoard Potential)")
	else:
		_emit_status("The Ancient Dragon Shrine hums warmly beside %s." % GameState.gold_dragon_name)

	var dname := GameState.gold_dragon_name.strip_edges()
	var is_default := dname.is_empty() or dname == "Golden Hatchling" or dname == "Aurelius" or dname == "Golden Drake"
	if is_default and director != null and director.ui != null and director.ui.has_method("open_dragon_name_prompt"):
		director.ui.open_dragon_name_prompt(func():
			_emit_status("Named your golden dragon: %s!" % GameState.gold_dragon_name)
		)


func _open_river_barge_travel_dialogue() -> void:
	if director == null or director.ui == null or not director.ui.has_method("show_dialogue"):
		return
	var lines: Array = [
		{
			"speaker": "Fence Pieter Leaky-Keel",
			"text": "The tide on the Dijle is turning, %s. Where shall we pole the river barge tonight?" % GameState.player_name,
			"choices": [
				{
					"label": "Pole west to Ghent Korenlei",
					"callback": func(): _sail_by_barge("ghent_city", "barge_landing", "GRAND CITY OF GHENT", "Korenlei Quay • River Leie"),
				},
				{
					"label": "Sail downriver to Port of Bruges",
					"callback": func(): _sail_by_barge("port_of_bruges", "default", "PORT OF BRUGES", "Flemish Harbor • Merchants & Ropewalk"),
				},
				{
					"label": "Pole upstream to Heverlee Valley",
					"callback": func(): _sail_by_barge("heverlee_valley", "default", "HEVERLEE MILL-CROSSROADS", "Brabant Valley • Market Square & Windmill Ridge"),
				},
				{
					"label": "Stay in Brabant Mill-Weir",
					"callback": Callable(),
				},
			],
		}
	]
	director.ui.show_dialogue(lines)


func _sail_by_barge(target_region_id: String, target_spawn: String, banner_title: String, banner_sub: String) -> void:
	_on_border_portal_triggered(target_region_id, target_spawn, banner_title, banner_sub)


func _build_border_portals() -> void:
	east_border_portal = BorderPortalScript.new()
	east_border_portal.position = _grounded_v3(EAST_BORDER_XZ.x, EAST_BORDER_XZ.y, 0.0)
	east_border_portal.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(east_border_portal)
	east_border_portal.setup({
		"portal_id": "brabant_east_heverlee",
		"portal_kind": "road",
		"target_region": "heverlee_valley",
		"target_spawn": "west_gate",
		"banner_title": "HEVERLEE MILL-CROSSROADS",
		"banner_sub": "Brabant Valley • Market Square & Windmill Ridge",
		"sign_text": "EAST STEENWEG\nHEVERLEE →",
	})
	east_border_portal.portal_triggered.connect(_on_border_portal_triggered)

	west_border_portal = BorderPortalScript.new()
	west_border_portal.position = _grounded_v3(WEST_BORDER_XZ.x, WEST_BORDER_XZ.y, 0.0)
	west_border_portal.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	add_child(west_border_portal)
	west_border_portal.setup({
		"portal_id": "brabant_west_ghent",
		"portal_kind": "road",
		"target_region": "ghent_city",
		"target_spawn": "brabant_gate",
		"banner_title": "GRAND CITY OF GHENT",
		"banner_sub": "Korenlei & Graslei • River Leie & Gravensteen",
		"sign_text": "WEST ROAD\n← GHENT KORENLEI",
	})
	west_border_portal.portal_triggered.connect(_on_border_portal_triggered)

	barge_portal = BorderPortalScript.new()
	barge_portal.position = _grounded_v3(BARGE_PORTAL_XZ.x, BARGE_PORTAL_XZ.y, 0.0)
	barge_portal.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	add_child(barge_portal)
	barge_portal.setup({
		"portal_id": "brabant_smuggler_barge",
		"portal_kind": "barge",
		"target_region": "ghent_city",
		"target_spawn": "barge_landing",
		"banner_title": "GRAND CITY OF GHENT",
		"banner_sub": "Korenlei Quay • River Leie",
		"sign_text": "REED QUAY BARGE\nGHENT • BRUGES",
	})
	barge_portal.portal_triggered.connect(_on_border_portal_triggered)


func _on_border_portal_triggered(target_region: String, target_spawn: String, banner_title: String, banner_sub: String) -> void:
	if director == null:
		return
	if director.has_method("transition_to_region"):
		director.transition_to_region(target_region, target_spawn, banner_title, banner_sub)
	elif director.has_method("load_region"):
		if director.ui != null and director.ui.has_method("play_border_transition"):
			director.ui.play_border_transition(banner_title, banner_sub)
		director.load_region(target_region, {"skip_intro": true, "spawn_id": target_spawn})


func _setup_diegetic_prompts() -> void:
	diegetic_prompts = DiegeticPromptScript.new()
	diegetic_prompts.name = "DiegeticPrompts3D"
	add_child(diegetic_prompts)

	# 1. Weir Winch & Culvert Grate (Copper Boiler Caper)
	diegetic_prompts.register_prompt(
		"weir_winch",
		_grounded_v3(WorldCapersScript.WEIR_WINCH_XZ.x, WorldCapersScript.WEIR_WINCH_XZ.y, 0.0),
		"winch",
		func() -> bool:
			if GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
				return false
			if capers_3d != null and is_instance_valid(capers_3d) and (capers_3d.sluice_pulled == true):
				return false
			return true,
		10.5, 4.0, 1.85, true
	)
	diegetic_prompts.register_prompt(
		"weir_culvert",
		_grounded_v3(WorldCapersScript.CULVERT_ENTRY_XZ.x, WorldCapersScript.CULVERT_ENTRY_XZ.y, 0.0),
		"culvert",
		func() -> bool:
			return not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER),
		10.5, 4.0, 1.65, true
	)

	# 2. Campfire, Ropewalk, Timber Crane, Dragon Shrine
	diegetic_prompts.register_prompt(
		"campfire_roost",
		_grounded_v3(CAMPFIRE_XZ.x, CAMPFIRE_XZ.y, 0.0),
		"campfire",
		Callable(), 9.5, 3.8, 1.65, true
	)
	diegetic_prompts.register_prompt(
		"ropewalk_post",
		_grounded_v3(ROPEWALK_POST_XZ.x, ROPEWALK_POST_XZ.y, 0.0),
		"knot",
		Callable(), 9.0, 3.5, 1.65, true
	)
	diegetic_prompts.register_prompt(
		"timber_crane",
		_grounded_v3(TIMBER_CRANE_XZ.x, TIMBER_CRANE_XZ.y, 0.0),
		"crane",
		Callable(), 11.0, 4.2, 2.05, true
	)
	diegetic_prompts.register_prompt(
		"dragon_shrine",
		_grounded_v3(SHRINE_XZ.x, SHRINE_XZ.y, 0.0),
		"shrine",
		func() -> bool:
			return not _shrine_blessed,
		12.0, 4.4, 2.15, true
	)

	# 3. Homestead Ledger & Farm Crops
	var ledger_xz := HOMESTEAD_XZ + Vector2(3.5, 4.5)
	diegetic_prompts.register_prompt(
		"homestead_ledger",
		_grounded_v3(ledger_xz.x, ledger_xz.y, 0.0),
		"ledger",
		Callable(), 9.5, 3.8, 1.65, true
	)
	diegetic_prompts.register_prompt(
		"homestead_crops",
		_grounded_v3(-68.0, 26.0, 0.0),
		"crop",
		Callable(), 9.5, 3.8, 1.55, true
	)

	# 4. Crime & Stealth Landmarks (Alarm Bells, Cloak Dye Tub, Evidence Chest, Wanted Posters)
	diegetic_prompts.register_prompt(
		"alarm_bell_1",
		_grounded_v3(ALARM_BELL_1_XZ.x, ALARM_BELL_1_XZ.y, 0.0),
		"bell",
		Callable(), 9.5, 3.8, 2.25, true
	)
	diegetic_prompts.register_prompt(
		"alarm_bell_2",
		_grounded_v3(ALARM_BELL_2_XZ.x, ALARM_BELL_2_XZ.y, 0.0),
		"bell",
		Callable(), 9.5, 3.8, 2.25, true
	)
	diegetic_prompts.register_prompt(
		"cloak_dye_tub",
		_grounded_v3(DYE_TUB_XZ.x, DYE_TUB_XZ.y, 0.0),
		"dye",
		Callable(), 9.0, 3.5, 1.55, true
	)
	diegetic_prompts.register_prompt(
		"evidence_chest",
		_grounded_v3(EVIDENCE_CHEST_XZ.x, EVIDENCE_CHEST_XZ.y, 0.56),
		"chest",
		func() -> bool:
			return GameState.city_heat > 0.0,
		9.0, 3.5, 1.45, true
	)
	if crime_mgr != null and "_posters" in crime_mgr:
		for i in range(crime_mgr._posters.size()):
			var p_entry: Dictionary = crime_mgr._posters[i]
			var p_pos: Vector3 = p_entry.get("pos", Vector3.ZERO)
			var poster_idx: int = i
			diegetic_prompts.register_prompt(
				"wanted_poster_%d" % poster_idx,
				p_pos,
				"poster",
				func() -> bool:
					if GameState.city_heat < OrganicCrimeScript.HEAT_POSTER_THRESHOLD:
						return false
					if crime_mgr == null or not is_instance_valid(crime_mgr):
						return false
					if poster_idx >= crime_mgr._posters.size():
						return false
					return (crime_mgr._posters[poster_idx].get("torn", false) != true),
				8.5, 3.4, 0.85, false
			)

	# 5. Smuggler's Quay Barge Landing
	var smuggler_y := maxf(_sample_ground_y(SMUGGLER_BELL_XZ.x, SMUGGLER_BELL_XZ.y), 0.68)
	diegetic_prompts.register_prompt(
		"smuggler_barge",
		Vector3(SMUGGLER_BELL_XZ.x, smuggler_y, SMUGGLER_BELL_XZ.y),
		"barge",
		Callable(), 11.0, 4.2, 2.15, true
	)

	# 6. Rideable Warhorse (position updated each frame in step_region)
	if world_builder != null and "horse_mount_node" in world_builder and world_builder.horse_mount_node != null and is_instance_valid(world_builder.horse_mount_node):
		diegetic_prompts.register_prompt(
			"warhorse_mount",
			world_builder.horse_mount_node.global_position,
			"horse",
			func() -> bool:
				if player == null or not is_instance_valid(player):
					return false
				var riding_horse: bool = (
					(player.move_state == PlayerScript.MoveState.RIDING or player.move_state == PlayerScript.MoveState.MOUNTING)
					and player._riding_mount_kind == "horse"
				)
				return not riding_horse,
			9.5, 3.8, 2.10, true
		)

	# 7. Road Border Archways (East Steenweg & West Ghent Road)
	if east_border_portal != null and is_instance_valid(east_border_portal):
		diegetic_prompts.register_prompt(
			"border_east_heverlee",
			east_border_portal.global_position,
			"border",
			Callable(), 16.0, 6.0, 2.40, true
		)
	if west_border_portal != null and is_instance_valid(west_border_portal):
		diegetic_prompts.register_prompt(
			"border_west_ghent",
			west_border_portal.global_position,
			"border",
			Callable(), 16.0, 6.0, 2.40, true
		)


# ==============================================================================
# SPAWNS, CAMERA, DRONE, HOT-RELOAD & HUD SUMMARY
# ==============================================================================

func get_spawn_transform(spawn_id: String = "default") -> Transform3D:
	var xz := SPAWN_DEFAULT_XZ
	var yaw := 0.0
	match spawn_id:
		"farm":
			xz = HOMESTEAD_XZ
			yaw = deg_to_rad(90.0)
		"bastion":
			xz = Vector2(BASTION_XZ.x - 10.0, BASTION_XZ.y + 12.0)
			yaw = deg_to_rad(-35.0)
		"pasture":
			xz = Vector2(PASTURE_XZ.x + 6.0, PASTURE_XZ.y + 8.0)
			yaw = deg_to_rad(-140.0)
		"smuggler":
			xz = Vector2(SMUGGLER_BELL_XZ.x - 2.0, SMUGGLER_BELL_XZ.y - 4.0)
			yaw = deg_to_rad(135.0)
		"ridge":
			xz = Vector2(SHRINE_XZ.x - 5.0, SHRINE_XZ.y - 4.0)
			yaw = deg_to_rad(45.0)
		"tavern":
			xz = Vector2(TAVERN_SHELTER.x, TAVERN_SHELTER.z + 5.0)
			yaw = PI
		"guildhouse":
			xz = Vector2(GUILDHOUSE_XZ.x - 4.0, GUILDHOUSE_XZ.y + 5.0)
			yaw = deg_to_rad(-90.0)
		"campfire":
			xz = Vector2(CAMPFIRE_XZ.x - 2.5, CAMPFIRE_XZ.y - 2.5)
			yaw = deg_to_rad(30.0)
		"east_gate":
			xz = Vector2(112.0, 10.0)
			yaw = deg_to_rad(-90.0)
		"west_gate":
			xz = Vector2(-94.0, 14.0)
			yaw = deg_to_rad(90.0)
		_:
			xz = SPAWN_DEFAULT_XZ
			yaw = 0.0
	var pos := _grounded_v3(xz.x, xz.y, 0.22)
	return Transform3D(Basis(Vector3.UP, yaw), pos)


func teleport_player(spawn_id: String) -> void:
	if player == null or not is_instance_valid(player):
		return
	var xf := get_spawn_transform(spawn_id)
	player.global_position = xf.origin
	player.velocity = Vector3.ZERO
	if dragon != null and is_instance_valid(dragon) and not dragon.is_mounted:
		dragon.global_position = xf.origin + Vector3(-2.4, 0.0, 1.8)


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if player != null and is_instance_valid(player):
		player.input_enabled = enabled
		player.set_physics_process(enabled)
		player.set_process_unhandled_input(enabled)
		player.set_process_input(enabled)
	if dragon != null and is_instance_valid(dragon):
		dragon.set_physics_process(true)


func set_drone_mode(active: bool) -> void:
	if drone_cam == null or not is_instance_valid(drone_cam):
		return
	if active:
		var start_pos: Vector3 = player.global_position + Vector3(0.0, 4.5, 6.0) if (player != null and is_instance_valid(player)) else Vector3(22.0, 6.0, 18.0)
		if drone_cam.has_method("activate"):
			drone_cam.activate(start_pos)
	else:
		if drone_cam.has_method("deactivate"):
			var pcam: Camera3D = player.camera if (player != null and is_instance_valid(player)) else null
			drone_cam.deactivate(pcam)


func _on_drone_teleport_player(pos: Vector3) -> void:
	if player != null and is_instance_valid(player):
		player.global_position = pos + Vector3(0.0, 0.25, 0.0)
		player.velocity = Vector3.ZERO
		if drone_cam != null and drone_cam.active:
			drone_cam.deactivate(player.camera)
		if director != null and director.has_method("_sync_mouse_and_controls"):
			director._sync_mouse_and_controls()


func hot_reload_layout() -> int:
	return reload_layout_json()


func reload_layout_json() -> int:
	if world_builder != null and world_builder.has_method("hot_reload_layout"):
		world_builder.hot_reload_layout(asset_loader)
		_emit_status("Reloaded brabant_fens_layout.json!")
		return 1
	if world_builder != null and "settlement_layout" in world_builder and world_builder.settlement_layout != null and world_builder.settlement_layout.has_method("reload_from_json"):
		var count: int = world_builder.settlement_layout.reload_from_json()
		_emit_status("Reloaded brabant_fens_layout.json (%d entries)" % count)
		return count
	return 0


func get_camera_orbit_target() -> Vector3:
	return _grounded_v3(SPAWN_DEFAULT_XZ.x - 10.0, SPAWN_DEFAULT_XZ.y - 4.0, 4.2)


func get_world_clock():
	return world_clock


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
	var status_txt := _last_status
	if status_txt.is_empty() and capers_3d != null:
		status_txt = capers_3d.get_active_caper_summary()
	return {
		"region_name": region_display_name,
		"clock_text": clk_txt,
		"weather": weather,
		"dragon_name": GameState.gold_dragon_name,
		"dragon_stage": d_stage,
		"status": status_txt,
	}
