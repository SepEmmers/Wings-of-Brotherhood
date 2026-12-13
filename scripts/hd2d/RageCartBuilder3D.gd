extends RefCounted

## Sculpted 3D multi-part compact Flemish Horse-Cart (textured oak/timber),
## pixel-art 8-way Riding & Draft Horses via RageHorseMount3D, spoked breakable
## wheels, 3D catenary leather reins, soft dust/mud & spark FX, and 32-slot
## physical DetachedPart pool for RageHD2DRenderer.gd.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const HorseMount3D := preload("res://scripts/hd2d/RageHorseMount3D.gd")

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_BURLAP := "res://assets/hd2d/textures/tex_burlap_weave.png"
const TEX_IRON := "res://assets/hd2d/textures/tex_wrought_iron.png"
const PART_WHEEL_FL := 1 << 0
const PART_WHEEL_FR := 1 << 1
const PART_WHEEL_RL := 1 << 2
const PART_WHEEL_RR := 1 << 3
const PART_RAIL_L := 1 << 4
const PART_RAIL_R := 1 << 5
const PART_TAILGATE := 1 << 6
const PART_HITCH := 1 << 7


static func build_vehicle_slot(parent: Node3D) -> Dictionary:
	var v_root := Node3D.new()
	parent.add_child(v_root)

	# Compact Heavy Flemish Dray Wagon (~22% trimmed so alleys feel nimble)
	var wagon_root := Node3D.new()
	v_root.add_child(wagon_root)
	var bed_pivot := Node3D.new()
	wagon_root.add_child(bed_pivot)

	var bed := HD2DLib.make_textured_box(Vector3(1.68, 0.14, 1.04), TEX_OAK, 0.85, 0.86)
	bed.position = Vector3(0.0, 0.48, 0.0)
	bed_pivot.add_child(bed)

	var axle_r := HD2DLib.make_textured_box(Vector3(0.11, 0.09, 1.18), TEX_TIMBER, 0.90, 0.84)
	axle_r.position = Vector3(-0.52, 0.36, 0.0)
	bed_pivot.add_child(axle_r)

	var bolster := Node3D.new()
	bolster.position = Vector3(0.52, 0.30, 0.0)
	bed_pivot.add_child(bolster)
	var axle_f := HD2DLib.make_textured_box(Vector3(0.11, 0.09, 1.14), TEX_TIMBER, 0.90, 0.84)
	bolster.add_child(axle_f)
	var drawbar := Node3D.new()
	drawbar.position = Vector3(0.06, 0.10, 0.0)
	bolster.add_child(drawbar)
	var singletree := HD2DLib.make_textured_box(Vector3(0.08, 0.07, 0.72), TEX_TIMBER, 0.90, 0.86)
	singletree.position = Vector3(0.62, 0.04, 0.0)
	drawbar.add_child(singletree)
	for sz: float in [-0.26, 0.26]:
		var shaft := HD2DLib.make_textured_box(Vector3(1.42, 0.06, 0.06), TEX_OAK, 0.90, 0.86)
		shaft.position = Vector3(0.96, 0.12, sz)
		shaft.rotation_degrees = Vector3(0.0, 0.0, 5.0)
		drawbar.add_child(shaft)

	var rail_l := _make_slatted_rail(-0.49)
	bed_pivot.add_child(rail_l)
	var rail_r := _make_slatted_rail(0.49)
	bed_pivot.add_child(rail_r)
	var tailgate := HD2DLib.make_textured_box(Vector3(0.08, 0.32, 0.98), TEX_OAK, 0.9, 0.86, Color(0.84, 0.72, 0.60))
	tailgate.position = Vector3(-0.80, 0.68, 0.0)
	bed_pivot.add_child(tailgate)
	var bench := HD2DLib.make_textured_box(Vector3(0.28, 0.18, 0.94), TEX_TIMBER, 0.90, 0.84)
	bench.position = Vector3(0.50, 0.68, 0.0)
	bed_pivot.add_child(bench)
	var footboard := HD2DLib.make_textured_box(Vector3(0.22, 0.07, 0.94), TEX_TIMBER, 0.90, 0.86)
	footboard.position = Vector3(0.76, 0.46, 0.0)
	bed_pivot.add_child(footboard)
	var splashboard := HD2DLib.make_textured_box(Vector3(0.07, 0.28, 0.94), TEX_OAK, 0.9, 0.86, Color(0.86, 0.76, 0.64))
	splashboard.position = Vector3(0.86, 0.62, 0.0)
	splashboard.rotation_degrees = Vector3(0.0, 0.0, -14.0)
	bed_pivot.add_child(splashboard)

	var cargo := Node3D.new()
	var c1 := HD2DLib.make_textured_box(Vector3(0.42, 0.36, 0.42), TEX_OAK, 0.9, 0.86)
	c1.position = Vector3(-0.18, 0.73, -0.14)
	cargo.add_child(c1)
	var c2 := HD2DLib.make_textured_box(Vector3(0.34, 0.30, 0.34), TEX_OAK, 0.9, 0.86, Color(0.90, 0.84, 0.76))
	c2.position = Vector3(-0.50, 0.70, 0.16)
	cargo.add_child(c2)
	var sack := HD2DLib.make_textured_cylinder(0.14, 0.19, 0.34, TEX_BURLAP, 1.35, 0.92, Color(0.96, 0.90, 0.78))
	sack.position = Vector3(-0.14, 0.68, 0.24)
	sack.rotation_degrees = Vector3(12.0, 18.0, -8.0)
	cargo.add_child(sack)
	var cask := HD2DLib.make_textured_cylinder(0.14, 0.17, 0.38, TEX_OAK, 1.0, 0.84, Color(0.84, 0.72, 0.60))
	cask.position = Vector3(-0.54, 0.74, -0.20)
	cargo.add_child(cask)
	for hoop_y: float in [0.64, 0.84]:
		var hoop := HD2DLib.make_textured_cylinder(0.168, 0.168, 0.032, TEX_IRON, 1.4, 0.55)
		hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoop.position = Vector3(-0.54, hoop_y, -0.20)
		cargo.add_child(hoop)
	# Small brass carriage lantern mounted on front splashboard
	var lamp := HD2DLib.make_color_box(Vector3(0.09, 0.12, 0.09), Color(0.98, 0.80, 0.36), 0.28, Color(1.0, 0.74, 0.26), 1.1)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.position = Vector3(0.90, 0.78, 0.42)
	bed_pivot.add_child(lamp)
	bed_pivot.add_child(cargo)

	# 4 Textured Oak-and-Timber 8-Spoke 3D Wooden Wheels
	var wheel_fl := _make_spoked_wheel(0.30)
	wheel_fl.position = Vector3(0.0, 0.0, -0.57)
	bolster.add_child(wheel_fl)
	var wheel_fr := _make_spoked_wheel(0.30)
	wheel_fr.position = Vector3(0.0, 0.0, 0.57)
	bolster.add_child(wheel_fr)
	var wheel_rl := _make_spoked_wheel(0.36)
	wheel_rl.position = Vector3(-0.52, 0.36, -0.59)
	bed_pivot.add_child(wheel_rl)
	var wheel_rr := _make_spoked_wheel(0.36)
	wheel_rr.position = Vector3(-0.52, 0.36, 0.59)
	bed_pivot.add_child(wheel_rr)

	# Cohesive Pixel-Art 8-Way Riding / Draft Horse Sprite3D Rig
	var horse := HorseMount3D.build_horse_rig(v_root)

	# Canal Barge Hull
	var barge := _make_barge_3d(v_root)

	# Wagon 3D Leather Reins (ImmediateMesh)
	var reins_imm := ImmediateMesh.new()
	var reins_mi := MeshInstance3D.new()
	reins_mi.mesh = reins_imm
	reins_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rein_mat := StandardMaterial3D.new()
	rein_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rein_mat.albedo_color = Color(0.24, 0.14, 0.08)
	rein_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	reins_mi.material_override = rein_mat
	reins_mi.visible = false
	v_root.add_child(reins_mi)

	# Soft Translucent Dust/Mud Spheres + Amber Cobble-Scrape Sparks
	var dust_nodes: Array[MeshInstance3D] = []
	var d_sm := SphereMesh.new()
	d_sm.radius = 0.18
	d_sm.height = 0.30
	var d_mat := StandardMaterial3D.new()
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.albedo_color = Color(0.62, 0.54, 0.42, 0.32)
	for _di in range(4):
		var dmi := MeshInstance3D.new()
		dmi.mesh = d_sm
		dmi.material_override = d_mat
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dmi.visible = false
		v_root.add_child(dmi)
		dust_nodes.append(dmi)

	var spark_nodes: Array[MeshInstance3D] = []
	var sp_bm := BoxMesh.new()
	sp_bm.size = Vector3(0.16, 0.035, 0.035)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.emission_enabled = true
	sp_mat.emission = Color(1.0, 0.66, 0.18)
	sp_mat.emission_energy_multiplier = 2.4
	sp_mat.albedo_color = Color(1.0, 0.82, 0.34)
	for _si in range(4):
		var smi := MeshInstance3D.new()
		smi.mesh = sp_bm
		smi.material_override = sp_mat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		v_root.add_child(smi)
		spark_nodes.append(smi)

	return {
		"root": v_root,
		"wagon_root": wagon_root,
		"bed_pivot": bed_pivot,
		"bolster": bolster,
		"drawbar": drawbar,
		"rail_l": rail_l,
		"rail_r": rail_r,
		"tailgate": tailgate,
		"cargo": cargo,
		"wheels": [wheel_fl, wheel_fr, wheel_rl, wheel_rr],
		"horse": horse,
		"barge": barge,
		"reins_imm": reins_imm,
		"reins_mi": reins_mi,
		"rein_mat": rein_mat,
		"dust": dust_nodes,
		"dust_mat": d_mat,
		"sparks": spark_nodes,
	}


