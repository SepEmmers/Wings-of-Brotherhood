extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Virelai Flight (`flight`).
## Extends HD2DRegionHost with high-altitude Virelai + Boy rider sync, 3D golden
## thermal updraft TorusMesh rings, cliff-top ballista wagons + red aim beams,
## flying wild dragons, translucent 3D cloud clusters, bolts/venom beams, and
## Sortie 2 Black Dragon ambush + falling Boy cutscene.

const DioramaBuilder := preload("res://scripts/hd2d/VirelaiFlightHD2DBuilder.gd")
const FIRE_SHADER := preload("res://assets/shaders/hd2d_dragon_fire.gdshader")
const DragonRigLib := preload("res://scripts/hd2d/HD2DDragonRig.gd")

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
	var fy: float = FLIGHT_Y + float(region.get("altitude_offset_m"))
	if bool(region.attack_cutscene_active):
		if bool(region.boy_fall_active) and int(region.attack_stage) >= 2:
			focus2 = Vector2(region.boy_fall_pos)
			fy = maxf(0.4, FLIGHT_Y - float(region.attack_t) * 0.9)
		elif bool(region.blk_visible) and int(region.attack_stage) == 1:
			focus2 = Vector2(region.dragon_pos).lerp(Vector2(region.blk_pos), 0.30)
	return {"pos2": focus2, "focus_y": fy, "is_dlg": false, "dist_mult": 1.0}


func _make_fire_mat(core: Color, mid: Color, edge: Color, spd: float, intens: float, radial: bool = false) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = FIRE_SHADER
	sm.set_shader_parameter("core_color", core)
	sm.set_shader_parameter("mid_color", mid)
	sm.set_shader_parameter("edge_color", edge)
	sm.set_shader_parameter("scroll_speed", spd)
	sm.set_shader_parameter("intensity", intens)
	sm.set_shader_parameter("turbulence", 0.54)
	sm.set_shader_parameter("wave_amp", 0.16 if not radial else 0.05)
	sm.set_shader_parameter("radial_mode", 1.0 if radial else 0.0)
	sm.set_shader_parameter("cone_mode", 0.0 if radial else 1.0)
	return sm


