extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Virelai Convoy Raid (`anna_ch1_raid`).
## Extends HD2DRegionHost with Captain Anna atop Virelai at FLIGHT_Y = 2.3,
## 2 iron river chain-booms with stone bank piers, 3 armored Blood-Harvest Barges
## with captive dragons, Ward-Bells, expanding 3D TorusMesh sonic shockwave rings,
## player/enemy bolts, hit puffs, and freed ascending wild dragons.

const DioramaBuilder := preload("res://scripts/hd2d/VirelaiConvoyRaidHD2DBuilder.gd")
const FIRE_SHADER := preload("res://assets/shaders/hd2d_dragon_fire.gdshader")
const DragonRigLib := preload("res://scripts/hd2d/HD2DDragonRig.gd")

const FLIGHT_Y := DioramaBuilder.FLIGHT_Y
const MAX_BOOMS := 4
const MAX_BARGES := 4
const MAX_FREED := 4
const MAX_BOLTS := 28
const MAX_PUFFS := 48

var _virelai_spr: Sprite3D
var _anna_rider_spr: Sprite3D
var _lock_ring: MeshInstance3D
var _virelai_flame_root: Node3D
var _virelai_flame_impact: Node3D
var _virelai_flame_light: OmniLight3D
var _v_ribbon_l_mi: MeshInstance3D
var _v_ribbon_l_imm: ImmediateMesh
var _v_ribbon_r_mi: MeshInstance3D
var _v_ribbon_r_imm: ImmediateMesh
var _v_ribbon_mat: StandardMaterial3D
var _v_trail_l: Array = []
var _v_trail_r: Array = []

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
	var fy: float = FLIGHT_Y + (float(region.get("altitude_offset_m")) if region != null else 0.0)
	return {"pos2": focus2, "focus_y": fy, "is_dlg": false, "dist_mult": 1.0}


func _make_fire_mat(core: Color, mid: Color, edge: Color, spd: float, intens: float, radial: bool = false) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = FIRE_SHADER
	sm.set_shader_parameter("core_color", core)
	sm.set_shader_parameter("mid_color", mid)
	sm.set_shader_parameter("edge_color", edge)
	sm.set_shader_parameter("scroll_speed", spd)
	sm.set_shader_parameter("intensity", intens)
	sm.set_shader_parameter("turbulence", 0.56)
	sm.set_shader_parameter("wave_amp", 0.16 if not radial else 0.05)
	sm.set_shader_parameter("radial_mode", 1.0 if radial else 0.0)
	sm.set_shader_parameter("cone_mode", 0.0 if radial else 1.0)
	return sm


