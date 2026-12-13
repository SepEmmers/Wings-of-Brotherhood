extends "res://scripts/regions/RegionBase.gd"

## Book II Act I Leg 1 — Brabant Reed-Fens (2160x1440):
## Kestrel touchdown west of walled Louvain, sheltered mill campfire Egg Hatching
## & naming ceremony, Hatchling Stage 1 Vent Crawl + Ember Puff + Gold-Sense,
## and east dike portal to Louvain's West Gate.

const BrabantFensDrawScript := preload("res://scripts/regions/BrabantFensDraw.gd")
const BrabantHatchingCutsceneScript := preload("res://scripts/regions/BrabantHatchingCutscene.gd")
const BrabantFensHD2DStageScript := preload("res://scripts/hd2d/BrabantFensHD2DStage.gd")
const BurnoutDialogueDataScript := preload("res://scripts/data/BurnoutDialogueData.gd")
const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")
const FarmHomesteadManagerScript := preload("res://scripts/systems/FarmHomesteadManager.gd")
const FarmLivestockHoardHelperScript := preload("res://scripts/systems/FarmLivestockHoardHelper.gd")
const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")
const HD2DLibScript := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const BrabantDioramaScript := preload("res://scripts/hd2d/BrabantFensHD2DBuilder.gd")

const WORLD_SIZE := Vector2(2160, 1440)
const KESTREL_LANDING_POS := Vector2(228, 708)
const MILL_COTTAGE_RECT := Rect2(812, 430, 152, 128)
const CAMPFIRE_POS := Vector2(960, 680)
const VENT_POS := Vector2(1378, 554)
const GATE_RECT := Rect2(1352, 646, 52, 128)
const LEVER_POS := Vector2(1414, 622)
const VENT_CRAWL_DUR := 3.10
const BRIAR_POS := Vector2(1078, 860)
const CACHE_POS := Vector2(1078, 924)
const GOLD_RELIC_POS := Vector2(590, 392)
const EAST_SIGN_POS := Vector2(2016, 616)
const CAPER_BARGE_POS := Vector2(1804.0, 488.0)
const CAPER_WEIR_WINCH_POS := Vector2(1704.0, 554.0)
const CAPER_CULVERT_POS := Vector2(1916.0, 574.0)
const CAPER_BOILER_POS := Vector2(1934.0, 488.0)
const CAPER_MILL_YARD_POS := Vector2(960.0, 620.0)

const SLUICE_WALL_SEGMENTS: Array[Rect2] = [
	Rect2(1352, 240, 52, 406),
	Rect2(1352, 774, 52, 316),
]

const REED_CLUMPS: Array[Vector2] = [
	Vector2(180, 340), Vector2(310, 292), Vector2(460, 980), Vector2(680, 990),
	Vector2(1180, 320), Vector2(1290, 995), Vector2(1540, 310), Vector2(1660, 960),
	Vector2(1920, 340), Vector2(2040, 940),
]

const FEN_TREES: Array[Vector2] = [
	Vector2(290, 360), Vector2(450, 310), Vector2(710, 300), Vector2(1120, 310),
	Vector2(1490, 340), Vector2(1670, 410), Vector2(1960, 370),
	Vector2(280, 985), Vector2(510, 975), Vector2(880, 1005), Vector2(1470, 975),
	Vector2(1680, 985), Vector2(1960, 965),
]

var solid_colliders: Array[Rect2] = []
var gate_body: StaticBody2D
var briar_body: StaticBody2D
var region_lights: Array[PointLight2D] = []
var brazier_lights: Array[PointLight2D] = []
var egg_light: PointLight2D

var brazier_states: Array[Dictionary] = [
	{"pos": Vector2(680, 628), "lit": false},
	{"pos": Vector2(1660, 628), "lit": false},
]

var intro_active: bool = false
var intro_stage: int = 0
var intro_t: float = 0.0
var intro_wait_dlg: bool = false
var intro_dlg_done: bool = false
var kestrel_visible: bool = false
var kestrel_pos: Vector2 = KESTREL_LANDING_POS
var kestrel_alt: float = 0.0

var hatch_anim_active: bool = false
var hatch_anim_stage: int = 0
var hatch_anim_t: float = 0.0
var hatching_cutscene: CanvasLayer = null

var vent_crawl_t: float = 0.0
var gate_open_anim: float = 0.0
var _vent_lever_tripped: bool = false
var _last_command_kind: String = ""
var _unfed_briar_warned: bool = false
var _frost_emit_t: float = 0.0
var _sling_gate_warned: bool = false
var cairn_relic_claimed: bool = false
var fx_particles: Array[Dictionary] = []
var hd2d_stage = null
var farm_mgr = FarmHomesteadManagerScript.new()
var livestock_mgr = FarmLivestockHoardHelperScript.new()
var caper_catchpoles: Array[Dictionary] = []
var _caper_barge_grounded: bool = false
var _caper_approach: String = ""
var _caper_3d_root: Node3D = null
var _caper_barge_3d: Node3D = null
var _caper_winch_wheel_3d: Node3D = null
var _caper_boiler_glow_3d: MeshInstance3D = null
var _caper_guard_3d: Array[Sprite3D] = []
var _caper_2d_layer: Node2D = null
var _caper_bolted_warn_cd: float = 0.0


func _ready() -> void:
	_setup_collisions()
	_setup_lights()
	BrabantFensDrawScript.setup_layers(self)
	hatching_cutscene = BrabantHatchingCutsceneScript.new()
	hatching_cutscene.setup(self, assets)
	add_child(hatching_cutscene)
	hd2d_stage = BrabantFensHD2DStageScript.new()
	add_child(hd2d_stage)
	if open_world_mounted and director != null and director.get("hd2d_world_host") != null:
		var wh: Node = director.get("hd2d_world_host")
		var atlas := preload("res://scripts/world/WorldAtlasData.gd")
		var meta: Dictionary = atlas.get_region_meta("brabant_fens")
		hd2d_stage.configure_as_world_chunk(
			wh, "brabant_fens", world_offset,
			float(meta.get("px_per_m", 36.0)),
			Vector2(meta.get("local_origin_2d", Vector2.ZERO)),
			atlas.get_chunk_root_3d_pos("brabant_fens"),
			1.0
		)
		hd2d_stage.setup(self, assets)
		wh.register_chunk("brabant_fens", self, hd2d_stage)
	else:
		hd2d_stage.setup(self, assets)

	interactables = [
		{"id": "bf_campfire", "name": "Sheltered Mill Campfire", "pos": CAMPFIRE_POS, "radius": 78.0, "callback": _on_interact_campfire},
		{"id": "bf_cache", "name": "Smuggler Fen Cache", "pos": CACHE_POS, "radius": 68.0, "callback": _on_interact_cache},
		{"id": "bf_cairn", "name": "Gold-Sunken Boundary Cairn", "pos": GOLD_RELIC_POS, "radius": 70.0, "callback": _on_interact_cairn},
		{"id": "bf_east_sign", "name": "Read Louvain Milepost & Decree", "pos": EAST_SIGN_POS, "radius": 74.0, "callback": _on_read_east_sign},
		{"id": "bf_kestrel_mail", "name": "Read Kestrel's Angry Mail from Anna", "pos": FarmCatalogScript.MAIL_PERCH_POS, "radius": 68.0, "callback": _on_read_kestrel_mail},
		{"id": "bf_farm_sign", "name": "Farmstead Travel Post (Roam Flanders)", "pos": FarmCatalogScript.TRAVEL_POST_POS, "radius": 68.0, "callback": _on_farm_travel_post},
		{"id": "bf_seed_shed", "name": "Farmstead Seed & Harvest Ledger", "pos": FarmCatalogScript.SEED_SHED_POS, "radius": 74.0, "callback": _on_open_seed_ledger},
		{"id": "bf_hoard_alcove", "name": "Dragon's Hoard Roost", "pos": FarmCatalogScript.HOARD_ALCOVE_POS, "radius": 72.0, "callback": _on_interact_hoard_alcove},
		{"id": "bf_caper_winch", "name": "Pull Weir Sluice Rope-Winch", "pos": CAPER_WEIR_WINCH_POS, "radius": 76.0, "callback": _on_pull_weir_winch},
		{"id": "bf_caper_culvert", "name": "Inspect Dock Culvert Grate", "pos": CAPER_CULVERT_POS, "radius": 72.0, "callback": _on_inspect_caper_culvert},
		{"id": "bf_boiler_turnin", "name": "Crack Open Copper Boiler Crate", "pos": CAPER_MILL_YARD_POS, "radius": 115.0, "callback": _on_deliver_copper_boiler},
	]
	for pi in range(FarmCatalogScript.PLOT_POSITIONS.size()):
		var plot_idx: int = pi
		interactables.append({
			"id": "farm_plot_%d" % plot_idx,
			"name": "Till Fen Soil",
			"pos": FarmCatalogScript.PLOT_POSITIONS[plot_idx],
			"radius": 56.0,
			"callback": func(): farm_mgr.interact_plot(self, plot_idx),
		})
	for pen_i in range(FarmCatalogScript.PEN_SPECS.size()):
		var p_idx: int = pen_i
		interactables.append({
			"id": "farm_pen_%d" % p_idx,
			"name": str(FarmCatalogScript.PEN_SPECS[p_idx]["name"]),
			"pos": Vector2(FarmCatalogScript.PEN_SPECS[p_idx]["gate_pos"]),
			"radius": 66.0,
			"callback": func(): livestock_mgr.interact_pen(self, p_idx),
		})
	clear_walk_portals()
	register_walk_portal(
		"brabant_to_louvain",
		Rect2(2092, 650, 68, 128),
		Vector2.RIGHT,
		_on_enter_louvain,
		"Louvain West Gate ->",
		"LOUVAIN — DIJLE CITY",
		"Birthplace & Locked Archives"
	)
	walk_portals[walk_portals.size() - 1]["is_open_world_portal"] = true
	register_walk_portal(
		"brabant_west_ghent",
		Rect2(132.0, 650.0, 56.0, 120.0),
		Vector2.LEFT,
		_on_enter_ghent,
		"<- Ghent Metropolis",
		"THE GRAND METROPOLIS OF GHENT",
		"Brabantpoort East Gate"
	)
	walk_portals[walk_portals.size() - 1]["is_open_world_portal"] = true


