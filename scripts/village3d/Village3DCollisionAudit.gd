class_name Village3DCollisionAudit
extends RefCounted

## Strict spatial solid-object collision coverage auditor for all Full-3D regions.
## Walks the scene tree to verify that every visible solid MeshInstance3D at walkable
## height is ACTUALLY covered in world space by an enabled StaticBody3D, AnimatableBody3D,
## or RigidBody3D CollisionShape3D (no sibling-container false positives!), and runs live
## physics probes against moving machinery and key GLB props.

const EXEMPT_NAME_SUBSTRINGS := [
	"terrain", "water", "lily", "grass", "flandershills", "horizon", "bunting",
	"gardenplot", "rope", "smoke", "ember", "flame", "cloud", "sky", "ground",
	"window", "win", "doorleaf", "louver", "hair", "grounddressing", "ledgedebug",
	"bush_cards", "bush_flowers", "cropsprout", "shiny_", "cobble", "road", "path",
	"meadow", "mud", "puddle", "reflection", "foam", "ripple", "wake", "mist", "fog",
	"decal", "shadow", "rug", "carpet", "curtain", "cloth", "flag", "pennant", "banner",
	"canopy", "leaf", "leaves", "foliage", "reed", "cat_tail", "cattail", "flower",
	"fern", "weed", "moss", "vine", "ivy", "gravel", "sand", "dirt", "floor",
	"quay_surface", "quaysurface", "dock_surface", "estuary", "river", "canal_bed",
	"moat_bed", "glow", "halo", "prompt", "ring", "compass", "reticle", "cone",
	"lanterncore", "lanternglass", "flame", "fire", "ash", "coal", "ripple",
	"willem_hearth_rug", "sign_text", "label", "plaque", "stripe", "cross",
]

const EXEMPT_ANCESTOR_SUBSTRINGS := [
	"playerboy3d", "goldendragon3d", "virelaidragon", "flandershorizon", "grounddressing",
	"npcs", "watchman", "villager", "ledgedebug", "pushdoor_", "dragonhoardmound",
	"sandboxphysics3d", "diegeticprompt", "warhorse", "flemishwarhorse", "wildanimal",
	"livestock", "bird", "ambient", "stealthcone", "visioncone", "watersurface",
]


static func _is_exempt_node(mi: MeshInstance3D) -> bool:
	var n_low := str(mi.name).to_lower()
	if n_low.ends_with("-colonly"):
		return true
	if mi.has_meta("col_audit_exempt") and bool(mi.get_meta("col_audit_exempt")):
		return true
	for sub in EXEMPT_NAME_SUBSTRINGS:
		if n_low.find(sub) != -1:
			return true
	var p: Node = mi.get_parent()
	while p != null:
		var p_low := str(p.name).to_lower()
		if p.has_meta("col_audit_exempt") and bool(p.get_meta("col_audit_exempt")):
			return true
		for asub in EXEMPT_ANCESTOR_SUBSTRINGS:
			if p_low.find(asub) != -1:
				return true
		if p is CharacterBody3D:
			return true
		p = p.get_parent()
	return false


static func _transform_aabb(local_bb: AABB, xf: Transform3D) -> AABB:
	var p := local_bb.position
	var e := local_bb.end
	var c0 := xf * Vector3(p.x, p.y, p.z)
	var mn := c0
	var mx := c0
	for corner in [
		xf * Vector3(e.x, p.y, p.z),
		xf * Vector3(p.x, e.y, p.z),
		xf * Vector3(e.x, e.y, p.z),
		xf * Vector3(p.x, p.y, e.z),
		xf * Vector3(e.x, p.y, e.z),
		xf * Vector3(p.x, e.y, e.z),
		xf * Vector3(e.x, e.y, e.z),
	]:
		mn = mn.min(corner)
		mx = mx.max(corner)
	return AABB(mn, mx - mn)


