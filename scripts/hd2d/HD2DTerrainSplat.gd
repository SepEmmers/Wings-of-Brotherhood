extends RefCounted

## World-space RGBA terrain splatmap rasterizer & ShaderMaterial factory for HD-2D regions.
## Paints rounded dirt roads, circular/organic clearings, meandering riverbanks,
## and FastNoiseLite meadow mottling onto an offscreen RGBA8 ImageTexture, then binds
## up to 5 tiled nearest-neighbor pixel textures + normals via `hd2d_terrain_splat.gdshader`.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

static var _splat_shader: Shader = null
static var _patch_shader: Shader = null
static var _flat_normal_tex: Texture2D = null
static var _patch_mesh_cache: Dictionary = {}
static var _avg_color_cache: Dictionary = {}


static func _get_splat_shader() -> Shader:
	if _splat_shader == null:
		_splat_shader = load("res://assets/shaders/hd2d_terrain_splat.gdshader")
	return _splat_shader


static func _get_patch_shader() -> Shader:
	if _patch_shader == null:
		_patch_shader = load("res://assets/shaders/hd2d_feathered_patch.gdshader")
	return _patch_shader


static func _get_flat_normal_tex() -> Texture2D:
	if _flat_normal_tex != null:
		return _flat_normal_tex
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 1.0, 1.0))
	_flat_normal_tex = ImageTexture.create_from_image(img)
	return _flat_normal_tex


