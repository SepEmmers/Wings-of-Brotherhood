extends "res://scripts/regions/RegionBase.gd"

## The Grand Metropolis of Ghent (`ghent_city`, 5760 x 4320):
## 10 handcrafted Flemish districts, full TOTK Sandbox Physics + GTA Organic Crime (5 factions),
## LivingWorldRoutineHelper + WorldClockWeather 48-citizen schedules,
## native C++20 RageRuntimeBridge horses, roaming Fifth-Wheel Inquisitor Tax-Wagon, Merchant Dray,
## and 18 destructible roadside props, 12 bidirectional "ghent_interiors" doorways/culverts/breach,
## 3 patrolling Leie barges, 4-pier Canal Water-Taxi, 3 Overhead Hoist Ziplines,
## Guild-Pit Combat Arena, Knot & Butcher minigames, and canonical Book II story tie-ins.

const MapData := preload("res://scripts/regions/GhentCityMapData.gd")
const DrawHelper := preload("res://scripts/regions/GhentCityDraw.gd")
const BoatsHelper := preload("res://scripts/regions/GhentCityBoats.gd")
const Activities := preload("res://scripts/regions/GhentCityActivities.gd")
const LivingWorldRoutineHelperScript := preload("res://scripts/systems/LivingWorldRoutineHelper.gd")
const GhentCityHD2DStageScript := preload("res://scripts/hd2d/GhentCityHD2DStage.gd")

const WORLD_SIZE := MapData.WORLD_SIZE
const GRAVENSTEEN_DRAWBRIDGE_RECT := Rect2(686.0, 1028.0, 100.0, 96.0)
const VAULT_NORTH_GATE_RECT := Rect2(4914.0, 3204.0, 92.0, 56.0)

# Spatial & collision state
var static_colliders: Array[Rect2] = []
var sight_blockers: Array[Rect2] = []
var drawbridge_body: StaticBody2D
var vault_breach_body: StaticBody2D
var vault_gate_body: StaticBody2D
var lantern_positions: Array[Vector2] = []
var city_lights: Array[PointLight2D] = []

# Living-world routine & native RAGE vehicle tracking
var living_routines = null
var tax_wagon_veh_id: int = -1
var dray_veh_id: int = -1
var horse_veh_ids: Array[int] = []
var tax_strongbox_active: bool = false
var tax_strongbox_claimed: bool = false
var tax_strongbox_pos: Vector2 = Vector2(-9999.0, -9999.0)
var culverts_unlocked: Dictionary = {}

# Public living-world & activity state (consumed by GhentCityDraw & GhentCityHD2DStage)
var townsfolk_states: Array[Dictionary] = []
var livestock: Array[Dictionary] = []
var drawbridge_open: bool = false
var drawbridge_anim: float = 0.0
var crane_angle: float = 0.0
var crane_rigged: bool = false
var crane_hoist_pos: Vector2 = Vector2(2622.0, 1416.0)
var vault_breached: bool = false
var vault_wall_breached: bool = false
var vault_gate_open: bool = false
var vault_ledger_claimed: bool = false
var evidence_chest_opened: bool = false
var beguinage_stash_claimed: bool = false
var alarm_rope_cut: bool = false
var wanted_posters_cleared: int = 0
var scaffolds_collapsed: Dictionary = {}
var oil_slicks_ignited: Dictionary = {}
var tax_wagon: Dictionary = {}
var pit_active: bool = false
var pit_wave: int = 0
var pit_enemies: Array[Dictionary] = []
var pit_bolts: Array[Dictionary] = []
var bell_wave_rings: Array[Dictionary] = []
var zipline_state: Dictionary = {"active": false}
var ferry_anim: Dictionary = {"active": false}
var wager_state: Dictionary = {"active": false}
var combat_sparks: Array[Dictionary] = []
var boat_interactable_item: Dictionary = {}

# District tracking & Hatchling vent crawl state
var current_district_id: String = ""
var current_district_name: String = ""
var _district_banner_cd: float = 0.0
var _active_culvert_id: String = ""
var _vent_return_pos: Vector2 = Vector2.ZERO
var _interior_doorways_by_key: Dictionary = {}
var hd2d_stage = null


