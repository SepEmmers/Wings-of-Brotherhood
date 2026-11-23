extends RefCounted

## Procedural 3D diorama builder for dynamic JSON dungeons (`custom_dungeon`).
## Builds room floors (styled by floor_style), sunken water chasms, cutaway
## stone walls, and 3D/Sprite3D puzzle nodes inside a replaceable `CustomDungeonWorld`
## container so `on_region_enter` can cleanly rebuild for any loaded JSON dungeon.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const DrawHelper := preload("res://scripts/regions/CustomDungeonDraw.gd")
const LogicScript := preload("res://scripts/regions/CustomDungeonLogic.gd")

const PX_PER_M := 40.0
const WATER_Y := -0.82

const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_COBBLE := "res://assets/hd2d/textures/tex_flemish_cobble.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_PEAT := "res://assets/hd2d/textures/tex_fen_peat.png"
const TEX_BASALT := "res://assets/hd2d/textures/tex_shrine_basalt.png"

const FLAT_FLOOR_TYPES: Array[String] = [
	"weight_plate", "pressure_pad", "heat_plate", "rune_tile",
	"spike_trap", "conveyor", "collapsing_floor", "teleporter",
]


static func to_3d(p2d: Vector2, origin_2d: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p2d.x - origin_2d.x) / PX_PER_M, y, (p2d.y - origin_2d.y) / PX_PER_M)


static func build_diorama(world_container: Node3D, region_ref, assets_ref, origin_2d: Vector2) -> Dictionary:
	var handles: Dictionary = {"node_visuals": {}, "env_pack": {}}
	if world_container == null or region_ref == null:
		return handles

	var tint: Color = region_ref.lighting_tint
	var dark: float = float(region_ref.darkness)
	var sun_e := lerpf(0.76, 0.44, dark)
	handles["env_pack"] = HD2DLib.setup_diorama_environment(
		world_container,
		Color(0.04, 0.04, 0.06),
		Color(0.13, 0.13, 0.18),
		Color(0.09, 0.09, 0.13),
		sun_e,
		tint.lightened(0.32),
		0.0055 + dark * 0.003
	)

	_build_rooms_and_chasms(world_container, region_ref, origin_2d)
	_build_walls(world_container, region_ref, origin_2d)
	_build_nodes(world_container, region_ref, assets_ref, origin_2d, handles)
	return handles


static func _floor_tex_and_tint(style: String) -> Array:
	match style:
		"cathedral_flag":
			return [TEX_COBBLE, Color(0.76, 0.78, 0.84)]
		"library_wood":
			return [TEX_OAK, Color(0.88, 0.78, 0.66)]
		"obsidian_shrine":
			return [TEX_STONE, Color(0.38, 0.38, 0.46)]
		_:
			return [TEX_STONE, Color(0.50, 0.50, 0.56)]


