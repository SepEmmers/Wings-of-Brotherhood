class_name CorridorTraffic3D
extends Node3D

## Traveling Steenweg Caravans & Roadside Encounters along Corridors A, B, and C:
##   - 3 Horse-Drawn Merchant Wagons (Bruges<->Ghent, Ghent<->Brabant, Brabant<->Heverlee)
##     with spinning wheels, canvas tilt cover, glowing carriage lantern, animated draft horse,
##     walkable AnimatableBody3D wagon bed (player can hop aboard for a free ride!),
##     automatic braking when the player steps into the road, and [E] barter/news interaction.
##   - 2 Wandering Mendicant Friars walking the road verge with [E] rumors & trail blessing.
##   - 2 Inquisitor Tax Patrols (2-man halberdier/inquisitor squads) reacting to Wanted/Dragon heat.

signal traffic_notice(text: String)

const ACTIVE_VISUAL_DIST := 250.0

var _overworld = null
var _corridors = null
var _loader = null
var _mat_cache: Dictionary = {}

var wagons: Array[Dictionary] = []
var friars: Array[Dictionary] = []
var patrols: Array[Dictionary] = []
var _elapsed: float = 0.0
var _bark_cd: float = 0.0


func setup(overworld_ref, corridors_ref, asset_loader) -> void:
	name = "CorridorTraffic3D"
	for ch in get_children():
		ch.queue_free()
	_overworld = overworld_ref
	_corridors = corridors_ref
	_loader = asset_loader
	wagons.clear()
	friars.clear()
	patrols.clear()

	# 1. Three Horse-Drawn Merchant Wagons traveling Corridors A, B, and C
	_spawn_merchant_wagon("Caravan_CorridorA_Wool", -502.0, -352.0, -455.0, 1.0, 3.25, "Wool-Factor Willem", "Wool bales bound for Ghent Guildhall.")
	_spawn_merchant_wagon("Caravan_CorridorB_Grain", -46.0, 112.0, 18.0, -1.0, 3.05, "Grain-Carter Joost", "Barley sacks out of Brabant Mill-Weir.")
	_spawn_merchant_wagon("Caravan_CorridorC_Cider", 528.0, 648.0, 580.0, 1.0, 2.95, "Cider-Merchant Berten", "Casks from Heverlee orchards.")

	# 2. Two Wandering Mendicant Friars along Corridors A and C
	_spawn_wandering_friar(
		"Friar_CorridorA", -498.0, -358.0, -408.0, -1.0, 1.45,
		"Brother Anselm",
		"Keep to the south reeds if the Catchpoles block the bridge. They hate wet boots.",
		"char_willem_3d"
	)
	_spawn_wandering_friar(
		"Friar_CorridorC", 534.0, 646.0, 608.0, -1.0, 1.40,
		"Brother Matthys",
		"Heverlee's bells ring sweet at dusk, lad. Take a crust of rye for the road.",
		"char_villager_3d"
	)

	# 3. Two Inquisitor Tax Patrols marching along Corridors A and B
	_spawn_inquisitor_patrol("Patrol_CorridorA_Tax", -496.0, -360.0, -384.0, -1.0, 1.85, "Corridor A Tax Patrol")
	_spawn_inquisitor_patrol("Patrol_CorridorB_Tax", -44.0, 110.0, 68.0, 1.0, 1.90, "Brabant Highway Patrol")


func _sample_road_pos(wx: float, z_offset: float = 0.0) -> Vector3:
	var rz := 6.0
	if _corridors != null and _corridors.has_method("_road_z_for_x"):
		rz = float(_corridors._road_z_for_x(wx))
	var wz := rz + z_offset
	var wy := 0.5
	if _overworld != null and _overworld.has_method("sample_ground_y"):
		wy = float(_overworld.sample_ground_y(wx, wz))
	elif _corridors != null and _corridors.has_method("sample_corridor_ground_y"):
		wy = float(_corridors.sample_corridor_ground_y(wx, wz))
	# Elevate cleanly across the two stone culvert bridges on Corridors A (-428) and B (+35)
	if absf(wx - (-428.0 + 5.5 * sin(wz * 0.018))) < 11.2 and absf(wz - rz) < 4.5:
		var t_br := clampf(1.0 - absf(wx - (-428.0 + 5.5 * sin(wz * 0.018))) / 11.2, 0.0, 1.0)
		wy = maxf(wy, 0.85 + 0.38 * sin(t_br * PI))
	elif absf(wx - (35.0 + 6.5 * cos(wz * 0.015))) < 10.0 and absf(wz - rz) < 4.5:
		var t_br2 := clampf(1.0 - absf(wx - (35.0 + 6.5 * cos(wz * 0.015))) / 10.0, 0.0, 1.0)
		wy = maxf(wy, 0.92 + 0.38 * sin(t_br2 * PI))
	return Vector3(wx, wy, wz)


