class_name Village3DZFightAudit
extends RefCounted

## Automated geometric Z-fighting detector for the Full-3D Village PoC.
## Inspects world-space triangles of visible static meshes, separates hits into
## HORIZONTAL (|n.y| >= 0.70: ground, cobbles, water, roofs, stair treads) and
## VERTICAL (|n.y| < 0.70: walls, doors, shutters, mullions, beams, quays).
## Uses canonical normal + plane-offset spatial bucketing and exact 2D
## Sutherland-Hodgman polygon clipping to avoid false positives.

const SKIP_MAT_SUBSTRINGS := [
	"haircard", "hair_card", "foliage", "leaf", "ivy",
	"bunting", "smoke", "ember", "flame",
]
const SKIP_NODE_NAMES := [
	"PlayerBoy3D", "GoldenDragon3D",
]
const NORMAL_DOT_MIN := 0.992
const CENTROID_DIST_MAX := 0.009
const VERTEX_DIST_MAX := 0.013
const OVERLAP_AREA_MIN := 0.0030
const ADJACENT_VERT_EPS := 0.0018
const D_BUCKET_SIZE := 0.014


static func run_audit(root: Node3D) -> Dictionary:
	var tris: Array = []
	var checked_meshes := 0
	var stack: Array[Node] = [root]

	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null:
			continue
		if cur.name in SKIP_NODE_NAMES or str(cur.name).begins_with("NPC_"):
			continue
		if cur is CPUParticles3D or cur is MultiMeshInstance3D or cur is Skeleton3D or cur is RigidBody3D:
			continue

		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if str(mi.name).to_lower().ends_with("-colonly"):
				continue
			if mi.is_visible_in_tree() and mi.mesh != null and mi.skin == null and not mi.get_meta("zfight_ignore", false):
				var added := _collect_mesh_tris(mi, tris)
				if added > 0:
					checked_meshes += 1

		for ch in cur.get_children():
			stack.append(ch)

	# Bucket triangles by quantized canonical normal + plane offset
	var buckets: Dictionary = {}
	for i in range(tris.size()):
		var t: Dictionary = tris[i]
		var cn: Vector3 = t["cn"]
		var qx := int(round(cn.x * 8.0))
		var qy := int(round(cn.y * 8.0))
		var qz := int(round(cn.z * 8.0))
		var db := int(floor(cn.dot(t["c"] as Vector3) / D_BUCKET_SIZE))
		var key := "%d,%d,%d,%d" % [qx, qy, qz, db]
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(i)

	var cluster_map: Dictionary = {}
	var tri_count := tris.size()

	for key in buckets.keys():
		var parts := (key as String).split(",")
		var qx := int(parts[0])
		var qy := int(parts[1])
		var qz := int(parts[2])
		var db := int(parts[3])
		var list_a: Array = buckets[key]

		# Same bucket pairs
		for a_i in range(list_a.size()):
			var idx_a: int = list_a[a_i]
			for b_i in range(a_i + 1, list_a.size()):
				_check_pair(tris[idx_a], tris[list_a[b_i]], cluster_map)

		# Adjacent plane bucket db + 1
		var next_key := "%d,%d,%d,%d" % [qx, qy, qz, db + 1]
		if buckets.has(next_key):
			var list_b: Array = buckets[next_key]
			for idx_a in list_a:
				for idx_b in list_b:
					_check_pair(tris[idx_a], tris[idx_b], cluster_map)

	var h_hits := 0
	var v_hits := 0
	var clusters: Array = []
	for ckey in cluster_map.keys():
		var c: Dictionary = cluster_map[ckey]
		clusters.append(c)
		if c["horizontal"]:
			h_hits += 1
		else:
			v_hits += 1
		print("ZFIGHT_HIT [%s] sep=%.4fm area=%.4fm2 pos=(%.2f,%.2f,%.2f) A=%s[s%d:%s] vs B=%s[s%d:%s]" % [
			"HORIZONTAL" if c["horizontal"] else "VERTICAL",
			c["min_sep"],
			c["max_area"],
			c["pos"].x, c["pos"].y, c["pos"].z,
			c["node_a"], c["surf_a"], c["mat_a"],
			c["node_b"], c["surf_b"], c["mat_b"],
		])

	print("VILLAGE3D_ZFIGHT_SUMMARY h_hits=%d v_hits=%d checked_meshes=%d checked_tris=%d" % [
		h_hits, v_hits, checked_meshes, tri_count
	])

	return {
		"h_hits": h_hits,
		"v_hits": v_hits,
		"clusters": clusters,
		"checked_meshes": checked_meshes,
		"checked_tris": tri_count,
	}


