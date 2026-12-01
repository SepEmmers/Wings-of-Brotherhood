extends RefCounted

## Faithful 3D Architectural Composer for Medieval Flemish Houses & Landmarks
## Matches the exact 2D sprite recipes from kit_buildings.py and
## sprite_world_buildings.py: corner quoins, half-timber framing, shuttered
## leaded windows, flower boxes, striped cloth shop awnings, stocked market
## stalls, wrought-iron guild signs, dormer lucarnes, cargo hoists & chimneys.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const TEX_DIR := "res://assets/hd2d/textures/"
const TEX_STONE := TEX_DIR + "tex_weir_stone.png"
const TEX_BRICK := TEX_DIR + "tex_flemish_brick.png"
const TEX_PLASTER := TEX_DIR + "tex_plaster_timber.png"
const TEX_TIMBER := TEX_DIR + "tex_dark_timber.png"
const TEX_OAK := TEX_DIR + "tex_oak_planks.png"
const TEX_CLAY_ROOF := TEX_DIR + "tex_clay_roof.png"
const TEX_SLATE_ROOF := TEX_DIR + "tex_slate_roof.png"
const TEX_THATCH := TEX_DIR + "tex_straw_thatch.png"
const TEX_SPEKLAGEN := TEX_DIR + "tex_louvain_speklagen.png"
const TEX_TRACERY := TEX_DIR + "tex_gothic_tracery.png"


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
	has_flowerbox: bool
) -> void:
	var dark_oak := Color(0.18, 0.12, 0.08)
	var glass_tint := Color(
		clampf(emit_col.r * 0.94, 0.55, 1.0),
		clampf(emit_col.g * 0.72, 0.42, 0.85),
		clampf(emit_col.b * 0.36, 0.16, 0.45)
	)
	var frame_col := Color(0.42, 0.42, 0.45) if is_lancet else dark_oak

	var frame := HD2DLib.make_color_box(Vector3(win_sz.x + 0.12, win_sz.y + 0.12, 0.05), frame_col, 0.86)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.position = pos + Vector3(0.0, 0.0, 0.024)
	b.add_child(frame)

	# Low emission (0.68) keeps leaded window panes warm candle-amber instead of clipped white
	var glass := HD2DLib.make_color_box(Vector3(win_sz.x, win_sz.y, 0.03), glass_tint.darkened(0.20), 0.28, glass_tint, 0.72, 0.05)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = pos + Vector3(0.0, 0.0, 0.055)
	b.add_child(glass)

	var v_bar := HD2DLib.make_color_box(Vector3(0.045, win_sz.y + 0.02, 0.025), dark_oak, 0.86)
	v_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v_bar.position = pos + Vector3(0.0, 0.0, 0.078)
	b.add_child(v_bar)
	var h_bar := HD2DLib.make_color_box(Vector3(win_sz.x + 0.02, 0.045, 0.025), dark_oak, 0.86)
	h_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h_bar.position = pos + Vector3(0.0, 0.0, 0.084)
	b.add_child(h_bar)

	if not is_lancet and not shutter_key.is_empty():
		var sh_c := _palette_color(shutter_key)
		var sh_w := 0.14
		for side: float in [-1.0, 1.0]:
			var hinge := Node3D.new()
			hinge.position = pos + Vector3(side * (win_sz.x * 0.5 + 0.04), 0.0, 0.032)
			hinge.add_to_group("hd2d_weather_shutter")
			hinge.set_meta("side", side)
			b.add_child(hinge)
			var shut := HD2DLib.make_color_box(Vector3(sh_w, win_sz.y + 0.06, 0.045), sh_c, 0.84)
			shut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shut.position = Vector3(side * 0.07, 0.0, 0.0)
			hinge.add_child(shut)
	else:
		var arch_cap := HD2DLib.make_textured_box(Vector3(win_sz.x * 0.72, 0.14, 0.06), TEX_STONE, 0.85, 0.90)
		arch_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arch_cap.position = pos + Vector3(0.0, win_sz.y * 0.5 + 0.09, 0.028)
		b.add_child(arch_cap)

	var sill := HD2DLib.make_textured_box(Vector3(win_sz.x + 0.20, 0.08, 0.10), TEX_TIMBER, 0.88, 0.88)
	sill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sill.position = pos + Vector3(0.0, -win_sz.y * 0.5 - 0.07, 0.048)
	b.add_child(sill)

	if has_flowerbox:
		var box_y := pos.y - win_sz.y * 0.5 - 0.14
		var box_z := pos.z + 0.09
		var fbox := HD2DLib.make_color_box(Vector3(win_sz.x + 0.16, 0.13, 0.14), Color(0.36, 0.23, 0.14), 0.88)
		fbox.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fbox.position = Vector3(pos.x, box_y, box_z)
		b.add_child(fbox)
		var leaf_c := _palette_color("G2")
		var flw_c := _palette_color(flower_key)
		for fi in range(3):
			var fx := pos.x + (float(fi) - 1.0) * (win_sz.x * 0.30)
			var bush := HD2DLib.make_color_box(Vector3(0.14, 0.11, 0.11), leaf_c, 0.90)
			bush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bush.position = Vector3(fx, box_y + 0.10, box_z + 0.01)
			b.add_child(bush)
			var bloom := HD2DLib.make_color_box(Vector3(0.07, 0.07, 0.07), flw_c, 0.82)
			bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bloom.position = Vector3(fx + 0.02, box_y + 0.16, box_z + 0.03)
			b.add_child(bloom)


