extends RefCounted

## Static HD-2D mesh optimization toolkit:
## 1. 2D disjoint rectangle clipping so overlapping ground/wall slabs never Z-fight.
## 2. Cached meter-scaled UV Box/Cylinder meshes (replacing expensive triplanar 6-tap lookups).
## 3. Spatial chunk batching of static MeshInstance3D nodes into merged ArrayMeshes.

static var _box_mesh_cache: Dictionary = {}
static var _cyl_mesh_cache: Dictionary = {}
static var _vcol_matte_mat: StandardMaterial3D = null
static var _vcol_metal_mat: StandardMaterial3D = null
static var _vcol_tex_mat_cache: Dictionary = {}
static var _emissive_mat_cache: Dictionary = {}
static var last_bake_stats: Dictionary = {}

const MAX_MESH_CACHE_ENTRIES := 512
const MAX_MAT_CACHE_ENTRIES := 256
const MICRO_VIS_RANGE_M := 58.0
const MICRO_VIS_MARGIN_M := 10.0
const SHUTTER_VIS_RANGE_M := 46.0
const AWNING_VIS_RANGE_M := 66.0
const HALO_VIS_RANGE_M := 58.0


static func _qdim(v: float) -> float:
	return snappedf(v, 0.05) if absf(v) >= 0.25 else snappedf(v, 0.01)


static func _qcol_key(c: Color) -> String:
	return "%d_%d_%d" % [
		int(roundf(clampf(c.r, 0.0, 1.0) * 24.0)),
		int(roundf(clampf(c.g, 0.0, 1.0) * 24.0)),
		int(roundf(clampf(c.b, 0.0, 1.0) * 24.0)),
	]


static func _cap_cache(cache: Dictionary, limit: int = MAX_MESH_CACHE_ENTRIES) -> void:
	if cache.size() >= limit:
		cache.clear()


static func _get_vcol_material(is_metal: bool) -> StandardMaterial3D:
	if is_metal:
		if _vcol_metal_mat == null:
			_vcol_metal_mat = StandardMaterial3D.new()
			_vcol_metal_mat.roughness = 0.48
			_vcol_metal_mat.metallic = 0.62
			_vcol_metal_mat.vertex_color_use_as_albedo = true
			_vcol_metal_mat.vertex_color_is_srgb = true
		return _vcol_metal_mat
	if _vcol_matte_mat == null:
		_vcol_matte_mat = StandardMaterial3D.new()
		_vcol_matte_mat.roughness = 0.86
		_vcol_matte_mat.metallic = 0.05
		_vcol_matte_mat.vertex_color_use_as_albedo = true
		_vcol_matte_mat.vertex_color_is_srgb = true
	return _vcol_matte_mat


## Returns a canonical batching key for a StandardMaterial3D so identical or tint-only
## variant materials across builders can share a single draw call.
static func get_material_batch_key(smat: StandardMaterial3D) -> String:
	if smat == null:
		return ""
	var atex_id: int = smat.albedo_texture.get_rid().get_id() if smat.albedo_texture != null else 0
	var ntex_id: int = smat.normal_texture.get_rid().get_id() if (smat.normal_enabled and smat.normal_texture != null) else 0
	var qr: float = snappedf(smat.roughness, 0.08)
	var qm: float = snappedf(smat.metallic, 0.10)
	var qns: float = snappedf(smat.normal_scale, 0.15) if ntex_id != 0 else 0.0
	var base := "%d|%d|%.2f|%.2f|%.2f|%d|%d|%d" % [
		atex_id,
		ntex_id,
		qr,
		qm,
		qns,
		int(smat.cull_mode),
		int(smat.texture_filter),
		int(smat.shading_mode),
	]
	if smat.emission_enabled and smat.emission_energy_multiplier > 0.01:
		base += "|e:%s:%.1f" % [_qcol_key(smat.emission), snappedf(smat.emission_energy_multiplier, 0.2)]
	if smat.uv1_triplanar:
		base += "|tri:%.2f,%.2f,%.2f" % [snappedf(smat.uv1_scale.x, 0.05), snappedf(smat.uv1_scale.y, 0.05), snappedf(smat.uv1_scale.z, 0.05)]
	elif not smat.uv1_scale.is_equal_approx(Vector3.ONE):
		base += "|uvs:%.2f,%.2f" % [snappedf(smat.uv1_scale.x, 0.05), snappedf(smat.uv1_scale.y, 0.05)]
	return base


