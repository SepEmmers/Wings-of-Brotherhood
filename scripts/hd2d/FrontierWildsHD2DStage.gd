extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Frontier Wilds (`wilds`, 2880x2160).
## Extends HD2DRegionHost with Black-Scaled Dragon & Egg Nest dynamic states,
## toggleable brambles & hollow gate, animated campfires, pooled hunter patrols
## with 3D raycasted vision cones, and 6-slot pooled woodland lighting.

const DioramaBuilder := preload("res://scripts/hd2d/FrontierWildsHD2DBuilder.gd")

var _black_dragon_spr: Sprite3D
var _egg_nest_spr: Sprite3D
var _egg_halo: MeshInstance3D
var _hunter_slots: Array[Dictionary] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_dist = 22.0
	default_pitch_deg = 30.0
	default_fov_deg = 39.0
	vista_dist = 40.0
	vista_fov_deg = 43.0
	max_dist = 52.0
	boy_base_pixel_size = 0.048
	world_3d.name = "FrontierWildsDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	if region == null or assets == null:
		return

	_black_dragon_spr = HD2DLib.make_sprite3d(
		assets.get_tex("dragon_black_0.png", "dragon_black_dying_0.png"),
		"dragon_black_0.png",
		0.072,
		true,
		0.0,
		true,
		true,
		1.25,
		0.78
	)
	_black_dragon_spr.position = _to_3d(region.BLACK_DRAGON_POS)
	world_3d.add_child(_black_dragon_spr)

	_egg_nest_spr = HD2DLib.make_sprite3d(
		assets.get_tex("prop_dragon_egg.png"),
		"prop_dragon_egg.png",
		0.046,
		true,
		0.25,
		true,
		true,
		0.32,
		0.22
	)
	_egg_nest_spr.position = _to_3d(region.EGG_NEST_POS)
	world_3d.add_child(_egg_nest_spr)

	_egg_halo = HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.35, 0.0), 0.72, Color(1.0, 0.78, 0.30), 0.28)
	_egg_nest_spr.add_child(_egg_halo)

	_hunter_slots.clear()
	for _i in range(4):
		var hspr := HD2DLib.make_sprite3d(
			assets.get_tex("npc_watchman_down_0.png"),
			"npc_watchman_down_0.png",
			0.048,
			true,
			0.0,
			true,
			true,
			0.34,
			0.22
		)
		hspr.visible = false
		world_3d.add_child(hspr)
		var cone := make_vision_cone_instance()
		_hunter_slots.append({"spr": hspr, "cone": cone["mi"], "mesh": cone["mesh"], "cache": {"pos": Vector2.INF, "dir": Vector2.ZERO, "tier": -1}})


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_world_props(t_now)
	_sync_dragon_and_egg(t_now)
	_sync_hunters(t_now)
	_sync_wilds_lights(t_now)


func _sync_world_props(t_now: float) -> void:
	var fire_sprites: Array = _handles.get("fire_sprites", [])
	var fframe := int(t_now * 5.0) % 2
	var fname := "prop_campfire_%d.png" % fframe
	var ftex: Texture2D = assets.get_tex(fname)
	for fspr in fire_sprites:
		if fspr is Sprite3D and ftex != null:
			HD2DLib.apply_sprite3d_frame(fspr as Sprite3D, ftex, fname, 0.35)

	var cart_spr = _handles.get("clue_cart_spr")
	if cart_spr is Sprite3D:
		var cname := "prop_ballista_wreck_looted.png" if GameState.has_forest_map else "prop_ballista_wreck.png"
		var ctex: Texture2D = assets.get_tex(cname, "prop_scorched_clue.png")
		if ctex != null:
			HD2DLib.apply_sprite3d_frame(cart_spr as Sprite3D, ctex, cname)

	var bramble_nodes: Dictionary = _handles.get("bramble_nodes", {})
	for bid: String in bramble_nodes.keys():
		var bnode = bramble_nodes[bid]
		if bnode is Node3D:
			(bnode as Node3D).visible = not GameState.cut_wilds_brambles.has(bid)

	var hollow_spr = _handles.get("hollow_gate_spr")
	if hollow_spr is Sprite3D:
		(hollow_spr as Sprite3D).visible = not (bool(region.gate_blown_clear) or GameState.carrying_egg)


