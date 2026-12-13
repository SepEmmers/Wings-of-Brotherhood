extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for the 8-Wing Ghent Cutaway Interior Suite (`ghent_interiors`).
## Extends HD2DRegionHost (automatic PlayerBoy + HatchlingCompanion + auto-lowering cutaway walls
## + 6-slot pooled OmniLight3D + sandbox FX) with:
##   - Clean camera snaps on wing transitions across the 4 x 2 interior grid
##   - Per-wing atmospheric lighting moods (warm tavern/foundry, Gothic St. Bavo, cool Vault/Gravensteen)
##   - Animated Ghent Vault portcullis gate, weight plate, lever, Great Bell Roland & clockwork gears
##   - Active-wing NPC Sprite3D pool, dynamic sandbox props (Copper Boilers, gilded candelabras, kegs),
##     acoustic bell rings, and projected world prompts.

const DioramaBuilder := preload("res://scripts/hd2d/GhentInteriorsHD2DBuilder.gd")
const MapData := preload("res://scripts/regions/GhentInteriorsMapData.gd")

var _last_wing_id: String = ""
var _npc_sprs: Array[Sprite3D] = []
var _sandbox_prop_sprs: Array[Sprite3D] = []
var _bell_ring_meshes: Array[MeshInstance3D] = []
var _spark_meshes: Array[MeshInstance3D] = []
var _vault_gate_y: float = 0.0


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 36.0
	default_dist = 13.5
	default_fov_deg = 38.0
	vista_pitch_deg = 40.0
	vista_dist = 17.5
	min_dist = 6.5
	max_dist = 19.5
	world_3d.name = "GhentInteriorsDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_npc_sprs.clear()
	for _i in range(8):
		var spr: Sprite3D = HD2DLib.make_sprite3d(assets.get_tex("npc_city_burgher_0.png"), "npc_city_burgher_0.png", 0.050, true, 0.0, true, true, 0.34, 0.22)
		spr.visible = false
		world_3d.add_child(spr)
		_npc_sprs.append(spr)

	_sandbox_prop_sprs.clear()
	for _pi in range(12):
		var pspr: Sprite3D = HD2DLib.make_sprite3d(assets.get_tex("prop_crate.png"), "prop_crate.png", 0.048, true)
		pspr.visible = false
		world_3d.add_child(pspr)
		_sandbox_prop_sprs.append(pspr)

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
		rmat.albedo_color = Color(1.0, 0.88, 0.44, 0.68)
		rmi.material_override = rmat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmi.visible = false
		world_3d.add_child(rmi)
		_bell_ring_meshes.append(rmi)

	_spark_meshes.clear()
	for _si in range(24):
		var smi: MeshInstance3D = HD2DLib.make_color_box(Vector3(0.08, 0.08, 0.08), Color(1.0, 0.82, 0.36), 0.35, Color(1.0, 0.80, 0.34), 2.2)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		world_3d.add_child(smi)
		_spark_meshes.append(smi)


func on_region_enter(opts: Dictionary = {}) -> void:
	_last_wing_id = ""
	if region != null:
		var wid: String = MapData.normalize_wing_id(String(region.current_wing_id))
		_apply_wing_isolation(wid)
		_apply_room_camera_bounds(MapData.get_wing_bounds(wid))
		_last_wing_id = wid
	super.on_region_enter(opts)


func _apply_wing_isolation(active_wid: String) -> void:
	var wing_roots: Dictionary = _handles.get("wing_roots", {})
	for k in wing_roots.keys():
		var wr = wing_roots[k]
		if wr is Node3D:
			(wr as Node3D).visible = (String(k) == active_wid)


func _apply_room_camera_bounds(bounds_2d: Rect2) -> void:
	if has_method("set_interior_room_bounds"):
		var p0: Vector3 = _to_3d(bounds_2d.position, 0.0)
		var p1: Vector3 = _to_3d(bounds_2d.end, 0.0)
		var room_xz := Rect2(minf(p0.x, p1.x), minf(p0.z, p1.z), absf(p1.x - p0.x), absf(p1.z - p0.z))
		call("set_interior_room_bounds", room_xz)


func _on_sync_stage(delta: float, t_now: float) -> void:
	if region == null:
		return
	var wid: String = MapData.normalize_wing_id(String(region.current_wing_id))
	if wid != _last_wing_id:
		_last_wing_id = wid
		_cam_snapped = false
		_apply_wing_isolation(wid)
		_apply_room_camera_bounds(MapData.get_wing_bounds(wid))

	_sync_mood(wid)
	_sync_mechanisms(delta, wid, t_now)
	_sync_npcs(t_now)
	_sync_sandbox_props(wid)
	_sync_fx()
	_sync_lights(wid, t_now)


