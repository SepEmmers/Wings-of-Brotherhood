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
	sky_mat.sky_curve = 0.18
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 32.0
	sky_mat.sun_curve = 0.12
	sky_mat.sky_energy_multiplier = 0.72

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky

	# Low warm ambient fill so strong raking sun creates crisp golden-hour cast shadows across the cobbles
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.52, 0.45, 0.42)
	environment.ambient_light_sky_contribution = 0.35
	environment.ambient_light_energy = 0.26

	# Filmic ACES tonemapper with generous golden highlight headroom
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.02
	environment.tonemap_white = 6.0

	# Restrained bloom so sunlit highlights never clip to white glow
	environment.glow_enabled = true
	environment.glow_intensity = 0.24
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.75
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Subtle warm aerial perspective (minimal sky_affect keeps upper sky clean dusty blue-slate!)
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_light_color = Color(0.97, 0.84, 0.66)
	environment.fog_sun_scatter = 0.50
	environment.fog_density = 0.0028
	environment.fog_aerial_perspective = 0.45
	environment.fog_sky_affect = 0.06

	# Balanced warm painterly color grading
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.0
	environment.adjustment_contrast = 1.07
	environment.adjustment_saturation = 1.05

	# Forward+ (Vulkan / RenderingDevice) global illumination, volumetric haze, and contact shading
	if _is_forward_plus_active():
		# Global Illumination (SDFGI) for warm bounce into shadowed brick & timber without washing out shadows
		environment.sdfgi_enabled = true
		environment.sdfgi_use_occlusion = true
		environment.sdfgi_bounce_feedback = 0.58
		environment.sdfgi_cascades = 4
		environment.sdfgi_min_cell_size = 0.25
		environment.sdfgi_energy = 0.50

		# Subtle warm volumetric scatter complementing aerial perspective
		environment.volumetric_fog_enabled = true
		environment.volumetric_fog_density = 0.0024
		environment.volumetric_fog_albedo = Color(0.98, 0.88, 0.72)
		environment.volumetric_fog_emission = Color(0.14, 0.10, 0.06)
		environment.volumetric_fog_emission_energy = 0.04
		environment.volumetric_fog_anisotropy = 0.70
		environment.volumetric_fog_length = 140.0
		environment.volumetric_fog_detail_spread = 2.0
		environment.volumetric_fog_sky_affect = 0.05

		# Ground-contact SSAO & Screen-Space Indirect Lighting (anchors characters & props onto cobbles)
		environment.ssao_enabled = true
		environment.ssao_radius = 0.85
		environment.ssao_intensity = 2.0
		environment.ssao_power = 1.5
		environment.ssao_detail = 0.65
		environment.ssil_enabled = true
		environment.ssil_radius = 4.0
		environment.ssil_intensity = 0.48

	world_env = WorldEnvironment.new()
	world_env.name = "VillageEnvironment"
	world_env.environment = environment
	parent_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color(1.0, 0.82, 0.58)
	sun_light.light_energy = 3.25
	sun_light.shadow_enabled = true
	sun_light.shadow_opacity = 0.94
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 110.0
	sun_light.directional_shadow_fade_start = 0.80
	sun_light.shadow_bias = 0.025
	sun_light.shadow_normal_bias = 1.1
	sun_light.shadow_blur = 1.1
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
			# Luminous warm cream-gold horizon fading cleanly into dusty blue-slate zenith
			sky_mat.sky_top_color = Color(0.46, 0.56, 0.70)
			sky_mat.sky_horizon_color = Color(1.0, 0.89, 0.72)
			sky_mat.ground_horizon_color = Color(0.80, 0.66, 0.50)
			sky_mat.ground_bottom_color = Color(0.24, 0.20, 0.16)
			sky_mat.sky_curve = 0.12
			sky_mat.sun_angle_max = 34.0
			sky_mat.sun_curve = 0.10
			sky_mat.sky_energy_multiplier = 0.66
			sun_light.rotation_degrees = Vector3(-19.0, 48.0, 0.0)
			sun_light.light_color = Color(1.0, 0.82, 0.58)
			sun_light.light_energy = 3.25
			environment.ambient_light_color = Color(0.54, 0.46, 0.40)
			environment.ambient_light_energy = 0.22
			environment.fog_light_color = Color(0.97, 0.84, 0.66)
			environment.fog_density = 0.0028
			if has_rd:
				environment.volumetric_fog_albedo = Color(0.98, 0.88, 0.72)
				environment.volumetric_fog_density = 0.0024
				environment.volumetric_fog_emission = Color(0.14, 0.10, 0.06)
				environment.volumetric_fog_emission_energy = 0.04


func _is_forward_plus_active() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null
