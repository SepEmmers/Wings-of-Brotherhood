class_name BorderlandConnectorLayer
extends Node2D

## Sculpted 3D Open-World Terrain Mesh, Height-Following Connector Roads (C1..C9),
## Arched Bridges, Multi-Tiered Pixel-Art Pines & Oaks, Cliff Boulders,
## Diegetic Story Toll-Chain Barrier (Book I Bruges-Ghent C3), and
## Region-Exclusive Distant Landmark HLOD Silhouettes (<25 draw calls total).

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const TerrainHeight := preload("res://scripts/world/WorldTerrainHeight.gd")

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PINE := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_SLATE := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_BARK := "res://assets/hd2d/textures/tex_tree_bark.png"
const TEX_CONIFER := "res://assets/hd2d/textures/tex_conifer_boughs.png"
const TEX_CANOPY := "res://assets/hd2d/textures/tex_leaf_canopy.png"

const C3_TOLL_BARRIER_RECT := Rect2(4048.0, 4328.0, 36.0, 144.0)

static var _terrain_grain_tex: Texture2D = null

var water_collider_body: StaticBody2D = null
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
	_hlod_nodes.clear()
	if connectors_root != null:
		_build_sculpted_terrain_meshes(connectors_root)
		_build_sea_and_connector_waters(connectors_root)
		_build_road_ribbons_and_bridges(connectors_root, handles)
		_build_overworld_forests_and_boulders(connectors_root)
	if hlod_root != null:
		_build_kingdom_hlod_silhouettes(hlod_root)
	sync_story_gates()
	return handles


static func _get_neutral_terrain_grain_tex() -> Texture2D:
	if _terrain_grain_tex != null:
		return _terrain_grain_tex
	var src: Texture2D = HD2DLib.load_png(TEX_MOSS, false)
	if src != null:
		var img: Image = src.get_image()
		if img != null and not img.is_empty():
			var out_img: Image = img.duplicate()
			out_img.convert(Image.FORMAT_RGBA8)
			var w: int = out_img.get_width()
			var h: int = out_img.get_height()
			for y in range(h):
				for x in range(w):
					var c: Color = out_img.get_pixel(x, y)
					var lum: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
					# High-contrast crisp pixel-art grass/stone grain preserving tuft detail
					var v: float = clampf(0.78 + (lum - 0.34) * 1.35, 0.46, 1.0)
					out_img.set_pixel(x, y, Color(v, v, v, 1.0))
			_terrain_grain_tex = ImageTexture.create_from_image(out_img)
			return _terrain_grain_tex
	var fallback := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	fallback.fill(Color(0.85, 0.85, 0.85, 1.0))
	_terrain_grain_tex = ImageTexture.create_from_image(fallback)
	return _terrain_grain_tex


func _make_terrain_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = _get_neutral_terrain_grain_tex()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.94
	mat.metallic = 0.02
	var norm_tex: Texture2D = HD2DLib.load_png(TEX_MOSS.get_basename() + "_n.png", false)
	if norm_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = norm_tex
		mat.normal_scale = 1.05
	return mat


func _build_terrain_grid_mesh(
	x0_px: float,
	y0_px: float,
	x1_px: float,
	y1_px: float,
	step_px: float,
	use_mesh_depression: bool,
	skip_inner_rect: Rect2 = Rect2()
) -> ArrayMesh:
	var nx: int = maxi(2, int(round((x1_px - x0_px) / step_px)))
	var ny: int = maxi(2, int(round((y1_px - y0_px) / step_px)))
	var dx: float = (x1_px - x0_px) / float(nx)
	var dy: float = (y1_px - y0_px) / float(ny)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()

	var cols_count: int = nx + 1
	verts.resize((nx + 1) * (ny + 1))
	norms.resize((nx + 1) * (ny + 1))
	uvs.resize((nx + 1) * (ny + 1))
	cols.resize((nx + 1) * (ny + 1))

	for j in range(ny + 1):
		var py: float = y0_px + float(j) * dy
		for i in range(nx + 1):
			var px: float = x0_px + float(i) * dx
			var p2d := Vector2(px, py)
			var h: float = TerrainHeight.sample_terrain_mesh_height(p2d) if use_mesh_depression else TerrainHeight.sample_height(p2d)
			var n: Vector3 = TerrainHeight.sample_terrain_mesh_normal(p2d) if use_mesh_depression else TerrainHeight.sample_normal(p2d)
			var p3d: Vector3 = Atlas.global_2d_to_3d(p2d, h)
			var idx: int = j * cols_count + i
			verts[idx] = p3d
			norms[idx] = n
			uvs[idx] = Vector2(p3d.x * 0.62, p3d.z * 0.62)
			cols[idx] = TerrainHeight.sample_biome_color(p2d, h, n)

	var has_skip: bool = skip_inner_rect.size.x > 1.0 and skip_inner_rect.size.y > 1.0
	for j in range(ny):
		var qy_mid: float = y0_px + (float(j) + 0.5) * dy
		for i in range(nx):
			if has_skip:
				var qx_mid: float = x0_px + (float(i) + 0.5) * dx
				if skip_inner_rect.has_point(Vector2(qx_mid, qy_mid)):
					continue
			var i00: int = j * cols_count + i
			var i10: int = i00 + 1
			var i01: int = i00 + cols_count
			var i11: int = i01 + 1
			indices.append(i00)
			indices.append(i10)
			indices.append(i11)
			indices.append(i00)
			indices.append(i11)
			indices.append(i01)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices

	var am := ArrayMesh.new()
	if not indices.is_empty():
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


