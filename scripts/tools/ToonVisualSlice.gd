extends Node3D

## Real-Time Godot 4.3 Stylized Painterly 3D Visual Slice ("Port of Bruges Corner").
## Target fidelity benchmark: Sea of Thieves / Fable / stylized painterly PBR in Vulkan Forward+.
## Controls: [1] Reference Shot | [2] Character Close-Up | [3] Side/3-4 Check | [H] HUD | Drag/Scroll Orbit

const STYLIZED_SHADER := preload("res://scripts/shaders/stylized_painterly_pbr.gdshader")
const COBBLE_SHADER := preload("res://scripts/shaders/stylized_cobble_ground.gdshader")

const SLICE_DIR := "res://assets/models/toon_slice/"
const VILLAGE_DIR := "res://assets/models/village_poc/"

var _world_env: WorldEnvironment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _lantern_light: OmniLight3D
var _cam: Camera3D

var _boy_root: Node3D
var _willem_root: Node3D
var _hud_layer: CanvasLayer
var _hud_label: Label
var _hud_stats: Label

var _cam_mode: int = 0
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = -0.11
var _orbit_dist: float = 5.15
var _orbit_target := Vector3(0.05, 1.32, -0.35)
var _dragging: bool = false
var _time_sec: float = 0.0

var _capture_mode: bool = false
var _cap_queue: Array[Dictionary] = []
var _cap_idx: int = 0
var _cap_wait: int = 0
var _fps_samples: Array[float] = []


func _ready() -> void:
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	_capture_mode = all_args.has("--capture-toon-slice")

	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("Wings of the Brotherhood — Stylized 3D Visual Slice (Godot 4.3 Forward+)")

	_setup_environment()
	_setup_ground_and_water()
	_setup_architecture_and_props()
	_setup_hero_characters()
	_setup_camera()
	_setup_hud()

	if _capture_mode:
		_hud_layer.visible = false
		_cap_queue = [
			{"mode": 0, "name": "slice_main_wide"},
			{"mode": 1, "name": "slice_chars_closeup"},
			{"mode": 2, "name": "slice_threequarter_side"},
		]
		_apply_camera_preset(0)
		_cap_wait = 18
	else:
		_apply_camera_preset(0)


