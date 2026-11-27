extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D stage controller for The Grand Metropolis of Ghent (`ghent_city`, 5760 x 4320).
## Features:
##   - 28-slot nearest-citizen Sprite3D pool (`_townsfolk_sprs`, auto-hidden by RageHD2DRenderer on ragdoll)
##     + 28 handheld night-lantern orbs (`_lantern_orbs`) synced via LivingWorldRoutineHelper.sync_hd2d(...)
##   - WorldClockWeather lantern gain + forge hearth pulse + pooled 6-slot OmniLight3Ds
##   - Animated setpieces: Gravensteen drawbridge, Kraanlei crane jib, Belfry 3D bronze bell swing,
##     Vault breach wall visibility, 3 Leie river barges, 4 bobbing ferry skiffs, moored Scheldt Cog,
##     Kestrel perched sprite, Vrijdagmarkt livestock, Tax-Wagon + guards, Guild-Pit enemies & FX,
##     TOTK SandboxPhysicsHelper props/tethers/fire/blasts, and projected doorway/portal prompts.

const DioramaBuilder := preload("res://scripts/hd2d/GhentCityHD2DBuilder.gd")
const GhentMapData := preload("res://scripts/regions/GhentCityMapData.gd")

const CITIZEN_POOL_SIZE := 28

var _townsfolk_sprs: Array[Sprite3D] = []
var _lantern_orbs: Array[MeshInstance3D] = []
var _livestock_sprs: Array[Sprite3D] = []
var _chicken_nodes: Array[Node3D] = []
var _kestrel_spr: Sprite3D
var _pit_enemy_sprs: Array[Sprite3D] = []
var _wagon_guard_sprs: Array[Sprite3D] = []
var _sandbox_prop_sprs: Array[Sprite3D] = []
var _sandbox_burn_halos: Array[MeshInstance3D] = []
var _tether_meshes: Array[MeshInstance3D] = []
var _fire_halos: Array[MeshInstance3D] = []
var _blast_rings: Array[MeshInstance3D] = []
var _bell_ring_meshes: Array[MeshInstance3D] = []
var _spark_meshes: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 30.0
	default_dist = 24.0
	default_fov_deg = 40.0
	vista_pitch_deg = 35.0
	vista_dist = 46.0
	vista_fov_deg = 44.0
	min_dist = 10.0
	max_dist = 56.0
	boy_base_pixel_size = 0.048
	if cam_3d != null:
		cam_3d.far = 220.0
	world_3d.name = "GhentCityDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	if region != null:
		var zst = region.get("zipline_state")
		if zst is Dictionary and bool(zst.get("active", false)):
			var alt_px: float = float(zst.get("altitude", 84.0))
			return maxf(1.8, alt_px / px_per_m)
		var fst = region.get("ferry_anim")
		if fst is Dictionary and bool(fst.get("active", false)):
			return DioramaBuilder.WATER_Y + 0.34
		if region.has_meta("boat_hop_state"):
			var hs: Dictionary = region.get_meta("boat_hop_state", {})
			if bool(hs.get("active", false)):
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
		if int(region.get_meta("boarded_boat_idx", -1)) >= 0:
			return DioramaBuilder.WATER_Y + 0.42
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _get_boy_carry_fallback_tex() -> String:
	return "prop_crate.png"


func _make_torus_ring(col: Color) -> MeshInstance3D:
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
	rmat.albedo_color = col
	rmi.material_override = rmat
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rmi.visible = false
	world_3d.add_child(rmi)
	return rmi


func _make_chicken_3d() -> Node3D:
	var ch := Node3D.new()
	var body := HD2DLib.make_color_box(Vector3(0.24, 0.22, 0.30), Color(0.95, 0.92, 0.86), 0.84)
	body.position = Vector3(0.0, 0.18, 0.0)
	ch.add_child(body)
	var comb := HD2DLib.make_color_box(Vector3(0.08, 0.09, 0.12), Color(0.86, 0.20, 0.18), 0.78)
	comb.position = Vector3(0.0, 0.33, 0.08)
	ch.add_child(comb)
	var beak := HD2DLib.make_color_box(Vector3(0.06, 0.05, 0.08), Color(0.96, 0.72, 0.20), 0.78)
	beak.position = Vector3(0.0, 0.24, 0.18)
	ch.add_child(beak)
	ch.visible = false
	world_3d.add_child(ch)
	return ch


