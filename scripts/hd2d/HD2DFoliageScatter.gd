class_name HD2DFoliageScatter
extends RefCounted

## Octopath-Style HD-2D Foliage, Layered Pixel-Art Trees & Rustic Diorama Scatter Toolkit.
## Uses a single 256x128 4x2 foliage card atlas (tex_foliage_cards_atlas.png) and wind sway shader
## (hd2d_foliage_sway.gdshader) to batch thousands of lush tufts, wildflowers, ferns, bushes,
## cliff-rim fringes, layered pixel-art pines/oaks, and rustic wooden dressing into minimal draw calls.

const StageBuilder := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const ATLAS_COLS := 4.0
const ATLAS_ROWS := 2.0
const UV_INSET_U := 0.0012
const UV_INSET_V := 0.0020
const UPWARD_NORMAL := Vector3(0.0, 0.85, 0.35)

## Canonical 4x2 foliage card atlas mapping (64x64 tiles inside 256x128 RGBA PNG):
const FLORA_SPECS: Dictionary = {
	"grass": {
		"col": 0, "row": 0, "w": 0.92, "h": 0.72, "crossed_3": false,
		"sway_amp": 0.075, "sway_speed": 2.10, "base_ao": 0.60, "cast_shadow": false,
	},
	"flower": {
		"col": 1, "row": 0, "w": 0.84, "h": 0.66, "crossed_3": false,
		"sway_amp": 0.065, "sway_speed": 1.95, "base_ao": 0.66, "cast_shadow": false,
	},
	"fern": {
		"col": 2, "row": 0, "w": 1.08, "h": 0.78, "crossed_3": false,
		"sway_amp": 0.055, "sway_speed": 1.75, "base_ao": 0.58, "cast_shadow": false,
	},
	"bush": {
		"col": 3, "row": 0, "w": 1.44, "h": 1.18, "crossed_3": true,
		"sway_amp": 0.040, "sway_speed": 1.50, "base_ao": 0.58, "cast_shadow": true,
	},
	"reeds": {
		"col": 3, "row": 1, "w": 0.96, "h": 1.28, "crossed_3": false,
		"sway_amp": 0.110, "sway_speed": 2.30, "base_ao": 0.72, "cast_shadow": false,
	},
	"cliff_fringe": {
		"col": 2, "row": 1, "w": 1.18, "h": 0.74, "crossed_3": false,
		"sway_amp": 0.040, "sway_speed": 1.70, "base_ao": 0.76, "cast_shadow": false,
	},
}

const FLORA_ORDER: Array[String] = ["grass", "flower", "fern", "bush", "reeds", "cliff_fringe"]

static var _card_mesh_cache: Dictionary = {}
static var _fringe_mesh_cache: Dictionary = {}
static var _octo_pine_canopy_mesh: ArrayMesh = null
static var _octo_oak_canopy_mesh: ArrayMesh = null
static var _fence_mesh: ArrayMesh = null
static var _log_mesh: ArrayMesh = null
static var _signpost_mesh: ArrayMesh = null
static var _bark_vcol_mat: StandardMaterial3D = null
static var _timber_vcol_mat: StandardMaterial3D = null


# ---------------------------------------------------------------------------
# Internal Geometry & Material Helpers
# ---------------------------------------------------------------------------

static func _append_quad(
	st: SurfaceTool,
	bl: Vector3,
	br: Vector3,
	tr: Vector3,
	tl: Vector3,
	u0: float,
	v_top: float,
	u1: float,
	v_bot: float,
	normal: Vector3
) -> void:
	var n := normal.normalized()
	st.set_normal(n)
	st.set_uv(Vector2(u0, v_bot))
	st.add_vertex(bl)
	st.set_normal(n)
	st.set_uv(Vector2(u0, v_top))
	st.add_vertex(tl)
	st.set_normal(n)
	st.set_uv(Vector2(u1, v_top))
	st.add_vertex(tr)

	st.set_normal(n)
	st.set_uv(Vector2(u0, v_bot))
	st.add_vertex(bl)
	st.set_normal(n)
	st.set_uv(Vector2(u1, v_top))
	st.add_vertex(tr)
	st.set_normal(n)
	st.set_uv(Vector2(u1, v_bot))
	st.add_vertex(br)


static func _append_box_to_st(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	uv_density: float = 0.65,
	rot_y: float = 0.0
) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var basis := Basis(Vector3.UP, rot_y)

	var faces: Array[Dictionary] = [
		{"n": Vector3(0, 0, 1), "v": [Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)], "u": size.x, "vv": size.y},
		{"n": Vector3(0, 0, -1), "v": [Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz)], "u": size.x, "vv": size.y},
		{"n": Vector3(1, 0, 0), "v": [Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz)], "u": size.z, "vv": size.y},
		{"n": Vector3(-1, 0, 0), "v": [Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz)], "u": size.z, "vv": size.y},
		{"n": Vector3(0, 1, 0), "v": [Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz)], "u": size.x, "vv": size.z},
		{"n": Vector3(0, -1, 0), "v": [Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)], "u": size.x, "vv": size.z},
	]
	for f in faces:
		var fn: Vector3 = (basis * Vector3(f["n"])).normalized()
		var pts: Array = f["v"]
		var p0: Vector3 = center + basis * Vector3(pts[0])
		var p1: Vector3 = center + basis * Vector3(pts[1])
		var p2: Vector3 = center + basis * Vector3(pts[2])
		var p3: Vector3 = center + basis * Vector3(pts[3])
		var us: float = maxf(0.1, float(f["u"]) * uv_density)
		var vs: float = maxf(0.1, float(f["vv"]) * uv_density)
		_append_quad(st, p0, p1, p2, p3, 0.0, 0.0, us, vs, fn)


static func _get_bark_vcol_material() -> StandardMaterial3D:
	if _bark_vcol_mat != null:
		return _bark_vcol_mat
	var base := StageBuilder.make_surface_material(
		"res://assets/hd2d/textures/tex_tree_bark.png",
		0.55,
		0.92,
		Color(0.86, 0.80, 0.74),
		false
	)
	_bark_vcol_mat = base.duplicate() as StandardMaterial3D
	_bark_vcol_mat.vertex_color_use_as_albedo = true
	_bark_vcol_mat.vertex_color_is_srgb = true
	return _bark_vcol_mat