func _ready() -> void:
	static_colliders.clear()
	for crect: Rect2 in MapData.get_static_colliders():
		if crect == MapData.GHENT_VAULT_BREACH_WALL_RECT:
			continue
		static_colliders.append(crect)
	sight_blockers = MapData.get_sight_blockers()

	colliders = StaticBody2D.new()
	static_colliders = MapData.get_static_colliders()
	if open_world_mounted:
		static_colliders = _subtract_collider_openings(static_colliders, [
			Rect2(-24.0, 1420.0, 80.0, 200.0),
			Rect2(5710.0, 1480.0, 80.0, 200.0),
		])
	add_child(colliders)
	for crect: Rect2 in static_colliders:
		add_box_collider(colliders, crect)

	drawbridge_body = StaticBody2D.new()
	add_child(drawbridge_body)
	add_box_collider(drawbridge_body, GRAVENSTEEN_DRAWBRIDGE_RECT)

	vault_breach_body = StaticBody2D.new()
	add_child(vault_breach_body)
	add_box_collider(vault_breach_body, MapData.GHENT_VAULT_BREACH_WALL_RECT)
	static_colliders.append(MapData.GHENT_VAULT_BREACH_WALL_RECT)

	vault_gate_body = StaticBody2D.new()
	add_child(vault_gate_body)
	add_box_collider(vault_gate_body, VAULT_NORTH_GATE_RECT)

	setup_navigation_grid(Rect2(Vector2.ZERO, MapData.WORLD_SIZE), static_colliders, 10.0, 24.0)

	lantern_positions = MapData.get_lantern_positions()
	for lp: Vector2 in lantern_positions:
		var pl: PointLight2D = assets.make_point_light(lp + Vector2(0, -12), 2.5, Color(1.0, 0.78, 0.42), 0.74)
		add_child(pl)
		city_lights.append(pl)

	DrawHelper.setup_layers(self)
	_index_interior_doorways()
	_init_living_routines()
	_init_livestock()
	BoatsHelper.init_boats(self)
	Activities.init_tax_wagon(self)
	_build_interactables()
	_register_portals()

	hd2d_stage = GhentCityHD2DStageScript.new()
	add_child(hd2d_stage)
	if open_world_mounted and director != null and director.get("hd2d_world_host") != null:
		var wh: Node = director.get("hd2d_world_host")
		var atlas := preload("res://scripts/world/WorldAtlasData.gd")
		var meta: Dictionary = atlas.get_region_meta("ghent_city")
		hd2d_stage.configure_as_world_chunk(
			wh, "ghent_city", world_offset,
			float(meta.get("px_per_m", 36.0)),
			Vector2(meta.get("local_origin_2d", Vector2(2880.0, 2160.0))),
			atlas.get_chunk_root_3d_pos("ghent_city"),
			1.0
		)
		hd2d_stage.setup(self, assets)
		wh.register_chunk("ghent_city", self, hd2d_stage)
	else:
		hd2d_stage.setup(self, assets)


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


func _index_interior_doorways() -> void:
	_interior_doorways_by_key.clear()
	for d: Dictionary in MapData.get_interior_doorways():
		var key: String = "%s:%s" % [str(d.get("wing_id", "")), str(d.get("entry_kind", "door"))]
		_interior_doorways_by_key[key] = d


func _init_living_routines() -> void:
	living_routines = LivingWorldRoutineHelperScript.new()
	living_routines.setup(self, MapData.get_scheduled_citizens())
	townsfolk_states = living_routines.citizens


func _build_interactables() -> void:
	interactables.clear()
	for raw: Dictionary in MapData.get_interactables():
		var iid: String = str(raw["id"])
		var kind: String = str(raw["kind"])
		var label: String = str(raw["label"])
		var pos: Vector2 = Vector2(raw["pos"])
		var rad: float = float(raw.get("radius", 76.0))
		interactables.append({
			"id": iid,
			"name": label,
			"pos": pos,
			"radius": rad,
			"callback": _make_interactable_cb(iid, kind),
		})

	# 6 Vrijdagmarkt Artisan Stalls (Buy or Steal!)
	for stall: Dictionary in MapData.get_stalls():
		var st: Dictionary = stall
		interactables.append({
			"id": str(st["id"]),
			"name": str(st["name"]),
			"pos": Vector2(st["pos"]),
			"radius": 68.0,
			"callback": func(): Activities.on_interact_market_stall(self, st),
		})

	# 4 Canal Water-Taxi Piers (`Ferryman Pieter`)
	for pier: Dictionary in MapData.get_ferry_piers():
		var pr: Dictionary = pier
		interactables.append({
			"id": str(pr["id"]),
			"name": "Water-Taxi: " + str(pr["name"]),
			"pos": Vector2(pr["pos"]),
			"radius": 74.0,
			"callback": func(): Activities.on_interact_ferry_pier(self, pr),
		})

	# 3 Overhead Hoist Ziplines (both ends interactable)
	for zl: Dictionary in MapData.get_ziplines():
		var z_from: Vector2 = Vector2(zl["from"])
		var z_to: Vector2 = Vector2(zl["to"])
		var z_name: String = str(zl["name"])
		interactables.append({
			"id": str(zl["id"]) + "_a",
			"name": "Ride " + z_name,
			"pos": z_from,
			"radius": 70.0,
			"callback": func(): Activities.try_start_zipline(self, z_from),
		})
		interactables.append({
			"id": str(zl["id"]) + "_b",
			"name": "Ride " + z_name,
			"pos": z_to,
			"radius": 70.0,
			"callback": func(): Activities.try_start_zipline(self, z_to),
		})

	# Dropped Inquisitor Tax Strongbox (active once Tax-Wagon wheel breaks / disabled / hijacked)
	interactables.append({
		"id": "ghent_tax_strongbox",
		"name": "Loot Inquisitor Tax Strongbox",
		"pos": Vector2(-9999.0, -9999.0),
		"radius": 74.0,
		"callback": func(): Activities.claim_tax_strongbox(self),
	})

	# Parabolic Leie Barge Hopping
	boat_interactable_item = {
		"id": "ghent_boat_hop",
		"name": "Hop Aboard Barge",
		"pos": Vector2(-9999.0, -9999.0),
		"radius": 72.0,
		"callback": func(): BoatsHelper.try_hop(self),
	}
	interactables.append(boat_interactable_item)

	# Talkable living citizens (synced directly to LivingWorldRoutineHelper.citizens)
	for i in range(townsfolk_states.size()):
		var tf: Dictionary = townsfolk_states[i]
		var idx: int = i
		interactables.append({
			"id": str(tf["id"]),
			"name": str(tf["name"]),
			"pos": Vector2(tf["pos"]),
			"radius": 56.0,
			"tf_state_idx": idx,
			"callback": func(): _on_interact_citizen(idx),
		})


