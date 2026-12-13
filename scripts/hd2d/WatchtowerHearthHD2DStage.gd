extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Watchtower Hearth (`hearth`, 1280x720 interior).
## Extends HD2DRegionHost with cozy stove-lit interior framing, Lookout & Anna
## 3D actors with contact shadows, wobbling Dragon Egg with warm gold halo,
## and 6-slot pooled hearth & egg lighting.

const DioramaBuilder := preload("res://scripts/hd2d/WatchtowerHearthHD2DBuilder.gd")

var _lookout_spr: Sprite3D
var _anna_spr: Sprite3D
var _egg_spr: Sprite3D
var _egg_halo: MeshInstance3D


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_dist = 10.5
	default_pitch_deg = 36.0
	default_fov_deg = 37.0
	vista_pitch_deg = 40.0
	vista_dist = 14.5
	min_dist = 5.5
	max_dist = 16.0
	boy_base_pixel_size = 0.056
	world_3d.name = "WatchtowerHearthDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func on_region_enter(opts: Dictionary = {}) -> void:
	if has_method("set_interior_room_bounds"):
		var b2d := Rect2(440, 212, 400, 288)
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


func _on_create_dynamic_actors() -> void:
	if region == null or assets == null:
		return

	_lookout_spr = HD2DLib.make_sprite3d(
		assets.get_tex("npc_brotherhood_guard_0.png"),
		"npc_brotherhood_guard_0.png",
		0.056,
		true,
		0.0,
		true,
		true,
		0.34,
		0.22
	)
	_lookout_spr.position = _to_3d(region.LOOKOUT_POS)
	world_3d.add_child(_lookout_spr)

	_anna_spr = HD2DLib.make_sprite3d(
		assets.get_tex("npc_anna.png"),
		"npc_anna.png",
		0.056,
		true,
		0.0,
		true,
		true,
		0.34,
		0.22
	)
	_anna_spr.visible = false
	world_3d.add_child(_anna_spr)

	_egg_spr = HD2DLib.make_sprite3d(
		assets.get_tex("prop_dragon_egg.png"),
		"prop_dragon_egg.png",
		0.052,
		true,
		0.22,
		true,
		true,
		0.30,
		0.20
	)
	_egg_spr.position = _to_3d(region.EGG_NEST_POS, 0.06)
	world_3d.add_child(_egg_spr)

	_egg_halo = HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.35, 0.0), 0.78, Color(1.0, 0.76, 0.28), 0.32)
	_egg_halo.visible = false
	_egg_spr.add_child(_egg_halo)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return

	if _lookout_spr != null:
		_lookout_spr.position = _to_3d(region.LOOKOUT_POS)

	if _anna_spr != null:
		var show_anna: bool = bool(region.anna_arrived) or int(region.cutscene_stage) >= 3
		_anna_spr.visible = show_anna
		if show_anna:
			_anna_spr.position = _to_3d(Vector2(region.anna_walk_pos))

	if _egg_spr != null:
		var wobble := float(region.egg_wobble)
		var tilt := sin(t_now * 16.0) * 0.08 * wobble
		_egg_spr.position = _to_3d(region.EGG_NEST_POS, 0.06)
		_egg_spr.rotation.z = tilt
		if _egg_halo != null:
			var warmed := bool(region.egg_warmed_glow)
			_egg_halo.visible = warmed
			if warmed:
				var sc := 0.88 + 0.24 * sin(t_now * 5.0)
				_egg_halo.scale = Vector3(sc, sc, sc)

	_sync_hearth_lights(t_now)


func _sync_hearth_lights(t_now: float) -> void:
	var candidates: Array = []
	if _handles.has("hearth_light_pos"):
		candidates.append({
			"pos": _handles["hearth_light_pos"],
			"color": Color(1.0, 0.62, 0.24),
			"energy": 3.5,
			"range": 11.0,
			"attenuation": 1.35,
			"flicker_phase": 0.4,
			"flicker_amp": 0.13,
			"priority_bias": 3.0,
		})

	var warmed := bool(region.egg_warmed_glow)
	candidates.append({
		"pos": _to_3d(region.EGG_NEST_POS, 0.72),
		"color": Color(1.0, 0.78, 0.34),
		"energy": 2.2 if warmed else 0.95,
		"range": 6.5,
		"attenuation": 1.45,
		"flicker_phase": 1.6,
		"flicker_amp": 0.10,
		"priority_bias": 2.0,
	})

	candidates.append({
		"pos": _to_3d(Vector2(640.0, 480.0), 1.15),
		"color": Color(0.54, 0.72, 0.98),
		"energy": 1.1,
		"range": 6.0,
		"attenuation": 1.5,
		"flicker_phase": -1.0,
	})

	sync_pooled_lights(candidates, _cam_focus, t_now, 24.0)


func _compute_camera_focus() -> Dictionary:
	if region != null and bool(region.cutscene_active):
		return {"pos2": Vector2(640.0, 355.0), "focus_y": 0.82, "is_dlg": false, "dist_mult": 1.0}
	return super._compute_camera_focus()


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.player.position
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var r := Rect2(d.get("rect", Rect2()))
		var center := r.get_center()
		if ppos.distance_to(center) <= 82.0:
			var label := str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 1.85)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
