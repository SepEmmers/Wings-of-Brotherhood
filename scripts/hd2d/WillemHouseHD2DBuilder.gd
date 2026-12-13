extends RefCounted

## Procedural 3D diorama builder for Uncle Willem & Clara's Cottage (`house`).
## Converts the 4-room Bruges cottage interior into a candlelit Octopath-style
## HD-2D cutaway miniature with weathered oak planks, cloth rugs, cutaway
## plaster-and-timber walls, glowing north moonlight windows, hearth, and furniture.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const PX_PER_M := 48.0
const ORIGIN_2D := Vector2(640.0, 351.0)

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PLASTER := "res://assets/hd2d/textures/tex_plaster_timber.png"
const TEX_BRICK := "res://assets/hd2d/textures/tex_flemish_brick.png"
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"


static func ground_y_at(_p2d: Vector2) -> float:
	return 0.0


static func to_3d(p2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - ORIGIN_2D.x) / PX_PER_M, y, (p2d.y - ORIGIN_2D.y) / PX_PER_M)


static func _configure_dark_interior_env(env_pack: Dictionary, ambient_col: Color) -> void:
	var env: Environment = env_pack.get("env")
	if env == null:
		return
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.015, 0.024)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_col
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.02, 0.02, 0.03)


static func _add_dark_surround_skirt(parent: Node3D, outer_rect_2d: Rect2, margin_px: float = 2200.0) -> void:
	var col := Color(0.02, 0.02, 0.03)
	var x0: float = outer_rect_2d.position.x
	var y0: float = outer_rect_2d.position.y
	var x1: float = outer_rect_2d.end.x
	var y1: float = outer_rect_2d.end.y
	var total_w: float = outer_rect_2d.size.x + margin_px * 2.0
	var aprons: Array[Rect2] = [
		Rect2(x0 - margin_px, y0 - margin_px, total_w, margin_px),
		Rect2(x0 - margin_px, y1, total_w, margin_px),
		Rect2(x0 - margin_px, y0, margin_px, outer_rect_2d.size.y),
		Rect2(x1, y0, margin_px, outer_rect_2d.size.y),
	]
	for idx in range(aprons.size()):
		var m: MeshInstance3D = _add_color_rect(parent, aprons[idx], -1.48, 1.44, col, 0.98)
		m.name = "InteriorDarkSkirt_%d" % idx
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build_diorama(root: Node3D, _region_ref, _assets_ref) -> Dictionary:
	var handles: Dictionary = {}
	var env_pack: Dictionary = HD2DLib.setup_diorama_environment(
		root,
		Color(0.02, 0.02, 0.03),
		Color(0.03, 0.03, 0.05),
		Color(0.02, 0.02, 0.03),
		0.42,
		Color(0.84, 0.88, 1.0),
		0.006
	)
	_configure_dark_interior_env(env_pack, Color(0.15, 0.15, 0.21))
	handles["env_pack"] = env_pack

	_build_plinth_and_floor(root, handles)
	_build_cutaway_walls(root, handles)
	_build_hearth_and_furniture(root, handles)
	return handles


