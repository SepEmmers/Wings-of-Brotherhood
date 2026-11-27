extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Brabant Reed-Fens (`brabant_fens`).
## Extends HD2DRegionHost with Brabant companion/vent/kestrel/brazier/waterwheel sync
## and Brabant-specific world prompt projections.

const DioramaBuilder := preload("res://scripts/hd2d/BrabantFensHD2DBuilder.gd")
const FarmLayer := preload("res://scripts/hd2d/BrabantFarmHD2DLayer.gd")

var _vent_hatchling_spr: Sprite3D
var _kestrel_spr: Sprite3D
var _last_mood_key: String = ""


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	world_3d.name = "BrabantDiorama3D"
	var out := DioramaBuilder.build_diorama(world_3d, region, assets)
	out.merge(FarmLayer.build(world_3d, assets))
	return out


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _should_hide_stage() -> bool:
	return region != null and region.hatching_cutscene != null and region.hatching_cutscene.active


func _on_create_dynamic_actors() -> void:
	_vent_hatchling_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_gold_s1_side_0.png"), "dragon_gold_s1_side_0.png", 0.050)
	_vent_hatchling_spr.visible = false
	world_3d.add_child(_vent_hatchling_spr)

	_kestrel_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_greyling_y5_0.png"), "dragon_greyling_y5_0.png", 0.068)
	_kestrel_spr.visible = false
	world_3d.add_child(_kestrel_spr)


func _on_sync_stage(delta: float, t_now: float) -> void:
	_sync_lighting_mood(t_now)
	_sync_world_handles(delta, t_now)
	FarmLayer.sync(_handles, region, assets, t_now)
	_sync_vent_crawl(t_now)
	_sync_kestrel(t_now)


func _sync_lighting_mood(t_now: float) -> void:
	var env_pack: Dictionary = _handles.get("env_pack", {})
	if not env_pack.is_empty():
		var mode: String = str(region.ui.lighting_mode) if region.ui != null else "auto"
		var mood_key := "%d|%d|%s" % [1 if GameState.post_leuven_flipped else 0, 1 if GameState.brabant_hatched else 0, mode]
		if mood_key != _last_mood_key:
			_last_mood_key = mood_key
			if GameState.post_leuven_flipped and mode == "auto":
				var top_col := Color(0.24, 0.42, 0.66)
				var hor_col := Color(0.62, 0.68, 0.72)
				HD2DLib.apply_environment_mood(env_pack, top_col, hor_col, hor_col.darkened(0.22), 1.08, Color(1.0, 0.93, 0.80))
			else:
				var is_dawn := GameState.brabant_hatched and mode == "auto"
				if mode == "dawn":
					is_dawn = true
				elif mode == "night":
					is_dawn = false
				var top_col := Color(0.08, 0.13, 0.26) if is_dawn else (Color(0.14, 0.12, 0.24) if mode == "dusk" else Color(0.04, 0.07, 0.16))
				var hor_col := Color(0.24, 0.31, 0.45) if is_dawn else (Color(0.32, 0.24, 0.34) if mode == "dusk" else Color(0.14, 0.19, 0.32))
				var sun_e := 0.78 if is_dawn else (0.72 if mode == "dusk" else 0.56)
				var sun_col := Color(0.82, 0.86, 1.0) if is_dawn else (Color(0.95, 0.78, 0.66) if mode == "dusk" else Color(0.66, 0.78, 1.0))
				HD2DLib.apply_environment_mood(env_pack, top_col, hor_col, hor_col.darkened(0.22), sun_e, sun_col)

	var candidates: Array = []
	for ld: Dictionary in _handles.get("lantern_specs", []):
		var bi: int = int(ld.get("brazier_idx", -1))
		if bi >= 0 and bi < region.brazier_states.size() and not bool(region.brazier_states[bi].get("lit", false)):
			continue
		candidates.append(ld)
	sync_pooled_lights(candidates, _cam_focus, t_now, 32.0)