func _setup_environment() -> void:
	_world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	# Luminous golden-hour coastal Flanders sky: soft slate-blue zenith melting into warm amber-peach horizon!
	_sky_mat.sky_top_color = Color(0.38, 0.50, 0.68)
	_sky_mat.sky_horizon_color = Color(1.0, 0.85, 0.62)
	_sky_mat.sky_curve = 0.22
	_sky_mat.ground_bottom_color = Color(0.24, 0.22, 0.24)
	_sky_mat.ground_horizon_color = Color(0.96, 0.80, 0.60)
	_sky_mat.sun_angle_max = 30.0
	_sky_mat.sun_curve = 0.16
	sky.sky_material = _sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY

	# Cool lavender-blue sky ambient -> creates rich warm-key vs cool-shadow contrast matching reference!
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.50, 0.68)
	env.ambient_light_sky_contribution = 0.42
	env.ambient_light_energy = 0.44

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.16
	env.tonemap_white = 5.0

	# Restrained warm golden-peach distance haze ONLY in the far harbor & horizon (midground stays 100% crisp!)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(1.0, 0.86, 0.64)
	env.fog_light_energy = 1.15
	env.fog_sun_scatter = 0.78
	env.fog_depth_begin = 28.0
	env.fog_depth_end = 110.0
	env.fog_depth_curve = 1.15
	env.fog_aerial_perspective = 0.28
	env.fog_sky_affect = 0.16

	# Forward+ SSAO (crisp dark contact grounding under boots/barrels/posts!) + soft lantern bloom!
	var is_rd := RenderingServer.get_rendering_device() != null
	if is_rd:
		env.ssao_enabled = true
		env.ssao_radius = 0.54
		env.ssao_intensity = 1.95
		env.ssao_power = 1.60
		env.ssao_detail = 0.55
		env.ssao_horizon = 0.08
		env.ssil_enabled = false
		env.glow_enabled = true
		env.glow_normalized = true
		env.glow_intensity = 0.45
		env.glow_strength = 0.76
		env.glow_bloom = 0.22
		env.glow_hdr_threshold = 1.15
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.03
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.06

	_world_env.environment = env
	add_child(_world_env)

	# Low golden late-afternoon sun from UPPER-RIGHT matching reference shadows:
	# casts BOLD diagonal cool-slate shadows left-forward across cobbles, rakes golden light across
	# Boy's face, Willem's sleeves/shoulders, golden barn roof & brick quoins!
	_sun = DirectionalLight3D.new()
	_sun.name = "GoldenHourSun"
	_sun.rotation_degrees = Vector3(-24.0, 96.0, 0.0)
	_sun.light_color = Color(1.0, 0.87, 0.65)
	_sun.light_energy = 2.48
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.045
	_sun.shadow_normal_bias = 1.80
	_sun.shadow_blur = 1.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = 38.0
	_sun.directional_shadow_blend_splits = true
	add_child(_sun)

	# Restrained cool-warm cobble bounce fill (keeps shaded wood/brick readable WITHOUT washing out cast shadows!)
	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "WarmBounceFill"
	_fill_light.rotation_degrees = Vector3(-22.0, -78.0, 0.0)
	_fill_light.light_color = Color(0.68, 0.66, 0.78)
	_fill_light.light_energy = 0.16
	_fill_light.shadow_enabled = false
	add_child(_fill_light)

	# Warm frosted lantern glow on foreground left
	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "HeroLanternLight"
	_lantern_light.position = Vector3(-1.58, 2.75, -0.35)
	_lantern_light.light_color = Color(1.0, 0.78, 0.36)
	_lantern_light.light_energy = 1.45
	_lantern_light.omni_range = 8.5
	_lantern_light.omni_attenuation = 1.35
	_lantern_light.shadow_enabled = false
	add_child(_lantern_light)


func _load_tex(res_path: String) -> Texture2D:
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(res_path):
		var t = load(res_path)
		if t is Texture2D:
			return t
	return null


func _load_glb(res_path: String) -> Node3D:
	# Prefer direct GLTFDocument load for assets/models/toon_slice so freshly rebuilt GLBs always
	# reflect immediately without waiting for Godot editor re-import!
	var abs_p := ProjectSettings.globalize_path(res_path)
	if res_path.begins_with(SLICE_DIR) and FileAccess.file_exists(abs_p):
		var gltf := GLTFDocument.new()
		var st := GLTFState.new()
		if gltf.append_from_file(abs_p, st) == OK:
			return gltf.generate_scene(st) as Node3D
	if ResourceLoader.exists(res_path):
		var packed := load(res_path) as PackedScene
		if packed != null:
			return packed.instantiate() as Node3D
	if FileAccess.file_exists(abs_p):
		var gltf2 := GLTFDocument.new()
		var st2 := GLTFState.new()
		if gltf2.append_from_file(abs_p, st2) == OK:
			return gltf2.generate_scene(st2) as Node3D
	push_warning("ToonVisualSlice: missing GLB %s" % res_path)
	return Node3D.new()


