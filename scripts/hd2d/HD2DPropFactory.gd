extends RefCounted

## 3D Prop Factory for Octopath-Style HD-2D Dioramas
## Enforces "All living things = 2D Sprite3D, everything else = 3D meshes":
## Builds multi-part 3D MeshInstance3D assemblies for trees, rocks, fountains,
## wells, lanterns, campfires, braziers, banners, stalls, crates, furniture,
## boulders, eggs, stairs, floor mechanisms, wagons, and reliquaries.

const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_BASALT := "res://assets/hd2d/textures/tex_shrine_basalt.png"
const TEX_CANVAS := "res://assets/hd2d/textures/tex_sail_canvas.png"
const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"

static var _tex_cache: Dictionary = {}
static var _surf_mat_cache: Dictionary = {}
static var _col_mat_cache: Dictionary = {}


static func is_living_tex(tex_name: String) -> bool:
	var bname := tex_name.get_file().to_lower()
	if bname.is_empty():
		return false
	return (
		bname.begins_with("boy")
		or bname.begins_with("npc_")
		or bname.begins_with("dragon_")
		or bname.begins_with("animal_")
		or bname.begins_with("prop_hatchling_sling")
		or bname.begins_with("gull")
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
	if img.get_width() >= 16 and img.get_height() >= 16:
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[res_path] = tex
	return tex


static func _surf_mat(tex_path: String, tint: Color = Color.WHITE, uv_dens: float = 0.85, rough: float = 0.88) -> StandardMaterial3D:
	var key := "%s|%s|%.2f|%.2f" % [tex_path, tint.to_html(false), uv_dens, rough]
	if _surf_mat_cache.has(key):
		return _surf_mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	mat.albedo_texture = _load_tex(tex_path)
	mat.albedo_color = tint
	mat.uv1_triplanar = false
	var ntex := _load_tex(tex_path.get_basename() + "_n.png")
	if ntex != null:
		mat.normal_enabled = true
		mat.normal_texture = ntex
		mat.normal_scale = 0.42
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
	mi.mesh = MeshBatcher.make_uv_box_mesh(sz, 0.85)
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _add_cyl(p: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 10, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshBatcher.make_uv_cylinder_mesh(r_top, r_bot, h, 0.85, segs)
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _add_sphere(p: Node3D, r: float, scl: Vector3, pos: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	mi.mesh = sm
	mi.scale = scl
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func build_prop_3d(tex_name: String, pixel_size: float = 0.050, emissive_boost: float = 0.0) -> Node3D:
	var b := tex_name.get_file().to_lower()
	var root := Node3D.new()
	root.name = "PropMesh3D"
	root.set_meta("prop_tex", b)

	var sc := clampf(pixel_size / 0.050, 0.72, 1.45)
	var m_oak := _surf_mat(TEX_OAK, Color(0.88, 0.78, 0.68), 0.90, 0.86)
	var m_timber := _surf_mat(TEX_TIMBER, Color(0.76, 0.68, 0.58), 0.92, 0.90)
	var m_stone := _surf_mat(TEX_STONE, Color(0.84, 0.84, 0.88), 0.80, 0.90)
	var m_basalt := _surf_mat(TEX_BASALT, Color(0.82, 0.82, 0.88), 0.82, 0.92)
	var m_iron := _col_mat(Color(0.20, 0.21, 0.25), 0.52, Color.BLACK, 0.0, 0.62)
	var m_gold := _col_mat(Color(0.86, 0.68, 0.24), 0.36, Color(0.92, 0.74, 0.24), 0.25, 0.68)

	# 1. Trees & Foliage
	if "pine" in b:
		var dark := "dark" in b
		var c1 := _col_mat(Color(0.14, 0.28, 0.20) if dark else Color(0.18, 0.36, 0.22), 0.90)
		var c2 := _col_mat(Color(0.17, 0.33, 0.23) if dark else Color(0.22, 0.43, 0.26), 0.88)
		var c3 := _col_mat(Color(0.21, 0.38, 0.26) if dark else Color(0.28, 0.50, 0.30), 0.86)
		_add_cyl(root, 0.12 * sc, 0.18 * sc, 0.82 * sc, Vector3(0.0, 0.41 * sc, 0.0), m_timber, 8)
		_add_cyl(root, 0.05 * sc, 0.78 * sc, 0.92 * sc, Vector3(0.0, 1.05 * sc, 0.0), c1, 10)
		_add_cyl(root, 0.04 * sc, 0.62 * sc, 0.82 * sc, Vector3(0.0, 1.56 * sc, 0.0), c2, 10)
		_add_cyl(root, 0.02 * sc, 0.42 * sc, 0.68 * sc, Vector3(0.0, 2.02 * sc, 0.0), c3, 10)
		return root

	if "lime_tree" in b or "oak_tree" in b or b.ends_with("_tree.png"):
		var leaf_m := _col_mat(Color(0.26, 0.46, 0.24), 0.88)
		var leaf_hi := _col_mat(Color(0.34, 0.56, 0.28), 0.86)
		_add_cyl(root, 0.14 * sc, 0.21 * sc, 1.02 * sc, Vector3(0.0, 0.51 * sc, 0.0), m_timber, 8)
		_add_sphere(root, 0.62 * sc, Vector3(1.0, 0.86, 1.0), Vector3(0.0, 1.38 * sc, 0.0), leaf_m)
		_add_sphere(root, 0.44 * sc, Vector3(1.0, 0.90, 1.0), Vector3(-0.34 * sc, 1.24 * sc, 0.18 * sc), leaf_m)
		_add_sphere(root, 0.42 * sc, Vector3(1.0, 0.90, 1.0), Vector3(0.32 * sc, 1.28 * sc, -0.14 * sc), leaf_hi)
		_add_sphere(root, 0.36 * sc, Vector3(1.0, 0.92, 1.0), Vector3(0.04 * sc, 1.68 * sc, 0.06 * sc), leaf_hi)
		return root

	if "fern" in b or "bush" in b or "reed" in b or "herb" in b:
		var gm := _col_mat(Color(0.24, 0.44, 0.24), 0.90)
		_add_sphere(root, 0.24 * sc, Vector3(1.1, 0.65, 1.1), Vector3(0.0, 0.14 * sc, 0.0), gm, false)
		_add_sphere(root, 0.17 * sc, Vector3(1.0, 0.70, 1.0), Vector3(-0.18 * sc, 0.11 * sc, 0.10 * sc), gm, false)
		_add_sphere(root, 0.16 * sc, Vector3(1.0, 0.70, 1.0), Vector3(0.18 * sc, 0.11 * sc, -0.08 * sc), gm, false)
		return root

	if "bramble" in b or "briar" in b or "storm_roots" in b:
		var dead := "dead" in b or "ash" in b
		var bm := _col_mat(Color(0.16, 0.14, 0.14) if dead else Color(0.24, 0.18, 0.12), 0.92)
		var thor := _col_mat(Color(0.22, 0.32, 0.18), 0.90)
		for ri in range(5):
			var ang := -55.0 + float(ri) * 28.0
			_add_cyl(root, 0.04 * sc, 0.09 * sc, 1.18 * sc, Vector3((float(ri) - 2.0) * 0.22 * sc, 0.34 * sc, 0.0), bm, 6, Vector3(18.0, float(ri) * 22.0, ang))
		if not dead:
			_add_sphere(root, 0.34 * sc, Vector3(1.4, 0.65, 0.9), Vector3(0.0, 0.28 * sc, 0.0), thor)
		return root

	if "fallen_log" in b:
		_add_cyl(root, 0.17 * sc, 0.19 * sc, 1.32 * sc, Vector3(0.0, 0.17 * sc, 0.0), m_timber, 10, Vector3(0.0, 8.0, 90.0))
		_add_box(root, Vector3(0.55 * sc, 0.05 * sc, 0.18 * sc), Vector3(-0.10 * sc, 0.32 * sc, 0.0), _surf_mat(TEX_MOSS, Color(0.75, 0.90, 0.70)))
		return root

	# 2. Fountains, Wells, Rocks, Cairns, Boulders, Eggs
	if "fountain" in b or "spring_well" in b or "well" in b:
		_add_cyl(root, 0.72 * sc, 0.76 * sc, 0.38 * sc, Vector3(0.0, 0.19 * sc, 0.0), m_stone, 12)
		_add_cyl(root, 0.58 * sc, 0.58 * sc, 0.32 * sc, Vector3(0.0, 0.22 * sc, 0.0), _col_mat(Color(0.16, 0.44, 0.68), 0.22, Color(0.12, 0.36, 0.56), 0.25), 12, Vector3.ZERO, false)
		_add_cyl(root, 0.14 * sc, 0.20 * sc, 0.76 * sc, Vector3(0.0, 0.54 * sc, 0.0), m_stone, 10)
		_add_cyl(root, 0.34 * sc, 0.16 * sc, 0.16 * sc, Vector3(0.0, 0.94 * sc, 0.0), m_stone, 10)
		return root

	if "dragon_egg_shards" in b:
		_add_cyl(root, 0.38 * sc, 0.44 * sc, 0.10 * sc, Vector3(0.0, 0.05 * sc, 0.0), _col_mat(Color(0.62, 0.50, 0.26), 0.92), 10)
		for si in range(5):
			var a := float(si) * 1.25
			_add_box(root, Vector3(0.12 * sc, 0.10 * sc, 0.05 * sc), Vector3(cos(a) * 0.20 * sc, 0.10 * sc, sin(a) * 0.16 * sc), _col_mat(Color(0.12, 0.12, 0.16), 0.45, Color(0.95, 0.72, 0.20), 0.40), Vector3(25.0, rad_to_deg(a), 15.0))
		return root

	if "dragon_egg" in b:
		var egg_m := _col_mat(Color(0.10, 0.10, 0.14), 0.32, Color(0.76, 0.54, 0.14), maxf(0.18, emissive_boost * 0.5), 0.35)
		_add_cyl(root, 0.34 * sc, 0.40 * sc, 0.12 * sc, Vector3(0.0, 0.06 * sc, 0.0), _col_mat(Color(0.60, 0.48, 0.24), 0.92), 10)
		_add_sphere(root, 0.21 * sc, Vector3(1.0, 1.32, 1.0), Vector3(0.0, 0.32 * sc, 0.0), egg_m)
		_add_cyl(root, 0.215 * sc, 0.215 * sc, 0.04 * sc, Vector3(0.0, 0.31 * sc, 0.0), m_gold, 12, Vector3(12.0, 0.0, -8.0), false)
		return root

	if "cairn" in b:
		_add_box(root, Vector3(0.56 * sc, 0.22 * sc, 0.52 * sc), Vector3(0.0, 0.11 * sc, 0.0), m_stone)
		_add_box(root, Vector3(0.40 * sc, 0.20 * sc, 0.38 * sc), Vector3(0.0, 0.32 * sc, 0.0), m_stone, Vector3(0.0, 18.0, 0.0))
		_add_box(root, Vector3(0.24 * sc, 0.22 * sc, 0.24 * sc), Vector3(0.0, 0.53 * sc, 0.0), m_stone, Vector3(0.0, -14.0, 0.0))
		return root

	if "boulder" in b or "cliff_rock" in b or "river_stone" in b or "clay_bank" in b:
		var rm := _surf_mat(TEX_OAK if "clay" in b else TEX_BASALT, Color(0.66, 0.56, 0.46) if "clay" in b else Color(0.78, 0.80, 0.86))
		_add_sphere(root, 0.36 * sc, Vector3(1.18, 0.86, 1.08), Vector3(0.0, 0.28 * sc, 0.0), rm)
		_add_sphere(root, 0.22 * sc, Vector3(1.0, 0.80, 0.95), Vector3(0.20 * sc, 0.18 * sc, 0.12 * sc), rm)
		return root

	# 3. Lanterns, Campfires, Braziers, Sconces, Candelabras
	if "lantern" in b:
		_add_cyl(root, 0.05 * sc, 0.07 * sc, 0.92 * sc, Vector3(0.0, 0.46 * sc, 0.0), m_iron, 8)
		_add_box(root, Vector3(0.24 * sc, 0.26 * sc, 0.24 * sc), Vector3(0.0, 0.98 * sc, 0.0), m_iron)
		_add_box(root, Vector3(0.18 * sc, 0.18 * sc, 0.18 * sc), Vector3(0.0, 0.98 * sc, 0.0), _col_mat(Color(1.0, 0.86, 0.48), 0.25, Color(1.0, 0.72, 0.28), maxf(1.2, emissive_boost * 4.0)), Vector3.ZERO, false)
		_add_cyl(root, 0.02 * sc, 0.19 * sc, 0.14 * sc, Vector3(0.0, 1.18 * sc, 0.0), m_iron, 4)
		return root

	if "campfire" in b:
		for si in range(6):
			var a := float(si) * (TAU / 6.0)
			_add_box(root, Vector3(0.16 * sc, 0.12 * sc, 0.14 * sc), Vector3(cos(a) * 0.28 * sc, 0.06 * sc, sin(a) * 0.28 * sc), m_stone, Vector3(0.0, rad_to_deg(a), 0.0))
		for li in range(3):
			var a := float(li) * (TAU / 3.0) + 0.3
			_add_cyl(root, 0.05 * sc, 0.06 * sc, 0.48 * sc, Vector3(cos(a) * 0.06 * sc, 0.14 * sc, sin(a) * 0.06 * sc), m_timber, 6, Vector3(58.0, rad_to_deg(a), 0.0))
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

	# 4. Banners, Winches, Cranes, Signs, Wagons & Booms
	if "brotherhood_banner" in b or "signal_mast" in b:
		_add_cyl(root, 0.04 * sc, 0.05 * sc, 1.55 * sc, Vector3(0.0, 0.78 * sc, 0.0), m_timber, 8)
		_add_box(root, Vector3(0.62 * sc, 0.06 * sc, 0.06 * sc), Vector3(0.0, 1.38 * sc, 0.0), m_timber)
		_add_box(root, Vector3(0.46 * sc, 0.82 * sc, 0.04 * sc), Vector3(0.0, 0.94 * sc, 0.03 * sc), _col_mat(Color(0.14, 0.42, 0.26), 0.88))
		_add_box(root, Vector3(0.18 * sc, 0.18 * sc, 0.05 * sc), Vector3(0.0, 0.98 * sc, 0.035 * sc), m_gold)
		return root

	if "winch" in b or "bollard" in b or "rope_coil" in b or "rigging_post" in b:
		_add_cyl(root, 0.14 * sc, 0.16 * sc, 0.62 * sc, Vector3(0.0, 0.31 * sc, 0.0), m_timber, 10)
		_add_cyl(root, 0.18 * sc, 0.18 * sc, 0.24 * sc, Vector3(0.0, 0.34 * sc, 0.0), _col_mat(Color(0.70, 0.58, 0.38), 0.92), 10)
		_add_cyl(root, 0.16 * sc, 0.16 * sc, 0.08 * sc, Vector3(0.0, 0.64 * sc, 0.0), m_iron, 10)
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

	# 5. Crates, Barrels, Chests, Furniture, Reliefs & Dungeon Props
	if "barrel" in b or "herring_bucket" in b:
		_add_cyl(root, 0.24 * sc, 0.26 * sc, 0.56 * sc, Vector3(0.0, 0.28 * sc, 0.0), m_oak, 10)
		_add_cyl(root, 0.265 * sc, 0.265 * sc, 0.05 * sc, Vector3(0.0, 0.14 * sc, 0.0), m_iron, 10)
		_add_cyl(root, 0.265 * sc, 0.265 * sc, 0.05 * sc, Vector3(0.0, 0.44 * sc, 0.0), m_iron, 10)
		return root

	if "hay_bale" in b:
		_add_box(root, Vector3(0.72 * sc, 0.46 * sc, 0.52 * sc), Vector3(0.0, 0.23 * sc, 0.0), _col_mat(Color(0.84, 0.68, 0.28), 0.94))
		return root

	if "cauldron" in b or "stew_pot" in b:
		_add_cyl(root, 0.30 * sc, 0.26 * sc, 0.44 * sc, Vector3(0.0, 0.22 * sc, 0.0), m_iron, 12)
		_add_cyl(root, 0.24 * sc, 0.24 * sc, 0.04 * sc, Vector3(0.0, 0.43 * sc, 0.0), _col_mat(Color(0.32, 0.58, 0.36), 0.28, Color(0.28, 0.54, 0.30), 0.35), 10, Vector3.ZERO, false)
		return root

	if "treasure_chest" in b:
		var open_c := "open" in b
		_add_box(root, Vector3(0.66 * sc, 0.28 * sc, 0.44 * sc), Vector3(0.0, 0.14 * sc, 0.0), m_oak)
		_add_box(root, Vector3(0.68 * sc, 0.14 * sc, 0.46 * sc), Vector3(0.0, 0.35 * sc if not open_c else 0.42 * sc, 0.0 if not open_c else -0.18 * sc), m_oak, Vector3(-55.0 if open_c else 0.0, 0.0, 0.0))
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

	if "pedestal" in b or "altar" in b or "pulpit" in b or "table" in b or "rack" in b or "serpent_vent" in b:
		_add_box(root, Vector3(0.84 * sc, 0.58 * sc, 0.64 * sc), Vector3(0.0, 0.29 * sc, 0.0), m_oak if ("table" in b or "rack" in b or "pulpit" in b) else m_stone)
		if "altar" in b:
			_add_box(root, Vector3(0.94 * sc, 0.10 * sc, 0.74 * sc), Vector3(0.0, 0.62 * sc, 0.0), m_gold)
		return root

	# Default clean 3D crate/coffer for remaining props (no flat 2D cutouts)
	_add_box(root, Vector3(0.56 * sc, 0.48 * sc, 0.56 * sc), Vector3(0.0, 0.24 * sc, 0.0), m_oak)
	_add_box(root, Vector3(0.60 * sc, 0.07 * sc, 0.60 * sc), Vector3(0.0, 0.45 * sc, 0.0), m_timber)
	if emissive_boost > 0.1:
		_add_box(root, Vector3(0.22 * sc, 0.18 * sc, 0.22 * sc), Vector3(0.0, 0.54 * sc, 0.0), _col_mat(Color(1.0, 0.82, 0.34), 0.35, Color(1.0, 0.78, 0.28), emissive_boost), Vector3.ZERO, false)
	return root