static func _add_box_at_rect(
	parent: Node3D,
	rect: Rect2,
	y_bot: float,
	height: float,
	tex_path: String,
	uv_dens: float = 0.65,
	tint: Color = Color.WHITE
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_textured_box(Vector3(w, height, d), tex_path, uv_dens, 0.88, tint)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _add_color_rect(
	parent: Node3D,
	rect: Rect2,
	y_bot: float,
	height: float,
	col: Color,
	rough: float = 0.85,
	emit_col: Color = Color.BLACK,
	emit_energy: float = 0.0
) -> MeshInstance3D:
	var w: float = rect.size.x / PX_PER_M
	var d: float = rect.size.y / PX_PER_M
	var m := HD2DLib.make_color_box(Vector3(w, height, d), col, rough, emit_col, emit_energy, 0.04)
	m.position = to_3d(rect.get_center(), y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _build_plinth_and_floor(root: Node3D, handles: Dictionary) -> void:
	# Thick dark charcoal diorama plinth + opaque surround skirt under the cottage footprint
	var plinth_r := Rect2(314, 120, 652, 468)
	var plinth := _add_color_rect(root, plinth_r, -1.48, 1.44, Color(0.02, 0.02, 0.03), 0.98)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_dark_surround_skirt(root, plinth_r, 2200.0)
	_add_box_at_rect(root, Rect2(326, 132, 628, 444), -0.06, 0.06, TEX_STONE, 0.65, Color(0.32, 0.30, 0.34))

	# Warm weathered oak plank floor
	_add_box_at_rect(root, Rect2(346, 148, 588, 406), -0.10, 0.10, TEX_OAK, 0.72, Color(0.96, 0.90, 0.82))

	# Bedroom doorway threshold strips
	for dr: Vector2 in [Vector2(444, 332), Vector2(640, 332), Vector2(838, 332)]:
		_add_box_at_rect(root, Rect2(dr - Vector2(22, 5), Vector2(44, 10)), 0.0, 0.015, TEX_TIMBER, 0.85, Color(0.88, 0.80, 0.68))

	# Ultra-flush colored cloth bedroom rugs & main supper rug + runners (below y_lift = 0.034)
	_add_color_rect(root, Rect2(394, 240, 92, 52), 0.002, 0.012, Color(0.24, 0.32, 0.36), 0.92)
	_add_color_rect(root, Rect2(588, 240, 96, 52), 0.002, 0.012, Color(0.36, 0.28, 0.40), 0.92)
	_add_color_rect(root, Rect2(786, 240, 100, 52), 0.002, 0.012, Color(0.26, 0.36, 0.28), 0.92)

	# Main supper rug with woven gold border (non-overlapping border strips above rug)
	_add_color_rect(root, Rect2(552, 412, 176, 98), 0.002, 0.012, Color(0.42, 0.18, 0.18), 0.92)
	_add_color_rect(root, Rect2(556, 416, 168, 4), 0.014, 0.006, Color(0.76, 0.60, 0.34), 0.84)
	_add_color_rect(root, Rect2(556, 502, 168, 4), 0.014, 0.006, Color(0.76, 0.60, 0.34), 0.84)
	_add_color_rect(root, Rect2(556, 420, 4, 82), 0.014, 0.006, Color(0.76, 0.60, 0.34), 0.84)
	_add_color_rect(root, Rect2(720, 420, 4, 82), 0.014, 0.006, Color(0.76, 0.60, 0.34), 0.84)

	# Runner strips
	_add_color_rect(root, Rect2(616, 336, 48, 76), 0.002, 0.012, Color(0.42, 0.18, 0.18), 0.92)
	_add_color_rect(root, Rect2(616, 510, 48, 30), 0.002, 0.012, Color(0.42, 0.18, 0.18), 0.92)

	# Carved oak front threshold sill (x=616..664, y=540..554)
	_add_box_at_rect(root, Rect2(616, 540, 48, 14), 0.0, 0.06, TEX_TIMBER, 0.85, Color(0.95, 0.82, 0.62))

	# Cool moonlight dawn floor draft plane at front doorway
	var draft_plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(56.0 / PX_PER_M, 64.0 / PX_PER_M)
	draft_plane.mesh = pm
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.54, 0.74, 0.98, 0.24)
	dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	draft_plane.material_override = dmat
	draft_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draft_plane.position = to_3d(Vector2(640.0, 522.0), 0.025)
	draft_plane.visible = false
	root.add_child(draft_plane)
	handles["dawn_draft_floor"] = draft_plane


static func _build_wall_with_cap(parent: Node3D, rect: Rect2, height: float, cap_h: float = 0.09, cutaway_dir: Vector2 = Vector2.ZERO) -> void:
	var wm := _add_box_at_rect(parent, rect, 0.0, height, TEX_PLASTER, 0.65)
	var cap := _add_box_at_rect(parent, rect, height, cap_h, TEX_TIMBER, 0.78, Color(0.76, 0.68, 0.58))
	if cutaway_dir.length_squared() > 0.01:
		HD2DLib.tag_cutaway_wall(wm, cutaway_dir)
		HD2DLib.tag_cutaway_wall(cap, cutaway_dir)


static func _add_north_moonlight_window(parent: Node3D, x2d: float, y_wall_inner: float, win_sz: Vector2, handles_list: Array) -> void:
	var wall_pos := to_3d(Vector2(x2d, y_wall_inner), 1.48)
	var frame := HD2DLib.make_color_box(Vector3(win_sz.x + 0.16, win_sz.y + 0.16, 0.04), Color(0.18, 0.12, 0.08), 0.86)
	frame.position = wall_pos + Vector3(0.0, 0.0, 0.020)
	parent.add_child(frame)

	# Pane sits proud of frame; vertical & horizontal mullions occupy distinct Z depths
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.28, 0.42, 0.66)
	glass_mat.roughness = 0.25
	glass_mat.metallic = 0.06
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(0.46, 0.66, 0.98)
	glass_mat.emission_energy_multiplier = 1.45

	var glass := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(win_sz.x, win_sz.y, 0.028)
	glass.mesh = bm
	glass.material_override = glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = wall_pos + Vector3(0.0, 0.0, 0.056)
	parent.add_child(glass)
	handles_list.append(glass_mat)

	var v_bar := HD2DLib.make_color_box(Vector3(0.05, win_sz.y + 0.04, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	v_bar.position = wall_pos + Vector3(0.0, 0.0, 0.082)
	parent.add_child(v_bar)
	var h_bar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.04, 0.05, 0.022), Color(0.16, 0.10, 0.07), 0.86)
	h_bar.position = wall_pos + Vector3(0.0, 0.0, 0.106)
	parent.add_child(h_bar)


