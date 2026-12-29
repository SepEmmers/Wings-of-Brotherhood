extends Node

## Verification & Forward+ visual capture for:
##   1. Corridor Canal Bank Reeds, Animated River-Leie Water Shader & Flowing River Currents
##   2. Traveling Steenweg Caravans (3 wagons), Wandering Friars (2), & Inquisitor Tax Patrols (2)
##   3. Real-Time Physical RDR-Style River Barge Voyage (paid fare, all-water spline, camera, skip, overboard)

var _main = null
var _passed := 0
var _failed := 0


func start(main_node) -> void:
	_main = main_node
	call_deferred("_run_all")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS [%s]%s" % [label, (" — " + detail) if not detail.is_empty() else ""])
	else:
		_failed += 1
		print("FAIL [%s]%s" % [label, (" — " + detail) if not detail.is_empty() else ""])


func _run_all() -> void:
	print("=== VERIFY_CORRIDORS_BARGE START ===")
	_main.load_region("port_of_bruges", {"skip_intro": true, "show_dragon": true})
	await get_tree().process_frame
	await get_tree().process_frame

	var ow = _main.active_region
	_check("SeamlessOverworld3D booted cleanly", ow != null and ow.corridors != null and ow.corridor_traffic != null and ow.river_barge != null)
	if ow == null:
		_finish()
		return

	# 1. Verify Corridor Bank Reeds, Animated Water Shader & Vaart Water Slabs
	var fol_node: Node = ow.corridors.get_node_or_null("CorridorWaterFoliage")
	var reed_chunks := 0
	var reed_instances := 0
	if fol_node != null:
		for ch in fol_node.get_children():
			if ch is MultiMeshInstance3D and str(ch.name).begins_with("CorridorReeds_"):
				reed_chunks += 1
				reed_instances += (ch as MultiMeshInstance3D).multimesh.instance_count
	_check("Corridor bankside reed/cattail MultiMeshes populated", reed_chunks >= 4 and reed_instances >= 400,
		"chunks=%d reeds=%d" % [reed_chunks, reed_instances])

	var water_node: Node = ow.corridors.get_node_or_null("OverworldWaterPlanes")
	var has_vaart_water := water_node != null and water_node.get_node_or_null("CorridorA_VaartWater") != null and water_node.get_node_or_null("GhentSouth_VaartWater") != null
	_check("Corridor canals & Flanders Vaart water slabs present", has_vaart_water)

	# 2. Verify Flowing River Currents across corridors & districts
	var cur_a: Vector3 = ow.sample_water_current(Vector3(-428.0, -0.5, 20.0))
	var cur_b: Vector3 = ow.sample_water_current(Vector3(35.0, -0.5, 20.0))
	var cur_v: Vector3 = ow.sample_water_current(Vector3(-320.0, -0.5, 164.0))
	var cur_g: Vector3 = ow.sample_water_current(Vector3(-200.0, -0.5, 20.0))
	var cur_br: Vector3 = ow.sample_water_current(Vector3(320.0, -0.5, 20.0))
	_check("Flowing water currents active across canals, Vaart, Ghent & Brabant",
		cur_a.z > 0.5 and cur_b.z > 0.5 and cur_v.x < -0.5 and cur_g.z > 0.5 and cur_br.z > 0.5,
		"corA=%.2f corB=%.2f vaartX=%.2f ghentZ=%.2f brabZ=%.2f" % [cur_a.z, cur_b.z, cur_v.x, cur_g.z, cur_br.z])

	# Verify physical river current drifts swimming player downstream
	ow.player.global_position = Vector3(-428.0, -1.4, 24.0)
	ow.player.velocity = Vector3.ZERO
	ow.player._set_move_state(ow.player.MoveState.SWIM)
	for _si in range(15):
		ow.player._step_swim(0.05, Vector2.ZERO, false, false)
	_check("Swimming player physically drifts downstream with river current",
		ow.player.global_position.z > 24.25,
		"start_z=24.0 end_z=%.2f" % ow.player.global_position.z)
	ow.player._set_move_state(ow.player.MoveState.GROUND)

	# 3. Verify Traveling Steenweg Caravans, Wandering Friars & Inquisitor Patrols
	var tsum: Dictionary = ow.corridor_traffic.get_summary()
	_check("Corridor traffic spawned across Corridors A/B/C",
		int(tsum["wagons"]) == 3 and int(tsum["friars"]) == 2 and int(tsum["patrols"]) == 2,
		"summary=%s" % str(tsum))

	var w0: Dictionary = ow.corridor_traffic.wagons[0]
	var w0_x0: float = float(w0["x"])
	for _ti in range(20):
		ow.corridor_traffic.step_traffic(0.05, ow.player, ow.dragon, 1)
	var w0_x1: float = float(w0["x"])
	_check("Merchant wagon physically rolls along Corridor A Steenweg",
		absf(w0_x1 - w0_x0) > 2.0 and absf(float(w0["roll_phase"])) > 2.0,
		"dx=%.2f roll=%.2f" % [w0_x1 - w0_x0, float(w0["roll_phase"])])

	# Verify wagon brakes when player steps into its path on the road!
	var w0_node: Node3D = w0["node"]
	ow.player.global_position = w0_node.to_global(Vector3(0.0, 0.2, 4.5))
	for _bi in range(25):
		ow.corridor_traffic.step_traffic(0.05, ow.player, ow.dragon, 1)
	_check("Merchant wagon brakes safely when player steps in front of horses",
		bool(w0["braking"]) and float(w0["cur_speed"]) < 0.6,
		"braking=%s cur_speed=%.2f" % [str(w0["braking"]), float(w0["cur_speed"])])

	# Verify player can hop onto the moving wagon bed and be carried along!
	ow.player.global_position = w0_node.to_global(Vector3(0.0, 1.05, -0.4))
	var ride_start_x: float = ow.player.global_position.x
	for _ri in range(25):
		ow.corridor_traffic.step_traffic(0.05, ow.player, ow.dragon, 1)
	_check("Player riding in wagon cargo bed is carried smoothly along the road",
		absf(ow.player.global_position.x - ride_start_x) > 1.8,
		"carried_dx=%.2f" % absf(ow.player.global_position.x - ride_start_x))

	# 4. Verify Real-Time Physical RDR-Style River Barge Voyage
	var rb = ow.river_barge
	var route_bg: Array[Vector2] = rb.build_route_points("port_of_bruges", "ghent_city")
	var route_gb: Array[Vector2] = rb.build_route_points("ghent_city", "brabant_fens")
	_check("All-water barge routes constructed for Bruges->Ghent and Ghent->Brabant",
		route_bg.size() >= 10 and route_gb.size() >= 12,
		"bg_pts=%d gb_pts=%d" % [route_bg.size(), route_gb.size()])

	# Confirm barge stays strictly over real water along the Corridor A Vaart leg
	var dry_pts := 0
	for pt in route_bg:
		if pt.x > -570.0 and pt.x < -340.0:
			var gy: float = ow.corridors.sample_corridor_ground_y(pt.x, pt.y)
			if gy >= -0.45:
				dry_pts += 1
	_check("Bruges->Ghent Vaart shipping canal is genuinely carved below waterline",
		dry_pts == 0, "dry_pts=%d" % dry_pts)

	# Pay fare & sail Bruges -> Ghent in real time
	GameState.player_coins = 30
	var started: bool = rb.start_voyage("port_of_bruges", "ghent_city", 6)
	_check("Paid RDR river barge voyage starts & deducts 6 Groats",
		started and rb.is_voyaging and GameState.player_coins == 24,
		"coins=%d total_dist=%.1fm" % [GameState.player_coins, rb._total_dist])

	# Step barge forward in real time (approx 12 seconds of sailing)
	for _vi in range(120):
		ow.step_region(0.10)
	_check("River barge physically sails along the waterways in real time",
		rb.is_voyaging and rb._traveled_dist > 80.0,
		"traveled=%.1fm barge_pos=%s" % [rb._traveled_dist, str(rb._barge_body.global_position)])

	# Cycle RDR Cinematic Camera modes
	rb.cycle_camera_mode()
	rb.cycle_camera_mode()
	_check("RDR Cinematic River Camera cycles cleanly", rb._camera_mode == 2)

	# Optional visual capture in windowed Forward+ mode!
	if OS.get_cmdline_user_args().has("--capture-shots") and DisplayServer.get_name() != "headless":
		await _capture_polish_shots(ow)

	# Test RDR "Doze / Skip to Arrival" -> smooth mooring at Ghent Korenlei
	rb.skip_to_arrival()
	var arrive_guard := 0
	while rb.is_voyaging and arrive_guard < 120:
		ow.step_region(0.05)
		arrive_guard += 1
	_check("Skip-to-Arrival moors smoothly at Ghent Korenlei Quay",
		not rb.is_voyaging and ow.current_district_id == "ghent_city",
		"district=%s player_pos=%s" % [ow.current_district_id, str(ow.player.global_position)])

	# Test Mid-Voyage Jump Overboard ([Space]) on Ghent -> Brabant leg!
	rb.start_voyage("ghent_city", "brabant_fens", 6)
	for _vi2 in range(40):
		ow.step_region(0.10)
	rb.disembark_overboard()
	_check("Player can jump overboard mid-voyage cleanly",
		not rb.is_voyaging and ow.player.input_enabled and not bool(ow.player.driving_boat),
		"jump_pos=%s" % str(ow.player.global_position))

	_finish()


