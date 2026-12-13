class_name HD2DWaterWildlife
extends RefCounted

## Interactive Canal & River Wildlife for HD-2D Open World.
##   1. Gliding Swans & Mallard Ducks on Bruges Reien canals, Ghent Leie/Scheldt
##      canals, and Port of Bruges harbor — leaving soft V-wake ripples and
##      flaring/paddling rapidly away with a splash when the Boy nears or casts
##      his rope nearby.
##   2. Jumping Silver Fish & Expanding Water Ripples in the Brabant Reed-Fens,
##      Louvain's River Dijle (Vismarkt harbor & reaches), and the Meuse River —
##      periodically leaping in shimmering arcs and scattering in a splashy burst
##      when the Boy wades near the bank or casts his rope.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const RiverTravel := preload("res://scripts/systems/RiverTravelSystem.gd")
const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const CULL_DIST_M := 52.0
const CULL_DIST_SQ := CULL_DIST_M * CULL_DIST_M
const RIPPLE_POOL_COUNT := 26

static var _ripple_tex: Texture2D = null
static var _last_splash_ms: int = 0
static var _matte_mat: StandardMaterial3D = null
static var _fish_mat: StandardMaterial3D = null
static var _swan_body_mesh: ArrayMesh = null
static var _swan_wing_mesh: ArrayMesh = null
static var _duck_body_mesh: ArrayMesh = null
static var _duck_wing_mesh: ArrayMesh = null
static var _heron_body_mesh: ArrayMesh = null
static var _heron_wing_mesh: ArrayMesh = null
static var _fish_mesh: ArrayMesh = null


static func _get_ripple_tex() -> Texture2D:
	if _ripple_tex != null:
		return _ripple_tex
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var d := Vector2((float(x) - half) / half, (float(y) - half) / half).length()
			var r1 := exp(-pow((d - 0.76) / 0.12, 2.0))
			var r2 := exp(-pow((d - 0.42) / 0.10, 2.0)) * 0.50
			var a := clampf(r1 + r2, 0.0, 1.0) * (1.0 - smoothstep(0.90, 1.0, d))
			img.set_pixel(x, y, Color(0.88, 0.96, 1.0, a))
	_ripple_tex = ImageTexture.create_from_image(img)
	return _ripple_tex


static func _global_2d_to_3d(p2d: Vector2, y_val: float) -> Vector3:
	return Vector3(
		(p2d.x - Atlas.GLOBAL_3D_ORIGIN_2D.x) / Atlas.CANONICAL_PX_PER_M,
		y_val,
		(p2d.y - Atlas.GLOBAL_3D_ORIGIN_2D.y) / Atlas.CANONICAL_PX_PER_M
	)


static func _append_vcol_box(st: SurfaceTool, xf: Transform3D, sz: Vector3, col: Color) -> void:
	var bm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_box_mesh(sz, 0.5)
	var arrays: Array = bm.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n_mat: Basis = xf.basis.inverse().transposed()
	for idx: int in indices:
		st.set_color(col)
		if idx < norms.size():
			st.set_normal((n_mat * norms[idx]).normalized())
		st.add_vertex(xf * verts[idx])


static func _get_matte_mat() -> StandardMaterial3D:
	if _matte_mat == null:
		_matte_mat = StandardMaterial3D.new()
		_matte_mat.vertex_color_use_as_albedo = true
		_matte_mat.vertex_color_is_srgb = true
		_matte_mat.roughness = 0.78
		_matte_mat.metallic = 0.02
	return _matte_mat


static func _get_fish_mat() -> StandardMaterial3D:
	if _fish_mat == null:
		_fish_mat = StandardMaterial3D.new()
		_fish_mat.vertex_color_use_as_albedo = true
		_fish_mat.vertex_color_is_srgb = true
		_fish_mat.roughness = 0.24
		_fish_mat.metallic = 0.55
	return _fish_mat


