class_name Village3DSettlementLayout
extends RefCounted

## Builds the expanded 156m x 156m Medieval Flanders small village settlement
## ("Heverlee-aan-de-Dijle") combining our existing polished Blender GLBs with
## clean, readable, Z-fighting-free architectural blockout placeholders for all
## new landmarks and neighborhood buildings.

const LAYOUT_JSON_PATH := "res://data/village_poc_layout.json"

var world_builder
var world_root: Node3D
var loader

var _mat_cache: Dictionary = {}
var _layout_root: Node3D = null
var _static_landmarks_root: Node3D = null
var _json_lanterns: Array[Node3D] = []
var windmill_sails_pivot: Node3D = null
var watermill_wheel_pivot: Node3D = null
var moored_boat_north: Node3D = null


func build_settlement(wb, root: Node3D, asset_loader) -> void:
	world_builder = wb
	world_root = root
	loader = asset_loader

	_static_landmarks_root = Node3D.new()
	_static_landmarks_root.name = "SettlementPlaceholders"
	world_root.add_child(_static_landmarks_root)

	_place_core_polished_assets()
	_build_kerkplein_landmarks(_static_landmarks_root)
	_build_market_landmarks(_static_landmarks_root)
	_build_canal_quay_and_watermill(_static_landmarks_root)
	_build_garden_plots(_static_landmarks_root)
	_build_windmill_landmark(_static_landmarks_root)
	_build_farm_and_gate_landmarks(_static_landmarks_root)
	_scatter_ground_dressing()

	reload_from_json()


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
			var node: Node3D = loader.instantiate_glb(glb)
			node.name = bid
			node.position = Vector3(px, py, pz)
			node.rotation_degrees = Vector3(0.0, yaw, 0.0)
			var sc := float(b.get("scale", 1.0))
			node.scale = Vector3.ONE * sc
			var cs_arr: Array = b.get("col_size", [])
			if cs_arr.size() == 3:
				var col_sz := Vector3(float(cs_arr[0]), float(cs_arr[1]), float(cs_arr[2]))
				loader.ensure_static_collider(node, col_sz, Vector3(0.0, col_sz.y * 0.5, 0.0))
			_layout_root.add_child(node)
			if bool(b.get("smoke", false)):
				world_builder._add_chimney_smoke(node, Vector3(1.4, 6.2, -0.4))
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

	for tr in data.get("trees", []):
		var tx := float(tr[0])
		var tz := float(tr[1])
		var tn: Node3D = loader.instantiate_glb("stylized_oak_tree")
		tn.position = Vector3(tx, _y(tx, tz), tz)
		tn.rotation_degrees = Vector3(0.0, float(tr[2]), 0.0)
		tn.scale = Vector3.ONE * float(tr[3])
		loader.ensure_static_collider(tn, Vector3(1.1, 3.2, 1.1), Vector3(0.0, 1.6, 0.0))
		_layout_root.add_child(tn)

	for bs in data.get("bushes", []):
		var bx := float(bs[0])
		var bz := float(bs[1])
		var bn: Node3D = loader.instantiate_glb("stylized_bush")
		bn.position = Vector3(bx, _y(bx, bz), bz)
		bn.rotation_degrees = Vector3(0.0, float(bs[2]), 0.0)
		bn.scale = Vector3.ONE * float(bs[3])
		_layout_root.add_child(bn)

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


func _mat_limestone() -> StandardMaterial3D:
	return _mat("limestone", Color(0.76, 0.72, 0.64), 0.88)

func _mat_limestone_trim() -> StandardMaterial3D:
	return _mat("limestone_trim", Color(0.66, 0.62, 0.54), 0.85)

func _mat_brick() -> StandardMaterial3D:
	return _mat("brick", Color(0.56, 0.30, 0.22), 0.86)

func _mat_plaster() -> StandardMaterial3D:
	return _mat("plaster", Color(0.82, 0.77, 0.68), 0.90)

