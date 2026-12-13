extends RefCounted

## Faithful 3D Architectural Composer for Medieval Flemish Houses & Landmarks
## Matches the exact 2D sprite recipes from kit_buildings.py and
## sprite_world_buildings.py: corner quoins, half-timber framing, shuttered
## leaded windows, flower boxes, striped cloth shop awnings, stocked market
## stalls, wrought-iron guild signs, dormer lucarnes, cargo hoists & chimneys.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")

const TEX_DIR := "res://assets/hd2d/textures/"
const TEX_STONE := TEX_DIR + "tex_weir_stone.png"
const TEX_LIMESTONE := TEX_DIR + "tex_limestone_ashlar.png"
const TEX_FLAGSTONE := TEX_DIR + "tex_cobble_flagstone.png"
const TEX_BRICK := TEX_DIR + "tex_flemish_brick.png"
const TEX_PLASTER := TEX_DIR + "tex_plaster_timber.png"
const TEX_WATTLE := TEX_DIR + "tex_wattle_plaster.png"
const TEX_TIMBER := TEX_DIR + "tex_dark_timber.png"
const TEX_OAK := TEX_DIR + "tex_oak_planks.png"
const TEX_CLAY_ROOF := TEX_DIR + "tex_clay_roof.png"
const TEX_SLATE_ROOF := TEX_DIR + "tex_slate_roof.png"
const TEX_SHINGLES := TEX_DIR + "tex_wood_shingles.png"
const TEX_THATCH := TEX_DIR + "tex_straw_thatch.png"
const TEX_SPEKLAGEN := TEX_DIR + "tex_louvain_speklagen.png"
const TEX_TRACERY := TEX_DIR + "tex_gothic_tracery.png"
const TEX_LEADED_GLASS := TEX_DIR + "tex_leaded_glass.png"
const TEX_CANVAS := TEX_DIR + "tex_woven_canvas.png"
const TEX_IRON := TEX_DIR + "tex_wrought_iron.png"
const TEX_LEAF := TEX_DIR + "tex_leaf_canopy.png"
const TEX_BARK := TEX_DIR + "tex_tree_bark.png"

static var _roof_mesh_cache: Dictionary = {}
static var _gable_mesh_cache: Dictionary = {}
static var _leaded_mat_cache: Dictionary = {}

# 4 shared pooled dusk-window material buckets staggered by house hash so houses
# light up organically one by one as dusk falls without multiplying draw calls!
const DUSK_BUCKET_COUNT := 4
const DUSK_BUCKET_SPECS: Array[Dictionary] = [
	{"lo": 0.12, "hi": 0.54, "emit": Color(1.00, 0.74, 0.34), "max_e": 1.24, "phase": 0.3},
	{"lo": 0.24, "hi": 0.68, "emit": Color(0.98, 0.68, 0.29), "max_e": 1.16, "phase": 1.9},
	{"lo": 0.36, "hi": 0.80, "emit": Color(0.96, 0.62, 0.25), "max_e": 1.10, "phase": 3.5},
	{"lo": 0.48, "hi": 0.92, "emit": Color(0.94, 0.56, 0.22), "max_e": 1.04, "phase": 5.1},
]
const DAY_GLASS_ALBEDO := Color(0.32, 0.38, 0.46)
static var _dusk_window_buckets: Array[StandardMaterial3D] = []
static var _last_window_lantern_gain: float = -1.0
static var _last_window_sync_t: float = -10.0


static func _emit_quad_cw(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	n_out: Vector3
) -> void:
	var n := n_out.normalized()
	var outward := (p2 - p0).cross(p1 - p0).dot(n) >= 0.0
	if outward:
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv1); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(uv3); st.add_vertex(p3)
	else:
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(uv1); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv3); st.add_vertex(p3)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)


static func _emit_tri_cw(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	n_out: Vector3
) -> void:
	var n := n_out.normalized()
	var outward := (p2 - p0).cross(p1 - p0).dot(n) >= 0.0
	if outward:
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv1); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
	else:
		st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(uv1); st.add_vertex(p1)


static func _ensure_dusk_window_buckets() -> void:
	if _dusk_window_buckets.size() == DUSK_BUCKET_COUNT:
		return
	_dusk_window_buckets.clear()
	var gtex := HD2DLib.load_png(TEX_LEADED_GLASS, false)
	var ntex := HD2DLib.load_png(TEX_LEADED_GLASS.get_basename() + "_n.png", false)
	for i in range(DUSK_BUCKET_COUNT):
		var spec: Dictionary = DUSK_BUCKET_SPECS[i]
		var emit_col: Color = Color(spec["emit"])
		var mat := StandardMaterial3D.new()
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.albedo_texture = gtex
		mat.albedo_color = DAY_GLASS_ALBEDO
		if ntex != null:
			mat.normal_enabled = true
			mat.normal_texture = ntex
			mat.normal_scale = 0.90
		mat.roughness = 0.26
		mat.metallic = 0.10
		mat.emission_enabled = true
		mat.emission = emit_col
		mat.emission_texture = gtex
		mat.set_meta("dynamic_emissive", true)
		# Keep <= 0.01 during synchronous diorama build so HD2DMeshBatcher preserves
		# this exact live pooled StandardMaterial3D reference when merging static chunks!
		mat.emission_energy_multiplier = 0.005
		_dusk_window_buckets.append(mat)
	_last_window_lantern_gain = -1.0


static func get_dusk_window_mat(bucket_idx: int) -> StandardMaterial3D:
	_ensure_dusk_window_buckets()
	var mat: StandardMaterial3D = _dusk_window_buckets[posmod(bucket_idx, DUSK_BUCKET_COUNT)]
	# Temporarily park <= 0.01 while a chunk is being built & baked synchronously;
	# HD2DWeatherArchitecture.sync_rig immediately restores the live dusk ramp.
	if mat.emission_energy_multiplier > 0.009:
		mat.emission_energy_multiplier = 0.005
		_last_window_lantern_gain = -1.0
	return mat


static func compute_house_window_bucket(foot_pos_3d: Vector3, salt: String = "") -> int:
	var h: int = int(floor(foot_pos_3d.x * 1.73 + foot_pos_3d.z * 2.91)) + int(salt.hash())
	return posmod(h, DUSK_BUCKET_COUNT)


static func sync_dusk_window_materials(lantern_gain: float, t_now: float) -> void:
	if _dusk_window_buckets.size() != DUSK_BUCKET_COUNT:
		return
	var g: float = clampf(lantern_gain, 0.0, 1.0)
	if absf(g - _last_window_lantern_gain) < 0.004 and absf(t_now - _last_window_sync_t) < 0.08 and g <= 0.10:
		return
	_last_window_lantern_gain = g
	_last_window_sync_t = t_now
	for i in range(DUSK_BUCKET_COUNT):
		var mat: StandardMaterial3D = _dusk_window_buckets[i]
		if mat == null:
			continue
		var spec: Dictionary = DUSK_BUCKET_SPECS[i]
		var lo: float = float(spec["lo"])
		var hi: float = float(spec["hi"])
		var emit_col: Color = Color(spec["emit"])
		var max_e: float = float(spec["max_e"])
		var ph: float = float(spec["phase"])
		var u: float = clampf((g - lo) / maxf(0.001, hi - lo), 0.0, 1.0)
		var b_gain: float = u * u * (3.0 - 2.0 * u)
		var breath: float = 1.0 + (0.045 * sin(t_now * 2.7 + ph) + 0.025 * cos(t_now * 5.3 + ph * 1.4)) * b_gain
		var lit_albedo: Color = emit_col.lerp(Color(1.0, 0.92, 0.76), 0.24)
		mat.albedo_color = DAY_GLASS_ALBEDO.lerp(lit_albedo, b_gain)
		mat.emission = emit_col
		mat.emission_energy_multiplier = lerpf(0.03, max_e, b_gain) * breath
		mat.roughness = lerpf(0.24, 0.34, b_gain)


