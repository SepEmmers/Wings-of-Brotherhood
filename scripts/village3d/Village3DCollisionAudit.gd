class_name Village3DCollisionAudit
extends RefCounted

## Automated solid-object collision coverage auditor for the Full-3D Village PoC.
## Walks the scene tree to ensure every solid visual MeshInstance3D is backed by a
## StaticBody3D, AnimatableBody3D, or RigidBody3D collider, and executes live
## physics raycasts against the rotating windmill sails and watermill wheel buckets.

const EXEMPT_NAME_SUBSTRINGS := [
	"terrain", "water", "lily", "grass", "flandershills", "horizon", "bunting",
	"gardenplot", "rope", "smoke", "ember", "flame", "cloud", "sky",
	"window", "win", "doorleaf", "louver", "hair", "grounddressing", "ledgedebug",
	"bush_cards", "bush_flowers", "cropsprout", "shiny_",
]

const EXEMPT_ANCESTOR_SUBSTRINGS := [
	"playerboy3d", "goldendragon3d", "virelaidragon", "flandershorizon", "grounddressing",
	"npcs", "watchman", "villager", "ledgedebug",
	"pushdoor_", "dragonhoardmound", "sandboxphysics3d",
]


static func _is_exempt_node(mi: MeshInstance3D) -> bool:
	var n_low := str(mi.name).to_lower()
	if n_low.ends_with("-colonly"):
		return true
	for sub in EXEMPT_NAME_SUBSTRINGS:
		if n_low.find(sub) != -1:
			return true
	var p: Node = mi.get_parent()
	while p != null:
		var p_low := str(p.name).to_lower()
		for asub in EXEMPT_ANCESTOR_SUBSTRINGS:
			if p_low.find(asub) != -1:
				return true
		if p is CharacterBody3D:
			return true
		p = p.get_parent()
	return false


static func _has_nearby_or_ancestor_collider(mi: MeshInstance3D) -> bool:
	var cur: Node = mi
	while cur != null:
		if cur is CollisionObject3D:
			return true
		cur = cur.get_parent()
	# Check direct parent / grandparent for StaticBody3D sibling covering this mesh (e.g. GLB + FallbackCollider,
	# placeholder building walls, or gravestone bounding box).
	var parent := mi.get_parent()
	if parent != null:
		for ch in parent.get_children():
			if ch is CollisionObject3D:
				return true
			if ch is StaticBody3D or ch is AnimatableBody3D or ch is RigidBody3D:
				return true
		# Special case: mesh wrapped in an extra Node3D child inside a GLB root that has a collider.
		var gp := parent.get_parent()
		if gp != null and gp is Node3D and str(gp.name) != "SettlementPlaceholders" and str(gp.name) != "LayoutRoot":
			for ch in gp.get_children():
				if ch is CollisionObject3D:
					return true
	return false


static func _collect_solid_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null and not _is_exempt_node(mi):
			out.append(mi)
	for ch in node.get_children():
		_collect_solid_meshes(ch, out)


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
	# Probe from both front and back of any blade/bucket shape in world space!
	var fwd := pivot.global_transform.basis.z.normalized()
	for cs in shapes:
		var sp := cs.global_position
		if _raycast_body(world, sp + fwd * 2.5, sp - fwd * 2.5, pivot):
			return 1
		if _raycast_body(world, sp - fwd * 2.5, sp + fwd * 2.5, pivot):
			return 1
	return 0


static func run_audit(world_root: Node3D, settlement_layout = null) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_solid_meshes(world_root, meshes)

	var covered := 0
	var missing := 0
	var missing_names: Array[String] = []
	for mi in meshes:
		if _has_nearby_or_ancestor_collider(mi):
			covered += 1
		else:
			missing += 1
			if missing_names.size() < 12:
				var p_name := str(mi.get_parent().name) if mi.get_parent() != null else "?"
				missing_names.append("%s/%s" % [p_name, str(mi.name)])

	var wm_hit := 0
	var water_hit := 0
	if settlement_layout != null:
		wm_hit = _probe_moving_machinery(world_root, settlement_layout.windmill_sails_pivot)
		water_hit = _probe_moving_machinery(world_root, settlement_layout.watermill_wheel_pivot)

	print("VILLAGE3D_COLLISION_SUMMARY solid_meshes=%d covered=%d missing=%d windmill_blade_hit=%d watermill_wheel_hit=%d" % [
		meshes.size(), covered, missing, wm_hit, water_hit
	])
	if missing > 0:
		print("VILLAGE3D_COLLISION_MISSING sample=%s" % ", ".join(missing_names))
	return {
		"solid_meshes": meshes.size(),
		"covered": covered,
		"missing": missing,
		"missing_sample": missing_names,
		"windmill_blade_hit": wm_hit,
		"watermill_wheel_hit": water_hit,
	}