func _mat_slate() -> StandardMaterial3D:
	return _mat("slate", Color(0.22, 0.25, 0.31), 0.76)

func _mat_terra() -> StandardMaterial3D:
	return _mat("terra", Color(0.60, 0.29, 0.19), 0.82)

func _mat_thatch() -> StandardMaterial3D:
	return _mat("thatch", Color(0.62, 0.52, 0.29), 0.95)

func _mat_timber() -> StandardMaterial3D:
	return _mat("timber", Color(0.32, 0.23, 0.15), 0.88)

func _mat_timber_dark() -> StandardMaterial3D:
	return _mat("timber_dark", Color(0.22, 0.16, 0.11), 0.90)

func _mat_door() -> StandardMaterial3D:
	return _mat("door", Color(0.20, 0.13, 0.08), 0.86)

func _mat_window() -> StandardMaterial3D:
	var m := _mat("window", Color(0.86, 0.70, 0.42), 0.35)
	m.emission_enabled = true
	m.emission = Color(0.95, 0.72, 0.34)
	m.emission_energy_multiplier = 0.28
	return m

func _mat_sail() -> StandardMaterial3D:
	return _mat("sail", Color(0.89, 0.85, 0.76), 0.92)

func _mat_soil() -> StandardMaterial3D:
	return _mat("soil", Color(0.28, 0.21, 0.14), 0.96)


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
		_add_box(parent, "RoofSlope", Vector3(rw_side, th_side, slope_len), Vector3(0.0, yc, zc), mat_roof, Vector3(float(side) * ang, 0.0, 0.0))
	_add_box(parent, "RoofRidge", Vector3(rw + 0.14, 0.24, 0.30), Vector3(0.0, eave_y + ridge_h + 0.22, 0.0), mat_roof)
	if mat_gable != null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hw := w * 0.5
		var p_top := ridge_h + 0.02
		# West gable (-X)
		st.set_normal(Vector3(-1, 0, 0))
		st.add_vertex(Vector3(-hw, eave_y, -half_d))
		st.add_vertex(Vector3(-hw, eave_y + p_top, 0.0))
		st.add_vertex(Vector3(-hw, eave_y, half_d))
		# East gable (+X)
		st.set_normal(Vector3(1, 0, 0))
		st.add_vertex(Vector3(hw, eave_y, half_d))
		st.add_vertex(Vector3(hw, eave_y + p_top, 0.0))
		st.add_vertex(Vector3(hw, eave_y, -half_d))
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
				_add_box(node, "GableStep", Vector3(0.28, sh - 0.02, sd), Vector3(gx, eave_y + sh * (i + 0.5), 0.0), mat_wall)
				_add_box(node, "GableCap", Vector3(0.36, 0.08, sd + 0.16), Vector3(gx, eave_y + sh * (i + 1) + 0.04, 0.0), _mat_limestone_trim())
	_add_pitched_roof(node, size.x, size.z, eave_y, ridge_h, mat_roof, 0.45, mat_wall)

	# Recessed/proud door & windows offset cleanly by 0.08m in front of wall face (ZERO vertical Z-fighting!)
	if door_front:
		var dz := size.z * 0.5 + 0.08
		_add_box(node, "DoorLeaf", Vector3(1.18, 2.15, 0.12), Vector3(0.0, 1.54, dz), _mat_door())
		_add_box(node, "DoorLintel", Vector3(1.52, 0.22, 0.20), Vector3(0.0, 2.74, dz + 0.03), _mat_limestone_trim())
		_add_box(node, "DoorStep", Vector3(1.65, 0.44, 0.62), Vector3(0.0, 0.22, size.z * 0.5 + 0.36), _mat_limestone_trim())
		# Flanking warm glowing placeholder windows
		var w_off := minf(size.x * 0.32, 2.4)
		if w_off > 1.3:
			for wx in [-w_off, w_off]:
				_add_box(node, "Win", Vector3(0.95, 1.05, 0.08), Vector3(wx, 1.95, dz), _mat_window())
				_add_box(node, "WinSill", Vector3(1.15, 0.12, 0.18), Vector3(wx, 1.36, dz + 0.04), _mat_limestone_trim())

	if add_smoke:
		_add_box(node, "Chimney", Vector3(0.76, 1.8, 0.76), Vector3(size.x * 0.28, eave_y + ridge_h * 0.65 + 0.9, -size.z * 0.15), _mat_brick())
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

	# Two moored bobbing rowboats
	world_builder.moored_boat = world_builder._place_static("wooden_rowboat", Vector3(14.3, -0.50, 7.6), 14.0, 1.08)
	moored_boat_north = world_builder._place_static("wooden_rowboat", Vector3(17.7, -0.50, -12.8), -168.0, 1.04)

	# Market Stalls, Cart & Festival Bunting
	world_builder._place_static("market_stall", Vector3(-3.2, 0.0, 6.2), 162.0, 1.0, Vector3(3.2, 2.5, 1.2))
	world_builder._place_static("market_stall", Vector3(4.2, 0.0, -5.8), -32.0, 1.0, Vector3(3.2, 2.5, 1.2))
	world_builder._place_static("market_stall", Vector3(-6.2, 0.0, 0.8), 86.0, 1.0, Vector3(3.2, 2.5, 1.2))
	world_builder._place_static("wooden_horse_cart", Vector3(6.2, 0.0, 3.6), 52.0, 1.0, Vector3(1.8, 1.6, 3.0))
	world_builder._place_static("wooden_horse_cart", Vector3(9.4, 0.0, 18.8), 10.0, 1.0, Vector3(1.8, 1.6, 3.0))
	world_builder._place_static("bunting_garland", Vector3(-2.6, 4.65, -10.8), 4.0, 1.05)
	world_builder._place_static("bunting_garland", Vector3(-16.2, 4.45, -7.2), -56.0, 0.95)


