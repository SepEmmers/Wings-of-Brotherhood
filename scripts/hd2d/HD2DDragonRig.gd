class_name HD2DDragonRig
extends RefCounted

## Dedicated HD-2D visual rig for the Golden Dragon companion across Stages 1-4:
## - Stage-consistent pixel scaling & unified 8-way ground/flight/carry/action sprites
## - True world-Y elevation positioning + roof-projected winged dragon shadow
## - Diegetic ground/roof landing reticle ring + vertical altitude plumb shimmer
## - Seated rider positioning, wingbeat bounce, climb/dive pitch, bank roll & 3D reins
## - Multi-layer procedural shader Dragonfire Breath plume (core jet + billowing mantle +
##   crossed licking ribbons + 3D snout-to-ground aiming + dynamic OmniLight3D + impact bloom + 24 3D embers)
## - Multi-ring wing-gust shockwave, dive-slam shockwave, claw swoop ring & size-shift VFX

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const PropFactory := preload("res://scripts/hd2d/HD2DPropFactory.gd")
const FIRE_SHADER := preload("res://assets/shaders/hd2d_dragon_fire.gdshader")

const STAGE_PX_SIZES: Array[float] = [0.048, 0.046, 0.052, 0.058]
const STAGE_SHADOW_SCALES: Array[float] = [0.72, 0.96, 1.38, 1.78]
const EMBER_POOL_SIZE: int = 24

static var _shadow_tex: ImageTexture = null
static var _true_bot_pad_cache: Dictionary = {}
static var _opaque_h_cache: Dictionary = {}


