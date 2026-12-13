extends "res://scripts/regions/RegionBase.gd"

## Phase 5 Expanded Borderland Region: Meuse Toll-Bridge & Noble Crossroads (`meuse_crossroads`).
## Connects east of Old Heverlee along the King's Highroad toward Namur:
## 12 scheduled living citizens (tavern, smithy, market, pastures, manor, watch patrols),
## live RAGE horses & rolling merchant cargo wagon, stealable noble livestock & manor silver,
## explosive tallow/pitch barrels, and full HD-2D diorama rendering.

const MapData := preload("res://scripts/regions/MeuseCrossroadsMapData.gd")
const StageScript := preload("res://scripts/hd2d/MeuseCrossroadsHD2DStage.gd")
const LivingWorldRoutineHelperScript := preload("res://scripts/systems/LivingWorldRoutineHelper.gd")
const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")
const MeuseBuilderScript := preload("res://scripts/hd2d/MeuseCrossroadsHD2DBuilder.gd")
const HD2DLibScript := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const WORLD_SIZE := MapData.WORLD_SIZE
const BRIDGE_RECT := MapData.BRIDGE_RECT
const CAPER_BULL_POS := Vector2(1684.0, 1020.0)
const CAPER_LATCH_POS := Vector2(1702.0, 916.0)
const CAPER_BRIDGE_CLEAR_X := 940.0

var static_colliders: Array[Rect2] = []
var living_routines = null
var convoy_veh_ids: Array[int] = []
var hd2d_stage = null
var _bull_gate_bar_3d: Node3D = null
var _bull_glow_3d: MeshInstance3D = null
var _bull_caper_3d_root: Node3D = null
var _bull_caper_2d: Node2D = null
var _bull_warn_cd: float = 0.0


func _ready() -> void:
	colliders = StaticBody2D.new()
	add_child(colliders)
	static_colliders = MapData.get_static_colliders()
	# Thin cliff-edge colliders along the +1.4m Manor Terrace rim (leaving Manor & Barn staircases wide open)
	static_colliders.append_array([
		Rect2(1414.0, 0.0, 12.0, 576.0),      # West cliff rim facing river valley
		Rect2(1420.0, 570.0, 394.0, 12.0),    # South cliff rim west of Stone Staircase
		Rect2(1914.0, 570.0, 132.0, 12.0),    # South cliff rim between Stone Staircase & Barn Timber Steps
		Rect2(2122.0, 570.0, 278.0, 12.0),    # South cliff rim east of Barn Timber Steps
	])
	if open_world_mounted:
		static_colliders = _subtract_collider_openings(static_colliders, [Rect2(-24.0, 680.0, 80.0, 144.0)])
	for crect: Rect2 in static_colliders:
		add_box_collider(colliders, crect)
	setup_navigation_grid(Rect2(Vector2.ZERO, WORLD_SIZE), static_colliders, 10.0, 20.0)

	setup_static_ground_chunks(Rect2(Vector2.ZERO, WORLD_SIZE), _draw_static_ground_2d, 720, -3, false)
	setup_water_layer(MapData.MEUSE_WATER_RECTS, 32.0, -3)

	clear_walk_portals()
	register_walk_portal(
		"meuse_to_heverlee",
		MapData.WEST_PORTAL_RECT,
		Vector2.LEFT,
		_on_exit_west_heverlee,
		"Old Heverlee Woods",
		"OLD HEVERLEE",
		"Woodland Road to Louvain"
	)
	if not walk_portals.is_empty():
		walk_portals[walk_portals.size() - 1]["is_open_world_portal"] = true

	_build_interactables()
	hd2d_stage = StageScript.new()
	add_child(hd2d_stage)
	if open_world_mounted and director != null and director.get("hd2d_world_host") != null:
		var wh: Node = director.get("hd2d_world_host")
		var atlas := preload("res://scripts/world/WorldAtlasData.gd")
		var meta: Dictionary = atlas.get_region_meta("meuse_crossroads")
		hd2d_stage.configure_as_world_chunk(
			wh, "meuse_crossroads", world_offset,
			float(meta.get("px_per_m", 36.0)),
			Vector2(meta.get("local_origin_2d", Vector2(1200.0, 800.0))),
			atlas.get_chunk_root_3d_pos("meuse_crossroads"),
			1.0
		)
		hd2d_stage.setup(self, assets)
		wh.register_chunk("meuse_crossroads", self, hd2d_stage)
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