static func _make_slatted_rail(z_pos: float) -> Node3D:
	var r := Node3D.new()
	r.position = Vector3(0.0, 0.0, z_pos)
	for py: float in [0.62, 0.78]:
		var plank := HD2DLib.make_textured_box(Vector3(1.64, 0.10, 0.07), TEX_OAK, 0.9, 0.86, Color(0.88, 0.78, 0.68))
		plank.position = Vector3(0.0, py, 0.0)
		r.add_child(plank)
	for sx: float in [-0.64, 0.0, 0.64]:
		var stake := HD2DLib.make_textured_box(Vector3(0.07, 0.34, 0.08), TEX_TIMBER, 0.9, 0.85)
		stake.position = Vector3(sx, 0.68, 0.0)
		r.add_child(stake)
	return r


static func _make_spoked_wheel(radius: float) -> Node3D:
	var hub := Node3D.new()
	for seg_i in range(8):
		var ang := float(seg_i) * PI / 4.0
		var rim := HD2DLib.make_textured_box(Vector3(radius * 0.82, 0.068, 0.088), TEX_IRON, 1.35, 0.58)
		rim.position = Vector3(cos(ang) * radius * 0.92, sin(ang) * radius * 0.92, 0.0)
		rim.rotation.z = ang + PI * 0.5
		hub.add_child(rim)
	for sp_i in range(4):
		var spoke := HD2DLib.make_textured_box(Vector3(radius * 1.78, 0.045, 0.048), TEX_OAK, 0.95, 0.85)
		spoke.rotation.z = float(sp_i) * (PI / 4.0)
		hub.add_child(spoke)
	var cap := HD2DLib.make_color_box(Vector3(0.11, 0.11, 0.12), Color(0.72, 0.56, 0.24), 0.45, Color.BLACK, 0.0, 0.65)
	hub.add_child(cap)
	return hub


