extends RefCounted

## Procedural 3D diorama builder for The Grand Metropolis of Ghent (`ghent_city`, 5760 x 4320).
## Rebuilt with:
##   - Seamless 512x384 HD2DTerrainSplat ground blending (Flanders meadows, Flemish cobbles,
##     harbor flagstones, sandstone civic plazas, and muddy riverbanks) + disjoint specialized aprons.
##   - GhentHD2DArchitecture oriented composer + 10 bespoke 3D landmarks + Patershol alley banners.
##   - 100% true 3D street props via HD2DPropFactory / HD2DPropCatalog + 3D wooden hitching posts.
##   - 10 bridges (including animated Gravensteen drawbridge), 4 ferry piers + skiffs, 3 overhead
##     zipline towers + cables, 2 sculpted stone fountains, Kestrel perch, 3 barges & Tax-Wagon.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const PropFactory := preload("res://scripts/hd2d/HD2DPropFactory.gd")
const Arch := preload("res://scripts/hd2d/GhentHD2DArchitecture.gd")
const GhentMapData := preload("res://scripts/regions/GhentCityMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(2880.0, 2160.0)
const WATER_Y := -0.82

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_FLEMISH_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_HARBOR_COBBLE := "res://assets/hd2d/textures/tex_harbor_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_SLATE_ROOF := "res://assets/hd2d/textures/tex_slate_roof.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"

static var _cached_bridge_walks: Array[Rect2] = []
static var _cached_waters: Array[Rect2] = []


static func ground_y_at(p2d: Vector2) -> float:
	if _cached_bridge_walks.is_empty():
		for br: Dictionary in GhentMapData.get_bridges():
			_cached_bridge_walks.append(Rect2(br["walk"]))
	if _cached_waters.is_empty():
		_cached_waters.assign(GhentMapData.get_water_rects())
	for bw: Rect2 in _cached_bridge_walks:
		if bw.has_point(p2d):
			return 0.08
	for w: Rect2 in _cached_waters:
		if w.has_point(p2d):
			return WATER_Y
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, _region_ref, _assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var is_ow: bool = root.get_meta("open_world_chunk", false)
	if not is_ow:
		handles["env_pack"] = HD2DLib.setup_diorama_environment(
			root,
			Color(0.22, 0.36, 0.58),
			Color(0.60, 0.66, 0.75),
			Color(0.44, 0.48, 0.56),
			1.06,
			Color(1.0, 0.94, 0.84),
			0.0020
		)
	else:
		handles["env_pack"] = {}

	_build_ground_and_waterways(root, is_ow)
	_build_bridges_and_drawbridge(root, handles)
	_build_fortifications(root, handles)
	_build_city_buildings_and_landmarks(root, handles)
	_build_market_stalls(root)
	_build_ferry_piers_and_ziplines(root, handles)
	_build_props_hitching_and_lanterns(root, handles)
	_build_barges_and_tax_wagon(root, handles)
	return handles


static func _add_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = maxf(0.05, rect.size.x / PX_PER_M)
	var d: float = maxf(0.05, rect.size.y / PX_PER_M)
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90, tint)
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_splat_material(water_rects: Array[Rect2]) -> ShaderMaterial:
	var splat_rect := Rect2(-480.0, -480.0, 6720.0, 5280.0)
	var sc := TerrainSplat.SplatCanvas.new(splat_rect, 512, 384)

	# Ch 1 (G): Organic muddy riverbanks & countryside soil mottling
	sc.paint_mottle(1, 0.52, 0.004, 0.50, 719)
	sc.erase_rect(Rect2(80.0, 80.0, 5600.0, 4160.0), 1, 48.0, 18.0)

	# Ch 2 (B): Intra-muros Flemish cobblestone base
	sc.paint_rect(Rect2(80.0, 80.0, 5600.0, 4160.0), 2, 1.0, 26.0, 14.0)

	# Ch 0 (R): Grand Boulevards & Harbor Cobble roads
	for rd: Rect2 in GhentMapData.get_roads():
		sc.erase_rect(rd, 2, 24.0, 16.0)
		sc.paint_rect(rd, 0, 1.0, 38.0, 20.0)

	# Ch 3 (A): Sandstone civic plazas, Vrijdagmarkt flagstones, Gravensteen & Vault stone yards
	for pl: Dictionary in GhentMapData.get_plazas():
		var pr: Rect2 = pl["rect"]
		var style: String = String(pl.get("style", "cobble"))
		if style in ["fortress_stone", "market_flagstone", "civic_sandstone"]:
			sc.erase_rect(pr, 2, 24.0, 16.0)
			sc.erase_rect(pr, 0, 24.0, 16.0)
			sc.paint_rect(pr, 3, 1.0, 32.0, 18.0)

	# Garden lawns, Beguinage cloister & pastures blend cleanly back to Flanders meadow grass (base)
	for lawn: Rect2 in GhentMapData.get_garden_lawns():
		sc.erase_rect(lawn, 2, 42.0, 26.0)
		sc.erase_rect(lawn, 0, 42.0, 26.0)
		sc.erase_rect(lawn, 3, 42.0, 26.0)

	# Soft muddy riverbank fringes around all rivers, canals & moat
	for wr: Rect2 in water_rects:
		var bank := wr.grow(24.0)
		sc.paint_rect(bank, 1, 0.72, 28.0, 10.0)
		sc.erase_rect(wr, 2, 16.0, 6.0)
		sc.erase_rect(wr, 0, 16.0, 6.0)

	return TerrainSplat.create_material(sc.build_texture(false), splat_rect, ORIGIN_2D, PX_PER_M, {
		"tex_base": TEX_MOSS,
		"tex_r": TEX_HARBOR_COBBLE,
		"tex_g": TEX_DIRT,
		"tex_b": TEX_FLEMISH_COBBLE,
		"tex_a": TEX_STONE,
		"tint_base": Color(0.86, 0.94, 0.80),
		"tint_r": Color(0.95, 0.94, 0.91),
		"tint_g": Color(0.76, 0.70, 0.60),
		"tint_b": Color(1.00, 0.97, 0.93),
		"tint_a": Color(1.02, 0.98, 0.90),
		"uv_base": 0.46,
		"uv_r": 0.58,
		"uv_g": 0.48,
		"uv_b": 0.56,
		"uv_a": 0.52,
		"side_layer": 3,
		"wet_layer": 1,
		"wobble_world_m": 0.34,
		"edge_noise_amp": 0.30,
		"blend_sharpness": 0.42,
		"fusion_softness": 0.50,
		"seam_tint_amp": 0.12,
		"dist_anti_moire": 0.72,
		"macro_var_amp": 0.11,
	})


