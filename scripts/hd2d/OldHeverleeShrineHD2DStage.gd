extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for First Golden Dragon Shrine (`old_heverlee_shrine`).
## Syncs smooth-gliding Keystone Boulder, Weight Plate, Serpent Vent, glowing Runic Conduits,
## sculpted lifting Portcullises, rhythmic Floor Spikes, Bronze Levers, Secret Reliquary Chest,
## Twin Braziers, Sanctum Flame Columns, Golden Bond Pulse wave, sliding East Wall Seal, and 6-slot lights.

const DioramaBuilder := preload("res://scripts/hd2d/OldHeverleeShrineHD2DBuilder.gd")
const MapData := preload("res://scripts/regions/OldHeverleeShrineMapData.gd")

const MAX_SPARK_SLOTS := 36

var _spark_pool: Array[MeshInstance3D] = []
var _gate1_lift: float = 0.0
var _gate2_lift: float = 0.0
var _east_seal_open: float = 0.0
var _active_chamber: int = -1
var _conduit_glow: Dictionary = {"plate": 0.0, "gate1": 0.0, "sconce_w": 0.0, "sconce_e": 0.0}


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 36.0
	default_dist = 13.5
	default_fov_deg = 38.0
	vista_pitch_deg = 40.0
	vista_dist = 18.0
	vista_fov_deg = 40.0
	min_dist = 6.5
	max_dist = 20.0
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


func _resolve_active_chamber() -> int:
	var px: float = float(region.player.position.x) if (region != null and region.player != null) else 328.0
	if _active_chamber < 0:
		if px >= 1087.0:
			return 2
		if px >= 553.0:
			return 1
		return 0
	if _active_chamber == 0 and px >= 560.0:
		return 1
	if _active_chamber == 1:
		if px < 544.0:
			return 0
		if px >= 1094.0:
			return 2
	if _active_chamber == 2 and px < 1078.0:
		return 1
	return _active_chamber


func _chamber_bounds_2d(ch: int) -> Rect2:
	var floors: Array[Rect2] = MapData.get_room_floors()
	return floors[clampi(ch, 0, 2)]


func _apply_chamber_isolation(ch: int) -> void:
	var chamber_roots: Dictionary = _handles.get("chamber_roots", {})
	for k in chamber_roots.keys():
		var cr = chamber_roots[k]
		if cr is Node3D:
			(cr as Node3D).visible = (int(k) == ch)
	var t01 = _handles.get("threshold_01")
	if t01 is Node3D:
		(t01 as Node3D).visible = (ch == 0 or ch == 1)
	var t12 = _handles.get("threshold_12")
	if t12 is Node3D:
		(t12 as Node3D).visible = (ch == 1 or ch == 2)


func _apply_room_camera_bounds(ch: int) -> void:
	if has_method("set_interior_room_bounds"):
		var b2d: Rect2 = _chamber_bounds_2d(ch)
		var p0: Vector3 = _to_3d(b2d.position, 0.0)
		var p1: Vector3 = _to_3d(b2d.end, 0.0)
		var room_xz := Rect2(minf(p0.x, p1.x), minf(p0.z, p1.z), absf(p1.x - p0.x), absf(p1.z - p0.z))
		call("set_interior_room_bounds", room_xz)


func on_region_enter(opts: Dictionary = {}) -> void:
	_gate1_lift = 1.0 if GameState.shrine_gate1_open else 0.0
	_gate2_lift = 1.0 if GameState.shrine_gate2_open else 0.0
	_east_seal_open = 1.0 if GameState.boy_heverlee_relic_found else 0.0
	_conduit_glow["plate"] = 1.0 if (GameState.shrine_gate1_open or (region != null and bool(region.plate_pressed))) else 0.0
	_conduit_glow["gate1"] = 1.0 if GameState.shrine_gate1_open else 0.0
	_conduit_glow["sconce_w"] = 1.0 if GameState.shrine_gate2_open else 0.0
	_conduit_glow["sconce_e"] = 1.0 if GameState.shrine_gate2_open else 0.0
	_active_chamber = -1
	_active_chamber = _resolve_active_chamber()
	_apply_chamber_isolation(_active_chamber)
	_apply_room_camera_bounds(_active_chamber)
	super.on_region_enter(opts)