func _on_create_dynamic_actors() -> void:
	# 1. 28-slot nearest-citizen Sprite3D pool + 28 handheld night-lantern orbs
	_townsfolk_sprs.clear()
	_lantern_orbs.clear()
	var fallback_tex: Texture2D = assets.get_tex("npc_city_burgher_0.png") if assets != null else null
	for _i in range(CITIZEN_POOL_SIZE):
		var spr := HD2DLib.make_sprite3d(fallback_tex, "npc_city_burgher_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		spr.visible = false
		world_3d.add_child(spr)
		_townsfolk_sprs.append(spr)

		var orb := HD2DLib.make_glow_bulb(Vector3.ZERO, 0.095, Color(1.0, 0.80, 0.38), 2.3)
		orb.visible = false
		world_3d.add_child(orb)
		_lantern_orbs.append(orb)

	# 2. Livestock (cows, sheep, pigs as Sprite3D + procedural 3D chickens)
	_livestock_sprs.clear()
	for _li in range(8):
		var lspr := HD2DLib.make_sprite3d(assets.get_tex("animal_sheep.png", "animal_cow.png"), "animal_sheep.png", 0.048, true, 0.0, true, true, 0.36, 0.24)
		lspr.visible = false
		world_3d.add_child(lspr)
		_livestock_sprs.append(lspr)

	_chicken_nodes.clear()
	for _ci in range(4):
		_chicken_nodes.append(_make_chicken_3d())

	# 3. Kestrel Courier Dragon perched at Korenlei/Graslei
	_kestrel_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_greyling_y5_0.png", "dragon_greyling_0.png"), "dragon_greyling_y5_0.png", 0.064, true, 0.0, true, true, 0.42, 0.28)
	_kestrel_spr.position = DioramaBuilder.to_3d(GhentMapData.KESTREL_PERCH_POS, 1.18)
	world_3d.add_child(_kestrel_spr)

	# 4. Guild-Pit Arena enemies & Tax-Wagon Escort Guards
	_pit_enemy_sprs.clear()
	for _ei in range(8):
		var espr := HD2DLib.make_sprite3d(assets.get_tex("npc_city_guard_0.png"), "npc_city_guard_0.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		espr.visible = false
		world_3d.add_child(espr)
		_pit_enemy_sprs.append(espr)

	_wagon_guard_sprs.clear()
	for _wi in range(4):
		var wspr := HD2DLib.make_sprite3d(assets.get_tex("npc_inquisitor.png"), "npc_inquisitor.png", 0.048, true, 0.0, true, true, 0.34, 0.22)
		wspr.visible = false
		world_3d.add_child(wspr)
		_wagon_guard_sprs.append(wspr)

	# 5. SandboxPhysicsHelper dynamic props, burn halos, rope tethers, fire patches & blast shockwaves
	_sandbox_prop_sprs.clear()
	_sandbox_burn_halos.clear()
	for _pi in range(28):
		var pspr := HD2DLib.make_sprite3d(assets.get_tex("prop_crate.png"), "prop_crate.png", 0.046, true)
		pspr.visible = false
		world_3d.add_child(pspr)
		_sandbox_prop_sprs.append(pspr)
		var bh := HD2DLib.make_soft_glow_halo(Vector3.ZERO, 0.72, Color(1.0, 0.50, 0.14), 0.58)
		bh.visible = false
		world_3d.add_child(bh)
		_sandbox_burn_halos.append(bh)

	_tether_meshes.clear()
	for _ti in range(10):
		var tm := HD2DLib.make_color_box(Vector3(0.07, 0.07, 1.0), Color(0.86, 0.72, 0.40), 0.72)
		tm.visible = false
		world_3d.add_child(tm)
		_tether_meshes.append(tm)

	_fire_halos.clear()
	for _fi in range(16):
		var fh := HD2DLib.make_soft_glow_halo(Vector3.ZERO, 1.45, Color(1.0, 0.46, 0.12), 0.62)
		fh.visible = false
		world_3d.add_child(fh)
		_fire_halos.append(fh)

	_blast_rings.clear()
	for _bi in range(6):
		_blast_rings.append(_make_torus_ring(Color(1.0, 0.60, 0.20, 0.80)))

	# 6. Great Bell Roland acoustic waves & combat sparks
	_bell_ring_meshes.clear()
	for _ri in range(4):
		_bell_ring_meshes.append(_make_torus_ring(Color(1.0, 0.88, 0.44, 0.68)))

	_spark_meshes.clear()
	for _si in range(32):
		var smi := HD2DLib.make_color_box(Vector3(0.08, 0.08, 0.08), Color(1.0, 0.82, 0.36), 0.35, Color(1.0, 0.80, 0.34), 2.2)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		world_3d.add_child(smi)
		_spark_meshes.append(smi)


func _get_lantern_gain() -> float:
	var wc = GameState.get("world_clock")
	if wc != null and wc.has_method("get_lantern_gain"):
		return clampf(float(wc.call("get_lantern_gain")), 0.0, 1.5)
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		var wc_node := tree.root.get_node_or_null("WorldClockWeather")
		if wc_node != null and wc_node.has_method("get_lantern_gain"):
			return clampf(float(wc_node.call("get_lantern_gain")), 0.0, 1.5)
	return 0.42


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_citizens_and_livestock(t_now)
	_sync_lighting_and_forge(t_now)
	_sync_world_mechanisms(t_now)
	_sync_barges_skiffs_and_cog(t_now)
	_sync_tax_wagon(t_now)
	_sync_pit_enemies_and_fx(t_now)
	_sync_sandbox_physics(t_now)


func _sync_citizens_and_livestock(t_now: float) -> void:
	var max_d: float = 58.0 if wide_vista else 36.0
	var max_d_sq: float = max_d * max_d

	# 1. Nearest-28 LivingWorldRoutineHelper citizens synced via sync_hd2d(...)
	var lr = region.get("living_routines")
	if lr != null and lr.has_method("sync_hd2d"):
		var all_cits: Array = lr.citizens
		if all_cits.size() <= CITIZEN_POOL_SIZE:
			lr.sync_hd2d(_townsfolk_sprs, _lantern_orbs, self, assets, t_now)
		else:
			var scored: Array = []
			for ci in range(all_cits.size()):
				var c: Dictionary = all_cits[ci]
				var cpos: Vector2 = Vector2(c.get("pos", Vector2.ZERO))
				var p3: Vector3 = DioramaBuilder.to_3d(cpos, DioramaBuilder.ground_y_at(cpos))
				var dsq: float = p3.distance_squared_to(_cam_focus)
				if dsq <= max_d_sq:
					scored.append({"dsq": dsq, "cit": c})
			scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dsq"]) < float(b["dsq"]))
			var nearest: Array[Dictionary] = []
			var cap: int = mini(CITIZEN_POOL_SIZE, scored.size())
			for si in range(cap):
				nearest.append(scored[si]["cit"])
			var saved: Array[Dictionary] = lr.citizens
			lr.citizens = nearest
			lr.sync_hd2d(_townsfolk_sprs, _lantern_orbs, self, assets, t_now)
			lr.citizens = saved
	else:
		# Fallback when region uses townsfolk_states directly: pick 28 nearest citizens
		var states = region.get("townsfolk_states")
		var scored_tf: Array = []
		if states is Array:
			for tf_v in states:
				if not (tf_v is Dictionary):
					continue
				var tf: Dictionary = tf_v
				if int(tf.get("hp", 3)) <= 0:
					continue
				var tpos: Vector2 = Vector2(tf.get("pos", Vector2.ZERO))
				var p3: Vector3 = DioramaBuilder.to_3d(tpos, DioramaBuilder.ground_y_at(tpos))
				var dsq: float = p3.distance_squared_to(_cam_focus)
				if dsq <= max_d_sq:
					scored_tf.append({"dsq": dsq, "tf": tf, "p3": p3})
		scored_tf.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dsq"]) < float(b["dsq"]))
		var gain: float = _get_lantern_gain()
		var right_xz := Vector3(cos(_cam_yaw_cur), 0.0, -sin(_cam_yaw_cur))
		var cap_tf: int = mini(CITIZEN_POOL_SIZE, scored_tf.size())
		for i in range(CITIZEN_POOL_SIZE):
			var spr: Sprite3D = _townsfolk_sprs[i]
			var orb: MeshInstance3D = _lantern_orbs[i]
			if i >= cap_tf:
				spr.visible = false
				orb.visible = false
				continue
			var entry: Dictionary = scored_tf[i]
			var tf: Dictionary = entry["tf"]
			var p3: Vector3 = Vector3(entry["p3"])
			var moving: bool = bool(tf.get("moving", false))
			var phase: float = float(tf.get("phase", 0.0))
			var anim_f: int = (int(t_now * 6.0) % 2) if moving else (int(t_now * 2.1 + phase) % 2)
			var dir2: Vector2 = Vector2(tf.get("dir", Vector2.DOWN))
			var view_face: Vector2 = dir2.rotated(_cam_yaw_cur)
			var flip_x: bool = view_face.x < -0.1
			var tbase: String = String(tf.get("tex", "npc_city_burgher")).replace(".png", "")
			var tname: String = "%s_%d.png" % [tbase, anim_f]
			spr.visible = true
			spr.flip_h = flip_x
			spr.position = p3
			var stun_t: float = float(tf.get("stun_t", 0.0))
			spr.modulate = Color(0.84, 0.82, 0.96) if stun_t > 0.0 else Color.WHITE
			HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(tname, "%s.png" % tbase), tname)

			var carry_l: bool = gain > 0.45 and (moving or String(tf.get("faction", "")) in ["watch", "inquisitor"])
			orb.visible = carry_l
			if carry_l:
				var side: float = -0.28 if flip_x else 0.28
				orb.position = p3 + right_xz * side + Vector3(0.0, 0.72 + sin(t_now * 5.2 + phase) * 0.035, 0.0)

	# 2. Vrijdagmarkt Livestock (cows/sheep/pigs Sprite3D + procedural 3D chickens)
	var animals = region.get("livestock")
	var used_ani: int = 0
	var used_chk: int = 0
	if animals is Array:
		for an_v in animals:
			if not (an_v is Dictionary):
				continue
			var an: Dictionary = an_v
			if bool(an.get("carried", false)):
				continue
			var apos: Vector2 = Vector2(an.get("pos", Vector2.ZERO))
			var p3: Vector3 = DioramaBuilder.to_3d(apos, DioramaBuilder.ground_y_at(apos))
			if p3.distance_squared_to(_cam_focus) > max_d_sq:
				continue
			var tbase: String = String(an.get("tex", "")).replace(".png", "")
			var dir2: Vector2 = Vector2(an.get("dir", Vector2.RIGHT))
			if tbase.is_empty():
				if used_chk < _chicken_nodes.size():
					var ch: Node3D = _chicken_nodes[used_chk]
					used_chk += 1
					ch.visible = true
					var hop: float = absf(sin(t_now * 8.0 + float(an.get("phase", 0.0)))) * 0.08 if bool(an.get("moving", false)) else 0.0
					ch.position = p3 + Vector3(0.0, hop, 0.0)
					if dir2.length_squared() > 0.01:
						ch.rotation.y = atan2(dir2.x, dir2.y)
			elif used_ani < _livestock_sprs.size():
				var lspr: Sprite3D = _livestock_sprs[used_ani]
				used_ani += 1
				var anim_f: int = int(t_now * (5.5 if bool(an.get("moving", false)) else 2.0) + float(an.get("phase", 0.0))) % 2
				var fname: String = "%s_%d.png" % [tbase, anim_f]
				var vf: Vector2 = dir2.rotated(_cam_yaw_cur)
				lspr.visible = true
				lspr.flip_h = vf.x < -0.1
				lspr.position = p3
				HD2DLib.apply_sprite3d_frame(lspr, assets.get_tex(fname, "%s.png" % tbase), fname)
	for r_a in range(used_ani, _livestock_sprs.size()):
		_livestock_sprs[r_a].visible = false
	for r_c in range(used_chk, _chicken_nodes.size()):
		_chicken_nodes[r_c].visible = false


func _sync_lighting_and_forge(t_now: float) -> void:
	var gain: float = _get_lantern_gain()

	# Pulse both Foundry blast hearth and outdoor Anvil Forge embers
	var forge_pulse: float = 2.4 + 0.65 * sin(t_now * 6.4) + 0.25 * cos(t_now * 11.2)
	for fkey: String in ["forge_glow", "anvil_forge_glow"]:
		var fg = _handles.get(fkey)
		if fg is MeshInstance3D:
			var fmat := (fg as MeshInstance3D).material_override as StandardMaterial3D
			if fmat != null:
				fmat.emission_energy_multiplier = forge_pulse

	var candidates: Array = []
	var specs = _handles.get("lantern_specs", [])
	if specs is Array:
		for ld_v in specs:
			if not (ld_v is Dictionary):
				continue
			var ld: Dictionary = ld_v
			var bulb = ld.get("bulb")
			if bulb is MeshInstance3D:
				(bulb as MeshInstance3D).visible = gain > 0.08
			if gain > 0.06:
				candidates.append({
					"pos": Vector3(ld["pos"]),
					"color": Color(ld["color"]),
					"energy": float(ld["energy"]) * gain,
					"range": float(ld["range"]),
					"attenuation": float(ld["attenuation"]),
					"flicker_phase": float(ld["flicker_phase"]),
					"flicker_amp": float(ld["flicker_amp"]),
				})

	if _handles.has("forge_glow_pos"):
		candidates.append({
			"pos": Vector3(_handles["forge_glow_pos"]),
			"color": Color(1.0, 0.46, 0.12),
			"energy": 3.2 * maxf(0.80, gain),
			"range": 12.0,
			"attenuation": 1.45,
			"flicker_phase": 0.7,
			"flicker_amp": 0.14,
			"priority_bias": 2.2,
		})

	# Include active handheld citizen night-lanterns in pooled lights
	if gain > 0.28:
		for oi in range(_lantern_orbs.size()):
			var orb: MeshInstance3D = _lantern_orbs[oi]
			if orb.visible:
				candidates.append({
					"pos": orb.position + Vector3(0.0, 0.16, 0.0),
					"color": Color(1.0, 0.78, 0.38),
					"energy": 1.35 * gain,
					"range": 6.6,
					"attenuation": 1.58,
					"flicker_phase": float(oi) * 0.91,
					"flicker_amp": 0.06,
				})

	# Active TOTK ground fire patches
	var sp = region.get("sandbox_physics")
	if sp != null and sp.fire_patches is Array:
		for fi in range(mini(4, sp.fire_patches.size())):
			var fp: Dictionary = sp.fire_patches[fi]
			candidates.append({
				"pos": DioramaBuilder.to_3d(Vector2(fp["pos"]), 0.65),
				"color": Color(1.0, 0.48, 0.14),
				"energy": 2.8,
				"range": 9.5,
				"attenuation": 1.45,
				"flicker_phase": float(fi) * 1.9,
				"flicker_amp": 0.18,
				"priority_bias": 3.0,
			})

	sync_pooled_lights(candidates, _cam_focus, t_now, 48.0)


func _sync_world_mechanisms(t_now: float) -> void:
	# 1. Animated 3D Gravensteen Drawbridge (0.0 raised -> 1.0 lowered)
	var db_piv = _handles.get("gravensteen_drawbridge_pivot")
	if db_piv is Node3D:
		var db_val = region.get("drawbridge_anim")
		var db_k: float = clampf(float(db_val) if db_val != null else 1.0, 0.0, 1.0)
		(db_piv as Node3D).rotation.x = lerpf(-1.18, 0.0, db_k)

	# 2. Rotating 3D Kraanlei Harbour Crane jib
	var crane_piv = _handles.get("crane_jib_pivot")
	if crane_piv is Node3D:
		var ca = region.get("crane_angle")
		(crane_piv as Node3D).rotation.y = -float(ca) if ca != null else 0.0

	# 3. Ghent Belfry 3D Bronze Bell swing (gentle idle sway, vigorous tolling on bell_wave_rings)
	var bell_piv = _handles.get("belfry_bell_pivot")
	if bell_piv is Node3D:
		var rings = region.get("bell_wave_rings")
		var ringing: bool = rings is Array and not (rings as Array).is_empty()
		var amp: float = 0.42 if ringing else 0.045
		var freq: float = 5.6 if ringing else 1.15
		(bell_piv as Node3D).rotation.z = sin(t_now * freq) * amp

	# 4. Breachable Ghent Vault west brick wall visibility
	var breach_w = _handles.get("vault_breach_wall")
	if breach_w is Node3D:
		(breach_w as Node3D).visible = not bool(region.get("vault_breached"))

	# 5. Kestrel Courier Dragon wing-idle bob on Korenlei Perch
	if _kestrel_spr != null:
		var kf: int = int(t_now * 2.8) % 2
		var kname: String = "dragon_greyling_y5_%d.png" % kf
		_kestrel_spr.position = DioramaBuilder.to_3d(GhentMapData.KESTREL_PERCH_POS, 1.18 + sin(t_now * 2.4) * 0.03)
		HD2DLib.apply_sprite3d_frame(_kestrel_spr, assets.get_tex(kname, "dragon_greyling_0.png"), kname)


func _sync_barges_skiffs_and_cog(t_now: float) -> void:
	var barge_nodes: Array = _handles.get("barge_nodes", [])
	var boats: Array = []
	if region.has_method("get_barges"):
		boats = region.get_barges()
	elif region.has_meta("canal_boats_dyn"):
		boats = region.get_meta("canal_boats_dyn")
	for i in range(mini(barge_nodes.size(), boats.size())):
		var bn: Node3D = barge_nodes[i]
		var bt: Dictionary = boats[i]
		var r: Rect2 = bt["rect"]
		var ph: float = float(bt.get("bob_phase", bt.get("phase", 0.0)))
		var bob_y: float = sin(t_now * 2.1 + ph) * 0.025
		bn.position = DioramaBuilder.to_3d(r.get_center(), DioramaBuilder.WATER_Y + 0.08 + bob_y)
		bn.rotation.z = sin(t_now * 1.5 + ph) * 0.018

	var skiffs: Array = _handles.get("ferry_skiffs", [])
	for si in range(skiffs.size()):
		var sk: Node3D = skiffs[si]
		var sph: float = float(si) * 1.35
		sk.position.y = DioramaBuilder.WATER_Y + 0.08 + sin(t_now * 2.3 + sph) * 0.022
		sk.rotation.z = sin(t_now * 1.6 + sph) * 0.020

	var cog = _handles.get("scheldt_cog")
	if cog is Node3D:
		var cn: Node3D = cog as Node3D
		cn.position.y = DioramaBuilder.WATER_Y + 0.06 + sin(t_now * 1.35) * 0.035
		cn.rotation.z = sin(t_now * 0.95) * 0.022


func _sync_tax_wagon(t_now: float) -> void:
	var wagon_node = _handles.get("tax_wagon_node")
	if not (wagon_node is Node3D):
		return
	var wn: Node3D = wagon_node as Node3D
	var tw = region.get("tax_wagon")
	if not (tw is Dictionary) or (tw as Dictionary).is_empty():
		wn.visible = false
		for ws: Sprite3D in _wagon_guard_sprs:
			ws.visible = false
		return
	var twd: Dictionary = tw
	var wpos: Vector2 = Vector2(twd.get("pos", Vector2(1800.0, 1520.0)))
	var wdir: Vector2 = Vector2(twd.get("dir", Vector2.RIGHT))
	var p3: Vector3 = DioramaBuilder.to_3d(wpos, DioramaBuilder.ground_y_at(wpos))
	var max_d: float = 64.0 if wide_vista else 44.0
	wn.visible = p3.distance_squared_to(_cam_focus) <= max_d * max_d
	if wn.visible:
		wn.position = p3
		if wdir.length_squared() > 0.001:
			wn.rotation.y = atan2(wdir.x, wdir.y)

	var guards: Array = twd.get("guards", []) if twd.get("guards") is Array else []
	var walk_f: int = int(t_now * 4.5) % 2
	for gi in range(_wagon_guard_sprs.size()):
		var gspr: Sprite3D = _wagon_guard_sprs[gi]
		if gi >= guards.size() or not wn.visible:
			gspr.visible = false
			continue
		var g: Dictionary = guards[gi]
		if int(g.get("hp", 1)) <= 0:
			gspr.visible = false
			continue
		var gp: Vector2 = Vector2(g.get("pos", wpos))
		var gdir: Vector2 = Vector2(g.get("dir", wdir)).normalized()
		var vf: Vector2 = gdir.rotated(_cam_yaw_cur)
		var gtex: String = "npc_church_hunter_%d.png" % walk_f
		gspr.visible = true
		gspr.flip_h = vf.x < -0.1
		gspr.position = DioramaBuilder.to_3d(gp, DioramaBuilder.ground_y_at(gp))
		HD2DLib.apply_sprite3d_frame(gspr, assets.get_tex(gtex, "npc_inquisitor.png"), gtex)


func _sync_pit_enemies_and_fx(t_now: float) -> void:
	var walk_f: int = int(t_now * 4.5) % 2
	var enemies = region.get("pit_enemies")
	var ei: int = 0
	if enemies is Array:
		for e_v in enemies:
			if ei >= _pit_enemy_sprs.size() or not (e_v is Dictionary):
				break
			var e: Dictionary = e_v
			if int(e.get("hp", 0)) <= 0:
				continue
			var spr: Sprite3D = _pit_enemy_sprs[ei]
			ei += 1
			var ep: Vector2 = Vector2(e.get("pos", Vector2.ZERO))
			var edir: Vector2 = Vector2(e.get("dir", Vector2.DOWN)).normalized()
			var vf: Vector2 = edir.rotated(_cam_yaw_cur)
			var gtex: String = ("npc_city_guard_%d.png" if String(e.get("kind", "")) == "shield" else "npc_church_hunter_%d.png") % walk_f
			var hurt_t: float = float(e.get("hurt_flash", 0.0))
			var stun_t: float = float(e.get("stun", 0.0))
			spr.visible = true
			spr.flip_h = vf.x < -0.1
			spr.position = DioramaBuilder.to_3d(ep, DioramaBuilder.ground_y_at(ep))
			spr.modulate = Color(1.0, 0.45, 0.45) if hurt_t > 0.0 else (Color(0.84, 0.82, 0.96) if stun_t > 0.0 else Color.WHITE)
			HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(gtex, "npc_city_guard.png"), gtex)
	for rem_e in range(ei, _pit_enemy_sprs.size()):
		_pit_enemy_sprs[rem_e].visible = false

	var sparks = region.get("combat_sparks")
	var sp_n: int = (sparks as Array).size() if sparks is Array else 0
	for si in range(_spark_meshes.size()):
		var smi: MeshInstance3D = _spark_meshes[si]
		if si >= sp_n:
			smi.visible = false
			continue
		var sp: Dictionary = sparks[si]
		var sp_p: Vector2 = Vector2(sp.get("pos", Vector2.ZERO))
		var life_v: float = float(sp.get("t", sp.get("life", 0.0)))
		var max_v: float = maxf(0.01, float(sp.get("max_t", sp.get("max_life", 0.3))))
		var frac: float = clampf(life_v / max_v, 0.0, 1.0)
		smi.visible = true
		smi.position = DioramaBuilder.to_3d(sp_p, DioramaBuilder.ground_y_at(sp_p) + 0.45 + (1.0 - frac) * 0.35)
		smi.scale = Vector3.ONE * (0.5 + frac * 0.7)

	var rings = region.get("bell_wave_rings")
	var r_idx: int = 0
	if rings is Array:
		for br_v in rings:
			if r_idx >= _bell_ring_meshes.size() or not (br_v is Dictionary):
				break
			var br: Dictionary = br_v
			var age: float = float(br.get("age", 0.0))
			if age < 0.0:
				continue
			var max_a: float = maxf(0.1, float(br.get("max_age", 2.4)))
			var max_r: float = float(br.get("max_radius", 260.0))
			var frac: float = clampf(age / max_a, 0.0, 1.0)
			var bpos: Vector2 = Vector2(br.get("pos", Vector2.ZERO))
			var rmi: MeshInstance3D = _bell_ring_meshes[r_idx]
			r_idx += 1
			rmi.visible = true
			rmi.position = DioramaBuilder.to_3d(bpos, 4.5)
			var rad_m: float = (18.0 + frac * max_r) / px_per_m
			rmi.scale = Vector3(rad_m, 0.25, rad_m)
			if rmi.material_override is StandardMaterial3D:
				(rmi.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.88, 0.44, (1.0 - frac) * 0.72)
	for rem_r in range(r_idx, _bell_ring_meshes.size()):
		_bell_ring_meshes[rem_r].visible = false