static func _get_leaded_glass_mat(emit_col: Color, energy: float = 0.68) -> StandardMaterial3D:
	var key := "%s|%.2f" % [emit_col.to_html(false), snappedf(energy, 0.05)]
	if _leaded_mat_cache.has(key):
		return _leaded_mat_cache[key]
	if _leaded_mat_cache.size() >= 64:
		_leaded_mat_cache.clear()
	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var gtex := HD2DLib.load_png(TEX_LEADED_GLASS, false)
	var ntex := HD2DLib.load_png(TEX_LEADED_GLASS.get_basename() + "_n.png", false)
	mat.albedo_texture = gtex
	mat.albedo_color = Color(
		clampf(emit_col.r * 1.02, 0.72, 1.0),
		clampf(emit_col.g * 0.96, 0.65, 1.0),
		clampf(emit_col.b * 0.85, 0.45, 0.96)
	)
	if ntex != null:
		mat.normal_enabled = true
		mat.normal_texture = ntex
		mat.normal_scale = 0.90
	mat.roughness = 0.30
	mat.metallic = 0.08
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emit_col
		mat.emission_texture = gtex
		mat.emission_energy_multiplier = energy
	_leaded_mat_cache[key] = mat
	return mat


static func _get_pitched_roof_mesh(w: float, roof_h: float, d: float, uv_dens: float = 0.62, eave_x: float = 0.16, eave_z: float = 0.24) -> ArrayMesh:
	var qw := snappedf(w, 0.05)
	var qh := snappedf(roof_h, 0.05)
	var qd := snappedf(d, 0.05)
	var qu := snappedf(uv_dens, 0.05)
	var key := "%.2f|%.2f|%.2f|%.2f|%.2f|%.2f" % [qw, qh, qd, qu, eave_x, eave_z]
	if _roof_mesh_cache.has(key):
		return _roof_mesh_cache[key]
	if _roof_mesh_cache.size() >= 256:
		_roof_mesh_cache.clear()

	var hw := qw * 0.5 + eave_x
	var hd := qd * 0.5 + eave_z
	var eave_y := -0.06
	var thick := 0.13
	var slope_len := sqrt(hd * hd + (qh - eave_y) * (qh - eave_y))
	var u_span := (hw * 2.0) * qu
	var v_span := slope_len * qu

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Outward slope normals for +Z (south/front) and -Z (north/back) roof planes
	var n_front := Vector3(0.0, hd, qh - eave_y).normalized()
	var n_back := Vector3(0.0, hd, -(qh - eave_y)).normalized()

	# Top ridge & eaves (offset upward by roof thickness along vertical for clean miter at peak)
	var r_tl := Vector3(-hw, qh + thick, 0.0)
	var r_tr := Vector3(hw, qh + thick, 0.0)
	var f_tl := Vector3(-hw, eave_y + thick, hd)
	var f_tr := Vector3(hw, eave_y + thick, hd)
	var b_tl := Vector3(-hw, eave_y + thick, -hd)
	var b_tr := Vector3(hw, eave_y + thick, -hd)

	# Underside ridge & eaves
	var r_bl := Vector3(-hw, qh, 0.0)
	var r_br := Vector3(hw, qh, 0.0)
	var f_bl := Vector3(-hw, eave_y, hd)
	var f_br := Vector3(hw, eave_y, hd)
	var b_bl := Vector3(-hw, eave_y, -hd)
	var b_br := Vector3(hw, eave_y, -hd)

	# 1. Front (+Z) pitched roof slope (v=0 at ridge -> v=v_span at eave so tiles overlap downhill)
	_emit_quad_cw(st, r_tl, r_tr, f_tr, f_tl, Vector2(0.0, 0.0), Vector2(u_span, 0.0), Vector2(u_span, v_span), Vector2(0.0, v_span), n_front)
	# 2. Back (-Z) pitched roof slope
	_emit_quad_cw(st, r_tr, r_tl, b_tl, b_tr, Vector2(0.0, 0.0), Vector2(u_span, 0.0), Vector2(u_span, v_span), Vector2(0.0, v_span), n_back)
	# 3. Underside soffits (visible from low camera angles)
	_emit_quad_cw(st, f_bl, f_br, r_br, r_bl, Vector2(0.0, 0.0), Vector2(u_span, 0.0), Vector2(u_span, v_span), Vector2(0.0, v_span), -n_front)
	_emit_quad_cw(st, b_br, b_bl, r_bl, r_br, Vector2(0.0, 0.0), Vector2(u_span, 0.0), Vector2(u_span, v_span), Vector2(0.0, v_span), -n_back)
	# 4. Front & back eave fascia edges
	var v_edge := thick * qu
	_emit_quad_cw(st, f_tl, f_tr, f_br, f_bl, Vector2(0.0, 0.0), Vector2(u_span, 0.0), Vector2(u_span, v_edge), Vector2(0.0, v_edge), Vector3(0.0, 0.0, 1.0))
	_emit_quad_cw(st, b_tr, b_tl, b_bl, b_br, Vector2(0.0, 0.0), Vector2(u_span, 0.0), Vector2(u_span, v_edge), Vector2(0.0, v_edge), Vector3(0.0, 0.0, -1.0))
	# 5. West (-X) & East (+X) roof barge edges
	_emit_quad_cw(st, r_tl, f_tl, f_bl, r_bl, Vector2(0.0, 0.0), Vector2(v_span, 0.0), Vector2(v_span, v_edge), Vector2(0.0, v_edge), Vector3(-1.0, 0.0, 0.0))
	_emit_quad_cw(st, b_tl, r_tl, r_bl, b_bl, Vector2(0.0, 0.0), Vector2(v_span, 0.0), Vector2(v_span, v_edge), Vector2(0.0, v_edge), Vector3(-1.0, 0.0, 0.0))
	_emit_quad_cw(st, f_tr, r_tr, r_br, f_br, Vector2(0.0, 0.0), Vector2(v_span, 0.0), Vector2(v_span, v_edge), Vector2(0.0, v_edge), Vector3(1.0, 0.0, 0.0))
	_emit_quad_cw(st, r_tr, b_tr, b_br, r_br, Vector2(0.0, 0.0), Vector2(v_span, 0.0), Vector2(v_span, v_edge), Vector2(0.0, v_edge), Vector3(1.0, 0.0, 0.0))

	st.generate_tangents()
	st.index()
	var am := st.commit()
	_roof_mesh_cache[key] = am
	return am


static func _get_gable_ends_mesh(w: float, roof_h: float, d: float, uv_dens: float = 0.62) -> ArrayMesh:
	var qw := snappedf(w, 0.05)
	var qh := snappedf(roof_h, 0.05)
	var qd := snappedf(d, 0.05)
	var qu := snappedf(uv_dens, 0.05)
	var key := "%.2f|%.2f|%.2f|%.2f" % [qw, qh, qd, qu]
	if _gable_mesh_cache.has(key):
		return _gable_mesh_cache[key]
	if _gable_mesh_cache.size() >= 256:
		_gable_mesh_cache.clear()

	var hw := qw * 0.5
	var hd := qd * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# West (-X) gable triangle matching wall face
	_emit_tri_cw(
		st,
		Vector3(-hw, 0.0, -hd),
		Vector3(-hw, 0.0, hd),
		Vector3(-hw, qh + 0.04, 0.0),
		Vector2(0.0, qh * qu),
		Vector2(qd * qu, qh * qu),
		Vector2(hd * qu, 0.0),
		Vector3(-1.0, 0.0, 0.0)
	)
	# East (+X) gable triangle
	_emit_tri_cw(
		st,
		Vector3(hw, 0.0, hd),
		Vector3(hw, 0.0, -hd),
		Vector3(hw, qh + 0.04, 0.0),
		Vector2(0.0, qh * qu),
		Vector2(qd * qu, qh * qu),
		Vector2(hd * qu, 0.0),
		Vector3(1.0, 0.0, 0.0)
	)
	st.generate_tangents()
	st.index()
	var am := st.commit()
	_gable_mesh_cache[key] = am
	return am