static func _make_barge_3d(parent: Node3D) -> Node3D:
	# Sculpted Flemish canal praam barge with raked bow/stern, recessed hold, thwarts & cargo
	var b_root := Node3D.new()
	parent.add_child(b_root)
	# Tarred lower hull + oak deck floor
	var keel := HD2DLib.make_textured_box(Vector3(1.76, 0.22, 1.02), TEX_TIMBER, 0.80, 0.88, Color(0.66, 0.58, 0.50))
	keel.position = Vector3(0.0, 0.11, 0.0)
	b_root.add_child(keel)
	var floor_deck := HD2DLib.make_textured_box(Vector3(1.62, 0.06, 0.88), TEX_OAK, 0.85, 0.84, Color(0.82, 0.74, 0.64))
	floor_deck.position = Vector3(0.0, 0.24, 0.0)
	b_root.add_child(floor_deck)
	# Sloped bow (+X) and stern (-X) Flemish praam swim-rakes
	for side: float in [-1.0, 1.0]:
		var rake := HD2DLib.make_textured_box(Vector3(0.44, 0.16, 0.92), TEX_TIMBER, 0.85, 0.86, Color(0.76, 0.66, 0.56))
		rake.position = Vector3(side * 0.98, 0.26, 0.0)
		rake.rotation_degrees.z = side * 26.0
		b_root.add_child(rake)
		var deck_cap := HD2DLib.make_textured_box(Vector3(0.32, 0.07, 0.90), TEX_OAK, 0.90, 0.84)
		deck_cap.position = Vector3(side * 0.98, 0.37, 0.0)
		b_root.add_child(deck_cap)
	# Raised side hull strakes & gunwale rub-rails
	for sz: float in [-0.48, 0.48]:
		var strake := HD2DLib.make_textured_box(Vector3(1.88, 0.20, 0.08), TEX_OAK, 0.85, 0.84, Color(0.86, 0.76, 0.64))
		strake.position = Vector3(0.0, 0.32, sz)
		b_root.add_child(strake)
		var gun := HD2DLib.make_textured_box(Vector3(1.94, 0.07, 0.11), TEX_TIMBER, 0.90, 0.86)
		gun.position = Vector3(0.0, 0.44, sz)
		b_root.add_child(gun)
	# Cross oak thwarts (benches) + stowed cargo barrel & burlap sack
	for tx: float in [-0.52, 0.54]:
		var thwart := HD2DLib.make_textured_box(Vector3(0.22, 0.06, 0.90), TEX_OAK, 0.90, 0.84)
		thwart.position = Vector3(tx, 0.36, 0.0)
		b_root.add_child(thwart)
	var b_cask := HD2DLib.make_textured_cylinder(0.15, 0.17, 0.36, TEX_OAK, 1.0, 0.84)
	b_cask.position = Vector3(-0.14, 0.44, -0.18)
	b_root.add_child(b_cask)
	var b_sack := HD2DLib.make_textured_cylinder(0.14, 0.18, 0.30, TEX_BURLAP, 1.35, 0.92)
	b_sack.position = Vector3(0.16, 0.42, 0.16)
	b_sack.rotation_degrees = Vector3(10.0, 22.0, -8.0)
	b_root.add_child(b_sack)
	# Iron mooring cleat at bow & oak steering tiller at stern
	var cleat := HD2DLib.make_textured_box(Vector3(0.09, 0.12, 0.09), TEX_IRON, 1.5, 0.55)
	cleat.position = Vector3(1.06, 0.45, 0.0)
	b_root.add_child(cleat)
	var tiller := HD2DLib.make_textured_box(Vector3(0.56, 0.06, 0.06), TEX_OAK, 0.90, 0.82)
	tiller.position = Vector3(-0.92, 0.48, 0.0)
	tiller.rotation_degrees.z = -8.0
	b_root.add_child(tiller)
	return b_root