func _sync_dragon_and_egg(t_now: float) -> void:
	if _black_dragon_spr != null:
		var st := str(region.dragon_visual_state)
		var dname := "dragon_black_0.png"
		var dtex: Texture2D = null
		if st == "reveal":
			dname = "dragon_black_reveal.png"
			dtex = assets.get_tex(dname, "dragon_black_0.png")
		elif st == "breath":
			dname = "dragon_black_breath_%d.png" % (int(t_now * 6.0) % 2)
			dtex = assets.get_tex(dname, "dragon_black_0.png")
		elif st == "dead":
			dname = "dragon_black_dead.png"
			dtex = assets.get_tex(dname, "dragon_black_0.png")
		else:
			dname = "dragon_black_dying_%d.png" % (int(t_now * 1.4) % 2)
			dtex = assets.get_tex(dname, "dragon_black_0.png")
		if dtex != null:
			HD2DLib.apply_sprite3d_frame(_black_dragon_spr, dtex, dname)
		_black_dragon_spr.position = _to_3d(region.BLACK_DRAGON_POS)

	if _egg_nest_spr != null:
		var show_egg := not GameState.carrying_egg
		_egg_nest_spr.visible = show_egg
		if show_egg:
			var epos: Vector2 = region.EGG_NEST_POS + Vector2(region.egg_reveal_offset)
			_egg_nest_spr.position = _to_3d(epos, _ground_y_at(epos) + 0.05)
			if _egg_halo != null:
				var pulse := 0.85 + 0.25 * sin(t_now * 4.2)
				_egg_halo.scale = Vector3(pulse, pulse, pulse)


func _sync_hunters(t_now: float) -> void:
	var active: bool = GameState.carrying_egg and GameState.current_step == GameState.QuestStep.ACT3_EGG_TREK
	var patrols: Array = region.hunter_patrols
	for i in range(_hunter_slots.size()):
		var slot: Dictionary = _hunter_slots[i]
		var spr: Sprite3D = slot["spr"]
		var cone_mi: MeshInstance3D = slot["cone"]
		if not active or i >= patrols.size():
			spr.visible = false
			cone_mi.visible = false
			continue

		var hp: Dictionary = patrols[i]
		var hpos := Vector2(hp.get("pos", Vector2.ZERO))
		var hdir := Vector2(hp.get("dir", Vector2.DOWN)).normalized()
		if hdir.length_squared() < 0.01:
			hdir = Vector2.DOWN

		var view_face := hdir.rotated(_cam_yaw_cur)
		var dkey := "down"
		var flip_x := false
		if absf(view_face.x) > absf(view_face.y) * 1.1:
			dkey = "side"
			flip_x = view_face.x < 0.0
		elif view_face.y < 0.0:
			dkey = "up"

		var is_paused := float(hp.get("pause", 0.0)) > 0.0
		var step_i := 0 if is_paused else (int(t_now * 4.5 + float(i)) % 3)
		var tname := "npc_watchman_%s_%d.png" % [dkey, step_i]
		spr.visible = true
		spr.flip_h = flip_x
		spr.position = _to_3d(hpos)
		HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(tname, "npc_watchman_down_0.png"), tname)

		var cone_mesh: ArrayMesh = slot["mesh"]
		cone_mi.visible = true
		var is_al := float(hp.get("alert", 0.0)) > 0.0
		var susp := float(hp.get("suspicion", 0.0))
		var tier := 2 if is_al else (1 if susp > 0.05 else 0)
		var cc: Dictionary = slot["cache"]
		if (
			int(cc["tier"]) != tier
			or Vector2(cc["pos"]).distance_squared_to(hpos) > 0.25
			or Vector2(cc["dir"]).distance_squared_to(hdir) > 0.0004
		):
			cc["tier"] = tier
			cc["pos"] = hpos
			cc["dir"] = hdir
			var col := Color(0.98, 0.28, 0.20, 0.56) if tier == 2 else (Color(0.98, 0.58, 0.24, 0.44) if tier == 1 else Color(0.98, 0.80, 0.34, 0.34))
			build_vision_cone_mesh(cone_mesh, hpos + Vector2(0.0, -6.0), hdir, 136.0, deg_to_rad(32.0), region.sight_blockers, col, _ground_y_at(hpos) + 0.085, 18)


func _sync_wilds_lights(t_now: float) -> void:
	var candidates: Array = []
	for ld: Dictionary in _handles.get("fire_light_specs", []):
		candidates.append(ld)

	if not GameState.carrying_egg:
		candidates.append({
			"pos": _to_3d(region.EGG_NEST_POS, _ground_y_at(region.EGG_NEST_POS) + 0.75),
			"color": Color(0.98, 0.72, 0.34),
			"energy": 2.1,
			"range": 7.0,
			"attenuation": 1.45,
			"flicker_phase": 0.4,
			"flicker_amp": 0.09,
			"priority_bias": 1.5,
		})

	if _handles.has("outpost_light_pos"):
		candidates.append({
			"pos": _handles["outpost_light_pos"],
			"color": Color(0.92, 0.88, 0.68),
			"energy": 2.8,
			"range": 10.0,
			"attenuation": 1.4,
			"flicker_phase": -1.0,
			"priority_bias": 1.8,
		})

	sync_pooled_lights(candidates, _cam_focus, t_now, 36.0)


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
		if ppos.distance_to(center) <= 96.0:
			var label := str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 2.0)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
