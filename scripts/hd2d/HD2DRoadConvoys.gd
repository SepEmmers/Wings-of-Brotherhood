class_name HD2DRoadConvoys
extends RefCounted

## Ambient Wandering Road Travelers & Horse-Drawn Merchant Cart Convoys.
## Populates the unified open-world borderland connector roads between
## Bruges, Outskirts, Ghent, Brabant Fens, Louvain, Old Heverlee, Sanctuary,
## and Meuse Crossroads with pooled 3D horse-drawn carts and walking pilgrims.
##
## Strictly Octopath HD-2D: 3D timber wagons, spinning spoked wheels, cargo &
## warm dusk lanterns paired with Y-billboarded 2D pixel-art horses & travelers.
## Yields smoothly when the Boy or Golden Dragon steps onto the road, hastens
## during rain, respects Book I's C3 toll-chain barrier, and distance-culls cleanly.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const RiverTravel := preload("res://scripts/systems/RiverTravelSystem.gd")

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_CANVAS := "res://assets/hd2d/textures/tex_woven_canvas.png"
const TEX_BURLAP := "res://assets/hd2d/textures/tex_burlap_weave.png"
const TEX_IRON := "res://assets/hd2d/textures/tex_wrought_iron.png"

const CULL_DIST_M := 64.0
const CULL_DIST_SQ := CULL_DIST_M * CULL_DIST_M
const C3_TOLL_STOP_X := 3920.0
const DRAWBRIDGE_CENTERS: Array[Vector2] = [
	Vector2(3010.0, 2452.0),  # C2 canal drawbridge
	Vector2(3260.0, 4212.0),  # C3 canal drawbridge
]

static var _routes_cache: Array[Dictionary] = []
static var _wheel_mesh_cache: ArrayMesh = null
static var _wheel_mat_cache: StandardMaterial3D = null
static var _cart_oak_mesh_cache: ArrayMesh = null
static var _cart_timber_mesh_cache: ArrayMesh = null
static var _cargo_layers_cache: Dictionary = {}
static var _lantern_box_cache: BoxMesh = null
static var _pilgrim_lantern_box_cache: BoxMesh = null


static func _get_routes() -> Array[Dictionary]:
	if not _routes_cache.is_empty():
		return _routes_cache
	_routes_cache = [
		{
			"id": "bruges_outskirts",
			"pts": [
				Vector2(2252.0, 2510.0),
				Vector2(2252.0, 2452.0),
				Vector2(3260.0, 2452.0),
				Vector2(3260.0, 1900.0),
			],
			"c3_gated": false,
		},
		{
			"id": "bruges_ghent",
			"pts": [
				Vector2(3260.0, 2460.0),
				Vector2(3260.0, 4400.0),
				Vector2(4980.0, 4400.0),
			],
			"c3_gated": true,
		},
		{
			"id": "ghent_fens",
			"pts": [
				Vector2(10760.0, 4460.0),
				Vector2(11580.0, 4460.0),
			],
			"c3_gated": false,
		},
		{
			"id": "fens_louvain",
			"pts": [
				Vector2(13600.0, 4460.0),
				Vector2(14480.0, 4460.0),
			],
			"c3_gated": false,
		},
		{
			"id": "louvain_heverlee",
			"pts": [
				Vector2(15450.0, 5460.0),
				Vector2(15450.0, 5980.0),
			],
			"c3_gated": false,
		},
		{
			"id": "heverlee_meuse",
			"pts": [
				Vector2(16520.0, 6964.0),
				Vector2(17960.0, 6964.0),
			],
			"c3_gated": false,
		},
		{
			"id": "sanctuary_pines",
			"pts": [
				Vector2(7040.0, 1264.0),
				Vector2(7960.0, 1264.0),
			],
			"c3_gated": false,
		},
		{
			"id": "pines_ghent",
			"pts": [
				Vector2(9260.0, 2170.0),
				Vector2(9260.0, 2870.0),
			],
			"c3_gated": false,
		},
		{
			"id": "pines_spur",
			"pts": [
				Vector2(9260.0, 2456.0),
				Vector2(10780.0, 2456.0),
			],
			"c3_gated": false,
		},
	]
	for r: Dictionary in _routes_cache:
		var pts: Array = r["pts"]
		var lens: Array[float] = [0.0]
		var total: float = 0.0
		for i in range(1, pts.size()):
			total += Vector2(pts[i - 1]).distance_to(Vector2(pts[i]))
			lens.append(total)
		r["cum_len"] = lens
		r["total_len"] = maxf(1.0, total)
	return _routes_cache


