class_name WorldClock3D
extends Node3D

## Living 24-hour 3D Day/Night Clock & Flemish Rain Atmosphere synced to GameState.world_clock.
## Drives DirectionalLight3D angle/color/energy, ProceduralSkyMaterial, Fog, Lanterns,
## and a lightweight camera-anchored 3D rain particle emitter.

const PRESET_HOURS := [6.8, 14.5, 18.6, 22.4]

var world_builder = null
var player = null
var hour: float = 14.5
var is_raining: bool = false
var time_scale_hours_per_sec: float = 1.0 / 60.0  # 1 real minute = 1 in-game hour
var _preset_idx: int = 1
var _rain_particles: CPUParticles3D = null
var _rain_ok_tested: bool = false


func setup(wb, p_player = null) -> void:
	name = "WorldClock3D"
	world_builder = wb
	player = p_player
	_setup_rain_particles()
	set_time_and_weather(14.5, false)


func _setup_rain_particles() -> void:
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "FlemishRain3D"
	_rain_particles.emitting = false
	_rain_particles.amount = 140
	_rain_particles.lifetime = 0.85
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(14.0, 0.5, 14.0)
	_rain_particles.direction = Vector3(-0.08, -1.0, 0.04)
	_rain_particles.spread = 4.0
	_rain_particles.initial_velocity_min = 14.0
	_rain_particles.initial_velocity_max = 18.0
	_rain_particles.gravity = Vector3(0.0, -9.8, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.42, 0.02)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.72, 0.82, 0.94, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = mat
	_rain_particles.mesh = bm
	add_child(_rain_particles)


func cycle_time_preset() -> float:
	_preset_idx = (_preset_idx + 1) % PRESET_HOURS.size()
	set_time_and_weather(PRESET_HOURS[_preset_idx], is_raining)
	return hour


func toggle_rain() -> bool:
	set_time_and_weather(hour, not is_raining)
	return is_raining


func set_time_and_weather(new_hour: float, rain: bool) -> void:
	hour = fposmod(new_hour, 24.0)
	is_raining = rain
	if _rain_particles != null:
		_rain_particles.emitting = rain
	if GameState.world_clock != null:
		GameState.world_clock.enabled = true
		GameState.world_clock.hour = hour
		if GameState.world_clock.has_method("set_weather"):
			GameState.world_clock.set_weather(2 if rain else 0)
	_apply_atmosphere()


func step_clock(delta: float) -> void:
	hour = fposmod(hour + delta * time_scale_hours_per_sec, 24.0)
	if GameState.world_clock != null:
		GameState.world_clock.hour = hour
	if _rain_particles != null and player != null and is_instance_valid(player):
		_rain_particles.global_position = player.global_position + Vector3(0.0, 11.5, 0.0)
	_apply_atmosphere()


func _apply_atmosphere() -> void:
	if world_builder == null:
		return
	var sun: DirectionalLight3D = world_builder.sun_light if "sun_light" in world_builder else null
	var sky: ProceduralSkyMaterial = world_builder.sky_mat if "sky_mat" in world_builder else null
	var env: Environment = world_builder.world_env.environment if ("world_env" in world_builder and world_builder.world_env != null) else null

	# Smooth solar elevation curve
	var day_t := clampf(sin((hour - 6.0) / 12.0 * PI), -0.35, 1.0)
	var twilight := clampf(1.0 - absf(day_t - 0.12) * 3.2, 0.0, 1.0)
	var is_night := day_t < 0.02

	var sky_top := Color(0.24, 0.48, 0.80).lerp(Color(0.04, 0.06, 0.14), clampf(1.0 - day_t * 1.4, 0.0, 1.0))
	var sky_hor := Color(0.84, 0.86, 0.88).lerp(Color(0.92, 0.50, 0.24), twilight * 0.78).lerp(Color(0.08, 0.10, 0.18), 0.85 if is_night else 0.0)
	if is_raining:
		sky_top = sky_top.lerp(Color(0.26, 0.30, 0.36), 0.55)
		sky_hor = sky_hor.lerp(Color(0.46, 0.50, 0.54), 0.55)

	if sky != null:
		sky.sky_top_color = sky_top
		sky.sky_horizon_color = sky_hor
	if env != null:
		env.fog_light_color = sky_hor
		env.ambient_light_energy = 0.28 if is_night else (0.58 if is_raining else 0.82)
	if sun != null:
		var pitch := -lerpf(12.0, 62.0, clampf(day_t, 0.0, 1.0))
		sun.rotation_degrees = Vector3(pitch, -38.0 + (hour - 12.0) * 6.5, 0.0)
		var sun_col := Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.56, 0.26), twilight * 0.8)
		if is_night:
			sun_col = Color(0.56, 0.66, 0.92)
		sun.light_color = sun_col
		var base_e := 0.28 if is_night else lerpf(0.75, 1.45, clampf(day_t, 0.0, 1.0))
		sun.light_energy = base_e * (0.62 if is_raining else 1.0)

	# Lantern glow ramps up smoothly at dusk, night, and rain
	var lantern_gain := 1.0 if (is_night or twilight > 0.35 or is_raining) else 0.18
	if "lantern_lights" in world_builder:
		for ll in world_builder.lantern_lights:
			if is_instance_valid(ll):
				ll.light_energy = 1.95 * lantern_gain


func run_smoke_check() -> Dictionary:
	var prev_h := hour
	var prev_r := is_raining
	set_time_and_weather(22.2, true)
	var rain_ok := is_raining and (_rain_particles != null and _rain_particles.emitting)
	set_time_and_weather(prev_h, prev_r)
	return {"ok": rain_ok, "hour": hour, "rain_ok": rain_ok}
