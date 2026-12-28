class_name GhentKorenleiRegion3D
extends "res://scripts/world3d/WorldRegion3D.gd"

## Flagship Playable Full-3D Urban Canal Region: "Ghent Korenlei & Gravensteen" (280m x 280m).
## Unites:
##   - GhentKorenleiBuilder3D (Korenlei/Graslei quays, River Leie, Sint-Michielsbrug, Gravensteen Keep)
##   - Village3DPlayer + Combat + Village3DDragon (4-stage canonical obsidian-gold dragon)
##   - InteriorManager3D (2 walk-in interiors: Crooked Loom Tavern & Bailiff's Guildhall)
##   - SandboxPhysics3D (TOTK ropes/chemistry + 5 Ghent shiny trinkets)
##   - WorldClock3D + OrganicCrime3D (3 Wanted Posters, 1 Alarm Bell, Dye Tub, Evidence Chest, Bailiff)
##   - LivingWorld3D (12 living NPCs across 5 factions)
##   - Two BorderPortal3D travel links (Brabantpoort East Road Archway & Korenlei River Barge Landing)
##   - Signature Caper: The Leie Toll-Chain & Silk Vault Caper (+180 Hoard, frees smuggler barge!)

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
const BorderPortalScript := preload("res://scripts/world3d/BorderPortal3D.gd")
const SystemicPackScript := preload("res://scripts/world3d/SystemicRegionPack3D.gd")
const BuilderScript := preload("res://scripts/world3d/GhentKorenleiBuilder3D.gd")
const TerrainMath := preload("res://scripts/world3d/GhentTerrainMath3D.gd")

const LAYOUT_JSON_PATH := "res://data/ghent_korenlei_layout.json"
const NAVMESH_BUILDER_PATH := "res://scripts/world3d/NavMeshBuilder3D.gd"
const DIEGETIC_PROMPT_PATH := "res://scripts/world3d/DiegeticPrompt3D.gd"

const HALF_EXTENT := 140.0
const FLIGHT_EXTENT := 132.0
const WATERLINE_Y := -0.45

# Shared Coordinate Contract
const KORENLEI_SPAWN_XZ := Vector2(-18.0, 6.0)
const BRABANT_GATE_SPAWN_XZ := Vector2(98.0, 4.0)
const BARGE_LANDING_SPAWN_XZ := Vector2(-18.5, 44.0)
const GRAVENSTEEN_SPAWN_XZ := Vector2(-30.0, -54.0)
const VRIJDAGMARKT_SPAWN_XZ := Vector2(50.0, -4.0)
const TAVERN_SPAWN_XZ := Vector2(-44.0, 24.0)
const TAVERN_SHELTER := Vector3(-44.0, 1.55, 16.0)

const TOLL_WINCH_XZ := Vector2(13.5, -34.0)
const CULVERT_XZ := Vector2(-44.0, -44.0)
const SILK_COFFER_XZ := Vector2(-56.0, -56.0)
const ALARM_BELL_XZ := Vector2(52.0, -14.0)
const DYE_TUB_XZ := Vector2(-34.0, 20.0)
const EVIDENCE_CHEST_XZ := Vector2(65.6, -10.8)
const BRABANTPOORT_XZ := Vector2(108.0, 4.0)
const BARGE_PORTAL_XZ := Vector2(-15.5, 46.0)

var asset_loader = null
var world_builder = null
var rage_bridge = null
var interior_mgr = null
var sandbox_physics = null
var crime_mgr = null
var living_world = null
var nav_region: NavigationRegion3D = null
var nav_mesh_builder = null
var systemic_pack = null
var diegetic_prompts = null

var brabant_portal: Node3D = null
var barge_portal: Node3D = null

var npcs: Array = []
var watchmen: Array = []
var bailiff_npc = null

var _controls_enabled: bool = true
var _last_status: String = ""
var _toll_chain_broken: bool = false
var _culvert_entered: bool = false
var _silk_vault_looted: bool = false
var _caper_completed: bool = false


func _init() -> void:
	region_id = "ghent_city"
	var atlas_name := WorldAtlas3DScript.get_region_name(region_id)
	region_display_name = atlas_name if not atlas_name.is_empty() else "Ghent Korenlei & Gravensteen"
	var meta: Dictionary = WorldAtlas3DScript.get_region(region_id)
	world_origin = meta.get("world_origin", Vector3(920.0, 0.0, 610.0))
	name = "GhentKorenleiRegion3D"


