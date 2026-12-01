extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for the Brotherhood Cliffside Sanctuary (`sanctuary`).
## Extends HD2DRegionHost with grounded crew NPCs, 10 animated livestock,
## Virelai & Kestrel (4 growth states + shackles), chore pickups, Phase 4 Egg
## Pedestal & Scout, Phase 5 stealth guards w/ 3D raycasted vision cones and
## tripwires, and 6-slot pooled lighting.

const DioramaBuilder := preload("res://scripts/hd2d/SanctuaryHD2DBuilder.gd")
const SanctuaryVillageDataScript := preload("res://scripts/regions/SanctuaryVillageData.gd")
const SanctuaryAct4Script := preload("res://scripts/regions/SanctuaryAct4.gd")

var _npc_sprs: Dictionary = {}
var _livestock_sprs: Array[Sprite3D] = []
var _virelai_spr: Sprite3D
var _kestrel_spr: Sprite3D
var _shackle_spr: Sprite3D
var _leather_bale_spr: Sprite3D
var _herring_bucket_spr: Sprite3D
var _mutton_spr: Sprite3D
var _guard_sprs: Array[Sprite3D] = []
var _guard_cones: Array[Dictionary] = []
var _tripwire_meshes: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 30.0
	default_dist = 22.0
	default_fov_deg = 39.0
	vista_pitch_deg = 34.0
	vista_dist = 38.0
	vista_fov_deg = 43.0
	min_dist = 10.0
	max_dist = 50.0
	boy_base_pixel_size = 0.048
	world_3d.name = "SanctuaryDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _should_hide_stage() -> bool:
	if region == null:
		return false
	if region.heist_cutscene != null and bool(region.heist_cutscene.get("active")):
		return true
	return bool(region.montage_active) or bool(region.arrival_active) or bool(region.act4_escape_active)