func _make_interactable_cb(iid: String, kind: String) -> Callable:
	match kind:
		"crane": return func(): Activities.on_interact_harbour_crane(self)
		"kestrel_perch": return func(): Activities.on_interact_kestrel_perch(self)
		"vleeshuis_butcher": return func(): Activities.on_interact_vleeshuis_shift(self)
		"drawbridge_winch": return func(): Activities.toggle_gravensteen_drawbridge(self)
		"evidence_chest": return func(): Activities.on_interact_evidence_chest(self)
		"tavern_fence": return func(): Activities.on_interact_tavern_fence(self)
		"target_wager": return func(): Activities.on_interact_target_wager(self)
		"anvil_forge": return func(): Activities.on_interact_master_forge(self)
		"belfry_bell": return func(): Activities.ring_belfry_bell(self)
		"alarm_bell": return func(): Activities.cut_or_sabotage_alarm_rope(self)
		"wanted_board": return func(): Activities.on_interact_wanted_board(self)
		"culvert":
			if iid == "ghent_culvert_gravensteen":
				return func(): _on_interact_culvert("gravensteen")
			return func(): _on_interact_culvert("beguinage")
		"rest_bench": return func(): Activities.on_interact_beguinage_bench(self)
		"guild_pit": return func(): Activities.on_interact_guild_pit(self)
		"vault_culvert": return func(): _on_interact_culvert("ghent_vault")
		"vault_ledger": return func(): Activities.on_interact_vault_ledger(self)
		_:
			return Callable()


func _register_portals() -> void:
	clear_walk_portals()
	register_walk_portal(
		"ghent_east_brabant",
		MapData.EAST_PORTAL_RECT,
		Vector2.RIGHT,
		_on_exit_east_brabant,
		"Brabant Fens ->",
		"BRABANT REED-FENS",
		"East Caravan Road"
	)
	if not walk_portals.is_empty():
		walk_portals[walk_portals.size() - 1]["label"] = "Brabant Fens ->"
		walk_portals[walk_portals.size() - 1]["is_open_world_portal"] = true

	# Register all 8 "door" entries and 1 "breach" entry into "ghent_interiors" as seamless walk-portals
	for d: Dictionary in MapData.get_interior_doorways():
		var wing_id: String = str(d.get("wing_id", ""))
		var entry_kind: String = str(d.get("entry_kind", "door"))
		if entry_kind != "door" and entry_kind != "breach":
			continue
		var portal_id: String = "ghent_int_%s_%s" % [wing_id, entry_kind]
		var door_spec: Dictionary = d.duplicate()
		var ret_face: Vector2 = Vector2(d.get("return_facing", Vector2.DOWN))
		var move_hint: Vector2 = -ret_face if ret_face.length_squared() > 0.01 else Vector2.UP
		var lbl: String = str(d.get("label", "Enter"))
		var b_title: String = str(d.get("banner_title", ""))
		var b_sub: String = str(d.get("banner_sub", ""))
		register_walk_portal(
			portal_id,
			Rect2(d["rect"]),
			move_hint,
			func(): _enter_ghent_interior(door_spec),
			lbl,
			b_title,
			b_sub
		)
		if not walk_portals.is_empty():
			walk_portals[walk_portals.size() - 1]["label"] = lbl


func _enter_ghent_interior(door_spec: Dictionary) -> void:
	if director == null:
		return
	SoundManager.play_door()
	director.load_region("ghent_interiors", {
		"wing_id": str(door_spec.get("wing_id", "tavern")),
		"entry_kind": str(door_spec.get("entry_kind", "door")),
		"return_spawn": Vector2(door_spec.get("return_spawn", MapData.SPAWN_DEFAULT)),
		"return_facing": Vector2(door_spec.get("return_facing", Vector2.DOWN)),
	})


func enter_culvert_interior(wing_id: String) -> void:
	var key: String = "%s:culvert" % wing_id
	var spec: Dictionary = _interior_doorways_by_key.get(key, {})
	if spec.is_empty():
		spec = MapData.get_interior_doorway_return(wing_id, "culvert")
	_enter_ghent_interior(spec)


func _on_interact_culvert(wing_id: String) -> void:
	if bool(culverts_unlocked.get(wing_id, false)):
		enter_culvert_interior(wing_id)
		return
	# Unlock the culvert passage and allow immediate entry
	culverts_unlocked[wing_id] = true
	GameState.set_meta("ghent_culvert_unlocked_" + wing_id, true)
	match wing_id:
		"gravensteen":
			Activities.toggle_gravensteen_drawbridge(self, true)
		"ghent_vault":
			Activities.unlock_vault_via_culvert(self)
		"beguinage":
			Activities.claim_beguinage_culvert_stash(self)
	enter_culvert_interior(wing_id)


