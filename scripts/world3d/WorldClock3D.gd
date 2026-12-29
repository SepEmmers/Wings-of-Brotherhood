class_name WorldClock3D
extends Node3D

## Living 24-hour 3D Day/Night Clock & Flemish Weather Atmosphere synced to GameState.world_clock.
## Harmonized directly with GoldenHourEnvironment's warm dusty-gold ACES palette so golden hour
## (15:30–18:30, default start 16.8) preserves exact Forward+ SDFGI, volumetric fog, SSAO & SSIL
## richness while blending smoothly across Dawn, Morning, Midday, Dusk, and Moonlit Night.

const WorldClockWeatherScript := preload("res://scripts/systems/WorldClockWeather.gd")

const PRESET_HOURS := [6.5, 12.2, 16.8, 19.3, 22.4]
const DEFAULT_START_HOUR: float = 16.8

# Smooth 24h keyframe table anchored to GoldenHourEnvironment at 15.5–18.4 (golden hour)
# and GoldenHourEnvironment sunset/night moods so ACES highlights & shadows never wash out.
const ENV_KEYFRAMES: Array[Dictionary] = [
	{
		"hour": 0.0,
		"sky_top": Color(0.008, 0.012, 0.032),
		"sky_horizon": Color(0.022, 0.030, 0.062),
		"ground_horizon": Color(0.012, 0.015, 0.026),
		"ground_bottom": Color(0.006, 0.008, 0.014),
		"sun_rot": Vector3(-44.0, -35.0, 0.0),
		"sun_color": Color(0.58, 0.72, 0.98),
		"sun_energy": 0.14,
		"ambient_color": Color(0.14, 0.18, 0.28),
		"ambient_energy": 0.08,
		"fog_color": Color(0.016, 0.022, 0.042),
		"fog_density": 0.0036,
		"vol_albedo": Color(0.08, 0.11, 0.18),
		"vol_density": 0.0068,
		"vol_emission": Color(0.006, 0.009, 0.018),
		"vol_emission_energy": 0.005,
		"lantern_gain": 1.0,
	},
	{
		"hour": 5.2,
		"sky_top": Color(0.08, 0.12, 0.26),
		"sky_horizon": Color(0.38, 0.30, 0.36),
		"ground_horizon": Color(0.20, 0.16, 0.18),
		"ground_bottom": Color(0.08, 0.07, 0.09),
		"sun_rot": Vector3(-14.0, -68.0, 0.0),
		"sun_color": Color(0.86, 0.66, 0.60),
		"sun_energy": 0.62,
		"ambient_color": Color(0.46, 0.42, 0.48),
		"ambient_energy": 0.38,
		"fog_color": Color(0.34, 0.29, 0.32),
		"fog_density": 0.0032,
		"vol_albedo": Color(0.58, 0.48, 0.46),
		"vol_density": 0.0052,
		"vol_emission": Color(0.07, 0.05, 0.04),
		"vol_emission_energy": 0.03,
		"lantern_gain": 0.85,
	},
	{
		"hour": 6.8,
		"sky_top": Color(0.36, 0.44, 0.60),
		"sky_horizon": Color(0.96, 0.72, 0.54),
		"ground_horizon": Color(0.68, 0.52, 0.40),
		"ground_bottom": Color(0.30, 0.23, 0.18),
		"sun_rot": Vector3(-18.0, -54.0, 0.0),
		"sun_color": Color(1.0, 0.80, 0.58),
		"sun_energy": 1.48,
		"ambient_color": Color(0.80, 0.66, 0.58),
		"ambient_energy": 0.48,
		"fog_color": Color(0.86, 0.70, 0.56),
		"fog_density": 0.0028,
		"vol_albedo": Color(0.92, 0.78, 0.62),
		"vol_density": 0.0036,
		"vol_emission": Color(0.12, 0.08, 0.05),
		"vol_emission_energy": 0.035,
		"lantern_gain": 0.42,
	},
	{
		"hour": 12.0,
		"sky_top": Color(0.46, 0.60, 0.78),
		"sky_horizon": Color(0.90, 0.88, 0.82),
		"ground_horizon": Color(0.78, 0.70, 0.58),
		"ground_bottom": Color(0.38, 0.33, 0.26),
		"sun_rot": Vector3(-52.0, 10.0, 0.0),
		"sun_color": Color(1.0, 0.94, 0.83),
		"sun_energy": 1.88,
		"ambient_color": Color(0.86, 0.82, 0.74),
		"ambient_energy": 0.58,
		"fog_color": Color(0.86, 0.83, 0.76),
		"fog_density": 0.0018,
		"vol_albedo": Color(0.94, 0.91, 0.84),
		"vol_density": 0.0018,
		"vol_emission": Color(0.10, 0.09, 0.07),
		"vol_emission_energy": 0.03,
		"lantern_gain": 0.14,
	},
	{
		"hour": 15.5,
		"sky_top": Color(0.66, 0.67, 0.70),
		"sky_horizon": Color(1.0, 0.89, 0.72),
		"ground_horizon": Color(0.84, 0.70, 0.54),
		"ground_bottom": Color(0.42, 0.34, 0.26),
		"sun_rot": Vector3(-25.0, 40.0, 0.0),
		"sun_color": Color(1.0, 0.85, 0.63),
		"sun_energy": 1.95,
		"ambient_color": Color(0.88, 0.75, 0.62),
		"ambient_energy": 0.56,
		"fog_color": Color(0.96, 0.85, 0.69),
		"fog_density": 0.0024,
		"vol_albedo": Color(0.98, 0.88, 0.72),
		"vol_density": 0.0022,
		"vol_emission": Color(0.14, 0.10, 0.06),
		"vol_emission_energy": 0.04,
		"lantern_gain": 0.22,
	},
	{
		"hour": 16.8,
		"sky_top": Color(0.66, 0.67, 0.70),
		"sky_horizon": Color(1.0, 0.89, 0.72),
		"ground_horizon": Color(0.84, 0.70, 0.54),
		"ground_bottom": Color(0.42, 0.34, 0.26),
		"sun_rot": Vector3(-20.0, 48.0, 0.0),
		"sun_color": Color(1.0, 0.85, 0.63),
		"sun_energy": 1.95,
		"ambient_color": Color(0.88, 0.75, 0.62),
		"ambient_energy": 0.56,
		"fog_color": Color(0.96, 0.85, 0.69),
		"fog_density": 0.0024,
		"vol_albedo": Color(0.98, 0.88, 0.72),
		"vol_density": 0.0022,
		"vol_emission": Color(0.14, 0.10, 0.06),
		"vol_emission_energy": 0.04,
		"lantern_gain": 0.26,
	},
	{
		"hour": 18.4,
		"sky_top": Color(0.48, 0.50, 0.62),
		"sky_horizon": Color(0.99, 0.76, 0.52),
		"ground_horizon": Color(0.68, 0.52, 0.38),
		"ground_bottom": Color(0.30, 0.23, 0.18),
		"sun_rot": Vector3(-18.0, 46.0, 0.0),
		"sun_color": Color(1.0, 0.79, 0.54),
		"sun_energy": 1.66,
		"ambient_color": Color(0.78, 0.62, 0.50),
		"ambient_energy": 0.52,
		"fog_color": Color(0.93, 0.74, 0.54),
		"fog_density": 0.0022,
		"vol_albedo": Color(0.96, 0.82, 0.64),
		"vol_density": 0.0034,
		"vol_emission": Color(0.16, 0.10, 0.055),
		"vol_emission_energy": 0.04,
		"lantern_gain": 0.52,
	},
	{
		"hour": 19.4,
		"sky_top": Color(0.24, 0.30, 0.50),
		"sky_horizon": Color(0.95, 0.60, 0.32),
		"ground_horizon": Color(0.50, 0.36, 0.24),
		"ground_bottom": Color(0.20, 0.15, 0.11),
		"sun_rot": Vector3(-16.0, 44.0, 0.0),
		"sun_color": Color(1.0, 0.72, 0.44),
		"sun_energy": 1.32,
		"ambient_color": Color(0.64, 0.48, 0.38),
		"ambient_energy": 0.46,
		"fog_color": Color(0.88, 0.60, 0.38),
		"fog_density": 0.0020,
		"vol_albedo": Color(0.94, 0.74, 0.54),
		"vol_density": 0.0052,
		"vol_emission": Color(0.18, 0.10, 0.05),
		"vol_emission_energy": 0.04,
		"lantern_gain": 0.82,
	},
	{
		"hour": 21.2,
		"sky_top": Color(0.008, 0.012, 0.032),
		"sky_horizon": Color(0.022, 0.030, 0.062),
		"ground_horizon": Color(0.012, 0.015, 0.026),
		"ground_bottom": Color(0.006, 0.008, 0.014),
		"sun_rot": Vector3(-44.0, -35.0, 0.0),
		"sun_color": Color(0.58, 0.72, 0.98),
		"sun_energy": 0.14,
		"ambient_color": Color(0.14, 0.18, 0.28),
		"ambient_energy": 0.08,
		"fog_color": Color(0.016, 0.022, 0.042),
		"fog_density": 0.0036,
		"vol_albedo": Color(0.08, 0.11, 0.18),
		"vol_density": 0.0068,
		"vol_emission": Color(0.006, 0.009, 0.018),
		"vol_emission_energy": 0.005,
		"lantern_gain": 1.0,
	},
]