func _sync_world_handles(delta: float, t_now: float) -> void:
	var wheel: Node3D = _handles.get("waterwheel")
	if wheel != null:
		wheel.rotation.x += delta * 1.25

	var portcullis: Node3D = _handles.get("portcullis")
	if portcullis != null:
		portcullis.position.y = lerpf(0.0, 2.38, clampf(float(region.gate_open_anim), 0.0, 1.0))

	var lever: Node3D = _handles.get("lever_arm")
	if lever != null:
		var tripped: bool = float(region.gate_open_anim) > 0.25 or bool(region.get("_vent_lever_tripped"))
		lever.rotation_degrees.z = -38.0 if tripped else 32.0

	var vglint: GPUParticles3D = _handles.get("vent_glint")
	if vglint != null:
		var emit_v := GameState.brabant_hatched and not GameState.brabant_vent_unlocked
		vglint.emitting = emit_v
		vglint.visible = emit_v

	var fflies: GPUParticles3D = _handles.get("fireflies")
	if fflies != null:
		var show_ff := not GameState.post_leuven_flipped
		fflies.emitting = show_ff
		fflies.visible = show_ff

	var cf: Sprite3D = _handles.get("campfire_spr")
	if cf != null:
		var ff := int(t_now * 6.0) % 2
		var fn := "prop_campfire_%d.png" % ff
		HD2DLib.apply_sprite3d_frame(cf, assets.get_tex(fn, "prop_campfire_0.png"), fn, 0.50)

	var egg_spr: Sprite3D = _handles.get("egg_spr")
	if egg_spr != null:
		egg_spr.visible = bool(region.hatch_anim_active)
		if egg_spr.visible:
			var ename := "prop_dragon_egg_crack1.png" if float(region.hatch_anim_t) >= 0.45 else "prop_dragon_egg.png"
			HD2DLib.apply_sprite3d_frame(egg_spr, assets.get_tex(ename, "prop_dragon_egg.png"), ename, 0.65)

	var shards_spr: Sprite3D = _handles.get("shards_spr")
	if shards_spr != null:
		shards_spr.visible = (not bool(region.hatch_anim_active)) and GameState.brabant_hatched

	var briar: Node3D = _handles.get("briar_group")
	if briar != null:
		briar.visible = not GameState.brabant_briar_burned

	var crate: MeshInstance3D = _handles.get("crate_mesh")
	if crate != null:
		crate.scale = Vector3(0.95, 0.78, 0.95) if GameState.brabant_cache_looted else Vector3.ONE

	var cairn_glow: MeshInstance3D = _handles.get("cairn_glow")
	if cairn_glow != null:
		cairn_glow.visible = not bool(region.cairn_relic_claimed)

	var bnodes: Array = _handles.get("brazier_nodes", [])
	for bi in range(mini(bnodes.size(), region.brazier_states.size())):
		var lit := bool(region.brazier_states[bi].get("lit", false))
		var bn: Dictionary = bnodes[bi]
		bn["bulb"].visible = lit
		bn["embers"].emitting = lit
		bn["embers"].visible = lit


func _sync_vent_crawl(t_now: float) -> void:
	var vt := float(region.vent_crawl_t)
	if vt <= 0.0:
		_vent_hatchling_spr.visible = false
		return
	var prog := 1.0 - clampf(vt / float(region.VENT_CRAWL_DUR), 0.0, 1.0)
	var step_i := int(t_now * 7.5) % 2
	var dpos := Vector2(region.VENT_POS)
	var move_dir := Vector2.RIGHT
	if prog < 0.16:
		dpos = Vector2(1322, 558).lerp(Vector2(1354, 554), prog / 0.16)
		move_dir = Vector2.RIGHT
	elif prog < 0.42:
		dpos = Vector2(1354, 554).lerp(Vector2(1414, 554), (prog - 0.16) / 0.26)
		move_dir = Vector2.RIGHT
	elif prog < 0.66:
		move_dir = Vector2.DOWN
		dpos = Vector2(1416, 554).lerp(region.LEVER_POS + Vector2(2, 0), (prog - 0.42) / 0.24)
	elif prog < 0.74:
		move_dir = Vector2.DOWN
		step_i = 0
		dpos = region.LEVER_POS + Vector2(2, 0)
	elif prog < 0.88:
		move_dir = Vector2.DOWN
		dpos = (region.LEVER_POS + Vector2(2, 0)).lerp(Vector2(1414, 702), (prog - 0.74) / 0.14)
	else:
		move_dir = Vector2.LEFT
		dpos = Vector2(1414, 702).lerp(Vector2(1332, 704), (prog - 0.88) / 0.12)
	var vdir := move_dir.rotated(_cam_yaw_cur)
	var dkey := "side"
	var flip_d := false
	if absf(vdir.x) > absf(vdir.y) * 1.05:
		dkey = "side"
		flip_d = vdir.x < 0.0
	elif vdir.y < 0.0:
		dkey = "up"
	else:
		dkey = "down"
	var fname := "dragon_gold_s1_%s_%d.png" % [dkey, step_i]
	_vent_hatchling_spr.visible = true
	_vent_hatchling_spr.flip_h = flip_d
	_vent_hatchling_spr.position = DioramaBuilder.to_3d(dpos, DioramaBuilder.ground_y_at(dpos))
	HD2DLib.apply_sprite3d_frame(_vent_hatchling_spr, assets.get_tex(fname), fname)