func enter_region(main_director, opts: Dictionary = {}) -> void:
	super.enter_region(main_director, opts)
	asset_loader = AssetLoaderScript.new()

	# 1. Build 280m x 280m Ghent Korenlei & Gravensteen world
	world_builder = BuilderScript.new()
	world_builder.build(self, asset_loader)

	rage_bridge = RageBridgeScript.new()
	var water_cb := Callable(self, "_is_water_at")

	# 2. Player
	var spawn_id := str(opts.get("spawn_id", "default"))
	var spawn_xf := get_spawn_transform(spawn_id)
	player = PlayerScript.new()
	player.rage_bridge = rage_bridge
	player.region_half_extent = FLIGHT_EXTENT
	player.water_check_cb = water_cb
	player.surface_check_cb = Callable(world_builder, "sample_surface_type")
	player.setup(asset_loader, spawn_xf.origin)
	add_child(player)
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
		_grounded_v3(0.0, 0.0, 4.4),
		_grounded_v3(-56.0, -54.0, 12.0),
		_grounded_v3(48.5, -8.0, 4.2),
		_grounded_v3(-16.0, 39.0, 5.2),
		_grounded_v3(46.0, -48.0, 9.5),
	]
	dragon.perch_points = perches

	# 4. Drone Camera
	drone_cam = DroneCamScript.new()
	add_child(drone_cam)
	drone_cam.teleport_player_requested.connect(_on_drone_teleport_player)

	# 5. Walk-In Interiors from res://data/ghent_korenlei_layout.json
	interior_mgr = InteriorMgrScript.new()
	add_child(interior_mgr)
	interior_mgr.build_interiors(world_builder, LAYOUT_JSON_PATH)
	player.interior_mgr_ref = interior_mgr

	# 6. TOTK Sandbox Physics + 5 Ghent Shiny Trinkets
	sandbox_physics = SandboxPhysicsScript.new()
	add_child(sandbox_physics)
	sandbox_physics.setup(self, player, world_builder, interior_mgr, false)
	sandbox_physics.set_water_config(WATERLINE_Y, water_cb)
	sandbox_physics.spawn_trinkets([
		{"id": "ghent_leie_brooch", "label": "Ghent Guild Brooch", "value": 55, "pos": _grounded_v3(0.0, 0.0, 0.45), "col": Color(0.96, 0.80, 0.28)},
		{"id": "ghent_korenlei_seal", "label": "Grain Merchant's Seal", "value": 50, "pos": _grounded_v3(-19.0, -20.0, 0.35), "col": Color(0.90, 0.72, 0.26)},
		{"id": "ghent_vrijdag_chalice", "label": "Bazaar Silver Chalice", "value": 65, "pos": _grounded_v3(48.5, -5.0, 0.35), "col": Color(0.86, 0.88, 0.94)},
		{"id": "ghent_patershol_amber", "label": "Dyer's Amber Pendant", "value": 45, "pos": _grounded_v3(-36.5, 22.0, 0.35), "col": Color(0.96, 0.56, 0.16)},
		{"id": "ghent_keep_signet", "label": "Count's Iron Signet", "value": 75, "pos": _grounded_v3(-52.5, -59.5, 0.35), "col": Color(0.98, 0.84, 0.32)},
	])
	player.sandbox_physics_ref = sandbox_physics
	dragon.set_region_config(FLIGHT_EXTENT, water_cb, sandbox_physics)
	sandbox_physics.loot_collected.connect(func(_id, val): _emit_status("+%d Hoard Shiny!" % val))

	# 7. WorldClock3D
	world_clock = WorldClock3DScript.new()
	add_child(world_clock)
	world_clock.setup(world_builder, player)

	# 8. OrganicCrime3D (3 Wanted Posters, 1 Alarm Bell, Dye Tub, Evidence Chest, Bailiff)
	crime_mgr = OrganicCrimeScript.new()
	add_child(crime_mgr)
	var sample_cb := Callable(self, "_sample_ground_y")
	crime_mgr.setup({
		"sample_ground_cb": sample_cb,
		"poster_spots": [
			{"pos": _grounded_v3(-18.5, 11.5, 1.55), "rot_y": deg_to_rad(90.0)},
			{"pos": _grounded_v3(55.0, -14.5, 1.55), "rot_y": deg_to_rad(-90.0)},
			{"pos": _grounded_v3(-38.0, 18.0, 1.55), "rot_y": 0.0},
		],
		"alarm_bells": [
			_grounded_v3(ALARM_BELL_XZ.x, ALARM_BELL_XZ.y, 0.0),
		],
		"ward_bells": [
			{"pos": _grounded_v3(-40.5, -45.0, 0.0), "radius": 40.0, "label": "Gravensteen Acoustic Ward-Bell"},
		],
		"dye_tub_pos": _grounded_v3(DYE_TUB_XZ.x, DYE_TUB_XZ.y, 0.0),
		"evidence_chest_pos": _grounded_v3(EVIDENCE_CHEST_XZ.x, EVIDENCE_CHEST_XZ.y, 0.78),
		"bailiff_pos": _grounded_v3(60.0, -8.0, 0.0),
	})
	crime_mgr.alarm_rung.connect(func(_pos): _emit_status("Vrijdagmarkt alarm rung! Watch converging!"))
	crime_mgr.ward_bell_disrupted_dragon.connect(_on_ward_bell_disrupted_dragon)
	crime_mgr.ward_bell_disabled.connect(func(_pos, lbl): _emit_status("%s silenced! Skies above Gravensteen are clear." % lbl))
	crime_mgr.poster_torn.connect(func(rem): _emit_status("Wanted poster torn! (%d remaining)" % rem))
	crime_mgr.evidence_recovered.connect(func(items, coins): _emit_status("Recovered loot! (%d items, +%d coins)" % [items, coins]))

	# 9. Spawn 12 Living NPCs across 5 factions
	_spawn_ghent_npcs()

	# Wire world props & NPCs into player & dragon
	if world_builder != null and "physics_props" in world_builder:
		player.world_props_ref = world_builder.physics_props
		dragon.props_ref = world_builder.physics_props
	player.npcs_ref = npcs
	dragon.npcs_ref = npcs

	# 10. LivingWorld3D
	living_world = LivingWorldScript.new()
	add_child(living_world)
	living_world.setup({
		"npcs_ref": npcs,
		"player_ref": player,
		"crime_ref": crime_mgr,
		"sample_ground_cb": sample_cb,
		"asset_loader": asset_loader,
		"encounter_anchors": [
			{"pos": _grounded_v3(-16.0, 12.0, 0.0), "tag": "quay"},
			{"pos": _grounded_v3(16.0, -10.0, 0.0), "tag": "quay"},
			{"pos": _grounded_v3(48.0, -10.0, 0.0), "tag": "market"},
			{"pos": _grounded_v3(-42.0, 22.0, 0.0), "tag": "tavern"},
			{"pos": _grounded_v3(-28.0, -54.0, 0.0), "tag": "castle"},
		],
	})
	living_world.encounter_started.connect(func(_eid, title, _pos): _emit_status("Nearby: %s" % title))
	living_world.encounter_resolved.connect(func(_eid, outcome): _emit_status(outcome))

	# 11. Two Seamless BorderPortal3D Links
	_build_border_portals()

	# 12. Optional NavMeshBuilder3D (static bake helper, gracefully guarded)
	if ResourceLoader.exists(NAVMESH_BUILDER_PATH):
		var NavScript = load(NAVMESH_BUILDER_PATH)
		if NavScript != null and NavScript.has_method("build_for_region"):
			nav_region = NavScript.build_for_region(self, self, {
				"waterline_y": WATERLINE_Y,
				"half_extent": FLIGHT_EXTENT,
				"push_doors": interior_mgr.push_doors if interior_mgr != null else [],
				"cell_size": 0.50,
			})
			nav_mesh_builder = nav_region

	# 13. Optional DiegeticPrompt3D (gracefully guarded if not present)
	_setup_diegetic_prompts()

	# 14. Unified GTA6 / RDR2 / TOTK Systemic Freedom Pack (Ghent Urban Canal Sandbox)
	systemic_pack = SystemicPackScript.new()
	add_child(systemic_pack)
	systemic_pack.attach_to_region(self, {
		"region_id": region_id,
		"sample_ground_cb": sample_cb,
		"waterline_y": WATERLINE_Y,
		"water_check_cb": water_cb,
		"handyman_home": _grounded_v3(44.0, -8.0, 0.0),
		"boats": [
			{"id": "korenlei_rowboat", "pos": Vector3(-5.0, WATERLINE_Y, 10.0), "yaw": 0.0, "is_barge": false},
			{"id": "graslei_barge", "pos": Vector3(5.5, WATERLINE_Y, -14.0), "yaw": PI, "is_barge": true},
		],
		"stealable_horses": [
			{"id": "vrijdag_cart_horse", "pos": _grounded_v3(46.0, -14.0, 0.0), "yaw": -1.2, "with_cart": true},
		],
		"wall_torches": [
			{"id": "korenlei_torch", "pos": _grounded_v3(-16.0, 8.0, 1.65)},
			{"id": "loom_tavern_torch", "pos": _grounded_v3(-38.0, 20.0, 1.65)},
		],
		"hiding_spots": [
			{"id": "korenlei_barrel", "kind": "barrel", "pos": _grounded_v3(-17.5, 14.0, 0.0)},
			{"id": "vrijdag_hay", "kind": "haystack", "pos": _grounded_v3(51.0, -4.0, 0.0)},
		],
		"chemistry_props": [
			{"id": "quay_oil", "mat": "oil", "pos": _grounded_v3(-15.5, 10.5, 0.0)},
			{"id": "quay_water", "mat": "water", "pos": _grounded_v3(-14.0, 10.5, 0.0)},
			{"id": "bazaar_flour", "mat": "flour", "pos": _grounded_v3(47.0, -9.0, 0.0)},
		],
		"story_protected_names": ["Guildmaster", "Bailiff"],
	})

	# Canonical GameState updates
	GameState.current_region_id = region_id
	if GameState.world_clock != null:
		GameState.world_clock.enabled = true

	if DisplayServer.get_name() != "headless" and director != null and director.ui != null:
		var title_up: bool = (director.ui.has_method("is_title_visible") and director.ui.is_title_visible() == true)
		if not title_up and director.ui.has_method("play_border_transition"):
			director.ui.play_border_transition("GHENT • KORENLEI", "River Leie • Gravensteen & Vrijdagmarkt")


