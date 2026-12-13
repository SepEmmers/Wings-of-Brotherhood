class_name HD2DWeatherArchitecture
extends RefCounted

## Diegetic Weather-Aware Shop Awnings, Market Shutters, Hearth Embers & Chimney Smoke.
## Drives tagged HD-2D architectural nodes from WorldClockWeather across all streamed
## cities & villages:
##   - `"hd2d_weather_awning"`: Shop & market stall canvas canopies visibly draw outward
##     and pitch steeper to shed rain during showers/storms, fluttering gently in wind gusts.
##   - `"hd2d_weather_shutter"`: Hinged timber shutters swing inward during rain/storm or
##     late night and open wide in clear daytime.
##   - `"hd2d_hearth_ember"`: Bakeries, inns & market stalls kindle warm flickering hearth
##     embers when dusk, evening, or rain settles in.
##   - `"hd2d_chimney_tip"`: Pooled curling 3D chimney smoke puffs thicken, darken, and
##     billow faster into the dusk or rain from the closest nearby chimneys.

const BuildingComposer := preload("res://scripts/hd2d/HD2DBuildingComposer.gd")

const CULL_DIST_M := 44.0
const CULL_DIST_SQ := CULL_DIST_M * CULL_DIST_M
const SMOKE_POOL_COUNT := 28

static var _smoke_tex: Texture2D = null


static func _get_smoke_tex() -> Texture2D:
	if _smoke_tex != null:
		return _smoke_tex
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var nx := (float(x) - half) / half
			var ny := (float(y) - half) / half
			var d0 := Vector2(nx, ny).length()
			var d1 := Vector2((nx - 0.28) * 1.35, (ny + 0.14) * 1.30).length()
			var d2 := Vector2((nx + 0.25) * 1.40, (ny - 0.18) * 1.35).length()
			var d := minf(d0, minf(d1, d2))
			var a := clampf(1.0 - smoothstep(0.22, 0.96, d), 0.0, 1.0)
			a = pow(a, 1.35)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_smoke_tex = ImageTexture.create_from_image(img)
	return _smoke_tex