static func _sample_route(route: Dictionary, dist_px: float) -> Dictionary:
	var pts: Array = route["pts"]
	var lens: Array = route["cum_len"]
	var total: float = float(route["total_len"])
	var d: float = clampf(dist_px, 0.0, total)
	for i in range(1, pts.size()):
		if d <= float(lens[i]) or i == pts.size() - 1:
			var seg_len: float = maxf(0.001, float(lens[i]) - float(lens[i - 1]))
			var frac: float = clampf((d - float(lens[i - 1])) / seg_len, 0.0, 1.0)
			var p0: Vector2 = Vector2(pts[i - 1])
			var p1: Vector2 = Vector2(pts[i])
			var tangent: Vector2 = (p1 - p0).normalized()
			return {"pos": p0.lerp(p1, frac), "dir": tangent}
	return {"pos": Vector2(pts[0]), "dir": Vector2.RIGHT}


static func _global_2d_to_3d(p2d: Vector2, y_val: float) -> Vector3:
	return Vector3(
		(p2d.x - Atlas.GLOBAL_3D_ORIGIN_2D.x) / Atlas.CANONICAL_PX_PER_M,
		y_val,
		(p2d.y - Atlas.GLOBAL_3D_ORIGIN_2D.y) / Atlas.CANONICAL_PX_PER_M
	)


static func _make_sprite(assets, tex_name: String, fallback: String, px_size: float) -> Sprite3D:
	var spr := Sprite3D.new()
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.shaded = true
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.pixel_size = px_size
	spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if assets != null:
		var t: Texture2D = assets.get_tex(tex_name, fallback)
		if t != null:
			spr.texture = t
	return spr


static func _append_vcol_box(st: SurfaceTool, xf: Transform3D, sz: Vector3, col: Color) -> void:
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


static func _get_shared_wheel_mesh() -> ArrayMesh:
	if _wheel_mesh_cache != null:
		return _wheel_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim_col := Color(0.26, 0.19, 0.13)
	var iron_col := Color(0.18, 0.19, 0.21)
	var spoke_col := Color(0.48, 0.35, 0.21)
	# Octagonal iron-rimmed timber wagon wheel (1 single draw call per wheel!)
	var r_outer: float = 0.37
	for s in range(8):
		var ang: float = float(s) * (TAU / 8.0)
		var rxf := Transform3D(Basis(Vector3.RIGHT, ang), Vector3(0.0, sin(ang) * r_outer, cos(ang) * r_outer))
		_append_vcol_box(st, rxf, Vector3(0.09, 0.30, 0.08), rim_col)
		_append_vcol_box(st, Transform3D(Basis(Vector3.RIGHT, ang), Vector3(0.0, sin(ang) * (r_outer + 0.03), cos(ang) * (r_outer + 0.03))), Vector3(0.095, 0.31, 0.03), iron_col)
	# 4 diametric spokes (8 radial spokes) + central axle hub
	for sp in range(4):
		var sang: float = float(sp) * (PI / 4.0)
		_append_vcol_box(st, Transform3D(Basis(Vector3.RIGHT, sang), Vector3.ZERO), Vector3(0.06, 0.07, 0.72), spoke_col)
	_append_vcol_box(st, Transform3D.IDENTITY, Vector3(0.16, 0.16, 0.16), iron_col)
	_wheel_mesh_cache = st.commit()
	return _wheel_mesh_cache


static func _get_shared_wheel_mat() -> StandardMaterial3D:
	if _wheel_mat_cache == null:
		_wheel_mat_cache = StandardMaterial3D.new()
		_wheel_mat_cache.vertex_color_use_as_albedo = true
		_wheel_mat_cache.vertex_color_is_srgb = true
		_wheel_mat_cache.roughness = 0.84
		_wheel_mat_cache.metallic = 0.12
	return _wheel_mat_cache


static func _get_shared_cart_oak_mesh() -> ArrayMesh:
	if _cart_oak_mesh_cache != null:
		return _cart_oak_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.18, 0.14, 1.94), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.56, 0.0)))
	st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.10, 0.12, 0.34), 0.88), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.94, 0.72)))
	# Draft shafts extending forward toward horse + front footboard
	for sx: float in [-0.36, 0.36]:
		st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.07, 0.07, 1.48), 0.88), 0, Transform3D(Basis.IDENTITY, Vector3(sx, 0.62, 1.56)))
	st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.92, 0.07, 0.24), 0.88), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.68, 0.98)))
	_cart_oak_mesh_cache = st.commit()
	return _cart_oak_mesh_cache


