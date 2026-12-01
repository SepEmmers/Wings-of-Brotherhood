extends RefCounted

## 3D Combat, Rope Throw, Grapple-Winch, Enemy Telegraph & Sandbox Physics FX
## Builds & syncs crisp 3D sweeping slash crescents, dodge-roll dust puffs,
## airborne winch-dash arcs + shadow pinning, 18-segment wavy 3D ropes with
## 4 unique knot heads, TOTK catenary tethers/thrown props, and enemy combat cues.

const PropFactory := preload("res://scripts/hd2d/HD2DPropFactory.gd")
const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const FIRE_SHADER := preload("res://assets/shaders/hd2d_dragon_fire.gdshader")

const MAX_DUST_SLOTS := 4
const MAX_TETHER_SLOTS := 8
const MAX_SB_PROP_SLOTS := 20
const MAX_FIRE_SLOTS := 14
const MAX_BLAST_SLOTS := 4


static func _unlit_mat(col: Color, alpha_blend: bool = true, double_sided: bool = true, additive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if alpha_blend:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static func _build_crescent_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var segs := 18
	var span := deg_to_rad(132.0)
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := -span * 0.5 + span * t0
		var a1 := -span * 0.5 + span * t1
		var taper0 := sin(t0 * PI)
		var taper1 := sin(t1 * PI)
		var r_out0 := 1.05
		var r_in0 := lerpf(1.03, 0.48, taper0)
		var r_out1 := 1.05
		var r_in1 := lerpf(1.03, 0.48, taper1)

		var o0 := Vector3(cos(a0) * r_out0, 0.0, sin(a0) * r_out0)
		var i0 := Vector3(cos(a0) * r_in0, 0.0, sin(a0) * r_in0)
		var o1 := Vector3(cos(a1) * r_out1, 0.0, sin(a1) * r_out1)
		var i1 := Vector3(cos(a1) * r_in1, 0.0, sin(a1) * r_in1)

		var c_out0 := Color(1.0, 0.98, 0.88, clampf(0.4 + taper0 * 0.6, 0.0, 1.0))
		var c_in0 := Color(0.96, 0.82, 0.42, taper0 * 0.55)
		var c_out1 := Color(1.0, 0.98, 0.88, clampf(0.4 + taper1 * 0.6, 0.0, 1.0))
		var c_in1 := Color(0.96, 0.82, 0.42, taper1 * 0.55)

		verts.append(o0); cols.append(c_out0)
		verts.append(o1); cols.append(c_out1)
		verts.append(i0); cols.append(c_in0)

		verts.append(i0); cols.append(c_in0)
		verts.append(o1); cols.append(c_out1)
		verts.append(i1); cols.append(c_in1)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _write_ribbon_3d(imm: ImmediateMesh, mat: Material, pts: PackedVector3Array, half_w: float) -> void:
	imm.clear_surfaces()
	if pts.size() < 2:
		return
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := b - a
		if seg.length_squared() < 0.00001:
			continue
		var side := seg.cross(Vector3.UP)
		if side.length_squared() < 0.00001:
			side = Vector3.RIGHT
		side = side.normalized() * half_w
		var up_v := Vector3(0.0, half_w * 0.78, 0.0)
		# Horizontal ribbon quad
		imm.surface_add_vertex(a - side)
		imm.surface_add_vertex(a + side)
		imm.surface_add_vertex(b + side)
		imm.surface_add_vertex(a - side)
		imm.surface_add_vertex(b + side)
		imm.surface_add_vertex(b - side)
		# Vertical cross ribbon quad so rope stays thick from side/low angles
		imm.surface_add_vertex(a - up_v)
		imm.surface_add_vertex(a + up_v)
		imm.surface_add_vertex(b + up_v)
		imm.surface_add_vertex(a - up_v)
		imm.surface_add_vertex(b + up_v)
		imm.surface_add_vertex(b - up_v)
	imm.surface_end()


static func build_slash_and_dodge_rig(world_3d: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "CombatFXRoot"
	world_3d.add_child(root)

	var blade_mi := MeshInstance3D.new()
	blade_mi.mesh = _build_crescent_mesh()
	var bmat := _unlit_mat(Color(1.0, 0.96, 0.80, 0.94), true, true, false)
	bmat.vertex_color_use_as_albedo = true
	blade_mi.material_override = bmat
	blade_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade_mi.visible = false
	root.add_child(blade_mi)

	var glint_mi := MeshInstance3D.new()
	var gmesh := SphereMesh.new()
	gmesh.radius = 0.14
	gmesh.height = 0.28
	glint_mi.mesh = gmesh
	glint_mi.material_override = _unlit_mat(Color(1.0, 0.94, 0.62, 0.85), true, false, true)
	glint_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint_mi.visible = false
	root.add_child(glint_mi)

	var dust_puffs: Array[MeshInstance3D] = []
	var dmesh := SphereMesh.new()
	dmesh.radius = 0.12
	dmesh.height = 0.18
	dmesh.radial_segments = 8
	dmesh.rings = 4
	for _i in range(MAX_DUST_SLOTS):
		var dmi := MeshInstance3D.new()
		dmi.mesh = dmesh
		dmi.material_override = _unlit_mat(Color(0.84, 0.78, 0.66, 0.55), true, false, false)
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dmi.visible = false
		root.add_child(dmi)
		dust_puffs.append(dmi)

	return {
		"root": root,
		"blade_mi": blade_mi,
		"blade_mat": bmat,
		"glint_mi": glint_mi,
		"dust_puffs": dust_puffs,
	}


static func sync_player_combat_fx(
	rig: Dictionary,
	p: CharacterBody2D,
	boy_spr: Sprite3D,
	ground_y: float,
	to_3d_cb: Callable,
	px_per_m: float,
	cam_yaw_rad: float
) -> void:
	if rig.is_empty() or p == null or boy_spr == null:
		return
	var show_p := p.visible and not bool(p.get("cutscene_hidden"))

	# 1. Airborne Grapple Winch Lift + Contact Shadow Pin
	var winch_on := bool(p.get("winch_dash_active"))
	var lift_m := (float(p.get("winch_dash_lift_px")) / px_per_m) if winch_on else 0.0
	var dodge_t := float(p.get("dodge_timer"))
	var dodge_dur := maxf(0.01, float(p.get("dodge_duration")))
	var k_timer := float(p.get("knife_timer"))
	var k_dur := maxf(0.01, float(p.get("knife_duration")))

	var extra_y := lift_m
	if show_p and dodge_t > 0.0:
		var rp := 1.0 - (dodge_t / dodge_dur)
		extra_y += sin(rp * PI) * 0.16
		var ddir2 := Vector2(p.get("dodge_dir")).rotated(cam_yaw_rad)
		boy_spr.rotation.z = (-rp * TAU * 0.55) if ddir2.x >= 0.0 else (rp * TAU * 0.55)
		boy_spr.rotation.x = 0.22
	elif show_p and winch_on and String(p.get("winch_dash_phase")) == "fly":
		var fdir2 := Vector2(p.get("facing")).rotated(cam_yaw_rad)
		boy_spr.rotation.z = -fdir2.x * 0.22
		boy_spr.rotation.x = 0.18
	elif show_p and k_timer > 0.0:
		var kdir2 := Vector2(p.get("knife_dir")).rotated(cam_yaw_rad)
		boy_spr.rotation.z = -kdir2.x * 0.18
		boy_spr.rotation.x = kdir2.y * 0.12
	else:
		boy_spr.rotation = Vector3.ZERO

	boy_spr.position = to_3d_cb.call(p.position, ground_y + extra_y)
	var shadow := boy_spr.get_node_or_null("ContactShadow") as MeshInstance3D
	if shadow != null:
		shadow.position.y = -extra_y + 0.034
		var sh_sc := clampf(1.0 - extra_y * 0.35, 0.52, 1.0)
		shadow.scale = Vector3(sh_sc, 1.0, sh_sc)

	# 2. Sweeping 3D Crescent Knife Slash (3-step combo)
	var blade_mi: MeshInstance3D = rig["blade_mi"]
	var blade_mat: StandardMaterial3D = rig["blade_mat"]
	var glint_mi: MeshInstance3D = rig["glint_mi"]
	if show_p and k_timer > 0.0:
		var kp := clampf(1.0 - (k_timer / k_dur), 0.0, 1.0)
		var step_i := int(p.get("_slash_step"))
		var k_dir := Vector2(p.get("knife_dir")).normalized()
		var base_yaw := atan2(-k_dir.y, k_dir.x)
		var swing_sign := -1.0 if step_i == 1 else 1.0
		var sweep_yaw := base_yaw + swing_sign * lerpf(-1.15, 1.15, kp)
		var combo_sc := 1.38 if step_i == 2 else 1.06

		blade_mi.visible = true
		blade_mi.position = to_3d_cb.call(p.position + k_dir * 10.0, ground_y + 0.56 + extra_y)
		blade_mi.rotation = Vector3(0.0, sweep_yaw, 0.0)
		blade_mi.scale = Vector3(combo_sc, 1.0, combo_sc * swing_sign)
		var fade := clampf(1.0 - maxf(0.0, kp - 0.55) / 0.45, 0.0, 1.0)
		blade_mat.albedo_color = Color(1.0, 0.86, 0.46, 0.94 * fade) if step_i == 2 else Color(0.98, 0.96, 0.88, 0.88 * fade)

		var tip_dir := Vector3(cos(sweep_yaw), 0.0, -sin(sweep_yaw))
		glint_mi.visible = true
		glint_mi.position = blade_mi.position + tip_dir * (0.98 * combo_sc)
		var g_sc := (0.95 + 0.35 * sin(kp * PI)) * fade
		glint_mi.scale = Vector3.ONE * maxf(0.1, g_sc)
	else:
		blade_mi.visible = false
		glint_mi.visible = false

	# 3. Dodge Roll Heel-Dust Puffs
	var puffs: Array = rig["dust_puffs"]
	if show_p and dodge_t > 0.0:
		var rp := clampf(1.0 - (dodge_t / dodge_dur), 0.0, 1.0)
		var back := -Vector2(p.get("dodge_dir")).normalized()
		for i in range(puffs.size()):
			var dmi: MeshInstance3D = puffs[i]
			var offset_px := 10.0 + float(i) * 11.0 + rp * 12.0
			var side_px := sin(float(i) * 2.2) * 6.0
			var perp := Vector2(-back.y, back.x)
			var dpos2 := p.position + back * offset_px + perp * side_px
			dmi.visible = true
			dmi.position = to_3d_cb.call(dpos2, ground_y + 0.14 + float(i) * 0.04)
			var dsc := clampf((1.15 - float(i) * 0.18) * (1.0 - rp * 0.65), 0.2, 1.2)
			dmi.scale = Vector3.ONE * dsc
	else:
		for dmi: MeshInstance3D in puffs:
			dmi.visible = false


static func build_rope_rig(world_3d: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "RopeFXRoot"
	world_3d.add_child(root)

	var main_imm := ImmediateMesh.new()
	var main_mi := MeshInstance3D.new()
	main_mi.mesh = main_imm
	main_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hemp_mat := _unlit_mat(Color(0.84, 0.68, 0.36), false, true)
	var emerald_mat := _unlit_mat(Color(0.32, 0.78, 0.56), false, true)
	main_mi.visible = false
	root.add_child(main_mi)

	var sec_imm := ImmediateMesh.new()
	var sec_mi := MeshInstance3D.new()
	sec_mi.mesh = sec_imm
	sec_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gold_mat := _unlit_mat(Color(0.96, 0.80, 0.36), false, true)
	sec_mi.visible = false
	root.add_child(sec_mi)

	var coil := MeshInstance3D.new()
	var ctm := TorusMesh.new()
	ctm.inner_radius = 0.14
	ctm.outer_radius = 0.22
	ctm.rings = 16
	ctm.ring_segments = 6
	coil.mesh = ctm
	coil.material_override = hemp_mat
	coil.visible = false
	root.add_child(coil)

	var ring_tip := MeshInstance3D.new()
	var rtm := TorusMesh.new()
	rtm.inner_radius = 0.16
	rtm.outer_radius = 0.24
	rtm.rings = 20
	rtm.ring_segments = 6
	ring_tip.mesh = rtm
	ring_tip.material_override = _unlit_mat(Color(0.95, 0.82, 0.44), false, true)
	ring_tip.visible = false
	root.add_child(ring_tip)

	var grapple_hook := Node3D.new()
	grapple_hook.visible = false
	var brass_m := _unlit_mat(Color(0.94, 0.78, 0.36), false, false)
	var hub := MeshInstance3D.new()
	var hbm := SphereMesh.new()
	hbm.radius = 0.08
	hbm.height = 0.16
	hub.mesh = hbm
	hub.material_override = brass_m
	grapple_hook.add_child(hub)
	var pr_box := BoxMesh.new()
	pr_box.size = Vector3(0.05, 0.05, 0.24)
	for pi in range(3):
		var a := float(pi) * (TAU / 3.0)
		var prong := MeshInstance3D.new()
		prong.mesh = pr_box
		prong.material_override = brass_m
		prong.position = Vector3(cos(a) * 0.10, 0.0, sin(a) * 0.10)
		prong.rotation.y = -a + PI * 0.5
		grapple_hook.add_child(prong)
	root.add_child(grapple_hook)

	var latch_ring := MeshInstance3D.new()
	var ltm := TorusMesh.new()
	ltm.inner_radius = 0.18
	ltm.outer_radius = 0.27
	ltm.rings = 20
	ltm.ring_segments = 6
	latch_ring.mesh = ltm
	latch_ring.material_override = _unlit_mat(Color(1.0, 0.86, 0.42), false, true)
	latch_ring.visible = false
	root.add_child(latch_ring)

	var pulled_crate := PropFactory.build_prop_3d("prop_crate.png", 0.036, 0.0)
	pulled_crate.visible = false
	root.add_child(pulled_crate)

	return {
		"root": root,
		"main_imm": main_imm,
		"main_mi": main_mi,
		"sec_imm": sec_imm,
		"sec_mi": sec_mi,
		"hemp_mat": hemp_mat,
		"emerald_mat": emerald_mat,
		"gold_mat": gold_mat,
		"coil": coil,
		"ring_tip": ring_tip,
		"grapple_hook": grapple_hook,
		"latch_ring": latch_ring,
		"pulled_crate": pulled_crate,
	}


static func sync_rope_fx(
	rig: Dictionary,
	p: CharacterBody2D,
	boy_spr: Sprite3D,
	ground_y: float,
	to_3d_cb: Callable,
	ground_y_cb: Callable,
	px_per_m: float
) -> void:
	if rig.is_empty() or p == null or boy_spr == null:
		return
	var show_p := p.visible and not bool(p.get("cutscene_hidden"))
	var main_mi: MeshInstance3D = rig["main_mi"]
	var sec_mi: MeshInstance3D = rig["sec_mi"]
	var main_imm: ImmediateMesh = rig["main_imm"]
	var sec_imm: ImmediateMesh = rig["sec_imm"]
	var coil: MeshInstance3D = rig["coil"]
	var ring_tip: MeshInstance3D = rig["ring_tip"]
	var grapple_hook: Node3D = rig["grapple_hook"]
	var latch_ring: MeshInstance3D = rig["latch_ring"]
	var pulled_crate: Node3D = rig["pulled_crate"]

	coil.visible = false
	ring_tip.visible = false
	grapple_hook.visible = false
	latch_ring.visible = false
	pulled_crate.visible = false

	if show_p and bool(p.get("winch_dash_active")):
		var post2 := Vector2(p.get("winch_dash_post"))
		var post_y: float = float(ground_y_cb.call(post2)) + 0.72
		var p_hand := boy_spr.position + Vector3(0.0, 0.56, 0.0)
		var p_anchor: Vector3 = to_3d_cb.call(post2, post_y)
		var pts := PackedVector3Array()
		for i in range(9):
			var s := float(i) / 8.0
			var sag := -sin(s * PI) * (0.04 if String(p.get("winch_dash_phase")) == "fly" else 0.14)
			pts.append(p_hand.lerp(p_anchor, s) + Vector3(0.0, sag, 0.0))
		main_mi.visible = true
		_write_ribbon_3d(main_imm, rig["emerald_mat"], pts, 0.036)
		sec_mi.visible = false
		latch_ring.visible = true
		latch_ring.position = p_anchor
		var lsc := 1.25 if String(p.get("winch_dash_phase")) == "latch" else 0.95
		latch_ring.scale = Vector3(lsc, lsc, lsc)
		return

	var r_timer := float(p.get("rope_timer"))
	if not show_p or r_timer <= 0.0:
		main_mi.visible = false
		sec_mi.visible = false
		return

	var r_dur := maxf(0.01, float(p.get("rope_duration")))
	var rp := clampf(1.0 - (r_timer / r_dur), 0.0, 1.0)
	var r_dir2 := Vector2(p.get("rope_dir")).normalized()
	var knot_id := String(p.get("active_throw_knot"))
	var hand3 := boy_spr.position + Vector3(r_dir2.x * 0.22, 0.58, r_dir2.y * 0.22)

	if rp < 0.18:
		main_mi.visible = false
		sec_mi.visible = false
		coil.visible = true
		var spin_ang := (rp / 0.18) * TAU * 1.6
		coil.position = hand3 + Vector3(cos(spin_ang) * 0.24, 0.24, sin(spin_ang) * 0.20)
		coil.rotation.y = -spin_ang
		return

	var flight_p := (rp - 0.18) / 0.82
	var reach_frac := sin(minf(1.0, flight_p * 1.35) * PI * 0.5) if flight_p < 0.38 else maxf(0.0, 1.0 - (flight_p - 0.38) / 0.62)
	var r_max := float(p.get("rope_max_dist"))
	var tip2 := p.position + r_dir2 * (reach_frac * r_max)
	var tip3: Vector3 = to_3d_cb.call(tip2, ground_y + 0.56)
	var perp3 := Vector3(-r_dir2.y, 0.0, r_dir2.x).normalized()
	var wave_amp := ((1.0 - flight_p) * 0.36 if flight_p < 0.36 else 0.05) * (0.6 if knot_id == "dragon_splice" else 1.0)

	var pts := PackedVector3Array()
	var pts2 := PackedVector3Array()
	var segs := 18
	for i in range(segs + 1):
		var s := float(i) / float(segs)
		var base := hand3.lerp(tip3, s)
		var wv := sin(s * PI * 2.5 - rp * 18.0) * wave_amp * sin(s * PI)
		var arch := sin(s * PI) * (0.22 if flight_p < 0.38 else 0.04)
		pts.append(base + perp3 * wv + Vector3(0.0, arch, 0.0))
		if knot_id == "dragon_splice":
			var wv2 := -sin(s * PI * 3.0 - rp * 20.0) * 0.30 * sin(s * PI)
			pts2.append(base + perp3 * wv2 + Vector3(0.0, arch * 0.8, 0.0))

	var mat_use: Material = rig["emerald_mat"] if knot_id == "dragon_splice" else rig["hemp_mat"]
	main_mi.visible = true
	_write_ribbon_3d(main_imm, mat_use, pts, 0.036)

	if knot_id == "dragon_splice":
		sec_mi.visible = true
		_write_ribbon_3d(sec_imm, rig["gold_mat"], pts2, 0.024)
	else:
		sec_mi.visible = false

	match knot_id:
		"bruges_whipping":
			grapple_hook.visible = true
			grapple_hook.position = tip3
			grapple_hook.rotation.y = rp * 20.0
		"bowline":
			ring_tip.visible = true
			ring_tip.position = tip3
			var lsc := 0.9 + sin(minf(1.0, flight_p * 1.5) * PI) * 1.15
			ring_tip.scale = Vector3(lsc, 1.0, lsc)
		"dragon_splice":
			latch_ring.visible = true
			latch_ring.position = tip3
			latch_ring.scale = Vector3(1.15, 1.15, 1.15)
		_:
			ring_tip.visible = true
			ring_tip.position = tip3
			ring_tip.scale = Vector3(0.85, 0.85, 0.85)

	if bool(p.get("pulled_crate_active")):
		pulled_crate.visible = true
		pulled_crate.position = tip3 - Vector3(0.0, 0.24, 0.0)


static func build_sandbox_rig(world_3d: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "SandboxFXRoot"
	world_3d.add_child(root)

	var tethers: Array[Dictionary] = []
	var rope_mat := _unlit_mat(Color(0.82, 0.66, 0.36), false, true)
	var tense_mat := _unlit_mat(Color(0.98, 0.62, 0.26), false, true)
	for _ti in range(MAX_TETHER_SLOTS):
		var imm := ImmediateMesh.new()
		var mi := MeshInstance3D.new()
		mi.mesh = imm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		root.add_child(mi)
		tethers.append({"imm": imm, "mi": mi})

	var fire_tongue_q := QuadMesh.new()
	fire_tongue_q.size = Vector2(0.76, 1.05)
	fire_tongue_q.subdivide_width = 2
	fire_tongue_q.subdivide_depth = 5
	var fire_tongue_mat := ShaderMaterial.new()
	fire_tongue_mat.shader = FIRE_SHADER
	fire_tongue_mat.set_shader_parameter("core_color", Color(1.0, 0.96, 0.72))
	fire_tongue_mat.set_shader_parameter("mid_color", Color(1.0, 0.48, 0.08))
	fire_tongue_mat.set_shader_parameter("edge_color", Color(0.84, 0.14, 0.02))
	fire_tongue_mat.set_shader_parameter("scroll_speed", 5.8)
	fire_tongue_mat.set_shader_parameter("intensity", 1.18)
	fire_tongue_mat.set_shader_parameter("turbulence", 0.58)
	fire_tongue_mat.set_shader_parameter("wave_amp", 0.14)
	fire_tongue_mat.set_shader_parameter("radial_mode", 0.0)

	var fire_pool_m := PlaneMesh.new()
	fire_pool_m.size = Vector2(1.45, 1.45)
	var fire_pool_mat := ShaderMaterial.new()
	fire_pool_mat.shader = FIRE_SHADER
	fire_pool_mat.set_shader_parameter("core_color", Color(1.0, 0.94, 0.66))
	fire_pool_mat.set_shader_parameter("mid_color", Color(1.0, 0.46, 0.08))
	fire_pool_mat.set_shader_parameter("edge_color", Color(0.80, 0.12, 0.02))
	fire_pool_mat.set_shader_parameter("scroll_speed", 4.6)
	fire_pool_mat.set_shader_parameter("intensity", 1.15)
	fire_pool_mat.set_shader_parameter("turbulence", 0.48)
	fire_pool_mat.set_shader_parameter("wave_amp", 0.05)
	fire_pool_mat.set_shader_parameter("radial_mode", 1.0)

	var props: Array[Dictionary] = []
	for _pi in range(MAX_SB_PROP_SLOTS):
		var p_node := Node3D.new()
		p_node.visible = false
		root.add_child(p_node)
		var flame := Node3D.new()
		for fi_c in range(2):
			var fq := MeshInstance3D.new()
			fq.mesh = fire_tongue_q
			fq.material_override = fire_tongue_mat
			fq.position = Vector3(0.0, 0.48, 0.0)
			fq.rotation_degrees = Vector3(0.0, 45.0 + float(fi_c) * 90.0, 0.0)
			fq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flame.add_child(fq)
		flame.visible = false
		p_node.add_child(flame)
		props.append({"node": p_node, "flame": flame, "sig": "", "mesh": null})

	var fires: Array[Node3D] = []
	for _fi in range(MAX_FIRE_SLOTS):
		var froot := Node3D.new()
		var fpool := MeshInstance3D.new()
		fpool.mesh = fire_pool_m
		fpool.material_override = fire_pool_mat
		fpool.position = Vector3(0.0, 0.06, 0.0)
		fpool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		froot.add_child(fpool)
		for fti in range(3):
			var ft := MeshInstance3D.new()
			ft.mesh = fire_tongue_q
			ft.material_override = fire_tongue_mat
			ft.position = Vector3(0.0, 0.56, 0.0)
			ft.rotation_degrees = Vector3(0.0, float(fti) * 60.0, 0.0)
			ft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			froot.add_child(ft)
		froot.visible = false
		root.add_child(froot)
		fires.append(froot)

	var blasts: Array[MeshInstance3D] = []
	var btm := TorusMesh.new()
	btm.inner_radius = 0.84
	btm.outer_radius = 1.00
	btm.rings = 24
	btm.ring_segments = 6
	for _bi in range(MAX_BLAST_SLOTS):
		var bmi := MeshInstance3D.new()
		bmi.mesh = btm
		bmi.material_override = _unlit_mat(Color(1.0, 0.68, 0.24, 0.72), true, true, true)
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.visible = false
		root.add_child(bmi)
		blasts.append(bmi)

	return {
		"root": root,
		"tethers": tethers,
		"props": props,
		"fires": fires,
		"blasts": blasts,
		"rope_mat": rope_mat,
		"tense_mat": tense_mat,
	}


static func sync_sandbox_fx(
	rig: Dictionary,
	region,
	to_3d_cb: Callable,
	ground_y_cb: Callable,
	px_per_m: float,
	t_now: float
) -> void:
	if rig.is_empty() or region == null or region.get("sandbox_physics") == null:
		return
	var sb = region.sandbox_physics

	# 1. Dynamic Sandbox Props (thrown arcs, burning crates/kegs)
	var prop_slots: Array = rig["props"]
	var pi := 0
	for p: Dictionary in sb.props:
		if pi >= prop_slots.size():
			break
		if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
			continue
		var slot: Dictionary = prop_slots[pi]
		pi += 1
		var node: Node3D = slot["node"]
		var tex_name := str(p.get("tex", "prop_crate.png"))
		var tint: Color = p.get("tint", Color.WHITE)
		var sig := "%s|%s" % [tex_name, tint.to_html(false)]
		if String(slot["sig"]) != sig:
			if slot["mesh"] is Node:
				(slot["mesh"] as Node).queue_free()
			var m3: Node3D
			if PropFactory.is_living_tex(tex_name) and region.get("assets") != null:
				m3 = HD2DLib.make_sprite3d(region.assets.get_tex(tex_name), tex_name, 0.056)
			else:
				m3 = PropFactory.build_prop_3d(tex_name, 0.044, 0.25 if bool(p.get("explosive", false)) else 0.0)
				if tint != Color.WHITE:
					for c in m3.get_children():
						if c is MeshInstance3D and (c as MeshInstance3D).material_override is StandardMaterial3D:
							var dup := ((c as MeshInstance3D).material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
							dup.albedo_color = dup.albedo_color * tint
							(c as MeshInstance3D).material_override = dup
			node.add_child(m3)
			slot["mesh"] = m3
			slot["sig"] = sig
		var p2 := Vector2(p.get("pos", Vector2.ZERO))
		var gy: float = float(ground_y_cb.call(p2))
		var zh: float = float(p.get("z_height", 0.0)) / px_per_m
		node.visible = true
		node.position = to_3d_cb.call(p2, gy + zh)
		var flame: Node3D = slot["flame"]
		var burn := float(p.get("burning_t", 0.0)) > 0.0
		flame.visible = burn
		if burn:
			var fsc := 0.92 + 0.24 * sin(t_now * 14.0 + float(pi))
			flame.position = Vector3(0.0, 0.24, 0.0)
			flame.scale = Vector3(fsc, fsc * 1.18, fsc)
	for rem_p in range(pi, prop_slots.size()):
		(prop_slots[rem_p]["node"] as Node3D).visible = false

	# 2. Catenary 3D Sandbox Ropes
	var tether_slots: Array = rig["tethers"]
	var ti := 0
	for t: Dictionary in sb.tethers:
		if ti >= tether_slots.size():
			break
		var a2: Vector2 = sb._get_endpoint_pos(region, t["a"])
		var b2: Vector2 = sb._get_endpoint_pos(region, t["b"])
		var a3: Vector3 = to_3d_cb.call(a2, float(ground_y_cb.call(a2)) + 0.55)
		var b3: Vector3 = to_3d_cb.call(b2, float(ground_y_cb.call(b2)) + 0.55)
		var dist := a2.distance_to(b2)
		var max_len := float(t.get("max_len", 84.0))
		var tense := dist > max_len * 0.96
		var slack := clampf((1.0 - dist / maxf(1.0, max_len)) * 0.35, 0.02, 0.32)
		var pts := PackedVector3Array()
		for k in range(11):
			var s := float(k) / 10.0
			pts.append(a3.lerp(b3, s) + Vector3(0.0, -sin(s * PI) * slack, 0.0))
		var ts: Dictionary = tether_slots[ti]
		ti += 1
		var mi: MeshInstance3D = ts["mi"]
		mi.visible = true
		_write_ribbon_3d(ts["imm"] as ImmediateMesh, rig["tense_mat"] if tense else rig["rope_mat"], pts, 0.032)
	for rem_t in range(ti, tether_slots.size()):
		(tether_slots[rem_t]["mi"] as MeshInstance3D).visible = false

	# 3. Animated Shader Fire Patches & Explosion Shockwaves
	var fire_slots: Array = rig["fires"]
	var fi := 0
	for fp: Dictionary in sb.fire_patches:
		if fi >= fire_slots.size():
			break
		var fpos2 := Vector2(fp.get("pos", Vector2.ZERO))
		var fnode: Node3D = fire_slots[fi]
		fi += 1
		fnode.visible = true
		fnode.position = to_3d_cb.call(fpos2, float(ground_y_cb.call(fpos2)) + 0.04)
		var life_f := clampf(float(fp.get("t", 1.0)) / maxf(0.1, float(fp.get("max_t", 5.5))), 0.25, 1.0)
		var rad := (float(fp.get("radius", fp.get("r", 28.0))) / px_per_m) * (1.05 + 0.16 * sin(t_now * 12.0 + float(fi))) * clampf(life_f * 1.35, 0.45, 1.0)
		fnode.scale = Vector3(rad, maxf(0.55, rad * 1.05), rad)
	for rem_f in range(fi, fire_slots.size()):
		(fire_slots[rem_f] as Node3D).visible = false

	var blast_slots: Array = rig["blasts"]
	var bi := 0
	for bf: Dictionary in sb.blast_fx:
		if bi >= blast_slots.size():
			break
		var bpos2 := Vector2(bf.get("pos", Vector2.ZERO))
		var t_l := float(bf.get("t", 0.0))
		var max_t := maxf(0.01, float(bf.get("max_t", 0.45)))
		var frac := clampf(1.0 - (t_l / max_t), 0.0, 1.0)
		var b_rad := lerpf(0.35, float(bf.get("r", 110.0)) / px_per_m, frac)
		var bmi: MeshInstance3D = blast_slots[bi]
		bi += 1
		bmi.visible = true
		bmi.position = to_3d_cb.call(bpos2, float(ground_y_cb.call(bpos2)) + 0.22)
		bmi.scale = Vector3(b_rad, 0.4, b_rad)
		(bmi.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.68, 0.24, (1.0 - frac) * 0.85)
	for rem_b in range(bi, blast_slots.size()):
		(blast_slots[rem_b] as MeshInstance3D).visible = false


static func create_enemy_overlay(world_3d: Node3D) -> Dictionary:
	var root := Node3D.new()
	world_3d.add_child(root)

	var coil_mat := _unlit_mat(Color(0.95, 0.74, 0.28), false, true)
	var snare_mat := _unlit_mat(Color(0.38, 0.88, 0.66), false, true)
	var coils: Array[MeshInstance3D] = []
	var ctm := TorusMesh.new()
	ctm.inner_radius = 0.26
	ctm.outer_radius = 0.34
	ctm.rings = 18
	ctm.ring_segments = 6
	for cy: float in [0.46, 0.68]:
		var cmi := MeshInstance3D.new()
		cmi.mesh = ctm
		cmi.material_override = coil_mat
		cmi.position = Vector3(0.0, cy, 0.0)
		cmi.visible = false
		root.add_child(cmi)
		coils.append(cmi)

	var shield := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(0.42, 0.56, 0.09)
	shield.mesh = sbm
	shield.material_override = _unlit_mat(Color(0.72, 0.22, 0.20), false, false)
	shield.visible = false
	root.add_child(shield)

	var windup_ring := MeshInstance3D.new()
	var wtm := TorusMesh.new()
	wtm.inner_radius = 0.46
	wtm.outer_radius = 0.58
	wtm.rings = 24
	wtm.ring_segments = 6
	windup_ring.mesh = wtm
	windup_ring.material_override = _unlit_mat(Color(1.0, 0.32, 0.20, 0.86), true, true, true)
	windup_ring.position = Vector3(0.0, 0.08, 0.0)
	windup_ring.visible = false
	root.add_child(windup_ring)

	var aim_line := MeshInstance3D.new()
	var alm := BoxMesh.new()
	alm.size = Vector3(0.04, 0.04, 3.8)
	aim_line.mesh = alm
	aim_line.material_override = _unlit_mat(Color(1.0, 0.28, 0.22, 0.70), true, false, true)
	aim_line.visible = false
	root.add_child(aim_line)

	var hp_bg := MeshInstance3D.new()
	var bgm := BoxMesh.new()
	bgm.size = Vector3(0.64, 0.09, 0.05)
	hp_bg.mesh = bgm
	hp_bg.material_override = _unlit_mat(Color(0.10, 0.08, 0.12, 0.88), true, false)
	hp_bg.position = Vector3(0.0, 1.38, 0.0)
	hp_bg.visible = false
	root.add_child(hp_bg)

	var hp_fill := MeshInstance3D.new()
	var flm := BoxMesh.new()
	flm.size = Vector3(0.58, 0.06, 0.06)
	hp_fill.mesh = flm
	hp_fill.material_override = _unlit_mat(Color(0.92, 0.26, 0.22), false, false)
	hp_fill.position = Vector3(0.0, 1.38, 0.01)
	hp_fill.visible = false
	root.add_child(hp_fill)

	return {
		"root": root,
		"coils": coils,
		"coil_mat": coil_mat,
		"snare_mat": snare_mat,
		"shield": shield,
		"windup_ring": windup_ring,
		"aim_line": aim_line,
		"hp_bg": hp_bg,
		"hp_fill": hp_fill,
	}


static func sync_enemy_overlay(
	ov: Dictionary,
	e: Dictionary,
	spr: Sprite3D,
	ep3: Vector3,
	edir2: Vector2,
	t_now: float,
	cam_yaw_rad: float
) -> void:
	if ov.is_empty():
		return
	var root: Node3D = ov["root"]
	if spr == null or not spr.visible or int(e.get("hp", 0)) <= 0:
		root.visible = false
		return

	root.visible = true
	var hurt_t := float(e.get("hurt_flash", 0.0))
	var state := String(e.get("state", ""))
	var stun_t := float(e.get("stun", 0.0))
	var snared_t := float(e.get("snared_t", 0.0))
	var bound := bool(e.get("permanently_bound", false))

	# Hurt knockback hop + windup tremble on the 2D enemy sprite
	var lift := 0.0
	if hurt_t > 0.0:
		lift = sin(clampf(hurt_t / 0.25, 0.0, 1.0) * PI) * 0.24
		spr.rotation.z = sin(t_now * 42.0) * 0.14
	elif state == "windup":
		spr.rotation.z = sin(t_now * 28.0) * 0.07
	elif state == "lunge":
		lift = 0.12
		spr.rotation.z = -edir2.rotated(cam_yaw_rad).x * 0.20
	else:
		spr.rotation.z = 0.0
	spr.position = ep3 + Vector3(0.0, lift, 0.0)
	root.position = ep3

	# Bound / Snared 3D Rope Coils
	var show_coils := bound or snared_t > 0.0 or stun_t > 0.0
	var coil_mat: Material = ov["coil_mat"] if bound else ov["snare_mat"]
	for cmi: MeshInstance3D in ov["coils"]:
		cmi.visible = show_coils
		if show_coils:
			cmi.material_override = coil_mat
			cmi.rotation.y = t_now * (0.0 if bound else 3.2)

	# 3D Shield Badge
	var shield: MeshInstance3D = ov["shield"]
	var has_sh := bool(e.get("has_shield", false)) and not bound and snared_t <= 0.0 and stun_t <= 0.0
	shield.visible = has_sh
	if has_sh:
		var d3 := Vector3(edir2.x, 0.0, edir2.y).normalized()
		shield.position = d3 * 0.28 + Vector3(0.0, 0.56, 0.0)
		shield.look_at(ep3 + shield.position + d3, Vector3.UP)

	# Melee Windup / Lunge Ground Ring
	var wr: MeshInstance3D = ov["windup_ring"]
	var show_wr := (state == "windup" or state == "lunge") and stun_t <= 0.0 and not bound
	wr.visible = show_wr
	if show_wr:
		var pulse := 0.92 + 0.25 * sin(t_now * 16.0)
		wr.scale = Vector3(pulse, 1.0, pulse)

	# Crossbow Arbalester Aim Sight Line
	var al: MeshInstance3D = ov["aim_line"]
	var show_al := state == "aim" and stun_t <= 0.0 and not bound
	al.visible = show_al
	if show_al:
		var d3 := Vector3(edir2.x, 0.0, edir2.y).normalized()
		al.position = d3 * 1.95 + Vector3(0.0, 0.58, 0.0)
		al.look_at(ep3 + al.position + d3, Vector3.UP)

	# Segmented Enemy HP Bar
	var hp := int(e.get("hp", 0))
	var max_hp := maxi(hp, int(e.get("max_hp", 4 if String(e.get("kind", "")) == "shield" else 3)))
	var hp_bg: MeshInstance3D = ov["hp_bg"]
	var hp_fill: MeshInstance3D = ov["hp_fill"]
	var show_hp := hp < max_hp or hurt_t > 0.0 or state in ["windup", "lunge", "aim", "chase"]
	hp_bg.visible = show_hp
	hp_fill.visible = show_hp
	if show_hp:
		var frac := clampf(float(hp) / float(max_hp), 0.05, 1.0)
		hp_bg.rotation.y = cam_yaw_rad
		hp_fill.rotation.y = cam_yaw_rad
		hp_fill.scale = Vector3(frac, 1.0, 1.0)