func _build_interactables() -> void:
	interactables = [
		{"id": "mc_innkeeper", "citizen_id": "innkeeper_hendrick", "name": "Talk to Innkeeper Hendrick", "pos": Vector2(454.0, 580.0), "radius": 68.0, "callback": _on_talk_innkeeper},
		{"id": "mc_smith", "citizen_id": "smith_godefroid", "name": "Talk to Smith Godefroid", "pos": Vector2(464.0, 904.0), "radius": 68.0, "callback": _on_talk_smith},
		{"id": "mc_toll_captain", "citizen_id": "toll_captain_boudewijn", "name": "Talk to Toll-Captain Boudewijn", "pos": Vector2(1020.0, 720.0), "radius": 72.0, "callback": _on_talk_toll_captain},
		{"id": "mc_namur_sign", "name": "Read Namur Highroad Milestone", "pos": MapData.NAMUR_SIGN_POS, "radius": 70.0, "callback": _on_read_namur_sign},
		{"id": "mc_paddock_latch", "name": "Unbolt Noble Pasture Paddock Latch", "pos": CAPER_LATCH_POS, "radius": 76.0, "callback": _on_open_paddock_latch},
	]


func get_interactable_pos(item: Dictionary) -> Vector2:
	var cid: String = str(item.get("citizen_id", ""))
	if cid != "" and living_routines != null:
		for c: Dictionary in living_routines.citizens:
			if str(c.get("id", "")) == cid:
				return Vector2(c.get("pos", item["pos"]))
	return Vector2(item.get("pos", Vector2.ZERO))


func enter_region(opts: Dictionary = {}) -> void:
	portal_cooldown = 0.85
	GameState.active_perspective = "boy"
	GameState.book2_started = true
	if GameState.has_method("unlock_realm_node"):
		GameState.unlock_realm_node("meuse_crossroads")

	var spawn: Vector2 = opts.get("spawn", MapData.WEST_ARRIVAL_SPAWN)
	set_player_local_pos(spawn)
	player.facing = opts.get("facing", Vector2.RIGHT)
	player.visible = true
	player.cutscene_hidden = false
	player.can_move = true
	player.set_carry_prop("", "")

	if director != null and director.camera != null:
		if not open_world_mounted:
			director.camera.limit_left = 0
			director.camera.limit_top = 0
			director.camera.limit_right = int(WORLD_SIZE.x)
			director.camera.limit_bottom = int(WORLD_SIZE.y)
		director.camera.position = player.position

	living_routines = LivingWorldRoutineHelperScript.new()
	living_routines.setup(self, MapData.get_scheduled_citizens())

	if ui != null:
		ui.set_hud_visible(true)
		ui.set_flight_hud_mode(false)
		ui.update_world_map_state("meuse_crossroads", get_player_local_pos())
		ui.refresh_hud()
	SoundManager.set_ambience(get_ambience_track())
	if hd2d_stage != null:
		hd2d_stage.on_region_enter(opts)
	if bool(opts.get("start_bull_caper", false)) and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) < 1:
			GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL, 1)
		if ui != null:
			ui.show_dialogue(WorldCaperDirectorScript.get_prize_bull_dialogue("hook"))


func exit_region() -> void:
	if hd2d_stage != null:
		hd2d_stage.on_region_exit()


func _spawn_sandbox_prop(spec: Dictionary) -> void:
	if sandbox_physics == null:
		return
	if sandbox_physics.has_method("register_prop"):
		sandbox_physics.call("register_prop", spec)
	elif sandbox_physics.has_method("spawn_prop"):
		sandbox_physics.spawn_prop(spec)