static func _get_timber_vcol_material() -> StandardMaterial3D:
	if _timber_vcol_mat != null:
		return _timber_vcol_mat
	var base := StageBuilder.make_surface_material(
		"res://assets/hd2d/textures/tex_dark_timber.png",
		0.65,
		0.90,
		Color(0.92, 0.88, 0.82),
		false
	)
	_timber_vcol_mat = base.duplicate() as StandardMaterial3D
	_timber_vcol_mat.vertex_color_use_as_albedo = true
	_timber_vcol_mat.vertex_color_is_srgb = true
	return _timber_vcol_mat


# ---------------------------------------------------------------------------
# 1. Atlas Tile Crossed-Card & Cliff-Fringe Mesh Generators
# ---------------------------------------------------------------------------

static func _make_crossed_card_mesh(col: int, row: int, w: float, h: float, crossed_3: bool = false) -> ArrayMesh:
	var key := "%d|%d|%.3f|%.3f|%d" % [col, row, w, h, 1 if crossed_3 else 0]
	if _card_mesh_cache.has(key):
		return _card_mesh_cache[key]

	var u0: float = float(col) / ATLAS_COLS + UV_INSET_U
	var u1: float = float(col + 1) / ATLAS_COLS - UV_INSET_U
	var v_top: float = float(row) / ATLAS_ROWS + UV_INSET_V
	var v_bot: float = float(row + 1) / ATLAS_ROWS - UV_INSET_V

	var hw: float = w * 0.5
	var y_bot: float = -0.03
	var y_top: float = h - 0.03
	var angles: Array[float] = [0.0, PI * 0.5]
	if crossed_3:
		angles = [0.0, PI / 3.0, PI * 2.0 / 3.0]
	var n_up := UPWARD_NORMAL.normalized()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang in angles:
		var ca: float = cos(ang)
		var sa: float = sin(ang)
		var dx: float = ca * hw
		var dz: float = sa * hw
		var bl := Vector3(-dx, y_bot, -dz)
		var br := Vector3(dx, y_bot, dz)
		var tr := Vector3(dx, y_top, dz)
		var tl := Vector3(-dx, y_top, -dz)
		_append_quad(st, bl, br, tr, tl, u0, v_top, u1, v_bot, n_up)

	st.index()
	var mesh := st.commit()
	_card_mesh_cache[key] = mesh
	return mesh


static func _make_cliff_fringe_card_mesh(w: float = 1.18, h: float = 0.74) -> ArrayMesh:
	var key := "%.3f|%.3f" % [w, h]
	if _fringe_mesh_cache.has(key):
		return _fringe_mesh_cache[key]

	var u0: float = 2.0 / ATLAS_COLS + UV_INSET_U
	var u1: float = 3.0 / ATLAS_COLS - UV_INSET_U
	var v_top: float = 1.0 / ATLAS_ROWS + UV_INSET_V
	var v_bot: float = 2.0 / ATLAS_ROWS - UV_INSET_V

	var hw: float = w * 0.5
	var y_top: float = 0.06
	var y_bot: float = -h + 0.06
	var z_top: float = 0.06
	var z_bot: float = 0.16
	var n_fringe := Vector3(0.0, 0.78, 0.62).normalized()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bl := Vector3(-hw, y_bot, z_bot)
	var br := Vector3(hw, y_bot, z_bot)
	var tr := Vector3(hw, y_top, z_top)
	var tl := Vector3(-hw, y_top, z_top)
	_append_quad(st, bl, br, tr, tl, u0, v_top, u1, v_bot, n_fringe)

	st.index()
	var mesh := st.commit()
	_fringe_mesh_cache[key] = mesh
	return mesh


static func _make_octo_pine_canopy_mesh() -> ArrayMesh:
	if _octo_pine_canopy_mesh != null:
		return _octo_pine_canopy_mesh

	var u0: float = 0.0 / ATLAS_COLS + UV_INSET_U
	var u1: float = 1.0 / ATLAS_COLS - UV_INSET_U
	var v_top: float = 1.0 / ATLAS_ROWS + UV_INSET_V
	var v_bot: float = 2.0 / ATLAS_ROWS - UV_INSET_V
	var n_up := UPWARD_NORMAL.normalized()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tier 1: Lower lush dark-emerald bough skirt (3 crossed planes at 0/60/120 deg)
	var hw1: float = 1.78
	var y1_bot: float = 1.05
	var y1_top: float = 3.80
	for i in range(3):
		var ang: float = float(i) * (PI / 3.0)
		var dx: float = cos(ang) * hw1
		var dz: float = sin(ang) * hw1
		_append_quad(
			st,
			Vector3(-dx, y1_bot, -dz),
			Vector3(dx, y1_bot, dz),
			Vector3(dx, y1_top, dz),
			Vector3(-dx, y1_top, -dz),
			u0, v_top, u1, v_bot, n_up
		)

	# Tier 2: Upper sunlit spire boughs (3 crossed planes rotated +30 deg for full silhouette)
	var hw2: float = 1.32
	var y2_bot: float = 2.55
	var y2_top: float = 5.20
	for i in range(3):
		var ang: float = float(i) * (PI / 3.0) + (PI / 6.0)
		var dx: float = cos(ang) * hw2
		var dz: float = sin(ang) * hw2
		_append_quad(
			st,
			Vector3(-dx, y2_bot, -dz),
			Vector3(dx, y2_bot, dz),
			Vector3(dx, y2_top, dz),
			Vector3(-dx, y2_top, -dz),
			u0, v_top, u1, v_bot, n_up
		)

	# Overhead pitched pine needle crown cap (fills top-down diorama silhouette without harsh X seams)
	var v_cap_bot: float = lerpf(v_top, v_bot, 0.56)
	var n_cap := Vector3(0.0, 0.94, 0.34).normalized()
	var cap_r: float = 1.48
	_append_quad(
		st,
		Vector3(-cap_r, 2.35, cap_r * 0.72),
		Vector3(cap_r, 2.35, cap_r * 0.72),
		Vector3(cap_r * 0.85, 3.15, -cap_r * 0.72),
		Vector3(-cap_r * 0.85, 3.15, -cap_r * 0.72),
		u0, v_top, u1, v_cap_bot, n_cap
	)

	st.index()
	_octo_pine_canopy_mesh = st.commit()
	return _octo_pine_canopy_mesh