## Returns a shared vertex-color-tinted pooled StandardMaterial3D for opaque textured
## materials so tinted variants of the same texture merge into one surface.
static func get_pooled_vcol_material(smat: StandardMaterial3D) -> StandardMaterial3D:
	if smat == null:
		return null
	var key := "vtex|" + get_material_batch_key(smat)
	if _vcol_tex_mat_cache.has(key):
		return _vcol_tex_mat_cache[key]
	var pooled := StandardMaterial3D.new()
	pooled.albedo_texture = smat.albedo_texture
	pooled.albedo_color = Color.WHITE
	pooled.vertex_color_use_as_albedo = true
	pooled.vertex_color_is_srgb = true
	pooled.texture_filter = smat.texture_filter
	pooled.cull_mode = smat.cull_mode
	pooled.shading_mode = smat.shading_mode
	pooled.roughness = snappedf(smat.roughness, 0.08)
	pooled.metallic = snappedf(smat.metallic, 0.10)
	pooled.uv1_scale = smat.uv1_scale
	if smat.normal_enabled and smat.normal_texture != null:
		pooled.normal_enabled = true
		pooled.normal_texture = smat.normal_texture
		pooled.normal_scale = snappedf(smat.normal_scale, 0.15)
	_cap_cache(_vcol_tex_mat_cache, MAX_MAT_CACHE_ENTRIES)
	_vcol_tex_mat_cache[key] = pooled
	return pooled


static func _qcol_coarse(c: Color) -> String:
	return "%d_%d_%d" % [
		int(roundf(clampf(c.r, 0.0, 1.0) * 8.0)),
		int(roundf(clampf(c.g, 0.0, 1.0) * 8.0)),
		int(roundf(clampf(c.b, 0.0, 1.0) * 8.0)),
	]


static func _get_pooled_emissive_material(smat: StandardMaterial3D) -> StandardMaterial3D:
	var atex_id: int = smat.albedo_texture.get_rid().get_id() if smat.albedo_texture != null else 0
	var key := "emit|%d|%s|%s|%.1f|%d" % [
		atex_id,
		_qcol_coarse(smat.albedo_color),
		_qcol_coarse(smat.emission),
		snappedf(smat.emission_energy_multiplier, 0.5),
		int(smat.cull_mode),
	]
	if _emissive_mat_cache.has(key):
		return _emissive_mat_cache[key]
	var pooled := StandardMaterial3D.new()
	pooled.albedo_texture = smat.albedo_texture
	pooled.albedo_color = smat.albedo_color
	pooled.vertex_color_use_as_albedo = smat.vertex_color_use_as_albedo
	pooled.vertex_color_is_srgb = smat.vertex_color_is_srgb
	pooled.texture_filter = smat.texture_filter
	pooled.cull_mode = smat.cull_mode
	pooled.shading_mode = smat.shading_mode
	pooled.roughness = snappedf(smat.roughness, 0.12)
	pooled.metallic = snappedf(smat.metallic, 0.15)
	pooled.uv1_triplanar = smat.uv1_triplanar
	pooled.uv1_scale = smat.uv1_scale
	if smat.normal_enabled and smat.normal_texture != null:
		pooled.normal_enabled = true
		pooled.normal_texture = smat.normal_texture
		pooled.normal_scale = snappedf(smat.normal_scale, 0.15)
	pooled.emission_enabled = true
	pooled.emission = smat.emission
	pooled.emission_energy_multiplier = snappedf(smat.emission_energy_multiplier, 0.5)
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


