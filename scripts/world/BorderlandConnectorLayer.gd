class_name BorderlandConnectorLayer
extends Node2D

## Seamless Borderland Connectors (C1..C9), Non-Void Outer Horizon Skirts,
## Diegetic Story Toll-Chain Barrier (Book I Bruges-Ghent C3), and
## <600-tri Kingdom Horizon HLOD Silhouettes (Bruges Belfry, Ghent Three Towers,
## Louvain Stadhuis, Namur Cliff-Citadel).

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_BARK := "res://assets/hd2d/textures/tex_tree_bark.png"
const TEX_CANOPY := "res://assets/hd2d/textures/tex_leaf_canopy.png"

const C3_TOLL_BARRIER_RECT := Rect2(4048.0, 4328.0, 36.0, 144.0)

var water_collider_body: StaticBody2D = null
var c3_toll_gate_body: StaticBody2D = null
var _c3_toll_3d_node: Node3D = null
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
			draw_rect(br, Color(0.56, 0.52, 0.45))
			draw_rect(br, Color(0.26, 0.22, 0.18), false, 3.0)

	if is_c3_toll_locked():
		draw_rect(C3_TOLL_BARRIER_RECT, Color(0.42, 0.20, 0.14))
		draw_rect(C3_TOLL_BARRIER_RECT, Color(0.86, 0.72, 0.34), false, 2.0)


func _biome_ground_color_2d(biome: String) -> Color:
	match biome:
		"moat_canal":
			return Color(0.28, 0.38, 0.25)
		"coastal_meadow":
			return Color(0.30, 0.44, 0.26)
		"canal_dike":
			return Color(0.27, 0.41, 0.25)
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
	if connectors_root != null:
		_build_connectors_3d(connectors_root, handles)
		_build_outer_skirts_3d(connectors_root)
		_build_connector_foliage_multimeshes(connectors_root)
	if hlod_root != null:
		_build_kingdom_hlod_silhouettes(hlod_root)
	sync_story_gates()
	return handles


func _add_global_slab(parent: Node3D, rect2d: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.25, tint: Color = Color.WHITE) -> MeshInstance3D:
	var px_m: float = Atlas.CANONICAL_PX_PER_M
	var w: float = maxf(0.1, rect2d.size.x / px_m)
	var d: float = maxf(0.1, rect2d.size.y / px_m)
	var m: MeshInstance3D = HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = Atlas.global_2d_to_3d(rect2d.get_center(), y_top - thickness * 0.5)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


func _build_connectors_3d(parent: Node3D, handles: Dictionary) -> void:
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var cid: String = str(conn["id"])
		var r: Rect2 = Rect2(conn["rect"])
		var biome: String = str(conn.get("biome", "coastal_meadow"))
		var ground_tex: String = TEX_PINE if biome in ["pine_gorge", "pine_woods"] else TEX_MOSS
		var ground_tint: Color = Color(0.86, 0.92, 0.84) if biome == "reed_fens" else Color(0.94, 0.96, 0.92)
		_add_global_slab(parent, r, -0.04, 0.40, ground_tex, 0.20, ground_tint)

		for wr_var in conn.get("water_rects", []):
			var wr: Rect2 = Rect2(wr_var)
			var w_m: float = maxf(0.2, wr.size.x / Atlas.CANONICAL_PX_PER_M)
			var d_m: float = maxf(0.2, wr.size.y / Atlas.CANONICAL_PX_PER_M)
			var wp: MeshInstance3D = HD2DLib.make_water_plane(
				Vector2(w_m, d_m),
				Color(0.10, 0.24, 0.34),
				Color(0.20, 0.42, 0.52),
				Color(0.76, 0.86, 0.88)
			)
			wp.position = Atlas.global_2d_to_3d(wr.get_center(), -0.34)
			parent.add_child(wp)

		var road_tex: String = TEX_COBBLE if biome in ["moat_canal", "canal_dike"] else TEX_DIRT
		for rd_var in conn.get("roads", []):
			_add_global_slab(parent, Rect2(rd_var), 0.015, 0.08, road_tex, 0.45, Color(0.95, 0.93, 0.88))

		for br_var in conn.get("bridge_rects", []):
			var br: Rect2 = Rect2(br_var)
			var br_tex: String = TEX_OAK if biome == "reed_fens" else TEX_STONE
			_add_global_slab(parent, br, 0.16, 0.24, br_tex, 0.55, Color(0.96, 0.94, 0.90))

		if cid == "C3":
			var toll_node := Node3D.new()
			toll_node.name = "C3TollBarrier3D"
			parent.add_child(toll_node)
			var bar_mesh: MeshInstance3D = HD2DLib.make_textured_box(Vector3(0.45, 0.95, 4.0), TEX_OAK, 0.8, 0.85, Color(0.68, 0.36, 0.24))
			bar_mesh.position = Atlas.global_2d_to_3d(C3_TOLL_BARRIER_RECT.get_center(), 0.65)
			toll_node.add_child(bar_mesh)
			for py: float in [C3_TOLL_BARRIER_RECT.position.y + 8.0, C3_TOLL_BARRIER_RECT.end.y - 8.0]:
				var post: MeshInstance3D = HD2DLib.make_textured_box(Vector3(0.65, 2.2, 0.65), TEX_STONE, 0.8, 0.88, Color(0.84, 0.82, 0.78))
				post.position = Atlas.global_2d_to_3d(Vector2(C3_TOLL_BARRIER_RECT.get_center().x, py), 1.1)
				toll_node.add_child(post)
			_c3_toll_3d_node = toll_node
			handles["c3_toll_3d"] = toll_node