static func _make_octo_oak_canopy_mesh() -> ArrayMesh:
	if _octo_oak_canopy_mesh != null:
		return _octo_oak_canopy_mesh

	var u0: float = 1.0 / ATLAS_COLS + UV_INSET_U
	var u1: float = 2.0 / ATLAS_COLS - UV_INSET_U
	var v_top: float = 1.0 / ATLAS_ROWS + UV_INSET_V
	var v_bot: float = 2.0 / ATLAS_ROWS - UV_INSET_V
	var n_up := UPWARD_NORMAL.normalized()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 3 crossed vertical broadleaf crown cards (0/60/120 deg)
	var hw: float = 2.10
	var y_bot: float = 1.55
	var y_top: float = 4.75
	for i in range(3):
		var ang: float = float(i) * (PI / 3.0)
		var dx: float = cos(ang) * hw
		var dz: float = sin(ang) * hw
		_append_quad(
			st,
			Vector3(-dx, y_bot, -dz),
			Vector3(dx, y_bot, dz),
			Vector3(dx, y_top, dz),
			Vector3(-dx, y_top, -dz),
			u0, v_top, u1, v_bot, n_up
		)

	# Top canopy dome cards (use upper-crown V coordinates so overhead caps stay sunlit & warm)
	var v_cap_bot: float = lerpf(v_top, v_bot, 0.54)
	var n_cap := Vector3(0.0, 0.96, 0.28).normalized()
	var cap_r: float = 1.72
	var cap_y_lo: float = 3.65
	var cap_y_hi: float = 4.55
	_append_quad(
		st,
		Vector3(-cap_r, cap_y_lo, cap_r * 0.72),
		Vector3(cap_r, cap_y_lo, cap_r * 0.72),
		Vector3(cap_r * 0.92, cap_y_hi, -cap_r * 0.72),
		Vector3(-cap_r * 0.92, cap_y_hi, -cap_r * 0.72),
		u0, v_top, u1, v_cap_bot, n_cap
	)
	_append_quad(
		st,
		Vector3(-cap_r * 0.78, cap_y_lo + 0.12, -cap_r * 0.78),
		Vector3(cap_r * 0.78, cap_y_hi - 0.08, -cap_r * 0.78),
		Vector3(cap_r * 0.78, cap_y_hi - 0.08, cap_r * 0.78),
		Vector3(-cap_r * 0.78, cap_y_lo + 0.12, cap_r * 0.78),
		u0, v_top, u1, v_cap_bot, n_cap
	)

	st.index()
	_octo_oak_canopy_mesh = st.commit()
	return _octo_oak_canopy_mesh


static func _make_wooden_fence_mesh() -> ArrayMesh:
	if _fence_mesh != null:
		return _fence_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 2 weathered vertical posts embedded -0.25m for slope anchoring
	_append_box_to_st(st, Vector3(-0.88, 0.36, 0.0), Vector3(0.14, 1.24, 0.14), 0.75, 0.04)
	_append_box_to_st(st, Vector3(0.88, 0.38, 0.0), Vector3(0.14, 1.28, 0.14), 0.75, -0.05)
	# 2 horizontal wooden rails spanning 2.0m
	_append_box_to_st(st, Vector3(0.0, 0.42, 0.05), Vector3(2.04, 0.11, 0.07), 0.65, 0.0)
	_append_box_to_st(st, Vector3(0.0, 0.78, 0.05), Vector3(2.06, 0.12, 0.08), 0.65, 0.01)
	st.index()
	_fence_mesh = st.commit()
	return _fence_mesh


static func _make_fallen_log_mesh() -> ArrayMesh:
	if _log_mesh != null:
		return _log_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 8
	var x0: float = -1.18
	var x1: float = 1.18
	var r0: float = 0.25
	var r1: float = 0.19
	var cy: float = 0.16
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	var norms: Array[Vector3] = []
	for i in range(segs + 1):
		var ang: float = (float(i) / float(segs)) * TAU
		var ca: float = cos(ang)
		var sa: float = sin(ang)
		ring0.append(Vector3(x0, cy + sa * r0, ca * r0))
		ring1.append(Vector3(x1, cy + sa * r1, ca * r1))
		norms.append(Vector3(0.0, sa, ca).normalized())

	for i in range(segs):
		var u0: float = float(i) / float(segs) * 1.4
		var u1: float = float(i + 1) / float(segs) * 1.4
		var n0: Vector3 = norms[i]
		var n1: Vector3 = norms[i + 1]
		st.set_normal(n0)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(ring0[i])
		st.set_normal(n0)
		st.set_uv(Vector2(u0, 1.8))
		st.add_vertex(ring1[i])
		st.set_normal(n1)
		st.set_uv(Vector2(u1, 1.8))
		st.add_vertex(ring1[i + 1])

		st.set_normal(n0)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(ring0[i])
		st.set_normal(n1)
		st.set_uv(Vector2(u1, 1.8))
		st.add_vertex(ring1[i + 1])
		st.set_normal(n1)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(ring0[i + 1])

	# Cap both ends
	var c0 := Vector3(x0, cy, 0.0)
	var c1 := Vector3(x1, cy, 0.0)
	for i in range(segs):
		st.set_normal(Vector3(-1, 0, 0))
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(c0)
		st.set_normal(Vector3(-1, 0, 0))
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(ring0[i + 1])
		st.set_normal(Vector3(-1, 0, 0))
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(ring0[i])

		st.set_normal(Vector3(1, 0, 0))
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(c1)
		st.set_normal(Vector3(1, 0, 0))
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(ring1[i])
		st.set_normal(Vector3(1, 0, 0))
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(ring1[i + 1])

	st.index()
	_log_mesh = st.commit()
	return _log_mesh


static func _make_signpost_mesh() -> ArrayMesh:
	if _signpost_mesh != null:
		return _signpost_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Main timber post embedded -0.25m
	_append_box_to_st(st, Vector3(0.0, 0.85, 0.0), Vector3(0.14, 2.20, 0.14), 0.70, 0.0)
	# Little weathered cap
	_append_box_to_st(st, Vector3(0.0, 1.98, 0.0), Vector3(0.20, 0.08, 0.20), 0.70, 0.0)
	# Upper directional sign blade
	_append_box_to_st(st, Vector3(0.38, 1.64, 0.08), Vector3(0.92, 0.26, 0.06), 0.70, 0.04)
	# Lower opposite cross-blade
	_append_box_to_st(st, Vector3(-0.30, 1.30, -0.06), Vector3(0.76, 0.22, 0.06), 0.70, -0.18)
	st.index()
	_signpost_mesh = st.commit()
	return _signpost_mesh


static func _emit_multimesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	mat: Material,
	xforms: Array[Transform3D],
	colors: Array[Color],
	cast_shadow: GeometryInstance3D.ShadowCastingSetting
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i] if i < colors.size() else Color.WHITE)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = cast_shadow
	mmi.visibility_range_end = 0.0
	mmi.extra_cull_margin = 1.6
	parent.add_child(mmi)
	return mmi


