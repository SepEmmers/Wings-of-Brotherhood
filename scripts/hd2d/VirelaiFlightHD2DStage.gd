extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Virelai Flight (`flight`).
## Extends HD2DRegionHost with high-altitude Virelai + Boy rider sync, 3D golden
## thermal updraft TorusMesh rings, cliff-top ballista wagons + red aim beams,
## flying wild dragons, translucent 3D cloud clusters, bolts/venom beams, and
## Sortie 2 Black Dragon ambush + falling Boy cutscene.

const DioramaBuilder := preload("res://scripts/hd2d/VirelaiFlightHD2DBuilder.gd")

const FLIGHT_Y := DioramaBuilder.FLIGHT_Y
const MAX_WAGONS := 6
const MAX_RINGS := 8
const MAX_WILD_DRAGONS := 4
const MAX_CLOUDS := 10
const MAX_BOLTS := 24
const MAX_BEAMS := 4
const MAX_PUFFS := 20

var _virelai_spr: Sprite3D
var _boy_rider_spr: Sprite3D
var _blk_spr: Sprite3D
var _boy_fall_spr: Sprite3D
var _strap_warn_ring: MeshInstance3D

var _wagon_slots: Array[Dictionary] = []
var _ring_slots: Array[MeshInstance3D] = []
var _wild_slots: Array[Dictionary] = []
var _cloud_slots: Array[Node3D] = []
var _pbolt_slots: Array[Sprite3D] = []
var _ebolt_slots: Array[Sprite3D] = []
var _beam_slots: Array[MeshInstance3D] = []
var _puff_slots: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 34.0
	default_dist = 23.0
	default_fov_deg = 40.0
	vista_pitch_deg = 38.0
	vista_dist = 38.0
	vista_fov_deg = 44.0
	max_dist = 52.0
	world_3d.name = "VirelaiFlightDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _compute_camera_focus() -> Dictionary:
	if region == null:
		return {"pos2": Vector2(1200, 800), "focus_y": FLIGHT_Y, "is_dlg": false, "dist_mult": 1.0}
	var focus2: Vector2 = Vector2(region.dragon_pos)
	var fy: float = FLIGHT_Y
	if bool(region.attack_cutscene_active):
		if bool(region.boy_fall_active) and int(region.attack_stage) >= 2:
			focus2 = Vector2(region.boy_fall_pos)
			fy = maxf(0.4, FLIGHT_Y - float(region.attack_t) * 0.9)
		elif bool(region.blk_visible) and int(region.attack_stage) == 1:
			focus2 = Vector2(region.dragon_pos).lerp(Vector2(region.blk_pos), 0.30)
	return {"pos2": focus2, "focus_y": fy, "is_dlg": false, "dist_mult": 1.0}


