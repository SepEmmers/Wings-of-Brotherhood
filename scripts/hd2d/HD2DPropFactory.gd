extends RefCounted

## 3D Prop Factory for Octopath-Style HD-2D Dioramas
## Enforces "All living things = 2D Sprite3D, everything else = 3D meshes":
## Builds faithful multi-part 3D assemblies matching the 2D sprites in
## sprite_props.py, sprite_sanctuary.py, sprite_wilds_env.py & sprite_louvain_props.py.

const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const PropCatalog := preload("res://scripts/hd2d/HD2DPropCatalog.gd")

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_BARK := "res://assets/hd2d/textures/tex_tree_bark.png"
const TEX_CONIFER := "res://assets/hd2d/textures/tex_conifer_boughs.png"
const TEX_LEAF := "res://assets/hd2d/textures/tex_leaf_canopy.png"
const TEX_THATCH := "res://assets/hd2d/textures/tex_straw_thatch.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_LIMESTONE := "res://assets/hd2d/textures/tex_limestone_ashlar.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_BASALT := "res://assets/hd2d/textures/tex_shrine_basalt.png"
const TEX_CLIFF_ROCK := "res://assets/hd2d/textures/tex_cliff_rock_strata.png"
const TEX_CLIFF_EARTH := "res://assets/hd2d/textures/tex_cliff_earth_fluted.png"
const TEX_CANVAS := "res://assets/hd2d/textures/tex_woven_canvas.png"
const TEX_SHINGLES := "res://assets/hd2d/textures/tex_wood_shingles.png"
const TEX_IRON := "res://assets/hd2d/textures/tex_wrought_iron.png"
const TEX_BURLAP := "res://assets/hd2d/textures/tex_burlap_weave.png"
const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"

static var _tex_cache: Dictionary = {}
static var _surf_mat_cache: Dictionary = {}
static var _col_mat_cache: Dictionary = {}
static var _plain_box_cache: Dictionary = {}
static var _plain_cyl_cache: Dictionary = {}
static var _sphere_mesh_cache: Dictionary = {}
static var _rock_mesh_cache: Dictionary = {}
static var _living_cache: Dictionary = {}


static func is_living_tex(tex_name: String) -> bool:
	if _living_cache.has(tex_name):
		return bool(_living_cache[tex_name])
	var bname := tex_name.get_file().to_lower()
	var res := false
	if not bname.is_empty():
		res = (
			bname.begins_with("boy")
			or bname.begins_with("npc_")
			or bname.begins_with("dragon_")
			or bname.begins_with("animal_")
			or bname.begins_with("prop_hatchling_sling")
			or bname.begins_with("prop_farm_crow_")
			or bname.begins_with("gull")
		)
	_living_cache[tex_name] = res
	return res


static func is_flat_billboard_tex(tex_name: String) -> bool:
	var b := tex_name.get_file().to_lower()
	if b.is_empty():
		return false
	return (
		b.begins_with("icon_")
		or b.begins_with("prop_slash_arc")
		or b.begins_with("prop_meat_cut")
		or b.begins_with("prop_mutton_joint")
		or b.begins_with("prop_bread_loaf")
		or b.begins_with("prop_herring_fish")
		or b.begins_with("prop_flare_burst")
		or b.begins_with("prop_smoke_pellet")
		or b.begins_with("prop_knot_clue")
		or b.begins_with("prop_shuttle_pouch")
		or b.begins_with("prop_dropped_note")
		or b.begins_with("prop_dragon_egg_held")
		or b.begins_with("prop_crop_")
	)


static func _load_tex(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var abs_p := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_p):
		return null
	var img := Image.load_from_file(abs_p)
	if img == null or img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[res_path] = tex
	return tex


static func _surf_mat(tex_path: String, tint: Color = Color.WHITE, uv_dens: float = 0.85, rough: float = 0.88, triplanar: bool = false) -> StandardMaterial3D:
	var key := "%s|%s|tri|%.2f|%.2f" % [tex_path, tint.to_html(false), uv_dens, rough] if triplanar else "%s|%s|uv|%.2f" % [tex_path, tint.to_html(false), rough]
	if _surf_mat_cache.has(key):
		var cached: StandardMaterial3D = _surf_mat_cache[key]
		if not triplanar:
			cached.set_meta("uv_dens", uv_dens)
		return cached
	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = _load_tex(tex_path)
	mat.albedo_color = tint
	if triplanar:
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_scale = Vector3(uv_dens, uv_dens, uv_dens)
	else:
		mat.uv1_triplanar = false
		mat.uv1_scale = Vector3.ONE
		mat.set_meta("uv_dens", uv_dens)
	var ntex := _load_tex(tex_path.get_basename() + "_n.png")
	if ntex != null:
		mat.normal_enabled = true
		mat.normal_texture = ntex
		mat.normal_scale = 1.10
	mat.roughness = rough
	_surf_mat_cache[key] = mat
	return mat


static func _col_mat(albedo: Color, rough: float = 0.84, emissive: Color = Color.BLACK, emit_e: float = 0.0, metallic: float = 0.06) -> StandardMaterial3D:
	var key := "%s|%.2f|%s|%.2f|%.2f" % [albedo.to_html(true), rough, emissive.to_html(false), emit_e, metallic]
	if _col_mat_cache.has(key):
		return _col_mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = rough
	mat.metallic = metallic
	if emit_e > 0.0:
		mat.emission_enabled = true
		mat.emission = emissive
		mat.emission_energy_multiplier = emit_e
	_col_mat_cache[key] = mat
	return mat