static func _make_fire_shader_mat(
	core_col: Color,
	mid_col: Color,
	edge_col: Color,
	scroll_spd: float,
	intens: float,
	turb: float,
	wave_a: float,
	phase_off: float,
	radial: bool = false,
	cone: bool = false
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FIRE_SHADER
	mat.set_shader_parameter("core_color", core_col)
	mat.set_shader_parameter("mid_color", mid_col)
	mat.set_shader_parameter("edge_color", edge_col)
	mat.set_shader_parameter("scroll_speed", scroll_spd)
	mat.set_shader_parameter("intensity", intens)
	mat.set_shader_parameter("turbulence", turb)
	mat.set_shader_parameter("wave_amp", wave_a)
	mat.set_shader_parameter("phase_offset", phase_off)
	mat.set_shader_parameter("radial_mode", 1.0 if radial else 0.0)
	mat.set_shader_parameter("cone_mode", 1.0 if cone else 0.0)
	return mat


static func _make_open_flame_cone(r_snout: float, r_tip: float, length: float, segs: int = 16, rings: int = 8) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = r_tip
	cm.bottom_radius = r_snout
	cm.height = length
	cm.radial_segments = segs
	cm.rings = rings
	cm.cap_top = false
	cm.cap_bottom = false
	return cm


static func _get_claw_extra_m(tex: Texture2D, stage_px: float) -> float:
	if tex == null:
		return 0.0
	var key := tex.get_rid().get_id()
	var true_pad := 0
	if _true_bot_pad_cache.has(key):
		true_pad = int(_true_bot_pad_cache[key])
	else:
		var img := tex.get_image()
		if img != null and not img.is_empty():
			var w := img.get_width()
			var h := img.get_height()
			var bot_y := -1
			for y in range(h - 1, -1, -1):
				for x in range(w):
					if img.get_pixel(x, y).a > 0.15:
						bot_y = y
						break
				if bot_y >= 0:
					break
			true_pad = (h - 1) - bot_y if bot_y >= 0 else 0
		_true_bot_pad_cache[key] = true_pad
	var applied_pad := clampi(true_pad, 0, 6)
	return float(maxi(0, true_pad - applied_pad)) * stage_px


static func _estimate_cargo_height_m(tex: Texture2D, tex_name: String, pixel_size: float) -> float:
	var is_living: bool = tex_name.is_empty() or PropFactory.is_living_tex(tex_name) or PropFactory.is_flat_billboard_tex(tex_name)
	if not is_living:
		if tex_name.contains("barrel") or tex_name.contains("keg"):
			return 0.68
		if tex_name.contains("hay") or tex_name.contains("sack"):
			return 0.56
		return 0.64
	if tex == null:
		return 0.72
	var key := tex.get_rid().get_id()
	var op_h := 0
	if _opaque_h_cache.has(key):
		op_h = int(_opaque_h_cache[key])
	else:
		var img := tex.get_image()
		if img != null and not img.is_empty():
			var w := img.get_width()
			var h := img.get_height()
			var top_y := h
			var bot_y := -1
			for y in range(h):
				for x in range(w):
					if img.get_pixel(x, y).a > 0.15:
						if y < top_y:
							top_y = y
						if y > bot_y:
							bot_y = y
						break
			op_h = maxi(6, bot_y - top_y + 1) if bot_y >= top_y else h
		else:
			op_h = tex.get_height()
		_opaque_h_cache[key] = op_h
	return float(op_h) * pixel_size


static func _get_dragon_shadow_tex() -> ImageTexture:
	if _shadow_tex != null:
		return _shadow_tex
	const S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for py in range(S):
		for px in range(S):
			var nx := (float(px) + 0.5) / float(S) * 2.0 - 1.0
			var nz := (float(py) + 0.5) / float(S) * 2.0 - 1.0
			var az := absf(nz)
			var a := 0.0

			var d_torso := sqrt(pow((nx - 0.02) / 0.38, 2.0) + pow(nz / 0.19, 2.0))
			if d_torso < 1.0:
				a = maxf(a, clampf((1.0 - d_torso) * 2.4, 0.0, 1.0))

			if nx >= 0.24 and nx <= 0.76:
				var u := (nx - 0.24) / 0.52
				var hw := lerpf(0.125, 0.065, u)
				if u > 0.48 and u < 0.78:
					hw = 0.105
				if az <= hw:
					a = maxf(a, clampf(1.0 - (az / hw) * 0.30, 0.0, 1.0))

			if nx <= -0.22 and nx >= -0.94:
				var ut := (-0.22 - nx) / 0.72
				var tw := lerpf(0.10, 0.025, ut)
				if ut > 0.80:
					tw = maxf(tw, 0.11 * (1.0 - absf(ut - 0.89) / 0.11))
				if az <= tw:
					a = maxf(a, clampf(1.0 - (az / maxf(0.01, tw)) * 0.30, 0.0, 1.0))

			if az >= 0.10 and az <= 0.95:
				var w := (az - 0.10) / 0.85
				var front_x := lerpf(0.28, -0.04, w) - 0.05 * sin(w * PI)
				var scallop := 0.08 * absf(sin(w * PI * 3.0))
				var back_x := lerpf(-0.24, -0.62, pow(w, 0.85)) + scallop
				if nx <= front_x and nx >= back_x:
					var chord := clampf((front_x - nx) / maxf(0.05, front_x - back_x), 0.0, 1.0)
					var edge_feather := clampf((0.95 - az) * 8.0, 0.0, 1.0) * clampf(sin(chord * PI) * 1.9, 0.42, 1.0)
					a = maxf(a, edge_feather * 0.94)

			if a > 0.01:
				img.set_pixel(px, py, Color(0.02, 0.02, 0.05, clampf(a * 0.94, 0.0, 0.94)))
	_shadow_tex = ImageTexture.create_from_image(img)
	return _shadow_tex


static func build_rig(world_3d: Node3D, assets) -> Dictionary:
	var spr := HD2DLib.make_sprite3d(
		assets.get_tex("dragon_gold_s1_down_0.png"),
		"dragon_gold_s1_down_0.png",
		0.048,
		true,
		0.0,
		true,
		true,
		0.34,
		0.22
	)
	spr.visible = false
	world_3d.add_child(spr)

	var eat_morsel := HD2DLib.make_sprite3d(assets.get_tex("prop_meat_cut.png"), "prop_meat_cut.png", 0.044, false)
	eat_morsel.visible = false
	world_3d.add_child(eat_morsel)

	var gold_halo := HD2DLib.make_soft_glow_halo(Vector3.ZERO, 0.48, Color(0.98, 0.84, 0.34), 0.34)
	gold_halo.visible = false
	world_3d.add_child(gold_halo)

	var ember_orbs: Array[MeshInstance3D] = []
	for ei in range(EMBER_POOL_SIZE):
		var col := Color(1.0, 0.92, 0.56) if (ei % 3 == 0) else (Color(1.0, 0.58, 0.16) if (ei % 3 == 1) else Color(0.96, 0.28, 0.08))
		var orb := HD2DLib.make_glow_bulb(Vector3.ZERO, 0.08 + (0.04 if ei % 4 == 0 else 0.0), col, 3.2)
		orb.visible = false
		world_3d.add_child(orb)
		ember_orbs.append(orb)

	var airlift_spr := HD2DLib.make_sprite3d(assets.get_tex("animal_cow_0.png"), "animal_cow_0.png", 0.056, false)
	airlift_spr.visible = false
	world_3d.add_child(airlift_spr)

	# Crisp winged dragon silhouette shadow projected on ground or rooftop directly beneath the dragon
	var fshadow_mesh := PlaneMesh.new()
	fshadow_mesh.size = Vector2(3.0, 3.6)
	var fshadow_mat := StandardMaterial3D.new()
	fshadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fshadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fshadow_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	fshadow_mat.albedo_texture = _get_dragon_shadow_tex()
	fshadow_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.86)
	var flight_shadow := MeshInstance3D.new()
	flight_shadow.mesh = fshadow_mesh
	flight_shadow.material_override = fshadow_mat
	flight_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flight_shadow.visible = false
	world_3d.add_child(flight_shadow)

	# Diegetic ground/roof landing & claw-drop reticle ring + bullseye center ring
	var ret_mesh := TorusMesh.new()
	ret_mesh.inner_radius = 0.56
	ret_mesh.outer_radius = 0.66
	ret_mesh.rings = 28
	ret_mesh.ring_segments = 6
	var ret_mat := StandardMaterial3D.new()
	ret_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ret_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ret_mat.emission_enabled = true
	ret_mat.emission = Color(0.98, 0.84, 0.36)
	ret_mat.emission_energy_multiplier = 1.65
	ret_mat.albedo_color = Color(0.98, 0.84, 0.36, 0.72)
	var reticle_ring := MeshInstance3D.new()
	reticle_ring.mesh = ret_mesh
	reticle_ring.material_override = ret_mat
	reticle_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reticle_ring.visible = false
	world_3d.add_child(reticle_ring)

	var core_mesh := TorusMesh.new()
	core_mesh.inner_radius = 0.14
	core_mesh.outer_radius = 0.22
	core_mesh.rings = 20
	core_mesh.ring_segments = 6
	var reticle_core := MeshInstance3D.new()
	reticle_core.mesh = core_mesh
	reticle_core.material_override = ret_mat
	reticle_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reticle_core.visible = false
	world_3d.add_child(reticle_core)

	# Subtle vertical altitude plumb shimmer connecting ground reticle & airborne dragon
	var plumb_mesh := CylinderMesh.new()
	plumb_mesh.top_radius = 0.022
	plumb_mesh.bottom_radius = 0.038
	plumb_mesh.height = 1.0
	var plumb_mat := StandardMaterial3D.new()
	plumb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plumb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plumb_mat.emission_enabled = true
	plumb_mat.emission = Color(1.0, 0.88, 0.44)
	plumb_mat.emission_energy_multiplier = 1.35
	plumb_mat.albedo_color = Color(1.0, 0.88, 0.44, 0.20)
	var plumb_beam := MeshInstance3D.new()
	plumb_beam.mesh = plumb_mesh
	plumb_beam.material_override = plumb_mat
	plumb_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plumb_beam.visible = false
	world_3d.add_child(plumb_beam)

	# 3-ring Wing-Gust expanding hollow wind-shockwave rings
	var gust_rings: Array[MeshInstance3D] = []
	for gi in range(3):
		var gust_m := TorusMesh.new()
		gust_m.inner_radius = 0.95
		gust_m.outer_radius = 1.24
		gust_m.rings = 28
		gust_m.ring_segments = 6
		var gust_mat := StandardMaterial3D.new()
		gust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gust_mat.emission_enabled = true
		gust_mat.emission = Color(1.0, 0.92, 0.60)
		gust_mat.emission_energy_multiplier = 1.9 - float(gi) * 0.30
		gust_mat.albedo_color = Color(1.0, 0.96, 0.78, 0.54 - float(gi) * 0.12)
		var g_mi := MeshInstance3D.new()
		g_mi.mesh = gust_m
		g_mi.material_override = gust_mat
		g_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_mi.visible = false
		world_3d.add_child(g_mi)
		gust_rings.append(g_mi)

	# === VOLUMETRIC PROCEDURAL SHADER DRAGONFIRE BREATH RIG ===
	# Oriented with local -Z pointing from snout -> 3D ground/target impact point!
	var flame_root := Node3D.new()
	flame_root.name = "DragonFireBreathRoot"
	flame_root.visible = false
	world_3d.add_child(flame_root)

	# Layer 1: Bright Gold-White Inner Flame Jet (narrow at snout -> flaring into impact!)
	var core_mat := _make_fire_shader_mat(
		Color(1.0, 0.96, 0.72),
		Color(1.0, 0.58, 0.10),
		Color(0.84, 0.16, 0.03),
		10.5, 1.28, 0.42, 0.06, 0.0, false, true
	)
	var flame_core := MeshInstance3D.new()
	flame_core.mesh = _make_open_flame_cone(0.08, 0.52, 1.0, 14, 6)
	flame_core.material_override = core_mat
	flame_core.position = Vector3(0.0, 0.0, -0.5)
	flame_core.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	flame_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_root.add_child(flame_core)

	# Layer 2: Outer Billowing Molten Orange-Crimson Mantle
	var mantle_mat := _make_fire_shader_mat(
		Color(1.0, 0.76, 0.24),
		Color(0.96, 0.34, 0.05),
		Color(0.66, 0.08, 0.02),
		7.8, 1.12, 0.65, 0.14, 1.9, false, true
	)
	var flame_mantle := MeshInstance3D.new()
	flame_mantle.mesh = _make_open_flame_cone(0.14, 1.12, 1.0, 16, 8)
	flame_mantle.material_override = mantle_mat
	flame_mantle.position = Vector3(0.0, 0.0, -0.5)
	flame_mantle.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	flame_mantle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_root.add_child(flame_mantle)

	# Layer 3: Crossed Longitudinal Licking Flame Ribbons (billowing inside the cone!)
	var rib_mesh := QuadMesh.new()
	rib_mesh.size = Vector2(1.15, 1.0)
	rib_mesh.subdivide_width = 3
	rib_mesh.subdivide_depth = 8
	var rib_mat := _make_fire_shader_mat(
		Color(1.0, 0.86, 0.36),
		Color(0.98, 0.38, 0.05),
		Color(0.70, 0.09, 0.02),
		9.2, 1.06, 0.68, 0.14, 3.7, false, true
	)
	for ri in range(2):
		var rib := MeshInstance3D.new()
		rib.mesh = rib_mesh
		rib.material_override = rib_mat
		rib.position = Vector3(0.0, 0.0, -0.5)
		rib.rotation_degrees = Vector3(-90.0, 0.0, 0.0) if ri == 0 else Vector3(-90.0, 0.0, 90.0)
		rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame_root.add_child(rib)

	# Compact Snout Jaw Spark Bulb (kept unstretched in Z!)
	var snout_flash := HD2DLib.make_glow_bulb(Vector3(0.0, 0.0, -0.02), 0.16, Color(1.0, 0.88, 0.42), 2.4)
	snout_flash.scale = Vector3(1.0, 1.0, 0.14)
	flame_root.add_child(snout_flash)

	# Impact Ground / Roof Scorch Bloom & Rising Flame Tongues
	var flame_impact := Node3D.new()
	flame_impact.name = "DragonFireImpactRoot"
	flame_impact.visible = false
	world_3d.add_child(flame_impact)

	var impact_pool_m := PlaneMesh.new()
	impact_pool_m.size = Vector2(2.6, 2.6)
	var impact_pool_mat := _make_fire_shader_mat(
		Color(1.0, 0.90, 0.44),
		Color(0.98, 0.40, 0.06),
		Color(0.68, 0.09, 0.02),
		5.8, 1.18, 0.58, 0.06, 0.8, true
	)
	var impact_pool := MeshInstance3D.new()
	impact_pool.mesh = impact_pool_m
	impact_pool.material_override = impact_pool_mat
	impact_pool.position = Vector3(0.0, 0.08, 0.0)
	impact_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_impact.add_child(impact_pool)

	var tongue_q := QuadMesh.new()
	tongue_q.size = Vector2(1.75, 1.85)
	tongue_q.subdivide_width = 2
	tongue_q.subdivide_depth = 6
	var tongue_mat := _make_fire_shader_mat(
		Color(1.0, 0.88, 0.40),
		Color(0.96, 0.36, 0.05),
		Color(0.66, 0.08, 0.02),
		6.6, 1.15, 0.66, 0.15, 2.4, false
	)
	for ti in range(3):
		var tq := MeshInstance3D.new()
		tq.mesh = tongue_q
		tq.material_override = tongue_mat
		tq.position = Vector3(0.0, 0.92, 0.0)
		tq.rotation_degrees = Vector3(0.0, float(ti) * 60.0, 0.0)
		tq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame_impact.add_child(tq)

	# Dedicated Dynamic Fire OmniLight3D illuminating dragon, roofs & terrain in blazing amber-gold
	var flame_light := OmniLight3D.new()
	flame_light.light_color = Color(1.0, 0.62, 0.20)
	flame_light.light_energy = 4.2
	flame_light.omni_range = 12.5
	flame_light.omni_attenuation = 1.35
	flame_light.shadow_enabled = false
	flame_light.visible = false
	world_3d.add_child(flame_light)

	# Action / Claw-grab / Dive-slam / Size-shift expanding gold torus ring
	var act_m := TorusMesh.new()
	act_m.inner_radius = 0.72
	act_m.outer_radius = 0.88
	act_m.rings = 24
	act_m.ring_segments = 6
	var act_mat := StandardMaterial3D.new()
	act_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	act_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	act_mat.emission_enabled = true
	act_mat.emission = Color(1.0, 0.84, 0.30)
	act_mat.emission_energy_multiplier = 2.4
	act_mat.albedo_color = Color(1.0, 0.88, 0.36, 0.75)
	var action_ring := MeshInstance3D.new()
	action_ring.mesh = act_m
	action_ring.material_override = act_mat
	action_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	action_ring.visible = false
	world_3d.add_child(action_ring)

	# 3D Wingtip Cloud / Wind Slipstream Ribbons (Left & Right)
	var ribbon_mat := StandardMaterial3D.new()
	ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ribbon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ribbon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ribbon_mat.vertex_color_use_as_albedo = true
	ribbon_mat.albedo_color = Color.WHITE
	var ribbon_l_imm := ImmediateMesh.new()
	var ribbon_l_mi := MeshInstance3D.new()
	ribbon_l_mi.mesh = ribbon_l_imm
	ribbon_l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon_l_mi.visible = false
	world_3d.add_child(ribbon_l_mi)
	var ribbon_r_imm := ImmediateMesh.new()
	var ribbon_r_mi := MeshInstance3D.new()
	ribbon_r_mi.mesh = ribbon_r_imm
	ribbon_r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon_r_mi.visible = false
	world_3d.add_child(ribbon_r_mi)

	# 3D leather harness reins mesh when riding
	var reins_imm := ImmediateMesh.new()
	var reins_mat := StandardMaterial3D.new()
	reins_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	reins_mat.albedo_color = Color(0.32, 0.20, 0.12)
	reins_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var reins_mi := MeshInstance3D.new()
	reins_mi.mesh = reins_imm
	reins_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reins_mi.visible = false
	world_3d.add_child(reins_mi)

	return {
		"spr": spr,
		"eat_morsel": eat_morsel,
		"gold_halo": gold_halo,
		"ember_orbs": ember_orbs,
		"airlift_spr": airlift_spr,
		"airlift_tex_key": "",
		"flight_shadow": flight_shadow,
		"flight_shadow_mat": fshadow_mat,
		"reticle_ring": reticle_ring,
		"reticle_core": reticle_core,
		"reticle_mat": ret_mat,
		"plumb_beam": plumb_beam,
		"plumb_mat": plumb_mat,
		"gust_rings": gust_rings,
		"flame_cone": flame_root,
		"flame_core_mat": core_mat,
		"flame_mantle_mat": mantle_mat,
		"flame_rib_mat": rib_mat,
		"flame_impact": flame_impact,
		"flame_light": flame_light,
		"action_ring": action_ring,
		"action_mat": act_mat,
		"reins_mi": reins_mi,
		"reins_imm": reins_imm,
		"reins_mat": reins_mat,
		"ribbon_l_mi": ribbon_l_mi,
		"ribbon_l_imm": ribbon_l_imm,
		"ribbon_r_mi": ribbon_r_mi,
		"ribbon_r_imm": ribbon_r_imm,
		"ribbon_mat": ribbon_mat,
		"trail_l": [],
		"trail_r": [],
	}