func _on_create_dynamic_actors() -> void:
	_virelai_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_anna_0.png"), "dragon_anna_0.png", 0.072, false, 0.0, true, false)
	world_3d.add_child(_virelai_spr)

	_boy_rider_spr = HD2DLib.make_sprite3d(assets.get_tex("boy_saddle_0.png", "boy_down_0.png"), "boy_saddle_0.png", 0.044, false, 0.0, true, false)
	world_3d.add_child(_boy_rider_spr)

	_blk_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_black_fly_0.png"), "dragon_black_fly_0.png", 0.080, false, 0.0, true, false)
	_blk_spr.visible = false
	world_3d.add_child(_blk_spr)

	_boy_fall_spr = HD2DLib.make_sprite3d(assets.get_tex("boy_roll.png", "boy_down_0.png"), "boy_roll.png", 0.046, false, 0.0, true, false)
	_boy_fall_spr.visible = false
	world_3d.add_child(_boy_fall_spr)

	_strap_warn_ring = _make_torus(0.95, 1.08, Color(0.98, 0.34, 0.24, 0.85), Color(1.0, 0.42, 0.24), 1.8)
	_strap_warn_ring.visible = false
	world_3d.add_child(_strap_warn_ring)

	_ring_slots.clear()
	for _i in range(MAX_RINGS):
		var ring := _make_torus(1.05, 1.32, Color(1.0, 0.86, 0.34, 0.90), Color(1.0, 0.78, 0.28), 2.2)
		ring.visible = false
		world_3d.add_child(ring)
		_ring_slots.append(ring)

	_wagon_slots.clear()
	for _i in range(MAX_WAGONS):
		var w_spr := HD2DLib.make_sprite3d(assets.get_tex("prop_ballista_wagon.png"), "prop_ballista_wagon.png", 0.056, true, 0.0, true, true, 0.55, 0.38)
		w_spr.visible = false
		world_3d.add_child(w_spr)

		var beam := HD2DLib.make_color_box(Vector3(0.07, 0.07, 1.0), Color(0.98, 0.26, 0.20, 0.85), 0.3, Color(1.0, 0.25, 0.18), 2.4)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.visible = false
		world_3d.add_child(beam)
		_wagon_slots.append({"spr": w_spr, "beam": beam})

	_wild_slots.clear()
	for _i in range(MAX_WILD_DRAGONS):
		var d_spr := HD2DLib.make_sprite3d(assets.get_tex("dragon_reaper_0.png"), "dragon_reaper_0.png", 0.064, false, 0.0, true, false)
		d_spr.visible = false
		world_3d.add_child(d_spr)

		var net_spr := HD2DLib.make_sprite3d(assets.get_tex("prop_sky_net.png"), "prop_sky_net.png", 0.058, false, 0.0, true, false)
		net_spr.visible = false
		world_3d.add_child(net_spr)
		_wild_slots.append({"dragon": d_spr, "net": net_spr})

	_cloud_slots.clear()
	for _i in range(MAX_CLOUDS):
		var c_node := _make_cloud_cluster()
		c_node.visible = false
		world_3d.add_child(c_node)
		_cloud_slots.append(c_node)

	_pbolt_slots.clear()
	_ebolt_slots.clear()
	for _i in range(MAX_BOLTS):
		var pb := HD2DLib.make_sprite3d(assets.get_tex("prop_crossbow_bolt.png"), "prop_crossbow_bolt.png", 0.052, false, 1.1, false)
		pb.visible = false
		world_3d.add_child(pb)
		_pbolt_slots.append(pb)

		var eb := HD2DLib.make_sprite3d(assets.get_tex("prop_hunter_bolt.png"), "prop_hunter_bolt.png", 0.056, false, 1.2, false)
		eb.visible = false
		world_3d.add_child(eb)
		_ebolt_slots.append(eb)

	_beam_slots.clear()
	for _i in range(MAX_BEAMS):
		var bm := HD2DLib.make_color_box(Vector3(0.18, 0.18, 1.0), Color(0.45, 0.98, 0.40), 0.2, Color(0.42, 0.96, 0.36), 2.8)
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bm.visible = false
		world_3d.add_child(bm)
		_beam_slots.append(bm)

	_puff_slots.clear()
	for _i in range(MAX_PUFFS):
		var pf := _make_puff_sphere()
		pf.visible = false
		world_3d.add_child(pf)
		_puff_slots.append(pf)


func _make_torus(inner_r: float, outer_r: float, albedo: Color, emit_col: Color, emit_energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = 24
	tm.ring_segments = 12
	mi.mesh = tm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emit_col
	mat.emission_energy_multiplier = emit_energy
	mi.material_override = mat
	return mi


func _make_cloud_cluster() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.92, 0.95, 1.0, 0.56)
	mat.roughness = 0.95
	var offsets := [
		{"p": Vector3(0.0, 0.0, 0.0), "r": 1.35},
		{"p": Vector3(-1.15, -0.15, 0.25), "r": 1.05},
		{"p": Vector3(1.18, -0.10, -0.20), "r": 1.10},
		{"p": Vector3(0.15, 0.42, 0.15), "r": 0.95},
	]
	for od: Dictionary in offsets:
		var sm := SphereMesh.new()
		sm.radius = float(od["r"])
		sm.height = float(od["r"]) * 1.15
		sm.radial_segments = 14
		sm.rings = 8
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.position = Vector3(od["p"])
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


func _make_puff_sphere() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 12
	sm.rings = 8
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.98, 0.72, 0.32, 0.65)
	mi.material_override = mat
	return mi


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_sky_and_lighting(t_now)
	_sync_virelai_and_cutscene(t_now)
	_sync_updrafts(t_now)
	_sync_wagons(t_now)
	_sync_wild_dragons(t_now)
	_sync_clouds()
	_sync_projectiles_and_fx()


