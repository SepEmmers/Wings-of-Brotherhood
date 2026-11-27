extends "res://scripts/regions/RegionBase.gd"

## Dedicated HD-2D Showcase Sandbox for the `wotb_rage` C++20 GDExtension Engine:
## - Central Reien Canal & Low-Parapet Bridge (Euphoria stumble, ledge-hang & splash)
## - West Cobble Drift Loop w/ Articulated Horse-Carts & Canal Barges ([E] Hijack, [C] Drift)
## - East Destructible Market Stalls, Fences & Explosive Powder Kegs
## - Weather & Time Bell-Post, Arena Reset Lever & Cross-Border Portal to Bruges City

const HD2DStageScript := preload("res://scripts/hd2d/RageProvingGroundsHD2DStage.gd")

const MAP_SIZE := Vector2(1920.0, 1280.0)
const CANAL_WATER_RECTS: Array[Rect2] = [
	Rect2(880, 0, 160, 560),
	Rect2(880, 680, 160, 600),
]
const BRIDGE_RECT := Rect2(860, 560, 200, 120)
const BELL_POST_POS := Vector2(736, 492)
const RESET_LEVER_POS := Vector2(736, 748)
const HITCH_POST_POS := Vector2(455, 586)

const BUILDING_COLLIDERS: Array[Rect2] = [
	Rect2(140, 110, 250, 130),
	Rect2(480, 110, 230, 130),
	Rect2(1170, 110, 250, 130),
	Rect2(1500, 110, 230, 130),
	# Canal barriers preventing walking off unbridged quay edges without ledge impulse
	Rect2(878, 0, 6, 560),
	Rect2(878, 680, 6, 600),
	Rect2(1036, 0, 6, 560),
	Rect2(1036, 680, 6, 600),
	# 4 Stone Wheel-Breaker Bollards for testing directional wheel/rail snaps
	Rect2(612, 512, 26, 26),
	Rect2(612, 706, 26, 26),
	Rect2(252, 736, 26, 26),
	Rect2(1106, 486, 26, 26),
]

const LANTERN_POSITIONS: Array[Vector2] = [
	Vector2(420, 520),
	Vector2(760, 520),
	Vector2(844, 550),
	Vector2(1076, 550),
	Vector2(1260, 480),
	Vector2(1560, 480),
	Vector2(1780, 550),
	Vector2(690, 905),
]

var static_colliders: Array[Rect2] = []
var townsfolk_states: Array[Dictionary] = []
var lanterns: Array[Vector2] = []
var hd2d_stage = null
var weather_cycle_idx: int = 0
var _weather_names := ["Sunlit Afternoon", "Coastal Sea Fog", "Heavy Rain (Slick Drift)", "Night Storm"]
var _reset_pulled: bool = false


func enter_region(opts: Dictionary = {}) -> void:
	static_colliders.assign(BUILDING_COLLIDERS)
	lanterns.assign(LANTERN_POSITIONS)
	_build_world_colliders()
	setup_water_layer(CANAL_WATER_RECTS, 32.0, -3, "EnvWaterLayer")
	_populate_npc_cast()
	_register_interactables_and_portals()

	if player != null:
		player.position = Vector2(opts.get("spawn", Vector2(520.0, 620.0)))
		player.facing = Vector2(opts.get("facing", Vector2.RIGHT))
		player.visible = true
	if director != null and director.camera != null and player != null:
		director.camera.position = player.position
		director.camera.reset_smoothing()

	if DisplayServer.get_name() != "headless":
		if hd2d_stage == null or not is_instance_valid(hd2d_stage):
			hd2d_stage = HD2DStageScript.new()
			add_child(hd2d_stage)
			hd2d_stage.setup(self, assets)
		hd2d_stage.on_region_enter(opts)
	sync_2d_canvas_for_hd2d(is_hd2d_stage_visible())


