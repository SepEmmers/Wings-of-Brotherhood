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

const C3_TOLL_BARRIER_RECT := Rect2(4048.0, 4328.0, 36.0, 144.0)

var water_collider_body: StaticBody2D = null
var cliff_collider_body: StaticBody2D = null
var c3_toll_gate_body: StaticBody2D = null
var _c3_toll_3d_node: Node3D = null
var _hlod_nodes: Dictionary = {}
var _built_2d: bool = false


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
	if connectors_root != null:
		_build_sculpted_terrain_meshes(connectors_root)
		BrugesCanalBasin.build(connectors_root)
		_build_sea_and_connector_waters(connectors_root)
		_build_road_ribbons_and_bridges(connectors_root, handles)
		_build_terrace_stairs_bridges_and_waterfalls(connectors_root)
		_build_overworld_forests_and_boulders(connectors_root)
	if hlod_root != null:
		_build_kingdom_hlod_silhouettes(hlod_root)
	sync_story_gates()
	return handles


func _build_sculpted_terrain_meshes(parent: Node3D) -> void:
	# Pre-compute inset interior region rects so depressed city/village floors are skipped cleanly
	# (zero turf pokes through city cobblestones/moats while perimeters stay flush!).
	var inset_regions: Array[Rect2] = []
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		var r: Rect2 = Atlas.get_region_rect(rid)
		# Bruges City has a 72-112px outer defensive castle moat ring around its perimeter:
		# skip OctoTerrace right up to its outer edge so grass never covers the castle moats!
		var margin: float = -8.0 if rid == "bruges_city" else -96.0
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

	# 2. Connector Water Channels (C1, C2, C3, C6, C7) + Stepped Gorge Streams (C4, C6, C9) in 1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_water := false

	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var cid_w: String = str(conn.get("id", ""))
		if cid_w == "C1":
			continue  # Built watertight by HD2DBrugesCanalBasin
		var coastal_canal: bool = cid_w in ["C2", "C3"]
		for wr_var in conn.get("water_rects", []):
			var wr: Rect2 = Rect2(wr_var)
			if cid_w == "C3" and wr.size.x > wr.size.y and wr.end.x >= 4900.0:
				# Split C3 East-West canal into flat coastal reach (-0.78m) + smooth lock ramp (-0.78m -> -0.02m) into Ghent West Watergate
				var ramp_x0: float = 4720.0
				_append_water_quad(st, Rect2(wr.position.x, wr.position.y, ramp_x0 - wr.position.x, wr.size.y), -0.78)
				_append_sloped_water_quad_x(st, Rect2(ramp_x0, wr.position.y, wr.end.x - ramp_x0, wr.size.y), -0.78, -0.02)
			else:
				var wy: float = -0.78 if coastal_canal else clampf(TerrainHeight.sample_height(wr.get_center()) - 0.52, -0.78, 0.35)
				_append_water_quad(st, wr, wy)
			has_water = true
		# Keep C2 & C7 canal water continuous beneath their arched stone bridges
		if cid_w == "C2":
			_append_water_quad(st, Rect2(2920.0, 2390.0, 180.0, 130.0), -0.78)
			has_water = true
		elif cid_w == "C7":
			_append_water_quad(st, Rect2(13960.0, 4390.0, 160.0, 140.0), -0.10)
			has_water = true

	# Add sunken stepped river gorge water pools for C4, C6, C9
	for gorge: Dictionary in TerraceField.WATERFALL_GORGES:
		var crect: Rect2 = Rect2(gorge["channel_rect"])
		var drops: Array = gorge.get("waterfall_drops", [])
		if drops.size() >= 2:
			var d0: Dictionary = drops[0]
			var d1: Dictionary = drops[1]
			var y_d0: float = Vector2(d0["p_a"]).y
			var y_d1: float = Vector2(d1["p_a"]).y
			_append_water_quad(st, Rect2(crect.position.x, crect.position.y, crect.size.x, maxf(16.0, y_d0 - crect.position.y)), float(d0["y_top"]) - 0.16)
			_append_water_quad(st, Rect2(crect.position.x, y_d0, crect.size.x, maxf(16.0, y_d1 - y_d0)), float(d0["y_bot"]) - 0.16)
			_append_water_quad(st, Rect2(crect.position.x, y_d1, crect.size.x, maxf(16.0, crect.end.y - y_d1)), float(d1["y_bot"]) - 0.16)
			has_water = true

	if has_water:
		var sample_wp: MeshInstance3D = HD2DLib.make_water_plane(
			Vector2(4.0, 4.0),
			Color(0.10, 0.24, 0.34),
			Color(0.20, 0.42, 0.52),
			Color(0.76, 0.86, 0.88)
		)
		var water_mat: Material = sample_wp.material_override
		sample_wp.free()
		var wmi := MeshInstance3D.new()
		wmi.name = "ConnectorWaterChannels"
		wmi.mesh = st.commit()
		wmi.material_override = water_mat
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(wmi)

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
			Drawbridge3D.build(parent, Vector2(3010.0, 2452.0), 192.0, 112.0, maxf(0.18, c2_h + 0.06), -0.78, true)
		elif cid == "C3":
			var c3_h: float = TerrainHeight.sample_height(Vector2(3260.0, 4212.0))
			Drawbridge3D.build(parent, Vector2(3260.0, 4212.0), 176.0, 120.0, maxf(0.44, c3_h + 0.06), -0.78, false)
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

	# 8. Animated white-foam waterfall curtains across C6, C4, and C9 stepped river gorges
	var wf_idx: int = 0
	for gorge: Dictionary in TerraceField.WATERFALL_GORGES:
		for drop_var in gorge.get("waterfall_drops", []):
			var drop: Dictionary = drop_var
			var wf := TerraceMesh.build_waterfall_curtain_3d(
				feat_root,
				Vector2(drop["p_a"]),
				Vector2(drop["p_b"]),
				float(drop["y_top"]),
				float(drop["y_bot"]),
				to_3d_fn
			)
			wf.name = "WaterfallCurtain_%s_%d" % [str(gorge.get("id", "wf")), wf_idx]
			wf_idx += 1