func enter_region(opts: Dictionary = {}) -> void:
	portal_cooldown = 0.85
	GameState.active_perspective = "boy"
	GameState.book2_started = true
	GameState.unlock_realm_node("ghent_city")
	if GameState.active_companion_stage < 1:
		GameState.active_companion_stage = 1
		GameState.brabant_hatched = true
	if int(GameState.current_step) < int(GameState.QuestStep.BOOK2_BRABANT_FENS):
		GameState.current_step = GameState.QuestStep.BOOK2_BRABANT_FENS

	combat_sparks.clear()
	bell_wave_rings.clear()
	pit_active = false
	pit_enemies.clear()
	pit_bolts.clear()
	zipline_state = {"active": false}
	ferry_anim = {"active": false}
	wager_state = {"active": false}
	scaffolds_collapsed.clear()
	oil_slicks_ignited.clear()
	drawbridge_open = false
	drawbridge_anim = 0.0
	alarm_rope_cut = false
	crane_angle = 0.0
	crane_hoist_pos = Vector2(2622.0, 1416.0)
	tax_strongbox_active = false
	tax_strongbox_claimed = false
	tax_strongbox_pos = Vector2(-9999.0, -9999.0)

	# Sync persistent Ghent flags (shared with ghent_interiors)
	vault_wall_breached = GameState.has_meta("ghent_vault_wall_breached") and bool(GameState.get_meta("ghent_vault_wall_breached"))
	vault_breached = vault_wall_breached
	vault_gate_open = GameState.has_meta("ghent_int_vault_gate_open") and bool(GameState.get_meta("ghent_int_vault_gate_open"))
	vault_ledger_claimed = GameState.inventory.has("Vane's Ghent Blood-Ledger") or (GameState.has_meta("ghent_int_vault_ledger") and bool(GameState.get_meta("ghent_int_vault_ledger")))
	evidence_chest_opened = GameState.has_meta("ghent_int_grav_chest") and bool(GameState.get_meta("ghent_int_grav_chest"))
	beguinage_stash_claimed = GameState.has_meta("ghent_int_beg_stash") and bool(GameState.get_meta("ghent_int_beg_stash"))
	for c_wing: String in ["gravensteen", "ghent_vault", "beguinage"]:
		culverts_unlocked[c_wing] = GameState.has_meta("ghent_culvert_unlocked_" + c_wing) and bool(GameState.get_meta("ghent_culvert_unlocked_" + c_wing))
	if vault_gate_open:
		culverts_unlocked["ghent_vault"] = true

	set_body_collision_enabled(drawbridge_body, not drawbridge_open)
	set_body_collision_enabled(vault_breach_body, not vault_wall_breached)
	set_body_collision_enabled(vault_gate_body, not vault_gate_open)

	_init_living_routines()
	_init_livestock()
	BoatsHelper.init_boats(self)
	Activities.init_tax_wagon(self)
	_build_interactables()

	var spawn: Vector2 = opts.get("spawn", MapData.SPAWN_DEFAULT)
	set_player_local_pos(spawn)
	player.facing = opts.get("facing", Vector2.DOWN)
	player.visible = true
	player.cutscene_hidden = false
	player.can_move = true
	player.collision_mask = 1
	player.z_index = 10
	player.set_carry_prop("", "")

	if director != null and director.camera != null:
		if not open_world_mounted:
			director.camera.limit_left = 0
			director.camera.limit_top = 0
			director.camera.limit_right = int(MapData.WORLD_W)
			director.camera.limit_bottom = int(MapData.WORLD_H)
		director.camera.zoom = get_default_camera_zoom()
		director.camera.position = player.position

	var start_dist: Dictionary = MapData.get_district_at(get_player_local_pos())
	current_district_id = str(start_dist.get("id", ""))
	current_district_name = str(start_dist.get("name", "Grand Metropolis of Ghent"))
	_district_banner_cd = 1.5

	step_water_layer()
	ui.set_hud_visible(true)
	ui.set_flight_hud_mode(false)
	ui.update_world_map_state("ghent_city", get_player_local_pos())
	ui.refresh_hud()
	SoundManager.set_ambience(get_ambience_track())
	if hd2d_stage != null:
		hd2d_stage.on_region_enter(opts)
	queue_redraw()
	queue_foreground_redraw()