func _sync_sky_and_lighting(t_now: float) -> void:
	var env_pack: Dictionary = _handles.get("env_pack", {})
	var sky_mat: ProceduralSkyMaterial = env_pack.get("sky_mat")
	var sun: DirectionalLight3D = env_pack.get("sun")
	var env: Environment = env_pack.get("env")
	var flash: float = clampf(float(region.storm_flash), 0.0, 1.0)

	if sky_mat != null and sun != null and env != null:
		if int(region.sortie_id) == 2:
			var top_storm := Color(0.08, 0.11, 0.20).lerp(Color(0.68, 0.78, 0.96), flash * 0.75)
			var hor_storm := Color(0.24, 0.28, 0.38).lerp(Color(0.86, 0.92, 1.0), flash * 0.85)
			sky_mat.sky_top_color = top_storm
			sky_mat.sky_horizon_color = hor_storm
			sun.light_energy = 0.58 + flash * 1.45
			sun.light_color = Color(0.68, 0.76, 0.94).lerp(Color(0.95, 0.98, 1.0), flash)
			env.fog_light_color = hor_storm.darkened(0.15)
			env.fog_density = 0.0028
		else:
			sky_mat.sky_top_color = Color(0.18, 0.36, 0.62)
			sky_mat.sky_horizon_color = Color(0.58, 0.70, 0.84)
			sun.light_energy = 1.15
			sun.light_color = Color(1.0, 0.94, 0.82)
			env.fog_light_color = Color(0.52, 0.62, 0.74)
			env.fog_density = 0.0018

	var candidates: Array = []
	for ur: Dictionary in region.updraft_rings:
		if float(ur.get("cd", 0.0)) <= 0.0:
			candidates.append({
				"pos": _to_3d(Vector2(ur["pos"]), FLIGHT_Y),
				"color": Color(1.0, 0.84, 0.36),
				"energy": 2.1,
				"range": 9.0,
				"attenuation": 1.4,
			})
	for w: Dictionary in region.wagons:
		if bool(w.get("alive", false)) and float(w.get("aim_timer", 0.0)) > 0.0:
			candidates.append({
				"pos": _to_3d(Vector2(w["pos"]), 0.8),
				"color": Color(1.0, 0.28, 0.20),
				"energy": 2.4,
				"range": 8.0,
				"attenuation": 1.4,
				"priority_bias": 3.0,
			})
	sync_pooled_lights(candidates, _cam_focus, t_now, 36.0)


func _sync_virelai_and_cutscene(t_now: float) -> void:
	var fast_wing: bool = Input.is_action_pressed("sprint") or float(region.thermal_timer) > 0.0
	var vframe := int(t_now * (9.0 if fast_wing else 4.5)) % 2
	var vname := "dragon_anna_%d.png" % vframe
	var dpos := Vector2(region.dragon_pos)
	var bob := sin(t_now * 4.2) * 0.10
	var barrel_t: float = float(region.barrel_timer)
	var hurt_t: float = float(region.hurt_timer)

	_virelai_spr.visible = true
	_virelai_spr.position = _to_3d(dpos, FLIGHT_Y + bob)
	HD2DLib.apply_sprite3d_frame(_virelai_spr, assets.get_tex(vname, "dragon_anna.png"), vname)
	_virelai_spr.flip_h = cos(float(region.dragon_angle)) < -0.15
	if barrel_t > 0.0:
		_virelai_spr.rotation.z = sin(t_now * 28.0) * 0.42
	else:
		_virelai_spr.rotation.z = clampf(-Vector2(region.dragon_vel).x * 0.0005, -0.18, 0.18)

	if hurt_t > 0.0 and int(hurt_t * 18.0) % 2 == 0:
		_virelai_spr.modulate = Color(1.0, 0.55, 0.55, 0.82)
	elif bool(region.in_cloud_cover):
		_virelai_spr.modulate = Color(0.78, 0.86, 0.94, 0.72)
	else:
		_virelai_spr.modulate = Color.WHITE

	if not bool(region.boy_fall_active):
		_boy_rider_spr.visible = true
		_boy_fall_spr.visible = false
		var sname := "boy_saddle_%d.png" % vframe
		HD2DLib.apply_sprite3d_frame(_boy_rider_spr, assets.get_tex(sname, "boy_down_0.png"), sname)
		_boy_rider_spr.position = _virelai_spr.position + Vector3(-0.08, 1.55, 0.14)
		_boy_rider_spr.rotation.z = _virelai_spr.rotation.z * 0.85
	else:
		_boy_rider_spr.visible = false
		_boy_fall_spr.visible = true
		var fall_y := maxf(0.2, FLIGHT_Y - maxf(0.0, float(region.attack_t)) * 1.1)
		_boy_fall_spr.position = _to_3d(Vector2(region.boy_fall_pos), fall_y)
		_boy_fall_spr.rotation.z = float(region.boy_fall_rot)

	if bool(region.blk_visible):
		_blk_spr.visible = true
		var bframe := int(t_now * 9.5) % 2
		var bname := "dragon_black_fly_%d.png" % bframe
		HD2DLib.apply_sprite3d_frame(_blk_spr, assets.get_tex(bname, "dragon_black_fly_0.png"), bname)
		_blk_spr.position = _to_3d(Vector2(region.blk_pos), FLIGHT_Y + 0.30)
		_blk_spr.flip_h = Vector2(region.blk_vel).x < 0.0
	else:
		_blk_spr.visible = false

	if GameState.virelai_loose_straps > 0 and not bool(region.attack_cutscene_active):
		_strap_warn_ring.visible = true
		_strap_warn_ring.position = _virelai_spr.position + Vector3(0.0, 0.25, 0.0)
		var sc := 0.95 + sin(t_now * 8.0) * 0.14
		_strap_warn_ring.scale = Vector3(sc, 1.0, sc)
	else:
		_strap_warn_ring.visible = false