func _make_mat(key: String, col: Color, rough: float = 0.86, metal: float = 0.0, emit_col: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_e
	_mat_cache[key] = m
	return m


func _mark_exempt(node: Node) -> void:
	node.set_meta("col_audit_exempt", true)
	node.set_meta("zfight_ignore", true)
	for ch in node.get_children():
		_mark_exempt(ch)


func _add_mesh(parent: Node3D, mname: String, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = mname
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _play_relaxed_anim(model_root: Node, anim_candidates: Array[String]) -> void:
	if model_root == null:
		return
	var ap: AnimationPlayer = model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		for ch in model_root.find_children("*", "AnimationPlayer", true, false):
			ap = ch as AnimationPlayer
			break
	if ap == null:
		return
	var avail := ap.get_animation_list()
	for cand in anim_candidates:
		for a_name in avail:
			if str(a_name).to_lower().find(cand) != -1:
				var anim := ap.get_animation(a_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
				ap.play(a_name)
				return
	if avail.size() > 0:
		ap.play(avail[0])


func _spawn_merchant_wagon(
	wname: String,
	x_min: float,
	x_max: float,
	start_x: float,
	dir_x: float,
	speed: float,
	driver_name: String,
	cargo_desc: String
) -> void:
	var root := AnimatableBody3D.new()
	root.name = wname
	root.sync_to_physics = false
	add_child(root)

	var mat_oak := _make_mat("WagonOak", Color(0.42, 0.27, 0.15), 0.88)
	var mat_dark := _make_mat("WagonDark", Color(0.24, 0.16, 0.10), 0.90)
	var mat_iron := _make_mat("WagonIron", Color(0.20, 0.21, 0.24), 0.48, 0.72)
	var mat_canvas := _make_mat("WagonCanvas", Color(0.70, 0.63, 0.50), 0.94)
	var mat_horse := _make_mat("WagonHorse", Color(0.32, 0.20, 0.12), 0.82)
	var mat_mane := _make_mat("WagonMane", Color(0.14, 0.10, 0.08), 0.92)
	var mat_lantern := _make_mat("WagonLantern", Color(1.0, 0.80, 0.38), 0.38, 0.0, Color(1.0, 0.70, 0.24), 1.55)

	# Walkable wagon bed collision so the player can hop onto the back and hitch a ride!
	var bed_col := CollisionShape3D.new()
	var bed_sh := BoxShape3D.new()
	bed_sh.size = Vector3(1.85, 0.30, 3.10)
	bed_col.shape = bed_sh
	bed_col.position = Vector3(0.0, 0.88, -0.35)
	root.add_child(bed_col)

	# Wagon bed & timber sideboards (local +Z = forward!)
	var bed_m := BoxMesh.new()
	bed_m.size = Vector3(1.82, 0.22, 3.45)
	_add_mesh(root, "WagonBed", bed_m, Vector3(0.0, 0.86, -0.15), mat_oak)

	var side_m := BoxMesh.new()
	side_m.size = Vector3(0.10, 0.66, 3.05)
	_add_mesh(root, "SideL", side_m, Vector3(-0.88, 1.24, -0.35), mat_dark)
	_add_mesh(root, "SideR", side_m, Vector3(0.88, 1.24, -0.35), mat_dark)

	# Driver bench set behind the footboard, plus low front dashboard rail (driver stands cleanly on footboard — ZERO bench clipping!)
	var bench_m := BoxMesh.new()
	bench_m.size = Vector3(1.76, 0.16, 0.42)
	_add_mesh(root, "DriverBench", bench_m, Vector3(0.0, 1.28, 0.62), mat_oak)
	var dash_m := BoxMesh.new()
	dash_m.size = Vector3(1.82, 0.54, 0.10)
	_add_mesh(root, "FrontDashboard", dash_m, Vector3(0.0, 1.22, 1.52), mat_dark)

	# Arched Flemish linen tilt canopy over rear cargo half
	var canopy_m := CylinderMesh.new()
	canopy_m.top_radius = 0.96
	canopy_m.bottom_radius = 0.96
	canopy_m.height = 2.05
	canopy_m.radial_segments = 10
	_add_mesh(root, "TiltCanopy", canopy_m, Vector3(0.0, 1.88, -0.78), mat_canvas, Vector3(90.0, 0.0, 0.0))

	# Stacked barrels & crates visible inside the rear bed
	var cask_m := CylinderMesh.new()
	cask_m.top_radius = 0.28
	cask_m.bottom_radius = 0.30
	cask_m.height = 0.72
	cask_m.radial_segments = 8
	_add_mesh(root, "CargoCask1", cask_m, Vector3(-0.42, 1.34, -1.20), mat_oak)
	_add_mesh(root, "CargoCask2", cask_m, Vector3(0.38, 1.34, -1.28), mat_dark)
	var crate_m := BoxMesh.new()
	crate_m.size = Vector3(0.68, 0.54, 0.68)
	_add_mesh(root, "CargoCrate", crate_m, Vector3(0.02, 1.26, -0.36), mat_oak)

	# Four spoked wheels that spin dynamically with distance rolled
	var wheels: Array[Node3D] = []
	var wheel_offsets := [
		Vector3(-1.00, 0.56, 0.62),
		Vector3(1.00, 0.56, 0.62),
		Vector3(-1.00, 0.64, -1.22),
		Vector3(1.00, 0.64, -1.22),
	]
	for wi in range(wheel_offsets.size()):
		var wp := Node3D.new()
		wp.name = "WheelPivot_%d" % wi
		wp.position = wheel_offsets[wi]
		root.add_child(wp)
		var rad := 0.56 if wi < 2 else 0.64
		var rim_m := CylinderMesh.new()
		rim_m.top_radius = rad
		rim_m.bottom_radius = rad
		rim_m.height = 0.11
		rim_m.radial_segments = 12
		_add_mesh(wp, "Rim", rim_m, Vector3.ZERO, mat_dark, Vector3(0.0, 0.0, 90.0))
		var spk_m := BoxMesh.new()
		spk_m.size = Vector3(0.14, rad * 1.85, 0.09)
		_add_mesh(wp, "SpokeA", spk_m, Vector3.ZERO, mat_iron)
		_add_mesh(wp, "SpokeB", spk_m, Vector3.ZERO, mat_iron, Vector3(90.0, 0.0, 0.0))
		wheels.append(wp)

	# Wrought-iron bracket post & swaying carriage lantern mounted solidly to front-left dashboard corner
	var lpost_m := CylinderMesh.new()
	lpost_m.top_radius = 0.032
	lpost_m.bottom_radius = 0.038
	lpost_m.height = 0.86
	lpost_m.radial_segments = 6
	_add_mesh(root, "LanternPost", lpost_m, Vector3(-0.90, 1.62, 1.32), mat_iron)
	var larm_m := BoxMesh.new()
	larm_m.size = Vector3(0.28, 0.05, 0.05)
	_add_mesh(root, "LanternBracket", larm_m, Vector3(-1.02, 2.02, 1.32), mat_iron)
	var lantern_pivot := Node3D.new()
	lantern_pivot.name = "CarriageLantern"
	lantern_pivot.position = Vector3(-1.12, 2.00, 1.32)
	root.add_child(lantern_pivot)
	var lcap := CylinderMesh.new()
	lcap.top_radius = 0.03
	lcap.bottom_radius = 0.12
	lcap.height = 0.10
	lcap.radial_segments = 6
	_add_mesh(lantern_pivot, "Cap", lcap, Vector3(0.0, -0.04, 0.0), mat_iron)
	var lbox := BoxMesh.new()
	lbox.size = Vector3(0.15, 0.22, 0.15)
	_add_mesh(lantern_pivot, "Glass", lbox, Vector3(0.0, -0.18, 0.0), mat_lantern)
	var llight := OmniLight3D.new()
	llight.light_color = Color(1.0, 0.76, 0.38)
	llight.light_energy = 0.95
	llight.omni_range = 8.5
	llight.shadow_enabled = false
	llight.position = Vector3(0.0, -0.18, 0.0)
	lantern_pivot.add_child(llight)

	# Twin timber harness shafts connecting wagon to draft horse
	var shaft_m := BoxMesh.new()
	shaft_m.size = Vector3(0.09, 0.09, 2.35)
	_add_mesh(root, "ShaftL", shaft_m, Vector3(-0.46, 0.96, 2.25), mat_dark)
	_add_mesh(root, "ShaftR", shaft_m, Vector3(0.46, 0.96, 2.25), mat_dark)

	# Animated Flemish Draft Horse pulling the wagon (+Z = forward!)
	var horse_root := Node3D.new()
	horse_root.name = "DraftHorse"
	horse_root.position = Vector3(0.0, 0.0, 2.75)
	root.add_child(horse_root)
	var hbody := BoxMesh.new()
	hbody.size = Vector3(0.76, 0.74, 1.62)
	_add_mesh(horse_root, "Torso", hbody, Vector3(0.0, 1.16, 0.0), mat_horse)
	var hneck_pivot := Node3D.new()
	hneck_pivot.position = Vector3(0.0, 1.38, 0.68)
	horse_root.add_child(hneck_pivot)
	var hneck := BoxMesh.new()
	hneck.size = Vector3(0.36, 0.68, 0.44)
	_add_mesh(hneck_pivot, "Neck", hneck, Vector3(0.0, 0.26, 0.16), mat_horse, Vector3(26.0, 0.0, 0.0))
	var hhead := BoxMesh.new()
	hhead.size = Vector3(0.30, 0.30, 0.56)
	_add_mesh(hneck_pivot, "Head", hhead, Vector3(0.0, 0.54, 0.42), mat_horse, Vector3(14.0, 0.0, 0.0))
	var hmane := BoxMesh.new()
	hmane.size = Vector3(0.14, 0.62, 0.16)
	_add_mesh(hneck_pivot, "Mane", hmane, Vector3(0.0, 0.32, 0.02), mat_mane, Vector3(24.0, 0.0, 0.0))
	var htail := BoxMesh.new()
	htail.size = Vector3(0.14, 0.68, 0.16)
	_add_mesh(horse_root, "Tail", htail, Vector3(0.0, 0.96, -0.84), mat_mane, Vector3(-16.0, 0.0, 0.0))

	var legs: Array[Node3D] = []
	var leg_m := BoxMesh.new()
	leg_m.size = Vector3(0.16, 0.84, 0.18)
	for lpos in [
		Vector3(-0.24, 0.86, 0.56), Vector3(0.24, 0.86, 0.56),
		Vector3(-0.24, 0.86, -0.58), Vector3(0.24, 0.86, -0.58),
	]:
		var lp := Node3D.new()
		lp.position = lpos
		horse_root.add_child(lp)
		_add_mesh(lp, "Leg", leg_m, Vector3(0.0, -0.42, 0.0), mat_horse)
		legs.append(lp)

	# Merchant driver standing cleanly on the front footboard ahead of the bench (zero bench clipping, natural idle pose)
	if _loader != null and _loader.has_method("instantiate_glb"):
		var drv: Node3D = _loader.instantiate_glb("char_vos_3d")
		if drv != null:
			drv.name = "Driver"
			drv.position = Vector3(0.24, 0.97, 1.12)
			drv.scale = Vector3.ONE * 0.95
			root.add_child(drv)
			_play_relaxed_anim(drv, ["idle", "stand"])

	_mark_exempt(root)
	var init_lane_z := 0.95 * dir_x
	var init_pos := _sample_road_pos(start_x, init_lane_z)
	root.global_position = init_pos

	wagons.append({
		"name": wname,
		"node": root,
		"x_min": x_min,
		"x_max": x_max,
		"x": start_x,
		"dir": dir_x,
		"base_speed": speed,
		"cur_speed": speed,
		"lane_z": 0.95,
		"cur_lane_z": init_lane_z,
		"cur_yaw": atan2(dir_x, 0.0),
		"wheels": wheels,
		"legs": legs,
		"neck": hneck_pivot,
		"lantern": lantern_pivot,
		"roll_phase": 0.0,
		"driver_name": driver_name,
		"cargo_desc": cargo_desc,
		"prev_pos": init_pos,
		"braking": false,
	})


func _spawn_wandering_friar(
	fname: String,
	x_min: float,
	x_max: float,
	start_x: float,
	dir_x: float,
	speed: float,
	display_name: String,
	rumor: String,
	glb_name: String
) -> void:
	var root := Node3D.new()
	root.name = fname
	add_child(root)

	if _loader != null and _loader.has_method("instantiate_glb"):
		var mesh_inst: Node3D = _loader.instantiate_glb(glb_name)
		if mesh_inst != null:
			mesh_inst.name = "FriarModel"
			root.add_child(mesh_inst)
			_play_relaxed_anim(mesh_inst, ["walk", "idle"])
	var staff_m := CylinderMesh.new()
	staff_m.top_radius = 0.025
	staff_m.bottom_radius = 0.032
	staff_m.height = 1.62
	staff_m.radial_segments = 6
	_add_mesh(root, "WalkingStaff", staff_m, Vector3(0.32, 0.81, 0.16), _make_mat("FriarStaff", Color(0.36, 0.24, 0.14), 0.90), Vector3(8.0, 0.0, 0.0))

	_mark_exempt(root)
	root.global_position = _sample_road_pos(start_x, -2.65)
	friars.append({
		"name": fname,
		"node": root,
		"x_min": x_min,
		"x_max": x_max,
		"x": start_x,
		"dir": dir_x,
		"speed": speed,
		"display_name": display_name,
		"rumor": rumor,
		"blessed": false,
		"walk_phase": 0.0,
	})


func _spawn_inquisitor_patrol(
	pname: String,
	x_min: float,
	x_max: float,
	start_x: float,
	dir_x: float,
	speed: float,
	label: String
) -> void:
	var root := Node3D.new()
	root.name = pname
	add_child(root)

	var mat_crimson := _make_mat("PatrolBanner", Color(0.64, 0.12, 0.12), 0.82)
	var mat_pole := _make_mat("PatrolPole", Color(0.24, 0.18, 0.12), 0.88)
	var mat_lantern := _make_mat("PatrolLantern", Color(1.0, 0.78, 0.36), 0.35, 0.0, Color(1.0, 0.68, 0.24), 2.2)

	var members: Array[Node3D] = []
	var member_specs := [
		["char_inquisitor_3d", Vector3(-0.55, 0.0, 0.35)],
		["char_watchman_3d", Vector3(0.55, 0.0, -0.45)],
	]
	for ms in member_specs:
		var holder := Node3D.new()
		holder.position = ms[1] as Vector3
		root.add_child(holder)
		if _loader != null and _loader.has_method("instantiate_glb"):
			var mdl: Node3D = _loader.instantiate_glb(str(ms[0]))
			if mdl != null:
				holder.add_child(mdl)
				_play_relaxed_anim(mdl, ["walk", "idle"])
		members.append(holder)

	# Crimson Inquisition standard pole on lead officer + grounded lantern staff on watchman
	var pole_m := CylinderMesh.new()
	pole_m.top_radius = 0.03
	pole_m.bottom_radius = 0.035
	pole_m.height = 2.65
	pole_m.radial_segments = 6
	_add_mesh(members[0], "BannerPole", pole_m, Vector3(-0.34, 1.32, 0.14), mat_pole)
	var cloth_m := BoxMesh.new()
	cloth_m.size = Vector3(0.05, 0.72, 0.48)
	_add_mesh(members[0], "BannerCloth", cloth_m, Vector3(-0.34, 2.22, -0.10), mat_crimson)
	var lstaff_m := CylinderMesh.new()
	lstaff_m.top_radius = 0.024
	lstaff_m.bottom_radius = 0.028
	lstaff_m.height = 1.65
	lstaff_m.radial_segments = 6
	_add_mesh(members[1], "LanternStaff", lstaff_m, Vector3(0.30, 0.82, 0.16), mat_pole)
	var lbox := BoxMesh.new()
	lbox.size = Vector3(0.14, 0.20, 0.14)
	_add_mesh(members[1], "Lantern", lbox, Vector3(0.30, 1.54, 0.16), mat_lantern)

	_mark_exempt(root)
	var init_plz := -1.05 * dir_x
	root.global_position = _sample_road_pos(start_x, init_plz)
	patrols.append({
		"name": pname,
		"node": root,
		"members": members,
		"x_min": x_min,
		"x_max": x_max,
		"x": start_x,
		"dir": dir_x,
		"cur_lane_z": init_plz,
		"cur_yaw": atan2(dir_x, 0.0),
		"speed": speed,
		"label": label,
		"walk_phase": 0.0,
		"alert_cd": 0.0,
	})


func step_traffic(delta: float, player_node: Node3D, dragon_node: Node3D = null, dragon_stage: int = 1) -> void:
	_elapsed += delta
	if _bark_cd > 0.0:
		_bark_cd = maxf(0.0, _bark_cd - delta)
	var has_p := (player_node != null and is_instance_valid(player_node))
	var ppos := player_node.global_position if has_p else Vector3(0.0, 999.0, 0.0)
	var d_exposed := (
		dragon_node != null and is_instance_valid(dragon_node)
		and dragon_node.visible and dragon_stage >= 2
	)
	var dpos := dragon_node.global_position if d_exposed else Vector3(0.0, 999.0, 0.0)

	# 1. Step Merchant Wagons
	for w in wagons:
		var node: AnimatableBody3D = w["node"]
		if not is_instance_valid(node):
			continue
		var wx: float = float(w["x"])
		var dir_x: float = float(w["dir"])
		var prev_pos: Vector3 = w["prev_pos"]

		# Check whether player is standing directly on the road ahead of the horse team
		var want_speed: float = float(w["base_speed"])
		var dist_p := node.global_position.distance_to(ppos)
		var is_near := dist_p <= ACTIVE_VISUAL_DIST
		node.visible = is_near

		var player_riding_bed := false
		if has_p and dist_p < 14.0:
			var local_p := node.to_local(ppos)
			# Player standing aboard the rear cargo bed -> carry them smoothly along with the wagon!
			if absf(local_p.x) < 1.15 and local_p.z > -2.05 and local_p.z < 1.15 and local_p.y > 0.72 and local_p.y < 2.20:
				player_riding_bed = true
			elif local_p.z > 2.2 and local_p.z < 7.8 and absf(local_p.x) < 2.2 and absf(local_p.y) < 2.2:
				want_speed = 0.0
				if not bool(w["braking"]) and _bark_cd <= 0.0:
					_bark_cd = 4.5
					traffic_notice.emit("%s: \"Whoa there! Clear the Steenweg, lad!\"" % str(w["driver_name"]))
				w["braking"] = true
			else:
				w["braking"] = false
		else:
			w["braking"] = false

		var cur_spd: float = lerpf(float(w["cur_speed"]), want_speed, minf(1.0, delta * 4.5))
		w["cur_speed"] = cur_spd

		wx += dir_x * cur_spd * delta
		if wx >= float(w["x_max"]):
			wx = float(w["x_max"])
			dir_x = -1.0
		elif wx <= float(w["x_min"]):
			wx = float(w["x_min"])
			dir_x = 1.0
		w["x"] = wx
		w["dir"] = dir_x

		var target_lane_z: float = float(w["lane_z"]) * dir_x
		var cur_lane_z: float = lerpf(float(w["cur_lane_z"]), target_lane_z, minf(1.0, delta * 1.4))
		w["cur_lane_z"] = cur_lane_z
		var pos_now := _sample_road_pos(wx, cur_lane_z)
		var pos_ahead := _sample_road_pos(wx + dir_x * 2.4, cur_lane_z)
		var fwd := pos_ahead - pos_now
		var target_yaw := atan2(fwd.x, fwd.z)
		var cur_yaw: float = lerp_angle(float(w["cur_yaw"]), target_yaw, minf(1.0, delta * 3.5))
		w["cur_yaw"] = cur_yaw
		var horiz := maxf(0.1, Vector2(fwd.x, fwd.z).length())
		var pitch := -atan2(fwd.y, horiz) * 0.65

		node.global_position = pos_now
		node.rotation = Vector3(pitch, cur_yaw, 0.0)

		if player_riding_bed and player_node is CharacterBody3D and not bool(player_node.get("driving_boat")):
			var delta_move := pos_now - prev_pos
			if delta_move.length_squared() < 1.5:
				player_node.global_position += Vector3(delta_move.x, maxf(0.0, delta_move.y), delta_move.z)

		w["prev_pos"] = pos_now

		if is_near:
			var rp: float = float(w["roll_phase"]) + cur_spd * delta
			w["roll_phase"] = rp
			var w_arr: Array = w["wheels"]
			for wi in range(w_arr.size()):
				var w_rad := 0.56 if wi < 2 else 0.64
				(w_arr[wi] as Node3D).rotation.x = rp / w_rad
			var trot := sin(rp * 3.8)
			var legs: Array = w["legs"]
			if legs.size() == 4:
				(legs[0] as Node3D).rotation.x = trot * 0.42
				(legs[1] as Node3D).rotation.x = -trot * 0.42
				(legs[2] as Node3D).rotation.x = -trot * 0.38
				(legs[3] as Node3D).rotation.x = trot * 0.38
			var neck: Node3D = w["neck"]
			if neck != null:
				neck.rotation.x = sin(rp * 3.8 * 2.0) * 0.06
			var lantern: Node3D = w["lantern"]
			if lantern != null:
				lantern.rotation.z = sin(_elapsed * 3.2 + rp * 0.4) * 0.10

	# 2. Step Wandering Mendicant Friars
	for f in friars:
		var node: Node3D = f["node"]
		if not is_instance_valid(node):
			continue
		var dist_p := node.global_position.distance_to(ppos)
		var is_near := dist_p <= ACTIVE_VISUAL_DIST
		node.visible = is_near

		var fx: float = float(f["x"])
		var dir_x: float = float(f["dir"])
		var spd: float = float(f["speed"]) if dist_p > 3.2 else 0.0
		fx += dir_x * spd * delta
		if fx >= float(f["x_max"]):
			fx = float(f["x_max"])
			dir_x = -1.0
		elif fx <= float(f["x_min"]):
			fx = float(f["x_min"])
			dir_x = 1.0
		f["x"] = fx
		f["dir"] = dir_x

		var p_now := _sample_road_pos(fx, -2.75)
		var p_next := _sample_road_pos(fx + dir_x * 1.6, -2.75)
		var fwd := p_next - p_now
		var phase: float = float(f["walk_phase"]) + spd * delta * 3.2
		f["walk_phase"] = phase
		var bob := absf(sin(phase)) * 0.05 if spd > 0.1 else 0.0
		node.global_position = p_now + Vector3(0.0, bob, 0.0)
		if dist_p <= 3.2 and has_p:
			var to_p := ppos - p_now
			node.rotation.y = lerp_angle(node.rotation.y, atan2(to_p.x, to_p.z), minf(1.0, delta * 5.0))
		else:
			node.rotation.y = atan2(fwd.x, fwd.z)

	# 3. Step Inquisitor Tax Patrols
	for pt in patrols:
		var node: Node3D = pt["node"]
		if not is_instance_valid(node):
			continue
		var dist_p := node.global_position.distance_to(ppos)
		var is_near := dist_p <= ACTIVE_VISUAL_DIST
		node.visible = is_near

		var px: float = float(pt["x"])
		var dir_x: float = float(pt["dir"])
		var spd: float = float(pt["speed"])
		px += dir_x * spd * delta
		if px >= float(pt["x_max"]):
			px = float(pt["x_max"])
			dir_x = -1.0
		elif px <= float(pt["x_min"]):
			px = float(pt["x_min"])
			dir_x = 1.0
		pt["x"] = px
		pt["dir"] = dir_x

		var target_plz := -1.15 * dir_x
		var cur_plz: float = lerpf(float(pt["cur_lane_z"]), target_plz, minf(1.0, delta * 1.8))
		pt["cur_lane_z"] = cur_plz
		var p_now := _sample_road_pos(px, cur_plz)
		var p_next := _sample_road_pos(px + dir_x * 1.8, cur_plz)
		var fwd := p_next - p_now
		var target_pyaw := atan2(fwd.x, fwd.z)
		var cur_pyaw: float = lerp_angle(float(pt["cur_yaw"]), target_pyaw, minf(1.0, delta * 4.5))
		pt["cur_yaw"] = cur_pyaw
		node.global_position = p_now
		node.rotation.y = cur_pyaw

		if is_near:
			var wp: float = float(pt["walk_phase"]) + spd * delta * 3.8
			pt["walk_phase"] = wp
			var members: Array = pt["members"]
			for mi in range(members.size()):
				var m: Node3D = members[mi]
				m.position.y = absf(sin(wp + float(mi) * 1.2)) * 0.06

			pt["alert_cd"] = maxf(0.0, float(pt["alert_cd"]) - delta)
			var player_hidden: bool = has_p and (bool(player_node.get("is_hidden_in_cover")) or bool(player_node.get("driving_boat")))
			var modal_open: bool = (_overworld != null and _overworld.director != null and _overworld.director.ui != null and _overworld.director.ui.has_method("is_modal_open") and bool(_overworld.director.ui.is_modal_open()))
			if float(pt["alert_cd"]) <= 0.0 and dist_p < 11.5 and not player_hidden and not modal_open:
				var heat := int(GameState.notoriety_heat) if GameState != null else 0
				var dragon_near := d_exposed and node.global_position.distance_to(dpos) < 18.0
				if heat >= 1 or dragon_near:
					pt["alert_cd"] = 9.0
					if GameState != null:
						GameState.notoriety_heat = clampi(GameState.notoriety_heat + 1, 0, 5)
					traffic_notice.emit("Inquisitor Patrol: \"Halt! Dragon-smuggler on the King's Steenweg!\"")
					if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
						SoundManager.play_sfx_3d("sfx_guard_whistle", node.global_position, self, -2.0, 28.0)
				elif dist_p < 6.0 and _bark_cd <= 0.0:
					pt["alert_cd"] = 12.0
					_bark_cd = 6.0
					traffic_notice.emit("Inquisitor Patrol: \"Step aside for the King's tithe-men.\"")


func try_interact(player_pos: Vector3, director = null) -> bool:
	# 1. Check Wandering Friars
	for f in friars:
		var node: Node3D = f["node"]
		if not is_instance_valid(node) or node.global_position.distance_to(player_pos) > 3.6:
			continue
		var msg: String = str(f["rumor"])
		if not bool(f["blessed"]):
			f["blessed"] = true
			if GameState != null:
				GameState.player_hp = mini(GameState.player_max_hp, GameState.player_hp + 25)
				GameState.emit_signal("state_updated")
			msg += " (+25 Vitality)"
		if director != null and director.ui != null and director.ui.has_method("show_dialogue_with_choices"):
			director.ui.show_dialogue_with_choices(
				str(f["display_name"]),
				"portrait_uncle.png",
				msg,
				[{"label": "Thank you, Father", "callback": func(): pass}]
			)
		else:
			traffic_notice.emit("%s: \"%s\"" % [str(f["display_name"]), msg])
		return true

	# 2. Check Traveling Merchant Wagons
	for w in wagons:
		var node: Node3D = w["node"]
		if not is_instance_valid(node) or node.global_position.distance_to(player_pos) > 5.0:
			continue
		var dname: String = str(w["driver_name"])
		var desc: String = str(w["cargo_desc"])
		if director != null and director.ui != null and director.ui.has_method("show_dialogue_with_choices"):
			var on_buy := func():
				if GameState != null and GameState.player_coins >= 4:
					GameState.player_coins -= 4
					GameState.add_item("Smoked Herring")
					GameState.player_hp = mini(GameState.player_max_hp, GameState.player_hp + 20)
					GameState.emit_signal("state_updated")
					traffic_notice.emit("Bought Smoked Herring from %s (-4 Groats)" % dname)
				else:
					traffic_notice.emit("%s: \"Four Groats for a smoked herring, lad.\"" % dname)
			director.ui.show_dialogue_with_choices(
				dname,
				"portrait_uncle.png",
				"%s Need trail rations, or hop on the back bed if you're heading down the road?" % desc,
				[
					{"label": "Buy Smoked Herring (4 Groats)", "callback": on_buy},
					{"label": "Move along", "callback": func(): pass},
				]
			)
		else:
			traffic_notice.emit("%s: \"%s\"" % [dname, desc])
		return true

	return false


func get_summary() -> Dictionary:
	return {
		"wagons": wagons.size(),
		"friars": friars.size(),
		"patrols": patrols.size(),
	}