func _sync_sandbox_physics(t_now: float) -> void:
	var sp = region.get("sandbox_physics")
	if sp == null:
		return
	var max_d: float = 58.0 if wide_vista else 38.0
	var max_d_sq: float = max_d * max_d

	var pi: int = 0
	for p: Dictionary in sp.props:
		if pi >= _sandbox_prop_sprs.size():
			break
		if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
			continue
		var ppos: Vector2 = Vector2(p.get("pos", Vector2.ZERO))
		var zh: float = float(p.get("z_height", 0.0)) / px_per_m
		var gy: float = DioramaBuilder.ground_y_at(ppos)
		if bool(p.get("in_water", false)):
			gy = DioramaBuilder.WATER_Y + 0.06 + sin(t_now * 3.5 + ppos.x) * 0.03
		var p3: Vector3 = DioramaBuilder.to_3d(ppos, gy + zh)
		if p3.distance_squared_to(_cam_focus) > max_d_sq:
			continue
		var pspr: Sprite3D = _sandbox_prop_sprs[pi]
		var bhalo: MeshInstance3D = _sandbox_burn_halos[pi]
		pi += 1
		var ptex: String = String(p.get("tex", "prop_crate.png"))
		pspr.visible = true
		pspr.position = p3
		HD2DLib.apply_sprite3d_frame(pspr, assets.get_tex(ptex, "prop_crate.png"), ptex)
		var burning: bool = float(p.get("burning_t", 0.0)) > 0.0
		bhalo.visible = burning
		if burning:
			var sc: float = 0.85 + 0.25 * sin(t_now * 16.0 + ppos.y)
			bhalo.position = p3 + Vector3(0.0, 0.55, 0.0)
			bhalo.scale = Vector3(sc, sc, sc)
	for rem_p in range(pi, _sandbox_prop_sprs.size()):
		_sandbox_prop_sprs[rem_p].visible = false
		_sandbox_burn_halos[rem_p].visible = false

	var ti: int = 0
	for t: Dictionary in sp.tethers:
		if ti >= _tether_meshes.size():
			break
		var pa: Vector2 = sp._get_endpoint_pos(region, t["a"])
		var pb: Vector2 = sp._get_endpoint_pos(region, t["b"])
		if not pa.is_finite() or not pb.is_finite():
			continue
		var a3: Vector3 = DioramaBuilder.to_3d(pa, DioramaBuilder.ground_y_at(pa) + 0.45)
		var b3: Vector3 = DioramaBuilder.to_3d(pb, DioramaBuilder.ground_y_at(pb) + 0.45)
		var span: Vector3 = b3 - a3
		var dlen: float = span.length()
		if dlen < 0.08:
			continue
		var tm: MeshInstance3D = _tether_meshes[ti]
		ti += 1
		tm.visible = true
		tm.position = (a3 + b3) * 0.5
		var tdir: Vector3 = span / dlen
		var tup: Vector3 = Vector3.FORWARD if absf(tdir.dot(Vector3.UP)) > 0.98 else Vector3.UP
		tm.basis = Basis.looking_at(tdir, tup).scaled(Vector3(1.0, 1.0, dlen))
	for rem_t in range(ti, _tether_meshes.size()):
		_tether_meshes[rem_t].visible = false

	var fi: int = 0
	for fp: Dictionary in sp.fire_patches:
		if fi >= _fire_halos.size():
			break
		var fpos: Vector2 = Vector2(fp.get("pos", Vector2.ZERO))
		var p3: Vector3 = DioramaBuilder.to_3d(fpos, DioramaBuilder.ground_y_at(fpos) + 0.42)
		if p3.distance_squared_to(_cam_focus) > max_d_sq:
			continue
		var fh: MeshInstance3D = _fire_halos[fi]
		fi += 1
		var frac: float = clampf(float(fp.get("t", 1.0)) / maxf(0.1, float(fp.get("max_t", 4.0))), 0.0, 1.0)
		var rad: float = (float(fp.get("radius", 36.0)) / px_per_m) * (0.85 + 0.20 * sin(t_now * 14.0 + fpos.x)) * (0.5 + 0.5 * frac)
		fh.visible = true
		fh.position = p3
		fh.scale = Vector3(rad, rad, rad)
	for rem_f in range(fi, _fire_halos.size()):
		_fire_halos[rem_f].visible = false

	var bi: int = 0
	for bf: Dictionary in sp.blast_fx:
		if bi >= _blast_rings.size():
			break
		var prog: float = 1.0 - clampf(float(bf.get("t", 0.0)) / maxf(0.05, float(bf.get("max_t", 0.45))), 0.0, 1.0)
		var bpos: Vector2 = Vector2(bf.get("pos", Vector2.ZERO))
		var rmi: MeshInstance3D = _blast_rings[bi]
		bi += 1
		rmi.visible = true
		rmi.position = DioramaBuilder.to_3d(bpos, DioramaBuilder.ground_y_at(bpos) + 0.35)
		var rad_m: float = maxf(0.25, (float(bf.get("radius", 120.0)) * prog) / px_per_m)
		rmi.scale = Vector3(rad_m, 0.30, rad_m)
		if rmi.material_override is StandardMaterial3D:
			(rmi.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.58, 0.18, (1.0 - prog) * 0.85)
	for rem_b in range(bi, _blast_rings.size()):
		_blast_rings[rem_b].visible = false


