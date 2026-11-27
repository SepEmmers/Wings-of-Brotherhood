extends RefCounted

## Pixel-Art 8-Way Riding & Draft Horse Renderer + 3D Catenary Reins,
## Mounted Rider/Hatchling Framing & 32-Slot Hoofprint/Wheel-Rut Pool.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")


static func build_horse_rig(parent: Node3D) -> Dictionary:
	var h_root := Node3D.new()
	parent.add_child(h_root)

	var shadow := HD2DLib.make_contact_shadow(0.46, 0.28, 0.48, 0.025)
	h_root.add_child(shadow)

	var spr := HD2DLib.make_sprite3d(null, "animal_horse_side_0.png", 0.046, true, 0.0, true, false)
	spr.name = "HorseSprite3D"
	h_root.add_child(spr)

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
	parent.add_child(reins_mi)

	var dust_nodes: Array[MeshInstance3D] = []
	var d_sm := SphereMesh.new()
	d_sm.radius = 0.14
	d_sm.height = 0.22
	var d_mat := StandardMaterial3D.new()
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.albedo_color = Color(0.62, 0.54, 0.42, 0.30)
	for _di in range(4):
		var dmi := MeshInstance3D.new()
		dmi.mesh = d_sm
		dmi.material_override = d_mat
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dmi.visible = false
		parent.add_child(dmi)
		dust_nodes.append(dmi)

	return {
		"root": h_root,
		"shadow": shadow,
		"spr": spr,
		"reins_imm": reins_imm,
		"reins_mi": reins_mi,
		"rein_mat": rein_mat,
		"dust": dust_nodes,
		"dust_mat": d_mat,
	}