class SplatCanvas extends RefCounted:
	var world_rect: Rect2
	var width: int
	var height: int
	var bytes: PackedByteArray
	var _sx: float
	var _sy: float

	func _init(p_world_rect: Rect2, p_width: int = 256, p_height: int = 192) -> void:
		world_rect = p_world_rect
		width = maxi(16, p_width)
		height = maxi(16, p_height)
		bytes = PackedByteArray()
		bytes.resize(width * height * 4)
		bytes.fill(0)
		_sx = float(width) / maxf(1.0, world_rect.size.x)
		_sy = float(height) / maxf(1.0, world_rect.size.y)

	func _world_to_px(p: Vector2) -> Vector2:
		return Vector2((p.x - world_rect.position.x) * _sx, (p.y - world_rect.position.y) * _sy)

	func _px_to_world(ix: int, iy: int) -> Vector2:
		return Vector2(
			world_rect.position.x + (float(ix) + 0.5) / _sx,
			world_rect.position.y + (float(iy) + 0.5) / _sy
		)

	static func _smooth01(e0: float, e1: float, x: float) -> float:
		if is_equal_approx(e0, e1):
			return 1.0 if x >= e1 else 0.0
		var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
		return t * t * (3.0 - 2.0 * t)

	func _write_max(ix: int, iy: int, ch: int, val_f: float) -> void:
		if val_f <= 0.002:
			return
		var idx := (iy * width + ix) * 4 + ch
		var v := clampi(int(roundf(val_f * 255.0)), 0, 255)
		if v > bytes[idx]:
			bytes[idx] = v

	func _write_erase(ix: int, iy: int, ch: int, keep_f: float) -> void:
		var idx := (iy * width + ix) * 4 + ch
		var cur := bytes[idx]
		if cur == 0:
			return
		bytes[idx] = clampi(int(roundf(float(cur) * keep_f)), 0, 255)

	func paint_rect(rect: Rect2, ch: int, strength: float = 1.0, feather_px: float = 24.0, corner_r: float = 14.0) -> void:
		if ch < 0 or ch > 3 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		var g_rect := rect.grow(feather_px + 2.0)
		var p_min := _world_to_px(g_rect.position)
		var p_max := _world_to_px(g_rect.end)
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)

		var cr := minf(corner_r, minf(rect.size.x, rect.size.y) * 0.45)
		var ctr := rect.get_center()
		var half_ext := rect.size * 0.5 - Vector2(cr, cr)
		var f_span := maxf(1.0, feather_px)

		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy_box := absf(wy - ctr.y) - half_ext.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var dx_box := absf(wx - ctr.x) - half_ext.x
				var out_d := Vector2(maxf(dx_box, 0.0), maxf(dy_box, 0.0)).length() + minf(maxf(dx_box, dy_box), 0.0) - cr
				if out_d >= f_span * 0.5:
					continue
				var w := 1.0 - _smooth01(-f_span * 0.5, f_span * 0.5, out_d)
				_write_max(ix, iy, ch, w * strength)

	func erase_rect(rect: Rect2, ch: int, feather_px: float = 14.0, corner_r: float = 10.0) -> void:
		if ch < 0 or ch > 3 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		var g_rect := rect.grow(feather_px + 2.0)
		var p_min := _world_to_px(g_rect.position)
		var p_max := _world_to_px(g_rect.end)
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)

		var cr := minf(corner_r, minf(rect.size.x, rect.size.y) * 0.45)
		var ctr := rect.get_center()
		var half_ext := rect.size * 0.5 - Vector2(cr, cr)
		var f_span := maxf(1.0, feather_px)

		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy_box := absf(wy - ctr.y) - half_ext.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var dx_box := absf(wx - ctr.x) - half_ext.x
				var out_d := Vector2(maxf(dx_box, 0.0), maxf(dy_box, 0.0)).length() + minf(maxf(dx_box, dy_box), 0.0) - cr
				if out_d >= f_span * 0.5:
					continue
				var keep := _smooth01(-f_span * 0.5, f_span * 0.5, out_d)
				_write_erase(ix, iy, ch, keep)

	func paint_circle(center: Vector2, radius: float, ch: int, strength: float = 1.0, feather_px: float = 28.0) -> void:
		if ch < 0 or ch > 3 or radius <= 0.0:
			return
		var f_span := maxf(1.0, feather_px)
		var outer := radius + f_span * 0.5
		var p_min := _world_to_px(center - Vector2(outer, outer))
		var p_max := _world_to_px(center + Vector2(outer, outer))
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)

		var inner := radius - f_span * 0.5
		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy := wy - center.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var d := sqrt((wx - center.x) * (wx - center.x) + dy * dy)
				if d >= outer:
					continue
				var w := 1.0 - _smooth01(inner, outer, d)
				_write_max(ix, iy, ch, w * strength)

	func paint_ring(center: Vector2, inner_r: float, outer_r: float, ch: int, strength: float = 1.0, feather_px: float = 20.0) -> void:
		if ch < 0 or ch > 3 or outer_r <= inner_r:
			return
		var pad := feather_px * 0.5
		var lim := outer_r + pad
		var p_min := _world_to_px(center - Vector2(lim, lim))
		var p_max := _world_to_px(center + Vector2(lim, lim))
		var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
		var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
		var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
		var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)
		for iy in range(y0, y1 + 1):
			var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
			var dy := wy - center.y
			for ix in range(x0, x1 + 1):
				var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
				var d := sqrt((wx - center.x) * (wx - center.x) + dy * dy)
				if d <= inner_r - pad or d >= lim:
					continue
				var w := _smooth01(inner_r - pad, inner_r + pad, d) * (1.0 - _smooth01(outer_r - pad, lim, d))
				_write_max(ix, iy, ch, w * strength)

	func paint_polyline(pts: PackedVector2Array, half_w: float, ch: int, strength: float = 1.0, feather_px: float = 24.0) -> void:
		if ch < 0 or ch > 3 or pts.size() < 2:
			return
		var f_span := maxf(1.0, feather_px)
		var outer := half_w + f_span * 0.5
		var inner := half_w - f_span * 0.5
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var p_min := _world_to_px(Vector2(minf(a.x, b.x) - outer, minf(a.y, b.y) - outer))
			var p_max := _world_to_px(Vector2(maxf(a.x, b.x) + outer, maxf(a.y, b.y) + outer))
			var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
			var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
			var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
			var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)
			for iy in range(y0, y1 + 1):
				var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
				for ix in range(x0, x1 + 1):
					var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
					var p := Vector2(wx, wy)
					var cp := Geometry2D.get_closest_point_to_segment(p, a, b)
					var d := p.distance_to(cp)
					if d >= outer:
						continue
					var w := 1.0 - _smooth01(inner, outer, d)
					_write_max(ix, iy, ch, w * strength)

	func erase_polyline(pts: PackedVector2Array, half_w: float, ch: int, feather_px: float = 14.0) -> void:
		if ch < 0 or ch > 3 or pts.size() < 2:
			return
		var f_span := maxf(1.0, feather_px)
		var outer := half_w + f_span * 0.5
		var inner := half_w - f_span * 0.5
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var p_min := _world_to_px(Vector2(minf(a.x, b.x) - outer, minf(a.y, b.y) - outer))
			var p_max := _world_to_px(Vector2(maxf(a.x, b.x) + outer, maxf(a.y, b.y) + outer))
			var x0 := clampi(int(floorf(p_min.x)), 0, width - 1)
			var x1 := clampi(int(ceilf(p_max.x)), 0, width - 1)
			var y0 := clampi(int(floorf(p_min.y)), 0, height - 1)
			var y1 := clampi(int(ceilf(p_max.y)), 0, height - 1)
			for iy in range(y0, y1 + 1):
				var wy := world_rect.position.y + (float(iy) + 0.5) / _sy
				for ix in range(x0, x1 + 1):
					var wx := world_rect.position.x + (float(ix) + 0.5) / _sx
					var p := Vector2(wx, wy)
					var cp := Geometry2D.get_closest_point_to_segment(p, a, b)
					var d := p.distance_to(cp)
					if d >= outer:
						continue
					var keep := _smooth01(inner, outer, d)
					_write_erase(ix, iy, ch, keep)

	func paint_mottle(ch: int, strength: float = 0.65, frequency: float = 0.008, threshold: float = 0.50, seed_val: int = 101) -> void:
		if ch < 0 or ch > 3:
			return
		var noise := FastNoiseLite.new()
		noise.seed = seed_val
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise.frequency = frequency * (world_rect.size.x / float(width))
		noise.fractal_octaves = 2
		var nimg := noise.get_image(width, height, false, false)
		if nimg == null:
			return
		var ndata := nimg.get_data()
		var thr_hi := clampf(threshold + 0.18, threshold + 0.02, 0.99)
		var total_px := width * height
		for p_i in range(total_px):
			var n_val := float(ndata[p_i]) / 255.0
			if n_val <= threshold:
				continue
			var w := _smooth01(threshold, thr_hi, n_val) * strength
			var b_idx := p_i * 4 + ch
			var v := clampi(int(roundf(w * 255.0)), 0, 255)
			if v > bytes[b_idx]:
				bytes[b_idx] = v

	func build_texture(soften: bool = false) -> ImageTexture:
		var total_px := width * height
		for p_i in range(total_px):
			var o := p_i * 4
			var r := bytes[o]
			var g := bytes[o + 1]
			var b := bytes[o + 2]
			var a := bytes[o + 3]
			var sum := r + g + b + a
			if sum > 255:
				var inv := 255.0 / float(sum)
				bytes[o] = int(floorf(float(r) * inv))
				bytes[o + 1] = int(floorf(float(g) * inv))
				bytes[o + 2] = int(floorf(float(b) * inv))
				bytes[o + 3] = int(floorf(float(a) * inv))
		var img := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, bytes)
		if soften:
			var sw := maxi(16, int(roundf(float(width) * 0.58)))
			var sh := maxi(16, int(roundf(float(height) * 0.58)))
			img.resize(sw, sh, Image.INTERPOLATE_BILINEAR)
			img.resize(width, height, Image.INTERPOLATE_CUBIC)
		return ImageTexture.create_from_image(img)


