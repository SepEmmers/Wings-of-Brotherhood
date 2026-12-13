class_name BorderlandConnectorLayer
extends Node2D

## Octopath-Style Stepped 3D Open-World Terrace Mesh, Carved Stone Staircases & Timber Steps,
## Elevated Gorge Plank Bridges, Animated White-Foam Waterfall Curtains, Swaying MultiMesh
## Foliage & Layered Pixel-Art Pines/Oaks, Cliff-Edge 2D Colliders, Diegetic Story Toll-Chain
## Barrier (Book I Bruges-Ghent C3), and Region-Exclusive Distant Landmark HLOD Silhouettes.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Drawbridge3D := preload("res://scripts/hd2d/HD2DFlemishDrawbridge.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const TerrainHeight := preload("res://scripts/world/WorldTerrainHeight.gd")
const TerraceField := preload("res://scripts/world/WorldTerraceField.gd")
const TerraceMesh := preload("res://scripts/hd2d/HD2DTerraceMeshBuilder.gd")
const FoliageScatter := preload("res://scripts/hd2d/HD2DFoliageScatter.gd")
const BrugesCanalBasin := preload("res://scripts/hd2d/HD2DBrugesCanalBasin.gd")

const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_SLATE := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"

const C3_TOLL_BARRIER_RECT := Rect2(4048.0, 4328.0, 36.0, 144.0)
const WAYSIDE_INTERACT_RADIUS: float = 138.0
const WAYSIDE_PROXIMITY_LIGHT_RADIUS: float = 520.0

var water_collider_body: StaticBody2D = null
var cliff_collider_body: StaticBody2D = null
var c3_toll_gate_body: StaticBody2D = null
var _c3_toll_3d_node: Node3D = null
var _hlod_nodes: Dictionary = {}
var _windmill_sail_hubs: Array[Node3D] = []
var _warm_glow_mat: StandardMaterial3D = null
var _anim_t: float = 0.0
var _built_2d: bool = false
var _director_ref: Node = null
var _wayside_stops: Dictionary = {}
var _active_wayside_id: String = ""


func set_director(director_ref: Node) -> void:
	_director_ref = director_ref


func setup_2d() -> void:
	if _built_2d:
		sync_story_gates()
		return
	_built_2d = true
	z_index = -5
	_build_2d_colliders()
	sync_story_gates()
	queue_redraw()


func _build_2d_colliders() -> void:
	water_collider_body = StaticBody2D.new()
	water_collider_body.name = "ConnectorWaterColliders"
	add_child(water_collider_body)

	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var waters: Array = conn.get("water_rects", [])
		for wr_var in waters:
			var wr: Rect2 = Rect2(wr_var)
			_add_box_shape(water_collider_body, wr)

	c3_toll_gate_body = StaticBody2D.new()
	c3_toll_gate_body.name = "C3Book1TollGate"
	add_child(c3_toll_gate_body)
	_add_box_shape(c3_toll_gate_body, C3_TOLL_BARRIER_RECT)

	# Build merged cliff-edge 2D colliders strictly outside all regions, roads, stairs & bridges
	cliff_collider_body = StaticBody2D.new()
	cliff_collider_body.name = "CliffEdgeColliders"
	add_child(cliff_collider_body)

	var region_safe: Array[Rect2] = []
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		region_safe.append(Atlas.get_region_rect(rid).grow(72.0))

	var road_safe: Array[Rect2] = []
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		for rd_var in conn.get("roads", []):
			road_safe.append(Rect2(rd_var).grow(56.0))
		for br_var in conn.get("bridge_rects", []):
			road_safe.append(Rect2(br_var).grow(56.0))
	# Outskirts <-> Sanctuary west cliff staircase gate opening & Bruges C1 South Gate Barge Jetty
	road_safe.append(Rect2(5140.0, 1120.0, 260.0, 280.0))
	road_safe.append(Rect2(1210.0, 2150.0, 200.0, 80.0))

	var walkable_mask_fn := func(p2d: Vector2) -> bool:
		if TerraceField.is_on_stair_or_ramp(p2d):
			return true
		for r: Rect2 in region_safe:
			if r.has_point(p2d):
				return true
		for rd: Rect2 in road_safe:
			if rd.has_point(p2d):
				return true
		return false

	TerraceMesh.build_cliff_edge_colliders_2d(
		cliff_collider_body,
		Atlas.OVERWORLD_BOUNDS,
		108.0,
		Callable(TerraceField, "sample_tier_index"),
		walkable_mask_fn
	)


func _add_box_shape(body: StaticBody2D, rect: Rect2) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = rect.size
	cs.shape = sh
	cs.position = rect.get_center()
	body.add_child(cs)


func is_c3_toll_locked() -> bool:
	return not GameState.book2_started and not GameState.free_travel_unlocked


func sync_story_gates() -> void:
	var locked: bool = is_c3_toll_locked()
	if c3_toll_gate_body != null and is_instance_valid(c3_toll_gate_body):
		c3_toll_gate_body.collision_layer = 1 if locked else 0
		c3_toll_gate_body.collision_mask = 1 if locked else 0
	if _c3_toll_3d_node != null and is_instance_valid(_c3_toll_3d_node):
		_c3_toll_3d_node.visible = locked
	queue_redraw()


func get_c3_toll_prompt_pos() -> Vector2:
	return C3_TOLL_BARRIER_RECT.get_center()


func set_hlod_region_visible(rid: String, vis: bool) -> void:
	if _hlod_nodes.has(rid):
		var n: Node3D = _hlod_nodes[rid]
		if n != null and is_instance_valid(n):
			n.visible = vis


func get_hlod_node(rid: String) -> Node3D:
	if _hlod_nodes.has(rid):
		return _hlod_nodes[rid] as Node3D
	return null


func _draw() -> void:
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var r: Rect2 = Rect2(conn["rect"])
		var biome: String = str(conn.get("biome", "coastal_meadow"))
		draw_rect(r, _biome_ground_color_2d(biome))

		for wr_var in conn.get("water_rects", []):
			draw_rect(Rect2(wr_var), Color(0.16, 0.34, 0.48))

		for rd_var in conn.get("roads", []):
			var rd: Rect2 = Rect2(rd_var)
			var road_col := Color(0.46, 0.42, 0.36) if biome in ["moat_canal", "canal_dike"] else Color(0.49, 0.40, 0.28)
			draw_rect(rd, road_col)
			draw_rect(rd, Color(0.28, 0.22, 0.16, 0.45), false, 2.0)

		for br_var in conn.get("bridge_rects", []):
			var br: Rect2 = Rect2(br_var)
			draw_rect(br, Color(0.54, 0.43, 0.30))
			draw_rect(br, Color(0.24, 0.18, 0.12), false, 3.0)

	if is_c3_toll_locked():
		draw_rect(C3_TOLL_BARRIER_RECT, Color(0.48, 0.22, 0.14))
		draw_rect(C3_TOLL_BARRIER_RECT, Color(0.88, 0.68, 0.30), false, 3.0)

	# Lightweight 2D fallback warm glow ring for active or lit wayside stops
	for sid: String in _wayside_stops:
		var st: Dictionary = _wayside_stops[sid]
		var sp: Vector2 = Vector2(st["pos_2d"])
		var lit: bool = bool(st.get("lit", false))
		var near: bool = bool(st.get("near", false))
		if lit or near:
			var r_col := Color(1.0, 0.72, 0.26, 0.42 if near else 0.22)
			draw_circle(sp, 22.0 if near else 14.0, r_col)
			draw_arc(sp, 26.0 if near else 16.0, 0.0, TAU, 18, Color(1.0, 0.84, 0.42, 0.75 if near else 0.35), 2.0)


func _biome_ground_color_2d(biome: String) -> Color:
	match biome:
		"moat_canal", "canal_dike":
			return Color(0.27, 0.39, 0.25)
		"coastal_meadow":
			return Color(0.29, 0.41, 0.26)
		"pine_gorge", "pine_woods":
			return Color(0.20, 0.33, 0.22)
		"reed_fens":
			return Color(0.24, 0.36, 0.24)
		"river_dike":
			return Color(0.28, 0.40, 0.25)
		"oak_woods", "hesbaye_woods":
			return Color(0.25, 0.38, 0.22)
		_:
			return Color(0.26, 0.39, 0.24)


func build_hd2d_connectors_and_skirts(connectors_root: Node3D, hlod_root: Node3D) -> Dictionary:
	var handles: Dictionary = {}
	_hlod_nodes.clear()
	_windmill_sail_hubs.clear()
	_wayside_stops.clear()
	_active_wayside_id = ""
	_warm_glow_mat = null
	if connectors_root != null:
		_build_sculpted_terrain_meshes(connectors_root)
		BrugesCanalBasin.build(connectors_root)
		_build_sea_and_connector_waters(connectors_root)
		_build_road_ribbons_and_bridges(connectors_root, handles)
		_build_terrace_stairs_bridges_and_waterfalls(connectors_root)
		_build_borderland_landmarks_and_wayfinding(connectors_root)
		_build_overworld_forests_and_boulders(connectors_root)
	if hlod_root != null:
		_build_kingdom_hlod_silhouettes(hlod_root)
	sync_story_gates()
	set_process(not _windmill_sail_hubs.is_empty() or _warm_glow_mat != null or not _wayside_stops.is_empty())
	return handles


func _process(delta: float) -> void:
	_anim_t += delta
	for hub: Node3D in _windmill_sail_hubs:
		if hub != null and is_instance_valid(hub):
			hub.rotation.z -= delta * 0.42
	if _warm_glow_mat != null:
		var wc = GameState.world_clock
		var lgain: float = wc.get_lantern_gain() if wc != null else 0.45
		var is_rain: bool = wc != null and wc.is_raining()
		var base_e: float = clampf(lgain * 2.15 + (0.55 if is_rain else 0.0), 0.18, 2.45)
		_warm_glow_mat.emission_energy_multiplier = base_e * (0.92 + 0.08 * sin(_anim_t * 5.2))


func _build_wayside_stop_fx(parent: Node3D, lm: Dictionary, xf_base: Transform3D) -> void:
	var lid: String = str(lm.get("id", ""))
	var kind: String = str(lm.get("kind", ""))
	var p2d: Vector2 = Vector2(lm["pos"])
	var fire_local := Vector3.ZERO
	var flame_sz := Vector3(0.38, 0.56, 0.38)
	var ring_local := Vector3(0.0, 0.06, 1.8)
	var light_col := Color(1.0, 0.66, 0.24)
	match kind:
		"woodcutter_camp":
			fire_local = Vector3(-0.35, 0.44, 2.25)
			flame_sz = Vector3(0.42, 0.62, 0.42)
			ring_local = Vector3(-0.35, 0.07, 2.25)
			light_col = Color(1.0, 0.62, 0.20)
		"wayside_shrine":
			fire_local = Vector3(0.0, 1.40, 0.46)
			flame_sz = Vector3(0.14, 0.24, 0.14)
			ring_local = Vector3(0.0, 0.07, 1.35)
			light_col = Color(1.0, 0.80, 0.34)
		"watch_beacon":
			fire_local = Vector3(0.0, 2.98, 0.0)
			flame_sz = Vector3(0.68, 0.96, 0.68)
			ring_local = Vector3(0.0, 0.07, 1.75)
			light_col = Color(1.0, 0.56, 0.16)
		_:
			return

	var stop_root := Node3D.new()
	stop_root.name = "WaysideStopFX_%s" % lid
	parent.add_child(stop_root)

	var fire_world: Vector3 = xf_base * fire_local
	var ring_world: Vector3 = xf_base * ring_local

	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(1.0, 0.84, 0.36, 0.92)
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.emission_enabled = true
	flame_mat.emission = light_col
	flame_mat.emission_energy_multiplier = 0.65

	var flame_mi := MeshInstance3D.new()
	flame_mi.name = "FlameCore"
	var fbox := BoxMesh.new()
	fbox.size = flame_sz
	flame_mi.mesh = fbox
	flame_mi.material_override = flame_mat
	flame_mi.position = fire_world
	flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stop_root.add_child(flame_mi)

	# Diegetic warm ground-hearth halo ring (only appears softly when player stands within reach)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.78, 0.34, 0.0)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.emission_enabled = true
	ring_mat.emission = light_col
	ring_mat.emission_energy_multiplier = 1.2
	var ring_mi := MeshInstance3D.new()
	ring_mi.name = "ProximityWarmthHalo"
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = 1.05
	rcyl.bottom_radius = 1.15
	rcyl.height = 0.04
	rcyl.radial_segments = 16
	ring_mi.mesh = rcyl
	ring_mi.material_override = ring_mat
	ring_mi.position = ring_world
	ring_mi.visible = false
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stop_root.add_child(ring_mi)

	# Budget-safe OmniLight3D: kept invisible when player is far (> 520px)
	var light := OmniLight3D.new()
	light.name = "WaysideWarmLight"
	light.light_color = light_col
	light.light_energy = 0.0
	light.omni_range = 9.5 if kind == "watch_beacon" else (7.0 if kind == "woodcutter_camp" else 5.2)
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = fire_world + Vector3(0.0, 0.45, 0.0)
	light.visible = false
	stop_root.add_child(light)

	# 3 tiny rising ember motes animated only when player is near
	var embers: Array[MeshInstance3D] = []
	var ember_box := BoxMesh.new()
	ember_box.size = Vector3(0.09, 0.09, 0.09)
	for ei in range(3):
		var emi := MeshInstance3D.new()
		emi.mesh = ember_box
		emi.material_override = flame_mat
		emi.position = fire_world
		emi.visible = false
		emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stop_root.add_child(emi)
		embers.append(emi)

	_wayside_stops[lid] = {
		"id": lid,
		"kind": kind,
		"name": str(lm.get("name", lid)),
		"pos_2d": p2d,
		"fire_world": fire_world,
		"flame_mi": flame_mi,
		"flame_mat": flame_mat,
		"ring_mi": ring_mi,
		"ring_mat": ring_mat,
		"light": light,
		"embers": embers,
		"near": false,
		"lit": GameState.is_wayside_stop_lit(lid),
		"flare_t": 0.0,
		"approach_sounded": false,
	}


