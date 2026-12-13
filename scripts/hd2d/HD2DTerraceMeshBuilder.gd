class_name HD2DTerraceMeshBuilder
extends RefCounted

## Reusable Octopath-style HD-2D 3D Stepped Terrace & Diorama Geometry Builder.
## Shared by BorderlandConnectorLayer and rural overworld regions to emit batched
## TerraceTops, TerraceCliffs (with baked overhang AO & organic facet jitter),
## TerraceTurfLips (protruding scalloped grass overhang bevels), stone staircases,
## rustic timber retaining steps, gorge plank bridges, animated waterfall curtains,
## and merged 2D cliff-edge colliders.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const TerraceField := preload("res://scripts/world/WorldTerraceField.gd")

const TEX_CLIFF_EARTH := "res://assets/hd2d/textures/tex_cliff_earth_fluted.png"
const TEX_CLIFF_ROCK := "res://assets/hd2d/textures/tex_cliff_rock_strata.png"
const TEX_TURF := "res://assets/hd2d/textures/tex_turf_overhang.png"
const TEX_STAIRS := "res://assets/hd2d/textures/tex_stone_stairs.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"

const FALLBACK_TURF := "res://assets/hd2d/textures/tex_fen_moss.png"
const FALLBACK_CLIFF := "res://assets/hd2d/textures/tex_weir_stone.png"

static var _terrace_mat_cache: Dictionary = {}
static var _waterfall_shader: Shader = null
static var _waterfall_mat: ShaderMaterial = null


static func _load_tex_with_fallback(primary_path: String, fallback_path: String, gen_mipmaps: bool = false) -> Texture2D:
	var tex: Texture2D = HD2DLib.load_png(primary_path, gen_mipmaps)
	if tex != null:
		return tex
	if not fallback_path.is_empty():
		tex = HD2DLib.load_png(fallback_path, gen_mipmaps)
		if tex != null:
			return tex
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.84, 0.84, 0.84, 1.0))
	return ImageTexture.create_from_image(img)


static func _make_terrace_material(
	tex_path: String,
	fallback_path: String,
	rough: float = 0.92,
	use_vertex_color: bool = true,
	albedo_tint: Color = Color.WHITE,
	normal_scale: float = 1.12,
	use_mipmaps: bool = false
) -> StandardMaterial3D:
	var key := "%s|%.2f|%d|%s|%.2f|%d" % [tex_path, rough, 1 if use_vertex_color else 0, albedo_tint.to_html(false), normal_scale, 1 if use_mipmaps else 0]
	if _terrace_mat_cache.has(key):
		return _terrace_mat_cache[key]

	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC if use_mipmaps else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = _load_tex_with_fallback(tex_path, fallback_path, use_mipmaps)
	mat.albedo_color = albedo_tint
	mat.vertex_color_use_as_albedo = use_vertex_color
	mat.vertex_color_is_srgb = true
	mat.roughness = rough
	mat.metallic = 0.03

	var norm_tex: Texture2D = HD2DLib.load_png(tex_path.get_basename() + "_n.png", use_mipmaps)
	if norm_tex == null and not fallback_path.is_empty():
		norm_tex = HD2DLib.load_png(fallback_path.get_basename() + "_n.png", use_mipmaps)
	if norm_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = norm_tex
		mat.normal_scale = normal_scale

	_terrace_mat_cache[key] = mat
	return mat


static func _hash_jitter(ix: int, iy: int, seed_offset: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + seed_offset * 1442695041) ^ 0x5bf03635
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return (float(n & 0x7fffffff) / 2147483647.0) * 2.0 - 1.0


## Emits a single quad with guaranteed outward-facing Godot front winding (clockwise when viewed
## from the side of `n_out`). Never produces inverted faces regardless of edge orientation.
static func _emit_quad(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	uvs: PackedVector2Array,
	cols: PackedColorArray,
	indices: PackedInt32Array,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	n_out: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color
) -> void:
	var base: int = verts.size()
	verts.append(p0)
	verts.append(p1)
	verts.append(p2)
	verts.append(p3)
	norms.append(n_out)
	norms.append(n_out)
	norms.append(n_out)
	norms.append(n_out)
	uvs.append(uv0)
	uvs.append(uv1)
	uvs.append(uv2)
	uvs.append(uv3)
	cols.append(c0)
	cols.append(c1)
	cols.append(c2)
	cols.append(c3)

	# In Godot 4 (CW front face), outward normal of (p0, p1, p2) is (p2 - p0).cross(p1 - p0).
	var outward_test: Vector3 = (p2 - p0).cross(p1 - p0)
	if outward_test.dot(n_out) >= 0.0:
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 3)
	else:
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 1)
		indices.append(base)
		indices.append(base + 3)
		indices.append(base + 2)


static func _finalize_array_mesh(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	uvs: PackedVector2Array,
	cols: PackedColorArray,
	indices: PackedInt32Array
) -> ArrayMesh:
	var am := ArrayMesh.new()
	if indices.is_empty():
		return am
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