func init_sandbox_systems(region_id: String) -> void:
	super.init_sandbox_systems(region_id)
	if living_routines == null:
		living_routines = LivingWorldRoutineHelperScript.new()
		living_routines.setup(self, MapData.get_scheduled_citizens())
	else:
		living_routines.register_with_crime(self)

	# Stealable Noble Livestock, Shiny Manor Terrace Loot, and Explosive Barrels / Hay
	var sandbox_specs: Array[Dictionary] = [
		{"id": "mc_cow_1", "kind": "livestock", "animal_kind": "cow", "name": "Flemish Dairy Cow", "tex": "animal_cow_0.png", "pos": Vector2(1612.0, 1018.0), "weight": 1.9, "flammable": false, "owner_faction": "watch", "owner_id": "bailiff_vandalen"},
		{"id": "mc_cow_2", "kind": "livestock", "animal_kind": "cow", "name": "Flemish Dairy Cow", "tex": "animal_cow_0.png", "pos": Vector2(1748.0, 1072.0), "weight": 1.9, "flammable": false, "owner_faction": "watch", "owner_id": "bailiff_vandalen"},
		{"id": "mc_sheep_1", "kind": "livestock", "animal_kind": "sheep", "name": "Brabant Ewe", "tex": "animal_sheep_0.png", "pos": Vector2(1990.0, 1010.0), "weight": 1.4, "flammable": false, "owner_faction": "watch", "owner_id": "bailiff_vandalen"},
		{"id": "mc_sheep_2", "kind": "livestock", "animal_kind": "sheep", "name": "Brabant Ewe", "tex": "animal_sheep_0.png", "pos": Vector2(2110.0, 1068.0), "weight": 1.4, "flammable": false, "owner_faction": "watch", "owner_id": "bailiff_vandalen"},
		{"id": "mc_pig_1", "kind": "livestock", "animal_kind": "pig", "name": "Flemish Hog", "tex": "animal_pig_0.png", "pos": Vector2(2045.0, 972.0), "weight": 1.5, "flammable": false, "owner_faction": "watch", "owner_id": "bailiff_vandalen"},
		{"id": "mc_chalice", "kind": "shiny", "name": "Van Dalen Gilded Chalice", "tex": "prop_sarcophagus_chalice.png", "pos": Vector2(1810.0, 514.0), "weight": 0.65, "flammable": false, "shiny_value": 140, "owner_faction": "watch", "owner_id": "bailiff_vandalen", "tint": Color(1.0, 0.90, 0.42)},
		{"id": "mc_candelabra", "kind": "shiny", "name": "Silver Manor Candelabra", "tex": "prop_altar_candle.png", "pos": Vector2(1902.0, 514.0), "weight": 0.75, "flammable": false, "shiny_value": 110, "owner_faction": "watch", "owner_id": "bailiff_vandalen", "tint": Color(0.92, 0.96, 1.0)},
		{"id": "mc_tallow_w", "kind": "oil_keg", "name": "Bridge Tallow Barrel", "tex": "prop_barrel.png", "pos": Vector2(986.0, 692.0), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(0.98, 0.70, 0.34)},
		{"id": "mc_oil_e", "kind": "oil_keg", "name": "Tollhouse Lamp-Oil Cask", "tex": "prop_barrel.png", "pos": Vector2(1344.0, 692.0), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(0.98, 0.64, 0.32)},
		{"id": "mc_forge_keg", "kind": "powder_keg", "name": "Smithy Pitch Barrel", "tex": "prop_barrel.png", "pos": Vector2(526.0, 916.0), "weight": 1.35, "flammable": true, "explosive": true, "tint": Color(1.0, 0.54, 0.38)},
		{"id": "mc_hay_bridge", "kind": "hay_bale", "name": "Dry Bridge Hay Bale", "tex": "prop_hay_bale.png", "pos": Vector2(952.0, 796.0), "weight": 1.0, "flammable": true},
		{"id": "mc_hay_smithy", "kind": "hay_bale", "name": "Wheelwright Hay Bale", "tex": "prop_hay_bale.png", "pos": Vector2(362.0, 892.0), "weight": 1.0, "flammable": true},
	]
	if GameState.post_leuven_flipped and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		sandbox_specs.append({
			"id": "mc_prize_bull", "kind": "livestock", "animal_kind": "cow",
			"name": "Lord Van Dalen's Prize Bull", "tex": "animal_cow_0.png",
			"pos": CAPER_BULL_POS, "weight": 2.0, "flammable": false,
			"owner_faction": "watch", "owner_id": "bailiff_vandalen",
			"tint": Color(1.0, 0.92, 0.68),
		})
	for spec: Dictionary in sandbox_specs:
		_spawn_sandbox_prop(spec)
	_ensure_bull_caper_visuals()

	# Spawn live RAGE horses, passing Merchant Cargo Wagon, and destructible roadside props
	convoy_veh_ids.clear()
	if rage_bridge != null and rage_bridge.is_native_active():
		rage_bridge.spawn_vehicle(3, Vector2(310.0, 620.0), 0.0, "")
		rage_bridge.spawn_vehicle(3, Vector2(2010.0, 556.0), PI, "watch")
		var wagon_id: int = rage_bridge.spawn_vehicle(0, Vector2(760.0, 752.0), 0.0, "merchant")
		if wagon_id >= 0:
			convoy_veh_ids.append(wagon_id)
		rage_bridge.spawn_destructible(1, Vector2(944.0, 682.0), 95.0, false)
		rage_bridge.spawn_destructible(2, Vector2(1372.0, 818.0), 85.0, false)