func init_sandbox_systems(region_id: String) -> void:
	super.init_sandbox_systems(region_id)
	for spec: Dictionary in MapData.get_sandbox_props():
		sandbox_physics.spawn_prop(spec)

	if living_routines == null:
		_init_living_routines()
	else:
		living_routines.register_with_crime(self)

	# Sync all 48 Ghent citizens with native C++20 RAGE runtime if active
	tax_wagon_veh_id = -1
	dray_veh_id = -1
	horse_veh_ids.clear()
	if rage_bridge != null and rage_bridge.is_native_active():
		for ag: Dictionary in organic_crime.agents:
			rage_bridge.register_agent_dict(ag)
		var r_spawns: Dictionary = MapData.get_rage_spawns()
		for h_v in r_spawns.get("horses", []):
			if h_v is Dictionary:
				var h: Dictionary = h_v
				var hid: int = rage_bridge.spawn_vehicle(
					int(h.get("type", 3)),
					Vector2(h.get("pos", Vector2.ZERO)),
					float(h.get("heading", 0.0)),
					str(h.get("faction", "civilian"))
				)
				if hid >= 0:
					horse_veh_ids.append(hid)
		for w_v in r_spawns.get("wagons", []):
			if w_v is Dictionary:
				var w: Dictionary = w_v
				var wid: String = str(w.get("id", ""))
				var vid: int = rage_bridge.spawn_vehicle(
					int(w.get("type", 0)),
					Vector2(w.get("pos", Vector2.ZERO)),
					float(w.get("heading", 0.0)),
					str(w.get("faction", "merchant"))
				)
				if wid == "ghent_tax_wagon":
					tax_wagon_veh_id = vid
				elif wid == "ghent_merchant_dray":
					dray_veh_id = vid
		for d_v in r_spawns.get("destructibles", []):
			if d_v is Dictionary:
				var ds: Dictionary = d_v
				rage_bridge.spawn_destructible(
					int(ds.get("kind", 0)),
					Vector2(ds.get("pos", Vector2.ZERO)),
					float(ds.get("hp", 25.0)),
					bool(ds.get("explosive", false))
				)

	# If Great Bell Roland was just rung inside the Belfry interior, propagate the acoustic lure outside!
	if GameState.has_meta("ghent_belfry_bell_rung") and bool(GameState.get_meta("ghent_belfry_bell_rung")):
		var ring_t: float = float(GameState.get_meta("ghent_belfry_lure_time")) if GameState.has_meta("ghent_belfry_lure_time") else 0.0
		var now_s: float = Time.get_ticks_msec() * 0.001
		GameState.set_meta("ghent_belfry_bell_rung", false)
		if ring_t <= 0.0 or absf(now_s - ring_t) <= 60.0:
			Activities.ring_belfry_bell(self, true)


func exit_region() -> void:
	Activities.close_choice_menu(self)
	if hd2d_stage != null:
		hd2d_stage.on_region_exit()
	BoatsHelper.reset_player_boat_state(self)
	if director != null and director.camera != null:
		director.camera.zoom = Vector2(1.5, 1.5)
	if director != null and director.companion != null:
		director.companion.clear_hint_context()


func get_default_camera_zoom() -> Vector2:
	return Vector2(1.32, 1.32)


func get_water_rects() -> Array[Rect2]:
	return MapData.get_water_rects()


func get_bridge_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for br: Dictionary in MapData.get_bridges():
		if bool(br.get("drawbridge", false)) and not drawbridge_open:
			continue
		var wr: Rect2 = Rect2(br.get("walk", br.get("rect", Rect2())))
		if wr.size.x > 1.0 and wr.size.y > 1.0:
			out.append(wr)
	return out


func get_barges() -> Array:
	return BoatsHelper.get_boats(self)


func get_active_npc_colliders() -> Array:
	var out: Array = []
	if living_routines == null:
		return out
	for c: Dictionary in living_routines.citizens:
		var cid: String = str(c.get("id", ""))
		if rage_bridge != null and rage_bridge.is_actor_ragdolling(cid):
			continue
		if int(c.get("hp", 1)) <= 0:
			continue
		out.append({"pos": Vector2(c.get("pos", Vector2.ZERO)), "radius": 13.0, "yield_key": cid})
	return out


func get_surface_at(pos: Vector2) -> String:
	if BoatsHelper.get_boarded_idx(self) >= 0 or bool(ferry_anim.get("active", false)):
		return "wood"
	var d: Dictionary = MapData.get_district_at(pos)
	match str(d.get("ground_style", "cobble")):
		"cloister_grass": return "grass"
		"arena_sand": return "dirt"
		"dock_timber": return "wood"
		_: return "cobble"


func get_ambience_track() -> String:
	if pit_active:
		return "combat"
	return "harbor"


func get_lighting_tint() -> Color:
	var d: Dictionary = MapData.get_district_at(get_player_local_pos() if player != null else MapData.SPAWN_DEFAULT)
	var base: Color = d.get("ambient_tint", Color(0.95, 0.94, 0.90))
	var clock = GameState.get("world_clock")
	if clock != null and clock.has_method("get_ambient_tint"):
		var ctint: Color = clock.get_ambient_tint()
		return base.lerp(ctint, 0.45)
	return base.lerp(Color(0.86, 0.82, 0.80), 0.35)


func update_region_lights(time_val: float) -> void:
	var clock = GameState.get("world_clock")
	var gain: float = float(clock.get_lantern_gain()) if (clock != null and clock.has_method("get_lantern_gain")) else 0.72
	sync_light_frustum(city_lights, gain > 0.12, 32.0)
	var base_e: float = lerpf(0.38, 0.92, clampf(gain, 0.0, 1.0))
	for i in range(city_lights.size()):
		var pl: PointLight2D = city_lights[i]
		if pl.visible:
			pl.energy = base_e + sin(time_val * 3.2 + float(i) * 1.3) * 0.08