static func _get_avg_color(tex_path: String) -> Color:
	if tex_path.is_empty():
		return Color(0.32, 0.34, 0.30, 1.0)
	if _avg_color_cache.has(tex_path):
		return _avg_color_cache[tex_path]
	var abs_path := ProjectSettings.globalize_path(tex_path)
	if not FileAccess.file_exists(abs_path):
		var fb := Color(0.32, 0.34, 0.30, 1.0)
		_avg_color_cache[tex_path] = fb
		return fb
	var img := Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		var fb2 := Color(0.32, 0.34, 0.30, 1.0)
		_avg_color_cache[tex_path] = fb2
		return fb2
	var w := img.get_width()
	var h := img.get_height()
	var sum_r := 0.0
	var sum_g := 0.0
	var sum_b := 0.0
	var cnt := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var c := img.get_pixel(x, y)
			sum_r += c.r
			sum_g += c.g
			sum_b += c.b
			cnt += 1
	var avg := Color(sum_r / float(cnt), sum_g / float(cnt), sum_b / float(cnt), 1.0) if cnt > 0 else Color(0.32, 0.34, 0.30, 1.0)
	_avg_color_cache[tex_path] = avg
	return avg


static func _load_norm_or_flat(tex_path: String) -> Texture2D:
	if not tex_path.is_empty():
		var ntex := HD2DLib.load_png(tex_path.get_basename() + "_n.png", false)
		if ntex != null:
			return ntex
	return _get_flat_normal_tex()


