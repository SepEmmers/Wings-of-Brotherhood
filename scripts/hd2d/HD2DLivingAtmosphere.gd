class_name HD2DLivingAtmosphere
extends RefCounted

## Universal HD-2D Living World Atmosphere, Wildlife & Weather Rig.
## Attaches to HD2DWorldHost (seamless open world) or standalone exterior HD2DRegionHost stages
## to bring the medieval Flemish/Brabant sky, ground, weather, and footsteps alive:
##   1. Biome-aware soaring sky flocks (seabirds/gulls, rooks/crows, forest swallows)
##   2. Startle-on-approach pecking ground birds (burst into flight when Boy/Dragon nears)
##   3. Day/night micro-life (fluttering butterflies/dragonflies, drifting leaves/pollen, night fireflies)
##   4. Volumetric 3D rain streaks, ground rain-splash ripples, and storm lightning + distant thunder
##   5. Drifting sunlit cloud shadows gliding across the terrain
##   6. Tactile footstep dust/rain-splash puffs & Golden Dragon wing downwash bursts

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")

const INTERIOR_REGIONS := [
	"house",
	"hearth",
	"ghent_interiors",
	"louvain_catacombs",
	"old_heverlee_shrine",
	"anna_sanctuary_ch1",
	"custom_dungeon",
]

const SKY_BIRD_COUNT := 14
const GROUND_BIRD_COUNT := 7
const BUTTERFLY_COUNT := 8
const CLOUD_SHADOW_COUNT := 4
const RAIN_RIPPLE_COUNT := 14
const FOOT_PUFF_COUNT := 16
const SUN_SHAFT_COUNT := 5

static var _soft_cloud_tex: Texture2D = null
static var _ripple_ring_tex: Texture2D = null
static var _rain_streak_tex: Texture2D = null
static var _leaf_tex: Texture2D = null


static func is_exterior_region(region_id: String) -> bool:
	return not (region_id in INTERIOR_REGIONS)


static func _get_soft_cloud_tex() -> Texture2D:
	if _soft_cloud_tex != null:
		return _soft_cloud_tex
	var sz := 48
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var nx := (float(x) - half) / half
			var ny := (float(y) - half) / half
			# Soft billowy 3-lobe cloud shadow silhouette
			var d0 := Vector2(nx * 0.92, ny * 1.15).length()
			var d1 := Vector2((nx - 0.34) * 1.25, (ny + 0.12) * 1.35).length()
			var d2 := Vector2((nx + 0.32) * 1.30, (ny - 0.10) * 1.40).length()
			var d := minf(d0, minf(d1, d2))
			var a := clampf(1.0 - smoothstep(0.28, 0.98, d), 0.0, 1.0)
			a = pow(a, 1.45)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_soft_cloud_tex = ImageTexture.create_from_image(img)
	return _soft_cloud_tex


static func _get_ripple_ring_tex() -> Texture2D:
	if _ripple_ring_tex != null:
		return _ripple_ring_tex
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var d := Vector2((float(x) - half) / half, (float(y) - half) / half).length()
			var ring := exp(-pow((d - 0.72) / 0.14, 2.0))
			var inner := exp(-pow((d - 0.34) / 0.10, 2.0)) * 0.45
			var a := clampf(ring + inner, 0.0, 1.0) * (1.0 - smoothstep(0.88, 1.0, d))
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_ripple_ring_tex = ImageTexture.create_from_image(img)
	return _ripple_ring_tex


static func _get_rain_streak_tex() -> Texture2D:
	if _rain_streak_tex != null:
		return _rain_streak_tex
	var w := 6
	var h := 24
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var vy := float(y) / float(h - 1)
		var vert := sin(vy * PI)
		for x in range(w):
			var vx := absf((float(x) / float(w - 1)) * 2.0 - 1.0)
			var horiz := clampf(1.0 - vx * 1.45, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.82, 0.90, 1.0, vert * horiz * 0.85))
	_rain_streak_tex = ImageTexture.create_from_image(img)
	return _rain_streak_tex


static func _get_leaf_tex() -> Texture2D:
	if _leaf_tex != null:
		return _leaf_tex
	var sz := 8
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var pts: Array[Vector2i] = [
		Vector2i(3, 1), Vector2i(4, 1),
		Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2),
		Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3),
		Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4),
		Vector2i(3, 5), Vector2i(4, 5),
		Vector2i(4, 6),
	]
	for pt in pts:
		img.set_pixel(pt.x, pt.y, Color(1.0, 1.0, 1.0, 1.0))
	_leaf_tex = ImageTexture.create_from_image(img)
	return _leaf_tex