static func _collect_mesh_tris(mi: MeshInstance3D, out_tris: Array) -> int:
	var mesh := mi.mesh
	var xform := mi.global_transform
	var node_label := _short_node_label(mi)
	var node_id := mi.get_instance_id()
	var added := 0

	var surf_arrays: Array = []
	if mesh is PrimitiveMesh:
		surf_arrays.append((mesh as PrimitiveMesh).get_mesh_arrays())
	elif mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		for s in range(am.get_surface_count()):
			surf_arrays.append(am.surface_get_arrays(s))
	else:
		return 0

	for s in range(surf_arrays.size()):
		var mat := mi.get_active_material(s)
		var mat_name := ""
		var double_sided := false
		if mat != null:
			mat_name = mat.resource_name if not mat.resource_name.is_empty() else mat.get_class()
			var mlow := mat_name.to_lower()
			var skip := false
			for sub in SKIP_MAT_SUBSTRINGS:
				if mlow.find(sub) != -1:
					skip = true
					break
			if skip:
				continue
			if mat is BaseMaterial3D:
				double_sided = (mat as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED
			elif mat is ShaderMaterial:
				if mi.name.to_lower().find("water") != -1:
					double_sided = true

		var arr: Array = surf_arrays[s]
		if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var indices = arr[Mesh.ARRAY_INDEX] if arr.size() > Mesh.ARRAY_INDEX else null
		var has_idx: bool = indices != null and (indices as PackedInt32Array).size() >= 3
		var idx_arr: PackedInt32Array = indices if has_idx else PackedInt32Array()
		var tcount: int = int(idx_arr.size() / 3) if has_idx else int(verts.size() / 3)

		for ti in range(tcount):
			var i0: int = idx_arr[ti * 3] if has_idx else ti * 3
			var i1: int = idx_arr[ti * 3 + 1] if has_idx else ti * 3 + 1
			var i2: int = idx_arr[ti * 3 + 2] if has_idx else ti * 3 + 2
			var v0 := xform * verts[i0]
			var v1 := xform * verts[i1]
			var v2 := xform * verts[i2]
			var cross := (v1 - v0).cross(v2 - v0)
			var area2 := cross.length()
			if area2 < 0.0010:
				continue
			var n := cross / area2
			var cn := _canonical_normal(n)
			var c := (v0 + v1 + v2) * (1.0 / 3.0)
			var bmin := Vector3(minf(v0.x, minf(v1.x, v2.x)), minf(v0.y, minf(v1.y, v2.y)), minf(v0.z, minf(v1.z, v2.z)))
			var bmax := Vector3(maxf(v0.x, maxf(v1.x, v2.x)), maxf(v0.y, maxf(v1.y, v2.y)), maxf(v0.z, maxf(v1.z, v2.z)))
			out_tris.append({
				"v0": v0, "v1": v1, "v2": v2,
				"n": n, "cn": cn, "c": c,
				"bmin": bmin, "bmax": bmax,
				"node_id": node_id, "node": node_label,
				"surf": s, "mat": mat_name,
				"double_sided": double_sided,
			})
			added += 1

	return added


static func _canonical_normal(n: Vector3) -> Vector3:
	if absf(n.x) > 0.001:
		return -n if n.x < 0.0 else n
	if absf(n.y) > 0.001:
		return -n if n.y < 0.0 else n
	return -n if n.z < 0.0 else n


static func _short_node_label(mi: MeshInstance3D) -> String:
	var p := mi.get_parent()
	if p != null and p != mi.get_tree().current_scene:
		return "%s/%s" % [p.name, mi.name]
	return str(mi.name)


static func _check_pair(ta: Dictionary, tb: Dictionary, cluster_map: Dictionary) -> void:
	# 1. Fast padded AABB overlap
	var pad := 0.012
	var amin: Vector3 = ta["bmin"]
	var amax: Vector3 = ta["bmax"]
	var bmin: Vector3 = tb["bmin"]
	var bmax: Vector3 = tb["bmax"]
	if amax.x + pad < bmin.x or bmax.x + pad < amin.x:
		return
	if amax.y + pad < bmin.y or bmax.y + pad < amin.y:
		return
	if amax.z + pad < bmin.z or bmax.z + pad < amin.z:
		return

	# 2. Facing check
	var na: Vector3 = ta["n"]
	var nb: Vector3 = tb["n"]
	var ndot := na.dot(nb)
	if not ta["double_sided"] and not tb["double_sided"]:
		if ndot <= NORMAL_DOT_MIN:
			return
	else:
		if absf(ndot) <= NORMAL_DOT_MIN:
			return

	# 3. Coplanarity check
	var ca: Vector3 = ta["c"]
	var cb: Vector3 = tb["c"]
	var sep := absf(na.dot(cb - ca))
	if sep > CENTROID_DIST_MAX:
		return
	var da := na.dot(ta["v0"] as Vector3)
	if absf(na.dot(tb["v0"] as Vector3) - da) > VERTEX_DIST_MAX: return
	if absf(na.dot(tb["v1"] as Vector3) - da) > VERTEX_DIST_MAX: return
	if absf(na.dot(tb["v2"] as Vector3) - da) > VERTEX_DIST_MAX: return
	var db := nb.dot(tb["v0"] as Vector3)
	if absf(nb.dot(ta["v0"] as Vector3) - db) > VERTEX_DIST_MAX: return
	if absf(nb.dot(ta["v1"] as Vector3) - db) > VERTEX_DIST_MAX: return
	if absf(nb.dot(ta["v2"] as Vector3) - db) > VERTEX_DIST_MAX: return

	# 4. Same-mesh same-surface adjacent triangle skip
	if ta["node_id"] == tb["node_id"] and ta["surf"] == tb["surf"]:
		var eps2 := ADJACENT_VERT_EPS * ADJACENT_VERT_EPS
		for va in [ta["v0"], ta["v1"], ta["v2"]]:
			for vb in [tb["v0"], tb["v1"], tb["v2"]]:
				if (va as Vector3).distance_squared_to(vb as Vector3) < eps2:
					return

	# 5. Exact 2D Sutherland-Hodgman triangle overlap area
	var overlap := _tri_overlap_area_2d(ta, tb, ca, na)
	# Skip internal tiny same-mesh sub-millimeter bevel contacts and intentional >=6mm architectural ledges;
	# ALWAYS fail cross-node overlaps and coplanar same-mesh cross-material overlaps (< 5mm).
	var cross_node: bool = ta["node_id"] != tb["node_id"]
	if not cross_node and sep > 0.0055:
		return
	var min_area := OVERLAP_AREA_MIN if cross_node else (0.05 if ta["surf"] != tb["surf"] else 0.35)
	if overlap <= min_area:
		return

	var is_horiz := absf(na.y) >= 0.70
	var a_key := "%d:%d" % [ta["node_id"], ta["surf"]]
	var b_key := "%d:%d" % [tb["node_id"], tb["surf"]]
	var first := ta
	var second := tb
	if a_key > b_key:
		first = tb
		second = ta
		var tmp := a_key
		a_key = b_key
		b_key = tmp
	var ckey := "%s|%s|%s" % [a_key, b_key, "H" if is_horiz else "V"]

	if not cluster_map.has(ckey):
		cluster_map[ckey] = {
			"horizontal": is_horiz,
			"min_sep": sep,
			"max_area": overlap,
			"pos": (ca + cb) * 0.5,
			"node_a": first["node"], "surf_a": first["surf"], "mat_a": first["mat"],
			"node_b": second["node"], "surf_b": second["surf"], "mat_b": second["mat"],
		}
	else:
		var c: Dictionary = cluster_map[ckey]
		if sep < c["min_sep"]:
			c["min_sep"] = sep
		if overlap > c["max_area"]:
			c["max_area"] = overlap
			c["pos"] = (ca + cb) * 0.5


static func _tri_overlap_area_2d(ta: Dictionary, tb: Dictionary, origin: Vector3, n: Vector3) -> float:
	var ref := Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.UP
	var u := n.cross(ref).normalized()
	var v := n.cross(u).normalized()

	var p_a := PackedVector2Array([
		_proj2(ta["v0"], origin, u, v),
		_proj2(ta["v1"], origin, u, v),
		_proj2(ta["v2"], origin, u, v),
	])
	var p_b := PackedVector2Array([
		_proj2(tb["v0"], origin, u, v),
		_proj2(tb["v1"], origin, u, v),
		_proj2(tb["v2"], origin, u, v),
	])
	# Ensure CCW winding for clipper
	if _poly_signed_area(p_a) < 0.0:
		p_a = PackedVector2Array([p_a[0], p_a[2], p_a[1]])
	if _poly_signed_area(p_b) < 0.0:
		p_b = PackedVector2Array([p_b[0], p_b[2], p_b[1]])

	var clipped := _clip_poly_convex(p_a, p_b)
	if clipped.size() < 3:
		return 0.0
	return absf(_poly_signed_area(clipped))


static func _proj2(p: Vector3, origin: Vector3, u: Vector3, v: Vector3) -> Vector2:
	var d := p - origin
	return Vector2(d.dot(u), d.dot(v))


static func _poly_signed_area(pts: PackedVector2Array) -> float:
	var n := pts.size()
	if n < 3:
		return 0.0
	var s := 0.0
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func _clip_poly_convex(subject: PackedVector2Array, clip: PackedVector2Array) -> PackedVector2Array:
	var output := subject
	var cn := clip.size()
	for ci in range(cn):
		if output.is_empty():
			return PackedVector2Array()
		var cp1 := clip[ci]
		var cp2 := clip[(ci + 1) % cn]
		var edge := cp2 - cp1
		var input := output
		output = PackedVector2Array()
		var in_n := input.size()
		var s := input[in_n - 1]
		var s_in := (edge.x * (s.y - cp1.y) - edge.y * (s.x - cp1.x)) >= -1e-6
		for ei in range(in_n):
			var e := input[ei]
			var e_in := (edge.x * (e.y - cp1.y) - edge.y * (e.x - cp1.x)) >= -1e-6
			if e_in:
				if not s_in:
					output.append(_intersect_edge(s, e, cp1, cp2))
				output.append(e)
			elif s_in:
				output.append(_intersect_edge(s, e, cp1, cp2))
			s = e
			s_in = e_in
	return output


static func _intersect_edge(s: Vector2, e: Vector2, cp1: Vector2, cp2: Vector2) -> Vector2:
	var dc := cp1 - cp2
	var dp := s - e
	var n1 := cp1.x * cp2.y - cp1.y * cp2.x
	var n2 := s.x * e.y - s.y * e.x
	var denom := dc.x * dp.y - dc.y * dp.x
	if absf(denom) < 1e-8:
		return (s + e) * 0.5
	return Vector2((n1 * dp.x - n2 * dc.x) / denom, (n1 * dp.y - n2 * dc.y) / denom)