func _build_overworld_forests_and_boulders(parent: Node3D) -> void:
	# Pre-expanded exclusion buffers so foliage/trees/fences NEVER obstruct cities, roads, stairs, or bridges
	var region_excl: Array[Rect2] = []
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		region_excl.append(Atlas.get_region_rect(rid).grow(140.0))

	var road_excl: Array[Rect2] = []
	var water_excl: Array[Rect2] = []
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		for rd_var in conn.get("roads", []):
			road_excl.append(Rect2(rd_var).grow(96.0))
		for br_var in conn.get("bridge_rects", []):
			road_excl.append(Rect2(br_var).grow(96.0))
		for wr_var in conn.get("water_rects", []):
			water_excl.append(Rect2(wr_var).grow(36.0))
	road_excl.append(Rect2(5160.0, 1140.0, 220.0, 240.0))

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
		190.0,
		height_fn,
		to_3d_fn,
		{
			"name_prefix": "OverworldOctoFoliage",
			"seed": 14250917,
			"density": 1.15,
			"probe_px": 115.0,
			"cliff_delta_m": 0.72,
			"tree_min_elev": 0.35,
			"tree_spacing_px": 240.0,
			"pine_ratio": 0.56,
			"spawn_trees": true,
			"spawn_fences": true,
			"max_flora": 4200,
			"max_trees": 460,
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

	# 5. Namur Cliff-Citadel Horizon Silhouette (Eastern Frontier beyond Meuse Crossroads)
	var namur_p2d := Vector2(21000.0, 6964.0)
	var namur_h: float = TerrainHeight.sample_height(namur_p2d)
	var namur_mesh := _build_hlod_mesh([
		{"type": "box", "pos": Vector3(0.0, 4.5, 0.0), "sz": Vector3(16.0, 9.0, 11.0), "mat": stone_mat},
		{"type": "box", "pos": Vector3(1.5, 11.0, -1.5), "sz": Vector3(8.5, 5.5, 6.5), "mat": stone_mat},
		{"type": "cyl", "pos": Vector3(-3.8, 13.5, 2.0), "rt": 1.6, "rb": 2.0, "h": 7.5, "mat": slate_mat},
	])
	_register_hlod("namur_horizon", "HLOD_NamurCitadel", namur_p2d, namur_h - 0.5, namur_mesh, hlod_root)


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
