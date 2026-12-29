class_name GoldenHourEnvironment
extends RefCounted

## Reusable Forward+ Golden-Hour WorldEnvironment & DirectionalLight3D rig for 3D Flemish scenes.
## Enables SDFGI, warm coastal Volumetric Fog, SSAO, SSIL, ACES tonemapping, and soft bloom
## when running under Forward+ (RenderingDevice), while degrading gracefully in GL Compatibility
## or headless verification modes.

var world_env: WorldEnvironment = null
var environment: Environment = null
var sky_mat: ProceduralSkyMaterial = null
var sun_light: DirectionalLight3D = null
var bounce_light: DirectionalLight3D = null
var current_mood: String = "afternoon"


func build(parent_root: Node3D) -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.22
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 38.0
	sky_mat.sun_curve = 0.14
	sky_mat.sky_energy_multiplier = 0.85

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky

	# Cool-slate sky ambient paired with dedicated warm ground bounce_light for luminous warm-vs-cool shadows!
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.82, 0.92)
	environment.ambient_light_sky_contribution = 0.36
	environment.ambient_light_energy = 0.82

	# Filmic ACES tonemapper with generous golden highlight headroom
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.03
	environment.tonemap_white = 6.5

	# Crisp warm golden bloom halation selectively triggered by glowing street lanterns (emission > 1.35)
	environment.glow_enabled = true
	environment.glow_intensity = 0.58
	environment.glow_strength = 0.95
	environment.glow_bloom = 0.14
	environment.glow_hdr_threshold = 1.35
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.set_glow_level(0, 0.2)
	environment.set_glow_level(1, 0.85)
	environment.set_glow_level(2, 0.65)
	environment.set_glow_level(3, 0.35)

	# Warm golden coastal harbor haze & sun-scatter
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_light_color = Color(0.99, 0.84, 0.60)
	environment.fog_sun_scatter = 0.65
	environment.fog_density = 0.0018
	environment.fog_aerial_perspective = 0.44
	environment.fog_sky_affect = 0.06

	# Balanced warm painterly color grading (soft shadow toe, zero crushed blacks)
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.02
	environment.adjustment_contrast = 1.02
	environment.adjustment_saturation = 1.02

	# Forward+ (Vulkan / RenderingDevice) atmospheric haze & contact shading.
	# Note: SDFGI is intentionally disabled because Godot 4.3 SDFGI cascades cause severe NaN/white
	# reflection explosions on Intel UHD Vulkan drivers (blowing out canal water & low meshes) and heavy
	# iGPU frame stalls. Our 2-light Key + Warm Counter-Bounce rig + SSIL + SSAO delivers cleaner,
	# faster, art-directable stylized bounce lighting identically on both RTX 3070 Ti and Intel iGPU!
	if _is_forward_plus_active():
		environment.sdfgi_enabled = false

		# Warm golden volumetric scatter creating harbor depth around distant buildings & trees
		environment.volumetric_fog_enabled = true
		environment.volumetric_fog_density = 0.0018
		environment.volumetric_fog_albedo = Color(1.0, 0.87, 0.67)
		environment.volumetric_fog_emission = Color(0.16, 0.11, 0.05)
		environment.volumetric_fog_emission_energy = 0.04
		environment.volumetric_fog_anisotropy = 0.74
		environment.volumetric_fog_length = 140.0
		environment.volumetric_fog_detail_spread = 2.0
		environment.volumetric_fog_sky_affect = 0.05

		# Tight ground-contact SSAO + SSIL anchoring boots, paws, barrels & lampposts firmly onto cobbles even in shadow
		environment.ssao_enabled = true
		environment.ssao_radius = 0.38
		environment.ssao_intensity = 2.45
		environment.ssao_power = 1.75
		environment.ssao_detail = 0.80
		environment.ssil_enabled = true
		environment.ssil_radius = 4.6
		environment.ssil_intensity = 0.80

	world_env = WorldEnvironment.new()
	world_env.name = "VillageEnvironment"
	world_env.environment = environment
	parent_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color(1.0, 0.82, 0.54)
	sun_light.light_energy = 2.65
	sun_light.shadow_enabled = true
	sun_light.shadow_opacity = 0.94
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_blend_splits = true
	sun_light.directional_shadow_split_1 = 0.14
	sun_light.directional_shadow_split_2 = 0.34
	sun_light.directional_shadow_split_3 = 0.64
	sun_light.directional_shadow_max_distance = 66.0
	sun_light.directional_shadow_fade_start = 0.84
	sun_light.directional_shadow_pancake_size = 16.0
	sun_light.shadow_bias = 0.018
	sun_light.shadow_normal_bias = 0.22
	sun_light.shadow_blur = 1.50
	parent_root.add_child(sun_light)

	# Dedicated shadowless warm counter-bounce fill light: pitched slightly downward (-12 deg) so it fills
	# shadowed facades & characters horizontally WITHOUT shining upward from below into bridge arch undersides!
	bounce_light = DirectionalLight3D.new()
	bounce_light.name = "WarmBounceFill"
	bounce_light.light_color = Color(1.0, 0.86, 0.68)
	bounce_light.light_energy = 0.56
	bounce_light.shadow_enabled = false
	bounce_light.light_specular = 0.18
	bounce_light.rotation_degrees = Vector3(-12.0, -146.0, 0.0)
	parent_root.add_child(bounce_light)

	apply_mood("afternoon")


