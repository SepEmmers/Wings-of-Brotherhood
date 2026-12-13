class_name PerfBenchmarkAudit
extends RefCounted

## Dedicated HD-2D Open-World Performance, Draw-Call & Scene-Budget Benchmark Runner.
## Invoked via VisualAuditRunner when `--perf-bench` or `--perf-audit` is passed.
## Measures per-scenario:
##   - Frame pacing: avg FPS, avg/p50/p95/p99/max frame ms, process/physics ms, region load ms
##   - GL Compatibility render stats: draw calls, primitives, objects, VRAM & static RAM MB
##   - 3D scene budget: visible Node3D, MeshInstance3D, shadow-casting meshes, MultiMesh instances,
##     Sprite3D, Light3D/OmniLight3D, particles, unique materials, mounted regions & top subtrees
##   - Optional baseline diffing (--perf-compare=...) & regression gates (--perf-max-draws / --perf-min-fps)

const DEFAULT_OUT_DIR := "tools/audit_shots/perf_audit"
const DEFAULT_FRAMES := 45
const DEFAULT_WARMUP := 12
const WorldAtlas := preload("res://scripts/world/WorldAtlasData.gd")

var main = null
var active: bool = false

var _scenarios: Array[Dictionary] = []
var _idx: int = -1
var _frames_target: int = DEFAULT_FRAMES
var _warmup_target: int = DEFAULT_WARMUP
var _out_dir: String = DEFAULT_OUT_DIR
var _save_baseline_path: String = ""
var _compare_path: String = ""
var _max_draws_gate: int = 0
var _min_fps_gate: float = 0.0
var _orbit_camera: bool = false

var _warmup_left: int = 0
var _frames_done: int = 0
var _last_usec: int = 0
var _load_ms: float = 0.0
var _frame_times_ms: Array[float] = []
var _accum_draws: int = 0
var _accum_prims: int = 0
var _accum_objs: int = 0
var _accum_proc_ms: float = 0.0
var _accum_phys_ms: float = 0.0
var _max_draws_seen: int = 0
var _base_yaw_deg: float = 0.0

var _results: Array[Dictionary] = []
var _gate_failures: Array[String] = []


static func should_run() -> bool:
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for arg in all_args:
		var s := str(arg)
		if s == "--perf-bench" or s == "--perf-audit" or s.begins_with("--perf-filter="):
			return true
	return false


static func _has_flag(flag_name: String) -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if str(arg) == flag_name:
			return true
	return false


static func _get_str_arg(prefix: String, default_val: String = "") -> String:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s.begins_with(prefix):
			return s.substr(prefix.length()).strip_edges()
	return default_val


static func _get_int_arg(prefix: String, default_val: int) -> int:
	var raw := _get_str_arg(prefix, "")
	if raw.is_valid_int():
		return int(raw)
	return default_val


static func _get_float_arg(prefix: String, default_val: float) -> float:
	var raw := _get_str_arg(prefix, "")
	if raw.is_valid_float():
		return float(raw)
	return default_val


static func _get_filter_list() -> Array[String]:
	var out: Array[String] = []
	var raw := _get_str_arg("--perf-filter=", "")
	if raw.is_empty():
		raw = _get_str_arg("--audit-filter=", "")
	if not raw.is_empty():
		for part in raw.split(",", false):
			var clean := part.strip_edges().to_lower()
			if not clean.is_empty():
				out.append(clean)
	return out


