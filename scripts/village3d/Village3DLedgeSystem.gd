class_name Village3DLedgeSystem
extends RefCounted

## Registers fixed GTA 6-style graspable ledge lines across the 3D Medieval Flanders village
## directly into the native C++20 `RageEngine3D` instance (via `Village3DRageBridge`).
## Provides an optional `[F7]` toggleable debug wireframe renderer (hidden by default so
## normal gameplay and Z-fighting audits remain completely clean).

var _rage_bridge = null
var _debug_root: Node3D = null
var _debug_visible: bool = false
var _ledges_cache: Array[Dictionary] = []


func build_ledges(world_root: Node3D, world_builder, rage_bridge) -> int:
	_rage_bridge = rage_bridge
	_rage_bridge.clear_ledges()
	_ledges_cache.clear()
	var next_id := 1

	# 1. All 8 Canal Quay coping spans (kind=1: quay) so swimmers can clasp & mantle straight out anywhere!
	var kerb_spans := [
		[-162.0, -2.35],
		[2.35, 22.05],
		[24.95, 87.5],
		[92.5, 162.0],
	]
	for sp in kerb_spans:
		var z0 := float(sp[0])
		var z1 := float(sp[1])
		# West quay inner lip (x = 12.73, normal +X pointing INTO the canal water)
		next_id = _reg(next_id, Vector3(12.73, 0.26, z0), Vector3(12.73, 0.26, z1), Vector3(1.0, 0.0, 0.0), 0.76, 1)
		# East quay inner lip (x = 19.27, normal -X pointing INTO the canal water)
		next_id = _reg(next_id, Vector3(19.27, 0.26, z0), Vector3(19.27, 0.26, z1), Vector3(-1.0, 0.0, 0.0), 0.76, 1)

	# 2. Walled Hilltop Graveyard perimeter walls (both inner & outer graspable edges, kind=0: ledge)
	var gy_n_top: float = float(world_builder.sample_ground_y(-16.0, -126.0)) + 1.35
	next_id = _reg(next_id, Vector3(-32.5, gy_n_top, -125.7), Vector3(0.5, gy_n_top, -125.7), Vector3(0.0, 0.0, 1.0), 0.58, 0)
	next_id = _reg(next_id, Vector3(-32.5, gy_n_top, -126.3), Vector3(0.5, gy_n_top, -126.3), Vector3(0.0, 0.0, -1.0), 0.58, 0)

	var gy_sw_top: float = float(world_builder.sample_ground_y(-25.55, -97.0)) + 1.35
	next_id = _reg(next_id, Vector3(-32.5, gy_sw_top, -96.7), Vector3(-18.6, gy_sw_top, -96.7), Vector3(0.0, 0.0, 1.0), 0.58, 0)
	next_id = _reg(next_id, Vector3(-32.5, gy_sw_top, -97.3), Vector3(-18.6, gy_sw_top, -97.3), Vector3(0.0, 0.0, -1.0), 0.58, 0)

	var gy_se_top: float = float(world_builder.sample_ground_y(-6.45, -97.0)) + 1.35
	next_id = _reg(next_id, Vector3(-13.4, gy_se_top, -96.7), Vector3(0.5, gy_se_top, -96.7), Vector3(0.0, 0.0, 1.0), 0.58, 0)
	next_id = _reg(next_id, Vector3(-13.4, gy_se_top, -97.3), Vector3(0.5, gy_se_top, -97.3), Vector3(0.0, 0.0, -1.0), 0.58, 0)

	var gy_w_top: float = float(world_builder.sample_ground_y(-33.0, -111.5)) + 1.35
	next_id = _reg(next_id, Vector3(-33.3, gy_w_top, -125.5), Vector3(-33.3, gy_w_top, -97.5), Vector3(-1.0, 0.0, 0.0), 0.58, 0)
	next_id = _reg(next_id, Vector3(-32.7, gy_w_top, -125.5), Vector3(-32.7, gy_w_top, -97.5), Vector3(1.0, 0.0, 0.0), 0.58, 0)

	var gy_e_top: float = float(world_builder.sample_ground_y(1.0, -111.5)) + 1.35
	next_id = _reg(next_id, Vector3(1.3, gy_e_top, -125.5), Vector3(1.3, gy_e_top, -97.5), Vector3(1.0, 0.0, 0.0), 0.58, 0)
	next_id = _reg(next_id, Vector3(0.7, gy_e_top, -125.5), Vector3(0.7, gy_e_top, -97.5), Vector3(-1.0, 0.0, 0.0), 0.58, 0)

	# 3. Village Square Stone Well rim (4-sided graspable rim)
	next_id = _reg_box_perimeter(next_id, Vector3(0.0, 0.0, 0.0), Vector2(1.56, 1.56), 0.92, 0.45, 0)

	# 4. Market Cross lower step terrace & Chest Tomb
	var gx := -2.0
	var gz := -45.5
	var gy_cross: float = world_builder.sample_ground_y(gx, gz)
	next_id = _reg_box_perimeter(next_id, Vector3(gx, gy_cross, gz), Vector2(2.8, 2.8), 0.30, 0.55, 0)
	var tomb_y: float = world_builder.sample_ground_y(-27.0, -110.5)
	next_id = _reg_box_perimeter(next_id, Vector3(-27.0, tomb_y, -110.5), Vector2(2.65, 1.52), 0.81, 0.65, 0)

	# 5. West Valley Farmstead watering trough
	var ty: float = world_builder.sample_ground_y(-98.0, 26.5)
	next_id = _reg_box_perimeter(next_id, Vector3(-98.0, ty, 26.5), Vector2(2.4, 0.92), 0.68, 0.45, 0)

	# 6. Market Stalls, Tavern Table, and Horse Cart beds (vaultable/climbable core props!)
	next_id = _reg_box_perimeter(next_id, Vector3(-3.2, 0.0, 6.2), Vector2(3.1, 1.15), 1.02, 0.55, 0, 162.0)
	next_id = _reg_box_perimeter(next_id, Vector3(4.2, 0.0, -5.8), Vector2(3.1, 1.15), 1.02, 0.55, 0, -32.0)
	next_id = _reg_box_perimeter(next_id, Vector3(-6.2, 0.0, 0.8), Vector2(3.1, 1.15), 1.02, 0.55, 0, 86.0)
	next_id = _reg_box_perimeter(next_id, Vector3(6.2, 0.0, 3.6), Vector2(1.75, 2.85), 1.10, 0.65, 0, 52.0)

	# 7. Timber Footbridge & South Lock bridge parapets
	next_id = _reg(next_id, Vector3(13.3, 1.60, 22.28), Vector3(18.7, 1.60, 22.28), Vector3(0.0, 0.0, -1.0), 0.40, 2)
	next_id = _reg(next_id, Vector3(13.3, 1.60, 24.72), Vector3(18.7, 1.60, 24.72), Vector3(0.0, 0.0, 1.0), 0.40, 2)
	next_id = _reg(next_id, Vector3(12.2, 1.30, 88.70), Vector3(19.8, 1.30, 88.70), Vector3(0.0, 0.0, -1.0), 0.40, 2)
	next_id = _reg(next_id, Vector3(12.2, 1.30, 91.30), Vector3(19.8, 1.30, 91.30), Vector3(0.0, 0.0, 1.0), 0.40, 2)

	# 8. All fences from data/village_poc_layout.json (both sides vaultable! kind=2: fence)
	var layout_path := "res://data/village_poc_layout.json"
	if FileAccess.file_exists(layout_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(layout_path))
		if parsed is Dictionary:
			for fc in parsed.get("fences", []):
				var p0: Array = fc["p0"]
				var p1: Array = fc["p1"]
				var a2 := Vector2(float(p0[0]), float(p0[1]))
				var b2 := Vector2(float(p1[0]), float(p1[1]))
				var dir := (b2 - a2).normalized()
				var perp := Vector3(-dir.y, 0.0, dir.x)
				var ya: float = world_builder.sample_ground_y(a2.x, a2.y) + 0.90
				var yb: float = world_builder.sample_ground_y(b2.x, b2.y) + 0.90
				next_id = _reg(next_id, Vector3(a2.x, ya, a2.y), Vector3(b2.x, yb, b2.y), perp, 0.40, 2)
				next_id = _reg(next_id, Vector3(a2.x, ya, a2.y), Vector3(b2.x, yb, b2.y), -perp, 0.40, 2)

	# Build optional hidden debug wireframe visualizer
	if _debug_root != null and is_instance_valid(_debug_root):
		_debug_root.queue_free()
	_debug_root = Node3D.new()
	_debug_root.name = "LedgeDebugLines"
	_debug_root.visible = _debug_visible
	world_root.add_child(_debug_root)
	_build_debug_mesh(_debug_root)

	return _rage_bridge.get_ledge_count()