var world_builder = null
var player = null
var hour: float = DEFAULT_START_HOUR
var is_raining: bool = false
var moonless_night: bool = false
var weather_kind: int = WorldClockWeatherScript.Weather.CLEAR
var time_scale_hours_per_sec: float = 1.0 / 60.0  # 1 real minute = 1 in-game hour
var organic_weather_enabled: bool = true

var _preset_idx: int = 2
var _rain_particles: CPUParticles3D = null
var _weather_timer: float = 135.0
var _last_whole_hour: int = -1


func setup(wb, p_player = null) -> void:
	name = "WorldClock3D"
	world_builder = wb
	player = p_player
	_setup_rain_particles()
	_weather_timer = randf_range(95.0, 165.0)
	set_time_and_weather(DEFAULT_START_HOUR, false)
	_last_whole_hour = int(floor(hour)) % 24


func _setup_rain_particles() -> void:
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "FlemishRain3D"
	_rain_particles.emitting = false
	_rain_particles.amount = 160
	_rain_particles.lifetime = 0.85
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(14.0, 0.5, 14.0)
	_rain_particles.direction = Vector3(-0.08, -1.0, 0.04)
	_rain_particles.spread = 4.0
	_rain_particles.initial_velocity_min = 14.0
	_rain_particles.initial_velocity_max = 18.0
	_rain_particles.gravity = Vector3(0.0, -9.8, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.44, 0.02)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.76, 0.84, 0.94, 0.50)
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