static func _append_mesh_with_color(
	st: SurfaceTool,
	mesh: Mesh,
	surf_idx: int,
	xf: Transform3D,
	col: Color,
	include_uv: bool,
	include_tangents: bool,
	arrays_cache: Dictionary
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

	if indices.is_empty():
		for i in range(verts.size()):
			st.set_color(src_cols[i] * col if (has_src_cols and i < src_cols.size()) else col)
			if include_uv:
				st.set_uv(uvs[i] if (has_uvs and i < uvs.size()) else Vector2.ZERO)
			st.set_normal((n_mat * norms[i]).normalized() if (has_norms and i < norms.size()) else Vector3.UP)
			if has_tangs:
				var ti: int = i * 4
				var tdir: Vector3 = (t_mat * Vector3(tangs[ti], tangs[ti + 1], tangs[ti + 2])).normalized()
				st.set_tangent(Plane(tdir.x, tdir.y, tdir.z, tangs[ti + 3]))
			st.add_vertex(xf * verts[i])
	else:
		for idx in indices:
			st.set_color(src_cols[idx] * col if (has_src_cols and idx < src_cols.size()) else col)
			if include_uv:
				st.set_uv(uvs[idx] if (has_uvs and idx < uvs.size()) else Vector2.ZERO)
			st.set_normal((n_mat * norms[idx]).normalized() if (has_norms and idx < norms.size()) else Vector3.UP)
			if has_tangs:
				var ti: int = idx * 4
				var tdir: Vector3 = (t_mat * Vector3(tangs[ti], tangs[ti + 1], tangs[ti + 2])).normalized()
				st.set_tangent(Plane(tdir.x, tdir.y, tdir.z, tangs[ti + 3]))
			st.add_vertex(xf * verts[idx])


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


static func _collect_excluded_from_handles(val, dyn_nodes: Dictionary, dyn_mats: Dictionary) -> void:
	if val is Node:
		_mark_subtree_excluded(val as Node, dyn_nodes)
	elif val is Material:
		dyn_mats[val] = true
	elif val is Dictionary:
		for k in (val as Dictionary).keys():
			_collect_excluded_from_handles((val as Dictionary)[k], dyn_nodes, dyn_mats)
	elif val is Array:
		for item in (val as Array):
			_collect_excluded_from_handles(item, dyn_nodes, dyn_mats)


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


static func _bake_local_pivot_children(pivot: Node3D, vis_end_m: float, vis_margin_m: float, arrays_cache: Dictionary) -> int:
	# Merge static opaque MeshInstance3D children under an animated pivot (e.g. multi-stripe
	# weather awning) into 1 local MeshInstance3D so pivot rotation/scale animation stays identical
	# while collapsing 6-12 stripe/valance draw calls down to 1.
	var items: Array[Dictionary] = []
	var stack: Array = [{"node": pivot, "xf": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var pair: Dictionary = stack.pop_back()
		var cur: Node = pair["node"]
		var cur_xf: Transform3D = pair["xf"]
		for ch in cur.get_children():
			var next_xf: Transform3D = cur_xf
			if ch is Node3D:
				if not (ch as Node3D).visible:
					continue
				next_xf = cur_xf * (ch as Node3D).transform
			if ch is MeshInstance3D:
				var mi := ch as MeshInstance3D
				if mi.mesh != null and mi.mesh.get_surface_count() == 1 and next_xf.basis.determinant() > 0.0:
					var mat: Material = mi.material_override
					if mat == null:
						mat = mi.mesh.surface_get_material(0)
					if mat is StandardMaterial3D:
						var smat := mat as StandardMaterial3D
						if smat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and smat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and smat.albedo_texture == null and not smat.normal_enabled and not smat.emission_enabled:
							items.append({"mi": mi, "xf": next_xf, "col": smat.albedo_color, "is_metal": smat.metallic >= 0.30})
							continue
			stack.append({"node": ch, "xf": next_xf})
	if items.size() < 2:
		return 0
	var by_metal: Dictionary = {}
	for it: Dictionary in items:
		var mk: int = 1 if bool(it["is_metal"]) else 0
		if not by_metal.has(mk):
			by_metal[mk] = []
		by_metal[mk].append(it)
	var merged_mesh := ArrayMesh.new()
	for mk in by_metal.keys():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(_get_vcol_material(mk == 1))
		for it: Dictionary in by_metal[mk]:
			var mi: MeshInstance3D = it["mi"]
			_append_mesh_with_color(st, mi.mesh, 0, it["xf"], it["col"], false, false, arrays_cache)
			mi.queue_free()
		st.commit(merged_mesh)
	var baked_mi := MeshInstance3D.new()
	baked_mi.name = "BakedPivotMesh"
	baked_mi.mesh = merged_mesh
	baked_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	baked_mi.visibility_range_end = vis_end_m
	baked_mi.visibility_range_end_margin = vis_margin_m
	baked_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	pivot.add_child(baked_mi)
	return items.size() - 1


static func _gather_static_meshes(
	node: Node,
	parent_xform: Transform3D,
	dyn_nodes: Dictionary,
	dyn_mats: Dictionary,
	out_items: Array[Dictionary],
	empty_prop_holders: Array[Sprite3D],
	stats: Dictionary,
	arrays_cache: Dictionary
) -> void:
	if dyn_nodes.has(node) or node.has_meta("cutaway_dir"):
		return
	if node.is_in_group("hd2d_weather_shutter") or node.is_in_group("hd2d_hearth_ember"):
		stats["weather_culled"] = int(stats["weather_culled"]) + _apply_subtree_vis_range(node, SHUTTER_VIS_RANGE_M, 6.0, true)
		return
	if node.is_in_group("hd2d_weather_awning"):
		if node is Node3D:
			stats["merged_nodes"] = int(stats["merged_nodes"]) + _bake_local_pivot_children(node as Node3D, AWNING_VIS_RANGE_M, 8.0, arrays_cache)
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
				if waabb.end.y <= -0.50 or (waabb.size.y <= 0.12 and waabb.end.y <= 0.06):
					sh = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif waabb.size.length() < 0.60 and waabb.size.y < 0.50:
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
		_gather_static_meshes(ch, cur_xform, dyn_nodes, dyn_mats, out_items, empty_prop_holders, stats, arrays_cache)


static func bake_static_diorama_meshes(world_3d: Node3D, handles: Dictionary, chunk_size_m: float = 28.0) -> void:
	if world_3d == null:
		return
	var t0_usec: int = Time.get_ticks_usec()
	var dyn_nodes: Dictionary = {}
	var dyn_mats: Dictionary = {}
	_collect_excluded_from_handles(handles, dyn_nodes, dyn_mats)

	var stats: Dictionary = {
		"candidates": 0,
		"merged_nodes": 0,
		"chunks_created": 0,
		"surfaces_created": 0,
		"mat_deduped": 0,
		"shadows_culled": 0,
		"weather_culled": 0,
		"bake_ms": 0.0,
	}

	var arrays_cache: Dictionary = {}
	var candidates: Array[Dictionary] = []
	var prop_holders: Array[Sprite3D] = []
	for ch in world_3d.get_children():
		_gather_static_meshes(ch, Transform3D.IDENTITY, dyn_nodes, dyn_mats, candidates, prop_holders, stats, arrays_cache)

	stats["candidates"] = candidates.size()
	if candidates.is_empty():
		last_bake_stats = stats
		return

	# Group giant backdrop slabs separately from spatial chunks so vast meadows/seabeds
	# never inflate architectural chunk AABBs. Split spatial chunks into Macro vs Micro-Detail
	# (< 0.85m AABB, culled cleanly at MICRO_VIS_RANGE_M).
	var chunk_groups: Dictionary = {}
	var seen_orig_mats: Dictionary = {}
	var seen_target_mats: Dictionary = {}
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
			is_micro = waabb.size.length() < 0.85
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
		seen_orig_mats[smat.get_instance_id()] = true

		var mode: int = 0  # 0 = direct append_from, 1 = untextured vcol, 2 = textured vcol
		var target_mat: StandardMaterial3D = smat
		if smat.albedo_texture == null and not smat.normal_enabled and not smat.emission_enabled:
			mode = 1
			target_mat = _get_vcol_material(smat.metallic >= 0.30)
			item["vcol"] = smat.albedo_color
		elif smat.albedo_texture != null and not smat.emission_enabled and not smat.uv1_triplanar:
			mode = 2
			target_mat = get_pooled_vcol_material(smat)
			item["vcol"] = smat.albedo_color
		elif smat.emission_enabled and smat.emission_energy_multiplier > 0.01:
			target_mat = _get_pooled_emissive_material(smat)

		seen_target_mats[target_mat.get_instance_id()] = true
		var mid: int = target_mat.get_instance_id()
		var mats_dict: Dictionary = chunk_groups[ckey]["mats"]
		if not mats_dict.has(mid):
			mats_dict[mid] = {"mat": target_mat, "mode": mode, "items": []}
		mats_dict[mid]["items"].append(item)

	stats["mat_deduped"] = maxi(0, seen_orig_mats.size() - seen_target_mats.size())

	var batch_root := Node3D.new()
	batch_root.name = "StaticBatchedChunks"
	world_3d.add_child(batch_root)

	var freed_meshes: Dictionary = {}
	var merged_nodes: int = int(stats["merged_nodes"])
	var chunks_created: int = 0
	var surfaces_created: int = 0

	for ckey: String in chunk_groups.keys():
		var cdata: Dictionary = chunk_groups[ckey]
		var mats_dict: Dictionary = cdata["mats"]
		if int(cdata["total"]) < 2:
			# Still apply optimized shadow-culling & micro visibility range on singleton meshes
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
		for mid in mats_dict.keys():
			var mgroup: Dictionary = mats_dict[mid]
			var items: Array = mgroup["items"]
			if items.is_empty():
				continue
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

			for item: Dictionary in items:
				var mi: MeshInstance3D = item["mi"]
				var sidx: int = int(item["surf_idx"])
				var xf: Transform3D = item["xform"]
				if all_boxes and not (mi.mesh is BoxMesh):
					if not (mi.mesh is ArrayMesh and mi.mesh.surface_get_array_len(sidx) == 24):
						all_boxes = false
				if mode == 1:
					_append_mesh_with_color(st, mi.mesh, sidx, xf, item["vcol"], false, false, arrays_cache)
				elif mode == 2:
					_append_mesh_with_color(st, mi.mesh, sidx, xf, item["vcol"], true, all_have_tangents, arrays_cache)
				else:
					st.append_from(mi.mesh, sidx, xf)
				if not freed_meshes.has(mi):
					freed_meshes[mi] = true
					merged_nodes += 1
					mi.queue_free()

			# Pure box surfaces already have hard-edge unique verts; skip O(N log N) st.index()
			if not all_boxes:
				st.index()
			if include_uv and smat.normal_enabled and not all_have_tangents:
				st.generate_tangents()
			st.commit(chunk_mesh)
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
				# Macro & backdrop chunks stay visible (0.0 = unlimited) while region is mounted.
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