func _setup_ground_and_water() -> void:
	# Stylized Bruges Cobblestone Plaza
	var ground := MeshInstance3D.new()
	ground.name = "StylizedCobblePlaza"
	var pm := PlaneMesh.new()
	pm.size = Vector2(72.0, 52.0)
	var cmat := ShaderMaterial.new()
	cmat.shader = COBBLE_SHADER
	var alb := _load_tex(SLICE_DIR + "textures/cobble_albedo.png")
	var nrm := _load_tex(SLICE_DIR + "textures/cobble_normal.png")
	var rgh := _load_tex(SLICE_DIR + "textures/cobble_rough.png")
	var hgt := _load_tex(SLICE_DIR + "textures/cobble_height.png")
	if alb != null:
		cmat.set_shader_parameter("albedo_tex", alb)
	if nrm != null:
		cmat.set_shader_parameter("normal_tex", nrm)
	if rgh != null:
		cmat.set_shader_parameter("rough_tex", rgh)
	if hgt != null:
		cmat.set_shader_parameter("height_tex", hgt)
		cmat.set_shader_parameter("use_height_tex", true)
	cmat.set_shader_parameter("tile_scale", 0.40)
	cmat.set_shader_parameter("parallax_depth", 0.026)
	cmat.set_shader_parameter("normal_strength", 1.35)
	cmat.set_shader_parameter("sheen_strength", 0.24)
	cmat.set_shader_parameter("cobble_tint", Color(1.00, 0.96, 0.91))
	pm.material = cmat
	ground.mesh = pm
	ground.position = Vector3(0.0, 0.0, -6.0)
	add_child(ground)

	# Dressed stone quay lip separating plaza from distant Zwin estuary
	var quay_lip := MeshInstance3D.new()
	var qbm := BoxMesh.new()
	qbm.size = Vector3(68.0, 0.35, 0.85)
	var qmat := StandardMaterial3D.new()
	qmat.albedo_color = Color(0.68, 0.65, 0.60)
	qmat.roughness = 0.78
	qbm.material = qmat
	quay_lip.mesh = qbm
	quay_lip.position = Vector3(0.0, 0.02, -26.2)
	add_child(quay_lip)

	# Calm misty Zwin estuary harbor water behind the quay
	var water := MeshInstance3D.new()
	water.name = "HarborEstuaryWater"
	var wm := PlaneMesh.new()
	wm.size = Vector2(260.0, 180.0)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.42, 0.48, 0.54)
	wmat.roughness = 0.24
	wmat.metallic = 0.12
	wm.material = wmat
	water.mesh = wm
	water.position = Vector3(0.0, -0.38, -116.0)
	add_child(water)


func _place_glb(res_path: String, node_name: String, pos: Vector3, rot_y_deg: float, sc: float = 1.0, stylize: bool = true, is_character: bool = false) -> Node3D:
	var n := _load_glb(res_path)
	n.name = node_name
	n.position = pos
	n.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	n.scale = Vector3.ONE * sc
	add_child(n)
	if stylize:
		_apply_stylized_shader_recursive(n, is_character)
	return n


