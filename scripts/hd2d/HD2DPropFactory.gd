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
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_BASALT := "res://assets/hd2d/textures/tex_shrine_basalt.png"
const TEX_CANVAS := "res://assets/hd2d/textures/tex_sail_canvas.png"
const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"

static var _tex_cache: Dictionary = {}
static var _surf_mat_cache: Dictionary = {}
static var _col_mat_cache: Dictionary = {}
static var _plain_box_cache: Dictionary = {}
static var _plain_cyl_cache: Dictionary = {}
static var _sphere_mesh_cache: Dictionary = {}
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


static func _surf_mat(tex_path: String, tint: Color = Color.WHITE, uv_dens: float = 0.85, rough: float = 0.88, triplanar: bool = true) -> StandardMaterial3D:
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
		var leaf_m := _surf_mat(TEX_LEAF, Color(0.92, 0.98, 0.88), 1.10, 0.88, true)
		var leaf_hi := _surf_mat(TEX_LEAF, Color(1.08, 1.14, 0.96), 1.10, 0.86, true)
		_add_cyl(root, 0.14 * sc, 0.23 * sc, 1.06 * sc, Vector3(0.0, 0.53 * sc, 0.0), m_bark, 8)
		for ri in range(3):
			var a := float(ri) * (TAU / 3.0) + 0.2
			_add_cyl(root, 0.05 * sc, 0.10 * sc, 0.38 * sc, Vector3(cos(a) * 0.19 * sc, 0.11 * sc, sin(a) * 0.19 * sc), m_bark, 6, Vector3(0.0, -rad_to_deg(a), 62.0))
		_add_cyl(root, 0.06 * sc, 0.10 * sc, 0.52 * sc, Vector3(-0.20 * sc, 1.05 * sc, 0.08 * sc), m_bark, 6, Vector3(12.0, 0.0, 34.0))
		_add_cyl(root, 0.06 * sc, 0.10 * sc, 0.52 * sc, Vector3(0.20 * sc, 1.08 * sc, -0.06 * sc), m_bark, 6, Vector3(-10.0, 0.0, -34.0))
		_add_sphere(root, 0.64 * sc, Vector3(1.05, 0.86, 1.02), Vector3(0.0, 1.44 * sc, 0.0), leaf_m)
		_add_sphere(root, 0.45 * sc, Vector3(1.0, 0.88, 1.0), Vector3(-0.38 * sc, 1.30 * sc, 0.18 * sc), leaf_m)
		_add_sphere(root, 0.43 * sc, Vector3(1.0, 0.88, 1.0), Vector3(0.36 * sc, 1.32 * sc, -0.14 * sc), leaf_hi)
		_add_sphere(root, 0.38 * sc, Vector3(1.0, 0.90, 1.0), Vector3(0.04 * sc, 1.76 * sc, 0.06 * sc), leaf_hi)
		return true

	if "fern" in b or "bush" in b or "reed" in b or "herb" in b:
		var gm := _surf_mat(TEX_LEAF, Color(0.90, 0.98, 0.86), 1.35, 0.90, true)
		_add_sphere(root, 0.25 * sc, Vector3(1.12, 0.68, 1.12), Vector3(0.0, 0.15 * sc, 0.0), gm, false)
		_add_sphere(root, 0.18 * sc, Vector3(1.0, 0.72, 1.0), Vector3(-0.18 * sc, 0.12 * sc, 0.10 * sc), gm, false)
		_add_sphere(root, 0.17 * sc, Vector3(1.0, 0.72, 1.0), Vector3(0.18 * sc, 0.12 * sc, -0.08 * sc), gm, false)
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
		var c_main := _surf_mat(TEX_CANVAS, Color(0.88, 0.82, 0.68) if is_tan else Color(0.44, 0.62, 0.48), 0.85, 0.90)
		_add_cyl(root, 0.05 * sc, 0.06 * sc, 1.48 * sc, Vector3(0.0, 0.74 * sc, -0.68 * sc), m_timber, 6)
		_add_cyl(root, 0.05 * sc, 0.06 * sc, 1.48 * sc, Vector3(0.0, 0.74 * sc, 0.68 * sc), m_timber, 6)
		_add_box(root, Vector3(0.10 * sc, 0.10 * sc, 1.56 * sc), Vector3(0.0, 1.44 * sc, 0.0), m_timber)
		for side: float in [-1.0, 1.0]:
			var slope := _add_box(root, Vector3(1.12 * sc, 0.07 * sc, 1.44 * sc), Vector3(side * 0.42 * sc, 0.76 * sc, 0.0), c_main, Vector3(0.0, 0.0, -side * 48.0))
			slope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_add_box(root, Vector3(0.48 * sc, 0.78 * sc, 0.06 * sc), Vector3(0.0, 0.40 * sc, 0.64 * sc), _col_mat(Color(0.10, 0.09, 0.11), 0.94))
		return true

	if "stall_" in b:
		var is_food := "food" in b
		for px: float in [-0.52 * sc, 0.52 * sc]:
			for pz: float in [-0.26 * sc, 0.26 * sc]:
				_add_box(root, Vector3(0.08 * sc, 1.15 * sc, 0.08 * sc), Vector3(px, 0.57 * sc, pz), m_timber)
		_add_box(root, Vector3(1.18 * sc, 0.44 * sc, 0.58 * sc), Vector3(0.0, 0.22 * sc, 0.0), m_timber)
		_add_box(root, Vector3(1.24 * sc, 0.07 * sc, 0.64 * sc), Vector3(0.0, 0.47 * sc, 0.0), m_oak)
		var ac_a := Color(0.68, 0.18, 0.16) if is_food else Color(0.18, 0.48, 0.30)
		var ac_b := Color(0.92, 0.88, 0.78)
		for si in range(4):
			var sw := 1.28 * sc / 4.0
			var sx := -0.64 * sc + sw * (float(si) + 0.5)
			_add_box(root, Vector3(sw + 0.004, 0.06 * sc, 0.74 * sc), Vector3(sx, 1.16 * sc, 0.04 * sc), _col_mat(ac_a if si % 2 == 0 else ac_b, 0.88), Vector3(14.0, 0.0, 0.0))
		if is_food:
			_add_cyl(root, 0.12 * sc, 0.12 * sc, 0.09 * sc, Vector3(-0.30 * sc, 0.55 * sc, 0.0), _col_mat(Color(0.88, 0.70, 0.22), 0.82), 10)
			_add_box(root, Vector3(0.22 * sc, 0.10 * sc, 0.16 * sc), Vector3(0.0, 0.55 * sc, 0.0), _col_mat(Color(0.76, 0.52, 0.24), 0.84))
			_add_cyl(root, 0.07 * sc, 0.08 * sc, 0.18 * sc, Vector3(0.32 * sc, 0.59 * sc, 0.0), _col_mat(Color(0.64, 0.58, 0.52), 0.86), 8)
		else:
			_add_cyl(root, 0.13 * sc, 0.13 * sc, 0.09 * sc, Vector3(-0.30 * sc, 0.55 * sc, 0.0), _col_mat(Color(0.72, 0.60, 0.40), 0.90), 10)
			_add_box(root, Vector3(0.22 * sc, 0.16 * sc, 0.22 * sc), Vector3(0.0, 0.58 * sc, 0.0), m_oak)
			_add_box(root, Vector3(0.14 * sc, 0.18 * sc, 0.14 * sc), Vector3(0.32 * sc, 0.59 * sc, 0.0), m_iron)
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
		_add_box(root, Vector3(0.74 * sc, 0.46 * sc, 0.52 * sc), Vector3(0.0, 0.23 * sc, 0.0), m_thatch)
		for bx: float in [-0.18 * sc, 0.18 * sc]:
			_add_box(root, Vector3(0.045 * sc, 0.48 * sc, 0.54 * sc), Vector3(bx, 0.23 * sc, 0.0), m_timber, Vector3.ZERO, false)
		return true

	if "water_trough" in b:
		_add_box(root, Vector3(0.96 * sc, 0.32 * sc, 0.44 * sc), Vector3(0.0, 0.16 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.84 * sc, 0.05 * sc, 0.34 * sc), Vector3(0.0, 0.31 * sc, 0.0), _col_mat(Color(0.18, 0.48, 0.72), 0.22, Color(0.12, 0.36, 0.56), 0.25), Vector3.ZERO, false)
		for sx: float in [-0.30 * sc, 0.30 * sc]:
			_add_box(root, Vector3(0.05 * sc, 0.34 * sc, 0.46 * sc), Vector3(sx, 0.17 * sc, 0.0), m_iron)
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
	var m_iron := _col_mat(Color(0.20, 0.21, 0.25), 0.52, Color.BLACK, 0.0, 0.62)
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
		"brick": _surf_mat(TEX_BRICK, Color(0.96, 0.90, 0.86), 0.90, 0.88),
		"basalt": m_basalt,
		"leaf": _surf_mat(TEX_LEAF, Color(0.92, 0.98, 0.88), 1.15, 0.88),
		"burlap": _surf_mat("res://assets/hd2d/textures/tex_burlap_weave.png", Color(0.96, 0.90, 0.78), 1.20, 0.92, true),
		"iron": m_iron,
		"gold": m_gold,
	}
	if PropCatalog.build_extended_prop(root, b, sc, cat_mats, emissive_boost):
		return root

	# Fountains, Wells, Eggs, Cairns & Boulders
	if "fountain" in b or "spring_well" in b or "well" in b:
		_add_cyl(root, 0.72 * sc, 0.76 * sc, 0.38 * sc, Vector3(0.0, 0.19 * sc, 0.0), m_stone, 12)
		_add_cyl(root, 0.58 * sc, 0.58 * sc, 0.32 * sc, Vector3(0.0, 0.22 * sc, 0.0), _col_mat(Color(0.16, 0.44, 0.68), 0.22, Color(0.12, 0.36, 0.56), 0.25), 12, Vector3.ZERO, false)
		_add_cyl(root, 0.14 * sc, 0.20 * sc, 0.76 * sc, Vector3(0.0, 0.54 * sc, 0.0), m_stone, 10)
		_add_cyl(root, 0.34 * sc, 0.16 * sc, 0.16 * sc, Vector3(0.0, 0.94 * sc, 0.0), m_stone, 10)
		_add_cyl(root, 0.09 * sc, 0.12 * sc, 0.36 * sc, Vector3(0.0, 0.52 * sc, 0.0), _col_mat(Color(0.62, 0.84, 0.96), 0.18, Color(0.45, 0.72, 0.88), 0.35), 8, Vector3.ZERO, false)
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
		_add_box(root, Vector3(0.56 * sc, 0.22 * sc, 0.52 * sc), Vector3(0.0, 0.11 * sc, 0.0), m_stone)
		_add_box(root, Vector3(0.40 * sc, 0.20 * sc, 0.38 * sc), Vector3(0.0, 0.32 * sc, 0.0), m_stone, Vector3(0.0, 18.0, 0.0))
		_add_box(root, Vector3(0.24 * sc, 0.22 * sc, 0.24 * sc), Vector3(0.0, 0.53 * sc, 0.0), m_stone, Vector3(0.0, -14.0, 0.0))
		return root

	if "boulder" in b or "cliff_rock" in b or "river_stone" in b or "clay_bank" in b:
		var rm := _surf_mat(TEX_OAK if "clay" in b else TEX_BASALT, Color(0.66, 0.56, 0.46) if "clay" in b else Color(0.78, 0.80, 0.86), 0.85, 0.88, true)
		_add_sphere(root, 0.36 * sc, Vector3(1.18, 0.86, 1.08), Vector3(0.0, 0.28 * sc, 0.0), rm)
		_add_sphere(root, 0.22 * sc, Vector3(1.0, 0.80, 0.95), Vector3(0.20 * sc, 0.18 * sc, 0.12 * sc), rm)
		return root

	# Lanterns, Campfires, Braziers, Sconces, Candelabras
	if "lantern" in b:
		_add_cyl(root, 0.11 * sc, 0.14 * sc, 0.10 * sc, Vector3(0.0, 0.05 * sc, 0.0), m_stone, 8)
		_add_cyl(root, 0.045 * sc, 0.065 * sc, 0.86 * sc, Vector3(0.0, 0.48 * sc, 0.0), m_iron, 8)
		_add_box(root, Vector3(0.24 * sc, 0.26 * sc, 0.24 * sc), Vector3(0.0, 0.98 * sc, 0.0), m_iron)
		_add_box(root, Vector3(0.18 * sc, 0.18 * sc, 0.18 * sc), Vector3(0.0, 0.98 * sc, 0.0), _col_mat(Color(1.0, 0.86, 0.48), 0.25, Color(1.0, 0.72, 0.28), maxf(1.2, emissive_boost * 4.0)), Vector3.ZERO, false)
		_add_cyl(root, 0.02 * sc, 0.19 * sc, 0.14 * sc, Vector3(0.0, 1.18 * sc, 0.0), m_iron, 4, Vector3.ZERO, false)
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
		_add_box(root, Vector3(0.08 * sc, 0.88 * sc, 0.08 * sc), Vector3(-0.24 * sc, 0.44 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.08 * sc, 0.88 * sc, 0.08 * sc), Vector3(0.24 * sc, 0.44 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.62 * sc, 0.48 * sc, 0.07 * sc), Vector3(0.0, 0.68 * sc, 0.0), m_oak)
		_add_box(root, Vector3(0.46 * sc, 0.32 * sc, 0.08 * sc), Vector3(0.0, 0.68 * sc, 0.01 * sc), _col_mat(Color(0.88, 0.80, 0.62), 0.90), Vector3.ZERO, false)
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
		var bh := 0.34 * sc if is_bkt else 0.58 * sc
		_add_cyl(root, bw * 0.94, bw, bh, Vector3(0.0, bh * 0.5, 0.0), m_oak, 10)
		for hy: float in ([0.10, 0.26] if is_bkt else [0.12, 0.30, 0.48]):
			_add_cyl(root, bw * 1.03, bw * 1.03, 0.04 * sc, Vector3(0.0, hy * sc, 0.0), m_iron, 10, Vector3.ZERO, false)
		if is_bkt:
			_add_cyl(root, bw * 0.80, bw * 0.80, 0.04 * sc, Vector3(0.0, bh - 0.03 * sc, 0.0), _col_mat(Color(0.20, 0.50, 0.76), 0.20), 10, Vector3.ZERO, false)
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
		_add_box(root, Vector3(0.68 * sc, 0.14 * sc, 0.46 * sc), Vector3(0.0, 0.35 * sc if not open_c else 0.42 * sc, 0.0 if not open_c else -0.18 * sc), m_oak, Vector3(-55.0 if open_c else 0.0, 0.0, 0.0))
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