func _on_sync_stage(delta: float, t_now: float) -> void:
	if region == null:
		return
	var ch: int = _resolve_active_chamber()
	if ch != _active_chamber:
		_active_chamber = ch
		_apply_chamber_isolation(ch)
		_apply_room_camera_bounds(ch)
	_sync_puzzle_props(delta, t_now)
	_sync_conduits(delta, t_now)
	_sync_spikes_and_levers()
	_sync_sanctum_climax(delta, t_now)
	_sync_sparks()
	_sync_lights(t_now)


func _sync_puzzle_props(delta: float, t_now: float) -> void:
	var boulder_spr = _handles.get("boulder_spr")
	if boulder_spr is Sprite3D:
		(boulder_spr as Sprite3D).position = _to_3d(Vector2(region.boulder_visual_pos), 0.0)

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

	_gate1_lift = move_toward(_gate1_lift, 1.0 if GameState.shrine_gate1_open else 0.0, delta * 2.2)
	_gate2_lift = move_toward(_gate2_lift, 1.0 if GameState.shrine_gate2_open else 0.0, delta * 2.2)
	var g1 = _handles.get("gate1_mesh")
	if g1 is Node3D:
		(g1 as Node3D).position.y = float(_handles.get("gate1_closed_y", 0.0)) + _gate1_lift * 2.18
	var g2 = _handles.get("gate2_mesh")
	if g2 is Node3D:
		(g2 as Node3D).position.y = float(_handles.get("gate2_closed_y", 0.0)) + _gate2_lift * 2.18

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

	var chest_spr = _handles.get("secret_chest_spr")
	if chest_spr is Sprite3D:
		var ctex := "prop_treasure_chest_open.png" if GameState.shrine_secret_chest_open else "prop_treasure_chest_closed.png"
		HD2DLib.apply_sprite3d_frame(chest_spr as Sprite3D, assets.get_tex(ctex), ctex, 0.0 if GameState.shrine_secret_chest_open else 0.22)
	var chest_halo = _handles.get("secret_chest_halo")
	if chest_halo is MeshInstance3D:
		(chest_halo as MeshInstance3D).visible = not GameState.shrine_secret_chest_open

	var key_vis := not GameState.boy_heverlee_relic_found
	var key_spr = _handles.get("key_spr")
	if key_spr is Sprite3D:
		var ks := key_spr as Sprite3D
		ks.visible = key_vis
		if key_vis:
			ks.position = _to_3d(MapData.PEDESTAL_POS, 1.18 + sin(t_now * 3.8) * 0.08)
	var key_halo = _handles.get("key_halo")
	if key_halo is MeshInstance3D:
		var kh := key_halo as MeshInstance3D
		kh.visible = key_vis
		if key_vis:
			kh.position = _to_3d(MapData.PEDESTAL_POS, 1.28 + sin(t_now * 3.8) * 0.08)


func _sync_conduits(delta: float, t_now: float) -> void:
	var targets := {
		"plate": 1.0 if (bool(region.plate_pressed) or GameState.shrine_gate1_open) else 0.0,
		"gate1": 1.0 if GameState.shrine_gate1_open else 0.0,
		"sconce_w": 1.0 if bool(region.sconce_w_lit) else 0.0,
		"sconce_e": 1.0 if bool(region.sconce_e_lit) else 0.0,
	}
	var conduits: Dictionary = _handles.get("conduits", {})
	var pulse := 0.88 + sin(t_now * 4.2) * 0.12
	for grp: String in targets.keys():
		var cur := float(_conduit_glow.get(grp, 0.0))
		cur = move_toward(cur, float(targets[grp]), delta * 2.5)
		_conduit_glow[grp] = cur
		var meshes: Array = conduits.get(grp, [])
		for m in meshes:
			if not (m is MeshInstance3D):
				continue
			var mat := (m as MeshInstance3D).material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color = Color(0.30, 0.24, 0.16).lerp(Color(0.96, 0.80, 0.30), cur)
				mat.emission_enabled = cur > 0.02
				mat.emission = Color(1.0, 0.82, 0.28)
				mat.emission_energy_multiplier = cur * 1.45 * pulse