static func create_rig(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "HD2DWeatherArchitecture"
	parent.add_child(root)

	var stex := _get_smoke_tex()
	var puffs: Array[Dictionary] = []
	for i in range(SMOKE_POOL_COUNT):
		var spr := Sprite3D.new()
		spr.texture = stex
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.pixel_size = 0.032
		spr.shaded = false
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spr.visible = false
		root.add_child(spr)
		puffs.append({
			"spr": spr,
			"active": false,
			"age": 0.0,
			"max_age": 3.2,
			"origin": Vector3.ZERO,
			"vel": Vector3.ZERO,
			"base_scale": 0.55,
			"alpha": 0.42,
			"tint": Color(0.76, 0.78, 0.82),
			"phase": float(i) * 1.13,
		})

	return {
		"root": root,
		"puffs": puffs,
		"puff_cursor": 0,
		"spawn_acc": 0.0,
		"scan_acc": 1.5,
		"awnings": [],
		"shutters": [],
		"embers": [],
		"chimneys": [],
		"shutter_blend": 0.0,
		"awning_blend": 0.0,
		"chimney_cursor": 0,
	}


static func _refresh_tagged_nodes(rig: Dictionary, tree: SceneTree) -> void:
	if tree == null:
		return
	rig["awnings"] = tree.get_nodes_in_group("hd2d_weather_awning")
	rig["shutters"] = tree.get_nodes_in_group("hd2d_weather_shutter")
	rig["embers"] = tree.get_nodes_in_group("hd2d_hearth_ember")
	rig["chimneys"] = tree.get_nodes_in_group("hd2d_chimney_tip")


static func sync_rig(
	rig: Dictionary,
	delta: float,
	t_now: float,
	cam_focus: Vector3,
	tree: SceneTree
) -> void:
	if rig.is_empty():
		return
	var root: Node3D = rig.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return

	# Periodically refresh group caches as open-world chunks stream in/out
	var scan_acc: float = float(rig.get("scan_acc", 0.0)) + delta
	if scan_acc >= 1.25:
		scan_acc = 0.0
		_refresh_tagged_nodes(rig, tree)
	rig["scan_acc"] = scan_acc

	var wc = GameState.world_clock
	var is_rain: bool = wc != null and wc.is_raining()
	var is_storm: bool = wc != null and int(wc.weather_kind) == 3
	var hour: float = wc.hour if wc != null else 11.0
	var is_dusk_or_night: bool = (hour >= 17.2 or hour < 6.4)
	var is_late_night: bool = (hour >= 21.0 or hour < 5.5)
	var lantern_gain: float = wc.get_lantern_gain() if wc != null else 0.35

	# Smoothly drive all pooled staggered dusk-window materials (4 shared buckets total)
	BuildingComposer.sync_dusk_window_materials(lantern_gain, t_now)

	# Target blends (smoothly animated so weather/time transitions look diegetic)
	var tgt_awning: float = 1.0 if is_rain else (0.55 if is_dusk_or_night else 0.15)
	var tgt_shutter: float = 0.92 if is_storm else (0.68 if is_rain else (0.85 if is_late_night else (0.32 if is_dusk_or_night else 0.0)))
	var awn_b: float = lerpf(float(rig.get("awning_blend", 0.0)), tgt_awning, minf(1.0, delta * 2.2))
	var sht_b: float = lerpf(float(rig.get("shutter_blend", 0.0)), tgt_shutter, minf(1.0, delta * 2.0))
	rig["awning_blend"] = awn_b
	rig["shutter_blend"] = sht_b

	var wind_gust: float = sin(t_now * 2.4) * (0.045 if is_storm else (0.024 if is_rain else 0.008))

	# 1. Weather-Aware Shop & Market Stall Awnings
	for n in rig.get("awnings", []):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var p3: Vector3 = (n as Node3D).global_position
		var dcx := p3.x - cam_focus.x
		var dcz := p3.z - cam_focus.z
		if (dcx * dcx + dcz * dcz) > CULL_DIST_SQ:
			continue
		var kind: String = String((n as Node3D).get_meta("kind", "shop"))
		var flutter := wind_gust * sin(t_now * 3.8 + p3.x * 0.7)
		if kind == "stall":
			# Stall canopies extend outward and pitch steeper forward to shed rain
			(n as Node3D).rotation.x = awn_b * 0.14 + flutter
			(n as Node3D).scale = Vector3(1.0, 1.0, 1.0 + awn_b * 0.18)
		else:
			# Building shop awnings draw out and angle downward in rain/evening
			(n as Node3D).rotation.x = awn_b * 0.20 + flutter
			(n as Node3D).scale = Vector3(1.0, 1.0, 0.86 + awn_b * 0.32)

	# 2. Hinged Timber Shutters
	for n in rig.get("shutters", []):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var p3: Vector3 = (n as Node3D).global_position
		var dcx := p3.x - cam_focus.x
		var dcz := p3.z - cam_focus.z
		if (dcx * dcx + dcz * dcz) > CULL_DIST_SQ:
			continue
		var side: float = float((n as Node3D).get_meta("side", 1.0))
		# side = -1 (left) swings positive Y inward; side = +1 (right) swings negative Y inward
		(n as Node3D).rotation.y = -side * (0.10 + sht_b * 1.28)

	# 3. Warm Bakery / Market Hearth Embers
	var show_embers: bool = is_dusk_or_night or is_rain or lantern_gain > 0.35
	for n in rig.get("embers", []):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var p3: Vector3 = (n as Node3D).global_position
		var dcx := p3.x - cam_focus.x
		var dcz := p3.z - cam_focus.z
		if (dcx * dcx + dcz * dcz) > CULL_DIST_SQ:
			(n as Node3D).visible = false
			continue
		(n as Node3D).visible = show_embers
		if show_embers:
			var wave := sin(t_now * 7.5 + p3.x * 1.3 + p3.z * 0.9) + 0.45 * cos(t_now * 13.8 + p3.x * 0.7)
			var pulse_y := 0.90 + 0.14 * wave
			var pulse_xz := 0.96 + 0.05 * wave
			(n as Node3D).scale = Vector3(pulse_xz, pulse_y, pulse_xz)

	# 4. Curling Chimney Smoke Plumes (thicker & faster in dusk/evening/rain!)
	var smoke_intensity: float = 1.0 if (is_rain or is_dusk_or_night) else 0.38
	var spawn_interval: float = lerpf(0.32, 0.11, smoke_intensity)
	var spawn_acc: float = float(rig.get("spawn_acc", 0.0)) + delta
	var chimneys: Array = rig.get("chimneys", [])
	if spawn_acc >= spawn_interval and not chimneys.is_empty():
		spawn_acc = 0.0
		# Pick a nearby chimney around cam_focus in round-robin order
		var near_chimneys: Array[Vector3] = []
		for ch in chimneys:
			if is_instance_valid(ch) and ch is Node3D:
				var cp: Vector3 = (ch as Node3D).global_position
				var dx := cp.x - cam_focus.x
				var dz := cp.z - cam_focus.z
				if (dx * dx + dz * dz) <= CULL_DIST_SQ:
					near_chimneys.append(cp)
		if not near_chimneys.is_empty():
			var c_idx: int = int(rig.get("chimney_cursor", 0)) % near_chimneys.size()
			rig["chimney_cursor"] = (c_idx + 1) % near_chimneys.size()
			var origin: Vector3 = near_chimneys[c_idx]
			var puffs: Array = rig.get("puffs", [])
			var p_idx: int = int(rig.get("puff_cursor", 0)) % puffs.size()
			rig["puff_cursor"] = (p_idx + 1) % puffs.size()
			var pf: Dictionary = puffs[p_idx]
			pf["active"] = true
			pf["age"] = 0.0
			pf["max_age"] = 3.4 if smoke_intensity > 0.7 else 2.5
			pf["origin"] = origin
			var gust_mul := 1.0 + 0.25 * sin(t_now * 0.48 + origin.x * 0.15)
			var wind_x := (1.18 if is_storm else (0.74 if is_rain else 0.38)) * gust_mul
			var rise_y := 1.15 if smoke_intensity > 0.7 else 0.82
			pf["vel"] = Vector3(wind_x, rise_y, -0.22 * gust_mul)
			pf["base_scale"] = 0.78 if smoke_intensity > 0.7 else 0.48
			pf["alpha"] = 0.56 if smoke_intensity > 0.7 else 0.28
			pf["tint"] = Color(0.54, 0.56, 0.62) if is_rain else (Color(0.66, 0.65, 0.72) if is_dusk_or_night else Color(0.86, 0.86, 0.88))
			pf["hearth_glow"] = 0.38 if (is_dusk_or_night or is_rain) else 0.08
			var spr: Sprite3D = pf["spr"]
			spr.position = origin
			spr.visible = true
	rig["spawn_acc"] = spawn_acc

	# Animate active smoke puffs (warm hearth underglow at chimney mouth cooling into curling sky smoke)
	for pf: Dictionary in rig.get("puffs", []):
		if not bool(pf["active"]):
			continue
		var age: float = float(pf["age"]) + delta
		var max_age: float = float(pf["max_age"])
		var spr: Sprite3D = pf["spr"]
		if age >= max_age:
			pf["active"] = false
			spr.visible = false
		else:
			pf["age"] = age
			var frac: float = age / max_age
			var orig: Vector3 = pf["origin"]
			var vel: Vector3 = pf["vel"]
			var ph: float = float(pf["phase"])
			var curl_x := sin(age * 2.2 + ph) * (0.28 + frac * 0.55)
			var curl_z := cos(age * 1.8 + ph) * (0.18 + frac * 0.35)
			spr.position = orig + vel * age + Vector3(curl_x, 0.0, curl_z)
			var sc: float = float(pf["base_scale"]) * (0.55 + frac * 1.95)
			spr.scale = Vector3(sc, sc, sc)
			var fade_in := clampf(frac / 0.15, 0.0, 1.0)
			var fade_out := clampf((1.0 - frac) / 0.45, 0.0, 1.0)
			var tc: Color = pf["tint"]
			var hglow: float = float(pf.get("hearth_glow", 0.0)) * (1.0 - smoothstep(0.0, 0.38, frac))
			if hglow > 0.01:
				tc = tc.lerp(Color(1.0, 0.74, 0.42), hglow)
			spr.modulate = Color(tc.r, tc.g, tc.b, float(pf["alpha"]) * fade_in * fade_out)