func _exit_tree() -> void:
	if world_builder != null:
		if "settlement_layout" in world_builder:
			world_builder.settlement_layout = null
		if "foliage_system" in world_builder:
			world_builder.foliage_system = null
	world_builder = null
	rage_bridge = null


func _sample_ground_y(x: float, z: float) -> float:
	if world_builder != null and world_builder.has_method("sample_ground_y"):
		return float(world_builder.sample_ground_y(x, z))
	return TerrainMath.sample_ground_y(x, z)


func _grounded_v3(x: float, z: float, y_off: float = 0.0) -> Vector3:
	return Vector3(x, _sample_ground_y(x, z) + y_off, z)


func _is_water_at(pos: Vector3) -> bool:
	return TerrainMath.is_water_at(pos.x, pos.z) and pos.y < WATERLINE_Y + 0.14


# ==============================================================================
# BORDER PORTALS (Brabantpoort East Gate & Korenlei River Barge Landing)
# ==============================================================================

func _build_border_portals() -> void:
	# 1. Brabantpoort East Gatehouse — Road Milestone Archway
	brabant_portal = BorderPortalScript.new()
	brabant_portal.position = _grounded_v3(BRABANTPOORT_XZ.x, BRABANTPOORT_XZ.y, 0.0)
	brabant_portal.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(brabant_portal)
	brabant_portal.setup({
		"portal_id": "brabantpoort_east",
		"portal_kind": "road",
		"target_region": "brabant_fens",
		"target_spawn": "west_gate",
		"banner_title": "BRABANT MILL-WEIR",
		"banner_sub": "Reed-Fens • Water-Mill & Inquisitor Bastion",
		"sign_text": "BRABANTPOORT\nBRABANT FENS →",
		"arm_delay": 2.6,
	})
	brabant_portal.portal_triggered.connect(_on_portal_triggered)

	# 2. Korenlei River Barge Landing — Bell-Post (manual [E] trigger)
	barge_portal = BorderPortalScript.new()
	barge_portal.position = _grounded_v3(BARGE_PORTAL_XZ.x, BARGE_PORTAL_XZ.y, 0.0)
	barge_portal.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	add_child(barge_portal)
	barge_portal.setup({
		"portal_id": "korenlei_barge",
		"portal_kind": "barge",
		"target_region": "brabant_fens",
		"target_spawn": "smuggler",
		"banner_title": "BRABANT MILL-WEIR",
		"banner_sub": "Smuggler's Reed Quay • River Leie Barge",
		"sign_text": "KORENLEI QUAY\nBARGE TO BRABANT",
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


func _setup_diegetic_prompts() -> void:
	if not ResourceLoader.exists(DIEGETIC_PROMPT_PATH):
		return
	var PromptScript = load(DIEGETIC_PROMPT_PATH)
	if PromptScript == null:
		return
	diegetic_prompts = PromptScript.new()
	add_child(diegetic_prompts)
	if not diegetic_prompts.has_method("register_prompt"):
		return
	diegetic_prompts.register_prompt("toll_winch", _grounded_v3(TOLL_WINCH_XZ.x, TOLL_WINCH_XZ.y, 0.0), "winch", func() -> bool: return not _toll_chain_broken, 10.5, 4.0, 2.2)
	diegetic_prompts.register_prompt("moat_culvert", _grounded_v3(CULVERT_XZ.x, CULVERT_XZ.y, 0.0), "culvert", func() -> bool: return not _culvert_entered, 10.0, 3.8, 1.9)
	diegetic_prompts.register_prompt("silk_coffer", _grounded_v3(SILK_COFFER_XZ.x, SILK_COFFER_XZ.y, 0.0), "chest", func() -> bool: return not _silk_vault_looted, 10.0, 3.8, 1.8)
	diegetic_prompts.register_prompt("dye_tub", _grounded_v3(DYE_TUB_XZ.x, DYE_TUB_XZ.y, 0.0), "dye", Callable(), 8.5, 3.2, 1.5)
	diegetic_prompts.register_prompt("evidence_chest", _grounded_v3(EVIDENCE_CHEST_XZ.x, EVIDENCE_CHEST_XZ.y, 0.58), "chest", Callable(), 8.0, 3.0, 1.4)
	diegetic_prompts.register_prompt("alarm_bell", _grounded_v3(ALARM_BELL_XZ.x, ALARM_BELL_XZ.y, 0.0), "bell", Callable(), 10.0, 3.8, 2.5)
	diegetic_prompts.register_prompt("wanted_poster_0", _grounded_v3(-18.5, 11.5, 0.0), "poster", Callable(), 8.0, 3.0, 1.9)
	diegetic_prompts.register_prompt("wanted_poster_1", _grounded_v3(55.0, -14.5, 0.0), "poster", Callable(), 8.0, 3.0, 1.9)
	diegetic_prompts.register_prompt("wanted_poster_2", _grounded_v3(-38.0, 18.0, 0.0), "poster", Callable(), 8.0, 3.0, 1.9)
	diegetic_prompts.register_prompt("brabantpoort", _grounded_v3(BRABANTPOORT_XZ.x, BRABANTPOORT_XZ.y, 0.0), "border", Callable(), 14.0, 5.0, 3.2)
	diegetic_prompts.register_prompt("barge_bell", _grounded_v3(BARGE_PORTAL_XZ.x, BARGE_PORTAL_XZ.y, 0.0), "barge", Callable(), 11.0, 4.2, 2.6)


# ==============================================================================
# 12 LIVING NPCS ACROSS 5 FACTIONS
# ==============================================================================

func _spawn_ghent_npcs() -> void:
	npcs.clear()
	watchmen.clear()
	bailiff_npc = null

	var bell_pos := _grounded_v3(ALARM_BELL_XZ.x, ALARM_BELL_XZ.y, 0.0)
	var river_ref := Vector3(0.0, WATERLINE_Y, 0.0)

	var defs: Array[Dictionary] = [
		# Townfolk (3)
		{"name": "Innkeeper Greet", "faction": "townfolk", "watch": false, "glb": "char_clara_3d", "tint": Color(0.68, 0.36, 0.32), "pts": [Vector2(-44.0, 22.0), Vector2(-39.5, 22.0), Vector2(-46.0, 25.0)]},
		{"name": "Baker Hendrik", "faction": "townfolk", "watch": false, "glb": "char_baker_3d", "tint": Color(0.84, 0.70, 0.50), "pts": [Vector2(20.0, 38.0), Vector2(18.0, 28.0), Vector2(21.0, 18.0)]},
		{"name": "Weaver Katlijn", "faction": "townfolk", "watch": false, "glb": "char_villager_3d", "tint": Color(0.44, 0.56, 0.42), "pts": [Vector2(-34.0, 16.0), Vector2(-28.0, 12.0), Vector2(-36.0, 24.0)]},
		# Guild Merchants (3)
		{"name": "Grain-Factor Lieven", "faction": "merchant", "watch": false, "glb": "char_vos_3d", "tint": Color(0.56, 0.40, 0.26), "pts": [Vector2(-16.0, -10.0), Vector2(-16.5, 10.0), Vector2(-18.0, 20.0)]},
		{"name": "Silk-Master Arnout", "faction": "merchant", "watch": false, "glb": "char_hendrick_3d", "tint": Color(0.46, 0.32, 0.52), "pts": [Vector2(44.5, -12.0), Vector2(52.0, -12.0), Vector2(50.0, -3.5)]},
		{"name": "Craneman Jozef", "faction": "merchant", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.56, 0.44, 0.30), "pts": [Vector2(-17.5, 36.0), Vector2(-16.5, 42.0), Vector2(-19.5, 38.0)]},
		# City Watch (3 — including Bailiff)
		{"name": "Bailiff De Vries", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.26, 0.34, 0.58), "is_bailiff": true, "pts": [Vector2(58.5, -8.0), Vector2(56.0, -11.5)]},
		{"name": "Watchman Maerten", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.26, 0.36, 0.54), "pts": [Vector2(-14.0, 0.0), Vector2(0.0, 0.0), Vector2(14.0, 0.0), Vector2(0.0, 0.0)]},
		{"name": "Watchman Stijn", "faction": "watch", "watch": true, "glb": "char_watchman_3d", "tint": Color(0.26, 0.36, 0.54), "pts": [Vector2(86.0, 2.0), Vector2(98.0, 4.0), Vector2(88.0, 7.0)]},
		# River Smugglers (2)
		{"name": "Boatman Klaas", "faction": "smuggler", "watch": false, "glb": "char_dockhand_3d", "tint": Color(0.28, 0.36, 0.34), "pts": [Vector2(-16.8, 46.0), Vector2(-17.5, 50.0), Vector2(-16.0, 42.0)]},
		{"name": "Oarsman Fons", "faction": "smuggler", "watch": false, "glb": "char_villager_3d", "tint": Color(0.30, 0.40, 0.34), "pts": [Vector2(-15.5, -28.0), Vector2(-16.5, -36.0), Vector2(-15.5, -20.0)]},
		# Inquisitors (1 garrisoned at Gravensteen Keep!)
		{"name": "Inquisitor Castellan Balthasar", "faction": "inquisitor", "watch": true, "glb": "char_inquisitor_3d", "tint": Color(0.56, 0.14, 0.14), "pts": [Vector2(-48.0, -54.0), Vector2(-52.0, -48.0), Vector2(-54.0, -60.0)]},
	]

	for d in defs:
		var npc = NpcAIScript.new()
		var route: Array[Vector3] = []
		for pt in d["pts"]:
			var p2: Vector2 = pt
			route.append(_grounded_v3(p2.x, p2.y, 0.08))
		var is_w: bool = (d["watch"] == true)
		npc.faction = str(d["faction"])
		npc.setup(asset_loader, str(d["name"]), is_w, route, d["tint"], player, str(d["glb"]))
		npc.shelter_target = TAVERN_SHELTER
		npc.crime_system_ref = crime_mgr
		npc.water_ref_pos = river_ref
		npc.alarm_bell_pos = bell_pos
		if npc.faction == "inquisitor":
			npc.is_hostile_zone = true
		if "push_doors_ref" in npc and interior_mgr != null:
			npc.push_doors_ref = interior_mgr.push_doors
		add_child(npc)
		npcs.append(npc)
		if is_w:
			watchmen.append(npc)
		if (d.get("is_bailiff", false) == true):
			bailiff_npc = npc

	for npc in npcs:
		npc.watchmen_ref = watchmen
		npc.all_npcs_ref = npcs