func set_moonless_night(enabled: bool) -> void:
	moonless_night = enabled
	_apply_atmosphere()


func set_weather(w_kind: int) -> void:
	var clamped := clampi(w_kind, WorldClockWeatherScript.Weather.CLEAR, WorldClockWeatherScript.Weather.STORM)
	weather_kind = clamped
	is_raining = clamped >= WorldClockWeatherScript.Weather.RAIN
	_weather_timer = randf_range(95.0, 165.0)
	_sync_rain_emitter()
	if GameState.world_clock != null and GameState.world_clock.has_method("set_weather"):
		GameState.world_clock.set_weather(weather_kind)
	_apply_atmosphere()


func set_time_and_weather(new_hour: float, rain: bool) -> void:
	hour = fposmod(new_hour, 24.0)
	is_raining = rain
	if rain:
		weather_kind = maxi(weather_kind, WorldClockWeatherScript.Weather.RAIN)
	else:
		weather_kind = WorldClockWeatherScript.Weather.CLEAR
	_weather_timer = randf_range(95.0, 165.0)
	_last_whole_hour = int(floor(hour)) % 24
	_sync_rain_emitter()
	if GameState.world_clock != null:
		GameState.world_clock.enabled = true
		GameState.world_clock.hour = hour
		if GameState.world_clock.has_method("set_weather"):
			GameState.world_clock.set_weather(weather_kind)
	_apply_atmosphere()