# ---------------------------------------------------------------------------
# 2. Ground-Cover Foliage Batches
# ---------------------------------------------------------------------------

static func build_grass_and_flora_multimeshes(
	parent: Node3D,
	placements: Array[Dictionary],
	name_prefix: String = "Foliage"
) -> Array[MultiMeshInstance3D]:
	var result: Array[MultiMeshInstance3D] = []
	if parent == null or placements.is_empty():
		return result

	var buckets_xf: Dictionary = {}
	var buckets_col: Dictionary = {}
	for p in placements:
		var kind: String = str(p.get("kind", "grass"))
		if not FLORA_SPECS.has(kind):
			kind = "grass"
		if not buckets_xf.has(kind):
			buckets_xf[kind] = [] as Array[Transform3D]
			buckets_col[kind] = [] as Array[Color]
		var pos: Vector3 = Vector3(p.get("pos", Vector3.ZERO))
		var sc: float = maxf(0.15, float(p.get("scale", 1.0)))
		var yaw: float = float(p.get("yaw", 0.0))
		var tint: Color = Color(p.get("tint", Color.WHITE))
		var basis := Basis(Vector3.UP, yaw)
		if kind != "cliff_fringe":
			# Subtle organic wind-lean & tuft pitch variation so meadows look handcrafted
			var lean_amp: float = 0.11 if kind == "reeds" else (0.085 if kind == "grass" or kind == "flower" else 0.055)
			var lean_x: float = sin(pos.x * 1.37 + pos.z * 0.91) * lean_amp
			var lean_z: float = cos(pos.x * 0.83 - pos.z * 1.49) * lean_amp
			basis = basis * Basis(Vector3.RIGHT, lean_x) * Basis(Vector3.FORWARD, lean_z)
		basis = basis.scaled(Vector3(sc, sc, sc))
		(buckets_xf[kind] as Array[Transform3D]).append(Transform3D(basis, pos))
		(buckets_col[kind] as Array[Color]).append(tint)

	for kind in FLORA_ORDER:
		if not buckets_xf.has(kind):
			continue
		var xfs: Array[Transform3D] = buckets_xf[kind]
		if xfs.is_empty():
			continue
		var cols: Array[Color] = buckets_col[kind]
		var spec: Dictionary = FLORA_SPECS[kind]
		var mesh: ArrayMesh = null
		if kind == "cliff_fringe":
			mesh = _make_cliff_fringe_card_mesh(float(spec["w"]), float(spec["h"]))
		else:
			mesh = _make_crossed_card_mesh(
				int(spec["col"]),
				int(spec["row"]),
				float(spec["w"]),
				float(spec["h"]),
				bool(spec["crossed_3"])
			)
		var mat := StageBuilder.make_foliage_sway_material(
			float(spec["sway_amp"]),
			float(spec["sway_speed"]),
			0.48,
			float(spec["base_ao"])
		)
		var shadow_mode := (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if bool(spec["cast_shadow"])
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		var mmi := _emit_multimesh(
			parent,
			"%s_%s" % [name_prefix, kind],
			mesh,
			mat,
			xfs,
			cols,
			shadow_mode
		)
		result.append(mmi)

	return result


# ---------------------------------------------------------------------------
# 3. Octopath Layered Pixel-Art Trees
# ---------------------------------------------------------------------------

static func build_octopath_trees_multimesh(
	parent: Node3D,
	tree_placements: Array[Dictionary],
	name_prefix: String = "OctoTrees"
) -> Array[MultiMeshInstance3D]:
	var result: Array[MultiMeshInstance3D] = []
	if parent == null or tree_placements.is_empty():
		return result

	var pine_xfs: Array[Transform3D] = []
	var pine_trunk_cols: Array[Color] = []
	var pine_canopy_cols: Array[Color] = []

	var oak_xfs: Array[Transform3D] = []
	var oak_trunk_cols: Array[Color] = []
	var oak_canopy_cols: Array[Color] = []

	for tp in tree_placements:
		var kind: String = str(tp.get("kind", "pine"))
		var pos: Vector3 = Vector3(tp.get("pos", Vector3.ZERO))
		var sc: float = maxf(0.35, float(tp.get("scale", 1.0)))
		var yaw: float = float(tp.get("yaw", 0.0))
		var tint: Color = Color(tp.get("tint", Color.WHITE))
		var h_var: float = 0.94 + 0.14 * absf(sin(pos.x * 0.31 + pos.z * 0.23))
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * h_var, sc))
		var xf := Transform3D(basis, pos)

		# Rich Octopath sunlit-golden vs deep Flemish woodland emerald variation
		var shade_f: float = 0.80 + 0.24 * (0.5 + 0.5 * sin(pos.x * 0.17 - pos.z * 0.19))
		var warm_f: float = 0.5 + 0.5 * cos(pos.x * 0.11 + pos.z * 0.13)
		var bark_c := Color(0.86 * shade_f, 0.80 * shade_f, 0.74 * shade_f, 1.0)
		var canopy_c: Color
		if kind == "oak":
			canopy_c = Color(
				clampf(tint.r * shade_f * lerpf(0.92, 1.08, warm_f), 0.34, 1.14),
				clampf(tint.g * shade_f * lerpf(0.96, 1.02, warm_f), 0.36, 1.12),
				clampf(tint.b * shade_f * lerpf(0.90, 0.78, warm_f), 0.28, 1.02),
				1.0
			)
		else:
			canopy_c = Color(
				clampf(tint.r * shade_f * lerpf(0.76, 0.90, warm_f), 0.28, 1.02),
				clampf(tint.g * shade_f * lerpf(0.88, 0.98, warm_f), 0.34, 1.08),
				clampf(tint.b * shade_f * lerpf(0.84, 0.78, warm_f), 0.30, 1.00),
				1.0
			)

		if kind == "oak":
			oak_xfs.append(xf)
			oak_trunk_cols.append(bark_c)
			oak_canopy_cols.append(canopy_c)
		else:
			pine_xfs.append(xf)
			pine_trunk_cols.append(bark_c)
			pine_canopy_cols.append(canopy_c)

	var bark_mat := _get_bark_vcol_material()

	if not pine_xfs.is_empty():
		var pine_trunk_m := StageBuilder.make_tiered_pine_trunk_mesh()
		var pine_canopy_m := _make_octo_pine_canopy_mesh()
		var pine_mat := StageBuilder.make_foliage_sway_material(0.048, 1.35, 0.45, 0.72)
		result.append(_emit_multimesh(
			parent, "%s_PineTrunks" % name_prefix, pine_trunk_m, bark_mat,
			pine_xfs, pine_trunk_cols, GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		))
		result.append(_emit_multimesh(
			parent, "%s_PineCanopies" % name_prefix, pine_canopy_m, pine_mat,
			pine_xfs, pine_canopy_cols, GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		))

	if not oak_xfs.is_empty():
		var oak_trunk_m := StageBuilder.make_tiered_oak_trunk_mesh()
		var oak_canopy_m := _make_octo_oak_canopy_mesh()
		var oak_mat := StageBuilder.make_foliage_sway_material(0.056, 1.45, 0.45, 0.76)
		result.append(_emit_multimesh(
			parent, "%s_OakTrunks" % name_prefix, oak_trunk_m, bark_mat,
			oak_xfs, oak_trunk_cols, GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		))
		result.append(_emit_multimesh(
			parent, "%s_OakCanopies" % name_prefix, oak_canopy_m, oak_mat,
			oak_xfs, oak_canopy_cols, GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		))

	return result