static func sync_horse_rig(
	horse: Dictionary,
	host,
	kind: int,
	hpos2: Vector2,
	hhdg: float,
	spd: float,
	gait_lv: int,
	gphase: float,
	rear_t: float,
	driver: int,
	to_3d_cb: Callable,
	ground_y_cb: Callable,
	t_now: float,
	wetness: float,
	kick_t: float = 0.0
) -> void:
	var h_root: Node3D = horse["root"]
	var h_spr: Sprite3D = horse["spr"]
	var h_gy: float = float(ground_y_cb.call(hpos2))
	var is_gallop := absf(float(gait_lv)) >= 4.0 and spd > 24.0
	var gallop_bob := (absf(sin(gphase * 1.8)) * 0.085 if is_gallop else sin(gphase * 1.6) * 0.020) * clampf(spd / 95.0, 0.0, 1.0)
	var h3: Vector3 = to_3d_cb.call(hpos2, h_gy)
	h_root.position = h3
	h_spr.position = Vector3(0.0, gallop_bob, 0.0)

	var boy_px: float = float(host.get("boy_base_pixel_size")) if host.get("boy_base_pixel_size") != null else 0.048
	h_spr.pixel_size = boy_px * 0.96

	var yaw: float = float(host.get("_cam_yaw_cur")) if host.get("_cam_yaw_cur") != null else 0.0
	var view_dir := Vector2.from_angle(hhdg).rotated(yaw)
	var flip_x := view_dir.x < 0.0
	var dir_key := "side"
	if rear_t > 0.08 or kick_t > 0.05:
		dir_key = "side"
	elif absf(view_dir.x) > 0.30 and absf(view_dir.y) > 0.30:
		dir_key = "diag_down" if view_dir.y >= 0.0 else "diag_up"
	elif absf(view_dir.x) >= absf(view_dir.y) * 0.95:
		dir_key = "side"
	else:
		dir_key = "down" if view_dir.y >= 0.0 else "up"
		flip_x = false

	var frame_idx := 0
	var anim_tag := "%s_%d" % [dir_key, 0]
	if is_gallop:
		frame_idx = int(floorf(gphase * 1.05)) % 4
		anim_tag = "%s_gallop_%d" % [dir_key, frame_idx]
	elif spd > 14.0:
		frame_idx = int(floorf(gphase * 1.15)) % 4
		anim_tag = "%s_%d" % [dir_key, frame_idx]
	var tex_name := "animal_horse_side_kick.png" if kick_t > 0.05 else ("animal_horse_side_rear.png" if rear_t > 0.08 else ("animal_horse_%s.png" % anim_tag))
	var tex: Texture2D = host.assets.get_tex(tex_name, "animal_horse_side_0.png") if host.assets != null else null
	if tex != null:
		HD2DLib.apply_sprite3d_frame(h_spr, tex, tex_name)
	h_spr.flip_h = flip_x
	var h_shadow = horse.get("shadow")
	if h_shadow is MeshInstance3D:
		var air_sc := 0.78 if (is_gallop and (frame_idx == 0 or frame_idx == 2)) else 1.0
		(h_shadow as MeshInstance3D).scale = Vector3(air_sc, 1.0, air_sc)

	# Rider seating (dedicated seated riding sprites + direction-aware depth so horse head reads cleanly on DOWN!)
	var reins_mi: MeshInstance3D = horse["reins_mi"]
	if kind == 3:
		if driver == -2 and host.get("_boy_spr") != null:
			var ride_pref := "boy17" if (GameState.sanctuary_jerkin_earned or GameState.boy_age >= 17) else ("boy14" if (GameState.boy_age >= 14 or GameState.sanctuary_phase >= 2) else "boy")
			var ride_tname := "%s_ride_%s.png" % [ride_pref, dir_key]
			var ride_tex: Texture2D = host.assets.get_tex(ride_tname) if host.assets != null else null
			if ride_tex != null:
				HD2DLib.apply_sprite3d_frame(host._boy_spr, ride_tex, ride_tname)
				host._boy_spr.flip_h = flip_x
			var cam_fwd_unit := Vector3(sin(yaw), 0.0, cos(yaw))
			var depth_off := cam_fwd_unit * (-0.045 if dir_key == "down" else (0.05 if (dir_key == "up" or dir_key == "diag_up") else (0.03 if dir_key == "diag_down" else 0.04)))
			var back_nudge := Vector3(-cos(hhdg), 0.0, -sin(hhdg)) * (0.10 if dir_key == "diag_down" else 0.0)
			var base_seat_h := 0.44 if dir_key == "down" else (0.39 if dir_key == "side" else 0.42)
			var seat_y := h_gy + base_seat_h + gallop_bob + (0.14 if rear_t > 0.08 else 0.0)
			var seat3: Vector3 = to_3d_cb.call(hpos2, seat_y) + depth_off + back_nudge
			host._boy_spr.position = seat3
			var gallop_lean := (0.08 if not flip_x else -0.08) if (is_gallop and dir_key != "down" and dir_key != "up") else 0.0
			var kick_lean := (0.16 if not flip_x else -0.16) * clampf(kick_t * 3.0, 0.0, 1.0)
			var rear_lean := (-0.18 if not flip_x else 0.18) * clampf(rear_t * 2.0, 0.0, 1.0)
			host._boy_spr.rotation.z = rear_lean + kick_lean + gallop_lean
			if host.get("_boy_sling_spr") != null and host._boy_sling_spr.visible:
				host._boy_sling_spr.position.y += base_seat_h + gallop_bob
			if host.get("_boy_carry_spr") != null and host._boy_carry_spr.visible:
				host._boy_carry_spr.position.y += base_seat_h + gallop_bob
			if host.get("_comp_spr") != null and host._comp_spr.visible:
				var back_left2 := -Vector2.from_angle(hhdg) * 40.0 + Vector2(-sin(hhdg), cos(hhdg)) * -32.0
				host._comp_spr.position = to_3d_cb.call(hpos2 + back_left2, ground_y_cb.call(hpos2 + back_left2))
			reins_mi.visible = (dir_key != "down" and dir_key != "up")
			if reins_mi.visible:
				_draw_reins(horse["reins_imm"], horse["rein_mat"], seat3 + Vector3(0.0, 0.46, 0.0), hhdg, h3, hhdg, clampf(rear_t * 2.0, 0.0, 1.0))
		else:
			reins_mi.visible = false

	# Soft hoof dust / mud kick-up (fuller plume during Sprint Gallop & Back Kick)
	var d_mat: StandardMaterial3D = horse["dust_mat"]
	d_mat.albedo_color = Color(0.28, 0.22, 0.18, 0.38 if is_gallop else 0.30) if wetness > 0.25 else Color(0.66, 0.58, 0.46, 0.36 if is_gallop else 0.26)
	var dust: Array = horse["dust"]
	for di in range(dust.size()):
		var dmi: MeshInstance3D = dust[di]
		var show_d := (kind == 3) and (is_gallop or spd > 180.0 or kick_t > 0.05)
		dmi.visible = show_d
		if show_d:
			var back := Vector3(-cos(hhdg), 0.0, -sin(hhdg)) * (0.45 + float(di) * (0.28 if is_gallop else 0.20))
			dmi.position = h3 + back + Vector3(sin(t_now * 15.0 + float(di)) * 0.18, 0.08 + float(di) * 0.06, cos(t_now * 13.0 + float(di)) * 0.18)
			var dsc := 1.25 if is_gallop else 0.90
			dmi.scale = Vector3(dsc, dsc, dsc)