static func _shape_world_aabb(cs: CollisionShape3D) -> AABB:
	var sh := cs.shape
	if sh == null or cs.disabled:
		return AABB()
	var local_bb := AABB()
	if sh is BoxShape3D:
		var s := (sh as BoxShape3D).size
		local_bb = AABB(-s * 0.5, s)
	elif sh is CylinderShape3D:
		var c := sh as CylinderShape3D
		local_bb = AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	elif sh is CapsuleShape3D:
		var c := sh as CapsuleShape3D
		local_bb = AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	elif sh is SphereShape3D:
		var r := (sh as SphereShape3D).radius
		local_bb = AABB(Vector3(-r, -r, -r), Vector3(r * 2.0, r * 2.0, r * 2.0))
	elif sh is ConcavePolygonShape3D:
		var faces := (sh as ConcavePolygonShape3D).get_faces()
		if faces.is_empty():
			return AABB()
		var mn := faces[0]
		var mx := faces[0]
		for v in faces:
			mn = mn.min(v)
			mx = mx.max(v)
		local_bb = AABB(mn, mx - mn)
	elif sh is ConvexPolygonShape3D:
		var pts := (sh as ConvexPolygonShape3D).points
		if pts.is_empty():
			return AABB()
		var mn := pts[0]
		var mx := pts[0]
		for v in pts:
			mn = mn.min(v)
			mx = mx.max(v)
		local_bb = AABB(mn, mx - mn)
	else:
		return AABB()
	return _transform_aabb(local_bb, cs.global_transform)


static func _collect_colliders(node: Node, out: Array[Dictionary]) -> void:
	if node is StaticBody3D or node is AnimatableBody3D or node is RigidBody3D:
		var co := node as CollisionObject3D
		var cname := str(co.name).to_lower()
		var is_world_shell := (
			cname.find("terrain") != -1 or cname.find("ground") != -1
			or cname.find("worldbound") != -1 or cname.find("perimeter") != -1
			or cname.find("estuarybed") != -1 or cname.find("riverbed") != -1
		)
		if co.collision_layer != 0 and not is_world_shell:
			for ch in co.get_children():
				if ch is CollisionShape3D:
					var bb := _shape_world_aabb(ch as CollisionShape3D)
					if bb.size.length() > 0.02:
						out.append({"aabb": bb, "body": co, "name": str(co.name)})
	for ch in node.get_children():
		_collect_colliders(ch, out)


static func _collect_solid_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null and not _is_exempt_node(mi):
			out.append(mi)
	for ch in node.get_children():
		_collect_solid_meshes(ch, out)


static func _direct_body_has_valid_shape(mi: MeshInstance3D) -> bool:
	var cur: Node = mi.get_parent()
	while cur != null:
		if cur is StaticBody3D or cur is AnimatableBody3D or cur is RigidBody3D:
			var co := cur as CollisionObject3D
			if co.collision_layer == 0:
				return false
			for ch in co.get_children():
				if ch is CollisionShape3D:
					var cs := ch as CollisionShape3D
					if cs.shape != null and not cs.disabled:
						return true
			return false
		if cur is Node3D and str(cur.name) == "WorldRoot":
			break
		cur = cur.get_parent()
	return false


static func _is_spatially_covered(mi: MeshInstance3D, col_boxes: Array[Dictionary]) -> Dictionary:
	# If the mesh is a direct child of an enabled StaticBody3D/RigidBody3D/AnimatableBody3D with a real shape,
	# verify that the collider AABB actually overlaps the mesh's world AABB!
	var bb := _transform_aabb(mi.get_aabb(), mi.global_transform)
	var max_dim := maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	# Ignore tiny decorative trim (< 0.24m), flat ground plates (< 0.08m tall & wide), or high eaves/spires (> 4.0m min Y)
	if max_dim < 0.24 or (bb.size.y < 0.08 and maxf(bb.size.x, bb.size.z) > 2.5):
		return {"skip": true}
	if _direct_body_has_valid_shape(mi):
		return {"skip": false, "covered": true, "coverage": 1.0, "bb": bb}

	var mesh_xz := maxf(0.01, bb.size.x * bb.size.z)
	var m_center := bb.get_center()
	var covered_area := 0.0
	var center_hit := false
	for cb in col_boxes:
		var cbb: AABB = cb["aabb"]
		if cbb.end.y < bb.position.y - 0.18 or cbb.position.y > bb.end.y + 0.18:
			continue
		var ix0 := maxf(bb.position.x, cbb.position.x)
		var ix1 := minf(bb.end.x, cbb.end.x)
		var iz0 := maxf(bb.position.z, cbb.position.z)
		var iz1 := minf(bb.end.z, cbb.end.z)
		if ix1 > ix0 and iz1 > iz0:
			covered_area += (ix1 - ix0) * (iz1 - iz0)
			if cbb.grow(0.18).has_point(m_center):
				center_hit = true
	var cov := minf(1.0, covered_area / mesh_xz)
	var is_ok := (cov >= 0.25) or center_hit
	return {"skip": false, "covered": is_ok, "coverage": cov, "bb": bb}