func _sync_updrafts(t_now: float) -> void:
	var rings: Array = region.updraft_rings
	for i in range(_ring_slots.size()):
		var r_mi: MeshInstance3D = _ring_slots[i]
		if i >= rings.size():
			r_mi.visible = false
			continue
		var ur: Dictionary = rings[i]
		if float(ur.get("cd", 0.0)) > 0.0:
			r_mi.visible = false
			continue
		var up := Vector2(ur["pos"])
		r_mi.visible = true
		r_mi.position = _to_3d(up, FLIGHT_Y + sin(t_now * 2.8 + up.x * 0.02) * 0.18)
		r_mi.rotation_degrees = Vector3(62.0, rad_to_deg(t_now * 1.4 + up.x * 0.01), 0.0)
		var pulse := 1.0 + sin(t_now * 4.5 + up.x) * 0.10
		r_mi.scale = Vector3(pulse, pulse, pulse)


func _sync_wagons(_t_now: float) -> void:
	var wagons: Array = region.wagons
	for i in range(_wagon_slots.size()):
		var slot: Dictionary = _wagon_slots[i]
		var spr: Sprite3D = slot["spr"]
		var beam: MeshInstance3D = slot["beam"]
		if i >= wagons.size():
			spr.visible = false
			beam.visible = false
			continue
		var w: Dictionary = wagons[i]
		var wp := Vector2(w["pos"])
		if not bool(w["alive"]):
			spr.visible = true
			spr.position = _to_3d(wp, _ground_y_at(wp))
			spr.modulate = Color(0.25, 0.22, 0.20, 0.72)
			spr.scale = Vector3(1.0, 0.45, 1.0)
			beam.visible = false
			continue
		spr.visible = true
		spr.position = _to_3d(wp, _ground_y_at(wp))
		spr.scale = Vector3.ONE
		spr.modulate = Color(1.0, 0.45, 0.45) if float(w["flash"]) > 0.0 else Color.WHITE

		var aim_t: float = float(w.get("aim_timer", 0.0))
		if aim_t > 0.0:
			var a3 := _to_3d(wp, _ground_y_at(wp) + 0.55)
			var b3 := _to_3d(Vector2(w["aim_target"]), FLIGHT_Y)
			var d3 := b3 - a3
			var dist3 := maxf(0.2, d3.length())
			beam.visible = true
			beam.position = (a3 + b3) * 0.5
			var thick := 1.4 if aim_t < 0.45 else 0.75
			beam.scale = Vector3(thick, thick, dist3)
			beam.look_at(b3, Vector3.UP)
		else:
			beam.visible = false


func _sync_wild_dragons(t_now: float) -> void:
	var dragons: Array = region.wild_dragons
	var dframe := int(t_now * 4.5) % 2
	for i in range(_wild_slots.size()):
		var slot: Dictionary = _wild_slots[i]
		var d_spr: Sprite3D = slot["dragon"]
		var net_spr: Sprite3D = slot["net"]
		if i >= dragons.size():
			d_spr.visible = false
			net_spr.visible = false
			continue
		var dr: Dictionary = dragons[i]
		var dp := Vector2(dr["pos"])
		var tname := "%s_%d.png" % [str(dr["tex"]), dframe]
		HD2DLib.apply_sprite3d_frame(d_spr, assets.get_tex(tname, str(dr["tex"]) + ".png"), tname)
		d_spr.visible = true
		d_spr.position = _to_3d(dp, FLIGHT_Y + sin(t_now * 3.0 + dp.x * 0.01) * 0.16)
		if not bool(dr["freed"]):
			net_spr.visible = true
			net_spr.position = d_spr.position + Vector3(sin(t_now * 16.0) * 0.04, 0.0, 0.08)
		else:
			net_spr.visible = false