func _setup_architecture_and_props() -> void:
	# 1. Foreground Left Hero Wrought-Iron Street Lantern (cleanly on left third, full silhouette visible!)
	_place_glb(SLICE_DIR + "hero_lantern_stylized.glb", "HeroLantern", Vector3(-3.05, 0.0, -1.65), 10.0, 1.02)
	if _lantern_light != null:
		_lantern_light.position = Vector3(-2.35, 2.75, -1.65)

	# 2. Foreground Right Hero 2-Story Flemish Brick & Half-Timbered Guildhouse (frames right 30%!)
	_place_glb(SLICE_DIR + "hero_guildhouse_right.glb", "HeroGuildhouseRight", Vector3(7.65, 0.0, -3.2), -16.0, 1.00)

	# 3. Midground Center Hero Red-and-Cream Striped Market Stall + Produce + 2 Hooped Oak Barrels
	_place_glb(SLICE_DIR + "hero_market_stall.glb", "HeroMarketStall", Vector3(-1.35, 0.0, -6.4), 10.0, 1.02)

	# 4. Midground Left-Center Church Pulpit (with crimson-gold cross banner!) & Secondary Awning Stall
	_place_glb(VILLAGE_DIR + "church_pulpit.glb", "MidPulpit", Vector3(-5.1, 0.0, -10.0), 18.0, 0.96)
	_place_glb(VILLAGE_DIR + "market_stall.glb", "BackMarketStall", Vector3(-6.8, 0.0, -13.4), 12.0, 0.94)

	# 5. Midground Left Golden-Thatched Timber Barn + Fence + Slender Church Spire silhouetted against open golden sky!
	var barn := _place_glb(VILLAGE_DIR + "farm_timber_barn.glb", "LeftThatchedBarn", Vector3(-13.2, 0.0, -15.6), 30.0, 0.80)
	# Warm sunlit straw-ochre thatch tint (NOT radioactive cheddar-yellow!) + lighter readable barn walls
	for mi in barn.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for si in range(m.mesh.get_surface_count()):
			var sm := m.get_surface_override_material(si) as ShaderMaterial
			var orig := m.mesh.surface_get_material(si)
			if sm != null and orig != null:
				var nm := orig.resource_name.to_lower()
				if "thatch" in nm or "roof" in nm or "straw" in nm:
					sm.set_shader_parameter("albedo_tint", Color(1.36, 1.22, 0.78))
				else:
					sm.set_shader_parameter("albedo_tint", Color(1.35, 1.25, 1.15))
	_place_glb(VILLAGE_DIR + "timber_fence_section.glb", "BarnFenceA", Vector3(-8.8, 0.0, -13.2), 22.0, 0.96)
	var spire_path := SLICE_DIR + "hero_church_spire.glb"
	if not FileAccess.file_exists(ProjectSettings.globalize_path(spire_path)):
		spire_path = VILLAGE_DIR + "distant_church_spire.glb"
	_place_glb(spire_path, "BackgroundChurchSpire", Vector3(-11.4, 0.0, -32.0), 14.0, 0.72)

	# 6. Center-Back Stepped-Gable Flemish Guildhouses pushed slightly back for spacious harbor plaza depth!
	_place_glb(VILLAGE_DIR + "rowhouse_step_a.glb", "BackStepGableLeft", Vector3(-8.2, 0.0, -25.2), 6.0, 0.94)
	_place_glb(VILLAGE_DIR + "rowhouse_step_b.glb", "BackStepGableCenter", Vector3(-2.9, 0.0, -25.8), 3.0, 0.94)

	# 7. Far Right Alley House with muted weathered terracotta roof (kills loud red checkerboard!)
	var alley_h := _place_glb(VILLAGE_DIR + "cottage_plaster_terra.glb", "AlleyHouseRight", Vector3(10.2, 0.0, -21.5), -16.0, 0.94)
	for mi in alley_h.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for si in range(m.mesh.get_surface_count()):
			var sm := m.get_surface_override_material(si) as ShaderMaterial
			var orig := m.mesh.surface_get_material(si)
			if sm != null and orig != null and ("roof" in orig.resource_name.to_lower() or "tile" in orig.resource_name.to_lower()):
				sm.set_shader_parameter("albedo_tint", Color(0.68, 0.56, 0.48))

	# 8. Harbor Gap Focal Landmarks: Graceful Distant Flemish Tall Ship + Sunlit Coastal Tree!
	var cog_path := SLICE_DIR + "hero_distant_cog.glb"
	if not FileAccess.file_exists(ProjectSettings.globalize_path(cog_path)):
		cog_path = VILLAGE_DIR + "cog_de_zwaan.glb"
	_place_glb(cog_path, "HarborCogShip", Vector3(1.85, 0.25, -28.0), -22.0, 1.05)
	var tree := _place_glb(VILLAGE_DIR + "stylized_oak_tree.glb", "HarborCoastalTree", Vector3(5.05, 0.0, -24.0), 25.0, 1.06)
	for mi in tree.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for si in range(m.mesh.get_surface_count()):
			var bm := m.get_active_material(si) as BaseMaterial3D
			if bm != null and ("leaf" in bm.resource_name.to_lower() or "foliage" in bm.resource_name.to_lower()):
				bm.albedo_color = Color(1.16, 1.12, 0.84)

	# 9. Storytelling midground townswoman (integrated cleanly into alley shadow!) & quay barrel (removed black/yellow pillar!)
	_place_glb(VILLAGE_DIR + "physics_barrel.glb", "DistantQuayBarrel", Vector3(1.55, 0.0, -15.2), 15.0, 0.95)
	var clara := _place_glb(VILLAGE_DIR + "char_clara_3d.glb", "BgTownswomanRight", Vector3(5.35, 0.0, -11.4), -34.0, 0.92, true, true)
	for mi in clara.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for si in range(m.mesh.get_surface_count()):
			var sm := m.get_surface_override_material(si) as ShaderMaterial
			if sm != null:
				var cur_t: Color = sm.get_shader_parameter("albedo_tint")
				sm.set_shader_parameter("albedo_tint", Color(cur_t.r * 0.58, cur_t.g * 0.55, cur_t.b * 0.52, 1.0))
	_play_idle_loop(clara)