static func _make_pitched_roof_node(w: float, roof_h: float, d: float, tex_path: String, uv_dens: float = 0.62, tint: Color = Color.WHITE, eave_x: float = 0.16, eave_z: float = 0.24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_pitched_roof_mesh(w, roof_h, d, uv_dens, eave_x, eave_z)
	mi.material_override = HD2DLib.make_surface_material(tex_path, uv_dens, 0.84, tint, false)
	return mi


static func _make_gable_ends_node(w: float, roof_h: float, d: float, tex_path: String, uv_dens: float = 0.62, tint: Color = Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_gable_ends_mesh(w, roof_h, d, uv_dens)
	mi.material_override = HD2DLib.make_surface_material(tex_path, uv_dens, 0.88, tint, false)
	return mi


static func _palette_color(key: String) -> Color:
	match key:
		"E1": return Color(0.18, 0.44, 0.28)
		"R1": return Color(0.56, 0.20, 0.18)
		"R3": return Color(0.84, 0.26, 0.24)
		"U1": return Color(0.20, 0.34, 0.56)
		"I0", "I1": return Color(0.24, 0.26, 0.32)
		"T2": return Color(0.46, 0.30, 0.18)
		"Y2": return Color(0.92, 0.74, 0.24)
		"L0": return Color(0.92, 0.88, 0.78)
		"G2": return Color(0.24, 0.52, 0.24)
		_: return Color(0.32, 0.22, 0.15)


static func _awning_pair(key: String) -> Array[Color]:
	match key:
		"crimson": return [Color(0.68, 0.18, 0.16), Color(0.92, 0.88, 0.78)]
		"ochre": return [Color(0.80, 0.58, 0.20), Color(0.92, 0.88, 0.78)]
		"emerald": return [Color(0.18, 0.48, 0.30), Color(0.92, 0.88, 0.78)]
		"navy": return [Color(0.18, 0.30, 0.52), Color(0.92, 0.88, 0.78)]
		_: return [Color(0.68, 0.18, 0.16), Color(0.92, 0.88, 0.78)]


static func _get_recipe(tex_name: String, wall_tex_in: String, roof_tex_in: String, half_timber_in: bool) -> Dictionary:
	var b := tex_name.get_file().to_lower()
	var rec := {
		"wall_tex": wall_tex_in,
		"wall_tint": Color.WHITE,
		"roof_tex": roof_tex_in,
		"roof_tint": Color.WHITE,
		"half_timber": half_timber_in,
		"full_timber": false,
		"roof_style": "stepped_center",
		"shutter": "E1",
		"flower": "R3",
		"awning": "",
		"stall": "",
		"sign": "",
		"hoist": false,
		"double_door": false,
		"gothic_door": false,
		"dormers": 0,
		"chimney": true,
		"porch_lantern": false,
		"banners": false,
		"woodstack": false,
		"ivy": false,
		"ropewalk": false,
		"lancet": false,
		"upper_windows": true,
	}

	match b:
		"city_house_4a.png", "city_leuven_house_4a.png":
			rec["wall_tex"] = TEX_PLASTER if b == "city_house_4a.png" else TEX_STONE
			rec["wall_tint"] = Color.WHITE if b == "city_house_4a.png" else Color(1.06, 0.96, 0.80)
			rec["half_timber"] = (b == "city_house_4a.png")
			rec["roof_tex"] = TEX_CLAY_ROOF if b == "city_house_4a.png" else TEX_SLATE_ROOF
			rec["shutter"] = "E1" if b == "city_house_4a.png" else "I1"
			rec["flower"] = "R3"
			rec["ivy"] = true
		"city_house_4b.png", "city_leuven_house_4b.png":
			rec["wall_tex"] = TEX_BRICK if b == "city_house_4b.png" else TEX_SPEKLAGEN
			rec["roof_tex"] = TEX_SLATE_ROOF if b == "city_house_4b.png" else TEX_CLAY_ROOF
			rec["roof_style"] = "dormer" if b == "city_house_4b.png" else "stepped_center"
			rec["shutter"] = "U1" if b == "city_house_4b.png" else "T2"
			rec["flower"] = "Y2"
			rec["gothic_door"] = (b == "city_house_4b.png")
			rec["dormers"] = 2 if b == "city_house_4b.png" else 0
			rec["hoist"] = (b == "city_leuven_house_4b.png")
			rec["woodstack"] = true
		"city_cottage_4c.png", "city_leuven_cottage_4c.png", "bldg_covert_cottage.png":
			rec["wall_tex"] = TEX_PLASTER
			rec["wall_tint"] = Color(0.98, 0.90, 0.72) if b != "bldg_covert_cottage.png" else Color(0.92, 0.88, 0.80)
			rec["half_timber"] = true
			rec["full_timber"] = true
			rec["roof_tex"] = TEX_THATCH
			rec["roof_style"] = "pitched"
			rec["shutter"] = "R1" if b == "city_cottage_4c.png" else "E1"
			rec["flower"] = "R3" if b == "city_cottage_4c.png" else "Y2"
			rec["woodstack"] = true
			rec["upper_windows"] = false
		"city_bakery_5a.png", "city_leuven_bakery_5a.png", "building_baker.png":
			rec["wall_tex"] = TEX_BRICK if b != "building_baker.png" else TEX_PLASTER
			rec["wall_tint"] = Color(1.06, 0.90, 0.86)
			rec["roof_tex"] = TEX_CLAY_ROOF
			rec["roof_style"] = "stepped_center"
			rec["shutter"] = "E1"
			rec["awning"] = "crimson"
			rec["stall"] = "bread"
			rec["sign"] = "bread"
			rec["hoist"] = (b != "building_baker.png")
			rec["porch_lantern"] = true
		"city_tavern_6a.png", "city_leuven_tavern_6a.png":
			rec["wall_tex"] = TEX_PLASTER
			rec["half_timber"] = true
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_tint"] = Color(0.84, 0.96, 0.84)
			rec["roof_style"] = "dormer"
			rec["shutter"] = "R1"
			rec["flower"] = "Y2"
			rec["awning"] = "ochre"
			rec["stall"] = "herb"
			rec["sign"] = "tankard"
			rec["double_door"] = true
			rec["dormers"] = 2
			rec["porch_lantern"] = true
			rec["ivy"] = true
		"city_manor_7a.png", "city_leuven_manor_7a.png":
			rec["wall_tex"] = TEX_BRICK if b == "city_manor_7a.png" else TEX_SPEKLAGEN
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "twin_gable"
			rec["shutter"] = "U1"
			rec["flower"] = "L0"
			rec["awning"] = "navy"
			rec["sign"] = "scroll"
			rec["double_door"] = true
			rec["hoist"] = true
			rec["porch_lantern"] = true
		"city_guild_7b.png":
			rec["wall_tex"] = TEX_TRACERY
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_tint"] = Color(0.84, 0.95, 0.84)
			rec["roof_style"] = "stepped_center"
			rec["shutter"] = "E1"
			rec["awning"] = "emerald"
			rec["stall"] = "fish"
			rec["sign"] = "anchor"
			rec["gothic_door"] = true
			rec["lancet"] = true
			rec["hoist"] = true
		"city_weavers_6b.png":
			rec["wall_tex"] = TEX_BRICK
			rec["roof_tex"] = TEX_CLAY_ROOF
			rec["roof_style"] = "stepped_center"
			rec["shutter"] = "U1"
			rec["flower"] = "Y2"
			rec["awning"] = "navy"
			rec["stall"] = "cloth"
			rec["sign"] = "cloth"
			rec["double_door"] = true
			rec["hoist"] = true
		"city_garrison_7c.png", "city_leuven_garrison_7c.png":
			rec["wall_tex"] = TEX_TRACERY
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "dormer"
			rec["shutter"] = "I0"
			rec["sign"] = "shield"
			rec["double_door"] = true
			rec["banners"] = true
			rec["lancet"] = true
			rec["dormers"] = 2
		"city_louvain_scholar_5a.png", "city_leuven_begijnhof_5a.png":
			rec["wall_tex"] = TEX_SPEKLAGEN
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "dormer"
			rec["shutter"] = "U1"
			rec["flower"] = "Y2"
			rec["gothic_door"] = true
			rec["lancet"] = true
			rec["sign"] = "scroll"
			rec["dormers"] = 2
			rec["ivy"] = true
		"city_louvain_dyer_5b.png":
			rec["wall_tex"] = TEX_PLASTER
			rec["wall_tint"] = Color(0.98, 0.88, 0.70)
			rec["half_timber"] = true
			rec["full_timber"] = true
			rec["roof_tex"] = TEX_CLAY_ROOF
			rec["roof_style"] = "stepped_center"
			rec["shutter"] = "E1"
			rec["awning"] = "crimson"
			rec["stall"] = "cloth"
			rec["sign"] = "cloth"
			rec["hoist"] = true
			rec["woodstack"] = true
		"city_louvain_mason_4a.png":
			rec["wall_tex"] = TEX_STONE
			rec["wall_tint"] = Color(1.06, 0.96, 0.80)
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "stepped_center"
			rec["shutter"] = "T2"
			rec["woodstack"] = true
			rec["ivy"] = true
			rec["upper_windows"] = false
		"building_house.png":
			rec["wall_tex"] = TEX_PLASTER
			rec["half_timber"] = true
			rec["full_timber"] = true
			rec["roof_tex"] = TEX_CLAY_ROOF
			rec["roof_style"] = "dormer"
			rec["shutter"] = "E1"
			rec["flower"] = "R3"
			rec["dormers"] = 2
			rec["porch_lantern"] = true
			rec["upper_windows"] = false
		"building_warehouse.png":
			rec["wall_tex"] = TEX_BRICK
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "stepped_center"
			rec["shutter"] = "T2"
			rec["double_door"] = true
			rec["gothic_door"] = true
			rec["hoist"] = true
			rec["chimney"] = false
		"building_ropewalk.png":
			rec["wall_tex"] = TEX_TIMBER
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "dormer"
			rec["dormers"] = 2
			rec["ropewalk"] = true
			rec["chimney"] = false
			rec["upper_windows"] = false
		"bldg_covert_lodge.png":
			rec["wall_tex"] = TEX_TIMBER
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "dormer"
			rec["shutter"] = "E1"
			rec["flower"] = "Y2"
			rec["double_door"] = true
			rec["dormers"] = 2
			rec["porch_lantern"] = true
		"bldg_feed_barn.png":
			rec["wall_tex"] = TEX_BRICK
			rec["roof_tex"] = TEX_THATCH
			rec["roof_style"] = "pitched"
			rec["double_door"] = true
			rec["hoist"] = true
			rec["woodstack"] = true
		"bldg_beguinage_court.png":
			rec["wall_tex"] = TEX_PLASTER
			rec["half_timber"] = true
			rec["roof_tex"] = TEX_SLATE_ROOF
			rec["roof_style"] = "dormer"
			rec["shutter"] = "E1"
			rec["flower"] = "L0"
			rec["gothic_door"] = true
			rec["lancet"] = true
			rec["dormers"] = 2
		"bldg_bruges_belfry.png", "bldg_bruges_cathedral.png", "bldg_bruges_keep.png", "bldg_louvain_stadhuis.png", "bldg_louvain_st_peters.png", "bldg_louvain_lakenhalle.png", "bldg_louvain_abbey.png":
			rec["roof_style"] = "twin_gable"
			rec["lancet"] = true
			rec["gothic_door"] = true
			rec["double_door"] = true
			rec["banners"] = true
			rec["dormers"] = 2
			rec["chimney"] = false
	return rec


static func _add_window_3d(
	b: Node3D,
	pos: Vector3,
	win_sz: Vector2,
	emit_col: Color,
	shutter_key: String,
	flower_key: String,
	is_lancet: bool,
	has_flowerbox: bool,
	window_bucket: int = -1
) -> void:
	var dark_oak := Color(0.18, 0.12, 0.08)
	var glass_tint := Color(
		clampf(emit_col.r * 0.94, 0.55, 1.0),
		clampf(emit_col.g * 0.72, 0.42, 0.85),
		clampf(emit_col.b * 0.36, 0.16, 0.45)
	)
	var frame_tex := TEX_LIMESTONE if is_lancet else TEX_TIMBER
	var frame := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.14, win_sz.y + 0.14, 0.06), frame_tex, 0.90, 0.88)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.position = pos + Vector3(0.0, 0.0, 0.024)
	b.add_child(frame)

	# Diamond-quarry leaded medieval window glass driven smoothly by pooled dusk-window buckets
	var glass := MeshInstance3D.new()
	glass.mesh = MeshBatcher.make_uv_box_mesh(Vector3(win_sz.x, win_sz.y, 0.03), 1.45)
	glass.material_override = get_dusk_window_mat(window_bucket) if window_bucket >= 0 else _get_leaded_glass_mat(glass_tint, 0.64)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = pos + Vector3(0.0, 0.0, 0.055)
	b.add_child(glass)

	var v_bar := HD2DLib.make_color_box(Vector3(0.045, win_sz.y + 0.02, 0.025), dark_oak, 0.86)
	v_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v_bar.position = pos + Vector3(0.0, 0.0, 0.076)
	b.add_child(v_bar)
	var h_bar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.02, 0.045, 0.025), dark_oak, 0.86)
	h_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h_bar.position = pos + Vector3(0.0, 0.0, 0.082)
	b.add_child(h_bar)

	# Carved stone or timber drip-lintel header above every window
	var lintel := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.24, 0.09, 0.09), TEX_LIMESTONE if is_lancet else TEX_TIMBER, 0.90, 0.88)
	lintel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lintel.position = pos + Vector3(0.0, win_sz.y * 0.5 + 0.09, 0.042)
	b.add_child(lintel)

	if not is_lancet and not shutter_key.is_empty():
		var sh_c := _palette_color(shutter_key)
		var sh_w := 0.16
		for side: float in [-1.0, 1.0]:
			var hinge := Node3D.new()
			hinge.position = pos + Vector3(side * (win_sz.x * 0.5 + 0.05), 0.0, 0.032)
			hinge.add_to_group("hd2d_weather_shutter")
			hinge.set_meta("side", side)
			b.add_child(hinge)
			var shut := HD2DLib.make_textured_box(Vector3(sh_w, win_sz.y + 0.06, 0.045), TEX_OAK, 1.15, 0.86, sh_c)
			shut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shut.position = Vector3(side * 0.08, 0.0, 0.0)
			hinge.add_child(shut)
	else:
		var arch_cap := HD2DLib.make_textured_box(Vector3(win_sz.x * 0.64, 0.12, 0.07), TEX_LIMESTONE, 0.88, 0.90)
		arch_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arch_cap.position = pos + Vector3(0.0, win_sz.y * 0.5 + 0.17, 0.032)
		b.add_child(arch_cap)

	var sill := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.22, 0.08, 0.11), TEX_LIMESTONE if is_lancet else TEX_TIMBER, 0.88, 0.88)
	sill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sill.position = pos + Vector3(0.0, -win_sz.y * 0.5 - 0.07, 0.052)
	b.add_child(sill)

	if has_flowerbox:
		var box_y := pos.y - win_sz.y * 0.5 - 0.14
		var box_z := pos.z + 0.095
		var fbox := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.16, 0.13, 0.14), TEX_OAK, 1.15, 0.88, Color(0.76, 0.62, 0.48))
		fbox.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fbox.position = Vector3(pos.x, box_y, box_z)
		b.add_child(fbox)
		var flw_c := _palette_color(flower_key)
		for fi in range(3):
			var fx := pos.x + (float(fi) - 1.0) * (win_sz.x * 0.30)
			var bush := HD2DLib.make_textured_box(Vector3(0.15, 0.12, 0.12), TEX_LEAF, 1.40, 0.90, Color(0.92, 1.0, 0.86))
			bush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bush.position = Vector3(fx, box_y + 0.10, box_z + 0.01)
			bush.rotation_degrees.y = float(fi) * 24.0
			b.add_child(bush)
			var bloom := HD2DLib.make_color_box(Vector3(0.07, 0.07, 0.07), flw_c, 0.82)
			bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bloom.position = Vector3(fx + 0.02, box_y + 0.16, box_z + 0.03)
			b.add_child(bloom)


