class_name WorldClockWeather
extends RefCounted

## Phase 5 Living World continuous day-night clock & organic weather controller.
## Drives smooth HD-2D sky/sun/fog lighting arcs, lantern gain, rain wetness,
## NPC schedule slots, and native RAGE weather/time synchronization.

enum Weather {
	CLEAR = 0,
	OVERCAST = 1,
	RAIN = 2,
	STORM = 3,
}

const SYNC_INTERVAL_SEC: float = 0.25

# Six keyframe hours wrapping seamlessly through midnight (0.0 == 21.5 night profile).
const ENV_KEYFRAMES: Array = [
	{
		"hour": 0.0,
		"sky_top": Color(0.03, 0.05, 0.13),
		"sky_horizon": Color(0.10, 0.15, 0.27),
		"fog_color": Color(0.08, 0.11, 0.20),
		"fog_density": 0.0085,
		"sun_energy": 0.44,
		"sun_color": Color(0.64, 0.76, 1.00),
		"ambient_energy": 0.30,
		"tint_2d": Color(0.54, 0.60, 0.78),
	},
	{
		"hour": 6.0,
		"sky_top": Color(0.11, 0.17, 0.34),
		"sky_horizon": Color(0.76, 0.50, 0.38),
		"fog_color": Color(0.58, 0.44, 0.40),
		"fog_density": 0.0095,
		"sun_energy": 0.80,
		"sun_color": Color(1.00, 0.76, 0.56),
		"ambient_energy": 0.42,
		"tint_2d": Color(0.92, 0.82, 0.76),
	},
	{
		"hour": 10.0,
		"sky_top": Color(0.19, 0.36, 0.62),
		"sky_horizon": Color(0.62, 0.70, 0.78),
		"fog_color": Color(0.56, 0.62, 0.70),
		"fog_density": 0.0058,
		"sun_energy": 1.12,
		"sun_color": Color(1.00, 0.94, 0.84),
		"ambient_energy": 0.50,
		"tint_2d": Color(1.00, 0.98, 0.93),
	},
	{
		"hour": 13.5,
		"sky_top": Color(0.17, 0.38, 0.68),
		"sky_horizon": Color(0.66, 0.74, 0.82),
		"fog_color": Color(0.58, 0.65, 0.72),
		"fog_density": 0.0048,
		"sun_energy": 1.24,
		"sun_color": Color(1.00, 0.97, 0.90),
		"ambient_energy": 0.55,
		"tint_2d": Color(1.00, 1.00, 0.97),
	},
	{
		"hour": 18.5,
		"sky_top": Color(0.12, 0.14, 0.30),
		"sky_horizon": Color(0.72, 0.36, 0.28),
		"fog_color": Color(0.52, 0.31, 0.28),
		"fog_density": 0.0082,
		"sun_energy": 0.76,
		"sun_color": Color(1.00, 0.68, 0.44),
		"ambient_energy": 0.40,
		"tint_2d": Color(0.90, 0.74, 0.68),
	},
	{
		"hour": 21.5,
		"sky_top": Color(0.03, 0.05, 0.13),
		"sky_horizon": Color(0.10, 0.15, 0.27),
		"fog_color": Color(0.08, 0.11, 0.20),
		"fog_density": 0.0085,
		"sun_energy": 0.44,
		"sun_color": Color(0.64, 0.76, 1.00),
		"ambient_energy": 0.30,
		"tint_2d": Color(0.54, 0.60, 0.78),
	},
]

var enabled: bool = false
var day: int = 1
var hour: float = 10.5
var time_scale: float = 0.085
var weather_kind: int = Weather.CLEAR
var weather_timer: float = 110.0
var wetness: float = 0.0
var weather_transition_age: float = 99.0

var _prev_weather_kind: int = Weather.CLEAR
var _sync_cd: float = 0.0
var _last_bell_slot: int = -1


func reset(start_hour: float = 10.5, start_weather: int = Weather.CLEAR, is_enabled: bool = false) -> void:
	enabled = is_enabled
	day = 1
	hour = fposmod(start_hour, 24.0)
	weather_kind = clampi(start_weather, Weather.CLEAR, Weather.STORM)
	_prev_weather_kind = weather_kind
	weather_transition_age = 99.0
	weather_timer = randf_range(95.0, 165.0)
	wetness = _target_wetness(weather_kind)
	_sync_cd = 0.0
	_last_bell_slot = int(floor(hour / 6.0)) % 4