func step_region(delta: float) -> void:
	step_water_layer()
	if living_routines != null:
		living_routines.step(self, delta, GameState.get("world_clock"))
	_step_convoy_wagons()
	_step_prize_bull_caper(delta)

	if director != null and director.camera != null and player != null:
		director.camera.position = director.camera.position.lerp(player.position, minf(1.0, delta * 8.0))
	if hd2d_stage != null:
		hd2d_stage.step(delta, assets.time_elapsed)
	if not is_hd2d_stage_visible():
		queue_redraw()


func _step_convoy_wagons() -> void:
	if convoy_veh_ids.is_empty() or rage_bridge == null or not rage_bridge.is_native_active():
		return
	var core: RefCounted = rage_bridge.ensure_core()
	if core == null:
		return
	var vsnap: PackedFloat32Array = rage_bridge.get_vehicles_snapshot()
	var stride := 20
	var count: int = vsnap.size() / stride
	for vi in range(count):
		var vb: int = vi * stride
		var vid: int = int(vsnap[vb])
		if not convoy_veh_ids.has(vid) or vid == rage_bridge.driving_vehicle_id:
			continue
		var driver: int = int(vsnap[vb + 16])
		var bounce: float = vsnap[vb + 14]
		var pmask: int = int(vsnap[vb + 15])
		if driver != -1 or bounce > 0.15 or (pmask & 15) != 15:
			continue
		var wpos := Vector2(vsnap[vb + 2], vsnap[vb + 3])
		var whdg: float = vsnap[vb + 4]
		if absf(wpos.y - 752.0) > 105.0 or wpos.x < 160.0 or wpos.x > 2140.0:
			core.call("set_vehicle_controls", vid, -1, 0.0, 0.0, true)
			continue
		var target_hdg: float = clampf((752.0 - wpos.y) * 0.015, -0.35, 0.35)
		var steer: float = clampf(wrapf(target_hdg - whdg, -PI, PI) * 1.4, -0.65, 0.65)
		core.call("set_vehicle_controls", vid, -1, 0.36, steer, false)


func handle_region_input(event: InputEvent) -> bool:
	if hd2d_stage != null and hd2d_stage.handle_input(event):
		return true
	return false


func get_ambience_track() -> String:
	return "outskirts"


func get_lighting_tint() -> Color:
	return Color(0.98, 0.96, 0.90)


func get_surface_at(pos: Vector2) -> String:
	if MapData.BRIDGE_RECT.has_point(pos):
		return "stone"
	for rd: Rect2 in MapData.ROAD_SEGMENTS:
		if rd.has_point(pos):
			return "dirt"
	return "grass"


func get_bridge_rects() -> Array[Rect2]:
	return [MapData.BRIDGE_RECT]


func get_water_rects() -> Array[Rect2]:
	return MapData.MEUSE_WATER_RECTS.duplicate()


func uses_standard_player_movement() -> bool:
	return true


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


func _on_exit_west_heverlee() -> void:
	if director != null:
		director.load_region("old_heverlee", {
			"spawn": Vector2(2064.0, 1084.0),
			"facing": Vector2.LEFT,
			"hatched_state": true,
			"skip_intro": true,
		})