func get_interactable_pos(item: Dictionary) -> Vector2:
	var iid: String = str(item.get("id", ""))
	if iid == "ghent_boat_hop":
		var cand: Dictionary = BoatsHelper.find_hop_candidate(self)
		if bool(cand.get("valid", false)):
			boat_interactable_item["name"] = str(cand.get("label", "Hop Aboard")).replace("[E] ", "")
			return Vector2(cand["target_pos"])
		return Vector2(-9999.0, -9999.0)
	if iid == "ghent_tax_strongbox":
		return tax_strongbox_pos if (tax_strongbox_active and not tax_strongbox_claimed) else Vector2(-9999.0, -9999.0)
	var tf_idx: int = int(item.get("tf_state_idx", -1))
	if tf_idx >= 0 and tf_idx < townsfolk_states.size():
		var tf: Dictionary = townsfolk_states[tf_idx]
		return get_npc_yield_pos(str(tf["id"]), Vector2(tf["pos"]), 32.0, 12.0)
	return Vector2(item.get("pos", Vector2.ZERO))


func is_interactable_active(id: String) -> bool:
	if Activities.is_choice_menu_open(self):
		return false
	if bool(zipline_state.get("active", false)) or bool(ferry_anim.get("active", false)):
		return false
	if id == "ghent_boat_hop":
		return not ui.is_blocking_gameplay() and bool(BoatsHelper.find_hop_candidate(self).get("valid", false))
	if id == "ghent_tax_strongbox":
		return tax_strongbox_active and not tax_strongbox_claimed and not pit_active
	if id == "ghent_int_ghent_vault_breach":
		return vault_wall_breached and not pit_active
	if pit_active:
		return false
	if id == "ghent_alarm_bell" and alarm_rope_cut:
		return false
	if id == "ghent_east_brabant":
		return not pit_active
	return true


func step_region(delta: float) -> void:
	drawbridge_anim = move_toward(drawbridge_anim, 1.0 if drawbridge_open else 0.0, delta * 1.8)
	_district_banner_cd = maxf(0.0, _district_banner_cd - delta)
	step_water_layer()
	_step_sparks(delta)

	for i in range(bell_wave_rings.size() - 1, -1, -1):
		var br: Dictionary = bell_wave_rings[i]
		br["age"] = float(br.get("age", 0.0)) + delta
		if float(br["age"]) >= float(br.get("max_age", 2.2)):
			bell_wave_rings.remove_at(i)

	if not ui.is_blocking_gameplay() and not Activities.is_choice_menu_open(self):
		if bool(ferry_anim.get("active", false)):
			Activities.step_ferry_ride(self, delta)
		elif bool(zipline_state.get("active", false)):
			Activities.step_zipline(self, delta)
		else:
			BoatsHelper.step_boats(self, delta)
			if living_routines != null:
				living_routines.step(self, delta, GameState.get("world_clock"))
				_step_lured_citizens(delta)
			_step_livestock(delta)
			Activities.step_tax_wagon(self, delta)
			Activities.step_target_wager(self, delta)
			Activities.step_oil_slicks_and_breach(self, delta)
			Activities.step_witness_alarm_sprints(self, delta)
			Activities.step_guild_pit(self, delta)
			_check_district_banner()

	if director != null and director.camera != null and player != null:
		director.camera.position = player.position

	if hd2d_stage != null:
		hd2d_stage.step(delta, Time.get_ticks_msec() * 0.001)
	if not is_hd2d_stage_visible():
		queue_redraw()
		queue_foreground_redraw()


func _step_lured_citizens(delta: float) -> void:
	if living_routines == null:
		return
	for c: Dictionary in living_routines.citizens:
		var lt: float = float(c.get("lure_t", 0.0))
		if lt <= 0.0:
			continue
		c["lure_t"] = maxf(0.0, lt - delta)
		var lp: Vector2 = Vector2(c.get("lure_pos", Vector2.ZERO))
		var cur: Vector2 = Vector2(c.get("pos", Vector2.ZERO))
		if cur.distance_to(lp) > 20.0:
			var mv: Vector2 = compute_nav_move_dir(cur, lp, static_colliders, 10.0)
			if mv.length_squared() < 0.01:
				mv = (lp - cur).normalized()
			var next_p: Vector2 = steer_and_move_actor(cur, mv, 62.0, delta, static_colliders, 10.0)
			c["pos"] = next_p
			c["dir"] = mv
			c["moving"] = true
			c["phase"] = float(c.get("phase", 0.0)) + delta * 5.2
			var ag: Dictionary = organic_crime.find_agent(str(c["id"]))
			if not ag.is_empty():
				ag["pos"] = next_p
				ag["dir"] = mv


func _draw() -> void:
	if is_hd2d_stage_visible():
		return
	DrawHelper.draw_region(self)


func handle_region_input(event: InputEvent) -> bool:
	if Activities.handle_choice_input(self, event):
		return true
	if hd2d_stage != null and hd2d_stage.handle_input(event):
		return true
	if bool(zipline_state.get("active", false)) or bool(ferry_anim.get("active", false)) or BoatsHelper.is_hopping(self):
		return true
	if ui.is_blocking_gameplay():
		return false
	if event.is_action_pressed("dodge") and (BoatsHelper.is_aboard_or_hopping(self) or not pit_active):
		if BoatsHelper.try_hop(self):
			return true
	return false


