class_name Village3DSettlementLayout
extends RefCounted

## Builds the expanded 304m x 304m Medieval Flanders countryside valley
## ("Heverlee-aan-de-Dijle") keeping the intimate village core intact while spreading
## out Church Hill & Graveyard, West Farmstead, Windmill Ridge, South Canal Lock,
## NW Toll-Gate, and SE Woodlot with clean, Z-fighting-free blockout landmarks.

const LAYOUT_JSON_PATH := "res://data/village_poc_layout.json"
const ProceduralMaterialsScript := preload("res://scripts/3d/procedural_materials.gd")
const CORE_SYNC_RADIUS := 19.0
const SPAWN_XZ := Vector2(-3.4, 3.6)

var world_builder
var world_root: Node3D
var loader
var proc_materials
var defer_outer_districts: bool = false
var chunk_cached_outer: bool = false

var _mat_cache: Dictionary = {}
var _layout_root: Node3D = null
var _static_landmarks_root: Node3D = null
var _json_lanterns: Array[Node3D] = []
var _deferred_queue: Array[Dictionary] = []
var _requested_paths: Dictionary = {}
var windmill_sails_pivot: AnimatableBody3D = null
var watermill_wheel_pivot: AnimatableBody3D = null
var moored_boat_north: Node3D = null
var moored_boat_south: Node3D = null


func get_pending_deferred_count() -> int:
	return _deferred_queue.size()


func _should_defer(pos_xz: Vector2, glb_name: String) -> bool:
	if not defer_outer_districts:
		return false
	if not chunk_cached_outer and loader != null and loader._scene_cache.has(glb_name):
		return false
	return pos_xz.distance_to(SPAWN_XZ) > CORE_SYNC_RADIUS


func _attach_glb_instance(parent: Node3D, node: Node3D, spec: Dictionary) -> void:
	if parent == null or not is_instance_valid(parent) or node == null:
		return
	node.name = str(spec.get("name", "Building"))
	node.position = spec["pos"] as Vector3
	node.rotation_degrees = Vector3(0.0, float(spec.get("yaw", 0.0)), 0.0)
	node.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	var col_sz: Vector3 = spec.get("col_size", Vector3.ZERO)
	if col_sz.length_squared() > 0.001:
		var col_off: Vector3 = spec.get("col_offset", Vector3(0.0, col_sz.y * 0.5, 0.0))
		loader.ensure_static_collider(node, col_sz, col_off)
	parent.add_child(node)
	if bool(spec.get("smoke", false)):
		var sp: Vector3 = spec.get("smoke_pos", Vector3(1.4, 6.2, -0.4))
		world_builder._add_chimney_smoke(node, sp)
	var post_cb: Callable = spec.get("post_cb", Callable())
	if post_cb.is_valid():
		post_cb.call(node)


func _queue_or_spawn_glb(parent: Node3D, spec: Dictionary) -> void:
	var glb := str(spec.get("glb", ""))
	var pos: Vector3 = spec["pos"] as Vector3
	var pos_xz := Vector2(pos.x, pos.z)
	if not _should_defer(pos_xz, glb):
		var node: Node3D = loader.instantiate_glb(glb)
		_attach_glb_instance(parent, node, spec)
		return
	var res_path := "res://assets/models/village_poc/" + glb + ".glb"
	if ResourceLoader.exists(res_path) and not _requested_paths.has(res_path):
		ResourceLoader.load_threaded_request(res_path, "PackedScene")
		_requested_paths[res_path] = true
	_deferred_queue.append({
		"parent": parent,
		"spec": spec,
		"glb": glb,
		"res_path": res_path,
		"dist": pos_xz.distance_to(SPAWN_XZ),
	})


func step_deferred_loads(max_per_frame: int = 1, sync_flush: bool = false) -> int:
	if _deferred_queue.is_empty():
		return 0
	var spawned := 0
	var idx := 0
	while idx < _deferred_queue.size() and (sync_flush or spawned < max_per_frame):
		var item: Dictionary = _deferred_queue[idx]
		var parent: Node3D = item["parent"] as Node3D
		if parent == null or not is_instance_valid(parent):
			_deferred_queue.remove_at(idx)
			continue
		var glb := str(item["glb"])
		var res_path := str(item["res_path"])
		var ready_packed: PackedScene = null
		var should_spawn := false
		if loader._scene_cache.has(glb):
			ready_packed = loader._scene_cache[glb] as PackedScene
			should_spawn = true
		elif _requested_paths.has(res_path):
			var st := ResourceLoader.load_threaded_get_status(res_path)
			if st == ResourceLoader.THREAD_LOAD_LOADED or (sync_flush and st == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
				ready_packed = ResourceLoader.load_threaded_get(res_path) as PackedScene
				should_spawn = true
			elif sync_flush or st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				should_spawn = true
		else:
			should_spawn = true
		if should_spawn:
			var node: Node3D = loader.instantiate_packed(glb, ready_packed) if ready_packed != null else loader.instantiate_glb(glb)
			_attach_glb_instance(parent, node, item["spec"] as Dictionary)
			_deferred_queue.remove_at(idx)
			spawned += 1
		else:
			idx += 1
	return spawned


func build_settlement(wb, root: Node3D, asset_loader) -> void:
	world_builder = wb
	world_root = root
	loader = asset_loader
	proc_materials = ProceduralMaterialsScript.new(asset_loader)

	_static_landmarks_root = Node3D.new()
	_static_landmarks_root.name = "SettlementPlaceholders"
	world_root.add_child(_static_landmarks_root)

	_place_core_polished_assets()
	_build_north_green_cross(_static_landmarks_root)
	_build_kerkplein_landmarks(_static_landmarks_root)
	_build_market_landmarks(_static_landmarks_root)
	_build_canal_quay_and_watermill(_static_landmarks_root)
	_build_south_canal_lock(_static_landmarks_root)
	_build_garden_plots(_static_landmarks_root)
	_build_windmill_landmark(_static_landmarks_root)
	_build_farm_and_gate_landmarks(_static_landmarks_root)

	reload_from_json()
	if _deferred_queue.size() > 1:
		_deferred_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))