func _build_sculpted_terrain_meshes(parent: Node3D) -> void:
	var terrain_mat: StandardMaterial3D = _make_terrain_material()

	# Inner world (4m = 144px grid spacing) split into 3x2 = 6 spatial chunks for frustum culling
	var inner_rect := Rect2(-720.0, -720.0, 21168.0, 9216.0) # Exact multiples of 432px (12m) for outer ring alignment
	var cx_count: int = 3
	var cz_count: int = 2
	var cw: float = inner_rect.size.x / float(cx_count)
	var ch: float = inner_rect.size.y / float(cz_count)

	for cz in range(cz_count):
		for cx in range(cx_count):
			var x0: float = inner_rect.position.x + float(cx) * cw
			var y0: float = inner_rect.position.y + float(cz) * ch
			var mesh: ArrayMesh = _build_terrain_grid_mesh(x0, y0, x0 + cw, y0 + ch, 144.0, true)
			var mi := MeshInstance3D.new()
			mi.name = "SculptedTerrain_%d_%d" % [cx, cz]
			mi.mesh = mesh
			mi.material_override = terrain_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)

	# Outer horizon mountain/sea ring (12m = 432px grid spacing) — 1 draw call
	var outer_mesh: ArrayMesh = _build_terrain_grid_mesh(
		-4176.0, -3744.0, 23904.0, 11520.0, 432.0, false, inner_rect.grow(-4.0)
	)
	var outer_mi := MeshInstance3D.new()
	outer_mi.name = "SculptedTerrainOuterHorizon"
	outer_mi.mesh = outer_mesh
	outer_mi.material_override = terrain_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(outer_mi)