func get_active_wayside_stop_id() -> String:
	return _active_wayside_id


func step_wayside_stops(delta: float, director_ref: Node = null) -> void:
	if director_ref != null:
		_director_ref = director_ref
	if _wayside_stops.is_empty() or _director_ref == null or _director_ref.player == null:
		_active_wayside_id = ""
		return
	var ppos: Vector2 = _director_ref.player.position
	var nearest_id := ""
	var nearest_d_sq: float = WAYSIDE_INTERACT_RADIUS * WAYSIDE_INTERACT_RADIUS
	var light_r_sq: float = WAYSIDE_PROXIMITY_LIGHT_RADIUS * WAYSIDE_PROXIMITY_LIGHT_RADIUS
	var redraw_2d := false

	for lid: String in _wayside_stops:
		var st: Dictionary = _wayside_stops[lid]
		var sp: Vector2 = Vector2(st["pos_2d"])
		var d_sq: float = ppos.distance_squared_to(sp)
		var is_lit: bool = GameState.is_wayside_stop_lit(lid)
		var is_near: bool = d_sq <= nearest_d_sq
		var prev_near: bool = bool(st["near"])
		var prev_lit: bool = bool(st["lit"])
		st["lit"] = is_lit
		st["near"] = is_near
		if prev_near != is_near or prev_lit != is_lit:
			redraw_2d = true

		if is_near:
			nearest_d_sq = d_sq
			nearest_id = lid
			if not bool(st["approach_sounded"]):
				st["approach_sounded"] = true
				SoundManager.play_oven_crackle()
		elif d_sq > (WAYSIDE_INTERACT_RADIUS * 1.8) * (WAYSIDE_INTERACT_RADIUS * 1.8):
			st["approach_sounded"] = false

		var flare_t: float = maxf(0.0, float(st["flare_t"]) - delta * 1.2)
		st["flare_t"] = flare_t

		var in_range: bool = d_sq <= light_r_sq
		var flame_mi: MeshInstance3D = st["flame_mi"]
		var flame_mat: StandardMaterial3D = st["flame_mat"]
		var ring_mi: MeshInstance3D = st["ring_mi"]
		var ring_mat: StandardMaterial3D = st["ring_mat"]
		var light: OmniLight3D = st["light"]
		var embers: Array = st["embers"]

		if not in_range:
			if light != null and is_instance_valid(light):
				light.visible = false
			if ring_mi != null and is_instance_valid(ring_mi):
				ring_mi.visible = false
			for emi in embers:
				if emi != null and is_instance_valid(emi):
					emi.visible = false
			if flame_mi != null and is_instance_valid(flame_mi):
				flame_mi.scale = Vector3.ONE * (1.05 if is_lit else 0.45)
			continue

		var flick: float = 0.88 + 0.12 * sin(_anim_t * 8.4 + float(lid.hash() & 31))
		var pulse: float = 0.5 + 0.5 * sin(_anim_t * 4.2)
		var scale_base: float = (1.18 if is_lit else (0.72 if is_near else 0.42)) + flare_t * 0.48
		if flame_mi != null and is_instance_valid(flame_mi):
			flame_mi.scale = Vector3(scale_base * 0.92, scale_base * (1.0 + 0.16 * flick), scale_base * 0.92)
			flame_mi.rotation.y = _anim_t * (1.8 if is_lit else 0.7)
		if flame_mat != null:
			flame_mat.emission_energy_multiplier = ((2.45 if is_lit else (1.35 if is_near else 0.55)) + flare_t * 2.2) * flick
		if light != null and is_instance_valid(light):
			light.visible = true
			var prox_fade: float = clampf(1.0 - sqrt(d_sq) / WAYSIDE_PROXIMITY_LIGHT_RADIUS, 0.15, 1.0)
			var base_e: float = (2.6 if is_lit else (1.15 if is_near else 0.45)) + flare_t * 2.4
			light.light_energy = base_e * flick * prox_fade
		if ring_mi != null and is_instance_valid(ring_mi):
			ring_mi.visible = is_near
			if is_near and ring_mat != null:
				ring_mat.albedo_color = Color(1.0, 0.80, 0.34, 0.16 + 0.12 * pulse)
				ring_mi.scale = Vector3(1.0 + 0.08 * pulse, 1.0, 1.0 + 0.08 * pulse)
		var fire_w: Vector3 = Vector3(st["fire_world"])
		var show_embers: bool = is_lit or is_near
		for ei in range(embers.size()):
			var emi: MeshInstance3D = embers[ei]
			if emi == null or not is_instance_valid(emi):
				continue
			emi.visible = show_embers
			if show_embers:
				var cyc: float = fmod(_anim_t * (0.75 if is_lit else 0.48) + float(ei) * 0.33, 1.0)
				var sway: float = sin(_anim_t * 3.2 + float(ei) * 2.1) * 0.22
				var rise: float = cyc * (1.65 if is_lit else 0.95)
				emi.position = fire_w + Vector3(sway, rise, cos(_anim_t * 2.7 + float(ei)) * 0.18)
				var es: float = clampf(1.0 - cyc, 0.15, 1.0) * (1.15 if is_lit else 0.75)
				emi.scale = Vector3.ONE * es

	_active_wayside_id = nearest_id
	if redraw_2d:
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	if not is_visible_in_tree() or _director_ref == null or _active_wayside_id.is_empty():
		return
	var ui = _director_ref.get("ui")
	if ui != null:
		if ui.is_blocking_gameplay() or ui.dialogue_active or ui.cutscene_active:
			return
		if ui.has_method("is_parchment_open") and ui.is_parchment_open():
			return
		if ui.has_method("is_item_banner_visible") and ui.is_item_banner_visible():
			return
	var player = _director_ref.get("player")
	if player == null or not bool(player.get("can_move")):
		return
	var comp = _director_ref.get("companion")
	if comp != null and comp.has_method("is_mounted") and bool(comp.is_mounted()):
		return
	var act_reg = _director_ref.get("active_region")
	if act_reg != null and act_reg.has_method("is_rage_driving") and bool(act_reg.is_rage_driving()):
		return
	if interact_with_wayside_stop(_active_wayside_id):
		get_viewport().set_input_as_handled()


func interact_with_wayside_stop(lid: String) -> bool:
	if not _wayside_stops.has(lid):
		return false
	var st: Dictionary = _wayside_stops[lid]
	var stop_pos: Vector2 = Vector2(st["pos_2d"])
	var first_light: bool = GameState.mark_wayside_stop_lit(lid)
	GameState.discover_landmark(lid)
	st["lit"] = true
	st["flare_t"] = 1.0
	GameState.boy_hp = GameState.boy_max_hp
	GameState.emit_signal("state_updated")
	queue_redraw()

	var ui = _director_ref.get("ui") if _director_ref != null else null
	match lid:
		"c5_woodcutter_camp":
			SoundManager.play_campfire_warm()
			SoundManager.play_oven_crackle()
			GameState.last_campfire_region = "wilds"
			GameState.last_campfire_pos = stop_pos
			if ui != null and ui.has_method("open_campfire_roost"):
				ui.open_campfire_roost("wilds", stop_pos, "Pines Spur Woodcutter's Camp", false)
			return true

		"c7_dijle_shrine":
			SoundManager.play_chime()
			SoundManager.play_campfire_warm()
			if first_light and GameState.active_companion_stage >= 1:
				GameState.add_dragon_bond(4)
			if ui != null and ui.has_method("show_parchment_note"):
				var on_note_closed := Callable()
				if first_light and GameState.active_companion_stage >= 1 and ui.has_method("show_dialogue"):
					on_note_closed = func():
						ui.show_dialogue([{
							"speaker": GameState.gold_dragon_name,
							"portrait": "portrait_hatchling.png",
							"telepathic": true,
							"text": "Warm tallow and cedar smoke... yet the east breeze from Louvain still smells of cold iron.",
						}])
				ui.show_parchment_note(
					"DIJLE DIKE VELDKAPEL — PILGRIM'S VOTIVE SLIP",
					"Tallow lit at vespers for safe crossing of the Dijle dike. Three hooded abbey carts rattled east toward Louvain before nightfall, weighted with Bruges iron chains. May warm light guard all travelers on this road.",
					"— Inked in hearth-soot by a Brabant wool-carter",
					on_note_closed
				)
			return true

		"c9_meuse_beacon":
			SoundManager.play_campfire_warm()
			SoundManager.play_distant_bell(false)
			GameState.last_campfire_region = "meuse_crossroads"
			GameState.last_campfire_pos = stop_pos
			if first_light and ui != null and ui.has_method("show_parchment_note"):
				var on_plate_closed := Callable()
				if GameState.active_companion_stage >= 1 and ui.has_method("show_dialogue"):
					on_plate_closed = func():
						ui.show_dialogue([{
							"speaker": GameState.gold_dragon_name,
							"portrait": "portrait_hatchling.png",
							"telepathic": true,
							"text": "Our beacon climbs high above the gorge. Every watchman along the Meuse bridge will see it burn.",
						}])
				ui.show_parchment_note(
					"HESBAYE FRONTIER WATCH-BEACON — BAILIFF'S PLATE",
					"KEEP THE IRON FIRE-BASKET FED FROM DUSK TO MATINS. All drovers, pilgrims, and wool-trains bound for the Meuse Toll-Bridge must reach the Gilded Boar crossroads before the eastern lanterns fail.",
					"— Stamped in brass by the Meuse March Bailiff",
					on_plate_closed
				)
			elif ui != null and ui.has_method("open_campfire_roost"):
				ui.open_campfire_roost("meuse_crossroads", stop_pos, "Hesbaye Frontier Watch-Beacon", false)
			return true

	return false


func _build_sculpted_terrain_meshes(parent: Node3D) -> void:
	# Pre-compute inset interior region rects so depressed city/village floors are skipped cleanly
	# (zero turf pokes through city cobblestones/moats while perimeters stay flush!).
	var inset_regions: Array[Rect2] = []
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		var r: Rect2 = Atlas.get_region_rect(rid)
		# Walled cities & low reed-fens need tight OctoTerrace margins so grass lips never protrude into moats/walls
		var margin: float = -8.0 if rid in ["bruges_city", "ghent_city", "brabant_fens"] else -64.0
		var inset: Rect2 = r.grow(margin)
		if inset.size.x > 32.0 and inset.size.y > 32.0:
			inset_regions.append(inset)
	# Exclude the handcrafted C1 Bruges-Port Canal Basin completely from the coarse 108px OctoTerrace grid
	inset_regions.append(Rect2(648.0, 2140.0, 1700.0, 400.0))

	var skip_region_interior_fn := func(p2d: Vector2) -> bool:
		for ir: Rect2 in inset_regions:
			if ir.has_point(p2d):
				return true
		return false

	var height_mesh_fn := Callable(TerraceField, "sample_terrace_mesh_height")
	var height_raw_fn := Callable(TerraceField, "sample_terrace_height")
	var to_3d_fn := Callable(Atlas, "global_2d_to_3d")
	var is_ramp_fn := Callable(TerraceField, "is_on_stair_or_ramp")

	# 1. 6 inner Octopath stepped terrace chunks (3x2) covering OVERWORLD_BOUNDS.grow(720.0)
	#    at step_px = 108.0 (3.0m) for crisp 1.4m fluted cliffs & overhanging dark turf lips.
	var inner_rect := Rect2(-756.0, -756.0, 21384.0, 9504.0) # Exact multiples of 3*108 & 2*108
	var cx_count: int = 3
	var cz_count: int = 2
	var cw: float = inner_rect.size.x / float(cx_count)
	var ch: float = inner_rect.size.y / float(cz_count)

	for cz in range(cz_count):
		for cx in range(cx_count):
			var chunk_rect := Rect2(
				inner_rect.position.x + float(cx) * cw,
				inner_rect.position.y + float(cz) * ch,
				cw,
				ch
			)
			TerraceMesh.build_stepped_terrace_chunk(
				parent,
				chunk_rect,
				108.0,
				height_mesh_fn,
				to_3d_fn,
				{
					"name_prefix": "OctoTerrace_%d_%d" % [cx, cz],
					"skip_fn": skip_region_interior_fn,
					"is_ramp_fn": is_ramp_fn,
					"use_rock_cliffs": false,
					"cast_shadow": true,
				}
			)

	# 2. Outer horizon stepped mountain/forest backdrop chunks (step_px = 360.0)
	#    so high-altitude dragon flight sees sweeping terraced ridges instead of flat skirts.
	var outer_rect := Rect2(-4356.0, -3996.0, 28584.0, 15984.0)
	TerraceMesh.build_stepped_terrace_chunk(
		parent,
		outer_rect,
		360.0,
		height_raw_fn,
		to_3d_fn,
		{
			"name_prefix": "OctoTerraceHorizon",
			"skip_rect": inner_rect.grow(-8.0),
			"use_default_ramp_fn": false,
			"use_rock_cliffs": true,
			"cliff_threshold_m": 0.65,
			"uv_scale": 0.28,
			"lip_outset_m": 0.30,
			"lip_skirt_m": 0.36,
			"cliff_jitter_m": 0.28,
			"cast_shadow": false,
		}
	)