func get_micro_phase() -> String:
	var h := fposmod(hour, 24.0)
	if h >= 5.0 and h < 7.5:
		return "dawn"
	if h >= 7.5 and h < 11.0:
		return "morning"
	if h >= 11.0 and h < 15.5:
		return "midday"
	if h >= 15.5 and h < 18.5:
		return "golden_hour"
	if h >= 18.5 and h < 20.5:
		return "dusk"
	return "night"


func step_clock(delta: float) -> void:
	var dt := maxf(0.0, delta)
	if time_scale_hours_per_sec > 0.0:
		var next_h := hour + dt * time_scale_hours_per_sec
		var rolled_days := 0
		while next_h >= 24.0:
			next_h -= 24.0
			rolled_days += 1
		hour = next_h
		if GameState.world_clock != null:
			GameState.world_clock.hour = hour
			if rolled_days > 0:
				GameState.world_clock.day += rolled_days
		_check_hourly_bell()

		if organic_weather_enabled:
			_weather_timer -= dt
			if _weather_timer <= 0.0:
				var next_w := _pick_next_weather(weather_kind)
				weather_kind = next_w
				is_raining = next_w >= WorldClockWeatherScript.Weather.RAIN
				_weather_timer = randf_range(95.0, 165.0)
				_sync_rain_emitter()
				if GameState.world_clock != null and GameState.world_clock.has_method("set_weather"):
					GameState.world_clock.set_weather(weather_kind)
	elif GameState.world_clock != null:
		GameState.world_clock.hour = hour

	if _rain_particles != null and player != null and is_instance_valid(player):
		_rain_particles.global_position = player.global_position + Vector3(0.0, 11.5, 0.0)
	_apply_atmosphere()


func _sync_rain_emitter() -> void:
	if _rain_particles == null:
		return
	_rain_particles.emitting = is_raining
	if weather_kind == WorldClockWeatherScript.Weather.STORM:
		_rain_particles.amount = 240
		_rain_particles.initial_velocity_min = 18.0
		_rain_particles.initial_velocity_max = 24.0
		_rain_particles.direction = Vector3(-0.22, -1.0, 0.08)
	else:
		_rain_particles.amount = 160
		_rain_particles.initial_velocity_min = 14.0
		_rain_particles.initial_velocity_max = 18.0
		_rain_particles.direction = Vector3(-0.08, -1.0, 0.04)


func _check_hourly_bell() -> void:
	var cur_whole := int(floor(hour)) % 24
	if _last_whole_hour < 0:
		_last_whole_hour = cur_whole
		return
	if cur_whole == _last_whole_hour:
		return
	_last_whole_hour = cur_whole
	if DisplayServer.get_name() == "headless":
		return
	if SoundManager != null and SoundManager.has_method("play_distant_bell"):
		var is_harbor := (GameState.current_region_id == "port_of_bruges")
		SoundManager.play_distant_bell(is_harbor)