func _setup_collisions() -> void:
	colliders = StaticBody2D.new()
	add_child(colliders)
	solid_colliders.clear()

	# Perimeter world bounds & water pools
	var base_solids: Array[Rect2] = [
		Rect2(-24, 0, 24, WORLD_SIZE.y),
		Rect2(WORLD_SIZE.x, 0, 24, WORLD_SIZE.y),
		Rect2(MILL_COTTAGE_RECT.position.x + 12, MILL_COTTAGE_RECT.position.y + 52, MILL_COTTAGE_RECT.size.x - 24, MILL_COTTAGE_RECT.size.y - 54),
	]
	for wr: Rect2 in BrabantFensDrawScript.get_water_rects():
		base_solids.append(wr)
	for ws: Rect2 in SLUICE_WALL_SEGMENTS:
		base_solids.append(ws)
	if open_world_mounted:
		base_solids = _subtract_collider_openings(base_solids, [
			Rect2(-28.0, 650.0, 172.0, 120.0),
			Rect2(WORLD_SIZE.x - 16.0, 650.0, 48.0, 120.0),
		])
	for sr: Rect2 in base_solids:
		add_box_collider(colliders, sr)
		solid_colliders.append(sr)


func _subtract_collider_openings(rects: Array[Rect2], openings: Array[Rect2]) -> Array[Rect2]:
	var cur: Array[Rect2] = rects.duplicate()
	for op: Rect2 in openings:
		var nxt: Array[Rect2] = []
		for r: Rect2 in cur:
			if not r.intersects(op):
				nxt.append(r)
				continue
			var ix0: float = maxf(r.position.x, op.position.x)
			var ix1: float = minf(r.end.x, op.end.x)
			var iy0: float = maxf(r.position.y, op.position.y)
			var iy1: float = minf(r.end.y, op.end.y)
			if r.position.y < iy0:
				nxt.append(Rect2(r.position.x, r.position.y, r.size.x, iy0 - r.position.y))
			if iy1 < r.end.y:
				nxt.append(Rect2(r.position.x, iy1, r.size.x, r.end.y - iy1))
			if r.position.x < ix0:
				nxt.append(Rect2(r.position.x, iy0, ix0 - r.position.x, iy1 - iy0))
			if ix1 < r.end.x:
				nxt.append(Rect2(ix1, iy0, r.end.x - ix1, iy1 - iy0))
		cur = nxt
	return cur

	gate_body = StaticBody2D.new()
	add_child(gate_body)
	add_box_collider(gate_body, GATE_RECT)

	briar_body = StaticBody2D.new()
	add_child(briar_body)
	add_box_collider(briar_body, Rect2(BRIAR_POS - Vector2(30, 18), Vector2(60, 36)))


func _setup_lights() -> void:
	region_lights.clear()
	brazier_lights.clear()
	var camp_pl: PointLight2D = assets.make_point_light(CAMPFIRE_POS + Vector2(0, -10), 3.4, Color(1.0, 0.72, 0.32), 0.96)
	add_child(camp_pl)
	region_lights.append(camp_pl)

	egg_light = assets.make_point_light(KESTREL_LANDING_POS, 2.1, Color(0.98, 0.80, 0.36), 0.72)
	add_child(egg_light)
	region_lights.append(egg_light)

	for b: Dictionary in brazier_states:
		var bl: PointLight2D = assets.make_point_light(Vector2(b["pos"]) + Vector2(0, -10), 2.4, Color(1.0, 0.72, 0.34), 0.78)
		bl.visible = false
		add_child(bl)
		brazier_lights.append(bl)
		region_lights.append(bl)