func _sync_spikes_and_levers() -> void:
	var reset_lev = _handles.get("reset_lever_spr")
	if reset_lev is Sprite3D:
		var rtex := "prop_medieval_lever_pulled.png" if float(region.reset_lever_pulled_t) > 0.0 else "prop_medieval_lever_idle.png"
		HD2DLib.apply_sprite3d_frame(reset_lev as Sprite3D, assets.get_tex(rtex), rtex, 0.0)

	var spike_lev = _handles.get("spike_lever_spr")
	if spike_lev is Sprite3D:
		var stex := "prop_medieval_lever_pulled.png" if GameState.shrine_spikes_disabled else "prop_medieval_lever_idle.png"
		HD2DLib.apply_sprite3d_frame(spike_lev as Sprite3D, assets.get_tex(stex), stex, 0.15 if not GameState.shrine_spikes_disabled else 0.0)

	var spike_sprs: Array = _handles.get("spike_sprites", [])
	var traps: Array = region.spike_traps
	for i in range(mini(spike_sprs.size(), traps.size())):
		var spr = spike_sprs[i]
		if not (spr is Sprite3D):
			continue
		var s := spr as Sprite3D
		var tr: Dictionary = traps[i]
		var up: bool = region.is_spike_up(tr)
		var warn: bool = region.is_spike_warning(tr)
		var tex_name := "prop_floor_spikes_up.png" if up else "prop_floor_spikes_down.png"
		HD2DLib.apply_sprite3d_frame(s, assets.get_tex(tex_name), tex_name, 0.25 if warn else 0.0, false)
		s.offset = Vector2.ZERO
		if up:
			s.modulate = Color(1.0, 0.90, 0.88)
		elif warn:
			s.modulate = Color(1.0, 0.78, 0.42)
		else:
			s.modulate = Color(0.74, 0.74, 0.80)