# ==============================================================================
# PER-FRAME STEPPING & SIGNATURE TOLL-CHAIN / SILK VAULT CAPER
# ==============================================================================

func step_region(delta: float) -> void:
	if world_builder != null and player != null and is_instance_valid(player) and dragon != null and is_instance_valid(dragon):
		world_builder.step_environment(delta, player.global_position, dragon.global_position, dragon.scale.x)
	if world_clock != null:
		world_clock.step_clock(delta)
	if sandbox_physics != null:
		sandbox_physics.step_physics(delta)
	if interior_mgr != null:
		interior_mgr.step_interiors(delta, player)
	if crime_mgr != null:
		crime_mgr.step_crime(delta, npcs, dragon)
	if living_world != null:
		living_world.step_living_world(delta)
	if diegetic_prompts != null and diegetic_prompts.has_method("step_prompts") and player != null and is_instance_valid(player):
		diegetic_prompts.step_prompts(delta, player.global_position, false)

	# Automatic Stage-1 Dragon Moat Culvert entry detection
	if not _culvert_entered and dragon != null and is_instance_valid(dragon):
		if dragon.stage <= 1:
			var dpos: Vector3 = dragon.global_position
			if Vector2(dpos.x - CULVERT_XZ.x, dpos.z - CULVERT_XZ.y).length() < 3.2:
				_trigger_culvert_bypass()


