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
var current_mood: String = "afternoon"


func build(parent_root: Node3D) -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.16
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 16.0
	sky_mat.sun_curve = 0.06

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky

	# Sky-driven warm ambient fill (never cold blue-grey) so shadows stay warm amber-brown like the reference
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.92, 0.76, 0.58)
	environment.ambient_light_sky_contribution = 0.55
	environment.ambient_light_energy = 0.42

	# Filmic ACES tonemapper with warm golden highlight rolloff
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.08
	environment.tonemap_white = 4.5

	# Soft golden-hour atmospheric bloom
	environment.glow_enabled = true
	environment.glow_intensity = 0.42
	environment.glow_bloom = 0.08
	environment.glow_hdr_threshold = 1.15
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Subtle distance fog fallback (used when volumetric fog is unavailable in GL Compatibility)
	environment.fog_enabled = true
	environment.fog_density = 0.0018
	environment.fog_sky_affect = 0.45

	# Warm golden-hour color grading
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.03
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 1.14

	# Forward+ (Vulkan / RenderingDevice) global illumination, volumetric haze, and contact shading
	if _is_forward_plus_active():
		# Global Illumination (SDFGI) for warm indirect bounce under market awnings & character faces
		environment.sdfgi_enabled = true
		environment.sdfgi_use_occlusion = true
		environment.sdfgi_bounce_feedback = 0.72
		environment.sdfgi_cascades = 4
		environment.sdfgi_min_cell_size = 0.25
		environment.sdfgi_energy = 0.80

		# Luminous warm golden-cream coastal volumetric haze (matching reference background glow)
		environment.volumetric_fog_enabled = true
		environment.volumetric_fog_density = 0.011
		environment.volumetric_fog_albedo = Color("#F5DFC0")
		environment.volumetric_fog_emission = Color(0.32, 0.24, 0.15)
		environment.volumetric_fog_emission_energy = 0.28
		environment.volumetric_fog_anisotropy = 0.72
		environment.volumetric_fog_length = 140.0
		environment.volumetric_fog_detail_spread = 2.0
		environment.volumetric_fog_sky_affect = 0.45
		environment.fog_enabled = false

		# Ground-contact SSAO & Screen-Space Indirect Lighting
		environment.ssao_enabled = true
		environment.ssao_radius = 1.0
		environment.ssao_intensity = 1.85
		environment.ssao_power = 1.4
		environment.ssao_detail = 0.5
		environment.ssil_enabled = true
		environment.ssil_radius = 4.0
		environment.ssil_intensity = 0.75

	world_env = WorldEnvironment.new()
	world_env.name = "VillageEnvironment"
	world_env.environment = environment
	parent_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color("#FFF1D6")
	sun_light.light_energy = 1.25
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 220.0
	sun_light.directional_shadow_fade_start = 0.82
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 1.4
	sun_light.shadow_blur = 1.5
	parent_root.add_child(sun_light)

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
			sun_light.light_energy = 1.32
			environment.ambient_light_energy = 0.46
			environment.fog_light_color = Color(0.88, 0.60, 0.38)
			environment.fog_density = 0.0020
			if has_rd:
				environment.volumetric_fog_albedo = Color(0.94, 0.74, 0.54)
				environment.volumetric_fog_density = 0.018
				environment.volumetric_fog_emission = Color(0.18, 0.10, 0.05)
		"night":
			sky_mat.sky_top_color = Color(0.03, 0.05, 0.13)
			sky_mat.sky_horizon_color = Color(0.11, 0.16, 0.29)
			sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
			sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.07)
			sun_light.rotation_degrees = Vector3(-44.0, -35.0, 0.0)
			sun_light.light_color = Color(0.58, 0.72, 0.98)
			sun_light.light_energy = 0.46
			environment.ambient_light_energy = 0.32
			environment.fog_light_color = Color(0.08, 0.12, 0.22)
			environment.fog_density = 0.0028
			if has_rd:
				environment.volumetric_fog_albedo = Color(0.22, 0.28, 0.42)
				environment.volumetric_fog_density = 0.014
				environment.volumetric_fog_emission = Color(0.02, 0.03, 0.06)
		_:
			current_mood = "afternoon"
			# Warm peach-cream golden-hour sky & strong low raking sun casting long square shadows
			sky_mat.sky_top_color = Color(0.76, 0.68, 0.58)
			sky_mat.sky_horizon_color = Color(0.99, 0.87, 0.66)
			sky_mat.ground_horizon_color = Color(0.74, 0.58, 0.40)
			sky_mat.ground_bottom_color = Color(0.32, 0.24, 0.16)
			sky_mat.sky_curve = 0.22
			sky_mat.sun_angle_max = 26.0
			sky_mat.sun_curve = 0.09
			sun_light.rotation_degrees = Vector3(-19.0, -52.0, 0.0)
			sun_light.light_color = Color("#FFDC9E")
			sun_light.light_energy = 2.45
			environment.ambient_light_color = Color(0.92, 0.76, 0.58)
			environment.ambient_light_energy = 0.42
			environment.fog_light_color = Color("#F5DFC0")
			environment.fog_density = 0.0018
			if has_rd:
				environment.volumetric_fog_albedo = Color("#F5DFC0")
				environment.volumetric_fog_density = 0.011
				environment.volumetric_fog_emission = Color(0.32, 0.24, 0.15)
				environment.volumetric_fog_emission_energy = 0.28


func _is_forward_plus_active() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null