func init_sandbox_systems(region_id: String) -> void:
	super.init_sandbox_systems(region_id)
	_spawn_arena_vehicles_and_destructibles()


func _spawn_arena_vehicles_and_destructibles() -> void:
	if rage_bridge == null or not rage_bridge.is_native_active():
		return
	# 2 Nimble Pixel-Art Riding Horses (default ground mount!) + 1 Heavy Cargo Wagon + 2 Canal Barges
	var hid1: int = rage_bridge.spawn_vehicle(3, Vector2(455, 620), 0.0, "")
	rage_bridge.ensure_core().call("set_horse_hitched", hid1, true)
	rage_bridge.spawn_vehicle(3, Vector2(780, 665), 0.0, "")
	rage_bridge.spawn_vehicle(0, Vector2(280, 825), 0.0, "")
	rage_bridge.spawn_vehicle(2, Vector2(960, 390), PI * 0.5, "")
	rage_bridge.spawn_vehicle(2, Vector2(960, 890), -PI * 0.5, "")

	# Destructible Market Stalls, Fences, Crates & Powder Kegs along East Market Row
	for sx: float in [1160.0, 1290.0, 1420.0, 1550.0, 1340.0]:
		var sy := 530.0 if sx != 1340.0 else 730.0
		rage_bridge.spawn_destructible(0, Vector2(sx, sy), 95.0, false)
	for fx: float in [1130.0, 1220.0, 1310.0, 1460.0]:
		rage_bridge.spawn_destructible(2, Vector2(fx, 650.0), 70.0, false)
	for cx: float in [490.0, 620.0, 1250.0]:
		var cy := 525.0 if cx == 490.0 else 560.0
		rage_bridge.spawn_destructible(1, Vector2(cx, cy), 65.0, false)
	for kx: float in [1205.0, 1365.0, 1500.0, 1180.0]:
		var ky := 595.0 if kx != 1180.0 else 705.0
		rage_bridge.spawn_destructible(3, Vector2(kx, ky), 55.0, true)


func _populate_npc_cast() -> void:
	townsfolk_states.clear()
	var specs := [
		{"id": "pg_watch_1", "name": "Bridge Watchman", "tex": "npc_watchman_down_0.png", "pos": Vector2(920, 588), "dir": Vector2.LEFT, "home": Vector2(920, 588)},
		{"id": "pg_watch_2", "name": "Parapet Sentry", "tex": "npc_watchman_down_0.png", "pos": Vector2(996, 652), "dir": Vector2.RIGHT, "home": Vector2(996, 652)},
		{"id": "pg_watch_3", "name": "Quay Halberdier", "tex": "npc_church_hunter_0.png", "pos": Vector2(836, 496), "dir": Vector2.DOWN, "home": Vector2(836, 496)},
		{"id": "pg_watch_4", "name": "Gate Pikeman", "tex": "npc_church_hunter_0.png", "pos": Vector2(1078, 728), "dir": Vector2.UP, "home": Vector2(1078, 728)},
		{"id": "pg_merch_1", "name": "Stall Peddler", "tex": "npc_city_cooper_0.png", "pos": Vector2(1244, 560), "dir": Vector2.LEFT, "home": Vector2(1244, 560)},
		{"id": "pg_merch_2", "name": "Cloth Factor", "tex": "npc_city_burgher_0.png", "pos": Vector2(1394, 560), "dir": Vector2.DOWN, "home": Vector2(1394, 560)},
		{"id": "pg_cit_1", "name": "Market Porter", "tex": "npc_city_burgher_0.png", "pos": Vector2(630, 622), "dir": Vector2.RIGHT, "home": Vector2(630, 622)},
		{"id": "pg_cit_2", "name": "Carter Apprentice", "tex": "npc_city_cooper_0.png", "pos": Vector2(1484, 690), "dir": Vector2.LEFT, "home": Vector2(1484, 690)},
	]
	for s in specs:
		s["walk_phase"] = 0.0
		s["pause"] = 0.0
		s["hp"] = 3
		townsfolk_states.append(s)