static func _build_cutaway_walls(root: Node3D, handles: Dictionary) -> void:
	# Full-height (2.6m) North, West, East outer plaster-and-timber walls (non-overlapping corners + 360 orbit lowering)
	_build_wall_with_cap(root, Rect2(314, 120, 652, 34), 2.6, 0.12, Vector2(0, -1))
	_build_wall_with_cap(root, Rect2(314, 154, 34, 400), 2.6, 0.12, Vector2(-1, 0))
	_build_wall_with_cap(root, Rect2(932, 154, 34, 400), 2.6, 0.12, Vector2(1, 0))

	# Two glowing moonlight leaded windows in the north wall + cool moonlight shafts
	var win_mats: Array = []
	_add_north_moonlight_window(root, 434.0, 154.0, Vector2(0.76, 0.88), win_mats)
	_add_north_moonlight_window(root, 836.0, 154.0, Vector2(0.76, 0.88), win_mats)
	root.add_child(HD2DLib.make_god_ray_beam(to_3d(Vector2(434.0, 210.0), 1.35), 2.9, 0.62, Color(0.64, 0.78, 1.0, 0.07)))
	root.add_child(HD2DLib.make_god_ray_beam(to_3d(Vector2(836.0, 210.0), 1.35), 2.9, 0.62, Color(0.64, 0.78, 1.0, 0.07)))
	handles["north_window_mats"] = win_mats

	# Low cutaway (0.42m tall) South front wall leaving doorway (x=616..664) open
	_build_wall_with_cap(root, Rect2(314, 554, 302, 34), 0.42, 0.07)
	_build_wall_with_cap(root, Rect2(664, 554, 302, 34), 0.42, 0.07)

	# Mid-height (1.45m tall) interior partition dividers (disjoint at T-junctions)
	var partitions: Array[Rect2] = [
		Rect2(348, 322, 70, 22),
		Rect2(470, 322, 142, 22),
		Rect2(668, 322, 142, 22),
		Rect2(866, 322, 66, 22),
		Rect2(524, 154, 18, 168),
		Rect2(728, 154, 18, 168),
	]
	for pw: Rect2 in partitions:
		_build_wall_with_cap(root, pw, 1.45, 0.08)


