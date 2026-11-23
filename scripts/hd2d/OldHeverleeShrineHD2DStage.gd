extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for First Golden Dragon Shrine (`old_heverlee_shrine`).
## Syncs Keystone Boulder, Weight Plate, Serpent Vent, smoothly lifting Iron Gates,
## Twin Braziers, Sanctum Key relic, East Escape Stairs, spark FX, and 6-slot lights.

const DioramaBuilder := preload("res://scripts/hd2d/OldHeverleeShrineHD2DBuilder.gd")
const MapData := preload("res://scripts/regions/OldHeverleeShrineMapData.gd")

const MAX_SPARK_SLOTS := 32

var _spark_pool: Array[MeshInstance3D] = []
var _gate1_lift: float = 0.0
var _gate2_lift: float = 0.0


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 36.0
	default_dist = 17.5
	default_fov_deg = 38.0
	vista_pitch_deg = 40.0
	vista_dist = 28.0
	vista_fov_deg = 42.0
	max_dist = 36.0
	boy_base_pixel_size = 0.056
	world_3d.name = "OldHeverleeShrineDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_spark_pool.clear()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.11, 0.11, 0.11)
	for _si in range(MAX_SPARK_SLOTS):
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color.WHITE
		var smi := MeshInstance3D.new()
		smi.mesh = smesh
		smi.material_override = smat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		world_3d.add_child(smi)
		_spark_pool.append(smi)


func on_region_enter(opts: Dictionary = {}) -> void:
	_gate1_lift = 1.0 if GameState.shrine_gate1_open else 0.0
	_gate2_lift = 1.0 if GameState.shrine_gate2_open else 0.0
	super.on_region_enter(opts)