func _pick_next_weather(cur_w: int) -> int:
	var r := randf()
	match cur_w:
		WorldClockWeatherScript.Weather.CLEAR:
			if r < 0.52:
				return WorldClockWeatherScript.Weather.CLEAR
			if r < 0.84:
				return WorldClockWeatherScript.Weather.OVERCAST
			if r < 0.96:
				return WorldClockWeatherScript.Weather.RAIN
			return WorldClockWeatherScript.Weather.STORM
		WorldClockWeatherScript.Weather.OVERCAST:
			if r < 0.42:
				return WorldClockWeatherScript.Weather.CLEAR
			if r < 0.70:
				return WorldClockWeatherScript.Weather.OVERCAST
			if r < 0.92:
				return WorldClockWeatherScript.Weather.RAIN
			return WorldClockWeatherScript.Weather.STORM
		WorldClockWeatherScript.Weather.RAIN:
			if r < 0.28:
				return WorldClockWeatherScript.Weather.CLEAR
			if r < 0.66:
				return WorldClockWeatherScript.Weather.OVERCAST
			if r < 0.88:
				return WorldClockWeatherScript.Weather.RAIN
			return WorldClockWeatherScript.Weather.STORM
		_:
			if r < 0.22:
				return WorldClockWeatherScript.Weather.CLEAR
			if r < 0.66:
				return WorldClockWeatherScript.Weather.OVERCAST
			if r < 0.92:
				return WorldClockWeatherScript.Weather.RAIN
			return WorldClockWeatherScript.Weather.STORM


func _sample_keyframes(h: float) -> Dictionary:
	var kf_a: Dictionary = ENV_KEYFRAMES[ENV_KEYFRAMES.size() - 1]
	var kf_b: Dictionary = ENV_KEYFRAMES[0]
	var t_seg := 0.0
	var found := false
	for i in range(ENV_KEYFRAMES.size() - 1):
		var ha := float(ENV_KEYFRAMES[i]["hour"])
		var hb := float(ENV_KEYFRAMES[i + 1]["hour"])
		if h >= ha and h <= hb:
			kf_a = ENV_KEYFRAMES[i]
			kf_b = ENV_KEYFRAMES[i + 1]
			t_seg = clampf((h - ha) / maxf(0.001, hb - ha), 0.0, 1.0)
			found = true
			break
	if not found:
		var ha_last := float(kf_a["hour"])
		t_seg = clampf((h - ha_last) / maxf(0.001, 24.0 - ha_last), 0.0, 1.0)

	var u := t_seg * t_seg * (3.0 - 2.0 * t_seg)
	return {
		"sky_top": (kf_a["sky_top"] as Color).lerp(kf_b["sky_top"] as Color, u),
		"sky_horizon": (kf_a["sky_horizon"] as Color).lerp(kf_b["sky_horizon"] as Color, u),
		"ground_horizon": (kf_a["ground_horizon"] as Color).lerp(kf_b["ground_horizon"] as Color, u),
		"ground_bottom": (kf_a["ground_bottom"] as Color).lerp(kf_b["ground_bottom"] as Color, u),
		"sun_rot": (kf_a["sun_rot"] as Vector3).lerp(kf_b["sun_rot"] as Vector3, u),
		"sun_color": (kf_a["sun_color"] as Color).lerp(kf_b["sun_color"] as Color, u),
		"sun_energy": lerpf(float(kf_a["sun_energy"]), float(kf_b["sun_energy"]), u),
		"ambient_color": (kf_a["ambient_color"] as Color).lerp(kf_b["ambient_color"] as Color, u),
		"ambient_energy": lerpf(float(kf_a["ambient_energy"]), float(kf_b["ambient_energy"]), u),
		"fog_color": (kf_a["fog_color"] as Color).lerp(kf_b["fog_color"] as Color, u),
		"fog_density": lerpf(float(kf_a["fog_density"]), float(kf_b["fog_density"]), u),
		"vol_albedo": (kf_a["vol_albedo"] as Color).lerp(kf_b["vol_albedo"] as Color, u),
		"vol_density": lerpf(float(kf_a["vol_density"]), float(kf_b["vol_density"]), u),
		"vol_emission": (kf_a["vol_emission"] as Color).lerp(kf_b["vol_emission"] as Color, u),
		"vol_emission_energy": lerpf(float(kf_a["vol_emission_energy"]), float(kf_b["vol_emission_energy"]), u),
		"lantern_gain": lerpf(float(kf_a["lantern_gain"]), float(kf_b["lantern_gain"]), u),
	}