func _build_sea_and_connector_waters(parent: Node3D) -> void:
	# 1. Animated North Sea & Zwin Bay water planes at y = -0.35m (strictly outside inland regions)
	var sea_rects: Array[Rect2] = [
		Rect2(-4356.0, -3996.0, 4356.0, 15984.0),
		Rect2(0.0, -3996.0, 7920.0, 3996.0),
		Rect2(0.0, 2160.0, 720.0, 2840.0),
	]
	for si in range(sea_rects.size()):
		var sr: Rect2 = sea_rects[si]
		var sw: float = sr.size.x / Atlas.CANONICAL_PX_PER_M
		var sd: float = sr.size.y / Atlas.CANONICAL_PX_PER_M
		var sea_plane: MeshInstance3D = HD2DLib.make_water_plane(
			Vector2(sw, sd),
			Color(0.08, 0.20, 0.32),
			Color(0.18, 0.38, 0.52),
			Color(0.80, 0.88, 0.92)
		)
		sea_plane.name = "NorthSeaPlane_%d" % si
		# Align sea level cleanly with Port of Bruges harbor WATER_Y (-0.78m) so coastal canals never float!
		sea_plane.position = Atlas.global_2d_to_3d(sr.get_center(), -0.78)
		parent.add_child(sea_plane)

	# 2. Connector Water Channels (C2, C3, C6, C7) + Stepped Gorge Streams (C4, C6, C9) per-connector for local frustum culling
	var sample_wp: MeshInstance3D = HD2DLib.make_water_plane(
		Vector2(4.0, 4.0),
		Color(0.10, 0.24, 0.34),
		Color(0.20, 0.42, 0.52),
		Color(0.76, 0.86, 0.88)
	)
	var water_mat: Material = sample_wp.material_override
	sample_wp.free()

	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var cid_w: String = str(conn.get("id", ""))
		if cid_w == "C1":
			continue  # Built watertight by HD2DBrugesCanalBasin
		var st_c := SurfaceTool.new()
		st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_c_water := false
		var coastal_canal: bool = cid_w in ["C2", "C3"]
		for wr_var in conn.get("water_rects", []):
			var wr: Rect2 = Rect2(wr_var)
			if cid_w == "C3" and wr.size.x > wr.size.y and wr.end.x >= 4900.0:
				# Split C3 East-West canal into flat coastal reach (-0.78m) + smooth lock ramp (-0.78m -> -0.02m) into Ghent West Watergate
				var ramp_x0: float = 4720.0
				_append_water_quad(st_c, Rect2(wr.position.x, wr.position.y, ramp_x0 - wr.position.x, wr.size.y), -0.78)
				_append_sloped_water_quad_x(st_c, Rect2(ramp_x0, wr.position.y, wr.end.x - ramp_x0, wr.size.y), -0.78, -0.02)
			elif cid_w == "C6":
				# Match Ghent (-0.02m) -> Brabant Fens (-0.34m) cleanly with zero raised water slabs
				_append_sloped_water_quad_x(st_c, wr, -0.06, -0.34)
			else:
				var wy: float = -0.78 if coastal_canal else clampf(TerrainHeight.sample_height(wr.get_center()) - 0.52, -0.78, 0.35)
				_append_water_quad(st_c, wr, wy)
			has_c_water = true
		# Keep C2 & C7 canal water continuous beneath their arched stone bridges
		if cid_w == "C2":
			_append_water_quad(st_c, Rect2(2920.0, 2390.0, 180.0, 130.0), -0.78)
			has_c_water = true
		elif cid_w == "C7":
			_append_water_quad(st_c, Rect2(13960.0, 4390.0, 160.0, 140.0), -0.10)
			has_c_water = true
		if has_c_water:
			var wmi := MeshInstance3D.new()
			wmi.name = "ConnectorWater_%s" % cid_w
			wmi.mesh = st_c.commit()
			wmi.material_override = water_mat
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(wmi)

	# Add sunken stepped river gorge water pools for C4, C6, C9 (each as its own local mesh)
	for gorge: Dictionary in TerraceField.WATERFALL_GORGES:
		var gid: String = str(gorge.get("id", ""))
		var crect: Rect2 = Rect2(gorge["channel_rect"])
		var drops: Array = gorge.get("waterfall_drops", [])
		if drops.size() >= 2:
			var st_g := SurfaceTool.new()
			st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
			var d0: Dictionary = drops[0]
			var d1: Dictionary = drops[1]
			var y_d0: float = Vector2(d0["p_a"]).y
			var y_d1: float = Vector2(d1["p_a"]).y
			if gid == "gorge_c6_marsh":
				# Upper weir sluice box (y = 4068..4120) -> middle marsh channel (4120..4740) -> plunge apron (4758..4786)
				_append_water_quad(st_g, Rect2(crect.position.x, 4068.0, crect.size.x, maxf(16.0, y_d0 - 4068.0)), float(d0["y_top"]) - 0.04)
				_append_water_quad(st_g, Rect2(crect.position.x, y_d0, crect.size.x, maxf(16.0, y_d1 - y_d0)), float(d0["y_bot"]) - 0.04)
				_append_water_quad(st_g, Rect2(crect.position.x, y_d1 + 18.0, crect.size.x, 28.0), float(d1["y_bot"]) + 0.02)
			else:
				_append_water_quad(st_g, Rect2(crect.position.x, crect.position.y, crect.size.x, maxf(16.0, y_d0 - crect.position.y)), float(d0["y_top"]) - 0.16)
				_append_water_quad(st_g, Rect2(crect.position.x, y_d0, crect.size.x, maxf(16.0, y_d1 - y_d0)), float(d0["y_bot"]) - 0.16)
				_append_water_quad(st_g, Rect2(crect.position.x, y_d1, crect.size.x, maxf(16.0, crect.end.y - y_d1)), float(d1["y_bot"]) - 0.16)
			var gwmi := MeshInstance3D.new()
			gwmi.name = "ConnectorWater_%s" % gid
			gwmi.mesh = st_g.commit()
			gwmi.material_override = water_mat
			gwmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(gwmi)

	_build_canal_bank_polish(parent)


func _append_sloped_water_quad_x(st: SurfaceTool, wr: Rect2, wy_west: float, wy_east: float) -> void:
	var p00: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.position.x, wr.position.y), wy_west)
	var p10: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.end.x, wr.position.y), wy_east)
	var p01: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.position.x, wr.end.y), wy_west)
	var p11: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.end.x, wr.end.y), wy_east)
	var up := Vector3.UP
	st.set_normal(up)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p00)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(p10)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p11)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p00)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p11)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(p01)


func _build_canal_bank_polish(parent: Node3D) -> void:
	# Dress C2 & C3 canal edges with ashlar stone quay coping walls + oak mooring bollards
	var quay_st := SurfaceTool.new()
	quay_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bollard_st := SurfaceTool.new()
	bollard_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_quays := false
	var has_bollards := false

	var bank_strips: Array[Dictionary] = [
		# C2 E-W canal north & south stone quay walls (x: 2320..3100)
		{"r": Rect2(2320.0, 2224.0, 780.0, 14.0), "y0": -1.35, "y1": 0.42, "bollards": true, "horiz": true},
		{"r": Rect2(2320.0, 2394.0, 592.0, 14.0), "y0": -1.35, "y1": 0.22, "bollards": false, "horiz": true},
		# C2 + C3 N-S canal west & east stone quay walls (y: 2516..4292)
		{"r": Rect2(2908.0, 2516.0, 14.0, 1776.0), "y0": -1.35, "y1": 0.42, "bollards": false, "horiz": false},
		{"r": Rect2(3098.0, 2516.0, 14.0, 1616.0), "y0": -1.35, "y1": 0.42, "bollards": true, "horiz": false},
		# C3 E-W Bruges-Ghent Grand Canal north & south quay walls (x: 3100..5040)
		{"r": Rect2(3100.0, 4120.0, 1940.0, 14.0), "y0": -1.35, "y1": 0.62, "bollards": false, "horiz": true},
		{"r": Rect2(3100.0, 4290.0, 1940.0, 14.0), "y0": -1.35, "y1": 0.62, "bollards": true, "horiz": true},
		# C7 Dijle River Dike stone embankments flanking the approach bridge
		{"r": Rect2(13946.0, 3860.0, 14.0, 520.0), "y0": -1.25, "y1": 0.25, "bollards": true, "horiz": false},
		{"r": Rect2(14120.0, 3860.0, 14.0, 520.0), "y0": -1.25, "y1": 0.25, "bollards": false, "horiz": false},
		{"r": Rect2(13946.0, 4536.0, 14.0, 520.0), "y0": -1.25, "y1": 0.25, "bollards": true, "horiz": false},
		{"r": Rect2(14120.0, 4536.0, 14.0, 520.0), "y0": -1.25, "y1": 0.25, "bollards": false, "horiz": false},
		# C6 Scheldt-Dijle stone weir cheek-walls framing the marsh gorge channel (flush with 0.8m west & 0.0m east banks)
		{"r": Rect2(11066.0, 4088.0, 16.0, 296.0), "y0": -1.10, "y1": 0.82, "bollards": true, "horiz": false},
		{"r": Rect2(11238.0, 4088.0, 16.0, 296.0), "y0": -1.10, "y1": 0.08, "bollards": false, "horiz": false},
		{"r": Rect2(11066.0, 4534.0, 16.0, 232.0), "y0": -1.10, "y1": 0.82, "bollards": true, "horiz": false},
		{"r": Rect2(11238.0, 4534.0, 16.0, 232.0), "y0": -1.10, "y1": 0.08, "bollards": false, "horiz": false},
	]

	for bs in bank_strips:
		var r: Rect2 = bs["r"]
		var y0: float = float(bs["y0"])
		var y1: float = float(bs["y1"])
		var sz := Vector3(r.size.x / Atlas.CANONICAL_PX_PER_M, y1 - y0, r.size.y / Atlas.CANONICAL_PX_PER_M)
		_append_box_to_st(quay_st, Atlas.global_2d_to_3d(r.get_center(), (y0 + y1) * 0.5), sz, 0.72)
		has_quays = true
		if bool(bs["bollards"]):
			var horiz: bool = bool(bs["horiz"])
			var span: float = r.size.x if horiz else r.size.y
			var step_px: float = 280.0
			var d: float = 120.0
			while d < span - 80.0:
				var bp: Vector2 = Vector2(r.position.x + d, r.get_center().y) if horiz else Vector2(r.get_center().x, r.position.y + d)
				_append_box_to_st(bollard_st, Atlas.global_2d_to_3d(bp, y1 + 0.24), Vector3(0.24, 0.52, 0.24), 0.85)
				has_bollards = true
				d += step_px

	if has_quays:
		var qmi := MeshInstance3D.new()
		qmi.name = "CanalQuayEmbankments"
		qmi.mesh = quay_st.commit()
		qmi.material_override = HD2DLib.make_surface_material(TEX_STONE, 0.72, 0.90, Color(0.84, 0.85, 0.86), false)
		qmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(qmi)
	if has_bollards:
		var bmi := MeshInstance3D.new()
		bmi.name = "CanalMooringBollards"
		bmi.mesh = bollard_st.commit()
		bmi.material_override = HD2DLib.make_surface_material(TEX_OAK, 0.85, 0.88, Color(0.72, 0.58, 0.42), false)
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(bmi)