func _build_kerkplein_landmarks(parent: Node3D) -> void:
	# 1. St. Martin Parish Church & 27m Belfry Spire on elevated Kerkplein (+1.35m)
	var church := Node3D.new()
	church.name = "Placeholder_ParishChurch"
	var cy := _y(-2.0, -50.0)
	church.position = Vector3(-2.0, cy, -50.0)
	parent.add_child(church)

	_add_box(church, "ChurchPlinth", Vector3(16.6, 1.9, 10.8), Vector3(0.0, -0.5, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)
	# Nave + steeper roof
	_add_box(church, "Nave", Vector3(14.8, 7.6, 9.6), Vector3(1.0, 4.25, 0.0), _mat_limestone(), Vector3.ZERO, true)
	_add_pitched_roof(church, 14.8, 9.6, 8.05, 5.2, _mat_slate(), 0.55, _mat_limestone())
	# West Belfry Tower (slightly deeper base & proud width so zero coplanar faces with Nave)
	_add_box(church, "TowerBase", Vector3(5.6, 14.32, 5.6), Vector3(-6.2, 7.51, 0.0), _mat_limestone(), Vector3.ZERO, true)
	_add_box(church, "TowerBelt", Vector3(6.1, 0.48, 6.1), Vector3(-6.2, 14.88, 0.0), _mat_limestone_trim())
	_add_box(church, "TowerBelfry", Vector3(4.8, 3.6, 4.8), Vector3(-6.2, 16.92, 0.0), _mat_limestone())
	_add_cyl(church, "Spire", 0.14, 3.15, 11.2, 8, Vector3(-6.2, 24.3, 0.0), _mat_slate())
	# Arched nave door & rose window hint facing South into Kerkplein (proud & lifted above nave floor)
	_add_box(church, "ChurchDoor", Vector3(2.2, 3.24, 0.14), Vector3(-6.2, 2.25, 2.90), _mat_door())
	_add_box(church, "BelfryLouver", Vector3(1.6, 1.8, 0.12), Vector3(-6.2, 16.92, 2.48), _mat_timber_dark())
	_add_box(church, "BelfryLouverE", Vector3(0.12, 1.8, 1.6), Vector3(-3.72, 16.92, 0.0), _mat_timber_dark())
	for wx in [-2.8, 1.0, 4.8]:
		_add_box(church, "NaveWin", Vector3(1.15, 3.6, 0.10), Vector3(wx, 4.4, 4.88), _mat_window())
		_add_box(church, "NaveButtress", Vector3(0.65, 6.2, 0.72), Vector3(wx + 1.9, 3.55, 5.18), _mat_limestone_trim())

	# Broad stone church steps ascending from Kerkstraat (Z=-29, y=0) to Kerkplein (Z=-35.5, y=1.35)
	for i in range(6):
		var frac := float(i + 1) / 6.0
		var sz := -29.2 - i * 1.05
		var sh := 1.35 * frac
		_add_box(parent, "ChurchStep_%d" % i, Vector3(6.4, sh + 0.4, 1.02), Vector3(-2.0, sh * 0.5 - 0.2, sz), _mat_limestone_trim(), Vector3.ZERO, true)

	# Low stone churchyard perimeter wall + lychgate pillars
	_add_box(parent, "ChurchWallW", Vector3(0.6, 1.35, 22.0), Vector3(-13.8, _y(-13.8, -48.0) + 0.45, -48.0), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(parent, "ChurchWallS_W", Vector3(7.4, 1.35, 0.6), Vector3(-9.8, _y(-9.8, -37.2) + 0.45, -37.2), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(parent, "ChurchWallS_E", Vector3(7.6, 1.35, 0.6), Vector3(5.6, _y(5.6, -37.2) + 0.45, -37.2), _mat_limestone_trim(), Vector3.ZERO, true)


func _build_market_landmarks(parent: Node3D) -> void:
	# 2. Guildhall / Bailiff's House (Schepenhuis) facing east across Marktplein
	var gh := _add_placeholder_building(parent, "Placeholder_Guildhall", Vector2(-18.0, 1.5), 90.0, Vector3(9.8, 6.4, 6.4), _mat_limestone(), _mat_slate(), 4.2, 0.8, true, true, false)
	# Small timber belfry cupola turret atop the Guildhall
	_add_box(gh, "CupolaBase", Vector3(1.8, 2.2, 1.8), Vector3(0.0, 11.4, 0.0), _mat_timber_dark())
	_add_cyl(gh, "CupolaSpire", 0.10, 1.25, 2.8, 8, Vector3(0.0, 13.9, 0.0), _mat_slate())

	# Town Pillory on the Guildhall cobble apron
	_add_box(parent, "Placeholder_PilloryBase", Vector3(2.2, 0.35, 2.2), Vector3(-12.2, 0.175, 1.4), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(parent, "Placeholder_PilloryPost", Vector3(0.24, 1.8, 0.24), Vector3(-12.2, 1.25, 1.4), _mat_timber_dark(), Vector3.ZERO, true)
	_add_box(parent, "Placeholder_PilloryBoard", Vector3(0.16, 0.42, 1.3), Vector3(-12.2, 1.62, 1.4), _mat_timber())


func _build_canal_quay_and_watermill(parent: Node3D) -> void:
	# 4. Quay Warehouse & Timber Hoist Crane (West Quay facing canal)
	var wh := _add_placeholder_building(parent, "Placeholder_QuayWarehouse", Vector2(7.2, 22.5), 90.0, Vector3(9.6, 6.2, 6.2), _mat_brick(), _mat_slate(), 3.9, 0.9, true, true, false)
	# Projecting timber hoist jib crane reaching over the towpath
	_add_box(wh, "HoistBeam", Vector3(0.28, 0.28, 2.8), Vector3(0.0, 6.9, 4.1), _mat_timber_dark())
	_add_box(wh, "HoistRope", Vector3(0.08, 4.2, 0.08), Vector3(0.0, 4.66, 5.2), _mat_thatch())

	# 15. Timber Canal Footbridge at Z = +23.5 spanning X [12.35 .. 19.65]
	var fbridge := Node3D.new()
	fbridge.name = "Placeholder_TimberFootbridge"
	fbridge.position = Vector3(16.0, 0.0, 23.5)
	parent.add_child(fbridge)
	_add_box(fbridge, "Deck", Vector3(7.9, 0.24, 2.6), Vector3(0.0, 0.14, 0.0), _mat_timber(), Vector3.ZERO, true)
	for sz in [-1.22, 1.22]:
		_add_box(fbridge, "RailTop", Vector3(7.9, 0.12, 0.14), Vector3(0.0, 1.12, sz), _mat_timber_dark(), Vector3.ZERO, true)
		for px in [-3.4, -1.7, 0.0, 1.7, 3.4]:
			_add_box(fbridge, "RailPost", Vector3(0.14, 0.92, 0.14), Vector3(px, 0.62, sz), _mat_timber_dark())

	# 5. Canal Watermill (East Canal Bank at (+22.6, y, +33.5)) with rotating wooden wheel!
	var wm := _add_placeholder_building(parent, "Placeholder_Watermill", Vector2(22.6, 33.5), -90.0, Vector3(8.6, 5.2, 5.8), _mat_brick(), _mat_slate(), 3.6, 1.4, true, false, false)
	watermill_wheel_pivot = Node3D.new()
	watermill_wheel_pivot.name = "WatermillWheelPivot"
	watermill_wheel_pivot.position = Vector3(0.0, 0.65, 3.45)
	wm.add_child(watermill_wheel_pivot)
	_add_cyl(watermill_wheel_pivot, "WheelAxle", 0.22, 0.22, 1.2, 10, Vector3.ZERO, _mat_timber_dark(), Vector3(90.0, 0.0, 0.0))
	var spoke_depths := [0.54, 0.48, 0.42, 0.36]
	for i in range(4):
		var ang := i * 45.0
		_add_box(watermill_wheel_pivot, "Spoke_%d" % i, Vector3(3.65, 0.16, spoke_depths[i]), Vector3.ZERO, _mat_timber(), Vector3(0.0, 0.0, ang))
	for i in range(8):
		var ang_deg := i * 45.0
		var a := deg_to_rad(ang_deg)
		var bpos := Vector3(cos(a) * 1.85, sin(a) * 1.85, 0.0)
		_add_box(watermill_wheel_pivot, "Bucket_%d" % i, Vector3(0.45, 0.14, 0.64), bpos, _mat_timber_dark(), Vector3(0.0, 0.0, ang_deg))


func _build_garden_plots(parent: Node3D) -> void:
	# Fenced kitchen garden tilled plots in East Hamlet (fences come from village_poc_layout.json!)
	_add_box(parent, "GardenPlotE1", Vector3(6.2, 0.14, 4.4), Vector3(34.5, _y(34.5, -14.0) + 0.05, -14.0), _mat_soil())
	_add_box(parent, "GardenPlotE2", Vector3(5.8, 0.14, 4.2), Vector3(35.0, _y(35.0, -7.8) + 0.05, -7.8), _mat_soil())


func _build_windmill_landmark(parent: Node3D) -> void:
	# 12. Iconic Hilltop Flemish Post-Windmill (Standaardmolen) atop +4.8m Molenberg!
	var mill := Node3D.new()
	mill.name = "Placeholder_PostWindmill"
	var my := _y(52.0, -6.0)
	mill.position = Vector3(52.0, my, -6.0)
	mill.rotation_degrees = Vector3(0.0, -72.0, 0.0)
	parent.add_child(mill)

	# Stone pier foundation mound + central oak trestle post + elevated wooden mill house
	_add_box(mill, "MillBasePlinth", Vector3(6.2, 1.8, 6.2), Vector3(0.0, -0.4, 0.0), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_cyl(mill, "TrestlePost", 0.55, 0.85, 4.6, 8, Vector3(0.0, 2.2, 0.0), _mat_timber_dark(), Vector3.ZERO, true)
	for idx in range(4):
		var ang: float = idx * 90.0
		var thick_s: float = 0.28 + idx * 0.025
		_add_box(mill, "TrestleStrut", Vector3(thick_s, 3.6, thick_s), Vector3(0.0, 1.5, 0.0), _mat_timber(), Vector3(28.0, ang, 0.0))
	_add_box(mill, "MillBody", Vector3(4.8, 7.2, 5.8), Vector3(0.0, 7.2, 0.0), _mat_timber(), Vector3.ZERO, true)
	_add_pitched_roof(mill, 4.8, 5.8, 10.8, 2.1, _mat_slate(), 0.35, _mat_timber())
	_add_box(mill, "TailPole", Vector3(0.28, 0.28, 6.4), Vector3(0.0, 4.4, -5.8), _mat_timber_dark(), Vector3(-16.0, 0.0, 0.0))

	windmill_sails_pivot = Node3D.new()
	windmill_sails_pivot.name = "WindmillSailsPivot"
	windmill_sails_pivot.position = Vector3(0.0, 9.4, 3.45)
	mill.add_child(windmill_sails_pivot)
	_add_cyl(windmill_sails_pivot, "Hub", 0.38, 0.38, 0.9, 10, Vector3.ZERO, _mat_timber_dark(), Vector3(90.0, 0.0, 0.0))
	for i in range(4):
		var arm := Node3D.new()
		arm.rotation_degrees = Vector3(0.0, 0.0, i * 90.0 + 22.0)
		windmill_sails_pivot.add_child(arm)
		var z_off: float = float(i) * 0.045
		_add_box(arm, "Spar", Vector3(0.18, 7.6, 0.16), Vector3(0.0, 3.8, z_off), _mat_timber_dark())
		_add_box(arm, "SailCloth", Vector3(1.18, 5.8, 0.06), Vector3(0.68, 4.1, z_off + 0.11), _mat_sail())


func _build_farm_and_gate_landmarks(parent: Node3D) -> void:
	for hp in [Vector2(-40.5, -24.0), Vector2(-44.0, -25.2), Vector2(-52.5, 5.0)]:
		_add_cyl(parent, "Haystack", 0.35, 1.9, 2.5, 10, Vector3(hp.x, _y(hp.x, hp.y) + 1.0, hp.y), _mat_thatch())

	# 14. North-West Timber Toll-Gate & Stone Wayside Shrine on Steenweg approach
	var gate := Node3D.new()
	gate.name = "Placeholder_NWTollGate"
	gate.position = Vector3(-32.5, _y(-32.5, -44.5), -44.5)
	gate.rotation_degrees = Vector3(0.0, 38.0, 0.0)
	parent.add_child(gate)
	_add_box(gate, "GatePostL", Vector3(0.45, 4.4, 0.45), Vector3(-2.6, 2.0, 0.0), _mat_timber_dark(), Vector3.ZERO, true)
	_add_box(gate, "GatePostR", Vector3(0.45, 4.4, 0.45), Vector3(2.6, 2.0, 0.0), _mat_timber_dark(), Vector3.ZERO, true)
	_add_box(gate, "GateLintel", Vector3(6.2, 0.48, 0.48), Vector3(0.0, 4.05, 0.0), _mat_timber())
	_add_pitched_roof(gate, 6.2, 1.1, 4.3, 0.9, _mat_slate(), 0.25)

	# Stone Wayside Shrine just south of toll-gate
	var sx := -28.0
	var sz := -39.5
	_add_box(parent, "ShrineBase", Vector3(1.1, 1.2, 1.1), Vector3(sx, _y(sx, sz) + 0.35, sz), _mat_limestone_trim(), Vector3.ZERO, true)
	_add_box(parent, "ShrineCap", Vector3(0.75, 1.4, 0.75), Vector3(sx, _y(sx, sz) + 1.65, sz), _mat_limestone())
	_add_box(parent, "ShrineRoof", Vector3(1.05, 0.28, 1.05), Vector3(sx, _y(sx, sz) + 2.49, sz), _mat_slate())


func _place_trees_bushes_and_lanterns() -> void:
	# Lantern Posts lining Marktplein, Kerkstraat, Quay & Footbridge
	var lanterns := [
		[Vector3(-5.8, 0.0, -5.8), -135.0],
		[Vector3(3.6, 0.0, -2.5), 40.0],
		[Vector3(-5.8, 0.0, 5.4), -45.0],
		[Vector3(11.4, 0.0, -2.4), 90.0],
		[Vector3(20.6, 0.0, 2.4), -90.0],
		[Vector3(-13.4, 0.0, 3.8), 0.0],
		[Vector3(-5.6, _y(-5.6, -24.0), -24.0), 90.0],
		[Vector3(1.8, _y(1.8, -36.5), -36.5), -90.0],
		[Vector3(11.4, 0.0, 15.8), 90.0],
		[Vector3(20.6, 0.0, 25.8), -90.0],
	]
	for lt in lanterns:
		world_builder._place_lantern(lt[0], lt[1])

	# Oak trees framing streets, churchyard, orchard & farmstead
	var trees := [
		[Vector2(-22.0, -19.5), 18.0, 1.12],
		[Vector2(-19.0, 16.5), 75.0, 1.06],
		[Vector2(-16.0, -34.0), 130.0, 1.24],
		[Vector2(9.8, -18.2), 45.0, 1.02],
		[Vector2(9.5, 13.5), -60.0, 1.10],
		[Vector2(-32.5, 6.5), 110.0, 1.18],
		[Vector2(-34.0, -28.0), 22.0, 1.26],
		[Vector2(24.5, 7.5), -25.0, 1.02],
		[Vector2(34.0, 17.5), 85.0, 1.18],
		[Vector2(35.5, -24.0), -110.0, 1.05],
		[Vector2(42.0, -19.0), 32.0, 0.98],
		[Vector2(44.5, -14.0), 160.0, 0.92],
		[Vector2(10.5, -39.0), 15.0, 1.20],
		[Vector2(-11.0, -56.0), 95.0, 1.32],
		[Vector2(14.0, -59.0), 210.0, 1.25],
		[Vector2(-59.0, -25.0), 42.0, 1.30],
		[Vector2(-58.0, 22.0), 140.0, 1.22],
		[Vector2(-6.0, 42.0), 80.0, 1.18],
		[Vector2(8.0, 41.0), 195.0, 1.14],
		[Vector2(34.0, 34.0), 55.0, 1.26],
	]
	for tr in trees:
		var p: Vector2 = tr[0]
		world_builder._place_static("stylized_oak_tree", Vector3(p.x, _y(p.x, p.y), p.y), tr[1], tr[2], Vector3(1.1, 3.2, 1.1))

	# Lush Bushes tucked along walls, churchyard & banks
	var bushes := [
		[Vector2(-16.2, -9.8), 20.0, 0.85],
		[Vector2(-15.5, 13.5), 45.0, 0.92],
		[Vector2(-6.2, -15.6), 80.0, 0.88],
		[Vector2(10.6, -13.2), 140.0, 0.76],
		[Vector2(10.8, 8.8), 65.0, 0.80],
		[Vector2(21.2, -9.5), 35.0, 0.86],
		[Vector2(21.4, 4.8), 125.0, 0.78],
		[Vector2(-12.8, -36.5), 55.0, 0.90],
		[Vector2(6.5, -36.5), 115.0, 0.86],
		[Vector2(45.5, -3.0), 210.0, 0.92],
		[Vector2(49.0, 3.5), 18.0, 0.84],
		[Vector2(-38.0, -18.0), 90.0, 0.94],
		[Vector2(-21.0, 29.5), 165.0, 0.88],
		[Vector2(26.0, 25.5), 30.0, 0.82],
	]
	for bs in bushes:
		var p: Vector2 = bs[0]
		world_builder._place_static("stylized_bush", Vector3(p.x, _y(p.x, p.y), p.y), bs[1], bs[2])


func _scatter_ground_dressing() -> void:
	var dressing := Node3D.new()
	dressing.name = "GroundDressing"
	world_root.add_child(dressing)

	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	var tuft_positions: Array[Transform3D] = []
	var tuft_colors: Array[Color] = []
	for _i in range(1350):
		var x := rng.randf_range(-68.0, 68.0)
		var z := rng.randf_range(-68.0, 68.0)
		if x > 11.2 and x < 20.8:
			continue
		var in_sq := absf(x + 1.8) < 12.6 and absf(z) < 11.8
		var in_kerk := absf(x + 2.0) < 4.5 and z > -42.0 and z < -10.0
		var in_road := absf(z) < 3.0 and (x > -24.0 and x < 34.0)
		if in_sq or in_kerk or in_road:
			continue
		var s := rng.randf_range(0.85, 1.65)
		var yaw := rng.randf_range(0.0, TAU)
		var y := _y(x, z) - 0.01
		tuft_positions.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.85, 1.25), s)), Vector3(x, y, z)))
		var tint := rng.randf_range(0.86, 1.15)
		tuft_colors.append(Color(tint, tint * rng.randf_range(0.96, 1.05), tint * 0.90))

	var grass_sh := Shader.new()
	grass_sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.9 + wp.x * 0.65 + wp.z * 0.45) * 0.08 * clamp(VERTEX.y * 2.2, 0.0, 1.0);
	VERTEX.x += sway;
	VERTEX.z += sway * 0.55;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
}
"""
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = grass_sh

	var mm_grass := MultiMesh.new()
	mm_grass.transform_format = MultiMesh.TRANSFORM_3D
	mm_grass.use_colors = true
	mm_grass.mesh = world_builder._build_grass_tuft_mesh()
	mm_grass.instance_count = tuft_positions.size()
	for k in range(tuft_positions.size()):
		mm_grass.set_instance_transform(k, tuft_positions[k])
		mm_grass.set_instance_color(k, tuft_colors[k])
	var mmi_grass := MultiMeshInstance3D.new()
	mmi_grass.name = "InstancedGrassTufts"
	mmi_grass.multimesh = mm_grass
	mmi_grass.material_override = grass_mat
	mmi_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dressing.add_child(mmi_grass)

	# Canal water lily pads extending across the longer canal
	var mm_lily := MultiMesh.new()
	mm_lily.transform_format = MultiMesh.TRANSFORM_3D
	var lily_mesh := CylinderMesh.new()
	lily_mesh.top_radius = 0.24
	lily_mesh.bottom_radius = 0.24
	lily_mesh.height = 0.02
	lily_mesh.radial_segments = 9
	var lily_mat := StandardMaterial3D.new()
	lily_mat.albedo_color = Color(0.18, 0.30, 0.13)
	lily_mat.roughness = 0.72
	lily_mesh.material = lily_mat
	mm_lily.mesh = lily_mesh
	var lily_tfs: Array[Transform3D] = []
	for _l in range(72):
		var lz := rng.randf_range(-56.0, 56.0)
		if absf(lz) < 3.8 or absf(lz - 23.5) < 2.6:
			continue
		var lx := rng.randf_range(12.85, 13.75) if rng.randf() < 0.5 else rng.randf_range(18.25, 19.15)
		var ls := rng.randf_range(0.65, 1.35)
		lily_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lx, -0.44, lz)))
	mm_lily.instance_count = lily_tfs.size()
	for k in range(lily_tfs.size()):
		mm_lily.set_instance_transform(k, lily_tfs[k])
	var mmi_lily := MultiMeshInstance3D.new()
	mmi_lily.name = "CanalLilyPads"
	mmi_lily.multimesh = mm_lily
	mmi_lily.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dressing.add_child(mmi_lily)
