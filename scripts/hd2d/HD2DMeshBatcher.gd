extends RefCounted

## Static HD-2D mesh optimization toolkit:
## 1. 2D disjoint rectangle clipping so overlapping ground/wall slabs never Z-fight.
## 2. Cached meter-scaled UV Box/Cylinder meshes (replacing expensive triplanar 6-tap lookups).
## 3. Spatial chunk batching of static MeshInstance3D nodes into merged ArrayMeshes.

static var _box_mesh_cache: Dictionary = {}
static var _cyl_mesh_cache: Dictionary = {}
static var _vcol_matte_mat: StandardMaterial3D = null
static var _vcol_metal_mat: StandardMaterial3D = null

const MAX_MESH_CACHE_ENTRIES := 512


static func _qdim(v: float) -> float:
	return snappedf(v, 0.05) if absf(v) >= 0.25 else snappedf(v, 0.01)


static func _cap_cache(cache: Dictionary) -> void:
	if cache.size() >= MAX_MESH_CACHE_ENTRIES:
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


static func _append_mesh_with_color(st: SurfaceTool, mesh: Mesh, xf: Transform3D, col: Color) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n_mat := xf.basis.inverse().transposed()
	if indices.is_empty():
		for i in range(verts.size()):
			st.set_color(col)
			if i < norms.size():
				st.set_normal((n_mat * norms[i]).normalized())
			st.add_vertex(xf * verts[i])
	else:
		for idx in indices:
			st.set_color(col)
			if idx < norms.size():
				st.set_normal((n_mat * norms[idx]).normalized())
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


static func _gather_static_meshes(
	node: Node,
	parent_xform: Transform3D,
	dyn_nodes: Dictionary,
	dyn_mats: Dictionary,
	out_items: Array[Dictionary],
	empty_prop_holders: Array[Sprite3D]
) -> void:
	if dyn_nodes.has(node) or node.has_meta("cutaway_dir") or node.is_in_group("hd2d_weather_awning") or node.is_in_group("hd2d_weather_shutter") or node.is_in_group("hd2d_hearth_ember"):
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
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.mesh.surface_get_material(0)
			if mat is StandardMaterial3D and not dyn_mats.has(mat):
				var smat := mat as StandardMaterial3D
				if smat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and smat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED:
					var waabb := _transform_aabb(cur_xform, mi.mesh.get_aabb())
					var sh: int = int(mi.cast_shadow)
					if sh == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
						if waabb.end.y <= -0.50 or (waabb.size.y <= 0.12 and waabb.end.y <= 0.06):
							sh = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					out_items.append({
						"mi": mi,
						"xform": cur_xform,
						"mat": smat,
						"shadow": sh,
						"waabb": waabb,
					})
	elif node is Sprite3D and node.has_meta("prop3d_sig"):
		var spr := node as Sprite3D
		if spr.get_node_or_null("PropMesh3D") != null:
			empty_prop_holders.append(spr)

	for ch in node.get_children():
		_gather_static_meshes(ch, cur_xform, dyn_nodes, dyn_mats, out_items, empty_prop_holders)


static func bake_static_diorama_meshes(world_3d: Node3D, handles: Dictionary, chunk_size_m: float = 20.0) -> void:
	if world_3d == null:
		return
	var dyn_nodes: Dictionary = {}
	var dyn_mats: Dictionary = {}
	_collect_excluded_from_handles(handles, dyn_nodes, dyn_mats)

	var candidates: Array[Dictionary] = []
	var prop_holders: Array[Sprite3D] = []
	for ch in world_3d.get_children():
		_gather_static_meshes(ch, Transform3D.IDENTITY, dyn_nodes, dyn_mats, candidates, prop_holders)

	if candidates.is_empty():
		return

	# Group giant backdrop slabs separately from 20-28m spatial chunks so
	# vast meadows/seabeds never inflate architectural chunk AABBs.
	# Split spatial chunks into Macro (<= 190m) vs Micro-Detail (< 1.8m AABB, <= 52m)
	# so fine trims/shutters cull cleanly during Vista [O] and Dragon Flight.
	var chunk_groups: Dictionary = {}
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
			# Keep building trims (> 0.8m) in Macro chunks so architectural details never pop out.
			is_micro = waabb.size.length() < 0.8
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
		var is_vcol := (smat.albedo_texture == null and not smat.normal_enabled and not smat.emission_enabled)
		var target_mat: StandardMaterial3D = _get_vcol_material(smat.metallic >= 0.30) if is_vcol else smat
		if is_vcol:
			item["vcol"] = smat.albedo_color
			item["is_vcol"] = true
		var mid: int = target_mat.get_instance_id()
		var mats_dict: Dictionary = chunk_groups[ckey]["mats"]
		if not mats_dict.has(mid):
			mats_dict[mid] = {"mat": target_mat, "is_vcol": is_vcol, "items": []}
		mats_dict[mid]["items"].append(item)

	var batch_root := Node3D.new()
	batch_root.name = "StaticBatchedChunks"
	world_3d.add_child(batch_root)

	var freed_meshes: Dictionary = {}
	for ckey: String in chunk_groups.keys():
		var cdata: Dictionary = chunk_groups[ckey]
		if int(cdata["total"]) < 2:
			continue
		var mats_dict: Dictionary = cdata["mats"]
		var chunk_mesh := ArrayMesh.new()
		var has_surface := false
		for mid in mats_dict.keys():
			var mgroup: Dictionary = mats_dict[mid]
			var items: Array = mgroup["items"]
			if items.is_empty():
				continue
			var smat: StandardMaterial3D = mgroup["mat"]
			var group_vcol: bool = bool(mgroup.get("is_vcol", false))
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(smat)
			var all_boxes := true
			for item: Dictionary in items:
				var mi: MeshInstance3D = item["mi"]
				var xf: Transform3D = item["xform"]
				if all_boxes and not (mi.mesh is BoxMesh):
					if not (mi.mesh is ArrayMesh and mi.mesh.surface_get_array_len(0) == 24):
						all_boxes = false
				if group_vcol:
					_append_mesh_with_color(st, mi.mesh, xf, item["vcol"])
				else:
					st.append_from(mi.mesh, 0, xf)
				freed_meshes[mi] = true
				mi.queue_free()
			# Pure box surfaces already have hard-edge unique verts; skip O(N log N) st.index()
			if not all_boxes:
				st.index()
			st.commit(chunk_mesh)
			has_surface = true
		if has_surface:
			var chunk_mi := MeshInstance3D.new()
			chunk_mi.name = "StaticChunk_%s" % ckey
			chunk_mi.mesh = chunk_mesh
			chunk_mi.cast_shadow = int(cdata["shadow"])
			if bool(cdata.get("is_micro", false)):
				chunk_mi.visibility_range_end = 140.0
				chunk_mi.visibility_range_end_margin = 18.0
			else:
				# Macro & backdrop chunks stay visible (0.0 = unlimited) while region is mounted.
				chunk_mi.visibility_range_end = 0.0
			batch_root.add_child(chunk_mi)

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