func _append_water_quad(st: SurfaceTool, wr: Rect2, wy: float) -> void:
	var p00: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.position.x, wr.position.y), wy)
	var p10: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.end.x, wr.position.y), wy)
	var p01: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.position.x, wr.end.y), wy)
	var p11: Vector3 = Atlas.global_2d_to_3d(Vector2(wr.end.x, wr.end.y), wy)
	var up := Vector3.UP
	st.set_normal(up)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p00)
	st.set_normal(up)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(p10)
	st.set_normal(up)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p11)

	st.set_normal(up)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p00)
	st.set_normal(up)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p11)
	st.set_normal(up)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(p01)


func _append_height_ribbon(st: SurfaceTool, rect2d: Rect2, y_lift: float, uv_dens: float, arch_crown: float = 0.0, extend_ends_px: float = 0.0) -> void:
	var horiz: bool = rect2d.size.x >= rect2d.size.y
	var r_use: Rect2 = rect2d
	if extend_ends_px > 0.0:
		if horiz:
			r_use = Rect2(rect2d.position.x - extend_ends_px, rect2d.position.y, rect2d.size.x + extend_ends_px * 2.0, rect2d.size.y)
		else:
			r_use = Rect2(rect2d.position.x, rect2d.position.y - extend_ends_px, rect2d.size.x, rect2d.size.y + extend_ends_px * 2.0)

	var length_px: float = r_use.size.x if horiz else r_use.size.y
	var width_px: float = r_use.size.y if horiz else r_use.size.x
	var steps: int = clampi(int(ceil(length_px / 72.0)), 4, 42)
	var width_m: float = width_px / Atlas.CANONICAL_PX_PER_M
	var len_m: float = length_px / Atlas.CANONICAL_PX_PER_M

	for s in range(steps):
		var t0: float = float(s) / float(steps)
		var t1: float = float(s + 1) / float(steps)
		var arch0: float = sin(t0 * PI) * arch_crown
		var arch1: float = sin(t1 * PI) * arch_crown
		var end_t0: float = clampf(minf(t0, 1.0 - t0) * 8.0, 0.0, 1.0)
		var end_t1: float = clampf(minf(t1, 1.0 - t1) * 8.0, 0.0, 1.0)
		var lift0: float = lerpf(-0.03, y_lift, end_t0) if extend_ends_px > 0.0 else y_lift
		var lift1: float = lerpf(-0.03, y_lift, end_t1) if extend_ends_px > 0.0 else y_lift

		var p2_0a: Vector2
		var p2_0b: Vector2
		var p2_1a: Vector2
		var p2_1b: Vector2
		if horiz:
			var x0: float = lerpf(r_use.position.x, r_use.end.x, t0)
			var x1: float = lerpf(r_use.position.x, r_use.end.x, t1)
			p2_0a = Vector2(x0, r_use.position.y)
			p2_0b = Vector2(x0, r_use.end.y)
			p2_1a = Vector2(x1, r_use.position.y)
			p2_1b = Vector2(x1, r_use.end.y)
		else:
			var y0: float = lerpf(r_use.position.y, r_use.end.y, t0)
			var y1: float = lerpf(r_use.position.y, r_use.end.y, t1)
			p2_0a = Vector2(r_use.position.x, y0)
			p2_0b = Vector2(r_use.end.x, y0)
			p2_1a = Vector2(r_use.position.x, y1)
			p2_1b = Vector2(r_use.end.x, y1)

		var v0a: Vector3 = Atlas.global_2d_to_3d(p2_0a, TerrainHeight.sample_height(p2_0a) + lift0 + arch0)
		var v0b: Vector3 = Atlas.global_2d_to_3d(p2_0b, TerrainHeight.sample_height(p2_0b) + lift0 + arch0)
		var v1a: Vector3 = Atlas.global_2d_to_3d(p2_1a, TerrainHeight.sample_height(p2_1a) + lift1 + arch1)
		var v1b: Vector3 = Atlas.global_2d_to_3d(p2_1b, TerrainHeight.sample_height(p2_1b) + lift1 + arch1)

		var n0a: Vector3 = TerrainHeight.sample_normal(p2_0a)
		var n0b: Vector3 = TerrainHeight.sample_normal(p2_0b)
		var n1a: Vector3 = TerrainHeight.sample_normal(p2_1a)
		var n1b: Vector3 = TerrainHeight.sample_normal(p2_1b)

		var u0: float = t0 * len_m * uv_dens
		var u1: float = t1 * len_m * uv_dens
		var vw: float = width_m * uv_dens

		if horiz:
			st.set_normal(n0a)
			st.set_uv(Vector2(u0, 0.0))
			st.add_vertex(v0a)
			st.set_normal(n1a)
			st.set_uv(Vector2(u1, 0.0))
			st.add_vertex(v1a)
			st.set_normal(n1b)
			st.set_uv(Vector2(u1, vw))
			st.add_vertex(v1b)

			st.set_normal(n0a)
			st.set_uv(Vector2(u0, 0.0))
			st.add_vertex(v0a)
			st.set_normal(n1b)
			st.set_uv(Vector2(u1, vw))
			st.add_vertex(v1b)
			st.set_normal(n0b)
			st.set_uv(Vector2(u0, vw))
			st.add_vertex(v0b)
		else:
			st.set_normal(n0a)
			st.set_uv(Vector2(0.0, u0))
			st.add_vertex(v0a)
			st.set_normal(n0b)
			st.set_uv(Vector2(vw, u0))
			st.add_vertex(v0b)
			st.set_normal(n1b)
			st.set_uv(Vector2(vw, u1))
			st.add_vertex(v1b)

			st.set_normal(n0a)
			st.set_uv(Vector2(0.0, u0))
			st.add_vertex(v0a)
			st.set_normal(n1b)
			st.set_uv(Vector2(vw, u1))
			st.add_vertex(v1b)
			st.set_normal(n1a)
			st.set_uv(Vector2(0.0, u1))
			st.add_vertex(v1a)


func _append_box_to_st(st: SurfaceTool, center: Vector3, sz: Vector3, uv_dens: float = 0.55) -> void:
	var bm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_box_mesh(sz, uv_dens)
	st.append_from(bm, 0, Transform3D(Basis.IDENTITY, center))


func _append_xform_box(st: SurfaceTool, xf: Transform3D, sz: Vector3, uv_dens: float = 0.65) -> void:
	var bm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_box_mesh(sz, uv_dens)
	st.append_from(bm, 0, xf)


func _append_xform_cyl(st: SurfaceTool, xf: Transform3D, rt: float, rb: float, h: float, uv_dens: float = 0.65, segs: int = 8) -> void:
	var cm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_cylinder_mesh(rt, rb, h, uv_dens, segs)
	st.append_from(cm, 0, xf)


func _append_vcol_box(st: SurfaceTool, xf: Transform3D, sz: Vector3, col: Color) -> void:
	var bm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_box_mesh(sz, 0.5)
	var arrays: Array = bm.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n_mat: Basis = xf.basis.inverse().transposed()
	for idx: int in indices:
		st.set_color(col)
		if idx < norms.size():
			st.set_normal((n_mat * norms[idx]).normalized())
		st.add_vertex(xf * verts[idx])


func _build_road_ribbons_and_bridges(parent: Node3D, handles: Dictionary) -> void:
	var cobble_st := SurfaceTool.new()
	cobble_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_cobble := false

	var dirt_st := SurfaceTool.new()
	dirt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_dirt := false

	var stone_br_st := SurfaceTool.new()
	stone_br_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_stone_br := false

	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var cid: String = str(conn["id"])
		if cid == "C1":
			continue  # Built watertight with solid stone bridges & wharf by HD2DBrugesCanalBasin
		var biome: String = str(conn.get("biome", "coastal_meadow"))
		var is_cobble: bool = biome in ["moat_canal", "canal_dike"]

		for rd_var in conn.get("roads", []):
			var rd: Rect2 = Rect2(rd_var)
			var ext_px: float = 4.0 if cid == "C1" else 28.0
			# Split C2's east-west road around the C2 canal drawbridge (x: 2912..3108)
			# and C3's north-south road around the C3 canal drawbridge (y: 4124..4300)
			var road_pieces: Array[Rect2] = [rd]
			if cid == "C2" and rd.position.x < 2912.0 and rd.end.x > 3108.0 and rd.size.x > rd.size.y:
				road_pieces = [
					Rect2(rd.position.x, rd.position.y, 2912.0 - rd.position.x, rd.size.y),
					Rect2(3108.0, rd.position.y, rd.end.x - 3108.0, rd.size.y),
				]
			elif cid == "C3" and rd.position.y < 4124.0 and rd.end.y > 4300.0 and rd.size.y > rd.size.x:
				road_pieces = [
					Rect2(rd.position.x, rd.position.y, rd.size.x, 4124.0 - rd.position.y),
					Rect2(rd.position.x, 4300.0, rd.size.x, rd.end.y - 4300.0),
				]
			for piece in road_pieces:
				if is_cobble:
					_append_height_ribbon(cobble_st, piece, 0.04, 0.48, 0.0, ext_px)
					has_cobble = true
				else:
					var dirt_rd: Rect2 = piece.grow_individual(-14.0, 0.0, -14.0, 0.0) if piece.size.y > piece.size.x else piece.grow_individual(0.0, -14.0, 0.0, -14.0)
					_append_height_ribbon(dirt_st, dirt_rd, 0.04, 0.45, 0.0, ext_px)
					has_dirt = true

		# Outside-city navigable canal bridges (C2, C3, C7) use lifting Flemish Drawbridges ("Ophaalbruggen")
		if cid == "C2":
			var c2_h: float = TerrainHeight.sample_height(Vector2(3010.0, 2452.0))
			var db_c2 := Drawbridge3D.build(parent, Vector2(3010.0, 2452.0), 192.0, 112.0, maxf(0.18, c2_h + 0.06), -0.78, true)
			db_c2.name = "FlemishDrawbridge_C2"
		elif cid == "C3":
			var c3_h: float = TerrainHeight.sample_height(Vector2(3260.0, 4212.0))
			var db_c3 := Drawbridge3D.build(parent, Vector2(3260.0, 4212.0), 176.0, 120.0, maxf(0.44, c3_h + 0.06), -0.78, false)
			db_c3.name = "FlemishDrawbridge_C3"
		elif cid != "C6":
			for br_var in conn.get("bridge_rects", []):
				var br: Rect2 = Rect2(br_var)
				_append_height_ribbon(stone_br_st, br, 0.14, 0.55, 0.28)
				var horiz: bool = br.size.x >= br.size.y
				var ctr_h: float = TerrainHeight.sample_height(br.get_center())
				var bw_m: float = br.size.x / Atlas.CANONICAL_PX_PER_M
				var bd_m: float = br.size.y / Atlas.CANONICAL_PX_PER_M
				if horiz:
					for sy: float in [br.position.y + 6.0, br.end.y - 6.0]:
						var p3: Vector3 = Atlas.global_2d_to_3d(Vector2(br.get_center().x, sy), ctr_h + 0.24)
						_append_box_to_st(stone_br_st, p3, Vector3(bw_m, 0.52, 0.24), 0.65)
				else:
					for sx: float in [br.position.x + 6.0, br.end.x - 6.0]:
						var p3: Vector3 = Atlas.global_2d_to_3d(Vector2(sx, br.get_center().y), ctr_h + 0.24)
						_append_box_to_st(stone_br_st, p3, Vector3(0.24, 0.52, bd_m), 0.65)
				has_stone_br = true

		if cid == "C3":
			var toll_node := Node3D.new()
			toll_node.name = "C3TollBarrier3D"
			parent.add_child(toll_node)
			var toll_h: float = TerrainHeight.sample_height(C3_TOLL_BARRIER_RECT.get_center())
			var bar_mesh: MeshInstance3D = HD2DLib.make_textured_box(Vector3(0.45, 0.95, 4.0), TEX_OAK, 0.8, 0.85, Color(0.68, 0.36, 0.24))
			bar_mesh.position = Atlas.global_2d_to_3d(C3_TOLL_BARRIER_RECT.get_center(), toll_h + 0.65)
			toll_node.add_child(bar_mesh)
			for py: float in [C3_TOLL_BARRIER_RECT.position.y + 8.0, C3_TOLL_BARRIER_RECT.end.y - 8.0]:
				var post: MeshInstance3D = HD2DLib.make_textured_box(Vector3(0.65, 2.2, 0.65), TEX_STONE, 0.8, 0.88, Color(0.84, 0.82, 0.78))
				post.position = Atlas.global_2d_to_3d(Vector2(C3_TOLL_BARRIER_RECT.get_center().x, py), toll_h + 1.1)
				toll_node.add_child(post)
			_c3_toll_3d_node = toll_node
			handles["c3_toll_3d"] = toll_node

	if has_cobble:
		var mi := MeshInstance3D.new()
		mi.name = "ConnectorCobbleRoads"
		mi.mesh = cobble_st.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_COBBLE, 0.45, 0.88, Color(0.94, 0.92, 0.88), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

	if has_dirt:
		var mi := MeshInstance3D.new()
		mi.name = "ConnectorDirtRoads"
		mi.mesh = dirt_st.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_DIRT, 0.42, 0.92, Color(0.95, 0.91, 0.84), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

	if has_stone_br:
		var mi := MeshInstance3D.new()
		mi.name = "ConnectorStoneBridges"
		mi.mesh = stone_br_st.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_STONE, 0.55, 0.88, Color(0.94, 0.92, 0.88), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