static func _get_shared_cart_timber_mesh() -> ArrayMesh:
	if _cart_timber_mesh_cache != null:
		return _cart_timber_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-0.56, 0.56]:
		st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.09, 0.42, 1.90), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(sx, 0.82, 0.0)))
		for pz: float in [-0.84, 0.0, 0.84]:
			st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.12, 0.48, 0.10), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(sx, 0.82, pz)))
	st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.16, 0.38, 0.09), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.80, -0.92)))
	# Under-chassis axle beams
	for az: float in [-0.56, 0.54]:
		st.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.36, 0.11, 0.11), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, az)))
	_cart_timber_mesh_cache = st.commit()
	return _cart_timber_mesh_cache


static func _get_cached_cargo_layers(cargo_kind: String) -> Array:
	if _cargo_layers_cache.has(cargo_kind):
		return _cargo_layers_cache[cargo_kind]
	var layers: Array = []
	if cargo_kind == "covered":
		# Arched woven-canvas wagon tilt cover + tucked burlap sacks at rear (2 batched draw calls)
		var st_cv := SurfaceTool.new()
		st_cv.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_cv.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.12, 0.52, 1.54), 0.84), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.16, -0.14)))
		st_cv.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.54, 0.56, 1.56, 0.84, 10), 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 1.42, -0.14)))
		layers.append({
			"mesh": st_cv.commit(),
			"mat": HD2DLib.make_surface_material(TEX_CANVAS, 0.84, 0.90, Color(0.74, 0.67, 0.55), false),
			"shadow": true,
		})
		var st_bur := SurfaceTool.new()
		st_bur.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_bur.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.15, 0.21, 0.42, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(0.16, 0.2, -0.12)), Vector3(-0.22, 0.82, -0.78)))
		st_bur.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.14, 0.20, 0.40, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(-0.12, -0.25, 0.14)), Vector3(0.24, 0.80, -0.76)))
		layers.append({
			"mesh": st_bur.commit(),
			"mat": HD2DLib.make_surface_material(TEX_BURLAP, 1.30, 0.92, Color(0.84, 0.76, 0.62), false),
			"shadow": false,
		})
	elif cargo_kind == "barrels":
		# 3 oak barrels + wrought-iron hoops + wedged burlap grain sacks
		var st_oak := SurfaceTool.new()
		st_oak.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_ir := SurfaceTool.new()
		st_ir.begin(Mesh.PRIMITIVE_TRIANGLES)
		for bi in range(3):
			var bz: float = -0.52 + float(bi) * 0.46
			st_oak.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.23, 0.25, 0.86, 0.86, 10), 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.86, bz)))
			for hx: float in [-0.26, 0.26]:
				st_ir.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.254, 0.254, 0.045, 1.40, 10), 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(hx, 0.86, bz)))
		layers.append({
			"mesh": st_oak.commit(),
			"mat": HD2DLib.make_surface_material(TEX_OAK, 0.86, 0.86, Color(0.76, 0.56, 0.36), false),
			"shadow": true,
		})
		layers.append({
			"mesh": st_ir.commit(),
			"mat": HD2DLib.make_surface_material(TEX_IRON, 1.40, 0.52, Color.WHITE, false),
			"shadow": false,
		})
		var st_bur := SurfaceTool.new()
		st_bur.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_bur.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.14, 0.20, 0.42, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(0.22, 0.15, -0.18)), Vector3(-0.24, 1.18, -0.28)))
		st_bur.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.13, 0.19, 0.38, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(-0.18, -0.20, 0.20)), Vector3(0.22, 1.16, 0.16)))
		layers.append({
			"mesh": st_bur.commit(),
			"mat": HD2DLib.make_surface_material(TEX_BURLAP, 1.30, 0.92, Color(0.94, 0.88, 0.76), false),
			"shadow": true,
		})
	elif cargo_kind == "timber":
		# Debarked Whispering Pines timber log stack lashed with wrought-iron binding chains
		var st_log := SurfaceTool.new()
		st_log.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in range(2):
			var cnt: int = 3 - row
			for li in range(cnt):
				var lx: float = (float(li) - float(cnt - 1) * 0.5) * 0.34
				var ly: float = 0.78 + float(row) * 0.28
				st_log.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.15, 0.16, 1.88, 0.80, 8), 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(lx, ly, -0.10)))
		layers.append({
			"mesh": st_log.commit(),
			"mat": HD2DLib.make_surface_material(TEX_TIMBER, 0.82, 0.88, Color(0.74, 0.56, 0.38), false),
			"shadow": true,
		})
		var st_ir := SurfaceTool.new()
		st_ir.begin(Mesh.PRIMITIVE_TRIANGLES)
		for cz: float in [-0.52, 0.32]:
			st_ir.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.06, 0.05, 0.05), 1.4), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.22, cz)))
		layers.append({
			"mesh": st_ir.commit(),
			"mat": HD2DLib.make_surface_material(TEX_IRON, 1.40, 0.52, Color.WHITE, false),
			"shadow": false,
		})
	else:
		# Merchant mixed haul: woven-canvas tarped bundle, plump burlap grain sacks & hooped oak cask
		var st_cv := SurfaceTool.new()
		st_cv.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Arched woven-canvas tarped bundle across center-aft bed
		st_cv.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.94, 0.34, 0.82), 0.92), 0, Transform3D(Basis.IDENTITY, Vector3(-0.04, 0.82, -0.34)))
		st_cv.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.30, 0.34, 0.92, 0.92, 8), 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.04, 0.98, -0.34)))
		layers.append({
			"mesh": st_cv.commit(),
			"mat": HD2DLib.make_surface_material(TEX_CANVAS, 0.92, 0.90, Color(0.72, 0.63, 0.50), false),
			"shadow": true,
		})
		var st_bur := SurfaceTool.new()
		st_bur.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_bur.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.16, 0.22, 0.44, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(0.14, 0.25, -0.14)), Vector3(-0.24, 0.84, 0.30)))
		st_bur.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.15, 0.21, 0.42, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(-0.16, -0.20, 0.12)), Vector3(0.24, 0.83, 0.24)))
		st_bur.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.14, 0.20, 0.40, 1.30, 8), 0, Transform3D(Basis.from_euler(Vector3(0.18, 0.40, 0.24)), Vector3(0.02, 1.10, 0.14)))
		layers.append({
			"mesh": st_bur.commit(),
			"mat": HD2DLib.make_surface_material(TEX_BURLAP, 1.30, 0.92, Color(0.82, 0.73, 0.58), false),
			"shadow": true,
		})
		var st_oak := SurfaceTool.new()
		st_oak.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_oak.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.19, 0.21, 0.48, 0.96, 10), 0, Transform3D(Basis.IDENTITY, Vector3(0.28, 0.88, -0.62)))
		layers.append({
			"mesh": st_oak.commit(),
			"mat": HD2DLib.make_surface_material(TEX_OAK, 0.96, 0.85, Color(0.76, 0.58, 0.38), false),
			"shadow": true,
		})
		var st_ir := SurfaceTool.new()
		st_ir.begin(Mesh.PRIMITIVE_TRIANGLES)
		for hy: float in [0.76, 1.00]:
			st_ir.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.212, 0.212, 0.04, 1.40, 10), 0, Transform3D(Basis.IDENTITY, Vector3(0.28, hy, -0.62)))
		# Dark iron/strap cinch bands across the tarped bundle
		for sx: float in [-0.26, 0.20]:
			st_ir.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.045, 0.38, 0.84), 1.4), 0, Transform3D(Basis.IDENTITY, Vector3(sx, 0.86, -0.34)))
		layers.append({
			"mesh": st_ir.commit(),
			"mat": HD2DLib.make_surface_material(TEX_IRON, 1.40, 0.54, Color.WHITE, false),
			"shadow": false,
		})
	_cargo_layers_cache[cargo_kind] = layers
	return layers


