extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Uncle Willem & Clara's Cottage (`house`).
## Extends HD2DRegionHost with cozy candlelit interior camera framing,
## Willem/Clara/knot-clue 3D actors, sleep cutscene dimming, cool-blue
## dawn draft wisps, and 6-slot pooled hearth/candle/moonlight lighting.

const DioramaBuilder := preload("res://scripts/hd2d/WillemHouseHD2DBuilder.gd")
const MAX_WISP_SLOTS := 16

var _willem_spr: Sprite3D
var _clara_spr: Sprite3D
var _knot_clue_spr: Sprite3D
var _wisp_pool: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 38.0
	default_dist = 12.0
	vista_pitch_deg = 40.0
	vista_dist = 16.0
	min_dist = 6.0
	max_dist = 18.0
	world_3d.name = "WillemHouseDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func on_region_enter(opts: Dictionary = {}) -> void:
	if has_method("set_interior_room_bounds"):
		var b2d := Rect2(346, 148, 588, 406)
		var p0: Vector3 = _to_3d(b2d.position, 0.0)
		var p1: Vector3 = _to_3d(b2d.end, 0.0)
		var room_xz := Rect2(minf(p0.x, p1.x), minf(p0.z, p1.z), absf(p1.x - p0.x), absf(p1.z - p0.z))
		call("set_interior_room_bounds", room_xz)
	super.on_region_enter(opts)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _get_boy_carry_fallback_tex() -> String:
	return "icon_bread.png"


func _on_create_dynamic_actors() -> void:
	_willem_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_uncle_0.png", "npc_uncle.png"), "npc_uncle_0.png", 0.056, true, 0.0, true, true, 0.34, 0.22)
	world_3d.add_child(_willem_spr)

	_clara_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_clara_0.png", "npc_clara.png"), "npc_clara_0.png", 0.056, true, 0.0, true, true, 0.34, 0.22)
	world_3d.add_child(_clara_spr)

	_knot_clue_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_knot_clue.png"), "prop_knot_clue.png", 0.044, false, 0.35)
	_knot_clue_spr.visible = false
	world_3d.add_child(_knot_clue_spr)

	_wisp_pool.clear()
	var wisp_mat := StandardMaterial3D.new()
	wisp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wisp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wisp_mat.albedo_color = Color(0.68, 0.84, 1.0, 0.48)
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	for i in range(MAX_WISP_SLOTS):
		var mi := MeshInstance3D.new()
		mi.name = "DraftWisp_%d" % i
		mi.mesh = sm
		mi.material_override = wisp_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		world_3d.add_child(mi)
		_wisp_pool.append(mi)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	var is_dawn: bool = GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA
	var is_sleep_dim: bool = bool(region.sleep_cutscene_active) and int(region.sleep_stage) in [1, 2]
	var dim_mul: float = 0.24 if is_sleep_dim else 1.0

	_sync_interior_mood(is_dawn, is_sleep_dim, dim_mul)
	_sync_furniture_handles(is_dawn, dim_mul)
	_sync_actors(is_dawn, t_now)
	_sync_draft_wisps()
	_sync_interior_lights(is_dawn, dim_mul, t_now)


func _sync_interior_mood(is_dawn: bool, is_sleep_dim: bool, dim_mul: float) -> void:
	var env_pack: Dictionary = _handles.get("env_pack", {})
	var sun: DirectionalLight3D = env_pack.get("sun")
	var env: Environment = env_pack.get("env")
	if sun != null:
		var want_e := 0.16 if is_sleep_dim else (0.52 if is_dawn else 0.42)
		var want_c := Color(0.45, 0.52, 0.78) if is_sleep_dim else (Color(0.68, 0.80, 1.0) if is_dawn else Color(0.88, 0.84, 0.92))
		if not is_equal_approx(sun.light_energy, want_e):
			sun.light_energy = want_e
		if not sun.light_color.is_equal_approx(want_c):
			sun.light_color = want_c
	if env != null:
		var want_amb := 0.22 if is_sleep_dim else (0.50 if is_dawn else 0.42)
		if not is_equal_approx(env.ambient_light_energy, want_amb):
			env.ambient_light_energy = want_amb

	var win_mats: Array = _handles.get("north_window_mats", [])
	var want_win_e := (1.9 if is_dawn else 1.1) * maxf(0.45, dim_mul)
	for wm in win_mats:
		if wm is StandardMaterial3D:
			var smat := wm as StandardMaterial3D
			if not is_equal_approx(smat.emission_energy_multiplier, want_win_e):
				smat.emission_energy_multiplier = want_win_e


func _sync_furniture_handles(is_dawn: bool, dim_mul: float) -> void:
	var cover = _handles.get("boy_bed_sleep_cover")
	if cover is MeshInstance3D:
		(cover as MeshInstance3D).visible = bool(region.boy_sleeping_in_bed)

	var draft_floor = _handles.get("dawn_draft_floor")
	if draft_floor is MeshInstance3D:
		(draft_floor as MeshInstance3D).visible = is_dawn

	var hearth_bulb = _handles.get("hearth_bulb")
	if hearth_bulb is MeshInstance3D:
		(hearth_bulb as MeshInstance3D).visible = dim_mul > 0.3

	var embers = _handles.get("hearth_embers")
	if embers is GPUParticles3D:
		(embers as GPUParticles3D).emitting = dim_mul > 0.5

	var candle_bulb = _handles.get("table_candle_bulb")
	if candle_bulb is MeshInstance3D:
		(candle_bulb as MeshInstance3D).visible = dim_mul > 0.3


