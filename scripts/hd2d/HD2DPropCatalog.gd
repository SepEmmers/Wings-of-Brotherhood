extends RefCounted

## Extended Faithful 3D Prop Catalog for HD-2D Dioramas
## Covers Bruges/Louvain wagons, handcarts, ballista wrecks, ovens, racks,
## dye vats, shackles, cages, dungeon mechanisms, and interior furniture so
## zero props fall back to generic wooden crates.

const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")

static var _col_cache: Dictionary = {}
static var _plain_box_cache: Dictionary = {}
static var _plain_cyl_cache: Dictionary = {}
static var _sph_cache: Dictionary = {}
static var _torus_cache: Dictionary = {}


static func _col_mat(albedo: Color, rough: float = 0.84, emissive: Color = Color.BLACK, emit_e: float = 0.0, metallic: float = 0.06) -> StandardMaterial3D:
	var key := "%s|%.2f|%s|%.2f|%.2f" % [albedo.to_html(true), rough, emissive.to_html(false), emit_e, metallic]
	if _col_cache.has(key):
		return _col_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = rough
	mat.metallic = metallic
	if emit_e > 0.0:
		mat.emission_enabled = true
		mat.emission = emissive
		mat.emission_energy_multiplier = emit_e
	_col_cache[key] = mat
	return mat


