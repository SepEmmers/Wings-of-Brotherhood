extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Captain Anna's Sanctuary Council Hall (`anna_ch1_sanctuary`).
## Centers camera focus on playable Captain Anna, mirrors Anna, Kestrel, Hendrick,
## Matthijs, and Virelai as grounded 3D Sprite3Ds with contact shadows, and drives
## 6-slot pooled hearth & brazier lighting.

const DioramaBuilder := preload("res://scripts/hd2d/AnnaSanctuaryCh1HD2DBuilder.gd")

var _anna_spr: Sprite3D
var _kestrel_spr: Sprite3D
var _hendrick_spr: Sprite3D
var _matthijs_spr: Sprite3D
var _virelai_spr: Sprite3D


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 38.0
	default_dist = 13.5
	default_fov_deg = 36.0
	vista_pitch_deg = 40.0
	vista_dist = 18.0
	min_dist = 6.5
	max_dist = 20.0
	world_3d.name = "AnnaSanctuaryCh1Diorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func on_region_enter(opts: Dictionary = {}) -> void:
	if has_method("set_interior_room_bounds"):
		var b2d: Rect2 = DioramaBuilder.HALL_BOUNDS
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
	_anna_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_anna_0.png", "npc_anna.png"), "npc_anna_0.png", 0.052, true, 0.0, true, true, 0.34, 0.22)
	world_3d.add_child(_anna_spr)

	_kestrel_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_greyling_0.png", "dragon_greyling.png"), "dragon_greyling_0.png", 0.050, true, 0.0, true, true, 0.34, 0.22)
	world_3d.add_child(_kestrel_spr)

	_hendrick_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_hendrick_0.png", "npc_hendrick.png"), "npc_hendrick_0.png", 0.052, true, 0.0, true, true, 0.34, 0.22)
	world_3d.add_child(_hendrick_spr)

	_matthijs_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_matthijs_0.png", "npc_matthijs.png"), "npc_matthijs_0.png", 0.052, true, 0.0, true, true, 0.34, 0.22)
	world_3d.add_child(_matthijs_spr)

	_virelai_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_anna_0.png", "dragon_anna.png"), "dragon_anna_0.png", 0.072, true, 0.0, true, true, 0.95, 0.55)
	world_3d.add_child(_virelai_spr)


func _compute_camera_focus() -> Dictionary:
	var apos: Vector2 = Vector2(region.anna_pos) if region != null else Vector2(460.0, 470.0)
	var focus2: Vector2 = apos
	var is_dlg: bool = region != null and region.ui != null and region.ui.dialogue_active and not region.ui.cutscene_active
	if is_dlg and region.last_interacted_pos is Vector2:
		var ipos: Vector2 = region.last_interacted_pos
		if ipos.is_finite() and ipos.distance_to(apos) <= 190.0:
			focus2 = apos.lerp(ipos, 0.45)
	return {"pos2": focus2, "focus_y": 0.85, "is_dlg": is_dlg}


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_actors(t_now)
	_sync_lights(t_now)


func _sync_actors(t_now: float) -> void:
	if _anna_spr != null:
		var a_frame := "npc_anna_%d.png" % (int(t_now * 3.0) % 2)
		HD2DLib.apply_sprite3d_frame(_anna_spr, assets.get_tex(a_frame, "npc_anna.png"), a_frame)
		_anna_spr.position = _to_3d(Vector2(region.anna_pos))
		var view_face: Vector2 = Vector2(region.anna_facing).rotated(_cam_yaw_cur)
		_anna_spr.flip_h = view_face.x < -0.1

	if _kestrel_spr != null:
		var k_frame := "dragon_greyling_%d.png" % (int(t_now * 4.0) % 2)
		HD2DLib.apply_sprite3d_frame(_kestrel_spr, assets.get_tex(k_frame, "dragon_greyling.png"), k_frame)
		_kestrel_spr.position = _to_3d(region.KESTREL_POS)

	if _hendrick_spr != null:
		var show_h: bool = not GameState.anna_ch1_council_done
		_hendrick_spr.visible = show_h
		if show_h:
			var h_frame := "npc_hendrick_%d.png" % (int(t_now * 2.0) % 2)
			HD2DLib.apply_sprite3d_frame(_hendrick_spr, assets.get_tex(h_frame, "npc_hendrick.png"), h_frame)
			_hendrick_spr.position = _to_3d(region.HENDRICK_POS)

	if _matthijs_spr != null:
		var m_frame := "npc_matthijs_%d.png" % (int(t_now * 2.2 + 1.0) % 2)
		HD2DLib.apply_sprite3d_frame(_matthijs_spr, assets.get_tex(m_frame, "npc_matthijs.png"), m_frame)
		_matthijs_spr.position = _to_3d(region.MATTHIJS_POS)
		_matthijs_spr.flip_h = Vector2.LEFT.rotated(_cam_yaw_cur).x < -0.1

	if _virelai_spr != null:
		var v_frame := "dragon_anna_%d.png" % (int(t_now * 3.8) % 2)
		HD2DLib.apply_sprite3d_frame(_virelai_spr, assets.get_tex(v_frame, "dragon_anna.png"), v_frame)
		_virelai_spr.position = _to_3d(region.VIRELAI_POS)


func _sync_lights(t_now: float) -> void:
	var candidates: Array = [
		{
			"pos": _to_3d(Vector2(608.0, 391.0), 1.15),
			"color": Color(1.0, 0.78, 0.38),
			"energy": 3.0,
			"range": 10.5,
			"attenuation": 1.4,
			"flicker_phase": 0.4,
			"flicker_amp": 0.10,
			"priority_bias": 3.0,
		},
	]
	for i in range(DioramaBuilder.BRAZIER_POSITIONS.size()):
		var bp: Vector2 = DioramaBuilder.BRAZIER_POSITIONS[i]
		candidates.append({
			"pos": _to_3d(bp, 1.25),
			"color": Color(1.0, 0.72, 0.34),
			"energy": 2.4,
			"range": 9.0,
			"attenuation": 1.45,
			"flicker_phase": float(i) * 1.6,
			"flicker_amp": 0.09,
		})
	sync_pooled_lights(candidates, _cam_focus, t_now, 28.0)