static func _add_door_3d(b: Node3D, w: float, d: float, is_double: bool, is_gothic: bool, has_lantern: bool) -> void:
	var dw := 1.18 if is_double else 0.78
	var dh := 1.48 if is_double else 1.38
	var fz := d * 0.5

	# Flagstone threshold step (bespoke dressed pavers instead of wall stone)
	var step := HD2DLib.make_textured_box(Vector3(dw + 0.34, 0.12, 0.32), TEX_FLAGSTONE, 0.78, 0.90)
	step.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	step.position = Vector3(0.0, 0.06, fz + 0.15)
	b.add_child(step)

	# Door casing (dressed Gobertange limestone arch + keystone for gothic, dark oak portal for cottages)
	var surr_w := dw + 0.26
	if is_gothic:
		var surr := HD2DLib.make_textured_box(Vector3(surr_w, dh + 0.16, 0.10), TEX_LIMESTONE, 0.82, 0.90)
		surr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surr.position = Vector3(0.0, 0.12 + (dh + 0.16) * 0.5, fz + 0.048)
		b.add_child(surr)
		var keystone := HD2DLib.make_textured_box(Vector3(0.22, 0.18, 0.13), TEX_LIMESTONE, 0.92, 0.88, Color(1.06, 1.03, 0.96))
		keystone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		keystone.position = Vector3(0.0, 0.12 + dh + 0.14, fz + 0.056)
		b.add_child(keystone)
	else:
		var surr2 := HD2DLib.make_textured_box(Vector3(surr_w, dh + 0.12, 0.09), TEX_TIMBER, 0.86, 0.88)
		surr2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surr2.position = Vector3(0.0, 0.12 + (dh + 0.12) * 0.5, fz + 0.042)
		b.add_child(surr2)
		var d_hood := HD2DLib.make_textured_box(Vector3(surr_w + 0.16, 0.10, 0.16), TEX_TIMBER, 0.88, 0.86)
		d_hood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d_hood.position = Vector3(0.0, 0.12 + dh + 0.12, fz + 0.075)
		b.add_child(d_hood)

	# Oak door planks & center seam / hammered wrought-iron straps
	var door_leaf := HD2DLib.make_textured_box(Vector3(dw, dh, 0.06), TEX_OAK, 0.95, 0.84, Color(0.84, 0.70, 0.56))
	door_leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	door_leaf.position = Vector3(0.0, 0.12 + dh * 0.5, fz + 0.088)
	b.add_child(door_leaf)

	if is_double:
		var seam := HD2DLib.make_color_box(Vector3(0.045, dh - 0.06, 0.03), Color(0.14, 0.10, 0.07), 0.88)
		seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seam.position = Vector3(0.0, 0.12 + dh * 0.5, fz + 0.122)
		b.add_child(seam)
	for hy: float in [0.46, 1.04]:
		var strap := HD2DLib.make_textured_box(Vector3(dw * 0.42, 0.06, 0.025), TEX_IRON, 1.4, 0.55)
		strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strap.position = Vector3(-dw * 0.22, hy, fz + 0.124)
		b.add_child(strap)
		if is_double:
			var strap_r := HD2DLib.make_textured_box(Vector3(dw * 0.42, 0.06, 0.025), TEX_IRON, 1.4, 0.55)
			strap_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			strap_r.position = Vector3(dw * 0.22, hy, fz + 0.124)
			b.add_child(strap_r)

	var handle := HD2DLib.make_color_box(Vector3(0.06, 0.06, 0.04), Color(0.90, 0.72, 0.24), 0.32, Color.BLACK, 0.0, 0.75)
	handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	handle.position = Vector3(dw * 0.28 if not is_double else 0.12, 0.76, fz + 0.132)
	b.add_child(handle)

	if has_lantern and w >= 1.8:
		var lx := -dw * 0.5 - 0.24
		var arm := HD2DLib.make_textured_box(Vector3(0.05, 0.05, 0.22), TEX_IRON, 1.5, 0.52)
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.position = Vector3(lx, 1.46, fz + 0.11)
		b.add_child(arm)
		var brace := HD2DLib.make_textured_box(Vector3(0.04, 0.04, 0.18), TEX_IRON, 1.5, 0.52)
		brace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		brace.position = Vector3(lx, 1.38, fz + 0.07)
		brace.rotation_degrees.x = -42.0
		b.add_child(brace)
		var hood := HD2DLib.make_textured_cylinder(0.02, 0.12, 0.09, TEX_IRON, 1.5, 0.50)
		hood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hood.position = Vector3(lx, 1.41, fz + 0.19)
		b.add_child(hood)
		var lant := HD2DLib.make_color_box(Vector3(0.12, 0.16, 0.12), Color(0.96, 0.80, 0.36), 0.28, Color(1.0, 0.76, 0.32), 1.4)
		lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lant.position = Vector3(lx, 1.29, fz + 0.19)
		b.add_child(lant)