static func _draw_reins(imm: ImmediateMesh, mat: Material, hand3: Vector3, rider_hdg: float, horse3: Vector3, hhdg: float, rear_f: float) -> void:
	imm.clear_surfaces()
	var wr := Vector3(-sin(rider_hdg), 0.0, cos(rider_hdg))
	var hr := Vector3(-sin(hhdg), 0.0, cos(hhdg))
	var hfwd := Vector3(cos(hhdg), 0.0, sin(hhdg))
	var bit_center := horse3 + hfwd * (0.52 - rear_f * 0.18) + Vector3(0.0, 0.92 + rear_f * 0.36, 0.0)
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for side: float in [-1.0, 1.0]:
		var p0 := hand3 + wr * (side * 0.10)
		var p1 := bit_center + hr * (side * 0.08)
		var prev := p0
		for k in range(1, 5):
			var s := float(k) / 4.0
			var cur := p0.lerp(p1, s) - Vector3(0.0, sin(s * PI) * 0.14, 0.0)
			var w := Vector3(0.0, 0.015, 0.0)
			imm.surface_add_vertex(prev - w); imm.surface_add_vertex(prev + w); imm.surface_add_vertex(cur + w)
			imm.surface_add_vertex(prev - w); imm.surface_add_vertex(cur + w); imm.surface_add_vertex(cur - w)
			prev = cur
	imm.surface_end()


static func build_track_pool(parent: Node3D, count: int = 32) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 0.015, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 0.14, 0.10, 0.32)
	for _i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		parent.add_child(mi)
		pool.append({"mi": mi, "pos2": Vector2.ZERO, "age": 99.0, "max_age": 4.5, "active": false})
	return pool


static func update_tracks(pool: Array[Dictionary], delta: float, active_points: Array, to_3d_cb: Callable, ground_y_cb: Callable) -> int:
	var cursor := -1
	var max_age := 0.0
	for i in range(pool.size()):
		var tr: Dictionary = pool[i]
		if bool(tr["active"]):
			var n_age: float = float(tr["age"]) + delta
			tr["age"] = n_age
			if n_age >= float(tr["max_age"]):
				tr["active"] = false
				(tr["mi"] as MeshInstance3D).visible = false
			else:
				var f := 1.0 - n_age / float(tr["max_age"])
				(tr["mi"] as MeshInstance3D).scale = Vector3(f, 1.0, f)
		if not bool(tr["active"]) and cursor < 0:
			cursor = i
		elif float(tr["age"]) > max_age:
			max_age = float(tr["age"])
			if cursor < 0:
				cursor = i

	for pt in active_points:
		var p2: Vector2 = pt["pos2"]
		var hdg: float = float(pt["hdg"])
		var too_close := false
		for tr: Dictionary in pool:
			if bool(tr["active"]) and (tr["pos2"] as Vector2).distance_squared_to(p2) < 196.0:
				too_close = true
				break
		if too_close:
			continue
		if cursor < 0:
			cursor = 0
		var slot: Dictionary = pool[cursor]
		slot["active"] = true
		slot["age"] = 0.0
		slot["pos2"] = p2
		var mi: MeshInstance3D = slot["mi"]
		mi.visible = true
		mi.position = to_3d_cb.call(p2, float(ground_y_cb.call(p2)) + 0.018)
		mi.rotation = Vector3(0.0, -hdg, 0.0)
		mi.scale = Vector3.ONE
		cursor = (cursor + 1) % pool.size()
	return cursor