func _setup_hero_characters() -> void:
	# Use our bespoke stylized Boy & Willem GLBs (fallback to existing if not yet built)
	var boy_path := SLICE_DIR + "hero_boy_toon.glb"
	if not FileAccess.file_exists(ProjectSettings.globalize_path(boy_path)):
		boy_path = VILLAGE_DIR + "char_boy_3d.glb"
	var willem_path := SLICE_DIR + "hero_willem_toon.glb"
	if not FileAccess.file_exists(ProjectSettings.globalize_path(willem_path)):
		willem_path = VILLAGE_DIR + "char_willem_3d.glb"

	# Hero foreground presence matching the reference (~42% vertical frame height!)
	_boy_root = _place_glb(boy_path, "HeroBoy", Vector3(-0.56, 0.0, 1.15), 40.0, 1.0, true, true)
	_willem_root = _place_glb(willem_path, "HeroWillem", Vector3(0.76, 0.0, 1.08), -34.0, 1.0, true, true)

	_play_idle_loop(_boy_root)
	_play_idle_loop(_willem_root)


func _play_idle_loop(root: Node) -> void:
	if root == null:
		return
	for ap in root.find_children("*", "AnimationPlayer", true, false):
		var player := ap as AnimationPlayer
		var names := player.get_animation_list()
		if names.is_empty():
			continue
		var pick := names[0]
		for n in names:
			if "idle" in n.to_lower() or "talk" in n.to_lower():
				pick = n
				break
		var anim := player.get_animation(pick)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		player.play(pick)


