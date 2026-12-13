extends RefCounted

## Static HD-2D mesh optimization toolkit:
## 1. 2D disjoint rectangle clipping so overlapping ground/wall slabs never Z-fight.
## 2. Cached meter-scaled UV Box/Cylinder meshes (replacing expensive triplanar 6-tap lookups).
## 3. Canonical texture deduplication & coarse material pooling across StageBuilder / PropFactory.
## 4. Zero-cost baked vertex AO (foundation/plinth seams, undersides/soffits, under-eave tuck).
## 5. MultiMesh instancing for weather shutters + full textured local pivot baking for awnings & rigid ships/wagons/barges.
## 6. Spatial chunk batching of static MeshInstance3D nodes into merged ArrayMeshes.

static var _box_mesh_cache: Dictionary = {}
static var _cyl_mesh_cache: Dictionary = {}
static var _vcol_matte_mat: StandardMaterial3D = null
static var _vcol_metal_mat: StandardMaterial3D = null
static var _vcol_tex_mat_cache: Dictionary = {}
static var _emissive_mat_cache: Dictionary = {}
static var _tex_rid_to_canon: Dictionary = {}
static var _tex_sig_to_canon: Dictionary = {}
static var _shutter_base_mesh: ArrayMesh = null
static var last_bake_stats: Dictionary = {}

const MAX_MESH_CACHE_ENTRIES := 512
const MAX_MAT_CACHE_ENTRIES := 256
const MICRO_VIS_RANGE_M := 58.0
const MICRO_VIS_MARGIN_M := 10.0
const SHUTTER_VIS_RANGE_M := 76.0
const AWNING_VIS_RANGE_M := 66.0
const HALO_VIS_RANGE_M := 58.0
const SHUTTER_BASE_SIZE := Vector3(0.16, 0.60, 0.045)

const RIGID_HANDLE_KEYS := {
	"ship": true,
	"scheldt_cog": true,
	"tax_wagon_node": true,
	"barge_nodes": true,
	"ferry_skiffs": true,
	"gravensteen_drawbridge_pivot": true,
	"crane_jib_pivot": true,
	"belfry_bell_pivot": true,
	"vault_breach_wall": true,
}


static func _qdim(v: float) -> float:
	return snappedf(v, 0.05) if absf(v) >= 0.25 else snappedf(v, 0.01)


static func _qcol_key(c: Color) -> String:
	return "%d_%d_%d" % [
		int(roundf(clampf(c.r, 0.0, 1.0) * 24.0)),
		int(roundf(clampf(c.g, 0.0, 1.0) * 24.0)),
		int(roundf(clampf(c.b, 0.0, 1.0) * 24.0)),
	]


static func _qcol_coarse(c: Color) -> String:
	return "%d_%d_%d" % [
		int(roundf(clampf(c.r, 0.0, 1.0) * 5.0)),
		int(roundf(clampf(c.g, 0.0, 1.0) * 5.0)),
		int(roundf(clampf(c.b, 0.0, 1.0) * 5.0)),
	]


static func _bucket_roughness(r: float) -> float:
	if r >= 0.72:
		return 0.88
	if r >= 0.45:
		return 0.58
	return 0.30


static func _bucket_metallic(m: float) -> float:
	if m < 0.22:
		return 0.04
	if m < 0.55:
		return 0.40
	return 0.72


static func _bucket_emit_energy(e: float) -> float:
	if e < 0.85:
		return 0.55
	if e < 1.85:
		return 1.45
	return 2.35


static func _cap_cache(cache: Dictionary, limit: int = MAX_MESH_CACHE_ENTRIES) -> void:
	if cache.size() >= limit:
		cache.clear()


## Deduplicates identical ImageTextures loaded independently by HD2DStageBuilder and
## HD2DPropFactory using a fast cached 9-pixel content fingerprint (zero circular preloads).
static func canonicalize_texture(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var rid_id: int = tex.get_rid().get_id()
	if _tex_rid_to_canon.has(rid_id):
		var cached = _tex_rid_to_canon[rid_id]
		if cached is Texture2D:
			return cached as Texture2D
	if not tex.resource_path.is_empty():
		var pkey := "path|" + tex.resource_path
		if _tex_sig_to_canon.has(pkey):
			var ptex: Texture2D = _tex_sig_to_canon[pkey]
			_tex_rid_to_canon[rid_id] = ptex
			return ptex
		_tex_sig_to_canon[pkey] = tex
		_tex_rid_to_canon[rid_id] = tex
		return tex
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		_tex_rid_to_canon[rid_id] = tex
		return tex
	var w: int = img.get_width()
	var h: int = img.get_height()
	var mx: int = w >> 1
	var my: int = h >> 1
	var qx: int = w >> 2
	var qy: int = h >> 2
	var sig := "%dx%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [
		w, h, int(img.get_format()),
		img.get_pixel(0, 0).to_rgba32(),
		img.get_pixel(w - 1, 0).to_rgba32(),
		img.get_pixel(0, h - 1).to_rgba32(),
		img.get_pixel(w - 1, h - 1).to_rgba32(),
		img.get_pixel(mx, my).to_rgba32(),
		img.get_pixel(qx, qy).to_rgba32(),
		img.get_pixel(w - 1 - qx, qy).to_rgba32(),
		img.get_pixel(qx, h - 1 - qy).to_rgba32(),
		img.get_pixel(w - 1 - qx, h - 1 - qy).to_rgba32(),
	]
	if _tex_sig_to_canon.has(sig):
		var canon: Texture2D = _tex_sig_to_canon[sig]
		_tex_rid_to_canon[rid_id] = canon
		return canon
	_cap_cache(_tex_sig_to_canon, MAX_MAT_CACHE_ENTRIES)
	_cap_cache(_tex_rid_to_canon, MAX_MESH_CACHE_ENTRIES)
	_tex_sig_to_canon[sig] = tex
	_tex_rid_to_canon[rid_id] = tex
	return tex


static func _get_vcol_material(is_metal: bool) -> StandardMaterial3D:
	if is_metal:
		if _vcol_metal_mat == null:
			_vcol_metal_mat = StandardMaterial3D.new()
			_vcol_metal_mat.roughness = 0.48
			_vcol_metal_mat.metallic = 0.65
			_vcol_metal_mat.vertex_color_use_as_albedo = true
			_vcol_metal_mat.vertex_color_is_srgb = true
		return _vcol_metal_mat
	if _vcol_matte_mat == null:
		_vcol_matte_mat = StandardMaterial3D.new()
		_vcol_matte_mat.roughness = 0.88
		_vcol_matte_mat.metallic = 0.04
		_vcol_matte_mat.vertex_color_use_as_albedo = true
		_vcol_matte_mat.vertex_color_is_srgb = true
	return _vcol_matte_mat