func _build_virelai_fire_rig() -> void:
	_virelai_flame_root = Node3D.new()
	_virelai_flame_root.visible = false
	world_3d.add_child(_virelai_flame_root)

	var core_cm := CylinderMesh.new()
	core_cm.top_radius = 0.44; core_cm.bottom_radius = 0.08; core_cm.height = 1.0
	core_cm.radial_segments = 14; core_cm.rings = 6; core_cm.cap_top = false; core_cm.cap_bottom = false
	var core_mi := MeshInstance3D.new()
	core_mi.mesh = core_cm
	core_mi.material_override = _make_fire_mat(Color(1.0, 0.96, 0.72), Color(1.0, 0.60, 0.12), Color(0.88, 0.20, 0.03), 10.0, 1.30)
	core_mi.position = Vector3(0.0, 0.0, -0.5)
	core_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_virelai_flame_root.add_child(core_mi)

	var outer_cm := CylinderMesh.new()
	outer_cm.top_radius = 0.96; outer_cm.bottom_radius = 0.14; outer_cm.height = 1.0
	outer_cm.radial_segments = 16; outer_cm.rings = 8; outer_cm.cap_top = false; outer_cm.cap_bottom = false
	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = outer_cm
	outer_mi.material_override = _make_fire_mat(Color(1.0, 0.78, 0.26), Color(0.96, 0.34, 0.05), Color(0.66, 0.08, 0.02), 7.8, 1.14)
	outer_mi.position = Vector3(0.0, 0.0, -0.5)
	outer_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_virelai_flame_root.add_child(outer_mi)

	_virelai_flame_impact = Node3D.new()
	_virelai_flame_impact.visible = false
	world_3d.add_child(_virelai_flame_impact)
	var pool_m := PlaneMesh.new()
	pool_m.size = Vector2(3.2, 3.2)
	var pool_mi := MeshInstance3D.new()
	pool_mi.mesh = pool_m
	pool_mi.material_override = _make_fire_mat(Color(1.0, 0.96, 0.72), Color(1.0, 0.48, 0.08), Color(0.84, 0.12, 0.02), 6.2, 1.9, true)
	pool_mi.position = Vector3(0.0, 0.10, 0.0)
	pool_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_virelai_flame_impact.add_child(pool_mi)

	_virelai_flame_light = OmniLight3D.new()
	_virelai_flame_light.light_color = Color(1.0, 0.64, 0.22)
	_virelai_flame_light.light_energy = 4.6
	_virelai_flame_light.omni_range = 15.0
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

	_lock_ring = _make_torus(0.85, 1.02, Color(1.0, 0.82, 0.28, 0.82), Color(1.0, 0.72, 0.20), 2.2)
	_lock_ring.visible = false
	world_3d.add_child(_lock_ring)

	_build_virelai_fire_rig()

	_ring_slots.clear()
	for _i in range(MAX_RINGS):
		var ring := _make_torus(1.05, 1.32, Color(1.0, 0.86, 0.34, 0.90), Color(1.0, 0.78, 0.28), 2.2)
		ring.visible = false
		world_3d.add_child(ring)
		_ring_slots.append(ring)

	var wreck_q := QuadMesh.new()
	wreck_q.size = Vector2(1.35, 1.65)
	wreck_q.subdivide_width = 2; wreck_q.subdivide_depth = 5
	var wreck_fire_mat := _make_fire_mat(Color(1.0, 0.94, 0.62), Color(1.0, 0.46, 0.08), Color(0.84, 0.14, 0.02), 6.2, 1.75)

	_wagon_slots.clear()
	for _i in range(MAX_WAGONS):
		var w_spr := HD2DLib.make_sprite3d(assets.get_tex("prop_ballista_wagon.png"), "prop_ballista_wagon.png", 0.056, true, 0.0, true, true, 0.55, 0.38)
		w_spr.visible = false
		world_3d.add_child(w_spr)

		var beam := HD2DLib.make_color_box(Vector3(0.07, 0.07, 1.0), Color(0.98, 0.26, 0.20, 0.85), 0.3, Color(1.0, 0.25, 0.18), 2.4)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.visible = false
		world_3d.add_child(beam)

		var wfire := Node3D.new()
		wfire.visible = false
		for fi in range(2):
			var fq := MeshInstance3D.new()
			fq.mesh = wreck_q
			fq.material_override = wreck_fire_mat
			fq.position = Vector3(0.0, 0.78, 0.0)
			fq.rotation_degrees = Vector3(0.0, float(fi) * 90.0 + 30.0, 0.0)
			fq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wfire.add_child(fq)
		world_3d.add_child(wfire)
		_wagon_slots.append({"spr": w_spr, "beam": beam, "fire": wfire})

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
	var env: Environment = env_pack.get("env")
	var flash: float = clampf(float(region.storm_flash), 0.0, 1.0)

	if int(region.sortie_id) == 2:
		var top_storm := Color(0.08, 0.11, 0.20).lerp(Color(0.68, 0.78, 0.96), flash * 0.75)
		var hor_storm := Color(0.24, 0.28, 0.38).lerp(Color(0.86, 0.92, 1.0), flash * 0.85)
		HD2DLib.apply_environment_mood(env_pack, top_storm, hor_storm, hor_storm.darkened(0.15), 0.58 + flash * 1.45, Color(0.68, 0.76, 0.94).lerp(Color(0.95, 0.98, 1.0), flash))
		if env != null and not is_equal_approx(env.fog_density, 0.0028):
			env.fog_density = 0.0028
	else:
		HD2DLib.apply_environment_mood(env_pack, Color(0.18, 0.36, 0.62), Color(0.58, 0.70, 0.84), Color(0.52, 0.62, 0.74), 1.15, Color(1.0, 0.94, 0.82))
		if env != null and not is_equal_approx(env.fog_density, 0.0018):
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

	var cur_fly_y := FLIGHT_Y + float(region.get("altitude_offset_m"))
	_virelai_spr.visible = true
	_virelai_spr.position = _to_3d(dpos, cur_fly_y + bob)
	HD2DLib.apply_sprite3d_frame(_virelai_spr, assets.get_tex(vname, "dragon_anna.png"), vname)
	_virelai_spr.flip_h = cos(float(region.dragon_angle)) < -0.15
	if barrel_t > 0.0:
		_virelai_spr.rotation.z = sin(t_now * 28.0) * 0.55
	else:
		_virelai_spr.rotation.z = clampf(-Vector2(region.dragon_vel).x * 0.00055, -0.22, 0.22)

	# Sync Virelai 3D Volumetric Fire Breath Rig
	var bt: float = float(region.get("breath_timer"))
	var show_vf := bt > 0.02 and not bool(region.attack_cutscene_active)
	_virelai_flame_root.visible = show_vf
	_virelai_flame_impact.visible = show_vf
	_virelai_flame_light.visible = show_vf
	if show_vf:
		var btgt: Vector2 = Vector2(region.get("breath_target"))
		var aim2 := (btgt - dpos).normalized() if dpos.distance_to(btgt) > 6.0 else Vector2.from_angle(float(region.dragon_angle))
		var snout3 := _to_3d(dpos + aim2 * 26.0, cur_fly_y + 0.65)
		var imp3 := _to_3d(btgt, _ground_y_at(btgt) + 0.35)
		var d3 := imp3 - snout3
		var jlen := clampf(d3.length(), 2.0, 18.0)
		var end3 := snout3 + d3.normalized() * jlen
		_virelai_flame_root.position = snout3
		_virelai_flame_root.look_at(end3, Vector3.UP)
		var pulse := 1.05 + 0.18 * sin(t_now * 28.0)
		_virelai_flame_root.scale = Vector3(1.25 * pulse, 1.25 * pulse, jlen)
		_virelai_flame_impact.position = end3
		var isc := clampf(bt / 0.25, 0.4, 1.25) * pulse
		_virelai_flame_impact.scale = Vector3(isc, isc, isc)
		_virelai_flame_light.position = snout3.lerp(end3, 0.65) + Vector3(0.0, 1.0, 0.0)
		_virelai_flame_light.light_energy = 5.0 * clampf(bt / 0.25, 0.3, 1.0)

	# Sync Glowing 3D Target Lock-On Reticle
	var lpos: Vector2 = Vector2(region.get("lock_target_pos"))
	if lpos != Vector2.ZERO and not bool(region.attack_cutscene_active):
		_lock_ring.visible = true
		_lock_ring.position = _to_3d(lpos, _ground_y_at(lpos) + 0.22)
		var lsc := 1.25 + 0.14 * sin(t_now * 7.0)
		_lock_ring.scale = Vector3(lsc, 1.0, lsc)
		_lock_ring.rotation.y = t_now * 1.8
	else:
		_lock_ring.visible = false

	# Wingtip Slipstream Ribbons on Virelai during updraft, boost, or barrel-roll!
	var v_hdg: float = float(region.dragon_angle)
	var v_emit := (fast_wing or barrel_t > 0.0 or Vector2(region.dragon_vel).length() > 260.0) and not bool(region.attack_cutscene_active)
	if v_emit:
		var r3 := Vector3(-sin(v_hdg), 0.0, cos(v_hdg))
		var b3 := Vector3(-cos(v_hdg), 0.0, -sin(v_hdg))
		var wy := 1.45 + sin(t_now * 9.0) * 0.28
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
		var vtint := Color(1.0, 0.90, 0.44, 0.72) if float(region.thermal_timer) > 0.0 else Color(0.88, 0.96, 1.0, 0.56)
		DragonRigLib.draw_wingtip_ribbon(_v_ribbon_l_imm, _v_ribbon_mat, _v_trail_l, vtint, 0.13 if barrel_t > 0.0 else 0.10)
		DragonRigLib.draw_wingtip_ribbon(_v_ribbon_r_imm, _v_ribbon_mat, _v_trail_r, vtint, 0.13 if barrel_t > 0.0 else 0.10)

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
		var wfire: Node3D = slot["fire"]
		if i >= wagons.size():
			spr.visible = false
			beam.visible = false
			wfire.visible = false
			continue
		var w: Dictionary = wagons[i]
		var wp := Vector2(w["pos"])
		if not bool(w["alive"]):
			spr.visible = true
			spr.position = _to_3d(wp, _ground_y_at(wp))
			spr.modulate = Color(0.25, 0.22, 0.20, 0.72)
			spr.scale = Vector3(1.0, 0.45, 1.0)
			beam.visible = false
			wfire.visible = true
			wfire.position = _to_3d(wp, _ground_y_at(wp) + 0.12)
			continue
		spr.visible = true
		spr.position = _to_3d(wp, _ground_y_at(wp))
		spr.scale = Vector3.ONE
		spr.modulate = Color(1.0, 0.45, 0.45) if float(w["flash"]) > 0.0 else Color.WHITE
		wfire.visible = false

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