func _apply_stylized_shader_recursive(node: Node, is_character: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			return
		for si in range(mi.mesh.get_surface_count()):
			var orig := mi.get_active_material(si)
			if not (orig is BaseMaterial3D):
				continue
			var bm := orig as BaseMaterial3D
			var mname := bm.resource_name.to_lower()

			# Keep alpha-scissor foliage cards on StandardMaterial3D (crisp leaf silhouettes!)
			if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or "leaf" in mname or "foliage" in mname or "ivy" in mname:
				bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				bm.alpha_scissor_threshold = 0.44
				bm.cull_mode = BaseMaterial3D.CULL_DISABLED
				var fmt_f: int = mi.mesh.surface_get_format(si)
				if (fmt_f & Mesh.ARRAY_FORMAT_COLOR) != 0:
					bm.vertex_color_use_as_albedo = true
					bm.vertex_color_is_srgb = true
				continue

			# Keep glowing lantern glass/core & glossy eyes crisp
			if "eye" in mname and "brow" not in mname:
				bm.roughness = 0.08
				bm.metallic = 0.0
				continue

			var sm := ShaderMaterial.new()
			sm.shader = STYLIZED_SHADER
			sm.set_shader_parameter("albedo_tint", bm.albedo_color)
			if bm.albedo_texture != null:
				sm.set_shader_parameter("albedo_tex", bm.albedo_texture)
				sm.set_shader_parameter("use_albedo_tex", true)
			else:
				sm.set_shader_parameter("use_albedo_tex", false)

			if bm.normal_enabled and bm.normal_texture != null:
				sm.set_shader_parameter("normal_tex", bm.normal_texture)
				sm.set_shader_parameter("use_normal_tex", true)
				sm.set_shader_parameter("normal_strength", 0.24 if "skin" in mname else (0.58 if is_character else 0.95))
			else:
				sm.set_shader_parameter("use_normal_tex", false)

			if bm.roughness_texture != null:
				sm.set_shader_parameter("rough_tex", bm.roughness_texture)
				sm.set_shader_parameter("use_rough_tex", true)
			else:
				sm.set_shader_parameter("use_rough_tex", false)

			sm.set_shader_parameter("roughness_val", clampf(bm.roughness, 0.14, 0.98))
			sm.set_shader_parameter("metallic_val", bm.metallic)

			if bm.emission_enabled and bm.emission_energy_multiplier > 0.01:
				sm.set_shader_parameter("emission_col", bm.emission)
				sm.set_shader_parameter("emission_strength", bm.emission_energy_multiplier)

			var fmt: int = mi.mesh.surface_get_format(si)
			sm.set_shader_parameter("use_vertex_color", (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0)

			# Matte painterly discipline: warm-key vs cool-shadow contrast, subtle skin SSS & warm rim!
			if is_character:
				var is_skin := "skin" in mname
				sm.set_shader_parameter("wrap_diffuse", 0.22 if is_skin else 0.16)
				sm.set_shader_parameter("shadow_tint", Color(0.48, 0.43, 0.54) if is_skin else Color(0.38, 0.40, 0.54))
				sm.set_shader_parameter("shadow_lift", 0.18 if is_skin else 0.15)
				sm.set_shader_parameter("sss_strength", 0.20 if is_skin else 0.0)
				sm.set_shader_parameter("char_rim_strength", 0.24 if is_skin else 0.20)
				sm.set_shader_parameter("world_macro_var", 0.0)
				sm.set_shader_parameter("saturation_boost", 1.02)
			else:
				sm.set_shader_parameter("wrap_diffuse", 0.12)
				sm.set_shader_parameter("shadow_tint", Color(0.36, 0.39, 0.54))
				sm.set_shader_parameter("shadow_lift", 0.14)
				sm.set_shader_parameter("sss_strength", 0.0)
				sm.set_shader_parameter("char_rim_strength", 0.0)
				sm.set_shader_parameter("world_macro_var", 0.055)
				sm.set_shader_parameter("saturation_boost", 1.02)

			mi.set_surface_override_material(si, sm)

	for ch in node.get_children():
		_apply_stylized_shader_recursive(ch, is_character)


func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = 39.0
	_cam.near = 0.08
	_cam.far = 350.0
	add_child(_cam)
	_cam.current = true


func _apply_camera_preset(idx: int) -> void:
	_cam_mode = idx
	if idx == 0:
		# Exact reference screenshot composition: spacious Flemish harbor plaza, upper right timbered story & left barn visible!
		_orbit_target = Vector3(0.24, 1.62, -1.65)
		_orbit_yaw = 0.025
		_orbit_pitch = -0.090
		_orbit_dist = 7.35
		_cam.fov = 47.0
	elif idx == 1:
		# Character portrait close-up (for ruthless face, hair, collar, vest & hands QA!)
		_orbit_target = Vector3(0.10, 1.24, 1.12)
		_orbit_yaw = 0.02
		_orbit_pitch = -0.04
		_orbit_dist = 2.35
		_cam.fov = 35.0
	else:
		# Angled 3/4 side check
		_orbit_target = Vector3(0.10, 1.10, 1.12)
		_orbit_yaw = -0.78
		_orbit_pitch = -0.12
		_orbit_dist = 3.45
		_cam.fov = 38.0
	_update_camera()


func _update_camera() -> void:
	var dir := Vector3(
		sin(_orbit_yaw) * cos(_orbit_pitch),
		-sin(_orbit_pitch),
		cos(_orbit_yaw) * cos(_orbit_pitch)
	)
	_cam.global_position = _orbit_target + dir * _orbit_dist
	_cam.look_at(_orbit_target, Vector3.UP)


func _setup_hud() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.11, 0.78)
	sb.border_color = Color(0.84, 0.68, 0.36, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	_hud_layer.add_child(panel)

	var vb := VBoxContainer.new()
	panel.add_child(vb)
	_hud_label = Label.new()
	_hud_label.text = "Stylized Painterly 3D Visual Slice — Port of Bruges (Godot 4.3 Forward+)"
	_hud_label.add_theme_font_size_override("font_size", 16)
	_hud_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.68))
	vb.add_child(_hud_label)

	_hud_stats = Label.new()
	_hud_stats.add_theme_font_size_override("font_size", 12)
	_hud_stats.add_theme_color_override("font_color", Color(0.72, 0.94, 0.76))
	vb.add_child(_hud_stats)

	var help := Label.new()
	help.text = "[1] Reference Framing  |  [2] Character Close-Up  |  [3] Side Angle  |  [H] Hide HUD  |  Drag/Scroll Orbit"
	help.add_theme_font_size_override("font_size", 11)
	help.add_theme_color_override("font_color", Color(0.80, 0.80, 0.86))
	vb.add_child(help)


