class_name HD2DBrugesCanalBasin
extends RefCounted

## Handcrafted, Watertight 3D HD-2D Architecture for the Bruges–Port Canal Basin (C1).
## Replaces the coarse 108px OctoTerrace grid across Rect2(720, 2160, 1600, 360) with
## solid ashlar-stone quay embankments, continuous -0.78m canal water, solid dark-peat
## seabed (zero grey voids), two arched stone bridges with full masonry piers, and the
## flush-level Bruges South Gate Oak River Barge Wharf.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const Drawbridge3D := preload("res://scripts/hd2d/HD2DFlemishDrawbridge.gd")

const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_GRASS := "res://assets/hd2d/textures/tex_fen_moss.png"

const SEABED_Y := -1.48
const WATER_Y := -0.78
const NORTH_BANK_Y := 0.40
const SOUTH_BANK_Y := 0.00

const CANAL_Y0 := 2236.0
const CANAL_Y1 := 2396.0


static func _px_to_m(v: float) -> float:
	return v / Atlas.CANONICAL_PX_PER_M


static func _add_solid_rect_box(
	parent: Node3D,
	r2d: Rect2,
	y_bot: float,
	y_top: float,
	tex: String,
	uv_dens: float = 0.65,
	rough: float = 0.90,
	tint: Color = Color.WHITE,
	shadow: bool = true
) -> MeshInstance3D:
	var h: float = maxf(0.06, y_top - y_bot)
	var sz := Vector3(_px_to_m(r2d.size.x), h, _px_to_m(r2d.size.y))
	var mi := HD2DLib.make_textured_box(sz, tex, uv_dens, rough, tint)
	mi.position = Atlas.global_2d_to_3d(r2d.get_center(), y_bot + h * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _add_bank_block(parent: Node3D, r2d: Rect2, top_y: float, add_north_curb: bool, add_south_curb: bool) -> void:
	# 1. Solid ashlar stone retaining wall descending from (top_y - 0.14) all the way to SEABED_Y
	_add_solid_rect_box(parent, r2d, SEABED_Y, top_y - 0.12, TEX_STONE, 0.72, 0.92, Color(0.84, 0.85, 0.88), true)
	# 2. Lush turf top slab sitting cleanly flush at top_y
	var turf_r := r2d.grow_individual(-2.0, -2.0, -2.0, -2.0)
	_add_solid_rect_box(parent, turf_r, top_y - 0.14, top_y, TEX_GRASS, 0.52, 0.94, Color(0.56, 0.74, 0.46), false)
	# 3. Carved stone quay coping rim along the canal face
	if add_south_curb:
		var curb_s := Rect2(r2d.position.x, r2d.end.y - 12.0, r2d.size.x, 12.0)
		_add_solid_rect_box(parent, curb_s, top_y - 0.12, top_y + 0.04, TEX_STONE, 0.82, 0.88, Color(0.92, 0.92, 0.90), true)
	if add_north_curb:
		var curb_n := Rect2(r2d.position.x, r2d.position.y, r2d.size.x, 12.0)
		_add_solid_rect_box(parent, curb_n, top_y - 0.12, top_y + 0.04, TEX_STONE, 0.82, 0.88, Color(0.92, 0.92, 0.90), true)


static func _add_water_slab(parent: Node3D, r2d: Rect2, wy: float) -> void:
	var wp := HD2DLib.make_water_plane(
		Vector2(_px_to_m(r2d.size.x), _px_to_m(r2d.size.y)),
		Color(0.08, 0.22, 0.34),
		Color(0.18, 0.40, 0.54),
		Color(0.78, 0.88, 0.92)
	)
	wp.position = Atlas.global_2d_to_3d(r2d.get_center(), wy)
	parent.add_child(wp)


static func _add_bridge_lantern(parent: Node3D, g2d: Vector2, base_y: float) -> void:
	var p3 := Atlas.global_2d_to_3d(g2d, base_y)
	var post := HD2DLib.make_color_box(Vector3(0.12, 1.35, 0.12), Color(0.18, 0.19, 0.22), 0.55, Color.BLACK, 0.0, 0.65)
	post.position = p3 + Vector3(0.0, 0.68, 0.0)
	parent.add_child(post)
	var lant := HD2DLib.make_color_box(Vector3(0.20, 0.26, 0.20), Color(0.98, 0.80, 0.36), 0.30, Color(1.0, 0.74, 0.28), 1.45)
	lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lant.position = p3 + Vector3(0.0, 1.42, 0.0)
	parent.add_child(lant)


static func _build_ramped_stone_bridge(
	parent: Node3D,
	x0: float,
	x1: float,
	y0: float,
	y1: float,
	h_north: float,
	h_south: float,
	west_parapet_y0: float
) -> void:
	var w_px: float = x1 - x0
	var segs: int = 8
	var dy: float = (y1 - y0) / float(segs)

	for i in range(segs):
		var sy0: float = y0 + float(i) * dy
		var sy1: float = sy0 + dy
		var mid_t: float = (float(i) + 0.5) / float(segs)
		var deck_y: float = lerpf(h_north, h_south, mid_t)
		var seg_r := Rect2(x0, sy0 - 1.0, w_px, dy + 2.0)
		_add_solid_rect_box(parent, seg_r, deck_y - 0.32, deck_y, TEX_COBBLE, 0.62, 0.88, Color(0.92, 0.92, 0.90), true)

		# East parapet runs full bridge length
		var ep_r := Rect2(x1 - 10.0, sy0, 10.0, dy + 1.0)
		_add_solid_rect_box(parent, ep_r, deck_y, deck_y + 0.44, TEX_STONE, 0.82, 0.88, Color(0.88, 0.88, 0.86), true)

		# West parapet leaves a clean open entrance to the Bruges River Barge Wharf when sy0 < west_parapet_y0
		if sy1 > west_parapet_y0:
			var wp_y0: float = maxf(sy0, west_parapet_y0)
			var wp_r := Rect2(x0, wp_y0, 10.0, maxf(4.0, sy1 - wp_y0 + 1.0))
			_add_solid_rect_box(parent, wp_r, deck_y, deck_y + 0.44, TEX_STONE, 0.82, 0.88, Color(0.88, 0.88, 0.86), true)

	# Solid stone bridge piers/abutments descending into the canal seabed (zero floating undersides!)
	for py: float in [CANAL_Y0 + 14.0, CANAL_Y1 - 14.0]:
		var pier_r := Rect2(x0 - 4.0, py - 14.0, w_px + 8.0, 28.0)
		var pt: float = clampf((py - y0) / maxf(1.0, y1 - y0), 0.0, 1.0)
		var pier_top: float = lerpf(h_north, h_south, pt) - 0.24
		_add_solid_rect_box(parent, pier_r, SEABED_Y, pier_top, TEX_STONE, 0.75, 0.92, Color(0.76, 0.78, 0.80), true)


static func build(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "HD2DBrugesCanalBasin"
	parent.add_child(root)

	# 1. Watertight dark-peat canal seabed spanning C1 + seams into C2 & Port Harbor (zero grey void!)
	var c1_seabed := Rect2(640.0, 2140.0, 1780.0, 420.0)
	var seabed_m := HD2DLib.make_color_box(
		Vector3(_px_to_m(c1_seabed.size.x), 0.30, _px_to_m(c1_seabed.size.y)),
		Color(0.08, 0.11, 0.14),
		0.98
	)
	seabed_m.position = Atlas.global_2d_to_3d(c1_seabed.get_center(), SEABED_Y - 0.15)
	seabed_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(seabed_m)

	# Extra dark-peat seabed under C2 canal so C2's recessed canal never shows grey void either
	for c2_bed: Rect2 in [
		Rect2(2300.0, 2210.0, 840.0, 210.0),
		Rect2(2890.0, 2380.0, 240.0, 1220.0),
	]:
		var b2 := HD2DLib.make_color_box(
			Vector3(_px_to_m(c2_bed.size.x), 0.30, _px_to_m(c2_bed.size.y)),
			Color(0.08, 0.11, 0.14),
			0.98
		)
		b2.position = Atlas.global_2d_to_3d(c2_bed.get_center(), SEABED_Y - 0.15)
		b2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(b2)

	# 2. Continuous Animated Canal Water at unified WATER_Y (-0.78m)
	#    Main C1 canal + Kraanrei Watergate mouth + Port of Bruges Harbor mouth (starts at x=720 flush with NorthSeaPlane_2, ends at x=2320 flush with ConnectorWater_C2)
	_add_water_slab(root, Rect2(720.0, CANAL_Y0 - 4.0, 1600.0, (CANAL_Y1 - CANAL_Y0) + 8.0), WATER_Y)
	_add_water_slab(root, Rect2(916.0, 2148.0, 104.0, CANAL_Y0 - 2144.0), WATER_Y)
	_add_water_slab(root, Rect2(720.0, CANAL_Y1 - 4.0, 208.0, 2536.0 - CANAL_Y1), WATER_Y)

	# 3. Solid Stone-Walled North Bank Dike (separates Bruges South Moat from C1 Grand Canal, top = +0.40m)
	#    Split cleanly at Kraanrei Watergate, Oak River Barge Wharf (1196..1392), and South Gate Bridge (1392..1488)
	_add_bank_block(root, Rect2(720.0, 2158.0, 200.0, CANAL_Y0 - 2158.0), NORTH_BANK_Y, true, true)
	_add_bank_block(root, Rect2(1016.0, 2158.0, 180.0, CANAL_Y0 - 2158.0), NORTH_BANK_Y, true, true)
	_add_solid_rect_box(root, Rect2(1392.0, 2158.0, 96.0, CANAL_Y0 - 2158.0), SEABED_Y, 0.06, TEX_STONE, 0.72, 0.92, Color(0.84, 0.85, 0.88), true)
	_add_bank_block(root, Rect2(1488.0, 2158.0, 872.0, CANAL_Y0 - 2158.0), NORTH_BANK_Y, true, true)

	# 4. Solid Stone-Walled South Bank (Port of Bruges side, top = 0.00m)
	#    Split cleanly around South Gate Bridge (1392..1488) and Port East Cobble Apron (2186..2360)
	_add_bank_block(root, Rect2(924.0, CANAL_Y1, 468.0, 2528.0 - CANAL_Y1), SOUTH_BANK_Y, true, false)
	_add_solid_rect_box(root, Rect2(1392.0, CANAL_Y1, 96.0, 2528.0 - CANAL_Y1), SEABED_Y, -0.34, TEX_STONE, 0.72, 0.92, Color(0.84, 0.85, 0.88), true)
	_add_bank_block(root, Rect2(1488.0, CANAL_Y1, 698.0, 2528.0 - CANAL_Y1), SOUTH_BANK_Y, true, false)

	# 5. Bruges South Gate Approach Ramps + Lifting Flemish Drawbridge ("Ophaalbrug") over the canal
	_build_ramped_stone_bridge(root, 1392.0, 1488.0, 2162.0, CANAL_Y0, NORTH_BANK_Y + 0.08, NORTH_BANK_Y + 0.02, CANAL_Y0)
	_build_ramped_stone_bridge(root, 1392.0, 1488.0, CANAL_Y1, 2524.0, SOUTH_BANK_Y + 0.14, SOUTH_BANK_Y, CANAL_Y1)
	var db_south := Drawbridge3D.build(root, Vector2(1440.0, (CANAL_Y0 + CANAL_Y1) * 0.5), CANAL_Y1 - CANAL_Y0, 96.0, 0.24, WATER_Y, false)
	db_south.name = "FlemishDrawbridge_SouthGate"
	_add_bridge_lantern(root, Vector2(1484.0, 2236.0), 0.34)
	_add_bridge_lantern(root, Vector2(1396.0, 2396.0), 0.14)
	_add_bridge_lantern(root, Vector2(1484.0, 2396.0), 0.14)

	# 6. Handcrafted Bruges South Gate Oak River Barge Wharf (x = 1196..1392, y = 2158..2236)
	#    Stone retaining wall below + oak plank deck flush at +0.40m (= NORTH_BANK_Y) with zero overlapping turf
	var wharf_r := Rect2(1196.0, 2158.0, 196.0, CANAL_Y0 - 2158.0)
	_add_solid_rect_box(root, wharf_r, SEABED_Y, NORTH_BANK_Y - 0.18, TEX_STONE, 0.72, 0.92, Color(0.84, 0.85, 0.88), true)
	_add_solid_rect_box(root, wharf_r, NORTH_BANK_Y - 0.18, NORTH_BANK_Y, TEX_OAK, 0.80, 0.86, Color(0.90, 0.82, 0.72), true)
	# Timber canal fender beam along the wharf front edge
	var fender_r := Rect2(1196.0, 2232.0, 196.0, 8.0)
	_add_solid_rect_box(root, fender_r, NORTH_BANK_Y - 0.28, NORTH_BANK_Y + 0.06, TEX_TIMBER, 0.85, 0.88, Color.WHITE, true)
	# 4 solid oak pilings driven from the wharf edge straight into the seabed
	for px: float in [1206.0, 1264.0, 1324.0, 1384.0]:
		var pile := HD2DLib.make_textured_box(Vector3(0.24, NORTH_BANK_Y - SEABED_Y + 0.26, 0.24), TEX_TIMBER, 0.85, 0.88)
		pile.position = Atlas.global_2d_to_3d(Vector2(px, 2236.0), (NORTH_BANK_Y + 0.18 + SEABED_Y) * 0.5)
		root.add_child(pile)
	# Decorative trade crate & barrel on the far west corner of the wharf (clear of the walkway)
	var crate := HD2DLib.make_textured_box(Vector3(0.58, 0.54, 0.58), TEX_OAK, 0.88, 0.86, Color(0.84, 0.68, 0.48))
	crate.position = Atlas.global_2d_to_3d(Vector2(1224.0, 2188.0), NORTH_BANK_Y + 0.27)
	root.add_child(crate)

	# 7. Port East Stone Bridge & Towpath Apron (x = 2186..2320, connects Port NE Gate -> C2 Road)
	#    Stone retaining wall + cobble road apron on South Bank (y = 2396..2528, top = +0.05m)
	var east_apron_r := Rect2(2186.0, 2396.0, 174.0, 132.0)
	_add_solid_rect_box(root, east_apron_r, SEABED_Y, SOUTH_BANK_Y - 0.10, TEX_STONE, 0.72, 0.92, Color(0.84, 0.85, 0.88), true)
	_add_solid_rect_box(root, east_apron_r, SOUTH_BANK_Y - 0.10, SOUTH_BANK_Y + 0.05, TEX_COBBLE, 0.60, 0.88, Color(0.90, 0.90, 0.88), false)
	# Lifting Flemish Drawbridge carrying C1 East road across the canal (opens cleanly for river barges)
	var db_east := Drawbridge3D.build(root, Vector2(2253.0, (CANAL_Y0 + CANAL_Y1) * 0.5), CANAL_Y1 - CANAL_Y0, 128.0, 0.22, WATER_Y, false)
	db_east.name = "FlemishDrawbridge_PortEast"
	_add_bridge_lantern(root, Vector2(2192.0, 2400.0), 0.06)
	_add_bridge_lantern(root, Vector2(2314.0, 2400.0), 0.06)

	return root