func _on_talk_innkeeper() -> void:
	if ui == null:
		return
	if GameState.post_leuven_flipped and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) == 0:
			GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL, 1)
			ui.show_dialogue(WorldCaperDirectorScript.get_prize_bull_dialogue("hook"))
			return
	ui.show_dialogue([
		{"speaker": "Innkeeper Hendrick", "portrait": "portrait_hendrick.png", "text": "Welcome to The Gilded Boar, lad—last warm hearth before Van Dalen's toll-men skin your purse on the bridge."},
		{"speaker": "Innkeeper Hendrick", "portrait": "portrait_hendrick.png", "text": "That bay gelding hitched by the west wall? His drover drank away his saddle-debt last fortnight. Ride him if your boots are tired."},
	])


func _on_talk_smith() -> void:
	if ui == null:
		return
	ui.show_dialogue([
		{"speaker": "Smith Godefroid", "portrait": "portrait_baker.png", "text": "Mind the pitch barrels near my forge, boy—one stray spark and we'll repaint the Meuse bridge in soot."},
		{"speaker": "Smith Godefroid", "portrait": "portrait_baker.png", "text": "If you cross east, steer clear of Lord Van Dalen's terrace. His bailiff polishes that gilded chalice like it's a crown jewel."},
	])


func _on_talk_toll_captain() -> void:
	if ui == null:
		return
	ui.show_dialogue([
		{"speaker": "Toll-Captain Boudewijn", "portrait": "portrait_watchman.png", "text": "Foot traffic crosses free by Brabant charter—cartwheels and livestock pay Lord Van Dalen's silver."},
		{"speaker": "Toll-Captain Boudewijn", "portrait": "portrait_watchman.png", "text": "And keep your hands off the dairy herd past the east lane. Shepherdess Mieke swears the south-west pasture gate keeps swinging open on its own."},
	])


func _on_read_namur_sign() -> void:
	if ui == null:
		return
	ui.show_dialogue([
		{"speaker": "Carved Highroad Milestone", "portrait": "portrait_narrator.png", "text": "KING'S HIGHROAD — EAST FIVE LEAGUES TO NAMUR CLIFF-CITADEL & THE ARDENNES MARCHES. WEST TO OLD HEVERLEE & LOUVAIN."},
	])


# ---------------------------------------------------------------------------
# Lightweight 2D Canvas Fallback (HD-2D is primary; 2D uses fast static chunks)
# ---------------------------------------------------------------------------

func _draw_static_ground_2d(canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0.29, 0.42, 0.24))
	for rd: Rect2 in MapData.ROAD_SEGMENTS:
		canvas.draw_rect(rd, Color(0.56, 0.48, 0.36))
	canvas.draw_rect(MapData.BRIDGE_RECT, Color(0.58, 0.56, 0.52))
	canvas.draw_rect(Rect2(1036.0, 668.0, 268.0, 12.0), Color(0.42, 0.40, 0.38))
	canvas.draw_rect(Rect2(1036.0, 820.0, 268.0, 12.0), Color(0.42, 0.40, 0.38))
	for p: Dictionary in MapData.get_pastures():
		canvas.draw_rect(Rect2(p["rect"]), Color(0.32, 0.46, 0.25))
		for fr in p["fences"]:
			if fr is Rect2:
				canvas.draw_rect(fr, Color(0.44, 0.30, 0.18))


func _draw() -> void:
	if is_hd2d_stage_visible() or assets == null:
		return
	var cam: Rect2 = get_camera_rect(180.0)
	var font: Font = ThemeDB.fallback_font
	for b: Dictionary in MapData.get_buildings():
		var r: Rect2 = b["rect"]
		if cam.intersects(r):
			assets.draw_sprite_building(self, r, str(b["tex"]), str(b["name"]), font)
	for tp: Vector2 in MapData.get_tree_positions():
		if cam.has_point(tp):
			draw_circle(tp + Vector2(0.0, 8.0), 16.0, Color(0.10, 0.14, 0.08, 0.35))
			draw_circle(tp, 20.0, Color(0.22, 0.40, 0.20))
	if living_routines != null:
		living_routines.draw_2d(self, assets)
	draw_interact_bubble_if_active(font)


