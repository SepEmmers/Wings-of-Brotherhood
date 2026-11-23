extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Virelai Convoy Raid (`anna_ch1_raid`).
## Extends HD2DRegionHost with Captain Anna atop Virelai at FLIGHT_Y = 2.3,
## 2 iron river chain-booms with stone bank piers, 3 armored Blood-Harvest Barges
## with captive dragons, Ward-Bells, expanding 3D TorusMesh sonic shockwave rings,
## player/enemy bolts, hit puffs, and freed ascending wild dragons.

const DioramaBuilder := preload("res://scripts/hd2d/VirelaiConvoyRaidHD2DBuilder.gd")

const FLIGHT_Y := DioramaBuilder.FLIGHT_Y
const MAX_BOOMS := 4
const MAX_BARGES := 4
const MAX_FREED := 4
const MAX_BOLTS := 28
const MAX_PUFFS := 48

var _virelai_spr: Sprite3D
var _anna_rider_spr: Sprite3D

var _boom_slots: Array[Dictionary] = []
var _barge_slots: Array[Dictionary] = []
var _freed_slots: Array[Sprite3D] = []
var _pbolt_slots: Array[MeshInstance3D] = []
var _ebolt_slots: Array[MeshInstance3D] = []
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
	world_3d.name = "VirelaiConvoyRaidDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _compute_camera_focus() -> Dictionary:
	var focus2: Vector2 = Vector2(region.dragon_pos) if region != null else Vector2(1200, 1340)
	return {"pos2": focus2, "focus_y": FLIGHT_Y, "is_dlg": false, "dist_mult": 1.0}