static func build_detached_pool(parent: Node3D, count: int = 32) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for _i in range(count):
		var root := Node3D.new()
		root.visible = false
		parent.add_child(root)
		var wheel := _make_spoked_wheel(0.33)
		root.add_child(wheel)
		var rail := HD2DLib.make_textured_box(Vector3(1.48, 0.12, 0.08), TEX_OAK, 0.9, 0.88)
		root.add_child(rail)
		var crate := HD2DLib.make_textured_box(Vector3(0.42, 0.36, 0.42), TEX_OAK, 0.9, 0.86)
		root.add_child(crate)
		var canopy := HD2DLib.make_color_box(Vector3(0.95, 0.07, 0.66), Color(0.80, 0.24, 0.18), 0.88)
		root.add_child(canopy)
		out.append({"root": root, "wheel": wheel, "rail": rail, "crate": crate, "canopy": canopy})
	return out


static func sync_vehicle_slot(slot: Dictionary, host, data: PackedFloat32Array, base: int, to_3d_cb: Callable, ground_y_cb: Callable, _px_per_m: float, t_now: float, wetness: float) -> void:
	var vid := int(data[base])
	var kind := int(data[base + 1])
	var wpos2 := Vector2(data[base + 2], data[base + 3])
	var whdg := data[base + 4]
	var hpos2 := Vector2(data[base + 5], data[base + 6])
	var hhdg := data[base + 7]
	var spd := Vector2(data[base + 8], data[base + 9]).length()
	var gait_lv := int(data[base + 10])
	var gphase := data[base + 11]
	var s_pitch := data[base + 12]
	var s_roll := data[base + 13]
	var s_bounce := data[base + 14]
	var pmask := int(data[base + 15])
	var driver := int(data[base + 16])
	var rear_t := data[base + 17]
	var wspin := data[base + 19]

	var v_root: Node3D = slot["root"]
	v_root.visible = true
	var w_gy: float = float(ground_y_cb.call(wpos2))
	var is_barge := (kind == 2)
	var is_solo_horse := (kind == 3)
	var wagon_root: Node3D = slot["wagon_root"]
	var horse: Dictionary = slot["horse"]
	var barge: Node3D = slot["barge"]

	wagon_root.visible = (not is_barge) and (not is_solo_horse)
	(horse["root"] as Node3D).visible = not is_barge
	barge.visible = is_barge

	var lift_y := maxf(0.0, s_bounce) if s_bounce > 0.15 else 0.0
	if is_barge:
		barge.position = to_3d_cb.call(wpos2, w_gy + 0.06 + lift_y + sin(t_now * 2.8 + float(vid)) * 0.03)
		barge.rotation.y = -whdg
		(slot["reins_mi"] as MeshInstance3D).visible = false
		(horse["reins_mi"] as MeshInstance3D).visible = false
		if driver == -2 and host.get("_boy_spr") != null:
			host._boy_spr.position.y = w_gy + 0.36
		return

	if is_solo_horse:
		(slot["reins_mi"] as MeshInstance3D).visible = false
		for dmi: MeshInstance3D in slot["dust"]:
			dmi.visible = false
		for smi: MeshInstance3D in slot["sparks"]:
			smi.visible = false
		HorseMount3D.sync_horse_rig(horse, host, kind, hpos2, hhdg, spd, gait_lv, gphase, rear_t, driver, to_3d_cb, ground_y_cb, t_now, wetness, data[base + 18])
		if lift_y > 0.0:
			(horse["root"] as Node3D).position.y += lift_y
		return

	# Sync Pixel-Art Draft Horse ahead of Compact Wagon
	(horse["reins_mi"] as MeshInstance3D).visible = false
	HorseMount3D.sync_horse_rig(horse, host, kind, hpos2, hhdg, spd, gait_lv, gphase, rear_t, -1, to_3d_cb, ground_y_cb, t_now, wetness)
	if lift_y > 0.0:
		(horse["root"] as Node3D).position.y += lift_y

	wagon_root.position = to_3d_cb.call(wpos2, w_gy + lift_y)
	wagon_root.rotation.y = -whdg
	var bed_pivot: Node3D = slot["bed_pivot"]
	bed_pivot.position.y = 0.0 if lift_y > 0.0 else s_bounce
	bed_pivot.rotation = Vector3(s_roll, 0.0, s_pitch)

	var hitched := (pmask & PART_HITCH) != 0
	if hitched:
		var coupler2 := hpos2 - Vector2.from_angle(hhdg) * 28.0
		var bolster2 := wpos2 + Vector2.from_angle(whdg) * 25.0
		var dc := coupler2 - bolster2
		var rel_c_ang := clampf(wrapf(atan2(dc.y, dc.x) - whdg, -PI, PI), -1.20, 1.20) if dc.length_squared() > 1.0 else 0.0
		(slot["bolster"] as Node3D).rotation.y = -rel_c_ang
	else:
		(slot["bolster"] as Node3D).rotation.y = 0.0
	(slot["drawbar"] as Node3D).visible = hitched
	(slot["rail_l"] as Node3D).visible = (pmask & PART_RAIL_L) != 0
	(slot["rail_r"] as Node3D).visible = (pmask & PART_RAIL_R) != 0
	(slot["tailgate"] as Node3D).visible = (pmask & PART_TAILGATE) != 0
	(slot["cargo"] as Node3D).visible = (pmask & (PART_RAIL_L | PART_RAIL_R | PART_TAILGATE)) == (PART_RAIL_L | PART_RAIL_R | PART_TAILGATE)

	var wheels: Array = slot["wheels"]
	var w_bits: Array[int] = [PART_WHEEL_FL, PART_WHEEL_FR, PART_WHEEL_RL, PART_WHEEL_RR]
	var missing_wheels := 0
	for wi in range(4):
		var wh_ok: bool = (pmask & w_bits[wi]) != 0
		if not wh_ok:
			missing_wheels += 1
		var wh: Node3D = wheels[wi]
		wh.visible = wh_ok
		if wh_ok:
			wh.rotation.z = -wspin

	# Boy Seated Clearly on Compact Bench + Hatchling Perched Behind on Cargo Crate + 3D Reins
	var reins_mi: MeshInstance3D = slot["reins_mi"]
	if driver == -2 and host.get("_boy_spr") != null:
		var seat2: Vector2 = wpos2 + Vector2.from_angle(whdg) * 24.0
		var seat3: Vector3 = to_3d_cb.call(seat2, w_gy + 0.62 + s_bounce)
		host._boy_spr.position = seat3
		host._boy_spr.rotation.z = clampf(-s_roll * 0.7, -0.22, 0.22)
		if host.get("_boy_sling_spr") != null and host._boy_sling_spr.visible:
			host._boy_sling_spr.position.y += 0.62 + s_bounce
		if host.get("_boy_carry_spr") != null and host._boy_carry_spr.visible:
			host._boy_carry_spr.position.y += 0.62 + s_bounce
		if host.get("_comp_spr") != null and host._comp_spr.visible:
			host._comp_spr.position = to_3d_cb.call(wpos2 - Vector2.from_angle(whdg) * 18.0, w_gy + 0.90 + s_bounce)
		reins_mi.visible = hitched
		if hitched:
			var h_root: Node3D = horse["root"]
			HorseMount3D._draw_reins(slot["reins_imm"], slot["rein_mat"], seat3 + Vector3(0.0, 0.44, 0.0), whdg, h_root.position, hhdg, clampf(rear_t * 2.0, 0.0, 1.0))
	else:
		reins_mi.visible = false

	# Soft Dust/Mud Puffs + Broken-Axle Scrape Sparks
	var d_mat: StandardMaterial3D = slot["dust_mat"]
	d_mat.albedo_color = Color(0.28, 0.22, 0.18, 0.34) if wetness > 0.25 else Color(0.66, 0.58, 0.46, 0.30)
	var dust: Array = slot["dust"]
	for di in range(dust.size()):
		var dmi: MeshInstance3D = dust[di]
		var show_d := spd > 85.0
		dmi.visible = show_d
		if show_d:
			var back := Vector3(-cos(whdg), 0.0, -sin(whdg)) * (0.90 + float(di) * 0.26)
			dmi.position = wagon_root.position + back + Vector3(sin(t_now * 11.0 + float(di)) * 0.18, 0.10 + float(di) * 0.06, cos(t_now * 9.0 + float(di)) * 0.18)
	var sparks: Array = slot["sparks"]
	var show_sp := missing_wheels > 0 and spd > 18.0
	for si in range(sparks.size()):
		var smi: MeshInstance3D = sparks[si]
		smi.visible = show_sp
		if show_sp:
			smi.position = wagon_root.position + Vector3(sin(t_now * 28.0 + float(si)) * 0.44, 0.10 + absf(sin(t_now * 34.0 + float(si))) * 0.18, cos(t_now * 24.0 + float(si)) * 0.44)
			smi.rotation.y = t_now * 14.0 + float(si)