func is_interactable_active(id: String) -> bool:
	if id == "mc_paddock_latch":
		return GameState.post_leuven_flipped and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL) and GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) < 2
	return true


func on_rope_cast_hit(tip_pos: Vector2, _knot_id: String) -> void:
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		return
	var local_tip := to_local_2d(tip_pos)
	if local_tip.distance_to(CAPER_LATCH_POS) <= 95.0 and GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) < 2:
		_on_open_paddock_latch()


func find_dragon_command_target(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> Dictionary:
	if GameState.post_leuven_flipped and not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		var ppos := get_player_local_pos() if player != null else origin
		if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) < 2 and (origin.distance_to(CAPER_LATCH_POS) <= 105.0 or ppos.distance_to(CAPER_LATCH_POS) <= 105.0 or target_pos.distance_to(CAPER_LATCH_POS) <= 95.0):
			return {"kind": "ember_puff", "target_pos": CAPER_LATCH_POS, "stand_pos": CAPER_LATCH_POS + Vector2(0.0, -28.0)}
	return {}


func on_dragon_command(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> bool:
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		return false
	if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) < 2 and (origin.distance_to(CAPER_LATCH_POS) <= 105.0 or target_pos.distance_to(CAPER_LATCH_POS) <= 95.0):
		_on_open_paddock_latch()
		return true
	return false


func _on_open_paddock_latch() -> void:
	var cid := WorldCaperDirectorScript.CAPER_PRIZE_BULL
	if GameState.is_caper_complete(cid) or GameState.get_caper_stage(cid) >= 2:
		return
	GameState.set_caper_stage(cid, 2)
	SoundManager.play_cage_break()
	SoundManager.play_chime()
	if organic_crime != null:
		organic_crime.report_crime(self, "theft", CAPER_LATCH_POS, "bailiff_vandalen", 18.0)
	if ui != null:
		ui.show_dialogue(WorldCaperDirectorScript.get_prize_bull_dialogue("latch_open"))
		ui.refresh_hud()


func _ensure_bull_caper_visuals() -> void:
	if _bull_caper_2d == null or not is_instance_valid(_bull_caper_2d):
		_bull_caper_2d = Node2D.new()
		_bull_caper_2d.name = "BullCaper2D"
		_bull_caper_2d.z_index = 9
		_bull_caper_2d.draw.connect(_draw_bull_caper_2d)
		add_child(_bull_caper_2d)
	if hd2d_stage == null or hd2d_stage.get("world_3d") == null:
		return
	var w3d: Node3D = hd2d_stage.get("world_3d")
	if _bull_caper_3d_root != null and is_instance_valid(_bull_caper_3d_root) and _bull_caper_3d_root.get_parent() == w3d:
		return
	_bull_caper_3d_root = Node3D.new()
	_bull_caper_3d_root.name = "BullCaper3D"
	w3d.add_child(_bull_caper_3d_root)

	_bull_gate_bar_3d = Node3D.new()
	_bull_gate_bar_3d.position = MeuseBuilderScript.to_3d(Vector2(1662.0, 916.0), MeuseBuilderScript.ground_y_at(CAPER_LATCH_POS))
	_bull_caper_3d_root.add_child(_bull_gate_bar_3d)
	var bar_mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 0.72, 0.14)
	bar_mi.mesh = bm
	bar_mi.position = Vector3(1.1, 0.44, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.46, 0.30, 0.16)
	bar_mi.material_override = bmat
	_bull_gate_bar_3d.add_child(bar_mi)

	_bull_glow_3d = HD2DLibScript.make_glow_bulb(Vector3.ZERO, 0.22, Color(1.0, 0.84, 0.30), 1.7)
	_bull_caper_3d_root.add_child(_bull_glow_3d)