func _on_create_dynamic_actors() -> void:
	_virelai_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_anna_0.png"), "dragon_anna_0.png", 0.072, false, 0.0, true, false)
	world_3d.add_child(_virelai_spr)

	_anna_rider_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_anna_0.png"), "npc_anna_0.png", 0.044, false, 0.0, true, false)
	world_3d.add_child(_anna_rider_spr)

	_boom_slots.clear()
	for _i in range(MAX_BOOMS):
		var root := Node3D.new()
		root.visible = false
		var pier_w := HD2DLib.make_textured_box(Vector3(1.1, 1.8, 1.1), DioramaBuilder.TEX_STONE, 0.7, 0.90)
		pier_w.position = Vector3(-440.0 / px_per_m, 0.55, 0.0)
		root.add_child(pier_w)
		var pier_e := HD2DLib.make_textured_box(Vector3(1.1, 1.8, 1.1), DioramaBuilder.TEX_STONE, 0.7, 0.90)
		pier_e.position = Vector3(440.0 / px_per_m, 0.55, 0.0)
		root.add_child(pier_e)
		var chain := HD2DLib.make_color_box(Vector3(880.0 / px_per_m, 0.16, 0.22), Color(0.24, 0.26, 0.32), 0.45, Color.BLACK, 0.0, 0.65)
		chain.position = Vector3(0.0, DioramaBuilder.WATER_Y + 0.58, 0.0)
		root.add_child(chain)
		var boom_spr := HD2DLib.make_sprite3d(assets.get_tex("prop_river_chain_boom.png"), "prop_river_chain_boom.png", 0.062, true, 0.0, true, false)
		boom_spr.position = Vector3(0.0, DioramaBuilder.WATER_Y + 0.45, 0.0)
		root.add_child(boom_spr)
		world_3d.add_child(root)
		_boom_slots.append({"root": root, "chain": chain, "spr": boom_spr})

	_barge_slots.clear()
	for _i in range(MAX_BARGES):
		var b_root := Node3D.new()
		b_root.visible = false
		var hull := HD2DLib.make_textured_box(Vector3(2.3, 0.75, 4.2), DioramaBuilder.TEX_TIMBER, 0.65, 0.86)
		hull.position = Vector3(0.0, 0.25, 0.0)
		b_root.add_child(hull)
		var deck := HD2DLib.make_textured_box(Vector3(2.05, 0.16, 3.8), DioramaBuilder.TEX_TIMBER, 0.70, 0.84)
		deck.position = Vector3(0.0, 0.68, 0.0)
		b_root.add_child(deck)
		var cage := HD2DLib.make_color_box(Vector3(1.45, 0.95, 1.75), Color(0.22, 0.24, 0.28, 0.55), 0.45, Color.BLACK, 0.0, 0.70)
		cage.position = Vector3(0.0, 1.22, -0.35)
		b_root.add_child(cage)
		var bell := HD2DLib.make_color_box(Vector3(0.42, 0.52, 0.42), Color(0.86, 0.72, 0.34), 0.30, Color(0.96, 0.76, 0.28), 0.65, 0.80)
		bell.position = Vector3(0.38, 1.25, 1.15)
		b_root.add_child(bell)

		var captive_spr := HD2DLib.make_sprite3d(assets.get_tex("dragon_reaper_0.png"), "dragon_reaper_0.png", 0.052, false, 0.0, true, false)
		captive_spr.position = Vector3(0.0, 0.85, -0.35)
		b_root.add_child(captive_spr)

		var wave_ring := _make_torus(0.88, 1.0, Color(0.98, 0.78, 0.24, 0.82), Color(1.0, 0.72, 0.24), 2.2)
		wave_ring.position = Vector3(0.38, 1.15, 1.15)
		wave_ring.visible = false
		b_root.add_child(wave_ring)

		var charge_ring := _make_torus(0.82, 1.0, Color(0.98, 0.44, 0.22, 0.70), Color(0.98, 0.44, 0.22), 1.8)
		charge_ring.position = Vector3(0.38, 1.15, 1.15)
		charge_ring.visible = false
		b_root.add_child(charge_ring)

		world_3d.add_child(b_root)
		_barge_slots.append({
			"root": b_root,
			"hull": hull,
			"cage": cage,
			"bell": bell,
			"captive": captive_spr,
			"wave_ring": wave_ring,
			"charge_ring": charge_ring,
		})

	_freed_slots.clear()
	for _i in range(MAX_FREED):
		var fs := HD2DLib.make_sprite3d(assets.get_tex("dragon_reaper_0.png"), "dragon_reaper_0.png", 0.062, false, 0.0, true, false)
		fs.visible = false
		world_3d.add_child(fs)
		_freed_slots.append(fs)

	_pbolt_slots.clear()
	_ebolt_slots.clear()
	for _i in range(MAX_BOLTS):
		var pb := _make_bolt_mesh(Color(0.96, 0.86, 0.42), 2.0)
		pb.visible = false
		world_3d.add_child(pb)
		_pbolt_slots.append(pb)

		var eb := _make_bolt_mesh(Color(0.98, 0.32, 0.24), 2.2)
		eb.visible = false
		world_3d.add_child(eb)
		_ebolt_slots.append(eb)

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
	tm.rings = 28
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


func _make_bolt_mesh(col: Color, emit_energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = emit_energy
	mi.material_override = mat
	return mi


func _make_puff_sphere() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.50
	sm.radial_segments = 10
	sm.rings = 6
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.98, 0.72, 0.32, 0.75)
	mi.material_override = mat
	return mi


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_virelai(t_now)
	_sync_booms()
	_sync_barges(t_now)
	_sync_freed_dragons(t_now)
	_sync_bolts_and_puffs()
	_sync_lights(t_now)


