extends "res://scripts/regions/RegionBase.gd"

## Phase 5 Expanded Borderland Region: Meuse Toll-Bridge & Noble Crossroads (`meuse_crossroads`).
## Connects east of Old Heverlee along the King's Highroad toward Namur:
## 12 scheduled living citizens (tavern, smithy, market, pastures, manor, watch patrols),
## live RAGE horses & rolling merchant cargo wagon, stealable noble livestock & manor silver,
## explosive tallow/pitch barrels, and full HD-2D diorama rendering.

const MapData := preload("res://scripts/regions/MeuseCrossroadsMapData.gd")
const StageScript := preload("res://scripts/hd2d/MeuseCrossroadsHD2DStage.gd")
const LivingWorldRoutineHelperScript := preload("res://scripts/systems/LivingWorldRoutineHelper.gd")

const WORLD_SIZE := MapData.WORLD_SIZE
const BRIDGE_RECT := MapData.BRIDGE_RECT

var static_colliders: Array[Rect2] = []
var living_routines = null
var convoy_veh_ids: Array[int] = []
var hd2d_stage = null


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
	for spec: Dictionary in sandbox_specs:
		_spawn_sandbox_prop(spec)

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