func _on_create_dynamic_actors() -> void:
	_npc_sprs.clear()
	var npc_specs := {
		"anna": "npc_anna.png",
		"hendrick": "npc_hendrick_0.png",
		"maren": "npc_maren_0.png",
		"matthijs": "npc_matthijs_0.png",
		"cook": "npc_villager_cook_0.png",
		"herdsman": "npc_villager_herdsman_0.png",
		"west_scout": "npc_brotherhood_guard_0.png",
		"cliff_watch": "npc_brotherhood_guard_0.png",
		"messenger": "npc_brotherhood_guard_0.png",
	}
	for nk: String in npc_specs.keys():
		var ntex: String = npc_specs[nk]
		var nspr := HD2DLib.make_sprite3d(assets.get_tex(ntex), ntex, 0.048, true, 0.0, true, true, 0.34, 0.22)
		nspr.visible = false
		world_3d.add_child(nspr)
		_npc_sprs[nk] = nspr

	_livestock_sprs.clear()
	for ani: Dictionary in SanctuaryVillageDataScript.get_livestock_entries():
		var ltex := "animal_%s_0.png" % String(ani["kind"])
		var lspr := HD2DLib.make_sprite3d(assets.get_tex(ltex), ltex, 0.046, true, 0.0, true, true, 0.34, 0.22)
		lspr.visible = false
		world_3d.add_child(lspr)
		_livestock_sprs.append(lspr)

	_virelai_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_anna_0.png", "dragon_anna.png"), "dragon_anna_0.png", 0.056, true, 0.0, true, true, 0.95, 0.55)
	_virelai_spr.visible = false
	world_3d.add_child(_virelai_spr)

	_kestrel_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_greyling_0.png", "dragon_greyling.png"), "dragon_greyling_0.png", 0.048, true, 0.0, true, true, 0.45, 0.28)
	_kestrel_spr.visible = false
	world_3d.add_child(_kestrel_spr)

	_shackle_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_hunter_shackles.png"), "prop_hunter_shackles.png", 0.048, false)
	_shackle_spr.visible = false
	world_3d.add_child(_shackle_spr)

	_leather_bale_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_leather_bale.png"), "prop_leather_bale.png", 0.046, true, 0.0, true, true, 0.34, 0.22)
	_leather_bale_spr.visible = false
	world_3d.add_child(_leather_bale_spr)

	_herring_bucket_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_herring_bucket.png"), "prop_herring_bucket.png", 0.046, true, 0.0, true, true, 0.34, 0.22)
	_herring_bucket_spr.visible = false
	world_3d.add_child(_herring_bucket_spr)

	_mutton_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_mutton_joint.png"), "prop_mutton_joint.png", 0.044, false)
	_mutton_spr.visible = false
	world_3d.add_child(_mutton_spr)

	_guard_sprs.clear()
	_guard_cones.clear()
	for _gi in range(4):
		var gspr := HD2DLib.make_sprite3d(assets.get_tex("npc_brotherhood_guard_0.png"), "npc_brotherhood_guard_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		gspr.visible = false
		world_3d.add_child(gspr)
		_guard_sprs.append(gspr)
		var c_pack := make_vision_cone_instance()
		c_pack["cache"] = {"pos": Vector2.INF, "dir": Vector2.ZERO, "warn": false}
		_guard_cones.append(c_pack)

	_tripwire_meshes.clear()
	for _ti in range(2):
		var tmi := HD2DLib.make_color_box(Vector3(0.05, 0.05, 1.0), Color(0.98, 0.76, 0.34), 0.35, Color(0.98, 0.72, 0.28), 1.6)
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tmi.visible = false
		world_3d.add_child(tmi)
		_tripwire_meshes.append(tmi)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	_sync_lighting_and_sky(t_now)
	_sync_animated_props(t_now)
	_sync_npcs_and_dragons(t_now)
	_sync_act4_stealth(t_now)


func _resolve_mood() -> String:
	var mode: String = str(region.ui.lighting_mode) if region != null and region.ui != null else "auto"
	if mode != "auto":
		return mode
	match GameState.sanctuary_phase:
		3: return "dawn"
		4: return "dusk"
		5: return "night"
		_: return "day"


func _sync_lighting_and_sky(t_now: float) -> void:
	var mood := _resolve_mood()
	var env_pack: Dictionary = _handles.get("env_pack", {})

	var sky_top := Color(0.22, 0.36, 0.58)
	var sky_hor := Color(0.60, 0.66, 0.75)
	var sun_e := 1.18
	var sun_c := Color(1.0, 0.92, 0.78)
	var lantern_gain := 0.50
	match mood:
		"night":
			sky_top = Color(0.04, 0.07, 0.16)
			sky_hor = Color(0.14, 0.19, 0.30)
			sun_e = 0.48
			sun_c = Color(0.68, 0.80, 1.0)
			lantern_gain = 1.25
		"dawn":
			sky_top = Color(0.12, 0.18, 0.30)
			sky_hor = Color(0.40, 0.46, 0.54)
			sun_e = 0.84
			sun_c = Color(0.92, 0.90, 0.94)
			lantern_gain = 1.05
		"dusk":
			sky_top = Color(0.14, 0.15, 0.28)
			sky_hor = Color(0.52, 0.36, 0.28)
			sun_e = 0.86
			sun_c = Color(1.0, 0.78, 0.52)
			lantern_gain = 1.15
	HD2DLib.apply_environment_mood(env_pack, sky_top, sky_hor, sky_hor.darkened(0.18), sun_e, sun_c, Vector3(-48.0, -34.0, 0.0), 0.0022, 0.34)

	var candidates: Array = []
	for ld: Dictionary in _handles.get("lantern_specs", []):
		candidates.append({
			"pos": ld["pos"],
			"color": ld["color"],
			"energy": float(ld["energy"]) * lantern_gain,
			"range": float(ld["range"]),
			"attenuation": float(ld["attenuation"]),
			"flicker_phase": float(ld["flicker_phase"]),
			"flicker_amp": float(ld["flicker_amp"]),
			"priority_bias": float(ld.get("priority_bias", 0.0)),
		})

	if GameState.sanctuary_phase >= 4:
		candidates.append({
			"pos": _to_3d(SanctuaryAct4Script.PEDESTAL_POS, 0.62),
			"color": Color(0.98, 0.78, 0.30),
			"energy": 2.2 * lantern_gain,
			"range": 8.5,
			"attenuation": 1.5,
			"flicker_phase": 1.2,
			"flicker_amp": 0.08,
			"priority_bias": 1.8,
		})

	if GameState.sanctuary_phase == 5:
		for gi in range(region.act4_guards.size()):
			var g: Dictionary = region.act4_guards[gi]
			if float(g.get("stun", 0.0)) > 0.0:
				continue
			var gpos: Vector2 = Vector2(g["pos"]) + Vector2(g["dir"]).normalized() * 24.0
			candidates.append({
				"pos": _to_3d(gpos, 1.05),
				"color": Color(1.0, 0.74, 0.36),
				"energy": 2.1,
				"range": 8.0,
				"attenuation": 1.5,
				"flicker_phase": float(gi) * 1.4,
				"flicker_amp": 0.07,
				"priority_bias": 2.2,
			})

	sync_pooled_lights(candidates, _cam_focus, t_now, 42.0)


func _sync_animated_props(t_now: float) -> void:
	var phase: int = GameState.sanctuary_phase
	var camp_spr: Sprite3D = _handles.get("campfire_spr")
	if camp_spr != null:
		var ctex := "prop_campfire_%d.png" % (int(t_now * 6.0) % 2)
		HD2DLib.apply_sprite3d_frame(camp_spr, assets.get_tex(ctex), ctex, 0.35)
	var camp_halo: MeshInstance3D = _handles.get("campfire_halo")
	if camp_halo != null:
		var sc := 0.92 + sin(t_now * 9.0) * 0.12
		camp_halo.scale = Vector3(sc, sc, sc)

	var mast_spr: Sprite3D = _handles.get("pennant_spr")
	if mast_spr != null:
		var show_mast := phase >= 2
		mast_spr.visible = show_mast
		if show_mast:
			var mast_strung := GameState.sanctuary_pennants_strung or phase >= 3
			var mtex := ("prop_signal_mast_%d.png" % (int(t_now * 5.0) % 2)) if mast_strung else "prop_signal_mast_loose.png"
			HD2DLib.apply_sprite3d_frame(mast_spr, assets.get_tex(mtex, "prop_brotherhood_banner.png"), mtex)

	var ped_spr: Sprite3D = _handles.get("pedestal_spr")
	var egg_spr: Sprite3D = _handles.get("pedestal_egg_spr")
	var ped_halo: MeshInstance3D = _handles.get("pedestal_halo")
	var show_ped := phase >= 4
	var egg_on_stand := (phase == 4 and not bool(region.act4_intro_active) and not GameState.carrying_egg) or (phase == 5 and not GameState.act4_egg_stolen_back)
	if ped_spr != null:
		ped_spr.visible = show_ped
	if egg_spr != null:
		egg_spr.visible = show_ped and egg_on_stand
		if egg_spr.visible:
			egg_spr.position = _to_3d(SanctuaryAct4Script.PEDESTAL_POS, 0.42 + sin(t_now * 3.5) * 0.03)
	if ped_halo != null:
		ped_halo.visible = show_ped and egg_on_stand

	if _leather_bale_spr != null:
		_leather_bale_spr.visible = phase == 1 and not GameState.sanctuary_leather_chore_done and GameState.sanctuary_carrying_item != "leather"
		if _leather_bale_spr.visible:
			_leather_bale_spr.position = _to_3d(region.ACT2_LEATHER_PILE_POS, 0.0)

	if _herring_bucket_spr != null:
		_herring_bucket_spr.visible = phase == 2 and not GameState.sanctuary_kestrel_fed and GameState.sanctuary_carrying_item != "fish"
		if _herring_bucket_spr.visible:
			_herring_bucket_spr.position = _to_3d(region.ACT2_FISH_BUCKET_POS, 0.0)

	if _mutton_spr != null:
		_mutton_spr.visible = GameState.sanctuary_virelai_fed and phase >= 2 and phase != 5
		if _mutton_spr.visible:
			_mutton_spr.position = _to_3d(region.ACT2_VIRELAI_RACK_POS, 0.52)


func _sync_npcs_and_dragons(t_now: float) -> void:
	var phase: int = GameState.sanctuary_phase
	var council_gather: bool = bool(region.act4_intro_active)
	var scripted: bool = council_gather or bool(region.montage_active) or bool(region.arrival_active)

	var hide_non_heist := phase == 5
	var f16 := int(t_now * 1.6) % 2

	var hendrick_spr: Sprite3D = _npc_sprs.get("hendrick")
	if hendrick_spr != null:
		hendrick_spr.visible = not hide_non_heist
		if hendrick_spr.visible:
			var hb: Vector2 = Vector2(336, 550) if council_gather else (region.ACT2_HENDRICK_POS + Vector2(24, 14))
			var hp: Vector2 = hb if scripted else region.get_npc_yield_pos("sanct_hendrick", hb, 34.0, 12.0)
			var htex := "npc_hendrick_%d.png" % f16
			hendrick_spr.position = _to_3d(hp, 0.0)
			HD2DLib.apply_sprite3d_frame(hendrick_spr, assets.get_tex(htex), htex)

	var maren_spr: Sprite3D = _npc_sprs.get("maren")
	if maren_spr != null:
		maren_spr.visible = not hide_non_heist and not bool(region.montage_maren_override)
		if maren_spr.visible:
			var mb: Vector2 = Vector2(278, 536) if council_gather else (region.ACT2_MAREN_POS + Vector2(14, 10))
			var mp: Vector2 = mb if scripted else region.get_npc_yield_pos("sanct_maren", mb, 34.0, 12.0)
			var mtex := "npc_maren_%d.png" % (int(t_now * 1.4) % 2)
			maren_spr.position = _to_3d(mp, 0.0)
			HD2DLib.apply_sprite3d_frame(maren_spr, assets.get_tex(mtex), mtex)

	var anna_spr: Sprite3D = _npc_sprs.get("anna")
	if anna_spr != null:
		anna_spr.visible = not hide_non_heist and not bool(region.arrival_hide_ground_duo)
		if anna_spr.visible:
			var ap: Vector2 = region.ACT2_ANNA_POS if scripted else region.get_npc_yield_pos("sanct_anna", region.ACT2_ANNA_POS, 34.0, 12.0)
			anna_spr.position = _to_3d(ap, 0.0)

	var matthijs_spr: Sprite3D = _npc_sprs.get("matthijs")
	if matthijs_spr != null:
		matthijs_spr.visible = not hide_non_heist and phase >= 2
		if matthijs_spr.visible:
			var mt_b: Vector2 = Vector2(412, 538) if council_gather else (region.ACT2_MATTHIJS_EAST_POS if phase == 2 else region.ACT2_MATTHIJS_WEST_POS)
			var mt_p: Vector2 = mt_b if scripted else region.get_npc_yield_pos("sanct_matthijs", mt_b, 34.0, 12.0)
			var mttex := "npc_matthijs_%d.png" % (int(t_now * 1.9) % 2)
			matthijs_spr.position = _to_3d(mt_p, 0.0)
			HD2DLib.apply_sprite3d_frame(matthijs_spr, assets.get_tex(mttex), mttex)

	var cook_spr: Sprite3D = _npc_sprs.get("cook")
	if cook_spr != null:
		cook_spr.visible = not hide_non_heist
		if cook_spr.visible:
			var cp: Vector2 = region.ACT2_COOK_POS if scripted else region.get_npc_yield_pos("sanct_cook", region.ACT2_COOK_POS, 34.0, 12.0)
			var ctex := "npc_villager_cook_%d.png" % (int(t_now * 1.7) % 2)
			cook_spr.position = _to_3d(cp, 0.0)
			HD2DLib.apply_sprite3d_frame(cook_spr, assets.get_tex(ctex), ctex)

	var herd_spr: Sprite3D = _npc_sprs.get("herdsman")
	if herd_spr != null:
		herd_spr.visible = not hide_non_heist
		if herd_spr.visible:
			var jp: Vector2 = region.ACT2_HERDSMAN_POS if scripted else region.get_npc_yield_pos("sanct_bram", region.ACT2_HERDSMAN_POS, 34.0, 12.0)
			var jtex := "npc_villager_herdsman_%d.png" % (int(t_now * 1.5) % 2)
			herd_spr.position = _to_3d(jp, 0.0)
			HD2DLib.apply_sprite3d_frame(herd_spr, assets.get_tex(jtex), jtex)

	var gtex := "npc_brotherhood_guard_%d.png" % (int(t_now * 1.3) % 2)
	var ws_spr: Sprite3D = _npc_sprs.get("west_scout")
	if ws_spr != null:
		ws_spr.visible = not hide_non_heist
		if ws_spr.visible:
			var wp: Vector2 = region.ACT2_WEST_WATCHER_POS if scripted else region.get_npc_yield_pos("sanct_west_watch", region.ACT2_WEST_WATCHER_POS, 34.0, 12.0)
			ws_spr.position = _to_3d(wp, 0.0)
			HD2DLib.apply_sprite3d_frame(ws_spr, assets.get_tex(gtex), gtex)

	var cw_spr: Sprite3D = _npc_sprs.get("cliff_watch")
	if cw_spr != null:
		cw_spr.visible = not hide_non_heist
		if cw_spr.visible:
			var clp: Vector2 = Vector2(1542, 226) if scripted else region.get_npc_yield_pos("sanct_cliff_watch", Vector2(1542, 226), 34.0, 12.0)
			cw_spr.position = _to_3d(clp, 0.0)
			HD2DLib.apply_sprite3d_frame(cw_spr, assets.get_tex(gtex), gtex)

	var msg_spr: Sprite3D = _npc_sprs.get("messenger")
	if msg_spr != null:
		msg_spr.visible = phase == 4 and bool(region.act4_messenger_present)
		if msg_spr.visible:
			var mf := int(t_now * (5.0 if council_gather and int(region.act4_intro_stage) == 2 else 1.8)) % 2
			var mgt := "npc_brotherhood_guard_%d.png" % mf
			msg_spr.position = _to_3d(Vector2(region.act4_messenger_pos), 0.0)
			HD2DLib.apply_sprite3d_frame(msg_spr, assets.get_tex(mgt), mgt)

	# 10 animated livestock
	var livestock: Array[Dictionary] = SanctuaryVillageDataScript.get_livestock_entries()
	for li in range(_livestock_sprs.size()):
		var lspr: Sprite3D = _livestock_sprs[li]
		if li >= livestock.size():
			lspr.visible = false
			continue
		var ani: Dictionary = livestock[li]
		var ph_off: float = float(ani["phase"])
		var frame := int(t_now * 1.4 + ph_off) % 2
		var sway_x := roundf(sin(t_now * 0.8 + ph_off) * 3.0)
		var lpos := Vector2(ani["pos"]) + Vector2(sway_x, 0.0)
		var atex := "animal_%s_%d.png" % [String(ani["kind"]), frame]
		lspr.visible = true
		lspr.position = _to_3d(lpos, 0.0)
		HD2DLib.apply_sprite3d_frame(lspr, assets.get_tex(atex), atex)

	# Grounded Virelai
	var dframe := int(t_now * 2.0) % 2
	if _virelai_spr != null:
		_virelai_spr.visible = not bool(region.arrival_hide_ground_duo)
		if _virelai_spr.visible:
			var v_eat := float(region.virelai_eat_timer) > 0.0
			var vkey := ("dragon_anna_eat_%d.png" % (int(t_now * 7.0) % 2)) if v_eat else ("dragon_anna_%d.png" % dframe)
			var dip := float(region.montage_virelai_dip) + float(region.arrival_virelai_dip) + float(region.virelai_bow_dip)
			_virelai_spr.position = _to_3d(Vector2(368, 430), maxf(0.0, -dip * 0.012))
			HD2DLib.apply_sprite3d_frame(_virelai_spr, assets.get_tex(vkey, "dragon_anna.png"), vkey)

	# Grounded Kestrel + shackles
	if _kestrel_spr != null:
		var show_k := not bool(region.montage_kestrel_fly_active) and not bool(region.montage_hide_ground_kestrel)
		_kestrel_spr.visible = show_k
		if show_k:
			var is_y1_wounded := (phase <= 1 and not GameState.sanctuary_greyling_treated and not bool(region.montage_hide_cage))
			var kframe := (int(t_now * 12.0) % 2) if (float(region.kestrel_feed_timer) > 0.0 or float(region.kestrel_greet_timer) > 0.0) else dframe
			var ktex := "dragon_greyling_hurt.png" if is_y1_wounded else ("dragon_greyling_y5_%d.png" % kframe if phase >= 3 else ("dragon_greyling_y3_%d.png" % kframe if phase == 2 else "dragon_greyling_%d.png" % kframe))
			var kpos2: Vector2 = Vector2(region.ACT2_CAGE_POS) + Vector2(region.greyling_offset) + Vector2(region.kestrel_leap_offset.x, 0.0)
			var leap_y: float = maxf(0.0, -float(region.kestrel_leap_offset.y) / px_per_m)
			_kestrel_spr.position = _to_3d(kpos2, leap_y)
			_kestrel_spr.pixel_size = 0.056 if phase >= 3 else (0.050 if phase == 2 else 0.044)
			HD2DLib.apply_sprite3d_frame(_kestrel_spr, assets.get_tex(ktex, "dragon_greyling.png"), ktex)

	if _shackle_spr != null:
		var show_shack := phase == 1 and not bool(region.montage_hide_cage)
		_shackle_spr.visible = show_shack
		if show_shack:
			var stex := "prop_shackles_broken.png" if GameState.greyling_cage_broken else "prop_hunter_shackles.png"
			_shackle_spr.position = _to_3d(region.ACT2_CAGE_POS, 0.04)
			HD2DLib.apply_sprite3d_frame(_shackle_spr, assets.get_tex(stex), stex)


func _sync_act4_stealth(t_now: float) -> void:
	var is_p5 := GameState.sanctuary_phase == 5
	var idle_f := int(t_now * 2.0) % 2
	var guards: Array = region.act4_guards

	for i in range(_guard_sprs.size()):
		var gspr: Sprite3D = _guard_sprs[i]
		var cone_mi: MeshInstance3D = _guard_cones[i]["mi"]
		var cone_mesh: ArrayMesh = _guard_cones[i]["mesh"]
		if not is_p5 or i >= guards.size():
			gspr.visible = false
			cone_mi.visible = false
			continue
		var g: Dictionary = guards[i]
		var gp: Vector2 = Vector2(g["pos"])
		var gdir: Vector2 = Vector2(g["dir"]).normalized()
		var view_face: Vector2 = gdir.rotated(_cam_yaw_cur)
		var stun_t: float = float(g.get("stun", 0.0))
		var gtex := "npc_brotherhood_guard_%d.png" % idle_f
		gspr.visible = true
		gspr.flip_h = view_face.x < -0.1
		gspr.position = _to_3d(gp, 0.0)
		gspr.modulate = Color(0.80, 0.80, 0.96) if stun_t > 0.0 else Color.WHITE
		HD2DLib.apply_sprite3d_frame(gspr, assets.get_tex(gtex), gtex)

		if stun_t <= 0.0:
			var warn_s: bool = float(g.get("suspicion", 0.0)) > 0.35
			cone_mi.visible = true
			var cc: Dictionary = _guard_cones[i]["cache"]
			if (
				bool(cc["warn"]) != warn_s
				or Vector2(cc["pos"]).distance_squared_to(gp) > 0.25
				or Vector2(cc["dir"]).distance_squared_to(gdir) > 0.0004
			):
				cc["warn"] = warn_s
				cc["pos"] = gp
				cc["dir"] = gdir
				var cone_col := Color(0.98, 0.30, 0.24, 0.42) if warn_s else Color(0.98, 0.84, 0.44, 0.28)
				build_vision_cone_mesh(cone_mesh, gp + Vector2(0, -6), gdir, 166.0, deg_to_rad(35.0), region.sight_blockers, cone_col, 0.09, 18)
		else:
			cone_mi.visible = false

	var tripwires: Array = region.act4_tripwires
	for ti in range(_tripwire_meshes.size()):
		var tmi: MeshInstance3D = _tripwire_meshes[ti]
		if not is_p5 or ti >= tripwires.size() or bool(tripwires[ti].get("cut", false)):
			tmi.visible = false
			continue
		var a2: Vector2 = Vector2(tripwires[ti]["a"])
		var b2: Vector2 = Vector2(tripwires[ti]["b"])
		var mid3: Vector3 = _to_3d((a2 + b2) * 0.5, 0.14)
		var a3: Vector3 = _to_3d(a2, 0.14)
		var b3: Vector3 = _to_3d(b2, 0.14)
		var span: float = maxf(0.1, a3.distance_to(b3))
		tmi.visible = true
		tmi.position = mid3
		tmi.scale = Vector3(1.0, 1.0, span)
		var dir3 := (b3 - a3).normalized()
		if dir3.length_squared() > 0.001:
			tmi.look_at(mid3 + dir3, Vector3.UP)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	if region == null or region.player == null:
		return
	if GameState.sanctuary_phase == 4 and not bool(region.act4_intro_active) and not GameState.city_bounty_overheard:
		if region.get_player_local_pos().distance_to(SanctuaryAct4Script.WEST_GATE_POS) <= 95.0:
			var sp = _project_world_pt(SanctuaryAct4Script.WEST_GATE_POS, 1.85)
			if sp is Vector2:
				assets.draw_interact_bubble(canvas, sp, "<- Toward Bruges Outskirts", font)