func _sync_virelai(t_now: float) -> void:
	var vf := int(t_now * 4.2) % 2
	var vname := "dragon_anna_%d.png" % vf
	var dpos := Vector2(region.dragon_pos)
	var bob := sin(t_now * 4.0) * 0.09

	_virelai_spr.visible = true
	_virelai_spr.position = _to_3d(dpos, FLIGHT_Y + bob)
	HD2DLib.apply_sprite3d_frame(_virelai_spr, assets.get_tex(vname, "dragon_anna.png"), vname)
	_virelai_spr.flip_h = cos(float(region.dragon_angle)) < -0.15
	if float(region.barrel_timer) > 0.0:
		_virelai_spr.rotation.z = float(region.barrel_timer) * 18.0
	else:
		_virelai_spr.rotation.z = clampf(-Vector2(region.dragon_vel).x * 0.0005, -0.18, 0.18)
	_virelai_spr.modulate = Color(1.0, 0.5, 0.5) if float(region.hurt_timer) > 0.0 else Color.WHITE

	_anna_rider_spr.visible = true
	var aname := "npc_anna_%d.png" % (int(t_now * 2.0) % 2)
	HD2DLib.apply_sprite3d_frame(_anna_rider_spr, assets.get_tex(aname, "npc_anna_0.png"), aname)
	_anna_rider_spr.position = _virelai_spr.position + Vector3(-0.08, 1.55, 0.14)
	_anna_rider_spr.rotation.z = _virelai_spr.rotation.z * 0.85


func _sync_booms() -> void:
	var booms: Array = region.chain_booms
	for i in range(_boom_slots.size()):
		var slot: Dictionary = _boom_slots[i]
		var root: Node3D = slot["root"]
		if i >= booms.size():
			root.visible = false
			continue
		var bm: Dictionary = booms[i]
		var bp := Vector2(bm["pos"])
		root.visible = true
		root.position = Vector3(0.0, 0.0, (bp.y - DioramaBuilder.ORIGIN_2D.y) / px_per_m)
		var alive := bool(bm["alive"])
		(slot["chain"] as MeshInstance3D).visible = alive
		(slot["spr"] as Sprite3D).visible = alive


func _sync_barges(t_now: float) -> void:
	var barges: Array = region.barges
	var dframe := int(t_now * 4.5) % 2
	for i in range(_barge_slots.size()):
		var slot: Dictionary = _barge_slots[i]
		var b_root: Node3D = slot["root"]
		if i >= barges.size():
			b_root.visible = false
			continue
		var bg: Dictionary = barges[i]
		var bp := Vector2(bg["pos"])
		b_root.visible = true
		var bob := sin(t_now * 1.8 + float(i) * 1.4) * 0.04
		b_root.position = _to_3d(bp, DioramaBuilder.WATER_Y + 0.12 + bob)

		var alive := bool(bg["alive"])
		(slot["cage"] as MeshInstance3D).visible = alive
		(slot["bell"] as MeshInstance3D).visible = alive
		var cap_spr: Sprite3D = slot["captive"]
		cap_spr.visible = alive
		if alive:
			var tname := "%s_%d.png" % [str(bg["tex"]), dframe]
			HD2DLib.apply_sprite3d_frame(cap_spr, assets.get_tex(tname, str(bg["tex"]) + ".png"), tname)

		var hull: MeshInstance3D = slot["hull"]
		if hull.material_override is StandardMaterial3D:
			var hmat := hull.material_override as StandardMaterial3D
			hmat.albedo_color = Color(1.0, 0.45, 0.45) if float(bg.get("flash", 0.0)) > 0.0 else (Color.WHITE if alive else Color(0.28, 0.24, 0.22))

		var wave_ring: MeshInstance3D = slot["wave_ring"]
		var charge_ring: MeshInstance3D = slot["charge_ring"]
		var wave_r: float = float(bg.get("bell_wave_r", 0.0))
		if alive and wave_r > 4.0:
			wave_ring.visible = true
			charge_ring.visible = false
			var r_m := wave_r / px_per_m
			wave_ring.scale = Vector3(r_m, 1.0, r_m)
			var a := clampf(1.0 - wave_r / 240.0, 0.0, 1.0)
			if wave_ring.material_override is StandardMaterial3D:
				(wave_ring.material_override as StandardMaterial3D).albedo_color = Color(0.98, 0.78, 0.24, a * 0.82)
		elif alive and float(bg.get("bell_charge", 0.0)) > 0.0:
			wave_ring.visible = false
			charge_ring.visible = true
			var p := clampf(float(bg["bell_charge"]) / 1.4, 0.0, 1.0)
			var cr_m := (26.0 * (1.2 - p)) / px_per_m
			charge_ring.scale = Vector3(cr_m, 1.0, cr_m)
		else:
			wave_ring.visible = false
			charge_ring.visible = false


