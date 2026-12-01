extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Bruges Coastal Outskirts (`outskirts`).
## Extends HD2DRegionHost with Tollkeeper NPC, pooled Road-Warden patrols
## with orbit-rotated directional sprites & raycasted 3D vision cones,
## atmospheric twilight stealth grading, and 6-slot pooled lantern lighting.

const DioramaBuilder := preload("res://scripts/hd2d/BrugesOutskirtsHD2DBuilder.gd")

const TOLLKEEPER_POS := Vector2(634, 396)

var _tollkeeper_spr: Sprite3D = null
var _warden_slots: Array[Dictionary] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 30.5
	default_dist = 20.5
	default_fov_deg = 39.0
	vista_pitch_deg = 34.0
	vista_dist = 35.0
	vista_fov_deg = 43.0
	max_dist = 44.0
	boy_base_pixel_size = 0.048
	world_3d.name = "BrugesOutskirtsDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_tollkeeper_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_quartermaster_0.png"), "npc_quartermaster_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
	_tollkeeper_spr.position = _to_3d(TOLLKEEPER_POS)
	world_3d.add_child(_tollkeeper_spr)

	_warden_slots.clear()
	for wi in range(6):
		var wspr := HD2DLib.make_sprite3d(assets.get_tex("npc_watchman_down_0.png"), "npc_watchman_down_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		wspr.visible = false
		world_3d.add_child(wspr)

		var cone_slot := make_vision_cone_instance()
		_warden_slots.append({
			"spr": wspr,
			"cone": cone_slot["mi"],
			"mesh": cone_slot["mesh"],
			"last_pos": Vector2.INF,
			"last_dir": Vector2.ZERO,
			"last_col": Color.TRANSPARENT,
		})


func _on_sync_stage(_delta: float, t_now: float) -> void:
	_sync_lighting_and_sky(t_now)
	_sync_tollkeeper(t_now)
	_sync_wardens(t_now)


func _sync_lighting_and_sky(t_now: float) -> void:
	var hostile: bool = region != null and bool(region._is_hostile_patrol())
	var env_pack: Dictionary = _handles.get("env_pack", {})
	if not env_pack.is_empty():
		var sky_top := Color(0.05, 0.08, 0.18) if hostile else Color(0.10, 0.16, 0.30)
		var sky_hor := Color(0.20, 0.24, 0.36) if hostile else Color(0.36, 0.38, 0.46)
		var sun_e := 0.72 if hostile else 0.96
		var sun_col := Color(0.78, 0.85, 1.0) if hostile else Color(1.0, 0.90, 0.76)
		HD2DLib.apply_environment_mood(env_pack, sky_top, sky_hor, sky_hor.darkened(0.18), sun_e, sun_col, Vector3(-48.0, -34.0, 0.0), 0.0026, 0.34)

	var candidates: Array = []
	var lspecs: Array = _handles.get("lantern_specs", [])
	for ld: Dictionary in lspecs:
		var bulb: MeshInstance3D = ld.get("bulb")
		if bulb != null:
			bulb.visible = true
		candidates.append({
			"pos": ld["pos"],
			"color": ld["color"],
			"energy": float(ld["energy"]),
			"range": float(ld["range"]),
			"attenuation": float(ld["attenuation"]),
			"flicker_phase": float(ld["flicker_phase"]),
			"flicker_amp": float(ld["flicker_amp"]),
		})

	if _handles.has("tollhouse_glow_pos"):
		candidates.append({
			"pos": _handles["tollhouse_glow_pos"],
			"color": Color(1.0, 0.74, 0.34),
			"energy": 2.4,
			"range": 7.8,
			"attenuation": 1.5,
			"flicker_phase": 1.8,
			"flicker_amp": 0.06,
			"priority_bias": 1.2,
		})

	sync_pooled_lights(candidates, _cam_focus, t_now)


func _sync_tollkeeper(t_now: float) -> void:
	if _tollkeeper_spr == null:
		return
	var frame := int(t_now * 1.6 + TOLLKEEPER_POS.x * 0.03) % 2
	var tname := "npc_quartermaster_%d.png" % frame
	_tollkeeper_spr.position = _to_3d(TOLLKEEPER_POS)
	HD2DLib.apply_sprite3d_frame(_tollkeeper_spr, assets.get_tex(tname, "npc_quartermaster_0.png"), tname)


func _sync_wardens(t_now: float) -> void:
	if region == null:
		return
	var patrols: Array = region.wardens
	var hostile: bool = bool(region._is_hostile_patrol())
	var max_d: float = 52.0 if wide_vista else 32.0
	var max_d_sq: float = max_d * max_d
	for si in range(_warden_slots.size()):
		var slot: Dictionary = _warden_slots[si]
		var spr: Sprite3D = slot["spr"]
		var cone_mi: MeshInstance3D = slot["cone"]
		if si >= patrols.size():
			spr.visible = false
			cone_mi.visible = false
			continue

		var wp: Dictionary = patrols[si]
		var wpos := Vector2(wp.get("pos", Vector2.ZERO))
		var p3: Vector3 = _to_3d(wpos)
		if p3.distance_squared_to(_cam_focus) > max_d_sq:
			spr.visible = false
			cone_mi.visible = false
			continue

		var facing := Vector2(wp.get("dir", Vector2.DOWN)).normalized()
		if facing.length_squared() < 0.01:
			facing = Vector2.DOWN

		var view_face: Vector2 = facing.rotated(_cam_yaw_cur)
		var dkey := "down"
		var flip_x := false
		if absf(view_face.x) > absf(view_face.y) * 1.1:
			dkey = "side"
			flip_x = view_face.x < 0.0
		elif view_face.y < 0.0:
			dkey = "up"
		else:
			dkey = "down"

		var is_paused := float(wp.get("pause", 0.0)) > 0.0
		var step_i := 0 if is_paused else (int(t_now * 4.5 + float(si)) % 3)
		var tname := "npc_watchman_%s_%d.png" % [dkey, step_i]
		spr.visible = true
		spr.flip_h = flip_x
		spr.position = p3
		HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(tname, "npc_watchman_down_0.png"), tname)

		var cone_mesh: ArrayMesh = slot["mesh"]
		cone_mi.visible = true
		var alrt: float = float(wp.get("alert", 0.0))
		var is_alert := hostile or alrt > 0.05
		var col := Color(0.95, 0.24, 0.16, 0.56) if is_alert else Color(0.96, 0.78, 0.28, 0.36)
		var need_rebuild: bool = (
			Vector2(slot["last_pos"]).distance_squared_to(wpos) > 0.25
			or Vector2(slot["last_dir"]).distance_squared_to(facing) > 0.0004
			or not Color(slot["last_col"]).is_equal_approx(col)
		)
		if need_rebuild:
			slot["last_pos"] = wpos
			slot["last_dir"] = facing
			slot["last_col"] = col
			build_vision_cone_mesh(cone_mesh, wpos + Vector2(0.0, -8.0), facing, 215.0, 0.56, region.sight_blockers, col, 0.085, 14)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.get_player_local_pos()
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var r := Rect2(d.get("rect", Rect2()))
		var center := r.get_center()
		if ppos.distance_to(center) <= 82.0:
			var label := str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 1.95)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