func _break_toll_chain(method_label: String) -> void:
	if _toll_chain_broken:
		return
	_toll_chain_broken = true
	if world_builder != null:
		world_builder.set_toll_chain_broken(true)
	if SoundManager != null and SoundManager.has_method("play_gold_sense"):
		SoundManager.play_gold_sense()
	_emit_status("Toll-Chain broken via %s! The Brotherhood smuggler barge breaks free!" % method_label)
	_complete_ghent_caper_if_ready()


func _trigger_culvert_bypass() -> void:
	if _culvert_entered:
		return
	_culvert_entered = true
	if world_builder != null:
		world_builder.set_culvert_grate_open(true)
	_emit_status("%s slips beneath the Gravensteen moat grate into the bailey!" % GameState.gold_dragon_name)
	_complete_ghent_caper_if_ready()


func _loot_silk_coffer() -> void:
	if _silk_vault_looted:
		_emit_status("The Toll-Master's coffer is already plundered.")
		return
	_silk_vault_looted = true
	if world_builder != null:
		world_builder.set_silk_coffer_opened(true)
	GameState.player_coins += 85
	GameState.emit_signal("state_updated")
	_emit_status("Plundered the Toll-Master's Gilded Silk Coffer! (+85 coins)")
	_complete_ghent_caper_if_ready()