func enter_region(opts: Dictionary = {}) -> void:
	fx_particles.clear()
	portal_cooldown = 0.85
	GameState.active_perspective = "boy"
	GameState.book2_started = true
	if int(GameState.current_step) < int(GameState.QuestStep.BOOK2_BRABANT_FENS):
		GameState.current_step = GameState.QuestStep.BOOK2_BRABANT_FENS
	GameState.unlock_realm_node("brabant_fens")

	if bool(opts.get("hatched_state", false)):
		GameState.brabant_hatched = true
		GameState.active_companion_stage = maxi(1, GameState.active_companion_stage)
		if GameState.dragon_bond < 10:
			GameState.dragon_bond = 10

	var spawn: Vector2 = opts.get("spawn", Vector2(276, 708))
	set_player_local_pos(spawn)
	player.facing = opts.get("facing", Vector2.RIGHT)
	player.visible = true
	player.cutscene_hidden = false
	player.can_move = true
	player.set_carry_prop("" if GameState.brabant_hatched else "egg", "" if GameState.brabant_hatched else "cradle")

	set_body_collision_enabled(gate_body, not GameState.brabant_vent_unlocked)
	set_body_collision_enabled(briar_body, not GameState.brabant_briar_burned)

	if director != null and director.camera != null:
		if not open_world_mounted:
			director.camera.limit_left = 0
			director.camera.limit_top = 0
			director.camera.limit_right = int(WORLD_SIZE.x)
			director.camera.limit_bottom = int(WORLD_SIZE.y)
		director.camera.position = player.position

	_connect_campfire_signals()
	_sync_campfire_label()

	kestrel_visible = false
	intro_active = false
	hatch_anim_active = false
	if hatching_cutscene != null:
		hatching_cutscene.active = false
		hatching_cutscene.visible = false
	vent_crawl_t = 0.0
	gate_open_anim = 1.0 if GameState.brabant_vent_unlocked else 0.0
	_vent_lever_tripped = GameState.brabant_vent_unlocked
	_last_command_kind = ""
	_unfed_briar_warned = false
	_frost_emit_t = 0.0
	_sling_gate_warned = false

	if GameState.post_leuven_flipped:
		GameState.brabant_vent_unlocked = true
		GameState.brabant_briar_burned = true
		GameState.brabant_feed_intro_done = true
		GameState.brabant_sling_practiced = true
		GameState.hatchling_fed_count = maxi(GameState.hatchling_fed_count, 2)
		set_body_collision_enabled(gate_body, false)
		set_body_collision_enabled(briar_body, false)
		gate_open_anim = 1.0
		_vent_lever_tripped = true
		for b: Dictionary in brazier_states:
			b["lit"] = true
		GameState.farm_rest_cooldown_t = 0.0
		farm_mgr.sync_on_enter(self)
		livestock_mgr.sync_on_enter(self)
		_setup_copper_boiler_caper_entities()
		if bool(opts.get("start_copper_caper", false)) and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
			if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) < 1:
				GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER, 1)
			ui.show_dialogue(WorldCaperDirectorScript.get_copper_boiler_start_dialogue())
	_sync_campfire_label()
	if bool(opts.get("cutscene_hatch", false)) and not GameState.brabant_hatched:
		GameState.carrying_egg = true
		GameState.egg_warmth = 42.0
		_start_hatching_sequence()
	elif bool(opts.get("book2_intro", false)) and not GameState.brabant_hatched:
		GameState.carrying_egg = true
		GameState.egg_warmth = 38.0
		_start_kestrel_arrival()
	else:
		_sync_hint_context()
		if bool(opts.get("farm_claimed_arrival", false)):
			ui.show_dialogue([
				{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": "Home sweet rent-free water-mill. Zero prophecies, zero stone cranes, just crops, moonshine, and dragon naps."},
				{"speaker": GameState.gold_dragon_name, "telepathic": true, "text": "Look by the mill porch—Kestrel already dropped angry mail from Anna, and the Travel Post lets us roam anywhere in Flanders!"}
			])

	ui.set_hud_visible(not (intro_active or hatch_anim_active))
	ui.set_flight_hud_mode(false)
	ui.update_world_map_state("brabant_fens", get_player_local_pos())
	ui.refresh_hud()
	SoundManager.set_ambience(get_ambience_track())
	step_water_layer()
	if hd2d_stage != null:
		hd2d_stage.on_region_enter(opts)
	queue_redraw()
	queue_foreground_redraw()


func exit_region() -> void:
	if hd2d_stage != null:
		hd2d_stage.on_region_exit()
	hatch_anim_active = false
	if hatching_cutscene != null:
		hatching_cutscene.active = false
		hatching_cutscene.visible = false
	if ui != null:
		ui.set_hud_visible(true)
	if director != null and director.camera != null:
		director.camera.zoom = Vector2(1.5, 1.5)
	if director != null and director.companion != null:
		director.companion.clear_hint_context()


func _connect_campfire_signals() -> void:
	if ui == null or ui.campfire_panel == null:
		return
	var cp = ui.campfire_panel
	if not cp.rested_at_fire.is_connected(_on_camp_rested):
		cp.rested_at_fire.connect(_on_camp_rested)
	if not cp.fed_hatchling.is_connected(_on_camp_fed):
		cp.fed_hatchling.connect(_on_camp_fed)
	if not cp.closed.is_connected(_on_camp_closed):
		cp.closed.connect(_on_camp_closed)


func _on_camp_rested() -> void:
	GameState.brabant_camp_rested = true
	if GameState.post_leuven_flipped:
		if GameState.farm_rest_cooldown_t <= 0.0:
			farm_mgr.advance_growth_on_rest(self, 25.0)
			livestock_mgr.advance_on_rest(25.0)
			GameState.farm_rest_cooldown_t = 45.0
			if ui != null and ui.campfire_panel != null and ui.campfire_panel.status_lbl != null:
				ui.campfire_panel.status_lbl.text = "Hearth embers warmed the fields (+25s crop & pen growth). Wait or travel before resting again."
		elif ui != null and ui.campfire_panel != null and ui.campfire_panel.status_lbl != null:
			ui.campfire_panel.status_lbl.text = "Strength restored! Fields still settling (%ds cooldown, or travel abroad to reset)." % int(ceil(GameState.farm_rest_cooldown_t))
	_spawn_fx(CAMPFIRE_POS, Color(1.0, 0.84, 0.42), 14)


func _on_camp_fed(_new_bond: int) -> void:
	_spawn_fx(CAMPFIRE_POS + Vector2(28, 4), Color(1.0, 0.64, 0.24), 18)
	_sync_campfire_label()
	_sync_hint_context()


func _on_camp_closed() -> void:
	if GameState.brabant_hatched and GameState.hatchling_fed_count >= 1 and not GameState.brabant_feed_intro_done:
		GameState.brabant_feed_intro_done = true
		_sync_campfire_label()
		SoundManager.play_campfire_warm()
		SoundManager.play_dragon_purr()
		_spawn_fx(CAMPFIRE_POS + Vector2(34, 4), Color(1.0, 0.60, 0.20), 22)
		ui.show_dialogue([
			{
				"speaker": GameState.gold_dragon_name,
				"portrait": GameState.get_hatchling_portrait(),
				"telepathic": true,
				"text": "Warm... snapping embers right down in my throat! Look—orange soot sparks!"
			},
			{
				"speaker": GameState.player_name,
				"portrait": "portrait_boy17_neutral.png",
				"text": "Wait—did you just throw your voice straight inside my head? Hush then, little one."
			},
			{
				"speaker": GameState.player_name,
				"portrait": "portrait_boy17_neutral.png",
				"text": "My parents walked Louvain's Hunters' Guild before Old Heverlee killed them. Guild ledgers or Church vaults beyond that wall should still name where they took Clara."
			},
			{
				"speaker": GameState.gold_dragon_name,
				"portrait": GameState.get_hatchling_portrait(),
				"telepathic": true,
				"text": "Heavy iron sluice bars seal the bridge road ahead... though that low drain grate beside them looks plenty wide for soot-black claws. And dry dead brambles south smell ready for one hot spark."
			}
		], func():
			_sync_hint_context()
			ui.refresh_hud()
		)


func _sync_campfire_label() -> void:
	var lbl := "Sheltered Mill Campfire — Warm Egg"
	if GameState.post_leuven_flipped:
		lbl = "Farmstead Mill Hearth"
	elif GameState.brabant_hatched:
		lbl = ("Feed %s at Fire" % GameState.gold_dragon_name) if GameState.hatchling_fed_count == 0 else "Old Mill Campfire"
	for item: Dictionary in interactables:
		if str(item.get("id", "")) == "bf_campfire":
			item["name"] = lbl
			break


func step_region(delta: float) -> void:
	step_water_layer()
	_step_particles(delta)
	farm_mgr.step(self, delta)
	livestock_mgr.step(self, delta)
	_step_copper_boiler_caper(delta)
	if vent_crawl_t > 0.0:
		vent_crawl_t = maxf(0.0, vent_crawl_t - delta)
		var vprog := 1.0 - (vent_crawl_t / VENT_CRAWL_DUR)
		if vprog >= 0.72 and not _vent_lever_tripped:
			_vent_lever_tripped = true
			SoundManager.play_cage_break()
			SoundManager.play_door()
			_spawn_fx(LEVER_POS, Color(0.98, 0.84, 0.36), 14)
			_spawn_fx(GATE_RECT.get_center(), Color(0.76, 0.92, 0.64), 14)
	gate_open_anim = move_toward(gate_open_anim, 1.0 if _vent_lever_tripped else 0.0, delta * 1.5)
	if GameState.brabant_hatched and GameState.companion_posture == "sling" and not GameState.brabant_sling_practiced:
		GameState.brabant_sling_practiced = true
		_sync_hint_context()
		ui.refresh_hud()
	if intro_active:
		_step_kestrel_arrival(delta)
	elif hatch_anim_active:
		_step_hatching_sequence(delta)
	elif player != null and player.visible:
		var p_loc := get_player_local_pos()
		if director != null and director.camera != null:
			var cam_gate: Vector2 = GATE_RECT.get_center() + (world_offset if open_world_mounted else Vector2.ZERO)
			director.camera.position = player.position.lerp(cam_gate, 0.38) if vent_crawl_t > 0.0 else player.position
		if not GameState.brabant_hatched:
			GameState.egg_warmth = maxf(16.0, GameState.egg_warmth - delta * 0.42)
			_frost_emit_t -= delta
			if _frost_emit_t <= 0.0:
				_frost_emit_t = 0.55
				_spawn_fx(p_loc + Vector2(0, -10), Color(0.66, 0.84, 0.98, 0.72), 3)
		elif GameState.brabant_vent_unlocked and not GameState.brabant_sling_practiced and not GameState.post_leuven_flipped and not _sling_gate_warned and p_loc.x >= 1975.0 and not ui.is_blocking_gameplay():
			_trigger_louvain_sling_threshold()
		update_nearest_interactable(p_loc)
		if ui != null:
			ui.update_world_map_state("brabant_fens", p_loc)
	if hd2d_stage != null:
		hd2d_stage.step(delta, Time.get_ticks_msec() * 0.001)
	if not is_hd2d_stage_visible():
		queue_redraw()
		queue_foreground_redraw()


func handle_region_input(event: InputEvent) -> bool:
	if hd2d_stage != null and hd2d_stage.handle_input(event):
		return true
	return false


func _step_particles(delta: float) -> void:
	for i in range(fx_particles.size() - 1, -1, -1):
		var p: Dictionary = fx_particles[i]
		p["life"] = float(p["life"]) - delta
		p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
		if float(p["life"]) <= 0.0:
			fx_particles.remove_at(i)


func _spawn_fx(origin: Vector2, col: Color, count: int = 12) -> void:
	for _i in range(count):
		var ang := randf() * TAU
		var spd := randf_range(24.0, 78.0)
		fx_particles.append({
			"pos": origin + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"life": randf_range(0.35, 0.72),
			"max_life": 0.72,
			"sz": randf_range(2.2, 4.2),
			"col": col,
		})


func _start_kestrel_arrival() -> void:
	intro_active = true
	intro_stage = 0
	intro_t = 0.0
	intro_wait_dlg = false
	intro_dlg_done = false
	kestrel_visible = true
	kestrel_pos = KESTREL_LANDING_POS
	kestrel_alt = 190.0
	set_player_local_pos(KESTREL_LANDING_POS + Vector2(24, 18))
	player.cutscene_hidden = true
	player.can_move = false
	ui.set_cinematic_mode(true, _skip_kestrel_arrival)
	SoundManager.play_wing_beat()


func _skip_kestrel_arrival() -> void:
	intro_active = false
	intro_wait_dlg = false
	intro_dlg_done = true
	kestrel_visible = false
	player.cutscene_hidden = false
	set_player_local_pos(KESTREL_LANDING_POS + Vector2(48, 4))
	player.facing = Vector2.RIGHT
	player.set_carry_prop("egg", "cradle")
	if director != null and director.camera != null:
		director.camera.position = player.position
		director.camera.reset_smoothing()
	if ui != null:
		if ui.dialogue_panel != null:
			ui.dialogue_panel.hide_box()
		ui.set_cinematic_mode(false)
	_sync_hint_context()


func _step_kestrel_arrival(delta: float) -> void:
	if intro_wait_dlg:
		if director != null and director.camera != null:
			director.camera.position = kestrel_pos.lerp(player.position, 0.5)
		return
	intro_t += delta
	if intro_stage == 0:
		var p := clampf(intro_t / 1.6, 0.0, 1.0)
		kestrel_alt = lerpf(190.0, 0.0, p * (2.0 - p))
		if director != null and director.camera != null:
			director.camera.position = kestrel_pos + Vector2(0, -kestrel_alt * 0.45)
		if int(intro_t * 2.4) > int((intro_t - delta) * 2.4):
			SoundManager.play_wing_beat()
		if p >= 1.0:
			intro_stage = 1
			intro_t = 0.0
			player.cutscene_hidden = false
			set_player_local_pos(kestrel_pos + Vector2(44, 10))
			player.facing = Vector2.LEFT
			player.set_carry_prop("egg", "cradle")
			SoundManager.play_hatch_chirp()
			SoundManager.play_dragon_purr()
			_spawn_fx(kestrel_pos + Vector2(18, 0), Color(0.84, 0.90, 0.96), 12)
	elif intro_stage == 1:
		if director != null and director.camera != null:
			director.camera.position = kestrel_pos.lerp(player.position, 0.5)
		if not intro_dlg_done and intro_t >= 0.75:
			intro_wait_dlg = true
			ui.show_dialogue([
				{
					"speaker": GameState.player_name,
					"portrait": "portrait_boy17_neutral.png",
					"text": "Easy now, Kestrel... you carried us miles south of Bruges before first watch even changed. Those old millstones out in the mist—we've reached the fens west of Louvain."
				},
				{
					"speaker": GameState.player_name,
					"portrait": "portrait_boy17_neutral.png",
					"text": "You can't stay hunkered in these reeds till sunrise. If Captain Anna finds your perch empty at dawn, Saddler Hendrick will turn every parish road in Brabant upside down looking for us."
				},
				{
					"speaker": GameState.player_name,
					"portrait": "portrait_boy17_neutral.png",
					"text": "Get back above the clouds while the dark still covers your wings. I have to find what my parents died hiding near Old Heverlee, and keep this black-and-gold egg out of any iron vault. I'll hail Anna's forward scouts from quiet campfires once it's safe."
				}
			], func():
				intro_wait_dlg = false
				intro_dlg_done = true
				intro_stage = 2
				intro_t = 0.0
				SoundManager.play_hatch_chirp()
				SoundManager.play_wing_beat()
				_spawn_fx(kestrel_pos, Color(0.86, 0.92, 0.98), 18)
			)
	elif intro_stage == 2:
		var p2 := clampf(intro_t / 1.75, 0.0, 1.0)
		kestrel_pos = KESTREL_LANDING_POS.lerp(KESTREL_LANDING_POS + Vector2(380, -260), p2 * p2)
		kestrel_alt = 240.0 * p2
		if int(intro_t * 2.5) > int((intro_t - delta) * 2.5):
			SoundManager.play_wing_beat()
		if director != null and director.camera != null:
			director.camera.position = player.position
		if p2 >= 1.0:
			intro_stage = 3
			intro_t = 0.0
			kestrel_visible = false
	else:
		# Brief seamless BotW-style camera glimpse down the causeway toward the glowing Mill Hearth
		var g_prog := clampf(intro_t / 0.90, 0.0, 1.0)
		var g_arc := sin(g_prog * PI)
		if director != null and director.camera != null:
			director.camera.position = player.position.lerp(CAMPFIRE_POS, g_arc * 0.85)
		if g_prog >= 1.0:
			intro_active = false
			player.facing = Vector2.RIGHT
			if director != null and director.camera != null:
				director.camera.position = player.position
				director.camera.reset_smoothing()
			ui.set_cinematic_mode(false)
			_sync_hint_context()


func _on_interact_campfire() -> void:
	if hatch_anim_active or intro_active:
		return
	if not GameState.brabant_hatched:
		_start_hatching_sequence()
		return
	var fire_title := "Farmstead Mill Hearth" if GameState.post_leuven_flipped else "Old Mill Campfire"
	ui.open_campfire_roost("brabant_fens", CAMPFIRE_POS, fire_title, false, "Kestrel Scouted North")


func _start_hatching_sequence() -> void:
	hatch_anim_active = true
	hatch_anim_stage = 0
	hatch_anim_t = 0.0
	player.can_move = false
	set_player_local_pos(CAMPFIRE_POS + Vector2(-18, 12))
	player.facing = Vector2.RIGHT
	player.set_carry_prop("", "")
	player.set_cutscene_pose("boy_kneel.png")
	ui.set_hud_visible(false)
	ui.set_cinematic_mode(true, _skip_hatching_sequence)
	SoundManager.play_campfire_warm()
	if hatching_cutscene != null:
		hatching_cutscene.start(_on_hatching_finished)


func _skip_hatching_sequence() -> void:
	if not hatch_anim_active:
		return
	if hatching_cutscene != null and hatching_cutscene.active:
		hatching_cutscene.finish_immediate()
	else:
		_on_hatching_finished()


func _step_hatching_sequence(delta: float) -> void:
	hatch_anim_t += delta
	if hatching_cutscene != null and hatching_cutscene.active:
		hatching_cutscene.step(delta)
		hatch_anim_stage = hatching_cutscene.stage


func _on_hatching_finished() -> void:
	hatch_anim_active = false
	player.set_cutscene_pose("")
	GameState.brabant_hatched = true
	GameState.carrying_egg = false
	GameState.egg_warmth = 100.0
	GameState.remove_item("Black-and-Gold Dragon Egg")
	GameState.active_companion_stage = 1
	if GameState.dragon_bond < 10:
		GameState.dragon_bond = 10
	if director != null and director.companion != null:
		director.companion.position = CAMPFIRE_POS + Vector2(38, 8)
		director.companion.facing = Vector2.LEFT
	_spawn_fx(CAMPFIRE_POS + Vector2(38, 8), Color(1.0, 0.86, 0.38), 20)
	_sync_campfire_label()
	ui.set_hud_visible(true)
	ui.set_cinematic_mode(false)
	ui.refresh_hud()
	ui.open_dragon_name_prompt(func(_chosen: String):
		SoundManager.play_dragon_purr()
		_spawn_fx(CAMPFIRE_POS + Vector2(38, 6), Color(1.0, 0.84, 0.36), 14)
		_sync_campfire_label()
		ui.show_dialogue([
			{
				"speaker": GameState.player_name,
				"portrait": "portrait_boy17_neutral.png",
				"text": "Dark as bog iron, yet traced across crest and wing-bone in living gold... All right then, %s—let's carve a warm bite by these coals first." % GameState.gold_dragon_name
			}
		], func():
			_sync_hint_context()
			ui.refresh_hud()
		)
	)


func _on_interact_cache() -> void:
	if not GameState.brabant_briar_burned or GameState.brabant_cache_looted:
		return
	GameState.brabant_cache_looted = true
	GameState.raw_rations += 1
	GameState.smoke_pellets += 1
	GameState.add_item("Raw River Ration")
	SoundManager.play_chime()
	player.show_held_item(assets.get_tex("prop_smoke_pellet.png"), 1.1)
	_spawn_fx(CACHE_POS, Color(0.98, 0.86, 0.42), 14)
	ui.pulse_hud_icon("bag")
	ui.refresh_hud()


func _on_interact_cairn() -> void:
	if cairn_relic_claimed:
		return
	cairn_relic_claimed = true
	GameState.raw_rations += 1
	GameState.add_dragon_bond(5)
	SoundManager.play_chime()
	_spawn_fx(GOLD_RELIC_POS, Color(1.0, 0.88, 0.38), 16)
	if director != null and director.companion != null:
		director.companion.notify_progress()
	ui.refresh_hud()


func _on_read_east_sign() -> void:
	ui.show_parchment_note(
		"Louvain Tollhouse Decree & Bounty",
		"[b]WALL OF LOUVAIN — WEST DIKE GATE[/b]\n\n"
		+ "BY ORDER OF THE HOLY INQUISITION:\n"
		+ "[b]Twenty golden florins[/b] for any black-and-gold wyrmling or carrier seized alive inside Brabant parish walls.\n\n"
		+ "[i]All riders inspect harnesses at the tollhouse.[/i]",
		"Bailiff & Inquisitor Seal — Brabant"
	)


func _trigger_louvain_sling_threshold() -> void:
	_sling_gate_warned = true
	portal_cooldown = 0.85
	player.velocity = Vector2.ZERO
	ui.show_dialogue([
		{
			"speaker": GameState.player_name,
			"portrait": "portrait_boy17_neutral.png",
			"text": "Hold up—crimson Church lanterns beyond that gate arch! Twenty gold florins on a black-and-gold wyrmling."
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Tuck me tight inside your wool cloak-sling across your ribs—claws hidden till we clear their watch!"
		}
	], func():
		portal_cooldown = 0.75
		if player != null:
			var p_cl := get_player_local_pos()
			p_cl.x = minf(p_cl.x, 2068.0)
			set_player_local_pos(p_cl)
			player.facing = Vector2.LEFT
		_sync_hint_context()
	)


func _on_enter_louvain() -> void:
	if not is_portal_unlocked("brabant_to_louvain"):
		if GameState.brabant_vent_unlocked and not _sling_gate_warned:
			_trigger_louvain_sling_threshold()
		elif GameState.brabant_vent_unlocked:
			trigger_story_roadblock(
				get_player_local_pos() + Vector2(18, -10),
				GameState.gold_dragon_name,
				GameState.get_hatchling_portrait(),
				"Crimson Church banners fly right beyond that gatehouse! Tuck me inside your wool cloak-sling first!",
				Vector2(-42, 0)
			)
		return
	director.load_region("louvain", {"spawn": Vector2(226, 1040), "facing": Vector2.RIGHT})


func _on_enter_ghent() -> void:
	if not is_portal_unlocked("brabant_west_ghent"):
		trigger_story_roadblock(
			get_player_local_pos() + Vector2(-18, -10),
			GameState.gold_dragon_name if GameState.brabant_hatched else GameState.player_name,
			GameState.get_hatchling_portrait() if GameState.brabant_hatched else GameState.get_boy_portrait(false),
			"Church toll-wardens hold the Brabantpoort dike west toward Ghent—we need to settle Louvain first before roaming back west.",
			Vector2(44, 0)
		)
		return
	SoundManager.play_door()
	director.load_region("ghent_city", {"spawn": Vector2(5520.0, 1580.0), "facing": Vector2.LEFT})


func is_portal_unlocked(id: String) -> bool:
	if GameState.free_travel_unlocked or GameState.post_leuven_flipped:
		return true
	if id == "brabant_to_louvain":
		return GameState.brabant_vent_unlocked and (GameState.brabant_sling_practiced or GameState.companion_posture == "sling")
	if id == "brabant_west_ghent":
		return false
	return true


func is_interactable_active(id: String) -> bool:
	if id == "bf_cache":
		return GameState.brabant_briar_burned and not GameState.brabant_cache_looted
	if id == "bf_cairn":
		return not cairn_relic_claimed
	if id in ["bf_kestrel_mail", "bf_farm_sign", "bf_seed_shed", "bf_hoard_alcove"] or id.begins_with("farm_plot_") or id.begins_with("farm_pen_"):
		return GameState.post_leuven_flipped
	if id in ["bf_caper_winch", "bf_caper_culvert"]:
		return GameState.post_leuven_flipped and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER) and GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) < 2
	if id == "bf_boiler_turnin":
		return GameState.post_leuven_flipped and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER) and GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) >= 2
	return true