func _mat_by_name(mname: String) -> Material:
	match mname:
		"limestone": return _mat_limestone()
		"limestone_trim": return _mat_limestone_trim()
		"brick": return _mat_brick()
		"plaster": return _mat_plaster()
		"slate": return _mat_slate()
		"terra": return _mat_terra()
		"thatch": return _mat_thatch()
		"timber": return _mat_timber()
		"timber_dark": return _mat_timber_dark()
		_: return _mat_plaster()


func reload_from_json() -> int:
	if _layout_root != null and is_instance_valid(_layout_root):
		for ln in _json_lanterns:
			if is_instance_valid(ln):
				for ch in ln.get_children():
					if ch is OmniLight3D:
						world_builder.lantern_lights.erase(ch)
		_json_lanterns.clear()
		_layout_root.queue_free()
		_layout_root = null

	_layout_root = Node3D.new()
	_layout_root.name = "LayoutRoot"
	world_root.add_child(_layout_root)

	if not FileAccess.file_exists(LAYOUT_JSON_PATH):
		push_warning("Village3DSettlementLayout: Missing %s" % LAYOUT_JSON_PATH)
		return 0

	var txt := FileAccess.get_file_as_string(LAYOUT_JSON_PATH)
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		push_error("Village3DSettlementLayout: Invalid JSON in %s" % LAYOUT_JSON_PATH)
		return 0
	var data: Dictionary = parsed
	var count := 0

	# Buildings: 1-line "glb" field swaps any placeholder with a polished Blender GLB!
	for b in data.get("buildings", []):
		var bid := str(b.get("id", "Building"))
		var glb := str(b.get("glb", ""))
		var p_arr: Array = b.get("pos", [0.0, 0.0])
		var px := float(p_arr[0])
		var pz := float(p_arr[1])
		var yaw := float(b.get("yaw", 0.0))
		var py := _y(px, pz)
		if not glb.is_empty():
			var col_sz := Vector3.ZERO
			var cs_arr: Array = b.get("col_size", [])
			if cs_arr.size() == 3:
				col_sz = Vector3(float(cs_arr[0]), float(cs_arr[1]), float(cs_arr[2]))
			var sp_arr: Array = b.get("smoke_pos", [1.4, 6.2, -0.4])
			_queue_or_spawn_glb(_layout_root, {
				"glb": glb,
				"name": bid,
				"pos": Vector3(px, py, pz),
				"yaw": yaw,
				"scale": float(b.get("scale", 1.0)),
				"col_size": col_sz,
				"smoke": bool(b.get("smoke", false)),
				"smoke_pos": Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2])),
			})
		else:
			var sz_arr: Array = b.get("size", [6.0, 4.0, 5.0])
			_add_placeholder_building(
				_layout_root,
				bid,
				Vector2(px, pz),
				yaw,
				Vector3(float(sz_arr[0]), float(sz_arr[1]), float(sz_arr[2])),
				_mat_by_name(str(b.get("wall_mat", "plaster"))),
				_mat_by_name(str(b.get("roof_mat", "terra"))),
				float(b.get("ridge_h", 3.0)),
				float(b.get("plinth_embed", 1.0)),
				bool(b.get("door_front", true)),
				bool(b.get("stepped_gable", false)),
				bool(b.get("smoke", false)),
			)
		count += 1

	for fc in data.get("fences", []):
		var p0: Array = fc["p0"]
		var p1: Array = fc["p1"]
		_add_fence_run(
			_layout_root,
			Vector2(float(p0[0]), float(p0[1])),
			Vector2(float(p1[0]), float(p1[1])),
			int(fc.get("posts", 4)),
			bool(fc.get("skip_start", false)),
			bool(fc.get("skip_end", false)),
		)

	var t_l0 := Time.get_ticks_msec()
	var tree_stats: Dictionary = world_builder.tree_generator.spawn_valley_trees_and_bushes(_layout_root, data, self)
	var t_l1 := Time.get_ticks_msec()
	world_builder.foliage_system.build_groundcover(world_root, self, data, tree_stats.get("tree_positions", []))
	var t_l2 := Time.get_ticks_msec()
	print("VILLAGE3D_LAYOUT_TIMING: trees=%dms foliage=%dms" % [t_l1 - t_l0, t_l2 - t_l1])

	for lt in data.get("lanterns", []):
		var lx := float(lt[0])
		var lz := float(lt[1])
		var lyaw := float(lt[2])
		var post: Node3D = loader.instantiate_glb("lantern_post")
		post.position = Vector3(lx, _y(lx, lz), lz)
		post.rotation_degrees = Vector3(0.0, lyaw, 0.0)
		loader.ensure_static_collider(post, Vector3(0.45, 3.2, 0.45), Vector3(0.0, 1.6, 0.0))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.36)
		light.light_energy = 1.25
		light.omni_range = 10.5
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.position = Vector3(0.0, 2.90, -0.72)
		post.add_child(light)
		_layout_root.add_child(post)
		world_builder.lantern_lights.append(light)
		_json_lanterns.append(post)

	if world_builder.world_env != null:
		world_builder.set_time_mood(world_builder.current_mood)
	return count


func _y(x: float, z: float) -> float:
	return world_builder.sample_ground_y(x, z)