func _complete_ghent_caper_if_ready() -> void:
	if _caper_completed:
		return
	if _toll_chain_broken or _silk_vault_looted or _culvert_entered:
		_caper_completed = true
		GameState.dragon_hoard_value += 180
		GameState.dragon_bond = mini(100, GameState.dragon_bond + 15)
		GameState.emit_signal("state_updated")
		if SoundManager != null and SoundManager.has_method("play_gold_sense"):
			SoundManager.play_gold_sense()
		_emit_status("Ghent Caper Complete: Leie Toll-Chain & Silk Vault! (+180 Hoard)")


# ==============================================================================
# INTERACT DISPATCH ([E])
# ==============================================================================

func try_interact() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var ppos: Vector3 = player.global_position

	# 1. Wanted posters & Acoustic Ward-Bell / Alarm Bell rope cutting
	if crime_mgr != null and crime_mgr.try_tear_nearest_poster(ppos):
		return true
	if crime_mgr != null and crime_mgr.cut_alarm_bell_rope_near(ppos, 3.2):
		return true

	# 2. Patershol Cloak Dye Tub
	if crime_mgr != null and Vector2(ppos.x - DYE_TUB_XZ.x, ppos.z - DYE_TUB_XZ.y).length() < 3.0:
		crime_mgr.use_cloak_dye_tub()
		_emit_status("Cloak dyed in Patershol madder — Watch heat cleared!")
		return true

	# 3. Bailiff's Guildhall Evidence Chest
	if crime_mgr != null and Vector2(ppos.x - EVIDENCE_CHEST_XZ.x, ppos.z - EVIDENCE_CHEST_XZ.y).length() < 3.0:
		var rec: Dictionary = crime_mgr.recover_evidence_chest()
		if int(rec.get("items", 0)) > 0 or int(rec.get("coins", 0)) > 0:
			return true
		_emit_status("Evidence Chest is empty.")
		return true

	# 4. Bailiff Bribe
	if crime_mgr != null and bailiff_npc != null and is_instance_valid(bailiff_npc) and GameState.city_heat > 0.0:
		if ppos.distance_to((bailiff_npc as Node3D).global_position) < 3.2:
			var res: Dictionary = crime_mgr.bribe_bailiff()
			_emit_status(str(res.get("msg", "")))
			return true

	# 5. Canal Toll-Chain Winch
	if Vector2(ppos.x - TOLL_WINCH_XZ.x, ppos.z - TOLL_WINCH_XZ.y).length() < 3.6:
		if not _toll_chain_broken:
			_break_toll_chain("winch lever")
		else:
			_emit_status("The toll-chain already lies beneath the River Leie.")
		return true

	# 6. Gravensteen Moat Drainage Culvert
	if Vector2(ppos.x - CULVERT_XZ.x, ppos.z - CULVERT_XZ.y).length() < 3.4:
		if dragon != null and is_instance_valid(dragon) and dragon.stage <= 1:
			_trigger_culvert_bypass()
		else:
			_emit_status("The iron grate is too narrow for a man — only a small hatchling could slip through.")
		return true

	# 7. Toll-Master's Gilded Silk Coffer inside Gravensteen bailey
	if Vector2(ppos.x - SILK_COFFER_XZ.x, ppos.z - SILK_COFFER_XZ.y).length() < 3.4:
		_loot_silk_coffer()
		return true

	# 8. Korenlei River Barge Bell-Post (manual [E] travel)
	if barge_portal != null and is_instance_valid(barge_portal) and barge_portal.is_player_near(ppos, 4.2):
		if Input.is_key_pressed(KEY_SHIFT):
			_on_portal_triggered("port_of_bruges", "default", "PORT OF BRUGES", "Flemish Harbor • Merchants & Ropewalk")
			return true
		_open_korenlei_barge_dialogue()
		return true

	# 9. Active LivingWorld Encounter & StoryDirector3D (Noticeboard, Gravensteen Finale, Willemijn, Secrets)
	if living_world != null:
		var enc_res: Dictionary = living_world.interact_active_encounter(ppos)
		if (enc_res.get("ok", false) == true):
			return true
	if systemic_pack != null and systemic_pack.has_method("try_interact") and bool(systemic_pack.try_interact(ppos)):
		return true

	return false