func _build_terrace_stairs_bridges_and_waterfalls(parent: Node3D) -> void:
	var to_3d_fn := Callable(Atlas, "global_2d_to_3d")
	var px_per_m: float = Atlas.CANONICAL_PX_PER_M

	var feat_root := Node3D.new()
	feat_root.name = "OctoTerraceLandmarks"
	parent.add_child(feat_root)

	# 1. Outskirts (0.4m) <-> Sanctuary (2.8m) coastal sea-cliff staircase + flanking timber steps
	var sanc_stairs := TerraceMesh.build_stone_staircase_3d(
		feat_root, Rect2(5200.0, 1216.0, 120.0, 98.0), Vector2.RIGHT, 0.4, 2.8, to_3d_fn, px_per_m
	)
	sanc_stairs.name = "OutskirtsSanctuaryStoneStairs"
	var sanc_flank_n := TerraceMesh.build_timber_steps_3d(
		feat_root, Rect2(5204.0, 1172.0, 112.0, 40.0), Vector2.RIGHT, 0.4, 2.8, to_3d_fn, px_per_m
	)
	sanc_flank_n.name = "OutskirtsSanctuaryTimberFlankN"
	var sanc_flank_s := TerraceMesh.build_timber_steps_3d(
		feat_root, Rect2(5204.0, 1318.0, 112.0, 40.0), Vector2.RIGHT, 0.4, 2.8, to_3d_fn, px_per_m
	)
	sanc_flank_s.name = "OutskirtsSanctuaryTimberFlankS"

	# 2. C4 Sanctuary (2.8m) <-> Whispering Pines (4.2m): elevated gorge plank bridge + stone stairs
	var c4_br := TerraceMesh.build_gorge_plank_bridge_3d(
		feat_root, Rect2(7440.0, 1202.0, 190.0, 124.0), 3.45, to_3d_fn, px_per_m, true
	)
	c4_br.name = "C4GorgePlankBridge"
	var c4_stairs := TerraceMesh.build_stone_staircase_3d(
		feat_root, Rect2(7630.0, 1208.0, 260.0, 112.0), Vector2.RIGHT, 3.45, 4.2, to_3d_fn, px_per_m
	)
	c4_stairs.name = "C4PinesStoneStairs"

	# 3. C5 Whispering Pines (4.2m) <-> Ghent (0.8m) staircase + East spur timber steps
	var c5_stairs := TerraceMesh.build_stone_staircase_3d(
		feat_root, Rect2(9204.0, 2220.0, 112.0, 560.0), Vector2.UP, 0.8, 4.2, to_3d_fn, px_per_m
	)
	c5_stairs.name = "C5PinesDescentStairs"
	var c5_spur := TerraceMesh.build_timber_steps_3d(
		feat_root, Rect2(9480.0, 2404.0, 420.0, 104.0), Vector2.LEFT, 1.4, 2.8, to_3d_fn, px_per_m
	)
	c5_spur.name = "C5SpurTimberSteps"

	# 4. C6 Ghent (0.8m) <-> Brabant Fens (0.0m): elevated timber plank bridge + flanking timber steps
	var c6_br := TerraceMesh.build_gorge_plank_bridge_3d(
		feat_root, Rect2(11060.0, 4392.0, 200.0, 136.0), 0.46, to_3d_fn, px_per_m, true
	)
	c6_br.name = "C6MarshPlankBridge"
	var c6_steps_w := TerraceMesh.build_timber_steps_3d(
		feat_root, Rect2(10840.0, 4404.0, 215.0, 112.0), Vector2.LEFT, 0.46, 0.8, to_3d_fn, px_per_m
	)
	c6_steps_w.name = "C6WestTimberSteps"
	var c6_steps_e := TerraceMesh.build_timber_steps_3d(
		feat_root, Rect2(11265.0, 4404.0, 215.0, 112.0), Vector2.LEFT, 0.0, 0.46, to_3d_fn, px_per_m
	)
	c6_steps_e.name = "C6EastTimberSteps"

	# 5. C7 Brabant Fens (0.0m) <-> Louvain (1.4m): carved stone staircase up to Brusselsepoort
	var c7_stairs := TerraceMesh.build_stone_staircase_3d(
		feat_root, Rect2(14145.0, 4406.0, 245.0, 108.0), Vector2.RIGHT, 0.0, 1.4, to_3d_fn, px_per_m
	)
	c7_stairs.name = "C7LouvainStoneStairs"

	# 6. C8 Louvain (1.4m) <-> Old Heverlee (2.8m): carved stone staircase + woodland timber steps
	var c8_stairs := TerraceMesh.build_stone_staircase_3d(
		feat_root, Rect2(15400.0, 5535.0, 100.0, 170.0), Vector2.DOWN, 1.4, 2.1, to_3d_fn, px_per_m
	)
	c8_stairs.name = "C8NaamsepoortStoneStairs"
	var c8_timber := TerraceMesh.build_timber_steps_3d(
		feat_root, Rect2(15400.0, 5710.0, 100.0, 160.0), Vector2.DOWN, 2.1, 2.8, to_3d_fn, px_per_m
	)
	c8_timber.name = "C8HeverleeTimberSteps"

	# 7. C9 Old Heverlee (2.8m) <-> Meuse Crossroads (4.2m): gorge plank bridge + stone/timber stairs
	var c9_br := TerraceMesh.build_gorge_plank_bridge_3d(
		feat_root, Rect2(16820.0, 6908.0, 196.0, 112.0), 3.5, to_3d_fn, px_per_m, true
	)
	c9_br.name = "C9MeuseGorgePlankBridge"
	var c9_timber := TerraceMesh.build_timber_steps_3d(
		feat_root, Rect2(16565.0, 6916.0, 250.0, 96.0), Vector2.RIGHT, 2.8, 3.5, to_3d_fn, px_per_m
	)
	c9_timber.name = "C9WestTimberSteps"
	var c9_stairs := TerraceMesh.build_stone_staircase_3d(
		feat_root, Rect2(17020.0, 6916.0, 240.0, 96.0), Vector2.RIGHT, 3.5, 4.2, to_3d_fn, px_per_m
	)
	c9_stairs.name = "C9MeuseStoneStairs"

	# 8. Animated white-foam waterfall curtains + per-gorge cascade rocks & plunge-pool foam across C6, C4, C9
	var rock_mat := HD2DLib.make_surface_material(TEX_STONE, 0.75, 0.92, Color(0.66, 0.70, 0.64), false)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.88, 0.96, 0.99, 0.84)
	fmat.roughness = 0.25
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.emission_enabled = true
	fmat.emission = Color(0.72, 0.90, 0.98)
	fmat.emission_energy_multiplier = 0.22
	var wf_idx: int = 0
	for gorge: Dictionary in TerraceField.WATERFALL_GORGES:
		var gid_r: String = str(gorge.get("id", "wf"))
		var wf_rock_st := SurfaceTool.new()
		wf_rock_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wf_foam_st := SurfaceTool.new()
		wf_foam_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_wf_decor := false
		for drop_var in gorge.get("waterfall_drops", []):
			var drop: Dictionary = drop_var
			var pa2: Vector2 = Vector2(drop["p_a"])
			var pb2: Vector2 = Vector2(drop["p_b"])
			var yt: float = float(drop["y_top"])
			var yb: float = float(drop["y_bot"])
			var wf := TerraceMesh.build_waterfall_curtain_3d(
				feat_root,
				pa2,
				pb2,
				yt,
				yb,
				to_3d_fn
			)
			wf.name = "WaterfallCurtain_%s_%d" % [gid_r, wf_idx]

			# Frame every waterfall lip with sculpted mossy cascade boulders & a frothy plunge-pool apron
			var h_drop: float = maxf(0.35, yt - yb)
			var mid2: Vector2 = (pa2 + pb2) * 0.5
			# Left & right stone abutment boulders hiding flat curtain edges
			for side_pt: Vector2 in [pa2, pb2]:
				var s_sign: float = -1.0 if side_pt == pa2 else 1.0
				_append_box_to_st(wf_rock_st, Atlas.global_2d_to_3d(side_pt + Vector2(s_sign * 8.0, -4.0), (yt + yb) * 0.5 + 0.08), Vector3(0.95, h_drop + 0.55, 0.92), 0.72)
				_append_box_to_st(wf_rock_st, Atlas.global_2d_to_3d(side_pt + Vector2(s_sign * 20.0, 10.0), yb + 0.24), Vector3(0.76, 0.62, 0.84), 0.78)
				_append_box_to_st(wf_rock_st, Atlas.global_2d_to_3d(side_pt + Vector2(-s_sign * 14.0, 14.0), yb + 0.14), Vector3(0.58, 0.42, 0.54), 0.80)
			# Crested stone weir lip & mid-stream split rock breaking up rectangular waterfall profile
			var span_m: float = pa2.distance_to(pb2) / px_per_m
			_append_box_to_st(wf_rock_st, Atlas.global_2d_to_3d(mid2 + Vector2(0.0, -10.0), yt - 0.14), Vector3(span_m + 0.35, 0.34, 0.48), 0.75)
			var split_x: float = lerpf(pa2.x, pb2.x, 0.36 if (wf_idx % 2 == 0) else 0.64)
			_append_box_to_st(wf_rock_st, Atlas.global_2d_to_3d(Vector2(split_x, mid2.y + 8.0), yb + h_drop * 0.28), Vector3(0.54, h_drop * 0.62 + 0.25, 0.56), 0.82)
			# Plunge-pool foaming whitewater cushion pads right at waterfall base
			_append_box_to_st(wf_foam_st, Atlas.global_2d_to_3d(mid2 + Vector2(0.0, 12.0), yb + 0.05), Vector3(span_m * 0.96, 0.10, 0.72), 0.9)
			_append_box_to_st(wf_foam_st, Atlas.global_2d_to_3d(mid2 + Vector2(-span_m * 9.0, 22.0), yb + 0.03), Vector3(span_m * 0.38, 0.06, 0.54), 0.9)
			_append_box_to_st(wf_foam_st, Atlas.global_2d_to_3d(mid2 + Vector2(span_m * 9.0, 24.0), yb + 0.03), Vector3(span_m * 0.34, 0.06, 0.48), 0.9)
			has_wf_decor = true
			wf_idx += 1
		if has_wf_decor:
			var rmi := MeshInstance3D.new()
			rmi.name = "WaterfallCascadeRocks_%s" % gid_r
			rmi.mesh = wf_rock_st.commit()
			rmi.material_override = rock_mat
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			feat_root.add_child(rmi)

			var fmi := MeshInstance3D.new()
			fmi.name = "WaterfallPlungeFoam_%s" % gid_r
			fmi.mesh = wf_foam_st.commit()
			fmi.material_override = fmat
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			feat_root.add_child(fmi)

	# Spatially batch all static staircase, timber-step, plank-bridge & cascade-rock meshes
	# (slashing 550+ always-live renderables down to distance-culled 36m spatial chunks!)
	HD2DLib.MeshBatcher.bake_static_diorama_meshes(feat_root, {}, 36.0)
	var sbc := feat_root.get_node_or_null("StaticBatchedChunks")
	if sbc != null:
		for ch in sbc.get_children():
			if ch is MeshInstance3D:
				var cmi := ch as MeshInstance3D
				if cmi.visibility_range_end <= 0.0:
					cmi.visibility_range_end = 155.0
					cmi.visibility_range_end_margin = 16.0


func _heraldry_color(tag: String) -> Color:
	match tag:
		"bruges": return Color(0.76, 0.22, 0.20)
		"outskirts": return Color(0.32, 0.54, 0.66)
		"sanctuary": return Color(0.24, 0.32, 0.56)
		"wilds": return Color(0.20, 0.44, 0.26)
		"ghent": return Color(0.86, 0.72, 0.24)
		"brabant": return Color(0.42, 0.58, 0.30)
		"louvain": return Color(0.74, 0.24, 0.26)
		"heverlee": return Color(0.62, 0.44, 0.22)
		"meuse": return Color(0.78, 0.56, 0.26)
		_: return Color(0.78, 0.68, 0.46)