func step(delta: float, active_region = null) -> void:
	if not enabled:
		return
	var dt: float = maxf(0.0, delta)
	var prev_hour := hour
	hour += dt * time_scale
	while hour >= 24.0:
		hour -= 24.0
		day += 1
	_check_hourly_bell(prev_hour, hour, active_region)

	var target_w: float = _target_wetness(weather_kind)
	var wet_rate: float = 0.14 if target_w > wetness else 0.06
	wetness = move_toward(wetness, target_w, wet_rate * dt)

	var force_sync: bool = false
	weather_transition_age = minf(999.0, weather_transition_age + dt)
	weather_timer -= dt
	if weather_timer <= 0.0:
		var next_w: int = _pick_next_weather(weather_kind)
		if next_w != weather_kind:
			_prev_weather_kind = weather_kind
			weather_kind = next_w
			weather_transition_age = 0.0
		weather_timer = randf_range(95.0, 165.0)
		force_sync = true

	_sync_cd -= dt
	if force_sync or _sync_cd <= 0.0:
		sync_rage_bridge(active_region)
		_sync_cd = SYNC_INTERVAL_SEC


func sync_rage_bridge(active_region = null) -> void:
	if not enabled or active_region == null:
		return
	var rb = active_region.get("rage_bridge")
	if rb != null and rb.has_method("is_native_active") and bool(rb.is_native_active()):
		rb.set_weather_and_time(weather_kind, hour)


func advance_hours(hours_delta: float, active_region = null) -> void:
	hour += hours_delta
	while hour >= 24.0:
		hour -= 24.0
		day += 1
	while hour < 0.0:
		hour += 24.0
		day = maxi(1, day - 1)
	_sync_cd = SYNC_INTERVAL_SEC
	_last_bell_slot = int(floor(hour / 6.0)) % 4
	sync_rage_bridge(active_region)


func _check_hourly_bell(_prev_h: float, cur_h: float, active_region) -> void:
	var bell_slot: int = int(floor(cur_h / 6.0)) % 4
	if _last_bell_slot < 0:
		_last_bell_slot = bell_slot
		return
	if bell_slot == _last_bell_slot:
		return
	_last_bell_slot = bell_slot
	if SoundManager == null or active_region == null:
		return
	var dir_node = active_region.get("director")
	var rid: String = str(dir_node.get("current_region_id")) if dir_node != null else ""
	if rid in ["ghent_city", "louvain", "bruges_city"]:
		SoundManager.play_distant_bell(false)
	elif rid == "bruges":
		SoundManager.play_distant_bell(true)


func cycle_weather(active_region = null) -> int:
	var next_w: int = (weather_kind + 1) % 4
	set_weather(next_w, active_region)
	return weather_kind


func set_weather(w_kind: int, active_region = null) -> void:
	var clamped: int = clampi(w_kind, Weather.CLEAR, Weather.STORM)
	if clamped != weather_kind:
		_prev_weather_kind = weather_kind
		weather_kind = clamped
		weather_transition_age = 0.0
	wetness = _target_wetness(weather_kind)
	weather_timer = randf_range(95.0, 165.0)
	_sync_cd = SYNC_INTERVAL_SEC
	sync_rage_bridge(active_region)


func get_schedule_slot() -> String:
	if hour >= 5.0 and hour < 7.5:
		return "dawn"
	if hour >= 7.5 and hour < 17.5:
		return "day"
	if hour >= 17.5 and hour < 20.5:
		return "dusk"
	return "night"


func get_micro_phase() -> String:
	if hour >= 5.0 and hour < 7.0:
		return "early_dawn"
	if hour >= 7.0 and hour < 10.5:
		return "morning_market"
	if hour >= 10.5 and hour < 14.0:
		return "midday_peak"
	if hour >= 14.0 and hour < 17.5:
		return "afternoon_haul"
	if hour >= 17.5 and hour < 20.5:
		return "dusk_tavern"
	return "curfew_night"


func get_phase_name() -> String:
	if hour >= 5.0 and hour < 7.0:
		return "Dawn"
	if hour >= 7.0 and hour < 11.0:
		return "Morning"
	if hour >= 11.0 and hour < 14.0:
		return "Noon"
	if hour >= 14.0 and hour < 17.0:
		return "Afternoon"
	if hour >= 17.0 and hour < 20.0:
		return "Dusk"
	return "Night"