func _on_read_kestrel_mail() -> void:
	if GameState.post_leuven_flipped:
		var cid := WorldCaperDirectorScript.CAPER_COPPER_BOILER
		if not GameState.is_caper_complete(cid) and GameState.get_caper_stage(cid) == 0:
			GameState.set_caper_stage(cid, 1)
			GameState.anna_dispatches_read += 1
			_setup_copper_boiler_caper_entities()
			var disp := WorldCaperDirectorScript.get_anna_copper_boiler_dispatch(false)
			SoundManager.play_journal()
			ui.show_parchment_note(str(disp["title"]), str(disp["body"]), str(disp["seal"]), func():
				if ui != null:
					ui.show_dialogue(WorldCaperDirectorScript.get_copper_boiler_start_dialogue())
			)
			return
		if GameState.is_caper_complete(cid) and not bool(GameState.get_caper_flag(cid, "followup_read", false)):
			GameState.set_caper_flag(cid, "followup_read", true)
			GameState.anna_dispatches_read += 1
			var fdisp := WorldCaperDirectorScript.get_anna_copper_boiler_dispatch(true)
			SoundManager.play_journal()
			ui.show_parchment_note(str(fdisp["title"]), str(fdisp["body"]), str(fdisp["seal"]))
			return
	var note: Dictionary = BurnoutDialogueDataScript.get_anna_kestrel_dispatch(GameState.anna_dispatches_read)
	GameState.anna_dispatches_read += 1
	SoundManager.play_journal()
	ui.show_parchment_note(str(note["title"]), str(note["body"]), str(note["seal"]))