func start(main_node) -> void:
	main = main_node
	GameState.suppress_item_banner = true
	GameState.hd2d_mode_enabled = true
	GameState.hd2d_cel_mode = "off"
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	_frames_target = maxi(10, _get_int_arg("--perf-frames=", DEFAULT_FRAMES))
	_warmup_target = maxi(3, _get_int_arg("--perf-warmup=", DEFAULT_WARMUP))
	_out_dir = _get_str_arg("--perf-out=", DEFAULT_OUT_DIR)
	_save_baseline_path = _get_str_arg("--perf-save-baseline=", "")
	_compare_path = _get_str_arg("--perf-compare=", "")
	_max_draws_gate = maxi(0, _get_int_arg("--perf-max-draws=", 0))
	_min_fps_gate = maxf(0.0, _get_float_arg("--perf-min-fps=", 0.0))
	_orbit_camera = _has_flag("--perf-orbit")

	var abs_out := _resolve_path(_out_dir)
	DirAccess.make_dir_recursive_absolute(abs_out)

	var all_defs: Array[Dictionary] = _build_scenario_defs()
	var filters := _get_filter_list()
	_scenarios.clear()
	if filters.is_empty():
		_scenarios = all_defs
	else:
		for d in all_defs:
			var sid := str(d["id"]).to_lower()
			var matched := false
			for f in filters:
				if sid.find(f) >= 0:
					matched = true
					break
			if matched:
				_scenarios.append(d)

	if _scenarios.is_empty():
		print("PERF_SKIP no matching scenarios for filter")
		main.get_tree().quit(0)
		return

	_results.clear()
	_gate_failures.clear()
	active = true
	_idx = -1
	print("PERF_START scenarios=%d frames=%d warmup=%d renderer=%s orbit=%s" % [
		_scenarios.size(),
		_frames_target,
		_warmup_target,
		RenderingServer.get_video_adapter_name(),
		str(_orbit_camera),
	])
	_advance()


func _build_scenario_defs() -> Array[Dictionary]:
	return [
		{
			"id": "bruges_port",
			"label": "Port of Bruges (Quays & Cog)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(1540.0, 2960.0),
			"facing": Vector2.UP,
			"flying": false,
			"alt_px": 0.0,
			"yaw": -10.0,
			"pitch": 31.0,
			"dist": 24.0,
			"wide_vista": false,
			"hour": 11.0,
		},
		{
			"id": "bruges_city",
			"label": "Bruges City (Grote Markt & Canals)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(1440.0, 1360.0),
			"facing": Vector2.UP,
			"flying": false,
			"alt_px": 0.0,
			"yaw": -12.0,
			"pitch": 32.0,
			"dist": 25.0,
			"wide_vista": false,
			"hour": 11.5,
		},
		{
			"id": "ghent_korenlei",
			"label": "Ghent Metropolis (Korenlei Quays)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(7960.0, 5120.0),
			"facing": Vector2.RIGHT,
			"flying": false,
			"alt_px": 0.0,
			"yaw": -14.0,
			"pitch": 31.0,
			"dist": 26.0,
			"wide_vista": false,
			"hour": 11.0,
		},
		{
			"id": "ghent_flight",
			"label": "Ghent Metropolis (Dragon Flight Vista)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(7960.0, 5120.0),
			"facing": Vector2.RIGHT,
			"flying": true,
			"alt_px": 84.0,
			"yaw": -16.0,
			"pitch": 32.0,
			"dist": 38.0,
			"wide_vista": true,
			"hour": 11.0,
		},
		{
			"id": "brabant_fens",
			"label": "Brabant Reed-Fens (Mill Farmstead)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(12444.0, 4456.0),
			"facing": Vector2.DOWN,
			"flying": false,
			"alt_px": 0.0,
			"yaw": -10.0,
			"pitch": 31.0,
			"dist": 25.0,
			"wide_vista": false,
			"hour": 12.0,
		},
		{
			"id": "louvain_markt",
			"label": "Circular Louvain (Grote Markt)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(15450.0, 4470.0),
			"facing": Vector2.UP,
			"flying": false,
			"alt_px": 0.0,
			"yaw": -12.0,
			"pitch": 31.0,
			"dist": 26.0,
			"wide_vista": false,
			"hour": 11.5,
		},
		{
			"id": "borderland_seam",
			"label": "Outskirts -> Sanctuary Terraced Hills (Flight)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(5220.0, 1300.0),
			"facing": Vector2.RIGHT,
			"flying": true,
			"alt_px": 82.0,
			"yaw": -22.0,
			"pitch": 27.0,
			"dist": 38.0,
			"wide_vista": true,
			"hour": 11.5,
		},
		{
			"id": "stream_traverse",
			"label": "Live Streaming Crossing (Ghent -> C6 -> Brabant)",
			"preset": "open_world_free_roam",
			"global_pos": Vector2(10580.0, 4460.0),
			"end_pos": Vector2(11760.0, 4460.0),
			"facing": Vector2.RIGHT,
			"flying": false,
			"alt_px": 0.0,
			"yaw": -14.0,
			"pitch": 31.0,
			"dist": 28.0,
			"wide_vista": false,
			"hour": 11.5,
		},
	]