func _build_borderland_landmarks_and_wayfinding(parent: Node3D) -> void:
	## Builds all 18 canonical open-world landmarks, diegetic crossroads fingerposts,
	## limestone league-milestones, and gorge/stairway guard bollards from WorldAtlasData
	## merged into just 7 batched ArrayMesh draw calls + 1 animated windmill sail hub.
	var lm_root := Node3D.new()
	lm_root.name = "BorderlandLandmarks"
	parent.add_child(lm_root)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brick := SurfaceTool.new()
	st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_oak := SurfaceTool.new()
	st_oak.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_timber := SurfaceTool.new()
	st_timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_slate := SurfaceTool.new()
	st_slate.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_color := SurfaceTool.new()
	st_color.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var counts := {"stone": 0, "brick": 0, "oak": 0, "timber": 0, "slate": 0, "color": 0, "glow": 0}

	for lm: Dictionary in Atlas.BORDERLAND_LANDMARKS:
		var kind: String = str(lm.get("kind", ""))
		var p2d: Vector2 = Vector2(lm["pos"])
		var gy: float = TerrainHeight.sample_height(p2d)
		var base_p3: Vector3 = Atlas.global_2d_to_3d(p2d, gy)
		var yaw: float = deg_to_rad(float(lm.get("yaw_deg", 0.0)))
		var xf_base := Transform3D(Basis(Vector3.UP, yaw), base_p3)

		match kind:
			"fingerpost":
				# Carved oak crossroads fingerpost + limestone base plinth + heraldic pointed arms + crook lantern
				_append_xform_box(st_stone, Transform3D(Basis.IDENTITY, base_p3 + Vector3(0.0, 0.16, 0.0)), Vector3(0.68, 0.36, 0.68), 0.80)
				_append_xform_box(st_timber, Transform3D(Basis.IDENTITY, base_p3 + Vector3(0.0, 1.48, 0.0)), Vector3(0.20, 2.72, 0.20), 0.85)
				_append_xform_box(st_slate, Transform3D(Basis.IDENTITY, base_p3 + Vector3(0.0, 2.88, 0.0)), Vector3(0.36, 0.12, 0.36), 0.85)
				counts["stone"] += 1
				counts["timber"] += 1
				counts["slate"] += 1

				var arms: Array = lm.get("arms", [])
				for ai in range(arms.size()):
					var arm_d: Dictionary = arms[ai]
					var dir2: Vector2 = Vector2(arm_d.get("dir", Vector2.RIGHT)).normalized()
					var arm_yaw: float = atan2(dir2.x, dir2.y)
					var arm_y: float = 2.48 - float(ai) * 0.30
					var arm_xf := Transform3D(Basis(Vector3.UP, arm_yaw), base_p3 + Vector3(0.0, arm_y, 0.0))
					_append_xform_box(st_oak, arm_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.54)), Vector3(0.09, 0.22, 0.96), 0.90)
					_append_vcol_box(st_color, arm_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.98)), Vector3(0.11, 0.19, 0.20), _heraldry_color(str(arm_d.get("heraldry", ""))))
					counts["oak"] += 1
					counts["color"] += 1

				# Wrought-iron crook & hanging warm brass dusk lantern
				_append_vcol_box(st_color, Transform3D(Basis.IDENTITY, base_p3 + Vector3(0.24, 2.66, 0.0)), Vector3(0.42, 0.06, 0.06), Color(0.18, 0.19, 0.22))
				_append_vcol_box(st_color, Transform3D(Basis.IDENTITY, base_p3 + Vector3(0.42, 2.58, 0.0)), Vector3(0.18, 0.07, 0.18), Color(0.22, 0.22, 0.25))
				_append_xform_box(st_glow, Transform3D(Basis.IDENTITY, base_p3 + Vector3(0.42, 2.44, 0.0)), Vector3(0.15, 0.22, 0.15), 0.80)
				counts["color"] += 1
				counts["glow"] += 1

			"windmill":
				# Classic Flemish Post-Windmill ("Standerdmolen") with brick trestle, oak millhouse, slate roof & rotating sails
				_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.65, 0.0)), Vector3(3.2, 1.4, 3.2), 0.65)
				for sx: float in [-1.25, 1.25]:
					for sz: float in [-1.25, 1.25]:
						_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(sx, 1.55, sz)), Vector3(0.32, 1.2, 0.32), 0.80)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.85, 0.0)), Vector3(0.65, 2.2, 0.65), 0.80)
				_append_xform_box(st_oak, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.55, 0.0)), Vector3(2.85, 3.25, 3.10), 0.62)
				# Steep Flemish cap roof & tailpole staircase
				_append_xform_box(st_slate, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 5.45, 0.0)), Vector3(3.05, 0.72, 3.30), 0.68)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 6.02, 0.0)), Vector3(1.95, 0.56, 3.15), 0.68)
				_append_xform_box(st_oak, xf_base * Transform3D(Basis(Vector3.RIGHT, 0.52), Vector3(0.0, 1.45, -2.15)), Vector3(1.15, 0.20, 2.75), 0.78)
				# Warm miller's window & grain sacks
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(1.46, 3.45, 0.40)), Vector3(0.08, 0.52, 0.42), 0.8)
				_append_vcol_box(st_color, xf_base * Transform3D(Basis.IDENTITY, Vector3(-1.85, 0.42, 0.85)), Vector3(0.62, 0.78, 0.54), Color(0.76, 0.68, 0.50))
				_append_vcol_box(st_color, xf_base * Transform3D(Basis.IDENTITY, Vector3(-2.35, 0.36, 0.42)), Vector3(0.54, 0.64, 0.50), Color(0.70, 0.62, 0.46))
				counts["brick"] += 1
				counts["timber"] += 1
				counts["oak"] += 1
				counts["slate"] += 1
				counts["glow"] += 1
				counts["color"] += 1

				# Animated wooden sail hub (1 single batched MeshInstance3D rotated gently in _process)
				var sail_hub := Node3D.new()
				sail_hub.name = "WindmillSails_%s" % str(lm["id"])
				sail_hub.transform = xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.35, 1.78))
				var sail_st := SurfaceTool.new()
				sail_st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_append_vcol_box(sail_st, Transform3D.IDENTITY, Vector3(0.36, 0.36, 0.42), Color(0.28, 0.21, 0.15))
				for ang_deg: float in [0.0, 90.0, 180.0, 270.0]:
					var rxf := Transform3D(Basis(Vector3.BACK, deg_to_rad(ang_deg)), Vector3.ZERO)
					_append_vcol_box(sail_st, rxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.65, 0.0)), Vector3(0.14, 3.30, 0.10), Color(0.32, 0.23, 0.15))
					_append_vcol_box(sail_st, rxf * Transform3D(Basis.IDENTITY, Vector3(0.34, 1.95, 0.03)), Vector3(0.56, 2.35, 0.04), Color(0.86, 0.81, 0.70))
				var sail_mi := MeshInstance3D.new()
				sail_mi.mesh = sail_st.commit()
				var sail_mat := StandardMaterial3D.new()
				sail_mat.vertex_color_use_as_albedo = true
				sail_mat.vertex_color_is_srgb = true
				sail_mat.roughness = 0.86
				sail_mi.material_override = sail_mat
				sail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				sail_hub.add_child(sail_mi)
				lm_root.add_child(sail_hub)
				_windmill_sail_hubs.append(sail_hub)

			"lockhouse", "tollhouse":
				# Stepped-gable Flemish brick watchbox / canal lock-cottage with slate roof, chimney & crates
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.26, 0.0)), Vector3(3.8, 0.56, 3.0), 0.72)
				_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.50, 0.0)), Vector3(3.5, 2.05, 2.7), 0.68)
				for g_sz: float in [-1.30, 1.30]:
					_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.82, g_sz)), Vector3(2.65, 0.62, 0.24), 0.72)
					_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.34, g_sz)), Vector3(1.55, 0.52, 0.24), 0.72)
					_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.76, g_sz)), Vector3(0.66, 0.36, 0.24), 0.72)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis(Vector3.FORWARD, 0.58), Vector3(-0.92, 3.05, 0.0)), Vector3(2.15, 0.18, 2.88), 0.70)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis(Vector3.FORWARD, -0.58), Vector3(0.92, 3.05, 0.0)), Vector3(2.15, 0.18, 2.88), 0.70)
				_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(1.15, 3.65, -0.65)), Vector3(0.55, 1.45, 0.55), 0.78)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.12, 1.38)), Vector3(0.92, 1.56, 0.12), 0.85)
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(-1.05, 1.56, 1.38)), Vector3(0.56, 0.62, 0.08), 0.8)
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(1.05, 1.56, 1.38)), Vector3(0.56, 0.62, 0.08), 0.8)
				# Stacked trade crates & herring casks beside the doorway
				_append_xform_box(st_oak, xf_base * Transform3D(Basis.IDENTITY, Vector3(-2.22, 0.42, 0.55)), Vector3(0.76, 0.74, 0.72), 0.82)
				_append_xform_box(st_oak, xf_base * Transform3D(Basis.IDENTITY, Vector3(-2.15, 1.06, 0.52)), Vector3(0.58, 0.54, 0.56), 0.85)
				_append_xform_cyl(st_oak, xf_base * Transform3D(Basis.IDENTITY, Vector3(2.18, 0.44, 0.75)), 0.30, 0.32, 0.82, 0.82, 8)
				counts["stone"] += 1
				counts["brick"] += 1
				counts["slate"] += 1
				counts["timber"] += 1
				counts["glow"] += 1
				counts["oak"] += 1

			"signal_cairn":
				# Brotherhood highland stone obelisk with faint royal-gold inlaid seam & stacked cliff cairn stones
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 0.0)), Vector3(2.10, 0.56, 2.10), 0.70)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.78, 0.0)), Vector3(1.42, 0.56, 1.42), 0.75)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.15, 0.0)), Vector3(0.78, 2.35, 0.78), 0.78)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.48, 0.0)), Vector3(0.52, 0.42, 0.52), 0.82)
				# Subtle royal-gold filigree vertical inlay echoing the Golden Prophecy & Brotherhood mark
				_append_vcol_box(st_color, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.10, 0.41)), Vector3(0.12, 1.85, 0.05), Color(0.92, 0.76, 0.28))
				_append_vcol_box(st_color, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.10, -0.41)), Vector3(0.12, 1.85, 0.05), Color(0.92, 0.76, 0.28))
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.74, 0.0)), Vector3(0.28, 0.18, 0.28), 0.8)
				counts["stone"] += 1
				counts["slate"] += 1
				counts["color"] += 1
				counts["glow"] += 1

			"ruined_tower":
				# Dramatic weathered borderland stone watchtower ruin crowning the C5 north-Ghent ridge
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.45, 0.0)), Vector3(4.8, 1.0, 4.8), 0.58)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.35, 0.0)), Vector3(3.8, 5.1, 3.8), 0.56)
				# Broken crenellated parapet walls & fallen masonry chunks
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(-1.45, 6.25, -1.45)), Vector3(1.1, 1.25, 1.1), 0.68)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(1.45, 6.05, -1.45)), Vector3(1.1, 0.85, 1.1), 0.68)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(-1.45, 5.95, 1.45)), Vector3(1.1, 0.65, 1.1), 0.68)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis(Vector3.UP, 0.45), Vector3(2.95, 0.42, 1.65)), Vector3(1.15, 0.82, 0.92), 0.72)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis(Vector3.UP, -0.35), Vector3(-2.85, 0.35, 2.05)), Vector3(0.95, 0.68, 0.85), 0.72)
				# Timber lookout scaffolding & dusk signal brazier on the broken parapet
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 5.65, 0.0)), Vector3(3.3, 0.18, 3.3), 0.76)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis(Vector3.RIGHT, 0.36), Vector3(2.15, 2.25, 0.0)), Vector3(0.18, 4.6, 0.18), 0.80)
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(-1.45, 6.96, -1.45)), Vector3(0.42, 0.28, 0.42), 0.8)
				counts["stone"] += 1
				counts["timber"] += 1
				counts["glow"] += 1

			"woodcutter_camp":
				# Pines Spur woodcutter's lean-to shelter, stacked debarked pine logs, chopping block & glowing stone hearth
				for sx: float in [-1.55, 1.55]:
					_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(sx, 1.18, -0.85)), Vector3(0.20, 2.36, 0.20), 0.85)
					_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(sx, 0.88, 0.85)), Vector3(0.20, 1.76, 0.20), 0.85)
				_append_xform_box(st_oak, xf_base * Transform3D(Basis(Vector3.RIGHT, 0.32), Vector3(0.0, 2.08, 0.0)), Vector3(3.55, 0.16, 2.25), 0.72)
				# Stacked pine log pyramid beside the shelter
				for row in range(3):
					var cnt: int = 3 - row
					for li in range(cnt):
						var lx: float = 2.65 + (float(li) - float(cnt - 1) * 0.5) * 0.42
						var ly: float = 0.22 + float(row) * 0.35
						_append_xform_cyl(st_timber, xf_base * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(lx, ly, 0.10)), 0.18, 0.19, 2.20, 0.82, 7)
				# Chopping stump + stone campfire ring + smoldering embers
				_append_xform_cyl(st_oak, xf_base * Transform3D(Basis.IDENTITY, Vector3(-2.15, 0.32, 0.82)), 0.34, 0.38, 0.64, 0.84, 8)
				_append_xform_cyl(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(-0.35, 0.14, 2.25)), 0.68, 0.76, 0.28, 0.80, 8)
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(-0.35, 0.26, 2.25)), Vector3(0.56, 0.24, 0.56), 0.8)
				counts["timber"] += 1
				counts["oak"] += 1
				counts["stone"] += 1
				counts["glow"] += 1
				_build_wayside_stop_fx(lm_root, lm, xf_base)

			"fisherman_jetty":
				# C6 Marsh Fisherman's timber stilt-jetty, wicker eel-traps, drying rack & marsh lantern post
				var deck_y: float = maxf(0.18, gy + 0.04)
				var jbase := Vector3(base_p3.x, deck_y, base_p3.z)
				_append_xform_box(st_oak, Transform3D(Basis.IDENTITY, jbase + Vector3(1.15, 0.0, 0.0)), Vector3(2.90, 0.16, 1.55), 0.78)
				for px_o: float in [-0.10, 1.15, 2.40]:
					for pz_o: float in [-0.66, 0.66]:
						_append_xform_box(st_timber, Transform3D(Basis.IDENTITY, jbase + Vector3(px_o, -0.58, pz_o)), Vector3(0.18, 1.52, 0.18), 0.85)
				# Net drying frame & eel baskets + dusk bank lantern
				_append_xform_box(st_timber, Transform3D(Basis.IDENTITY, jbase + Vector3(-0.65, 1.15, -0.45)), Vector3(0.14, 2.25, 0.14), 0.85)
				_append_xform_box(st_timber, Transform3D(Basis.IDENTITY, jbase + Vector3(-0.65, 1.15, 0.55)), Vector3(0.14, 2.25, 0.14), 0.85)
				_append_xform_box(st_timber, Transform3D(Basis.IDENTITY, jbase + Vector3(-0.65, 2.15, 0.05)), Vector3(0.12, 0.12, 1.20), 0.85)
				_append_vcol_box(st_color, Transform3D(Basis.IDENTITY, jbase + Vector3(-0.65, 1.45, 0.05)), Vector3(0.06, 1.25, 0.96), Color(0.68, 0.64, 0.52))
				_append_xform_cyl(st_oak, Transform3D(Basis.IDENTITY, jbase + Vector3(0.55, 0.30, -0.35)), 0.24, 0.28, 0.48, 0.86, 8)
				_append_xform_box(st_timber, Transform3D(Basis.IDENTITY, jbase + Vector3(2.40, 0.88, 0.66)), Vector3(0.14, 1.68, 0.14), 0.86)
				_append_xform_box(st_glow, Transform3D(Basis.IDENTITY, jbase + Vector3(2.40, 1.76, 0.66)), Vector3(0.18, 0.24, 0.18), 0.8)
				counts["oak"] += 1
				counts["timber"] += 1
				counts["color"] += 1
				counts["glow"] += 1

			"wayside_shrine":
				# Classic Flemish Roadside Niche-Chapel ("Veldkapel") with stepped brick gable, votive niche & pilgrim bench
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, 0.0)), Vector3(2.15, 0.48, 1.95), 0.78)
				_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.38, -0.18)), Vector3(1.65, 1.96, 1.28), 0.76)
				_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(-0.62, 1.38, 0.56)), Vector3(0.40, 1.96, 0.34), 0.78)
				_append_xform_box(st_brick, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.62, 1.38, 0.56)), Vector3(0.40, 1.96, 0.34), 0.78)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.96, 0.48)), Vector3(0.90, 0.16, 0.42), 0.84)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis(Vector3.FORWARD, 0.55), Vector3(-0.55, 2.66, 0.05)), Vector3(1.25, 0.16, 1.85), 0.76)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis(Vector3.FORWARD, -0.55), Vector3(0.55, 2.66, 0.05)), Vector3(1.25, 0.16, 1.85), 0.76)
				# Warm votive candle inside the arched niche + oak pilgrim bench beside chapel
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.22, 0.46)), Vector3(0.24, 0.36, 0.20), 0.8)
				_append_xform_box(st_oak, xf_base * Transform3D(Basis.IDENTITY, Vector3(1.95, 0.46, 0.25)), Vector3(1.45, 0.12, 0.48), 0.84)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(1.40, 0.22, 0.25)), Vector3(0.14, 0.44, 0.42), 0.85)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(2.50, 0.22, 0.25)), Vector3(0.14, 0.44, 0.42), 0.85)
				counts["stone"] += 1
				counts["brick"] += 1
				counts["slate"] += 1
				counts["glow"] += 1
				counts["oak"] += 1
				counts["timber"] += 1
				_build_wayside_stop_fx(lm_root, lm, xf_base)

			"abbey_cross":
				# Carved limestone Louvain Abbey boundary cross on stepped plinth + covered timber pilgrim well
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, 0.0)), Vector3(1.75, 0.38, 1.75), 0.78)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.56, 0.0)), Vector3(1.12, 0.40, 1.12), 0.80)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.92, 0.0)), Vector3(0.36, 2.45, 0.36), 0.82)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.48, 0.0)), Vector3(1.38, 0.34, 0.34), 0.82)
				# Covered timber pilgrim well just west of the cross
				var woff := Vector3(-2.45, 0.0, 0.35)
				_append_xform_cyl(st_stone, xf_base * Transform3D(Basis.IDENTITY, woff + Vector3(0.0, 0.46, 0.0)), 0.72, 0.78, 0.92, 0.80, 10)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, woff + Vector3(-0.68, 1.38, 0.0)), Vector3(0.14, 1.75, 0.14), 0.86)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, woff + Vector3(0.68, 1.38, 0.0)), Vector3(0.14, 1.75, 0.14), 0.86)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis(Vector3.RIGHT, 0.48), Vector3(woff.x, 2.34, woff.z - 0.38)), Vector3(1.72, 0.14, 0.96), 0.78)
				_append_xform_box(st_slate, xf_base * Transform3D(Basis(Vector3.RIGHT, -0.48), Vector3(woff.x, 2.34, woff.z + 0.38)), Vector3(1.72, 0.14, 0.96), 0.78)
				counts["stone"] += 1
				counts["timber"] += 1
				counts["slate"] += 1

			"watch_beacon":
				# Meuse Frontier Stone Watch-Beacon (iron fire-basket brazier) + caravanserai hitching rail & stone water trough
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.32, 0.0)), Vector3(2.35, 0.68, 2.35), 0.72)
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.42, 0.0)), Vector3(1.48, 1.65, 1.48), 0.76)
				_append_vcol_box(st_color, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.52, 0.0)), Vector3(1.05, 0.56, 1.05), Color(0.18, 0.19, 0.22))
				_append_xform_box(st_glow, xf_base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.66, 0.0)), Vector3(0.84, 0.48, 0.84), 0.8)
				# Caravanserai oak hitching rail & stone horse water trough
				_append_xform_box(st_stone, xf_base * Transform3D(Basis.IDENTITY, Vector3(2.45, 0.34, 0.75)), Vector3(1.65, 0.68, 0.78), 0.80)
				_append_vcol_box(st_color, xf_base * Transform3D(Basis.IDENTITY, Vector3(2.45, 0.64, 0.75)), Vector3(1.38, 0.10, 0.52), Color(0.18, 0.42, 0.56))
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(1.72, 0.58, -0.55)), Vector3(0.16, 1.16, 0.16), 0.86)
				_append_xform_box(st_timber, xf_base * Transform3D(Basis.IDENTITY, Vector3(3.18, 0.58, -0.55)), Vector3(0.16, 1.16, 0.16), 0.86)
				_append_xform_box(st_oak, xf_base * Transform3D(Basis.IDENTITY, Vector3(2.45, 1.04, -0.55)), Vector3(1.78, 0.12, 0.12), 0.86)
				counts["stone"] += 1
				counts["color"] += 1
				counts["glow"] += 1
				counts["timber"] += 1
				counts["oak"] += 1
				_build_wayside_stop_fx(lm_root, lm, xf_base)

	# Carved limestone league-milestones & oak guard-bollards framing bridge & staircase approaches
	var milestone_pts: Array[Vector2] = [
		Vector2(3354.0, 3140.0),  # C2-C3 mid towpath milestone
		Vector2(4580.0, 4496.0),  # C3 east approach to Ghent Brugsepoort
		Vector2(7390.0, 1188.0),  # C4 west gorge bridge head
		Vector2(7654.0, 1344.0),  # C4 east stone stairs head
		Vector2(9180.0, 2660.0),  # C5 Ghent north forest gate approach
		Vector2(10120.0, 2536.0), # C5 east spur timber steps milestone
		Vector2(11036.0, 4376.0), # C6 west bridge north guard stone
		Vector2(11036.0, 4544.0), # C6 west bridge south guard stone
		Vector2(11284.0, 4376.0), # C6 east bridge north guard stone
		Vector2(11284.0, 4544.0), # C6 east bridge south guard stone
		Vector2(14140.0, 4532.0), # C7 Louvain Brusselsepoort stair foot
		Vector2(15382.0, 5832.0), # C8 Old Heverlee oak trailhead stone
		Vector2(16796.0, 6888.0), # C9 Meuse gorge west bridge head
		Vector2(17036.0, 7036.0), # C9 Meuse gorge east stairs head
	]
	for mp: Vector2 in milestone_pts:
		var my: float = TerrainHeight.sample_height(mp)
		var mp3: Vector3 = Atlas.global_2d_to_3d(mp, my)
		_append_xform_box(st_stone, Transform3D(Basis.IDENTITY, mp3 + Vector3(0.0, 0.36, 0.0)), Vector3(0.42, 0.78, 0.32), 0.82)
		_append_xform_box(st_stone, Transform3D(Basis.IDENTITY, mp3 + Vector3(0.0, 0.80, 0.0)), Vector3(0.32, 0.14, 0.28), 0.85)
		counts["stone"] += 1

	# Commit each populated material bucket as ONE batched MeshInstance3D
	if counts["stone"] > 0:
		var mi := MeshInstance3D.new()
		mi.name = "BorderlandLandmarks_Stone"
		mi.mesh = st_stone.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_STONE, 0.72, 0.90, Color(0.86, 0.85, 0.81), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		lm_root.add_child(mi)
	if counts["brick"] > 0:
		var mi := MeshInstance3D.new()
		mi.name = "BorderlandLandmarks_Brick"
		mi.mesh = st_brick.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_BRICK, 0.72, 0.88, Color(0.88, 0.80, 0.74), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		lm_root.add_child(mi)
	if counts["oak"] > 0:
		var mi := MeshInstance3D.new()
		mi.name = "BorderlandLandmarks_Oak"
		mi.mesh = st_oak.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_OAK, 0.80, 0.86, Color(0.86, 0.76, 0.62), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		lm_root.add_child(mi)
	if counts["timber"] > 0:
		var mi := MeshInstance3D.new()
		mi.name = "BorderlandLandmarks_Timber"
		mi.mesh = st_timber.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_TIMBER, 0.82, 0.88, Color(0.82, 0.74, 0.64), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		lm_root.add_child(mi)
	if counts["slate"] > 0:
		var mi := MeshInstance3D.new()
		mi.name = "BorderlandLandmarks_Slate"
		mi.mesh = st_slate.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_SLATE, 0.75, 0.86, Color(0.74, 0.78, 0.84), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		lm_root.add_child(mi)
	if counts["color"] > 0:
		var cmat := StandardMaterial3D.new()
		cmat.vertex_color_use_as_albedo = true
		cmat.vertex_color_is_srgb = true
		cmat.roughness = 0.78
		cmat.metallic = 0.14
		var mi := MeshInstance3D.new()
		mi.name = "BorderlandLandmarks_Heraldry"
		mi.mesh = st_color.commit()
		mi.material_override = cmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lm_root.add_child(mi)
	if counts["glow"] > 0:
		_warm_glow_mat = StandardMaterial3D.new()
		_warm_glow_mat.albedo_color = Color(0.98, 0.82, 0.42)
		_warm_glow_mat.roughness = 0.28
		_warm_glow_mat.emission_enabled = true
		_warm_glow_mat.emission = Color(1.0, 0.72, 0.26)
		_warm_glow_mat.emission_energy_multiplier = 0.85
		var mi := MeshInstance3D.new()
		mi.name = "BorderlandLandmarks_WarmGlow"
		mi.mesh = st_glow.commit()
		mi.material_override = _warm_glow_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lm_root.add_child(mi)