func _on_farm_travel_post() -> void:
	ui.show_dialogue([
		{"speaker": GameState.gold_dragon_name, "telepathic": true, "text": "Where are we raiding, stealing cows, or causing petty chaos today?", "choices": BurnoutDialogueDataScript.get_farm_travel_choices(director)}
	])


func _on_open_seed_ledger() -> void:
	if ui != null and ui.has_method("open_farm_ledger"):
		ui.open_farm_ledger()


func _on_interact_hoard_alcove() -> void:
	livestock_mgr.interact_hoard(self)


func on_knife_slash(tip_pos: Vector2, _dir: Vector2) -> void:
	farm_mgr.shoo_crows_near(self, tip_pos, 52.0)


func get_gold_sense_targets() -> Array:
	var targets: Array = []
	if not cairn_relic_claimed:
		targets.append(GOLD_RELIC_POS)
	if not GameState.brabant_vent_unlocked:
		targets.append(VENT_POS)
	if not GameState.brabant_briar_burned:
		targets.append(BRIAR_POS)
	return targets


func get_last_dragon_command_kind() -> String:
	return _last_command_kind


func get_vent_crawl_duration() -> float:
	return VENT_CRAWL_DUR


func get_vent_return_pos() -> Vector2:
	return Vector2(1332, 704)


func find_dragon_command_target(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> Dictionary:
	var ppos := get_player_local_pos() if player != null else origin
	if GameState.post_leuven_flipped:
		if not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
			var cst := GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER)
			if cst < 2 and (origin.distance_to(CAPER_CULVERT_POS) <= 96.0 or ppos.distance_to(CAPER_CULVERT_POS) <= 96.0 or target_pos.distance_to(CAPER_CULVERT_POS) <= 90.0):
				return {"kind": "vent_crawl", "target_pos": CAPER_CULVERT_POS, "stand_pos": CAPER_CULVERT_POS + Vector2(0.0, 24.0)}
			if cst < 2 and _stage >= 2 and (origin.distance_to(CAPER_BOILER_POS) <= 135.0 or ppos.distance_to(CAPER_BOILER_POS) <= 135.0 or target_pos.distance_to(CAPER_BOILER_POS) <= 125.0):
				return {"kind": "ember_puff", "target_pos": CAPER_BOILER_POS, "stand_pos": CAPER_BOILER_POS + Vector2(0.0, 32.0)}
		var farm_tgt := farm_mgr.find_dragon_farm_target(origin, target_pos, ppos)
		if not farm_tgt.is_empty():
			return farm_tgt
	if not GameState.brabant_vent_unlocked and (origin.distance_to(VENT_POS) <= 92.0 or ppos.distance_to(VENT_POS) <= 92.0 or target_pos.distance_to(VENT_POS) <= 84.0):
		return {"kind": "vent_crawl", "target_pos": VENT_POS, "stand_pos": VENT_POS + Vector2(0, 22)}
	var k_kind := "ember_puff" if (GameState.hatchling_fed_count > 0 or GameState.post_leuven_flipped) else "dry_cough"
	if not GameState.brabant_briar_burned and (origin.distance_to(BRIAR_POS) <= 125.0 or ppos.distance_to(BRIAR_POS) <= 125.0 or target_pos.distance_to(BRIAR_POS) <= 110.0):
		var dir_b := (ppos - BRIAR_POS).normalized() if ppos.distance_to(BRIAR_POS) > 1.0 else Vector2.UP
		return {"kind": k_kind, "target_pos": BRIAR_POS, "stand_pos": BRIAR_POS + dir_b * 28.0}
	var best_b: Dictionary = {}
	var best_d := 9999.0
	for b: Dictionary in brazier_states:
		if bool(b.get("lit", false)): continue
		var bp := Vector2(b["pos"])
		var d := minf(origin.distance_to(bp), minf(ppos.distance_to(bp), target_pos.distance_to(bp)))
		if d <= 120.0 and d < best_d:
			best_d = d
			var dir_z := (ppos - bp).normalized() if ppos.distance_to(bp) > 1.0 else Vector2.DOWN
			best_b = {"kind": k_kind, "target_pos": bp + Vector2(0, -8), "stand_pos": bp + dir_z * 26.0}
	return best_b