static func _build_hearth_and_furniture(root: Node3D, handles: Dictionary) -> void:
	# West stone/brick hearth (352, 376, 64, 96) with 3.2m chimney shaft (disjoint back & cheeks)
	var hearth_rect := Rect2(352, 376, 64, 96)
	_add_box_at_rect(root, hearth_rect, 0.0, 0.22, TEX_STONE, 0.80, Color(0.84, 0.82, 0.86))
	_add_box_at_rect(root, Rect2(352, 396, 36, 56), 0.22, 1.30, TEX_STONE, 0.78)
	_add_box_at_rect(root, Rect2(352, 376, 60, 20), 0.22, 1.30, TEX_BRICK, 0.75)
	_add_box_at_rect(root, Rect2(352, 452, 60, 20), 0.22, 1.30, TEX_BRICK, 0.75)
	# Chimney hood & shaft rising to 3.2m
	_add_box_at_rect(root, Rect2(352, 384, 54, 80), 1.62, 0.40, TEX_BRICK, 0.75)
	_add_box_at_rect(root, Rect2(354, 396, 38, 56), 2.02, 1.18, TEX_BRICK, 0.75)
	# Dark timber mantel shelf
	_add_box_at_rect(root, Rect2(350, 372, 68, 104), 1.52, 0.10, TEX_TIMBER, 0.85)
	# Firebox ash bed, charred logs, glowing ember bulb & particles
	_add_color_rect(root, Rect2(384, 398, 24, 52), 0.22, 0.06, Color(0.14, 0.12, 0.12), 0.95)
	var log1 := HD2DLib.make_textured_cylinder(0.08, 0.09, 0.68, TEX_TIMBER, 0.90, 0.92)
	log1.rotation_degrees = Vector3(90.0, 14.0, 0.0)
	log1.position = to_3d(Vector2(394, 424), 0.34)
	root.add_child(log1)

	var hearth_coal_bed := HD2DLib.make_color_box(Vector3(0.36, 0.08, 0.72), Color(0.85, 0.28, 0.08), 0.55, Color(1.0, 0.44, 0.10), 2.4)
	hearth_coal_bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hearth_coal_bed.position = to_3d(Vector2(395, 424), 0.27)
	hearth_coal_bed.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.16, 0.0), 0.70, Color(1.0, 0.56, 0.16), 0.26))
	root.add_child(hearth_coal_bed)
	handles["hearth_bulb"] = hearth_coal_bed
	handles["hearth_light_pos"] = to_3d(Vector2(416, 424), 0.95)

	var embers := HD2DLib.make_ember_particles(Vector3(0.22, 0.18, 0.34), 28)
	embers.position = to_3d(Vector2(394, 424), 0.45)
	root.add_child(embers)
	handles["hearth_embers"] = embers

	# 3D Oak supper table (584, 424, 112, 64) + bread loaf + candle
	_add_box_at_rect(root, Rect2(584, 424, 112, 64), 0.68, 0.10, TEX_OAK, 0.82, Color(0.92, 0.82, 0.68))
	for lx: float in [592.0, 688.0]:
		for ly: float in [432.0, 480.0]:
			_add_box_at_rect(root, Rect2(lx - 4, ly - 4, 8, 8), 0.0, 0.68, TEX_TIMBER, 0.90)

	# Bread loaf & wooden trencher on supper table
	var loaf := HD2DLib.make_color_box(Vector3(0.36, 0.14, 0.22), Color(0.74, 0.48, 0.24), 0.82)
	loaf.position = to_3d(Vector2(624, 456), 0.85)
	root.add_child(loaf)
	# Candle & tiny tapered golden flame sliver + soft halo (no sphere orb)
	var candle := HD2DLib.make_color_box(Vector3(0.08, 0.20, 0.08), Color(0.92, 0.88, 0.74), 0.70)
	candle.position = to_3d(Vector2(658, 452), 0.88)
	root.add_child(candle)
	var candle_flame := HD2DLib.make_color_box(Vector3(0.032, 0.085, 0.032), Color(1.0, 0.88, 0.50), 0.25, Color(1.0, 0.78, 0.32), 2.6)
	candle_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	candle_flame.position = to_3d(Vector2(658, 452), 1.02)
	candle_flame.add_child(HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.02, 0.0), 0.26, Color(1.0, 0.78, 0.34), 0.22))
	root.add_child(candle_flame)
	handles["table_candle_bulb"] = candle_flame
	handles["table_candle_pos"] = to_3d(Vector2(658, 452), 1.20)

	# 3 Straw Pallet Beds: Willem (368,168), Clara (598,168), Boy (796,168)
	_build_straw_bed(root, Rect2(368, 168, 80, 56), Color(0.32, 0.42, 0.46))
	_build_straw_bed(root, Rect2(598, 168, 80, 56), Color(0.46, 0.34, 0.48))
	_build_straw_bed(root, Rect2(796, 168, 80, 56), Color(0.34, 0.44, 0.34))

	# Boy's sleeping blanket lump + cover (visible when region.boy_sleeping_in_bed)
	var sleep_cover := _add_color_rect(root, Rect2(806, 174, 60, 44), 0.30, 0.24, Color(0.30, 0.40, 0.30), 0.90)
	sleep_cover.visible = false
	handles["boy_bed_sleep_cover"] = sleep_cover

	# Chest (468, 176, 36, 28) in Willem's bedroom
	_add_box_at_rect(root, Rect2(468, 176, 36, 28), 0.0, 0.42, TEX_TIMBER, 0.88, Color(0.84, 0.72, 0.56))
	_add_color_rect(root, Rect2(482, 200, 8, 6), 0.22, 0.14, Color(0.82, 0.66, 0.28), 0.45)

	# Rope coil (552, 176, 28, 28) in Clara's bedroom
	var coil := HD2DLib.make_textured_cylinder(0.24, 0.28, 0.24, TEX_OAK, 1.2, 0.92)
	coil.position = to_3d(Vector2(566, 190), 0.12)
	root.add_child(coil)


static func _build_straw_bed(parent: Node3D, rect: Rect2, blanket_col: Color) -> void:
	# Timber frame + straw mattress + pillow + folded blanket
	_add_box_at_rect(parent, rect, 0.0, 0.20, TEX_TIMBER, 0.85, Color(0.76, 0.64, 0.50))
	var straw_rect := Rect2(rect.position + Vector2(4, 4), rect.size - Vector2(8, 8))
	_add_color_rect(parent, straw_rect, 0.20, 0.14, Color(0.78, 0.68, 0.38), 0.95)
	var pillow_rect := Rect2(rect.position + Vector2(rect.size.x - 24, 8), Vector2(18, rect.size.y - 16))
	_add_color_rect(parent, pillow_rect, 0.34, 0.10, Color(0.88, 0.85, 0.78), 0.90)
	var blank_rect := Rect2(rect.position + Vector2(5, 5), Vector2(rect.size.x - 28, rect.size.y - 10))
	_add_color_rect(parent, blank_rect, 0.34, 0.06, blanket_col, 0.92)