func step(_delta: float) -> void:
	if not active or main == null:
		return

	var spec: Dictionary = _scenarios[_idx]
	if _warmup_left > 0:
		_warmup_left -= 1
		if _warmup_left == 0:
			_last_usec = Time.get_ticks_usec()
		return

	# Live traversal stress test: move player continuously across borderland seam
	if spec.has("end_pos"):
		var start_p: Vector2 = spec["global_pos"]
		var end_p: Vector2 = spec["end_pos"]
		var t: float = clampf(float(_frames_done + 1) / float(_frames_target), 0.0, 1.0)
		main.player.position = start_p.lerp(end_p, t)
		main.player.facing = (end_p - start_p).normalized()
		if main.companion != null:
			main.companion.global_position = main.player.position - main.player.facing * 34.0 + Vector2(-18.0, 10.0)

	# Optional gentle camera orbit sweep to exercise frustum culling & shadow stability
	if _orbit_camera:
		var wh = main.get("hd2d_world_host")
		if wh != null:
			var sweep := sin(float(_frames_done) / float(_frames_target) * TAU) * 18.0
			var yaw_deg := _base_yaw_deg + sweep
			var rig = wh.get("camera_rig")
			if rig != null and rig.has_method("set_orbit"):
				rig.set_orbit(yaw_deg, float(spec["pitch"]), float(spec["dist"]))
			elif wh.has_method("set_orbit"):
				wh.call("set_orbit", yaw_deg, float(spec["pitch"]), float(spec["dist"]))

	var now_usec := Time.get_ticks_usec()
	var dt_ms := float(now_usec - _last_usec) / 1000.0
	_last_usec = now_usec

	_frame_times_ms.append(dt_ms)
	_frames_done += 1

	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	_accum_draws += draws
	_accum_prims += prims
	_accum_objs += objs
	_max_draws_seen = maxi(_max_draws_seen, draws)
	_accum_proc_ms += float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	_accum_phys_ms += float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0

	if _frames_done >= _frames_target:
		_finalize_current_scenario()
		_advance()


func _advance() -> void:
	_idx += 1
	if _idx >= _scenarios.size():
		active = false
		_finish_all()
		return

	var spec: Dictionary = _scenarios[_idx]
	var t0_usec := Time.get_ticks_usec()
	_setup_scenario(spec)
	_load_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0

	_warmup_left = _warmup_target
	_frames_done = 0
	_frame_times_ms.clear()
	_accum_draws = 0
	_accum_prims = 0
	_accum_objs = 0
	_accum_proc_ms = 0.0
	_accum_phys_ms = 0.0
	_max_draws_seen = 0
	_base_yaw_deg = float(spec["yaw"])