static func _ensure_cached_meshes() -> void:
	if _swan_body_mesh != null:
		return
	# 1. Mute Swan body & wing (1 mesh each -> 3 draw calls total instead of 7!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.96, 0.95, 0.92)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.11, 0.0)), Vector3(0.32, 0.22, 0.56), white)
	_append_vcol_box(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(22.0)), Vector3(0.0, 0.18, -0.30)), Vector3(0.18, 0.12, 0.20), white.darkened(0.05))
	_append_vcol_box(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-10.0)), Vector3(0.0, 0.34, 0.24)), Vector3(0.09, 0.42, 0.09), white)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.54, 0.30)), Vector3(0.12, 0.12, 0.16), white)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.52, 0.41)), Vector3(0.07, 0.06, 0.11), Color(0.92, 0.48, 0.14))
	_swan_body_mesh = st.commit()

	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.02, -0.02)), Vector3(0.06, 0.16, 0.42), white.darkened(0.04))
	_swan_wing_mesh = st.commit()

	# 2. Mallard Duck body & wing
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, 0.0)), Vector3(0.22, 0.15, 0.36), Color(0.46, 0.36, 0.26))
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, 0.15)), Vector3(0.09, 0.16, 0.09), Color(0.14, 0.42, 0.26))
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.26, 0.18)), Vector3(0.11, 0.10, 0.13), Color(0.12, 0.44, 0.26))
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.24, 0.26)), Vector3(0.06, 0.04, 0.09), Color(0.88, 0.68, 0.18))
	_duck_body_mesh = st.commit()

	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_vcol_box(st, Transform3D.IDENTITY, Vector3(0.04, 0.10, 0.26), Color(0.34, 0.28, 0.22))
	_duck_wing_mesh = st.commit()

	# 3. Standing Grey Heron (Flanders & Brabant reed-fen sentinel)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h_slate := Color(0.56, 0.60, 0.65)
	var h_white := Color(0.90, 0.90, 0.88)
	var h_leg := Color(0.54, 0.46, 0.30)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(-0.06, 0.24, 0.0)), Vector3(0.035, 0.48, 0.035), h_leg)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.06, 0.24, 0.0)), Vector3(0.035, 0.48, 0.035), h_leg)
	_append_vcol_box(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-18.0)), Vector3(0.0, 0.56, 0.0)), Vector3(0.20, 0.22, 0.44), h_slate)
	_append_vcol_box(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-12.0)), Vector3(0.0, 0.86, 0.16)), Vector3(0.07, 0.42, 0.07), h_white)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.08, 0.20)), Vector3(0.10, 0.10, 0.14), h_white)
	_append_vcol_box(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(14.0)), Vector3(0.0, 1.11, 0.08)), Vector3(0.04, 0.04, 0.16), Color(0.22, 0.25, 0.30))
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.06, 0.36)), Vector3(0.045, 0.045, 0.22), Color(0.88, 0.64, 0.22))
	_heron_body_mesh = st.commit()

	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_vcol_box(st, Transform3D.IDENTITY, Vector3(0.05, 0.18, 0.42), h_slate.darkened(0.12))
	_heron_wing_mesh = st.commit()

	# 4. Streamlined Silver Fish with dorsal fin & forked tail (1 draw call!)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var silver := Color(0.78, 0.88, 0.94)
	_append_vcol_box(st, Transform3D.IDENTITY, Vector3(0.08, 0.12, 0.34), silver)
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, 0.02)), Vector3(0.03, 0.06, 0.12), silver.darkened(0.18))
	_append_vcol_box(st, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.21)), Vector3(0.04, 0.15, 0.12), silver.darkened(0.14))
	_fish_mesh = st.commit()


