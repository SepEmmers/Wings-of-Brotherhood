extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for the Walled City of Bruges (`bruges_city`).
## Extends HD2DRegionHost with praam barge riding & parabolic hop arcs, 18 living
## townsfolk, Father Anselm shadow-tailing w/ 3D raycasted vision cone, Catchpole &
## Arbalester skirmishes, St. Donatian acoustic bell waves, and 6-slot pooled lighting.

const DioramaBuilder := preload("res://scripts/hd2d/BrugesCityHD2DBuilder.gd")
const StageFX := preload("res://scripts/hd2d/HD2DCombatRopeFX.gd")
const BrugesCityMapDataScript := preload("res://scripts/regions/BrugesCityMapData.gd")
const BrugesCityBoatsScript := preload("res://scripts/regions/BrugesCityBoats.gd")

var _townsfolk_sprs: Array[Sprite3D] = []
var _quest_sprs: Dictionary = {}
var _anselm_stole_root: Node3D
var _anselm_cone_mi: MeshInstance3D
var _anselm_cone_mesh: ArrayMesh
var _dropped_note_spr: Sprite3D
var _enemy_sprs: Array[Sprite3D] = []
var _enemy_overlays: Array[Dictionary] = []
var _bolt_meshes: Array[MeshInstance3D] = []
var _spark_meshes: Array[MeshInstance3D] = []
var _bell_ring_meshes: Array[MeshInstance3D] = []
var _anselm_cone_cache: Dictionary = {"pos": Vector2.INF, "dir": Vector2.ZERO, "state": ""}


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 30.0
	default_dist = 23.0
	default_fov_deg = 40.0
	vista_pitch_deg = 34.0
	vista_dist = 42.0
	vista_fov_deg = 44.0
	min_dist = 10.0
	max_dist = 52.0
	boy_base_pixel_size = 0.048
	world_3d.name = "BrugesCityDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	if region != null and BrugesCityBoatsScript.is_hopping(region):
		var hs: Dictionary = region.get_meta("boat_hop_state", {})
		var dur: float = maxf(0.05, float(hs.get("duration", 0.26)))
		var t: float = clampf(float(hs.get("elapsed", 0.0)) / dur, 0.0, 1.0)
		var target_boat: int = int(hs.get("target_boat", -1))
		var start_pos: Vector2 = Vector2(hs.get("start_pos", p2d))
		var end_pos: Vector2 = Vector2(hs.get("end_pos", p2d))
		var start_y: float = DioramaBuilder.ground_y_at(start_pos)
		if start_y <= DioramaBuilder.WATER_Y + 0.05:
			start_y = DioramaBuilder.WATER_Y + 0.42
		var end_y: float = (DioramaBuilder.WATER_Y + 0.42) if target_boat >= 0 else DioramaBuilder.ground_y_at(end_pos)
		return lerpf(start_y, end_y, t) + sin(t * PI) * 0.65
	if region != null and BrugesCityBoatsScript.get_boarded_idx(region) >= 0:
		return DioramaBuilder.WATER_Y + 0.42
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _get_boy_carry_fallback_tex() -> String:
	return "prop_dropped_note.png"