func on_rope_cast_hit(tip_pos: Vector2, knot_id: String) -> void:
	if Activities.on_pit_rope_cast(self, tip_pos, knot_id):
		return
	if Activities.try_start_zipline(self, tip_pos):
		return
	if Activities.try_collapse_scaffold(self, tip_pos):
		return
	if tip_pos.distance_to(Vector2(2526.0, 1460.0)) <= 84.0:
		Activities.operate_harbour_crane(self)
		return
	if tip_pos.distance_to(Vector2(650.0, 976.0)) <= 78.0:
		Activities.toggle_gravensteen_drawbridge(self)
		return
	if tip_pos.distance_to(Activities.BELFRY_BELL_POS) <= 84.0:
		Activities.ring_belfry_bell(self)
		return
	if tip_pos.distance_to(Activities.ALARM_BELL_POS) <= 72.0:
		Activities.cut_or_sabotage_alarm_rope(self)
		return
	if not tax_wagon.is_empty() and not bool(tax_wagon.get("looted", false)):
		if tip_pos.distance_to(Vector2(tax_wagon["pos"])) <= 78.0:
			tax_wagon["stopped_t"] = 4.5
			SoundManager.play_knot_cinch()
			spawn_sparks(Vector2(tax_wagon["pos"]), Color(0.96, 0.80, 0.36), 14)


func on_knife_slash(tip_pos: Vector2, _dir: Vector2) -> void:
	if Activities.on_pit_knife_slash(self, tip_pos):
		return
	if tip_pos.distance_to(Activities.ALARM_BELL_POS) <= 68.0 and not alarm_rope_cut:
		Activities.cut_or_sabotage_alarm_rope(self)
		return
	if not tax_wagon.is_empty() and not bool(tax_wagon.get("looted", false)):
		if tip_pos.distance_to(Vector2(tax_wagon["pos"])) <= 70.0:
			Activities.damage_tax_wagon(self, 1, tip_pos)
			return
	# Startle nearby livestock if slashed nearby
	for lv: Dictionary in livestock:
		if Vector2(lv["pos"]).distance_to(tip_pos) <= 74.0:
			lv["scared_t"] = 4.5
			lv["dir"] = (Vector2(lv["pos"]) - tip_pos).normalized()


# ==============================================================================
# HATCHLING COMPANION INTEGRATION (Vent-Crawl Culverts & Ember Puff)
# ==============================================================================

func find_dragon_command_target(_origin: Vector2, _raw_target: Vector2, _aim: Vector2, stage: int) -> Dictionary:
	if player == null:
		return {}
	if stage == 1:
		var culverts: Array[Dictionary] = [
			{"id": "ghent_culvert_gravensteen", "pos": Vector2(382.0, 626.0)},
			{"id": "ghent_culvert_beguinage", "pos": Vector2(4834.0, 2838.0)},
			{"id": "ghent_vault_culvert", "pos": MapData.GHENT_VAULT_CULVERT_POS},
		]
		for c: Dictionary in culverts:
			var cpos: Vector2 = Vector2(c["pos"])
			if get_player_local_pos().distance_to(cpos) <= 120.0:
				_active_culvert_id = str(c["id"])
				_vent_return_pos = cpos + Vector2(0.0, 28.0)
				return {"target_pos": cpos, "stand_pos": cpos + Vector2(0.0, 22.0), "kind": "vent_crawl"}
	return {}