func _build_sea_and_connector_waters(parent: Node3D) -> void:
	# 1. Animated North Sea & Zwin Bay water planes at y = -0.35m (strictly outside inland regions)
	var sea_rects: Array[Rect2] = [
		Rect2(-4176.0, -3744.0, 4176.0, 15264.0),
		Rect2(0.0, -3744.0, 7920.0, 3744.0),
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
		sea_plane.position = Atlas.global_2d_to_3d(sr.get_center(), -0.35)
		parent.add_child(sea_plane)

	# 2. All Connector Water Channels (C1, C2, C3, C6, C7) merged into 1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_water := false
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		for wr_var in conn.get("water_rects", []):
			var wr: Rect2 = Rect2(wr_var)
			var mid_h: float = TerrainHeight.sample_height(wr.get_center())
			var wy: float = clampf(mid_h - 0.34, -0.35, 0.55)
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
		# Gently tuck extended ends below region splats (-0.03m) so roads blend seamlessly without hard trapezoids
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

	var oak_br_st := SurfaceTool.new()
	oak_br_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_oak_br := false

	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		var cid: String = str(conn["id"])
		var biome: String = str(conn.get("biome", "coastal_meadow"))
		var is_cobble: bool = biome in ["moat_canal", "canal_dike"]

		for rd_var in conn.get("roads", []):
			var rd: Rect2 = Rect2(rd_var)
			if is_cobble:
				_append_height_ribbon(cobble_st, rd, 0.04, 0.48, 0.0, 28.0)
				has_cobble = true
			else:
				# Slightly trim dirt road width so it matches Old Heverlee/woodland trail widths cleanly
				var dirt_rd: Rect2 = rd.grow_individual(-14.0, 0.0, -14.0, 0.0) if rd.size.y > rd.size.x else rd.grow_individual(0.0, -14.0, 0.0, -14.0)
				_append_height_ribbon(dirt_st, dirt_rd, 0.04, 0.45, 0.0, 28.0)
				has_dirt = true

		for br_var in conn.get("bridge_rects", []):
			var br: Rect2 = Rect2(br_var)
			var is_oak: bool = (biome == "reed_fens")
			var target_st: SurfaceTool = oak_br_st if is_oak else stone_br_st
			_append_height_ribbon(target_st, br, 0.14, 0.55, 0.28)
			# Low bridge parapets on both sides
			var horiz: bool = br.size.x >= br.size.y
			var ctr_h: float = TerrainHeight.sample_height(br.get_center())
			var bw_m: float = br.size.x / Atlas.CANONICAL_PX_PER_M
			var bd_m: float = br.size.y / Atlas.CANONICAL_PX_PER_M
			if horiz:
				for sy: float in [br.position.y + 6.0, br.end.y - 6.0]:
					var p3: Vector3 = Atlas.global_2d_to_3d(Vector2(br.get_center().x, sy), ctr_h + 0.24)
					_append_box_to_st(target_st, p3, Vector3(bw_m, 0.52, 0.24), 0.65)
			else:
				for sx: float in [br.position.x + 6.0, br.end.x - 6.0]:
					var p3: Vector3 = Atlas.global_2d_to_3d(Vector2(sx, br.get_center().y), ctr_h + 0.24)
					_append_box_to_st(target_st, p3, Vector3(0.24, 0.52, bd_m), 0.65)
			if is_oak:
				has_oak_br = true
			else:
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

	if has_oak_br:
		var mi := MeshInstance3D.new()
		mi.name = "ConnectorOakBridges"
		mi.mesh = oak_br_st.commit()
		mi.material_override = HD2DLib.make_surface_material(TEX_OAK, 0.55, 0.88, Color(0.92, 0.88, 0.82), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


func _is_blocked_for_natural_prop(p: Vector2, region_rects: Array[Rect2], road_rects: Array[Rect2], water_rects: Array[Rect2]) -> bool:
	for r: Rect2 in region_rects:
		if r.has_point(p):
			return true
	for rd: Rect2 in road_rects:
		if rd.has_point(p):
			return true
	for wr: Rect2 in water_rects:
		if wr.has_point(p):
			return true
	return false


func _build_overworld_forests_and_boulders(parent: Node3D) -> void:
	# Pre-expanded exclusion buffers:
	# >= 180px outside all 10 region rects, >= 140px outside all connector road corridors, >= 65px outside waters
	var region_excl: Array[Rect2] = []
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		region_excl.append(Atlas.get_region_rect(rid).grow(180.0))

	var road_excl: Array[Rect2] = []
	var water_excl: Array[Rect2] = []
	for conn: Dictionary in Atlas.BORDERLAND_CONNECTORS:
		for rd_var in conn.get("roads", []):
			road_excl.append(Rect2(rd_var).grow(140.0))
		for wr_var in conn.get("water_rects", []):
			water_excl.append(Rect2(wr_var).grow(65.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 14250917

	var pine_xforms: Array[Transform3D] = []
	var pine_cols: Array[Color] = []
	var oak_xforms: Array[Transform3D] = []
	var oak_cols: Array[Color] = []
	var boulder_xforms: Array[Transform3D] = []

	# Scatter natural hillside woodland groves & cliff boulders across the kingdom
	var cell_px: float = 250.0
	var y_px: float = -240.0
	while y_px < 8350.0:
		var x_px: float = 180.0
		while x_px < 20150.0:
			var jx: float = rng.randf_range(-100.0, 100.0)
			var jy: float = rng.randf_range(-100.0, 100.0)
			var p := Vector2(x_px + jx, y_px + jy)
			x_px += cell_px

			if _is_blocked_for_natural_prop(p, region_excl, road_excl, water_excl):
				continue

			var h: float = TerrainHeight.sample_height(p)
			if h < 0.28:
				continue
			var n: Vector3 = TerrainHeight.sample_normal(p)

			# Steep hillside cliff outcrops / boulders
			if n.y < 0.90 and h > 0.6 and rng.randf() < 0.55:
				var bsc: float = rng.randf_range(0.85, 2.05)
				var brot: float = rng.randf_range(0.0, TAU)
				var bp: Vector3 = Atlas.global_2d_to_3d(p, h - 0.18)
				var bb := Basis(Vector3.UP, brot).scaled(Vector3(bsc * rng.randf_range(0.85, 1.3), bsc * rng.randf_range(0.65, 1.15), bsc))
				boulder_xforms.append(Transform3D(bb, bp))
				continue

			# Keep trees off sheer cliffs and sparse in low fens
			if n.y < 0.78:
				continue
			var is_fen: bool = p.distance_to(Vector2(12400.0, 4460.0)) < 1700.0
			var spawn_chance: float = 0.28 if is_fen else 0.58
			if rng.randf() > spawn_chance:
				continue

			var sc_w: float = rng.randf_range(0.84, 1.32)
			var sc_h: float = rng.randf_range(0.86, 1.38)
			var rot_y: float = rng.randf_range(0.0, TAU)
			var base_p: Vector3 = Atlas.global_2d_to_3d(p, h - 0.14)
			var xf := Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3(sc_w, sc_h, sc_w)), base_p)

			# Biome-appropriate pine vs broadleaf oak probability
			var pine_prob: float = 0.25
			if (p.x > 5100.0 and p.y < 3050.0) or h > 3.6:
				pine_prob = 0.82
			elif p.x > 13800.0 and p.y > 5100.0:
				pine_prob = 0.35

			if rng.randf() < pine_prob:
				pine_xforms.append(xf)
				var shade: float = rng.randf_range(0.82, 1.05)
				pine_cols.append(Color(0.86 * shade, 0.94 * shade, 0.88 * shade))
			else:
				oak_xforms.append(xf)
				var oshade: float = rng.randf_range(0.84, 1.06)
				var warm_tint: float = rng.randf_range(0.0, 0.10)
				oak_cols.append(Color((0.88 + warm_tint) * oshade, 0.94 * oshade, (0.78 - warm_tint * 0.4) * oshade))
		y_px += cell_px

	# Hand-placed cliffside talus boulders along the Outskirts (0.4m) -> Sanctuary (3.0m) cliff seam
	# and along the Louvain -> Old Heverlee (C8) forested ridge flanks (well outside road centerlines)
	for sy_i in range(7):
		var cy: float = 820.0 + float(sy_i) * 165.0
		if absf(cy - 1260.0) < 120.0:
			continue
		var cp := Vector2(5255.0 + rng.randf_range(-18.0, 14.0), cy)
		var bsc: float = rng.randf_range(1.15, 1.85)
		var bp: Vector3 = Atlas.global_2d_to_3d(cp, 0.25 + rng.randf_range(0.0, 0.55))
		var bb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(bsc * 0.85, bsc * 1.15, bsc * 1.10))
		boulder_xforms.append(Transform3D(bb, bp))

	for bx_f: float in [14720.0, 14960.0, 15180.0, 15720.0, 15940.0, 16180.0]:
		var bp2 := Vector2(bx_f, 5690.0 + rng.randf_range(-50.0, 50.0))
		var bh: float = TerrainHeight.sample_height(bp2)
		var bsc2: float = rng.randf_range(0.95, 1.55)
		var bp3: Vector3 = Atlas.global_2d_to_3d(bp2, bh - 0.16)
		var bb2 := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(bsc2 * 1.15, bsc2 * 0.80, bsc2))
		boulder_xforms.append(Transform3D(bb2, bp3))

	var bark_mat: StandardMaterial3D = HD2DLib.make_surface_material(TEX_BARK, 0.55, 0.92, Color(0.86, 0.82, 0.76), false)

	if not pine_xforms.is_empty():
		var pine_canopy_mat: StandardMaterial3D = HD2DLib.make_surface_material(TEX_CONIFER, 0.45, 0.90, Color.WHITE, false).duplicate() as StandardMaterial3D
		pine_canopy_mat.vertex_color_use_as_albedo = true
		pine_canopy_mat.vertex_color_is_srgb = true

		_add_multimesh(parent, "OverworldPineTrunksMM", HD2DLib.make_tiered_pine_trunk_mesh(), bark_mat, pine_xforms, [])
		_add_multimesh(parent, "OverworldPineCanopiesMM", HD2DLib.make_tiered_pine_canopy_mesh(), pine_canopy_mat, pine_xforms, pine_cols)

	if not oak_xforms.is_empty():
		var oak_canopy_mat: StandardMaterial3D = HD2DLib.make_surface_material(TEX_CANOPY, 0.45, 0.90, Color.WHITE, false).duplicate() as StandardMaterial3D
		oak_canopy_mat.vertex_color_use_as_albedo = true
		oak_canopy_mat.vertex_color_is_srgb = true

		_add_multimesh(parent, "OverworldOakTrunksMM", HD2DLib.make_tiered_oak_trunk_mesh(), bark_mat, oak_xforms, [])
		_add_multimesh(parent, "OverworldOakCanopiesMM", HD2DLib.make_tiered_oak_canopy_mesh(), oak_canopy_mat, oak_xforms, oak_cols)

	if not boulder_xforms.is_empty():
		var rock_mat: StandardMaterial3D = HD2DLib.make_surface_material(TEX_STONE, 0.45, 0.94, Color(0.76, 0.73, 0.68), false)
		_add_multimesh(parent, "OverworldCliffBouldersMM", HD2DLib.make_cliff_boulder_mesh(), rock_mat, boulder_xforms, [])


func _add_multimesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	mat: Material,
	xforms: Array[Transform3D],
	colors: Array[Color]
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var use_col: bool = not colors.is_empty()
	mm.use_colors = use_col
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if use_col:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	# Never vanish when approaching!
	mmi.visibility_range_end = 0.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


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