static func _emit_cliff_and_lip(
	cliff_v: PackedVector3Array,
	cliff_n: PackedVector3Array,
	cliff_uv: PackedVector2Array,
	cliff_c: PackedColorArray,
	cliff_i: PackedInt32Array,
	lip_v: PackedVector3Array,
	lip_n: PackedVector3Array,
	lip_uv: PackedVector2Array,
	lip_c: PackedColorArray,
	lip_i: PackedInt32Array,
	a_top: Vector3,
	b_top: Vector3,
	y_bot: float,
	n_out: Vector3,
	uv_scale: float,
	lip_outset_m: float,
	lip_skirt_m: float,
	jitter_a: float,
	jitter_b: float,
	top_tint: Color
) -> void:
	var y_top: float = (a_top.y + b_top.y) * 0.5
	var h_span: float = maxf(0.1, y_top - y_bot)
	var edge_len: float = Vector2(b_top.x - a_top.x, b_top.z - a_top.z).length()
	if edge_len < 0.01:
		return

	# Subtle organic geological facet jitter along the outward normal on mid/lower cliff vertices
	var a_mid_pos := Vector3(a_top.x, lerpf(y_top, y_bot, 0.45), a_top.z) + n_out * jitter_a
	var b_mid_pos := Vector3(b_top.x, lerpf(y_top, y_bot, 0.45), b_top.z) + n_out * jitter_b
	var a_bot_pos := Vector3(a_top.x, y_bot, a_top.z) + n_out * (jitter_a * 0.55)
	var b_bot_pos := Vector3(b_top.x, y_bot, b_top.z) + n_out * (jitter_b * 0.55)

	# Baked vertical AO: 0.52 dark overhang shadow under grass lip -> 0.95 mid-cliff -> 0.68 bottom crevice
	var col_top := Color(0.52, 0.50, 0.48, 1.0)
	var col_mid := Color(0.95, 0.93, 0.90, 1.0)
	var col_bot := Color(0.68, 0.66, 0.63, 1.0)

	var u0: float = 0.0
	var u1: float = edge_len * uv_scale * 0.85
	var v_top: float = 0.0
	var v_mid: float = h_span * 0.45 * uv_scale * 0.95
	var v_bot: float = h_span * uv_scale * 0.95

	# Upper cliff band (top overhang shadow -> sunlit mid-face)
	_emit_quad(
		cliff_v, cliff_n, cliff_uv, cliff_c, cliff_i,
		a_top, b_top, b_mid_pos, a_mid_pos, n_out,
		Vector2(u0, v_top), Vector2(u1, v_top), Vector2(u1, v_mid), Vector2(u0, v_mid),
		col_top, col_top, col_mid, col_mid
	)
	# Lower cliff band (sunlit mid-face -> dark base crevice)
	_emit_quad(
		cliff_v, cliff_n, cliff_uv, cliff_c, cliff_i,
		a_mid_pos, b_mid_pos, b_bot_pos, a_bot_pos, n_out,
		Vector2(u0, v_mid), Vector2(u1, v_mid), Vector2(u1, v_bot), Vector2(u0, v_bot),
		col_mid, col_mid, col_bot, col_bot
	)

	# Protruding scalloped turf-cap overhang bevel (+lip_outset_m outward, lip_skirt_m downward skirt)
	var lip_lift := Vector3(0.0, 0.025, 0.0)
	var a_in: Vector3 = a_top + lip_lift
	var b_in: Vector3 = b_top + lip_lift
	var a_out: Vector3 = a_top + lip_lift + n_out * lip_outset_m + Vector3(0.0, -0.04, 0.0)
	var b_out: Vector3 = b_top + lip_lift + n_out * lip_outset_m + Vector3(0.0, -0.04, 0.0)
	var a_skirt: Vector3 = a_out + Vector3(0.0, -lip_skirt_m, 0.0) - n_out * 0.05
	var b_skirt: Vector3 = b_out + Vector3(0.0, -lip_skirt_m, 0.0) - n_out * 0.05

	var lip_top_col := top_tint.lightened(0.08)
	var lip_rim_col := top_tint.darkened(0.14)
	var lip_bot_col := top_tint.darkened(0.38)
	var lu1: float = edge_len * uv_scale

	# Top bevel shelf of turf lip
	_emit_quad(
		lip_v, lip_n, lip_uv, lip_c, lip_i,
		a_in, b_in, b_out, a_out, Vector3.UP,
		Vector2(0.0, 0.0), Vector2(lu1, 0.0), Vector2(lu1, 0.25), Vector2(0.0, 0.25),
		lip_top_col, lip_top_col, lip_rim_col, lip_rim_col
	)
	# Downward overhanging turf skirt
	_emit_quad(
		lip_v, lip_n, lip_uv, lip_c, lip_i,
		a_out, b_out, b_skirt, a_skirt, n_out,
		Vector2(0.0, 0.25), Vector2(lu1, 0.25), Vector2(lu1, 0.85), Vector2(0.0, 0.85),
		lip_rim_col, lip_rim_col, lip_bot_col, lip_bot_col
	)