func toggle_debug_visuals() -> bool:
	_debug_visible = not _debug_visible
	if _debug_root != null and is_instance_valid(_debug_root):
		_debug_root.visible = _debug_visible
	return _debug_visible


func _reg(next_id: int, a: Vector3, b: Vector3, n: Vector3, depth: float, kind: int) -> int:
	_rage_bridge.register_ledge_line(next_id, a, b, n, depth, kind)
	_ledges_cache.append({"a": a, "b": b, "n": n, "kind": kind})
	return next_id + 1


# ---------------------------------------------------------------------------
# Reusable Region-Agnostic Static Helpers (for Brabant Fens, Bruges, etc.)
# ---------------------------------------------------------------------------

static func register_quay_span(rage_bridge, p_start: Vector3, p_end: Vector3, normal: Vector3, kind: int = 1) -> int:
	if rage_bridge == null:
		return 0
	var nid: int = int(rage_bridge.get_ledge_count()) + 1 if rage_bridge.has_method("get_ledge_count") else 1
	var n_norm := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.RIGHT
	rage_bridge.register_ledge_line(nid, p_start, p_end, n_norm, 0.76, kind)
	return nid + 1


static func register_box_perimeter(rage_bridge, center: Vector3, half_extents: Vector2, top_y: float, kind: int = 0) -> int:
	if rage_bridge == null:
		return 0
	var nid: int = int(rage_bridge.get_ledge_count()) + 1 if rage_bridge.has_method("get_ledge_count") else 1
	var hx := absf(half_extents.x)
	var hz := absf(half_extents.y)
	var corners: Array[Vector3] = [
		Vector3(center.x - hx, top_y, center.z - hz),
		Vector3(center.x + hx, top_y, center.z - hz),
		Vector3(center.x + hx, top_y, center.z + hz),
		Vector3(center.x - hx, top_y, center.z + hz),
	]
	var normals: Array[Vector3] = [
		Vector3(0.0, 0.0, -1.0),
		Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, 0.0),
	]
	for i in range(4):
		var c0 := corners[i]
		var c1 := corners[(i + 1) % 4]
		rage_bridge.register_ledge_line(nid, c0, c1, normals[i], 0.55, kind)
		nid += 1
	return nid