func _on_sync_stage(delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_puzzle_props(delta, t_now)
	_sync_sparks()
	_sync_lights(t_now)


func _sync_puzzle_props(delta: float, t_now: float) -> void:
	var boulder_spr = _handles.get("boulder_spr")
	if boulder_spr is Sprite3D:
		(boulder_spr as Sprite3D).position = _to_3d(Vector2(region.boulder_pos), 0.0)

	var plate_spr = _handles.get("plate_spr")
	if plate_spr is Sprite3D:
		var ptex := "prop_weight_plate_down.png" if bool(region.plate_pressed) else "prop_weight_plate_up.png"
		var ps := plate_spr as Sprite3D
		HD2DLib.apply_sprite3d_frame(ps, assets.get_tex(ptex), ptex, 0.0, false)
		ps.offset = Vector2.ZERO

	var vent_spr = _handles.get("vent_spr")
	if vent_spr is Sprite3D:
		var vs := vent_spr as Sprite3D
		vs.modulate = Color.WHITE if (bool(region.plate_pressed) or GameState.shrine_gate1_open) else Color(0.62, 0.62, 0.68)

	_gate1_lift = move_toward(_gate1_lift, 1.0 if GameState.shrine_gate1_open else 0.0, delta * 2.4)
	_gate2_lift = move_toward(_gate2_lift, 1.0 if GameState.shrine_gate2_open else 0.0, delta * 2.4)
	var g1 = _handles.get("gate1_mesh")
	if g1 is MeshInstance3D:
		var gm1 := g1 as MeshInstance3D
		gm1.position.y = float(_handles.get("gate1_closed_y", 1.125)) + _gate1_lift * 2.15
	var g2 = _handles.get("gate2_mesh")
	if g2 is MeshInstance3D:
		var gm2 := g2 as MeshInstance3D
		gm2.position.y = float(_handles.get("gate2_closed_y", 1.125)) + _gate2_lift * 2.15

	var sw_lit := bool(region.sconce_w_lit)
	var sw_spr = _handles.get("sconce_w_spr")
	if sw_spr is Sprite3D:
		var t_w := "prop_shrine_sconce_on.png" if sw_lit else "prop_shrine_sconce_off.png"
		HD2DLib.apply_sprite3d_frame(sw_spr as Sprite3D, assets.get_tex(t_w), t_w, 0.65 if sw_lit else 0.0)
	var sw_halo = _handles.get("sconce_w_halo")
	if sw_halo is MeshInstance3D:
		(sw_halo as MeshInstance3D).visible = sw_lit

	var se_lit := bool(region.sconce_e_lit)
	var se_spr = _handles.get("sconce_e_spr")
	if se_spr is Sprite3D:
		var t_e := "prop_shrine_sconce_on.png" if se_lit else "prop_shrine_sconce_off.png"
		HD2DLib.apply_sprite3d_frame(se_spr as Sprite3D, assets.get_tex(t_e), t_e, 0.65 if se_lit else 0.0)
	var se_halo = _handles.get("sconce_e_halo")
	if se_halo is MeshInstance3D:
		(se_halo as MeshInstance3D).visible = se_lit

	var key_vis := not GameState.boy_heverlee_relic_found
	var key_spr = _handles.get("key_spr")
	if key_spr is Sprite3D:
		var ks := key_spr as Sprite3D
		ks.visible = key_vis
		if key_vis:
			ks.position = _to_3d(MapData.PEDESTAL_POS, 1.15 + sin(t_now * 3.8) * 0.08)
	var key_halo = _handles.get("key_halo")
	if key_halo is MeshInstance3D:
		var kh := key_halo as MeshInstance3D
		kh.visible = key_vis
		if key_vis:
			kh.position = _to_3d(MapData.PEDESTAL_POS, 1.25 + sin(t_now * 3.8) * 0.08)

	var east_stairs = _handles.get("east_stairs_spr")
	if east_stairs is Sprite3D:
		(east_stairs as Sprite3D).visible = GameState.boy_heverlee_relic_found


func _sync_sparks() -> void:
	var sparks: Array = region.fx_sparks
	for si in range(_spark_pool.size()):
		var smi := _spark_pool[si]
		if si < sparks.size():
			var sp: Dictionary = sparks[si]
			var c: Color = sp.get("col", Color.WHITE)
			var a := clampf(float(sp.get("life", 0.0)) / maxf(0.01, float(sp.get("max_life", 0.55))), 0.0, 1.0)
			var p2 := Vector2(sp.get("pos", Vector2.ZERO))
			smi.visible = true
			smi.position = _to_3d(p2, 0.35)
			smi.scale = Vector3.ONE * clampf(float(sp.get("sz", 2.5)) * 0.35 * a, 0.2, 1.5)
			var mat := smi.material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color = Color(c.r, c.g, c.b, a)
		else:
			smi.visible = false


func _sync_lights(t_now: float) -> void:
	var candidates: Array = [
		{
			"pos": _to_3d(MapData.RELIEF_POS, 1.15),
			"color": Color(1.0, 0.80, 0.38),
			"energy": 2.2,
			"range": 9.0,
			"attenuation": 1.45,
			"flicker_phase": 0.6,
			"flicker_amp": 0.05,
		},
		{
			"pos": _to_3d(MapData.PLATE_POS, 1.0),
			"color": Color(0.95, 0.82, 0.42),
			"energy": 1.85,
			"range": 8.0,
			"attenuation": 1.5,
			"flicker_phase": -1.0,
		},
		{
			"pos": _to_3d(MapData.PEDESTAL_POS, 1.35),
			"color": Color(1.0, 0.86, 0.36),
			"energy": 2.6 if not GameState.boy_heverlee_relic_found else 1.6,
			"range": 9.5,
			"attenuation": 1.4,
			"flicker_phase": 2.2,
			"flicker_amp": 0.06,
			"priority_bias": 1.4,
		},
	]
	if bool(region.sconce_w_lit):
		candidates.append({
			"pos": _to_3d(MapData.SCONCE_W_POS, 1.05),
			"color": Color(1.0, 0.76, 0.30),
			"energy": 2.8,
			"range": 9.5,
			"attenuation": 1.4,
			"flicker_phase": 1.1,
			"flicker_amp": 0.10,
			"priority_bias": 2.0,
		})
	if bool(region.sconce_e_lit):
		candidates.append({
			"pos": _to_3d(MapData.SCONCE_E_POS, 1.05),
			"color": Color(1.0, 0.76, 0.30),
			"energy": 2.8,
			"range": 9.5,
			"attenuation": 1.4,
			"flicker_phase": 2.7,
			"flicker_amp": 0.10,
			"priority_bias": 2.0,
		})
	sync_pooled_lights(candidates, _cam_focus, t_now, 42.0)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.player.position
	if not blocked and not GameState.shrine_gate1_open and ppos.distance_to(region.boulder_pos) <= 46.0:
		var push_k := GameState.get_action_key_label("rope_action")
		var sp_b = _project_world_pt(region.boulder_pos, 1.75)
		if sp_b is Vector2:
			assets.draw_interact_bubble(canvas, sp_b, "[%s] Push Stone Cube" % push_k, font)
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
