extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D stage controller for RAGE Proving Grounds (`rage_proving_grounds`).
## Syncs NPC Sprite3Ds (which automatically swap to 5-part Euphoria ragdolls via
## RageHD2DRenderer), dynamic weather sky/sun mood from C++ WorldBrain, and HUD info.

const DioramaBuilder := preload("res://scripts/hd2d/RageProvingGroundsHD2DBuilder.gd")

var _townsfolk_sprs: Array[Sprite3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 31.0
	default_dist = 18.5
	default_fov_deg = 40.0
	vista_pitch_deg = 35.0
	vista_dist = 34.0
	vista_fov_deg = 44.0
	min_dist = 9.0
	max_dist = 46.0
	boy_base_pixel_size = 0.048
	world_3d.name = "RageProvingGrounds3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_townsfolk_sprs.clear()
	for _i in range(12):
		var tspr := HD2DLib.make_sprite3d(assets.get_tex("npc_watchman_down_0.png"), "npc_watchman_down_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		tspr.visible = false
		world_3d.add_child(tspr)
		_townsfolk_sprs.append(tspr)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	_sync_weather_mood(t_now)
	_sync_townsfolk(t_now)
	var lev: MeshInstance3D = _handles.get("reset_lever_bar")
	if lev != null and region != null:
		lev.rotation_degrees.z = -26.0 if bool(region.get("_reset_pulled")) else 26.0


func _sync_weather_mood(t_now: float) -> void:
	var env_pack: Dictionary = _handles.get("env_pack", {})
	var wkind := 0
	var env_s := PackedFloat32Array()
	if region != null and region.get("rage_bridge") != null:
		env_s = region.rage_bridge.get_env_state()
		if env_s.size() >= 2:
			wkind = int(env_s[1])

	if not env_pack.is_empty():
		var sky_top := Color(0.24, 0.42, 0.72)
		var sky_hor := Color(0.64, 0.74, 0.88)
		var sun_e := 1.18
		var sun_c := Color(1.0, 0.94, 0.82)
		match wkind:
			1:  # Sea Fog
				sky_top = Color(0.26, 0.34, 0.46)
				sky_hor = Color(0.58, 0.62, 0.68)
				sun_e = 0.82
				sun_c = Color(0.88, 0.90, 0.95)
			2:  # Heavy Rain
				sky_top = Color(0.14, 0.20, 0.30)
				sky_hor = Color(0.36, 0.42, 0.50)
				sun_e = 0.65
				sun_c = Color(0.74, 0.82, 0.96)
			3:  # Night Storm
				sky_top = Color(0.05, 0.08, 0.18)
				sky_hor = Color(0.16, 0.20, 0.32)
				sun_e = 0.42
				sun_c = Color(0.62, 0.74, 0.98)
		HD2DLib.apply_environment_mood(env_pack, sky_top, sky_hor, sky_hor.darkened(0.15), sun_e, sun_c)

	var lspecs: Array = _handles.get("lantern_specs", [])
	var candidates: Array = []
	for ld: Dictionary in lspecs:
		var bulb: MeshInstance3D = ld.get("bulb")
		if bulb != null:
			bulb.visible = (wkind >= 2)
		if wkind >= 2:
			candidates.append(ld)
	sync_pooled_lights(candidates, _cam_focus, t_now)


func _sync_townsfolk(t_now: float) -> void:
	if region == null:
		return
	var cast: Array = region.townsfolk_states
	for i in range(_townsfolk_sprs.size()):
		var spr: Sprite3D = _townsfolk_sprs[i]
		if i >= cast.size():
			spr.visible = false
			continue
		var s: Dictionary = cast[i]
		if int(s.get("hp", 3)) <= 0 or bool(s.get("in_water", false)):
			spr.visible = false
			continue
		var tname := str(s.get("tex", "npc_watchman_down_0.png"))
		var base := tname.trim_suffix("_0.png").trim_suffix("_1.png").trim_suffix("_2.png").trim_suffix(".png")
		var frame := int(t_now * 3.0 + float(i)) % 2
		var cand := "%s_%d.png" % [base, frame]
		var tex: Texture2D = assets.get_tex(cand, tname)
		var pos2 := Vector2(s.get("pos", Vector2.ZERO))
		spr.visible = true
		spr.position = _to_3d(pos2)
		spr.flip_h = Vector2(s.get("dir", Vector2.DOWN)).rotated(_cam_yaw_cur).x < 0.0
		HD2DLib.apply_sprite3d_frame(spr, tex, cand if assets.get_tex(cand) != null else tname)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, blocked: bool) -> void:
	if blocked or region == null:
		return
	var bridge = region.get("rage_bridge")
	if bridge == null:
		return
	var env_s: PackedFloat32Array = bridge.get_env_state()
	if env_s.size() < 6:
		return
	var txt := ""
	if bridge.is_player_driving():
		var tel: Dictionary = bridge.get_driven_vehicle_telemetry()
		var g_names := ["REVERSE", "HALT", "WALK", "TROT", "CANTER", "GALLOP"]
		var glv := clampi(int(tel.get("gait_level", 0)) + 1, 0, 5)
		var glbl: String = "KICK!" if float(tel.get("kick_t", 0.0)) > 0.05 else ("REAR!" if float(tel.get("rear_t", 0.0)) > 0.05 else g_names[glv])
		if int(tel.get("kind", 0)) == 3:
			txt = "RAGE C++20  •  Saddle Horse  •  Gait: %s  •  [WASD] Ride  [Shift] Gallop  [V/LMB] Back Kick  [F] Lasso  [C] Rear  [E] Dismount" % glbl
		else:
			var hitch_lbl := "OK" if bool(tel.get("hitch_ok", true)) else "SNAPPED"
			txt = "RAGE C++20  •  Cargo Wagon  •  Gait: %s  •  Wheels: %d/4  •  Rails: %d/2  •  Hitch: %s  •  [W/Shift+W] Drive  [C] Brake  [F] Lasso  [E] Dismount" % [
				glbl, int(tel.get("wheels_ok", 4)), int(tel.get("rails_ok", 2)), hitch_lbl
			]
	else:
		var w_lbl: String = region._weather_names[clampi(int(env_s[1]), 0, 3)]
		var det_cnt: int = bridge.get_detached_parts_snapshot().size() / 12
		txt = "RAGE C++20  •  %s  •  Ragdolls: %d  •  Detached Parts: %d  •  [E] Mount/Bell  [T] Whistle  [F] Rope  [R] Blast" % [
			w_lbl, int(env_s[4]), det_cnt
		]
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var box := Rect2(14.0, 56.0, tw + 20.0, 24.0)
	canvas.draw_rect(box, Color(0.08, 0.07, 0.11, 0.84))
	canvas.draw_rect(box, Color(0.84, 0.66, 0.28, 0.85), false, 1.3)
	assets.draw_label_shadowed(canvas, Vector2(box.position.x + 10.0, box.position.y + 16.0), txt, font, 11, Color(0.96, 0.90, 0.72), false)