func _sync_mood(wid: String) -> void:
	var env_pack: Dictionary = _handles.get("env_pack", {})
	var sun: DirectionalLight3D = env_pack.get("sun")
	var env: Environment = env_pack.get("env")
	var sun_e: float = 0.48
	var sun_col: Color = Color(0.94, 0.86, 0.74)
	var amb_e: float = 0.42
	match wid:
		"tavern", "foundry":
			sun_e = 0.46
			sun_col = Color(1.0, 0.80, 0.58)
			amb_e = 0.40
		"gravensteen", "ghent_vault":
			sun_e = 0.30
			sun_col = Color(0.68, 0.76, 0.94)
			amb_e = 0.30
		"st_bavo":
			sun_e = 0.44
			sun_col = Color(0.78, 0.84, 0.98)
			amb_e = 0.38
		"beguinage":
			sun_e = 0.58
			sun_col = Color(0.98, 0.94, 0.86)
			amb_e = 0.50
		_:
			sun_e = 0.48
			sun_col = Color(0.94, 0.88, 0.78)
			amb_e = 0.42
	if sun != null:
		sun.light_energy = sun_e
		sun.light_color = sun_col
	if env != null:
		env.ambient_light_energy = amb_e


func _sync_mechanisms(delta: float, wid: String, t_now: float) -> void:
	# Ghent Vault sliding portcullis gate & weight plate
	var gate_node = _handles.get("vault_gate_node")
	if gate_node is Node3D:
		var tgt_y: float = 2.05 if bool(region.vault_gate_open) else 0.0
		_vault_gate_y = move_toward(_vault_gate_y, tgt_y, maxf(0.01, delta) * 3.8)
		(gate_node as Node3D).position.y = _vault_gate_y
		(gate_node as Node3D).visible = _vault_gate_y < 1.98

	var plate_n = _handles.get("vault_plate_node")
	if plate_n is Node3D:
		(plate_n as Node3D).position.y = -0.04 if bool(region.vault_plate_pressed) else 0.0

	var ledger_halo = _handles.get("vault_ledger_halo")
	if ledger_halo is MeshInstance3D:
		(ledger_halo as MeshInstance3D).visible = not bool(region.vault_ledger_claimed)

	var grav_halo = _handles.get("grav_chest_halo")
	if grav_halo is MeshInstance3D:
		(grav_halo as MeshInstance3D).visible = not bool(region.evidence_chest_opened)

	var belfry_halo = _handles.get("belfry_box_halo")
	if belfry_halo is MeshInstance3D:
		(belfry_halo as MeshInstance3D).visible = not bool(region.belfry_strongbox_opened)

	var beg_halo = _handles.get("beguinage_culvert_halo")
	if beg_halo is MeshInstance3D:
		(beg_halo as MeshInstance3D).visible = not bool(region.beguinage_stash_claimed)

	# Great Bell Roland swing & clockwork gears in Belfry wing
	var bell_piv = _handles.get("belfry_bell_pivot")
	if bell_piv is Node3D:
		var ring_t: float = float(region.belfry_bell_ring_t)
		var amp: float = 0.42 * clampf(ring_t / 3.0, 0.0, 1.0) if ring_t > 0.0 else 0.03
		(bell_piv as Node3D).rotation.z = sin(t_now * (5.2 if ring_t > 0.0 else 1.4)) * amp
	var gears: Array = _handles.get("belfry_gears", [])
	for gi in range(gears.size()):
		var gnode = gears[gi]
		if gnode is Node3D:
			var spd: float = 1.6 if float(region.belfry_bell_ring_t) > 0.0 else 0.45
			(gnode as Node3D).rotation.x = t_now * spd * (1.0 if gi % 2 == 0 else -1.0)

	# Warm hearth & foundry furnace glow flicker
	var tav_halo = _handles.get("tavern_hearth_halo")
	if tav_halo is MeshInstance3D and wid == "tavern":
		var sc: float = 0.94 + 0.09 * sin(t_now * 7.8)
		(tav_halo as MeshInstance3D).scale = Vector3(sc, sc, sc)
	var fnd_halo = _handles.get("foundry_furnace_halo")
	if fnd_halo is MeshInstance3D and wid == "foundry":
		var fsc: float = 0.92 + 0.12 * sin(t_now * 9.4)
		(fnd_halo as MeshInstance3D).scale = Vector3(fsc, fsc, fsc)


func _sync_npcs(t_now: float) -> void:
	var npcs: Array = region.townsfolk_states
	for i in range(_npc_sprs.size()):
		var spr: Sprite3D = _npc_sprs[i]
		if i < npcs.size():
			var d: Dictionary = npcs[i]
			var npos: Vector2 = Vector2(d.get("pos", Vector2.ZERO))
			var base_tex: String = String(d.get("tex", "npc_city_burgher"))
			var f_idx: int = int(t_now * 3.0 + float(i)) % 2
			var fname: String = "%s_%d.png" % [base_tex, f_idx]
			var tex: Texture2D = assets.get_tex(fname, "")
			if tex == null:
				fname = base_tex + ".png"
				tex = assets.get_tex(fname, "npc_city_burgher_0.png")
			HD2DLib.apply_sprite3d_frame(spr, tex, fname)
			spr.position = _to_3d(npos, 0.0)
			var dir: Vector2 = Vector2(d.get("dir", Vector2.DOWN))
			spr.flip_h = dir.x < -0.15
			spr.visible = true
		else:
			spr.visible = false