func _build_outer_skirts_3d(parent: Node3D) -> void:
	# 0. Continuous 1-draw-call countryside base underlay at y_top = -1.10m
	# (strictly below all region ground y=0.0m and deep canal/moat water planes; eliminates all void pockets)
	_add_global_slab(
		parent,
		Atlas.OVERWORLD_FLIGHT_BOUNDS.grow(1440.0),
		-1.10,
		0.40,
		TEX_MOSS,
		0.10,
		Color(0.74, 0.80, 0.70)
	)
	# Flush-level dry meadow pockets between non-rectangular coastal/inland regions
	_add_global_slab(parent, Rect2(2880.0, 0.0, 5040.0, 744.0), -0.06, 0.44, TEX_MOSS, 0.16, Color(0.82, 0.88, 0.78))
	_add_global_slab(parent, Rect2(10800.0, 2880.0, 3600.0, 870.0), -0.06, 0.44, TEX_MOSS, 0.16, Color(0.80, 0.87, 0.78))

	# 1. North Sea & Zwin Estuary (West + North-West)
	var sea_rects: Array[Rect2] = [
		Rect2(-2880.0, -2160.0, 2880.0, 12200.0),
		Rect2(0.0, -2160.0, 7920.0, 2160.0),
		Rect2(0.0, 2160.0, 720.0, 2840.0),
	]
	for sr: Rect2 in sea_rects:
		var sw: float = sr.size.x / Atlas.CANONICAL_PX_PER_M
		var sd: float = sr.size.y / Atlas.CANONICAL_PX_PER_M
		var sea_plane: MeshInstance3D = HD2DLib.make_water_plane(
			Vector2(sw, sd),
			Color(0.08, 0.20, 0.32),
			Color(0.18, 0.38, 0.52),
			Color(0.80, 0.88, 0.92)
		)
		sea_plane.position = Atlas.global_2d_to_3d(sr.get_center(), -0.42)
		parent.add_child(sea_plane)

	# 2. North-East Kempische Pine Ridges + Wilds-Brabant Eastern Buffer
	_add_global_slab(parent, Rect2(7920.0, -2160.0, 14000.0, 2160.0), -0.10, 0.50, TEX_PINE, 0.12, Color(0.76, 0.84, 0.76))
	_add_global_slab(parent, Rect2(10800.0, 0.0, 11120.0, 3420.0), -0.10, 0.50, TEX_PINE, 0.12, Color(0.78, 0.86, 0.78))

	# 3. South Flemish Farmlands & Hainaut Meadows
	_add_global_slab(parent, Rect2(0.0, 5000.0, 5040.0, 5040.0), -0.12, 0.50, TEX_MOSS, 0.12, Color(0.84, 0.88, 0.76))
	_add_global_slab(parent, Rect2(5040.0, 7200.0, 16880.0, 2840.0), -0.12, 0.50, TEX_MOSS, 0.12, Color(0.82, 0.86, 0.75))
	_add_global_slab(parent, Rect2(10800.0, 5190.0, 3550.0, 2010.0), -0.10, 0.50, TEX_MOSS, 0.14, Color(0.80, 0.86, 0.78))

	# 4. East Hesbaye Uplands & Namur Horizon Buffer
	_add_global_slab(parent, Rect2(19670.0, 3420.0, 2880.0, 6620.0), -0.10, 0.50, TEX_MOSS, 0.12, Color(0.80, 0.84, 0.74))
	_add_global_slab(parent, Rect2(16500.0, 3420.0, 3170.0, 2792.0), -0.10, 0.50, TEX_PINE, 0.14, Color(0.79, 0.85, 0.77))