func _build_overworld_forests_and_boulders(parent: Node3D) -> void:
	# Pre-expanded exclusion buffers so foliage/trees/fences dress narrow borderland seams (C6..C9)
	# while NEVER obstructing cities, roads, stairs, bridges, or handcrafted borderland landmarks.
	var region_excl: Array[Rect2] = []
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		var rpad: float = 84.0 if rid == "bruges_city" else 48.0
		region_excl.append(Atlas.get_region_rect(rid).grow(rpad))

	var road_excl: Array[Rect2] = []
	var water_excl: Array[Rect2] = []
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		for rd_var in conn.get("roads", []):
			road_excl.append(Rect2(rd_var).grow(52.0))
		for br_var in conn.get("bridge_rects", []):
			road_excl.append(Rect2(br_var).grow(62.0))
		for wr_var in conn.get("water_rects", []):
			water_excl.append(Rect2(wr_var).grow(18.0))
	road_excl.append(Rect2(5160.0, 1140.0, 220.0, 240.0))

	# Keep handcrafted borderland landmarks clear of random scattered trees
	var landmark_excl: Array[Rect2] = []
	for lm: Dictionary in Atlas.BORDERLAND_LANDMARKS:
		var lp: Vector2 = Vector2(lm["pos"])
		var lkind: String = str(lm.get("kind", ""))
		var lrad: float = 42.0 if lkind == "fingerpost" else (68.0 if lkind == "fisherman_jetty" else 108.0)
		landmark_excl.append(Rect2(lp - Vector2(lrad, lrad), Vector2(lrad * 2.0, lrad * 2.0)))

	var height_fn := func(wx: float, wy: float) -> float:
		return TerraceField.sample_terrace_height(Vector2(wx, wy))

	var to_3d_fn := func(wx: float, wy: float, h: float) -> Vector3:
		return Atlas.global_2d_to_3d(Vector2(wx, wy), h)

	var is_excluded_fn := func(wx: float, wy: float) -> bool:
		var p := Vector2(wx, wy)
		if p.x < 120.0 or p.y < -180.0:
			return true
		if TerraceField.sample_terrace_height(p) < -0.2:
			return true
		for r: Rect2 in region_excl:
			if r.has_point(p):
				return true
		for lr: Rect2 in landmark_excl:
			if lr.has_point(p):
				return true
		return false

	var is_road_fn := func(wx: float, wy: float) -> bool:
		var p := Vector2(wx, wy)
		if TerraceField.is_on_stair_or_ramp(p):
			return true
		for rd: Rect2 in road_excl:
			if rd.has_point(p):
				return true
		return false

	var is_water_fn := func(wx: float, wy: float) -> bool:
		var p := Vector2(wx, wy)
		for wr: Rect2 in water_excl:
			if wr.has_point(p):
				return true
		for gorge: Dictionary in TerraceField.WATERFALL_GORGES:
			if Rect2(gorge["channel_rect"]).has_point(p):
				return true
		return false

	FoliageScatter.scatter_along_terraces(
		parent,
		Rect2(120.0, -180.0, 19980.0, 8460.0),
		175.0,
		height_fn,
		to_3d_fn,
		{
			"name_prefix": "OverworldOctoFoliage",
			"seed": 14250917,
			"density": 1.25,
			"probe_px": 110.0,
			"cliff_delta_m": 0.68,
			"tree_min_elev": -0.05,
			"tree_spacing_px": 215.0,
			"pine_ratio": 0.56,
			"spawn_trees": true,
			"spawn_fences": true,
			"max_flora": 4800,
			"max_trees": 640,
			"is_road_fn": is_road_fn,
			"is_water_fn": is_water_fn,
			"is_excluded_fn": is_excluded_fn,
		}
	)