func _sync_sandbox_props(active_wid: String) -> void:
	var sp = region.get("sandbox_physics")
	var props: Array = sp.props if (sp != null and sp.props is Array) else []
	var cell: Rect2 = MapData.get_wing_cell_rect(active_wid)
	var slot: int = 0
	for p: Dictionary in props:
		if slot >= _sandbox_prop_sprs.size():
			break
		if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
			continue
		var ppos: Vector2 = Vector2(p.get("pos", Vector2.ZERO))
		if not cell.has_point(ppos):
			continue
		var spr: Sprite3D = _sandbox_prop_sprs[slot]
		var tname: String = String(p.get("tex", "prop_crate.png"))
		HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(tname, "prop_crate.png"), tname)
		var zh: float = float(p.get("z_height", 0.0)) / px_per_m
		spr.position = _to_3d(ppos, zh)
		spr.modulate = Color(p.get("tint", Color.WHITE))
		spr.visible = true
		slot += 1
	for k in range(slot, _sandbox_prop_sprs.size()):
		_sandbox_prop_sprs[k].visible = false


func _sync_fx() -> void:
	var rings: Array = region.bell_wave_rings
	for ri in range(_bell_ring_meshes.size()):
		var rmi: MeshInstance3D = _bell_ring_meshes[ri]
		if ri < rings.size():
			var rdict: Dictionary = rings[ri]
			var age: float = float(rdict.get("age", 0.0))
			var max_a: float = maxf(0.1, float(rdict.get("max_age", 2.0)))
			if age > 0.0 and age < max_a:
				var frac: float = clampf(age / max_a, 0.0, 1.0)
				var rad_m: float = maxf(0.4, (frac * float(rdict.get("max_radius", 260.0))) / px_per_m)
				rmi.position = _to_3d(Vector2(rdict["pos"]), 0.35)
				rmi.scale = Vector3(rad_m, 1.0, rad_m)
				rmi.visible = true
			else:
				rmi.visible = false
		else:
			rmi.visible = false

	var sparks: Array = region.fx_sparks
	for si in range(_spark_meshes.size()):
		var smi: MeshInstance3D = _spark_meshes[si]
		if si < sparks.size():
			var sp: Dictionary = sparks[si]
			smi.position = _to_3d(Vector2(sp["pos"]), 0.55)
			smi.visible = true
		else:
			smi.visible = false


func _sync_lights(wid: String, t_now: float) -> void:
	var candidates: Array = []
	var idx: int = 0
	for ld: Dictionary in MapData.get_wing_lights(wid):
		candidates.append({
			"pos": _to_3d(Vector2(ld["pos"]), 1.35),
			"color": Color(ld.get("color", Color(1.0, 0.78, 0.40))),
			"energy": float(ld.get("energy", 2.4)),
			"range": float(ld.get("range", 9.5)),
			"attenuation": 1.4,
			"flicker_phase": float(idx) * 1.5,
			"flicker_amp": 0.08,
			"priority_bias": 2.0,
		})
		idx += 1
	sync_pooled_lights(candidates, _cam_focus, t_now, 28.0)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, blocked: bool) -> void:
	if blocked or region == null or region.player == null or not region.player.visible:
		return
	var ppos: Vector2 = region.player.position
	var wid: String = String(region.current_wing_id)
	var ex: Rect2 = MapData.get_exit_rect(wid)
	if ppos.distance_to(ex.get_center()) <= 88.0:
		var sp = _project_world_pt(ex.get_center(), 1.25)
		if sp is Vector2:
			assets.draw_interact_bubble(canvas, sp, "Exit to Ghent", font)
			return
	for sec: Dictionary in MapData.get_secondary_exits(wid):
		var sr: Rect2 = Rect2(sec["rect"])
		if ppos.distance_to(sr.get_center()) <= 78.0:
			var sp2 = _project_world_pt(sr.get_center(), 1.25)
			if sp2 is Vector2:
				assets.draw_interact_bubble(canvas, sp2, String(sec.get("label", "Exit")), font)
				return
	if wid == "beguinage" and not bool(region.beguinage_stash_claimed):
		var cp: Vector2 = MapData.get_beguinage_culvert_pos()
		if ppos.distance_to(cp) <= 92.0:
			var cmd_k: String = GameState.get_action_key_label("dragon_command")
			var sp3 = _project_world_pt(cp, 1.45)
			if sp3 is Vector2:
				assets.draw_interact_bubble(canvas, sp3, "[%s] Hatchling Cellar Crawl" % cmd_k, font)