## Returns a canonical batching key for a StandardMaterial3D so identical or tint-only
## variant materials across StageBuilder / PropFactory / BuildingComposer share one draw call.
static func get_material_batch_key(smat: StandardMaterial3D) -> String:
	if smat == null:
		return ""
	var atex := canonicalize_texture(smat.albedo_texture)
	var ntex := canonicalize_texture(smat.normal_texture) if (smat.normal_enabled and smat.normal_texture != null) else null
	var atex_id: int = atex.get_rid().get_id() if atex != null else 0
	var ntex_id: int = ntex.get_rid().get_id() if ntex != null else 0
	var qr: float = _bucket_roughness(smat.roughness)
	var qm: float = _bucket_metallic(smat.metallic)
	var base := "%d|%d|%.2f|%.2f|%d|%d|%d" % [
		atex_id,
		ntex_id,
		qr,
		qm,
		int(smat.cull_mode),
		int(smat.texture_filter),
		int(smat.shading_mode),
	]
	if smat.emission_enabled and smat.emission_energy_multiplier > 0.01:
		base += "|e:%s:%.2f" % [_qcol_coarse(smat.emission), _bucket_emit_energy(smat.emission_energy_multiplier)]
	if smat.uv1_triplanar:
		base += "|tri:%.2f,%.2f,%.2f" % [snappedf(smat.uv1_scale.x, 0.10), snappedf(smat.uv1_scale.y, 0.10), snappedf(smat.uv1_scale.z, 0.10)]
	elif not smat.uv1_scale.is_equal_approx(Vector3.ONE):
		base += "|uvs:%.2f,%.2f" % [snappedf(smat.uv1_scale.x, 0.10), snappedf(smat.uv1_scale.y, 0.10)]
	return base


## Returns a shared vertex-color-tinted pooled StandardMaterial3D for opaque textured
## materials so tinted variants of the same texture merge into one surface.
static func get_pooled_vcol_material(smat: StandardMaterial3D) -> StandardMaterial3D:
	if smat == null:
		return null
	var key := "vtex|" + get_material_batch_key(smat)
	if _vcol_tex_mat_cache.has(key):
		return _vcol_tex_mat_cache[key]
	var atex := canonicalize_texture(smat.albedo_texture)
	var ntex := canonicalize_texture(smat.normal_texture) if (smat.normal_enabled and smat.normal_texture != null) else null
	var pooled := StandardMaterial3D.new()
	pooled.albedo_texture = atex
	pooled.albedo_color = Color.WHITE
	pooled.vertex_color_use_as_albedo = true
	pooled.vertex_color_is_srgb = true
	pooled.texture_filter = smat.texture_filter
	pooled.cull_mode = smat.cull_mode
	pooled.shading_mode = smat.shading_mode
	pooled.roughness = _bucket_roughness(smat.roughness)
	pooled.metallic = _bucket_metallic(smat.metallic)
	pooled.uv1_triplanar = smat.uv1_triplanar
	pooled.uv1_world_triplanar = smat.uv1_world_triplanar
	pooled.uv1_scale = smat.uv1_scale
	if ntex != null:
		pooled.normal_enabled = true
		pooled.normal_texture = ntex
		pooled.normal_scale = 1.10
	_cap_cache(_vcol_tex_mat_cache, MAX_MAT_CACHE_ENTRIES)
	_vcol_tex_mat_cache[key] = pooled
	return pooled


static func _get_pooled_emissive_material(smat: StandardMaterial3D) -> StandardMaterial3D:
	# Preserve runtime-animated dusk window materials & emission-textured materials verbatim
	# so HD2DWeatherArchitecture can smoothly animate emission_energy_multiplier on all baked windows.
	if smat.emission_texture != null or smat.has_meta("dynamic_emissive") or smat.has_meta("dusk_window_bucket"):
		return smat
	var atex := canonicalize_texture(smat.albedo_texture)
	var atex_id: int = atex.get_rid().get_id() if atex != null else 0
	var qe: float = _bucket_emit_energy(smat.emission_energy_multiplier)
	var key := "emit|%d|%s|%s|%.2f|%d" % [
		atex_id,
		_qcol_coarse(smat.albedo_color),
		_qcol_coarse(smat.emission),
		qe,
		int(smat.cull_mode),
	]
	if _emissive_mat_cache.has(key):
		return _emissive_mat_cache[key]
	var ntex := canonicalize_texture(smat.normal_texture) if (smat.normal_enabled and smat.normal_texture != null) else null
	var pooled := StandardMaterial3D.new()
	pooled.albedo_texture = atex
	pooled.albedo_color = smat.albedo_color
	pooled.vertex_color_use_as_albedo = smat.vertex_color_use_as_albedo
	pooled.vertex_color_is_srgb = smat.vertex_color_is_srgb
	pooled.texture_filter = smat.texture_filter
	pooled.cull_mode = smat.cull_mode
	pooled.shading_mode = smat.shading_mode
	pooled.roughness = _bucket_roughness(smat.roughness)
	pooled.metallic = _bucket_metallic(smat.metallic)
	pooled.uv1_triplanar = smat.uv1_triplanar
	pooled.uv1_scale = smat.uv1_scale
	if ntex != null:
		pooled.normal_enabled = true
		pooled.normal_texture = ntex
		pooled.normal_scale = 1.10
	pooled.emission_enabled = true
	pooled.emission = smat.emission
	pooled.emission_energy_multiplier = qe
	_cap_cache(_emissive_mat_cache, MAX_MAT_CACHE_ENTRIES)
	_emissive_mat_cache[key] = pooled
	return pooled


static func _get_cached_surface_arrays(mesh: Mesh, surf_idx: int, cache: Dictionary) -> Array:
	var key := "%d|%d" % [mesh.get_rid().get_id(), surf_idx]
	if cache.has(key):
		return cache[key]
	var arrays: Array = mesh.surface_get_arrays(surf_idx)
	cache[key] = arrays
	return arrays


## Computes subtle zero-cost Octopath HD-2D baked vertex ambient occlusion for static diorama meshes:
##   - Foundation / plinth ground-seam crease darkening in the bottom ~0.36m of vertical faces
##   - Under-eave / soffit underside darkening on downward-facing normals
##   - Top-of-wall under-eave shadow tuck on tall architectural walls
## Skips flat ground/road slabs so terrain stays bright and clean; returns Color.WHITE when unshaded.
static func _compute_vertex_ao_color(v_world: Vector3, n_world: Vector3, waabb: AABB) -> Color:
	var sy: float = waabb.size.y
	if sy < 0.32 or waabb.end.y <= 0.12:
		return Color.WHITE
	var ao: float = 1.0

	# 1. Foundation / plinth seam crevice darkening (bottom ~0.36m of vertical/angled walls & props)
	if absf(n_world.y) < 0.72 and waabb.position.y >= -0.35 and waabb.position.y <= 0.48:
		var h_base: float = v_world.y - waabb.position.y
		if h_base < 0.36:
			var bt: float = clampf(h_base / 0.36, 0.0, 1.0)
			var ease_b: float = bt * (2.0 - bt)
			ao *= lerpf(0.77, 1.0, ease_b)

	# 2. Underside / roof-soffit / jetty-overhang darkening on downward-facing faces
	if n_world.y < -0.20:
		var uk: float = clampf((-n_world.y - 0.20) / 0.80, 0.0, 1.0)
		ao *= lerpf(1.0, 0.74, uk)

	# 3. Subtle top-of-wall eave-shadow tuck on tall walls (>= 1.45m)
	if sy >= 1.45 and absf(n_world.y) < 0.65:
		var h_top: float = waabb.end.y - v_world.y
		if h_top < 0.30:
			var et: float = clampf(h_top / 0.30, 0.0, 1.0)
			ao *= lerpf(0.86, 1.0, et)

	if ao >= 0.998:
		return Color.WHITE
	ao = clampf(ao, 0.68, 1.0)
	var dark: float = 1.0 - ao
	# Warm-umber medieval crevice tint (avoids flat muddy grey while preserving sunlit colors)
	return Color(1.0 - dark, 1.0 - dark * 1.04, 1.0 - dark * 1.11, 1.0)