static func build_stepped_terrace_chunk(
	parent: Node3D,
	bounds_2d: Rect2,
	step_px: float,
	height_fn: Callable,
	to_3d_fn: Callable,
	opts: Dictionary = {}
) -> Dictionary:
	var result := {
		"tops": null,
		"cliffs": null,
		"lips": null,
		"top_quads": 0,
		"cliff_quads": 0,
		"lip_quads": 0,
	}
	if parent == null or bounds_2d.size.x <= 1.0 or bounds_2d.size.y <= 1.0:
		return result

	var step: float = maxf(12.0, step_px)
	var nx: int = maxi(1, int(round(bounds_2d.size.x / step)))
	var ny: int = maxi(1, int(round(bounds_2d.size.y / step)))
	var dx: float = bounds_2d.size.x / float(nx)
	var dy: float = bounds_2d.size.y / float(ny)

	var name_prefix: String = str(opts.get("name_prefix", "TerraceChunk"))
	var skip_rect: Rect2 = Rect2(opts.get("skip_rect", Rect2()))
	var has_skip_rect: bool = skip_rect.size.x > 1.0 and skip_rect.size.y > 1.0
	var skip_fn: Callable = opts.get("skip_fn", Callable())
	var has_skip_fn: bool = skip_fn.is_valid()
	var is_ramp_fn: Callable = opts.get("is_ramp_fn", Callable())
	if not is_ramp_fn.is_valid() and bool(opts.get("use_default_ramp_fn", true)):
		is_ramp_fn = Callable(TerraceField, "is_on_stair_or_ramp")
	var has_ramp_fn: bool = is_ramp_fn.is_valid()
	var color_fn: Callable = opts.get("color_fn", Callable())
	var has_color_fn: bool = color_fn.is_valid()

	var use_rock_cliffs: bool = bool(opts.get("use_rock_cliffs", false))
	var cliff_threshold_m: float = float(opts.get("cliff_threshold_m", 0.42))
	var uv_scale: float = float(opts.get("uv_scale", 0.45))
	var lip_outset_m: float = float(opts.get("lip_outset_m", 0.18))
	var lip_skirt_m: float = float(opts.get("lip_skirt_m", 0.24))
	var jitter_amp: float = float(opts.get("cliff_jitter_m", 0.14))
	var cast_shadow: bool = bool(opts.get("cast_shadow", true))

	# Pre-sample cell centers
	var cell_count: int = nx * ny
	var cell_h := PackedFloat32Array()
	var cell_skip := PackedByteArray()
	var cell_ramp := PackedByteArray()
	var cell_col := PackedColorArray()
	cell_h.resize(cell_count)
	cell_skip.resize(cell_count)
	cell_ramp.resize(cell_count)
	cell_col.resize(cell_count)

	for j in range(ny):
		var cy: float = bounds_2d.position.y + (float(j) + 0.5) * dy
		for i in range(nx):
			var cx: float = bounds_2d.position.x + (float(i) + 0.5) * dx
			var idx: int = j * nx + i
			var cp := Vector2(cx, cy)
			if (has_skip_rect and skip_rect.has_point(cp)) or (has_skip_fn and bool(skip_fn.call(cp))):
				cell_skip[idx] = 1
				cell_h[idx] = -9999.0
				cell_ramp[idx] = 0
				cell_col[idx] = Color.WHITE
				continue
			cell_skip[idx] = 0
			var h: float = float(height_fn.call(cp))
			cell_h[idx] = h
			cell_ramp[idx] = 1 if (has_ramp_fn and bool(is_ramp_fn.call(cp))) else 0
			var base_col: Color = Color(color_fn.call(cp, h)) if has_color_fn else TerraceField.sample_biome_color(cp, h)
			# Lift the deep moss so turf stays rich & sunlit under fog/ACES instead of reading grey
			cell_col[idx] = Color(
				clampf(base_col.r * 1.45, 0.0, 1.0),
				clampf(base_col.g * 1.55, 0.0, 1.0),
				clampf(base_col.b * 1.25, 0.0, 1.0),
				base_col.a
			)

	var top_v := PackedVector3Array()
	var top_n := PackedVector3Array()
	var top_uv := PackedVector2Array()
	var top_c := PackedColorArray()
	var top_i := PackedInt32Array()

	var cliff_v := PackedVector3Array()
	var cliff_n := PackedVector3Array()
	var cliff_uv := PackedVector2Array()
	var cliff_c := PackedColorArray()
	var cliff_i := PackedInt32Array()

	var lip_v := PackedVector3Array()
	var lip_n := PackedVector3Array()
	var lip_uv := PackedVector2Array()
	var lip_c := PackedColorArray()
	var lip_i := PackedInt32Array()

	var top_quads: int = 0
	var cliff_quads: int = 0
	var lip_quads: int = 0

	# Probe 4 corners once to detect linear/affine 2D->3D projection (100% of regions & Atlas)
	# and eliminate tens of thousands of per-vertex Callable.call() allocations during build.
	var bx0: float = bounds_2d.position.x
	var by0: float = bounds_2d.position.y
	var bx1: float = bounds_2d.end.x
	var by1: float = bounds_2d.end.y
	var c00: Vector3 = Vector3(to_3d_fn.call(Vector2(bx0, by0), 0.0))
	var c10: Vector3 = Vector3(to_3d_fn.call(Vector2(bx1, by0), 0.0))
	var c01: Vector3 = Vector3(to_3d_fn.call(Vector2(bx0, by1), 0.0))
	var c11: Vector3 = Vector3(to_3d_fn.call(Vector2(bx1, by1), 0.0))
	var c00_y1: Vector3 = Vector3(to_3d_fn.call(Vector2(bx0, by0), 1.0))
	var affine_ok: bool = (
		absf(c00_y1.y - 1.0) < 0.001
		and absf(c00_y1.x - c00.x) < 0.001
		and absf(c00_y1.z - c00.z) < 0.001
		and absf(c00.y) < 0.001
		and ((c10 + c01 - c00) - c11).length_squared() < 0.0004
	)
	var step_x_vec: Vector3 = (c10 - c00) / float(nx)
	var step_z_vec: Vector3 = (c01 - c00) / float(ny)

	# 1. Emit TerraceTops + Cliff Walls & Turf Lips along cell boundaries
	for j in range(ny):
		var y0: float = by0 + float(j) * dy
		var y1: float = y0 + dy
		var row_base0: Vector3 = c00 + step_z_vec * float(j)
		var row_base1: Vector3 = row_base0 + step_z_vec
		for i in range(nx):
			var idx: int = j * nx + i
			if cell_skip[idx] == 1:
				continue
			var x0: float = bx0 + float(i) * dx
			var x1: float = x0 + dx
			var h: float = cell_h[idx]
			var is_ramp: bool = cell_ramp[idx] == 1
			var tint: Color = cell_col[idx]

			var p00: Vector3
			var p10: Vector3
			var p11: Vector3
			var p01: Vector3
			var quad_n: Vector3 = Vector3.UP

			if affine_ok:
				var col_off0: Vector3 = step_x_vec * float(i)
				var col_off1: Vector3 = col_off0 + step_x_vec
				var b00: Vector3 = row_base0 + col_off0
				var b10: Vector3 = row_base0 + col_off1
				var b11: Vector3 = row_base1 + col_off1
				var b01: Vector3 = row_base1 + col_off0
				if is_ramp:
					var h00: float = float(height_fn.call(Vector2(x0, y0)))
					var h10: float = float(height_fn.call(Vector2(x1, y0)))
					var h11: float = float(height_fn.call(Vector2(x1, y1)))
					var h01: float = float(height_fn.call(Vector2(x0, y1)))
					p00 = Vector3(b00.x, h00, b00.z)
					p10 = Vector3(b10.x, h10, b10.z)
					p11 = Vector3(b11.x, h11, b11.z)
					p01 = Vector3(b01.x, h01, b01.z)
					var ramp_n: Vector3 = (p11 - p00).cross(p10 - p00)
					if ramp_n.y < 0.0:
						ramp_n = -ramp_n
					quad_n = ramp_n.normalized() if ramp_n.length_squared() > 0.0001 else Vector3.UP
				else:
					p00 = Vector3(b00.x, h, b00.z)
					p10 = Vector3(b10.x, h, b10.z)
					p11 = Vector3(b11.x, h, b11.z)
					p01 = Vector3(b01.x, h, b01.z)
			elif is_ramp:
				var h00: float = float(height_fn.call(Vector2(x0, y0)))
				var h10: float = float(height_fn.call(Vector2(x1, y0)))
				var h11: float = float(height_fn.call(Vector2(x1, y1)))
				var h01: float = float(height_fn.call(Vector2(x0, y1)))
				p00 = Vector3(to_3d_fn.call(Vector2(x0, y0), h00))
				p10 = Vector3(to_3d_fn.call(Vector2(x1, y0), h10))
				p11 = Vector3(to_3d_fn.call(Vector2(x1, y1), h11))
				p01 = Vector3(to_3d_fn.call(Vector2(x0, y1), h01))
				var ramp_n: Vector3 = (p11 - p00).cross(p10 - p00)
				if ramp_n.y < 0.0:
					ramp_n = -ramp_n
				quad_n = ramp_n.normalized() if ramp_n.length_squared() > 0.0001 else Vector3.UP
			else:
				p00 = Vector3(to_3d_fn.call(Vector2(x0, y0), h))
				p10 = Vector3(to_3d_fn.call(Vector2(x1, y0), h))
				p11 = Vector3(to_3d_fn.call(Vector2(x1, y1), h))
				p01 = Vector3(to_3d_fn.call(Vector2(x0, y1), h))

			var uv00 := Vector2(p00.x * uv_scale, p00.z * uv_scale)
			var uv10 := Vector2(p10.x * uv_scale, p10.z * uv_scale)
			var uv11 := Vector2(p11.x * uv_scale, p11.z * uv_scale)
			var uv01 := Vector2(p01.x * uv_scale, p01.z * uv_scale)

			_emit_quad(
				top_v, top_n, top_uv, top_c, top_i,
				p00, p10, p11, p01, quad_n,
				uv00, uv10, uv11, uv01,
				tint, tint, tint, tint
			)
			top_quads += 1

			# Check East neighbor (i + 1, j)
			if i + 1 < nx:
				var e_idx: int = idx + 1
				if cell_skip[e_idx] == 0 and not (is_ramp and cell_ramp[e_idx] == 1):
					var he: float = cell_h[e_idx]
					var diff_e: float = h - he
					if absf(diff_e) >= cliff_threshold_m:
						var ja: float = _hash_jitter(i + 1, j, 11) * jitter_amp
						var jb: float = _hash_jitter(i + 1, j + 1, 11) * jitter_amp
						if diff_e > 0.0:
							# Current cell is higher -> cliff faces +X (East)
							var e_top0 := Vector3(p10.x, h, p10.z)
							var e_top1 := Vector3(p11.x, h, p11.z)
							_emit_cliff_and_lip(
								cliff_v, cliff_n, cliff_uv, cliff_c, cliff_i,
								lip_v, lip_n, lip_uv, lip_c, lip_i,
								e_top0, e_top1, he, Vector3.RIGHT,
								uv_scale, lip_outset_m, lip_skirt_m, ja, jb, tint
							)
						else:
							# East neighbor is higher -> cliff faces -X (West)
							var w_top0 := Vector3(p11.x, he, p11.z)
							var w_top1 := Vector3(p10.x, he, p10.z)
							_emit_cliff_and_lip(
								cliff_v, cliff_n, cliff_uv, cliff_c, cliff_i,
								lip_v, lip_n, lip_uv, lip_c, lip_i,
								w_top0, w_top1, h, Vector3.LEFT,
								uv_scale, lip_outset_m, lip_skirt_m, jb, ja, cell_col[e_idx]
							)
						cliff_quads += 2
						lip_quads += 2

			# Check South neighbor (i, j + 1)
			if j + 1 < ny:
				var s_idx: int = idx + nx
				if cell_skip[s_idx] == 0 and not (is_ramp and cell_ramp[s_idx] == 1):
					var hs: float = cell_h[s_idx]
					var diff_s: float = h - hs
					if absf(diff_s) >= cliff_threshold_m:
						var ja2: float = _hash_jitter(i, j + 1, 29) * jitter_amp
						var jb2: float = _hash_jitter(i + 1, j + 1, 29) * jitter_amp
						if diff_s > 0.0:
							# Current cell is higher -> cliff faces +Z (South, facing camera!)
							var s_top0 := Vector3(p11.x, h, p11.z)
							var s_top1 := Vector3(p01.x, h, p01.z)
							_emit_cliff_and_lip(
								cliff_v, cliff_n, cliff_uv, cliff_c, cliff_i,
								lip_v, lip_n, lip_uv, lip_c, lip_i,
								s_top0, s_top1, hs, Vector3.BACK,
								uv_scale, lip_outset_m, lip_skirt_m, jb2, ja2, tint
							)
						else:
							# South neighbor is higher -> cliff faces -Z (North)
							var n_top0 := Vector3(p01.x, hs, p01.z)
							var n_top1 := Vector3(p11.x, hs, p11.z)
							_emit_cliff_and_lip(
								cliff_v, cliff_n, cliff_uv, cliff_c, cliff_i,
								lip_v, lip_n, lip_uv, lip_c, lip_i,
								n_top0, n_top1, h, Vector3.FORWARD,
								uv_scale, lip_outset_m, lip_skirt_m, ja2, jb2, cell_col[s_idx]
							)
						cliff_quads += 2
						lip_quads += 2

	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Emit 3 batched MeshInstance3D nodes
	if not top_i.is_empty():
		var tops_mi := MeshInstance3D.new()
		tops_mi.name = "%s_TerraceTops" % name_prefix
		tops_mi.mesh = _finalize_array_mesh(top_v, top_n, top_uv, top_c, top_i)
		tops_mi.material_override = _make_terrace_material(TEX_TURF, FALLBACK_TURF, 0.94, true, Color.WHITE, 1.05, true)
		tops_mi.cast_shadow = shadow_mode
		parent.add_child(tops_mi)
		result["tops"] = tops_mi

	if not cliff_i.is_empty():
		var cliff_tex: String = TEX_CLIFF_ROCK if use_rock_cliffs else TEX_CLIFF_EARTH
		var cliffs_mi := MeshInstance3D.new()
		cliffs_mi.name = "%s_TerraceCliffs" % name_prefix
		cliffs_mi.mesh = _finalize_array_mesh(cliff_v, cliff_n, cliff_uv, cliff_c, cliff_i)
		cliffs_mi.material_override = _make_terrace_material(cliff_tex, FALLBACK_CLIFF, 0.92, true, Color.WHITE, 1.25, true)
		cliffs_mi.cast_shadow = shadow_mode
		parent.add_child(cliffs_mi)
		result["cliffs"] = cliffs_mi

	if not lip_i.is_empty():
		var lips_mi := MeshInstance3D.new()
		lips_mi.name = "%s_TerraceTurfLips" % name_prefix
		lips_mi.mesh = _finalize_array_mesh(lip_v, lip_n, lip_uv, lip_c, lip_i)
		lips_mi.material_override = _make_terrace_material(TEX_TURF, FALLBACK_TURF, 0.92, true, Color.WHITE, 1.08, true)
		# Thin 18cm overhang bevels never need directional shadow passes (the cliff beneath casts the terrace shadow)
		lips_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lips_mi.visibility_range_end = 140.0
		lips_mi.visibility_range_end_margin = 18.0
		lips_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		parent.add_child(lips_mi)
		result["lips"] = lips_mi

	result["top_quads"] = top_quads
	result["cliff_quads"] = cliff_quads
	result["lip_quads"] = lip_quads
	return result


