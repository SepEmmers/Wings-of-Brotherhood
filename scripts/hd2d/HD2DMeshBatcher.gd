extends RefCounted

## Static HD-2D mesh optimization toolkit:
## 1. 2D disjoint rectangle clipping so overlapping ground/wall slabs never Z-fight.
## 2. Cached meter-scaled UV Box/Cylinder meshes (replacing expensive triplanar 6-tap lookups).
## 3. Spatial chunk batching of static MeshInstance3D nodes into merged ArrayMeshes.

static var _box_mesh_cache: Dictionary = {}
static var _cyl_mesh_cache: Dictionary = {}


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
	var key := "%.3f|%.3f|%.3f|%.3f" % [size_vec.x, size_vec.y, size_vec.z, uv_density]
	if _box_mesh_cache.has(key):
		return _box_mesh_cache[key]

	var bm := BoxMesh.new()
	bm.size = size_vec
	var arrays: Array = bm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(verts.size()):
		var n: Vector3 = norms[i]
		var uv: Vector2 = uvs[i]
		if absf(n.x) > 0.5:
			uvs[i] = Vector2(uv.x * size_vec.z, uv.y * size_vec.y) * uv_density
		elif absf(n.y) > 0.5:
			uvs[i] = Vector2(uv.x * size_vec.x, uv.y * size_vec.z) * uv_density
		else:
			uvs[i] = Vector2(uv.x * size_vec.x, uv.y * size_vec.y) * uv_density
	arrays[Mesh.ARRAY_TEX_UV] = uvs

	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_box_mesh_cache[key] = am
	return am


static func make_uv_cylinder_mesh(
	radius_top: float,
	radius_bot: float,
	height: float,
	uv_density: float = 0.60,
	radial_segments: int = 12
) -> ArrayMesh:
	var key := "%.3f|%.3f|%.3f|%.3f|%d" % [radius_top, radius_bot, height, uv_density, radial_segments]
	if _cyl_mesh_cache.has(key):
		return _cyl_mesh_cache[key]

	var cm := CylinderMesh.new()
	cm.top_radius = radius_top
	cm.bottom_radius = radius_bot
	cm.height = height
	cm.radial_segments = radial_segments
	cm.rings = 1
	var arrays: Array = cm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var r_max: float = maxf(radius_top, radius_bot)
	var circum_u: float = maxf(0.4, r_max * TAU * uv_density)
	var side_v: float = height * uv_density
	var cap_scale: float = r_max * 2.0 * uv_density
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


static func _gather_static_meshes(
	node: Node,
	parent_xform: Transform3D,
	dyn_nodes: Dictionary,
	dyn_mats: Dictionary,
	out_items: Array[Dictionary]
) -> void:
	if dyn_nodes.has(node) or node.has_meta("cutaway_dir"):
		return
	var cur_xform := parent_xform
	if node is Node3D:
		var n3d := node as Node3D
		if not n3d.visible:
			return
		cur_xform = parent_xform * n3d.transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.mesh.surface_get_material(0)
			if mat is StandardMaterial3D and not dyn_mats.has(mat):
				var smat := mat as StandardMaterial3D
				if smat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and smat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED:
					out_items.append({
						"mi": mi,
						"xform": cur_xform,
						"mat": smat,
						"shadow": int(mi.cast_shadow),
					})

	for ch in node.get_children():
		_gather_static_meshes(ch, cur_xform, dyn_nodes, dyn_mats, out_items)


static func bake_static_diorama_meshes(world_3d: Node3D, handles: Dictionary, chunk_size_m: float = 24.0) -> void:
	if world_3d == null:
		return
	var dyn_nodes: Dictionary = {}
	var dyn_mats: Dictionary = {}
	_collect_excluded_from_handles(handles, dyn_nodes, dyn_mats)

	var candidates: Array[Dictionary] = []
	for ch in world_3d.get_children():
		_gather_static_meshes(ch, Transform3D.IDENTITY, dyn_nodes, dyn_mats, candidates)

	if candidates.is_empty():
		return

	# Group by spatial chunk & shadow casting mode, then by material instance ID
	var chunk_groups: Dictionary = {}
	for item: Dictionary in candidates:
		var xf: Transform3D = item["xform"]
		var cx: int = int(floor(xf.origin.x / chunk_size_m))
		var cz: int = int(floor(xf.origin.z / chunk_size_m))
		var sh: int = int(item["shadow"])
		var ckey := "%d_%d_%d" % [cx, cz, sh]
		if not chunk_groups.has(ckey):
			chunk_groups[ckey] = {"shadow": sh, "mats": {}}
		var smat: StandardMaterial3D = item["mat"]
		var mid: int = smat.get_instance_id()
		var mats_dict: Dictionary = chunk_groups[ckey]["mats"]
		if not mats_dict.has(mid):
			mats_dict[mid] = {"mat": smat, "items": []}
		mats_dict[mid]["items"].append(item)

	var batch_root := Node3D.new()
	batch_root.name = "StaticBatchedChunks"
	world_3d.add_child(batch_root)

	for ckey: String in chunk_groups.keys():
		var cdata: Dictionary = chunk_groups[ckey]
		var mats_dict: Dictionary = cdata["mats"]
		var chunk_mesh := ArrayMesh.new()
		var has_surface := false
		for mid in mats_dict.keys():
			var mgroup: Dictionary = mats_dict[mid]
			var items: Array = mgroup["items"]
			if items.size() < 2:
				continue
			var smat: StandardMaterial3D = mgroup["mat"]
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(smat)
			for item: Dictionary in items:
				var mi: MeshInstance3D = item["mi"]
				var xf: Transform3D = item["xform"]
				st.append_from(mi.mesh, 0, xf)
				mi.queue_free()
			st.commit(chunk_mesh)
			has_surface = true
		if has_surface:
			var chunk_mi := MeshInstance3D.new()
			chunk_mi.name = "StaticChunk_%s" % ckey
			chunk_mi.mesh = chunk_mesh
			chunk_mi.cast_shadow = int(cdata["shadow"])
			batch_root.add_child(chunk_mi)