func _setup_scenario(spec: Dictionary) -> void:
	GameState.hd2d_mode_enabled = true
	GameState.hd2d_cel_mode = "off"
	if _idx == 0:
		main._playtest_jump_to(str(spec["preset"]))
	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
	if GameState.get("world_clock") != null:
		GameState.world_clock.reset(float(spec.get("hour", 11.5)), 0, true)

	var flying: bool = bool(spec.get("flying", false))
	var alt_px: float = float(spec.get("alt_px", 0.0))
	if flying:
		GameState.max_companion_stage = maxi(GameState.max_companion_stage, 3)
		GameState.active_companion_stage = 3

	var gpos: Vector2 = spec["global_pos"]
	var facing: Vector2 = spec.get("facing", Vector2.UP)
	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")

	if wsm != null and wsm.has_method("teleport_to_region"):
		var target_rid: String = WorldAtlas.get_nearest_overworld_region(gpos)
		var loc_pos: Vector2 = WorldAtlas.global_to_local(target_rid, gpos)
		wsm.teleport_to_region(target_rid, loc_pos, {"skip_intro": true, "hatched_state": GameState.brabant_hatched})

	main.player.position = gpos
	main.player.facing = facing
	main.player.is_moving = false
	main.player.cutscene_hidden = false
	main.player.visible = true

	if main.companion != null:
		main.companion.global_position = gpos - facing * 34.0 + Vector2(-18.0, 10.0)
		main.companion.facing = facing
		var fh = main.companion.get("flight_helper")
		if fh != null:
			fh.mounted = flying
			fh.altitude_px = alt_px if flying else 0.0
			fh.target_altitude_px = alt_px if flying else 0.0

	for _i in range(4):
		if wsm != null and wsm.has_method("step"):
			wsm.step(0.05)
		if main.active_region != null and is_instance_valid(main.active_region):
			main.active_region.step_region(0.05)
		if wh != null and wh.has_method("step"):
			var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
			wh.step(0.05, main.active_region, mounted)

	if wh != null:
		var yaw_deg: float = float(spec["yaw"])
		var pitch_deg: float = float(spec["pitch"])
		var dist: float = float(spec["dist"])
		var wide_vista: bool = bool(spec.get("wide_vista", false))
		var rig = wh.get("camera_rig")
		if rig != null and rig.has_method("set_orbit"):
			rig.set_orbit(yaw_deg, pitch_deg, dist)
			if rig.has_method("set_wide_vista"):
				rig.set_wide_vista(wide_vista)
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
		var mounted2: Dictionary = wsm.mounted_regions if wsm != null else {}
		if wh.has_method("step"):
			wh.step(0.016, main.active_region, mounted2)
		if wh.has_method("snap_camera"):
			wh.snap_camera()

	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
	if main.camera != null:
		main.camera.position = main.player.position
		main.camera.reset_smoothing()