static func _append_mesh_with_color(
	st: SurfaceTool,
	mesh: Mesh,
	surf_idx: int,
	xf: Transform3D,
	col: Color,
	include_uv: bool,
	include_tangents: bool,
	arrays_cache: Dictionary,
	bake_ao: bool = false,
	waabb: AABB = AABB()
) -> void:
	var arrays: Array = _get_cached_surface_arrays(mesh, surf_idx, arrays_cache)
	if arrays.is_empty():
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms_v = arrays[Mesh.ARRAY_NORMAL]
	var norms: PackedVector3Array = norms_v if norms_v is PackedVector3Array else PackedVector3Array()
	var uvs_v = arrays[Mesh.ARRAY_TEX_UV]
	var uvs: PackedVector2Array = uvs_v if (include_uv and uvs_v is PackedVector2Array) else PackedVector2Array()
	var tangs_v = arrays[Mesh.ARRAY_TANGENT]
	var tangs: PackedFloat32Array = tangs_v if (include_tangents and tangs_v is PackedFloat32Array) else PackedFloat32Array()
	var cols_v = arrays[Mesh.ARRAY_COLOR]
	var src_cols: PackedColorArray = cols_v if cols_v is PackedColorArray else PackedColorArray()
	var indices_v = arrays[Mesh.ARRAY_INDEX]
	var indices: PackedInt32Array = indices_v if indices_v is PackedInt32Array else PackedInt32Array()

	var n_mat: Basis = xf.basis.inverse().transposed()
	var t_mat: Basis = xf.basis
	var has_norms: bool = not norms.is_empty()
	var has_uvs: bool = include_uv and not uvs.is_empty()
	var has_tangs: bool = include_tangents and tangs.size() >= verts.size() * 4
	var has_src_cols: bool = not src_cols.is_empty()
	var sy: float = waabb.size.y
	var do_ao: bool = bake_ao and sy >= 0.32 and waabb.end.y > 0.12
	var y_min: float = waabb.position.y
	var y_max: float = waabb.end.y
	var do_base_ao: bool = do_ao and y_min >= -0.35 and y_min <= 0.48
	var do_eave_ao: bool = do_ao and sy >= 1.45

	if indices.is_empty():
		for i in range(verts.size()):
			var v_w: Vector3 = xf * verts[i]
			var n_w: Vector3 = (n_mat * norms[i]).normalized() if (has_norms and i < norms.size()) else Vector3.UP
			var c_out: Color = src_cols[i] * col if (has_src_cols and i < src_cols.size()) else col
			if do_ao:
				var ao: float = 1.0
				var abs_ny: float = absf(n_w.y)
				if do_base_ao and abs_ny < 0.72:
					var h_b: float = v_w.y - y_min
					if h_b < 0.36:
						var bt: float = clampf(h_b * 2.77778, 0.0, 1.0)
						ao *= 0.77 + 0.23 * (bt * (2.0 - bt))
				if n_w.y < -0.20:
					ao *= 1.0 - 0.26 * clampf((-n_w.y - 0.20) * 1.25, 0.0, 1.0)
				if do_eave_ao and abs_ny < 0.65:
					var h_t: float = y_max - v_w.y
					if h_t < 0.30:
						ao *= 0.86 + 0.14 * clampf(h_t * 3.33333, 0.0, 1.0)
				if ao < 0.998:
					var dark: float = 1.0 - maxf(ao, 0.68)
					c_out = Color(c_out.r * (1.0 - dark), c_out.g * (1.0 - dark * 1.04), c_out.b * (1.0 - dark * 1.11), c_out.a)
			st.set_color(c_out)
			if include_uv:
				st.set_uv(uvs[i] if (has_uvs and i < uvs.size()) else Vector2.ZERO)
			st.set_normal(n_w)
			if has_tangs:
				var ti: int = i * 4
				var tdir: Vector3 = (t_mat * Vector3(tangs[ti], tangs[ti + 1], tangs[ti + 2])).normalized()
				st.set_tangent(Plane(tdir.x, tdir.y, tdir.z, tangs[ti + 3]))
			st.add_vertex(v_w)
	else:
		for idx in indices:
			var v_w: Vector3 = xf * verts[idx]
			var n_w: Vector3 = (n_mat * norms[idx]).normalized() if (has_norms and idx < norms.size()) else Vector3.UP
			var c_out: Color = src_cols[idx] * col if (has_src_cols and idx < src_cols.size()) else col
			if do_ao:
				var ao: float = 1.0
				var abs_ny: float = absf(n_w.y)
				if do_base_ao and abs_ny < 0.72:
					var h_b: float = v_w.y - y_min
					if h_b < 0.36:
						var bt: float = clampf(h_b * 2.77778, 0.0, 1.0)
						ao *= 0.77 + 0.23 * (bt * (2.0 - bt))
				if n_w.y < -0.20:
					ao *= 1.0 - 0.26 * clampf((-n_w.y - 0.20) * 1.25, 0.0, 1.0)
				if do_eave_ao and abs_ny < 0.65:
					var h_t: float = y_max - v_w.y
					if h_t < 0.30:
						ao *= 0.86 + 0.14 * clampf(h_t * 3.33333, 0.0, 1.0)
				if ao < 0.998:
					var dark: float = 1.0 - maxf(ao, 0.68)
					c_out = Color(c_out.r * (1.0 - dark), c_out.g * (1.0 - dark * 1.04), c_out.b * (1.0 - dark * 1.11), c_out.a)
			st.set_color(c_out)
			if include_uv:
				st.set_uv(uvs[idx] if (has_uvs and idx < uvs.size()) else Vector2.ZERO)
			st.set_normal(n_w)
			if has_tangs:
				var ti: int = idx * 4
				var tdir: Vector3 = (t_mat * Vector3(tangs[ti], tangs[ti + 1], tangs[ti + 2])).normalized()
				st.set_tangent(Plane(tdir.x, tdir.y, tdir.z, tangs[ti + 3]))
			st.add_vertex(v_w)