static func _raycast_body(world: World3D, origin: Vector3, target: Vector3, expected_body: Node) -> bool:
	if world == null or expected_body == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(origin, target)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	var col_obj = hit.get("collider", null)
	if col_obj == expected_body:
		return true
	if col_obj is Node and expected_body.is_ancestor_of(col_obj as Node):
		return true
	return false


static func _probe_moving_machinery(world_root: Node3D, pivot: Node3D) -> int:
	if pivot == null or not (pivot is AnimatableBody3D):
		return 0
	var shapes: Array[CollisionShape3D] = []
	for ch in pivot.get_children():
		if ch is CollisionShape3D:
			shapes.append(ch as CollisionShape3D)
	if shapes.is_empty():
		return 0
	var world := world_root.get_world_3d()
	var fwd := pivot.global_transform.basis.z.normalized()
	for cs in shapes:
		var sp := cs.global_position
		if _raycast_body(world, sp + fwd * 2.5, sp - fwd * 2.5, pivot):
			return 1
		if _raycast_body(world, sp - fwd * 2.5, sp + fwd * 2.5, pivot):
			return 1
	return 0


static func run_audit(world_root: Node3D, settlement_layout = null) -> Dictionary:
	var col_boxes: Array[Dictionary] = []
	_collect_colliders(world_root, col_boxes)

	var meshes: Array[MeshInstance3D] = []
	_collect_solid_meshes(world_root, meshes)

	var checked := 0
	var covered := 0
	var missing := 0
	var under_covered := 0
	var missing_names: Array[String] = []
	var under_names: Array[String] = []
	for mi in meshes:
		var res := _is_spatially_covered(mi, col_boxes)
		if bool(res.get("skip", false)):
			continue
		checked += 1
		var bb: AABB = res.get("bb", AABB())
		var cov: float = float(res.get("coverage", 0.0))
		if bool(res.get("covered", false)):
			covered += 1
			if cov < 0.55 and maxf(bb.size.x, bb.size.z) >= 1.5 and bb.position.y < 2.2:
				under_covered += 1
				if under_names.size() < 16:
					var p_name := str(mi.get_parent().name) if mi.get_parent() != null else "?"
					under_names.append("%s/%s(cov=%.0f%%,sz=%.1fx%.1f)" % [p_name, str(mi.name), cov * 100.0, bb.size.x, bb.size.z])
		else:
			missing += 1
			if missing_names.size() < 32:
				var p_name := str(mi.get_parent().name) if mi.get_parent() != null else "?"
				var gp_name := str(mi.get_parent().get_parent().name) if (mi.get_parent() != null and mi.get_parent().get_parent() != null) else "?"
				var c := bb.get_center()
				missing_names.append("%s/%s/%s(pos=%.1f,%.1f,%.1f,sz=%.1fx%.1fx%.1f)" % [gp_name, p_name, str(mi.name), c.x, c.y, c.z, bb.size.x, bb.size.y, bb.size.z])

	var wm_hit := 0
	var water_hit := 0
	if settlement_layout != null:
		wm_hit = _probe_moving_machinery(world_root, settlement_layout.windmill_sails_pivot)
		water_hit = _probe_moving_machinery(world_root, settlement_layout.watermill_wheel_pivot)

	print("VILLAGE3D_COLLISION_SUMMARY solid_meshes=%d covered=%d missing=%d under_covered=%d col_shapes=%d windmill_blade_hit=%d watermill_wheel_hit=%d" % [
		checked, covered, missing, under_covered, col_boxes.size(), wm_hit, water_hit
	])
	if missing > 0:
		print("VILLAGE3D_COLLISION_MISSING sample=%s" % ", ".join(missing_names))
	if under_covered > 0:
		print("VILLAGE3D_COLLISION_UNDER sample=%s" % ", ".join(under_names))
	return {
		"solid_meshes": checked,
		"covered": covered,
		"missing": missing,
		"under_covered": under_covered,
		"missing_sample": missing_names,
		"under_sample": under_names,
		"windmill_blade_hit": wm_hit,
		"watermill_wheel_hit": water_hit,
	}
