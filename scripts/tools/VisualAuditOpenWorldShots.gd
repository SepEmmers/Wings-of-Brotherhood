extends RefCounted

## Helper for HD-2D Seamless Open-World visual audit screenshots in VisualAuditRunner.gd.
## Captures 8 targeted HD-2D verification shots into tools/audit_shots/:
##   1. ow_01_port_opening_ship         — Fresh Ch. 1 Port of Bruges 'De Zwaan' arrival cutscene
##   2. ow_02_bruges_cobble_square      — Bruges City Grote Markt cobblestones & brick plazas
##   3. ow_03_ghent_cobble_no_hlod      — Flying over Ghent City (cobbles + zero HLOD monoliths)
##   4. ow_04_terrain_relief_hills      — Outskirts (0.4m) -> Sanctuary (2.8m) terraced cliffs & stairs
##   5. ow_05_ghent_brabant_seam        — Ghent (0.8m) -> C6 plank bridge/waterfall -> Brabant Fens (0.0m)
##   6. ow_06_louvain_heverlee_elevation — Louvain (1.4m) -> C8 stone/timber stairs -> Old Heverlee (2.8m)
##   7. ow_07_meuse_terraced_village    — Meuse Crossroads waterfall gorge, Gilded Boar village & +1.4m Manor terrace
##   8. ow_08_heverlee_river_gorge      — Old Heverlee Woods rocky Zoet Water Creek gorge, waterfall & timber crossing


static func get_shot_defs(runner) -> Array[Dictionary]:
	return [
		{"id": "ow_01_port_opening_ship", "preset": "boat_sailing", "setup": Callable(runner, "_setup_open_world_shot").bind("port_opening_ship")},
		{"id": "ow_02_bruges_cobble_square", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("bruges_cobble_square")},
		{"id": "ow_03_ghent_cobble_no_hlod", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("ghent_cobble_no_hlod")},
		{"id": "ow_04_terrain_relief_hills", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("terrain_relief_hills")},
		{"id": "ow_05_ghent_brabant_seam", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("ghent_brabant_seam")},
		{"id": "ow_06_louvain_heverlee_elevation", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("louvain_heverlee_elevation")},
		{"id": "ow_07_meuse_terraced_village", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("meuse_terraced_village")},
		{"id": "ow_08_heverlee_river_gorge", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("heverlee_river_gorge")},
	]


static func setup_shot(main, mode: String) -> void:
	GameState.hd2d_mode_enabled = true

	if mode == "port_opening_ship":
		# Fresh Ch. 1 Port of Bruges 'De Zwaan' ship arrival cutscene (preserve cutscene camera & ship!)
		GameState.current_step = 0
		GameState.book2_started = false
		main.load_region("bruges", {"mode": "sailing"})
		if main.ui != null and main.ui.has_method("hide_title"):
			main.ui.hide_title()
		var wsm = main.get("world_stream_manager")
		var wh = main.get("hd2d_world_host")
		for _i in range(6):
			if wsm != null and wsm.has_method("step"):
				wsm.step(0.05)
			if main.active_region != null and is_instance_valid(main.active_region):
				main.active_region.step_region(0.05)
			if wh != null and wh.has_method("step"):
				var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
				wh.step(0.05, main.active_region, mounted)
		if wh != null and wh.has_method("snap_camera"):
			wh.snap_camera()
		return

	main.ui.hide_all_overlays()
	main.ui.set_cinematic_mode(false)
	if GameState.get("world_clock") != null:
		GameState.world_clock.reset(11.5, 0, true)

	match mode:
		"bruges_cobble_square":
			# Bruges City Grote Markt open cobbled plaza just south of the Belfry (1440, 1360)
			_move_and_stream(main, Vector2(1440.0, 1360.0), Vector2.UP, false, 0.0)
			_configure_world_camera(main, -12.0, 32.0, 25.0, false)
		"ghent_cobble_no_hlod":
			# Flying over Ghent City Three Towers & Korenlei — cobblestones + ZERO HLOD monoliths
			GameState.max_companion_stage = maxi(GameState.max_companion_stage, 3)
			GameState.active_companion_stage = 3
			_move_and_stream(main, Vector2(7960.0, 5120.0), Vector2.RIGHT, true, 84.0)
			_configure_world_camera(main, -16.0, 32.0, 38.0, true)
		"terrain_relief_hills":
			# Flying over Outskirts (0.4m) -> Sanctuary (3.0m) cliffside & rolling coastal hills
			GameState.max_companion_stage = maxi(GameState.max_companion_stage, 3)
			GameState.active_companion_stage = 3
			_move_and_stream(main, Vector2(5220.0, 1300.0), Vector2.RIGHT, true, 82.0)
			_configure_world_camera(main, -22.0, 27.0, 38.0, true)
		"ghent_brabant_seam":
			# Ghent (0.8m) -> C6 graded causeway -> Brabant Fens (0.2m) seamless elevation ramp
			_move_and_stream(main, Vector2(11120.0, 4460.0), Vector2.RIGHT, false, 0.0)
			_configure_world_camera(main, -14.0, 31.0, 30.0, false)
		"louvain_heverlee_elevation":
			# Louvain (1.4m) -> C8 stone/timber stairs -> Old Heverlee (2.8m) terraced woodland relief
			_move_and_stream(main, Vector2(15450.0, 5680.0), Vector2.DOWN, false, 0.0)
			_configure_world_camera(main, 14.0, 30.0, 30.0, false)
		"meuse_terraced_village":
			# Meuse Crossroads: sunken waterfall gorge, Gilded Boar village (0.0m), and +1.4m Manor cliff terrace w/ stone stairs
			_move_and_stream(main, Vector2(18910.0, 6952.0), Vector2.UP, false, 0.0)
			_configure_world_camera(main, -18.0, 29.0, 32.0, false)
		"heverlee_river_gorge":
			# Old Heverlee Woods: stepped rocky Zoet Water Creek gorge, white-foam waterfall, timber crossing & ferns/pines
			_move_and_stream(main, Vector2(15710.0, 6740.0), Vector2.UP, false, 0.0)
			_configure_world_camera(main, 16.0, 28.0, 29.0, false)

	# Clear any border banner or stray dialogue triggered while streaming into shot position
	main.ui.hide_all_overlays()
	main.ui.set_cinematic_mode(false)