static func _add_door_3d(b: Node3D, w: float, d: float, is_double: bool, is_gothic: bool, has_lantern: bool) -> void:
	var dw := 1.18 if is_double else 0.78
	var dh := 1.48 if is_double else 1.38
	var fz := d * 0.5

	# Stone threshold step
	var step := HD2DLib.make_textured_box(Vector3(dw + 0.30, 0.12, 0.28), TEX_STONE, 0.85, 0.92)
	step.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	step.position = Vector3(0.0, 0.06, fz + 0.14)
	b.add_child(step)

	# Door casing (ashlar stone arch for gothic, dark timber for oak)
	var surr_w := dw + 0.24
	if is_gothic:
		var surr := HD2DLib.make_textured_box(Vector3(surr_w, dh + 0.14, 0.09), TEX_STONE, 0.86, 0.90)
		surr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surr.position = Vector3(0.0, 0.12 + (dh + 0.14) * 0.5, fz + 0.045)
		b.add_child(surr)
	else:
		var surr2 := HD2DLib.make_textured_box(Vector3(surr_w, dh + 0.10, 0.08), TEX_TIMBER, 0.86, 0.88)
		surr2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surr2.position = Vector3(0.0, 0.12 + (dh + 0.10) * 0.5, fz + 0.04)
		b.add_child(surr2)

	# Oak door planks & center seam / iron straps
	var door_leaf := HD2DLib.make_textured_box(Vector3(dw, dh, 0.06), TEX_OAK, 0.95, 0.84, Color(0.84, 0.70, 0.56))
	door_leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	door_leaf.position = Vector3(0.0, 0.12 + dh * 0.5, fz + 0.085)
	b.add_child(door_leaf)

	if is_double:
		var seam := HD2DLib.make_color_box(Vector3(0.045, dh - 0.06, 0.03), Color(0.14, 0.10, 0.07), 0.88)
		seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seam.position = Vector3(0.0, 0.12 + dh * 0.5, fz + 0.12)
		b.add_child(seam)
	for hy: float in [0.46, 1.04]:
		var strap := HD2DLib.make_color_box(Vector3(dw * 0.42, 0.06, 0.025), Color(0.20, 0.21, 0.25), 0.52, Color.BLACK, 0.0, 0.65)
		strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strap.position = Vector3(-dw * 0.22, hy, fz + 0.122)
		b.add_child(strap)
		if is_double:
			var strap_r := HD2DLib.make_color_box(Vector3(dw * 0.42, 0.06, 0.025), Color(0.20, 0.21, 0.25), 0.52, Color.BLACK, 0.0, 0.65)
			strap_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			strap_r.position = Vector3(dw * 0.22, hy, fz + 0.122)
			b.add_child(strap_r)

	var handle := HD2DLib.make_color_box(Vector3(0.06, 0.06, 0.04), Color(0.90, 0.72, 0.24), 0.32, Color.BLACK, 0.0, 0.75)
	handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	handle.position = Vector3(dw * 0.28 if not is_double else 0.12, 0.76, fz + 0.13)
	b.add_child(handle)

	if has_lantern and w >= 1.8:
		var lx := -dw * 0.5 - 0.22
		var arm := HD2DLib.make_color_box(Vector3(0.05, 0.05, 0.18), Color(0.16, 0.17, 0.20), 0.52)
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.position = Vector3(lx, 1.44, fz + 0.10)
		b.add_child(arm)
		var lant := HD2DLib.make_color_box(Vector3(0.13, 0.18, 0.13), Color(0.95, 0.78, 0.34), 0.30, Color(1.0, 0.76, 0.32), 1.4)
		lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lant.position = Vector3(lx, 1.32, fz + 0.17)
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
		var cloth := HD2DLib.make_color_box(Vector3(sw + 0.005, 0.06, 0.62), col, 0.88)
		cloth.position = Vector3(sx, -0.08, 0.29)
		cloth.rotation_degrees.x = 18.0
		awning_pivot.add_child(cloth)
		var valance := HD2DLib.make_color_box(Vector3(sw + 0.005, 0.12, 0.04), col.darkened(0.18), 0.88)
		valance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		valance.position = Vector3(sx, -0.23, 0.57)
		awning_pivot.add_child(valance)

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
			var loaf := HD2DLib.make_color_box(Vector3(0.22, 0.11, 0.16), Color(0.84, 0.62, 0.26), 0.82)
			loaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			loaf.position = Vector3(bx + (float(li) - 1.0) * 0.32, 0.56, fz + 0.25)
			b.add_child(loaf)
	elif stall_kind == "cloth":
		var b_cols := [Color(0.68, 0.20, 0.18), Color(0.20, 0.34, 0.56), Color(0.84, 0.66, 0.24)]
		for ci in range(3):
			var bolt := HD2DLib.make_color_box(Vector3(0.24, 0.13, 0.22), b_cols[ci], 0.86)
			bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bolt.position = Vector3(bx + (float(ci) - 1.0) * 0.30, 0.57, fz + 0.25)
			b.add_child(bolt)
	elif stall_kind == "fish":
		for fi in range(3):
			var fish := HD2DLib.make_color_box(Vector3(0.24, 0.07, 0.11), Color(0.56, 0.72, 0.78), 0.42, Color.BLACK, 0.0, 0.35)
			fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fish.position = Vector3(bx + (float(fi) - 1.0) * 0.30, 0.54, fz + 0.25)
			b.add_child(fish)
	elif stall_kind == "herb":
		for hi in range(3):
			var pot := HD2DLib.make_color_box(Vector3(0.16, 0.14, 0.16), Color(0.18, 0.46, 0.26), 0.88)
			pot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pot.position = Vector3(bx + (float(hi) - 1.0) * 0.30, 0.57, fz + 0.25)
			b.add_child(pot)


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
	var use_wall: String = String(rec["wall_tex"])
	var wall_tint: Color = rec["wall_tint"]
	var use_roof: String = String(rec["roof_tex"])
	var roof_tint: Color = rec["roof_tint"]
	var use_ht: bool = bool(rec["half_timber"])
	var full_ht: bool = bool(rec["full_timber"])
	var roof_style: String = String(rec["roof_style"])
	var shutter_key: String = String(rec["shutter"])
	var flower_key: String = String(rec["flower"])

	# 1. Molded Ashlar Plinth & Rusticated Corner Quoins
	var plinth_h := 0.28
	var plinth := HD2DLib.make_textured_box(Vector3(w + 0.08, plinth_h, d + 0.08), TEX_STONE, 0.78, 0.92)
	plinth.position = Vector3(0.0, plinth_h * 0.5, 0.0)
	b.add_child(plinth)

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
		# Lower brick skirt + stone stringcourse + cream/ochre half-timbered body (Willem Cottage / Cottages / Dyers)
		var skirt_h := minf(0.42, body_h * 0.28)
		var skirt := HD2DLib.make_textured_box(Vector3(w + 0.03, skirt_h, d + 0.03), TEX_BRICK, 0.70, 0.88)
		skirt.position = Vector3(0.0, plinth_h + skirt_h * 0.5, 0.0)
		b.add_child(skirt)
		var band := HD2DLib.make_textured_box(Vector3(w + 0.06, 0.10, d + 0.06), TEX_STONE, 0.82, 0.90)
		band.position = Vector3(0.0, plinth_h + skirt_h + 0.05, 0.0)
		b.add_child(band)
		var up_h := maxf(0.4, body_h - skirt_h - 0.05)
		var upper := HD2DLib.make_textured_box(Vector3(w, up_h, d), TEX_PLASTER, 0.62, 0.86, wall_tint)
		upper.position = Vector3(0.0, plinth_h + skirt_h + 0.05 + up_h * 0.5, 0.0)
		b.add_child(upper)
	elif use_ht and wall_h >= 2.0:
		var low_h := body_h * 0.52
		var up_h := body_h * 0.48
		var lower := HD2DLib.make_textured_box(Vector3(w, low_h, d), TEX_BRICK, 0.65, 0.88)
		lower.position = Vector3(0.0, plinth_h + low_h * 0.5, 0.0)
		b.add_child(lower)
		var belt := HD2DLib.make_textured_box(Vector3(w + 0.10, 0.10, d + 0.10), TEX_TIMBER, 0.80, 0.88)
		belt.position = Vector3(0.0, plinth_h + low_h, 0.0)
		b.add_child(belt)
		var upper2 := HD2DLib.make_textured_box(Vector3(w + 0.08, up_h, d + 0.08), TEX_PLASTER, 0.62, 0.85, wall_tint)
		upper2.position = Vector3(0.0, plinth_h + low_h + up_h * 0.5, 0.0)
		b.add_child(upper2)
	else:
		var walls := HD2DLib.make_textured_box(Vector3(w, body_h, d), use_wall, 0.62, 0.88, wall_tint)
		walls.position = Vector3(0.0, plinth_h + body_h * 0.5, 0.0)
		b.add_child(walls)

	# 2. Corner Quoins (ashlar stone on masonry, dark oak corner posts on timber)
	var quoin_tex := TEX_TIMBER if (use_ht or full_ht) else TEX_STONE
	for qx: float in [-w * 0.5 + 0.06, w * 0.5 - 0.06]:
		for qz: float in [-d * 0.5 + 0.06, d * 0.5 - 0.06]:
			var post_q := HD2DLib.make_textured_box(Vector3(0.18, body_h + 0.04, 0.18), quoin_tex, 0.84, 0.90)
			post_q.position = Vector3(qx, plinth_h + body_h * 0.5, qz)
			b.add_child(post_q)

	# Proud 3D vertical & horizontal half-timber struts across facade
	if use_ht or full_ht:
		var timb_bot := plinth_h + (0.38 if full_ht else body_h * 0.52)
		var timb_top := wall_h - 0.08
		var timb_h := maxf(0.3, timb_top - timb_bot)
		var z_off := d * 0.5 + (0.048 if (use_ht and not full_ht) else 0.018)
		var beam := HD2DLib.make_textured_box(Vector3(w + 0.12, 0.11, 0.10), TEX_TIMBER, 0.86, 0.88)
		beam.position = Vector3(0.0, wall_h - 0.04, z_off)
		b.add_child(beam)
		var b_count := clampi(int(round(w / 1.4)), 2, 5)
		for bi in range(b_count):
			var tx := -w * 0.34 + (w * 0.68) * (float(bi) / maxf(1.0, float(b_count - 1)))
			var vstrut := HD2DLib.make_textured_box(Vector3(0.11, timb_h, 0.08), TEX_TIMBER, 0.86, 0.88)
			vstrut.position = Vector3(tx, timb_bot + timb_h * 0.5, z_off)
			b.add_child(vstrut)

	# 3. Pitched Roof Tiers + Ridge Beam + Stepped Gable / Twin Gables / Dormers
	var tiers := 5
	var tier_h := roof_h / float(tiers)
	for ti in range(tiers):
		var frac := float(ti) / float(tiers)
		var span_z := (d + 0.24) * (1.0 - frac * 0.84)
		var slab := HD2DLib.make_textured_box(Vector3(w + 0.16, tier_h + 0.02, maxf(0.28, span_z)), use_roof, 0.68, 0.84, roof_tint)
		slab.position = Vector3(0.0, wall_h + (float(ti) + 0.5) * tier_h, 0.0)
		b.add_child(slab)

	var ridge := HD2DLib.make_textured_box(Vector3(w + 0.20, 0.12, 0.22), TEX_BRICK if use_roof == TEX_SLATE_ROOF else TEX_STONE, 0.85, 0.88)
	ridge.position = Vector3(0.0, wall_h + roof_h + 0.04, 0.0)
	b.add_child(ridge)

	# Crow-stepped gables at West & East ends (except plain pitched thatch cottages)
	if roof_style != "pitched":
		var step_h := roof_h / 4.0
		var g_tex := TEX_STONE if use_wall == TEX_TRACERY else TEX_BRICK
		for gx: float in [-w * 0.5 - 0.02, w * 0.5 + 0.02]:
			for si in range(4):
				var sw := d * (0.86 - float(si) * 0.20)
				var sy := wall_h + (float(si) + 0.5) * step_h
				var step_m := HD2DLib.make_textured_box(Vector3(0.18, step_h, maxf(0.28, sw)), g_tex, 0.78, 0.88)
				step_m.position = Vector3(gx, sy, 0.0)
				b.add_child(step_m)
				var cap_s := HD2DLib.make_textured_box(Vector3(0.22, 0.06, maxf(0.32, sw + 0.04)), TEX_STONE, 0.86, 0.90)
				cap_s.position = Vector3(gx, sy + step_h * 0.5, 0.0)
				b.add_child(cap_s)

	# Central Stepped Flemish Gable / Attic Hoist on front facade
	if roof_style == "stepped_center" or roof_style == "twin_gable":
		var gable_xs := [-w * 0.25, w * 0.25] if (roof_style == "twin_gable" and w >= 3.2) else [0.0]
		for cx: float in gable_xs:
			var gw_base := minf(1.55, w * 0.42)
			for gi in range(3):
				var gw := gw_base * (1.0 - float(gi) * 0.26)
				var gy := wall_h + float(gi) * (roof_h * 0.28) + roof_h * 0.14
				var gm := HD2DLib.make_textured_box(Vector3(gw, roof_h * 0.28, 0.36), use_wall if use_wall != TEX_PLASTER else TEX_BRICK, 0.78, 0.88, wall_tint)
				gm.position = Vector3(cx, gy, d * 0.32)
				b.add_child(gm)
				var gcap := HD2DLib.make_textured_box(Vector3(gw + 0.08, 0.07, 0.40), TEX_STONE, 0.86, 0.90)
				gcap.position = Vector3(cx, gy + roof_h * 0.14, d * 0.32)
				b.add_child(gcap)
			if bool(rec["hoist"]) and absf(cx) < 0.1:
				var h_beam := HD2DLib.make_textured_box(Vector3(0.14, 0.14, 0.72), TEX_OAK, 0.85, 0.86)
				h_beam.position = Vector3(cx, wall_h + roof_h * 0.82, d * 0.42 + 0.24)
				b.add_child(h_beam)
				var h_rope := HD2DLib.make_color_box(Vector3(0.04, 0.42, 0.04), Color(0.74, 0.62, 0.40), 0.92)
				h_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				h_rope.position = Vector3(cx, wall_h + roof_h * 0.56, d * 0.42 + 0.54)
				b.add_child(h_rope)
				var h_hook := HD2DLib.make_color_box(Vector3(0.09, 0.09, 0.09), Color(0.22, 0.24, 0.28), 0.50, Color.BLACK, 0.0, 0.65)
				h_hook.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				h_hook.position = Vector3(cx, wall_h + roof_h * 0.34, d * 0.42 + 0.54)
				b.add_child(h_hook)

	# Roof Dormer Lucarnes (Willem Cottage, Taverns, Garrisons, Ropewalk, Scholar houses)
	var dorm_cnt := int(rec["dormers"])
	if dorm_cnt > 0:
		for di in range(dorm_cnt):
			var dx := 0.0 if dorm_cnt == 1 else (-w * 0.24 + (w * 0.48) * float(di))
			var dorm := HD2DLib.make_textured_box(Vector3(0.56, 0.48, 0.56), TEX_PLASTER, 0.78, 0.86)
			dorm.position = Vector3(dx, wall_h + 0.38, d * 0.24)
			b.add_child(dorm)
			var dcap := HD2DLib.make_textured_box(Vector3(0.66, 0.20, 0.66), use_roof, 0.82, 0.84, roof_tint)
			dcap.position = Vector3(dx, wall_h + 0.70, d * 0.24)
			b.add_child(dcap)
			var dpane := HD2DLib.make_color_box(Vector3(0.26, 0.28, 0.04), Color(0.86, 0.62, 0.22), 0.32, Color(0.92, 0.66, 0.24), 0.75)
			dpane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dpane.position = Vector3(dx, wall_h + 0.38, d * 0.24 + 0.29)
			b.add_child(dpane)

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
				(wi % 2 == 0)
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
				(wi % 2 == 1)
			)

	if not String(rec["sign"]).is_empty():
		_add_guild_sign(b, w * 0.32, minf(1.65, wall_h * 0.68), d * 0.5, String(rec["sign"]))

	# Garrison crimson pennants
	if bool(rec["banners"]):
		for bx: float in [-w * 0.38, w * 0.38]:
			var ban := HD2DLib.make_color_box(Vector3(0.32, 0.76, 0.05), Color(0.68, 0.16, 0.16), 0.86)
			ban.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ban.position = Vector3(bx, wall_h * 0.54, d * 0.5 + 0.04)
			b.add_child(ban)
			var trim := HD2DLib.make_color_box(Vector3(0.32, 0.08, 0.06), Color(0.90, 0.72, 0.24), 0.42)
			trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			trim.position = Vector3(bx, wall_h * 0.54 + 0.36, d * 0.5 + 0.04)
			b.add_child(trim)

	# Side ivy & stacked firewood accent matching kit_buildings.py bays
	if bool(rec["ivy"]):
		var ivy_m := HD2DLib.make_color_box(Vector3(0.38, wall_h * 0.62, 0.07), Color(0.18, 0.42, 0.22), 0.90)
		ivy_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ivy_m.position = Vector3(w * 0.42, wall_h * 0.35, d * 0.5 + 0.03)
		b.add_child(ivy_m)
	if bool(rec["woodstack"]):
		var ws := HD2DLib.make_textured_box(Vector3(0.46, 0.36, 0.32), TEX_OAK, 0.88, 0.90, Color(0.78, 0.62, 0.46))
		ws.position = Vector3(-w * 0.48 - 0.18, 0.18, d * 0.25)
		b.add_child(ws)

	# 5. Brick Chimney & Stone Coping Cap
	if bool(rec["chimney"]):
		var ch_x := w * 0.28
		var ch_y := wall_h + roof_h * 0.72
		var chim := HD2DLib.make_textured_box(Vector3(0.44, roof_h * 0.78, 0.44), TEX_BRICK, 0.82, 0.90)
		chim.position = Vector3(ch_x, ch_y, -d * 0.18)
		b.add_child(chim)
		var ch_cap := HD2DLib.make_textured_box(Vector3(0.54, 0.10, 0.54), TEX_STONE, 0.85, 0.90)
		ch_cap.position = Vector3(ch_x, ch_y + roof_h * 0.39, -d * 0.18)
		b.add_child(ch_cap)
		var ch_tip := Node3D.new()
		ch_tip.position = Vector3(ch_x, ch_y + roof_h * 0.39 + 0.08, -d * 0.18)
		ch_tip.add_to_group("hd2d_chimney_tip")
		b.add_child(ch_tip)

	return b