static func hide_all(rig: Dictionary) -> void:
	if rig.is_empty():
		return
	for k: String in ["spr", "eat_morsel", "gold_halo", "airlift_spr", "flight_shadow", "reticle_ring", "reticle_core", "plumb_beam", "flame_cone", "flame_impact", "flame_light", "action_ring", "reins_mi", "ribbon_l_mi", "ribbon_r_mi"]:
		var node = rig.get(k)
		if node != null:
			node.visible = false
	(rig.get("trail_l", []) as Array).clear()
	(rig.get("trail_r", []) as Array).clear()
	for orb: MeshInstance3D in rig.get("ember_orbs", []):
		orb.visible = false
	for g_mi: MeshInstance3D in rig.get("gust_rings", []):
		g_mi.visible = false


static func draw_wingtip_ribbon(imm: ImmediateMesh, mat: Material, pts: Array, tint: Color, base_half_w: float) -> void:
	imm.clear_surfaces()
	var n: int = pts.size()
	if n < 2:
		return
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for i in range(n - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := b - a
		if seg.length_squared() < 0.0001:
			continue
		var t0 := float(i) / float(n - 1)
		var t1 := float(i + 1) / float(n - 1)
		var w0 := base_half_w * clampf(t0 * 1.15, 0.06, 1.0)
		var w1 := base_half_w * clampf(t1 * 1.15, 0.06, 1.0)
		var c0 := Color(tint.r, tint.g, tint.b, tint.a * pow(t0, 1.45))
		var c1 := Color(tint.r, tint.g, tint.b, tint.a * pow(t1, 1.45))
		var side := seg.cross(Vector3.UP)
		if side.length_squared() < 0.0001:
			side = Vector3.RIGHT
		side = side.normalized()
		var up_v := Vector3(0.0, 1.0, 0.0)
		# Horizontal wind ribbon
		var sa0 := side * w0; var sa1 := side * w1
		imm.surface_set_color(c0); imm.surface_add_vertex(a - sa0)
		imm.surface_set_color(c0); imm.surface_add_vertex(a + sa0)
		imm.surface_set_color(c1); imm.surface_add_vertex(b + sa1)
		imm.surface_set_color(c0); imm.surface_add_vertex(a - sa0)
		imm.surface_set_color(c1); imm.surface_add_vertex(b + sa1)
		imm.surface_set_color(c1); imm.surface_add_vertex(b - sa1)
		# Subtle vertical cross-fin for low/side camera readability
		var va0 := up_v * (w0 * 0.65); var va1 := up_v * (w1 * 0.65)
		imm.surface_set_color(c0); imm.surface_add_vertex(a - va0)
		imm.surface_set_color(c0); imm.surface_add_vertex(a + va0)
		imm.surface_set_color(c1); imm.surface_add_vertex(b + va1)
		imm.surface_set_color(c0); imm.surface_add_vertex(a - va0)
		imm.surface_set_color(c1); imm.surface_add_vertex(b + va1)
		imm.surface_set_color(c1); imm.surface_add_vertex(b - va1)
	imm.surface_end()


static func _dir_from_view(v_cam: Vector2) -> Dictionary:
	var dir_key := "down"
	var flip_x := false
	if absf(v_cam.x) > 0.30 and absf(v_cam.y) > 0.30:
		dir_key = "diag_down" if v_cam.y >= 0.0 else "diag_up"
		flip_x = v_cam.x < 0.0
	elif absf(v_cam.x) > absf(v_cam.y) * 1.05:
		dir_key = "side"
		flip_x = v_cam.x < 0.0
	elif v_cam.y < 0.0:
		dir_key = "up"
	return {"dir": dir_key, "flip_x": flip_x}


static func _draw_reins(imm: ImmediateMesh, mat: Material, boy_pos: Vector3, rider_hdg: float, comp_pos: Vector3, d_hdg: float, stage: int, alt_m: float, swoop_dip: float) -> void:
	imm.clear_surfaces()
	var wr := Vector3(-sin(rider_hdg), 0.0, cos(rider_hdg))
	var hr := Vector3(-sin(d_hdg), 0.0, cos(d_hdg))
	var hfwd := Vector3(cos(d_hdg), 0.0, sin(d_hdg))
	var collar_fwd := 0.38 if stage == 3 else 0.50
	var collar_y := (0.68 if stage == 3 else 0.90) - swoop_dip * 0.25
	var neck_anchor := comp_pos + hfwd * collar_fwd + Vector3(0.0, collar_y, 0.0)
	var hands_center := boy_pos + Vector3(0.0, 0.42 if alt_m > 0.1 else 0.44, 0.0)
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for side: float in [-1.0, 1.0]:
		var p0 := hands_center + wr * (side * 0.09)
		var p1 := neck_anchor + hr * (side * 0.08)
		var prev := p0
		for k in range(1, 5):
			var s := float(k) / 4.0
			var cur := p0.lerp(p1, s) - Vector3(0.0, sin(s * PI) * 0.10, 0.0)
			var w := Vector3(0.0, 0.014, 0.0)
			imm.surface_add_vertex(prev - w); imm.surface_add_vertex(prev + w); imm.surface_add_vertex(cur + w)
			imm.surface_add_vertex(prev - w); imm.surface_add_vertex(cur + w); imm.surface_add_vertex(cur - w)
			prev = cur
	imm.surface_end()


static func sync_rig(
	rig: Dictionary,
	region,
	assets,
	comp,
	boy_spr: Sprite3D,
	to_3d_cb: Callable,
	ground_y_cb: Callable,
	px_per_m: float,
	cam_yaw_cur: float,
	t_now: float
) -> void:
	if rig.is_empty():
		return
	var comp_spr: Sprite3D = rig["spr"]
	if comp == null or not comp.is_companion_enabled() or GameState.active_perspective == "anna":
		hide_all(rig)
		return

	var vent_t: float = 0.0
	if region.get("vent_crawl_t") != null:
		vent_t = maxf(vent_t, float(region.get("vent_crawl_t")))
	if region.get("abbey_vent_crawl_t") != null:
		vent_t = maxf(vent_t, float(region.get("abbey_vent_crawl_t")))

	var show_dragon: bool = GameState.companion_posture != "sling" and vent_t <= 0.0
	comp_spr.visible = show_dragon
	var fh = comp.get("flight_helper")
	var is_mounted := show_dragon and fh != null and bool(fh.mounted)
	var stage := clampi(GameState.active_companion_stage, 1, 4)
	var sprefix := "dragon_gold_s%d" % stage
	var stage_px: float = STAGE_PX_SIZES[stage - 1]
	var cam_fwd_xz := Vector3(sin(cam_yaw_cur), 0.0, cos(cam_yaw_cur))

	# Dismount hop animation when Boy just hopped off
	var mount_anim_t: float = float(fh.mount_anim_t) if fh != null else 0.0
	var mount_dir: int = int(fh.mount_anim_dir) if fh != null else 1
	if not is_mounted and mount_anim_t > 0.0 and mount_dir < 0 and boy_spr != null and boy_spr.visible and region.player != null:
		var u := clampf(1.0 - mount_anim_t / 0.24, 0.0, 1.0)
		var p_dism: Vector2 = Vector2(fh.mount_start_pos).lerp(region.player.position, u)
		var pgy := float(ground_y_cb.call(p_dism))
		boy_spr.position = to_3d_cb.call(p_dism, pgy + sin(u * PI) * 0.85)
		var cs_p = boy_spr.get_node_or_null("ContactShadow")
		if cs_p != null:
			cs_p.visible = u > 0.65

	if show_dragon:
		var view_face: Vector2 = comp.facing.rotated(cam_yaw_cur)
		var dinfo := _dir_from_view(view_face)
		var dir_key: String = dinfo["dir"]
		var flip_x: bool = bool(dinfo["flip_x"])

		var walk_mod := 2 if stage == 1 else 4
		var step_idx := (int(floor(comp.walk_phase * 1.4)) % walk_mod) if comp.is_moving else (1 if fmod(comp._idle_t * 0.48, 1.0) > 0.68 else 0)
		var bob := (-2.2 * absf(sin(comp.walk_phase * 0.6))) if comp.is_moving else (-1.2 + sin(comp._idle_t * 1.45) * 1.9)
		var tex_key := "%s_%s_%d.png" % [sprefix, dir_key, step_idx]
		var lunge := Vector2.ZERO
		var hop_m := 0.0
		var swoop_dip := 0.0
		var roll_z := 0.0
		var cpos2d: Vector2 = comp.global_position
		var hdg_rad: float = float(fh.heading) if fh != null else float(comp.facing.angle())
		var alt_px := float(fh.altitude_px) if (is_mounted and fh != null) else 0.0
		var alt_m := alt_px / px_per_m
		var flap_bob := 0.0
		var rear_lift := 0.0

		var view_aim: Vector2 = comp._cmd_aim.rotated(cam_yaw_cur)
		var is_flaming: bool = (fh != null and float(fh.flame_anim_t) > 0.0) or str(comp._cmd_phase) == "spew"
		var is_gusting := fh != null and float(fh.gust_fx_t) > 0.0 and stage >= 2
		var is_diving := fh != null and float(fh.get("dive_anim_t")) > 0.0 and stage >= 3
		var is_perched := is_mounted and fh != null and bool(fh.get("is_perched"))
		var is_grabbing := fh != null and (float(fh.grab_anim_t) > 0.0 or float(fh.drop_anim_t) > 0.0) and stage >= 2
		var is_tackling := fh != null and float(fh.tackle_anim_t) > 0.0 and stage == 2
		var grab_swoop_active := false
		var grab_swoop_prog := 1.0

		# Priority 1: Roaring Flame / Napalm Strafe
		if is_flaming and stage >= 2:
			var aim_v: Vector2 = Vector2.from_angle(hdg_rad) if is_mounted else Vector2(comp._cmd_aim)
			var aim_cam: Vector2 = aim_v.rotated(cam_yaw_cur)
			flip_x = aim_cam.x < 0.0
			var fl_t := float(fh.flame_anim_t) if fh != null else 0.0
			var ff := 0
			if fl_t > 0.0:
				ff = 0 if (fl_t > 0.28 and fl_t <= 0.34) else (1 + int(floor(t_now * 16.0)) % 2)
			else:
				ff = 1 + int(floor(t_now * 14.0)) % 2
			tex_key = "%s_flame_%d.png" % [sprefix, ff]
			lunge = aim_v * 5.0
			rear_lift = 0.06
		elif is_flaming:
			flip_x = view_aim.x < 0.0
			tex_key = "%s_eat_0.png" % sprefix
			lunge = comp._cmd_aim * 4.0
		# Priority 2: Armored Dive-Slam
		elif is_diving:
			var h_cam_d := Vector2.from_angle(hdg_rad).rotated(cam_yaw_cur)
			flip_x = h_cam_d.x < 0.0
			var ddur: float = maxf(0.01, float(fh.dive_anim_dur))
			var dprog := clampf(1.0 - float(fh.dive_anim_t) / ddur, 0.0, 1.0)
			tex_key = "%s_grab_%d.png" % [sprefix, 0 if dprog < 0.55 else 1]
			roll_z = (-0.30 if dprog < 0.55 else 0.22) * (-1.0 if flip_x else 1.0)
		# Priority 3: Wing-Gust Thunderclap
		elif is_gusting:
			var gp := clampf(1.0 - float(fh.gust_fx_t) / 0.62, 0.0, 1.0)
			var gf := 0 if gp < 0.24 else (1 if gp < 0.65 else 2)
			tex_key = "%s_gust_%d.png" % [sprefix, gf]
			flip_x = Vector2(fh.gust_fx_dir).rotated(cam_yaw_cur).x < 0.0
			rear_lift = 0.14 if gf == 0 else (-0.06 if gf == 1 else 0.0)
		# Priority 4: Claw-Grab Dive Swoop / Drop Release
		elif is_grabbing:
			if float(fh.grab_anim_t) > 0.0:
				grab_swoop_active = true
				var gdur: float = maxf(0.01, float(fh.grab_anim_dur))
				grab_swoop_prog = clampf(1.0 - float(fh.grab_anim_t) / gdur, 0.0, 1.0)
				var swoop_u := sin((grab_swoop_prog / 0.46) * PI * 0.5) if grab_swoop_prog < 0.46 else cos(((grab_swoop_prog - 0.46) / 0.54) * PI * 0.5)
				swoop_dip = maxf(0.0, alt_m - 0.10) * swoop_u
				var g_tgt := Vector2(fh.grab_target_pos)
				if g_tgt != Vector2.ZERO and cpos2d.distance_to(g_tgt) <= 135.0:
					cpos2d = cpos2d.lerp(g_tgt, swoop_u * 0.85)
				var h_cam_g := Vector2.from_angle(hdg_rad).rotated(cam_yaw_cur)
				var ginfo := _dir_from_view(h_cam_g)
				flip_x = h_cam_g.x < 0.0
				if grab_swoop_prog < 0.44:
					tex_key = "%s_grab_0.png" % sprefix
				elif grab_swoop_prog < 0.70:
					tex_key = "%s_grab_1.png" % sprefix
				else:
					dir_key = ginfo["dir"]
					flip_x = bool(ginfo["flip_x"])
					var cf_idx_g := int(floor(float(fh.wing_flap_phase))) % 4
					tex_key = "%s_carry_%s_%d.png" % [sprefix, dir_key, cf_idx_g]
				var dive_tilt := (-0.24 if grab_swoop_prog < 0.46 else 0.14) * swoop_u * (-1.0 if flip_x else 1.0)
				roll_z += dive_tilt
			else:
				var dprog := clampf(1.0 - float(fh.drop_anim_t) / 0.26, 0.0, 1.0)
				tex_key = "%s_grab_%d.png" % [sprefix, 0 if dprog < 0.55 else 1]
				flip_x = Vector2.from_angle(hdg_rad).rotated(cam_yaw_cur).x < 0.0
				rear_lift = sin(dprog * PI) * 0.18
		# Priority 5: Stage 2 Flying Guard Tackle Hop
		elif is_tackling:
			var tp := clampf(1.0 - float(fh.tackle_anim_t) / 0.34, 0.0, 1.0)
			cpos2d = Vector2(fh.tackle_start_pos).lerp(Vector2(fh.tackle_end_pos), tp)
			hop_m = sin(tp * PI) * 0.68
			tex_key = "dragon_gold_s2_tackle_%d.png" % (0 if tp < 0.50 else 1)
			flip_x = (Vector2(fh.tackle_end_pos) - Vector2(fh.tackle_start_pos)).rotated(cam_yaw_cur).x < 0.0
		# Priority 6: Eating ration
		elif comp._eat_active and comp._eat_t >= 0.32:
			flip_x = view_face.x < 0.0
			var is_open: bool = (comp._eat_t < 1.38) and (fmod(comp._eat_t - 0.32, 0.36) < 0.17)
			tex_key = "%s_eat_%d.png" % [sprefix, 0 if is_open else 1]
			if is_open:
				lunge = comp.facing * 3.0
		# Priority 7: Mounted Airlift Carrying (4-frame 8-way)
		elif is_mounted and stage >= 2 and not str(fh.airlift_kind).is_empty():
			var h_cam := Vector2.from_angle(hdg_rad).rotated(cam_yaw_cur)
			var cinfo := _dir_from_view(h_cam)
			dir_key = cinfo["dir"]
			flip_x = bool(cinfo["flip_x"])
			var cf_idx := int(floor(float(fh.wing_flap_phase))) % 4
			tex_key = "%s_carry_%s_%d.png" % [sprefix, dir_key, cf_idx]
			flap_bob = sin(float(fh.wing_flap_phase) * PI * 0.5) * 0.16
			roll_z = float(fh.bank_roll) * (0.6 if dir_key == "side" else 1.0)
		# Priority 8: Mounted Soaring Flight (4-frame 8-way) — folded idle pose when perched atop a tower/roof!
		elif is_mounted and not is_perched and alt_px > 6.0 and stage >= 2:
			var h_cam := Vector2.from_angle(hdg_rad).rotated(cam_yaw_cur)
			var finfo := _dir_from_view(h_cam)
			dir_key = finfo["dir"]
			flip_x = bool(finfo["flip_x"])
			var ff_idx := int(floor(float(fh.wing_flap_phase))) % 4
			tex_key = "%s_fly_%s_%d.png" % [sprefix, dir_key, ff_idx]
			flap_bob = sin(float(fh.wing_flap_phase) * PI * 0.5) * (0.22 if bool(fh.is_boosting) else 0.15)
			var pitch_tilt: float = float(fh.climb_pitch_rad) * 0.38 * (-1.0 if flip_x else 1.0)
			roll_z = float(fh.bank_roll) * (0.65 if dir_key == "side" else 1.0) + pitch_tilt

		var ftex: Texture2D = assets.get_tex(tex_key)
		if ftex == null and stage >= 2:
			ftex = assets.get_tex("%s_down_0.png" % sprefix)

		var scale_pop := 1.0
		if fh != null and float(fh.shift_fx_t) > 0.0:
			var sp := clampf(1.0 - float(fh.shift_fx_t) / 0.55, 0.0, 1.0)
			scale_pop = 1.0 + sin(sp * PI) * 0.24

		var final_pos2d := cpos2d + lunge
		var cgy := float(ground_y_cb.call(final_pos2d))
		var base_world_y := float(fh.world_altitude_m) if (is_mounted and fh != null and bool(fh.get("has_world_altitude"))) else (cgy + alt_m)
		var eff_alt_m := maxf(0.0, base_world_y - cgy)
		var floor_y := maxf(cgy, float(fh.surface_floor_y_m)) if (is_mounted and fh != null) else cgy
		var height_above_floor := 0.0 if is_perched else maxf(0.0, base_world_y - floor_y)
		var airborne_now := (not is_perched) and ((eff_alt_m > 0.08) or (hop_m > 0.05))
		var hover_y := 0.0 if is_perched else (maxf(0.0, -bob * 0.045) + flap_bob + rear_lift + hop_m - swoop_dip)
		comp_spr.position = to_3d_cb.call(final_pos2d, base_world_y + (0.04 if is_perched else maxf(-eff_alt_m + 0.02, hover_y)))
		comp_spr.flip_h = flip_x
		comp_spr.pixel_size = stage_px
		comp_spr.scale = Vector3(scale_pop, scale_pop, scale_pop)
		comp_spr.rotation = Vector3(0.0, 0.0, roll_z)
		comp_spr.modulate = Color.WHITE
		HD2DLib.apply_sprite3d_frame(comp_spr, ftex, tex_key)

		comp_spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if airborne_now else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

		var comp_cs = comp_spr.get_node_or_null("ContactShadow")
		if comp_cs != null:
			comp_cs.visible = not airborne_now
			if not airborne_now:
				var csc := 0.85 + float(stage) * 0.25
				comp_cs.scale = Vector3(csc, 1.0, csc)

		# Project winged dragon silhouette onto ground OR rooftop beneath dragon!
		var fshadow: MeshInstance3D = rig["flight_shadow"]
		fshadow.visible = airborne_now
		if airborne_now:
			var fsh_mat: StandardMaterial3D = rig["flight_shadow_mat"]
			var flap_span := 0.80 + 0.34 * absf(sin((float(fh.wing_flap_phase) if fh != null else t_now * 4.0) * PI * 0.5))
			var st_sc: float = STAGE_SHADOW_SCALES[stage - 1]
			var alt_f := clampf(1.0 - (height_above_floor + hop_m) * 0.018, 0.55, 1.06)
			fshadow.position = to_3d_cb.call(final_pos2d, floor_y + 0.06)
			fshadow.rotation = Vector3(0.0, -hdg_rad, 0.0)
			fshadow.scale = Vector3(st_sc * alt_f, 1.0, st_sc * alt_f * flap_span)
			fsh_mat.albedo_color = Color(1.0, 1.0, 1.0, clampf(0.86 - height_above_floor * 0.022, 0.38, 0.86))

		# Ground / rooftop landing & grab reticle + subtle altitude plumb shimmer
		var ret_mi: MeshInstance3D = rig["reticle_ring"]
		var ret_core: MeshInstance3D = rig["reticle_core"]
		var plumb_mi: MeshInstance3D = rig["plumb_beam"]
		var show_ret := is_mounted and height_above_floor > 0.16
		ret_mi.visible = show_ret
		ret_core.visible = show_ret
		plumb_mi.visible = show_ret and height_above_floor < 14.0
		if show_ret:
			var r_col := Color(0.95, 0.78, 0.38)
			var r_alpha := 0.62
			if bool(fh.hover_grab_ready) or not str(fh.airlift_kind).is_empty():
				r_col = Color(1.0, 0.88, 0.32)
				r_alpha = 0.86
			elif bool(fh.get("can_perch_here")):
				r_col = Color(0.54, 0.92, 1.0)
				r_alpha = 0.82
			elif not bool(fh.can_land_here):
				r_col = Color(0.92, 0.34, 0.28)
				r_alpha = 0.56
			var ret_mat: StandardMaterial3D = rig["reticle_mat"]
			ret_mat.emission = r_col
			ret_mat.albedo_color = Color(r_col.r, r_col.g, r_col.b, r_alpha)
			var pulse_sc := (1.15 if stage == 3 else 1.45) * (1.0 + 0.08 * sin(t_now * 5.2))
			ret_mi.position = to_3d_cb.call(final_pos2d, floor_y + 0.072)
			ret_mi.scale = Vector3(pulse_sc, 0.05, pulse_sc)
			ret_core.position = to_3d_cb.call(final_pos2d, floor_y + 0.074)
			ret_core.scale = Vector3(pulse_sc * 0.95, 0.06, pulse_sc * 0.95)

			if plumb_mi.visible:
				var pl_mat: StandardMaterial3D = rig["plumb_mat"]
				pl_mat.emission = r_col
				pl_mat.albedo_color = Color(r_col.r, r_col.g, r_col.b, clampf(0.24 - height_above_floor * 0.012, 0.06, 0.24))
				plumb_mi.position = to_3d_cb.call(final_pos2d, floor_y + 0.06 + height_above_floor * 0.48)
				plumb_mi.scale = Vector3(1.0, maxf(0.15, height_above_floor * 0.92), 1.0)

		# 3D Wingtip Cloud / Wind Slipstream Ribbons during Boost, High-Altitude Soaring & Dive-Slam!
		var rl_mi: MeshInstance3D = rig["ribbon_l_mi"]
		var rr_mi: MeshInstance3D = rig["ribbon_r_mi"]
		var trail_l: Array = rig["trail_l"]
		var trail_r: Array = rig["trail_r"]
		var speed_now: float = Vector2(fh.flight_vel).length() if fh != null else 0.0
		var emit_trails := is_mounted and airborne_now and not is_perched and (bool(fh.is_boosting) or is_diving or speed_now > 275.0 or eff_alt_m > 9.0)
		if emit_trails:
			var drg_h_w := (float(ftex.get_height()) * stage_px) if ftex != null else (2.7 if stage == 3 else 3.7)
			var wing_span_m := 1.45 if stage == 3 else 2.05
			var right_3d := Vector3(-sin(hdg_rad), 0.0, cos(hdg_rad))
			var back_3d := Vector3(-cos(hdg_rad), 0.0, -sin(hdg_rad))
			var wing_y := drg_h_w * 0.48 + sin(float(fh.wing_flap_phase) * PI * 0.5) * 0.32
			var tip_l: Vector3 = comp_spr.position - right_3d * wing_span_m + back_3d * 0.45 + Vector3(0.0, wing_y, 0.0)
			var tip_r: Vector3 = comp_spr.position + right_3d * wing_span_m + back_3d * 0.45 + Vector3(0.0, wing_y, 0.0)
			if trail_l.is_empty() or (trail_l[trail_l.size() - 1] as Vector3).distance_to(tip_l) > 0.24:
				trail_l.append(tip_l)
				trail_r.append(tip_r)
				if trail_l.size() > 16:
					trail_l.pop_front()
					trail_r.pop_front()
		elif not trail_l.is_empty():
			trail_l.pop_front()
			trail_r.pop_front()

		var show_ribbons := trail_l.size() >= 2
		rl_mi.visible = show_ribbons
		rr_mi.visible = show_ribbons
		if show_ribbons:
			var r_tint := Color(1.0, 0.84, 0.34, 0.82) if is_diving else (Color(0.94, 0.97, 1.0, 0.64) if bool(fh.is_boosting) else Color(0.88, 0.94, 1.0, 0.42))
			var half_w := 0.16 if is_diving else (0.12 if bool(fh.is_boosting) else 0.085)
			draw_wingtip_ribbon(rig["ribbon_l_imm"], rig["ribbon_mat"], trail_l, r_tint, half_w)
			draw_wingtip_ribbon(rig["ribbon_r_imm"], rig["ribbon_mat"], trail_r, r_tint, half_w)

		# Seated rider synchronization + mount hop arc + 3D catenary reins
		var reins_mi: MeshInstance3D = rig["reins_mi"]
		var show_reins := false
		if is_mounted and boy_spr != null and boy_spr.visible:
			boy_spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if airborne_now else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var b_cs = boy_spr.get_node_or_null("ContactShadow")
			if b_cs != null:
				b_cs.visible = false
			var drg_h_m := (float(ftex.get_height()) * stage_px) if ftex != null else (2.7 if stage == 3 else 3.7)
			var seat_ratio := 0.48 if dir_key in ["down", "diag_down"] else (0.44 if dir_key == "side" else 0.41)
			var fwd_bias := 0.07 if dir_key in ["down", "diag_down"] else (0.11 if dir_key == "side" else 0.15)
			var boost_fwd := Vector3(cos(hdg_rad), -0.05, sin(hdg_rad)) * (0.14 if bool(fh.is_boosting) else 0.0)
			var target_rider_pos := comp_spr.position + Vector3(0.0, drg_h_m * seat_ratio - flap_bob * 0.15, 0.0) + cam_fwd_xz * fwd_bias + boost_fwd
			if mount_anim_t > 0.0 and mount_dir > 0:
				var mu := clampf(1.0 - mount_anim_t / 0.28, 0.0, 1.0)
				var st3: Vector3 = to_3d_cb.call(Vector2(fh.mount_start_pos), float(ground_y_cb.call(Vector2(fh.mount_start_pos))))
				boy_spr.position = st3.lerp(target_rider_pos, mu) + Vector3(0.0, sin(mu * PI) * 0.78, 0.0)
			else:
				boy_spr.position = target_rider_pos
				show_reins = true
				_draw_reins(rig["reins_imm"], rig["reins_mat"], boy_spr.position, hdg_rad, comp_spr.position, hdg_rad, stage, eff_alt_m, swoop_dip)
		reins_mi.visible = show_reins

		# Carried airlift cargo clutched tightly inside dragon claws
		var airlift_spr: Sprite3D = rig["airlift_spr"]
		var show_lift := is_mounted and str(fh.airlift_kind) == "prop" and not str(fh.airlift_tex).is_empty()
		airlift_spr.visible = show_lift
		if show_lift:
			var ltex := str(fh.airlift_tex)
			var ltex_obj: Texture2D = assets.get_tex(ltex)
			if str(rig["airlift_tex_key"]) != ltex:
				rig["airlift_tex_key"] = ltex
				HD2DLib.apply_sprite3d_frame(airlift_spr, ltex_obj, ltex, 0.0)
			var pre_snatch := grab_swoop_active and grab_swoop_prog < 0.46 and Vector2(fh.grab_target_pos) != Vector2.ZERO
			if pre_snatch:
				var g_tpos := Vector2(fh.grab_target_pos)
				airlift_spr.position = to_3d_cb.call(g_tpos, float(ground_y_cb.call(g_tpos)))
			else:
				var claw_extra_m := _get_claw_extra_m(ftex, stage_px)
				var cargo_h := _estimate_cargo_height_m(ltex_obj, ltex, airlift_spr.pixel_size)
				var grip_overlap := 0.08 if stage == 3 else 0.10
				airlift_spr.position = comp_spr.position + cam_fwd_xz * 0.10 + Vector3(sin(t_now * 4.5) * 0.03, claw_extra_m - cargo_h + grip_overlap, 0.0)

		# === VOLUMETRIC 3D DRAGONFIRE BREATH STREAM (Snout -> Impact Target!) ===
		var flame_root: Node3D = rig["flame_cone"]
		var flame_impact: Node3D = rig["flame_impact"]
		var flame_light: OmniLight3D = rig["flame_light"]
		var show_flame: bool = is_flaming and ((fh != null and float(fh.flame_anim_t) > 0.04) or str(comp._cmd_phase) == "spew")
		flame_root.visible = show_flame
		flame_impact.visible = show_flame
		flame_light.visible = show_flame
		if show_flame:
			var f_aim: Vector2 = Vector2.from_angle(hdg_rad) if is_mounted else Vector2(comp._cmd_aim)
			if f_aim.length_squared() < 0.01:
				f_aim = comp.facing
			f_aim = f_aim.normalized()

			var tgt_2d: Vector2
			var tgt_y: float
			var use_fh_tgt: bool = is_mounted and fh != null and Vector2(fh.flame_target_world_pos) != Vector2.ZERO and final_pos2d.distance_to(Vector2(fh.flame_target_world_pos)) <= 360.0 and (Vector2(fh.flame_target_world_pos) - final_pos2d).normalized().dot(f_aim) >= 0.45
			if use_fh_tgt:
				tgt_2d = Vector2(fh.flame_target_world_pos)
				tgt_y = float(fh.flame_target_y_m) + 0.18
				f_aim = (tgt_2d - final_pos2d).normalized()
			elif str(comp._cmd_phase) == "spew" and Vector2(comp._cmd_target_pos) != Vector2.ZERO:
				tgt_2d = Vector2(comp._cmd_target_pos)
				tgt_y = float(ground_y_cb.call(tgt_2d)) + 0.28
				if final_pos2d.distance_to(tgt_2d) > 8.0:
					f_aim = (tgt_2d - final_pos2d).normalized()
			else:
				var reach_px := 185.0 if stage >= 4 else (130.0 if stage == 3 else 78.0)
				tgt_2d = final_pos2d + f_aim * reach_px
				tgt_y = float(ground_y_cb.call(tgt_2d)) + 0.22

			# Ensure dragon sprite faces exact flame direction so fire ALWAYS erupts straight from its jaws!
			comp_spr.flip_h = f_aim.rotated(cam_yaw_cur).x < 0.0
			var drg_h_f := (float(ftex.get_height()) * stage_px) if ftex != null else (2.7 if stage == 3 else 3.7)
			var snout_y_off := drg_h_f * 0.48 if stage >= 3 else (0.52 if stage == 2 else 0.36)
			var snout_fwd_px := 16.0 if stage == 1 else (26.0 if stage == 2 else (42.0 if stage == 3 else 56.0))
			var snout_3d: Vector3 = to_3d_cb.call(final_pos2d + f_aim * snout_fwd_px, comp_spr.position.y + snout_y_off)

			var impact_3d: Vector3 = to_3d_cb.call(tgt_2d, tgt_y)
			var delta_3d := impact_3d - snout_3d
			var jet_len := clampf(delta_3d.length(), 1.4, 14.5)
			var jet_dir := delta_3d / maxf(0.01, delta_3d.length())
			var aim_end := snout_3d + jet_dir * jet_len

			flame_root.position = snout_3d
			var up_hint := Vector3.UP if absf(jet_dir.dot(Vector3.UP)) < 0.96 else Vector3.FORWARD
			var width_sc := (0.48 if stage == 1 else (0.72 if stage == 2 else (1.02 if stage == 3 else 1.28)))
			var pulse := 0.92 + 0.16 * sin(t_now * 26.0)
			var fl_fade := clampf((float(fh.flame_anim_t) / 0.18) if (fh != null and float(fh.flame_anim_t) > 0.0) else 1.0, 0.25, 1.0)
			flame_root.basis = Basis.looking_at(jet_dir, up_hint) * Basis.from_scale(Vector3(width_sc * pulse, width_sc * pulse, jet_len))

			var cmat: ShaderMaterial = rig.get("flame_core_mat")
			var mmat: ShaderMaterial = rig.get("flame_mantle_mat")
			var rmat: ShaderMaterial = rig.get("flame_rib_mat")
			if cmat != null:
				cmat.set_shader_parameter("intensity", 1.32 * fl_fade * (0.92 + 0.12 * sin(t_now * 34.0)))
			if mmat != null:
				mmat.set_shader_parameter("intensity", 1.14 * fl_fade * (0.90 + 0.14 * cos(t_now * 28.0)))
			if rmat != null:
				rmat.set_shader_parameter("intensity", 1.08 * fl_fade)

			flame_impact.position = Vector3(aim_end.x, tgt_y - 0.14, aim_end.z)
			var imp_sc := (0.55 if stage <= 2 else (1.05 if stage == 3 else 1.48)) * (0.90 + 0.16 * sin(t_now * 22.0)) * fl_fade
			flame_impact.scale = Vector3(imp_sc, imp_sc, imp_sc)

			flame_light.position = snout_3d.lerp(aim_end, 0.62) + Vector3(0.0, 0.85, 0.0)
			flame_light.light_energy = (2.6 if stage <= 2 else (4.4 if stage == 3 else 5.8)) * fl_fade * (0.86 + 0.22 * sin(t_now * 31.0))
			flame_light.omni_range = 9.0 if stage <= 2 else (13.5 if stage == 3 else 16.5)

		# Claw swoop / Dive-slam / Size-shift expanding action ring
		var act_ring: MeshInstance3D = rig["action_ring"]
		var act_mat: StandardMaterial3D = rig["action_mat"]
		if fh != null and float(fh.shift_fx_t) > 0.0:
			var sp := clampf(1.0 - float(fh.shift_fx_t) / 0.55, 0.0, 1.0)
			var sc_col: Color = Color(fh.shift_fx_color)
			act_mat.emission = sc_col
			act_mat.albedo_color = Color(sc_col.r, sc_col.g, sc_col.b, 0.82 * (1.0 - sp))
			act_ring.visible = true
			act_ring.position = to_3d_cb.call(final_pos2d, comp_spr.position.y + 0.28)
			var r_sc := 0.8 + sp * 2.2
			act_ring.scale = Vector3(r_sc, 0.08, r_sc)
		elif is_diving and bool(fh.dive_impact_done):
			var ddur2: float = maxf(0.01, float(fh.dive_anim_dur))
			var dprog2 := clampf((1.0 - float(fh.dive_anim_t) / ddur2 - 0.55) / 0.45, 0.0, 1.0)
			act_mat.emission = Color(1.0, 0.72, 0.24)
			act_mat.albedo_color = Color(1.0, 0.76, 0.28, 0.92 * (1.0 - dprog2))
			act_ring.visible = true
			var dpt := Vector2(fh.dive_target_pos)
			act_ring.position = to_3d_cb.call(dpt, float(fh.dive_target_y_m) + 0.14)
			var dr_sc := 1.1 + dprog2 * (4.2 if stage >= 4 else 3.2)
			act_ring.scale = Vector3(dr_sc, 0.12, dr_sc)
		elif is_grabbing and (not grab_swoop_active or grab_swoop_prog >= 0.40):
			var gp2 := clampf((grab_swoop_prog - 0.40) / 0.60, 0.0, 1.0) if grab_swoop_active else clampf(1.0 - float(fh.drop_anim_t) / 0.26, 0.0, 1.0)
			act_mat.emission = Color(1.0, 0.86, 0.32)
			act_mat.albedo_color = Color(1.0, 0.86, 0.32, 0.88 * (1.0 - gp2))
			act_ring.visible = true
			var ring_pt := Vector2(fh.grab_target_pos) if (grab_swoop_active and Vector2(fh.grab_target_pos) != Vector2.ZERO) else final_pos2d
			act_ring.position = to_3d_cb.call(ring_pt, float(ground_y_cb.call(ring_pt)) + 0.08)
			var gr_sc := 0.72 + gp2 * 1.75
			act_ring.scale = Vector3(gr_sc, 0.07, gr_sc)
		else:
			act_ring.visible = false
	else:
		rig["airlift_spr"].visible = false
		rig["flight_shadow"].visible = false
		rig["reticle_ring"].visible = false
		rig["reticle_core"].visible = false
		rig["plumb_beam"].visible = false
		rig["flame_cone"].visible = false
		rig["flame_impact"].visible = false
		rig["flame_light"].visible = false
		rig["action_ring"].visible = false
		rig["reins_mi"].visible = false
		rig["ribbon_l_mi"].visible = false
		rig["ribbon_r_mi"].visible = false
		(rig["trail_l"] as Array).clear()
		(rig["trail_r"] as Array).clear()

	# 3-ring expanding Wing-Gust hollow shockwaves
	var gust_rings: Array = rig.get("gust_rings", [])
	var gust_active: bool = fh != null and float(fh.gust_fx_t) > 0.0
	for gi in range(gust_rings.size()):
		var g_mi: MeshInstance3D = gust_rings[gi]
		if gust_active:
			var gp := clampf(1.0 - minf(float(fh.gust_fx_t), 0.62) / 0.62, 0.16, 1.0)
			var stagger := clampf((gp - float(gi) * 0.12) / 0.88, 0.0, 1.0)
			if stagger <= 0.01:
				g_mi.visible = false
				continue
			var g_orig: Vector2 = Vector2(fh.gust_fx_origin)
			var g_dir: Vector2 = Vector2(fh.gust_fx_dir)
			var g_pt := g_orig + g_dir * (24.0 + stagger * float(fh.gust_fx_range) * 0.72)
			var gy_gust: float = float(fh.world_altitude_m) if (is_mounted and bool(fh.get("has_world_altitude"))) else (float(ground_y_cb.call(g_pt)) + 0.55)
			g_mi.visible = true
			g_mi.position = to_3d_cb.call(g_pt, gy_gust + 0.35)
			g_mi.rotation = Vector3(0.0, -g_dir.angle(), 0.0)
			var g_sc := (0.68 + stagger * 1.68) * (1.0 - float(gi) * 0.10)
			g_mi.scale = Vector3(g_sc, 0.16, g_sc * 1.24)
			var g_mat: StandardMaterial3D = g_mi.material_override
			if g_mat != null:
				g_mat.albedo_color = Color(1.0, 0.96, 0.78, (0.54 - float(gi) * 0.12) * clampf(1.0 - stagger * 0.82, 0.15, 1.0))
		else:
			g_mi.visible = false

	var gold_halo: MeshInstance3D = rig["gold_halo"]
	if comp._gold_sense_glow > 0.0:
		gold_halo.visible = true
		var anchor := comp_spr.position if show_dragon else ((boy_spr.position + Vector3(0.0, 0.65, 0.0)) if boy_spr != null else comp_spr.position)
		gold_halo.position = anchor + Vector3(0.0, 1.05, 0.0)
		var sc := 0.85 + 0.30 * sin(t_now * 6.5)
		gold_halo.scale = Vector3(sc, sc, sc)
	else:
		gold_halo.visible = false

	var eat_morsel: Sprite3D = rig["eat_morsel"]
	if comp._eat_active and comp._eat_t < 1.24:
		eat_morsel.visible = true
		var mp: Vector2 = comp._eat_morsel_pos
		var arc_h := 0.0
		if comp._eat_t < 0.34:
			var pu := clampf(comp._eat_t / 0.34, 0.0, 1.0)
			mp = comp._eat_morsel_start.lerp(comp._eat_morsel_pos, pu)
			arc_h = sin(pu * PI) * 0.65
		eat_morsel.position = to_3d_cb.call(mp, float(ground_y_cb.call(mp)) + arc_h)
	else:
		eat_morsel.visible = false

	# 3D Streaming Incandescent Embers (arcing smoothly from dragon altitude down to target!)
	var ember_orbs: Array = rig.get("ember_orbs", [])
	var motes: Array = comp._ember_motes
	var start_y := comp_spr.position.y + (0.85 if is_mounted else 0.45)
	var end_y := float(fh.flame_target_y_m) + 0.25 if (is_mounted and fh != null and Vector2(fh.flame_target_world_pos) != Vector2.ZERO) else (float(ground_y_cb.call(comp.global_position)) + 0.35)
	for oi in range(ember_orbs.size()):
		if oi < motes.size():
			var m: Dictionary = motes[oi]
			var w2: Vector2 = comp.global_position + Vector2(m["pos"])
			var orb: MeshInstance3D = ember_orbs[oi]
			orb.visible = true
			var life_frac := clampf(1.0 - float(m["life"]) / maxf(0.01, float(m["max_life"])), 0.0, 1.0)
			var ey := lerpf(start_y, end_y, life_frac) + sin(life_frac * PI) * 0.35 + sin(t_now * 16.0 + float(oi)) * 0.14
			orb.position = to_3d_cb.call(w2, maxf(float(ground_y_cb.call(w2)) + 0.12, ey))
			var os := clampf((1.0 - life_frac) * 1.35, 0.22, 1.35)
			orb.scale = Vector3(os, os, os)
		else:
			(ember_orbs[oi] as MeshInstance3D).visible = false