func _apply_atmosphere() -> void:
	if world_builder == null:
		return
	var sun: DirectionalLight3D = world_builder.sun_light if "sun_light" in world_builder else null
	var sky: ProceduralSkyMaterial = world_builder.sky_mat if "sky_mat" in world_builder else null
	var env: Environment = world_builder.world_env.environment if ("world_env" in world_builder and world_builder.world_env != null) else null

	var p := _sample_keyframes(fposmod(hour, 24.0))
	var sky_top: Color = p["sky_top"]
	var sky_hor: Color = p["sky_horizon"]
	var gnd_hor: Color = p["ground_horizon"]
	var gnd_bot: Color = p["ground_bottom"]
	var sun_rot: Vector3 = p["sun_rot"]
	var sun_col: Color = p["sun_color"]
	var sun_e: float = float(p["sun_energy"])
	var amb_col: Color = p["ambient_color"]
	var amb_e: float = float(p["ambient_energy"])
	var fog_col: Color = p["fog_color"]
	var fog_d: float = float(p["fog_density"])
	var vol_alb: Color = p["vol_albedo"]
	var vol_d: float = float(p["vol_density"])
	var vol_em: Color = p["vol_emission"]
	var vol_em_e: float = float(p["vol_emission_energy"])
	var lantern_gain: float = float(p["lantern_gain"])

	# True dark nights: vary slight moonlight by day cycle, and make moonless nights pitch-dark
	# except for street lamps, hearths, and lantern cones (Bug #25)
	var h_norm := fposmod(hour, 24.0)
	var night_weight := 0.0
	if h_norm >= 20.6 or h_norm <= 4.4:
		night_weight = 1.0
	elif h_norm > 19.6 and h_norm < 20.6:
		night_weight = h_norm - 19.6
	elif h_norm > 4.4 and h_norm < 5.4:
		night_weight = 5.4 - h_norm
	if night_weight > 0.01:
		var day_idx: int = int(GameState.world_clock.day) if GameState.world_clock != null else 1
		# Natural slight-moonlight variation across nights (0.0 on moonless nights, 0.35..1.0 on moonlit nights)
		var moon_factor: float = 0.0 if moonless_night else float([0.85, 0.35, 1.0, 0.15][day_idx % 4])
		var eff_sun_scale := lerpf(1.0, moon_factor, night_weight)
		sun_e *= eff_sun_scale
		if moonless_night:
			sky_top = sky_top.lerp(Color(0.002, 0.003, 0.008), night_weight)
			sky_hor = sky_hor.lerp(Color(0.006, 0.008, 0.016), night_weight)
			gnd_hor = gnd_hor.lerp(Color(0.004, 0.005, 0.008), night_weight)
			fog_col = fog_col.lerp(Color(0.006, 0.008, 0.014), night_weight)
			amb_e = lerpf(amb_e, 0.032, night_weight)
			vol_em_e = lerpf(vol_em_e, 0.001, night_weight)
		else:
			amb_e = lerpf(amb_e, 0.045 + 0.045 * moon_factor, night_weight)

	# Modulate smoothly for weather without crushing shadows or stripping warm bounce
	match weather_kind:
		WorldClockWeatherScript.Weather.OVERCAST:
			sky_top = sky_top.lerp(Color(0.46, 0.49, 0.54), 0.42)
			sky_hor = sky_hor.lerp(Color(0.72, 0.72, 0.70), 0.44)
			gnd_hor = gnd_hor.lerp(Color(0.56, 0.54, 0.50), 0.36)
			fog_col = fog_col.lerp(Color(0.68, 0.69, 0.68), 0.46)
			fog_d += 0.0014
			vol_d += 0.0022
			sun_col = sun_col.lerp(Color(0.88, 0.89, 0.90), 0.35)
			sun_e *= 0.72
			amb_e *= 0.96
			lantern_gain = maxf(lantern_gain, 0.40)
		WorldClockWeatherScript.Weather.RAIN:
			sky_top = sky_top.lerp(Color(0.28, 0.32, 0.39), 0.58)
			sky_hor = sky_hor.lerp(Color(0.52, 0.56, 0.60), 0.58)
			gnd_hor = gnd_hor.lerp(Color(0.38, 0.40, 0.43), 0.48)
			fog_col = fog_col.lerp(Color(0.48, 0.52, 0.58), 0.58)
			fog_d += 0.0026
			vol_d += 0.0038
			vol_alb = vol_alb.lerp(Color(0.62, 0.68, 0.76), 0.55)
			sun_col = sun_col.lerp(Color(0.74, 0.80, 0.90), 0.52)
			sun_e *= 0.48
			amb_col = amb_col.lerp(Color(0.62, 0.66, 0.74), 0.45)
			amb_e *= 0.88
			lantern_gain = maxf(lantern_gain, 0.76)
		WorldClockWeatherScript.Weather.STORM:
			sky_top = sky_top.lerp(Color(0.14, 0.17, 0.24), 0.72)
			sky_hor = sky_hor.lerp(Color(0.30, 0.34, 0.41), 0.72)
			gnd_hor = gnd_hor.lerp(Color(0.22, 0.24, 0.29), 0.64)
			fog_col = fog_col.lerp(Color(0.28, 0.32, 0.40), 0.70)
			fog_d += 0.0038
			vol_d += 0.0052
			vol_alb = vol_alb.lerp(Color(0.42, 0.48, 0.58), 0.70)
			sun_col = sun_col.lerp(Color(0.58, 0.66, 0.82), 0.68)
			sun_e *= 0.30
			amb_col = amb_col.lerp(Color(0.48, 0.52, 0.62), 0.60)
			amb_e *= 0.74
			lantern_gain = 1.0

	if sky != null:
		sky.sky_top_color = sky_top
		sky.sky_horizon_color = sky_hor
		sky.ground_horizon_color = gnd_hor
		sky.ground_bottom_color = gnd_bot
	if env != null:
		env.fog_light_color = fog_col
		env.fog_density = fog_d
		env.ambient_light_color = amb_col
		env.ambient_light_energy = amb_e
		env.ambient_light_sky_contribution = lerpf(0.75, 0.10, night_weight)
		if env.volumetric_fog_enabled:
			env.volumetric_fog_albedo = vol_alb
			env.volumetric_fog_density = vol_d
			env.volumetric_fog_emission = vol_em
			env.volumetric_fog_emission_energy = vol_em_e
	if sun != null:
		sun.rotation_degrees = sun_rot
		sun.light_color = sun_col
		sun.light_energy = sun_e

	if "lantern_lights" in world_builder:
		for ll in world_builder.lantern_lights:
			if is_instance_valid(ll):
				ll.light_energy = lerpf(0.85, 5.5, clampf(lantern_gain, 0.0, 1.0))
				if ll is OmniLight3D:
					(ll as OmniLight3D).omni_range = maxf((ll as OmniLight3D).omni_range, 13.0)
					(ll as OmniLight3D).omni_attenuation = 1.35


func run_smoke_check() -> Dictionary:
	var prev_h := hour
	var prev_r := is_raining
	var prev_w := weather_kind
	set_time_and_weather(22.2, true)
	var rain_ok := is_raining and (_rain_particles != null and _rain_particles.emitting)
	var phase_night := get_micro_phase()
	set_time_and_weather(16.8, false)
	var phase_gold := get_micro_phase()
	set_time_and_weather(prev_h, prev_r)
	weather_kind = prev_w
	_sync_rain_emitter()
	_apply_atmosphere()
	return {
		"ok": rain_ok and phase_night == "night" and phase_gold == "golden_hour",
		"hour": hour,
		"rain_ok": rain_ok,
		"phase": get_micro_phase(),
	}