func on_dragon_command(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> bool:
	_last_command_kind = ""
	if GameState.post_leuven_flipped and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		var cid := WorldCaperDirectorScript.CAPER_COPPER_BOILER
		var cst := GameState.get_caper_stage(cid)
		if cst < 2 and (origin.distance_to(CAPER_CULVERT_POS) <= 96.0 or target_pos.distance_to(CAPER_CULVERT_POS) <= 90.0):
			if GameState.active_companion_stage <= 1:
				_last_command_kind = "vent_crawl"
				_unlock_copper_boiler("culvert")
				return true
			if ui != null:
				ui.show_dialogue([
					{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "That culvert grate under the barge dock is too tight at my current size — compress me smaller first, or yank the weir sluice across the bridge!"}
				])
			return false
		if cst >= 2 and _stage >= 2 and sandbox_physics != null:
			var bp := sandbox_physics.find_prop("cb_copper_boiler")
			if not bp.is_empty() and not bool(bp.get("detonated", false)):
				var bpos := Vector2(bp.get("pos", CAPER_BOILER_POS))
				if bpos.distance_to(target_pos) <= 115.0 or bpos.distance_to(origin) <= 115.0:
					_last_command_kind = "ember_puff"
					bp["carried"] = false
					bp["pos"] = CAPER_MILL_YARD_POS + Vector2(18.0, 12.0)
					_spawn_fx(bpos, Color(1.0, 0.86, 0.36), 18)
					_spawn_fx(CAPER_MILL_YARD_POS, Color(1.0, 0.86, 0.36), 18)
					SoundManager.play_wing_beat()
					SoundManager.play_dragon_cry()
					_complete_copper_boiler_caper()
					return true
		if cst < 2 and _stage >= 2 and (origin.distance_to(CAPER_BOILER_POS) <= 135.0 or target_pos.distance_to(CAPER_BOILER_POS) <= 125.0):
			_last_command_kind = "ember_puff"
			sandbox_physics.ignite_at(self, CAPER_BOILER_POS + Vector2(12.0, -8.0), 92.0)
			_unlock_copper_boiler("chaos")
			return true
	if GameState.post_leuven_flipped and farm_mgr.apply_dragon_ember(self, origin, target_pos):
		_last_command_kind = "ember_puff"
		return true
	if not GameState.brabant_vent_unlocked and (origin.distance_to(VENT_POS) <= 78.0 or target_pos.distance_to(VENT_POS) <= 64.0):
		_last_command_kind = "vent_crawl"
		GameState.brabant_vent_unlocked = true
		vent_crawl_t = VENT_CRAWL_DUR
		_vent_lever_tripped = false
		gate_open_anim = 0.0
		GameState.add_dragon_bond(5)
		set_body_collision_enabled(gate_body, false)
		_spawn_fx(VENT_POS + Vector2(-14, 0), Color(0.56, 0.58, 0.62), 8)
		if director != null and director.companion != null: director.companion.notify_progress()
		_sync_hint_context()
		ui.refresh_hud()
		return true
	if GameState.hatchling_fed_count <= 0 and not GameState.post_leuven_flipped:
		if not find_dragon_command_target(origin, target_pos, Vector2.DOWN, 1).is_empty():
			_last_command_kind = "dry_cough"
			if not _unfed_briar_warned:
				_unfed_briar_warned = true
				ui.show_dialogue([{"speaker": GameState.player_name, "portrait": "portrait_boy17_neutral.png", "text": "Only cold soot-dust... your belly's still empty after that freezing flight. Let's carve warm ration by the fire first."}])
		return false
	if not GameState.brabant_briar_burned and (origin.distance_to(BRIAR_POS) <= 105.0 or target_pos.distance_to(BRIAR_POS) <= 95.0):
		_last_command_kind = "ember_puff"
		GameState.brabant_briar_burned = true
		set_body_collision_enabled(briar_body, false)
		SoundManager.play_campfire_warm()
		_spawn_fx(BRIAR_POS, Color(0.98, 0.58, 0.18), 16)
		if director != null and director.companion != null: director.companion.notify_progress()
		_sync_hint_context()
		return true
	for bi in range(brazier_states.size()):
		var b: Dictionary = brazier_states[bi]
		if bool(b.get("lit", false)): continue
		var bp := Vector2(b["pos"])
		if origin.distance_to(bp) <= 96.0 or target_pos.distance_to(bp) <= 84.0:
			_last_command_kind = "ember_puff"
			b["lit"] = true
			SoundManager.play_campfire_warm()
			_spawn_fx(bp + Vector2(0, -10), Color(1.0, 0.72, 0.24), 12)
			return true
	return false


func _sync_hint_context() -> void:
	if director == null or director.companion == null:
		return
	if GameState.post_leuven_flipped:
		director.companion.clear_hint_context()
		return
	if not GameState.brabant_hatched:
		director.companion.clear_hint_context()
		return
	if GameState.hatchling_fed_count == 0:
		director.companion.set_hint_context(
			"bf_feed",
			["Cold wet ribs against empty scales..."],
			CAMPFIRE_POS,
			24.0
		)
	elif not GameState.brabant_briar_burned:
		director.companion.set_hint_context(
			"bf_briar",
			["Those dry dead thorns south of the fire smell dusty enough to catch a warm hearth-spark."],
			BRIAR_POS,
			30.0
		)
	elif not GameState.brabant_vent_unlocked:
		director.companion.set_hint_context(
			"bf_vent",
			["A warm golden tug brushes your ribs—low iron bars by the mill sluice look wide enough for small soot-black claws to squeeze beneath."],
			VENT_POS,
			28.0
		)
	elif not GameState.brabant_sling_practiced:
		director.companion.set_hint_context(
			"bf_sling",
			["Keep scales hidden in folds of dark wool before stepping beneath Louvain's watch lanterns."],
			EAST_SIGN_POS,
			32.0
		)
	else:
		director.companion.clear_hint_context()


func get_surface_at(pos: Vector2) -> String:
	if Rect2(140, 646, 172, 128).has_point(pos) or Rect2(1732, 656, 144, 114).has_point(pos):
		return "wood"
	if Rect2(760, 430, 598, 430).has_point(pos):
		return "cobble"
	return "grass"


func get_ambience_track() -> String:
	return "amb_wilds"


func get_lighting_tint() -> Color:
	if GameState.post_leuven_flipped:
		return Color(0.92, 0.90, 0.84)
	return Color(0.68, 0.76, 0.88) if GameState.brabant_hatched else Color(0.38, 0.45, 0.62)


func update_region_lights(_time_val: float) -> void:
	if egg_light != null and player != null:
		egg_light.visible = not GameState.brabant_hatched and not player.cutscene_hidden
		egg_light.position = get_player_local_pos() + Vector2(0, -8)
	var lit_only: Array[PointLight2D] = [region_lights[0]]
	if egg_light != null and egg_light.visible:
		lit_only.append(egg_light)
	for bi in range(brazier_lights.size()):
		if bi < brazier_states.size() and bool(brazier_states[bi].get("lit", false)):
			brazier_lights[bi].visible = true
			lit_only.append(brazier_lights[bi])
		else:
			brazier_lights[bi].visible = false
	sync_light_frustum(lit_only, true)


func _draw() -> void:
	if is_hd2d_stage_visible():
		return
	BrabantFensDrawScript.draw_region_entities(self, Time.get_ticks_msec() * 0.001)


func init_sandbox_systems(region_id: String) -> void:
	super.init_sandbox_systems(region_id)
	_setup_copper_boiler_caper_entities()


func on_rope_cast_hit(tip_pos: Vector2, _knot_id: String) -> void:
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		return
	var local_tip := to_local_2d(tip_pos)
	if local_tip.distance_to(CAPER_WEIR_WINCH_POS) <= 95.0 and GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) < 2:
		_on_pull_weir_winch()