func _build_world_colliders() -> void:
	if colliders != null and is_instance_valid(colliders):
		colliders.queue_free()
	colliders = StaticBody2D.new()
	add_child(colliders)
	for r: Rect2 in BUILDING_COLLIDERS:
		add_box_collider(colliders, r)
	add_box_collider(colliders, Rect2(-32, 0, 32, MAP_SIZE.y))
	add_box_collider(colliders, Rect2(MAP_SIZE.x, 0, 32, MAP_SIZE.y))
	add_box_collider(colliders, Rect2(0, -32, MAP_SIZE.x, 32))
	add_box_collider(colliders, Rect2(0, MAP_SIZE.y, MAP_SIZE.x, 32))
	setup_navigation_grid(Rect2(Vector2.ZERO, MAP_SIZE), static_colliders, 10.0, 24.0)


func _register_interactables_and_portals() -> void:
	interactables.clear()
	interactables.append({
		"id": "pg_weather_bell",
		"name": "Ring Weather Bell",
		"pos": BELL_POST_POS,
		"radius": 62.0,
		"callback": Callable(self, "cycle_weather"),
	})
	interactables.append({
		"id": "pg_reset_lever",
		"name": "Reset Stalls & Guards",
		"pos": RESET_LEVER_POS,
		"radius": 62.0,
		"callback": Callable(self, "reset_arena"),
	})
	clear_walk_portals()
	register_walk_portal(
		"proving_to_bruges",
		Rect2(1832, 550, 88, 140),
		Vector2.RIGHT,
		func():
			if director != null:
				director.load_region("bruges_city", {"spawn": Vector2(1440, 1940), "facing": Vector2.UP, "skip_intro": true}),
		"Walled Bruges",
		"Walled City of Bruges",
		"South Steenstraat Gate"
	)


func cycle_weather() -> void:
	weather_cycle_idx = (weather_cycle_idx + 1) % 4
	var hours := [14.0, 16.5, 17.5, 22.0]
	if rage_bridge != null:
		rage_bridge.set_weather_and_time(weather_cycle_idx, hours[weather_cycle_idx])
	SoundManager.play_chime()


func reset_arena() -> void:
	_reset_pulled = not _reset_pulled
	_populate_npc_cast()
	init_sandbox_systems("rage_proving_grounds")
	SoundManager.play_knot_cinch()


func step_region(delta: float) -> void:
	var t_now := float(assets.time_elapsed) if assets != null else 0.0
	for s: Dictionary in townsfolk_states:
		var id := str(s["id"])
		if rage_bridge != null and rage_bridge.is_actor_ragdolling(id):
			continue
		var home := Vector2(s["home"])
		var target := home + Vector2(sin(t_now * 0.65 + home.x) * 28.0, cos(t_now * 0.55 + home.y) * 14.0)
		var pos := Vector2(s["pos"])
		var dvec := target - pos
		if dvec.length() > 3.0 and int(s.get("hp", 3)) > 0:
			var mv := dvec.normalized()
			s["pos"] = pos + mv * 28.0 * delta
			s["dir"] = mv
			s["walk_phase"] = float(s.get("walk_phase", 0.0)) + delta * 4.5
		else:
			s["walk_phase"] = 0.0
	if hd2d_stage != null:
		hd2d_stage.step(delta, t_now)
	sync_2d_canvas_for_hd2d(is_hd2d_stage_visible())


func get_water_rects() -> Array[Rect2]:
	return CANAL_WATER_RECTS


func get_ambience_track() -> String:
	return "bruges_day"


func get_lighting_tint() -> Color:
	return Color(0.96, 0.94, 0.90)


func exit_region() -> void:
	if hd2d_stage != null and is_instance_valid(hd2d_stage):
		hd2d_stage.queue_free()
		hd2d_stage = null