func _finalize_current_scenario() -> void:
	var spec: Dictionary = _scenarios[_idx]
	var sorted_ms: Array[float] = _frame_times_ms.duplicate()
	sorted_ms.sort()

	var sum_ms := 0.0
	for v in sorted_ms:
		sum_ms += v
	var count := maxi(1, sorted_ms.size())
	var avg_ms := sum_ms / float(count)
	var avg_fps := 1000.0 / maxf(0.001, avg_ms)
	var p50_ms := _percentile(sorted_ms, 0.50)
	var p95_ms := _percentile(sorted_ms, 0.95)
	var p99_ms := _percentile(sorted_ms, 0.99)
	var max_ms := sorted_ms[sorted_ms.size() - 1] if not sorted_ms.is_empty() else 0.0

	var avg_draws := float(_accum_draws) / float(count)
	var avg_prims := float(_accum_prims) / float(count)
	var avg_objs := float(_accum_objs) / float(count)
	var avg_proc_ms := _accum_proc_ms / float(count)
	var avg_phys_ms := _accum_phys_ms / float(count)
	var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0
	var ram_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0

	var budget := _collect_scene_budget()
	var wsm = main.get("world_stream_manager")
	var mounted_list: Array[String] = []
	if wsm != null and wsm.get("mounted_regions") is Dictionary:
		for rid in wsm.mounted_regions.keys():
			mounted_list.append(str(rid))
		mounted_list.sort()

	var row: Dictionary = {
		"id": str(spec["id"]),
		"label": str(spec["label"]),
		"load_ms": snappedf(_load_ms, 0.1),
		"avg_fps": snappedf(avg_fps, 0.1),
		"frame_ms": snappedf(avg_ms, 0.01),
		"p50_ms": snappedf(p50_ms, 0.01),
		"p95_ms": snappedf(p95_ms, 0.01),
		"p99_ms": snappedf(p99_ms, 0.01),
		"max_ms": snappedf(max_ms, 0.01),
		"proc_ms": snappedf(avg_proc_ms, 0.01),
		"phys_ms": snappedf(avg_phys_ms, 0.01),
		"draw_calls": int(round(avg_draws)),
		"max_draw_calls": _max_draws_seen,
		"primitives": int(round(avg_prims)),
		"objects": int(round(avg_objs)),
		"vram_mb": snappedf(vram_mb, 0.1),
		"ram_mb": snappedf(ram_mb, 0.1),
		"mounted_regions": mounted_list,
		"mounted_count": mounted_list.size(),
		"scene_budget": budget,
	}
	_results.append(row)

	# Keep backwards-compatible PERF_BENCH prefix + extended telemetry
	print("PERF_BENCH region=%s avg_fps=%.1f frame_ms=%.2f p95_ms=%.2f max_ms=%.2f load_ms=%.1f draw_calls=%d primitives=%d objects=%d meshes=%d shadow_meshes=%d multimesh=%d mm_inst=%d sprites3d=%d lights=%d mats=%d mounted=%d" % [
		row["id"],
		row["avg_fps"],
		row["frame_ms"],
		row["p95_ms"],
		row["max_ms"],
		row["load_ms"],
		row["draw_calls"],
		row["primitives"],
		row["objects"],
		int(budget["meshes_vis"]),
		int(budget["meshes_shadow"]),
		int(budget["multimeshes_vis"]),
		int(budget["multimesh_instances"]),
		int(budget["sprites_3d_vis"]),
		int(budget["lights_vis"]),
		int(budget["unique_materials"]),
		row["mounted_count"],
	])

	if _max_draws_gate > 0 and int(row["draw_calls"]) > _max_draws_gate:
		_gate_failures.append("DRAW_CALL_GATE [%s]: %d > max %d" % [row["id"], int(row["draw_calls"]), _max_draws_gate])
	if _min_fps_gate > 0.0 and float(row["avg_fps"]) < _min_fps_gate:
		_gate_failures.append("MIN_FPS_GATE [%s]: %.1f < min %.1f" % [row["id"], float(row["avg_fps"]), _min_fps_gate])