func _on_create_dynamic_actors() -> void:
	_townsfolk_sprs.clear()
	for _i in range(18):
		var tspr := HD2DLib.make_sprite3d(assets.get_tex("npc_city_burgher_0.png"), "npc_city_burgher_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		tspr.visible = false
		world_3d.add_child(tspr)
		_townsfolk_sprs.append(tspr)

	_quest_sprs.clear()
	var qspecs := {
		"joris": "npc_city_burgher_0.png",
		"beatrijs": "npc_city_apothecary_0.png",
		"inquisitor": "npc_inquisitor.png",
		"anselm": "npc_city_monk_0.png",
	}
	for qk: String in qspecs.keys():
		var qtex: String = qspecs[qk]
		var qspr := HD2DLib.make_sprite3d(assets.get_tex(qtex), qtex, 0.048, true, 0.0, true, true, 0.34, 0.22)
		qspr.visible = false
		world_3d.add_child(qspr)
		_quest_sprs[qk] = qspr

	# Crimson & gold stole accent for Father Anselm
	_anselm_stole_root = Node3D.new()
	_anselm_stole_root.visible = false
	for sx: float in [-0.08, 0.08]:
		var stole_band := HD2DLib.make_color_box(Vector3(0.055, 0.36, 0.05), Color(0.76, 0.16, 0.18), 0.72)
		stole_band.position = Vector3(sx, 0.42, 0.12)
		stole_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_anselm_stole_root.add_child(stole_band)
		var trim := HD2DLib.make_color_box(Vector3(0.055, 0.05, 0.055), Color(0.94, 0.78, 0.32), 0.48, Color(0.94, 0.78, 0.32), 0.3)
		trim.position = Vector3(sx, 0.22, 0.12)
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_anselm_stole_root.add_child(trim)
	world_3d.add_child(_anselm_stole_root)

	var cone_slot := make_vision_cone_instance()
	_anselm_cone_mi = cone_slot["mi"]
	_anselm_cone_mesh = cone_slot["mesh"]

	_dropped_note_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_dropped_note.png", "prop_knot_clue.png"), "prop_dropped_note.png", 0.044, false, 0.65)
	_dropped_note_spr.visible = false
	world_3d.add_child(_dropped_note_spr)

	_enemy_sprs.clear()
	_enemy_overlays.clear()
	for _ei in range(6):
		var espr := HD2DLib.make_sprite3d(assets.get_tex("npc_church_hunter_0.png", "npc_church_hunter.png"), "npc_church_hunter_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		espr.visible = false
		world_3d.add_child(espr)
		_enemy_sprs.append(espr)
		_enemy_overlays.append(StageFX.create_enemy_overlay(world_3d))

	_bolt_meshes.clear()
	for _bi in range(8):
		var bmi := HD2DLib.make_color_box(Vector3(0.07, 0.07, 0.34), Color(0.98, 0.46, 0.28), 0.35, Color(0.98, 0.42, 0.24), 2.0)
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.visible = false
		world_3d.add_child(bmi)
		_bolt_meshes.append(bmi)

	_spark_meshes.clear()
	for _si in range(32):
		var smi := HD2DLib.make_color_box(Vector3(0.08, 0.08, 0.08), Color(1.0, 0.82, 0.36), 0.35, Color(1.0, 0.80, 0.34), 2.2)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		world_3d.add_child(smi)
		_spark_meshes.append(smi)

	_bell_ring_meshes.clear()
	for _ri in range(4):
		var rmi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.88
		tm.outer_radius = 1.00
		tm.rings = 24
		tm.ring_segments = 8
		rmi.mesh = tm
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(1.0, 0.88, 0.44, 0.65)
		rmi.material_override = rmat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmi.visible = false
		world_3d.add_child(rmi)
		_bell_ring_meshes.append(rmi)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	_sync_lighting_and_sky(t_now)
	_sync_boats(t_now)
	_sync_townsfolk(t_now)
	_sync_quest_actors(t_now)
	_sync_enemies_and_fx(t_now)


func _resolve_mood() -> String:
	var mode: String = str(region.ui.lighting_mode) if region.ui != null else "auto"
	if mode != "auto":
		return mode
	if bool(region.city_evening_time) or bool(region.priest_tail_active) or GameState.city_bounty_overheard:
		return "dusk"
	return "day"


func _sync_lighting_and_sky(t_now: float) -> void:
	var mood := _resolve_mood()
	var env_pack: Dictionary = _handles.get("env_pack", {})
	var sky_mat: ProceduralSkyMaterial = env_pack.get("sky_mat")
	var sun: DirectionalLight3D = env_pack.get("sun")
	var env: Environment = env_pack.get("env")

	var lantern_gain := 0.55
	if not env_pack.is_empty():
		var sky_top := Color(0.20, 0.34, 0.56)
		var sky_hor := Color(0.56, 0.62, 0.70)
		var sun_e := 1.05
		var sun_col := Color(1.0, 0.94, 0.84)
		match mood:
			"night":
				sky_top = Color(0.04, 0.07, 0.16)
				sky_hor = Color(0.14, 0.19, 0.30)
				sun_e = 0.50
				sun_col = Color(0.68, 0.80, 1.0)
				lantern_gain = 1.25
			"dawn":
				sky_top = Color(0.08, 0.13, 0.24)
				sky_hor = Color(0.32, 0.36, 0.46)
				sun_e = 0.72
				sun_col = Color(0.88, 0.86, 0.90)
				lantern_gain = 1.10
			"dusk":
				sky_top = Color(0.12, 0.13, 0.26)
				sky_hor = Color(0.46, 0.29, 0.26)
				sun_e = 0.74
				sun_col = Color(1.0, 0.76, 0.54)
				lantern_gain = 1.15
			_:
				lantern_gain = 0.45
		HD2DLib.apply_environment_mood(env_pack, sky_top, sky_hor, sky_hor.darkened(0.18), sun_e, sun_col)

	var candidates: Array = []
	var lspecs: Array = _handles.get("lantern_specs", [])
	for ld: Dictionary in lspecs:
		var bulb: MeshInstance3D = ld.get("bulb")
		if bulb != null:
			bulb.visible = lantern_gain > 0.35
		candidates.append({
			"pos": ld["pos"],
			"color": ld["color"],
			"energy": float(ld["energy"]) * lantern_gain,
			"range": float(ld["range"]),
			"attenuation": float(ld["attenuation"]),
			"flicker_phase": float(ld["flicker_phase"]),
			"flicker_amp": float(ld["flicker_amp"]),
		})

	if _handles.has("oven_glow_pos"):
		candidates.append({
			"pos": _handles["oven_glow_pos"],
			"color": Color(1.0, 0.48, 0.14),
			"energy": 3.0 * maxf(0.75, lantern_gain),
			"range": 11.0,
			"attenuation": 1.45,
			"flicker_phase": 0.9,
			"flicker_amp": 0.12,
			"priority_bias": 1.6,
		})

	if bool(region.priest_tail_active):
		candidates.append({
			"pos": _to_3d(Vector2(region.priest_pos), 1.35),
			"color": Color(1.0, 0.78, 0.36),
			"energy": 2.4,
			"range": 9.5,
			"attenuation": 1.5,
			"flicker_phase": 2.1,
			"flicker_amp": 0.08,
			"priority_bias": 2.5,
		})

	sync_pooled_lights(candidates, _cam_focus, t_now, 46.0, 2 if mood == "day" else -1)


func _sync_boats(t_now: float) -> void:
	var barge_nodes: Array = _handles.get("barge_nodes", [])
	var boats: Array = BrugesCityBoatsScript.get_boats(region)
	for i in range(mini(barge_nodes.size(), boats.size())):
		var bn: Node3D = barge_nodes[i]
		var bt: Dictionary = boats[i]
		var r: Rect2 = bt["rect"]
		var is_horiz: bool = bool(bt.get("horiz", r.size.x > r.size.y))
		var ph: float = float(bt.get("bob_phase", bt.get("phase", 0.0)))
		var bob_y: float = sin(t_now * 2.1 + ph) * 0.025
		bn.position = DioramaBuilder.to_3d(r.get_center(), DioramaBuilder.WATER_Y + 0.08 + bob_y)
		bn.rotation.y = PI * 0.5 if is_horiz else 0.0
		bn.rotation.x = cos(t_now * 1.25 + ph) * 0.010
		bn.rotation.z = sin(t_now * 1.5 + ph) * 0.020


func _sync_townsfolk(t_now: float) -> void:
	var states: Array = region.townsfolk_states
	var max_d: float = 56.0 if wide_vista else 34.0
	var max_d_sq: float = max_d * max_d
	for i in range(_townsfolk_sprs.size()):
		var spr: Sprite3D = _townsfolk_sprs[i]
		if i >= states.size():
			spr.visible = false
			continue
		var tf: Dictionary = states[i]
		var tpos: Vector2 = region.get_npc_yield_pos(String(tf["id"]), Vector2(tf["pos"]), 34.0, 13.0)
		var p3: Vector3 = _to_3d(tpos, DioramaBuilder.ground_y_at(tpos))
		if p3.distance_squared_to(_cam_focus) > max_d_sq:
			spr.visible = false
			continue
		var moving: bool = bool(tf.get("moving", false))
		var phase: float = float(tf.get("phase", 0.0))
		var anim_f: int = (int(t_now * 6.5) % 2) if moving else (int(t_now * 2.1 + phase) % 2)
		var dir2: Vector2 = Vector2(tf.get("dir", Vector2.DOWN))
		var view_face: Vector2 = dir2.rotated(_cam_yaw_cur)
		var tname := "%s_%d.png" % [String(tf["tex"]), anim_f]
		spr.visible = true
		spr.flip_h = view_face.x < -0.1
		spr.position = p3
		HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(tname, "%s_0.png" % String(tf["tex"])), tname)


func _sync_quest_actors(t_now: float) -> void:
	var f2: int = int(t_now * 2.4) % 2
	var max_d: float = 56.0 if wide_vista else 34.0
	var max_d_sq: float = max_d * max_d

	var jpos: Vector2 = region.get_npc_yield_pos("city_joris", region.NPC_JORIS_POS, 34.0, 12.0)
	var jspr: Sprite3D = _quest_sprs.get("joris")
	if jspr != null:
		var j3: Vector3 = _to_3d(jpos, DioramaBuilder.ground_y_at(jpos))
		jspr.visible = j3.distance_squared_to(_cam_focus) <= max_d_sq
		if jspr.visible:
			jspr.position = j3
			var jtex := "npc_city_burgher_%d.png" % f2
			HD2DLib.apply_sprite3d_frame(jspr, assets.get_tex(jtex), jtex)

	var bpos: Vector2 = region.get_npc_yield_pos("city_beatrijs", region.NPC_BEATRIJS_POS, 34.0, 12.0)
	var bspr: Sprite3D = _quest_sprs.get("beatrijs")
	if bspr != null:
		var b3: Vector3 = _to_3d(bpos, DioramaBuilder.ground_y_at(bpos))
		bspr.visible = b3.distance_squared_to(_cam_focus) <= max_d_sq
		if bspr.visible:
			bspr.position = b3
			var btex := "npc_city_apothecary_%d.png" % f2
			HD2DLib.apply_sprite3d_frame(bspr, assets.get_tex(btex), btex)

	if _dropped_note_spr != null:
		var show_note: bool = GameState.city_watergate_skirmish_won and not GameState.city_clue_counting_house
		_dropped_note_spr.visible = show_note
		if show_note:
			_dropped_note_spr.position = _to_3d(region.DROPPED_NOTE_POS, DioramaBuilder.ground_y_at(region.DROPPED_NOTE_POS) + 0.06 + sin(t_now * 4.2) * 0.03)

	var ispr: Sprite3D = _quest_sprs.get("inquisitor")
	if ispr != null:
		var inq3: Vector3 = _to_3d(region.INQUISITOR_POS, DioramaBuilder.ground_y_at(region.INQUISITOR_POS))
		var show_inq: bool = (bool(region.priest_tail_active) or GameState.city_bounty_overheard) and inq3.distance_squared_to(_cam_focus) <= max_d_sq
		ispr.visible = show_inq
		if show_inq:
			ispr.position = inq3

	var aspr: Sprite3D = _quest_sprs.get("anselm")
	var priest_vis: bool = bool(region.priest_tail_active)
	if aspr != null:
		aspr.visible = priest_vis
		if _anselm_stole_root != null:
			_anselm_stole_root.visible = priest_vis
		if _anselm_cone_mi != null:
			_anselm_cone_mi.visible = false
		if priest_vis:
			var ppos: Vector2 = Vector2(region.priest_pos)
			var st: String = String(region.priest_state)
			var face_dir: Vector2 = Vector2(region.priest_look_dir if st != "walk" else region.priest_dir).normalized()
			var view_face: Vector2 = face_dir.rotated(_cam_yaw_cur)
			var atex := "npc_city_monk_%d.png" % f2
			var p3 := _to_3d(ppos, DioramaBuilder.ground_y_at(ppos))
			aspr.position = p3
			aspr.flip_h = view_face.x < -0.1
			HD2DLib.apply_sprite3d_frame(aspr, assets.get_tex(atex), atex)
			if _anselm_stole_root != null:
				_anselm_stole_root.position = p3
				_anselm_stole_root.rotation.y = _cam_yaw_cur

			if _anselm_cone_mi != null and _anselm_cone_mesh != null and (st == "warn" or st == "glance"):
				_anselm_cone_mi.visible = true
				var look_dir: Vector2 = Vector2(region.priest_base_look_dir if st == "warn" else region.priest_look_dir).normalized()
				var need_rebuild: bool = (
					String(_anselm_cone_cache["state"]) != st
					or Vector2(_anselm_cone_cache["pos"]).distance_squared_to(ppos) > 0.25
					or Vector2(_anselm_cone_cache["dir"]).distance_squared_to(look_dir) > 0.0004
				)
				if need_rebuild:
					_anselm_cone_cache["state"] = st
					_anselm_cone_cache["pos"] = ppos
					_anselm_cone_cache["dir"] = look_dir
					var eye_o := ppos + Vector2(0.0, -8.0)
					var half_fov := deg_to_rad(46.0)
					var cone_col := Color(0.98, 0.80, 0.24, 0.45) if st == "warn" else Color(0.98, 0.24, 0.20, 0.58)
					build_vision_cone_mesh(_anselm_cone_mesh, eye_o, look_dir, 270.0, half_fov, region.sight_blockers, cone_col, 0.10, 14)


func _sync_enemies_and_fx(t_now: float) -> void:
	var anim_f: int = int(t_now * 4.0) % 2
	var e_list: Array = region.enemies
	var ei := 0
	for e: Dictionary in e_list:
		if int(e["hp"]) <= 0 or ei >= _enemy_sprs.size():
			continue
		var slot_idx := ei
		var spr: Sprite3D = _enemy_sprs[slot_idx]
		ei += 1
		var ep: Vector2 = Vector2(e["pos"])
		var edir: Vector2 = Vector2(e["dir"]).normalized()
		var view_face: Vector2 = edir.rotated(_cam_yaw_cur)
		var gtex := "npc_church_hunter_%d.png" % anim_f
		var hurt_t: float = float(e.get("hurt_flash", 0.0))
		var stun_t: float = float(e["stun"])
		spr.visible = true
		spr.flip_h = view_face.x < -0.1
		var ep3 := _to_3d(ep, DioramaBuilder.ground_y_at(ep))
		spr.position = ep3
		spr.modulate = Color(1.0, 0.45, 0.45) if hurt_t > 0.0 else (Color(0.84, 0.82, 0.96) if stun_t > 0.0 else Color.WHITE)
		HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(gtex, "npc_church_hunter.png"), gtex)
		StageFX.sync_enemy_overlay(_enemy_overlays[slot_idx], e, spr, ep3, edir, t_now, _cam_yaw_cur)
	for rem_i in range(ei, _enemy_sprs.size()):
		_enemy_sprs[rem_i].visible = false
		if rem_i < _enemy_overlays.size():
			(_enemy_overlays[rem_i]["root"] as Node3D).visible = false

	var bolts: Array = region.enemy_bolts
	for bi in range(_bolt_meshes.size()):
		var bmi: MeshInstance3D = _bolt_meshes[bi]
		if bi >= bolts.size():
			bmi.visible = false
			continue
		var bt: Dictionary = bolts[bi]
		var bp: Vector2 = Vector2(bt["pos"])
		var bd: Vector2 = Vector2(bt["dir"]).normalized()
		bmi.visible = true
		bmi.position = _to_3d(bp, DioramaBuilder.ground_y_at(bp) + 0.65)
		var bdir3 := Vector3(bd.x, 0.0, bd.y).normalized()
		if bdir3.length_squared() > 0.01:
			bmi.look_at(bmi.position + bdir3, Vector3.UP)

	var sparks: Array = region.combat_sparks
	for si in range(_spark_meshes.size()):
		var smi: MeshInstance3D = _spark_meshes[si]
		if si >= sparks.size():
			smi.visible = false
			continue
		var sp: Dictionary = sparks[si]
		var sp_p: Vector2 = Vector2(sp["pos"])
		var frac: float = clampf(float(sp["t"]) / maxf(0.01, float(sp["max_t"])), 0.0, 1.0)
		smi.visible = true
		smi.position = _to_3d(sp_p, DioramaBuilder.ground_y_at(sp_p) + 0.45 + (1.0 - frac) * 0.35)
		smi.scale = Vector3.ONE * (0.5 + frac * 0.7)

	var rings: Array = region.bell_wave_rings
	var r_idx := 0
	for br: Dictionary in rings:
		if r_idx >= _bell_ring_meshes.size():
			break
		var age: float = float(br.get("age", 0.0))
		if age < 0.0:
			continue
		var max_a: float = maxf(0.1, float(br.get("max_age", 2.4)))
		var frac: float = clampf(age / max_a, 0.0, 1.0)
		var bpos_w: Vector2 = Vector2(br.get("pos", Vector2.ZERO))
		var rmi: MeshInstance3D = _bell_ring_meshes[r_idx]
		r_idx += 1
		rmi.visible = true
		rmi.position = _to_3d(bpos_w, 6.2)
		var rad_m: float = (16.0 + frac * 220.0) / px_per_m
		rmi.scale = Vector3(rad_m, 0.25, rad_m)
		if rmi.material_override is StandardMaterial3D:
			(rmi.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.88, 0.44, (1.0 - frac) * 0.72)
	for rem_r in range(r_idx, _bell_ring_meshes.size()):
		_bell_ring_meshes[rem_r].visible = false


func _compute_camera_focus() -> Dictionary:
	if region != null and float(region.city_cam_focus_t) > 0.0 and region.player != null:
		var pan_w := sin(clampf(float(region.city_cam_focus_t) / 1.35, 0.0, 1.0) * PI) * 0.62
		var focus2: Vector2 = region.get_player_local_pos().lerp(Vector2(region.city_cam_focus_pos), pan_w)
		return {"pos2": focus2, "focus_y": _ground_y_at(focus2) + 0.85, "is_dlg": false}
	return super._compute_camera_focus()


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.get_player_local_pos()
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var r: Rect2 = Rect2(d.get("rect", Rect2()))
		var center := r.get_center()
		if ppos.distance_to(center) <= 82.0:
			var label := str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 1.95)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