func _mat(key: String, col: Color, rough: float = 0.86, metal: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	_mat_cache[key] = m
	return m


func _pbr_mat(mat_name: String) -> StandardMaterial3D:
	if proc_materials == null:
		proc_materials = ProceduralMaterialsScript.new(loader)
	return proc_materials.get_material(mat_name)


func _mat_limestone() -> StandardMaterial3D:
	return _pbr_mat("limestone")

func _mat_limestone_trim() -> StandardMaterial3D:
	return _pbr_mat("limestone_trim")

func _mat_brick() -> StandardMaterial3D:
	return _pbr_mat("brick")

func _mat_plaster() -> StandardMaterial3D:
	return _pbr_mat("plaster")

func _mat_slate() -> StandardMaterial3D:
	return _pbr_mat("slate")

func _mat_terra() -> StandardMaterial3D:
	return _pbr_mat("terra")

func _mat_thatch() -> StandardMaterial3D:
	return _pbr_mat("thatch")

func _mat_timber() -> StandardMaterial3D:
	return _pbr_mat("timber")

func _mat_timber_dark() -> StandardMaterial3D:
	return _pbr_mat("timber_dark")

func _mat_door() -> StandardMaterial3D:
	return _pbr_mat("door")

func _mat_window() -> StandardMaterial3D:
	return _pbr_mat("window")

func _mat_sail() -> StandardMaterial3D:
	return _pbr_mat("sail")

func _mat_soil() -> StandardMaterial3D:
	return _pbr_mat("soil")


func _add_box(parent: Node3D, bname: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_col: bool = false, cast_sh: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = bname
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if with_col:
		var sb := StaticBody3D.new()
		sb.position = pos
		sb.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


func _add_box_col_to_body(body: PhysicsBody3D, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)
	return cs


func _add_cyl_col_to_body(body: PhysicsBody3D, r_top: float, r_bot: float, height: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = maxf(r_top, r_bot)
	cy.height = height
	cs.shape = cy
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)
	return cs


func _add_cyl(parent: Node3D, cname: String, r_top: float, r_bot: float, height: float, segs: int, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_col: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = cname
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if with_col:
		var sb := StaticBody3D.new()
		sb.position = pos
		sb.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = maxf(r_top, r_bot)
		cy.height = height
		cs.shape = cy
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


func _add_pitched_roof(parent: Node3D, w: float, d: float, eave_y: float, ridge_h: float, mat_roof: Material, overhang: float = 0.45, mat_gable: Material = null) -> void:
	# Clean triangular-gable roof prism built from 2 tilted slabs + recessed ridge cap + solid triangular gable end-walls
	var half_d := d * 0.5
	var slope_len := sqrt(half_d * half_d + ridge_h * ridge_h) + overhang
	var ang := rad_to_deg(atan2(ridge_h, half_d))
	var rw := w + overhang * 2.0
	var thick := 0.24
	for side in [-1.0, 1.0]:
		var yc: float = eave_y + ridge_h * 0.5 + 0.08
		var zc: float = float(side) * (half_d * 0.5 + overhang * 0.25)
		var rw_side: float = rw + (0.04 if side > 0.0 else 0.0)
		var th_side: float = thick + (0.02 if side > 0.0 else 0.0)
		_add_box(parent, "RoofSlope", Vector3(rw_side, th_side, slope_len), Vector3(0.0, yc, zc), mat_roof, Vector3(float(side) * ang, 0.0, 0.0), true)
	_add_box(parent, "RoofRidge", Vector3(rw + 0.14, 0.24, 0.30), Vector3(0.0, eave_y + ridge_h + 0.22, 0.0), mat_roof, Vector3.ZERO, true)
	if mat_gable != null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hw := w * 0.5
		var p_top := ridge_h + 0.02
		# West gable (-X) with meter-scaled UVs
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(-hw, eave_y, -half_d))
		st.set_uv(Vector2(half_d, p_top))
		st.add_vertex(Vector3(-hw, eave_y + p_top, 0.0))
		st.set_uv(Vector2(d, 0.0))
		st.add_vertex(Vector3(-hw, eave_y, half_d))
		# East gable (+X) with meter-scaled UVs
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(hw, eave_y, half_d))
		st.set_uv(Vector2(half_d, p_top))
		st.add_vertex(Vector3(hw, eave_y + p_top, 0.0))
		st.set_uv(Vector2(d, 0.0))
		st.add_vertex(Vector3(hw, eave_y, -half_d))
		st.generate_normals()
		st.generate_tangents()
		var gmi := MeshInstance3D.new()
		gmi.name = "GableEnds"
		gmi.mesh = st.commit()
		gmi.material_override = mat_gable
		parent.add_child(gmi)


func _add_placeholder_building(
	parent: Node3D,
	bname: String,
	pos_xz: Vector2,
	yaw_deg: float,
	size: Vector3,
	mat_wall: Material,
	mat_roof: Material,
	ridge_h: float,
	plinth_embed: float = 1.0,
	door_front: bool = true,
	stepped_gable: bool = false,
	add_smoke: bool = false,
) -> Node3D:
	var node := Node3D.new()
	node.name = bname
	var gy := _y(pos_xz.x, pos_xz.y)
	node.position = Vector3(pos_xz.x, gy, pos_xz.y)
	node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(node)

	# Deep foundation plinth embedding >=1m below grade so sloped hills never expose floating corners
	var plinth_h := plinth_embed + 0.45
	_add_box(node, "Plinth", Vector3(size.x + 0.24, plinth_h, size.z + 0.24), Vector3(0.0, 0.45 - plinth_h * 0.5, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)
	# Main wall mass starting cleanly above plinth top (y = 0.45)
	_add_box(node, "Walls", size, Vector3(0.0, 0.45 + size.y * 0.5, 0.0), mat_wall, Vector3.ZERO, true)
	var eave_y := 0.45 + size.y
	# Stepped gable shoulders on ends if requested (explicit non-overlapping stacking!)
	if stepped_gable:
		var steps := 4
		var sh := ridge_h / float(steps)
		for sx in [-1.0, 1.0]:
			var gx: float = float(sx) * (size.x * 0.5 + 0.14)
			for i in range(steps):
				var frac := 1.0 - float(i) / float(steps)
				var sd := maxf(0.9, size.z * frac)
				_add_box(node, "GableStep", Vector3(0.28, sh - 0.02, sd), Vector3(gx, eave_y + sh * (i + 0.5), 0.0), mat_wall, Vector3.ZERO, true)
				_add_box(node, "GableCap", Vector3(0.36, 0.08, sd + 0.16), Vector3(gx, eave_y + sh * (i + 1) + 0.04, 0.0), _mat_limestone_trim())
	_add_pitched_roof(node, size.x, size.z, eave_y, ridge_h, mat_roof, 0.45, mat_wall)

	# Recessed/proud door & windows offset cleanly by 0.08m in front of wall face (ZERO vertical Z-fighting!)
	if door_front:
		var dz := size.z * 0.5 + 0.08
		_add_box(node, "DoorLeaf", Vector3(1.18, 2.15, 0.12), Vector3(0.0, 1.54, dz), _mat_door())
		_add_box(node, "DoorLintel", Vector3(1.52, 0.22, 0.20), Vector3(0.0, 2.74, dz + 0.03), _mat_limestone_trim())
		_add_box(node, "DoorStep", Vector3(1.65, 0.44, 0.62), Vector3(0.0, 0.22, size.z * 0.5 + 0.36), _mat_limestone_trim(), Vector3.ZERO, true)
		# Flanking warm glowing placeholder windows
		var w_off := minf(size.x * 0.32, 2.4)
		if w_off > 1.3:
			for wx in [-w_off, w_off]:
				_add_box(node, "Win", Vector3(0.95, 1.05, 0.08), Vector3(wx, 1.95, dz), _mat_window())
				_add_box(node, "WinSill", Vector3(1.15, 0.12, 0.18), Vector3(wx, 1.36, dz + 0.04), _mat_limestone_trim())

	if add_smoke:
		_add_box(node, "Chimney", Vector3(0.76, 1.8, 0.76), Vector3(size.x * 0.28, eave_y + ridge_h * 0.65 + 0.9, -size.z * 0.15), _mat_brick(), Vector3.ZERO, true)
		world_builder._add_chimney_smoke(node, Vector3(size.x * 0.28, eave_y + ridge_h * 0.65 + 1.85, -size.z * 0.15))

	return node


func _add_fence_run(parent: Node3D, p0: Vector2, p1: Vector2, posts: int = 4, skip_start: bool = false, skip_end: bool = false) -> void:
	var m := _mat_timber()
	var total := p0.distance_to(p1)
	if total < 0.5:
		return
	var dir := (p1 - p0).normalized()
	var yaw := rad_to_deg(atan2(dir.x, dir.y))
	for i in range(posts + 1):
		if skip_start and i == 0:
			continue
		if skip_end and i == posts:
			continue
		var t := float(i) / float(posts)
		var px := lerpf(p0.x, p1.x, t)
		var pz := lerpf(p0.y, p1.y, t)
		_add_box(parent, "FencePost", Vector3(0.14, 1.15, 0.14), Vector3(px, _y(px, pz) + 0.52, pz), m, Vector3.ZERO, true)
	for i in range(posts):
		var t0 := float(i) / float(posts)
		var t1 := float(i + 1) / float(posts)
		var tm := (t0 + t1) * 0.5
		var mx := lerpf(p0.x, p1.x, tm)
		var mz := lerpf(p0.y, p1.y, tm)
		var seg_len := (total / float(posts)) - 0.16
		var my := _y(mx, mz)
		for ry in [0.42, 0.84]:
			_add_box(parent, "FenceRail", Vector3(0.07, 0.10, seg_len), Vector3(mx, my + ry, mz), m, Vector3(0.0, yaw, 0.0))
		# One solid span collider covering both rails so actors cannot slip between posts (and can vault/mantle over!).
		var sb := StaticBody3D.new()
		sb.position = Vector3(mx, my + 0.52, mz)
		sb.rotation_degrees = Vector3(0.0, yaw, 0.0)
		_add_box_col_to_body(sb, Vector3(0.14, 0.92, seg_len + 0.06), Vector3.ZERO)
		parent.add_child(sb)


func _place_core_polished_assets() -> void:
	# Centerpiece Market Square Well
	world_builder._place_static("village_stone_well", Vector3(0.0, 0.0, 0.0), 15.0, 1.0, Vector3(1.8, 2.8, 1.8))

	# "De Gouden Gans" Tavern (NW corner, facing SE into Marktplein)
	var tavern: Node3D = world_builder._place_static("village_tavern", Vector3(-11.2, 0.0, -10.8), 46.0, 1.0, Vector3(9.6, 5.8, 6.4))
	world_builder._add_chimney_smoke(tavern, Vector3(2.8, 6.8, -0.5))
	world_builder._place_static("tavern_table_bench", Vector3(-5.8, 0.0, -9.2), 46.0, 0.95, Vector3(2.0, 0.9, 1.7))

	# Smithy Workshop (SW corner, facing NE into Marktplein)
	var smithy: Node3D = world_builder._place_static("smithy_workshop", Vector3(-11.5, 0.0, 11.0), 134.0, 1.0, Vector3(6.6, 3.2, 5.0))
	var forge := OmniLight3D.new()
	forge.light_color = Color(1.0, 0.44, 0.14)
	forge.light_energy = 2.4
	forge.omni_range = 8.5
	forge.position = Vector3(-1.5, 1.65, 0.9)
	smithy.add_child(forge)
	world_builder.forge_light = forge
	world_builder._add_chimney_smoke(smithy, Vector3(-1.5, 4.4, -0.8))
	var sm_forge := _get_sound_manager()
	if sm_forge != null:
		sm_forge.spawn_spatial_loop_3d("amb_loop_forge_3d", smithy, Vector3(-1.5, 1.55, 0.95), -6.5, 16.5, 3.0, "Ambience")

	var embers := CPUParticles3D.new()
	embers.position = Vector3(-1.5, 1.55, 1.0)
	embers.amount = 18
	embers.lifetime = 1.4
	embers.direction = Vector3(0.0, 1.0, 0.0)
	embers.spread = 22.0
	embers.initial_velocity_min = 0.8
	embers.initial_velocity_max = 1.8
	embers.gravity = Vector3(0.0, 0.25, 0.0)
	embers.scale_amount_min = 0.04
	embers.scale_amount_max = 0.09
	var ep_mesh := BoxMesh.new()
	ep_mesh.size = Vector3(0.06, 0.06, 0.06)
	var ep_mat := StandardMaterial3D.new()
	ep_mat.albedo_color = Color(1.0, 0.55, 0.12)
	ep_mat.emission_enabled = true
	ep_mat.emission = Color(1.0, 0.45, 0.08)
	ep_mat.emission_energy_multiplier = 3.5
	ep_mesh.material = ep_mat
	embers.mesh = ep_mesh
	smithy.add_child(embers)

	# Core Flemish Cottages around the Square
	var cot_n: Node3D = world_builder._place_static("flemish_cottage_a", Vector3(6.2, 0.0, -11.5), -28.0, 1.0, Vector3(6.2, 5.4, 5.2))
	world_builder._add_chimney_smoke(cot_n, Vector3(1.6, 6.2, -0.4))
	world_builder._place_static("flemish_cottage_b", Vector3(5.8, 0.0, 11.2), -153.0, 1.0, Vector3(6.5, 5.6, 5.2))

	# Arched Stone Canal Bridge at Z = 0
	world_builder._place_static("stone_canal_bridge", Vector3(16.0, 0.0, 0.0), 0.0, 1.0, Vector3(7.2, 1.2, 4.2))

	# Two moored bobbing rowboats with solid hull colliders
	world_builder.moored_boat = world_builder._place_static("wooden_rowboat", Vector3(14.3, -0.455, 7.6), 14.0, 1.08, Vector3(1.55, 0.58, 3.65))
	moored_boat_north = world_builder._place_static("wooden_rowboat", Vector3(17.7, -0.455, -12.8), -168.0, 1.04, Vector3(1.55, 0.58, 3.65))

	# Market Stalls, Cart & Festival Bunting
	world_builder._place_static("market_stall", Vector3(-3.2, 0.0, 6.2), 162.0, 1.0, Vector3(3.2, 2.5, 1.2))
	world_builder._place_static("market_stall", Vector3(4.2, 0.0, -5.8), -32.0, 1.0, Vector3(3.2, 2.5, 1.2))
	world_builder._place_static("market_stall", Vector3(-6.2, 0.0, 0.8), 86.0, 1.0, Vector3(3.2, 2.5, 1.2))
	world_builder._place_static("wooden_horse_cart", Vector3(6.2, 0.0, 3.6), 52.0, 1.0, Vector3(1.8, 1.6, 3.0))
	world_builder._place_static("wooden_horse_cart", Vector3(11.8, 0.0, 15.8), 10.0, 1.0, Vector3(1.8, 1.6, 3.0))
	world_builder._place_static("bunting_garland", Vector3(-2.6, 4.65, -10.8), 4.0, 1.05)
	world_builder._place_static("bunting_garland", Vector3(-16.2, 4.45, -7.2), -56.0, 0.95)


func _build_north_green_cross(parent: Node3D) -> void:
	# North Village Green (Lindeplein) stone market cross framing the north end of Kerkstraat
	var green := Node3D.new()
	green.name = "NorthVillageGreenCross"
	var gx := -2.0
	var gz := -45.5
	var gy := _y(gx, gz)
	green.position = Vector3(gx, gy, gz)
	parent.add_child(green)

	# 3-tier strictly shrinking limestone steps (zero coplanar faces)
	_add_box(green, "CrossStep1", Vector3(2.8, 0.55, 2.8), Vector3(0.0, 0.025, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(green, "CrossStep2", Vector3(2.0, 0.28, 2.0), Vector3(0.0, 0.44, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(green, "CrossStep3", Vector3(1.3, 0.26, 1.3), Vector3(0.0, 0.71, 0.0), _mat_limestone(), Vector3.ZERO, true)
	_add_box(green, "CrossShaft", Vector3(0.36, 3.4, 0.36), Vector3(0.0, 2.54, 0.0), _mat_limestone(), Vector3.ZERO, true)
	# Crossbar thinner in Z than shaft so zero coplanar vertical faces
	_add_box(green, "CrossArm", Vector3(1.35, 0.30, 0.28), Vector3(0.0, 3.55, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)

	# Two flanking timber resting benches facing the green
	for bx in [-4.2, 4.2]:
		var by := _y(gx + bx, gz + 1.5)
		var bench := Node3D.new()
		bench.position = Vector3(gx + bx, by, gz + 1.5)
		bench.rotation_degrees = Vector3(0.0, -90.0 if bx > 0.0 else 90.0, 0.0)
		parent.add_child(bench)
		_add_box(bench, "BenchSeat", Vector3(1.9, 0.12, 0.48), Vector3(0.0, 0.48, 0.0), _mat_timber(), Vector3.ZERO, true)
		_add_box(bench, "BenchLegL", Vector3(0.16, 0.44, 0.40), Vector3(-0.72, 0.20, 0.0), _mat_timber_dark(), Vector3.ZERO, true)
		_add_box(bench, "BenchLegR", Vector3(0.16, 0.44, 0.40), Vector3(0.72, 0.20, 0.0), _mat_timber_dark(), Vector3.ZERO, true)


func _build_kerkplein_landmarks(parent: Node3D) -> void:
	# St. Martin Parish Church & 29m Belfry Spire atop elevated Church Hill (Kerkberg, y=+6.50m)
	var cx := -16.0
	var cz := -117.0
	var cy := _y(cx, cz)
	_queue_or_spawn_glb(parent, {
		"glb": "parish_church",
		"name": "Hero_ParishChurch",
		"pos": Vector3(cx, cy, cz),
		"col_size": Vector3(23.6, 12.0, 11.4),
		"col_offset": Vector3(2.1, 6.0, 0.0),
	})

	# Walled Hilltop Graveyard perimeter (X in [-33..+1], Z in [-126..-97], south gate opening at X=-16)
	var wall_y_n := _y(-16.0, -126.0)
	_add_box(parent, "GraveWallN", Vector3(33.1, 2.2, 0.58), Vector3(-16.0, wall_y_n + 0.25, -126.0), _mat_limestone_trim(), Vector3.ZERO, true)
	var wall_y_w := _y(-33.0, -111.5)
	_add_box(parent, "GraveWallW", Vector3(0.58, 2.2, 28.1), Vector3(-33.0, wall_y_w + 0.25, -111.5), _mat_limestone_trim(), Vector3.ZERO, true)
	var wall_y_e := _y(1.0, -111.5)
	_add_box(parent, "GraveWallE", Vector3(0.58, 2.2, 28.1), Vector3(1.0, wall_y_e + 0.25, -111.5), _mat_limestone_trim(), Vector3.ZERO, true)
	# South wall segments flanking 4.2m lychgate opening (X in [-18.1 .. -13.9])
	_add_box(parent, "GraveWallSW", Vector3(14.0, 2.2, 0.58), Vector3(-25.55, _y(-25.55, -97.0) + 0.25, -97.0), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(parent, "GraveWallSE", Vector3(14.0, 2.2, 0.58), Vector3(-6.45, _y(-6.45, -97.0) + 0.25, -97.0), _mat_limestone_trim(), Vector3.ZERO, true)
	# Corner & gate stone piers (thicker & taller than walls so ZERO coplanar faces!)
	for pier in [Vector2(-33.0, -126.0), Vector2(1.0, -126.0), Vector2(-33.0, -97.0), Vector2(1.0, -97.0), Vector2(-18.2, -97.0), Vector2(-13.8, -97.0)]:
		_add_box(parent, "GravePier", Vector3(0.90, 2.55, 0.90), Vector3(pier.x, _y(pier.x, pier.y) + 0.42, pier.y), _mat_limestone(), Vector3.ZERO, true)

	# Timber-and-Slate Lychgate arch at south graveyard entrance
	_queue_or_spawn_glb(parent, {
		"glb": "church_lychgate",
		"name": "ChurchyardLychgate",
		"pos": Vector3(-16.0, _y(-16.0, -97.0), -97.0),
	})

	# Weathered limestone gravestones & stone crosses in staggered rows
	var rng := RandomNumberGenerator.new()
	rng.seed = 77131
	var stone_spots: Array[Vector2] = []
	for gz_row in [-109.2, -106.2, -103.2, -100.4]:
		for gx_col in [-28.5, -25.4, -22.4, -19.6]:
			stone_spots.append(Vector2(gx_col + rng.randf_range(-0.35, 0.35), gz_row + rng.randf_range(-0.25, 0.25)))
		for gx_col in [-12.4, -9.4, -6.2, -3.2]:
			stone_spots.append(Vector2(gx_col + rng.randf_range(-0.35, 0.35), gz_row + rng.randf_range(-0.25, 0.25)))
	# Additional quiet markers east of the chancel apse
	for ep in [Vector2(-1.8, -114.5), Vector2(-1.8, -117.5), Vector2(-1.8, -120.5), Vector2(-4.5, -122.0)]:
		stone_spots.append(ep)

	for idx in range(stone_spots.size()):
		var sp := stone_spots[idx]
		var gy := _y(sp.x, sp.y)
		var gnode := Node3D.new()
		gnode.position = Vector3(sp.x, gy, sp.y)
		gnode.rotation_degrees = Vector3(rng.randf_range(-4.0, 4.0), rng.randf_range(-8.0, 8.0), rng.randf_range(-4.5, 4.5))
		parent.add_child(gnode)
		var mat_g := _mat_limestone() if idx % 2 == 0 else _mat_limestone_trim()
		if idx % 3 == 0:
			# Stone cross (shaft deeper in Z than crossbar -> zero coplanar faces)
			_add_box(gnode, "GraveBase", Vector3(0.62, 0.50, 0.42), Vector3(0.0, -0.08, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)
			_add_box(gnode, "CrossVert", Vector3(0.20, 1.15, 0.20), Vector3(0.0, 0.72, 0.0), mat_g, Vector3.ZERO, true)
			_add_box(gnode, "CrossHorz", Vector3(0.68, 0.18, 0.15), Vector3(0.0, 0.96, 0.0), mat_g, Vector3.ZERO, true)
		else:
			# Beveled upright headstone slab
			var h_slab := rng.randf_range(0.78, 1.18)
			_add_box(gnode, "HeadBase", Vector3(0.68, 0.48, 0.34), Vector3(0.0, -0.10, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)
			_add_box(gnode, "HeadSlab", Vector3(0.56, h_slab, 0.18), Vector3(0.0, 0.14 + h_slab * 0.5, 0.0), mat_g, Vector3.ZERO, true)

	# Weathered stone chest tomb in the west churchyard
	var tomb_y := _y(-27.0, -110.5)
	_add_box(parent, "ChestTombBase", Vector3(2.4, 0.95, 1.3), Vector3(-27.0, tomb_y + 0.12, -110.5), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(parent, "ChestTombLid", Vector3(2.65, 0.22, 1.52), Vector3(-27.0, tomb_y + 0.70, -110.5), _mat_limestone(), Vector3.ZERO, true)


func _build_market_landmarks(parent: Node3D) -> void:
	# 2. Guildhall / Bailiff's House (Schepenhuis) facing east across Marktplein
	var gh: Node3D = loader.instantiate_glb("guildhall_bailiff")
	gh.name = "Hero_Guildhall"
	gh.position = Vector3(-18.0, _y(-18.0, 1.5), 1.5)
	gh.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	loader.ensure_static_collider(gh, Vector3(9.8, 6.4, 6.4), Vector3(0.0, 3.2, 0.0))
	parent.add_child(gh)

	# Town Pillory on the Guildhall cobble apron
	_add_box(parent, "Placeholder_PilloryBase", Vector3(2.2, 0.35, 2.2), Vector3(-12.2, 0.175, 1.4), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(parent, "Placeholder_PilloryPost", Vector3(0.24, 1.8, 0.24), Vector3(-12.2, 1.25, 1.4), _mat_timber_dark(), Vector3.ZERO, true)
	_add_box(parent, "Placeholder_PilloryBoard", Vector3(0.16, 0.42, 1.3), Vector3(-12.2, 1.62, 1.4), _mat_timber(), Vector3.ZERO, true)


func _build_canal_quay_and_watermill(parent: Node3D) -> void:
	# 4. Quay Warehouse & Timber Hoist Crane (West Quay facing canal)
	_queue_or_spawn_glb(parent, {
		"glb": "quay_warehouse_crane",
		"name": "Hero_QuayWarehouse",
		"pos": Vector3(7.2, _y(7.2, 22.5), 22.5),
		"yaw": 90.0,
		"col_size": Vector3(9.6, 6.4, 6.2),
	})

	# 15. Timber Canal Footbridge at Z = +23.5 raised with clear +0.91m swim headroom underneath & bank ramps!
	var fbridge := Node3D.new()
	fbridge.name = "Placeholder_TimberFootbridge"
	fbridge.position = Vector3(16.0, 0.0, 23.5)
	parent.add_child(fbridge)
	_add_box(fbridge, "Deck", Vector3(5.4, 0.22, 2.6), Vector3(0.0, 0.56, 0.0), _mat_timber(), Vector3.ZERO, true)
	for side in [-1.0, 1.0]:
		var sx: float = float(side)
		# Sloped timber ramps connecting raised deck (x=±2.7, y=0.56) smoothly to towpath (x=±4.3, y=0.02)
		_add_box(fbridge, "ApproachRamp", Vector3(1.85, 0.20, 2.52), Vector3(sx * 3.45, 0.30, 0.0), _mat_timber(), Vector3(0.0, 0.0, -sx * 18.0), true)
	for sz in [-1.22, 1.22]:
		_add_box(fbridge, "RailTop", Vector3(5.4, 0.12, 0.14), Vector3(0.0, 1.54, sz), _mat_timber_dark(), Vector3.ZERO, true)
		for px in [-2.5, -1.25, 0.0, 1.25, 2.5]:
			_add_box(fbridge, "RailPost", Vector3(0.14, 0.92, 0.14), Vector3(px, 1.04, sz), _mat_timber_dark(), Vector3.ZERO, true)

	# 5. Canal Watermill (East Canal Bank at (+22.6, y, +33.5)) with rotating COLLIDING wooden wheel!
	_queue_or_spawn_glb(parent, {
		"glb": "canal_watermill",
		"name": "Hero_Watermill",
		"pos": Vector3(22.6, _y(22.6, 33.5), 33.5),
		"yaw": -90.0,
		"col_size": Vector3(8.6, 5.6, 5.8),
		"smoke": true,
		"smoke_pos": Vector3(2.8, 10.6, 0.35),
		"post_cb": Callable(self, "_attach_watermill_wheel"),
	})


func _attach_watermill_wheel(wm: Node3D) -> void:
	watermill_wheel_pivot = AnimatableBody3D.new()
	watermill_wheel_pivot.name = "WatermillWheelPivot"
	watermill_wheel_pivot.sync_to_physics = true
	watermill_wheel_pivot.position = Vector3(0.0, 0.65, 3.45)
	wm.add_child(watermill_wheel_pivot)
	_add_cyl(watermill_wheel_pivot, "WheelAxle", 0.22, 0.22, 1.2, 10, Vector3.ZERO, _mat_timber_dark(), Vector3(90.0, 0.0, 0.0))
	_add_cyl_col_to_body(watermill_wheel_pivot, 0.22, 0.22, 1.2, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	var spoke_depths := [0.54, 0.48, 0.42, 0.36]
	for i in range(4):
		var ang := i * 45.0
		var s_size := Vector3(3.65, 0.16, spoke_depths[i])
		_add_box(watermill_wheel_pivot, "Spoke_%d" % i, s_size, Vector3.ZERO, _mat_timber(), Vector3(0.0, 0.0, ang))
		_add_box_col_to_body(watermill_wheel_pivot, s_size, Vector3.ZERO, Vector3(0.0, 0.0, ang))
	for i in range(8):
		var ang_deg := i * 45.0
		var a := deg_to_rad(ang_deg)
		var bpos := Vector3(cos(a) * 1.85, sin(a) * 1.85, 0.0)
		var b_size := Vector3(0.45, 0.14, 0.64)
		_add_box(watermill_wheel_pivot, "Bucket_%d" % i, b_size, bpos, _mat_timber_dark(), Vector3(0.0, 0.0, ang_deg))
		_add_box_col_to_body(watermill_wheel_pivot, b_size, bpos, Vector3(0.0, 0.0, ang_deg))
	# Twin circular dark-oak outer wheel rims framing the buckets
	for rz_idx in range(2):
		var rz: float = -0.24 if rz_idx == 0 else 0.24
		var rim_mi := MeshInstance3D.new()
		rim_mi.name = "WheelRim_%d" % rz_idx
		var torus := TorusMesh.new()
		torus.inner_radius = 1.62
		torus.outer_radius = 1.84
		torus.rings = 24
		torus.ring_segments = 10
		rim_mi.mesh = torus
		rim_mi.material_override = _mat_timber_dark()
		rim_mi.position = Vector3(0.0, 0.0, rz)
		rim_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		watermill_wheel_pivot.add_child(rim_mi)
	var sm_wm := _get_sound_manager()
	if sm_wm != null:
		sm_wm.spawn_spatial_loop_3d("amb_loop_watermill_3d", wm, Vector3(0.0, 0.25, 3.45), -5.0, 26.0, 4.2, "Ambience")


func _build_south_canal_lock(parent: Node3D) -> void:
	# South Canal Lock Gate & Footbridge at Z = +90.0
	var lock := Node3D.new()
	lock.name = "Placeholder_SouthCanalLock"
	lock.position = Vector3(16.0, 0.0, 90.0)
	parent.add_child(lock)

	# Walkable timber lock bridge deck
	_add_box(lock, "LockDeck", Vector3(7.9, 0.24, 2.8), Vector3(0.0, 0.28, 0.0), _mat_timber(), Vector3.ZERO, true)
	for sz in [-1.30, 1.30]:
		_add_box(lock, "LockRailTop", Vector3(7.9, 0.12, 0.14), Vector3(0.0, 1.24, sz), _mat_timber_dark(), Vector3.ZERO, true)
		for px in [-3.4, -1.7, 0.0, 1.7, 3.4]:
			_add_box(lock, "LockPost", Vector3(0.14, 0.92, 0.14), Vector3(px, 0.74, sz), _mat_timber_dark(), Vector3.ZERO, true)

	# Mitered twin oak lock gates underneath south edge (distinct Y/height per leaf so zero coplanar tops!)
	for side in [-1.0, 1.0]:
		var gx: float = float(side) * 1.65
		var gy_off: float = 0.04 if side > 0.0 else 0.0
		_add_box(lock, "LockGateLeaf", Vector3(3.45, 1.6, 0.22), Vector3(gx, -0.58 + gy_off, 1.95), _mat_timber_dark(), Vector3(0.0, float(side) * -18.0, 0.0), true)
		_add_box(lock, "LockBeam", Vector3(3.55, 0.22, 0.30), Vector3(gx, 0.16 + gy_off, 1.95), _mat_timber(), Vector3(0.0, float(side) * -18.0, 0.0), true)

	# 3rd bobbing rowboat/barge moored just south of the lock with solid hull collider
	moored_boat_south = world_builder._place_static("wooden_rowboat", Vector3(14.4, -0.455, 99.5), 16.0, 1.12, Vector3(1.55, 0.58, 3.65))
	var sm_lock := _get_sound_manager()
	if sm_lock != null:
		sm_lock.spawn_spatial_loop_3d("amb_loop_canal_lap_3d", lock, Vector3(0.0, -0.25, 0.0), -8.5, 20.0, 3.6, "Ambience")


func _build_garden_plots(parent: Node3D) -> void:
	# Fenced kitchen garden tilled plots in East Hamlet (fences come from village_poc_layout.json!)
	_add_box(parent, "GardenPlotE1", Vector3(6.2, 0.14, 4.4), Vector3(34.5, _y(34.5, -14.0) + 0.05, -14.0), _mat_soil())
	_add_box(parent, "GardenPlotE2", Vector3(5.8, 0.14, 4.2), Vector3(35.0, _y(35.0, -7.8) + 0.05, -7.8), _mat_soil())


func _build_windmill_landmark(parent: Node3D) -> void:
	# Iconic Hilltop Flemish Post-Windmill (Standaardmolen) atop +8.5m eastern Molenberg ridge!
	var wx := 112.0
	var wz := -24.0
	_queue_or_spawn_glb(parent, {
		"glb": "post_windmill",
		"name": "Hero_PostWindmill",
		"pos": Vector3(wx, _y(wx, wz), wz),
		"yaw": -68.0,
		"col_size": Vector3(5.2, 10.8, 6.0),
		"post_cb": Callable(self, "_attach_windmill_sails"),
	})


func _attach_windmill_sails(mill: Node3D) -> void:
	windmill_sails_pivot = AnimatableBody3D.new()
	windmill_sails_pivot.name = "WindmillSailsPivot"
	windmill_sails_pivot.sync_to_physics = true
	windmill_sails_pivot.position = Vector3(0.0, 9.4, 3.45)
	mill.add_child(windmill_sails_pivot)
	_add_cyl(windmill_sails_pivot, "Hub", 0.38, 0.38, 0.9, 10, Vector3.ZERO, _mat_timber_dark(), Vector3(90.0, 0.0, 0.0))
	_add_cyl_col_to_body(windmill_sails_pivot, 0.38, 0.38, 0.9, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	for i in range(4):
		var arm_deg := i * 90.0 + 22.0
		var arm_rad := deg_to_rad(arm_deg)
		var arm := Node3D.new()
		arm.rotation_degrees = Vector3(0.0, 0.0, arm_deg)
		windmill_sails_pivot.add_child(arm)
		var z_off: float = float(i) * 0.045
		var spar_local := Vector3(0.0, 3.8, z_off)
		var cloth_local := Vector3(0.68, 4.1, z_off + 0.11)
		_add_box(arm, "Spar", Vector3(0.18, 7.6, 0.16), spar_local, _mat_timber_dark())
		_add_box(arm, "SailCloth", Vector3(1.18, 5.8, 0.06), cloth_local, _mat_sail())
		# Authentic Flemish wooden sail lattice (outer rail + 8 cross-bars heklatten, offset cleanly forward of cloth!)
		_add_box(arm, "SailRailOuter", Vector3(0.08, 5.9, 0.08), Vector3(1.26, 4.1, z_off + 0.16), _mat_timber_dark())
		for li in range(8):
			var ly: float = 1.45 + float(li) * 0.76
			_add_box(arm, "SailLat_%d" % li, Vector3(1.24, 0.065, 0.055), Vector3(0.64, ly, z_off + 0.18), _mat_timber())
		# Direct CollisionShape3D children on AnimatableBody3D so rotating sails strike player/props cleanly!
		var basis_z := Basis(Vector3.BACK, arm_rad)
		_add_box_col_to_body(windmill_sails_pivot, Vector3(0.24, 7.6, 0.22), basis_z * spar_local, Vector3(0.0, 0.0, arm_deg))
		_add_box_col_to_body(windmill_sails_pivot, Vector3(1.18, 5.8, 0.14), basis_z * cloth_local, Vector3(0.0, 0.0, arm_deg))
	var sm_wind := _get_sound_manager()
	if sm_wind != null:
		sm_wind.spawn_spatial_loop_3d("amb_loop_windmill_3d", mill, Vector3(0.0, 7.2, 3.45), -7.0, 30.0, 4.8, "Ambience")


static func _get_sound_manager() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("SoundManager")
	return null


func _build_farm_and_gate_landmarks(parent: Node3D) -> void:
	# West Valley Farmstead haystacks, stone watering trough & horse cart
	for hp in [Vector2(-108.0, 8.0), Vector2(-112.0, 11.0), Vector2(-89.0, 10.0), Vector2(-105.0, 42.0), Vector2(-118.0, 22.0)]:
		_add_cyl(parent, "Haystack", 0.35, 1.95, 2.6, 10, Vector3(hp.x, _y(hp.x, hp.y) + 1.0, hp.y), _mat_thatch(), Vector3.ZERO, true)
	_add_box(parent, "FarmTrough", Vector3(2.4, 0.85, 0.92), Vector3(-98.0, _y(-98.0, 26.5) + 0.25, 26.5), _mat_limestone_trim(), Vector3.ZERO, true)
	world_builder._place_static("wooden_horse_cart", Vector3(-91.5, _y(-91.5, 22.0), 22.0), 64.0, 1.0, Vector3(1.8, 1.6, 3.0))

	# Outer North-West Timber Toll-Gate & Stone Wayside Shrine on Steenweg approach
	var gx := -82.0
	var gz := -88.0
	_queue_or_spawn_glb(parent, {
		"glb": "nw_toll_gate",
		"name": "Hero_NWTollGate",
		"pos": Vector3(gx, _y(gx, gz), gz),
		"yaw": 42.0,
	})

	# Stone Wayside Shrine just south-east of the outer toll-gate
	var sx := -75.0
	var sz := -81.0
	_queue_or_spawn_glb(parent, {
		"glb": "wayside_shrine",
		"name": "Hero_WaysideShrine",
		"pos": Vector3(sx, _y(sx, sz), sz),
		"yaw": 32.0,
	})

	# SE Woodcutter's Camp stacked firewood logs & chopping stump
	var wy := _y(80.5, 80.5)
	_add_cyl(parent, "ChopStump", 0.42, 0.50, 0.85, 9, Vector3(80.5, wy + 0.32, 80.5), _mat_timber_dark(), Vector3.ZERO, true)
	for li in range(3):
		var lx_off := float(li) * 0.46
		_add_cyl(parent, "LogPile", 0.20, 0.21, 2.2, 8, Vector3(79.0 + lx_off, _y(79.0 + lx_off, 83.2) + 0.16, 83.2), _mat_timber(), Vector3(90.0, 18.0, 0.0), true)
	for li in range(2):
		var lx_off := 0.23 + float(li) * 0.46
		_add_cyl(parent, "LogPileTop", 0.19, 0.20, 2.0, 8, Vector3(79.0 + lx_off, _y(79.0 + lx_off, 83.2) + 0.52, 83.2), _mat_timber_dark(), Vector3(90.0, 18.0, 0.0), true)