static func subtract_rect_2d(subject: Rect2, clipper: Rect2) -> Array[Rect2]:
	if not subject.intersects(clipper):
		return [subject]
	var inter: Rect2 = subject.intersection(clipper)
	if inter.size.x <= 0.1 or inter.size.y <= 0.1:
		return [subject]

	var out: Array[Rect2] = []
	var top_h: float = inter.position.y - subject.position.y
	if top_h >= 0.5 and subject.size.x >= 0.5:
		out.append(Rect2(subject.position.x, subject.position.y, subject.size.x, top_h))

	var bot_h: float = subject.end.y - inter.end.y
	if bot_h >= 0.5 and subject.size.x >= 0.5:
		out.append(Rect2(subject.position.x, inter.end.y, subject.size.x, bot_h))

	var mid_h: float = inter.size.y
	if mid_h >= 0.5:
		var left_w: float = inter.position.x - subject.position.x
		if left_w >= 0.5:
			out.append(Rect2(subject.position.x, inter.position.y, left_w, mid_h))
		var right_w: float = subject.end.x - inter.end.x
		if right_w >= 0.5:
			out.append(Rect2(inter.end.x, inter.position.y, right_w, mid_h))
	return out


static func make_disjoint_rects(rects: Array, clip_against: Array = []) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r_var in rects:
		var r: Rect2 = Rect2(r_var)
		if r.size.x < 0.5 or r.size.y < 0.5:
			continue
		var pieces: Array[Rect2] = [r]
		for clip_var in clip_against:
			var clipper: Rect2 = Rect2(clip_var)
			var next_pieces: Array[Rect2] = []
			for p: Rect2 in pieces:
				next_pieces.append_array(subtract_rect_2d(p, clipper))
			pieces = next_pieces
			if pieces.is_empty():
				break
		for accepted: Rect2 in out:
			if pieces.is_empty():
				break
			var next_pieces: Array[Rect2] = []
			for p: Rect2 in pieces:
				next_pieces.append_array(subtract_rect_2d(p, accepted))
			pieces = next_pieces
		for p: Rect2 in pieces:
			if p.size.x >= 0.5 and p.size.y >= 0.5:
				out.append(p)
	return out


static func make_uv_box_mesh(size_vec: Vector3, uv_density: float = 0.55) -> ArrayMesh:
	var qx := _qdim(size_vec.x)
	var qy := _qdim(size_vec.y)
	var qz := _qdim(size_vec.z)
	var qd := snappedf(uv_density, 0.05)
	var key := "%.2f|%.2f|%.2f|%.2f" % [qx, qy, qz, qd]
	if _box_mesh_cache.has(key):
		return _box_mesh_cache[key]

	var bm := BoxMesh.new()
	bm.size = Vector3(qx, qy, qz)
	var arrays: Array = bm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(verts.size()):
		var n: Vector3 = norms[i]
		var uv: Vector2 = uvs[i]
		if absf(n.x) > 0.5:
			uvs[i] = Vector2(uv.x * qz, uv.y * qy) * qd
		elif absf(n.y) > 0.5:
			uvs[i] = Vector2(uv.x * qx, uv.y * qz) * qd
		else:
			uvs[i] = Vector2(uv.x * qx, uv.y * qy) * qd
	arrays[Mesh.ARRAY_TEX_UV] = uvs

	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cap_cache(_box_mesh_cache)
	_box_mesh_cache[key] = am
	return am


static func make_uv_cylinder_mesh(
	radius_top: float,
	radius_bot: float,
	height: float,
	uv_density: float = 0.60,
	radial_segments: int = 12
) -> ArrayMesh:
	var qrt := _qdim(radius_top)
	var qrb := _qdim(radius_bot)
	var qh := _qdim(height)
	var qd := snappedf(uv_density, 0.05)
	var key := "%.2f|%.2f|%.2f|%.2f|%d" % [qrt, qrb, qh, qd, radial_segments]
	if _cyl_mesh_cache.has(key):
		return _cyl_mesh_cache[key]

	var cm := CylinderMesh.new()
	cm.top_radius = qrt
	cm.bottom_radius = qrb
	cm.height = qh
	cm.radial_segments = radial_segments
	cm.rings = 1
	var arrays: Array = cm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var r_max: float = maxf(qrt, qrb)
	var circum_u: float = maxf(0.4, r_max * TAU * qd)
	var side_v: float = qh * qd
	var cap_scale: float = r_max * 2.0 * qd
	for i in range(verts.size()):
		var n: Vector3 = norms[i]
		var uv: Vector2 = uvs[i]
		if absf(n.y) > 0.5:
			uvs[i] = uv * cap_scale
		else:
			uvs[i] = Vector2(uv.x * circum_u, uv.y * side_v)
	arrays[Mesh.ARRAY_TEX_UV] = uvs

	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cap_cache(_cyl_mesh_cache)
	_cyl_mesh_cache[key] = am
	return am


