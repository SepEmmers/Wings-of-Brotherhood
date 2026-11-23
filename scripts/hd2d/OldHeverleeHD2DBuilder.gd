extends RefCounted

## Procedural 3D diorama builder for Haunted Old Heverlee Woods (`old_heverlee`).
## Converts the 2200x1500 woodland, Zoet Water Creek, West stepping ford,
## East rope grapple posts, Parents' Ambush Glade, Inquisitor Scout Ridge,
## Dry Bramble Shrine entrance, and SE Overlook Campfire into an Octopath-style HD-2D diorama.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const MapData := preload("res://scripts/regions/OldHeverleeMapData.gd")

const PX_PER_M := 36.0
const ORIGIN_2D := Vector2(1100.0, 750.0)
const WATER_Y := -0.78

const CREEK_RECT := Rect2(-1400.0, 756.0, 5000.0, 84.0)

const TEX_MOSS := "res://assets/hd2d/textures/tex_fen_moss.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_DIRT := "res://assets/hd2d/textures/tex_fen_dirt.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PINE_NEEDLES := "res://assets/hd2d/textures/tex_pine_needles.png"
const TEX_HORIZON := "res://assets/hd2d/textures/tex_horizon_treeline.png"


static func ground_y_at(p2d: Vector2) -> float:
	for fs: Rect2 in MapData.get_ford_stones():
		if fs.has_point(p2d):
			return 0.04
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func build_diorama(root: Node3D, _region_ref, assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		root,
		Color(0.14, 0.19, 0.28),
		Color(0.36, 0.40, 0.48),
		Color(0.24, 0.28, 0.34),
		0.84,
		Color(0.94, 0.92, 0.86),
		0.0028
	)

	_build_terrain_and_creek(root)
	_build_trails_and_ford(root)
	_build_landmarks_and_foliage(root, assets_ref, handles)
	return handles