static func _make_wing_half_mesh(side: float, length: float, chord: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p0 := Vector3(0.0, 0.0, -chord * 0.55)
	var p1 := Vector3(0.0, 0.0, chord * 0.45)
	var p2 := Vector3(side * length * 0.55, 0.03, -chord * 0.35)
	var p3 := Vector3(side * length * 0.55, 0.02, chord * 0.28)
	var p4 := Vector3(side * length, -0.02, chord * 0.05)
	st.set_normal(Vector3.UP)
	st.add_vertex(p0)
	st.add_vertex(p2)
	st.add_vertex(p1)
	st.add_vertex(p1)
	st.add_vertex(p2)
	st.add_vertex(p3)
	st.add_vertex(p2)
	st.add_vertex(p4)
	st.add_vertex(p3)
	return st.commit()


static func create_rig(parent_3d: Node3D, assets_ref) -> Dictionary:
	var rig := {
		"root": null,
		"sky_birds": [],
		"ground_birds": [],
		"butterflies": [],
		"cloud_shadows": [],
		"rain_ripples": [],
		"foot_puffs": [],
		"sun_shafts": [],
		"sun_shaft_mat": null,
		"rain_gpu": null,
		"rain_pm": null,
		"leaf_gpu": null,
		"leaf_pm": null,
		"leaf_mat": null,
		"firefly_gpu": null,
		"bird_mat_gull": null,
		"bird_mat_crow": null,
		"bird_mat_swallow": null,
		"wind_dir": Vector2(0.86, 0.51),
		"wind_strength": 1.0,
		"lightning_flash": 0.0,
		"lightning_cd": randf_range(8.5, 16.0),
		"thunder_delay": -1.0,
		"prev_boy_pos": Vector3.INF,
		"foot_step_acc": 0.0,
		"dragon_gust_cd": 0.0,
		"ripple_cursor": 0,
		"ripple_cd": 0.0,
		"puff_cursor": 0,
		"last_biome": "",
		"active": false,
	}
	if parent_3d == null or DisplayServer.get_name() == "headless":
		return rig

	var root := Node3D.new()
	root.name = "LivingAtmosphereRig"
	parent_3d.add_child(root)
	rig["root"] = root
	rig["active"] = true

	# 1. Shared bird plumage materials (unshaded crisp dark-medieval silhouettes)
	var gull_mat := StandardMaterial3D.new()
	gull_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gull_mat.albedo_color = Color(0.92, 0.93, 0.95)
	gull_mat.roughness = 0.85
	rig["bird_mat_gull"] = gull_mat

	var crow_mat := StandardMaterial3D.new()
	crow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	crow_mat.albedo_color = Color(0.11, 0.12, 0.16)
	crow_mat.roughness = 0.78
	rig["bird_mat_crow"] = crow_mat

	var swallow_mat := StandardMaterial3D.new()
	swallow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	swallow_mat.albedo_color = Color(0.24, 0.28, 0.36)
	swallow_mat.roughness = 0.82
	rig["bird_mat_swallow"] = swallow_mat

	var wing_l_mesh := _make_wing_half_mesh(-1.0, 0.54, 0.25)
	var wing_r_mesh := _make_wing_half_mesh(1.0, 0.54, 0.25)

	var sky_birds: Array = []
	for i in range(SKY_BIRD_COUNT):
		var pivot := Node3D.new()
		pivot.name = "SkyBird_%d" % i
		root.add_child(pivot)

		var wl := MeshInstance3D.new()
		wl.mesh = wing_l_mesh
		wl.material_override = gull_mat
		wl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(wl)

		var wr := MeshInstance3D.new()
		wr.mesh = wing_r_mesh
		wr.material_override = gull_mat
		wr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(wr)

		var low_band := (i % 2 == 0)
		sky_birds.append({
			"node": pivot,
			"wl": wl,
			"wr": wr,
			"orbit_rx": randf_range(6.5, 15.0) if low_band else randf_range(12.0, 24.0),
			"orbit_rz": randf_range(5.5, 13.5) if low_band else randf_range(10.0, 21.0),
			"offset_x": randf_range(-5.5, 5.5),
			"offset_z": randf_range(-6.5, 4.0),
			"alt": randf_range(4.8, 7.8) if low_band else randf_range(8.5, 14.5),
			"ang": randf() * TAU,
			"ang_spd": randf_range(0.18, 0.36) * (1.0 if (i % 2 == 0) else -1.0),
			"flap_phase": randf() * TAU,
			"flap_rate": randf_range(4.8, 7.2),
			"glide_seed": randf() * TAU,
			"scale_base": randf_range(0.85, 1.30),
		})
	rig["sky_birds"] = sky_birds

	# 2. Interactive ground birds (pecking crows / town pigeons that burst into flight on approach)
	var crow_tex0: Texture2D = assets_ref.get_tex("prop_farm_crow_0.png") if assets_ref != null else null
	var ground_birds: Array = []
	for i in range(GROUND_BIRD_COUNT):
		var spr: Sprite3D = HD2DLib.make_sprite3d(crow_tex0, "prop_farm_crow_0.png", 0.028)
		spr.visible = false
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(spr)
		ground_birds.append({
			"spr": spr,
			"state": "unplaced",  # unplaced | perched | fleeing
			"pos": Vector3.ZERO,
			"vel": Vector3.ZERO,
			"state_t": randf_range(0.5, 3.0),
			"phase": randf() * TAU,
			"hop_cd": randf_range(0.8, 2.8),
			"facing_x": 1.0 if (i % 2 == 0) else -1.0,
		})
	rig["ground_birds"] = ground_birds

	# 3. Fluttering daytime butterflies / meadow dragonflies
	var bwing_l := _make_wing_half_mesh(-1.0, 0.13, 0.11)
	var bwing_r := _make_wing_half_mesh(1.0, 0.13, 0.11)
	var b_palette: Array[Color] = [
		Color(0.98, 0.86, 0.38),  # Sulphur yellow
		Color(0.95, 0.93, 0.84),  # Cabbage white
		Color(0.94, 0.58, 0.26),  # Meadow fritillary amber
		Color(0.54, 0.82, 0.96),  # Fen azure dragonfly
	]
	var butterflies: Array = []
	for i in range(BUTTERFLY_COUNT):
		var b_node := Node3D.new()
		b_node.name = "Butterfly_%d" % i
		b_node.visible = false
		root.add_child(b_node)

		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bmat.albedo_color = b_palette[i % b_palette.size()]

		var bwl := MeshInstance3D.new()
		bwl.mesh = bwing_l
		bwl.material_override = bmat
		bwl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_node.add_child(bwl)

		var bwr := MeshInstance3D.new()
		bwr.mesh = bwing_r
		bwr.material_override = bmat
		bwr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_node.add_child(bwr)

		butterflies.append({
			"node": b_node,
			"wl": bwl,
			"wr": bwr,
			"pos": Vector3.ZERO,
			"placed": false,
			"phase": randf() * TAU,
			"drift_ang": randf() * TAU,
			"turn_t": randf_range(0.6, 2.0),
			"alt_off": randf_range(0.55, 1.75),
		})
	rig["butterflies"] = butterflies

	# 4. Drifting sunlit cloud shadows
	var cloud_tex := _get_soft_cloud_tex()
	var cloud_shadows: Array = []
	for i in range(CLOUD_SHADOW_COUNT):
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(randf_range(16.0, 26.0), randf_range(11.0, 18.0))
		qm.orientation = PlaneMesh.FACE_Y
		mi.mesh = qm
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		cmat.no_depth_test = false
		cmat.albedo_texture = cloud_tex
		cmat.albedo_color = Color(0.08, 0.11, 0.18, 0.13)
		cmat.render_priority = 1
		mi.material_override = cmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		root.add_child(mi)
		cloud_shadows.append({
			"mi": mi,
			"mat": cmat,
			"off_x": randf_range(-24.0, 24.0),
			"off_z": randf_range(-20.0, 20.0),
			"spd_mul": randf_range(0.85, 1.20),
			"base_alpha": randf_range(0.10, 0.16),
		})
	rig["cloud_shadows"] = cloud_shadows

	# 5. Volumetric 3D Rain Streaks (GPUParticles3D following camera focus)
	var rain_gpu := GPUParticles3D.new()
	rain_gpu.name = "LivingRain3D"
	rain_gpu.amount = 260
	rain_gpu.lifetime = 0.95
	rain_gpu.emitting = false
	rain_gpu.visible = false
	rain_gpu.visibility_aabb = AABB(Vector3(-22.0, -14.0, -22.0), Vector3(44.0, 28.0, 44.0))
	var rquad := QuadMesh.new()
	rquad.size = Vector2(0.06, 0.78)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	rmat.albedo_texture = _get_rain_streak_tex()
	rmat.albedo_color = Color(0.86, 0.92, 1.0, 0.50)
	rquad.material = rmat
	rain_gpu.draw_pass_1 = rquad
	var rain_pm := ParticleProcessMaterial.new()
	rain_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_pm.emission_box_extents = Vector3(17.0, 1.5, 17.0)
	rain_pm.direction = Vector3(0.16, -1.0, 0.08)
	rain_pm.spread = 4.0
	rain_pm.initial_velocity_min = 16.0
	rain_pm.initial_velocity_max = 22.0
	rain_pm.gravity = Vector3(0.4, -4.0, 0.2)
	rain_gpu.process_material = rain_pm
	root.add_child(rain_gpu)
	rig["rain_gpu"] = rain_gpu
	rig["rain_pm"] = rain_pm

	# 6. Drifting daytime windborne leaves & sunlit pollen motes
	var leaf_gpu := GPUParticles3D.new()
	leaf_gpu.name = "LivingWindLeaves"
	leaf_gpu.amount = 36
	leaf_gpu.lifetime = 5.4
	leaf_gpu.emitting = true
	leaf_gpu.visibility_aabb = AABB(Vector3(-20.0, -6.0, -20.0), Vector3(40.0, 16.0, 40.0))
	var lquad := QuadMesh.new()
	lquad.size = Vector2(0.16, 0.16)
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	lmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	lmat.albedo_texture = _get_leaf_tex()
	lmat.albedo_color = Color(0.88, 0.78, 0.44, 0.78)
	lquad.material = lmat
	leaf_gpu.draw_pass_1 = lquad
	rig["leaf_mat"] = lmat
	var leaf_pm := ParticleProcessMaterial.new()
	leaf_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	leaf_pm.emission_box_extents = Vector3(15.0, 3.2, 15.0)
	leaf_pm.direction = Vector3(0.95, -0.22, 0.45)
	leaf_pm.spread = 28.0
	leaf_pm.initial_velocity_min = 0.65
	leaf_pm.initial_velocity_max = 1.65
	leaf_pm.gravity = Vector3(0.15, -0.18, 0.08)
	leaf_pm.angular_velocity_min = -45.0
	leaf_pm.angular_velocity_max = 45.0
	leaf_gpu.process_material = leaf_pm
	root.add_child(leaf_gpu)
	rig["leaf_gpu"] = leaf_gpu
	rig["leaf_pm"] = leaf_pm

	# 7. Dusk/Night warm-gold bioluminescent fireflies following camera focus
	var firefly_gpu := HD2DLib.make_firefly_particles(Vector3(14.0, 1.5, 14.0), 34)
	firefly_gpu.name = "LivingNightFireflies"
	if firefly_gpu.draw_pass_1 is QuadMesh:
		var ff_qm := (firefly_gpu.draw_pass_1 as QuadMesh).duplicate() as QuadMesh
		if ff_qm.material is StandardMaterial3D:
			var ff_mat := (ff_qm.material as StandardMaterial3D).duplicate() as StandardMaterial3D
			ff_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			ff_mat.albedo_color = Color(1.0, 0.88, 0.40, 0.92)
			ff_qm.material = ff_mat
		firefly_gpu.draw_pass_1 = ff_qm
	firefly_gpu.emitting = false
	firefly_gpu.visible = false
	root.add_child(firefly_gpu)
	rig["firefly_gpu"] = firefly_gpu

	# 7b. Volumetric Octopath Sunbeam God-Ray Shafts (pooled additive quads, sunlit clear skies only)
	var shaft_qm := QuadMesh.new()
	shaft_qm.size = Vector2(3.6, 13.5)
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shaft_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	shaft_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	shaft_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shaft_mat.albedo_texture = HD2DLib._get_god_ray_tex()
	shaft_mat.albedo_color = Color(1.0, 0.90, 0.62, 0.08)
	var sun_shafts: Array = []
	for i in range(SUN_SHAFT_COUNT):
		var smi := MeshInstance3D.new()
		smi.name = "SunShaft_%d" % i
		smi.mesh = shaft_qm
		smi.material_override = shaft_mat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		root.add_child(smi)
		var ang_s: float = (float(i) / float(SUN_SHAFT_COUNT)) * TAU + 0.45
		sun_shafts.append({
			"mi": smi,
			"off_x": cos(ang_s) * randf_range(5.5, 13.5),
			"off_z": sin(ang_s) * randf_range(4.5, 11.5) - 2.0,
			"phase": randf() * TAU,
			"scale_w": randf_range(0.82, 1.35),
			"scale_h": randf_range(0.90, 1.25),
		})
	rig["sun_shafts"] = sun_shafts
	rig["sun_shaft_mat"] = shaft_mat

	# 8. Ground rain-splash ripples pool
	var ring_tex := _get_ripple_ring_tex()
	var rain_ripples: Array = []
	for i in range(RAIN_RIPPLE_COUNT):
		var rmi := MeshInstance3D.new()
		var rqm := QuadMesh.new()
		rqm.size = Vector2(0.55, 0.55)
		rqm.orientation = PlaneMesh.FACE_Y
		rmi.mesh = rqm
		var rrmat := StandardMaterial3D.new()
		rrmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rrmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rrmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rrmat.albedo_texture = ring_tex
		rrmat.albedo_color = Color(0.82, 0.90, 0.98, 0.0)
		rmi.material_override = rrmat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmi.visible = false
		root.add_child(rmi)
		rain_ripples.append({
			"mi": rmi,
			"mat": rrmat,
			"age": 1.0,
			"dur": 0.45,
		})
	rig["rain_ripples"] = rain_ripples

	# 9. Footstep dust / wet splash / dragon downwash puffs pool
	var puff_tex := HD2DLib._get_soft_radial_tex()
	var foot_puffs: Array = []
	for i in range(FOOT_PUFF_COUNT):
		var pmi := MeshInstance3D.new()
		var pqm := QuadMesh.new()
		pqm.size = Vector2(0.32, 0.32)
		pmi.mesh = pqm
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		pmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		pmat.albedo_texture = puff_tex
		pmat.albedo_color = Color(0.76, 0.70, 0.58, 0.0)
		pmi.material_override = pmat
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pmi.visible = false
		root.add_child(pmi)
		foot_puffs.append({
			"mi": pmi,
			"mat": pmat,
			"age": 1.0,
			"dur": 0.48,
			"vel": Vector3.ZERO,
			"base_col": Color(0.76, 0.70, 0.58),
			"base_alpha": 0.42,
			"s0": 0.55,
			"s1": 1.55,
		})
	rig["foot_puffs"] = foot_puffs

	return rig


static func sync_rig(
	rig: Dictionary,
	delta: float,
	t_now: float,
	region_id: String,
	cam_focus: Vector3,
	boy_pos3: Vector3,
	boy_visible: bool,
	dragon_pos3: Vector3,
	dragon_active: bool,
	ground_y_fn: Callable,
	assets_ref,
	env_pack: Dictionary = {}
) -> void:
	if rig.is_empty() or not bool(rig.get("active", false)):
		return
	var root: Node3D = rig.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return

	var exterior := is_exterior_region(region_id)
	root.visible = exterior
	if not exterior:
		return

	var dt := clampf(delta, 0.0, 0.08)
	var wc = GameState.world_clock if GameState != null else null
	var wc_on := wc != null and bool(wc.enabled)
	var weather_kind: int = int(wc.weather_kind) if wc_on else 0
	var wetness: float = float(wc.wetness) if wc_on else 0.0
	var hour_now: float = float(wc.hour) if wc_on else 11.0
	var is_raining := weather_kind >= 2
	var is_storm := weather_kind >= 3
	var is_night := hour_now >= 19.5 or hour_now < 5.5
	var is_dusk_or_night := hour_now >= 17.8 or hour_now < 5.8

	# Dynamic wind wave & foliage sway sync
	var base_wind := 0.88
	match weather_kind:
		1: base_wind = 1.20
		2: base_wind = 1.60
		3: base_wind = 2.35
	var gust_wave := 1.0 + sin(t_now * 0.42) * 0.18 + sin(t_now * 1.13 + 1.4) * 0.10
	var wind_strength := base_wind * gust_wave
	rig["wind_strength"] = wind_strength
	var wdir: Vector2 = Vector2(rig.get("wind_dir", Vector2(0.86, 0.51)))
	HD2DLib.update_foliage_wind(t_now, wind_strength, wdir, wetness)
	HD2DLib.update_atmosphere_shaders(t_now, wetness)
	TerrainSplat.update_wetness(wetness)

	# 1. Sky Flocks (biome-aware gulls / crows / swallows)
	_sync_sky_birds(rig, dt, t_now, region_id, cam_focus, weather_kind, is_night)

	# 2. Startle-on-approach pecking ground birds
	_sync_ground_birds(rig, dt, t_now, region_id, cam_focus, boy_pos3, boy_visible, dragon_pos3, dragon_active, ground_y_fn, assets_ref, is_raining, is_night)

	# 3. Butterflies (clear/overcast day) & Dusk/Night fireflies + drifting leaves/golden motes
	_sync_micro_life(rig, dt, t_now, region_id, cam_focus, ground_y_fn, is_raining, is_dusk_or_night, wind_strength, hour_now)

	# 4. Sunlit drifting cloud shadows & volumetric golden-hour sunbeams
	_sync_cloud_shadows(rig, dt, cam_focus, ground_y_fn, weather_kind, is_night, hour_now)
	_sync_sun_shafts(rig, t_now, region_id, cam_focus, ground_y_fn, weather_kind, hour_now, env_pack)

	# 5. Volumetric rain streaks, ground splash ripples & storm lightning/thunder
	_sync_weather_fx(rig, dt, cam_focus, ground_y_fn, is_raining, is_storm, wind_strength, env_pack)

	# 6. Tactile footstep dust / wet splashes & dragon wing downwash
	_sync_foot_and_dragon_puffs(rig, dt, boy_pos3, boy_visible, dragon_pos3, dragon_active, ground_y_fn, wetness)


static func _biome_bird_style(region_id: String) -> String:
	match region_id:
		"bruges", "bruges_city", "outskirts", "ghent_city":
			return "gull"
		"wilds", "old_heverlee":
			return "swallow"
		_:
			return "crow"


static func _sync_sky_birds(rig: Dictionary, dt: float, t_now: float, region_id: String, cam_focus: Vector3, weather_kind: int, is_night: bool) -> void:
	var birds: Array = rig["sky_birds"]
	var style := _biome_bird_style(region_id)
	var need_mat_swap := str(rig.get("last_biome", "")) != style
	if need_mat_swap:
		rig["last_biome"] = style
	var want_mat: Material = rig["bird_mat_gull"] if style == "gull" else (rig["bird_mat_swallow"] if style == "swallow" else rig["bird_mat_crow"])

	var active_count := SKY_BIRD_COUNT
	if weather_kind == 3:
		active_count = 3
	elif weather_kind == 2 or is_night:
		active_count = 5
	elif weather_kind == 1:
		active_count = 10

	var alt_mul := 0.72 if weather_kind >= 2 else 1.0
	var style_scale := 1.05 if style == "gull" else (0.68 if style == "swallow" else 0.90)

	for i in range(birds.size()):
		var b: Dictionary = birds[i]
		var node: Node3D = b["node"]
		var show := i < active_count
		node.visible = show
		if not show:
			continue
		if need_mat_swap:
			(b["wl"] as MeshInstance3D).material_override = want_mat
			(b["wr"] as MeshInstance3D).material_override = want_mat

		var ang := float(b["ang"]) + float(b["ang_spd"]) * dt
		b["ang"] = ang
		var rx := float(b["orbit_rx"])
		var rz := float(b["orbit_rz"])
		var ox := float(b["offset_x"])
		var oz := float(b["offset_z"])
		var bx := cam_focus.x + ox + cos(ang) * rx
		var bz := cam_focus.z + oz + sin(ang) * rz
		var bob := sin(t_now * 0.9 + float(b["glide_seed"])) * 0.85
		var by := cam_focus.y + float(b["alt"]) * alt_mul + bob
		node.position = Vector3(bx, by, bz)

		# Tangent direction & gentle bank into the turn
		var vx := -sin(ang) * rx * float(b["ang_spd"])
		var vz := cos(ang) * rz * float(b["ang_spd"])
		var yaw := atan2(vx, vz)
		var bank := clampf(float(b["ang_spd"]) * 1.15, -0.35, 0.35)
		node.rotation = Vector3(0.0, yaw, bank)
		node.scale = Vector3.ONE * (float(b["scale_base"]) * style_scale)

		# Alternate graceful soaring glide & crisp wingbeats
		var glide_wave := sin(t_now * 0.65 + float(b["glide_seed"]))
		var flap_amp := 0.58 if glide_wave > -0.15 else 0.08
		var flap := sin(t_now * float(b["flap_rate"]) + float(b["flap_phase"])) * flap_amp + 0.10
		(b["wl"] as MeshInstance3D).rotation.z = -flap
		(b["wr"] as MeshInstance3D).rotation.z = flap


static func _sync_ground_birds(
	rig: Dictionary,
	dt: float,
	t_now: float,
	region_id: String,
	cam_focus: Vector3,
	boy_pos3: Vector3,
	boy_visible: bool,
	dragon_pos3: Vector3,
	dragon_active: bool,
	ground_y_fn: Callable,
	assets_ref,
	is_raining: bool,
	is_night: bool
) -> void:
	var gbirds: Array = rig["ground_birds"]
	var allow := not is_raining and not is_night
	var is_city := region_id in ["bruges", "bruges_city", "ghent_city", "louvain"]
	var bird_tint := Color(0.76, 0.78, 0.84) if is_city else Color(0.95, 0.95, 0.98)

	for i in range(gbirds.size()):
		var gb: Dictionary = gbirds[i]
		var spr: Sprite3D = gb["spr"]
		var st: String = str(gb["state"])
		var pos: Vector3 = Vector3(gb["pos"])

		if not allow and st != "fleeing":
			spr.visible = false
			gb["state"] = "unplaced"
			continue

		if st == "unplaced":
			# Spawn in a loose ring 7m..17m around camera focus so player walks into them naturally
			var ang := randf() * TAU
			var rad := randf_range(7.5, 17.5)
			var sp := Vector3(cam_focus.x + cos(ang) * rad, cam_focus.y, cam_focus.z + sin(ang) * rad)
			if ground_y_fn.is_valid():
				sp.y = float(ground_y_fn.call(sp))
			gb["pos"] = sp
			gb["state"] = "perched"
			gb["state_t"] = randf_range(1.2, 4.0)
			gb["hop_cd"] = randf_range(0.6, 2.4)
			gb["facing_x"] = 1.0 if randf() > 0.5 else -1.0
			spr.visible = true
			spr.position = sp
			spr.modulate = bird_tint
			continue

		if st == "perched":
			var d_cam := Vector2(pos.x - cam_focus.x, pos.z - cam_focus.z).length()
			if d_cam > 23.0:
				gb["state"] = "unplaced"
				spr.visible = false
				continue

			# Check startle proximity from Boy or Golden Dragon
			var threat_pos := Vector3.INF
			if boy_visible and boy_pos3.is_finite():
				var d_boy := Vector2(pos.x - boy_pos3.x, pos.z - boy_pos3.z).length()
				if d_boy < 3.6:
					threat_pos = boy_pos3
			if not threat_pos.is_finite() and dragon_active and dragon_pos3.is_finite():
				var d_drg := Vector2(pos.x - dragon_pos3.x, pos.z - dragon_pos3.z).length()
				if d_drg < 7.5:
					threat_pos = dragon_pos3

			if threat_pos.is_finite():
				gb["state"] = "fleeing"
				gb["state_t"] = randf_range(2.2, 3.4)
				var away2 := Vector2(pos.x - threat_pos.x, pos.z - threat_pos.z)
				if away2.length_squared() < 0.01:
					away2 = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
				away2 = away2.normalized().rotated(randf_range(-0.45, 0.45))
				var spd := randf_range(6.8, 9.6)
				gb["vel"] = Vector3(away2.x * spd, randf_range(3.6, 5.2), away2.y * spd)
				gb["facing_x"] = 1.0 if away2.x >= 0.0 else -1.0
				if SoundManager != null and SoundManager.has_method("play_bird_startle"):
					SoundManager.play_bird_startle()
			else:
				# Gentle idle pecking & occasional little hop
				var hop_cd := float(gb["hop_cd"]) - dt
				var hop_y := 0.0
				if hop_cd <= 0.0:
					gb["hop_cd"] = randf_range(1.4, 3.8)
					var step_dir := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
					pos.x += step_dir.x * 0.28
					pos.z += step_dir.y * 0.28
					if ground_y_fn.is_valid():
						pos.y = float(ground_y_fn.call(pos))
					gb["pos"] = pos
					gb["facing_x"] = 1.0 if step_dir.x >= 0.0 else -1.0
				elif hop_cd > 1.25:
					hop_y = sin((hop_cd - 1.25) * 14.0) * 0.08
				gb["hop_cd"] = hop_cd
				spr.visible = true
				spr.position = pos + Vector3(0.0, maxf(0.0, hop_y), 0.0)
				spr.flip_h = float(gb["facing_x"]) < 0.0
				spr.modulate = bird_tint
				if assets_ref != null:
					var peck_f := 1 if (int(t_now * 2.6 + float(gb["phase"])) % 4 == 0) else 0
					var tname := "prop_farm_crow_%d.png" % peck_f
					HD2DLib.apply_sprite3d_frame(spr, assets_ref.get_tex(tname), tname)
		elif st == "fleeing":
			var vel: Vector3 = Vector3(gb["vel"])
			vel.y = lerpf(vel.y, 1.6, dt * 1.4)
			pos += vel * dt
			gb["pos"] = pos
			gb["vel"] = vel
			gb["state_t"] = float(gb["state_t"]) - dt
			spr.visible = true
			spr.position = pos
			spr.flip_h = vel.x < 0.0
			spr.modulate = bird_tint
			if assets_ref != null:
				var wing_f := int(t_now * 14.0 + float(gb["phase"])) % 2
				var tname := "prop_farm_crow_%d.png" % wing_f
				HD2DLib.apply_sprite3d_frame(spr, assets_ref.get_tex(tname), tname)
			if float(gb["state_t"]) <= 0.0:
				gb["state"] = "unplaced"
				spr.visible = false


static func _sync_micro_life(
	rig: Dictionary,
	dt: float,
	t_now: float,
	region_id: String,
	cam_focus: Vector3,
	ground_y_fn: Callable,
	is_raining: bool,
	is_dusk_or_night: bool,
	wind_strength: float,
	hour_now: float = 11.0
) -> void:
	var is_rural := region_id in ["wilds", "old_heverlee", "brabant_fens", "outskirts", "sanctuary", "meuse_crossroads"]
	var bfly_want := (BUTTERFLY_COUNT if is_rural else 3) if (not is_raining and not is_dusk_or_night) else 0
	var butterflies: Array = rig["butterflies"]

	for i in range(butterflies.size()):
		var bf: Dictionary = butterflies[i]
		var node: Node3D = bf["node"]
		if i >= bfly_want:
			node.visible = false
			bf["placed"] = false
			continue
		var pos: Vector3 = Vector3(bf["pos"])
		if not bool(bf["placed"]) or Vector2(pos.x - cam_focus.x, pos.z - cam_focus.z).length() > 16.5:
			var ang := randf() * TAU
			var rad := randf_range(3.0, 12.5)
			pos = Vector3(cam_focus.x + cos(ang) * rad, cam_focus.y + 0.9, cam_focus.z + sin(ang) * rad)
			bf["placed"] = true

		bf["turn_t"] = float(bf["turn_t"]) - dt
		if float(bf["turn_t"]) <= 0.0:
			bf["turn_t"] = randf_range(0.55, 1.85)
			bf["drift_ang"] = float(bf["drift_ang"]) + randf_range(-1.35, 1.35)
		var dang := float(bf["drift_ang"])
		pos.x += cos(dang) * 1.15 * dt
		pos.z += sin(dang) * 1.15 * dt
		var gy := float(ground_y_fn.call(pos)) if ground_y_fn.is_valid() else cam_focus.y
		var bob := sin(t_now * 5.2 + float(bf["phase"])) * 0.24
		pos.y = gy + float(bf["alt_off"]) + bob
		bf["pos"] = pos

		node.visible = true
		node.position = pos
		node.rotation = Vector3(0.0, atan2(cos(dang), sin(dang)), 0.0)
		var flutter := sin(t_now * 24.0 + float(bf["phase"])) * 0.95
		(bf["wl"] as MeshInstance3D).rotation.z = -absf(flutter)
		(bf["wr"] as MeshInstance3D).rotation.z = absf(flutter)

	# Drifting windborne leaves / golden sunlit pollen motes
	var leaf_gpu: GPUParticles3D = rig.get("leaf_gpu")
	var leaf_pm: ParticleProcessMaterial = rig.get("leaf_pm")
	var leaf_mat: StandardMaterial3D = rig.get("leaf_mat")
	if leaf_gpu != null and is_instance_valid(leaf_gpu):
		var show_leaves := not is_raining and not is_dusk_or_night
		leaf_gpu.visible = show_leaves
		leaf_gpu.emitting = show_leaves
		if show_leaves:
			leaf_gpu.position = cam_focus + Vector3(0.0, 2.4, 0.0)
			if leaf_pm != null:
				leaf_pm.initial_velocity_min = 0.55 * wind_strength
				leaf_pm.initial_velocity_max = 1.45 * wind_strength
			if leaf_mat != null:
				var is_golden := (hour_now < 8.5 or hour_now > 15.8)
				var want_lcol: Color
				if is_golden:
					want_lcol = Color(1.0, 0.84, 0.44, 0.78)
				elif region_id in ["wilds", "old_heverlee"]:
					want_lcol = Color(0.84, 0.74, 0.36, 0.82)
				elif region_id in ["bruges", "outskirts", "brabant_fens"]:
					want_lcol = Color(0.92, 0.90, 0.74, 0.64)
				else:
					want_lcol = Color(0.96, 0.88, 0.62, 0.68)
				if not leaf_mat.albedo_color.is_equal_approx(want_lcol):
					leaf_mat.albedo_color = want_lcol

	# Dusk/Night warm-gold fireflies
	var ff_gpu: GPUParticles3D = rig.get("firefly_gpu")
	if ff_gpu != null and is_instance_valid(ff_gpu):
		var show_ff := is_dusk_or_night and not is_raining
		ff_gpu.visible = show_ff
		ff_gpu.emitting = show_ff
		if show_ff:
			ff_gpu.position = cam_focus + Vector3(0.0, 1.3, 0.0)


static func _sync_cloud_shadows(
	rig: Dictionary,
	dt: float,
	cam_focus: Vector3,
	ground_y_fn: Callable,
	weather_kind: int,
	is_night: bool,
	hour_now: float = 11.0
) -> void:
	var clouds: Array = rig["cloud_shadows"]
	var show := (weather_kind <= 1) and not is_night
	var wdir: Vector2 = Vector2(rig["wind_dir"])
	var w_spd: float = 1.65 * float(rig["wind_strength"])
	var alpha_scale := 1.0 if weather_kind == 0 else 0.65
	var is_warm_hour := (hour_now < 8.0 or hour_now > 16.5)
	var shadow_rgb := Color(0.10, 0.09, 0.19) if is_warm_hour else Color(0.07, 0.11, 0.20)

	for c_v in clouds:
		var c: Dictionary = c_v
		var mi: MeshInstance3D = c["mi"]
		if not show:
			mi.visible = false
			continue
		var ox := float(c["off_x"]) + wdir.x * w_spd * float(c["spd_mul"]) * dt
		var oz := float(c["off_z"]) + wdir.y * w_spd * float(c["spd_mul"]) * dt
		if ox > 28.0:
			ox -= 56.0
		elif ox < -28.0:
			ox += 56.0
		if oz > 24.0:
			oz -= 48.0
		elif oz < -24.0:
			oz += 48.0
		c["off_x"] = ox
		c["off_z"] = oz

		var px := cam_focus.x + ox
		var pz := cam_focus.z + oz
		var gy := float(ground_y_fn.call(Vector3(px, cam_focus.y, pz))) if ground_y_fn.is_valid() else cam_focus.y
		mi.visible = true
		mi.position = Vector3(px, gy + 0.08, pz)
		var cmat: StandardMaterial3D = c["mat"]
		# Soft edge fade near wrap bounds so shadows never pop in/out
		var edge_fade := clampf(1.0 - maxf(absf(ox) / 27.0, absf(oz) / 23.0), 0.0, 1.0)
		edge_fade = smoothstep(0.0, 0.35, edge_fade)
		cmat.albedo_color = Color(shadow_rgb.r, shadow_rgb.g, shadow_rgb.b, float(c["base_alpha"]) * alpha_scale * edge_fade)


static func _sync_sun_shafts(
	rig: Dictionary,
	t_now: float,
	region_id: String,
	cam_focus: Vector3,
	ground_y_fn: Callable,
	weather_kind: int,
	hour_now: float,
	env_pack: Dictionary
) -> void:
	var shafts: Array = rig.get("sun_shafts", [])
	var smat: StandardMaterial3D = rig.get("sun_shaft_mat") as StandardMaterial3D
	if shafts.is_empty() or smat == null:
		return

	# Volumetric sunbeams shine in clear weather from dawn through golden-hour dusk
	var day_vis: float = 0.0
	if weather_kind == 0 and hour_now >= 6.0 and hour_now <= 19.2:
		var dawn_in: float = smoothstep(6.0, 7.2, hour_now)
		var dusk_out: float = 1.0 - smoothstep(18.0, 19.2, hour_now)
		var golden_boost: float = 1.0 + 0.55 * maxf(1.0 - smoothstep(6.0, 9.5, hour_now), smoothstep(15.2, 18.6, hour_now))
		var biome_mul: float = 1.25 if region_id in ["wilds", "old_heverlee", "sanctuary", "meuse_crossroads"] else 0.85
		day_vis = dawn_in * dusk_out * golden_boost * biome_mul

	var show := day_vis > 0.04
	if not show:
		for s_v in shafts:
			((s_v as Dictionary)["mi"] as MeshInstance3D).visible = false
		return

	# Color shifts from rose-amber dawn -> sunlit honey midday -> warm fiery dusk
	var shaft_col: Color
	if hour_now < 8.5:
		shaft_col = Color(1.0, 0.80, 0.54)
	elif hour_now > 16.0:
		shaft_col = Color(1.0, 0.72, 0.40)
	else:
		shaft_col = Color(1.0, 0.94, 0.72)

	var base_alpha: float = clampf(0.068 * day_vis, 0.02, 0.145)
	smat.albedo_color = Color(shaft_col.r, shaft_col.g, shaft_col.b, base_alpha)

	var tilt_z: float = -0.34
	var sun_n = env_pack.get("sun") if not env_pack.is_empty() else null
	if sun_n is DirectionalLight3D:
		var sun_yaw_deg: float = (sun_n as DirectionalLight3D).rotation_degrees.y
		tilt_z = clampf(deg_to_rad(-sun_yaw_deg * 0.35), -0.48, 0.48)

	for s_v in shafts:
		var s: Dictionary = s_v
		var mi: MeshInstance3D = s["mi"]
		var ph: float = float(s["phase"])
		var drift_x: float = sin(t_now * 0.14 + ph) * 1.4
		var drift_z: float = cos(t_now * 0.11 + ph) * 1.1
		var sx: float = cam_focus.x + float(s["off_x"]) + drift_x
		var sz: float = cam_focus.z + float(s["off_z"]) + drift_z
		var gy: float = float(ground_y_fn.call(Vector3(sx, cam_focus.y, sz))) if ground_y_fn.is_valid() else cam_focus.y
		var breathe: float = 0.92 + 0.12 * sin(t_now * 0.55 + ph)
		mi.visible = true
		mi.position = Vector3(sx, gy + 5.2, sz)
		mi.rotation = Vector3(0.0, 0.0, tilt_z)
		mi.scale = Vector3(float(s["scale_w"]) * breathe, float(s["scale_h"]), 1.0)


static func _sync_weather_fx(
	rig: Dictionary,
	dt: float,
	cam_focus: Vector3,
	ground_y_fn: Callable,
	is_raining: bool,
	is_storm: bool,
	wind_strength: float,
	env_pack: Dictionary
) -> void:
	# Slanted 3D rain particles
	var rain_gpu: GPUParticles3D = rig.get("rain_gpu")
	var rain_pm: ParticleProcessMaterial = rig.get("rain_pm")
	if rain_gpu != null and is_instance_valid(rain_gpu):
		rain_gpu.visible = is_raining
		rain_gpu.emitting = is_raining
		if is_raining:
			rain_gpu.position = cam_focus + Vector3(0.0, 12.5, 0.0)
			var want_ratio := 1.0 if is_storm else 0.58
			if not is_equal_approx(rain_gpu.amount_ratio, want_ratio):
				rain_gpu.amount_ratio = want_ratio
			if rain_pm != null:
				var slant := 0.32 if is_storm else 0.14
				rain_pm.direction = Vector3(slant * wind_strength * 0.5, -1.0, 0.08).normalized()

	# Ground rain splash ripples
	var ripples: Array = rig["rain_ripples"]
	if is_raining:
		var r_cd := float(rig["ripple_cd"]) - dt
		if r_cd <= 0.0:
			rig["ripple_cd"] = 0.035 if is_storm else 0.065
			var idx := int(rig["ripple_cursor"]) % ripples.size()
			rig["ripple_cursor"] = idx + 1
			var rp: Dictionary = ripples[idx]
			var rmi: MeshInstance3D = rp["mi"]
			var rx := cam_focus.x + randf_range(-11.5, 11.5)
			var rz := cam_focus.z + randf_range(-10.5, 10.5)
			var gy := float(ground_y_fn.call(Vector3(rx, cam_focus.y, rz))) if ground_y_fn.is_valid() else cam_focus.y
			rmi.position = Vector3(rx, gy + 0.065, rz)
			rp["age"] = 0.0
			rp["dur"] = randf_range(0.32, 0.52)
		else:
			rig["ripple_cd"] = r_cd

	for rp_v in ripples:
		var rp: Dictionary = rp_v
		var age := float(rp["age"])
		var dur := float(rp["dur"])
		var rmi: MeshInstance3D = rp["mi"]
		if age >= dur:
			rmi.visible = false
			continue
		age += dt
		rp["age"] = age
		var u := clampf(age / maxf(0.05, dur), 0.0, 1.0)
		rmi.visible = true
		var sc := lerpf(0.28, 1.15, u)
		rmi.scale = Vector3(sc, 1.0, sc)
		var rmat: StandardMaterial3D = rp["mat"]
		rmat.albedo_color.a = (1.0 - u) * (0.42 if is_storm else 0.30)

	# Storm lightning double-flash & delayed distant thunder rumble
	var flash := float(rig["lightning_flash"])
	if is_storm:
		var lcd := float(rig["lightning_cd"]) - dt
		if lcd <= 0.0:
			flash = 1.0
			rig["lightning_cd"] = randf_range(10.0, 20.0)
			rig["thunder_delay"] = randf_range(0.45, 1.15)
		else:
			rig["lightning_cd"] = lcd
	else:
		rig["lightning_cd"] = minf(float(rig["lightning_cd"]), 6.0)

	var tdelay := float(rig["thunder_delay"])
	if tdelay >= 0.0:
		tdelay -= dt
		if tdelay <= 0.0:
			rig["thunder_delay"] = -1.0
			if SoundManager != null and SoundManager.has_method("play_distant_thunder"):
				SoundManager.play_distant_thunder()
		else:
			rig["thunder_delay"] = tdelay

	if flash > 0.0:
		flash = maxf(0.0, flash - dt * 3.8)
		rig["lightning_flash"] = flash
		if not env_pack.is_empty():
			# Crisp double-flicker envelope
			var pulse := flash if (flash > 0.65 or (flash > 0.25 and flash < 0.48)) else (flash * 0.25)
			var sun: DirectionalLight3D = env_pack.get("sun") as DirectionalLight3D
			var sky_mat: ProceduralSkyMaterial = env_pack.get("sky_mat") as ProceduralSkyMaterial
			if sun != null and is_instance_valid(sun):
				sun.light_energy += pulse * 1.55
				sun.light_color = sun.light_color.lerp(Color(0.78, 0.88, 1.0), pulse * 0.75)
			if sky_mat != null:
				sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.72, 0.82, 0.98), pulse * 0.65)