static func create_material(
	splat_tex: ImageTexture,
	world_rect: Rect2,
	origin_2d: Vector2,
	px_per_m: float,
	cfg: Dictionary
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_splat_shader()
	mat.set_shader_parameter("splat_map", splat_tex)

	var bounds := Vector4(
		(world_rect.position.x - origin_2d.x) / px_per_m,
		(world_rect.position.y - origin_2d.y) / px_per_m,
		px_per_m / maxf(1.0, world_rect.size.x),
		px_per_m / maxf(1.0, world_rect.size.y)
	)
	mat.set_shader_parameter("world_bounds", bounds)
	mat.set_shader_parameter("chunk_xform", Vector4(0.0, 0.0, 0.0, 1.0))

	var p_base: String = str(cfg.get("tex_base", "res://assets/hd2d/textures/tex_fen_moss.png"))
	var p_r: String = str(cfg.get("tex_r", p_base))
	var p_g: String = str(cfg.get("tex_g", p_base))
	var p_b: String = str(cfg.get("tex_b", p_base))
	var p_a: String = str(cfg.get("tex_a", p_base))

	mat.set_shader_parameter("tex_base", HD2DLib.load_png(p_base, false))
	mat.set_shader_parameter("tex_r", HD2DLib.load_png(p_r, false))
	mat.set_shader_parameter("tex_g", HD2DLib.load_png(p_g, false))
	mat.set_shader_parameter("tex_b", HD2DLib.load_png(p_b, false))
	mat.set_shader_parameter("tex_a", HD2DLib.load_png(p_a, false))

	mat.set_shader_parameter("norm_base", _load_norm_or_flat(p_base))
	mat.set_shader_parameter("norm_r", _load_norm_or_flat(p_r))
	mat.set_shader_parameter("norm_g", _load_norm_or_flat(p_g))
	mat.set_shader_parameter("norm_b", _load_norm_or_flat(p_b))

	mat.set_shader_parameter("tint_base", Color(cfg.get("tint_base", Color.WHITE)))
	mat.set_shader_parameter("tint_r", Color(cfg.get("tint_r", Color.WHITE)))
	mat.set_shader_parameter("tint_g", Color(cfg.get("tint_g", Color.WHITE)))
	mat.set_shader_parameter("tint_b", Color(cfg.get("tint_b", Color.WHITE)))
	mat.set_shader_parameter("tint_a", Color(cfg.get("tint_a", Color.WHITE)))

	mat.set_shader_parameter("avg_base", _get_avg_color(p_base))
	mat.set_shader_parameter("avg_r", _get_avg_color(p_r))
	mat.set_shader_parameter("avg_g", _get_avg_color(p_g))
	mat.set_shader_parameter("avg_b", _get_avg_color(p_b))
	mat.set_shader_parameter("avg_a", _get_avg_color(p_a))

	mat.set_shader_parameter("uv_scales_0", Vector4(
		float(cfg.get("uv_base", 0.45)),
		float(cfg.get("uv_r", 0.55)),
		float(cfg.get("uv_g", 0.48)),
		float(cfg.get("uv_b", 0.48))
	))
	mat.set_shader_parameter("uv_scale_a", float(cfg.get("uv_a", 0.58)))
	mat.set_shader_parameter("side_layer", int(cfg.get("side_layer", 3)))
	mat.set_shader_parameter("pixel_grid", float(cfg.get("pixel_grid", 16.0)))
	mat.set_shader_parameter("wobble_world_m", float(cfg.get("wobble_world_m", 1.25)))
	mat.set_shader_parameter("edge_noise_amp", float(cfg.get("edge_noise_amp", 0.36)))
	mat.set_shader_parameter("blend_sharpness", float(cfg.get("blend_sharpness", 0.50)))
	mat.set_shader_parameter("fusion_softness", float(cfg.get("fusion_softness", 0.60)))
	mat.set_shader_parameter("seam_tint_amp", float(cfg.get("seam_tint_amp", 0.14)))
	mat.set_shader_parameter("dist_anti_moire", float(cfg.get("dist_anti_moire", 0.68)))
	mat.set_shader_parameter("macro_var_amp", float(cfg.get("macro_var_amp", 0.11)))
	mat.set_shader_parameter("normal_scale", float(cfg.get("normal_scale", 1.05)))
	mat.set_shader_parameter("base_roughness", float(cfg.get("base_roughness", 0.90)))
	mat.set_shader_parameter("wet_roughness", float(cfg.get("wet_roughness", 0.72)))
	mat.set_shader_parameter("wet_layer", int(cfg.get("wet_layer", 3)))
	return mat


static func make_feathered_patch_mesh(
	center_3d: Vector3,
	size_m: Vector2,
	tex_path: String,
	uv_dens: float = 0.58,
	tint: Color = Color.WHITE,
	feather_uv: float = 0.34
) -> MeshInstance3D:
	var key := "%.2f|%.2f" % [size_m.x, size_m.y]
	var pm: PlaneMesh = _patch_mesh_cache.get(key)
	if pm == null:
		pm = PlaneMesh.new()
		pm.size = size_m
		_patch_mesh_cache[key] = pm

	var mat := ShaderMaterial.new()
	mat.shader = _get_patch_shader()
	mat.set_shader_parameter("albedo_tex", HD2DLib.load_png(tex_path, false))
	mat.set_shader_parameter("normal_tex", _load_norm_or_flat(tex_path))
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("uv_density", uv_dens)
	mat.set_shader_parameter("feather_uv", feather_uv)

	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = center_3d
	return mi


static func apply_chunk_transform(root: Node, chunk_pos: Vector3, chunk_scale: float = 1.0) -> void:
	if root == null:
		return
	var splat_sh := _get_splat_shader()
	if splat_sh == null:
		return
	var inv_scale: float = 1.0 / maxf(0.0001, chunk_scale)
	var xform_v := Vector4(chunk_pos.x, chunk_pos.y, chunk_pos.z, inv_scale)
	var visited_mats: Dictionary = {}
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var n: Node = queue.pop_back()
		if n == null or n.is_queued_for_deletion():
			continue
		for ch in n.get_children():
			queue.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			var sm := mi.material_override as ShaderMaterial
			if sm.shader == splat_sh and not visited_mats.has(sm.get_instance_id()):
				sm.set_shader_parameter("chunk_xform", xform_v)
				visited_mats[sm.get_instance_id()] = true
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is ShaderMaterial:
					var sm2 := mat as ShaderMaterial
					if sm2.shader == splat_sh and not visited_mats.has(sm2.get_instance_id()):
						sm2.set_shader_parameter("chunk_xform", xform_v)
						visited_mats[sm2.get_instance_id()] = true