static func _make_mesh_node(mesh: ArrayMesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_waterfowl_node(parent: Node3D, is_swan: bool) -> Dictionary:
	_ensure_cached_meshes()
	var root := Node3D.new()
	parent.add_child(root)
	var mat := _get_matte_mat()

	var body := _make_mesh_node(_swan_body_mesh if is_swan else _duck_body_mesh, mat)
	root.add_child(body)

	var wing_l := Node3D.new()
	var wing_r := Node3D.new()
	if is_swan:
		wing_l.position = Vector3(-0.15, 0.18, -0.02)
		wing_r.position = Vector3(0.15, 0.18, -0.02)
		wing_l.add_child(_make_mesh_node(_swan_wing_mesh, mat, Vector3(-0.04, 0.0, 0.0)))
		wing_r.add_child(_make_mesh_node(_swan_wing_mesh, mat, Vector3(0.04, 0.0, 0.0)))
	else:
		wing_l.position = Vector3(-0.11, 0.11, 0.0)
		wing_r.position = Vector3(0.11, 0.11, 0.0)
		wing_l.add_child(_make_mesh_node(_duck_wing_mesh, mat, Vector3(-0.02, 0.0, 0.0)))
		wing_r.add_child(_make_mesh_node(_duck_wing_mesh, mat, Vector3(0.02, 0.0, 0.0)))
	root.add_child(wing_l)
	root.add_child(wing_r)
	return {"root": root, "wing_l": wing_l, "wing_r": wing_r}


static func _build_heron_node(parent: Node3D) -> Dictionary:
	_ensure_cached_meshes()
	var root := Node3D.new()
	parent.add_child(root)
	var mat := _get_matte_mat()
	root.add_child(_make_mesh_node(_heron_body_mesh, mat))
	var wing_l := Node3D.new()
	var wing_r := Node3D.new()
	wing_l.position = Vector3(-0.11, 0.62, -0.02)
	wing_r.position = Vector3(0.11, 0.62, -0.02)
	wing_l.add_child(_make_mesh_node(_heron_wing_mesh, mat, Vector3(-0.03, 0.0, 0.0)))
	wing_r.add_child(_make_mesh_node(_heron_wing_mesh, mat, Vector3(0.03, 0.0, 0.0)))
	root.add_child(wing_l)
	root.add_child(wing_r)
	return {"root": root, "wing_l": wing_l, "wing_r": wing_r}


static func _build_fish_node(parent: Node3D) -> Node3D:
	_ensure_cached_meshes()
	var mi := _make_mesh_node(_fish_mesh, _get_fish_mat())
	mi.visible = false
	parent.add_child(mi)
	return mi


static func _get_waterfowl_specs() -> Array[Dictionary]:
	# Local coords converted to global 2D via Atlas.get_region_offset(rid); water_y matches each region's WATER_Y
	var specs: Array[Dictionary] = [
		# Bruges City — Reien N-S Canal & Spiegelrei E-W Canal
		{"rid": "bruges_city", "a": Vector2(968, 560),  "b": Vector2(968, 1180), "swan": true,  "water_y": -0.82},
		{"rid": "bruges_city", "a": Vector2(954, 1380), "b": Vector2(954, 1880), "swan": true,  "water_y": -0.82},
		{"rid": "bruges_city", "a": Vector2(1200, 864), "b": Vector2(1580, 864), "swan": true,  "water_y": -0.82},
		{"rid": "bruges_city", "a": Vector2(1740, 872), "b": Vector2(2180, 872), "swan": false, "water_y": -0.82},
		{"rid": "bruges_city", "a": Vector2(1380, 858), "b": Vector2(1560, 858), "swan": false, "water_y": -0.82},
		# Ghent City — Korenlei / River Leie & Vrijdagmarkt Canal
		{"rid": "ghent_city",  "a": Vector2(2680, 1650), "b": Vector2(2680, 2140), "swan": true,  "water_y": -0.82},
		{"rid": "ghent_city",  "a": Vector2(2716, 2320), "b": Vector2(2716, 2720), "swan": false, "water_y": -0.82},
		{"rid": "ghent_city",  "a": Vector2(1420, 1348), "b": Vector2(1700, 1348), "swan": true,  "water_y": -0.82},
		{"rid": "ghent_city",  "a": Vector2(3180, 1352), "b": Vector2(4060, 1352), "swan": false, "water_y": -0.82},
		# Port of Bruges — Zwin Harbor Basin
		{"rid": "bruges",      "a": Vector2(118, 220),  "b": Vector2(118, 360),  "swan": false, "water_y": -0.78},
		# Brabant Reed-Fens — North & South Fen Marsh (exact WATER_Y = -0.34)
		{"rid": "brabant_fens","a": Vector2(360, 142),  "b": Vector2(1020, 142), "swan": true,  "water_y": -0.34},
		{"rid": "brabant_fens","a": Vector2(1180, 1220),"b": Vector2(1640, 1220),"swan": false, "water_y": -0.34},
		# Louvain — Dijle Vismarkt Basin
		{"rid": "louvain",     "a": Vector2(492, 420),  "b": Vector2(492, 740),  "swan": true,  "water_y": -0.80},
		# Borderland Canals (global 2D coords & exact world water_y!)
		{"global": true, "a": Vector2(1560, 2316), "b": Vector2(2120, 2316), "swan": true,  "water_y": -0.78}, # C1 Bruges-Port Canal
		{"global": true, "a": Vector2(3010, 2660), "b": Vector2(3010, 3520), "swan": false, "water_y": -0.78}, # C2 Towpath Canal
		{"global": true, "a": Vector2(3420, 4212), "b": Vector2(4480, 4212), "swan": true,  "water_y": -0.78}, # C3 Bruges-Ghent Grand Canal
	]
	return specs


static func _get_heron_specs() -> Array[Dictionary]:
	# Standing Grey Herons perched motionless along quiet marsh & riverbanks
	return [
		{"rid": "brabant_fens", "pos": Vector2(246, 212),  "water_y": -0.34, "yaw": 2.4},
		{"rid": "brabant_fens", "pos": Vector2(1690, 1086),"water_y": -0.34, "yaw": -0.7},
		{"global": true,        "pos": Vector2(11260, 4224),"water_y": -0.22,"yaw": -1.3}, # C6 Marsh bank
		{"global": true,        "pos": Vector2(13962, 4120),"water_y": -0.10,"yaw": 1.6},  # C7 Dijle bank
		{"rid": "old_heverlee", "pos": Vector2(1020, 740), "water_y": -1.40, "yaw": 0.4},  # Zoet Water Creek
	]


static func _get_fish_zones() -> Array[Dictionary]:
	# Water zones for jumping silver fish (exact WATER_Y matched to each HD2DBuilder & borderland pool!)
	return [
		{"rid": "brabant_fens",     "rect": Rect2(180, 72, 1720, 140),  "water_y": -0.34},
		{"rid": "brabant_fens",     "rect": Rect2(180, 1130, 1720, 210),"water_y": -0.34},
		{"rid": "brabant_fens",     "rect": Rect2(1756, 300, 96, 330),  "water_y": -0.34},
		{"rid": "brabant_fens",     "rect": Rect2(1756, 800, 96, 240),  "water_y": -0.34},
		{"rid": "louvain",          "rect": Rect2(448, 800, 100, 172),  "water_y": -0.80},
		{"rid": "louvain",          "rect": Rect2(468, 160, 62, 500),   "water_y": -0.80},
		{"rid": "louvain",          "rect": Rect2(468, 1390, 62, 520),  "water_y": -0.80},
		{"rid": "old_heverlee",     "rect": Rect2(760, 690, 1120, 100), "water_y": -1.40},
		{"rid": "meuse_crossroads", "rect": Rect2(1070, 140, 190, 160), "water_y": -0.35},
		{"rid": "meuse_crossroads", "rect": Rect2(1070, 350, 190, 270), "water_y": -1.35},
		{"rid": "meuse_crossroads", "rect": Rect2(1070, 870, 190, 620), "water_y": -1.35},
		# Borderland waterfall plunge pools (global 2D coords & exact world water_y)
		{"global": true,            "rect": Rect2(11096, 4150, 124, 210), "water_y": -0.26}, # C6 marsh pool
		{"global": true,            "rect": Rect2(11096, 4560, 124, 168), "water_y": -0.26}, # C6 south pool
		{"global": true,            "rect": Rect2(16862, 7256, 120, 320), "water_y": 1.24},  # C9 Meuse gorge pool
	]


static func create_rig(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "HD2DWaterWildlife"
	parent.add_child(root)

	# 1. Swans & Ducks
	var birds: Array[Dictionary] = []
	var specs := _get_waterfowl_specs()
	for i in range(specs.size()):
		var sp: Dictionary = specs[i]
		var is_glob: bool = bool(sp.get("global", false))
		var off: Vector2 = Vector2.ZERO
		var base_y: float = 0.0
		if not is_glob:
			var rid: String = String(sp["rid"])
			off = Atlas.get_region_offset(rid)
			base_y = float(Atlas.get_region_meta(rid).get("base_elevation_m", 0.0))
		var wy: float = base_y + float(sp["water_y"])
		var pa: Vector3 = _global_2d_to_3d(off + Vector2(sp["a"]), wy)
		var pb: Vector3 = _global_2d_to_3d(off + Vector2(sp["b"]), wy)
		var is_swan: bool = bool(sp["swan"])
		var built := _build_waterfowl_node(root, is_swan)
		birds.append({
			"root": built["root"],
			"wing_l": built["wing_l"],
			"wing_r": built["wing_r"],
			"is_swan": is_swan,
			"pa": pa,
			"pb": pb,
			"t": fmod(0.17 + float(i) * 0.23, 1.0),
			"dir": 1.0 if (i % 2 == 0) else -1.0,
			"base_speed": 0.95 if is_swan else 1.25,
			"flee_timer": 0.0,
			"wake_acc": 0.0,
			"phase": float(i) * 1.61,
			"water_y": wy,
		})

	# 1b. Standing Marsh Grey Herons
	var herons: Array[Dictionary] = []
	var hspecs := _get_heron_specs()
	for hi in range(hspecs.size()):
		var hsp: Dictionary = hspecs[hi]
		var is_glob_h: bool = bool(hsp.get("global", false))
		var hoff: Vector2 = Vector2.ZERO
		var hbase_y: float = 0.0
		if not is_glob_h:
			var hrid: String = String(hsp["rid"])
			hoff = Atlas.get_region_offset(hrid)
			hbase_y = float(Atlas.get_region_meta(hrid).get("base_elevation_m", 0.0))
		var hwy: float = hbase_y + float(hsp["water_y"])
		var hp3: Vector3 = _global_2d_to_3d(hoff + Vector2(hsp["pos"]), hwy)
		var hbuilt := _build_heron_node(root)
		(hbuilt["root"] as Node3D).position = hp3
		(hbuilt["root"] as Node3D).rotation.y = float(hsp.get("yaw", 0.0))
		herons.append({
			"root": hbuilt["root"],
			"wing_l": hbuilt["wing_l"],
			"wing_r": hbuilt["wing_r"],
			"home_p3": hp3,
			"base_yaw": float(hsp.get("yaw", 0.0)),
			"startle_t": 0.0,
			"phase": float(hi) * 2.13,
		})

	# 2. Jumping Silver Fish (pooled per zone)
	var fishes: Array[Dictionary] = []
	var zones := _get_fish_zones()
	for zi in range(zones.size()):
		var z: Dictionary = zones[zi]
		var is_glob_f: bool = bool(z.get("global", false))
		var off: Vector2 = Vector2.ZERO
		var base_y: float = 0.0
		if not is_glob_f:
			var rid: String = String(z["rid"])
			off = Atlas.get_region_offset(rid)
			base_y = float(Atlas.get_region_meta(rid).get("base_elevation_m", 0.0))
		var wy: float = base_y + float(z["water_y"])
		var r2: Rect2 = Rect2(z["rect"])
		var p_min := _global_2d_to_3d(off + r2.position, wy)
		var p_max := _global_2d_to_3d(off + r2.end, wy)
		var fnode := _build_fish_node(root)
		fishes.append({
			"node": fnode,
			"min_x": minf(p_min.x, p_max.x),
			"max_x": maxf(p_min.x, p_max.x),
			"min_z": minf(p_min.z, p_max.z),
			"max_z": maxf(p_min.z, p_max.z),
			"water_y": wy,
			"active": false,
			"t": 0.0,
			"dur": 0.62,
			"cooldown": 0.8 + float(zi % 4) * 0.65,
			"start_p": Vector3.ZERO,
			"end_p": Vector3.ZERO,
			"arc_h": 0.62,
			"seed": zi * 97 + 13,
		})

	# 3. Pooled Water Ripple Rings
	var ripples: Array[Dictionary] = []
	var rtex := _get_ripple_tex()
	for ri in range(RIPPLE_POOL_COUNT):
		var spr := Sprite3D.new()
		spr.texture = rtex
		spr.axis = Vector3.AXIS_Y
		spr.pixel_size = 0.036
		spr.shaded = false
		spr.no_depth_test = false
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spr.visible = false
		root.add_child(spr)
		ripples.append({
			"spr": spr,
			"active": false,
			"age": 0.0,
			"max_age": 0.85,
			"base_scale": 0.65,
		})

	return {
		"root": root,
		"birds": birds,
		"herons": herons,
		"fishes": fishes,
		"ripples": ripples,
		"ripple_cursor": 0,
	}


static func _spawn_ripple(rig: Dictionary, pos: Vector3, max_age: float = 0.85, base_scale: float = 0.72) -> void:
	var ripples: Array = rig.get("ripples", [])
	if ripples.is_empty():
		return
	var idx: int = int(rig.get("ripple_cursor", 0)) % ripples.size()
	rig["ripple_cursor"] = (idx + 1) % ripples.size()
	var rp: Dictionary = ripples[idx]
	rp["active"] = true
	rp["age"] = 0.0
	rp["max_age"] = max_age
	rp["base_scale"] = base_scale
	var spr: Sprite3D = rp["spr"]
	spr.position = Vector3(pos.x, pos.y + 0.04, pos.z)
	spr.scale = Vector3.ONE * (base_scale * 0.35)
	spr.modulate = Color(0.90, 0.97, 1.0, 0.75)
	spr.visible = true


static func _play_splash_throttled(_vol_db: float = -8.0) -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_splash_ms < 260:
		return
	_last_splash_ms = now_ms
	if SoundManager != null and SoundManager.has_method("play_splash"):
		SoundManager.play_splash()


static func _collect_boat_obstacles_3d(mounted_regions: Dictionary) -> Array[Dictionary]:
	var obs: Array[Dictionary] = []
	# 1. Patrolling canal barges in Bruges, Ghent, etc. (local Rect2 -> global 2D -> 3D XZ AABB)
	for rid_var in mounted_regions.keys():
		var rid: String = String(rid_var)
		var reg = mounted_regions[rid_var]
		if reg == null or not is_instance_valid(reg):
			continue
		if not reg.has_meta("canal_boats_dyn"):
			continue
		var boats = reg.get_meta("canal_boats_dyn")
		if not (boats is Array):
			continue
		var off: Vector2 = Atlas.get_region_offset(rid)
		for b in boats:
			if not (b is Dictionary) or not (b as Dictionary).has("rect"):
				continue
			var r: Rect2 = Rect2((b as Dictionary)["rect"])
			var c2: Vector2 = off + r.get_center()
			var c3: Vector3 = _global_2d_to_3d(c2, 0.0)
			var hx: float = (r.size.x * 0.5) / Atlas.CANONICAL_PX_PER_M + 0.85
			var hz: float = (r.size.y * 0.5) / Atlas.CANONICAL_PX_PER_M + 0.85
			obs.append({"cx": c3.x, "cz": c3.z, "hx": hx, "hz": hz})

	# 2. Moored inter-regional river barges at the 6 RiverTravelSystem piers
	for p: Dictionary in RiverTravel.PIERS:
		var prid: String = String(p["rid"])
		var poff: Vector2 = Atlas.get_region_offset(prid)
		var dc3: Vector3 = _global_2d_to_3d(poff + Vector2(p["dock_local"]), 0.0)
		obs.append({"cx": dc3.x, "cz": dc3.z, "hx": 1.35, "hz": 2.15})

	# 3. Active sailing river barge so swans & ducks gracefully part ahead of Bargemaster Willem
	if RiverTravel.is_voyage_active():
		var vg3: Vector3 = _global_2d_to_3d(Vector2(RiverTravel.voyage["cur_global_2d"]), 0.0)
		obs.append({"cx": vg3.x, "cz": vg3.z, "hx": 2.15, "hz": 2.65})
	return obs


static func sync_rig(
	rig: Dictionary,
	delta: float,
	t_now: float,
	cam_focus: Vector3,
	boy_pos_3d: Vector3,
	boy_vis: bool,
	rope_active: bool,
	rope_tip_3d: Vector3,
	mounted_regions: Dictionary = {}
) -> void:
	if rig.is_empty():
		return
	var root: Node3D = rig.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return

	var boat_obs := _collect_boat_obstacles_3d(mounted_regions)

	# 1. Step Gliding Swans & Mallard Ducks
	for b: Dictionary in rig.get("birds", []):
		var pa: Vector3 = b["pa"]
		var pb: Vector3 = b["pb"]
		var cur_p: Vector3 = pa.lerp(pb, float(b["t"]))
		var dcx := cur_p.x - cam_focus.x
		var dcz := cur_p.z - cam_focus.z
		var near_cam: bool = (dcx * dcx + dcz * dcz) <= CULL_DIST_SQ
		var bnode: Node3D = b["root"]
		bnode.visible = near_cam

		var span_len: float = maxf(0.5, pa.distance_to(pb))
		var flee_t: float = maxf(0.0, float(b["flee_timer"]) - delta)

		# Detect Boy wading/approaching edge or rope cast nearby
		if near_cam and flee_t <= 0.05:
			var trigger_p := Vector3.INF
			var triggered := false
			if boy_vis:
				var db := Vector2(boy_pos_3d.x - cur_p.x, boy_pos_3d.z - cur_p.z).length()
				if db < 4.5:
					triggered = true
					trigger_p = boy_pos_3d
			if not triggered and rope_active and rope_tip_3d.is_finite():
				var dr := Vector2(rope_tip_3d.x - cur_p.x, rope_tip_3d.z - cur_p.z).length()
				if dr < 6.4:
					triggered = true
					trigger_p = rope_tip_3d
			if triggered:
				flee_t = 1.65
				# Paddle away from the Boy / rope splash along the canal axis
				var axis := (pb - pa).normalized()
				var away := Vector3(cur_p.x - trigger_p.x, 0.0, cur_p.z - trigger_p.z)
				b["dir"] = 1.0 if away.dot(axis) >= 0.0 else -1.0
				_spawn_ripple(rig, cur_p, 0.95, 1.35)
				_play_splash_throttled(-9.0)
		b["flee_timer"] = flee_t

		var spd: float = float(b["base_speed"]) * (3.1 if flee_t > 0.0 else 1.0)
		var next_t: float = float(b["t"]) + float(b["dir"]) * (spd / span_len) * delta
		if next_t >= 1.0:
			next_t = 1.0
			b["dir"] = -1.0
		elif next_t <= 0.0:
			next_t = 0.0
			b["dir"] = 1.0

		# Avoid clipping through patrolling canal barges & moored river barges
		if near_cam and not boat_obs.is_empty():
			var cand_p: Vector3 = pa.lerp(pb, next_t)
			var axis := (pb - pa).normalized()
			for ob: Dictionary in boat_obs:
				var dx: float = cand_p.x - float(ob["cx"])
				var dz: float = cand_p.z - float(ob["cz"])
				if absf(dx) < float(ob["hx"]) and absf(dz) < float(ob["hz"]):
					# Push gracefully away from the boat along the canal axis and reverse
					var away_dot: float = dx * axis.x + dz * axis.z
					var push_dir: float = 1.0 if away_dot >= 0.0 else -1.0
					b["dir"] = push_dir
					next_t = clampf(float(b["t"]) + push_dir * (maxf(spd * 2.4, 2.2) / span_len) * delta, 0.0, 1.0)
					break

		b["t"] = next_t

		if not near_cam:
			continue

		cur_p = pa.lerp(pb, next_t)
		var ph: float = float(b["phase"])
		var bob: float = sin(t_now * (5.2 if flee_t > 0.0 else 2.1) + ph) * (0.045 if flee_t > 0.0 else 0.022)
		bnode.position = Vector3(cur_p.x, float(b["water_y"]) + bob, cur_p.z)

		var move_dir := (pb - pa) * float(b["dir"])
		bnode.rotation.y = atan2(move_dir.x, move_dir.z)

		# Flare wings when startled / fleeing
		var wl: Node3D = b["wing_l"]
		var wr: Node3D = b["wing_r"]
		var flap := (0.48 + 0.34 * sin(t_now * 19.0 + ph)) if flee_t > 0.0 else 0.04
		wl.rotation.z = flap
		wr.rotation.z = -flap

		# Soft trailing V-wake ripples
		var wacc: float = float(b["wake_acc"]) + delta
		var wake_interval: float = 0.22 if flee_t > 0.0 else 0.65
		if wacc >= wake_interval:
			wacc = 0.0
			_spawn_ripple(rig, cur_p, 0.85, 0.85 if bool(b["is_swan"]) else 0.60)
		b["wake_acc"] = wacc

	# 1b. Animate Standing Marsh Grey Herons (alert sentinel bob + startled wing-flare hop)
	for h: Dictionary in rig.get("herons", []):
		var hp3: Vector3 = h["home_p3"]
		var hdcx := hp3.x - cam_focus.x
		var hdcz := hp3.z - cam_focus.z
		var hnear: bool = (hdcx * hdcx + hdcz * hdcz) <= CULL_DIST_SQ
		var hnode: Node3D = h["root"]
		hnode.visible = hnear
		if not hnear:
			continue
		var st_t: float = maxf(0.0, float(h["startle_t"]) - delta)
		if st_t <= 0.05:
			var trig := false
			if boy_vis and Vector2(boy_pos_3d.x - hp3.x, boy_pos_3d.z - hp3.z).length() < 4.2:
				trig = true
			elif rope_active and rope_tip_3d.is_finite() and Vector2(rope_tip_3d.x - hp3.x, rope_tip_3d.z - hp3.z).length() < 5.8:
				trig = true
			if trig:
				st_t = 1.4
				_spawn_ripple(rig, hp3, 0.90, 1.15)
				_play_splash_throttled(-11.0)
		h["startle_t"] = st_t
		var hph: float = float(h["phase"])
		var hop_y: float = sin((st_t / 1.4) * PI) * 0.42 if st_t > 0.0 else 0.0
		hnode.position = Vector3(hp3.x, hp3.y + hop_y, hp3.z)
		hnode.rotation.y = float(h["base_yaw"]) + sin(t_now * 0.75 + hph) * 0.24
		var hwl: Node3D = h["wing_l"]
		var hwr: Node3D = h["wing_r"]
		var hflap: float = (0.55 + 0.36 * sin(t_now * 16.0 + hph)) if st_t > 0.0 else 0.03
		hwl.rotation.z = hflap
		hwr.rotation.z = -hflap

	# 2. Step Jumping Silver Fish
	for f: Dictionary in rig.get("fishes", []):
		var cx: float = (float(f["min_x"]) + float(f["max_x"])) * 0.5
		var cz: float = (float(f["min_z"]) + float(f["max_z"])) * 0.5
		var dcx := cx - cam_focus.x
		var dcz := cz - cam_focus.z
		var fnode: Node3D = f["node"]
		if (dcx * dcx + dcz * dcz) > (CULL_DIST_SQ * 1.45):
			fnode.visible = false
			continue

		if bool(f["active"]):
			var nt: float = float(f["t"]) + delta / maxf(0.15, float(f["dur"]))
			if nt >= 1.0:
				f["active"] = false
				fnode.visible = false
				f["cooldown"] = 2.2 + fmod(t_now * 1.37 + float(f["seed"]), 3.4)
				_spawn_ripple(rig, f["end_p"], 0.95, 1.05)
				_play_splash_throttled(-14.0)
			else:
				f["t"] = nt
				var p0: Vector3 = f["start_p"]
				var p1: Vector3 = f["end_p"]
				var p := p0.lerp(p1, nt)
				var h: float = sin(nt * PI) * float(f["arc_h"])
				p.y = float(f["water_y"]) + h - 0.06
				fnode.position = p
				var fwd := p1 - p0
				fnode.rotation.y = atan2(fwd.x, fwd.z)
				# Pitch nose up on ascent, nose down on dive
				fnode.rotation.x = -cos(nt * PI) * 0.72
				fnode.visible = true
		else:
			var cd: float = float(f["cooldown"]) - delta
			# Interactive scatter: Boy wading/near bank or rope cast triggers immediate darting leap!
			var startled := false
			var threat_p := Vector3.ZERO
			if boy_vis:
				var clx := clampf(boy_pos_3d.x, float(f["min_x"]), float(f["max_x"]))
				var clz := clampf(boy_pos_3d.z, float(f["min_z"]), float(f["max_z"]))
				if Vector2(boy_pos_3d.x - clx, boy_pos_3d.z - clz).length() < 4.6 and cd < 2.2:
					startled = true
					threat_p = Vector3(clx, float(f["water_y"]), clz)
			if not startled and rope_active and rope_tip_3d.is_finite():
				var rx := clampf(rope_tip_3d.x, float(f["min_x"]), float(f["max_x"]))
				var rz := clampf(rope_tip_3d.z, float(f["min_z"]), float(f["max_z"]))
				if Vector2(rope_tip_3d.x - rx, rope_tip_3d.z - rz).length() < 6.8:
					startled = true
					threat_p = Vector3(rx, float(f["water_y"]), rz)

			if startled or cd <= 0.0:
				var sd: int = int(f["seed"]) + int(t_now * 17.0)
				f["seed"] = sd
				var u1 := fmod(absf(sin(float(sd) * 12.9898) * 43758.5453), 1.0)
				var u2 := fmod(absf(sin(float(sd) * 78.233) * 19341.213), 1.0)
				var sx: float = threat_p.x if startled else lerpf(float(f["min_x"]), float(f["max_x"]), u1)
				var sz: float = threat_p.z if startled else lerpf(float(f["min_z"]), float(f["max_z"]), u2)
				var ang := u1 * TAU
				if startled:
					var away := Vector2(sx - boy_pos_3d.x, sz - boy_pos_3d.z)
					if away.length_squared() > 0.01:
						ang = atan2(away.y, away.x) + (u2 - 0.5) * 0.9
				var jump_dist: float = 1.65 if startled else 1.15
				var ex := clampf(sx + cos(ang) * jump_dist, float(f["min_x"]), float(f["max_x"]))
				var ez := clampf(sz + sin(ang) * jump_dist, float(f["min_z"]), float(f["max_z"]))
				f["start_p"] = Vector3(sx, float(f["water_y"]), sz)
				f["end_p"] = Vector3(ex, float(f["water_y"]), ez)
				f["arc_h"] = 0.72 if startled else 0.52
				f["dur"] = 0.46 if startled else 0.62
				f["t"] = 0.0
				f["active"] = true
				f["cooldown"] = 1.5
				_spawn_ripple(rig, f["start_p"], 0.80, 0.95)
				if startled:
					_play_splash_throttled(-10.0)
			else:
				f["cooldown"] = cd

	# 3. Animate Expanding Water Ripple Rings
	for rp: Dictionary in rig.get("ripples", []):
		if not bool(rp["active"]):
			continue
		var age: float = float(rp["age"]) + delta
		var max_age: float = float(rp["max_age"])
		var spr: Sprite3D = rp["spr"]
		if age >= max_age:
			rp["active"] = false
			spr.visible = false
		else:
			rp["age"] = age
			var frac: float = age / max_age
			var sc: float = float(rp["base_scale"]) * (0.35 + frac * 1.45)
			spr.scale = Vector3(sc, sc, sc)
			spr.modulate.a = (1.0 - frac) * 0.72