static func _spawn_puff(
	rig: Dictionary,
	pos: Vector3,
	vel: Vector3,
	col: Color,
	alpha: float,
	dur: float,
	s0: float,
	s1: float
) -> void:
	var puffs: Array = rig["foot_puffs"]
	var idx := int(rig["puff_cursor"]) % puffs.size()
	rig["puff_cursor"] = idx + 1
	var pf: Dictionary = puffs[idx]
	var pmi: MeshInstance3D = pf["mi"]
	pmi.position = pos
	pmi.visible = true
	pf["age"] = 0.0
	pf["dur"] = dur
	pf["vel"] = vel
	pf["base_col"] = col
	pf["base_alpha"] = alpha
	pf["s0"] = s0
	pf["s1"] = s1


static func _sync_foot_and_dragon_puffs(
	rig: Dictionary,
	dt: float,
	boy_pos3: Vector3,
	boy_visible: bool,
	dragon_pos3: Vector3,
	dragon_active: bool,
	ground_y_fn: Callable,
	wetness: float
) -> void:
	# Boy footstep dust / wet mud-spray puffs
	var prev_pos: Vector3 = Vector3(rig["prev_boy_pos"])
	if boy_visible and boy_pos3.is_finite():
		if prev_pos.is_finite():
			var move_v := boy_pos3 - prev_pos
			var horiz_d := Vector2(move_v.x, move_v.z).length()
			if horiz_d > 0.01 and horiz_d < 3.5:
				var acc := float(rig["foot_step_acc"]) + horiz_d
				if acc >= 0.95:
					acc = fmod(acc, 0.95)
					var wet := wetness >= 0.45
					var pcol := Color(0.78, 0.86, 0.94) if wet else Color(0.74, 0.67, 0.54)
					var back_dir := Vector3(-move_v.x, 0.0, -move_v.z).normalized()
					var vel := back_dir * randf_range(0.45, 0.95) + Vector3(randf_range(-0.25, 0.25), randf_range(0.45, 0.95), randf_range(-0.25, 0.25))
					_spawn_puff(rig, boy_pos3 + Vector3(0.0, 0.14, 0.0), vel, pcol, 0.36 if wet else 0.30, 0.42, 0.45, 1.35)
				rig["foot_step_acc"] = acc
		rig["prev_boy_pos"] = boy_pos3
	else:
		rig["prev_boy_pos"] = Vector3.INF

	# Golden Dragon low-altitude wing downwash puffs
	var dcd := float(rig["dragon_gust_cd"]) - dt
	if dragon_active and dragon_pos3.is_finite() and dcd <= 0.0:
		var dgy := float(ground_y_fn.call(dragon_pos3)) if ground_y_fn.is_valid() else dragon_pos3.y
		var alt := dragon_pos3.y - dgy
		if alt >= 0.15 and alt <= 4.2:
			dcd = 0.22
			for k in range(2):
				var ang := randf() * TAU
				var radial := Vector3(cos(ang), 0.0, sin(ang))
				var pcol := Color(0.95, 0.80, 0.44) if (k == 0) else Color(0.76, 0.70, 0.56)
				_spawn_puff(
					rig,
					Vector3(dragon_pos3.x, dgy + 0.18, dragon_pos3.z) + radial * 0.45,
					radial * randf_range(1.6, 2.6) + Vector3(0.0, randf_range(0.35, 0.75), 0.0),
					pcol,
					0.36,
					0.55,
					0.65,
					2.1
				)
	rig["dragon_gust_cd"] = maxf(0.0, dcd)

	# Integrate & fade active puffs
	var puffs: Array = rig["foot_puffs"]
	for pf_v in puffs:
		var pf: Dictionary = pf_v
		var age := float(pf["age"])
		var dur := float(pf["dur"])
		var pmi: MeshInstance3D = pf["mi"]
		if age >= dur:
			pmi.visible = false
			continue
		age += dt
		pf["age"] = age
		var u := clampf(age / maxf(0.05, dur), 0.0, 1.0)
		var vel: Vector3 = Vector3(pf["vel"])
		pmi.position += vel * dt
		pf["vel"] = vel * maxf(0.0, 1.0 - dt * 2.8)
		var sc := lerpf(float(pf["s0"]), float(pf["s1"]), u)
		pmi.scale = Vector3.ONE * sc
		var pmat: StandardMaterial3D = pf["mat"]
		var bc: Color = Color(pf["base_col"])
		pmat.albedo_color = Color(bc.r, bc.g, bc.b, (1.0 - u) * float(pf["base_alpha"]))