func _setup_copper_boiler_caper_entities() -> void:
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		caper_catchpoles.clear()
		if _caper_3d_root != null and is_instance_valid(_caper_3d_root):
			_caper_3d_root.visible = false
		return
	if sandbox_physics != null:
		if sandbox_physics.find_prop("cb_barge_oil").is_empty():
			sandbox_physics.spawn_prop({"id": "cb_barge_oil", "kind": "oil_keg", "name": "Inquisitor Lamp-Oil Cask", "tex": "prop_barrel.png", "pos": Vector2(1956.0, 476.0), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(0.98, 0.70, 0.34)})
		if sandbox_physics.find_prop("cb_barge_keg").is_empty():
			sandbox_physics.spawn_prop({"id": "cb_barge_keg", "kind": "powder_keg", "name": "Barge Powder Keg", "tex": "prop_barrel.png", "pos": Vector2(1896.0, 514.0), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(1.0, 0.54, 0.38)})
		if sandbox_physics.find_prop("cb_copper_boiler").is_empty():
			sandbox_physics.spawn_prop({"id": "cb_copper_boiler", "kind": "crate", "name": "Gilded Copper Boiler Crate", "tex": "prop_crate.png", "pos": CAPER_BOILER_POS, "weight": 1.4, "flammable": false, "shiny_value": 25, "tint": Color(1.0, 0.74, 0.32)})
	if caper_catchpoles.is_empty():
		var defs := [
			{"id": "bf_catchpole_1", "name": "Weir Catchpole Sergeant", "pos": Vector2(1906.0, 444.0), "dir": Vector2.LEFT, "tex": "npc_city_guard_0.png", "hp": 3, "stun": 0.0},
			{"id": "bf_catchpole_2", "name": "Weir Dock Arbalester", "pos": Vector2(1962.0, 528.0), "dir": Vector2.DOWN, "tex": "npc_city_guard_0.png", "hp": 2, "stun": 0.0},
		]
		for d: Dictionary in defs:
			caper_catchpoles.append(d)
			if organic_crime != null:
				organic_crime.register_agent({
					"id": str(d["id"]),
					"name": str(d["name"]),
					"faction": "inquisitor",
					"tex": str(d["tex"]),
					"courage": 0.78,
					"greed": 0.15,
					"pos": Vector2(d["pos"]),
					"dir": Vector2(d["dir"]),
					"hp": int(d["hp"]),
					"ref_dict": d,
				})
	_ensure_caper_visuals()


func _ensure_caper_visuals() -> void:
	if _caper_2d_layer == null or not is_instance_valid(_caper_2d_layer):
		_caper_2d_layer = Node2D.new()
		_caper_2d_layer.name = "CopperBoilerCaper2D"
		_caper_2d_layer.z_index = 9
		_caper_2d_layer.draw.connect(_draw_caper_2d)
		add_child(_caper_2d_layer)
	if hd2d_stage == null or hd2d_stage.get("world_3d") == null:
		return
	var w3d: Node3D = hd2d_stage.get("world_3d")
	if _caper_3d_root != null and is_instance_valid(_caper_3d_root) and _caper_3d_root.get_parent() == w3d:
		_caper_3d_root.visible = true
		return
	_caper_3d_root = Node3D.new()
	_caper_3d_root.name = "CopperBoilerCaper3D"
	w3d.add_child(_caper_3d_root)

	# Inquisitor Blood-Barge moored in east weir channel
	_caper_barge_3d = Node3D.new()
	_caper_barge_3d.position = BrabantDioramaScript.to_3d(CAPER_BARGE_POS, 0.05)
	_caper_3d_root.add_child(_caper_barge_3d)
	var hull_mi := MeshInstance3D.new()
	var hull_m := BoxMesh.new()
	hull_m.size = Vector3(1.85, 0.42, 4.4)
	hull_mi.mesh = hull_m
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.24, 0.15, 0.10)
	hull_mi.material_override = hull_mat
	_caper_barge_3d.add_child(hull_mi)
	var canopy_mi := MeshInstance3D.new()
	var can_m := BoxMesh.new()
	can_m.size = Vector3(1.55, 0.72, 2.2)
	canopy_mi.mesh = can_m
	canopy_mi.position = Vector3(0.0, 0.56, -0.25)
	var can_mat := StandardMaterial3D.new()
	can_mat.albedo_color = Color(0.56, 0.14, 0.14)
	canopy_mi.material_override = can_mat
	_caper_barge_3d.add_child(canopy_mi)

	# Weir Sluice Rope-Winch post + wheel
	var winch_root := Node3D.new()
	winch_root.position = BrabantDioramaScript.to_3d(CAPER_WEIR_WINCH_POS, BrabantDioramaScript.ground_y_at(CAPER_WEIR_WINCH_POS))
	_caper_3d_root.add_child(winch_root)
	var post_mi := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.14
	pm.bottom_radius = 0.18
	pm.height = 1.15
	post_mi.mesh = pm
	post_mi.position = Vector3(0.0, 0.57, 0.0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.42, 0.28, 0.16)
	post_mi.material_override = pmat
	winch_root.add_child(post_mi)
	_caper_winch_wheel_3d = Node3D.new()
	_caper_winch_wheel_3d.position = Vector3(0.0, 0.92, 0.22)
	winch_root.add_child(_caper_winch_wheel_3d)
	var wheel_mi := MeshInstance3D.new()
	var wm := TorusMesh.new()
	wm.inner_radius = 0.20
	wm.outer_radius = 0.28
	wheel_mi.mesh = wm
	wheel_mi.rotation_degrees.x = 90.0
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.76, 0.58, 0.24)
	wheel_mi.material_override = wmat
	_caper_winch_wheel_3d.add_child(wheel_mi)

	# Culvert Grate frame on east dock
	var grate_mi := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.95, 0.34, 0.55)
	grate_mi.mesh = gm
	grate_mi.position = BrabantDioramaScript.to_3d(CAPER_CULVERT_POS, BrabantDioramaScript.ground_y_at(CAPER_CULVERT_POS) + 0.16)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.22, 0.24, 0.28)
	grate_mi.material_override = gmat
	_caper_3d_root.add_child(grate_mi)

	# Copper Boiler golden highlight beacon
	_caper_boiler_glow_3d = HD2DLibScript.make_glow_bulb(Vector3.ZERO, 0.22, Color(1.0, 0.78, 0.26), 1.8)
	_caper_3d_root.add_child(_caper_boiler_glow_3d)

	# Catchpole sprites
	_caper_guard_3d.clear()
	for cp: Dictionary in caper_catchpoles:
		var gtex: Texture2D = assets.get_tex(str(cp["tex"]), "npc_city_guard_0.png") if assets != null else null
		var gspr := HD2DLibScript.make_sprite3d(gtex, str(cp["tex"]), 0.052, true, 0.0, true, true, 0.34, 0.22)
		_caper_3d_root.add_child(gspr)
		_caper_guard_3d.append(gspr)


func _on_pull_weir_winch() -> void:
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		return
	if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) >= 2:
		return
	_caper_barge_grounded = true
	SoundManager.play_door()
	SoundManager.play_cage_break()
	_spawn_fx(CAPER_WEIR_WINCH_POS, Color(0.96, 0.82, 0.38), 16)
	_spawn_fx(CAPER_BARGE_POS, Color(0.64, 0.82, 0.94), 22)
	# Grounded barge jolts guards away from the dock
	for i in range(caper_catchpoles.size()):
		caper_catchpoles[i]["pos"] = Vector2(2040.0, 410.0 + float(i) * 90.0)
		caper_catchpoles[i]["stun"] = 8.0
	_unlock_copper_boiler("sluice")


func _on_inspect_caper_culvert() -> void:
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		return
	if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) >= 2:
		return
	if GameState.active_companion_stage <= 1:
		_unlock_copper_boiler("culvert")
	elif ui != null:
		ui.show_dialogue([
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "A tight timber culvert straight under the boiler clamp! Shrink me down to hatchling size so I can squeeze inside, or yank that weir sluice across the bridge."}
		])


func _unlock_copper_boiler(approach: String) -> void:
	var cid := WorldCaperDirectorScript.CAPER_COPPER_BOILER
	if GameState.is_caper_complete(cid) or GameState.get_caper_stage(cid) >= 2:
		return
	_caper_approach = approach
	GameState.set_caper_flag(cid, "approach", approach)
	GameState.set_caper_stage(cid, 2)
	SoundManager.play_chime()
	_spawn_fx(CAPER_BOILER_POS, Color(1.0, 0.86, 0.34), 20)
	if approach == "chaos":
		for g: Dictionary in caper_catchpoles:
			g["stun"] = 12.0
			g["pos"] = Vector2(g["pos"]) + Vector2(60.0, -40.0)
	if ui != null:
		ui.show_dialogue(WorldCaperDirectorScript.get_copper_boiler_approach_dialogue(approach))
		ui.refresh_hud()