static func _add_awning_and_stall(b: Node3D, bx: float, d: float, span_w: float, awning_key: String, stall_kind: String) -> void:
	var pair := _awning_pair(awning_key)
	var col_a: Color = pair[0]
	var col_b: Color = pair[1]
	var fz := d * 0.5
	var stripes := 4
	var sw := span_w / float(stripes)
	var awning_pivot := Node3D.new()
	awning_pivot.position = Vector3(bx, 1.32, fz + 0.02)
	awning_pivot.add_to_group("hd2d_weather_awning")
	awning_pivot.set_meta("kind", "shop")
	b.add_child(awning_pivot)
	for si in range(stripes):
		var col := col_a if (si % 2 == 0) else col_b
		var sx := -span_w * 0.5 + sw * (float(si) + 0.5)
		var cloth := HD2DLib.make_textured_box(Vector3(sw + 0.005, 0.055, 0.64), TEX_CANVAS, 1.25, 0.90, col)
		cloth.position = Vector3(sx, -0.08, 0.30)
		cloth.rotation_degrees.x = 18.0
		awning_pivot.add_child(cloth)
		var valance := HD2DLib.make_textured_box(Vector3(sw + 0.005, 0.12, 0.04), TEX_CANVAS, 1.25, 0.90, col.darkened(0.16))
		valance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		valance.position = Vector3(sx, -0.23, 0.59)
		awning_pivot.add_child(valance)
	# Timber awning support rafters under each end
	for ax: float in [-span_w * 0.46, span_w * 0.46]:
		var rafter := HD2DLib.make_textured_box(Vector3(0.055, 0.06, 0.56), TEX_TIMBER, 1.1, 0.88)
		rafter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rafter.position = Vector3(ax, -0.14, 0.24)
		rafter.rotation_degrees.x = -26.0
		awning_pivot.add_child(rafter)

	# Warm hearth/oven ember strip nestled beneath shop awning (glows at dusk/night/rain)
	var ember := HD2DLib.make_color_box(Vector3(span_w * 0.52, 0.14, 0.06), Color(0.96, 0.42, 0.12), 0.42, Color(1.0, 0.48, 0.12), 1.65)
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ember.position = Vector3(bx, 0.78, fz + 0.04)
	ember.add_to_group("hd2d_hearth_ember")
	ember.visible = false
	b.add_child(ember)

	# Wooden shop counter & wares below awning
	var cntr := HD2DLib.make_textured_box(Vector3(span_w - 0.08, 0.44, 0.40), TEX_TIMBER, 0.85, 0.88)
	cntr.position = Vector3(bx, 0.22, fz + 0.24)
	b.add_child(cntr)
	var top := HD2DLib.make_textured_box(Vector3(span_w, 0.07, 0.46), TEX_OAK, 0.85, 0.84)
	top.position = Vector3(bx, 0.47, fz + 0.24)
	b.add_child(top)

	if stall_kind == "bread":
		for li in range(3):
			var loaf := HD2DLib.make_textured_cylinder(0.08, 0.11, 0.18, TEX_THATCH, 1.4, 0.86, Color(0.96, 0.76, 0.44))
			loaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			loaf.rotation_degrees.z = 90.0
			loaf.position = Vector3(bx + (float(li) - 1.0) * 0.32, 0.56, fz + 0.25)
			b.add_child(loaf)
	elif stall_kind == "cloth":
		var b_cols := [Color(0.72, 0.22, 0.20), Color(0.22, 0.36, 0.58), Color(0.86, 0.68, 0.26)]
		for ci in range(3):
			var bolt := HD2DLib.make_textured_cylinder(0.08, 0.08, 0.26, TEX_CANVAS, 1.4, 0.88, b_cols[ci])
			bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bolt.rotation_degrees.x = 90.0
			bolt.position = Vector3(bx + (float(ci) - 1.0) * 0.30, 0.58, fz + 0.25)
			b.add_child(bolt)
	elif stall_kind == "fish":
		for fi in range(3):
			var fish := HD2DLib.make_textured_cylinder(0.03, 0.055, 0.24, TEX_SLATE_ROOF, 1.6, 0.42, Color(0.74, 0.88, 0.96))
			fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fish.rotation_degrees = Vector3(0.0, 14.0 * float(fi - 1), 90.0)
			fish.position = Vector3(bx + (float(fi) - 1.0) * 0.30, 0.54, fz + 0.25)
			b.add_child(fish)
	elif stall_kind == "herb":
		for hi in range(3):
			var pot := HD2DLib.make_textured_cylinder(0.085, 0.065, 0.12, TEX_BRICK, 1.5, 0.86, Color(0.86, 0.66, 0.54))
			pot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pot.position = Vector3(bx + (float(hi) - 1.0) * 0.30, 0.56, fz + 0.25)
			b.add_child(pot)
			var herb := HD2DLib.make_textured_box(Vector3(0.13, 0.11, 0.13), TEX_LEAF, 1.5, 0.90)
			herb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			herb.position = Vector3(bx + (float(hi) - 1.0) * 0.30, 0.66, fz + 0.25)
			herb.rotation_degrees.y = float(hi) * 28.0
			b.add_child(herb)