func _on_create_dynamic_actors() -> void:
	_virelai_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_anna_0.png"), "dragon_anna_0.png", 0.072, false, 0.0, true, false)
	world_3d.add_child(_virelai_spr)

	_anna_rider_spr = HD2DLib.make_sprite3d(assets.get_tex("npc_anna_0.png"), "npc_anna_0.png", 0.044, false, 0.0, true, false)
	world_3d.add_child(_anna_rider_spr)

	_lock_ring = _make_torus(0.95, 1.15, Color(1.0, 0.84, 0.30, 0.86), Color(1.0, 0.72, 0.22), 2.4)
	_lock_ring.visible = false
	world_3d.add_child(_lock_ring)

	# Volumetric Shader Dragonfire Breath Rig for Virelai
	_virelai_flame_root = Node3D.new()
	_virelai_flame_root.visible = false
	world_3d.add_child(_virelai_flame_root)
	var core_cm := CylinderMesh.new()
	core_cm.top_radius = 0.46; core_cm.bottom_radius = 0.08; core_cm.height = 1.0
	core_cm.radial_segments = 14; core_cm.rings = 6; core_cm.cap_top = false; core_cm.cap_bottom = false
	var core_mi := MeshInstance3D.new()
	core_mi.mesh = core_cm
	core_mi.material_override = _make_fire_mat(Color(1.0, 0.96, 0.72), Color(1.0, 0.60, 0.12), Color(0.88, 0.20, 0.03), 10.2, 1.32)
	core_mi.position = Vector3(0.0, 0.0, -0.5)
	core_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_virelai_flame_root.add_child(core_mi)
	var outer_cm := CylinderMesh.new()
	outer_cm.top_radius = 1.05; outer_cm.bottom_radius = 0.15; outer_cm.height = 1.0
	outer_cm.radial_segments = 16; outer_cm.rings = 8; outer_cm.cap_top = false; outer_cm.cap_bottom = false
	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = outer_cm
	outer_mi.material_override = _make_fire_mat(Color(1.0, 0.78, 0.26), Color(0.96, 0.34, 0.05), Color(0.66, 0.08, 0.02), 8.0, 1.15)
	outer_mi.position = Vector3(0.0, 0.0, -0.5)
	outer_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_virelai_flame_root.add_child(outer_mi)

	_virelai_flame_impact = Node3D.new()
	_virelai_flame_impact.visible = false
	world_3d.add_child(_virelai_flame_impact)
	var pool_m := PlaneMesh.new()
	pool_m.size = Vector2(3.4, 3.4)
	var pool_mi := MeshInstance3D.new()
	pool_mi.mesh = pool_m
	pool_mi.material_override = _make_fire_mat(Color(1.0, 0.96, 0.70), Color(1.0, 0.48, 0.08), Color(0.84, 0.12, 0.02), 6.2, 1.95, true)
	pool_mi.position = Vector3(0.0, 0.12, 0.0)
	pool_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_virelai_flame_impact.add_child(pool_mi)

	_virelai_flame_light = OmniLight3D.new()
	_virelai_flame_light.light_color = Color(1.0, 0.62, 0.20)
	_virelai_flame_light.light_energy = 5.2
	_virelai_flame_light.omni_range = 16.0
	_virelai_flame_light.shadow_enabled = false
	_virelai_flame_light.visible = false
	world_3d.add_child(_virelai_flame_light)

	_v_ribbon_mat = StandardMaterial3D.new()
	_v_ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_v_ribbon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_v_ribbon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_v_ribbon_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_v_ribbon_mat.vertex_color_use_as_albedo = true
	_v_ribbon_l_imm = ImmediateMesh.new()
	_v_ribbon_l_mi = MeshInstance3D.new()
	_v_ribbon_l_mi.mesh = _v_ribbon_l_imm
	_v_ribbon_l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_v_ribbon_l_mi.visible = false
	world_3d.add_child(_v_ribbon_l_mi)
	_v_ribbon_r_imm = ImmediateMesh.new()
	_v_ribbon_r_mi = MeshInstance3D.new()
	_v_ribbon_r_mi.mesh = _v_ribbon_r_imm
	_v_ribbon_r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_v_ribbon_r_mi.visible = false
	world_3d.add_child(_v_ribbon_r_mi)

	var deck_fire_q := QuadMesh.new()
	deck_fire_q.size = Vector2(1.85, 2.15)
	deck_fire_q.subdivide_width = 2; deck_fire_q.subdivide_depth = 6
	var deck_fire_mat := _make_fire_mat(Color(1.0, 0.94, 0.60), Color(1.0, 0.44, 0.08), Color(0.82, 0.12, 0.02), 6.4, 1.80)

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

		var deck_fire := Node3D.new()
		deck_fire.position = Vector3(0.0, 0.78, 0.0)
		deck_fire.visible = false
		for fi in range(2):
			var dfq := MeshInstance3D.new()
			dfq.mesh = deck_fire_q
			dfq.material_override = deck_fire_mat
			dfq.position = Vector3(0.0, 0.95, 0.0)
			dfq.rotation_degrees = Vector3(0.0, float(fi) * 90.0 + 25.0, 0.0)
			dfq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			deck_fire.add_child(dfq)
		b_root.add_child(deck_fire)

		var hp_bg := HD2DLib.make_color_box(Vector3(1.8, 0.16, 0.10), Color(0.10, 0.08, 0.12, 0.88), 0.2)
		hp_bg.position = Vector3(0.0, 2.35, 0.0)
		hp_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_root.add_child(hp_bg)
		var hp_fill := HD2DLib.make_color_box(Vector3(1.68, 0.11, 0.12), Color(0.96, 0.34, 0.22), 0.2, Color(1.0, 0.36, 0.20), 1.4)
		hp_fill.position = Vector3(0.0, 2.35, 0.02)
		hp_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_root.add_child(hp_fill)

		world_3d.add_child(b_root)
		_barge_slots.append({
			"root": b_root,
			"hull": hull,
			"cage": cage,
			"bell": bell,
			"captive": captive_spr,
			"wave_ring": wave_ring,
			"charge_ring": charge_ring,
			"deck_fire": deck_fire,
			"hp_bg": hp_bg,
			"hp_fill": hp_fill,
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
	var cm := CylinderMesh.new()
	cm.top_radius = 0.04
	cm.bottom_radius = 0.14
	cm.height = 0.85
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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
	var vf := int(t_now * (8.0 if float(region.get("surge_timer")) > 0.0 else 4.5)) % 2
	var vname := "dragon_anna_%d.png" % vf
	var dpos := Vector2(region.dragon_pos)
	var bob := sin(t_now * 4.0) * 0.09
	var cur_fly_y := FLIGHT_Y + float(region.get("altitude_offset_m"))

	_virelai_spr.visible = true
	_virelai_spr.position = _to_3d(dpos, cur_fly_y + bob)
	HD2DLib.apply_sprite3d_frame(_virelai_spr, assets.get_tex(vname, "dragon_anna.png"), vname)
	_virelai_spr.flip_h = cos(float(region.dragon_angle)) < -0.15
	if float(region.barrel_timer) > 0.0:
		_virelai_spr.rotation.z = float(region.barrel_timer) * 18.0
	else:
		_virelai_spr.rotation.z = clampf(-Vector2(region.dragon_vel).x * 0.00055, -0.22, 0.22)
	_virelai_spr.modulate = Color(1.0, 0.5, 0.5) if float(region.hurt_timer) > 0.0 else Color.WHITE

	_anna_rider_spr.visible = true
	var aname := "npc_anna_%d.png" % (int(t_now * 2.0) % 2)
	HD2DLib.apply_sprite3d_frame(_anna_rider_spr, assets.get_tex(aname, "npc_anna_0.png"), aname)
	_anna_rider_spr.position = _virelai_spr.position + Vector3(-0.08, 1.55, 0.14)
	_anna_rider_spr.rotation.z = _virelai_spr.rotation.z * 0.85

	# Sync Virelai 3D Volumetric Dragonfire Strafe
	var bt: float = float(region.get("breath_timer"))
	var show_vf := bt > 0.02
	_virelai_flame_root.visible = show_vf
	_virelai_flame_impact.visible = show_vf
	_virelai_flame_light.visible = show_vf
	if show_vf:
		var btgt: Vector2 = Vector2(region.get("breath_target"))
		var aim2 := (btgt - dpos).normalized() if dpos.distance_to(btgt) > 6.0 else Vector2.from_angle(float(region.dragon_angle))
		var snout3 := _to_3d(dpos + aim2 * 26.0, cur_fly_y + 0.55)
		var imp3 := _to_3d(btgt, DioramaBuilder.WATER_Y + 0.72)
		var d3 := imp3 - snout3
		var jlen := clampf(d3.length(), 2.0, 18.0)
		var end3 := snout3 + d3.normalized() * jlen
		_virelai_flame_root.position = snout3
		_virelai_flame_root.look_at(end3, Vector3.UP)
		var pulse := 1.05 + 0.18 * sin(t_now * 28.0)
		_virelai_flame_root.scale = Vector3(1.30 * pulse, 1.30 * pulse, jlen)
		_virelai_flame_impact.position = end3
		var isc := clampf(bt / 0.25, 0.45, 1.30) * pulse
		_virelai_flame_impact.scale = Vector3(isc, isc, isc)
		_virelai_flame_light.position = snout3.lerp(end3, 0.65) + Vector3(0.0, 1.0, 0.0)
		_virelai_flame_light.light_energy = 5.4 * clampf(bt / 0.25, 0.3, 1.0)

	# Sync Glowing 3D Target Lock-On Ring
	var lpos: Vector2 = Vector2(region.get("lock_target_pos"))
	if lpos != Vector2.ZERO:
		_lock_ring.visible = true
		_lock_ring.position = _to_3d(lpos, DioramaBuilder.WATER_Y + 0.85)
		var lsc := 1.35 + 0.14 * sin(t_now * 7.2)
		_lock_ring.scale = Vector3(lsc, 1.0, lsc)
		_lock_ring.rotation.y = t_now * 2.0
	else:
		_lock_ring.visible = false

	# Wingtip Slipstream Ribbons on Virelai during boost, sonic surge, or barrel-roll!
	var v_hdg: float = float(region.dragon_angle)
	var v_surge: bool = float(region.get("surge_timer")) > 0.0
	var v_emit := v_surge or float(region.barrel_timer) > 0.0 or Vector2(region.dragon_vel).length() > 240.0
	if v_emit:
		var r3 := Vector3(-sin(v_hdg), 0.0, cos(v_hdg))
		var b3 := Vector3(-cos(v_hdg), 0.0, -sin(v_hdg))
		var wy := 1.45 + sin(t_now * 8.5) * 0.26
		var tl := _virelai_spr.position - r3 * 1.95 + b3 * 0.45 + Vector3(0.0, wy, 0.0)
		var tr := _virelai_spr.position + r3 * 1.95 + b3 * 0.45 + Vector3(0.0, wy, 0.0)
		if _v_trail_l.is_empty() or (_v_trail_l[_v_trail_l.size() - 1] as Vector3).distance_to(tl) > 0.25:
			_v_trail_l.append(tl)
			_v_trail_r.append(tr)
			if _v_trail_l.size() > 14:
				_v_trail_l.pop_front()
				_v_trail_r.pop_front()
	elif not _v_trail_l.is_empty():
		_v_trail_l.pop_front()
		_v_trail_r.pop_front()
	var show_vr := _v_trail_l.size() >= 2
	_v_ribbon_l_mi.visible = show_vr
	_v_ribbon_r_mi.visible = show_vr
	if show_vr:
		var vtint := Color(1.0, 0.88, 0.40, 0.74) if v_surge else Color(0.86, 0.94, 1.0, 0.56)
		DragonRigLib.draw_wingtip_ribbon(_v_ribbon_l_imm, _v_ribbon_mat, _v_trail_l, vtint, 0.13 if float(region.barrel_timer) > 0.0 else 0.10)
		DragonRigLib.draw_wingtip_ribbon(_v_ribbon_r_imm, _v_ribbon_mat, _v_trail_r, vtint, 0.13 if float(region.barrel_timer) > 0.0 else 0.10)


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

		var deck_fire: Node3D = slot["deck_fire"]
		deck_fire.visible = (not alive) or float(bg.get("burn_t", 0.0)) > 0.0
		var hp_bg: MeshInstance3D = slot["hp_bg"]
		var hp_fill: MeshInstance3D = slot["hp_fill"]
		hp_bg.visible = alive
		hp_fill.visible = alive
		if alive:
			var hp_frac := clampf(float(bg.get("hp", 1)) / maxf(1.0, float(bg.get("max_hp", 3))), 0.05, 1.0)
			hp_bg.rotation.y = _cam_yaw_cur
			hp_fill.rotation.y = _cam_yaw_cur
			hp_fill.scale = Vector3(hp_frac, 1.0, 1.0)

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
	var cur_fly_y := FLIGHT_Y + float(region.get("altitude_offset_m"))
	var pbolts: Array = region.player_bolts
	for i in range(_pbolt_slots.size()):
		var pb_mi: MeshInstance3D = _pbolt_slots[i]
		if i >= pbolts.size():
			pb_mi.visible = false
			continue
		var pb: Dictionary = pbolts[i]
		pb_mi.visible = true
		pb_mi.position = _to_3d(Vector2(pb["pos"]), cur_fly_y)
		var bdir := Vector2(pb.get("dir", Vector2.UP))
		pb_mi.rotation = Vector3(0.0, -bdir.angle(), -PI * 0.5)
		var is_fire := str(pb.get("kind", "bolt")) == "fire"
		var sc := 1.45 if is_fire else 0.92
		pb_mi.scale = Vector3(sc, sc * 1.45, sc)
		if pb_mi.material_override is StandardMaterial3D:
			var col := Color(1.0, 0.68, 0.20) if is_fire else Color(0.98, 0.90, 0.48)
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
		eb_mi.position = _to_3d(Vector2(eb["pos"]), cur_fly_y)
		var edir := Vector2(eb.get("dir", Vector2.DOWN))
		eb_mi.rotation = Vector3(0.0, -edir.angle(), -PI * 0.5)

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