func _collect_scene_budget() -> Dictionary:
	var stats := {
		"nodes_3d": 0,
		"meshes_vis": 0,
		"meshes_shadow": 0,
		"multimeshes_vis": 0,
		"multimesh_instances": 0,
		"sprites_3d_vis": 0,
		"sprites_shadow": 0,
		"lights_vis": 0,
		"omni_lights_vis": 0,
		"particles_vis": 0,
		"unique_materials": 0,
		"top_subtrees": [],
	}
	var root_3d: Node3D = null
	var wh = main.get("hd2d_world_host")
	if wh != null and wh.get("world_3d") is Node3D:
		root_3d = wh.world_3d
	elif main.active_region != null and main.active_region.get("hd2d_stage") != null:
		var st = main.active_region.hd2d_stage
		if st.get("world_3d") is Node3D:
			root_3d = st.world_3d
	if root_3d == null:
		return stats

	var mat_ids: Dictionary = {}
	var subtree_counts: Dictionary = {}

	# Walk scene tree iteratively (fast, avoids GDScript recursion limits)
	var stack: Array = [[root_3d, ""]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var bucket: String = item[1]
		if n is Node3D:
			var n3 := n as Node3D
			if not n3.visible:
				continue
			stats["nodes_3d"] += 1
			var is_renderable := false
			if n3 is MeshInstance3D:
				var mi := n3 as MeshInstance3D
				if mi.mesh != null:
					stats["meshes_vis"] += 1
					is_renderable = true
					if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
						stats["meshes_shadow"] += 1
					_record_mesh_materials(mi, mat_ids)
			elif n3 is MultiMeshInstance3D:
				var mmi := n3 as MultiMeshInstance3D
				if mmi.multimesh != null:
					var ic := mmi.multimesh.visible_instance_count
					if ic < 0:
						ic = mmi.multimesh.instance_count
					if ic > 0:
						stats["multimeshes_vis"] += 1
						stats["multimesh_instances"] += ic
						is_renderable = true
						if mmi.material_override != null:
							mat_ids[mmi.material_override.get_instance_id()] = true
			elif n3 is Sprite3D:
				var sp := n3 as Sprite3D
				if sp.texture != null:
					stats["sprites_3d_vis"] += 1
					is_renderable = true
					if sp.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
						stats["sprites_shadow"] += 1
			elif n3 is Light3D:
				stats["lights_vis"] += 1
				if n3 is OmniLight3D:
					stats["omni_lights_vis"] += 1
			elif n3 is GPUParticles3D or n3 is CPUParticles3D:
				stats["particles_vis"] += 1
				is_renderable = true

			if is_renderable and not bucket.is_empty():
				subtree_counts[bucket] = int(subtree_counts.get(bucket, 0)) + 1

		for ch in n.get_children():
			var next_bucket := bucket
			if n == root_3d:
				next_bucket = ch.name
			elif n.name == "ChunksRoot" or n.name == "ConnectorsRoot" or n.name == "HLODRoot":
				next_bucket = "%s/%s" % [n.name, ch.name]
			stack.append([ch, next_bucket])

	stats["unique_materials"] = mat_ids.size()

	var pairs: Array[Dictionary] = []
	for k in subtree_counts.keys():
		pairs.append({"name": str(k), "renderables": int(subtree_counts[k])})
	pairs.sort_custom(func(a, b): return int(a["renderables"]) > int(b["renderables"]))
	stats["top_subtrees"] = pairs.slice(0, mini(5, pairs.size()))
	return stats


func _record_mesh_materials(mi: MeshInstance3D, mat_ids: Dictionary) -> void:
	if mi.material_override != null:
		mat_ids[mi.material_override.get_instance_id()] = true
		return
	var mesh := mi.mesh
	if mesh == null:
		return
	var sc := mesh.get_surface_count()
	for i in range(sc):
		var m: Material = mi.get_surface_override_material(i)
		if m == null:
			m = mesh.surface_get_material(i)
		if m != null:
			mat_ids[m.get_instance_id()] = true


func _percentile(sorted_vals: Array[float], p: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx := clampi(int(ceil(p * float(sorted_vals.size()))) - 1, 0, sorted_vals.size() - 1)
	return sorted_vals[idx]


func _finish_all() -> void:
	var summary := _build_summary()
	var report := {
		"timestamp": Time.get_datetime_string_from_system(true),
		"renderer": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"viewport": [1280, 720],
		"frames_per_scenario": _frames_target,
		"warmup_frames": _warmup_target,
		"orbit_camera": _orbit_camera,
		"summary": summary,
		"scenarios": _results,
		"gate_failures": _gate_failures,
	}

	var baseline_diff: Dictionary = {}
	if not _compare_path.is_empty():
		baseline_diff = _compute_baseline_diff(_compare_path)
		if not baseline_diff.is_empty():
			report["baseline_diff"] = baseline_diff

	var abs_out := _resolve_path(_out_dir)
	var json_path := abs_out.path_join("perf_report.json")
	var txt_path := abs_out.path_join("perf_report.txt")
	_write_file(json_path, JSON.stringify(report, "  "))
	var txt_body := _format_text_report(report, baseline_diff)
	_write_file(txt_path, txt_body)

	if not _save_baseline_path.is_empty():
		var abs_base := _resolve_path(_save_baseline_path)
		DirAccess.make_dir_recursive_absolute(abs_base.get_base_dir())
		_write_file(abs_base, JSON.stringify(report, "  "))
		print("PERF_BASELINE_SAVED path=%s" % abs_base)

	print("PERF_SUMMARY avg_fps=%.1f min_fps=%.1f max_frame_ms=%.2f peak_draws=%d peak_shadow_meshes=%d peak_nodes3d=%d report=%s" % [
		float(summary["mean_fps"]),
		float(summary["min_fps"]),
		float(summary["worst_max_ms"]),
		int(summary["peak_draw_calls"]),
		int(summary["peak_shadow_meshes"]),
		int(summary["peak_nodes_3d"]),
		txt_path,
	])

	if not baseline_diff.is_empty():
		for sid in baseline_diff.keys():
			var d: Dictionary = baseline_diff[sid]
			print("PERF_DELTA region=%s fps=%+.1f frame_ms=%+.2f draws=%+d shadow_meshes=%+d nodes3d=%+d" % [
				sid,
				float(d["delta_fps"]),
				float(d["delta_ms"]),
				int(d["delta_draws"]),
				int(d["delta_shadow_meshes"]),
				int(d["delta_nodes_3d"]),
			])

	if not _gate_failures.is_empty():
		for gf in _gate_failures:
			print("PERF_GATE_FAIL %s" % gf)
	print("PERF_DONE count=%d gates_failed=%d" % [_results.size(), _gate_failures.size()])
	main.get_tree().quit(1 if not _gate_failures.is_empty() else 0)


func _build_summary() -> Dictionary:
	var sum_fps := 0.0
	var min_fps := 999999.0
	var worst_max_ms := 0.0
	var peak_draws := 0
	var peak_shadow := 0
	var peak_nodes := 0
	var worst_region := ""
	for r in _results:
		var fps := float(r["avg_fps"])
		sum_fps += fps
		if fps < min_fps:
			min_fps = fps
			worst_region = str(r["id"])
		worst_max_ms = maxf(worst_max_ms, float(r["max_ms"]))
		peak_draws = maxi(peak_draws, int(r["draw_calls"]))
		var b: Dictionary = r["scene_budget"]
		peak_shadow = maxi(peak_shadow, int(b["meshes_shadow"]))
		peak_nodes = maxi(peak_nodes, int(b["nodes_3d"]))
	var n := maxi(1, _results.size())
	return {
		"mean_fps": snappedf(sum_fps / float(n), 0.1),
		"min_fps": snappedf(min_fps if not _results.is_empty() else 0.0, 0.1),
		"worst_fps_region": worst_region,
		"worst_max_ms": snappedf(worst_max_ms, 0.01),
		"peak_draw_calls": peak_draws,
		"peak_shadow_meshes": peak_shadow,
		"peak_nodes_3d": peak_nodes,
	}


func _compute_baseline_diff(path_str: String) -> Dictionary:
	var abs_p := _resolve_path(path_str)
	if not FileAccess.file_exists(abs_p):
		print("PERF_COMPARE_MISSING path=%s" % abs_p)
		return {}
	var raw := FileAccess.get_file_as_string(abs_p)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary) or not parsed.has("scenarios"):
		return {}
	var base_by_id: Dictionary = {}
	for sr in parsed["scenarios"]:
		if sr is Dictionary and sr.has("id"):
			base_by_id[str(sr["id"])] = sr
	var diffs: Dictionary = {}
	for cur in _results:
		var sid := str(cur["id"])
		if not base_by_id.has(sid):
			continue
		var b: Dictionary = base_by_id[sid]
		var cb: Dictionary = cur["scene_budget"]
		var bb: Dictionary = b.get("scene_budget", {})
		diffs[sid] = {
			"delta_fps": snappedf(float(cur["avg_fps"]) - float(b.get("avg_fps", 0.0)), 0.1),
			"delta_ms": snappedf(float(cur["frame_ms"]) - float(b.get("frame_ms", 0.0)), 0.02),
			"delta_p95_ms": snappedf(float(cur["p95_ms"]) - float(b.get("p95_ms", 0.0)), 0.02),
			"delta_draws": int(cur["draw_calls"]) - int(b.get("draw_calls", 0)),
			"delta_shadow_meshes": int(cb["meshes_shadow"]) - int(bb.get("meshes_shadow", 0)),
			"delta_nodes_3d": int(cb["nodes_3d"]) - int(bb.get("nodes_3d", 0)),
		}
	return diffs


func _format_text_report(report: Dictionary, baseline_diff: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("=== WINGS OF THE BROTHERHOOD -- HD-2D PERFORMANCE & BUDGET REPORT ===")
	lines.append("Timestamp: %s | GPU: %s | Frames/scenario: %d | Orbit: %s" % [
		str(report["timestamp"]),
		str(report["renderer"]),
		int(report["frames_per_scenario"]),
		str(report["orbit_camera"]),
	])
	lines.append("")
	lines.append("%-16s %7s %7s %7s %7s %7s %6s %7s %7s %6s %5s %5s %4s" % [
		"Scenario", "AvgFPS", "AvgMs", "P95Ms", "MaxMs", "LoadMs", "Draws", "Meshes", "ShdMsh", "MMInst", "Spr3D", "Mats", "Mnt"
	])
	lines.append("-".repeat(110))
	for r in _results:
		var b: Dictionary = r["scene_budget"]
		lines.append("%-16s %7.1f %7.2f %7.2f %7.2f %7.1f %6d %7d %7d %6d %5d %5d %4d" % [
			str(r["id"]),
			float(r["avg_fps"]),
			float(r["frame_ms"]),
			float(r["p95_ms"]),
			float(r["max_ms"]),
			float(r["load_ms"]),
			int(r["draw_calls"]),
			int(b["meshes_vis"]),
			int(b["meshes_shadow"]),
			int(b["multimesh_instances"]),
			int(b["sprites_3d_vis"]),
			int(b["unique_materials"]),
			int(r["mounted_count"]),
		])
	lines.append("")
	lines.append("Hotspot Subtrees (Top Renderables per Scenario):")
	for r in _results:
		var b: Dictionary = r["scene_budget"]
		var parts: Array[String] = []
		for st in b["top_subtrees"]:
			parts.append("%s=%d" % [str(st["name"]), int(st["renderables"])])
		lines.append("  %-16s [%s]: %s" % [
			str(r["id"]),
			",".join(r["mounted_regions"]),
			", ".join(parts),
		])

	if not baseline_diff.is_empty():
		lines.append("")
		lines.append("Delta vs Baseline (%s):" % _compare_path)
		for sid in baseline_diff.keys():
			var d: Dictionary = baseline_diff[sid]
			lines.append("  %-16s fps=%+.1f  avg_ms=%+.2f  p95_ms=%+.2f  draws=%+d  shadow_meshes=%+d  nodes3d=%+d" % [
				sid,
				float(d["delta_fps"]),
				float(d["delta_ms"]),
				float(d["delta_p95_ms"]),
				int(d["delta_draws"]),
				int(d["delta_shadow_meshes"]),
				int(d["delta_nodes_3d"]),
			])

	if not _gate_failures.is_empty():
		lines.append("")
		lines.append("REGRESSION GATE FAILURES:")
		for gf in _gate_failures:
			lines.append("  - " + gf)

	return "\n".join(lines) + "\n"


func _resolve_path(p: String) -> String:
	if p.is_absolute_path():
		return p
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	return ProjectSettings.globalize_path("res://" + p)


func _write_file(abs_path: String, text: String) -> void:
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