func _capture_polish_shots(ow) -> void:
	var out_dir := ProjectSettings.globalize_path("res://tools/audit_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var cam := Camera3D.new()
	cam.fov = 52.0
	cam.far = 920.0
	ow.add_child(cam)
	cam.current = true
	if _main.ui != null:
		_main.ui.visible = false
	if "_hud_layer" in _main and _main._hud_layer != null:
		_main._hud_layer.visible = false
	if ow.river_barge._hud_layer != null:
		ow.river_barge._hud_layer.visible = false

	# Shot 1: Traveling Merchant Wagon on Corridor A Steenweg
	var w0_node: Node3D = ow.corridor_traffic.wagons[0]["node"]
	w0_node.visible = true
	var wp: Vector3 = w0_node.global_position
	cam.global_position = wp + Vector3(7.5, 3.8, 7.2)
	cam.look_at(wp + Vector3(0.0, 1.4, 0.8), Vector3.UP)
	for _f in range(8):
		ow.step_region(0.016)
		await get_tree().process_frame
	var img1 := get_viewport().get_texture().get_image()
	if img1 != null and not img1.is_empty():
		var p1 := out_dir.path_join("polish_01_corridor_caravan.png")
		img1.save_png(p1)
		print("CAPTURED: %s" % p1)

	# Shot 2: Corridor A Drainage Canal animated flowing water + bankside reeds & culvert bridge
	cam.global_position = Vector3(-415.0, 4.6, 26.0)
	cam.look_at(Vector3(-428.0, 0.2, 6.0), Vector3.UP)
	for _f in range(8):
		ow.step_region(0.016)
		await get_tree().process_frame
	var img2 := get_viewport().get_texture().get_image()
	if img2 != null and not img2.is_empty():
		var p2 := out_dir.path_join("polish_02_canal_reeds_water.png")
		img2.save_png(p2)
		print("CAPTURED: %s" % p2)

	# Shot 3: Real-Time Physical RDR River Barge sailing along the reed-lined Flanders Vaart
	var bp: Vector3 = ow.river_barge._barge_body.global_position
	cam.global_position = bp + Vector3(9.5, 4.2, 10.5)
	cam.look_at(bp + Vector3(0.0, 1.1, 0.0), Vector3.UP)
	for _f in range(8):
		ow.step_region(0.016)
		await get_tree().process_frame
	var img3 := get_viewport().get_texture().get_image()
	if img3 != null and not img3.is_empty():
		var p3 := out_dir.path_join("polish_03_river_barge_voyage.png")
		img3.save_png(p3)
		print("CAPTURED: %s" % p3)

	cam.queue_free()


func _finish() -> void:
	print("=== VERIFY_CORRIDORS_BARGE RESULT: PASSED=%d FAILED=%d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