static func _build_merchant_cart(root: Node3D, assets, cargo_kind: String, driver_tex: String) -> Dictionary:
	var pivot := Node3D.new()
	root.add_child(pivot)

	# 3D wagon chassis (2 batched static ArrayMesh draw calls instead of 10 individual boxes!)
	var cart_body := Node3D.new()
	pivot.add_child(cart_body)

	var oak_mi := MeshInstance3D.new()
	oak_mi.mesh = _get_shared_cart_oak_mesh()
	oak_mi.material_override = HD2DLib.make_surface_material(TEX_OAK, 0.85, 0.88, Color(0.88, 0.78, 0.66), false)
	oak_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	cart_body.add_child(oak_mi)

	var tim_mi := MeshInstance3D.new()
	tim_mi.mesh = _get_shared_cart_timber_mesh()
	tim_mi.material_override = HD2DLib.make_surface_material(TEX_TIMBER, 0.85, 0.88, Color(0.84, 0.76, 0.68), false)
	tim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	cart_body.add_child(tim_mi)

	# Cached batched textured cargo load (burlap sacks, tarped canvas bundles, hooped oak barrels)
	for layer: Dictionary in _get_cached_cargo_layers(cargo_kind):
		var cmi := MeshInstance3D.new()
		cmi.mesh = layer["mesh"]
		cmi.material_override = layer["mat"]
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(layer["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cart_body.add_child(cmi)

	# 4 rotating octagonal spoked timber wheels (1 shared ArrayMesh each -> 4 draw calls total instead of 12!)
	var wheels: Array[Node3D] = []
	var w_mesh := _get_shared_wheel_mesh()
	var w_mat := _get_shared_wheel_mat()
	for wx: float in [-0.66, 0.66]:
		for wz: float in [-0.56, 0.54]:
			var wmi := MeshInstance3D.new()
			wmi.mesh = w_mesh
			wmi.material_override = w_mat
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wmi.position = Vector3(wx, 0.42, wz)
			cart_body.add_child(wmi)
			wheels.append(wmi)

	# Warm brass side-lantern (scales emission at dusk/night/rain)
	if _lantern_box_cache == null:
		_lantern_box_cache = BoxMesh.new()
		_lantern_box_cache.size = Vector3(0.14, 0.20, 0.14)
	var lant_mat := StandardMaterial3D.new()
	lant_mat.albedo_color = Color(0.96, 0.78, 0.36)
	lant_mat.roughness = 0.30
	lant_mat.emission_enabled = true
	lant_mat.emission = Color(1.0, 0.74, 0.28)
	lant_mat.emission_energy_multiplier = 0.2
	var lant := MeshInstance3D.new()
	lant.mesh = _lantern_box_cache
	lant.material_override = lant_mat
	lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lant.position = Vector3(0.62, 1.18, 0.76)
	cart_body.add_child(lant)

	# Y-billboarded living horse + walking/seated driver
	var horse_spr := _make_sprite(assets, "animal_horse_e.png", "animal_horse_e.png", 0.044)
	horse_spr.position = Vector3(0.0, 0.92, 2.05)
	pivot.add_child(horse_spr)

	var driver_spr := _make_sprite(assets, driver_tex, "npc_city_porter.png", 0.044)
	driver_spr.position = Vector3(0.0, 1.48, 0.74)
	pivot.add_child(driver_spr)

	return {
		"pivot": pivot,
		"cart_body": cart_body,
		"wheels": wheels,
		"lantern_mat": lant_mat,
		"horse_spr": horse_spr,
		"driver_spr": driver_spr,
	}


static func create_rig(parent: Node3D, assets) -> Dictionary:
	var root := Node3D.new()
	root.name = "HD2DRoadConvoys"
	parent.add_child(root)

	var routes := _get_routes()
	var carts: Array[Dictionary] = []
	var cart_specs := [
		{"route_idx": 0, "frac": 0.22, "dir": 1.0, "speed": 58.0, "cargo": "covered", "driver": "npc_city_merchant.png", "lane": 16.0},
		{"route_idx": 1, "frac": 0.18, "dir": 1.0, "speed": 54.0, "cargo": "barrels", "driver": "npc_city_porter.png", "lane": -16.0},
		{"route_idx": 2, "frac": 0.45, "dir": 1.0, "speed": 56.0, "cargo": "cloth",   "driver": "npc_city_merchant.png", "lane": 15.0},
		{"route_idx": 3, "frac": 0.55, "dir": -1.0,"speed": 52.0, "cargo": "covered", "driver": "npc_city_porter.png", "lane": -15.0},
		{"route_idx": 5, "frac": 0.35, "dir": 1.0, "speed": 60.0, "cargo": "barrels", "driver": "npc_city_merchant.png", "lane": 16.0},
		{"route_idx": 8, "frac": 0.42, "dir": -1.0,"speed": 50.0, "cargo": "timber",  "driver": "npc_city_porter.png", "lane": 14.0},
	]
	for i in range(cart_specs.size()):
		var sp: Dictionary = cart_specs[i]
		var r_idx: int = int(sp["route_idx"])
		var route: Dictionary = routes[r_idx]
		var built := _build_merchant_cart(root, assets, String(sp["cargo"]), String(sp["driver"]))
		built["route_idx"] = r_idx
		built["dist"] = float(route["total_len"]) * float(sp["frac"])
		built["dir"] = float(sp["dir"])
		built["speed"] = float(sp["speed"])
		built["lane"] = float(sp["lane"])
		built["wheel_rot"] = 0.0
		built["phase"] = float(i) * 1.37
		carts.append(built)

	var pilgrims: Array[Dictionary] = []
	var pilgrim_specs := [
		{"route_idx": 0, "frac": 0.68, "dir": -1.0, "speed": 34.0, "tex": "npc_city_friar.png",    "lane": -24.0, "lantern": true},
		{"route_idx": 1, "frac": 0.62, "dir": -1.0, "speed": 36.0, "tex": "npc_city_scholar.png",  "lane": 24.0,  "lantern": true},
		{"route_idx": 1, "frac": 0.34, "dir": 1.0,  "speed": 32.0, "tex": "npc_city_woman.png",    "lane": -24.0, "lantern": false},
		{"route_idx": 2, "frac": 0.25, "dir": -1.0, "speed": 35.0, "tex": "npc_city_porter.png",   "lane": -22.0, "lantern": true},
		{"route_idx": 3, "frac": 0.22, "dir": 1.0,  "speed": 34.0, "tex": "npc_city_friar.png",    "lane": 22.0,  "lantern": true},
		{"route_idx": 4, "frac": 0.48, "dir": 1.0,  "speed": 33.0, "tex": "npc_city_scholar.png",  "lane": 18.0,  "lantern": true},
		{"route_idx": 5, "frac": 0.72, "dir": -1.0, "speed": 36.0, "tex": "npc_city_weaver.png",   "lane": -22.0, "lantern": false},
		{"route_idx": 5, "frac": 0.15, "dir": 1.0,  "speed": 31.0, "tex": "npc_city_friar.png",    "lane": 24.0,  "lantern": true},
		{"route_idx": 6, "frac": 0.50, "dir": 1.0,  "speed": 33.0, "tex": "npc_city_scholar.png",  "lane": 18.0,  "lantern": true},
		{"route_idx": 7, "frac": 0.44, "dir": 1.0,  "speed": 34.0, "tex": "npc_city_friar.png",    "lane": -18.0, "lantern": true},
		{"route_idx": 8, "frac": 0.72, "dir": 1.0,  "speed": 35.0, "tex": "npc_city_porter.png",   "lane": -18.0, "lantern": true},
	]
	for pi in range(pilgrim_specs.size()):
		var psp: Dictionary = pilgrim_specs[pi]
		var r_idx: int = int(psp["route_idx"])
		var route: Dictionary = routes[r_idx]
		var holder := Node3D.new()
		root.add_child(holder)
		var spr := _make_sprite(assets, String(psp["tex"]), "npc_city_porter.png", 0.044)
		spr.position = Vector3(0.0, 0.88, 0.0)
		holder.add_child(spr)

		var lmat: StandardMaterial3D = null
		var lmesh: MeshInstance3D = null
		if bool(psp["lantern"]):
			if _pilgrim_lantern_box_cache == null:
				_pilgrim_lantern_box_cache = BoxMesh.new()
				_pilgrim_lantern_box_cache.size = Vector3(0.11, 0.15, 0.11)
			lmat = StandardMaterial3D.new()
			lmat.albedo_color = Color(0.98, 0.80, 0.38)
			lmat.emission_enabled = true
			lmat.emission = Color(1.0, 0.74, 0.26)
			lmat.emission_energy_multiplier = 0.0
			lmesh = MeshInstance3D.new()
			lmesh.mesh = _pilgrim_lantern_box_cache
			lmesh.material_override = lmat
			lmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lmesh.position = Vector3(0.32, 0.78, 0.12)
			holder.add_child(lmesh)

		pilgrims.append({
			"holder": holder,
			"spr": spr,
			"lantern_mat": lmat,
			"lantern_mesh": lmesh,
			"route_idx": r_idx,
			"dist": float(route["total_len"]) * float(psp["frac"]),
			"dir": float(psp["dir"]),
			"speed": float(psp["speed"]),
			"lane": float(psp["lane"]),
			"phase": float(pi) * 1.91,
		})

	return {
		"root": root,
		"carts": carts,
		"pilgrims": pilgrims,
	}


static func _pick_horse_tex(assets, dir2: Vector2) -> Texture2D:
	if assets == null:
		return null
	if absf(dir2.x) >= absf(dir2.y):
		return assets.get_tex("animal_horse_e.png" if dir2.x >= 0.0 else "animal_horse_w.png", "animal_horse_e.png")
	return assets.get_tex("animal_horse_s.png" if dir2.y >= 0.0 else "animal_horse_n.png", "animal_horse_e.png")


static func _should_yield_for_drawbridge(pos2: Vector2, tan2: Vector2) -> bool:
	if not RiverTravel.is_voyage_active():
		return false
	for bc: Vector2 in DRAWBRIDGE_CENTERS:
		var to_br: Vector2 = bc - pos2
		var dist: float = to_br.length()
		if dist > 96.0 and dist < 210.0 and to_br.normalized().dot(tan2) > 0.45:
			if RiverTravel.get_drawbridge_open_amount(bc) > 0.06:
				return true
	return false


static func sync_rig(
	rig: Dictionary,
	delta: float,
	t_now: float,
	cam_focus: Vector3,
	boy_pos_3d: Vector3,
	boy_vis: bool,
	dragon_pos_3d: Vector3,
	dragon_vis: bool,
	ground_y_fn: Callable,
	assets
) -> void:
	if rig.is_empty():
		return
	var root: Node3D = rig.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return

	var wc = GameState.world_clock
	var is_rain: bool = wc != null and wc.is_raining()
	var lantern_gain: float = wc.get_lantern_gain() if wc != null else 0.45
	var rain_pace: float = 1.22 if is_rain else (0.86 if lantern_gain > 0.60 else 1.0)
	var c3_locked: bool = not GameState.book2_started and not GameState.free_travel_unlocked
	var routes := _get_routes()

	# 1. Step Horse-Drawn Merchant Carts
	for c: Dictionary in rig.get("carts", []):
		var route: Dictionary = routes[int(c["route_idx"])]
		var total_len: float = float(route["total_len"])
		var dir_sign: float = float(c["dir"])
		var sample := _sample_route(route, float(c["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tan2: Vector2 = sample["dir"] * dir_sign
		var right2 := Vector2(-tan2.y, tan2.x)
		var lane_pos2 := pos2 + right2 * float(c["lane"])
		var approx_p3 := _global_2d_to_3d(lane_pos2, 0.0)

		# Check distance to camera for culling (still advance route dist cheaply)
		var dcx := approx_p3.x - cam_focus.x
		var dcz := approx_p3.z - cam_focus.z
		var near_cam: bool = (dcx * dcx + dcz * dcz) <= CULL_DIST_SQ
		var pivot: Node3D = c["pivot"]
		pivot.visible = near_cam

		# Yield smoothly if Boy, Dragon, or a lifting Flemish drawbridge is right ahead
		var speed_mul: float = rain_pace
		if _should_yield_for_drawbridge(lane_pos2, tan2):
			speed_mul = 0.0
		elif near_cam:
			var fwd3 := Vector3(tan2.x, 0.0, tan2.y).normalized()
			if boy_vis:
				var to_boy := Vector3(boy_pos_3d.x - approx_p3.x, 0.0, boy_pos_3d.z - approx_p3.z)
				var bdist := to_boy.length()
				if bdist < 4.6 and (bdist < 2.2 or to_boy.normalized().dot(fwd3) > 0.35):
					speed_mul = 0.0
				elif bdist < 7.2 and to_boy.normalized().dot(fwd3) > 0.45:
					speed_mul *= 0.35
			if dragon_vis:
				var to_drg := Vector3(dragon_pos_3d.x - approx_p3.x, 0.0, dragon_pos_3d.z - approx_p3.z)
				if to_drg.length() < 5.8:
					speed_mul = 0.0

		var step_px: float = float(c["speed"]) * speed_mul * delta
		var next_d: float = float(c["dist"]) + dir_sign * step_px
		if next_d >= total_len:
			next_d = total_len
			c["dir"] = -1.0
		elif next_d <= 0.0:
			next_d = 0.0
			c["dir"] = 1.0
		# Respect Book I C3 toll-chain barrier
		if bool(route["c3_gated"]) and c3_locked:
			var next_sample := _sample_route(route, next_d)
			if Vector2(next_sample["pos"]).x >= C3_TOLL_STOP_X and dir_sign > 0.0:
				c["dir"] = -1.0
				next_d = float(c["dist"])
		c["dist"] = next_d

		if not near_cam:
			continue

		var gy: float = float(ground_y_fn.call(approx_p3)) if ground_y_fn.is_valid() else 0.0
		pivot.position = Vector3(approx_p3.x, gy, approx_p3.z)
		pivot.rotation.y = atan2(tan2.x, tan2.y)

		var moving: bool = speed_mul > 0.05
		var ph: float = float(c["phase"])
		if moving:
			c["wheel_rot"] = float(c["wheel_rot"]) + (step_px / Atlas.CANONICAL_PX_PER_M) / 0.38
		var wrot: float = float(c["wheel_rot"])
		for w: Node3D in c["wheels"]:
			w.rotation.x = wrot

		var cbody: Node3D = c["cart_body"]
		cbody.position.y = absf(sin(t_now * 7.5 + ph)) * (0.045 if moving else 0.008)
		# Gently pitch wagon to follow graded connector ramps & stairs
		if ground_y_fn.is_valid():
			var fwd_step := Vector3(tan2.x, 0.0, tan2.y).normalized() * 1.15
			var gy_ahead: float = float(ground_y_fn.call(approx_p3 + fwd_step))
			var gy_behind: float = float(ground_y_fn.call(approx_p3 - fwd_step))
			var slope_pitch: float = clampf(-atan2(gy_ahead - gy_behind, 2.30), -0.26, 0.26)
			cbody.rotation.x = lerpf(cbody.rotation.x, slope_pitch, minf(1.0, delta * 8.0))

		var hspr: Sprite3D = c["horse_spr"]
		var htex := _pick_horse_tex(assets, tan2)
		if htex != null and hspr.texture != htex:
			hspr.texture = htex
		hspr.position.y = 0.92 + (absf(sin(t_now * 8.2 + ph)) * 0.08 if moving else sin(t_now * 2.0 + ph) * 0.015)

		var dspr: Sprite3D = c["driver_spr"]
		dspr.position.y = 1.48 + cbody.position.y
		dspr.flip_h = tan2.x < -0.15

		var lmat: StandardMaterial3D = c["lantern_mat"]
		var glow: float = clampf(lantern_gain * 1.9 + (0.65 if is_rain else 0.0), 0.15, 2.2)
		lmat.emission_energy_multiplier = glow * (0.90 + 0.10 * sin(t_now * 6.5 + ph))

	# 2. Step Wandering Pilgrims & Peddlers
	for p: Dictionary in rig.get("pilgrims", []):
		var route: Dictionary = routes[int(p["route_idx"])]
		var total_len: float = float(route["total_len"])
		var dir_sign: float = float(p["dir"])
		var sample := _sample_route(route, float(p["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tan2: Vector2 = sample["dir"] * dir_sign
		var right2 := Vector2(-tan2.y, tan2.x)
		var lane_pos2 := pos2 + right2 * float(p["lane"])
		var approx_p3 := _global_2d_to_3d(lane_pos2, 0.0)

		var dcx := approx_p3.x - cam_focus.x
		var dcz := approx_p3.z - cam_focus.z
		var near_cam: bool = (dcx * dcx + dcz * dcz) <= CULL_DIST_SQ
		var holder: Node3D = p["holder"]
		holder.visible = near_cam

		var speed_mul: float = rain_pace
		var shy_offset := Vector3.ZERO
		if _should_yield_for_drawbridge(lane_pos2, tan2):
			speed_mul = 0.0
		elif near_cam:
			if boy_vis:
				var to_boy := Vector3(boy_pos_3d.x - approx_p3.x, 0.0, boy_pos_3d.z - approx_p3.z)
				if to_boy.length() < 2.1:
					speed_mul = 0.0
			if dragon_vis:
				var from_drg := Vector3(approx_p3.x - dragon_pos_3d.x, 0.0, approx_p3.z - dragon_pos_3d.z)
				var dlen := from_drg.length()
				if dlen < 4.5 and dlen > 0.05:
					shy_offset = from_drg.normalized() * (4.5 - dlen) * 0.25
					speed_mul *= 1.35

		var step_px: float = float(p["speed"]) * speed_mul * delta
		var next_d: float = float(p["dist"]) + dir_sign * step_px
		if next_d >= total_len:
			next_d = total_len
			p["dir"] = -1.0
		elif next_d <= 0.0:
			next_d = 0.0
			p["dir"] = 1.0
		if bool(route["c3_gated"]) and c3_locked:
			var next_sample := _sample_route(route, next_d)
			if Vector2(next_sample["pos"]).x >= C3_TOLL_STOP_X and dir_sign > 0.0:
				p["dir"] = -1.0
				next_d = float(p["dist"])
		p["dist"] = next_d

		if not near_cam:
			continue

		var p3_final := approx_p3 + shy_offset
		var gy: float = float(ground_y_fn.call(p3_final)) if ground_y_fn.is_valid() else 0.0
		holder.position = Vector3(p3_final.x, gy, p3_final.z)

		var moving: bool = speed_mul > 0.05
		var ph: float = float(p["phase"])
		var spr: Sprite3D = p["spr"]
		spr.position.y = 0.88 + (absf(sin(t_now * 7.8 + ph)) * 0.085 if moving else 0.0)
		spr.flip_h = tan2.x < -0.10

		var lmat: StandardMaterial3D = p.get("lantern_mat")
		var lmesh: MeshInstance3D = p.get("lantern_mesh")
		if lmat != null and lmesh != null:
			var show_l: bool = lantern_gain > 0.35 or is_rain
			lmesh.visible = show_l
			if show_l:
				lmat.emission_energy_multiplier = clampf(lantern_gain * 1.85 + (0.55 if is_rain else 0.0), 0.3, 2.0)
				lmesh.position.x = -0.32 if spr.flip_h else 0.32