func _build_kingdom_hlod_silhouettes(hlod_root: Node3D) -> void:
	# Compact, accurately-proportioned weathered stone/brick/slate distant landmark silhouettes.
	# Controlled exclusively by WorldStreamManager via set_hlod_region_visible(rid, vis) so
	# mounted cities NEVER have HLOD proxies overlapping real buildings!
	var stone_mat: StandardMaterial3D = HD2DLib.make_surface_material(TEX_STONE, 0.35, 0.94, Color(0.68, 0.65, 0.60), false)
	var brick_mat: StandardMaterial3D = HD2DLib.make_surface_material(TEX_BRICK, 0.38, 0.92, Color(0.74, 0.56, 0.48), false)
	var slate_mat: StandardMaterial3D = HD2DLib.make_surface_material(TEX_SLATE, 0.40, 0.90, Color(0.46, 0.50, 0.56), false)

	# 1. Bruges Belfry & Cloth Hall (bruges_city)
	var bruges_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 3.0, 0.0), "sz": Vector3(9.0, 6.0, 5.2), "mat": brick_mat},
		{"type": "box", "pos": Vector3(0.0, 9.5, 0.0), "sz": Vector3(3.2, 8.0, 3.2), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(0.0, 15.2, 0.0), "rt": 1.1, "rb": 1.5, "h": 3.6, "mat": slate_mat},
	])
	_register_hlod("bruges_city", "HLOD_BrugesBelfry", Vector2(1440.0, 1080.0), TerrainHeight.get_region_base_elevation("bruges_city"), bruges_mesh, hlod_root)

	# 2. Ghent Three Towers (ghent_city)
	var ghent_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(-9.5, 5.5, -2.5), "sz": Vector3(4.8, 11.0, 4.8), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(-9.5, 13.2, -2.5), "rt": 0.25, "rb": 2.2, "h": 4.5, "mat": slate_mat},
		{"type": "box", "pos": Vector3(0.0, 7.5, 0.0), "sz": Vector3(3.8, 15.0, 3.8), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(0.0, 17.5, 0.0), "rt": 0.2, "rb": 1.9, "h": 5.0, "mat": slate_mat},
		{"type": "box", "pos": Vector3(10.0, 6.8, 2.5), "sz": Vector3(5.0, 13.6, 5.0), "mat": stone_mat},
		{"type": "box", "pos": Vector3(14.5, 3.6, 2.5), "sz": Vector3(7.5, 7.2, 4.6), "mat": brick_mat},
	])
	_register_hlod("ghent_city", "HLOD_GhentThreeTowers", Vector2(8140.0, 5380.0), TerrainHeight.get_region_base_elevation("ghent_city"), ghent_mesh, hlod_root)

	# 3. Louvain Stadhuis & St. Peter's (louvain)
	var louvain_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 3.8, 0.0), "sz": Vector3(8.5, 7.6, 4.6), "mat": stone_mat},
		{"type": "box", "pos": Vector3(0.0, 8.6, 0.0), "sz": Vector3(8.8, 2.4, 4.2), "mat": slate_mat},
		{"type": "box", "pos": Vector3(-5.0, 6.0, -6.5), "sz": Vector3(5.2, 12.0, 5.2), "mat": stone_mat},
	])
	_register_hlod("louvain", "HLOD_LouvainStadhuis", Vector2(15450.0, 4470.0), TerrainHeight.get_region_base_elevation("louvain"), louvain_mesh, hlod_root)

	# 4. Brotherhood Sanctuary Cliff Aviary (sanctuary)
	var sanc_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 3.2, 0.0), "sz": Vector3(8.0, 6.4, 5.5), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(-3.2, 7.8, -1.5), "rt": 1.4, "rb": 1.6, "h": 4.2, "mat": slate_mat},
	])
	_register_hlod("sanctuary", "HLOD_SanctuaryKeep", Vector2(6180.0, 1314.0), TerrainHeight.get_region_base_elevation("sanctuary"), sanc_mesh, hlod_root)

	# 5. Whispering Pines Frontier Watchtower (wilds — auto-hidden when mounted)
	var wilds_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 4.2, 0.0), "sz": Vector3(4.6, 8.4, 4.6), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(0.0, 10.2, 0.0), "rt": 0.4, "rb": 2.6, "h": 3.8, "mat": slate_mat},
		{"type": "box", "pos": Vector3(-4.2, 2.2, 1.5), "sz": Vector3(4.2, 4.4, 3.6), "mat": brick_mat},
	])
	_register_hlod("wilds", "HLOD_WildsWatchtower", Vector2(10420.0, 420.0), TerrainHeight.get_region_base_elevation("wilds"), wilds_mesh, hlod_root)

	# 6. Brabant Reed-Fens Stepped-Gable Watermill (brabant_fens — auto-hidden when mounted)
	var fens_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 2.2, 0.0), "sz": Vector3(6.2, 4.4, 4.4), "mat": brick_mat},
		{"type": "box", "pos": Vector3(0.0, 5.2, 0.0), "sz": Vector3(5.6, 1.8, 4.6), "mat": slate_mat},
		{"type": "box", "pos": Vector3(4.6, 1.8, -1.8), "sz": Vector3(4.2, 3.6, 3.4), "mat": stone_mat},
	])
	_register_hlod("brabant_fens", "HLOD_BrabantWatermill", Vector2(12540.0, 4390.0), TerrainHeight.get_region_base_elevation("brabant_fens"), fens_mesh, hlod_root)

	# 7. Meuse Crossroads Hilltop Manor & Toll-Tower (meuse_crossroads — auto-hidden when mounted)
	var meuse_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 3.4, 0.0), "sz": Vector3(8.2, 6.8, 4.8), "mat": brick_mat},
		{"type": "box", "pos": Vector3(0.0, 7.6, 0.0), "sz": Vector3(8.4, 2.0, 4.2), "mat": slate_mat},
		{"type": "cyl", "pos": Vector3(-5.8, 5.6, 2.2), "rt": 1.3, "rb": 1.6, "h": 9.2, "mat": stone_mat},
	])
	_register_hlod("meuse_crossroads", "HLOD_MeuseManorTower", Vector2(18960.0, 6680.0), TerrainHeight.get_region_base_elevation("meuse_crossroads"), meuse_mesh, hlod_root)

	# 8. Namur Cliff-Citadel Horizon Silhouette (Eastern Frontier beyond Meuse Crossroads)
	var namur_p2d := Vector2(21000.0, 6964.0)
	var namur_h: float = TerrainHeight.sample_height(namur_p2d)
	var namur_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 4.5, 0.0), "sz": Vector3(16.0, 9.0, 11.0), "mat": stone_mat},
		{"type": "box", "pos": Vector3(1.5, 11.0, -1.5), "sz": Vector3(8.5, 5.5, 6.5), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(-3.8, 13.5, 2.0), "rt": 1.6, "rb": 2.0, "h": 7.5, "mat": slate_mat},
	])
	_register_hlod("namur_horizon", "HLOD_NamurCitadel", namur_p2d, namur_h - 0.5, namur_mesh, hlod_root)

	# 9. Distant Ardennes Ridge Abbey & Watch-Spire Horizon Silhouette (SE frontier vista)
	var ard_p2d := Vector2(20400.0, 9120.0)
	var ard_h: float = TerrainHeight.sample_height(ard_p2d)
	var ard_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 4.0, 0.0), "sz": Vector3(12.0, 8.0, 6.4), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(3.2, 11.5, 0.0), "rt": 0.45, "rb": 2.2, "h": 9.0, "mat": slate_mat},
		{"type": "box", "pos": Vector3(-4.2, 6.8, -1.2), "sz": Vector3(4.2, 5.6, 4.2), "mat": stone_mat},
	])
	_register_hlod("ardennes_horizon", "HLOD_ArdennesSpire", ard_p2d, ard_h - 0.5, ard_mesh, hlod_root)


func _build_hlod_mesh(parts: Array[Dictionary]) -> ArrayMesh:
	var by_mat: Dictionary = {}
	for part: Dictionary in parts:
		var mat: Material = part["mat"]
		var mid: int = mat.get_instance_id()
		if not by_mat.has(mid):
			by_mat[mid] = {"mat": mat, "items": []}
		by_mat[mid]["items"].append(part)

	var out_mesh := ArrayMesh.new()
	for mid in by_mat.keys():
		var group: Dictionary = by_mat[mid]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(group["mat"])
		for part: Dictionary in group["items"]:
			var p3: Vector3 = part["pos"]
			if str(part["type"]) == "box":
				var bm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_box_mesh(part["sz"], 0.35)
				st.append_from(bm, 0, Transform3D(Basis.IDENTITY, p3))
			else:
				var cm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_cylinder_mesh(
					float(part["rt"]), float(part["rb"]), float(part["h"]), 0.40, 6
				)
				st.append_from(cm, 0, Transform3D(Basis.IDENTITY, p3))
		st.commit(out_mesh)
	return out_mesh


func _register_hlod(rid: String, node_name: String, global_p2d: Vector2, base_y: float, mesh: ArrayMesh, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = Atlas.global_2d_to_3d(global_p2d, base_y)
	# Visibility is controlled by WorldStreamManager (hidden whenever region is mounted)
	mi.visibility_range_begin = 0.0
	mi.visibility_range_end = 420.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_hlod_nodes[rid] = mi
