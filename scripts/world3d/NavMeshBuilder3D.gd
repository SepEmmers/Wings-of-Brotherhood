class_name NavMeshBuilder3D
extends RefCounted

## Runtime 3D NavigationMesh baker for diorama regions (Godot 4.3 Forward+).
## Bakes static colliders above the waterline so canals/rivers/millraces stay excluded
## (forcing NPCs and raiders over bridges) and wires bidirectional NavigationLink3D spans
## across PushDoor3D oak doors.


static func build_for_region(parent: Node3D, geometry_root: Node3D, opts: Dictionary = {}) -> NavigationRegion3D:
	var waterline_y: float = float(opts.get("waterline_y", -0.50))
	var half_extent: float = float(opts.get("half_extent", 192.0))
	var push_doors: Array = opts.get("push_doors", [])
	var cell_size: float = float(opts.get("cell_size", 0.50))
	var cell_height: float = float(opts.get("cell_height", 0.25))
	var agent_radius: float = float(opts.get("agent_radius", 0.48))
	var agent_height: float = float(opts.get("agent_height", 1.75))
	var agent_max_climb: float = float(opts.get("agent_max_climb", 0.72))
	var agent_max_slope: float = float(opts.get("agent_max_slope", 44.0))

	var nav_region := NavigationRegion3D.new()
	nav_region.name = "RegionNavMesh3D"
	parent.add_child(nav_region)

	var nav_mesh := NavigationMesh.new()
	var cs: float = maxf(0.10, cell_size)
	var ch: float = maxf(0.05, cell_height)
	nav_mesh.cell_size = cs
	nav_mesh.cell_height = ch
	nav_mesh.agent_radius = maxf(cs, ceilf(maxf(0.10, agent_radius) / cs) * cs)
	nav_mesh.agent_height = maxf(0.50, agent_height)
	nav_mesh.agent_max_climb = maxf(ch, floorf(maxf(ch, agent_max_climb) / ch) * ch)
	nav_mesh.agent_max_slope = clampf(agent_max_slope, 1.0, 89.0)
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	# Clip submerged river/canal/millrace beds below the waterline so agents route across bridges.
	nav_mesh.filter_baking_aabb = AABB(
		Vector3(-half_extent, waterline_y + 0.14, -half_extent),
		Vector3(half_extent * 2.0, 28.0, half_extent * 2.0)
	)

	var map_rid: RID = nav_region.get_navigation_map()
	if map_rid.is_valid():
		NavigationServer3D.map_set_cell_size(map_rid, cs)
		NavigationServer3D.map_set_cell_height(map_rid, ch)

	var async_bake: bool = (opts.get("async_bake", false) == true)
	if geometry_root != null and is_instance_valid(geometry_root) and geometry_root.is_inside_tree():
		var src_data := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(nav_mesh, src_data, geometry_root)
		if async_bake:
			NavigationServer3D.bake_from_source_geometry_data_async(nav_mesh, src_data, func() -> void:
				if is_instance_valid(nav_region) and nav_region.is_inside_tree():
					nav_region.navigation_mesh = nav_mesh
			)
		else:
			NavigationServer3D.bake_from_source_geometry_data(nav_mesh, src_data)
			nav_region.navigation_mesh = nav_mesh
	else:
		push_warning("NavMeshBuilder3D: geometry_root must be in SceneTree before baking.")
		nav_region.navigation_mesh = nav_mesh

	var link_idx := 0
	for d in push_doors:
		if d == null or not is_instance_valid(d) or not (d is Node3D):
			continue
		var door := d as Node3D
		if not door.is_inside_tree():
			continue
		var link := NavigationLink3D.new()
		link.name = "DoorNavLink_%d" % link_idx
		link.bidirectional = true
		link.enter_cost = 0.4
		link.travel_cost = 1.0
		link.start_position = nav_region.to_local(door.to_global(Vector3(0.0, 0.15, -1.65)))
		link.end_position = nav_region.to_local(door.to_global(Vector3(0.0, 0.15, 1.65)))
		nav_region.add_child(link)
		link_idx += 1

	return nav_region


static func get_nav_summary(nav_region: NavigationRegion3D) -> Dictionary:
	if nav_region == null or not is_instance_valid(nav_region):
		return {"polygons": 0, "vertices": 0, "links": 0}
	var poly_count := 0
	var vert_count := 0
	if nav_region.navigation_mesh != null:
		poly_count = nav_region.navigation_mesh.get_polygon_count()
		vert_count = nav_region.navigation_mesh.get_vertices().size()
	var link_count := 0
	for child in nav_region.get_children():
		if child is NavigationLink3D:
			link_count += 1
	return {
		"polygons": poly_count,
		"vertices": vert_count,
		"links": link_count,
	}


static func query_path(nav_region: NavigationRegion3D, from_world: Vector3, to_world: Vector3) -> PackedVector3Array:
	if nav_region == null or not is_instance_valid(nav_region) or not nav_region.is_inside_tree():
		return PackedVector3Array()
	var map_rid: RID = nav_region.get_navigation_map()
	if not map_rid.is_valid():
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(map_rid, from_world, to_world, true)