static func _add_box(p: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var smat := mat as StandardMaterial3D
	if smat != null and smat.albedo_texture != null and not smat.uv1_triplanar:
		mi.mesh = MeshBatcher.make_uv_box_mesh(sz, float(smat.get_meta("uv_dens", 0.85)))
	else:
		var bkey := "%.3f|%.3f|%.3f" % [sz.x, sz.y, sz.z]
		var bm: BoxMesh = _plain_box_cache.get(bkey)
		if bm == null:
			bm = BoxMesh.new()
			bm.size = sz
			_plain_box_cache[bkey] = bm
		mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _add_cyl(p: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 10, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var smat := mat as StandardMaterial3D
	if smat != null and smat.albedo_texture != null and not smat.uv1_triplanar:
		mi.mesh = MeshBatcher.make_uv_cylinder_mesh(r_top, r_bot, h, float(smat.get_meta("uv_dens", 0.85)), segs)
	else:
		var ckey := "%.3f|%.3f|%.3f|%d" % [r_top, r_bot, h, segs]
		var cm: CylinderMesh = _plain_cyl_cache.get(ckey)
		if cm == null:
			cm = CylinderMesh.new()
			cm.top_radius = r_top
			cm.bottom_radius = r_bot
			cm.height = h
			cm.radial_segments = segs
			cm.rings = 1
			_plain_cyl_cache[ckey] = cm
		mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _add_sphere(p: Node3D, r: float, scl: Vector3, pos: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var skey := "%.3f" % r
	var sm: SphereMesh = _sphere_mesh_cache.get(skey)
	if sm == null:
		sm = SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		_sphere_mesh_cache[skey] = sm
	mi.mesh = sm
	mi.scale = scl
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _get_craggy_mesh(variant: int, flat_bottom: bool = true) -> ArrayMesh:
	var key := "%d|%d" % [variant, 1 if flat_bottom else 0]
	if _rock_mesh_cache.has(key):
		return _rock_mesh_cache[key]
	# Sculpted low-poly faceted rock/foliage cluster with flat crisp normals & world-proportion UVs
	var rings := 4
	var segs := 7
	var v_seed := float(variant) * 1.73
	var pts: Array = []
	for ri in range(rings + 1):
		var phi := (float(ri) / float(rings)) * PI
		var sp := sin(phi)
		var cp := cos(phi)
		var row: Array[Vector3] = []
		for si in range(segs):
			var th := (float(si) / float(segs)) * TAU
			var dir := Vector3(sp * cos(th), cp, sp * sin(th))
			# Deterministic multi-frequency angular rock facet displacement
			var disp := 1.0 + 0.18 * sin(th * 3.0 + phi * 2.0 + v_seed) + 0.11 * cos(th * 5.0 - phi * 3.0 + v_seed * 1.4)
			var pt := dir * disp
			if flat_bottom and pt.y < -0.52:
				pt.y = -0.52 + (pt.y + 0.52) * 0.25
			row.append(pt)
		pts.append(row)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(rings):
		var r0: Array = pts[ri]
		var r1: Array = pts[ri + 1]
		for si in range(segs):
			var sn := (si + 1) % segs
			var p00: Vector3 = r0[si]
			var p01: Vector3 = r0[sn]
			var p10: Vector3 = r1[si]
			var p11: Vector3 = r1[sn]
			if ri > 0:
				var n1 := (p01 - p00).cross(p10 - p00).normalized()
				var c1 := (p00 + p01 + p10) / 3.0
				if n1.dot(c1) < 0.0:
					n1 = -n1
				var out1 := (p10 - p00).cross(p01 - p00).dot(n1) >= 0.0
				var uv00 := Vector2(p00.x + p00.z, p00.y) * 0.65
				var uv01 := Vector2(p01.x + p01.z, p01.y) * 0.65
				var uv10 := Vector2(p10.x + p10.z, p10.y) * 0.65
				st.set_normal(n1); st.set_uv(uv00); st.add_vertex(p00)
				if out1:
					st.set_normal(n1); st.set_uv(uv01); st.add_vertex(p01)
					st.set_normal(n1); st.set_uv(uv10); st.add_vertex(p10)
				else:
					st.set_normal(n1); st.set_uv(uv10); st.add_vertex(p10)
					st.set_normal(n1); st.set_uv(uv01); st.add_vertex(p01)
			if ri < rings - 1:
				var n2 := (p11 - p01).cross(p10 - p01).normalized()
				var c2 := (p01 + p11 + p10) / 3.0
				if n2.dot(c2) < 0.0:
					n2 = -n2
				var out2 := (p10 - p01).cross(p11 - p01).dot(n2) >= 0.0
				var uv01b := Vector2(p01.x + p01.z, p01.y) * 0.65
				var uv11b := Vector2(p11.x + p11.z, p11.y) * 0.65
				var uv10b := Vector2(p10.x + p10.z, p10.y) * 0.65
				st.set_normal(n2); st.set_uv(uv01b); st.add_vertex(p01)
				if out2:
					st.set_normal(n2); st.set_uv(uv11b); st.add_vertex(p11)
					st.set_normal(n2); st.set_uv(uv10b); st.add_vertex(p10)
				else:
					st.set_normal(n2); st.set_uv(uv10b); st.add_vertex(p10)
					st.set_normal(n2); st.set_uv(uv11b); st.add_vertex(p11)

	st.generate_tangents()
	st.index()
	var am := st.commit()
	_rock_mesh_cache[key] = am
	return am


static func _add_craggy(p: Node3D, scl: Vector3, pos: Vector3, mat: Material, variant: int = 0, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true, flat_bottom: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_craggy_mesh(variant, flat_bottom)
	mi.scale = scl
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _add_bilged_barrel(p: Node3D, r: float, h: float, pos: Vector3, m_oak: Material, m_iron: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	# Sculpted 3-tier bilged oak stave barrel with recessed top lid & 3 wrought-iron hoops
	var holder := Node3D.new()
	holder.position = pos
	if rot_deg != Vector3.ZERO:
		holder.rotation_degrees = rot_deg
	p.add_child(holder)
	var r_end := r * 0.84
	var r_mid := r * 1.04
	var seg_h := h / 3.0
	_add_cyl(holder, r_mid, r_end, seg_h, Vector3(0.0, -seg_h, 0.0), m_oak, 10)
	_add_cyl(holder, r_mid, r_mid, seg_h + 0.01, Vector3.ZERO, m_oak, 10)
	_add_cyl(holder, r_end, r_mid, seg_h, Vector3(0.0, seg_h, 0.0), m_oak, 10)
	for hoop_spec: Array in [[-h * 0.34, r * 0.96], [0.0, r * 1.06], [h * 0.34, r * 0.96]]:
		_add_cyl(holder, float(hoop_spec[1]), float(hoop_spec[1]), 0.036, Vector3(0.0, float(hoop_spec[0]), 0.0), m_iron, 10, Vector3.ZERO, false)


static func _build_trees_and_foliage(root: Node3D, b: String, sc: float, m_bark: Material, m_oak: Material) -> bool:
	if "pine" in b:
		var dark := "dark" in b
		var c1 := _surf_mat(TEX_CONIFER, Color(0.76, 0.82, 0.78) if dark else Color(0.95, 1.0, 0.94), 1.15, 0.90)
		var c2 := _surf_mat(TEX_CONIFER, Color(0.84, 0.90, 0.86) if dark else Color(1.04, 1.08, 0.98), 1.15, 0.88)
		var c3 := _surf_mat(TEX_CONIFER, Color(0.92, 0.98, 0.94) if dark else Color(1.12, 1.16, 1.04), 1.15, 0.86)
		_add_cyl(root, 0.11 * sc, 0.19 * sc, 0.86 * sc, Vector3(0.0, 0.43 * sc, 0.0), m_bark, 8)
		for ri in range(3):
			var a := float(ri) * (TAU / 3.0) + 0.4
			_add_cyl(root, 0.04 * sc, 0.09 * sc, 0.34 * sc, Vector3(cos(a) * 0.16 * sc, 0.10 * sc, sin(a) * 0.16 * sc), m_bark, 6, Vector3(0.0, -rad_to_deg(a), 58.0))
		_add_cyl(root, 0.08 * sc, 0.82 * sc, 0.86 * sc, Vector3(0.0, 0.98 * sc, 0.0), c1, 10)
		_add_cyl(root, 0.06 * sc, 0.68 * sc, 0.82 * sc, Vector3(0.02 * sc, 1.44 * sc, -0.02 * sc), c2, 10)
		_add_cyl(root, 0.04 * sc, 0.50 * sc, 0.74 * sc, Vector3(-0.02 * sc, 1.88 * sc, 0.02 * sc), c2, 10)
		_add_cyl(root, 0.015 * sc, 0.32 * sc, 0.62 * sc, Vector3(0.0, 2.30 * sc, 0.0), c3, 10)
		return true

	if "dead" in b or "snag" in b:
		_add_cyl(root, 0.10 * sc, 0.22 * sc, 1.42 * sc, Vector3(0.0, 0.71 * sc, 0.0), m_bark, 8, Vector3(0.0, 0.0, 4.0))
		_add_cyl(root, 0.03 * sc, 0.08 * sc, 0.72 * sc, Vector3(-0.24 * sc, 1.15 * sc, 0.06 * sc), m_bark, 6, Vector3(12.0, 0.0, 48.0))
		_add_cyl(root, 0.03 * sc, 0.07 * sc, 0.64 * sc, Vector3(0.22 * sc, 1.32 * sc, -0.04 * sc), m_bark, 6, Vector3(-8.0, 0.0, -44.0))
		return true

	if "stump" in b:
		_add_cyl(root, 0.24 * sc, 0.29 * sc, 0.38 * sc, Vector3(0.0, 0.19 * sc, 0.0), m_bark, 10)
		_add_cyl(root, 0.21 * sc, 0.21 * sc, 0.04 * sc, Vector3(0.0, 0.39 * sc, 0.0), m_oak, 10)
		for ri in range(4):
			var a := float(ri) * (TAU * 0.25) + 0.3
			_add_cyl(root, 0.04 * sc, 0.09 * sc, 0.28 * sc, Vector3(cos(a) * 0.22 * sc, 0.08 * sc, sin(a) * 0.22 * sc), m_bark, 6, Vector3(0.0, -rad_to_deg(a), 64.0))
		return true

	if "lime_tree" in b or "oak_tree" in b or b.ends_with("_tree.png"):
		var leaf_m := _surf_mat(TEX_LEAF, Color(0.90, 0.98, 0.86), 1.05, 0.90, true)
		var leaf_hi := _surf_mat(TEX_LEAF, Color(1.06, 1.12, 0.94), 1.05, 0.88, true)
		_add_cyl(root, 0.14 * sc, 0.24 * sc, 1.08 * sc, Vector3(0.0, 0.54 * sc, 0.0), m_bark, 8)
		for ri in range(3):
			var a := float(ri) * (TAU / 3.0) + 0.2
			_add_cyl(root, 0.05 * sc, 0.10 * sc, 0.38 * sc, Vector3(cos(a) * 0.19 * sc, 0.11 * sc, sin(a) * 0.19 * sc), m_bark, 6, Vector3(0.0, -rad_to_deg(a), 62.0))
		_add_cyl(root, 0.06 * sc, 0.10 * sc, 0.52 * sc, Vector3(-0.20 * sc, 1.05 * sc, 0.08 * sc), m_bark, 6, Vector3(12.0, 0.0, 34.0))
		_add_cyl(root, 0.06 * sc, 0.10 * sc, 0.52 * sc, Vector3(0.20 * sc, 1.08 * sc, -0.06 * sc), m_bark, 6, Vector3(-10.0, 0.0, -34.0))
		_add_craggy(root, Vector3(0.68 * sc, 0.54 * sc, 0.66 * sc), Vector3(0.0, 1.44 * sc, 0.0), leaf_m, 1, Vector3(0.0, 14.0, 0.0), true, false)
		_add_craggy(root, Vector3(0.46 * sc, 0.40 * sc, 0.46 * sc), Vector3(-0.38 * sc, 1.32 * sc, 0.18 * sc), leaf_m, 2, Vector3(8.0, 52.0, 0.0), true, false)
		_add_craggy(root, Vector3(0.44 * sc, 0.38 * sc, 0.44 * sc), Vector3(0.36 * sc, 1.34 * sc, -0.14 * sc), leaf_hi, 3, Vector3(-6.0, 118.0, 0.0), true, false)
		_add_craggy(root, Vector3(0.40 * sc, 0.36 * sc, 0.40 * sc), Vector3(0.04 * sc, 1.76 * sc, 0.06 * sc), leaf_hi, 0, Vector3(4.0, 200.0, 0.0), true, false)
		return true

	if "fern" in b or "bush" in b or "reed" in b or "herb" in b:
		var gm := _surf_mat(TEX_LEAF, Color(0.88, 0.98, 0.84), 1.35, 0.92, true)
		var gm_hi := _surf_mat(TEX_LEAF, Color(1.02, 1.10, 0.92), 1.35, 0.90, true)
		_add_craggy(root, Vector3(0.30 * sc, 0.20 * sc, 0.28 * sc), Vector3(0.0, 0.14 * sc, 0.0), gm, 0, Vector3(0.0, 18.0, 0.0), false, true)
		_add_craggy(root, Vector3(0.20 * sc, 0.16 * sc, 0.20 * sc), Vector3(-0.18 * sc, 0.11 * sc, 0.10 * sc), gm_hi, 2, Vector3(0.0, 96.0, 0.0), false, true)
		_add_craggy(root, Vector3(0.19 * sc, 0.15 * sc, 0.18 * sc), Vector3(0.18 * sc, 0.11 * sc, -0.08 * sc), gm, 3, Vector3(0.0, 210.0, 0.0), false, true)
		return true

	if "bramble" in b or "briar" in b or "storm_roots" in b:
		var dead := "dead" in b or "ash" in b
		var bm := _surf_mat(TEX_BARK, Color(0.55, 0.52, 0.54) if dead else Color(0.84, 0.78, 0.72), 1.1, 0.92)
		var thor := _surf_mat(TEX_LEAF, Color(0.70, 0.82, 0.66), 1.25, 0.90, true)
		for ri in range(5):
			var ang := -55.0 + float(ri) * 28.0
			_add_cyl(root, 0.04 * sc, 0.09 * sc, 1.18 * sc, Vector3((float(ri) - 2.0) * 0.22 * sc, 0.34 * sc, 0.0), bm, 6, Vector3(18.0, float(ri) * 22.0, ang))
		if not dead:
			_add_sphere(root, 0.34 * sc, Vector3(1.4, 0.65, 0.9), Vector3(0.0, 0.28 * sc, 0.0), thor)
		return true

	if "fallen_log" in b:
		_add_cyl(root, 0.17 * sc, 0.19 * sc, 1.32 * sc, Vector3(0.0, 0.17 * sc, 0.0), m_bark, 10, Vector3(0.0, 8.0, 90.0))
		_add_cyl(root, 0.15 * sc, 0.15 * sc, 0.03 * sc, Vector3(-0.66 * sc, 0.17 * sc, -0.09 * sc), m_oak, 10, Vector3(0.0, 8.0, 90.0))
		_add_cyl(root, 0.14 * sc, 0.14 * sc, 0.03 * sc, Vector3(0.66 * sc, 0.17 * sc, 0.09 * sc), m_oak, 10, Vector3(0.0, 8.0, 90.0))
		_add_box(root, Vector3(0.55 * sc, 0.05 * sc, 0.18 * sc), Vector3(-0.10 * sc, 0.32 * sc, 0.0), _surf_mat(TEX_MOSS, Color(0.75, 0.90, 0.70)))
		return true

	return false


static func _build_sanctuary_and_harbor_props(root: Node3D, b: String, sc: float, m_oak: Material, m_timber: Material, m_bark: Material, m_thatch: Material, m_stone: Material, m_iron: Material, m_gold: Material, emissive_boost: float) -> bool:
	if "winch" in b or "bollard" in b or "rope_coil" in b or "rigging_post" in b:
		if "rigging_post" in b:
			_add_cyl(root, 0.08 * sc, 0.10 * sc, 1.02 * sc, Vector3(0.0, 0.51 * sc, 0.0), m_timber, 8)
			_add_box(root, Vector3(0.62 * sc, 0.44 * sc, 0.08 * sc), Vector3(0.0, 0.84 * sc, 0.06 * sc), m_oak)
			_add_box(root, Vector3(0.52 * sc, 0.34 * sc, 0.09 * sc), Vector3(0.0, 0.84 * sc, 0.07 * sc), _col_mat(Color(0.16, 0.18, 0.22), 0.90))
			_add_box(root, Vector3(0.36 * sc, 0.03 * sc, 0.10 * sc), Vector3(0.0, 0.86 * sc, 0.08 * sc), _col_mat(Color(0.84, 0.82, 0.76), 0.88))
			_add_cyl(root, 0.12 * sc, 0.12 * sc, 0.08 * sc, Vector3(0.0, 0.34 * sc, 0.10 * sc), _col_mat(Color(0.72, 0.60, 0.40), 0.92), 10, Vector3(90.0, 0.0, 0.0))
			return true
		_add_cyl(root, 0.24 * sc, 0.28 * sc, 0.12 * sc, Vector3(0.0, 0.06 * sc, 0.0), m_stone, 10)
		_add_cyl(root, 0.13 * sc, 0.15 * sc, 0.66 * sc, Vector3(0.0, 0.39 * sc, 0.0), m_timber, 8)
		_add_cyl(root, 0.16 * sc, 0.16 * sc, 0.20 * sc, Vector3(0.0, 0.40 * sc, 0.0), _col_mat(Color(0.74, 0.62, 0.42), 0.92), 10)
		_add_cyl(root, 0.15 * sc, 0.15 * sc, 0.05 * sc, Vector3(0.0, 0.56 * sc, 0.0), m_iron, 10)
		_add_box(root, Vector3(0.28 * sc, 0.11 * sc, 0.22 * sc), Vector3(0.0, 0.74 * sc, 0.0), _col_mat(Color(0.16, 0.44, 0.26), 0.86))
		_add_cyl(root, 0.07 * sc, 0.07 * sc, 0.06 * sc, Vector3(0.0, 0.85 * sc, 0.0), m_gold, 10, Vector3(90.0, 0.0, 0.0))
		return true

	if "wyrm_leather_rack" in b or "dragon_feed_rack" in b:
		_add_box(root, Vector3(0.10 * sc, 1.05 * sc, 0.10 * sc), Vector3(-0.46 * sc, 0.52 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.10 * sc, 1.05 * sc, 0.10 * sc), Vector3(0.46 * sc, 0.52 * sc, 0.0), m_timber)
		_add_box(root, Vector3(1.12 * sc, 0.11 * sc, 0.12 * sc), Vector3(0.0, 1.02 * sc, 0.0), m_oak)
		if "wyrm_leather" in b:
			_add_box(root, Vector3(0.68 * sc, 0.62 * sc, 0.06 * sc), Vector3(0.0, 0.68 * sc, 0.04 * sc), _col_mat(Color(0.22, 0.30, 0.38), 0.78))
			_add_box(root, Vector3(0.60 * sc, 0.12 * sc, 0.08 * sc), Vector3(0.0, 0.72 * sc, 0.05 * sc), _col_mat(Color(0.16, 0.44, 0.28), 0.84), Vector3(0.0, 0.0, 18.0))
			_add_cyl(root, 0.06 * sc, 0.06 * sc, 0.09 * sc, Vector3(-0.22 * sc, 0.48 * sc, 0.06 * sc), m_gold, 8, Vector3(90.0, 0.0, 0.0))
			_add_cyl(root, 0.06 * sc, 0.06 * sc, 0.09 * sc, Vector3(0.22 * sc, 0.48 * sc, 0.06 * sc), m_gold, 8, Vector3(90.0, 0.0, 0.0))
		else:
			_add_box(root, Vector3(0.20 * sc, 0.34 * sc, 0.14 * sc), Vector3(-0.20 * sc, 0.72 * sc, 0.04 * sc), _col_mat(Color(0.62, 0.20, 0.18), 0.72))
			_add_box(root, Vector3(0.18 * sc, 0.30 * sc, 0.14 * sc), Vector3(0.20 * sc, 0.74 * sc, 0.04 * sc), _col_mat(Color(0.54, 0.18, 0.16), 0.72))
			_add_cyl(root, 0.22 * sc, 0.24 * sc, 0.22 * sc, Vector3(0.0, 0.11 * sc, 0.06 * sc), m_oak, 10)
		return true

	if "courier_map_table" in b or "table" in b:
		for tx: float in [-0.46 * sc, 0.46 * sc]:
			_add_box(root, Vector3(0.10 * sc, 0.56 * sc, 0.54 * sc), Vector3(tx, 0.28 * sc, 0.0), m_timber)
		_add_box(root, Vector3(1.16 * sc, 0.08 * sc, 0.68 * sc), Vector3(0.0, 0.58 * sc, 0.0), m_oak)
		if "map" in b:
			_add_box(root, Vector3(0.84 * sc, 0.03 * sc, 0.48 * sc), Vector3(-0.04 * sc, 0.63 * sc, 0.0), _col_mat(Color(0.92, 0.86, 0.68), 0.88), Vector3.ZERO, false)
			_add_box(root, Vector3(0.58 * sc, 0.035 * sc, 0.06 * sc), Vector3(-0.04 * sc, 0.635 * sc, 0.02 * sc), _col_mat(Color(0.24, 0.44, 0.66), 0.85), Vector3.ZERO, false)
			_add_cyl(root, 0.07 * sc, 0.07 * sc, 0.04 * sc, Vector3(0.42 * sc, 0.64 * sc, 0.14 * sc), m_gold, 10, Vector3.ZERO, false)
			_add_box(root, Vector3(0.04 * sc, 0.09 * sc, 0.04 * sc), Vector3(-0.18 * sc, 0.68 * sc, -0.06 * sc), _col_mat(Color(0.82, 0.22, 0.20), 0.80), Vector3.ZERO, false)
		else:
			_add_box(root, Vector3(0.32 * sc, 0.03 * sc, 0.68 * sc), Vector3(0.0, 0.63 * sc, 0.0), _col_mat(Color(0.90, 0.86, 0.78), 0.88), Vector3.ZERO, false)
			_add_cyl(root, 0.11 * sc, 0.09 * sc, 0.08 * sc, Vector3(0.0, 0.67 * sc, 0.0), _col_mat(Color(0.82, 0.60, 0.24), 0.86), 8, Vector3.ZERO, false)
			_add_cyl(root, 0.03 * sc, 0.03 * sc, 0.12 * sc, Vector3(0.34 * sc, 0.69 * sc, 0.08 * sc), _col_mat(Color(0.94, 0.90, 0.80), 0.80), 6, Vector3.ZERO, false)
		return true

	if "tent_" in b:
		var is_tan := "tan" in b
		var c_main := _surf_mat(TEX_CANVAS, Color(0.88, 0.82, 0.68) if is_tan else Color(0.42, 0.60, 0.46), 1.10, 0.90)
		var c_trim := _surf_mat(TEX_CANVAS, Color(0.74, 0.66, 0.50) if is_tan else Color(0.30, 0.44, 0.34), 1.10, 0.92)
		_add_cyl(root, 0.05 * sc, 0.06 * sc, 1.50 * sc, Vector3(0.0, 0.75 * sc, -0.68 * sc), m_timber, 6)
		_add_cyl(root, 0.05 * sc, 0.06 * sc, 1.50 * sc, Vector3(0.0, 0.75 * sc, 0.68 * sc), m_timber, 6)
		_add_box(root, Vector3(0.10 * sc, 0.10 * sc, 1.62 * sc), Vector3(0.0, 1.44 * sc, 0.0), m_timber)
		for side: float in [-1.0, 1.0]:
			_add_box(root, Vector3(1.16 * sc, 0.07 * sc, 1.46 * sc), Vector3(side * 0.42 * sc, 0.76 * sc, 0.0), c_main, Vector3(0.0, 0.0, -side * 48.0))
			# Tied-back front doorway canvas flaps + wooden ground pegs
			_add_box(root, Vector3(0.26 * sc, 0.86 * sc, 0.05 * sc), Vector3(side * 0.36 * sc, 0.43 * sc, 0.66 * sc), c_trim, Vector3(0.0, side * 18.0, -side * 12.0), false)
			_add_cyl(root, 0.025 * sc, 0.03 * sc, 0.24 * sc, Vector3(side * 0.90 * sc, 0.09 * sc, 0.54 * sc), m_oak, 6, Vector3(0.0, 0.0, side * 24.0), false)
			_add_cyl(root, 0.025 * sc, 0.03 * sc, 0.24 * sc, Vector3(side * 0.90 * sc, 0.09 * sc, -0.54 * sc), m_oak, 6, Vector3(0.0, 0.0, side * 24.0), false)
		# Closed rear canvas wall & dark doorway interior
		_add_box(root, Vector3(0.96 * sc, 0.88 * sc, 0.06 * sc), Vector3(0.0, 0.44 * sc, -0.66 * sc), c_trim)
		_add_box(root, Vector3(0.52 * sc, 0.80 * sc, 0.06 * sc), Vector3(0.0, 0.40 * sc, 0.62 * sc), _col_mat(Color(0.10, 0.09, 0.11), 0.94), Vector3.ZERO, false)
		return true

	if "stall_" in b:
		var is_food := "food" in b
		for px: float in [-0.52 * sc, 0.52 * sc]:
			for pz: float in [-0.28 * sc, 0.28 * sc]:
				_add_box(root, Vector3(0.08 * sc, 1.18 * sc, 0.08 * sc), Vector3(px, 0.59 * sc, pz), m_timber)
		# Corner knee-braces supporting awning beams
		for px: float in [-0.44 * sc, 0.44 * sc]:
			_add_box(root, Vector3(0.24 * sc, 0.055 * sc, 0.055 * sc), Vector3(px, 0.98 * sc, 0.26 * sc), m_timber, Vector3(0.0, 0.0, -38.0 if px > 0.0 else 38.0), false)
		_add_box(root, Vector3(1.18 * sc, 0.44 * sc, 0.58 * sc), Vector3(0.0, 0.22 * sc, 0.0), m_timber)
		_add_box(root, Vector3(1.26 * sc, 0.08 * sc, 0.66 * sc), Vector3(0.0, 0.47 * sc, 0.0), m_oak)
		var ac_a := Color(0.72, 0.20, 0.18) if is_food else Color(0.20, 0.50, 0.32)
		var ac_b := Color(0.94, 0.90, 0.80)
		var m_can_a := _surf_mat(TEX_CANVAS, ac_a, 1.25, 0.90)
		var m_can_b := _surf_mat(TEX_CANVAS, ac_b, 1.25, 0.90)
		for si in range(4):
			var sw := 1.32 * sc / 4.0
			var sx := -0.66 * sc + sw * (float(si) + 0.5)
			var cmat := m_can_a if si % 2 == 0 else m_can_b
			_add_box(root, Vector3(sw + 0.004, 0.055 * sc, 0.80 * sc), Vector3(sx, 1.18 * sc, 0.05 * sc), cmat, Vector3(15.0, 0.0, 0.0))
			_add_box(root, Vector3(sw + 0.004, 0.12 * sc, 0.035 * sc), Vector3(sx, 1.02 * sc, 0.44 * sc), cmat, Vector3.ZERO, false)
		if is_food:
			_add_cyl(root, 0.13 * sc, 0.13 * sc, 0.09 * sc, Vector3(-0.32 * sc, 0.55 * sc, 0.0), _col_mat(Color(0.90, 0.72, 0.24), 0.82), 10, Vector3.ZERO, false)
			_add_cyl(root, 0.08 * sc, 0.11 * sc, 0.20 * sc, Vector3(0.0, 0.56 * sc, 0.0), m_thatch, 8, Vector3(0.0, 0.0, 90.0), false)
			_add_cyl(root, 0.06 * sc, 0.09 * sc, 0.19 * sc, Vector3(0.32 * sc, 0.60 * sc, 0.0), _surf_mat(TEX_BRICK, Color(0.84, 0.72, 0.62), 1.5, 0.84), 8, Vector3.ZERO, false)
		else:
			_add_cyl(root, 0.14 * sc, 0.14 * sc, 0.09 * sc, Vector3(-0.32 * sc, 0.55 * sc, 0.0), _surf_mat(TEX_BURLAP, Color(0.86, 0.76, 0.54), 1.4, 0.90), 10, Vector3.ZERO, false)
			_add_box(root, Vector3(0.24 * sc, 0.16 * sc, 0.22 * sc), Vector3(0.0, 0.58 * sc, 0.0), m_oak, Vector3.ZERO, false)
			_add_cyl(root, 0.08 * sc, 0.10 * sc, 0.18 * sc, Vector3(0.32 * sc, 0.59 * sc, 0.0), m_iron, 8, Vector3.ZERO, false)
		return true

	if "church_pulpit" in b or "pulpit" in b:
		_add_box(root, Vector3(1.12 * sc, 0.16 * sc, 0.94 * sc), Vector3(0.0, 0.08 * sc, 0.0), m_stone)
		_add_box(root, Vector3(0.62 * sc, 0.74 * sc, 0.52 * sc), Vector3(0.0, 0.52 * sc, 0.0), m_stone)
		_add_box(root, Vector3(0.66 * sc, 0.08 * sc, 0.56 * sc), Vector3(0.0, 0.91 * sc, 0.02 * sc), m_oak, Vector3(14.0, 0.0, 0.0))
		_add_box(root, Vector3(0.34 * sc, 0.44 * sc, 0.04 * sc), Vector3(0.0, 0.52 * sc, 0.28 * sc), _col_mat(Color(0.68, 0.16, 0.16), 0.86))
		_add_box(root, Vector3(0.28 * sc, 0.04 * sc, 0.34 * sc), Vector3(0.0, 0.96 * sc, 0.02 * sc), _col_mat(Color(0.92, 0.88, 0.74), 0.88), Vector3(14.0, 0.0, 0.0))
		for bx: float in [-0.46 * sc, 0.46 * sc]:
			_add_cyl(root, 0.08 * sc, 0.11 * sc, 0.62 * sc, Vector3(bx, 0.38 * sc, 0.18 * sc), m_iron, 8)
			_add_cyl(root, 0.02 * sc, 0.10 * sc, 0.18 * sc, Vector3(bx, 0.76 * sc, 0.18 * sc), _col_mat(Color(1.0, 0.56, 0.16), 0.30, Color(1.0, 0.52, 0.14), maxf(1.4, emissive_boost * 2.5)), 6, Vector3.ZERO, false)
		return true

	if "hay_bale" in b:
		# Bundled layered straw bale with recessed twin twine straps & loose golden straw ends
		_add_box(root, Vector3(0.74 * sc, 0.42 * sc, 0.50 * sc), Vector3(0.0, 0.21 * sc, 0.0), m_thatch)
		_add_box(root, Vector3(0.78 * sc, 0.24 * sc, 0.54 * sc), Vector3(0.0, 0.22 * sc, 0.0), m_thatch, Vector3(0.0, 2.5, 0.0), false)
		for bx: float in [-0.20 * sc, 0.20 * sc]:
			_add_box(root, Vector3(0.045 * sc, 0.44 * sc, 0.55 * sc), Vector3(bx, 0.21 * sc, 0.0), m_timber, Vector3.ZERO, false)
		return true

	if "water_trough" in b:
		# Hollow-rimmed oak plank water trough with corner legs, iron bands & recessed shimmering water
		for lx: float in [-0.42 * sc, 0.42 * sc]:
			for lz: float in [-0.18 * sc, 0.18 * sc]:
				_add_box(root, Vector3(0.07 * sc, 0.34 * sc, 0.07 * sc), Vector3(lx, 0.17 * sc, lz), m_timber)
		_add_box(root, Vector3(0.94 * sc, 0.07 * sc, 0.42 * sc), Vector3(0.0, 0.06 * sc, 0.0), m_timber)
		for sz: float in [-0.19 * sc, 0.19 * sc]:
			_add_box(root, Vector3(0.96 * sc, 0.28 * sc, 0.06 * sc), Vector3(0.0, 0.20 * sc, sz), m_oak)
		for sx: float in [-0.46 * sc, 0.46 * sc]:
			_add_box(root, Vector3(0.06 * sc, 0.28 * sc, 0.44 * sc), Vector3(sx, 0.20 * sc, 0.0), m_oak)
		_add_box(root, Vector3(0.84 * sc, 0.04 * sc, 0.31 * sc), Vector3(0.0, 0.27 * sc, 0.0), _col_mat(Color(0.18, 0.48, 0.72), 0.20, Color(0.12, 0.36, 0.56), 0.25), Vector3.ZERO, false)
		for bx: float in [-0.30 * sc, 0.30 * sc]:
			_add_box(root, Vector3(0.045 * sc, 0.30 * sc, 0.46 * sc), Vector3(bx, 0.20 * sc, 0.0), m_iron, Vector3.ZERO, false)
		return true

	if "bed" in b:
		for px: float in [-0.38 * sc, 0.38 * sc]:
			for pz: float in [-0.24 * sc, 0.24 * sc]:
				_add_box(root, Vector3(0.08 * sc, 0.46 * sc, 0.08 * sc), Vector3(px, 0.23 * sc, pz), m_timber)
		_add_box(root, Vector3(0.80 * sc, 0.16 * sc, 0.52 * sc), Vector3(0.0, 0.18 * sc, 0.0), m_thatch)
		_add_box(root, Vector3(0.56 * sc, 0.12 * sc, 0.48 * sc), Vector3(-0.10 * sc, 0.29 * sc, 0.0), _col_mat(Color(0.20, 0.34, 0.58), 0.88))
		_add_box(root, Vector3(0.18 * sc, 0.10 * sc, 0.40 * sc), Vector3(0.24 * sc, 0.30 * sc, 0.0), _col_mat(Color(0.92, 0.88, 0.78), 0.86))
		return true

	return false


static func build_prop_3d(tex_name: String, pixel_size: float = 0.050, emissive_boost: float = 0.0) -> Node3D:
	var b := tex_name.get_file().to_lower()
	var root := Node3D.new()
	root.name = "PropMesh3D"
	root.set_meta("prop_tex", b)

	var sc := clampf(pixel_size / 0.050, 0.72, 1.45)
	var m_oak := _surf_mat(TEX_OAK, Color(0.88, 0.78, 0.68), 0.90, 0.86)
	var m_timber := _surf_mat(TEX_TIMBER, Color(0.76, 0.68, 0.58), 0.92, 0.90)
	var m_bark := _surf_mat(TEX_BARK, Color(0.92, 0.86, 0.80), 1.05, 0.92)
	var m_thatch := _surf_mat(TEX_THATCH, Color(1.0, 0.96, 0.84), 1.05, 0.92)
	var m_stone := _surf_mat(TEX_STONE, Color(0.84, 0.84, 0.88), 0.80, 0.90)
	var m_basalt := _surf_mat(TEX_BASALT, Color(0.82, 0.82, 0.88), 0.82, 0.92)
	var m_iron := _surf_mat(TEX_IRON, Color(0.86, 0.88, 0.94), 1.30, 0.54)
	var m_gold := _col_mat(Color(0.86, 0.68, 0.24), 0.36, Color(0.92, 0.74, 0.24), 0.25, 0.68)

	if _build_trees_and_foliage(root, b, sc, m_bark, m_oak):
		return root

	if _build_sanctuary_and_harbor_props(root, b, sc, m_oak, m_timber, m_bark, m_thatch, m_stone, m_iron, m_gold, emissive_boost):
		return root

	var cat_mats := {
		"oak": m_oak,
		"timber": m_timber,
		"bark": m_bark,
		"stone": m_stone,
		"limestone": _surf_mat(TEX_LIMESTONE, Color(0.98, 0.96, 0.90), 0.85, 0.88),
		"brick": _surf_mat(TEX_BRICK, Color(0.96, 0.90, 0.86), 0.90, 0.88),
		"basalt": m_basalt,
		"leaf": _surf_mat(TEX_LEAF, Color(0.92, 0.98, 0.88), 1.15, 0.88, true),
		"burlap": _surf_mat(TEX_BURLAP, Color(0.96, 0.90, 0.78), 1.20, 0.92),
		"canvas": _surf_mat(TEX_CANVAS, Color.WHITE, 1.20, 0.90),
		"iron": m_iron,
		"gold": m_gold,
	}
	if PropCatalog.build_extended_prop(root, b, sc, cat_mats, emissive_boost):
		return root

	# Fountains vs Rustic Roofed Village Wells
	if "spring_well" in b or ("well" in b and not ("fountain" in b)):
		var m_shing := _surf_mat(TEX_SHINGLES, Color(0.94, 0.88, 0.80), 1.15, 0.88)
		_add_cyl(root, 0.58 * sc, 0.64 * sc, 0.54 * sc, Vector3(0.0, 0.27 * sc, 0.0), m_stone, 10)
		_add_cyl(root, 0.46 * sc, 0.46 * sc, 0.06 * sc, Vector3(0.0, 0.50 * sc, 0.0), _col_mat(Color(0.12, 0.34, 0.52), 0.20, Color(0.08, 0.24, 0.40), 0.20), 10, Vector3.ZERO, false)
		for wx: float in [-0.46 * sc, 0.46 * sc]:
			_add_box(root, Vector3(0.10 * sc, 1.06 * sc, 0.10 * sc), Vector3(wx, 0.96 * sc, 0.0), m_timber)
		_add_cyl(root, 0.06 * sc, 0.06 * sc, 0.92 * sc, Vector3(0.0, 1.08 * sc, 0.0), m_oak, 8, Vector3(0.0, 0.0, 90.0))
		_add_cyl(root, 0.09 * sc, 0.09 * sc, 0.22 * sc, Vector3(0.0, 1.08 * sc, 0.0), _surf_mat(TEX_BURLAP, Color(0.84, 0.72, 0.48), 1.4, 0.90), 8, Vector3(0.0, 0.0, 90.0), false)
		_add_box(root, Vector3(0.16 * sc, 0.05 * sc, 0.05 * sc), Vector3(0.56 * sc, 1.08 * sc, 0.06 * sc), m_iron, Vector3.ZERO, false)
		# Pitched wood-shingle canopy roof over well
		for side: float in [-1.0, 1.0]:
			_add_box(root, Vector3(1.18 * sc, 0.08 * sc, 0.64 * sc), Vector3(0.0, 1.62 * sc, side * 0.22 * sc), m_shing, Vector3(side * 34.0, 0.0, 0.0))
		_add_box(root, Vector3(1.22 * sc, 0.09 * sc, 0.10 * sc), Vector3(0.0, 1.80 * sc, 0.0), m_timber)
		return root

	if "fountain" in b:
		var m_lime := _surf_mat(TEX_LIMESTONE, Color(0.98, 0.96, 0.90), 0.85, 0.88)
		_add_cyl(root, 0.84 * sc, 0.88 * sc, 0.12 * sc, Vector3(0.0, 0.06 * sc, 0.0), m_lime, 8)
		_add_cyl(root, 0.72 * sc, 0.76 * sc, 0.36 * sc, Vector3(0.0, 0.26 * sc, 0.0), m_lime, 8)
		_add_cyl(root, 0.60 * sc, 0.60 * sc, 0.06 * sc, Vector3(0.0, 0.42 * sc, 0.0), _col_mat(Color(0.18, 0.48, 0.72), 0.20, Color(0.12, 0.36, 0.56), 0.25), 10, Vector3.ZERO, false)
		_add_cyl(root, 0.14 * sc, 0.22 * sc, 0.76 * sc, Vector3(0.0, 0.62 * sc, 0.0), m_lime, 8)
		_add_cyl(root, 0.38 * sc, 0.16 * sc, 0.18 * sc, Vector3(0.0, 1.02 * sc, 0.0), m_lime, 8)
		_add_cyl(root, 0.05 * sc, 0.10 * sc, 0.24 * sc, Vector3(0.0, 1.22 * sc, 0.0), m_gold, 8, Vector3.ZERO, false)
		_add_cyl(root, 0.08 * sc, 0.14 * sc, 0.42 * sc, Vector3(0.0, 0.66 * sc, 0.0), _col_mat(Color(0.62, 0.86, 0.98), 0.18, Color(0.45, 0.72, 0.88), 0.35), 8, Vector3.ZERO, false)
		return root

	if "dragon_egg_shards" in b:
		_add_cyl(root, 0.38 * sc, 0.44 * sc, 0.10 * sc, Vector3(0.0, 0.05 * sc, 0.0), m_thatch, 10)
		for si in range(5):
			var a := float(si) * 1.25
			_add_box(root, Vector3(0.12 * sc, 0.10 * sc, 0.05 * sc), Vector3(cos(a) * 0.20 * sc, 0.10 * sc, sin(a) * 0.16 * sc), _col_mat(Color(0.12, 0.12, 0.16), 0.45, Color(0.95, 0.72, 0.20), 0.40), Vector3(25.0, rad_to_deg(a), 15.0))
		return root

	if "dragon_egg" in b:
		var egg_m := _col_mat(Color(0.10, 0.10, 0.14), 0.32, Color(0.76, 0.54, 0.14), maxf(0.18, emissive_boost * 0.5), 0.35)
		_add_cyl(root, 0.36 * sc, 0.42 * sc, 0.12 * sc, Vector3(0.0, 0.06 * sc, 0.0), m_thatch, 10)
		_add_sphere(root, 0.21 * sc, Vector3(1.0, 1.32, 1.0), Vector3(0.0, 0.32 * sc, 0.0), egg_m)
		_add_cyl(root, 0.215 * sc, 0.215 * sc, 0.04 * sc, Vector3(0.0, 0.31 * sc, 0.0), m_gold, 12, Vector3(12.0, 0.0, -8.0), false)
		return root

	if "cairn" in b:
		var rm_c := _surf_mat(TEX_CLIFF_ROCK, Color(0.86, 0.86, 0.88), 0.90, 0.90, true)
		_add_craggy(root, Vector3(0.32 * sc, 0.18 * sc, 0.28 * sc), Vector3(0.0, 0.11 * sc, 0.0), rm_c, 0, Vector3(0.0, 12.0, 0.0))
		_add_craggy(root, Vector3(0.24 * sc, 0.15 * sc, 0.22 * sc), Vector3(0.0, 0.30 * sc, 0.0), rm_c, 1, Vector3(0.0, 48.0, 0.0))
		_add_craggy(root, Vector3(0.15 * sc, 0.13 * sc, 0.15 * sc), Vector3(0.0, 0.46 * sc, 0.0), rm_c, 2, Vector3(0.0, -24.0, 0.0))
		return root

	if "boulder" in b or "cliff_rock" in b or "river_stone" in b or "clay_bank" in b:
		# Sculpted angular craggy rock formations (fixes smooth spheres & wood-textured clay banks!)
		var is_clay := "clay" in b
		var rock_tex := TEX_CLIFF_EARTH if is_clay else (TEX_BASALT if "shrine" in b else TEX_CLIFF_ROCK)
		var rm := _surf_mat(rock_tex, Color(0.92, 0.84, 0.74) if is_clay else Color(0.88, 0.90, 0.92), 0.92, 0.90, true)
		_add_craggy(root, Vector3(0.42 * sc, 0.30 * sc, 0.38 * sc), Vector3(0.0, 0.22 * sc, 0.0), rm, 0, Vector3(0.0, 22.0, 0.0))
		_add_craggy(root, Vector3(0.24 * sc, 0.20 * sc, 0.24 * sc), Vector3(0.22 * sc, 0.15 * sc, 0.12 * sc), rm, 2, Vector3(6.0, 114.0, -8.0))
		return root

	# Lanterns, Campfires, Braziers, Sconces, Candelabras
	if "lantern" in b:
		var m_lime_l := _surf_mat(TEX_LIMESTONE, Color(0.92, 0.90, 0.86), 0.95, 0.90)
		_add_cyl(root, 0.12 * sc, 0.16 * sc, 0.14 * sc, Vector3(0.0, 0.07 * sc, 0.0), m_lime_l, 6)
		_add_cyl(root, 0.045 * sc, 0.068 * sc, 0.88 * sc, Vector3(0.0, 0.54 * sc, 0.0), m_iron, 6)
		_add_cyl(root, 0.09 * sc, 0.09 * sc, 0.05 * sc, Vector3(0.0, 0.94 * sc, 0.0), m_iron, 6, Vector3.ZERO, false)
		_add_cyl(root, 0.14 * sc, 0.11 * sc, 0.22 * sc, Vector3(0.0, 1.07 * sc, 0.0), _col_mat(Color(1.0, 0.86, 0.48), 0.25, Color(1.0, 0.72, 0.28), maxf(1.2, emissive_boost * 4.0)), 6, Vector3.ZERO, false)
		_add_cyl(root, 0.02 * sc, 0.20 * sc, 0.15 * sc, Vector3(0.0, 1.24 * sc, 0.0), m_iron, 6, Vector3.ZERO, false)
		return root

	if "campfire" in b:
		for si in range(6):
			var a := float(si) * (TAU / 6.0)
			_add_box(root, Vector3(0.16 * sc, 0.12 * sc, 0.14 * sc), Vector3(cos(a) * 0.28 * sc, 0.06 * sc, sin(a) * 0.28 * sc), m_stone, Vector3(0.0, rad_to_deg(a), 0.0))
		for li in range(3):
			var a := float(li) * (TAU / 3.0) + 0.3
			_add_cyl(root, 0.05 * sc, 0.06 * sc, 0.48 * sc, Vector3(cos(a) * 0.06 * sc, 0.14 * sc, sin(a) * 0.06 * sc), m_bark, 6, Vector3(58.0, rad_to_deg(a), 0.0))
		var ember_e := maxf(1.8, emissive_boost * 3.5)
		_add_cyl(root, 0.02 * sc, 0.15 * sc, 0.26 * sc, Vector3(0.0, 0.20 * sc, 0.0), _col_mat(Color(1.0, 0.54, 0.14), 0.30, Color(1.0, 0.48, 0.10), ember_e), 6, Vector3.ZERO, false)
		return root

	if "brazier" in b or "sconce" in b or "candelabra" in b:
		var lit := ("_on" in b) or ("_lit" in b) or emissive_boost > 0.08
		_add_cyl(root, 0.10 * sc, 0.16 * sc, 0.56 * sc, Vector3(0.0, 0.28 * sc, 0.0), m_gold if "candelabra" in b else m_iron, 8)
		_add_cyl(root, 0.26 * sc, 0.14 * sc, 0.18 * sc, Vector3(0.0, 0.62 * sc, 0.0), m_gold if "candelabra" in b else m_iron, 10)
		var fcol := Color(1.0, 0.56, 0.14) if lit else Color(0.16, 0.14, 0.16)
		_add_cyl(root, 0.02 * sc, 0.16 * sc, 0.22 * sc, Vector3(0.0, 0.78 * sc, 0.0), _col_mat(fcol, 0.35, Color(1.0, 0.54, 0.16), 2.4 if lit else 0.0), 8, Vector3.ZERO, false)
		return root

	if "brotherhood_banner" in b or "signal_mast" in b:
		_add_cyl(root, 0.04 * sc, 0.05 * sc, 1.55 * sc, Vector3(0.0, 0.78 * sc, 0.0), m_timber, 8)
		_add_box(root, Vector3(0.62 * sc, 0.06 * sc, 0.06 * sc), Vector3(0.0, 1.38 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.46 * sc, 0.82 * sc, 0.04 * sc), Vector3(0.0, 0.94 * sc, 0.03 * sc), _col_mat(Color(0.14, 0.42, 0.26), 0.88))
		_add_box(root, Vector3(0.18 * sc, 0.18 * sc, 0.05 * sc), Vector3(0.0, 0.98 * sc, 0.035 * sc), m_gold)
		return root

	if "noticeboard" in b or "wanted_poster" in b or "drill_board" in b or "milestone" in b or "dropped_note" in b:
		if "milestone" in b:
			_add_cyl(root, 0.18 * sc, 0.22 * sc, 0.78 * sc, Vector3(0.0, 0.39 * sc, 0.0), m_stone, 8)
			return root
		if "dropped_note" in b:
			_add_box(root, Vector3(0.32 * sc, 0.03 * sc, 0.40 * sc), Vector3(0.0, 0.02 * sc, 0.0), _col_mat(Color(0.92, 0.86, 0.68), 0.85, Color(1.0, 0.88, 0.52), 0.55), Vector3(0.0, 18.0, 0.0), false)
			return root
		_add_box(root, Vector3(0.08 * sc, 0.94 * sc, 0.08 * sc), Vector3(-0.26 * sc, 0.47 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.08 * sc, 0.94 * sc, 0.08 * sc), Vector3(0.26 * sc, 0.47 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.64 * sc, 0.48 * sc, 0.07 * sc), Vector3(0.0, 0.68 * sc, 0.0), m_oak)
		_add_box(root, Vector3(0.46 * sc, 0.32 * sc, 0.08 * sc), Vector3(0.0, 0.68 * sc, 0.01 * sc), _col_mat(Color(0.90, 0.82, 0.64), 0.90), Vector3.ZERO, false)
		_add_box(root, Vector3(0.07 * sc, 0.07 * sc, 0.09 * sc), Vector3(0.08 * sc, 0.58 * sc, 0.015 * sc), _col_mat(Color(0.76, 0.18, 0.16), 0.72), Vector3.ZERO, false)
		# Pitched wood-shingle rain hood above noticeboard
		var m_shing_n := _surf_mat(TEX_SHINGLES, Color(0.92, 0.86, 0.78), 1.25, 0.88)
		for side: float in [-1.0, 1.0]:
			_add_box(root, Vector3(0.76 * sc, 0.05 * sc, 0.22 * sc), Vector3(0.0, 0.98 * sc, side * 0.09 * sc), m_shing_n, Vector3(side * 28.0, 0.0, 0.0), false)
		return root

	if "foundry_gantry" in b or "crane" in b:
		_add_box(root, Vector3(0.12 * sc, 1.75 * sc, 0.12 * sc), Vector3(-0.42 * sc, 0.88 * sc, 0.0), m_timber, Vector3(0.0, 0.0, -10.0))
		_add_box(root, Vector3(0.12 * sc, 1.75 * sc, 0.12 * sc), Vector3(0.42 * sc, 0.88 * sc, 0.0), m_timber, Vector3(0.0, 0.0, 10.0))
		_add_box(root, Vector3(1.08 * sc, 0.14 * sc, 0.16 * sc), Vector3(0.0, 1.68 * sc, 0.0), m_timber)
		_add_cyl(root, 0.03 * sc, 0.03 * sc, 0.68 * sc, Vector3(0.0, 1.30 * sc, 0.0), m_iron, 6)
		return root

	if "bell_mould" in b:
		_add_cyl(root, 0.32 * sc, 0.46 * sc, 0.72 * sc, Vector3(0.0, 0.36 * sc, 0.0), _surf_mat(TEX_BRICK, Color(0.76, 0.64, 0.56)), 12)
		_add_cyl(root, 0.48 * sc, 0.48 * sc, 0.08 * sc, Vector3(0.0, 0.24 * sc, 0.0), m_iron, 12)
		return root

	if "ballista" in b:
		_add_box(root, Vector3(0.74 * sc, 0.22 * sc, 0.94 * sc), Vector3(0.0, 0.28 * sc, 0.0), m_timber)
		for wx in [-0.42 * sc, 0.42 * sc]:
			for wz in [-0.30 * sc, 0.30 * sc]:
				_add_cyl(root, 0.18 * sc, 0.18 * sc, 0.08 * sc, Vector3(wx, 0.18 * sc, wz), m_oak, 10, Vector3(0.0, 0.0, 90.0))
		_add_box(root, Vector3(1.15 * sc, 0.09 * sc, 0.12 * sc), Vector3(0.0, 0.46 * sc, -0.22 * sc), m_timber)
		_add_box(root, Vector3(0.14 * sc, 0.10 * sc, 1.08 * sc), Vector3(0.0, 0.48 * sc, 0.0), m_iron)
		return root

	if "river_chain_boom" in b or "sky_net" in b:
		_add_cyl(root, 0.08 * sc, 0.08 * sc, 2.2 * sc, Vector3(0.0, 0.16 * sc, 0.0), m_iron, 8, Vector3(0.0, 0.0, 90.0))
		_add_box(root, Vector3(2.1 * sc, 0.18 * sc, 0.20 * sc), Vector3(0.0, 0.16 * sc, 0.0), m_timber)
		return root

	if "bolt" in b:
		_add_cyl(root, 0.04 * sc, 0.04 * sc, 0.55 * sc, Vector3(0.0, 0.06 * sc, 0.0), m_iron, 6, Vector3(90.0, 0.0, 0.0), false)
		return root

	# Crates, Barrels, Buckets, Woodpiles, Cauldrons, Chests & Dungeon Props
	if "woodpile" in b or "log_stack" in b:
		for li in range(3):
			_add_cyl(root, 0.08 * sc, 0.08 * sc, 0.56 * sc, Vector3(0.0, 0.09 * sc, (-0.16 + float(li) * 0.16) * sc), m_bark, 8, Vector3(0.0, 0.0, 90.0))
		for li2 in range(2):
			_add_cyl(root, 0.08 * sc, 0.08 * sc, 0.56 * sc, Vector3(0.0, 0.22 * sc, (-0.08 + float(li2) * 0.16) * sc), m_bark, 8, Vector3(0.0, 0.0, 90.0))
		return root

	if "barrel" in b or "herring_bucket" in b or "water_bucket" in b:
		var is_bkt := "bucket" in b
		var bw := 0.20 * sc if is_bkt else 0.26 * sc
		var bh := 0.34 * sc if is_bkt else 0.60 * sc
		if is_bkt:
			_add_cyl(root, bw, bw * 0.82, bh, Vector3(0.0, bh * 0.5, 0.0), m_oak, 10)
			for hy: float in [0.10, 0.26]:
				_add_cyl(root, bw * 0.98, bw * 0.98, 0.036 * sc, Vector3(0.0, hy * sc, 0.0), m_iron, 10, Vector3.ZERO, false)
			_add_cyl(root, bw * 0.84, bw * 0.84, 0.04 * sc, Vector3(0.0, bh - 0.03 * sc, 0.0), _col_mat(Color(0.20, 0.50, 0.76), 0.20), 10, Vector3.ZERO, false)
		else:
			_add_bilged_barrel(root, bw, bh, Vector3(0.0, bh * 0.5, 0.0), m_oak, m_iron)
		return root

	if "cauldron" in b or "stew_pot" in b:
		for li in range(3):
			var a := float(li) * (TAU / 3.0) + 0.2
			_add_cyl(root, 0.04 * sc, 0.04 * sc, 0.36 * sc, Vector3(cos(a) * 0.05 * sc, 0.05 * sc, sin(a) * 0.05 * sc), m_bark, 6, Vector3(82.0, rad_to_deg(a), 0.0))
			_add_cyl(root, 0.025 * sc, 0.03 * sc, 0.34 * sc, Vector3(cos(a) * 0.24 * sc, 0.17 * sc, sin(a) * 0.24 * sc), m_iron, 6, Vector3(0.0, -rad_to_deg(a), 18.0))
		_add_box(root, Vector3(0.24 * sc, 0.04 * sc, 0.24 * sc), Vector3(0.0, 0.05 * sc, 0.0), _col_mat(Color(1.0, 0.44, 0.10), 0.35, Color(1.0, 0.42, 0.10), 1.6), Vector3.ZERO, false)
		_add_cyl(root, 0.29 * sc, 0.24 * sc, 0.34 * sc, Vector3(0.0, 0.28 * sc, 0.0), m_iron, 12)
		_add_cyl(root, 0.31 * sc, 0.31 * sc, 0.05 * sc, Vector3(0.0, 0.45 * sc, 0.0), m_iron, 12)
		_add_cyl(root, 0.25 * sc, 0.25 * sc, 0.04 * sc, Vector3(0.0, 0.46 * sc, 0.0), _col_mat(Color(0.26, 0.62, 0.34), 0.26, Color(0.24, 0.58, 0.30), 0.40), 10, Vector3.ZERO, false)
		return root

	if "treasure_chest" in b:
		var open_c := "open" in b
		_add_box(root, Vector3(0.66 * sc, 0.28 * sc, 0.44 * sc), Vector3(0.0, 0.14 * sc, 0.0), m_oak)
		for band_x: float in [-0.24 * sc, 0.24 * sc]:
			_add_box(root, Vector3(0.06 * sc, 0.29 * sc, 0.46 * sc), Vector3(band_x, 0.145 * sc, 0.0), m_iron, Vector3.ZERO, false)
		# Arched barrel-vault oak chest lid with wrought-iron straps
		_add_cyl(root, 0.22 * sc, 0.22 * sc, 0.68 * sc, Vector3(0.0, 0.29 * sc if not open_c else 0.42 * sc, 0.0 if not open_c else -0.22 * sc), m_oak, 8, Vector3(0.0, 0.0, 90.0))
		_add_box(root, Vector3(0.10 * sc, 0.10 * sc, 0.06 * sc), Vector3(0.0, 0.25 * sc, 0.23 * sc), m_gold)
		if open_c:
			_add_box(root, Vector3(0.50 * sc, 0.10 * sc, 0.30 * sc), Vector3(0.0, 0.28 * sc, 0.0), m_gold)
		return root

	if "floor_spikes" in b:
		var up := "up" in b
		_add_box(root, Vector3(0.76 * sc, 0.04 * sc, 0.76 * sc), Vector3(0.0, 0.02 * sc, 0.0), m_basalt)
		var sh := (0.40 * sc) if up else (0.06 * sc)
		for sx in [-0.22 * sc, 0.0, 0.22 * sc]:
			for sz in [-0.22 * sc, 0.0, 0.22 * sc]:
				_add_cyl(root, 0.01 * sc, 0.06 * sc, sh, Vector3(sx, 0.04 * sc + sh * 0.5, sz), m_iron, 6)
		return root

	if "weight_plate" in b or "pressure_pad" in b or "heat_plate" in b or "rune_tile" in b or "conveyor" in b or "collapsing" in b or "cracked_floor" in b or "floor_pit" in b or "teleporter" in b:
		var lit := ("_down" in b) or ("_lit" in b)
		var pcol := Color(0.86, 0.70, 0.28) if ("weight" in b or "rune" in b) else (Color(0.88, 0.42, 0.18) if "heat" in b else (Color(0.32, 0.62, 0.90) if "teleporter" in b else Color(0.46, 0.48, 0.54)))
		var pm := _col_mat(pcol, 0.50, pcol, 0.45 if lit else 0.12)
		_add_box(root, Vector3(0.82 * sc, 0.06 * sc if not lit else 0.03 * sc, 0.82 * sc), Vector3(0.0, 0.03 * sc, 0.0), pm, Vector3.ZERO, false)
		return root

	if "crypt_stairs" in b or "stairs" in b or "hidden_ladder" in b:
		if "ladder" in b:
			_add_box(root, Vector3(0.08 * sc, 0.85 * sc, 0.08 * sc), Vector3(-0.22 * sc, 0.42 * sc, 0.0), m_oak)
			_add_box(root, Vector3(0.08 * sc, 0.85 * sc, 0.08 * sc), Vector3(0.22 * sc, 0.42 * sc, 0.0), m_oak)
			for ryi in range(4):
				_add_box(root, Vector3(0.44 * sc, 0.06 * sc, 0.06 * sc), Vector3(0.0, (0.14 + float(ryi) * 0.20) * sc, 0.0), m_timber)
			return root
		for st in range(4):
			_add_box(root, Vector3(0.92 * sc, 0.14 * sc, 0.24 * sc), Vector3(0.0, (0.07 + float(st) * 0.12) * sc, (-0.34 + float(st) * 0.22) * sc), m_stone)
		return root

	if "relief" in b or "tapestry" in b or "crest_" in b:
		var rm := _col_mat(Color(0.54, 0.18, 0.18), 0.88) if "tapestry" in b else m_basalt
		_add_box(root, Vector3(0.96 * sc, 1.05 * sc, 0.14 * sc), Vector3(0.0, 0.56 * sc, 0.0), rm)
		_add_box(root, Vector3(0.48 * sc, 0.48 * sc, 0.16 * sc), Vector3(0.0, 0.58 * sc, 0.02 * sc), m_gold)
		return root

	if "pedestal" in b or "altar" in b or "serpent_vent" in b:
		_add_box(root, Vector3(0.84 * sc, 0.58 * sc, 0.64 * sc), Vector3(0.0, 0.29 * sc, 0.0), m_stone)
		if "altar" in b:
			_add_box(root, Vector3(0.94 * sc, 0.10 * sc, 0.74 * sc), Vector3(0.0, 0.62 * sc, 0.0), m_gold)
		return root

	# Faithful cross-braced cargo crate (default for crates & coffer containers)
	_add_box(root, Vector3(0.54 * sc, 0.46 * sc, 0.54 * sc), Vector3(0.0, 0.23 * sc, 0.0), m_oak)
	for edge_y: float in [0.05 * sc, 0.43 * sc]:
		_add_box(root, Vector3(0.58 * sc, 0.06 * sc, 0.58 * sc), Vector3(0.0, edge_y, 0.0), m_timber, Vector3.ZERO, false)
	for cx: float in [-0.26 * sc, 0.26 * sc]:
		for cz: float in [-0.26 * sc, 0.26 * sc]:
			_add_box(root, Vector3(0.07 * sc, 0.46 * sc, 0.07 * sc), Vector3(cx, 0.23 * sc, cz), m_timber, Vector3.ZERO, false)
	_add_box(root, Vector3(0.46 * sc, 0.07 * sc, 0.04 * sc), Vector3(0.0, 0.24 * sc, 0.275 * sc), m_timber, Vector3(0.0, 0.0, 38.0), false)
	if emissive_boost > 0.1:
		_add_box(root, Vector3(0.22 * sc, 0.18 * sc, 0.22 * sc), Vector3(0.0, 0.54 * sc, 0.0), _col_mat(Color(1.0, 0.82, 0.34), 0.35, Color(1.0, 0.78, 0.28), emissive_boost), Vector3.ZERO, false)
	return root