func _on_deliver_copper_boiler() -> void:
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		return
	var cst := GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER)
	if cst < 2:
		return
	var carrying_boiler: bool = sandbox_physics != null and str(sandbox_physics.carried_prop_id) == "cb_copper_boiler"
	var bp := sandbox_physics.find_prop("cb_copper_boiler") if sandbox_physics != null else {}
	var boiler_near := (not bp.is_empty()) and Vector2(bp.get("pos", Vector2.INF)).distance_to(CAPER_MILL_YARD_POS) <= 185.0
	if carrying_boiler or boiler_near or cst >= 3:
		_complete_copper_boiler_caper()
	elif ui != null:
		ui.show_dialogue([
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "The boiler clamp is already popped at the east weir dock — grab, rope-tow, or have me airlift the Copper Boiler Crate back here to the mill yard!"}
		])


func _complete_copper_boiler_caper() -> void:
	var cid := WorldCaperDirectorScript.CAPER_COPPER_BOILER
	if GameState.is_caper_complete(cid):
		return
	if sandbox_physics != null:
		var bp := sandbox_physics.find_prop("cb_copper_boiler")
		if not bp.is_empty():
			bp["detonated"] = true
			bp["carried"] = false
		if sandbox_physics.carried_prop_id == "cb_copper_boiler":
			sandbox_physics.carried_prop_id = ""
			if player != null:
				player.set_carry_prop("", "")
	var approach := _caper_approach if _caper_approach != "" else str(GameState.get_caper_flag(cid, "approach", "sluice"))
	WorldCaperDirectorScript.award_caper_completion(cid, approach)
	caper_catchpoles.clear()
	if _caper_3d_root != null and is_instance_valid(_caper_3d_root):
		_caper_3d_root.visible = false
	SoundManager.play_chime()
	SoundManager.play_dragon_purr()
	_spawn_fx(CAPER_MILL_YARD_POS, Color(1.0, 0.88, 0.36), 28)
	if ui != null:
		ui.show_dialogue(WorldCaperDirectorScript.get_copper_boiler_twist_dialogue(approach))
		ui.refresh_hud()


func _step_copper_boiler_caper(delta: float) -> void:
	_caper_bolted_warn_cd = maxf(0.0, _caper_bolted_warn_cd - delta)
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		if _caper_3d_root != null and is_instance_valid(_caper_3d_root):
			_caper_3d_root.visible = false
		if _caper_2d_layer != null and is_instance_valid(_caper_2d_layer):
			_caper_2d_layer.visible = false
		return
	var cid := WorldCaperDirectorScript.CAPER_COPPER_BOILER
	var cst := GameState.get_caper_stage(cid)
	var p_loc := get_player_local_pos()
	if cst == 0 and p_loc.x >= 1640.0:
		GameState.set_caper_stage(cid, 1)
		cst = 1
	if cst < 2 and sandbox_physics != null:
		if sandbox_physics.carried_prop_id == "cb_copper_boiler":
			var bp_drop := sandbox_physics.find_prop("cb_copper_boiler")
			if not bp_drop.is_empty():
				sandbox_physics.carried_prop_id = ""
				bp_drop["carried"] = false
				bp_drop["pos"] = CAPER_BOILER_POS
				if player != null:
					player.set_carry_prop("", "")
				if _caper_bolted_warn_cd <= 0.0 and ui != null:
					_caper_bolted_warn_cd = 4.0
					ui.show_dialogue([
						{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": "Bolted down with a heavy brass dock-clamp! Need to ground the barge at the weir winch, send small dragon claws under the culvert, or blast those oil barrels!"}
					])
		var oil_p := sandbox_physics.find_prop("cb_barge_oil")
		var keg_p := sandbox_physics.find_prop("cb_barge_keg")
		var blown := (not oil_p.is_empty() and bool(oil_p.get("detonated", false))) or (not keg_p.is_empty() and bool(keg_p.get("detonated", false)))
		var fire_near := false
		for fp: Dictionary in sandbox_physics.fire_patches:
			if Vector2(fp.get("pos", Vector2.ZERO)).distance_to(CAPER_BOILER_POS) <= 95.0:
				fire_near = true
				break
		var all_guards_cleared := not caper_catchpoles.is_empty()
		for g: Dictionary in caper_catchpoles:
			var gp := Vector2(g.get("pos", Vector2.ZERO))
			if int(g.get("hp", 1)) > 0 and float(g.get("stun", 0.0)) <= 0.0 and gp.distance_to(CAPER_BOILER_POS) < 190.0:
				all_guards_cleared = false
				break
		if blown or fire_near or all_guards_cleared:
			_unlock_copper_boiler("chaos")
	elif cst >= 2 and sandbox_physics != null:
		var bp := sandbox_physics.find_prop("cb_copper_boiler")
		if not bp.is_empty() and not bool(bp.get("detonated", false)):
			var bpos := p_loc if sandbox_physics.carried_prop_id == "cb_copper_boiler" else Vector2(bp.get("pos", CAPER_BOILER_POS))
			if bpos.distance_to(CAPER_MILL_YARD_POS) <= 145.0:
				_complete_copper_boiler_caper()
				return

	# Sync 3D & 2D visuals
	if _caper_3d_root != null and is_instance_valid(_caper_3d_root):
		_caper_3d_root.visible = is_hd2d_stage_visible()
		if _caper_barge_3d != null:
			var target_y := -0.22 if _caper_barge_grounded else (0.05 + sin(Time.get_ticks_msec() * 0.002) * 0.04)
			var target_rot := 0.14 if _caper_barge_grounded else 0.0
			_caper_barge_3d.position.y = lerpf(_caper_barge_3d.position.y, target_y, minf(1.0, delta * 4.0))
			_caper_barge_3d.rotation.z = lerpf(_caper_barge_3d.rotation.z, target_rot, minf(1.0, delta * 4.0))
		if _caper_winch_wheel_3d != null and _caper_barge_grounded:
			_caper_winch_wheel_3d.rotation.z = lerpf(_caper_winch_wheel_3d.rotation.z, PI * 0.85, minf(1.0, delta * 5.0))
		if _caper_boiler_glow_3d != null and sandbox_physics != null:
			var bp2 := sandbox_physics.find_prop("cb_copper_boiler")
			if not bp2.is_empty() and not bool(bp2.get("detonated", false)):
				var b2 := p_loc if sandbox_physics.carried_prop_id == "cb_copper_boiler" else Vector2(bp2.get("pos", CAPER_BOILER_POS))
				_caper_boiler_glow_3d.visible = true
				_caper_boiler_glow_3d.position = BrabantDioramaScript.to_3d(b2, BrabantDioramaScript.ground_y_at(b2) + 0.65)
			else:
				_caper_boiler_glow_3d.visible = false
		for gi in range(mini(_caper_guard_3d.size(), caper_catchpoles.size())):
			var g: Dictionary = caper_catchpoles[gi]
			var spr: Sprite3D = _caper_guard_3d[gi]
			var alive := int(g.get("hp", 1)) > 0
			spr.visible = alive
			if alive:
				var gp := Vector2(g.get("pos", Vector2.ZERO))
				spr.position = BrabantDioramaScript.to_3d(gp, BrabantDioramaScript.ground_y_at(gp))
	if _caper_2d_layer != null and is_instance_valid(_caper_2d_layer):
		_caper_2d_layer.visible = not is_hd2d_stage_visible()
		if _caper_2d_layer.visible:
			_caper_2d_layer.queue_redraw()


func _draw_caper_2d() -> void:
	if _caper_2d_layer == null or not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		return
	var barge_col := Color(0.32, 0.20, 0.14) if _caper_barge_grounded else Color(0.24, 0.15, 0.10)
	_caper_2d_layer.draw_rect(Rect2(CAPER_BARGE_POS - Vector2(28, 62), Vector2(56, 124)), barge_col)
	_caper_2d_layer.draw_rect(Rect2(CAPER_BARGE_POS - Vector2(22, 34), Vector2(44, 68)), Color(0.62, 0.16, 0.16))
	_caper_2d_layer.draw_circle(CAPER_WEIR_WINCH_POS, 14.0, Color(0.74, 0.56, 0.22))
	_caper_2d_layer.draw_rect(Rect2(CAPER_CULVERT_POS - Vector2(16, 10), Vector2(32, 20)), Color(0.22, 0.24, 0.28))
	for g: Dictionary in caper_catchpoles:
		if int(g.get("hp", 1)) > 0:
			var gp := Vector2(g["pos"])
			_caper_2d_layer.draw_circle(gp, 11.0, Color(0.64, 0.18, 0.16))