func _sync_kestrel(t_now: float) -> void:
	_kestrel_spr.visible = bool(region.kestrel_visible)
	if not _kestrel_spr.visible:
		return
	var alt := float(region.kestrel_alt)
	var kf := int(t_now * (10.0 if alt > 6.0 else 3.2)) % 2
	var kname := "dragon_greyling_y5_%d.png" % kf
	var kpos2: Vector2 = region.kestrel_pos
	_kestrel_spr.position = DioramaBuilder.to_3d(kpos2, DioramaBuilder.ground_y_at(kpos2) + alt / DioramaBuilder.PX_PER_M)
	HD2DLib.apply_sprite3d_frame(_kestrel_spr, assets.get_tex(kname, "dragon_greyling_0.png"), kname)


func _compute_camera_focus() -> Dictionary:
	var ppos: Vector2 = region.get_player_local_pos()
	if region.intro_active and region.kestrel_visible:
		var focus2: Vector2 = Vector2(region.kestrel_pos).lerp(ppos, 0.5)
		var focus_y := DioramaBuilder.ground_y_at(ppos) + 0.85 + float(region.kestrel_alt) * 0.25 / DioramaBuilder.PX_PER_M
		return {"pos2": focus2, "focus_y": focus_y, "is_dlg": false, "dist_mult": 1.0}
	if float(region.vent_crawl_t) > 0.0:
		var focus2: Vector2 = ppos.lerp(region.GATE_RECT.get_center(), 0.45)
		return {"pos2": focus2, "focus_y": DioramaBuilder.ground_y_at(ppos) + 0.85, "is_dlg": false, "dist_mult": 1.0}
	return super._compute_camera_focus()


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	var ppos: Vector2 = region.get_player_local_pos()
	if GameState.brabant_hatched:
		var cmd_k := GameState.get_action_key_label("dragon_command")
		var post_k := GameState.get_action_key_label("dragon_posture")
		if not GameState.brabant_briar_burned and GameState.hatchling_fed_count > 0 and ppos.distance_to(region.BRIAR_POS) <= 115.0:
			var sp_b = _project_world_pt(region.BRIAR_POS, 1.70)
			if sp_b is Vector2:
				assets.draw_interact_bubble(canvas, sp_b, "[%s] Kindle Dry Briar" % cmd_k, font)
		elif not GameState.brabant_vent_unlocked and float(region.vent_crawl_t) <= 0.0 and ppos.distance_to(region.VENT_POS) <= 84.0:
			var sp_v = _project_world_pt(region.VENT_POS, 1.65)
			if sp_v is Vector2:
				assets.draw_interact_bubble(canvas, sp_v, "[%s] Send Through Drain" % cmd_k, font)
		elif GameState.hatchling_fed_count > 0:
			for b: Dictionary in region.brazier_states:
				if not bool(b.get("lit", false)) and ppos.distance_to(Vector2(b["pos"])) <= 105.0:
					var sp_z = _project_world_pt(Vector2(b["pos"]), 1.75)
					if sp_z is Vector2:
						assets.draw_interact_bubble(canvas, sp_z, "[%s] Kindle Brazier" % cmd_k, font)
					break

		if GameState.brabant_vent_unlocked and not GameState.post_leuven_flipped and ppos.x >= 1915.0 and GameState.companion_posture != "sling" and not GameState.brabant_sling_practiced:
			var sp_s = _project_world_pt(ppos, 2.05)
			if sp_s is Vector2:
				assets.draw_interact_bubble(canvas, sp_s, "[%s] Tuck Into Cloak-Sling" % post_k, font)

	if ppos.distance_to(Vector2(2110, 714)) <= 165.0:
		var sp_g = _project_world_pt(Vector2(2092, 690), 2.1)
		if sp_g is Vector2:
			assets.draw_interact_bubble(canvas, sp_g, "Louvain West Gate ->", font)
	FarmLayer.draw_hd2d_prompts(self, canvas, font, assets)