static func _build_ground_and_waterways(root: Node3D, is_ow: bool = false) -> void:
	var water_rects: Array[Rect2] = GhentMapData.get_water_rects()
	var bridge_rects: Array = []
	for br: Dictionary in GhentMapData.get_bridges():
		bridge_rects.append(br["rect"])
	var water_and_bridges: Array = []
	water_and_bridges.append_array(water_rects)
	water_and_bridges.append_array(bridge_rects)

	# Deep Leie & Scheldt riverbed under the entire Flanders valley
	var bed_rect := Rect2(0.0, 0.0, 5760.0, 4320.0) if is_ow else Rect2(-2400.0, -2000.0, 10560.0, 8320.0)
	var bed_slab := _add_slab(root, bed_rect, -1.65, 0.40, TEX_PEAT, 0.42, Color(0.30, 0.36, 0.40))
	bed_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var splat_mat: ShaderMaterial = _build_splat_material(water_rects)

	# Surrounding Flanders countryside meadows + intra-muros ground slabs merged into 1 draw call (0 shadow casters)
	var outer_meadows: Array = [
		Rect2(0.0, 0.0, 5760.0, 80.0),
		Rect2(0.0, 4240.0, 5760.0, 80.0),
		Rect2(0.0, 80.0, 80.0, 4160.0),
		Rect2(5680.0, 80.0, 80.0, 4160.0),
	] if is_ow else [
		Rect2(-2400.0, -2000.0, 10560.0, 2080.0),
		Rect2(-2400.0, 4240.0, 10560.0, 2080.0),
		Rect2(-2400.0, 80.0, 2480.0, 4160.0),
		Rect2(5680.0, 80.0, 2480.0, 4160.0),
	]
	var splat_slabs: Array[MeshInstance3D] = []
	for mr: Rect2 in MeshBatcher.make_disjoint_rects(outer_meadows, water_rects):
		var m_slab := _add_slab(root, mr, 0.0, 1.70, TEX_MOSS, 0.46)
		m_slab.material_override = splat_mat
		m_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		splat_slabs.append(m_slab)

	# Intra-muros splat-blended terrain slabs clipped cleanly around all 13 rivers, canals & moats
	var city_land := MeshBatcher.make_disjoint_rects([Rect2(80.0, 80.0, 5600.0, 4160.0)], water_rects)
	for land_r: Rect2 in city_land:
		var c_slab := _add_slab(root, land_r, 0.0, 1.70, TEX_FLEMISH_COBBLE, 0.56)
		c_slab.material_override = splat_mat
		c_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		splat_slabs.append(c_slab)
	MeshBatcher.merge_shared_shader_meshes(root, splat_slabs, splat_mat, "GhentTerrainSplatMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Stone quay embankment rims lining the Leie & main canals
	var quay_rims: Array = [
		Rect2(2392.0, 112.0, 8.0, 1168.0), Rect2(2560.0, 112.0, 8.0, 1128.0),
		Rect2(2612.0, 1380.0, 8.0, 1240.0), Rect2(2780.0, 1416.0, 8.0, 1204.0),
		Rect2(2252.0, 2760.0, 8.0, 1448.0), Rect2(2420.0, 2760.0, 8.0, 1160.0),
		Rect2(2420.0, 3912.0, 3220.0, 8.0), Rect2(2420.0, 4040.0, 3220.0, 8.0),
		Rect2(2780.0, 1312.0, 2860.0, 8.0), Rect2(2780.0, 1416.0, 2860.0, 8.0),
		Rect2(1300.0, 1272.0, 1100.0, 8.0), Rect2(1300.0, 1384.0, 1100.0, 8.0),
	]
	var clean_rims := MeshBatcher.make_disjoint_rects(quay_rims, water_and_bridges)
	for qr: Rect2 in clean_rims:
		var rim_mi := _add_slab(root, qr, 0.025, 1.70, TEX_STONE, 0.66, Color(0.88, 0.88, 0.92))
		rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Animated shader water planes merged per shared water ShaderMaterial (clip moat outflow cleanly against West Canal)
	var canal_raw_rects: Array = []
	var moat_raw_rects: Array = []
	for wr: Rect2 in water_rects:
		if wr.position.x < 1310.0 and wr.position.y < 1390.0:
			moat_raw_rects.append(wr)
		else:
			canal_raw_rects.append(wr)
	var clean_moat_rects := MeshBatcher.make_disjoint_rects(moat_raw_rects, canal_raw_rects)

	var canal_waters: Array[MeshInstance3D] = []
	var moat_waters: Array[MeshInstance3D] = []
	var canal_water_mat: Material = null
	var moat_water_mat: Material = null
	for wr: Rect2 in canal_raw_rects:
		var water := HD2DLib.make_water_plane(Vector2(wr.size.x / PX_PER_M, wr.size.y / PX_PER_M), Color(0.04, 0.13, 0.21), Color(0.10, 0.26, 0.37), Color(0.34, 0.58, 0.68))
		water.position = to_3d(wr.get_center(), WATER_Y)
		root.add_child(water)
		canal_water_mat = water.material_override
		canal_waters.append(water)
	for wr: Rect2 in clean_moat_rects:
		var water := HD2DLib.make_water_plane(Vector2(wr.size.x / PX_PER_M, wr.size.y / PX_PER_M), Color(0.03, 0.11, 0.16), Color(0.09, 0.22, 0.28), Color(0.30, 0.50, 0.54))
		water.position = to_3d(wr.get_center(), WATER_Y)
		root.add_child(water)
		moat_water_mat = water.material_override
		moat_waters.append(water)
	if not canal_waters.is_empty():
		MeshBatcher.merge_shared_shader_meshes(root, canal_waters, canal_water_mat, "GhentCanalWaterMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if not moat_waters.is_empty():
		MeshBatcher.merge_shared_shader_meshes(root, moat_waters, moat_water_mat, "GhentMoatWaterMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Disjoint specialized ground aprons ONLY for timber wharves, soot-brick foundry pads & arena sand
	var overlay_blockers: Array = []
	overlay_blockers.append_array(water_and_bridges)
	overlay_blockers.append_array(clean_rims)
	for pl: Dictionary in GhentMapData.get_plazas():
		var style: String = String(pl.get("style", ""))
		if style not in ["soot_brick", "arena_sand", "dock_timber"]:
			continue
		var pr: Rect2 = pl["rect"]
		var clean_pl := MeshBatcher.make_disjoint_rects([pr], overlay_blockers)
		for seg: Rect2 in clean_pl:
			var apron_mi: MeshInstance3D = null
			if style == "soot_brick":
				apron_mi = _add_slab(root, seg, 0.024, 0.05, TEX_BRICK, 0.62, Color(0.72, 0.64, 0.60))
			elif style == "arena_sand":
				apron_mi = _add_slab(root, seg, 0.024, 0.05, TEX_DIRT, 0.52, Color(1.06, 0.92, 0.70))
			elif style == "dock_timber":
				apron_mi = _add_slab(root, seg, 0.024, 0.05, TEX_OAK, 0.64, Color(0.88, 0.82, 0.74))
			if apron_mi != null:
				apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		overlay_blockers.append_array(clean_pl)

	# 3D treeline horizon perimeter ridges framing the 160m x 120m metropolis
	HD2DLib.build_horizon_treeline_3d(root, 96.0, 76.0, Color(0.11, 0.16, 0.18))


static func _build_bridges_and_drawbridge(root: Node3D, handles: Dictionary) -> void:
	for br: Dictionary in GhentMapData.get_bridges():
		var r: Rect2 = br["rect"]
		var is_draw: bool = bool(br.get("drawbridge", false))
		if is_draw:
			var bw: float = r.size.x / PX_PER_M
			var bd: float = r.size.y / PX_PER_M
			var hinge_2d := Vector2(r.get_center().x, r.position.y)
			var piv := Node3D.new()
			piv.name = "GravensteenDrawbridgePivot"
			piv.position = to_3d(hinge_2d, 0.08)
			root.add_child(piv)

			var deck := HD2DLib.make_textured_box(Vector3(bw, 0.22, bd), TEX_OAK, 0.72, 0.86, Color(0.86, 0.78, 0.66))
			deck.position = Vector3(0.0, -0.06, bd * 0.5)
			piv.add_child(deck)
			for sx: float in [-bw * 0.46, bw * 0.46]:
				var rail := HD2DLib.make_textured_box(Vector3(0.16, 0.24, bd), TEX_TIMBER, 0.80, 0.88)
				rail.position = Vector3(sx, 0.14, bd * 0.5)
				piv.add_child(rail)
				var chain := HD2DLib.make_color_box(Vector3(0.05, 0.05, bd * 0.92), Color(0.18, 0.20, 0.24), 0.45, Color.BLACK, 0.0, 0.65)
				chain.position = Vector3(sx, 0.72, bd * 0.46)
				chain.rotation.x = 0.44
				piv.add_child(chain)
			handles["gravensteen_drawbridge_pivot"] = piv
			continue

		var horiz: bool = r.size.x > r.size.y
		_add_slab(root, r, 0.08, 0.28, TEX_STONE, 0.72, Color(0.96, 0.94, 0.90))
		var c3 := to_3d(r.get_center(), -0.52)
		var bw_m: float = r.size.x / PX_PER_M
		var bd_m: float = r.size.y / PX_PER_M
		if horiz:
			_add_slab(root, Rect2(r.position.x, r.position.y, r.size.x, 8.0), 0.36, 0.28, TEX_STONE, 0.80)
			_add_slab(root, Rect2(r.position.x, r.end.y - 8.0, r.size.x, 8.0), 0.36, 0.28, TEX_STONE, 0.80)
			for sx: float in [-bw_m * 0.36, bw_m * 0.36]:
				var pier := HD2DLib.make_textured_box(Vector3(0.48, 0.96, bd_m * 0.94), TEX_STONE, 0.72, 0.90, Color(0.82, 0.82, 0.86))
				pier.position = c3 + Vector3(sx, 0.0, 0.0)
				root.add_child(pier)
		else:
			_add_slab(root, Rect2(r.position.x, r.position.y, 8.0, r.size.y), 0.36, 0.28, TEX_STONE, 0.80)
			_add_slab(root, Rect2(r.end.x - 8.0, r.position.y, 8.0, r.size.y), 0.36, 0.28, TEX_STONE, 0.80)
			for sz: float in [-bd_m * 0.36, bd_m * 0.36]:
				var pier := HD2DLib.make_textured_box(Vector3(bw_m * 0.94, 0.96, 0.48), TEX_STONE, 0.72, 0.90, Color(0.82, 0.82, 0.86))
				pier.position = c3 + Vector3(0.0, 0.0, sz)
				root.add_child(pier)


static func _build_fortifications(root: Node3D, handles: Dictionary) -> void:
	var non_wall_rects: Array = []
	var wall_rects_std: Array = []
	var wall_rects_grav: Array = []
	var wall_rects_beg: Array = []
	var wall_rects_vault: Array = []

	for w: Dictionary in GhentMapData.get_walls():
		var kind: String = String(w["kind"])
		var r: Rect2 = w["rect"]
		var is_beg: bool = r.position.x >= 3900.0 and r.position.y >= 1740.0 and r.position.y <= 2960.0
		var is_grav: bool = r.position.x >= 220.0 and r.position.x <= 1250.0 and r.position.y >= 220.0 and r.position.y <= 1050.0
		var is_vault: bool = r.position.x >= 4550.0 and r.position.y >= 3190.0 and r.position.y <= 3760.0
		var wall_tex: String = TEX_BRICK if is_beg else TEX_STONE

		match kind:
			"breachable":
				non_wall_rects.append(r)
				var bw_node := Node3D.new()
				bw_node.name = "GhentVaultBreachWall"
				bw_node.position = to_3d(r.get_center(), 0.0)
				root.add_child(bw_node)
				var ww: float = r.size.x / PX_PER_M
				var wd: float = r.size.y / PX_PER_M
				var body := HD2DLib.make_textured_box(Vector3(ww, 2.55, wd), TEX_BRICK, 0.72, 0.90, Color(0.88, 0.62, 0.54))
				body.position = Vector3(0.0, 1.275, 0.0)
				bw_node.add_child(body)
				for crack_y: float in [0.75, 1.45, 2.05]:
					var cr := HD2DLib.make_color_box(Vector3(ww + 0.08, 0.09, wd * 0.42), Color(0.14, 0.10, 0.09), 0.95)
					cr.position = Vector3(0.0, crack_y, (crack_y - 1.4) * 0.45)
					cr.rotation.x = 0.28
					bw_node.add_child(cr)
				handles["vault_breach_wall"] = bw_node

			"wall":
				if is_beg:
					wall_rects_beg.append(r)
				elif is_grav:
					wall_rects_grav.append(r)
				elif is_vault:
					wall_rects_vault.append(r)
				else:
					wall_rects_std.append(r)

			"tower_round":
				non_wall_rects.append(r)
				var rad: float = maxf(r.size.x, r.size.y) / (PX_PER_M * 2.0)
				var th: float = 4.1 if is_grav else 3.65
				var cyl := HD2DLib.make_textured_cylinder(rad, rad * 1.06, th, TEX_STONE, 0.68, 0.88)
				cyl.position = to_3d(r.get_center(), th * 0.5)
				root.add_child(cyl)
				var roof := HD2DLib.make_textured_cylinder(0.10, rad * 1.15, 1.45, TEX_SLATE_ROOF, 0.72, 0.84)
				roof.position = to_3d(r.get_center(), th + 0.725)
				root.add_child(roof)

			"tower_square":
				non_wall_rects.append(r)
				var tw: float = r.size.x / PX_PER_M
				var td: float = r.size.y / PX_PER_M
				var th_sq: float = 3.6
				var sq := HD2DLib.make_textured_box(Vector3(tw, th_sq, td), TEX_STONE, 0.68, 0.88, Color(0.84, 0.86, 0.90) if is_vault else Color.WHITE)
				sq.position = to_3d(r.get_center(), th_sq * 0.5)
				root.add_child(sq)
				var cap := HD2DLib.make_textured_box(Vector3(tw + 0.16, 0.65, td + 0.16), TEX_SLATE_ROOF, 0.72, 0.84)
				cap.position = to_3d(r.get_center(), th_sq + 0.325)
				root.add_child(cap)

			"gatehouse", "watergate":
				non_wall_rects.append(r)
				_build_3d_arch_gate(root, r, kind, wall_tex)

	var blockers: Array = []
	blockers.append_array(non_wall_rects)

	for wr: Rect2 in MeshBatcher.make_disjoint_rects(wall_rects_std, blockers):
		var ww: float = wr.size.x / PX_PER_M
		var wd: float = wr.size.y / PX_PER_M
		var wm := HD2DLib.make_textured_box(Vector3(ww, 2.55, wd), TEX_STONE, 0.65, 0.88)
		wm.position = to_3d(wr.get_center(), 1.275)
		root.add_child(wm)
		var coping := HD2DLib.make_textured_box(Vector3(ww, 0.18, wd), TEX_STONE, 0.78, 0.90)
		coping.position = to_3d(wr.get_center(), 2.64)
		root.add_child(coping)
		blockers.append(wr)

	for wr: Rect2 in MeshBatcher.make_disjoint_rects(wall_rects_grav, blockers):
		var ww: float = wr.size.x / PX_PER_M
		var wd: float = wr.size.y / PX_PER_M
		var wm := HD2DLib.make_textured_box(Vector3(ww, 2.95, wd), TEX_STONE, 0.68, 0.88, Color(0.84, 0.87, 0.92))
		wm.position = to_3d(wr.get_center(), 1.475)
		root.add_child(wm)
		var c3 := to_3d(wr.get_center(), 3.16)
		if ww >= wd:
			var count: int = maxi(2, int(floor(ww / 1.4)))
			for mi in range(count):
				var mx: float = -ww * 0.44 + ww * 0.88 * (float(mi) / maxf(1.0, float(count - 1)))
				var merlon := HD2DLib.make_textured_box(Vector3(0.55, 0.42, wd * 0.92), TEX_STONE, 0.80, 0.90, Color(0.82, 0.85, 0.90))
				merlon.position = c3 + Vector3(mx, 0.0, 0.0)
				root.add_child(merlon)
		else:
			var count: int = maxi(2, int(floor(wd / 1.4)))
			for mi in range(count):
				var mz: float = -wd * 0.44 + wd * 0.88 * (float(mi) / maxf(1.0, float(count - 1)))
				var merlon := HD2DLib.make_textured_box(Vector3(ww * 0.92, 0.42, 0.55), TEX_STONE, 0.80, 0.90, Color(0.82, 0.85, 0.90))
				merlon.position = c3 + Vector3(0.0, 0.0, mz)
				root.add_child(merlon)
		blockers.append(wr)

	for wr: Rect2 in MeshBatcher.make_disjoint_rects(wall_rects_vault, blockers):
		var ww: float = wr.size.x / PX_PER_M
		var wd: float = wr.size.y / PX_PER_M
		var wm := HD2DLib.make_textured_box(Vector3(ww, 2.65, wd), TEX_STONE, 0.68, 0.88, Color(0.80, 0.83, 0.88))
		wm.position = to_3d(wr.get_center(), 1.325)
		root.add_child(wm)
		var coping := HD2DLib.make_textured_box(Vector3(ww, 0.20, wd), TEX_STONE, 0.78, 0.90, Color(0.76, 0.78, 0.84))
		coping.position = to_3d(wr.get_center(), 2.75)
		root.add_child(coping)
		blockers.append(wr)

	for wr: Rect2 in MeshBatcher.make_disjoint_rects(wall_rects_beg, blockers):
		var ww: float = wr.size.x / PX_PER_M
		var wd: float = wr.size.y / PX_PER_M
		var wm := HD2DLib.make_textured_box(Vector3(ww, 1.90, wd), TEX_BRICK, 0.65, 0.88)
		wm.position = to_3d(wr.get_center(), 0.95)
		root.add_child(wm)
		var coping := HD2DLib.make_textured_box(Vector3(ww, 0.18, wd), TEX_STONE, 0.78, 0.90)
		coping.position = to_3d(wr.get_center(), 1.99)
		root.add_child(coping)


static func _build_3d_arch_gate(root: Node3D, r: Rect2, kind: String, wall_tex: String) -> void:
	var horiz: bool = r.size.x >= r.size.y
	var pier_h: float = 3.25 if kind == "gatehouse" else 2.85
	var span_w: float = r.size.x / PX_PER_M
	var span_d: float = r.size.y / PX_PER_M
	var c3: Vector3 = to_3d(r.get_center(), 0.0)

	if horiz:
		var pier_w: float = maxf(0.45, span_w * 0.25)
		for sx: float in [-span_w * 0.5 + pier_w * 0.5, span_w * 0.5 - pier_w * 0.5]:
			var pier := HD2DLib.make_textured_box(Vector3(pier_w, pier_h, span_d), wall_tex, 0.70, 0.88)
			pier.position = c3 + Vector3(sx, pier_h * 0.5, 0.0)
			root.add_child(pier)
			var cap := HD2DLib.make_textured_box(Vector3(pier_w + 0.14, 0.44, span_d + 0.14), TEX_SLATE_ROOF, 0.75, 0.84)
			cap.position = c3 + Vector3(sx, pier_h + 0.22, 0.0)
			root.add_child(cap)
		var arch_w: float = maxf(0.5, span_w - pier_w * 2.0 + 0.12)
		var bridge := HD2DLib.make_textured_box(Vector3(arch_w, 0.92, span_d * 0.92), wall_tex, 0.72, 0.88)
		bridge.position = c3 + Vector3(0.0, pier_h - 0.46, 0.0)
		root.add_child(bridge)
		var roof := HD2DLib.make_textured_box(Vector3(arch_w + 0.16, 0.36, span_d + 0.08), TEX_SLATE_ROOF, 0.75, 0.84)
		roof.position = c3 + Vector3(0.0, pier_h + 0.18, 0.0)
		root.add_child(roof)
		for bi: float in [-0.45, 0.0, 0.45]:
			var bar := HD2DLib.make_color_box(Vector3(0.06, 0.44, 0.06), Color(0.16, 0.17, 0.20), 0.52, Color.BLACK, 0.0, 0.55)
			bar.position = c3 + Vector3(bi, pier_h - 1.08, 0.0)
			root.add_child(bar)
	else:
		var pier_d: float = maxf(0.45, span_d * 0.25)
		for sz: float in [-span_d * 0.5 + pier_d * 0.5, span_d * 0.5 - pier_d * 0.5]:
			var pier := HD2DLib.make_textured_box(Vector3(span_w, pier_h, pier_d), wall_tex, 0.70, 0.88)
			pier.position = c3 + Vector3(0.0, pier_h * 0.5, sz)
			root.add_child(pier)
			var cap := HD2DLib.make_textured_box(Vector3(span_w + 0.14, 0.44, pier_d + 0.14), TEX_SLATE_ROOF, 0.75, 0.84)
			cap.position = c3 + Vector3(0.0, pier_h + 0.22, sz)
			root.add_child(cap)
		var arch_d: float = maxf(0.5, span_d - pier_d * 2.0 + 0.12)
		var bridge := HD2DLib.make_textured_box(Vector3(span_w * 0.92, 0.92, arch_d), wall_tex, 0.72, 0.88)
		bridge.position = c3 + Vector3(0.0, pier_h - 0.46, 0.0)
		root.add_child(bridge)
		var roof := HD2DLib.make_textured_box(Vector3(span_w + 0.08, 0.36, arch_d + 0.16), TEX_SLATE_ROOF, 0.75, 0.84)
		roof.position = c3 + Vector3(0.0, pier_h + 0.18, 0.0)
		root.add_child(roof)
		for bi: float in [-0.45, 0.0, 0.45]:
			var bar := HD2DLib.make_color_box(Vector3(0.06, 0.44, 0.06), Color(0.16, 0.17, 0.20), 0.52, Color.BLACK, 0.0, 0.55)
			bar.position = c3 + Vector3(0.0, pier_h - 1.08, bi)
			root.add_child(bar)


static func _build_city_buildings_and_landmarks(root: Node3D, handles: Dictionary) -> void:
	for b: Dictionary in GhentMapData.get_buildings():
		Arch.build_oriented_building(root, b, handles)
	Arch.build_alley_banners(root)
	Arch.build_guild_pit_arena(root, handles)
	Arch.build_scheldt_cog(root, handles)


static func _build_market_stalls(root: Node3D) -> void:
	for st: Dictionary in GhentMapData.get_stalls():
		var r: Rect2 = st["rect"]
		var awn_col: Color = Color(st.get("awning_color", Color(0.78, 0.30, 0.24)))
		var w: float = maxf(1.2, r.size.x / PX_PER_M)
		var d: float = maxf(0.9, r.size.y / PX_PER_M)
		var snode := Node3D.new()
		snode.position = to_3d(r.get_center(), 0.0)
		root.add_child(snode)

		var counter := HD2DLib.make_textured_box(Vector3(w * 0.92, 0.68, d * 0.74), TEX_OAK, 0.82, 0.88)
		counter.position = Vector3(0.0, 0.34, 0.08)
		snode.add_child(counter)
		for px: float in [-w * 0.44, w * 0.44]:
			for pz: float in [-d * 0.38, d * 0.38]:
				var post := HD2DLib.make_textured_box(Vector3(0.11, 1.52, 0.11), TEX_TIMBER, 0.85, 0.88)
				post.position = Vector3(px, 0.76, pz)
				snode.add_child(post)
		# Striped canvas canopy (weather-aware pivot draws forward & pitches steeper in rain)
		var cream := Color(0.92, 0.88, 0.78)
		var sw: float = (w + 0.14) / 4.0
		var awning_pivot := Node3D.new()
		awning_pivot.position = Vector3(0.0, 1.56, -d * 0.35)
		awning_pivot.add_to_group("hd2d_weather_awning")
		awning_pivot.set_meta("kind", "stall")
		snode.add_child(awning_pivot)
		for si in range(4):
			var scol: Color = awn_col if (si % 2 == 0) else cream
			var sx: float = -(w + 0.14) * 0.5 + sw * (float(si) + 0.5)
			var canopy := HD2DLib.make_color_box(Vector3(sw + 0.006, 0.10, d + 0.24), scol, 0.84)
			canopy.position = Vector3(sx, 0.0, d * 0.37)
			canopy.rotation.x = 0.20
			awning_pivot.add_child(canopy)
			var valance := HD2DLib.make_color_box(Vector3(sw + 0.006, 0.16, 0.05), scol.darkened(0.14), 0.84)
			valance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			valance.visibility_range_end = 46.0
			valance.position = Vector3(sx, -0.18, d * 0.85 + 0.12)
			awning_pivot.add_child(valance)
		# Warm stall hearth/brazier ember glow for dusk & rain
		var ember := HD2DLib.make_color_box(Vector3(0.24, 0.18, 0.24), Color(0.98, 0.52, 0.16), 0.35, Color(1.0, 0.56, 0.14), 1.8)
		ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ember.position = Vector3(w * 0.34, 0.78, 0.16)
		ember.add_to_group("hd2d_hearth_ember")
		ember.visible = false
		snode.add_child(ember)


static func _build_ferry_piers_and_ziplines(root: Node3D, handles: Dictionary) -> void:
	var skiff_nodes: Array[Node3D] = []
	for pier: Dictionary in GhentMapData.get_ferry_piers():
		var p_pos: Vector2 = Vector2(pier["pos"])
		var d_pos: Vector2 = Vector2(pier["dock_pos"])
		# Keep ferry landing decks & skiffs tucked neatly against the quay bank so the center barge lane stays clear
		var mid: Vector2 = p_pos.lerp(d_pos, 0.24)
		var skiff_pos: Vector2 = p_pos.lerp(d_pos, 0.44)
		var span: Vector2 = d_pos - p_pos
		var horiz: bool = absf(span.x) >= absf(span.y)
		var pw: float = 0.92 if horiz else 1.35
		var pd: float = 1.35 if horiz else 0.92
		var deck := HD2DLib.make_textured_box(Vector3(pw, 0.18, pd), TEX_OAK, 0.76, 0.86)
		deck.position = to_3d(mid, 0.04)
		root.add_child(deck)
		for ox: float in [-pw * 0.38, pw * 0.38]:
			for oz: float in [-pd * 0.38, pd * 0.38]:
				var pile := HD2DLib.make_textured_cylinder(0.10, 0.12, 1.45, TEX_TIMBER, 0.80, 0.90)
				pile.position = to_3d(mid, -0.45) + Vector3(ox, 0.0, oz)
				root.add_child(pile)
		var skiff := Node3D.new()
		skiff.position = to_3d(skiff_pos, WATER_Y + 0.08)
		root.add_child(skiff)
		var s_hull := HD2DLib.make_textured_box(Vector3(1.15, 0.24, 0.68) if horiz else Vector3(0.68, 0.24, 1.15), TEX_TIMBER, 0.80, 0.86)
		s_hull.position = Vector3(0.0, 0.10, 0.0)
		skiff.add_child(s_hull)
		var s_seat := HD2DLib.make_textured_box(Vector3(0.86, 0.08, 0.50) if horiz else Vector3(0.50, 0.08, 0.86), TEX_OAK, 0.82, 0.84)
		s_seat.position = Vector3(0.0, 0.24, 0.0)
		skiff.add_child(s_seat)
		skiff_nodes.append(skiff)
	handles["ferry_skiffs"] = skiff_nodes

	for zl: Dictionary in GhentMapData.get_ziplines():
		var p_from: Vector2 = Vector2(zl["from"])
		var p_to: Vector2 = Vector2(zl["to"])
		var alt_m: float = maxf(2.4, float(zl.get("altitude", 84.0)) / PX_PER_M)
		var a3: Vector3 = to_3d(p_from, alt_m + 0.6)
		var b3: Vector3 = to_3d(p_to, alt_m - 0.35)
		for pt_info in [[p_from, alt_m + 0.85], [p_to, alt_m - 0.10]]:
			var pt2: Vector2 = Vector2(pt_info[0])
			var h_m: float = float(pt_info[1])
			var post := HD2DLib.make_textured_box(Vector3(0.24, h_m, 0.24), TEX_TIMBER, 0.80, 0.88)
			post.position = to_3d(pt2, h_m * 0.5)
			root.add_child(post)
			var cap := HD2DLib.make_color_box(Vector3(0.36, 0.18, 0.36), Color(0.88, 0.72, 0.32), 0.45, Color(0.90, 0.72, 0.28), 0.35, 0.65)
			cap.position = to_3d(pt2, h_m + 0.08)
			root.add_child(cap)
		var span3: Vector3 = b3 - a3
		var cable_len: float = span3.length()
		if cable_len > 0.2:
			var cable := HD2DLib.make_color_box(Vector3(0.07, 0.07, cable_len), Color(0.84, 0.70, 0.40), 0.72)
			cable.position = (a3 + b3) * 0.5
			var cdir: Vector3 = span3 / cable_len
			var cup: Vector3 = Vector3.FORWARD if absf(cdir.dot(Vector3.UP)) > 0.98 else Vector3.UP
			cable.basis = Basis.looking_at(cdir, cup)
			root.add_child(cable)


static func _build_sculpted_fountain(root: Node3D, fpos: Vector2) -> void:
	var f_basin := HD2DLib.make_textured_cylinder(1.04, 1.10, 0.46, TEX_STONE, 0.78, 0.88)
	f_basin.position = to_3d(fpos, 0.23)
	root.add_child(f_basin)

	var f_water := HD2DLib.make_color_box(Vector3(1.52, 0.08, 1.52), Color(0.18, 0.48, 0.64), 0.18, Color(0.10, 0.32, 0.46), 0.40)
	f_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f_water.position = to_3d(fpos, 0.42)
	root.add_child(f_water)

	var f_shaft := HD2DLib.make_textured_cylinder(0.22, 0.30, 0.70, TEX_STONE, 0.76, 0.88)
	f_shaft.position = to_3d(fpos, 0.64)
	root.add_child(f_shaft)
	var f_bowl := HD2DLib.make_textured_cylinder(0.48, 0.20, 0.18, TEX_STONE, 0.78, 0.88)
	f_bowl.position = to_3d(fpos, 1.00)
	root.add_child(f_bowl)
	var f_finial := HD2DLib.make_textured_cylinder(0.07, 0.14, 0.38, TEX_STONE, 0.78, 0.88)
	f_finial.position = to_3d(fpos, 1.26)
	root.add_child(f_finial)

	var f_center3: Vector3 = to_3d(fpos, 0.0)
	for js in [
		[Vector3(0.28, 0.74, 0.0), Vector3(0.0, 0.0, 0.52)],
		[Vector3(-0.28, 0.74, 0.0), Vector3(0.0, 0.0, -0.52)],
		[Vector3(0.0, 0.74, 0.28), Vector3(-0.52, 0.0, 0.0)],
		[Vector3(0.0, 0.74, -0.28), Vector3(0.52, 0.0, 0.0)],
	]:
		var jet := HD2DLib.make_color_box(Vector3(0.05, 0.44, 0.05), Color(0.62, 0.88, 0.98), 0.18, Color(0.46, 0.80, 0.96), 0.45)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jet.position = f_center3 + Vector3(js[0])
		jet.rotation = Vector3(js[1])
		root.add_child(jet)


static func _build_hitching_post(root: Node3D, pos2: Vector2) -> void:
	var hp := Node3D.new()
	hp.position = to_3d(pos2, ground_y_at(pos2))
	root.add_child(hp)
	for sx: float in [-0.54, 0.54]:
		var post := HD2DLib.make_textured_cylinder(0.065, 0.08, 0.96, TEX_TIMBER, 0.84, 0.88)
		post.position = Vector3(sx, 0.48, 0.0)
		hp.add_child(post)
	var bar := HD2DLib.make_textured_cylinder(0.055, 0.055, 1.32, TEX_OAK, 0.84, 0.86)
	bar.rotation.z = PI * 0.5
	bar.position = Vector3(0.0, 0.84, 0.0)
	hp.add_child(bar)
	var ring := HD2DLib.make_color_box(Vector3(0.10, 0.10, 0.04), Color(0.20, 0.22, 0.26), 0.46, Color.BLACK, 0.0, 0.72)
	ring.position = Vector3(0.0, 0.76, 0.07)
	ring.visibility_range_end = 46.0
	hp.add_child(ring)


static func _build_props_hitching_and_lanterns(root: Node3D, handles: Dictionary) -> void:
	# 1. Two Sculpted 3D Stone Fountains
	_build_sculpted_fountain(root, GhentMapData.FOUNTAIN_THREE_TOWERS_POS)
	_build_sculpted_fountain(root, GhentMapData.FOUNTAIN_BEGUINAGE_POS)

	# 2. Kestrel Wooden Perch at Korenlei/Graslei
	var kpos: Vector2 = GhentMapData.KESTREL_PERCH_POS
	var perch_post := HD2DLib.make_textured_cylinder(0.11, 0.14, 1.15, TEX_TIMBER, 0.82, 0.88)
	perch_post.position = to_3d(kpos, 0.575)
	root.add_child(perch_post)
	var perch_bar := HD2DLib.make_textured_box(Vector3(0.68, 0.10, 0.12), TEX_OAK, 0.85, 0.86)
	perch_bar.position = to_3d(kpos, 1.15)
	root.add_child(perch_bar)

	# 3. Oil Slicks on ground (dark iridescent sheen discs for TOTK fire chemistry; top=0.046 clear of 0.024 aprons)
	for os: Dictionary in GhentMapData.get_oil_slicks():
		var opos: Vector2 = Vector2(os["pos"])
		var orad: float = float(os.get("radius", 52.0)) / PX_PER_M
		var disc := HD2DLib.make_textured_cylinder(orad, orad, 0.04, TEX_PEAT, 0.50, 0.22, Color(0.12, 0.11, 0.16))
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = to_3d(opos, 0.026)
		root.add_child(disc)

	# 4. ALL Street Props as True 3D Meshes (NO flat 2D Sprite3D boxes/barrels/trees!)
	for pr: Dictionary in GhentMapData.get_props():
		var tname: String = String(pr["tex"])
		var r: Rect2 = pr["rect"]
		var kind: String = String(pr.get("kind", ""))
		var p2: Vector2 = r.get_center()

		if kind == "fountain":
			continue

		if kind == "harbour_crane":
			Arch.build_kraanlei_crane(root, p2, handles)
			continue

		if kind == "anvil_forge":
			var f_hearth := HD2DLib.make_textured_box(Vector3(1.18, 0.88, 0.94), TEX_STONE, 0.82, 0.90)
			f_hearth.position = to_3d(p2, 0.44)
			root.add_child(f_hearth)
			var f_embers := HD2DLib.make_color_box(Vector3(0.62, 0.16, 0.52), Color(0.98, 0.42, 0.10), 0.30, Color(1.0, 0.50, 0.12), 2.5)
			f_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f_embers.position = to_3d(p2, 0.92)
			root.add_child(f_embers)
			var anvil := HD2DLib.make_color_box(Vector3(0.46, 0.36, 0.24), Color(0.20, 0.22, 0.26), 0.44, Color.BLACK, 0.0, 0.78)
			anvil.position = to_3d(p2, 0.42) + Vector3(0.82, 0.0, 0.22)
			root.add_child(anvil)
			handles["anvil_forge_glow"] = f_embers
			handles["forge_glow_pos"] = to_3d(p2, 1.05)
			continue

		if tname == "prop_fence_h.png" or tname == "prop_fence_v.png":
			var fw: float = maxf(0.18, r.size.x / PX_PER_M)
			var fd: float = maxf(0.18, r.size.y / PX_PER_M)
			var rail_top := HD2DLib.make_textured_box(Vector3(fw, 0.12, fd), TEX_TIMBER, 0.84, 0.88)
			rail_top.position = to_3d(p2, 0.72)
			root.add_child(rail_top)
			var rail_mid := HD2DLib.make_textured_box(Vector3(fw, 0.10, fd), TEX_TIMBER, 0.84, 0.88)
			rail_mid.position = to_3d(p2, 0.38)
			root.add_child(rail_mid)
			var span_len: float = maxf(fw, fd)
			var post_n: int = maxi(2, int(round(span_len / 1.8)))
			for pi in range(post_n):
				var frac: float = float(pi) / maxf(1.0, float(post_n - 1)) - 0.5
				var p_off: Vector3 = Vector3(frac * fw, 0.0, 0.0) if fw >= fd else Vector3(0.0, 0.0, frac * fd)
				var fpost := HD2DLib.make_textured_box(Vector3(0.14, 0.88, 0.14), TEX_TIMBER, 0.85, 0.88)
				fpost.position = to_3d(p2, 0.44) + p_off
				root.add_child(fpost)
			continue

		var ps: float = 0.062 if (tname == "prop_pine_tree.png" or tname == "prop_lime_tree.png") else 0.048
		var prop3d: Node3D = PropFactory.build_prop_3d(tname, ps)
		prop3d.position = to_3d(p2, ground_y_at(p2))
		root.add_child(prop3d)

	# 5. 3D Wooden Hitching Posts at RAGE spawn locations
	var rage_spawns: Dictionary = GhentMapData.get_rage_spawns()
	var hposts = rage_spawns.get("hitching_posts", [])
	if hposts is Array:
		for hp_v in hposts:
			if hp_v is Vector2:
				_build_hitching_post(root, Vector2(hp_v))

	# 6. Chimney Smoke Tips (uses shared pooled HD2DWeatherArchitecture curling smoke instead of 13 GPUParticles3Ds)
	for cp: Vector2 in GhentMapData.get_chimney_positions():
		var ch_tip := Node3D.new()
		ch_tip.position = to_3d(cp, 4.10)
		ch_tip.add_to_group("hd2d_chimney_tip")
		root.add_child(ch_tip)

	# 7. 50 City Lantern Posts (true 3D PropFactory iron lanterns + 1 instanced MultiMesh for all 50 glow halos)
	var lspecs: Array = []
	var lpts: Array[Vector2] = GhentMapData.get_lantern_positions()
	var halo_positions: Array[Vector3] = []
	for li in range(lpts.size()):
		var lp: Vector2 = lpts[li]
		var gy_l: float = ground_y_at(lp)
		var lpost: Node3D = PropFactory.build_prop_3d("prop_lantern.png", 0.048, 0.22)
		lpost.position = to_3d(lp, gy_l)
		root.add_child(lpost)
		var flame_y: float = gy_l + 0.96
		halo_positions.append(to_3d(lp, flame_y))
		lspecs.append({
			"pos": to_3d(lp, flame_y + 0.08),
			"bulb": null,
			"color": Color(1.0, 0.78, 0.38),
			"energy": 2.45,
			"range": 11.2,
			"attenuation": 1.50,
			"flicker_phase": float(li) * 1.15,
			"flicker_amp": 0.07,
		})
	if not halo_positions.is_empty():
		var halo_proto := HD2DLib.make_soft_glow_halo(Vector3.ZERO, 0.46, Color(1.0, 0.76, 0.34), 0.28)
		var mm_halos := MultiMesh.new()
		mm_halos.transform_format = MultiMesh.TRANSFORM_3D
		mm_halos.mesh = halo_proto.mesh
		mm_halos.instance_count = halo_positions.size()
		for hi in range(halo_positions.size()):
			mm_halos.set_instance_transform(hi, Transform3D(Basis.IDENTITY, halo_positions[hi]))
		var halos_mmi := MultiMeshInstance3D.new()
		halos_mmi.name = "GhentLanternHalosMM"
		halos_mmi.multimesh = mm_halos
		halos_mmi.material_override = halo_proto.material_override
		halos_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halos_mmi.visibility_range_end = 78.0
		halos_mmi.visibility_range_end_margin = 10.0
		halos_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		halos_mmi.visible = false
		root.add_child(halos_mmi)
		halo_proto.free()
		handles["lantern_halos_mm"] = halos_mmi
		lspecs[0]["bulb"] = halos_mmi
	handles["lantern_specs"] = lspecs


static func _build_barges_and_tax_wagon(root: Node3D, handles: Dictionary) -> void:
	# 1. 3 Patrolling Leie River Cargo Barges
	var barge_nodes: Array[Node3D] = []
	for bt: Dictionary in GhentMapData.get_barge_routes():
		var r: Rect2 = bt["rect"]
		var has_cargo: bool = bool(bt.get("cargo", false))
		var bw: float = r.size.x / PX_PER_M
		var bd: float = r.size.y / PX_PER_M

		var b_node := Node3D.new()
		b_node.position = to_3d(r.get_center(), WATER_Y + 0.08)
		root.add_child(b_node)

		var hull := HD2DLib.make_textured_box(Vector3(bw, 0.34, bd), TEX_TIMBER, 0.72, 0.86)
		hull.position = Vector3(0.0, 0.14, 0.0)
		b_node.add_child(hull)
		var deck := HD2DLib.make_textured_box(Vector3(bw * 0.86, 0.08, bd * 0.88), TEX_OAK, 0.78, 0.84)
		deck.position = Vector3(0.0, 0.32, 0.0)
		b_node.add_child(deck)
		if has_cargo:
			var crate := HD2DLib.make_textured_box(Vector3(minf(bw, bd) * 0.48, 0.38, minf(bw, bd) * 0.48), TEX_OAK, 0.85, 0.88)
			crate.position = Vector3(0.0, 0.54, 0.0)
			b_node.add_child(crate)
		barge_nodes.append(b_node)
	handles["barge_nodes"] = barge_nodes

	# 2. Live Roaming Inquisitor Tax-Wagon Escort (3D armored carriage)
	var route: Array[Vector2] = GhentMapData.get_tax_wagon_route()
	var start_pt: Vector2 = route[0] if not route.is_empty() else Vector2(1800.0, 1520.0)
	var wagon := Node3D.new()
	wagon.name = "InquisitorTaxWagon3D"
	wagon.position = to_3d(start_pt, 0.0)
	root.add_child(wagon)
	var bed := HD2DLib.make_textured_box(Vector3(1.55, 0.32, 2.35), TEX_TIMBER, 0.80, 0.86)
	bed.position = Vector3(0.0, 0.44, 0.0)
	wagon.add_child(bed)
	var cab := HD2DLib.make_textured_box(Vector3(1.38, 1.05, 1.85), TEX_STONE, 0.75, 0.82, Color(0.32, 0.24, 0.28))
	cab.position = Vector3(0.0, 1.10, -0.08)
	wagon.add_child(cab)
	var roof_c := HD2DLib.make_color_box(Vector3(1.48, 0.16, 1.98), Color(0.56, 0.14, 0.16), 0.74)
	roof_c.position = Vector3(0.0, 1.68, -0.08)
	wagon.add_child(roof_c)
	for wx: float in [-0.82, 0.82]:
		for wz: float in [-0.72, 0.72]:
			var wheel := HD2DLib.make_textured_cylinder(0.34, 0.34, 0.14, TEX_TIMBER, 0.85, 0.88)
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(wx, 0.34, wz)
			wagon.add_child(wheel)
	handles["tax_wagon_node"] = wagon