static func _add_guild_sign(b: Node3D, sx: float, sy: float, fz: float, sign_kind: String) -> void:
	var iron := Color(0.18, 0.19, 0.22)
	var arm := HD2DLib.make_color_box(Vector3(0.05, 0.05, 0.42), iron, 0.52, Color.BLACK, 0.0, 0.65)
	arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm.position = Vector3(sx, sy, fz + 0.21)
	b.add_child(arm)

	var board := HD2DLib.make_textured_box(Vector3(0.32, 0.32, 0.06), TEX_OAK, 0.90, 0.84)
	board.position = Vector3(sx, sy - 0.22, fz + 0.34)
	board.rotation_degrees.y = 90.0
	b.add_child(board)

	var emblem_col := Color(0.88, 0.70, 0.24)
	match sign_kind:
		"bread": emblem_col = Color(0.88, 0.66, 0.26)
		"tankard": emblem_col = Color(0.90, 0.72, 0.24)
		"cloth": emblem_col = Color(0.74, 0.22, 0.20)
		"anchor": emblem_col = Color(0.30, 0.46, 0.68)
		"scroll": emblem_col = Color(0.92, 0.88, 0.76)
		"shield": emblem_col = Color(0.68, 0.20, 0.18)
	var emblem := HD2DLib.make_color_box(Vector3(0.08, 0.16, 0.16), emblem_col, 0.45, Color.BLACK, 0.0, 0.35)
	emblem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emblem.position = Vector3(sx, sy - 0.22, fz + 0.34)
	b.add_child(emblem)