func _step_prize_bull_caper(delta: float) -> void:
	_bull_warn_cd = maxf(0.0, _bull_warn_cd - delta)
	var cid := WorldCaperDirectorScript.CAPER_PRIZE_BULL
	if not GameState.post_leuven_flipped or GameState.is_caper_complete(cid):
		if _bull_caper_3d_root != null and is_instance_valid(_bull_caper_3d_root):
			_bull_caper_3d_root.visible = false
		if _bull_caper_2d != null and is_instance_valid(_bull_caper_2d):
			_bull_caper_2d.visible = false
		return
	var cst := GameState.get_caper_stage(cid)
	var p_loc := get_player_local_pos()
	if cst == 0 and p_loc.x >= 1450.0:
		GameState.set_caper_stage(cid, 1)
		cst = 1
	if sandbox_physics != null:
		var bull := sandbox_physics.find_prop("mc_prize_bull")
		if not bull.is_empty():
			if bool(bull.get("detonated", false)):
				_complete_prize_bull_caper("airlift", true)
				return
			if cst < 2 and sandbox_physics.carried_prop_id == "mc_prize_bull":
				sandbox_physics.carried_prop_id = ""
				bull["carried"] = false
				bull["pos"] = CAPER_BULL_POS
				if player != null:
					player.set_carry_prop("", "")
				if _bull_warn_cd <= 0.0 and ui != null:
					_bull_warn_cd = 3.5
					ui.show_dialogue([
						{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": "Pasture paddock gate is latched tight! Unbolt or yank the north gate latch first, or let a bigger dragon airlift him straight over the fence."}
					])
			var bpos := p_loc if sandbox_physics.carried_prop_id == "mc_prize_bull" else Vector2(bull.get("pos", CAPER_BULL_POS))
			if cst >= 2 and bpos.x <= CAPER_BRIDGE_CLEAR_X:
				_complete_prize_bull_caper("bridge_tow", false)
				return
			if _bull_glow_3d != null:
				_bull_glow_3d.visible = true
				_bull_glow_3d.position = MeuseBuilderScript.to_3d(bpos, MeuseBuilderScript.ground_y_at(bpos) + 0.72)
	if _bull_caper_3d_root != null and is_instance_valid(_bull_caper_3d_root):
		_bull_caper_3d_root.visible = is_hd2d_stage_visible()
		if _bull_gate_bar_3d != null:
			var target_ang := -1.35 if cst >= 2 else 0.0
			_bull_gate_bar_3d.rotation.y = lerpf(_bull_gate_bar_3d.rotation.y, target_ang, minf(1.0, delta * 6.0))
	if _bull_caper_2d != null and is_instance_valid(_bull_caper_2d):
		_bull_caper_2d.visible = not is_hd2d_stage_visible()
		if _bull_caper_2d.visible:
			_bull_caper_2d.queue_redraw()


func _complete_prize_bull_caper(approach: String, cow_already_added: bool) -> void:
	var cid := WorldCaperDirectorScript.CAPER_PRIZE_BULL
	if GameState.is_caper_complete(cid):
		return
	if sandbox_physics != null:
		var bull := sandbox_physics.find_prop("mc_prize_bull")
		if not bull.is_empty():
			bull["detonated"] = true
			bull["carried"] = false
		if sandbox_physics.carried_prop_id == "mc_prize_bull":
			sandbox_physics.carried_prop_id = ""
			if player != null:
				player.set_carry_prop("", "")
	var livestock_arg := "" if cow_already_added else "cow"
	WorldCaperDirectorScript.award_caper_completion(cid, approach, livestock_arg)
	SoundManager.play_chime()
	SoundManager.play_dragon_purr()
	if ui != null:
		var beat := "complete_airlift" if approach == "airlift" else "complete"
		ui.show_dialogue(WorldCaperDirectorScript.get_prize_bull_dialogue(beat))
		ui.refresh_hud()


func _draw_bull_caper_2d() -> void:
	if _bull_caper_2d == null or not GameState.post_leuven_flipped or GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		return
	var open := GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) >= 2
	if open:
		_bull_caper_2d.draw_line(Vector2(1660.0, 916.0), Vector2(1660.0, 848.0), Color(0.56, 0.36, 0.18), 5.0)
	else:
		_bull_caper_2d.draw_line(Vector2(1660.0, 916.0), Vector2(1744.0, 916.0), Color(0.56, 0.36, 0.18), 5.0)
		_bull_caper_2d.draw_circle(CAPER_LATCH_POS, 7.0, Color(0.95, 0.78, 0.28))