func _sync_freed_dragons(t_now: float) -> void:
	var freed: Array = region.freed_dragons
	var dframe := int(t_now * 4.5) % 2
	for i in range(_freed_slots.size()):
		var fs: Sprite3D = _freed_slots[i]
		if i >= freed.size():
			fs.visible = false
			continue
		var wd: Dictionary = freed[i]
		var tname := "%s_%d.png" % [str(wd["tex"]), dframe]
		HD2DLib.apply_sprite3d_frame(fs, assets.get_tex(tname, str(wd["tex"]) + ".png"), tname)
		fs.visible = true
		fs.position = _to_3d(Vector2(wd["pos"]), FLIGHT_Y + 0.65 + sin(t_now * 5.0 + float(i)) * 0.20)


func _sync_bolts_and_puffs() -> void:
	var pbolts: Array = region.player_bolts
	for i in range(_pbolt_slots.size()):
		var pb_mi: MeshInstance3D = _pbolt_slots[i]
		if i >= pbolts.size():
			pb_mi.visible = false
			continue
		var pb: Dictionary = pbolts[i]
		pb_mi.visible = true
		pb_mi.position = _to_3d(Vector2(pb["pos"]), FLIGHT_Y)
		var is_fire := str(pb.get("kind", "bolt")) == "fire"
		var sc := 1.45 if is_fire else 0.85
		pb_mi.scale = Vector3(sc, sc, sc)
		if pb_mi.material_override is StandardMaterial3D:
			var col := Color(0.45, 0.98, 0.64) if is_fire else Color(0.96, 0.86, 0.42)
			var mat := pb_mi.material_override as StandardMaterial3D
			mat.albedo_color = col
			mat.emission = col

	var ebolts: Array = region.enemy_bolts
	for i in range(_ebolt_slots.size()):
		var eb_mi: MeshInstance3D = _ebolt_slots[i]
		if i >= ebolts.size():
			eb_mi.visible = false
			continue
		var eb: Dictionary = ebolts[i]
		eb_mi.visible = true
		eb_mi.position = _to_3d(Vector2(eb["pos"]), FLIGHT_Y)

	var puffs: Array = region.hit_puffs
	for i in range(_puff_slots.size()):
		var pf: MeshInstance3D = _puff_slots[i]
		if i >= puffs.size():
			pf.visible = false
			continue
		var hp: Dictionary = puffs[i]
		var alpha := clampf(float(hp.get("life", 0.0)) / 0.45, 0.0, 1.0)
		pf.visible = alpha > 0.02
		if pf.visible:
			pf.position = _to_3d(Vector2(hp["pos"]), FLIGHT_Y * 0.65)
			var sc := clampf(float(hp.get("sz", 3.5)) * 0.28, 0.3, 1.6)
			pf.scale = Vector3(sc, sc, sc)
			if pf.material_override is StandardMaterial3D:
				var c: Color = hp.get("col", Color(0.98, 0.72, 0.32))
				(pf.material_override as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, alpha)


func _sync_lights(t_now: float) -> void:
	var candidates: Array = []
	for bg: Dictionary in region.barges:
		if bool(bg["alive"]):
			candidates.append({
				"pos": _to_3d(Vector2(bg["pos"]), DioramaBuilder.WATER_Y + 1.4),
				"color": Color(1.0, 0.68, 0.28),
				"energy": 2.4,
				"range": 9.5,
				"attenuation": 1.45,
			})
	for pb: Dictionary in region.player_bolts:
		if str(pb.get("kind", "bolt")) == "fire":
			candidates.append({
				"pos": _to_3d(Vector2(pb["pos"]), FLIGHT_Y),
				"color": Color(0.45, 0.98, 0.64),
				"energy": 2.0,
				"range": 6.5,
				"attenuation": 1.5,
			})
	sync_pooled_lights(candidates, _cam_focus, t_now, 36.0)