func _build_connector_foliage_multimeshes(parent: Node3D) -> void:
	var tree_positions: Array[Vector2] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 14250911

	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var r: Rect2 = Rect2(conn["rect"])
		var roads: Array = conn.get("roads", [])
		var waters: Array = conn.get("water_rects", [])
		var count: int = clampi(int((r.size.x * r.size.y) / 95000.0), 6, 42)
		for _i in range(count):
			var p := Vector2(
				rng.randf_range(r.position.x + 70.0, r.end.x - 70.0),
				rng.randf_range(r.position.y + 70.0, r.end.y - 70.0)
			)
			if _point_blocked_by_rects(p, roads, 72.0) or _point_blocked_by_rects(p, waters, 40.0):
				continue
			tree_positions.append(p)

	if tree_positions.is_empty():
		return

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.34
	trunk_mesh.height = 2.6
	trunk_mesh.radial_segments = 6
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.32, 0.23, 0.16)
	trunk_mat.roughness = 0.94
	trunk_mesh.material = trunk_mat

	var canopy_mesh := CylinderMesh.new()
	canopy_mesh.top_radius = 0.12
	canopy_mesh.bottom_radius = 1.65
	canopy_mesh.height = 3.8
	canopy_mesh.radial_segments = 6
	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(0.20, 0.34, 0.20)
	canopy_mat.roughness = 0.92
	canopy_mesh.material = canopy_mat

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = tree_positions.size()

	var canopy_mm := MultiMesh.new()
	canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
	canopy_mm.mesh = canopy_mesh
	canopy_mm.instance_count = tree_positions.size()

	for idx in range(tree_positions.size()):
		var p2d: Vector2 = tree_positions[idx]
		var sc: float = rng.randf_range(0.82, 1.28)
		var rot_y: float = rng.randf_range(0.0, TAU)
		var b_tr := Basis(Vector3.UP, rot_y).scaled(Vector3(sc, sc, sc))
		var p_trunk: Vector3 = Atlas.global_2d_to_3d(p2d, 1.25 * sc)
		var p_canopy: Vector3 = Atlas.global_2d_to_3d(p2d, 3.60 * sc)
		trunk_mm.set_instance_transform(idx, Transform3D(b_tr, p_trunk))
		canopy_mm.set_instance_transform(idx, Transform3D(b_tr, p_canopy))

	var trunk_inst := MultiMeshInstance3D.new()
	trunk_inst.name = "ConnectorTreesTrunksMM"
	trunk_inst.multimesh = trunk_mm
	trunk_inst.visibility_range_end = 135.0
	trunk_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trunk_inst)

	var canopy_inst := MultiMeshInstance3D.new()
	canopy_inst.name = "ConnectorTreesCanopiesMM"
	canopy_inst.multimesh = canopy_mm
	canopy_inst.visibility_range_end = 155.0
	canopy_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(canopy_inst)


func _point_blocked_by_rects(p: Vector2, rects: Array, pad: float) -> bool:
	for rv in rects:
		if Rect2(rv).grow(pad).has_point(p):
			return true
	return false