func _sync_actors(is_dawn: bool, t_now: float) -> void:
	if _willem_spr != null:
		var w_frame := "npc_uncle_%d.png" % (int(t_now * 2.2) % 2)
		var w_tex: Texture2D = assets.get_tex(w_frame, "npc_uncle.png")
		HD2DLib.apply_sprite3d_frame(_willem_spr, w_tex, w_frame)
		_willem_spr.position = _to_3d(Vector2(region.willem_pos))

	if _clara_spr != null:
		var show_clara: bool = bool(region.clara_visible_in_room) and not is_dawn
		_clara_spr.visible = show_clara
		if show_clara:
			var c_frame := "npc_clara_%d.png" % (int(t_now * 2.0 + 1.0) % 2)
			var c_tex: Texture2D = assets.get_tex(c_frame, "npc_clara.png")
			HD2DLib.apply_sprite3d_frame(_clara_spr, c_tex, c_frame)
			_clara_spr.position = _to_3d(Vector2(718.0, 462.0))

	if _knot_clue_spr != null:
		var show_clue: bool = is_dawn and not GameState.inspected_knot_clue
		_knot_clue_spr.visible = show_clue
		if show_clue:
			var boost: bool = float(region.clue_pulse_boost) > 0.0 or float(region.dawn_clue_pan_timer) > 0.0
			var flutter: float = sin(t_now * 14.0) * (3.2 if boost else 1.2)
			var cpos := Vector2(640.0 + flutter * 0.4, 514.0 + absf(flutter) * 0.25)
			_knot_clue_spr.position = _to_3d(cpos, 0.06)


func _sync_draft_wisps() -> void:
	var wisps: Array = region.draft_wisps
	for i in range(_wisp_pool.size()):
		var mi: MeshInstance3D = _wisp_pool[i]
		if i < wisps.size():
			var dw: Dictionary = wisps[i]
			var a: float = clampf(float(dw.get("t", 0.0)) / maxf(0.01, float(dw.get("max_t", 0.75))), 0.0, 1.0)
			mi.visible = true
			mi.position = _to_3d(Vector2(dw.get("pos", Vector2.ZERO)), 0.18 + (1.0 - a) * 0.42)
			mi.scale = Vector3.ONE * maxf(0.2, a)
		else:
			mi.visible = false


func _sync_interior_lights(is_dawn: bool, dim_mul: float, t_now: float) -> void:
	var candidates: Array = []
	if _handles.has("hearth_light_pos"):
		candidates.append({
			"pos": _handles["hearth_light_pos"],
			"color": Color(1.0, 0.62, 0.26),
			"energy": 3.4 * dim_mul,
			"range": 10.5,
			"attenuation": 1.35,
			"flicker_phase": 0.5,
			"flicker_amp": 0.12,
			"priority_bias": 3.0,
		})
	if _handles.has("table_candle_pos"):
		candidates.append({
			"pos": _handles["table_candle_pos"],
			"color": Color(1.0, 0.82, 0.46),
			"energy": 2.2 * dim_mul,
			"range": 7.2,
			"attenuation": 1.45,
			"flicker_phase": 2.1,
			"flicker_amp": 0.08,
			"priority_bias": 2.5,
		})
	if is_dawn:
		candidates.append({
			"pos": _to_3d(Vector2(640.0, 534.0), 1.05),
			"color": Color(0.55, 0.76, 1.0),
			"energy": 2.5,
			"range": 7.0,
			"attenuation": 1.4,
			"flicker_phase": -1.0,
			"priority_bias": 2.2,
		})
	candidates.append({
		"pos": _to_3d(Vector2(434.0, 178.0), 1.45),
		"color": Color(0.52, 0.68, 0.98),
		"energy": 1.25 if is_dawn else 0.75 * dim_mul,
		"range": 6.0,
		"attenuation": 1.5,
		"flicker_phase": -1.0,
	})
	candidates.append({
		"pos": _to_3d(Vector2(836.0, 178.0), 1.45),
		"color": Color(0.52, 0.68, 0.98),
		"energy": 1.25 if is_dawn else 0.75 * dim_mul,
		"range": 6.0,
		"attenuation": 1.5,
		"flicker_phase": -1.0,
	})
	sync_pooled_lights(candidates, _cam_focus, t_now, 24.0)


func _compute_camera_focus() -> Dictionary:
	var ppos: Vector2 = region.player.position if (region != null and region.player != null) else Vector2(640.0, 355.0)
	if region != null and float(region.dawn_clue_pan_timer) > 0.0:
		var pan_arc: float = sin(clampf(1.0 - float(region.dawn_clue_pan_timer) / 1.65, 0.0, 1.0) * PI)
		return {"pos2": ppos.lerp(Vector2(640.0, 506.0), pan_arc * 0.82), "focus_y": 0.82, "is_dlg": false}

	var clamped: Vector2 = ppos.clamp(Vector2(540.0, 260.0), Vector2(740.0, 410.0))
	var focus2: Vector2 = clamped.lerp(Vector2(640.0, 355.0), 0.25)
	var is_dlg: bool = region != null and region.ui != null and region.ui.dialogue_active and not region.ui.cutscene_active
	if is_dlg and region.last_interacted_pos is Vector2:
		var ipos: Vector2 = region.last_interacted_pos
		if ipos.is_finite() and ipos.distance_to(ppos) <= 190.0:
			focus2 = ppos.lerp(ipos, 0.45)
	return {"pos2": focus2, "focus_y": 0.85, "is_dlg": is_dlg}


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.player.position
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var r: Rect2 = Rect2(d.get("rect", Rect2()))
		var center: Vector2 = r.get_center()
		if ppos.distance_to(center) <= 82.0:
			var label: String = str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 1.85)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