# ---------------------------------------------------------------------------
# 4. Rustic Diorama Dressing (Fences, Fallen Logs, Signposts)
# ---------------------------------------------------------------------------

static func build_rustic_dressing_multimesh(
	parent: Node3D,
	fences: Array[Dictionary],
	logs: Array[Dictionary],
	signposts: Array[Dictionary],
	name_prefix: String = "RusticDressing"
) -> Array[MultiMeshInstance3D]:
	var result: Array[MultiMeshInstance3D] = []
	if parent == null:
		return result

	var timber_mat := _get_timber_vcol_material()
	var bark_mat := _get_bark_vcol_material()

	if not fences.is_empty():
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		for d in fences:
			var pos: Vector3 = Vector3(d.get("pos", Vector3.ZERO))
			var sc: float = maxf(0.25, float(d.get("scale", 1.0)))
			var len_sc: float = maxf(0.35, float(d.get("length", 2.0)) * 0.5)
			var yaw: float = float(d.get("yaw", 0.0))
			var tint: Color = Color(d.get("tint", Color(0.95, 0.91, 0.85)))
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc * len_sc, sc, sc))
			xfs.append(Transform3D(basis, pos))
			cols.append(tint)
		result.append(_emit_multimesh(
			parent, "%s_Fences" % name_prefix, _make_wooden_fence_mesh(), timber_mat,
			xfs, cols, GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		))

	if not logs.is_empty():
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		for d in logs:
			var pos: Vector3 = Vector3(d.get("pos", Vector3.ZERO))
			var sc: float = maxf(0.25, float(d.get("scale", 1.0)))
			var len_sc: float = maxf(0.45, float(d.get("length", 2.4)) / 2.4)
			var yaw: float = float(d.get("yaw", 0.0))
			var tint: Color = Color(d.get("tint", Color(0.84, 0.88, 0.78)))
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc * len_sc, sc, sc))
			xfs.append(Transform3D(basis, pos))
			cols.append(tint)
		result.append(_emit_multimesh(
			parent, "%s_Logs" % name_prefix, _make_fallen_log_mesh(), bark_mat,
			xfs, cols, GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		))

	if not signposts.is_empty():
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		for d in signposts:
			var pos: Vector3 = Vector3(d.get("pos", Vector3.ZERO))
			var sc: float = maxf(0.35, float(d.get("scale", 1.0)))
			var yaw: float = float(d.get("yaw", 0.0))
			var tint: Color = Color(d.get("tint", Color(0.96, 0.92, 0.86)))
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
			xfs.append(Transform3D(basis, pos))
			cols.append(tint)
		result.append(_emit_multimesh(
			parent, "%s_Signposts" % name_prefix, _make_signpost_mesh(), timber_mat,
			xfs, cols, GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		))

	return result


# ---------------------------------------------------------------------------
# 5. High-Level Terrace-Aware Scatter Helper
# ---------------------------------------------------------------------------

static func _hash2i(ix: int, iy: int, seed_v: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + seed_v * 1442695041)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 2147483647.0


static func _vnoise2(x: float, y: float, seed_v: int) -> float:
	var ix: int = int(floor(x))
	var iy: int = int(floor(y))
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash2i(ix, iy, seed_v)
	var b: float = _hash2i(ix + 1, iy, seed_v)
	var c: float = _hash2i(ix, iy + 1, seed_v)
	var d: float = _hash2i(ix + 1, iy + 1, seed_v)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


static func _sample_pos3(to_3d_fn: Callable, wx: float, wy: float, h: float, two_arg: bool) -> Vector3:
	if two_arg:
		var v: Vector3 = Vector3(to_3d_fn.call(wx, wy))
		return Vector3(v.x, h, v.z)
	return Vector3(to_3d_fn.call(wx, wy, h))


static func _sample_offset_pos3(
	wx: float,
	wy: float,
	off_x_m: float,
	off_z_m: float,
	px_per_m: float,
	height_fn: Callable,
	to_3d_fn: Callable,
	two_arg: bool
) -> Dictionary:
	var fx: float = wx + off_x_m * px_per_m
	var fy: float = wy + off_z_m * px_per_m
	var fh: float = float(height_fn.call(fx, fy))
	return {
		"wx": fx,
		"wy": fy,
		"h": fh,
		"pos3": _sample_pos3(to_3d_fn, fx, fy, fh, two_arg),
	}


static func _mul_tint(base_c: Color, biome_c: Color) -> Color:
	return Color(
		base_c.r * biome_c.r,
		base_c.g * biome_c.g,
		base_c.b * biome_c.b,
		1.0
	)