func _on_draw_extra_prompts(canvas: Node2D, font: Font, blocked: bool) -> void:
	if blocked or region == null or region.player == null or assets == null:
		return
	var ppos: Vector2 = region.player.position

	# Walk portals (city gatehouses)
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var r: Rect2 = Rect2(d.get("rect", Rect2()))
		var center: Vector2 = r.get_center()
		if ppos.distance_to(center) <= 104.0:
			var label: String = str(d.get("label", ""))
			if not label.is_empty():
				var sp = _project_world_pt(center, 1.95)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)

	# Interior landmark doorways, culverts & breached vault entry
	var vault_breached: bool = bool(region.get("vault_breached"))
	for dw: Dictionary in GhentMapData.get_interior_doorways():
		var ekind: String = String(dw.get("entry_kind", "door"))
		if ekind == "breach" and not vault_breached:
			continue
		var dr: Rect2 = Rect2(dw["rect"])
		var dctr: Vector2 = dr.get_center()
		if ppos.distance_to(dctr) <= 92.0:
			var dlabel: String = str(dw.get("label", ""))
			if not dlabel.is_empty():
				var dsp = _project_world_pt(dctr, 1.75)
				if dsp is Vector2:
					assets.draw_interact_bubble(canvas, dsp, dlabel, font)