static func _make_box_node(size_vec: Vector3, tex_path: String, fallback_path: String, uv_density: float = 0.65, tint: Color = Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshBatcher.make_uv_box_mesh(size_vec, uv_density)
	mi.material_override = _make_terrace_material(tex_path, fallback_path, 0.88, false, tint, 1.10)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


static func _append_batched_box(
	batches: Dictionary,
	batch_key: String,
	mat: StandardMaterial3D,
	cast_shadow_mode: int,
	vis_range_end: float,
	pos: Vector3,
	size_vec: Vector3,
	uv_density: float
) -> void:
	var b: Dictionary
	if batches.has(batch_key):
		b = batches[batch_key]
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		b = {
			"st": st,
			"mat": mat,
			"shadow": cast_shadow_mode,
			"vis_end": vis_range_end,
			"name": batch_key,
		}
		batches[batch_key] = b
	var bm: ArrayMesh = MeshBatcher.make_uv_box_mesh(size_vec, uv_density)
	(b["st"] as SurfaceTool).append_from(bm, 0, Transform3D(Basis.IDENTITY, pos))


static func _commit_box_batches(root: Node3D, batches: Dictionary) -> void:
	for bkey: String in batches.keys():
		var b: Dictionary = batches[bkey]
		var st: SurfaceTool = b["st"]
		var mi := MeshInstance3D.new()
		mi.name = str(b["name"])
		mi.mesh = st.commit()
		mi.material_override = b["mat"]
		mi.cast_shadow = int(b["shadow"])
		var vend: float = float(b["vis_end"])
		if vend > 0.0:
			mi.visibility_range_end = vend
			mi.visibility_range_end_margin = 14.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(mi)


static func build_stone_staircase_3d(
	parent: Node3D,
	rect_2d: Rect2,
	climb_dir: Vector2,
	y_bot: float,
	y_top: float,
	to_3d_fn: Callable,
	px_per_m: float = 36.0
) -> Node3D:
	var root := Node3D.new()
	root.name = "StoneStaircase_%d_%d" % [int(rect_2d.position.x), int(rect_2d.position.y)]
	if parent != null:
		parent.add_child(root)

	var dir2: Vector2 = climb_dir.normalized() if climb_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var along_x: bool = absf(dir2.x) >= absf(dir2.y)
	var span_px: float = rect_2d.size.x if along_x else rect_2d.size.y
	var width_px: float = rect_2d.size.y if along_x else rect_2d.size.x
	var span_m: float = maxf(0.6, span_px / maxf(1.0, px_per_m))
	var width_m: float = maxf(0.8, width_px / maxf(1.0, px_per_m))
	var rise_m: float = absf(y_top - y_bot)
	var step_count: int = clampi(int(round(maxf(rise_m / 0.24, span_m / 0.55))), 4, 24)
	var step_run_m: float = span_m / float(step_count)
	var step_rise_m: float = (y_top - y_bot) / float(step_count)

	var p_start_2d: Vector2
	var p_end_2d: Vector2
	if along_x:
		if dir2.x >= 0.0:
			p_start_2d = Vector2(rect_2d.position.x, rect_2d.get_center().y)
			p_end_2d = Vector2(rect_2d.end.x, rect_2d.get_center().y)
		else:
			p_start_2d = Vector2(rect_2d.end.x, rect_2d.get_center().y)
			p_end_2d = Vector2(rect_2d.position.x, rect_2d.get_center().y)
	else:
		if dir2.y >= 0.0:
			p_start_2d = Vector2(rect_2d.get_center().x, rect_2d.position.y)
			p_end_2d = Vector2(rect_2d.get_center().x, rect_2d.end.y)
		else:
			p_start_2d = Vector2(rect_2d.get_center().x, rect_2d.end.y)
			p_end_2d = Vector2(rect_2d.get_center().x, rect_2d.position.y)

	var tread_w_m: float = maxf(0.45, width_m - 0.52)
	var cheek_w_m: float = 0.28
	var y_floor: float = minf(y_bot, y_top) - 0.25

	var mat_tread := _make_terrace_material(TEX_STAIRS, TEX_STONE, 0.88, false, Color(0.94, 0.92, 0.88), 1.10)
	var mat_cheek := _make_terrace_material(TEX_STONE, FALLBACK_CLIFF, 0.88, false, Color(0.84, 0.82, 0.78), 1.10)
	var mat_post := _make_terrace_material(TEX_TIMBER, TEX_OAK, 0.88, false, Color(0.76, 0.68, 0.58), 1.10)
	var batches: Dictionary = {}

	for s in range(step_count):
		var t_mid: float = (float(s) + 0.5) / float(step_count)
		var p2d: Vector2 = p_start_2d.lerp(p_end_2d, t_mid)
		var step_top_y: float = y_bot + step_rise_m * float(s + 1)
		var block_h: float = maxf(0.22, step_top_y - y_floor)
		var sz := Vector3(step_run_m + 0.05, block_h, tread_w_m) if along_x else Vector3(tread_w_m, block_h, step_run_m + 0.05)
		_append_batched_box(
			batches, "StairTreads", mat_tread, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
			Vector3(to_3d_fn.call(p2d, y_floor + block_h * 0.5)), sz, 0.72
		)

		# Flanking stepped stone cheek-walls
		var cheek_h: float = block_h + 0.32
		var cheek_sz := Vector3(step_run_m + 0.06, cheek_h, cheek_w_m) if along_x else Vector3(cheek_w_m, cheek_h, step_run_m + 0.06)
		var lat_off_px: float = (width_px * 0.5) - (cheek_w_m * 0.5 * px_per_m)
		for side in [-1.0, 1.0]:
			var lat_vec := Vector2(0.0, side * lat_off_px) if along_x else Vector2(side * lat_off_px, 0.0)
			_append_batched_box(
				batches, "StairCheeks", mat_cheek, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
				Vector3(to_3d_fn.call(p2d + lat_vec, y_floor + cheek_h * 0.5)), cheek_sz, 0.65
			)

	# Rustic timber side posts at bottom, middle, and top of staircase
	var post_ts: Array[float] = [0.06, 0.5, 0.94]
	var post_off_px: float = width_px * 0.5 - 6.0
	for pt in post_ts:
		var p2d: Vector2 = p_start_2d.lerp(p_end_2d, pt)
		var py: float = lerpf(y_bot, y_top, pt)
		for side in [-1.0, 1.0]:
			var lat_vec := Vector2(0.0, side * post_off_px) if along_x else Vector2(side * post_off_px, 0.0)
			_append_batched_box(
				batches, "StairPosts", mat_post, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 135.0,
				Vector3(to_3d_fn.call(p2d + lat_vec, py + 0.42)), Vector3(0.16, 1.05, 0.16), 0.80
			)

	_commit_box_batches(root, batches)
	return root


static func build_timber_steps_3d(
	parent: Node3D,
	rect_2d: Rect2,
	climb_dir: Vector2,
	y_bot: float,
	y_top: float,
	to_3d_fn: Callable,
	px_per_m: float = 36.0
) -> Node3D:
	var root := Node3D.new()
	root.name = "TimberSteps_%d_%d" % [int(rect_2d.position.x), int(rect_2d.position.y)]
	if parent != null:
		parent.add_child(root)

	var dir2: Vector2 = climb_dir.normalized() if climb_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var along_x: bool = absf(dir2.x) >= absf(dir2.y)
	var span_px: float = rect_2d.size.x if along_x else rect_2d.size.y
	var width_px: float = rect_2d.size.y if along_x else rect_2d.size.x
	var span_m: float = maxf(0.6, span_px / maxf(1.0, px_per_m))
	var width_m: float = maxf(0.8, width_px / maxf(1.0, px_per_m))
	var rise_m: float = absf(y_top - y_bot)
	var step_count: int = clampi(int(round(maxf(rise_m / 0.28, span_m / 0.72))), 3, 18)
	var step_run_m: float = span_m / float(step_count)
	var step_rise_m: float = (y_top - y_bot) / float(step_count)

	var p_start_2d: Vector2
	var p_end_2d: Vector2
	if along_x:
		if dir2.x >= 0.0:
			p_start_2d = Vector2(rect_2d.position.x, rect_2d.get_center().y)
			p_end_2d = Vector2(rect_2d.end.x, rect_2d.get_center().y)
		else:
			p_start_2d = Vector2(rect_2d.end.x, rect_2d.get_center().y)
			p_end_2d = Vector2(rect_2d.position.x, rect_2d.get_center().y)
	else:
		if dir2.y >= 0.0:
			p_start_2d = Vector2(rect_2d.get_center().x, rect_2d.position.y)
			p_end_2d = Vector2(rect_2d.get_center().x, rect_2d.end.y)
		else:
			p_start_2d = Vector2(rect_2d.get_center().x, rect_2d.end.y)
			p_end_2d = Vector2(rect_2d.get_center().x, rect_2d.position.y)

	var y_floor: float = minf(y_bot, y_top) - 0.22
	var plank_w_m: float = maxf(0.55, width_m - 0.16)

	var mat_bed := _make_terrace_material(TEX_OAK, TEX_TIMBER, 0.88, false, Color(0.82, 0.72, 0.58), 1.10)
	var mat_log := _make_terrace_material(TEX_TIMBER, TEX_OAK, 0.88, false, Color(0.70, 0.58, 0.44), 1.10)
	var mat_peg := _make_terrace_material(TEX_TIMBER, TEX_OAK, 0.88, false, Color(0.64, 0.54, 0.42), 1.10)
	var batches: Dictionary = {}

	for s in range(step_count):
		var t_front: float = float(s) / float(step_count)
		var t_mid: float = (float(s) + 0.5) / float(step_count)
		var p_mid: Vector2 = p_start_2d.lerp(p_end_2d, t_mid)
		var p_front: Vector2 = p_start_2d.lerp(p_end_2d, t_front)
		var step_top_y: float = y_bot + step_rise_m * float(s + 1)

		# Packed-earth / timber tread bed
		var bed_h: float = maxf(0.20, step_top_y - y_floor)
		var bed_sz := Vector3(step_run_m + 0.04, bed_h, plank_w_m) if along_x else Vector3(plank_w_m, bed_h, step_run_m + 0.04)
		_append_batched_box(
			batches, "TimberBeds", mat_bed, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
			Vector3(to_3d_fn.call(p_mid, y_floor + bed_h * 0.5)), bed_sz, 0.65
		)

		# Front dark-timber retaining log nose
		var log_sz := Vector3(0.20, 0.24, plank_w_m + 0.14) if along_x else Vector3(plank_w_m + 0.14, 0.24, 0.20)
		_append_batched_box(
			batches, "TimberLogs", mat_log, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
			Vector3(to_3d_fn.call(p_front, step_top_y - 0.08)), log_sz, 0.75
		)

		# Side retaining wooden pegs every 2 steps
		if s % 2 == 0 or s == step_count - 1:
			var peg_off_px: float = width_px * 0.5 - 4.0
			for side in [-1.0, 1.0]:
				var lat_vec := Vector2(0.0, side * peg_off_px) if along_x else Vector2(side * peg_off_px, 0.0)
				_append_batched_box(
					batches, "TimberPegs", mat_peg, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 120.0,
					Vector3(to_3d_fn.call(p_front + lat_vec, step_top_y + 0.08)), Vector3(0.14, 0.58, 0.14), 0.85
				)

	_commit_box_batches(root, batches)
	return root


static func build_gorge_plank_bridge_3d(
	parent: Node3D,
	rect_2d: Rect2,
	deck_y: float,
	to_3d_fn: Callable,
	px_per_m: float = 36.0,
	along_x: bool = true
) -> Node3D:
	var root := Node3D.new()
	root.name = "GorgePlankBridge_%d_%d" % [int(rect_2d.position.x), int(rect_2d.position.y)]
	if parent != null:
		parent.add_child(root)

	var center_2d: Vector2 = rect_2d.get_center()
	var len_m: float = maxf(1.2, (rect_2d.size.x if along_x else rect_2d.size.y) / maxf(1.0, px_per_m))
	var wid_m: float = maxf(1.0, (rect_2d.size.y if along_x else rect_2d.size.x) / maxf(1.0, px_per_m))

	var mat_deck := _make_terrace_material(TEX_OAK, TEX_TIMBER, 0.88, false, Color(0.92, 0.86, 0.76), 1.10)
	var mat_timber := _make_terrace_material(TEX_TIMBER, TEX_OAK, 0.88, false, Color(0.68, 0.58, 0.46), 1.10)
	var batches: Dictionary = {}

	# Main oak plank deck
	var deck_sz := Vector3(len_m, 0.22, wid_m) if along_x else Vector3(wid_m, 0.22, len_m)
	_append_batched_box(
		batches, "BridgeDeck", mat_deck, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
		Vector3(to_3d_fn.call(center_2d, deck_y - 0.06)), deck_sz, 0.72
	)

	# Longitudinal under-deck stringer beams
	var beam_off_px: float = ((rect_2d.size.y if along_x else rect_2d.size.x) * 0.36)
	var beam_sz := Vector3(len_m + 0.12, 0.24, 0.22) if along_x else Vector3(0.22, 0.24, len_m + 0.12)
	for side in [-1.0, 1.0]:
		var lat := Vector2(0.0, side * beam_off_px) if along_x else Vector2(side * beam_off_px, 0.0)
		_append_batched_box(
			batches, "BridgeTimber", mat_timber, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
			Vector3(to_3d_fn.call(center_2d + lat, deck_y - 0.26)), beam_sz, 0.65
		)

	# Horizontal side rail beams (upper + mid rail)
	var rail_off_px: float = ((rect_2d.size.y if along_x else rect_2d.size.x) * 0.5) - 5.0
	var rail_sz := Vector3(len_m, 0.11, 0.11) if along_x else Vector3(0.11, 0.11, len_m)
	for side in [-1.0, 1.0]:
		var lat := Vector2(0.0, side * rail_off_px) if along_x else Vector2(side * rail_off_px, 0.0)
		for rail_h in [0.46, 0.88]:
			_append_batched_box(
				batches, "BridgeTimber", mat_timber, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
				Vector3(to_3d_fn.call(center_2d + lat, deck_y + rail_h)), rail_sz, 0.75
			)

	# Corner & mid wooden posts + deep gorge support piers reaching down 3.4m into the canyon
	var post_count: int = clampi(int(round(len_m / 2.2)) + 1, 2, 7)
	var pier_depth_m: float = 3.4
	for pi in range(post_count):
		var t: float = float(pi) / float(maxi(1, post_count - 1))
		var p2d: Vector2
		if along_x:
			p2d = Vector2(lerpf(rect_2d.position.x + 8.0, rect_2d.end.x - 8.0, t), center_2d.y)
		else:
			p2d = Vector2(center_2d.x, lerpf(rect_2d.position.y + 8.0, rect_2d.end.y - 8.0, t))
		for side in [-1.0, 1.0]:
			var lat := Vector2(0.0, side * rail_off_px) if along_x else Vector2(side * rail_off_px, 0.0)
			# Railing post above deck
			_append_batched_box(
				batches, "BridgeTimber", mat_timber, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
				Vector3(to_3d_fn.call(p2d + lat, deck_y + 0.50)), Vector3(0.17, 1.12, 0.17), 0.80
			)
			# Deep vertical timber support pier down into gorge
			_append_batched_box(
				batches, "BridgeTimber", mat_timber, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0,
				Vector3(to_3d_fn.call(p2d + lat, deck_y - 0.18 - pier_depth_m * 0.5)), Vector3(0.24, pier_depth_m, 0.24), 0.70
			)

	_commit_box_batches(root, batches)
	return root


static func _get_waterfall_shader() -> Shader:
	if _waterfall_shader != null:
		return _waterfall_shader
	_waterfall_shader = Shader.new()
	_waterfall_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec4 water_col : source_color = vec4(0.32, 0.58, 0.72, 0.86);
uniform vec4 foam_col : source_color = vec4(0.92, 0.96, 1.0, 0.96);
uniform float flow_speed : hint_range(0.2, 4.0) = 1.65;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	float t = mod(TIME, 3600.0) * flow_speed;
	vec2 px_uv = floor(vec2(UV.x * 24.0, (UV.y * 16.0 - t * 4.5))) / vec2(24.0, 16.0);
	float streak = hash21(vec2(floor(UV.x * 22.0), floor(UV.y * 12.0 - t * 3.8)));
	float streak2 = sin(UV.x * 28.0 + sin(UV.y * 9.0 - t * 3.2)) * 0.5 + 0.5;
	float top_foam = smoothstep(0.22, 0.0, UV.y);
	float bot_splash = smoothstep(0.76, 1.0, UV.y);
	float foam_mask = clamp(top_foam * 0.85 + bot_splash * 0.95 + step(0.68, streak * 0.65 + streak2 * 0.45) * 0.55, 0.0, 1.0);
	vec3 col = mix(water_col.rgb, foam_col.rgb, foam_mask);
	ALBEDO = col;
	EMISSION = foam_col.rgb * (foam_mask * 0.22);
	ROUGHNESS = mix(0.18, 0.55, foam_mask);
	METALLIC = 0.05;
	ALPHA = clamp(mix(water_col.a, foam_col.a, foam_mask), 0.35, 0.98);
}
"""
	return _waterfall_shader


static func build_waterfall_curtain_3d(
	parent: Node3D,
	p_a: Vector2,
	p_b: Vector2,
	y_top: float,
	y_bot: float,
	to_3d_fn: Callable
) -> MeshInstance3D:
	var a_top: Vector3 = Vector3(to_3d_fn.call(p_a, y_top))
	var b_top: Vector3 = Vector3(to_3d_fn.call(p_b, y_top))
	var a_bot: Vector3 = Vector3(to_3d_fn.call(p_a, y_bot))
	var b_bot: Vector3 = Vector3(to_3d_fn.call(p_b, y_bot))

	var edge: Vector3 = b_top - a_top
	var n_out: Vector3 = Vector3(-edge.z, 0.0, edge.x).normalized()
	if n_out.length_squared() < 0.01:
		n_out = Vector3.BACK

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()

	# Main vertical animated waterfall curtain
	_emit_quad(
		verts, norms, uvs, cols, indices,
		a_top, b_top, b_bot, a_bot, n_out,
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0),
		Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE
	)

	# Foamy splash mist strip lying at y_bot just forward of the curtain
	var s_a0: Vector3 = a_bot + Vector3(0.0, 0.06, 0.0) - n_out * 0.15
	var s_b0: Vector3 = b_bot + Vector3(0.0, 0.06, 0.0) - n_out * 0.15
	var s_b1: Vector3 = b_bot + Vector3(0.0, 0.06, 0.0) + n_out * 0.95
	var s_a1: Vector3 = a_bot + Vector3(0.0, 0.06, 0.0) + n_out * 0.95
	_emit_quad(
		verts, norms, uvs, cols, indices,
		s_a0, s_b0, s_b1, s_a1, Vector3.UP,
		Vector2(0.0, 0.82), Vector2(1.0, 0.82), Vector2(1.0, 1.0), Vector2(0.0, 1.0),
		Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE
	)

	var mi := MeshInstance3D.new()
	mi.name = "WaterfallCurtain_%d_%d" % [int(p_a.x), int(p_a.y)]
	mi.mesh = _finalize_array_mesh(verts, norms, uvs, cols, indices)
	if _waterfall_mat == null:
		_waterfall_mat = ShaderMaterial.new()
		_waterfall_mat.shader = _get_waterfall_shader()
	mi.material_override = _waterfall_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 175.0
	mi.visibility_range_end_margin = 20.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	if parent != null:
		parent.add_child(mi)
	return mi


static func _add_collider_rect(body: StaticBody2D, rect: Rect2) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = rect.size
	cs.shape = sh
	cs.position = rect.get_center()
	body.add_child(cs)


static func build_cliff_edge_colliders_2d(
	body: StaticBody2D,
	bounds_2d: Rect2,
	step_px: float,
	tier_fn: Callable,
	walkable_mask_fn: Callable
) -> int:
	if body == null or bounds_2d.size.x <= 1.0 or bounds_2d.size.y <= 1.0 or not tier_fn.is_valid():
		return 0

	var step: float = maxf(16.0, step_px)
	var nx: int = maxi(1, int(round(bounds_2d.size.x / step)))
	var ny: int = maxi(1, int(round(bounds_2d.size.y / step)))
	var dx: float = bounds_2d.size.x / float(nx)
	var dy: float = bounds_2d.size.y / float(ny)
	var has_mask: bool = walkable_mask_fn.is_valid()
	var bar_thick: float = minf(16.0, minf(dx, dy) * 0.35)

	var tiers := PackedInt32Array()
	var masked := PackedByteArray()
	tiers.resize(nx * ny)
	masked.resize(nx * ny)

	for j in range(ny):
		var cy: float = bounds_2d.position.y + (float(j) + 0.5) * dy
		for i in range(nx):
			var cx: float = bounds_2d.position.x + (float(i) + 0.5) * dx
			var idx: int = j * nx + i
			var cp := Vector2(cx, cy)
			tiers[idx] = int(tier_fn.call(cp))
			masked[idx] = 1 if (has_mask and bool(walkable_mask_fn.call(cp))) else 0

	var created_count: int = 0

	# Merge horizontal cliff edges (between row j and row j+1)
	for j in range(ny - 1):
		var edge_y: float = bounds_2d.position.y + float(j + 1) * dy
		var run_start: int = -1
		for i in range(nx):
			var idx_a: int = j * nx + i
			var idx_b: int = (j + 1) * nx + i
			var blocked: bool = (masked[idx_a] == 0 and masked[idx_b] == 0 and absi(tiers[idx_a] - tiers[idx_b]) >= 1)
			if blocked:
				if run_start < 0:
					run_start = i
			elif run_start >= 0:
				var rx: float = bounds_2d.position.x + float(run_start) * dx
				var rw: float = float(i - run_start) * dx
				_add_collider_rect(body, Rect2(rx, edge_y - bar_thick * 0.5, rw, bar_thick))
				created_count += 1
				run_start = -1
		if run_start >= 0:
			var rx2: float = bounds_2d.position.x + float(run_start) * dx
			var rw2: float = float(nx - run_start) * dx
			_add_collider_rect(body, Rect2(rx2, edge_y - bar_thick * 0.5, rw2, bar_thick))
			created_count += 1

	# Merge vertical cliff edges (between col i and col i+1)
	for i in range(nx - 1):
		var edge_x: float = bounds_2d.position.x + float(i + 1) * dx
		var run_start_y: int = -1
		for j in range(ny):
			var idx_a: int = j * nx + i
			var idx_b: int = j * nx + (i + 1)
			var blocked: bool = (masked[idx_a] == 0 and masked[idx_b] == 0 and absi(tiers[idx_a] - tiers[idx_b]) >= 1)
			if blocked:
				if run_start_y < 0:
					run_start_y = j
			elif run_start_y >= 0:
				var ry: float = bounds_2d.position.y + float(run_start_y) * dy
				var rh: float = float(j - run_start_y) * dy
				_add_collider_rect(body, Rect2(edge_x - bar_thick * 0.5, ry, bar_thick, rh))
				created_count += 1
				run_start_y = -1
		if run_start_y >= 0:
			var ry2: float = bounds_2d.position.y + float(run_start_y) * dy
			var rh2: float = float(ny - run_start_y) * dy
			_add_collider_rect(body, Rect2(edge_x - bar_thick * 0.5, ry2, bar_thick, rh2))
			created_count += 1

	return created_count