static func sync_detached_pool(pool: Array[Dictionary], data: PackedFloat32Array, to_3d_cb: Callable, ground_y_cb: Callable, px_per_m: float) -> void:
	var stride := 12
	var cnt := data.size() / stride
	var idx := 0
	for i in range(cnt):
		if idx >= pool.size():
			break
		var b := i * stride
		var kind := int(data[b])
		var pos2 := Vector2(data[b + 1], data[b + 2])
		var z_px := data[b + 3]
		var hdg := data[b + 4]
		var pitch := data[b + 5]
		var roll := data[b + 6]
		var spin := data[b + 7]

		var slot: Dictionary = pool[idx]
		idx += 1
		var root: Node3D = slot["root"]
		root.visible = true
		root.position = to_3d_cb.call(pos2, float(ground_y_cb.call(pos2)) + z_px / px_per_m)
		root.rotation = Vector3(roll, -hdg, pitch)
		var wh: Node3D = slot["wheel"]
		wh.visible = (kind == 0)
		if kind == 0:
			wh.rotation.z = -spin
		(slot["rail"] as Node3D).visible = (kind == 1 or kind == 2)
		(slot["crate"] as Node3D).visible = (kind == 3)
		(slot["canopy"] as Node3D).visible = (kind == 4)
	for rem in range(idx, pool.size()):
		(pool[rem]["root"] as Node3D).visible = false