func _unhandled_input(event: InputEvent) -> void:
	if _capture_mode:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_1:
			_apply_camera_preset(0)
		elif k == KEY_2:
			_apply_camera_preset(1)
		elif k == KEY_3:
			_apply_camera_preset(2)
		elif k == KEY_H:
			_hud_layer.visible = not _hud_layer.visible
		elif k == KEY_ESCAPE:
			get_tree().quit()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_orbit_dist = clampf(_orbit_dist - 0.35, 1.3, 18.0)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_dist = clampf(_orbit_dist + 0.35, 1.3, 18.0)
			_update_camera()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.0055
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.0045, -0.75, 0.25)
		_update_camera()


func _process(delta: float) -> void:
	_time_sec += delta
	# Subtle warm lantern flicker
	if _lantern_light != null:
		_lantern_light.light_energy = 1.45 + sin(_time_sec * 6.5) * 0.08 + sin(_time_sec * 11.3) * 0.04

	var fps := Engine.get_frames_per_second()
	if _hud_stats != null:
		var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var ren := "Vulkan Forward+" if RenderingServer.get_rendering_device() != null else "GL Compatibility"
		_hud_stats.text = "%s  |  FPS: %d  |  Tris: %d  |  Draw Calls: %d" % [ren, fps, tris, dc]

	if _capture_mode:
		_step_capture(delta)


func _step_capture(delta: float) -> void:
	if _cap_idx >= _cap_queue.size():
		get_tree().quit(0)
		return
	if delta > 0.0001:
		_fps_samples.append(1.0 / delta)
	_cap_wait -= 1
	if _cap_wait > 0:
		return

	var item: Dictionary = _cap_queue[_cap_idx]
	var out_dir := ProjectSettings.globalize_path("res://tools/audit_shots/toon_slice")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var out_path := out_dir.path_join("%s.png" % str(item["name"]))
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png(out_path)
		var avg_fps := 0.0
		if not _fps_samples.is_empty():
			for v in _fps_samples:
				avg_fps += v
			avg_fps /= float(_fps_samples.size())
		var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("CAPTURED:%s | FPS=%.1f | TRIS=%d | DC=%d" % [out_path, avg_fps, tris, dc])
	_fps_samples.clear()
	_cap_idx += 1
	if _cap_idx < _cap_queue.size():
		_apply_camera_preset(int(_cap_queue[_cap_idx]["mode"]))
		_cap_wait = 14
	else:
		get_tree().quit(0)