static func _add_box_at_rect(parent: Node3D, rect: Rect2, origin_2d: Vector2, y_bot: float, height: float, tex_path: String, uv_dens: float, tint: Color) -> MeshInstance3D:
	var w: float = maxf(0.08, rect.size.x / PX_PER_M)
	var d: float = maxf(0.08, rect.size.y / PX_PER_M)
	var m := HD2DLib.make_textured_box(Vector3(w, height, d), tex_path, uv_dens, 0.90)
	if tint != Color.WHITE and m.material_override is StandardMaterial3D:
		var mat := (m.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = tint
		m.material_override = mat
	m.position = to_3d(rect.get_center(), origin_2d, y_bot + height * 0.5)
	parent.add_child(m)
	return m


static func _build_rooms_and_chasms(parent: Node3D, region_ref, origin_2d: Vector2) -> void:
	var wsz: Vector2 = region_ref.world_size
	var plinth := HD2DLib.make_color_box(
		Vector3(wsz.x / PX_PER_M, 0.60, wsz.y / PX_PER_M),
		Color(0.05, 0.05, 0.08),
		0.95
	)
	plinth.position = to_3d(wsz * 0.5, origin_2d, -1.35)
	parent.add_child(plinth)

	var chasms: Array[Rect2] = region_ref.get_chasm_rects()
	for ch: Rect2 in chasms:
		_add_box_at_rect(parent, ch, origin_2d, -1.55, 0.35, TEX_PEAT, 0.55, Color(0.28, 0.30, 0.34))
		var water := HD2DLib.make_water_plane(
			Vector2(ch.size.x / PX_PER_M, ch.size.y / PX_PER_M),
			Color(0.03, 0.10, 0.18),
			Color(0.10, 0.22, 0.34),
			Color(0.32, 0.50, 0.62)
		)
		water.position = to_3d(ch.get_center(), origin_2d, WATER_Y)
		parent.add_child(water)

	var style_pack := _floor_tex_and_tint(String(region_ref.floor_style))
	var ftex: String = str(style_pack[0])
	var ftint: Color = Color(style_pack[1])
	for fl: Rect2 in region_ref.get_room_rects():
		for piece: Rect2 in DrawHelper._subtract_rects(fl, chasms):
			if piece.size.x >= 2.0 and piece.size.y >= 2.0:
				_add_box_at_rect(parent, piece, origin_2d, -1.05, 1.05, ftex, 0.65, ftint)


static func _build_walls(parent: Node3D, region_ref, origin_2d: Vector2) -> void:
	var wsz: Vector2 = region_ref.world_size
	var w_tex: String = TEX_BASALT if float(region_ref.darkness) >= 0.35 else TEX_STONE
	var w_tint: Color = Color(0.78, 0.78, 0.86) if w_tex == TEX_BASALT else Color(0.46, 0.46, 0.52)
	for wb: Rect2 in region_ref.wall_border_rects:
		var is_south_lip: bool = wb.position.y >= wsz.y * 0.78 and wb.size.x > wb.size.y * 2.0
		var wh := 0.42 if is_south_lip else 2.20
		var wm := _add_box_at_rect(parent, wb, origin_2d, 0.0, wh, w_tex, 0.65, w_tint)
		var cap := Rect2(wb.position - Vector2(2, 2), wb.size + Vector2(4, 4))
		var cm := _add_box_at_rect(parent, cap, origin_2d, wh, 0.09, w_tex, 0.72, w_tint.lightened(0.18))
		if not is_south_lip:
			var side_dir := (wb.get_center() - wsz * 0.5)
			if absf(side_dir.x) > absf(side_dir.y):
				side_dir = Vector2(signf(side_dir.x), 0.0)
			else:
				side_dir = Vector2(0.0, signf(side_dir.y))
			HD2DLib.tag_cutaway_wall(wm, side_dir)
			HD2DLib.tag_cutaway_wall(cm, side_dir)


static func _build_nodes(parent: Node3D, region_ref, assets_ref, origin_2d: Vector2, handles: Dictionary) -> void:
	if assets_ref == null:
		return
	var visuals: Dictionary = {}
	for n in region_ref.nodes:
		if not (n is Dictionary):
			continue
		var nid: String = String(n.get("id", ""))
		var t: String = String(n.get("type", ""))
		if t == "trigger_zone" or t == "relay":
			continue

		var rect: Rect2 = LogicScript.node_rect(region_ref, n)
		var ctr: Vector2 = rect.get_center()
		var entry: Dictionary = {"type": t, "node": n}

		if t == "gate" or t == "locked_door":
			var col := Color(0.36, 0.28, 0.22) if t == "locked_door" else Color(0.24, 0.24, 0.28)
			var mesh := HD2DLib.make_color_box(Vector3(maxf(0.2, rect.size.x / PX_PER_M), 2.15, maxf(0.2, rect.size.y / PX_PER_M)), col, 0.52)
			mesh.position = to_3d(ctr, origin_2d, 1.075)
			parent.add_child(mesh)
			entry["mesh"] = mesh
			entry["base_y"] = 1.075
		elif t == "drawbridge":
			var bmesh := _add_box_at_rect(parent, rect, origin_2d, -0.06, 0.08, TEX_TIMBER, 0.78, Color(0.86, 0.72, 0.54))
			entry["mesh"] = bmesh
		elif t == "color_block":
			var is_red := String(n.get("color", "red")) == "red"
			var bcol := Color(0.76, 0.24, 0.22) if is_red else Color(0.24, 0.44, 0.80)
			var cmesh := HD2DLib.make_color_box(Vector3(maxf(0.2, rect.size.x / PX_PER_M), 1.25, maxf(0.2, rect.size.y / PX_PER_M)), bcol, 0.45, bcol, 0.25)
			cmesh.position = to_3d(ctr, origin_2d, 0.625)
			parent.add_child(cmesh)
			entry["mesh"] = cmesh
		else:
			var active: bool = bool(region_ref.node_states.get(nid, false))
			var tex_name: String = _initial_tex_for_node(region_ref, n, active)
			var is_flat: bool = FLAT_FLOOR_TYPES.has(t)
			var is_grounded_actor: bool = t in ["npc", "boulder", "sarcophagus", "patrol_blade"]
			var emit: float = 0.45 if t in ["treasure", "healing_spring", "resonance_crystal"] else 0.0
			var spr := HD2DLib.make_sprite3d(
				assets_ref.get_tex(tex_name, "prop_crate.png"),
				tex_name,
				0.052,
				not is_flat,
				emit,
				not is_flat,
				is_grounded_actor,
				0.34,
				0.22
			)
			if is_flat:
				spr.offset = Vector2.ZERO
				spr.position = to_3d(ctr, origin_2d, 0.012)
			else:
				spr.position = to_3d(ctr, origin_2d, 0.0)
			parent.add_child(spr)
			entry["spr"] = spr

			if t == "ember_brazier" or (t == "decor" and bool(n.get("light", false))):
				var halo := HD2DLib.make_soft_glow_halo(to_3d(ctr, origin_2d, 0.90), 0.60, Color(1.0, 0.78, 0.30), 0.32)
				halo.visible = active or (t == "decor")
				parent.add_child(halo)
				entry["halo"] = halo
			elif t == "treasure":
				var thalo := HD2DLib.make_soft_glow_halo(to_3d(ctr, origin_2d, 0.85), 0.56, Color(1.0, 0.86, 0.34), 0.28)
				parent.add_child(thalo)
				entry["halo"] = thalo

		visuals[nid] = entry
	handles["node_visuals"] = visuals


static func _initial_tex_for_node(region_ref, node: Dictionary, active: bool) -> String:
	var t: String = String(node.get("type", ""))
	match t:
		"exit_portal":
			return String(node.get("tex", "prop_crypt_stairs.png"))
		"weight_plate":
			return "prop_weight_plate_down.png" if active else "prop_weight_plate_up.png"
		"pressure_pad":
			return "dk_pressure_pad_down.png" if active else "dk_pressure_pad.png"
		"heat_plate":
			return "dk_heat_plate_lit.png" if active else "dk_heat_plate.png"
		"rune_tile":
			return "dk_rune_tile_lit.png" if active else "dk_rune_tile.png"
		"serpent_vent":
			return String(node.get("tex", "prop_shrine_serpent_vent.png"))
		"spike_trap":
			return "prop_floor_spikes_down.png"
		"conveyor":
			return "dk_conveyor_%s.png" % String(node.get("dir", "right"))
		"collapsing_floor":
			return "dk_floor_pit.png" if active else "dk_cracked_floor.png"
		"teleporter":
			return "dk_teleporter.png"
		"grapple_post":
			return String(node.get("tex", "prop_winch_post.png"))
		"riddle_plaque", "plaque":
			return String(node.get("tex", "prop_devildragon_relief.png"))
	return DrawHelper._tex_for_y_node(region_ref, node, active)