func _open_korenlei_barge_dialogue() -> void:
	if director == null or director.ui == null or not director.ui.has_method("show_dialogue"):
		if barge_portal != null and is_instance_valid(barge_portal):
			barge_portal.trigger_now()
		return
	var lines: Array = [
		{
			"speaker": "Boatman Klaas",
			"text": "The Leie current runs swift past the guildhouses, %s. Which landing are you bound for?" % GameState.player_name,
			"choices": [
				{
					"label": "Pole upstream to Brabant Mill-Weir",
					"callback": func(): _on_portal_triggered("brabant_fens", "smuggler", "BRABANT MILL-WEIR", "Smuggler's Reed Quay • Water-Mill"),
				},
				{
					"label": "Sail west down the canal to Port of Bruges",
					"callback": func(): _on_portal_triggered("port_of_bruges", "default", "PORT OF BRUGES", "Flemish Harbor • Merchants & Ropewalk"),
				},
				{
					"label": "Stay in Ghent",
					"callback": Callable(),
				},
			],
		}
	]
	director.ui.show_dialogue(lines)


# ==============================================================================
# SIGNAL HANDLERS
# ==============================================================================

func _on_disturbance_created(world_pos: Vector3, kind: String, severity: float) -> void:
	var ppos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else world_pos
	if (kind == "rope" or kind == "rope_yank" or kind == "flame") and Vector2(world_pos.x - TOLL_WINCH_XZ.x, world_pos.z - TOLL_WINCH_XZ.y).length() < 6.5:
		_break_toll_chain(kind)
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


func _on_prop_grab_changed(prop_name: String) -> void:
	_emit_status("" if prop_name.is_empty() else "Holding: %s" % prop_name)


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
				var line := "Fine trade along the Korenlei today, %s." % GameState.player_name
				if npc.faction == "smuggler":
					line = "Keep clear of the toll-winch unless you mean to spring it."
				elif npc.faction == "inquisitor":
					line = "Turn back from Gravensteen gate, citizen."
				elif npc.faction == "watch":
					line = "Keep order on Sint-Michielsbrug."
				npc.say(line, 3.2)
			_emit_status("Greeted %s." % npc.npc_name)
		"antagonize":
			GameState.add_npc_grudge(npc.npc_name, 24.0)
			if npc.has_method("say"):
				npc.say("Guard! Mind this knave!", 2.8)
			_emit_status("Antagonized %s!" % npc.npc_name)
		"defuse":
			if npc.has_method("on_defuse_attempt"):
				var ok: bool = (npc.on_defuse_attempt() == true)
				_emit_status(("Defused %s." if ok else "%s refuses to calm down!") % npc.npc_name)