static func _move_and_stream(main, global_pos: Vector2, facing: Vector2, flying: bool, alt_px: float = 78.0) -> void:
	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")
	if wsm != null and wsm.has_method("teleport_to_region"):
		var target_rid: String = WorldAtlasData.get_nearest_overworld_region(global_pos)
		var loc_pos: Vector2 = WorldAtlasData.global_to_local(target_rid, global_pos)
		wsm.teleport_to_region(target_rid, loc_pos, {"skip_intro": true, "hatched_state": GameState.brabant_hatched})
	main.player.position = global_pos
	main.player.facing = facing
	main.player.is_moving = false
	main.player.cutscene_hidden = false
	main.player.visible = true
	if main.companion != null:
		main.companion.global_position = global_pos - facing * 34.0 + Vector2(-18.0, 10.0)
		main.companion.facing = facing
		var fh = main.companion.get("flight_helper")
		if fh != null:
			fh.mounted = flying
			fh.altitude_px = alt_px if flying else 0.0
			fh.target_altitude_px = alt_px if flying else 0.0
	for _i in range(4):
		if wsm != null and wsm.has_method("step"):
			wsm.step(0.05)
		elif wsm != null and wsm.has_method("step_streaming"):
			wsm.step_streaming(0.05)
		if main.active_region != null and is_instance_valid(main.active_region):
			main.active_region.step_region(0.05)
		if wh != null and wh.has_method("step"):
			var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
			wh.step(0.05, main.active_region, mounted)


static func _configure_world_camera(main, yaw_deg: float, pitch_deg: float, dist: float, wide_vista: bool) -> void:
	var wh = main.get("hd2d_world_host")
	if wh == null:
		return
	var rig = wh.get("camera_rig")
	if rig != null and rig.has_method("set_orbit"):
		rig.set_orbit(yaw_deg, pitch_deg, dist)
		if wide_vista and rig.has_method("set_wide_vista"):
			rig.set_wide_vista(true)
	elif wh.has_method("set_orbit"):
		wh.call("set_orbit", yaw_deg, pitch_deg, dist)
	else:
		wh.set("wide_vista", wide_vista)
		wh.set("_cam_yaw", deg_to_rad(yaw_deg))
		wh.set("_cam_yaw_cur", deg_to_rad(yaw_deg))
		wh.set("_cam_pitch", deg_to_rad(pitch_deg))
		wh.set("_cam_pitch_cur", deg_to_rad(pitch_deg))
		wh.set("_cam_dist", dist)
		wh.set("_cam_dist_cur", dist)
	var wsm = main.get("world_stream_manager")
	var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
	if wh.has_method("step"):
		wh.step(0.016, main.active_region, mounted)
	if wh.has_method("snap_camera"):
		wh.snap_camera()