static func build(
	parent: Node3D,
	foot_pos_3d: Vector3,
	w: float,
	wall_h: float,
	roof_h: float,
	d: float,
	tex_name: String,
	wall_tex: String,
	roof_tex: String,
	half_timber_upper: bool = false,
	window_emissive: Color = Color(0.96, 0.72, 0.34)
) -> Node3D:
	var b := Node3D.new()
	b.position = foot_pos_3d
	parent.add_child(b)

	var rec := _get_recipe(tex_name, wall_tex, roof_tex, half_timber_upper)
	var house_bucket: int = compute_house_window_bucket(foot_pos_3d, tex_name)
	# Taverns, inns & bakeries light up in the earliest dusk bucket
	if bool(rec["porch_lantern"]):
		house_bucket = house_bucket % 2
	var use_wall: String = String(rec["wall_tex"])
	var wall_tint: Color = rec["wall_tint"]
	var use_roof: String = String(rec["roof_tex"])
	var roof_tint: Color = rec["roof_tint"]
	var use_ht: bool = bool(rec["half_timber"])
	var full_ht: bool = bool(rec["full_timber"])
	var roof_style: String = String(rec["roof_style"])
	var shutter_key: String = String(rec["shutter"])
	var flower_key: String = String(rec["flower"])

	# 1. Dressed Gobertange Ashlar Plinth & Rusticated Corner Quoins
	var plinth_h := 0.28
	var plinth_tex := TEX_LIMESTONE if (use_wall == TEX_TRACERY or use_wall == TEX_SPEKLAGEN) else TEX_STONE
	var plinth := HD2DLib.make_textured_box(Vector3(w + 0.10, plinth_h, d + 0.10), plinth_tex, 0.72, 0.92)
	plinth.position = Vector3(0.0, plinth_h * 0.5, 0.0)
	b.add_child(plinth)

	# Use pure wattle-and-daub plaster when 3D timber beams are mounted on top so no baked grid clashes!
	var ht_plaster_tex := TEX_WATTLE if (use_wall == TEX_PLASTER or use_ht or full_ht) else use_wall

	var body_h := maxf(0.45, wall_h - plinth_h)
	if bool(rec["ropewalk"]):
		# Open gallery ropewalk facade + timber posts + stretched hemp cords
		var core := HD2DLib.make_textured_box(Vector3(w - 0.12, body_h, d - 0.18), TEX_TIMBER, 0.65, 0.92, Color(0.42, 0.36, 0.30))
		core.position = Vector3(0.0, plinth_h + body_h * 0.5, -0.06)
		b.add_child(core)
		var post_cnt := clampi(int(round(w / 1.25)), 4, 9)
		for pi in range(post_cnt):
			var px := -w * 0.46 + (w * 0.92) * (float(pi) / maxf(1.0, float(post_cnt - 1)))
			var post := HD2DLib.make_textured_box(Vector3(0.16, body_h, 0.16), TEX_OAK, 0.82, 0.86)
			post.position = Vector3(px, plinth_h + body_h * 0.5, d * 0.5 - 0.02)
			b.add_child(post)
		for ry: float in [plinth_h + body_h * 0.34, plinth_h + body_h * 0.56]:
			var cord := HD2DLib.make_color_box(Vector3(w * 0.90, 0.045, 0.045), Color(0.76, 0.64, 0.42), 0.90)
			cord.position = Vector3(0.0, ry, d * 0.5 + 0.06)
			b.add_child(cord)
	elif full_ht:
		# Lower brick skirt + dressed limestone stringcourse + cream/ochre wattle-and-daub body
		var skirt_h := minf(0.42, body_h * 0.28)
		var skirt := HD2DLib.make_textured_box(Vector3(w + 0.03, skirt_h, d + 0.03), TEX_BRICK, 0.66, 0.88)
		skirt.position = Vector3(0.0, plinth_h + skirt_h * 0.5, 0.0)
		b.add_child(skirt)
		var band := HD2DLib.make_textured_box(Vector3(w + 0.08, 0.10, d + 0.08), TEX_LIMESTONE, 0.78, 0.90)
		band.position = Vector3(0.0, plinth_h + skirt_h + 0.05, 0.0)
		b.add_child(band)
		var up_h := maxf(0.4, body_h - skirt_h - 0.05)
		var upper := HD2DLib.make_textured_box(Vector3(w, up_h, d), TEX_WATTLE, 0.58, 0.88, wall_tint)
		upper.position = Vector3(0.0, plinth_h + skirt_h + 0.05 + up_h * 0.5, 0.0)
		b.add_child(upper)
	elif use_ht and wall_h >= 2.0:
		var low_h := body_h * 0.52
		var up_h := body_h * 0.48
		var lower := HD2DLib.make_textured_box(Vector3(w, low_h, d), TEX_BRICK, 0.64, 0.88)
		lower.position = Vector3(0.0, plinth_h + low_h * 0.5, 0.0)
		b.add_child(lower)
		var belt := HD2DLib.make_textured_box(Vector3(w + 0.12, 0.11, d + 0.12), TEX_TIMBER, 0.80, 0.88)
		belt.position = Vector3(0.0, plinth_h + low_h, 0.0)
		b.add_child(belt)
		var upper2 := HD2DLib.make_textured_box(Vector3(w + 0.08, up_h, d + 0.08), TEX_WATTLE, 0.58, 0.86, wall_tint)
		upper2.position = Vector3(0.0, plinth_h + low_h + up_h * 0.5, 0.0)
		b.add_child(upper2)
	else:
		var walls := HD2DLib.make_textured_box(Vector3(w, body_h, d), ht_plaster_tex if use_wall == TEX_PLASTER else use_wall, 0.62, 0.88, wall_tint)
		walls.position = Vector3(0.0, plinth_h + body_h * 0.5, 0.0)
		b.add_child(walls)

	# 2. Corner Quoins (dressed Gobertange limestone on masonry, dark oak corner posts on timber)
	var quoin_tex := TEX_TIMBER if (use_ht or full_ht) else TEX_LIMESTONE
	for qx: float in [-w * 0.5 + 0.06, w * 0.5 - 0.06]:
		for qz: float in [-d * 0.5 + 0.06, d * 0.5 - 0.06]:
			var post_q := HD2DLib.make_textured_box(Vector3(0.18, body_h + 0.04, 0.18), quoin_tex, 0.82, 0.90)
			post_q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			post_q.position = Vector3(qx, plinth_h + body_h * 0.5, qz)
			b.add_child(post_q)

	# Proud 3D vertical, horizontal & diagonal half-timber struts across facade
	if use_ht or full_ht:
		var timb_bot := plinth_h + (0.44 if full_ht else body_h * 0.52)
		var timb_top := wall_h - 0.06
		var timb_h := maxf(0.3, timb_top - timb_bot)
		var z_off := d * 0.5 + (0.048 if (use_ht and not full_ht) else 0.018)
		var beam := HD2DLib.make_textured_box(Vector3(w + 0.14, 0.11, 0.10), TEX_TIMBER, 0.86, 0.88)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position = Vector3(0.0, wall_h - 0.04, z_off)
		b.add_child(beam)
		var b_count := clampi(int(round(w / 1.4)), 2, 5)
		for bi in range(b_count):
			var tx := -w * 0.34 + (w * 0.68) * (float(bi) / maxf(1.0, float(b_count - 1)))
			var vstrut := HD2DLib.make_textured_box(Vector3(0.10, timb_h, 0.075), TEX_TIMBER, 0.86, 0.88)
			vstrut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vstrut.position = Vector3(tx, timb_bot + timb_h * 0.5, z_off)
			b.add_child(vstrut)
		# Diagonal oak corner braces framing the upper gable bay
		for side: float in [-1.0, 1.0]:
			var diag := HD2DLib.make_textured_box(Vector3(0.08, minf(timb_h * 0.72, 0.85), 0.065), TEX_TIMBER, 0.90, 0.88)
			diag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			diag.position = Vector3(side * (w * 0.42), timb_top - minf(timb_h * 0.36, 0.40), z_off + 0.005)
			diag.rotation_degrees.z = side * 34.0
			b.add_child(diag)

	# 3. True Sloped Pitched Roof ArrayMesh + Matching Gable End Triangles + Molded Ridge Cap
	var roof_uv := 0.56 if use_roof == TEX_THATCH else 0.66
	var roof_mesh := _make_pitched_roof_node(w, roof_h, d, use_roof, roof_uv, roof_tint, 0.18, 0.24)
	roof_mesh.position = Vector3(0.0, wall_h, 0.0)
	b.add_child(roof_mesh)

	var gable_wall_tex := TEX_WATTLE if (use_ht or full_ht) else use_wall
	var gable_ends := _make_gable_ends_node(w, roof_h, d, gable_wall_tex, 0.62, wall_tint)
	gable_ends.position = Vector3(0.0, wall_h, 0.0)
	b.add_child(gable_ends)

	var ridge_tex := TEX_LIMESTONE if use_roof == TEX_SLATE_ROOF else (TEX_TIMBER if use_roof == TEX_THATCH else TEX_BRICK)
	var ridge := HD2DLib.make_textured_box(Vector3(w + 0.38, 0.13, 0.20), ridge_tex, 0.85, 0.88)
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridge.position = Vector3(0.0, wall_h + roof_h + 0.14, 0.0)
	b.add_child(ridge)

	# Crow-stepped gables at West & East ends (except plain pitched thatch cottages)
	if roof_style != "pitched":
		var step_h := roof_h / 4.0
		var g_tex := TEX_LIMESTONE if use_wall == TEX_TRACERY else TEX_BRICK
		for gx: float in [-w * 0.5 - 0.02, w * 0.5 + 0.02]:
			for si in range(4):
				var sw := (d + 0.16) * (0.94 - float(si) * 0.22)
				var sy := wall_h + (float(si) + 0.5) * step_h + 0.04
				var step_m := HD2DLib.make_textured_box(Vector3(0.20, step_h + 0.04, maxf(0.26, sw)), g_tex, 0.74, 0.88)
				step_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				step_m.position = Vector3(gx, sy, 0.0)
				b.add_child(step_m)
				var cap_s := HD2DLib.make_textured_box(Vector3(0.26, 0.07, maxf(0.32, sw + 0.06)), TEX_LIMESTONE, 0.86, 0.90)
				cap_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cap_s.position = Vector3(gx, sy + step_h * 0.5 + 0.02, 0.0)
				b.add_child(cap_s)

	# Central Stepped Flemish Gable / Attic Hoist on front facade
	if roof_style == "stepped_center" or roof_style == "twin_gable":
		var gable_xs := [-w * 0.25, w * 0.25] if (roof_style == "twin_gable" and w >= 3.2) else [0.0]
		for cx: float in gable_xs:
			var gw_base := minf(1.62, w * 0.44)
			var fg_tex := TEX_BRICK if (use_wall == TEX_PLASTER or use_ht or full_ht) else use_wall
			for gi in range(3):
				var gw := gw_base * (1.0 - float(gi) * 0.26)
				var gy := wall_h + float(gi) * (roof_h * 0.28) + roof_h * 0.15
				var gm := HD2DLib.make_textured_box(Vector3(gw, roof_h * 0.30, 0.46), fg_tex, 0.74, 0.88, wall_tint)
				gm.position = Vector3(cx, gy, d * 0.34)
				b.add_child(gm)
				var gcap := HD2DLib.make_textured_box(Vector3(gw + 0.10, 0.07, 0.52), TEX_LIMESTONE, 0.86, 0.90)
				gcap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gcap.position = Vector3(cx, gy + roof_h * 0.15, d * 0.34)
				b.add_child(gcap)
			# Small leaded attic oculus/window tucked into the front gable
			var attic_win := MeshInstance3D.new()
			attic_win.mesh = MeshBatcher.make_uv_box_mesh(Vector3(0.28, 0.32, 0.04), 1.45)
			attic_win.material_override = get_dusk_window_mat(house_bucket)
			attic_win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			attic_win.position = Vector3(cx, wall_h + roof_h * 0.32, d * 0.34 + 0.24)
			b.add_child(attic_win)
			if bool(rec["hoist"]) and absf(cx) < 0.1:
				var h_beam := HD2DLib.make_textured_box(Vector3(0.14, 0.14, 0.74), TEX_OAK, 0.85, 0.86)
				h_beam.position = Vector3(cx, wall_h + roof_h * 0.84, d * 0.42 + 0.26)
				b.add_child(h_beam)
				var h_rope := HD2DLib.make_color_box(Vector3(0.04, 0.42, 0.04), Color(0.74, 0.62, 0.40), 0.92)
				h_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				h_rope.position = Vector3(cx, wall_h + roof_h * 0.58, d * 0.42 + 0.56)
				b.add_child(h_rope)
				var h_hook := HD2DLib.make_textured_box(Vector3(0.09, 0.09, 0.09), TEX_IRON, 1.5, 0.50)
				h_hook.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				h_hook.position = Vector3(cx, wall_h + roof_h * 0.36, d * 0.42 + 0.56)
				b.add_child(h_hook)

	# Roof Dormer Lucarnes with true pitched mini-gable roofs & leaded glass
	var dorm_cnt := int(rec["dormers"])
	if dorm_cnt > 0:
		for di in range(dorm_cnt):
			var dx := 0.0 if dorm_cnt == 1 else (-w * 0.24 + (w * 0.48) * float(di))
			var dorm := HD2DLib.make_textured_box(Vector3(0.56, 0.48, 0.58), TEX_WATTLE, 0.82, 0.88)
			dorm.position = Vector3(dx, wall_h + 0.36, d * 0.26)
			b.add_child(dorm)
			var droof_tex := TEX_SHINGLES if use_roof == TEX_THATCH else use_roof
			var dcap := _make_pitched_roof_node(0.62, 0.30, 0.60, droof_tex, 0.88, roof_tint, 0.08, 0.10)
			dcap.rotation_degrees.y = 90.0
			dcap.position = Vector3(dx, wall_h + 0.58, d * 0.26)
			b.add_child(dcap)
			var dgable := _make_gable_ends_node(0.60, 0.30, 0.56, TEX_WATTLE, 0.85)
			dgable.rotation_degrees.y = 90.0
			dgable.position = Vector3(dx, wall_h + 0.58, d * 0.26)
			b.add_child(dgable)
			var dpane := MeshInstance3D.new()
			dpane.mesh = MeshBatcher.make_uv_box_mesh(Vector3(0.28, 0.30, 0.04), 1.45)
			dpane.material_override = get_dusk_window_mat(house_bucket)
			dpane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dpane.position = Vector3(dx, wall_h + 0.36, d * 0.26 + 0.30)
			b.add_child(dpane)
			var dsill := HD2DLib.make_textured_box(Vector3(0.38, 0.06, 0.09), TEX_TIMBER, 1.0, 0.88)
			dsill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dsill.position = Vector3(dx, wall_h + 0.19, d * 0.26 + 0.32)
			b.add_child(dsill)

	# 4. Doorway, Windows, Shutters, Flower Boxes, Awnings & Signs
	_add_door_3d(b, w, d, bool(rec["double_door"]), bool(rec["gothic_door"]), bool(rec["porch_lantern"]))

	var win_count := clampi(int(round(w / 1.70)), 2, 5)
	var placed_awning := false
	for wi in range(win_count):
		var wx := -w * 0.36 + (w * 0.72) * (float(wi) / maxf(1.0, float(win_count - 1)))
		if absf(wx) < 0.76:
			continue
		if not String(rec["awning"]).is_empty() and not placed_awning and wx < 0.0:
			_add_awning_and_stall(b, wx, d, minf(1.35, w * 0.32), String(rec["awning"]), String(rec["stall"]))
			placed_awning = true
		else:
			_add_window_3d(
				b,
				Vector3(wx, minf(1.12, wall_h * 0.46), d * 0.5),
				Vector2(0.46, 0.60),
				window_emissive,
				shutter_key,
				flower_key,
				bool(rec["lancet"]),
				(wi % 2 == 0),
				house_bucket
			)
		if bool(rec["upper_windows"]) and wall_h >= 2.05:
			_add_window_3d(
				b,
				Vector3(wx, wall_h * 0.76, d * 0.5 + (0.04 if (use_ht and not full_ht) else 0.0)),
				Vector2(0.42, 0.50),
				window_emissive,
				shutter_key,
				flower_key,
				bool(rec["lancet"]),
				(wi % 2 == 1),
				(house_bucket + 1) % DUSK_BUCKET_COUNT
			)

	if not String(rec["sign"]).is_empty():
		_add_guild_sign(b, w * 0.32, minf(1.65, wall_h * 0.68), d * 0.5, String(rec["sign"]))

	# Garrison crimson pennants (woven canvas texture!)
	if bool(rec["banners"]):
		for bx: float in [-w * 0.38, w * 0.38]:
			var ban := HD2DLib.make_textured_box(Vector3(0.32, 0.78, 0.05), TEX_CANVAS, 1.35, 0.88, Color(0.72, 0.18, 0.18))
			ban.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ban.position = Vector3(bx, wall_h * 0.54, d * 0.5 + 0.04)
			b.add_child(ban)
			var trim := HD2DLib.make_color_box(Vector3(0.34, 0.08, 0.06), Color(0.90, 0.72, 0.24), 0.42)
			trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			trim.position = Vector3(bx, wall_h * 0.54 + 0.37, d * 0.5 + 0.04)
			b.add_child(trim)

	# Clustered climbing ivy vines (textured leaf clusters instead of flat green box!)
	if bool(rec["ivy"]):
		for iv_i in range(3):
			var ivy_w := 0.34 - float(iv_i) * 0.06
			var ivy_h := wall_h * (0.28 - float(iv_i) * 0.04)
			var ivy_m := HD2DLib.make_textured_box(Vector3(ivy_w, ivy_h, 0.09), TEX_LEAF, 1.35, 0.90, Color(0.86, 0.96, 0.82))
			ivy_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ivy_m.position = Vector3(w * 0.42 - float(iv_i) * 0.08, plinth_h + 0.22 + float(iv_i) * (wall_h * 0.21), d * 0.5 + 0.035)
			ivy_m.rotation_degrees.z = -6.0 + float(iv_i) * 5.0
			b.add_child(ivy_m)

	# Split firewood log stack with lean-to shingle cap
	if bool(rec["woodstack"]):
		var ws_x := -w * 0.48 - 0.22
		var ws_z := d * 0.24
		for ly in range(2):
			var cnt := 3 - ly
			for li in range(cnt):
				var log_m := HD2DLib.make_textured_cylinder(0.065, 0.068, 0.42, TEX_BARK, 1.35, 0.92)
				log_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				log_m.rotation_degrees.z = 90.0
				log_m.position = Vector3(ws_x, 0.07 + float(ly) * 0.115, ws_z + (float(li) - float(cnt - 1) * 0.5) * 0.13)
				b.add_child(log_m)
		var ws_cap := HD2DLib.make_textured_box(Vector3(0.46, 0.05, 0.46), TEX_SHINGLES, 1.25, 0.88)
		ws_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ws_cap.position = Vector3(ws_x, 0.28, ws_z)
		ws_cap.rotation_degrees.z = 12.0
		b.add_child(ws_cap)

	# 5. Brick Chimney with Stepped Corbelled Crown, Limestone Coping & Terracotta Chimney Pots
	if bool(rec["chimney"]):
		var ch_x := w * 0.28
		var ch_h := roof_h * 0.82
		var ch_y := wall_h + roof_h * 0.74
		var chim := HD2DLib.make_textured_box(Vector3(0.44, ch_h, 0.44), TEX_BRICK, 0.78, 0.90)
		chim.position = Vector3(ch_x, ch_y, -d * 0.18)
		b.add_child(chim)
		var ch_corbel := HD2DLib.make_textured_box(Vector3(0.52, 0.10, 0.52), TEX_BRICK, 0.84, 0.90)
		ch_corbel.position = Vector3(ch_x, ch_y + ch_h * 0.5 - 0.02, -d * 0.18)
		b.add_child(ch_corbel)
		var ch_cap := HD2DLib.make_textured_box(Vector3(0.58, 0.08, 0.58), TEX_LIMESTONE, 0.85, 0.90)
		ch_cap.position = Vector3(ch_x, ch_y + ch_h * 0.5 + 0.07, -d * 0.18)
		b.add_child(ch_cap)
		for px_off: float in [-0.11, 0.11]:
			var pot := HD2DLib.make_textured_cylinder(0.055, 0.075, 0.18, TEX_CLAY_ROOF, 1.4, 0.86, Color(0.84, 0.72, 0.64))
			pot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pot.position = Vector3(ch_x + px_off, ch_y + ch_h * 0.5 + 0.19, -d * 0.18)
			b.add_child(pot)
		var ch_tip := Node3D.new()
		ch_tip.position = Vector3(ch_x, ch_y + ch_h * 0.5 + 0.28, -d * 0.18)
		ch_tip.add_to_group("hd2d_chimney_tip")
		b.add_child(ch_tip)

	return b