static func register_fences_from_json(rage_bridge, json_path: String, sample_ground_cb: Callable) -> int:
	if rage_bridge == null or json_path.is_empty() or not FileAccess.file_exists(json_path):
		return 0
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (parsed is Dictionary):
		return 0
	var nid: int = int(rage_bridge.get_ledge_count()) + 1 if rage_bridge.has_method("get_ledge_count") else 1
	var registered := 0
	for fc in (parsed as Dictionary).get("fences", []):
		if not (fc is Dictionary) or not fc.has("p0") or not fc.has("p1"):
			continue
		var p0: Array = fc["p0"]
		var p1: Array = fc["p1"]
		if p0.size() < 2 or p1.size() < 2:
			continue
		var a2 := Vector2(float(p0[0]), float(p0[1]))
		var b2 := Vector2(float(p1[0]), float(p1[1]))
		var seg := b2 - a2
		if seg.length_squared() < 0.0001:
			continue
		var dir := seg.normalized()
		var perp := Vector3(-dir.y, 0.0, dir.x)
		var ya: float = (float(sample_ground_cb.call(a2.x, a2.y)) if sample_ground_cb.is_valid() else 0.0) + 0.90
		var yb: float = (float(sample_ground_cb.call(b2.x, b2.y)) if sample_ground_cb.is_valid() else 0.0) + 0.90
		var va := Vector3(a2.x, ya, a2.y)
		var vb := Vector3(b2.x, yb, b2.y)
		rage_bridge.register_ledge_line(nid, va, vb, perp, 0.40, 2)
		nid += 1
		rage_bridge.register_ledge_line(nid, va, vb, -perp, 0.40, 2)
		nid += 1
		registered += 2
	return registered


func _reg_box_perimeter(next_id: int, center: Vector3, size_xz: Vector2, top_h: float, depth: float, kind: int, yaw_deg: float = 0.0) -> int:
	var hx := size_xz.x * 0.5
	var hz := size_xz.y * 0.5
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var corners := [
		Vector3(-hx, top_h, -hz),
		Vector3(hx, top_h, -hz),
		Vector3(hx, top_h, hz),
		Vector3(-hx, top_h, hz),
	]
	var normals: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
	for i in range(4):
		var c0: Vector3 = corners[i]
		var c1: Vector3 = corners[(i + 1) % 4]
		var p0: Vector3 = center + basis * c0
		var p1: Vector3 = center + basis * c1
		var wn: Vector3 = (basis * normals[i]).normalized()
		next_id = _reg(next_id, p0, p1, wn, depth, kind)
	return next_id


func _build_debug_mesh(parent: Node3D) -> void:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for l in _ledges_cache:
		var k := int(l["kind"])
		var col := Color(0.25, 0.95, 0.55) if k == 1 else (Color(0.98, 0.72, 0.22) if k == 2 else Color(0.32, 0.80, 1.0))
		var a: Vector3 = l["a"]
		var b: Vector3 = l["b"]
		var n: Vector3 = l["n"]
		im.surface_set_color(col)
		im.surface_add_vertex(a + Vector3(0, 0.03, 0))
		im.surface_add_vertex(b + Vector3(0, 0.03, 0))
		var mid := (a + b) * 0.5 + Vector3(0, 0.03, 0)
		im.surface_set_color(Color.WHITE)
		im.surface_add_vertex(mid)
		im.surface_add_vertex(mid + n * 0.45)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.name = "LedgeDebugMesh"
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