## Merges an array of static MeshInstance3D nodes that all share one ShaderMaterial
## (e.g. world-space HD2DTerrainSplat ground slabs or water planes) into 1 MeshInstance3D.
static func merge_shared_shader_meshes(parent: Node3D, meshes: Array[MeshInstance3D], shared_mat: Material, node_name: String, cast_sh: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> MeshInstance3D:
	if meshes.is_empty():
		return null
	if meshes.size() == 1:
		var single: MeshInstance3D = meshes[0]
		single.name = node_name
		single.cast_shadow = cast_sh
		return single
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi: MeshInstance3D in meshes:
		if mi == null or mi.mesh == null:
			continue
		st.append_from(mi.mesh, 0, mi.transform)
		mi.queue_free()
	var merged_am := st.commit()
	var out_mi := MeshInstance3D.new()
	out_mi.name = node_name
	out_mi.mesh = merged_am
	out_mi.material_override = shared_mat
	out_mi.cast_shadow = cast_sh
	parent.add_child(out_mi)
	return out_mi


static func _collect_excluded_from_handles(val, dyn_nodes: Dictionary, dyn_roots: Dictionary, dyn_mats: Dictionary, rigid_pivots: Array[Node3D], cur_key: String = "") -> void:
	if val is Node:
		var n := val as Node
		dyn_roots[n] = true
		_mark_subtree_excluded(n, dyn_nodes)
		if n is Node3D and not (n is MeshInstance3D):
			if RIGID_HANDLE_KEYS.has(cur_key) or bool(n.get_meta("batch_rigid_pivot", false)):
				if not rigid_pivots.has(n as Node3D):
					rigid_pivots.append(n as Node3D)
	elif val is Material:
		dyn_mats[val] = true
	elif val is Dictionary:
		for k in (val as Dictionary).keys():
			_collect_excluded_from_handles((val as Dictionary)[k], dyn_nodes, dyn_roots, dyn_mats, rigid_pivots, str(k))
	elif val is Array:
		for item in (val as Array):
			_collect_excluded_from_handles(item, dyn_nodes, dyn_roots, dyn_mats, rigid_pivots, cur_key)


static func _mark_subtree_excluded(n: Node, dyn_nodes: Dictionary) -> void:
	if n == null:
		return
	dyn_nodes[n] = true
	for ch in n.get_children():
		_mark_subtree_excluded(ch, dyn_nodes)


static func _transform_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
	var p := local_aabb.position
	var s := local_aabb.size
	var c0 := xf * p
	var out_min := c0
	var out_max := c0
	for ix in range(2):
		for iy in range(2):
			for iz in range(2):
				if ix == 0 and iy == 0 and iz == 0:
					continue
				var c := xf * Vector3(p.x + (s.x if ix == 1 else 0.0), p.y + (s.y if iy == 1 else 0.0), p.z + (s.z if iz == 1 else 0.0))
				out_min = Vector3(minf(out_min.x, c.x), minf(out_min.y, c.y), minf(out_min.z, c.z))
				out_max = Vector3(maxf(out_max.x, c.x), maxf(out_max.y, c.y), maxf(out_max.z, c.z))
	return AABB(out_min, out_max - out_min)


static func _apply_subtree_vis_range(root_n: Node, end_m: float, margin_m: float, strip_small_shadows: bool = false) -> int:
	var count: int = 0
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			var gi := cur as GeometryInstance3D
			if gi.visibility_range_end <= 0.0 or gi.visibility_range_end > end_m:
				gi.visibility_range_end = end_m
				gi.visibility_range_end_margin = margin_m
				gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				count += 1
			if strip_small_shadows and gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in cur.get_children():
			stack.append(ch)
	return count


static func _resolve_batch_mode_and_mat(smat: StandardMaterial3D) -> Dictionary:
	# mode: 0 = direct append_from, 1 = untextured vcol, 2 = textured vcol
	if smat.albedo_texture == null and not smat.normal_enabled and not smat.emission_enabled:
		return {"mode": 1, "mat": _get_vcol_material(smat.metallic >= 0.30), "vcol": smat.albedo_color}
	if smat.albedo_texture != null and not smat.emission_enabled:
		return {"mode": 2, "mat": get_pooled_vcol_material(smat), "vcol": smat.albedo_color}
	if smat.emission_enabled and smat.emission_energy_multiplier > 0.01:
		return {"mode": 0, "mat": _get_pooled_emissive_material(smat), "vcol": Color.WHITE}
	return {"mode": 0, "mat": smat, "vcol": Color.WHITE}


static func _commit_surface_group(
	chunk_mesh: ArrayMesh,
	mgroup: Dictionary,
	arrays_cache: Dictionary,
	freed_meshes: Dictionary,
	bake_ao: bool
) -> int:
	var items: Array = mgroup["items"]
	if items.is_empty():
		return 0
	var smat: StandardMaterial3D = mgroup["mat"]
	var mode: int = int(mgroup.get("mode", 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(smat)
	var all_boxes := true
	var include_uv: bool = (mode == 2)
	var all_have_tangents: bool = include_uv and smat.normal_enabled
	if all_have_tangents:
		for item_chk: Dictionary in items:
			var chk_mi: MeshInstance3D = item_chk["mi"]
			var chk_arr: Array = _get_cached_surface_arrays(chk_mi.mesh, int(item_chk["surf_idx"]), arrays_cache)
			var tv = chk_arr[Mesh.ARRAY_TANGENT] if chk_arr.size() > Mesh.ARRAY_TANGENT else null
			var vv = chk_arr[Mesh.ARRAY_VERTEX] if chk_arr.size() > Mesh.ARRAY_VERTEX else null
			if not (tv is PackedFloat32Array) or not (vv is PackedVector3Array) or (tv as PackedFloat32Array).size() < (vv as PackedVector3Array).size() * 4:
				all_have_tangents = false
				break

	var newly_freed: int = 0
	for item: Dictionary in items:
		var mi: MeshInstance3D = item["mi"]
		var sidx: int = int(item["surf_idx"])
		var xf: Transform3D = item["xform"]
		var waabb: AABB = item["waabb"]
		if all_boxes and not (mi.mesh is BoxMesh):
			if not (mi.mesh is ArrayMesh and mi.mesh.surface_get_array_len(sidx) == 24):
				all_boxes = false
		if mode == 1:
			_append_mesh_with_color(st, mi.mesh, sidx, xf, item["vcol"], false, false, arrays_cache, bake_ao, waabb)
		elif mode == 2:
			_append_mesh_with_color(st, mi.mesh, sidx, xf, item["vcol"], true, all_have_tangents, arrays_cache, bake_ao, waabb)
		else:
			st.append_from(mi.mesh, sidx, xf)
		if not freed_meshes.has(mi):
			freed_meshes[mi] = true
			newly_freed += 1
			mi.queue_free()

	if not all_boxes:
		st.index()
	if include_uv and smat.normal_enabled and not all_have_tangents:
		st.generate_tangents()
	st.commit(chunk_mesh)
	return newly_freed


## Merges static opaque MeshInstance3D children (untextured, textured+normal, or emissive)
## inside an animated pivot (weather awnings, bobbing ships, barges, wagons, drawbridges, cranes)
## into 1-2 local MeshInstance3Ds while skipping any separately-registered child handle roots.
static func _bake_local_pivot_subtree(
	pivot: Node3D,
	dyn_roots: Dictionary,
	dyn_mats: Dictionary,
	arrays_cache: Dictionary,
	vis_end_m: float,
	vis_margin_m: float,
	force_no_shadow: bool,
	bake_ao: bool = false
) -> int:
	if pivot == null or not is_instance_valid(pivot) or pivot.is_queued_for_deletion():
		return 0
	var groups_by_sh: Dictionary = {0: {}, 1: {}}
	var counts_by_sh: Dictionary = {0: 0, 1: 0}
	var stack: Array = [{"node": pivot, "xf": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var pair: Dictionary = stack.pop_back()
		var cur: Node = pair["node"]
		var cur_xf: Transform3D = pair["xf"]
		for ch in cur.get_children():
			if ch == null or ch.is_queued_for_deletion():
				continue
			if dyn_roots.has(ch) or ch.has_meta("cutaway_dir"):
				continue
			if ch.is_in_group("hd2d_weather_shutter") or ch.is_in_group("hd2d_weather_awning") or ch.is_in_group("hd2d_hearth_ember"):
				continue
			var next_xf: Transform3D = cur_xf
			if ch is Node3D:
				if not (ch as Node3D).visible:
					continue
				next_xf = cur_xf * (ch as Node3D).transform
			if ch is MeshInstance3D:
				var mi := ch as MeshInstance3D
				if mi.get_child_count() == 0 and mi.mesh != null and mi.mesh.get_surface_count() > 0 and next_xf.basis.determinant() > 0.0:
					var surf_count: int = mi.mesh.get_surface_count()
					var laabb := _transform_aabb(next_xf, mi.mesh.get_aabb())
					var all_ok := true
					var surf_mats: Array[StandardMaterial3D] = []
					for s in range(surf_count):
						var mat: Material = mi.material_override
						if mat == null:
							mat = mi.get_surface_override_material(s)
						if mat == null:
							mat = mi.mesh.surface_get_material(s)
						if mat is StandardMaterial3D and not dyn_mats.has(mat):
							var smat := mat as StandardMaterial3D
							if smat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and smat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED:
								surf_mats.append(smat)
								continue
						all_ok = false
						break
					if all_ok and surf_mats.size() == surf_count:
						var sh: int = 0 if force_no_shadow else int(mi.cast_shadow)
						if sh == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
							if laabb.size.length() < 0.78 and laabb.size.y < 0.65:
								sh = 0
						var sh_key: int = 1 if sh == GeometryInstance3D.SHADOW_CASTING_SETTING_ON else 0
						counts_by_sh[sh_key] = int(counts_by_sh[sh_key]) + 1
						var md: Dictionary = groups_by_sh[sh_key]
						for s in range(surf_count):
							var resolved := _resolve_batch_mode_and_mat(surf_mats[s])
							var tmat: StandardMaterial3D = resolved["mat"]
							var mid: int = tmat.get_instance_id()
							if not md.has(mid):
								md[mid] = {"mat": tmat, "mode": int(resolved["mode"]), "items": []}
							md[mid]["items"].append({
								"mi": mi,
								"surf_idx": s,
								"xform": next_xf,
								"vcol": resolved["vcol"],
								"waabb": laabb,
							})
						# Still traverse children of this MeshInstance3D if any exist
						for gch in mi.get_children():
							stack.append({"node": gch, "xf": next_xf})
						continue
			stack.append({"node": ch, "xf": next_xf})

	var total_items: int = int(counts_by_sh[0]) + int(counts_by_sh[1])
	if total_items < 2:
		return 0

	var freed_meshes: Dictionary = {}
	var baked_count: int = 0
	var created_nodes: int = 0
	for sh_key in [1, 0]:
		var md: Dictionary = groups_by_sh[sh_key]
		if md.is_empty():
			continue
		var merged_mesh := ArrayMesh.new()
		var has_surf := false
		for mid in md.keys():
			var n_freed := _commit_surface_group(merged_mesh, md[mid], arrays_cache, freed_meshes, bake_ao)
			baked_count += n_freed
			has_surf = true
		if has_surf:
			var baked_mi := MeshInstance3D.new()
			baked_mi.name = "BakedPivotMesh_%s" % ("Shd" if sh_key == 1 else "NoShd")
			baked_mi.mesh = merged_mesh
			baked_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sh_key == 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end_m > 0.0:
				baked_mi.visibility_range_end = vis_end_m
				baked_mi.visibility_range_end_margin = vis_margin_m
				baked_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			pivot.add_child(baked_mi)
			created_nodes += 1
	return maxi(0, baked_count - created_nodes)


static func _get_shutter_base_mesh() -> ArrayMesh:
	if _shutter_base_mesh == null:
		_shutter_base_mesh = make_uv_box_mesh(SHUTTER_BASE_SIZE, 1.15)
	return _shutter_base_mesh


static func _build_weather_shutter_multimeshes(batch_root: Node3D, shutter_entries: Array[Dictionary]) -> int:
	if shutter_entries.is_empty():
		return 0
	var by_mat: Dictionary = {}
	for e: Dictionary in shutter_entries:
		var tmat: StandardMaterial3D = e["mat"]
		var mid: int = tmat.get_instance_id()
		if not by_mat.has(mid):
			by_mat[mid] = {"mat": tmat, "entries": []}
		by_mat[mid]["entries"].append(e)

	var base_mesh := _get_shutter_base_mesh()
	var inv_base := Vector3(1.0 / SHUTTER_BASE_SIZE.x, 1.0 / SHUTTER_BASE_SIZE.y, 1.0 / SHUTTER_BASE_SIZE.z)
	var collapsed: int = 0
	var idx_mm: int = 0
	for mid in by_mat.keys():
		var grp: Dictionary = by_mat[mid]
		var list: Array = grp["entries"]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = base_mesh
		mm.instance_count = list.size()
		var anim_entries: Array[Dictionary] = []
		anim_entries.resize(list.size())
		for i in range(list.size()):
			var e: Dictionary = list[i]
			var hinge_xf: Transform3D = e["hinge_xf"]
			var leaf_pos: Vector3 = e["leaf_pos"]
			var leaf_sz: Vector3 = e["leaf_sz"]
			var side: float = float(e["side"])
			var scl := Vector3(leaf_sz.x * inv_base.x, leaf_sz.y * inv_base.y, leaf_sz.z * inv_base.z)
			var init_ang: float = -side * 0.10
			var rot_b := Basis(Vector3.UP, init_ang)
			var inst_xf: Transform3D = hinge_xf * Transform3D(rot_b * Basis.from_scale(scl), rot_b * leaf_pos)
			mm.set_instance_transform(i, inst_xf)
			mm.set_instance_color(i, e["col"])
			anim_entries[i] = {
				"hinge_xf": hinge_xf,
				"leaf_pos": leaf_pos,
				"scl": scl,
				"side": side,
			}
			var hinge_node: Node = e["hinge"]
			if is_instance_valid(hinge_node):
				if hinge_node.is_in_group("hd2d_weather_shutter"):
					hinge_node.remove_from_group("hd2d_weather_shutter")
				hinge_node.queue_free()
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "WeatherShuttersMM_%d" % idx_mm
		idx_mm += 1
		mmi.multimesh = mm
		mmi.material_override = grp["mat"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = SHUTTER_VIS_RANGE_M
		mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.set_meta("weather_shutter_entries", anim_entries)
		mmi.set_meta("weather_shutter_blend", 0.0)
		mmi.add_to_group("hd2d_weather_shutter_mm")
		batch_root.add_child(mmi)
		collapsed += maxi(0, list.size() - 1)
	return collapsed


## Updates all instanced weather shutter MultiMeshInstance3Ds across mounted chunks ONLY when
## shutter_blend has shifted meaningfully (zero per-frame overhead during steady clear weather!).
static func sync_weather_shutter_multimeshes(tree: SceneTree, shutter_blend: float) -> void:
	if tree == null:
		return
	var nodes := tree.get_nodes_in_group("hd2d_weather_shutter_mm")
	if nodes.is_empty():
		return
	for n in nodes:
		if not is_instance_valid(n) or not (n is MultiMeshInstance3D):
			continue
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh == null:
			continue
		var last_b: float = float(mmi.get_meta("weather_shutter_blend", -99.0))
		if absf(shutter_blend - last_b) < 0.015:
			continue
		mmi.set_meta("weather_shutter_blend", shutter_blend)
		var entries = mmi.get_meta("weather_shutter_entries", [])
		if not (entries is Array):
			continue
		var mm: MultiMesh = mmi.multimesh
		var ang_mag: float = 0.10 + shutter_blend * 1.28
		var rot_pos := Basis(Vector3.UP, ang_mag)
		var rot_neg := Basis(Vector3.UP, -ang_mag)
		var arr: Array = entries as Array
		for i in range(mini(arr.size(), mm.instance_count)):
			var e: Dictionary = arr[i]
			var side: float = float(e["side"])
			var rot_b: Basis = rot_neg if side > 0.0 else rot_pos
			var hinge_xf: Transform3D = e["hinge_xf"]
			var leaf_pos: Vector3 = e["leaf_pos"]
			var scl: Vector3 = e["scl"]
			mm.set_instance_transform(i, hinge_xf * Transform3D(rot_b * Basis.from_scale(scl), rot_b * leaf_pos))


static func _gather_static_meshes(
	node: Node,
	parent_xform: Transform3D,
	dyn_nodes: Dictionary,
	dyn_roots: Dictionary,
	dyn_mats: Dictionary,
	out_items: Array[Dictionary],
	shutter_entries: Array[Dictionary],
	empty_prop_holders: Array[Sprite3D],
	stats: Dictionary,
	arrays_cache: Dictionary
) -> void:
	if dyn_nodes.has(node) or node.has_meta("cutaway_dir"):
		return
	if node.is_in_group("hd2d_weather_shutter"):
		if node is Node3D and (node as Node3D).visible:
			var hinge := node as Node3D
			var hinge_xf := parent_xform * hinge.transform
			var leaf_mi: MeshInstance3D = null
			var child_cnt: int = hinge.get_child_count()
			if child_cnt == 1 and hinge.get_child(0) is MeshInstance3D:
				leaf_mi = hinge.get_child(0) as MeshInstance3D
			if leaf_mi != null and leaf_mi.visible and leaf_mi.mesh != null and leaf_mi.mesh.get_surface_count() == 1 and hinge_xf.basis.determinant() > 0.0:
				var mat: Material = leaf_mi.material_override
				if mat == null:
					mat = leaf_mi.mesh.surface_get_material(0)
				if mat is StandardMaterial3D and not dyn_mats.has(mat):
					var smat := mat as StandardMaterial3D
					if smat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and smat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and not smat.emission_enabled:
						var pooled_mat: StandardMaterial3D = get_pooled_vcol_material(smat) if smat.albedo_texture != null else _get_vcol_material(smat.metallic >= 0.30)
						var sz: Vector3 = leaf_mi.mesh.get_aabb().size * leaf_mi.scale
						shutter_entries.append({
							"hinge": hinge,
							"hinge_xf": hinge_xf,
							"leaf_pos": leaf_mi.position,
							"leaf_sz": sz,
							"side": float(hinge.get_meta("side", 1.0)),
							"col": smat.albedo_color,
							"mat": pooled_mat,
						})
						return
		stats["weather_culled"] = int(stats["weather_culled"]) + _apply_subtree_vis_range(node, SHUTTER_VIS_RANGE_M, 6.0, true)
		return
	if node.is_in_group("hd2d_hearth_ember"):
		stats["weather_culled"] = int(stats["weather_culled"]) + _apply_subtree_vis_range(node, 48.0, 6.0, true)
		return
	if node.is_in_group("hd2d_weather_awning"):
		if node is Node3D:
			stats["merged_nodes"] = int(stats["merged_nodes"]) + _bake_local_pivot_subtree(node as Node3D, dyn_roots, dyn_mats, arrays_cache, AWNING_VIS_RANGE_M, 8.0, true, false)
		stats["weather_culled"] = int(stats["weather_culled"]) + _apply_subtree_vis_range(node, AWNING_VIS_RANGE_M, 8.0, true)
		return
	var cur_xform := parent_xform
	if node is Node3D:
		var n3d := node as Node3D
		if not n3d.visible:
			return
		cur_xform = parent_xform * n3d.transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0 and cur_xform.basis.determinant() > 0.0:
			var surf_count: int = mi.mesh.get_surface_count()
			var waabb := _transform_aabb(cur_xform, mi.mesh.get_aabb())
			var orig_sh: int = int(mi.cast_shadow)
			var sh: int = orig_sh
			if sh == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				if waabb.end.y <= 0.08:
					sh = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif waabb.size.length() < 1.05 and waabb.size.y < 0.95:
					sh = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var all_eligible := true
			var surf_mats: Array[StandardMaterial3D] = []
			for s in range(surf_count):
				var mat: Material = mi.material_override
				if mat == null:
					mat = mi.get_surface_override_material(s)
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is StandardMaterial3D and not dyn_mats.has(mat):
					var smat := mat as StandardMaterial3D
					if smat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and smat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED:
						surf_mats.append(smat)
						continue
				all_eligible = false
				break
			if all_eligible and surf_mats.size() == surf_count:
				if sh != orig_sh:
					stats["shadows_culled"] = int(stats["shadows_culled"]) + 1
				for s in range(surf_count):
					out_items.append({
						"mi": mi,
						"surf_idx": s,
						"surf_count": surf_count,
						"xform": cur_xform,
						"mat": surf_mats[s],
						"shadow": sh,
						"waabb": waabb,
					})
			else:
				# Strip shadows from flat ground ShaderMaterial slabs (e.g. HD2DTerrainSplat)
				if sh != orig_sh and waabb.end.y <= 0.08:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					stats["shadows_culled"] = int(stats["shadows_culled"]) + 1
				# Small unbatched transparent static meshes (lantern halos, small glass accents) cull at mid-range
				if mi.visibility_range_end <= 0.0 and waabb.size.length() < 1.5:
					mi.visibility_range_end = HALO_VIS_RANGE_M
					mi.visibility_range_end_margin = 10.0
					mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif node is Sprite3D:
		var spr := node as Sprite3D
		if spr.has_meta("prop3d_sig") and spr.get_node_or_null("PropMesh3D") != null:
			empty_prop_holders.append(spr)
		elif spr.visibility_range_end <= 0.0 and spr.name != "ContactShadow":
			var tex_h: float = float(spr.texture.get_height()) if spr.texture != null else 0.0
			if tex_h > 1.0 and tex_h * spr.pixel_size < 2.2:
				spr.visibility_range_end = 95.0
				spr.visibility_range_end_margin = 12.0
				spr.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

	for ch in node.get_children():
		_gather_static_meshes(ch, cur_xform, dyn_nodes, dyn_roots, dyn_mats, out_items, shutter_entries, empty_prop_holders, stats, arrays_cache)


static func bake_static_diorama_meshes(world_3d: Node3D, handles: Dictionary, chunk_size_m: float = 28.0) -> void:
	if world_3d == null:
		return
	var t0_usec: int = Time.get_ticks_usec()
	var dyn_nodes: Dictionary = {}
	var dyn_roots: Dictionary = {}
	var dyn_mats: Dictionary = {}
	var rigid_pivots: Array[Node3D] = []
	_collect_excluded_from_handles(handles, dyn_nodes, dyn_roots, dyn_mats, rigid_pivots)

	var stats: Dictionary = {
		"candidates": 0,
		"merged_nodes": 0,
		"chunks_created": 0,
		"surfaces_created": 0,
		"mat_deduped": 0,
		"shadows_culled": 0,
		"weather_culled": 0,
		"shutters_instanced": 0,
		"pivots_collapsed": 0,
		"bake_ms": 0.0,
	}

	var arrays_cache: Dictionary = {}
	# Locally bake static children of rigid animated pivots (ships, barges, skiffs, wagons, drawbridges, cranes)
	for piv: Node3D in rigid_pivots:
		if is_instance_valid(piv) and not piv.is_queued_for_deletion():
			var collapsed_p := _bake_local_pivot_subtree(piv, dyn_roots, dyn_mats, arrays_cache, 0.0, 0.0, false, true)
			stats["pivots_collapsed"] = int(stats["pivots_collapsed"]) + collapsed_p
			stats["merged_nodes"] = int(stats["merged_nodes"]) + collapsed_p

	var candidates: Array[Dictionary] = []
	var shutter_entries: Array[Dictionary] = []
	var prop_holders: Array[Sprite3D] = []
	for ch in world_3d.get_children():
		_gather_static_meshes(ch, Transform3D.IDENTITY, dyn_nodes, dyn_roots, dyn_mats, candidates, shutter_entries, prop_holders, stats, arrays_cache)

	stats["candidates"] = candidates.size()

	var batch_root := Node3D.new()
	batch_root.name = "StaticBatchedChunks"
	world_3d.add_child(batch_root)

	if not shutter_entries.is_empty():
		var sh_collapsed := _build_weather_shutter_multimeshes(batch_root, shutter_entries)
		stats["shutters_instanced"] = shutter_entries.size()
		stats["merged_nodes"] = int(stats["merged_nodes"]) + sh_collapsed

	if candidates.is_empty():
		stats["bake_ms"] = float(Time.get_ticks_usec() - t0_usec) * 0.001
		last_bake_stats = stats
		return

	# Group giant backdrop slabs separately from spatial chunks so vast meadows/seabeds
	# never inflate architectural chunk AABBs. Split spatial chunks into Macro vs Micro-Detail
	# (< 1.05m AABB, zero shadow casting, culled cleanly at MICRO_VIS_RANGE_M).
	var chunk_groups: Dictionary = {}
	var seen_orig_mats: Dictionary = {}
	var seen_target_mats: Dictionary = {}
	var mat_resolve_cache: Dictionary = {}
	for item: Dictionary in candidates:
		var waabb: AABB = item["waabb"]
		var sh: int = int(item["shadow"])
		var ckey := ""
		var is_backdrop := false
		var is_micro := false
		if maxf(waabb.size.x, waabb.size.z) > chunk_size_m * 1.25:
			is_backdrop = true
			ckey = "backdrop_%d" % sh
		else:
			is_micro = (waabb.size.length() < 1.05 and waabb.size.y < 0.95)
			if is_micro:
				sh = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				item["shadow"] = sh
			var ctr := waabb.get_center()
			var cx: int = int(floor(ctr.x / chunk_size_m))
			var cz: int = int(floor(ctr.z / chunk_size_m))
			ckey = "%d_%d_%d_%d" % [cx, cz, sh, 1 if is_micro else 0]
		if not chunk_groups.has(ckey):
			chunk_groups[ckey] = {
				"shadow": sh,
				"is_backdrop": is_backdrop,
				"is_micro": is_micro,
				"total": 0,
				"mats": {},
			}
		chunk_groups[ckey]["total"] = int(chunk_groups[ckey]["total"]) + 1
		var smat: StandardMaterial3D = item["mat"]
		var smat_id: int = smat.get_instance_id()
		seen_orig_mats[smat_id] = true

		var resolved: Dictionary
		if mat_resolve_cache.has(smat_id):
			resolved = mat_resolve_cache[smat_id]
		else:
			resolved = _resolve_batch_mode_and_mat(smat)
			mat_resolve_cache[smat_id] = resolved
		var mode: int = int(resolved["mode"])
		var target_mat: StandardMaterial3D = resolved["mat"]
		item["vcol"] = resolved["vcol"]

		seen_target_mats[target_mat.get_instance_id()] = true
		var mid: int = target_mat.get_instance_id()
		var mats_dict: Dictionary = chunk_groups[ckey]["mats"]
		if not mats_dict.has(mid):
			mats_dict[mid] = {"mat": target_mat, "mode": mode, "items": []}
		mats_dict[mid]["items"].append(item)

	stats["mat_deduped"] = maxi(0, seen_orig_mats.size() - seen_target_mats.size())

	var freed_meshes: Dictionary = {}
	var merged_nodes: int = int(stats["merged_nodes"])
	var chunks_created: int = 0
	var surfaces_created: int = 0

	for ckey: String in chunk_groups.keys():
		var cdata: Dictionary = chunk_groups[ckey]
		var mats_dict: Dictionary = cdata["mats"]
		if int(cdata["total"]) < 2:
			for mid in mats_dict.keys():
				for item: Dictionary in mats_dict[mid]["items"]:
					var smi: MeshInstance3D = item["mi"]
					if is_instance_valid(smi):
						smi.cast_shadow = int(cdata["shadow"])
						if bool(cdata.get("is_micro", false)) and smi.visibility_range_end <= 0.0:
							smi.visibility_range_end = MICRO_VIS_RANGE_M
							smi.visibility_range_end_margin = MICRO_VIS_MARGIN_M
							smi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			continue

		var chunk_mesh := ArrayMesh.new()
		var has_surface := false
		var do_chunk_ao: bool = not bool(cdata.get("is_backdrop", false))
		for mid in mats_dict.keys():
			var mgroup: Dictionary = mats_dict[mid]
			var items: Array = mgroup["items"]
			if items.is_empty():
				continue
			merged_nodes += _commit_surface_group(chunk_mesh, mgroup, arrays_cache, freed_meshes, do_chunk_ao)
			has_surface = true
			surfaces_created += 1

		if has_surface:
			var chunk_mi := MeshInstance3D.new()
			chunk_mi.name = "StaticChunk_%s" % ckey
			chunk_mi.mesh = chunk_mesh
			chunk_mi.cast_shadow = int(cdata["shadow"])
			if bool(cdata.get("is_micro", false)):
				chunk_mi.visibility_range_end = MICRO_VIS_RANGE_M
				chunk_mi.visibility_range_end_margin = MICRO_VIS_MARGIN_M
				chunk_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			else:
				chunk_mi.visibility_range_end = 0.0
			batch_root.add_child(chunk_mi)
			chunks_created += 1

	# Remove static Sprite3D 1x1 wrappers whose PropMesh3D children were all baked
	for spr: Sprite3D in prop_holders:
		if not is_instance_valid(spr) or spr.is_queued_for_deletion():
			continue
		var prop_root := spr.get_node_or_null("PropMesh3D")
		if prop_root == null:
			continue
		var any_kept := false
		for ch in prop_root.get_children():
			if not freed_meshes.has(ch):
				any_kept = true
				break
		if not any_kept:
			spr.queue_free()

	stats["merged_nodes"] = merged_nodes
	stats["chunks_created"] = chunks_created
	stats["surfaces_created"] = surfaces_created
	stats["bake_ms"] = float(Time.get_ticks_usec() - t0_usec) * 0.001
	last_bake_stats = stats