static func _add_ground_slab(parent: Node3D, rect: Rect2, y_top: float, thickness: float, tex_path: String, uv_dens: float = 0.55, tint: Color = Color.WHITE) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, thickness, d), tex_path, uv_dens, 0.90)
	if tint != Color.WHITE and m.material_override is StandardMaterial3D:
		var mat := (m.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = tint
		m.material_override = mat
	m.position = to_3d(rect.get_center(), y_top - thickness * 0.5)
	parent.add_child(m)
	return m


static func _build_terrain_and_creek(root: Node3D) -> void:
	# Sunken Zoet Water Creek peat bed + animated water plane
	_add_ground_slab(root, Rect2(-1600.0, 744.0, 5400.0, 108.0), -1.55, 0.40, TEX_PEAT, 0.48, Color(0.34, 0.38, 0.40))
	var water := HD2DLib.make_water_plane(
		Vector2(CREEK_RECT.size.x / PX_PER_M, CREEK_RECT.size.y / PX_PER_M),
		Color(0.05, 0.14, 0.22),
		Color(0.14, 0.28, 0.40),
		Color(0.38, 0.58, 0.68)
	)
	water.position = to_3d(CREEK_RECT.get_center(), WATER_Y)
	root.add_child(water)

	# Expansive mossy forest terrain + ±1600px outer woodland surround
	_add_ground_slab(root, Rect2(-1600.0, -1600.0, 5400.0, 2356.0), 0.0, 1.85, TEX_PINE_NEEDLES, 0.46, Color(0.92, 0.96, 0.88))
	_add_ground_slab(root, Rect2(-1600.0, 840.0, 5400.0, 2260.0), 0.0, 1.85, TEX_PINE_NEEDLES, 0.46, Color(0.92, 0.96, 0.88))

	# Muddy creek bank curbs (leaving West Stepping Ford x=504..616 clear)
	for bank_y: float in [744.0, 838.0]:
		_add_ground_slab(root, Rect2(-1600.0, bank_y, 2104.0, 14.0), 0.012, 1.70, TEX_PEAT, 0.65, Color(0.55, 0.48, 0.40))
		_add_ground_slab(root, Rect2(616.0, bank_y, 3184.0, 14.0), 0.012, 1.70, TEX_PEAT, 0.65, Color(0.55, 0.48, 0.40))

	# 3D treeline perimeter ridges at ±55m (no 2D horizon sprite cards)
	HD2DLib.build_horizon_treeline_3d(root, 55.0, 55.0, Color(0.09, 0.15, 0.14))


static func _build_trails_and_ford(root: Node3D) -> void:
	# Flush dirt trail network (at 0.008m, below 0.022m contact shadows)
	for tr: Rect2 in MapData.get_dirt_trails():
		_add_ground_slab(root, tr, 0.008, 0.02, TEX_DIRT, 0.56)

	# 3 West stepping ford stone slabs spanning Zoet Water Creek
	for fs: Rect2 in MapData.get_ford_stones():
		_add_ground_slab(root, fs, 0.04, 0.90, TEX_STONE, 0.72, Color(0.88, 0.90, 0.92))

	# Sandstone ruin apron around Shrine doorway & SE Overlook stone ledge
	_add_ground_slab(root, Rect2(1078.0, 1020.0, 124.0, 96.0), 0.012, 0.03, TEX_STONE, 0.68, Color(0.86, 0.82, 0.72))
	_add_ground_slab(root, Rect2(1790.0, 1110.0, 150.0, 118.0), 0.012, 0.04, TEX_STONE, 0.64, Color(0.76, 0.78, 0.80))
	_add_ground_slab(root, Rect2(1856.0, 1106.0, 76.0, 48.0), 0.14, 0.18, TEX_STONE, 0.72, Color(0.82, 0.84, 0.86))


static func _build_landmarks_and_foliage(root: Node3D, assets_ref, handles: Dictionary) -> void:
	if assets_ref == null:
		return

	# 33 forest trees
	for tr: Dictionary in MapData.get_tree_positions():
		var tp := Vector2(tr["pos"])
		var is_pine := bool(tr["pine"])
		var tname := "prop_pine_tree.png" if is_pine else "prop_lime_tree.png"
		var ts := HD2DLib.make_sprite3d(assets_ref.get_tex(tname), tname, 0.068, true, 0.0, true, true, 0.52, 0.34)
		ts.flip_h = bool(tr["flip"])
		ts.position = to_3d(tp, ground_y_at(tp))
		root.add_child(ts)

	# 20 cover ferns
	for fp: Vector2 in MapData.get_cover_ferns():
		var fspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_fern_cluster.png"), "prop_fern_cluster.png", 0.048)
		fspr.position = to_3d(fp, ground_y_at(fp))
		root.add_child(fspr)

	# 5 fallen logs
	for lpos: Vector2 in [Vector2(444, 412), Vector2(660, 578), Vector2(980, 224), Vector2(1260, 646), Vector2(1420, 940)]:
		var lspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_fallen_log.png"), "prop_fallen_log.png", 0.052)
		lspr.position = to_3d(lpos, ground_y_at(lpos))
		root.add_child(lspr)

	# East Rope Grapple Posts
	for rp: Vector2 in [MapData.ROPE_POST_N, MapData.ROPE_POST_S]:
		var pspr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_winch_post.png", "prop_rigging_post.png"), "prop_winch_post.png", 0.052, true, 0.16, true, true, 0.30, 0.20)
		pspr.position = to_3d(rp, ground_y_at(rp))
		root.add_child(pspr)

	# Parents' Ambush Glade stump & shattered yew bow + subtle scorched earth disc
	var scorch := HD2DLib.make_color_box(Vector3(2.2, 0.015, 1.8), Color(0.18, 0.14, 0.11), 0.96)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scorch.position = to_3d(MapData.AMBUSH_STUMP_POS, 0.010)
	root.add_child(scorch)
	var bow_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_parents_ambush_bow.png"), "prop_parents_ambush_bow.png", 0.054, true, 0.0, true, true, 0.42, 0.28)
	bow_spr.position = to_3d(MapData.AMBUSH_STUMP_POS, 0.016)
	root.add_child(bow_spr)
	var ambush_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.AMBUSH_STUMP_POS, 0.52), 0.85, Color(0.96, 0.80, 0.30), 0.32)
	root.add_child(ambush_halo)
	handles["ambush_halo"] = ambush_halo
	for r_off: Vector2 in [Vector2(-40, 0), Vector2(45, -20), Vector2(180, 190)]:
		root.add_child(HD2DLib.make_god_ray_beam(to_3d(MapData.AMBUSH_STUMP_POS + r_off, 2.2), 3.8, 0.78, Color(0.84, 0.92, 1.0, 0.09)))

	# Scout Cipher Table
	var tbl_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_map_table.png"), "prop_map_table.png", 0.054, true, 0.0, true, true, 0.46, 0.30)
	tbl_spr.position = to_3d(MapData.CIPHER_TABLE_POS, 0.0)
	root.add_child(tbl_spr)

	# Recessed Shrine Archway (3D stone surround + archway sprite)
	var arch_ctr := MapData.SHRINE_DOOR_RECT.get_center()
	for side_x: float in [MapData.SHRINE_DOOR_RECT.position.x - 10.0, MapData.SHRINE_DOOR_RECT.end.x + 10.0]:
		var pillar := HD2DLib.make_textured_box(Vector3(0.55, 2.15, 0.85), TEX_STONE, 0.78, 0.90)
		pillar.position = to_3d(Vector2(side_x, arch_ctr.y), 1.075)
		root.add_child(pillar)
	var lintel := HD2DLib.make_textured_box(Vector3(MapData.SHRINE_DOOR_RECT.size.x / PX_PER_M + 1.25, 0.55, 0.95), TEX_STONE, 0.78, 0.90)
	lintel.position = to_3d(Vector2(arch_ctr.x, arch_ctr.y), 2.15)
	root.add_child(lintel)
	var arch_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_shrine_entrance.png"), "prop_shrine_entrance.png", 0.062, true, 0.12)
	arch_spr.position = to_3d(Vector2(arch_ctr.x, MapData.SHRINE_DOOR_RECT.end.y - 6.0), 0.0)
	root.add_child(arch_spr)

	# Toggleable Dry Bramble Thicket
	var briar_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_bramble_thicket.png"), "prop_bramble_thicket.png", 0.064, true, 0.0, true, true, 0.65, 0.36)
	briar_spr.position = to_3d(MapData.BRIAR_POS, 0.0)
	briar_spr.visible = not GameState.heverlee_briar_burned
	root.add_child(briar_spr)
	handles["briar_spr"] = briar_spr

	# SE Overlook Campfire + animated sprite + ember particles + soft halo
	var fire_y := ground_y_at(MapData.OVERLOOK_FIRE_POS)
	var fire_spr := HD2DLib.make_sprite3d(assets_ref.get_tex("prop_campfire_0.png"), "prop_campfire_0.png", 0.052, true, 0.65, true, true, 0.38, 0.26)
	fire_spr.position = to_3d(MapData.OVERLOOK_FIRE_POS, fire_y)
	root.add_child(fire_spr)
	handles["fire_spr"] = fire_spr

	var fire_halo := HD2DLib.make_soft_glow_halo(to_3d(MapData.OVERLOOK_FIRE_POS, fire_y + 0.42), 0.72, Color(1.0, 0.72, 0.28), 0.32)
	root.add_child(fire_halo)
	handles["fire_halo"] = fire_halo

	var embers := HD2DLib.make_ember_particles(Vector3(0.24, 0.16, 0.24), 24)
	embers.position = to_3d(MapData.OVERLOOK_FIRE_POS, fire_y + 0.32)
	root.add_child(embers)

	# Kestrel perched on SE overlook rock
	var kestrel_y := ground_y_at(MapData.KESTREL_ROCK_POS)
	var kestrel_spr := HD2DLib.make_sprite3d(
		assets_ref.get_tex("dragon_greyling_y5_0.png", "dragon_greyling_0.png"),
		"dragon_greyling_y5_0.png",
		0.054,
		true,
		0.0,
		true,
		true,
		0.34,
		0.22
	)
	kestrel_spr.position = to_3d(MapData.KESTREL_ROCK_POS, kestrel_y)
	kestrel_spr.visible = GameState.boy_heverlee_relic_found and not GameState.heverlee_kestrel_sent
	root.add_child(kestrel_spr)
	handles["kestrel_spr"] = kestrel_spr

	# Subtle fireflies drifting across the woodland
	var fireflies := HD2DLib.make_firefly_particles(Vector3(24.0, 1.8, 16.0), 42)
	fireflies.position = Vector3(0.0, 1.2, 0.0)
	root.add_child(fireflies)