func on_dragon_command(_origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> void:
	match _active_culvert_id:
		"ghent_culvert_gravensteen":
			culverts_unlocked["gravensteen"] = true
			GameState.set_meta("ghent_culvert_unlocked_gravensteen", true)
			Activities.toggle_gravensteen_drawbridge(self, true)
			enter_culvert_interior("gravensteen")
		"ghent_culvert_beguinage":
			culverts_unlocked["beguinage"] = true
			GameState.set_meta("ghent_culvert_unlocked_beguinage", true)
			Activities.claim_beguinage_culvert_stash(self)
			enter_culvert_interior("beguinage")
		"ghent_vault_culvert":
			culverts_unlocked["ghent_vault"] = true
			GameState.set_meta("ghent_culvert_unlocked_ghent_vault", true)
			Activities.unlock_vault_via_culvert(self)
			enter_culvert_interior("ghent_vault")
		_:
			sandbox_physics.ignite_at(self, target_pos, 58.0)
	_active_culvert_id = ""


func get_vent_crawl_duration() -> float:
	return 2.1


func get_vent_return_pos() -> Vector2:
	return _vent_return_pos


# ==============================================================================
# LIVESTOCK, DISTRICT BANNERS, CITIZEN DIALOGUE & HELPERS
# ==============================================================================

func _init_livestock() -> void:
	livestock.clear()
	var raw_lv: Array[Dictionary] = MapData.get_livestock()
	for i in range(raw_lv.size()):
		var src: Dictionary = raw_lv[i]
		livestock.append({
			"id": str(src["id"]),
			"kind": str(src["kind"]),
			"name": str(src["name"]),
			"tex": str(src.get("tex", "")),
			"pos": Vector2(src["pos"]),
			"dir": Vector2.RIGHT,
			"home_rect": Rect2(src["home_rect"]),
			"weight": float(src.get("weight", 1.0)),
			"carryable": bool(src.get("carryable", false)),
			"scared_t": 0.0,
			"wander_t": float(i) * 0.6,
			"moving": false,
			"phase": float(i) * 0.9,
			"carried": false,
		})


func _step_livestock(delta: float) -> void:
	for lv: Dictionary in livestock:
		var pos: Vector2 = Vector2(lv["pos"])
		if float(lv["scared_t"]) > 0.0:
			lv["scared_t"] = maxf(0.0, float(lv["scared_t"]) - delta)
			var spd: float = 120.0 if str(lv["kind"]) == "chicken" else 86.0
			var nd: Vector2 = Vector2(lv["dir"]).normalized()
			lv["pos"] = steer_and_move_actor(pos, nd, spd, delta, static_colliders, 8.0)
			lv["moving"] = true
			lv["phase"] = float(lv["phase"]) + delta * 8.0
			continue
		lv["wander_t"] = float(lv["wander_t"]) - delta
		if float(lv["wander_t"]) <= 0.0:
			lv["wander_t"] = randf_range(1.6, 3.8)
			var hr: Rect2 = lv["home_rect"]
			var goal: Vector2 = Vector2(randf_range(hr.position.x + 24.0, hr.end.x - 24.0), randf_range(hr.position.y + 24.0, hr.end.y - 24.0))
			lv["dir"] = (goal - pos).normalized() if goal.distance_to(pos) > 4.0 else Vector2.RIGHT
			lv["moving"] = randf() > 0.35
		if bool(lv["moving"]):
			var next_p: Vector2 = pos + Vector2(lv["dir"]) * 24.0 * delta
			if Rect2(lv["home_rect"]).grow(-12.0).has_point(next_p):
				lv["pos"] = next_p
				lv["phase"] = float(lv["phase"]) + delta * 3.5
			else:
				lv["moving"] = false


func _check_district_banner() -> void:
	if player == null or _district_banner_cd > 0.0:
		return
	var d: Dictionary = MapData.get_district_at(get_player_local_pos())
	var did: String = str(d.get("id", ""))
	if did != "" and did != current_district_id:
		current_district_id = did
		current_district_name = str(d.get("name", ""))
		_district_banner_cd = 2.6
		if ui != null and ui.border_banner != null and not ui.is_blocking_gameplay():
			ui.border_banner.show_banner(current_district_name.to_upper(), str(d.get("subtitle", "")), 1.85)


func _on_interact_citizen(idx: int) -> void:
	if idx < 0 or idx >= townsfolk_states.size() or ui == null:
		return
	var tf: Dictionary = townsfolk_states[idx]
	var bark: String = str(tf.get("bark", ""))
	if bark.is_empty():
		var bmap = tf.get("barks", {})
		if bmap is Dictionary:
			var slot: String = str(tf.get("slot_tag", "day"))
			var arr = bmap.get(slot, bmap.get("day", []))
			if arr is Array and not arr.is_empty():
				bark = str(arr[0])
	if bark.is_empty():
		return
	var portrait: String = "portrait_watchman.png" if str(tf.get("faction", "")) in ["watch", "inquisitor"] else "portrait_baker.png"
	ui.show_dialogue([{"speaker": str(tf["name"]), "portrait": portrait, "text": bark}])


func _on_exit_east_brabant() -> void:
	SoundManager.play_door()
	director.load_region("brabant_fens", {"spawn": Vector2(226.0, 708.0), "facing": Vector2.RIGHT})


func damage_player_in_pit(amt: int) -> void:
	if player == null or player.is_invulnerable():
		return
	GameState.boy_hp = maxi(0, GameState.boy_hp - amt)
	player.trigger_hurt_flash()
	SoundManager.play_hit()
	if director != null:
		director.trigger_camera_shake(5.5, 0.22)
	if ui != null:
		ui.refresh_hud()
	if GameState.boy_hp <= 0:
		pit_active = false
		pit_enemies.clear()
		pit_bolts.clear()
		GameState.boy_hp = GameState.boy_max_hp
		set_player_local_pos(Vector2(1344.0, 3490.0))
		if ui != null:
			ui.refresh_hud()
			if ui.border_banner != null:
				ui.border_banner.show_banner("KNOCKED OUT OF THE RING", "Promoter Gerrit hauled you to the edge.", 2.2)


func spawn_sparks(pos: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		var a: float = randf_range(0.0, TAU)
		combat_sparks.append({
			"pos": pos,
			"vel": Vector2(cos(a), sin(a)) * randf_range(40.0, 125.0),
			"t": 0.36,
			"max_t": 0.36,
			"col": col,
		})


func _spawn_sparks(pos: Vector2, col: Color, count: int) -> void:
	spawn_sparks(pos, col, count)


func _step_sparks(delta: float) -> void:
	for i in range(combat_sparks.size() - 1, -1, -1):
		var sp: Dictionary = combat_sparks[i]
		sp["t"] = float(sp["t"]) - delta
		sp["pos"] = Vector2(sp["pos"]) + Vector2(sp["vel"]) * delta
		if float(sp["t"]) <= 0.0:
			combat_sparks.remove_at(i)
