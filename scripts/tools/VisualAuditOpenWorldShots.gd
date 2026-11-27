extends RefCounted

## Helper for HD-2D Seamless Open-World visual audit screenshots in VisualAuditRunner.gd.
## Captures 4 landmark seam & vista shots into tools/audit_shots/:
##   - ow_bruges_outskirts_seam.png
##   - ow_ghent_brabant_causeway.png
##   - ow_dragon_flight_vista.png
##   - ow_louvain_heverlee_road.png


static func get_shot_defs(runner) -> Array[Dictionary]:
	return [
		{"id": "ow_bruges_outskirts_seam", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("bruges_outskirts_seam")},
		{"id": "ow_ghent_brabant_causeway", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("ghent_brabant_causeway")},
		{"id": "ow_dragon_flight_vista", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("dragon_flight_vista")},
		{"id": "ow_louvain_heverlee_road", "preset": "open_world_free_roam", "setup": Callable(runner, "_setup_open_world_shot").bind("louvain_heverlee_road")},
	]


static func setup_shot(main, mode: String) -> void:
	main.ui.hide_all_overlays()
	GameState.hd2d_mode_enabled = true
	if GameState.get("world_clock") != null:
		GameState.world_clock.reset(11.5, 0, true)

	match mode:
		"bruges_outskirts_seam":
			# Standing directly on the flush Bruges City East <-> Outskirts West seam
			_move_and_stream(main, Vector2(2880.0, 1304.0), Vector2.RIGHT, false)
			_configure_world_camera(main, -14.0, 31.0, 26.0, false)
		"ghent_brabant_causeway":
			# Ghent Brabantpoort <-> C6 Scheldt-Dijle Marsh Causeway <-> Brabant Fens
			_move_and_stream(main, Vector2(11120.0, 4460.0), Vector2.RIGHT, false)
			_configure_world_camera(main, -12.0, 32.0, 30.0, false)
		"dragon_flight_vista":
			# High-altitude Stage 3 Dragon flight overlooking Ghent + C6 + Brabant + Horizon HLODs
			GameState.max_companion_stage = maxi(GameState.max_companion_stage, 3)
			GameState.active_companion_stage = 3
			_move_and_stream(main, Vector2(10960.0, 4420.0), Vector2.RIGHT, true)
			_configure_world_camera(main, -18.0, 28.0, 38.0, true)
		"louvain_heverlee_road":
			# Louvain Naamsepoort <-> C8 Oak Trailhead <-> Old Heverlee Woods
			_move_and_stream(main, Vector2(15450.0, 5680.0), Vector2.DOWN, false)
			_configure_world_camera(main, 12.0, 31.0, 28.0, false)


static func _move_and_stream(main, global_pos: Vector2, facing: Vector2, flying: bool) -> void:
	main.player.position = global_pos
	main.player.facing = facing
	main.player.is_moving = false
	if main.companion != null:
		main.companion.global_position = global_pos - facing * 34.0 + Vector2(-18.0, 10.0)
		main.companion.facing = facing
		var fh = main.companion.get("flight_helper")
		if fh != null:
			fh.mounted = flying
			fh.altitude_px = 78.0 if flying else 0.0
			fh.target_altitude_px = 78.0 if flying else 0.0
	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")
	for _i in range(6):
		if wsm != null and wsm.has_method("step"):
			wsm.step(0.05)
		elif wsm != null and wsm.has_method("step_streaming"):
			wsm.step_streaming(0.05)
		if main.active_region != null and is_instance_valid(main.active_region):
			main.active_region.step_region(0.05)
		if wh != null and wh.has_method("step"):
			var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
			wh.step(0.05, main.active_region, mounted)


static func _configure_world_camera(main, yaw: float, pitch: float, dist: float, wide_vista: bool) -> void:
	var wh = main.get("hd2d_world_host")
	if wh == null:
		return
	var rig = wh.get("camera_rig")
	if rig != null:
		rig.set_orbit(yaw, pitch, dist)
		if wide_vista and rig.has_method("set_wide_vista"):
			rig.set_wide_vista(true)
	elif wh.has_method("set_orbit"):
		wh.call("set_orbit", yaw, pitch, dist)
	var wsm = main.get("world_stream_manager")
	var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
	if wh.has_method("step"):
		wh.step(0.016, main.active_region, mounted)
	if wh.has_method("snap_camera"):
		wh.snap_camera()