func _on_stealth_tool_requested(tool_kind: String) -> void:
	if crime_mgr == null or player == null or not is_instance_valid(player):
		return
	var ppos: Vector3 = player.global_position
	if tool_kind == "smoke" and crime_mgr.has_method("drop_smoke_bomb"):
		crime_mgr.drop_smoke_bomb(ppos)
		_emit_status("Smoke bomb deployed!")
	elif tool_kind == "chime" and crime_mgr.has_method("toss_distraction_chime"):
		crime_mgr.toss_distraction_chime(ppos + Vector3(0.0, 1.0, 0.0), -player.transform.basis.z)
		_emit_status("Distraction chime tossed!")


func _on_player_defeated() -> void:
	if systemic_pack != null and systemic_pack.has_method("handle_watch_capture"):
		systemic_pack.handle_watch_capture()
		return
	_emit_status("Apprehended by the Ghent Watch! Recovering at The Crooked Loom...")
	teleport_player("tavern")
	if player != null and is_instance_valid(player) and player.has_method("restore_health"):
		player.restore_health()


func _on_dragon_stage_changed(new_stage: int) -> void:
	_emit_status("%s grew to Stage %d!" % [GameState.gold_dragon_name, new_stage])


func _on_dragon_flame_fired(world_pos: Vector3, dir: Vector3) -> void:
	var target_pos := world_pos + dir * 4.5
	if Vector2(world_pos.x - TOLL_WINCH_XZ.x, world_pos.z - TOLL_WINCH_XZ.y).length() < 10.0 or Vector2(target_pos.x - TOLL_WINCH_XZ.x, target_pos.z - TOLL_WINCH_XZ.y).length() < 10.0:
		_break_toll_chain("dragon flame")
	if crime_mgr != null and crime_mgr.has_method("disable_ward_bell_near"):
		crime_mgr.disable_ward_bell_near(target_pos, 8.0)
	_on_disturbance_created(world_pos, "flame", 0.90)


func _on_ward_bell_disrupted_dragon(_bell_pos: Vector3, _label: String) -> void:
	_emit_status("Gravensteen Acoustic Ward-Bell rattles %s out of the sky!" % GameState.gold_dragon_name)
	if director != null and director.ui != null and director.ui.has_method("show_dialogue"):
		director.ui.show_dialogue([{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Copper resonance! That ward-bell on Gravensteen's wall is rattling my skull, %s. Cut its rope or blast it before I drop!" % GameState.player_name,
		}])


# ==============================================================================
# SPAWNS, CAMERA, DRONE, HOT-RELOAD & HUD SUMMARY
# ==============================================================================

func get_spawn_transform(spawn_id: String = "default") -> Transform3D:
	var xz := KORENLEI_SPAWN_XZ
	var yaw := deg_to_rad(-68.0)
	match spawn_id:
		"korenlei", "default":
			xz = KORENLEI_SPAWN_XZ
			yaw = deg_to_rad(-68.0)
		"brabant_gate":
			xz = BRABANT_GATE_SPAWN_XZ
			yaw = deg_to_rad(90.0)
		"barge_landing":
			xz = BARGE_LANDING_SPAWN_XZ
			yaw = deg_to_rad(-90.0)
		"gravensteen":
			xz = GRAVENSTEEN_SPAWN_XZ
			yaw = deg_to_rad(90.0)
		"vrijdagmarkt":
			xz = VRIJDAGMARKT_SPAWN_XZ
			yaw = deg_to_rad(-45.0)
		"tavern":
			xz = TAVERN_SPAWN_XZ
			yaw = PI
		_:
			xz = KORENLEI_SPAWN_XZ
			yaw = deg_to_rad(-68.0)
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
		var start_pos: Vector3 = player.global_position + Vector3(0.0, 6.0, 8.0) if (player != null and is_instance_valid(player)) else Vector3(-16.0, 10.0, 18.0)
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
	if world_builder != null and world_builder.has_method("hot_reload_layout"):
		var count: int = world_builder.hot_reload_layout(asset_loader)
		_emit_status("Reloaded ghent_korenlei_layout.json (%d entries)" % count)
		return count
	return 0


func get_camera_orbit_target() -> Vector3:
	return _grounded_v3(0.0, -4.0, 4.5)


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
	if status_txt.is_empty():
		status_txt = "Leie Toll-Chain & Silk Vault Caper Complete!" if _caper_completed else "Break the Leie Toll-Chain or raid Gravensteen's Silk Vault"
	return {
		"region_name": region_display_name,
		"clock_text": clk_txt,
		"weather": weather,
		"dragon_name": GameState.gold_dragon_name,
		"dragon_stage": d_stage,
		"status": status_txt,
	}