static func _box(p: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var smat := mat as StandardMaterial3D
	if smat != null and smat.albedo_texture != null and not smat.uv1_triplanar:
		mi.mesh = MeshBatcher.make_uv_box_mesh(sz, float(smat.get_meta("uv_dens", 0.85)))
	else:
		var bkey := "%.2f|%.2f|%.2f" % [snappedf(sz.x, 0.02), snappedf(sz.y, 0.02), snappedf(sz.z, 0.02)]
		var bm: BoxMesh = _plain_box_cache.get(bkey)
		if bm == null:
			if _plain_box_cache.size() >= 256:
				_plain_box_cache.clear()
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


static func _cyl(p: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, segs: int = 10, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var smat := mat as StandardMaterial3D
	if smat != null and smat.albedo_texture != null and not smat.uv1_triplanar:
		mi.mesh = MeshBatcher.make_uv_cylinder_mesh(rt, rb, h, float(smat.get_meta("uv_dens", 0.85)), segs)
	else:
		var ckey := "%.2f|%.2f|%.2f|%d" % [snappedf(rt, 0.02), snappedf(rb, 0.02), snappedf(h, 0.02), segs]
		var cm: CylinderMesh = _plain_cyl_cache.get(ckey)
		if cm == null:
			if _plain_cyl_cache.size() >= 256:
				_plain_cyl_cache.clear()
			cm = CylinderMesh.new()
			cm.top_radius = rt
			cm.bottom_radius = rb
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


static func _sph(p: Node3D, r: float, scl: Vector3, pos: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var skey := "%.2f" % snappedf(r, 0.02)
	var sm: SphereMesh = _sph_cache.get(skey)
	if sm == null:
		if _sph_cache.size() >= 128:
			_sph_cache.clear()
		sm = SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		_sph_cache[skey] = sm
	mi.mesh = sm
	mi.scale = scl
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _torus(p: Node3D, ir: float, orad: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tkey := "%.2f|%.2f" % [snappedf(ir, 0.02), snappedf(orad, 0.02)]
	var tm: TorusMesh = _torus_cache.get(tkey)
	if tm == null:
		if _torus_cache.size() >= 128:
			_torus_cache.clear()
		tm = TorusMesh.new()
		tm.inner_radius = ir
		tm.outer_radius = orad
		tm.rings = 14
		tm.ring_segments = 6
		_torus_cache[tkey] = tm
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	p.add_child(mi)
	return mi


static func _add_wheel(p: Node3D, pos: Vector3, r: float, m_timber: Material, m_oak: Material, m_iron: Material, rot_x: float = 90.0) -> void:
	_cyl(p, r, r, 0.09, pos, m_iron, 14, Vector3(rot_x, 0.0, 0.0))
	_cyl(p, r * 0.80, r * 0.80, 0.11, pos, m_timber, 12, Vector3(rot_x, 0.0, 0.0))
	_cyl(p, r * 0.28, r * 0.28, 0.14, pos, m_iron, 10, Vector3(rot_x, 0.0, 0.0))
	_box(p, Vector3(r * 1.45, 0.06, 0.12), pos, m_oak, Vector3(rot_x - 90.0, 0.0, 0.0))


static func build_extended_prop(root: Node3D, b: String, sc: float, mats: Dictionary, emissive_boost: float) -> bool:
	var m_oak: Material = mats["oak"]
	var m_timber: Material = mats["timber"]
	var m_bark: Material = mats["bark"]
	var m_stone: Material = mats["stone"]
	var m_brick: Material = mats["brick"]
	var m_basalt: Material = mats["basalt"]
	var m_leaf: Material = mats["leaf"]
	var m_iron: Material = mats["iron"]
	var m_gold: Material = mats["gold"]
	var col_fn := func(albedo: Color, rough: float = 0.84, emissive: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
		return _col_mat(albedo, rough, emissive, emit_e)

	# 1. Church Iron Chain Supply Wagon (Bruges & Louvain)
	if "iron_chain_wagon" in b:
		var w := 2.25 * sc
		var d := 1.18 * sc
		# Spoked iron-rimmed wheels & axles
		for wx: float in [-w * 0.30, w * 0.30]:
			_cyl(root, 0.05 * sc, 0.05 * sc, d + 0.18 * sc, Vector3(wx, 0.32 * sc, 0.0), m_iron, 8, Vector3(90.0, 0.0, 0.0))
			for wz: float in [-d * 0.5 - 0.06 * sc, d * 0.5 + 0.06 * sc]:
				_add_wheel(root, Vector3(wx, 0.32 * sc, wz), 0.32 * sc, m_timber, m_oak, m_iron)
		# Hitch tongue & yoke extending -X
		for yz: float in [-0.14 * sc, 0.14 * sc]:
			_box(root, Vector3(0.76 * sc, 0.07 * sc, 0.07 * sc), Vector3(-w * 0.5 - 0.34 * sc, 0.42 * sc, yz), m_oak)
		_box(root, Vector3(0.08 * sc, 0.08 * sc, 0.48 * sc), Vector3(-w * 0.5 - 0.68 * sc, 0.42 * sc, 0.0), m_iron)
		# Oak slatted bed & upright stanchions + iron armor corner plates
		_box(root, Vector3(w, 0.14 * sc, d), Vector3(0.0, 0.42 * sc, 0.0), m_timber)
		for sz: float in [-d * 0.5 + 0.04 * sc, d * 0.5 - 0.04 * sc]:
			_box(root, Vector3(w, 0.44 * sc, 0.08 * sc), Vector3(0.0, 0.70 * sc, sz), m_oak)
			for sx: float in [-w * 0.46, -w * 0.16, w * 0.16, w * 0.46]:
				_box(root, Vector3(0.09 * sc, 0.52 * sc, 0.10 * sc), Vector3(sx, 0.72 * sc, sz), m_timber)
		for ex: float in [-w * 0.5 + 0.05 * sc, w * 0.5 - 0.05 * sc]:
			_box(root, Vector3(0.10 * sc, 0.48 * sc, d), Vector3(ex, 0.70 * sc, 0.0), m_iron)
		# Crimson Inquisition escutcheon badge + gold trim on front/rear sides
		var crimson: Material = col_fn.call(Color(0.68, 0.16, 0.16), 0.75)
		for sz: float in [-d * 0.5 - 0.02 * sc, d * 0.5 + 0.02 * sc]:
			_box(root, Vector3(0.32 * sc, 0.24 * sc, 0.04 * sc), Vector3(0.0, 0.70 * sc, sz), crimson)
			_box(root, Vector3(0.18 * sc, 0.05 * sc, 0.05 * sc), Vector3(0.0, 0.74 * sc, sz), m_gold)
		# Locked iron-banded chest on forward bed + coiled dark dragon chains on rear bed!
		_box(root, Vector3(0.68 * sc, 0.42 * sc, 0.72 * sc), Vector3(-w * 0.22, 0.68 * sc, 0.0), m_oak)
		_box(root, Vector3(0.72 * sc, 0.08 * sc, 0.76 * sc), Vector3(-w * 0.22, 0.72 * sc, 0.0), m_iron)
		_box(root, Vector3(0.08 * sc, 0.12 * sc, 0.12 * sc), Vector3(-w * 0.22, 0.72 * sc, 0.37 * sc), m_gold)
		for ci in range(5):
			var cx := w * 0.14 + float(ci % 3) * 0.24 * sc
			var cz := (-0.22 + float(ci / 3) * 0.42) * sc
			_torus(root, 0.10 * sc, 0.16 * sc, Vector3(cx, 0.62 * sc + float(ci % 2) * 0.10 * sc, cz), m_iron)
		# Dangling chain end over side rail
		for dy in range(4):
			_torus(root, 0.04 * sc, 0.08 * sc, Vector3(w * 0.28, (0.86 - float(dy) * 0.13) * sc, d * 0.5 + 0.06 * sc), m_iron, Vector3(90.0 if dy % 2 == 0 else 0.0, 0.0, 0.0))
		return true

	# 2. Vismarkt Wine-Cask Handcart
	if "wine_cask_cart" in b:
		for wz: float in [-0.54 * sc, 0.54 * sc]:
			_add_wheel(root, Vector3(0.0, 0.26 * sc, wz), 0.26 * sc, m_timber, m_oak, m_iron)
		_box(root, Vector3(1.18 * sc, 0.10 * sc, 0.94 * sc), Vector3(0.0, 0.34 * sc, 0.0), m_oak)
		for yz: float in [-0.26 * sc, 0.26 * sc]:
			_box(root, Vector3(0.62 * sc, 0.06 * sc, 0.06 * sc), Vector3(-0.82 * sc, 0.34 * sc, yz), m_timber)
		for cx: float in [-0.24 * sc, 0.24 * sc]:
			_cyl(root, 0.20 * sc, 0.22 * sc, 0.66 * sc, Vector3(cx, 0.56 * sc, 0.0), m_oak, 10, Vector3(90.0, 0.0, 0.0))
			for hz: float in [-0.20 * sc, 0.20 * sc]:
				_cyl(root, 0.23 * sc, 0.23 * sc, 0.04 * sc, Vector3(cx, 0.56 * sc, hz), m_iron, 10, Vector3(90.0, 0.0, 0.0))
		return true

	# 3. Shattered Church Ballista Wreck (Whispering Pines clue)
	if "ballista_wreck" in b:
		var looted := "looted" in b
		_box(root, Vector3(1.32 * sc, 0.18 * sc, 0.96 * sc), Vector3(0.0, 0.24 * sc, 0.0), m_timber, Vector3(10.0, -14.0, 14.0))
		_add_wheel(root, Vector3(-0.56 * sc, 0.28 * sc, 0.46 * sc), 0.28 * sc, m_timber, m_oak, m_iron)
		_add_wheel(root, Vector3(0.62 * sc, 0.08 * sc, -0.44 * sc), 0.26 * sc, m_timber, m_oak, m_iron, 12.0)
		_box(root, Vector3(1.10 * sc, 0.10 * sc, 0.14 * sc), Vector3(0.10 * sc, 0.44 * sc, 0.0), m_iron, Vector3(8.0, 26.0, 16.0))
		_box(root, Vector3(0.14 * sc, 0.12 * sc, 1.38 * sc), Vector3(-0.18 * sc, 0.42 * sc, -0.14 * sc), m_bark, Vector3(14.0, -32.0, 12.0))
		if not looted:
			var map_m: Material = col_fn.call(Color(0.95, 0.88, 0.66), 0.72, Color(0.98, 0.84, 0.36), 0.65)
			_cyl(root, 0.06 * sc, 0.06 * sc, 0.34 * sc, Vector3(0.14 * sc, 0.44 * sc, 0.12 * sc), map_m, 8, Vector3(0.0, 24.0, 90.0), false)
		return true

	# 4. Domed Brick Bread Oven, Flour Sacks, Ale Rack, Cloth Bales, Garrison Rack, Windlass, Tavern Table
	if "brick_bread_oven" in b:
		var m_lime: Material = mats.get("limestone", m_stone)
		_box(root, Vector3(1.28 * sc, 0.54 * sc, 1.08 * sc), Vector3(-0.14 * sc, 0.27 * sc, 0.0), m_lime)
		_box(root, Vector3(1.36 * sc, 0.08 * sc, 1.16 * sc), Vector3(-0.14 * sc, 0.56 * sc, 0.0), m_stone)
		_cyl(root, 0.42 * sc, 0.58 * sc, 0.62 * sc, Vector3(-0.14 * sc, 0.86 * sc, 0.0), m_brick, 12)
		_box(root, Vector3(0.28 * sc, 0.52 * sc, 0.28 * sc), Vector3(-0.14 * sc, 1.26 * sc, -0.16 * sc), m_brick)
		_box(root, Vector3(0.36 * sc, 0.07 * sc, 0.36 * sc), Vector3(-0.14 * sc, 1.54 * sc, -0.16 * sc), m_lime)
		_box(root, Vector3(0.40 * sc, 0.32 * sc, 0.08 * sc), Vector3(-0.14 * sc, 0.70 * sc, 0.52 * sc), col_fn.call(Color(0.98, 0.46, 0.12), 0.32, Color(1.0, 0.52, 0.14), 1.8), Vector3.ZERO, false)
		_box(root, Vector3(0.56 * sc, 0.50 * sc, 0.52 * sc), Vector3(0.68 * sc, 0.25 * sc, 0.10 * sc), m_oak)
		for lx: float in [0.54 * sc, 0.80 * sc]:
			_sph(root, 0.10 * sc, Vector3(1.2, 0.75, 0.9), Vector3(lx, 0.54 * sc, 0.12 * sc), col_fn.call(Color(0.84, 0.62, 0.26), 0.82))
		return true

	if "flour_sack_stack" in b:
		var burlap: Material = mats.get("burlap", col_fn.call(Color(0.84, 0.74, 0.56), 0.92))
		_box(root, Vector3(0.92 * sc, 0.08 * sc, 0.72 * sc), Vector3(0.0, 0.04 * sc, 0.0), m_timber)
		for sp: Vector3 in [Vector3(-0.20 * sc, 0.24 * sc, 0.06 * sc), Vector3(0.20 * sc, 0.24 * sc, 0.04 * sc), Vector3(0.0, 0.46 * sc, -0.04 * sc)]:
			_cyl(root, 0.16 * sc, 0.21 * sc, 0.34 * sc, sp, burlap, 10)
			_cyl(root, 0.12 * sc, 0.12 * sc, 0.05 * sc, sp + Vector3(0.0, 0.16 * sc, 0.0), m_timber, 8, Vector3.ZERO, false)
			_cyl(root, 0.13 * sc, 0.09 * sc, 0.09 * sc, sp + Vector3(0.0, 0.21 * sc, 0.0), burlap, 8, Vector3.ZERO, false)
		return true

	if "ale_barrel_rack" in b:
		_box(root, Vector3(1.04 * sc, 0.22 * sc, 0.66 * sc), Vector3(0.0, 0.11 * sc, 0.0), m_timber)
		for bx: float in [-0.26 * sc, 0.26 * sc]:
			_cyl(root, 0.22 * sc, 0.24 * sc, 0.58 * sc, Vector3(bx, 0.42 * sc, 0.0), m_oak, 10, Vector3(90.0, 0.0, 0.0))
			for hz: float in [-0.18 * sc, 0.18 * sc]:
				_cyl(root, 0.24 * sc, 0.24 * sc, 0.04 * sc, Vector3(bx, 0.42 * sc, hz), m_iron, 10, Vector3(90.0, 0.0, 0.0))
			_cyl(root, 0.03 * sc, 0.03 * sc, 0.12 * sc, Vector3(bx, 0.34 * sc, 0.32 * sc), m_gold, 6, Vector3(90.0, 0.0, 0.0))
		return true

	if "cloth_bales" in b:
		_box(root, Vector3(1.16 * sc, 0.46 * sc, 0.64 * sc), Vector3(0.0, 0.23 * sc, 0.0), m_oak)
		_cyl(root, 0.14 * sc, 0.14 * sc, 0.56 * sc, Vector3(-0.24 * sc, 0.58 * sc, 0.0), col_fn.call(Color(0.72, 0.20, 0.18), 0.88), 10, Vector3(0.0, 0.0, 90.0))
		_cyl(root, 0.14 * sc, 0.14 * sc, 0.56 * sc, Vector3(0.28 * sc, 0.58 * sc, 0.0), col_fn.call(Color(0.20, 0.36, 0.62), 0.88), 10, Vector3(0.0, 0.0, 90.0))
		_cyl(root, 0.13 * sc, 0.13 * sc, 0.52 * sc, Vector3(0.02 * sc, 0.78 * sc, -0.04 * sc), col_fn.call(Color(0.18, 0.48, 0.28), 0.88), 10, Vector3(0.0, 0.0, 90.0))
		_box(root, Vector3(0.28 * sc, 0.28 * sc, 0.04 * sc), Vector3(-0.24 * sc, 0.34 * sc, 0.34 * sc), col_fn.call(Color(0.72, 0.20, 0.18), 0.88))
		return true

	if "garrison_rack" in b:
		_box(root, Vector3(0.09 * sc, 0.94 * sc, 0.09 * sc), Vector3(-0.46 * sc, 0.47 * sc, 0.0), m_timber)
		_box(root, Vector3(0.09 * sc, 0.94 * sc, 0.09 * sc), Vector3(0.46 * sc, 0.47 * sc, 0.0), m_timber)
		_box(root, Vector3(1.04 * sc, 0.09 * sc, 0.10 * sc), Vector3(0.0, 0.82 * sc, 0.0), m_oak)
		_box(root, Vector3(1.04 * sc, 0.12 * sc, 0.34 * sc), Vector3(0.0, 0.06 * sc, 0.0), m_oak)
		for sx: float in [-0.30 * sc, -0.10 * sc, 0.10 * sc, 0.30 * sc]:
			_cyl(root, 0.025 * sc, 0.025 * sc, 1.18 * sc, Vector3(sx, 0.62 * sc, -0.02 * sc), m_oak, 6)
			_box(root, Vector3(0.10 * sc, 0.20 * sc, 0.03 * sc), Vector3(sx, 1.24 * sc, -0.02 * sc), m_iron)
		var shield_m: Material = col_fn.call(Color(0.68, 0.18, 0.18), 0.72)
		for shx: float in [-0.22 * sc, 0.22 * sc]:
			_box(root, Vector3(0.26 * sc, 0.44 * sc, 0.05 * sc), Vector3(shx, 0.34 * sc, 0.14 * sc), shield_m, Vector3(-14.0, 0.0, 0.0))
			_box(root, Vector3(0.06 * sc, 0.24 * sc, 0.06 * sc), Vector3(shx, 0.36 * sc, 0.15 * sc), m_gold, Vector3(-14.0, 0.0, 0.0))
		return true

	if "rope_windlass" in b:
		for rx: float in [-0.36 * sc, 0.22 * sc]:
			_box(root, Vector3(0.10 * sc, 0.66 * sc, 0.44 * sc), Vector3(rx, 0.33 * sc, 0.0), m_timber)
		_cyl(root, 0.18 * sc, 0.18 * sc, 0.50 * sc, Vector3(-0.07 * sc, 0.48 * sc, 0.0), col_fn.call(Color(0.76, 0.64, 0.38), 0.90), 10, Vector3(0.0, 0.0, 90.0))
		_box(root, Vector3(0.16 * sc, 0.05 * sc, 0.05 * sc), Vector3(0.32 * sc, 0.48 * sc, 0.0), m_iron)
		_torus(root, 0.12 * sc, 0.24 * sc, Vector3(0.56 * sc, 0.10 * sc, 0.12 * sc), col_fn.call(Color(0.76, 0.64, 0.38), 0.90))
		return true

	if "tavern_table" in b or "mess_table" in b:
		_box(root, Vector3(1.22 * sc, 0.14 * sc, 0.22 * sc), Vector3(0.0, 0.20 * sc, -0.46 * sc), m_timber)
		_box(root, Vector3(1.22 * sc, 0.14 * sc, 0.22 * sc), Vector3(0.0, 0.20 * sc, 0.46 * sc), m_timber)
		_box(root, Vector3(1.28 * sc, 0.09 * sc, 0.62 * sc), Vector3(0.0, 0.56 * sc, 0.0), m_oak)
		for tx: float in [-0.46 * sc, 0.46 * sc]:
			_box(root, Vector3(0.10 * sc, 0.54 * sc, 0.52 * sc), Vector3(tx, 0.27 * sc, 0.0), m_timber)
		for mx: float in [-0.34 * sc, 0.34 * sc]:
			_cyl(root, 0.07 * sc, 0.08 * sc, 0.16 * sc, Vector3(mx, 0.68 * sc, 0.08 * sc), col_fn.call(Color(0.72, 0.66, 0.58), 0.78), 8)
		_cyl(root, 0.035 * sc, 0.04 * sc, 0.16 * sc, Vector3(0.0, 0.68 * sc, 0.0), col_fn.call(Color(0.96, 0.90, 0.74), 0.80), 6)
		_sph(root, 0.04 * sc, Vector3(1.0, 1.4, 1.0), Vector3(0.0, 0.80 * sc, 0.0), col_fn.call(Color(1.0, 0.74, 0.24), 0.25, Color(1.0, 0.74, 0.24), 1.8), false)
		return true

	if "herb_planter" in b or "drying_herbs" in b:
		if "drying" in b:
			for sx: float in [-0.46 * sc, 0.46 * sc]:
				_box(root, Vector3(0.09 * sc, 1.02 * sc, 0.09 * sc), Vector3(sx, 0.51 * sc, 0.0), m_timber)
			_box(root, Vector3(1.06 * sc, 0.08 * sc, 0.10 * sc), Vector3(0.0, 0.96 * sc, 0.0), m_oak)
			for hx: float in [-0.28 * sc, 0.0, 0.28 * sc]:
				_sph(root, 0.14 * sc, Vector3(0.9, 1.4, 0.8), Vector3(hx, 0.72 * sc, 0.0), m_leaf)
			return true
		_box(root, Vector3(1.18 * sc, 0.36 * sc, 0.68 * sc), Vector3(0.0, 0.18 * sc, 0.0), m_oak)
		_box(root, Vector3(1.04 * sc, 0.08 * sc, 0.54 * sc), Vector3(0.0, 0.35 * sc, 0.0), col_fn.call(Color(0.22, 0.16, 0.12), 0.94))
		for hx: float in [-0.32 * sc, 0.0, 0.32 * sc]:
			_sph(root, 0.18 * sc, Vector3(1.1, 0.8, 1.0), Vector3(hx, 0.46 * sc, 0.0), m_leaf)
		return true

	if "dye_vat" in b:
		var is_blue := "blue" in b
		var dye_c := Color(0.18, 0.34, 0.68) if is_blue else Color(0.68, 0.18, 0.20)
		_cyl(root, 0.42 * sc, 0.38 * sc, 0.54 * sc, Vector3(0.0, 0.27 * sc, 0.0), m_oak, 12)
		_cyl(root, 0.44 * sc, 0.44 * sc, 0.05 * sc, Vector3(0.0, 0.40 * sc, 0.0), m_iron, 12)
		_cyl(root, 0.35 * sc, 0.35 * sc, 0.05 * sc, Vector3(0.0, 0.52 * sc, 0.0), col_fn.call(dye_c, 0.22, dye_c, 0.28), 10, Vector3.ZERO, false)
		return true

	if "shackles" in b or "hunter_cage" in b or "cage_broken" in b:
		if "shackles" in b:
			var brk := "broken" in b
			_box(root, Vector3(0.48 * sc, 0.14 * sc, 0.48 * sc), Vector3(0.0, 0.07 * sc, 0.0), m_stone)
			_torus(root, 0.12 * sc, 0.18 * sc, Vector3(-0.22 * sc, 0.16 * sc, 0.0), m_iron)
			if not brk:
				_torus(root, 0.12 * sc, 0.18 * sc, Vector3(0.22 * sc, 0.16 * sc, 0.0), m_iron)
			return true
		var broken := "broken" in b
		_box(root, Vector3(1.18 * sc, 0.10 * sc, 0.96 * sc), Vector3(0.0, 0.05 * sc, 0.0), m_timber)
		if broken:
			for bx: float in [-0.52 * sc, 0.52 * sc]:
				_box(root, Vector3(0.08 * sc, 0.72 * sc, 0.08 * sc), Vector3(bx, 0.40 * sc, 0.0), m_iron, Vector3(0.0, 0.0, 18.0 if bx > 0 else -18.0))
			_box(root, Vector3(0.20 * sc, 0.18 * sc, 0.14 * sc), Vector3(0.12 * sc, 0.14 * sc, 0.22 * sc), m_gold)
		else:
			_box(root, Vector3(1.18 * sc, 0.08 * sc, 0.96 * sc), Vector3(0.0, 0.92 * sc, 0.0), m_timber)
			for bx: float in [-0.46 * sc, -0.15 * sc, 0.15 * sc, 0.46 * sc]:
				for bz: float in [-0.40 * sc, 0.40 * sc]:
					_cyl(root, 0.035 * sc, 0.035 * sc, 0.86 * sc, Vector3(bx, 0.48 * sc, bz), m_iron, 6)
			_box(root, Vector3(0.24 * sc, 0.24 * sc, 0.12 * sc), Vector3(0.0, 0.48 * sc, 0.44 * sc), col_fn.call(Color(0.72, 0.18, 0.18), 0.72))
		return true

	# 5. Dungeon, Shrine & Interior Furniture Props
	if "church_pew" in b:
		_box(root, Vector3(1.36 * sc, 0.12 * sc, 0.44 * sc), Vector3(0.0, 0.34 * sc, 0.0), m_oak)
		_box(root, Vector3(1.36 * sc, 0.44 * sc, 0.09 * sc), Vector3(0.0, 0.54 * sc, -0.18 * sc), m_timber)
		for px: float in [-0.62 * sc, 0.62 * sc]:
			_box(root, Vector3(0.10 * sc, 0.74 * sc, 0.48 * sc), Vector3(px, 0.37 * sc, 0.0), m_timber)
		return true

	if "library_shelf" in b or "archive_desk" in b or "date_lectern" in b:
		if "shelf" in b:
			_box(root, Vector3(1.18 * sc, 1.32 * sc, 0.42 * sc), Vector3(0.0, 0.66 * sc, 0.0), m_timber)
			for sy: float in [0.34 * sc, 0.72 * sc, 1.08 * sc]:
				_box(root, Vector3(1.06 * sc, 0.22 * sc, 0.36 * sc), Vector3(0.0, sy, 0.04 * sc), col_fn.call(Color(0.56, 0.26, 0.20), 0.86))
			return true
		_box(root, Vector3(0.88 * sc, 0.68 * sc, 0.58 * sc), Vector3(0.0, 0.34 * sc, 0.0), m_oak)
		_box(root, Vector3(0.52 * sc, 0.04 * sc, 0.38 * sc), Vector3(0.0, 0.71 * sc, 0.0), col_fn.call(Color(0.92, 0.88, 0.74), 0.86))
		return true

	if "hearth" in b or "altar_candle" in b:
		if "candle" in b:
			_cyl(root, 0.08 * sc, 0.14 * sc, 0.36 * sc, Vector3(0.0, 0.18 * sc, 0.0), m_gold, 8)
			_cyl(root, 0.04 * sc, 0.04 * sc, 0.26 * sc, Vector3(0.0, 0.48 * sc, 0.0), col_fn.call(Color(0.95, 0.92, 0.82), 0.82), 8)
			_sph(root, 0.05 * sc, Vector3(1.0, 1.5, 1.0), Vector3(0.0, 0.65 * sc, 0.0), col_fn.call(Color(1.0, 0.76, 0.26), 0.25, Color(1.0, 0.74, 0.24), maxf(1.6, emissive_boost * 2.0)), false)
			return true
		_box(root, Vector3(1.18 * sc, 1.38 * sc, 0.56 * sc), Vector3(0.0, 0.69 * sc, 0.0), m_brick)
		_box(root, Vector3(1.28 * sc, 0.12 * sc, 0.64 * sc), Vector3(0.0, 0.88 * sc, 0.04 * sc), m_oak)
		_box(root, Vector3(0.64 * sc, 0.52 * sc, 0.22 * sc), Vector3(0.0, 0.28 * sc, 0.22 * sc), col_fn.call(Color(1.0, 0.50, 0.12), 0.30, Color(1.0, 0.48, 0.12), 1.8), Vector3.ZERO, false)
		return true

	if "mason_yard" in b or "gobertange_crate" in b or "leather_bale" in b or "twine_cache" in b:
		if "mason" in b or "gobertange" in b:
			_box(root, Vector3(0.86 * sc, 0.46 * sc, 0.70 * sc), Vector3(0.0, 0.23 * sc, 0.0), m_oak)
			_box(root, Vector3(0.68 * sc, 0.26 * sc, 0.54 * sc), Vector3(0.0, 0.54 * sc, 0.0), m_stone)
			return true
		_box(root, Vector3(0.68 * sc, 0.42 * sc, 0.54 * sc), Vector3(0.0, 0.21 * sc, 0.0), m_oak)
		_cyl(root, 0.13 * sc, 0.13 * sc, 0.34 * sc, Vector3(0.0, 0.48 * sc, 0.0), col_fn.call(Color(0.80, 0.68, 0.42) if "twine" in b else Color(0.56, 0.34, 0.22), 0.88), 8, Vector3(0.0, 0.0, 90.0))
		return true

	if "medieval_lever" in b:
		var pulled := "pulled" in b
		_box(root, Vector3(0.56 * sc, 0.20 * sc, 0.56 * sc), Vector3(0.0, 0.10 * sc, 0.0), m_stone)
		_box(root, Vector3(0.24 * sc, 0.18 * sc, 0.34 * sc), Vector3(0.0, 0.26 * sc, 0.0), m_iron)
		_cyl(root, 0.04 * sc, 0.04 * sc, 0.64 * sc, Vector3(0.0, 0.48 * sc, 0.0), m_iron, 6, Vector3(34.0 if pulled else -34.0, 0.0, 0.0))
		_sph(root, 0.07 * sc, Vector3.ONE, Vector3(0.0, 0.72 * sc, 0.18 * sc if pulled else -0.18 * sc), m_oak)
		return true

	if "dragon_vent_grate" in b or "serpent_vent" in b or "resonance_chime" in b:
		if "resonance" in b:
			for sx: float in [-0.36 * sc, 0.36 * sc]:
				_box(root, Vector3(0.09 * sc, 1.05 * sc, 0.09 * sc), Vector3(sx, 0.52 * sc, 0.0), m_timber)
			_box(root, Vector3(0.88 * sc, 0.09 * sc, 0.10 * sc), Vector3(0.0, 1.02 * sc, 0.0), m_oak)
			_cyl(root, 0.14 * sc, 0.26 * sc, 0.36 * sc, Vector3(0.0, 0.68 * sc, 0.0), m_gold, 10)
			return true
		var is_serp := "serpent" in b
		_box(root, Vector3(0.92 * sc, 0.78 * sc, 0.24 * sc), Vector3(0.0, 0.39 * sc, 0.0), m_gold if is_serp else m_stone)
		_box(root, Vector3(0.68 * sc, 0.56 * sc, 0.26 * sc), Vector3(0.0, 0.36 * sc, 0.02 * sc), col_fn.call(Color(0.06, 0.06, 0.08), 0.95))
		for gx: float in [-0.22 * sc, -0.07 * sc, 0.07 * sc, 0.22 * sc]:
			_cyl(root, 0.028 * sc, 0.028 * sc, 0.54 * sc, Vector3(gx, 0.36 * sc, 0.08 * sc), m_iron, 6)
		return true

	if "parents_ambush_bow" in b or "scorched_clue" in b or "shrine_key_relic" in b:
		if "relic" in b:
			_box(root, Vector3(0.64 * sc, 0.32 * sc, 0.64 * sc), Vector3(0.0, 0.16 * sc, 0.0), m_basalt)
			_cyl(root, 0.05 * sc, 0.05 * sc, 0.42 * sc, Vector3(0.0, 0.44 * sc, 0.0), m_gold, 8, Vector3(0.0, 0.0, 90.0))
			_torus(root, 0.09 * sc, 0.14 * sc, Vector3(-0.20 * sc, 0.44 * sc, 0.0), m_gold, Vector3(90.0, 0.0, 0.0))
			return true
		_cyl(root, 0.08 * sc, 0.10 * sc, 0.92 * sc, Vector3(0.0, 0.10 * sc, 0.0), m_bark, 8, Vector3(0.0, 18.0, 90.0))
		_cyl(root, 0.025 * sc, 0.025 * sc, 0.58 * sc, Vector3(0.14 * sc, 0.12 * sc, 0.16 * sc), col_fn.call(Color(0.76, 0.22, 0.20), 0.72), 6, Vector3(72.0, -24.0, 0.0))
		return true

	return false