func _sync_clouds() -> void:
	var clouds: Array = region.clouds
	var is_storm: bool = int(region.sortie_id) == 2
	for i in range(_cloud_slots.size()):
		var cn: Node3D = _cloud_slots[i]
		if i >= clouds.size():
			cn.visible = false
			continue
		var c: Dictionary = clouds[i]
		cn.visible = true
		var sc: float = float(c.get("scale", 2.5)) * 0.68
		cn.position = _to_3d(Vector2(c["pos"]), FLIGHT_Y + 0.65)
		cn.scale = Vector3(sc, sc * 0.55, sc * 0.85)
		for child in cn.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).material_override is StandardMaterial3D:
				var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
				mat.albedo_color = Color(0.56, 0.62, 0.72, 0.66) if is_storm else Color(0.94, 0.96, 1.0, 0.52)


func _sync_projectiles_and_fx() -> void:
	var pbolts: Array = region.player_bolts
	for i in range(_pbolt_slots.size()):
		var spr: Sprite3D = _pbolt_slots[i]
		if i >= pbolts.size():
			spr.visible = false
			continue
		var pb: Dictionary = pbolts[i]
		spr.visible = true
		spr.position = _to_3d(Vector2(pb["pos"]), FLIGHT_Y)
		spr.rotation.y = -Vector2(pb["vel"]).angle() - PI * 0.5

	var ebolts: Array = region.enemy_bolts
	for i in range(_ebolt_slots.size()):
		var spr: Sprite3D = _ebolt_slots[i]
		if i >= ebolts.size():
			spr.visible = false
			continue
		var eb: Dictionary = ebolts[i]
		spr.visible = true
		spr.position = _to_3d(Vector2(eb["pos"]), FLIGHT_Y)
		spr.rotation.y = -Vector2(eb["vel"]).angle() - PI * 0.5

	var beams: Array = region.venom_beams
	for i in range(_beam_slots.size()):
		var bm: MeshInstance3D = _beam_slots[i]
		if i >= beams.size():
			bm.visible = false
			continue
		var vb: Dictionary = beams[i]
		var a3 := _to_3d(Vector2(vb["from"]), FLIGHT_Y)
		var b3 := _to_3d(Vector2(vb["to"]), 0.45)
		var d3 := b3 - a3
		bm.visible = true
		bm.position = (a3 + b3) * 0.5
		var va := clampf(float(vb["t"]) / maxf(0.01, float(vb["max_t"])), 0.1, 1.0)
		bm.scale = Vector3(va, va, maxf(0.2, d3.length()))
		bm.look_at(b3, Vector3.UP)

	var puffs: Array = region.hit_puffs
	for i in range(_puff_slots.size()):
		var pf: MeshInstance3D = _puff_slots[i]
		if i >= puffs.size():
			pf.visible = false
			continue
		var hp: Dictionary = puffs[i]
		var alpha := clampf(float(hp.get("t", 0.0)) / 0.45, 0.0, 1.0)
		pf.visible = alpha > 0.02
		if pf.visible:
			pf.position = _to_3d(Vector2(hp["pos"]), FLIGHT_Y * 0.65)
			var sc := (1.0 - alpha) * 1.4 + 0.35
			pf.scale = Vector3(sc, sc, sc)
			if pf.material_override is StandardMaterial3D:
				(pf.material_override as StandardMaterial3D).albedo_color = Color(0.98, 0.72, 0.32, alpha * 0.65)


func draw_projected_prompts(canvas: Node2D) -> void:
	super.draw_projected_prompts(canvas)
	if region == null or assets == null or cam_3d == null or subviewport == null:
		return
	var ui = region.ui
	var blocked: bool = ui != null and ui.is_blocking_gameplay()
	if not blocked and not bool(region.attack_cutscene_active) and not region.nearby_sketch_dragon.is_empty():
		var dr: Dictionary = region.nearby_sketch_dragon
		var w3 := _to_3d(Vector2(dr["pos"]), FLIGHT_Y + 1.45)
		if not cam_3d.is_position_behind(w3):
			var sp: Vector2 = cam_3d.unproject_position(w3)
			if sp.x >= -80.0 and sp.y >= -80.0 and sp.x <= float(subviewport.size.x) + 80.0 and sp.y <= float(subviewport.size.y) + 80.0:
				assets.draw_interact_bubble(canvas, sp, "[E] Sketch " + str(dr["breed"]), assets.get_ui_font())