func apply_mood(mood: String) -> void:
	if environment == null or sky_mat == null or sun_light == null:
		return
	current_mood = mood
	var has_rd := _is_forward_plus_active()
	match mood:
		"sunset":
			sky_mat.sky_top_color = Color(0.24, 0.30, 0.50)
			sky_mat.sky_horizon_color = Color(0.95, 0.60, 0.32)
			sky_mat.ground_horizon_color = Color(0.50, 0.36, 0.24)
			sky_mat.ground_bottom_color = Color(0.20, 0.15, 0.11)
			sky_mat.sun_angle_max = 20.0
			sun_light.rotation_degrees = Vector3(-16.0, 44.0, 0.0)
			sun_light.light_color = Color(1.0, 0.72, 0.44)
			sun_light.light_energy = 1.85
			if bounce_light != null:
				bounce_light.light_color = Color(0.98, 0.68, 0.42)
				bounce_light.light_energy = 0.38
			environment.ambient_light_energy = 0.46
			environment.fog_light_color = Color(0.88, 0.60, 0.38)
			environment.fog_density = 0.0020
			if has_rd:
				environment.volumetric_fog_albedo = Color(0.94, 0.74, 0.54)
				environment.volumetric_fog_density = 0.0022
				environment.volumetric_fog_emission = Color(0.18, 0.10, 0.05)
		"night":
			sky_mat.sky_top_color = Color(0.03, 0.05, 0.13)
			sky_mat.sky_horizon_color = Color(0.11, 0.16, 0.29)
			sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
			sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.07)
			sun_light.rotation_degrees = Vector3(-44.0, -35.0, 0.0)
			sun_light.light_color = Color(0.58, 0.72, 0.98)
			sun_light.light_energy = 0.46
			if bounce_light != null:
				bounce_light.light_color = Color(0.32, 0.42, 0.64)
				bounce_light.light_energy = 0.12
			environment.ambient_light_energy = 0.32
			environment.fog_light_color = Color(0.08, 0.12, 0.22)
			environment.fog_density = 0.0028
			if has_rd:
				environment.volumetric_fog_albedo = Color(0.22, 0.28, 0.42)
				environment.volumetric_fog_density = 0.0018
				environment.volumetric_fog_emission = Color(0.02, 0.03, 0.06)
		_:
			current_mood = "afternoon"
			# Two-tone coastal golden-hour sky: luminous golden-peach horizon fading smoothly into dusty slate-blue zenith
			sky_mat.sky_top_color = Color(0.46, 0.58, 0.74)
			sky_mat.sky_horizon_color = Color(1.0, 0.84, 0.56)
			sky_mat.ground_horizon_color = Color(0.88, 0.72, 0.52)
			sky_mat.ground_bottom_color = Color(0.46, 0.36, 0.26)
			sky_mat.sky_curve = 0.22
			sky_mat.sun_angle_max = 38.0
			sky_mat.sun_curve = 0.14
			sky_mat.sky_energy_multiplier = 0.85
			# 28-deg golden-hour raking cross-sun from East-Northeast (across the open canal) casting
			# long, dramatic diagonal shadows forward-left across the sunlit cobblestones (matching reference!)
			sun_light.rotation_degrees = Vector3(-28.0, 112.0, 0.0)
			sun_light.light_color = Color(1.0, 0.83, 0.55)
			sun_light.light_energy = 2.85
			sun_light.shadow_opacity = 0.90
			if bounce_light != null:
				bounce_light.rotation_degrees = Vector3(-12.0, -68.0, 0.0)
				bounce_light.light_color = Color(1.0, 0.85, 0.66)
				bounce_light.light_energy = 0.32
			# Cool slate-blue sky ambient paired with balanced bounce fill keeps shadows crisp without crushing darks
			environment.ambient_light_color = Color(0.62, 0.72, 0.90)
			environment.ambient_light_sky_contribution = 0.34
			environment.ambient_light_energy = 0.56
			environment.fog_light_color = Color(0.99, 0.84, 0.60)
			environment.fog_density = 0.0018
			if has_rd:
				environment.volumetric_fog_albedo = Color(1.0, 0.87, 0.67)
				environment.volumetric_fog_density = 0.0018
				environment.volumetric_fog_emission = Color(0.16, 0.11, 0.05)
				environment.volumetric_fog_emission_energy = 0.04


func _is_forward_plus_active() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null