func _build_kingdom_hlod_silhouettes(hlod_root: Node3D) -> void:
	# Distant <600-tri landmark skyline silhouettes visible across provinces (68m .. 280m).
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.56, 0.54, 0.52)
	stone_mat.roughness = 0.95

	var spire_mat := StandardMaterial3D.new()
	spire_mat.albedo_color = Color(0.28, 0.32, 0.38)
	spire_mat.roughness = 0.90

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.52, 0.28, 0.20)
	roof_mat.roughness = 0.92

	# 1. Bruges Belfry & Cloth Hall (Global 1440, 1080)
	var bruges_hlod := _make_hlod_group("HLOD_BrugesBelfry", Vector2(1440.0, 1080.0), hlod_root)
	_add_hlod_box(bruges_hlod, Vector3(0.0, 4.5, 0.0), Vector3(12.0, 9.0, 7.0), stone_mat)
	_add_hlod_box(bruges_hlod, Vector3(0.0, 15.0, 0.0), Vector3(4.2, 14.0, 4.2), stone_mat)
	_add_hlod_cyl(bruges_hlod, Vector3(0.0, 24.5, 0.0), 1.7, 2.2, 5.5, spire_mat)

	# 2. Ghent Three Towers (Global 8140, 5380)
	var ghent_hlod := _make_hlod_group("HLOD_GhentThreeTowers", Vector2(8140.0, 5380.0), hlod_root)
	# St. Nicholas
	_add_hlod_box(ghent_hlod, Vector3(-11.0, 9.0, -3.0), Vector3(6.5, 18.0, 6.5), stone_mat)
	_add_hlod_cyl(ghent_hlod, Vector3(-11.0, 21.0, -3.0), 0.3, 3.2, 7.0, spire_mat)
	# Ghent Belfry
	_add_hlod_box(ghent_hlod, Vector3(0.0, 13.0, 0.0), Vector3(5.0, 26.0, 5.0), stone_mat)
	_add_hlod_cyl(ghent_hlod, Vector3(0.0, 29.0, 0.0), 0.2, 2.5, 7.0, spire_mat)
	# St. Bavo's Cathedral
	_add_hlod_box(ghent_hlod, Vector3(12.0, 11.5, 3.0), Vector3(6.5, 23.0, 6.5), stone_mat)
	_add_hlod_box(ghent_hlod, Vector3(17.0, 5.5, 3.0), Vector3(10.0, 11.0, 6.0), roof_mat)

	# 3. Louvain Stadhuis & St. Peter's (Global 15450, 4470)
	var louvain_hlod := _make_hlod_group("HLOD_LouvainStadhuis", Vector2(15450.0, 4470.0), hlod_root)
	_add_hlod_box(louvain_hlod, Vector3(0.0, 5.5, 0.0), Vector3(11.0, 11.0, 6.0), stone_mat)
	_add_hlod_box(louvain_hlod, Vector3(0.0, 12.2, 0.0), Vector3(11.4, 3.5, 5.4), spire_mat)
	_add_hlod_box(louvain_hlod, Vector3(-6.0, 9.0, -8.0), Vector3(7.0, 18.0, 7.0), stone_mat)

	# 4. Namur Cliff-Citadel Horizon Silhouette (Eastern Frontier Global 21000, 6964)
	var namur_hlod := _make_hlod_group("HLOD_NamurCitadel", Vector2(21000.0, 6964.0), hlod_root)
	_add_hlod_box(namur_hlod, Vector3(0.0, 6.0, 0.0), Vector3(24.0, 12.0, 16.0), stone_mat)
	_add_hlod_box(namur_hlod, Vector3(2.0, 15.0, -2.0), Vector3(12.0, 8.0, 9.0), stone_mat)
	_add_hlod_cyl(namur_hlod, Vector3(-5.0, 18.0, 3.0), 2.4, 2.8, 12.0, spire_mat)


func _make_hlod_group(group_name: String, global_p2d: Vector2, parent: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	n.position = Atlas.global_2d_to_3d(global_p2d, 0.0)
	parent.add_child(n)
	return n


func _add_hlod_box(parent: Node3D, local_pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = local_pos
	mi.visibility_range_begin = 68.0
	mi.visibility_range_end = 280.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_hlod_cyl(parent: Node3D, local_pos: Vector3, top_r: float, bot_r: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = 6
	cm.material = mat
	mi.mesh = cm
	mi.position = local_pos
	mi.visibility_range_begin = 68.0
	mi.visibility_range_end = 280.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
