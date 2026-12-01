extends RefCounted

## Fog-free aerial overview photo capture helper for VisualAuditRunner (--audit-aerial / --audit-no-fog).
## Captures crisp, high-altitude bird's-eye screenshots of HD-2D regions into tools/audit_shots/aerial/
## with atmospheric fog and tilt-shift blur disabled, extended camera far clip, and wide shadow range.

const AERIAL_REGION_SPECS: Array[Dictionary] = [
	{"region_id": "bruges_city", "dist": 92.0},
	{"region_id": "bruges", "dist": 62.0},
	{"region_id": "outskirts", "dist": 78.0},
	{"region_id": "sanctuary", "dist": 68.0},
	{"region_id": "wilds", "dist": 92.0},
	{"region_id": "ghent_city", "dist": 135.0},
	{"region_id": "brabant_fens", "dist": 74.0},
	{"region_id": "louvain", "dist": 84.0},
	{"region_id": "old_heverlee", "dist": 74.0},
	{"region_id": "meuse_crossroads", "dist": 80.0},
]


static func get_shot_defs(runner) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec in AERIAL_REGION_SPECS:
		var rid := str(spec["region_id"])
		var dist := float(spec["dist"])
		out.append({
			"id": "aerial_" + rid,
			"region_id": rid,
			"preset": "open_world_free_roam",
			"aerial_dist": dist,
			"is_aerial_overview": true,
			"setup": Callable(runner, "_setup_aerial_region_shot").bind(rid, dist),
		})
	return out


static func setup_region_shot(main, region_id: String, default_dist: float, aerial_opts: Dictionary) -> void:
	GameState.hd2d_mode_enabled = true
	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
	if GameState.get("world_clock") != null:
		GameState.world_clock.reset(11.5, 0, true)

	var region_info: Dictionary = WorldAtlasData.OVERWORLD_REGIONS.get(region_id, {})
	var origin: Vector2 = Vector2(region_info.get("origin", Vector2.ZERO))
	var sz: Vector2 = Vector2(region_info.get("size", Vector2(1600.0, 1200.0)))
	var center_global: Vector2 = origin + sz * 0.5
	var center_local: Vector2 = sz * 0.5

	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")
	if wsm != null and wsm.has_method("teleport_to_region"):
		wsm.teleport_to_region(region_id, center_local, {"skip_intro": true, "hatched_state": GameState.brabant_hatched})
	if main.player != null:
		main.player.position = center_global
		main.player.facing = Vector2.DOWN
		main.player.is_moving = false
		main.player.cutscene_hidden = false
		main.player.visible = true
	if main.companion != null:
		main.companion.global_position = center_global + Vector2(-28.0, 16.0)
		var fh = main.companion.get("flight_helper")
		if fh != null:
			fh.mounted = false
			fh.altitude_px = 0.0
			fh.target_altitude_px = 0.0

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

	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
		var hud_root = main.ui.get("hud_root")
		if hud_root is CanvasItem:
			(hud_root as CanvasItem).visible = false

	var eff_opts := aerial_opts.duplicate()
	if float(eff_opts.get("dist", 0.0)) <= 0.0:
		eff_opts["dist"] = default_dist
	eff_opts["focus_2d"] = center_global
	apply_aerial_and_fog_overrides(main, true, true, eff_opts)


static func apply_aerial_and_fog_overrides(main, aerial_enabled: bool, no_fog: bool, opts: Dictionary) -> void:
	if aerial_enabled:
		GameState.hd2d_mode_enabled = true

	var cam_opts: Dictionary = {}
	if aerial_enabled:
		var dist_val: float = float(opts.get("dist", 0.0))
		if dist_val <= 0.0:
			dist_val = 85.0
		cam_opts = {
			"active": true,
			"pitch_deg": float(opts.get("pitch_deg", 66.0)),
			"yaw_deg": float(opts.get("yaw_deg", 0.0)),
			"dist": dist_val,
			"fov": float(opts.get("fov", 42.0)),
			"far": float(opts.get("far", 700.0)),
		}
		if opts.has("focus_2d"):
			cam_opts["focus_2d"] = opts["focus_2d"]

	var wh = main.get("hd2d_world_host")
	if wh != null and is_instance_valid(wh):
		if wh.has_method("set_fog_disabled"):
			wh.set_fog_disabled(no_fog)
		if wh.has_method("set_aerial_camera_override"):
			wh.set_aerial_camera_override(cam_opts)
		if wh.has_method("is_hd2d_active") and wh.is_hd2d_active():
			var wsm = main.get("world_stream_manager")
			var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
			wh.step(0.016, main.active_region, mounted)
			if wh.has_method("snap_camera"):
				wh.snap_camera()

	if main.active_region != null and is_instance_valid(main.active_region):
		var stage = main.active_region.get("hd2d_stage")
		if stage != null and is_instance_valid(stage):
			if stage.has_method("set_fog_disabled"):
				stage.set_fog_disabled(no_fog)
			if stage.has_method("set_aerial_camera_override"):
				stage.set_aerial_camera_override(cam_opts)
			stage.step(0.016, Time.get_ticks_msec() * 0.001)
			if stage.has_method("snap_camera"):
				stage.snap_camera()