func get_weather_name() -> String:
	match weather_kind:
		Weather.OVERCAST:
			return "Mist"
		Weather.RAIN:
			return "Rain"
		Weather.STORM:
			return "Storm"
		_:
			return "Clear"


func is_raining() -> bool:
	return weather_kind >= Weather.RAIN


func is_night() -> bool:
	return hour >= 20.0 or hour < 5.5


func get_lantern_gain() -> float:
	var h: float = fposmod(hour, 24.0)
	var base: float = 0.0
	if h < 5.0 or h >= 20.5:
		base = 1.0
	elif h < 9.0:
		# Smooth falloff from night (1.0 at 5.0) through dawn (~0.68 at 6.25) to midday (0.0 at 9.0).
		var t_dawn: float = clampf((h - 5.0) / 4.0, 0.0, 1.0)
		base = 1.0 - (t_dawn * t_dawn * (3.0 - 2.0 * t_dawn))
	elif h >= 16.5:
		# Smooth rise from afternoon (0.0 at 16.5) through dusk (~0.58 at 18.7) to night (1.0 at 20.5).
		var t_dusk: float = clampf((h - 16.5) / 4.0, 0.0, 1.0)
		base = t_dusk * t_dusk * (3.0 - 2.0 * t_dusk)
	if is_raining():
		base += 0.25
	return clampf(base, 0.0, 1.0)


func get_environment_profile() -> Dictionary:
	var h: float = fposmod(hour, 24.0)
	var kf_a: Dictionary = ENV_KEYFRAMES[ENV_KEYFRAMES.size() - 1]
	var kf_b: Dictionary = ENV_KEYFRAMES[0]
	var t_seg: float = 0.0

	var found: bool = false
	for i in range(ENV_KEYFRAMES.size() - 1):
		var ha: float = float(ENV_KEYFRAMES[i]["hour"])
		var hb: float = float(ENV_KEYFRAMES[i + 1]["hour"])
		if h >= ha and h <= hb:
			kf_a = ENV_KEYFRAMES[i]
			kf_b = ENV_KEYFRAMES[i + 1]
			var span: float = maxf(0.001, hb - ha)
			t_seg = clampf((h - ha) / span, 0.0, 1.0)
			found = true
			break
	if not found:
		# Wrap interval [21.5 .. 24.0] -> matches keyframe 0.0 smoothly.
		var ha_last: float = float(kf_a["hour"])
		var span_wrap: float = maxf(0.001, 24.0 - ha_last)
		t_seg = clampf((h - ha_last) / span_wrap, 0.0, 1.0)

	var u: float = t_seg * t_seg * (3.0 - 2.0 * t_seg)
	var sky_top: Color = Color(kf_a["sky_top"]).lerp(Color(kf_b["sky_top"]), u)
	var sky_horizon: Color = Color(kf_a["sky_horizon"]).lerp(Color(kf_b["sky_horizon"]), u)
	var fog_color: Color = Color(kf_a["fog_color"]).lerp(Color(kf_b["fog_color"]), u)
	var fog_density: float = lerpf(float(kf_a["fog_density"]), float(kf_b["fog_density"]), u)
	var sun_energy: float = lerpf(float(kf_a["sun_energy"]), float(kf_b["sun_energy"]), u)
	var sun_color: Color = Color(kf_a["sun_color"]).lerp(Color(kf_b["sun_color"]), u)
	var ambient_energy: float = lerpf(float(kf_a["ambient_energy"]), float(kf_b["ambient_energy"]), u)
	var tint_2d: Color = Color(kf_a["tint_2d"]).lerp(Color(kf_b["tint_2d"]), u)
	var sun_rot_deg: Vector3 = _compute_sun_rotation_deg(h)

	# Apply weather dimming, cooling, and atmospheric haze.
	match weather_kind:
		Weather.OVERCAST:
			sky_top = sky_top.lerp(Color(0.28, 0.33, 0.40), 0.42)
			sky_horizon = sky_horizon.lerp(Color(0.52, 0.56, 0.62), 0.48)
			fog_color = fog_color.lerp(Color(0.48, 0.52, 0.58), 0.50)
			fog_density += 0.0045
			sun_energy *= 0.72
			sun_color = sun_color.lerp(Color(0.82, 0.86, 0.92), 0.38)
			ambient_energy *= 0.92
			tint_2d = tint_2d.lerp(Color(0.76, 0.80, 0.86), 0.25)
		Weather.RAIN:
			sky_top = sky_top.lerp(Color(0.14, 0.19, 0.27), 0.60)
			sky_horizon = sky_horizon.lerp(Color(0.32, 0.38, 0.46), 0.62)
			fog_color = fog_color.lerp(Color(0.28, 0.34, 0.42), 0.64)
			fog_density += 0.0085
			sun_energy *= 0.48
			sun_color = sun_color.lerp(Color(0.68, 0.76, 0.88), 0.55)
			ambient_energy *= 0.78
			tint_2d = tint_2d.lerp(Color(0.58, 0.65, 0.76), 0.42)
		Weather.STORM:
			sky_top = sky_top.lerp(Color(0.07, 0.10, 0.17), 0.76)
			sky_horizon = sky_horizon.lerp(Color(0.18, 0.23, 0.31), 0.75)
			fog_color = fog_color.lerp(Color(0.16, 0.20, 0.28), 0.76)
			fog_density += 0.0135
			sun_energy *= 0.30
			sun_color = sun_color.lerp(Color(0.54, 0.64, 0.80), 0.72)
			ambient_energy *= 0.62
			tint_2d = tint_2d.lerp(Color(0.42, 0.48, 0.60), 0.56)

	return {
		"sky_top": sky_top,
		"sky_horizon": sky_horizon,
		"fog_color": fog_color,
		"fog_density": fog_density,
		"sun_energy": sun_energy,
		"sun_color": sun_color,
		"sun_rot_deg": sun_rot_deg,
		"ambient_energy": ambient_energy,
		"lantern_gain": get_lantern_gain(),
		"tint_2d": tint_2d,
	}


