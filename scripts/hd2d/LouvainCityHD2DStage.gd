extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Circular Louvain (`louvain`, 2100x2100).
## Extends HD2DRegionHost (which automatically syncs PlayerBoy + HatchlingCompanion)
## with Abbey portcullis/lever/vent crawl animation, Sint-Pieterskerk spire swap,
## Bell-Mould & Mason Stone state, Wanted Posters, Chimes/Smoke Clouds,
## 6 named NPCs, ambient citizens, 8-way orbit Catchpole patrols w/ 3D raycasted
## vision cones, breakout skirmishers + bolts, and Bronze Resonance Chime torus wave.

const DioramaBuilder := preload("res://scripts/hd2d/LouvainCityHD2DBuilder.gd")
const StageFX := preload("res://scripts/hd2d/HD2DCombatRopeFX.gd")
const LouvainMapData := preload("res://scripts/regions/LouvainCityMapData.gd")

const ABBEY_VENT_CRAWL_DUR := 3.40

var _named_npc_sprs: Dictionary = {}
var _citizen_sprs: Array[Sprite3D] = []
var _patrol_sprs: Array[Sprite3D] = []
var _patrol_cones: Array[Dictionary] = []
var _enemy_sprs: Array[Sprite3D] = []
var _enemy_overlays: Array[Dictionary] = []
var _bolt_meshes: Array[MeshInstance3D] = []
var _spark_meshes: Array[MeshInstance3D] = []
var _poster_sprs: Dictionary = {}
var _chime_sprs: Array[Sprite3D] = []
var _smoke_halos: Array[MeshInstance3D] = []
var _resonance_torus: MeshInstance3D
var _vent_hatchling_spr: Sprite3D
var _vent_eye_orb: MeshInstance3D
var _cached_barges: Array = []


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
	world_3d.name = "LouvainCityDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_named_npc_sprs.clear()
	var npc_specs := {
		"pieter": "npc_city_cooper.png",
		"mason": "npc_louvain_mason.png",
		"scholar": "npc_louvain_scholar.png",
		"aleidis": "npc_city_fishwife.png",
		"martijn": "npc_city_sailor.png",
		"katelijne": "npc_city_apothecary.png",
	}
	for nk: String in npc_specs.keys():
		var ntex: String = npc_specs[nk]
		var nspr := HD2DLib.make_sprite3d(assets.get_tex(ntex), ntex, 0.048, true, 0.0, true, true, 0.34, 0.22)
		world_3d.add_child(nspr)
		_named_npc_sprs[nk] = nspr

	_citizen_sprs.clear()
	for _ci in range(12):
		var cspr := HD2DLib.make_sprite3d(assets.get_tex("npc_city_burgher_0.png"), "npc_city_burgher_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		cspr.visible = false
		world_3d.add_child(cspr)
		_citizen_sprs.append(cspr)

	_patrol_sprs.clear()
	_patrol_cones.clear()
	for _pi in range(6):
		var pspr := HD2DLib.make_sprite3d(assets.get_tex("npc_church_hunter_0.png", "npc_church_hunter.png"), "npc_church_hunter_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		pspr.visible = false
		world_3d.add_child(pspr)
		_patrol_sprs.append(pspr)
		var c_pack := make_vision_cone_instance()
		c_pack["cache"] = {"pos": Vector2.INF, "dir": Vector2.ZERO, "lure": false}
		_patrol_cones.append(c_pack)

	_enemy_sprs.clear()
	_enemy_overlays.clear()
	for _ei in range(8):
		var espr := HD2DLib.make_sprite3d(assets.get_tex("npc_city_guard_0.png"), "npc_city_guard_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		espr.visible = false
		world_3d.add_child(espr)
		_enemy_sprs.append(espr)
		_enemy_overlays.append(StageFX.create_enemy_overlay(world_3d))

	_bolt_meshes.clear()
	for _bi in range(10):
		var bmi := HD2DLib.make_color_box(Vector3(0.07, 0.07, 0.34), Color(0.98, 0.46, 0.28), 0.35, Color(0.98, 0.42, 0.24), 2.0)
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.visible = false
		world_3d.add_child(bmi)
		_bolt_meshes.append(bmi)

	_spark_meshes.clear()
	for _si in range(36):
		var smi := HD2DLib.make_color_box(Vector3(0.08, 0.08, 0.08), Color(1.0, 0.82, 0.36), 0.35, Color(1.0, 0.80, 0.34), 2.2)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		world_3d.add_child(smi)
		_spark_meshes.append(smi)

	_poster_sprs.clear()
	for p: Dictionary in LouvainMapData.get_wanted_posters():
		var pid := String(p["id"])
		var ppos := Vector2(p["pos"])
		var pspr := HD2DLib.make_sprite3d(assets.get_tex("prop_wanted_poster.png"), "prop_wanted_poster.png", 0.044, false, 0.15)
		pspr.position = _to_3d(ppos, 0.45)
		world_3d.add_child(pspr)
		_poster_sprs[pid] = pspr

	_chime_sprs.clear()
	for _chi in range(4):
		var chspr := HD2DLib.make_sprite3d(assets.get_tex("prop_resonance_chime.png"), "prop_resonance_chime.png", 0.044, false, 0.45)
		chspr.visible = false
		world_3d.add_child(chspr)
		_chime_sprs.append(chspr)

	_smoke_halos.clear()
	for _smi in range(4):
		var sh := HD2DLib.make_soft_glow_halo(Vector3.ZERO, 4.2, Color(0.32, 0.34, 0.42), 0.48)
		sh.visible = false
		world_3d.add_child(sh)
		_smoke_halos.append(sh)

	_resonance_torus = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.88
	tm.outer_radius = 1.00
	tm.rings = 28
	tm.ring_segments = 8
	_resonance_torus.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.88, 0.38, 0.72)
	_resonance_torus.material_override = rmat
	_resonance_torus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_resonance_torus.visible = false
	world_3d.add_child(_resonance_torus)

	_vent_hatchling_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_gold_s1_up_0.png"), "dragon_gold_s1_up_0.png", 0.048, true, 0.0, true, true, 0.30, 0.20)
	_vent_hatchling_spr.visible = false
	world_3d.add_child(_vent_hatchling_spr)

	_vent_eye_orb = HD2DLib.make_glow_bulb(Vector3.ZERO, 0.09, Color(0.98, 0.84, 0.34), 2.4)
	_vent_eye_orb.visible = false
	world_3d.add_child(_vent_eye_orb)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	_sync_lighting_and_sky(t_now)
	_sync_landmarks_and_abbey(t_now)
	_sync_barges(t_now)
	_sync_npcs_and_citizens(t_now)
	_sync_patrols_and_combat(t_now)
	_sync_heat_overlays_and_fx(t_now)


func _resolve_mood() -> String:
	var mode: String = str(region.ui.lighting_mode) if region.ui != null else "auto"
	if mode != "auto":
		return mode
	if GameState.city_heat >= 55.0 or not region.breakout_enemies.is_empty():
		return "dusk"
	return "day"


func _sync_lighting_and_sky(t_now: float) -> void:
	var mood := _resolve_mood()
	var env_pack: Dictionary = _handles.get("env_pack", {})

	var sky_top := Color(0.22, 0.36, 0.58)
	var sky_hor := Color(0.58, 0.62, 0.70)
	var sun_e := 1.06
	var sun_c := Color(1.0, 0.93, 0.82)
	var lantern_gain := 0.48
	match mood:
		"night":
			sky_top = Color(0.04, 0.07, 0.16)
			sky_hor = Color(0.14, 0.19, 0.30)
			sun_e = 0.50
			sun_c = Color(0.68, 0.80, 1.0)
			lantern_gain = 1.25
		"dawn":
			sky_top = Color(0.08, 0.13, 0.24)
			sky_hor = Color(0.32, 0.36, 0.46)
			sun_e = 0.74
			sun_c = Color(0.88, 0.86, 0.90)
			lantern_gain = 1.10
		"dusk":
			sky_top = Color(0.12, 0.13, 0.26)
			sky_hor = Color(0.46, 0.29, 0.26)
			sun_e = 0.76
			sun_c = Color(1.0, 0.76, 0.54)
			lantern_gain = 1.15
	HD2DLib.apply_environment_mood(env_pack, sky_top, sky_hor, sky_hor.darkened(0.18), sun_e, sun_c)

	var candidates: Array = []
	for ld: Dictionary in _handles.get("lantern_specs", []):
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
	sync_pooled_lights(candidates, _cam_focus, t_now, 44.0, 2 if mood == "day" else -1)


func _sync_landmarks_and_abbey(t_now: float) -> void:
	# Sint-Pieterskerk crowned spire vs hoist crane swap
	var crowned: Node3D = _handles.get("st_peters_crowned_spire")
	if crowned != null:
		crowned.visible = GameState.louvain_mason_done
	var hoist: Node3D = _handles.get("st_peters_hoist_crane")
	if hoist != null:
		hoist.visible = not GameState.louvain_mason_done
	var crane_prop: Sprite3D = _handles.get("mason_crane_prop")
	if crane_prop != null:
		crane_prop.visible = not GameState.louvain_mason_done

	# Gobertange Ashlar Crate & Bell Mould
	var stone_spr: Sprite3D = _handles.get("mason_stone_spr")
	if stone_spr != null:
		stone_spr.visible = not GameState.louvain_mason_stone_hauled and not GameState.louvain_mason_done
	var mould_spr: Sprite3D = _handles.get("bell_mould_spr")
	if mould_spr != null:
		var mtex := "prop_bell_mould_fixed.png" if GameState.louvain_bell_mould_fixed else "prop_bell_mould.png"
		HD2DLib.apply_sprite3d_frame(mould_spr, assets.get_tex(mtex), mtex)

	# South Gate barricade
	var sbar: Node3D = _handles.get("south_barricade")
	if sbar != null:
		sbar.visible = not GameState.louvain_breakout_won

	# Animated Abbey Portcullis & Lever
	var port: Node3D = _handles.get("abbey_portcullis")
	if port != null:
		var open_k := clampf(float(region.abbey_gate_open_anim), 0.0, 1.0)
		port.position.y = lerpf(0.0, 1.85, open_k)
	var lpiv: Node3D = _handles.get("abbey_lever_pivot")
	if lpiv != null:
		var tripped := float(region.abbey_gate_open_anim) > 0.25 or bool(region.get("_abbey_lever_tripped"))
		lpiv.rotation.z = -0.58 if tripped else 0.58
	var vhalo: MeshInstance3D = _handles.get("abbey_vent_halo")
	if vhalo != null:
		vhalo.visible = not GameState.louvain_vent_opened
		if vhalo.visible:
			var sc := 0.85 + 0.25 * sin(t_now * 4.2)
			vhalo.scale = Vector3(sc, sc, sc)

	# Custom Abbey vent crawl hatchling (ONLY when abbey_vent_crawl_t > 0.0; HD2DRegionHost handles normal companion!)
	var vcrawl := float(region.abbey_vent_crawl_t)
	if vcrawl > 0.0:
		var prog := 1.0 - clampf(vcrawl / ABBEY_VENT_CRAWL_DUR, 0.0, 1.0)
		var step_i := int(t_now * 7.5) % 2
		var vp: Vector2 = LouvainMapData.ABBEY_VENT_POS
		var lever_walk := LouvainMapData.ABBEY_LEVER_POS + Vector2(6, 4)
		var dp := vp
		var ddir := Vector2.UP
		var in_t := false
		if prog < 0.16:
			dp = (vp + Vector2(0, 28)).lerp(vp + Vector2(0, 8), prog / 0.16)
			ddir = Vector2.UP
		elif prog < 0.42:
			in_t = true
			dp = (vp + Vector2(0, 8)).lerp(vp + Vector2(0, -28), (prog - 0.16) / 0.26)
		elif prog < 0.70:
			dp = (vp + Vector2(0, -28)).lerp(lever_walk, (prog - 0.42) / 0.28)
			ddir = (lever_walk - (vp + Vector2(0, -28))).normalized()
		elif prog < 0.78:
			step_i = 0
			dp = lever_walk
			ddir = Vector2.DOWN
		else:
			dp = lever_walk.lerp(Vector2(1338, 792), (prog - 0.78) / 0.22)
			ddir = (Vector2(1338, 792) - lever_walk).normalized()

		if in_t:
			_vent_hatchling_spr.visible = false
			_vent_eye_orb.visible = true
			_vent_eye_orb.position = _to_3d(dp, 0.28)
		else:
			_vent_eye_orb.visible = false
			_vent_hatchling_spr.visible = true
			_vent_hatchling_spr.position = _to_3d(dp, _ground_y_at(dp))
			var vf := ddir.rotated(_cam_yaw_cur)
			var dkey := "down"
			var flip_x := false
			if absf(vf.x) > 0.30 and absf(vf.y) > 0.30:
				dkey = "diag_down" if vf.y >= 0.0 else "diag_up"
				flip_x = vf.x < 0.0
			elif absf(vf.x) > absf(vf.y) * 1.05:
				dkey = "side"
				flip_x = vf.x < 0.0
			elif vf.y < 0.0:
				dkey = "up"
			var fname := "dragon_gold_s1_%s_%d.png" % [dkey, step_i]
			_vent_hatchling_spr.flip_h = flip_x
			HD2DLib.apply_sprite3d_frame(_vent_hatchling_spr, assets.get_tex(fname), fname)
	else:
		_vent_hatchling_spr.visible = false
		_vent_eye_orb.visible = false


func _sync_barges(t_now: float) -> void:
	var barge_nodes: Array = _handles.get("barge_nodes", [])
	if _cached_barges.is_empty():
		_cached_barges = LouvainMapData.get_river_barges()
	for i in range(mini(barge_nodes.size(), _cached_barges.size())):
		var bn: Node3D = barge_nodes[i]
		var bt: Dictionary = _cached_barges[i]
		var r: Rect2 = bt["rect"]
		var ph: float = float(bt.get("phase", 0.0))
		bn.position = DioramaBuilder.to_3d(r.get_center(), DioramaBuilder.WATER_Y + 0.08 + sin(t_now * 1.9 + ph) * 0.025)
		bn.rotation.z = sin(t_now * 1.4 + ph) * 0.018


func _sync_npcs_and_citizens(t_now: float) -> void:
	var max_d: float = 56.0 if wide_vista else 34.0
	var max_d_sq: float = max_d * max_d
	var named_defs := {
		"pieter": {"pos": region.NPC_PIETER_POS, "flip": false},
		"mason": {"pos": region.NPC_MASON_POS, "flip": false},
		"scholar": {"pos": region.NPC_SCHOLAR_POS, "flip": false},
		"aleidis": {"pos": region.NPC_ALEIDIS_POS, "flip": false},
		"martijn": {"pos": region.NPC_MARTIJN_POS, "flip": true},
		"katelijne": {"pos": region.NPC_KATELIJNE_POS, "flip": true},
	}
	for nk: String in named_defs.keys():
		var spr: Sprite3D = _named_npc_sprs.get(nk)
		if spr == null:
			continue
		var np: Vector2 = Vector2(named_defs[nk]["pos"])
		var np3 := _to_3d(np, DioramaBuilder.ground_y_at(np))
		if np3.distance_squared_to(_cam_focus) > max_d_sq:
			spr.visible = false
			continue
		spr.visible = true
		spr.flip_h = bool(named_defs[nk]["flip"])
		spr.position = np3

	var walk_f := int(t_now * 4.2) % 2
	var cits: Array = region.ambient_citizens
	for i in range(_citizen_sprs.size()):
		var cspr: Sprite3D = _citizen_sprs[i]
		if i >= cits.size():
			cspr.visible = false
			continue
		var c: Dictionary = cits[i]
		var cp := Vector2(c["pos"])
		var cp3 := _to_3d(cp, DioramaBuilder.ground_y_at(cp))
		if cp3.distance_squared_to(_cam_focus) > max_d_sq:
			cspr.visible = false
			continue
		var paused: bool = bool(c.get("paused", false)) or float(c.get("spd", 0.0)) <= 0.5
		var tbase := String(c["tex"])
		var ctex := "%s.png" % tbase if paused else "%s_%d.png" % [tbase, walk_f]
		var view_face := Vector2(c["dir"]).rotated(_cam_yaw_cur)
		cspr.visible = true
		cspr.flip_h = view_face.x < -0.1
		cspr.position = cp3
		HD2DLib.apply_sprite3d_frame(cspr, assets.get_tex(ctex, "%s_0.png" % tbase), ctex)


func _sync_patrols_and_combat(t_now: float) -> void:
	var walk_f := int(t_now * 4.5) % 2
	var max_d: float = 56.0 if wide_vista else 34.0
	var max_d_sq: float = max_d * max_d
	var show_patrols: bool = not GameState.louvain_breakout_won and region.breakout_enemies.is_empty()
	var pats: Array = region.patrols

	for i in range(_patrol_sprs.size()):
		var pspr: Sprite3D = _patrol_sprs[i]
		var c_pack: Dictionary = _patrol_cones[i]
		var c_mi: MeshInstance3D = c_pack["mi"]
		var c_mesh: ArrayMesh = c_pack["mesh"]
		if not show_patrols or i >= pats.size():
			pspr.visible = false
			c_mi.visible = false
			continue
		var pat: Dictionary = pats[i]
		var gp := Vector2(pat["pos"])
		var gp3 := _to_3d(gp, DioramaBuilder.ground_y_at(gp))
		if gp3.distance_squared_to(_cam_focus) > max_d_sq:
			pspr.visible = false
			c_mi.visible = false
			continue
		var gdir := Vector2(pat["dir"]).normalized()
		var view_face := gdir.rotated(_cam_yaw_cur)
		var snared_p := float(pat.get("stun", 0.0)) > 0.0
		var ptex := "npc_church_hunter_%d.png" % walk_f
		pspr.visible = true
		pspr.flip_h = view_face.x < -0.1
		pspr.modulate = Color(0.75, 0.92, 0.80) if snared_p else Color.WHITE
		pspr.position = gp3
		HD2DLib.apply_sprite3d_frame(pspr, assets.get_tex(ptex, "npc_church_hunter.png"), ptex)

		if snared_p:
			c_mi.visible = false
		else:
			c_mi.visible = true
			var lured: bool = float(pat.get("lure_timer", 0.0)) > 0.0
			var cc: Dictionary = c_pack["cache"]
			if (
				bool(cc["lure"]) != lured
				or Vector2(cc["pos"]).distance_squared_to(gp) > 6.25
				or Vector2(cc["dir"]).distance_squared_to(gdir) > 0.0025
			):
				cc["lure"] = lured
				cc["pos"] = gp
				cc["dir"] = gdir
				var alert_col := Color(0.96, 0.80, 0.32, 0.32) if lured else Color(0.95, 0.36, 0.24, 0.34)
				build_vision_cone_mesh(c_mesh, gp, gdir, 185.0, 0.48, region.sight_blockers, alert_col, 0.095, 18)

	var enemies: Array = region.breakout_enemies
	var ei := 0
	for e: Dictionary in enemies:
		if int(e["hp"]) <= 0 or ei >= _enemy_sprs.size():
			continue
		var slot_idx := ei
		var espr: Sprite3D = _enemy_sprs[slot_idx]
		ei += 1
		var ep := Vector2(e["pos"])
		var edir := Vector2(e["dir"]).normalized()
		var view_face := edir.rotated(_cam_yaw_cur)
		var etex := ("npc_city_guard_%d.png" if String(e["kind"]) == "shield" else "npc_church_hunter_%d.png") % walk_f
		var stun_t := float(e.get("stun", 0.0))
		var snared_t := float(e.get("snared_t", 0.0))
		var ep3 := _to_3d(ep, DioramaBuilder.ground_y_at(ep))
		espr.visible = true
		espr.flip_h = view_face.x < -0.1
		espr.position = ep3
		espr.modulate = Color(0.84, 0.82, 0.96) if (stun_t > 0.0 or snared_t > 0.0) else Color.WHITE
		HD2DLib.apply_sprite3d_frame(espr, assets.get_tex(etex, "npc_church_hunter.png"), etex)
		StageFX.sync_enemy_overlay(_enemy_overlays[slot_idx], e, espr, ep3, edir, t_now, _cam_yaw_cur)
	for rem in range(ei, _enemy_sprs.size()):
		_enemy_sprs[rem].visible = false
		if rem < _enemy_overlays.size():
			(_enemy_overlays[rem]["root"] as Node3D).visible = false

	var bolts: Array = region.enemy_bolts
	for bi in range(_bolt_meshes.size()):
		var bmi: MeshInstance3D = _bolt_meshes[bi]
		if bi >= bolts.size():
			bmi.visible = false
			continue
		var bt: Dictionary = bolts[bi]
		var bp := Vector2(bt["pos"])
		var bd := Vector2(bt["dir"]).normalized()
		bmi.visible = true
		bmi.position = _to_3d(bp, DioramaBuilder.ground_y_at(bp) + 0.65)
		var bdir3 := Vector3(bd.x, 0.0, bd.y).normalized()
		if bdir3.length_squared() > 0.01:
			bmi.look_at(bmi.position + bdir3, Vector3.UP)


func _sync_heat_overlays_and_fx(_t_now: float) -> void:
	for pid: String in _poster_sprs.keys():
		var pspr: Sprite3D = _poster_sprs[pid]
		if pspr != null:
			pspr.visible = not region._torn_posters.has(pid)

	var chimes: Array = region.heat_helper.chimes if region.heat_helper != null else []
	for chi in range(_chime_sprs.size()):
		var chspr: Sprite3D = _chime_sprs[chi]
		if chi >= chimes.size():
			chspr.visible = false
			continue
		var cp := Vector2(chimes[chi]["pos"])
		chspr.visible = true
		chspr.position = _to_3d(cp, DioramaBuilder.ground_y_at(cp))

	var smokes: Array = region.heat_helper.smoke_clouds if region.heat_helper != null else []
	for smi in range(_smoke_halos.size()):
		var sh: MeshInstance3D = _smoke_halos[smi]
		if smi >= smokes.size():
			sh.visible = false
			continue
		var sp := Vector2(smokes[smi]["pos"])
		var a := clampf(float(smokes[smi]["t"]) / 1.5, 0.0, 1.0)
		sh.visible = true
		sh.position = _to_3d(sp, 0.85)
		sh.scale = Vector3.ONE * (0.85 + 0.25 * (1.0 - a))

	var sparks: Array = region.fx_sparks
	for si in range(_spark_meshes.size()):
		var smi: MeshInstance3D = _spark_meshes[si]
		if si >= sparks.size():
			smi.visible = false
			continue
		var sp: Dictionary = sparks[si]
		var sp_p := Vector2(sp["pos"])
		var frac := clampf(float(sp["life"]) / maxf(0.01, float(sp["max_t"] if sp.has("max_t") else sp["max_life"])), 0.0, 1.0)
		smi.visible = true
		smi.position = _to_3d(sp_p, DioramaBuilder.ground_y_at(sp_p) + 0.45 + (1.0 - frac) * 0.35)
		smi.scale = Vector3.ONE * (0.5 + frac * 0.7)

	if _resonance_torus != null:
		var rwt := float(region.resonance_wave_t)
		if rwt > 0.0:
			var wp := 1.0 - clampf(rwt / 1.1, 0.0, 1.0)
			_resonance_torus.visible = true
			_resonance_torus.position = _to_3d(Vector2(region.resonance_wave_origin), 0.35)
			var rad_m := (24.0 + wp * 280.0) / px_per_m
			_resonance_torus.scale = Vector3(rad_m, 0.25, rad_m)
			if _resonance_torus.material_override is StandardMaterial3D:
				(_resonance_torus.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.88, 0.38, (1.0 - wp) * 0.78)
		else:
			_resonance_torus.visible = false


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
	if not GameState.louvain_vent_opened and float(region.abbey_vent_crawl_t) <= 0.0:
		if ppos.distance_to(LouvainMapData.ABBEY_VENT_POS) <= 84.0:
			var cmd_k := GameState.get_action_key_label("dragon_command")
			var spv = _project_world_pt(LouvainMapData.ABBEY_VENT_POS, 1.45)
			if spv is Vector2:
				assets.draw_interact_bubble(canvas, spv, "[%s] Send Through Drain" % cmd_k, font)