func _sync_sanctum_climax(delta: float, t_now: float) -> void:
	_east_seal_open = move_toward(_east_seal_open, 1.0 if GameState.boy_heverlee_relic_found else 0.0, delta * 1.15)
	var seal_node = _handles.get("east_seal_node")
	if seal_node is Node3D:
		var base_z := float(_handles.get("east_seal_closed_z", 0.0))
		(seal_node as Node3D).position.z = base_z - _east_seal_open * 1.98

	var escape_ray = _handles.get("escape_ray")
	if escape_ray is MeshInstance3D:
		(escape_ray as MeshInstance3D).visible = _east_seal_open > 0.25
	var east_stairs = _handles.get("east_stairs_3d")
	if east_stairs is Node3D:
		(east_stairs as Node3D).visible = _east_seal_open > 0.04

	# Sequential Sanctum Column flame ignition on Golden Bond Pulse
	var flames: Array = _handles.get("sanctum_flames", [])
	var pulse_t := float(region.bond_pulse_t)
	for fi in range(flames.size()):
		var fdict: Dictionary = flames[fi]
		var lit := GameState.boy_heverlee_relic_found and (pulse_t < 0.0 or pulse_t >= float(fi) * 0.18)
		var bulb = fdict.get("bulb")
		var halo = fdict.get("halo")
		if bulb is MeshInstance3D:
			(bulb as MeshInstance3D).visible = lit
		if halo is MeshInstance3D:
			var hm := halo as MeshInstance3D
			hm.visible = lit
			if lit:
				var sc := 0.94 + sin(t_now * 6.5 + float(fi) * 1.3) * 0.08
				hm.scale = Vector3(sc, sc, sc)

	# Expanding Golden Bond Pulse Ring
	var ring = _handles.get("pulse_ring")
	if ring is MeshInstance3D:
		var rm := ring as MeshInstance3D
		if pulse_t >= 0.0 and pulse_t < 1.35:
			var frac := pulse_t / 1.35
			rm.visible = true
			var rad := 0.4 + frac * 5.2
			rm.scale = Vector3(rad, 1.0, rad)
			var rmat := rm.material_override as StandardMaterial3D
			if rmat != null:
				rmat.albedo_color = Color(1.0, 0.86, 0.34, (1.0 - frac) * 0.55)
		else:
			rm.visible = false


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
	var candidates: Array = []
	if _active_chamber == 0:
		candidates.append({
			"pos": _to_3d(MapData.RELIEF_POS, 1.35),
			"color": Color(1.0, 0.80, 0.38),
			"energy": 2.4,
			"range": 9.5,
			"attenuation": 1.45,
			"flicker_phase": 0.6,
			"flicker_amp": 0.06,
		})
		candidates.append({
			"pos": _to_3d(MapData.PLATE_POS, 1.05),
			"color": Color(0.98, 0.84, 0.42),
			"energy": 2.2 if bool(region.plate_pressed) else 1.55,
			"range": 8.0,
			"attenuation": 1.5,
			"flicker_phase": -1.0,
		})
	elif _active_chamber == 1:
		candidates.append({
			"pos": _to_3d(MapData.WATERFALL_POS + Vector2(0, 60), 0.75),
			"color": Color(0.42, 0.74, 0.96),
			"energy": 1.65,
			"range": 9.0,
			"attenuation": 1.45,
			"flicker_phase": 1.9,
			"flicker_amp": 0.05,
		})
		if bool(region.sconce_w_lit):
			candidates.append({
				"pos": _to_3d(MapData.SCONCE_W_POS, 1.15),
				"color": Color(1.0, 0.76, 0.30),
				"energy": 2.9,
				"range": 9.5,
				"attenuation": 1.4,
				"flicker_phase": 1.1,
				"flicker_amp": 0.10,
				"priority_bias": 2.0,
			})
		if bool(region.sconce_e_lit):
			candidates.append({
				"pos": _to_3d(MapData.SCONCE_E_POS, 1.15),
				"color": Color(1.0, 0.76, 0.30),
				"energy": 2.9,
				"range": 9.5,
				"attenuation": 1.4,
				"flicker_phase": 2.7,
				"flicker_amp": 0.10,
				"priority_bias": 2.0,
			})
		if not GameState.shrine_secret_chest_open:
			candidates.append({
				"pos": _to_3d(MapData.SECRET_CHEST_POS, 0.95),
				"color": Color(1.0, 0.84, 0.36),
				"energy": 1.75,
				"range": 6.5,
				"attenuation": 1.5,
				"flicker_phase": 3.4,
				"flicker_amp": 0.07,
			})
	else:
		candidates.append({
			"pos": _to_3d(MapData.PEDESTAL_POS, 1.55),
			"color": Color(1.0, 0.86, 0.36),
			"energy": 3.0 if GameState.boy_heverlee_relic_found else 2.6,
			"range": 10.5,
			"attenuation": 1.38,
			"flicker_phase": 2.2,
			"flicker_amp": 0.06,
			"priority_bias": 1.6,
		})
		if GameState.boy_heverlee_relic_found:
			candidates.append({
				"pos": _to_3d(MapData.BACK_STAIRS_RECT.get_center(), 1.45),
				"color": Color(0.88, 0.94, 1.0),
				"energy": 2.6,
				"range": 8.5,
				"attenuation": 1.4,
				"flicker_phase": -1.0,
				"priority_bias": 2.2,
			})
	sync_pooled_lights(candidates, _cam_focus, t_now, 42.0)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.player.position
	if not blocked and not GameState.shrine_gate1_open and ppos.distance_to(region.boulder_pos) <= 46.0:
		var push_k := GameState.get_action_key_label("rope_action")
		var sp_b = _project_world_pt(region.boulder_visual_pos, 1.75)
		if sp_b is Vector2:
			assets.draw_interact_bubble(canvas, sp_b, "[%s] Push Stone Cube" % push_k, font)
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var pid := str(d.get("id", ""))
		if not region.is_portal_unlocked(pid):
			continue
		var r := Rect2(d.get("rect", Rect2()))
		var center := r.get_center()
		if ppos.distance_to(center) <= 82.0:
			var label := str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 1.85)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