func format_clock_text() -> String:
	var h_clamped: float = fposmod(hour, 24.0)
	var hh: int = int(floor(h_clamped)) % 24
	var mm: int = int(floor((h_clamped - floor(h_clamped)) * 60.0)) % 60
	return "Day %d  •  %02d:%02d %s  •  %s" % [day, hh, mm, get_phase_name(), get_weather_name()]


func _target_wetness(w_kind: int) -> float:
	match w_kind:
		Weather.OVERCAST:
			return 0.25
		Weather.RAIN:
			return 0.80
		Weather.STORM:
			return 1.00
		_:
			return 0.0


func _pick_next_weather(cur_w: int) -> int:
	# Weighted toward Clear/Mist with organic transitions into Rain/Storm.
	var r: float = randf()
	match cur_w:
		Weather.CLEAR:
			if r < 0.46:
				return Weather.CLEAR
			if r < 0.82:
				return Weather.OVERCAST
			if r < 0.96:
				return Weather.RAIN
			return Weather.STORM
		Weather.OVERCAST:
			if r < 0.38:
				return Weather.CLEAR
			if r < 0.66:
				return Weather.OVERCAST
			if r < 0.90:
				return Weather.RAIN
			return Weather.STORM
		Weather.RAIN:
			if r < 0.24:
				return Weather.CLEAR
			if r < 0.62:
				return Weather.OVERCAST
			if r < 0.84:
				return Weather.RAIN
			return Weather.STORM
		_:
			if r < 0.20:
				return Weather.CLEAR
			if r < 0.64:
				return Weather.OVERCAST
			if r < 0.92:
				return Weather.RAIN
			return Weather.STORM


func _compute_sun_rotation_deg(h: float) -> Vector3:
	if h >= 5.5 and h <= 20.0:
		var t_day: float = clampf((h - 5.5) / 14.5, 0.0, 1.0)
		var pitch_deg: float = -16.0 - sin(t_day * PI) * 52.0
		var yaw_deg: float = lerpf(-72.0, 72.0, t_day)
		return Vector3(pitch_deg, yaw_deg, 0.0)
	# Gentle moonlight arc across the night sky (20.0 -> 5.5).
	var night_elapsed: float = (h - 20.0) if h >= 20.0 else (h + 4.0)
	var t_night: float = clampf(night_elapsed / 9.5, 0.0, 1.0)
	var m_pitch: float = -28.0 - sin(t_night * PI) * 24.0
	var m_yaw: float = lerpf(-52.0, 52.0, t_night)
	return Vector3(m_pitch, m_yaw, 0.0)