static func scatter_along_terraces(
	parent: Node3D,
	bounds_2d: Rect2,
	step_px: float,
	height_fn: Callable,
	to_3d_fn: Callable,
	opts: Dictionary = {}
) -> Dictionary:
	var empty_out := {
		"flora_nodes": [] as Array[MultiMeshInstance3D],
		"tree_nodes": [] as Array[MultiMeshInstance3D],
		"dressing_nodes": [] as Array[MultiMeshInstance3D],
		"counts": {"flora": 0, "trees": 0, "fences": 0, "logs": 0, "signposts": 0},
	}
	if parent == null or not height_fn.is_valid() or not to_3d_fn.is_valid():
		return empty_out
	if bounds_2d.size.x <= 1.0 or bounds_2d.size.y <= 1.0:
		return empty_out

	var px_per_m: float = maxf(1.0, float(opts.get("px_per_m", 36.0)))
	var step: float = maxf(16.0, step_px)
	var probe_px: float = maxf(20.0, float(opts.get("probe_px", step * 0.78)))
	var cliff_delta: float = maxf(0.25, float(opts.get("cliff_delta_m", 0.72)))
	var seed_v: int = int(opts.get("seed", 1337))
	var density: float = clampf(float(opts.get("density", 1.0)), 0.1, 2.5)
	var name_prefix: String = str(opts.get("name_prefix", "TerraceFoliage"))
	var biome_tint: Color = Color(opts.get("biome_tint", Color.WHITE))
	var tree_min_elev: float = float(opts.get("tree_min_elev", 0.35))
	var tree_spacing_px: float = maxf(56.0, float(opts.get("tree_spacing_px", step * 1.85)))
	var pine_ratio: float = clampf(float(opts.get("pine_ratio", 0.58)), 0.0, 1.0)
	var spawn_trees: bool = bool(opts.get("spawn_trees", true))
	var spawn_dressing: bool = bool(opts.get("spawn_fences", true))
	var max_flora: int = maxi(100, int(opts.get("max_flora", 4500)))
	var max_trees: int = maxi(16, int(opts.get("max_trees", 420)))

	var is_road_fn: Callable = opts.get("is_road_fn", Callable())
	var is_water_fn: Callable = opts.get("is_water_fn", Callable())
	var is_excluded_fn: Callable = opts.get("is_excluded_fn", Callable())
	var has_road: bool = is_road_fn.is_valid()
	var has_water: bool = is_water_fn.is_valid()
	var has_excl: bool = is_excluded_fn.is_valid()
	var to_3d_two_arg: bool = to_3d_fn.get_argument_count() == 2

	var flora_placements: Array[Dictionary] = []
	var tree_placements: Array[Dictionary] = []
	var fences: Array[Dictionary] = []
	var logs: Array[Dictionary] = []
	var signposts: Array[Dictionary] = []
	var occupied_trees: Dictionary = {}
	var occupied_fences: Dictionary = {}

	var cols: int = maxi(1, int(ceil(bounds_2d.size.x / step)))
	var rows: int = maxi(1, int(ceil(bounds_2d.size.y / step)))

	for gy in range(rows):
		for gx in range(cols):
			var r0: float = _hash2i(gx, gy, seed_v)
			var r1: float = _hash2i(gx + 101, gy - 53, seed_v + 17)
			var r2: float = _hash2i(gx - 37, gy + 193, seed_v + 59)
			var wx: float = bounds_2d.position.x + (float(gx) + 0.18 + r0 * 0.64) * step
			var wy: float = bounds_2d.position.y + (float(gy) + 0.18 + r1 * 0.64) * step
			if not bounds_2d.has_point(Vector2(wx, wy)):
				continue
			if has_excl and bool(is_excluded_fn.call(wx, wy)):
				continue
			if has_water and bool(is_water_fn.call(wx, wy)):
				continue
			if has_road and bool(is_road_fn.call(wx, wy)):
				continue

			var h: float = float(height_fn.call(wx, wy))
			var h_n: float = float(height_fn.call(wx, wy - probe_px))
			var h_s: float = float(height_fn.call(wx, wy + probe_px))
			var h_w: float = float(height_fn.call(wx - probe_px, wy))
			var h_e: float = float(height_fn.call(wx + probe_px, wy))

			var min_nh: float = minf(minf(h_n, h_s), minf(h_w, h_e))
			var max_nh: float = maxf(maxf(h_n, h_s), maxf(h_w, h_e))
			var drop_down: float = h - min_nh
			var rise_up: float = max_nh - h

			var near_road: bool = false
			if has_road:
				var rp: float = probe_px * 1.15
				near_road = (
					bool(is_road_fn.call(wx + rp, wy))
					or bool(is_road_fn.call(wx - rp, wy))
					or bool(is_road_fn.call(wx, wy + rp))
					or bool(is_road_fn.call(wx, wy - rp))
				)

			var near_water: bool = false
			if has_water:
				var wp: float = probe_px * 1.10
				near_water = (
					bool(is_water_fn.call(wx + wp, wy))
					or bool(is_water_fn.call(wx - wp, wy))
					or bool(is_water_fn.call(wx, wy + wp))
					or bool(is_water_fn.call(wx, wy - wp))
				)

			var pos3: Vector3 = _sample_pos3(to_3d_fn, wx, wy, h, to_3d_two_arg)
			var patch_n: float = _vnoise2(wx * 0.0042, wy * 0.0042, seed_v + 911)

			# 1) Riverbank / fen water edge -> tall reeds + damp ferns/grass
			if near_water and flora_placements.size() < max_flora:
				var reed_cnt: int = 2 if r2 < 0.65 * density else 1
				for ri in range(reed_cnt):
					var jx: float = (r0 - 0.5) * 0.9 + float(ri) * 0.38
					var jz: float = (r1 - 0.5) * 0.9 - float(ri) * 0.25
					var rp_s := _sample_offset_pos3(wx, wy, jx, jz, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
					flora_placements.append({
						"pos": rp_s["pos3"],
						"kind": "reeds",
						"scale": 0.85 + 0.42 * _hash2i(gx + ri * 7, gy, seed_v + 301),
						"yaw": _hash2i(gx, gy + ri * 13, seed_v + 307) * TAU,
						"tint": _mul_tint(Color(0.84, 0.94, 0.82), biome_tint),
					})
				if r2 > 0.35:
					var fp_s := _sample_offset_pos3(wx, wy, 0.25, -0.22, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
					flora_placements.append({
						"pos": fp_s["pos3"],
						"kind": "fern" if r0 > 0.5 else "grass",
						"scale": 0.88 + 0.30 * r1,
						"yaw": r2 * TAU,
						"tint": _mul_tint(Color(0.82, 0.92, 0.80), biome_tint),
					})
				continue

			# 2) Cliff rim -> hanging cliff_fringe + lush grass & wildflowers + overlook fence
			if drop_down >= cliff_delta and flora_placements.size() < max_flora:
				# Compute outward downhill vector in 2D -> 3D XZ
				var out_x: float = 0.0
				var out_z: float = 0.0
				if h_e < h - cliff_delta * 0.5:
					out_x += (h - h_e)
				if h_w < h - cliff_delta * 0.5:
					out_x -= (h - h_w)
				if h_s < h - cliff_delta * 0.5:
					out_z += (h - h_s)
				if h_n < h - cliff_delta * 0.5:
					out_z -= (h - h_n)
				var out_v := Vector2(out_x, out_z)
				if out_v.length_squared() < 0.0001:
					out_v = Vector2(0.0, 1.0)
				else:
					out_v = out_v.normalized()
				var rim_yaw: float = atan2(out_v.x, out_v.y)

				# Hanging mossy grass cliff-lip fringe (rich overhanging emerald-olive)
				flora_placements.append({
					"pos": pos3 + Vector3(out_v.x * 0.22, 0.02, out_v.y * 0.22),
					"kind": "cliff_fringe",
					"scale": 1.05 + 0.36 * r2,
					"yaw": rim_yaw,
					"tint": _mul_tint(Color(0.94, 1.02, 0.86), biome_tint),
				})
				# Rim grass & wildflower accent cluster
				for gi in range(2):
					var side: float = -0.36 + float(gi) * 0.72
					var perp := Vector2(-out_v.y, out_v.x)
					var g_off_x: float = perp.x * side - out_v.x * 0.16
					var g_off_z: float = perp.y * side - out_v.y * 0.16
					var gp_s := _sample_offset_pos3(wx, wy, g_off_x, g_off_z, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
					flora_placements.append({
						"pos": gp_s["pos3"],
						"kind": "grass",
						"scale": 0.88 + 0.38 * _hash2i(gx + gi * 11, gy, seed_v + 401),
						"yaw": _hash2i(gx, gy + gi * 17, seed_v + 409) * TAU,
						"tint": _mul_tint(Color(1.02, 1.04, 0.92), biome_tint),
					})
				if r2 < 0.52 * density:
					var fl_s := _sample_offset_pos3(wx, wy, -out_v.x * 0.28, -out_v.y * 0.28, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
					flora_placements.append({
						"pos": fl_s["pos3"],
						"kind": "flower",
						"scale": 0.84 + 0.32 * r0,
						"yaw": r1 * TAU,
						"tint": _mul_tint(Color(1.04, 1.02, 0.96), biome_tint),
					})

				# Occasional rustic overlook rail fence along high cliff rims (re-sampled at offset XZ)
				if spawn_dressing and r2 > 0.76 and not near_road:
					var f_off_x: float = -out_v.x * 0.42
					var f_off_z: float = -out_v.y * 0.42
					var fn_s := _sample_offset_pos3(wx, wy, f_off_x, f_off_z, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
					var fn_wx: float = float(fn_s["wx"])
					var fn_wy: float = float(fn_s["wy"])
					var fn_valid: bool = bounds_2d.has_point(Vector2(fn_wx, fn_wy))
					if fn_valid and has_excl and bool(is_excluded_fn.call(fn_wx, fn_wy)):
						fn_valid = false
					if fn_valid and has_water and bool(is_water_fn.call(fn_wx, fn_wy)):
						fn_valid = false
					if fn_valid and has_road and bool(is_road_fn.call(fn_wx, fn_wy)):
						fn_valid = false
					if fn_valid:
						var fcell := Vector2i(int(floor(fn_wx / (step * 2.4))), int(floor(fn_wy / (step * 2.4))))
						if not occupied_fences.has(fcell):
							occupied_fences[fcell] = true
							# Fence rails span local X, so rotate parallel to cliff rim (perpendicular to out_v)
							var fence_yaw: float = atan2(-out_v.y, out_v.x)
							fences.append({
								"pos": fn_s["pos3"],
								"yaw": fence_yaw,
								"scale": 0.96,
								"length": 2.0,
								"tint": Color(0.94, 0.90, 0.84),
							})
				continue

			# 3) Cliff base -> plump bushes (stepped clear of vertical wall) + woodland ferns + shadow-tinted grass
			if rise_up >= cliff_delta and flora_placements.size() < max_flora:
				if r2 < 0.62 * density:
					var up_x: float = 0.0
					var up_z: float = 0.0
					if h_e > h + cliff_delta * 0.5:
						up_x += (h_e - h)
					if h_w > h + cliff_delta * 0.5:
						up_x -= (h_w - h)
					if h_s > h + cliff_delta * 0.5:
						up_z += (h_s - h)
					if h_n > h + cliff_delta * 0.5:
						up_z -= (h_n - h)
					var up_v := Vector2(up_x, up_z)
					if up_v.length_squared() > 0.0001:
						up_v = up_v.normalized()
					else:
						up_v = Vector2.ZERO
					var b_s := _sample_offset_pos3(wx, wy, -up_v.x * 0.65, -up_v.y * 0.65, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
					var b_wx: float = float(b_s["wx"])
					var b_wy: float = float(b_s["wy"])
					var b_h: float = float(b_s["h"])
					var b_ok: bool = bounds_2d.has_point(Vector2(b_wx, b_wy))
					if b_ok and has_excl and bool(is_excluded_fn.call(b_wx, b_wy)):
						b_ok = false
					if b_ok and has_water and bool(is_water_fn.call(b_wx, b_wy)):
						b_ok = false
					if b_ok and has_road and bool(is_road_fn.call(b_wx, b_wy)):
						b_ok = false
					if b_ok:
						# Ensure bush footprint (~14px) doesn't straddle a sharp 1.4m terrace wall
						for dxy: Vector2 in [Vector2(14, 0), Vector2(-14, 0), Vector2(0, 14), Vector2(0, -14)]:
							if float(height_fn.call(b_wx + dxy.x, b_wy + dxy.y)) - b_h > 0.75:
								b_ok = false
								break
					if b_ok:
						flora_placements.append({
							"pos": b_s["pos3"],
							"kind": "bush",
							"scale": 0.85 + 0.42 * r0,
							"yaw": r1 * TAU,
							"tint": _mul_tint(Color(0.84, 0.90, 0.82), biome_tint),
						})
				var fg1_s := _sample_offset_pos3(wx, wy, (r0 - 0.5) * 0.75, (r1 - 0.5) * 0.75, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
				flora_placements.append({
					"pos": fg1_s["pos3"],
					"kind": "fern" if r0 < 0.58 else "grass",
					"scale": 0.92 + 0.34 * r2,
					"yaw": (r0 + r1) * PI,
					"tint": _mul_tint(Color(0.82, 0.88, 0.80), biome_tint),
				})
				if r1 < 0.48 * density:
					var fg2_s := _sample_offset_pos3(wx, wy, (r2 - 0.5) * 0.85, (r0 - 0.5) * 0.85, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
					flora_placements.append({
						"pos": fg2_s["pos3"],
						"kind": "grass",
						"scale": 0.82 + 0.35 * r1,
						"yaw": r2 * TAU,
						"tint": _mul_tint(Color(0.86, 0.92, 0.84), biome_tint),
					})
				continue

			# 4) Road verge -> charming roadside tufts & wildflowers (avoid bulky bushes clipping road edges)
			if near_road and flora_placements.size() < max_flora:
				if r2 < 0.78 * density:
					var verge_kind: String = "flower" if r0 < 0.38 else ("bush" if r0 > 0.93 else "grass")
					var verge_sc: float = (0.76 + 0.24 * r1) if verge_kind == "bush" else (0.82 + 0.36 * r1)
					var verge_tint: Color = Color(1.06, 1.02, 0.90) if verge_kind == "flower" else Color(0.96, 1.00, 0.88)
					flora_placements.append({
						"pos": pos3,
						"kind": verge_kind,
						"scale": verge_sc,
						"yaw": r2 * TAU,
						"tint": _mul_tint(verge_tint, biome_tint),
					})
				if spawn_dressing and r2 > 0.965 and signposts.size() < 24:
					signposts.append({
						"pos": pos3,
						"yaw": r0 * TAU,
						"scale": 0.95,
						"tint": Color(0.95, 0.91, 0.85),
					})
				continue

			# 5) Open terraces & meadows -> organic sunlit/shaded clumped flora + Octopath pine/oak groves
			if flora_placements.size() < max_flora and patch_n > 0.28:
				var grass_prob: float = clampf((patch_n - 0.22) * 1.15 * density, 0.0, 0.92)
				if r2 < grass_prob:
					var kind: String = "grass"
					var sun_patch: float = _vnoise2(wx * 0.0024 + 5.1, wy * 0.0024 - 3.7, seed_v + 449)
					var col_v := Color(0.84, 0.94, 0.82).lerp(Color(1.06, 1.04, 0.86), sun_patch)
					if patch_n > 0.68 and r0 < 0.34:
						kind = "flower"
						# Storybook Flemish meadow wildflowers: buttercup gold, clover cream, heather rose, flax blue
						var f_pick: int = int(floor(r1 * 4.0)) % 4
						match f_pick:
							0: col_v = Color(1.10, 1.04, 0.82)
							1: col_v = Color(1.06, 1.05, 0.98)
							2: col_v = Color(1.08, 0.92, 0.96)
							_: col_v = Color(0.92, 0.98, 1.08)
					elif h >= tree_min_elev + 0.6 and r0 < 0.26:
						kind = "fern"
						col_v = Color(0.80, 0.92, 0.78)
					elif patch_n > 0.64 and r0 > 0.86:
						kind = "bush"
						col_v = Color(0.82, 0.94, 0.78).lerp(Color(0.96, 1.00, 0.82), sun_patch)
					flora_placements.append({
						"pos": pos3,
						"kind": kind,
						"scale": 0.80 + 0.44 * r1,
						"yaw": r0 * TAU,
						"tint": _mul_tint(col_v, biome_tint),
					})

			# Clustered Octopath Pine & Oak woodland backdrops on upper terraces and hills
			if spawn_trees and tree_placements.size() < max_trees and drop_down < cliff_delta * 0.65:
				var grove_n: float = _vnoise2(wx * 0.0028 + 13.7, wy * 0.0028 - 9.2, seed_v + 733)
				var elev_boost: float = clampf((h - tree_min_elev) * 0.16, -0.14, 0.28)
				var tree_threshold: float = 0.64 - elev_boost
				if grove_n > tree_threshold:
					var tcell := Vector2i(int(floor(wx / tree_spacing_px)), int(floor(wy / tree_spacing_px)))
					if not occupied_trees.has(tcell):
						occupied_trees[tcell] = true
						var local_pine_bias: float = clampf(pine_ratio + (h - 1.2) * 0.12, 0.15, 0.92)
						var tkind: String = "pine" if r0 < local_pine_bias else "oak"
						var tsc: float = (0.86 + 0.40 * r1) if tkind == "pine" else (0.84 + 0.34 * r1)
						var ttint: Color = (
							Color(0.88, 0.96, 0.90) if tkind == "pine" else Color(1.00, 1.02, 0.92)
						)
						tree_placements.append({
							"pos": pos3,
							"kind": tkind,
							"scale": tsc,
							"yaw": r2 * TAU,
							"tint": _mul_tint(ttint, biome_tint),
						})
						# Occasional mossy fallen log nestled near forest edge (re-sampled at offset XZ)
						if spawn_dressing and r2 > 0.88 and logs.size() < 48:
							var lg_s := _sample_offset_pos3(wx, wy, cos(r0 * TAU) * 1.4, sin(r0 * TAU) * 1.4, px_per_m, height_fn, to_3d_fn, to_3d_two_arg)
							var lg_wx: float = float(lg_s["wx"])
							var lg_wy: float = float(lg_s["wy"])
							var lg_ok: bool = bounds_2d.has_point(Vector2(lg_wx, lg_wy))
							if lg_ok and has_excl and bool(is_excluded_fn.call(lg_wx, lg_wy)):
								lg_ok = false
							if lg_ok and has_water and bool(is_water_fn.call(lg_wx, lg_wy)):
								lg_ok = false
							if lg_ok and has_road and bool(is_road_fn.call(lg_wx, lg_wy)):
								lg_ok = false
							if lg_ok:
								logs.append({
									"pos": lg_s["pos3"],
									"yaw": r1 * TAU,
									"scale": 0.92 + 0.25 * r0,
									"length": 2.4,
									"tint": Color(0.84, 0.88, 0.78),
								})

	var flora_nodes := build_grass_and_flora_multimeshes(parent, flora_placements, "%s_Flora" % name_prefix)
	var tree_nodes := build_octopath_trees_multimesh(parent, tree_placements, "%s_Trees" % name_prefix)
	var dressing_nodes := build_rustic_dressing_multimesh(parent, fences, logs, signposts, "%s_Dressing" % name_prefix)

	return {
		"flora_nodes": flora_nodes,
		"tree_nodes": tree_nodes,
		"dressing_nodes": dressing_nodes,
		"counts": {
			"flora": flora_placements.size(),
			"trees": tree_placements.size(),
			"fences": fences.size(),
			"logs": logs.size(),
			"signposts": signposts.size(),
		},
	}
