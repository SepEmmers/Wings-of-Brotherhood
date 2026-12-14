extends RefCounted

## Offscreen / quick-windowed PNG viewport capture runner (--visual-audit).
## Renders real OpenGL frames (with SubViewports, shadows, lights, UI & dialogue boxes)
## to tools/audit_shots/*.png so agents inspect real rendered frames before reporting done.

const SHOT_OUT_DIR := "tools/audit_shots"
const AERIAL_OUT_DIR := "tools/audit_shots/aerial"
const PerfBenchmarkAuditScript := preload("res://scripts/tools/PerfBenchmarkAudit.gd")
const PlaythroughAuditScript := preload("res://scripts/tools/PlaythroughVisualAudit.gd")

var main = null
var active: bool = false
var _perf_runner = null
var _playthrough_runner = null
var _aerial_mode: bool = false
var _no_fog_mode: bool = false
var _aerial_opts: Dictionary = {}
var _shots: Array[Dictionary] = []
var _shot_idx: int = -1
var _wait_frames: int = 0
var _invariant_failures: Array[String] = []
var _temp_boot_overlay: CanvasLayer = null


static func should_run() -> bool:
	if PerfBenchmarkAuditScript.should_run():
		return true
	if PlaythroughAuditScript.should_run():
		return true
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for arg in all_args:
		var s := str(arg)
		if s == "--visual-audit" or s == "--audit-aerial" or s == "--audit-no-fog" or s.begins_with("--audit-filter"):
			return true
	return false


static func _has_flag(flag_name: String) -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if str(arg) == flag_name:
			return true
	return false


static func _get_float_arg(prefix: String, default_val: float) -> float:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s.begins_with(prefix):
			var raw := s.substr(prefix.length()).strip_edges()
			if raw.is_valid_float():
				return float(raw)
	return default_val


static func _get_filter() -> Array[String]:
	var out: Array[String] = []
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s.begins_with("--audit-filter="):
			for part in s.substr("--audit-filter=".length()).split(",", false):
				out.append(part.strip_edges())
	return out


func start(main_node) -> void:
	main = main_node
	GameState.suppress_item_banner = true
	if PerfBenchmarkAuditScript.should_run():
		_perf_runner = PerfBenchmarkAuditScript.new()
		_perf_runner.start(main_node)
		active = _perf_runner.active
		return
	if PlaythroughAuditScript.should_run():
		_playthrough_runner = PlaythroughAuditScript.new()
		_playthrough_runner.start(main_node)
		active = _playthrough_runner.active
		return
	_aerial_mode = _has_flag("--audit-aerial")
	_no_fog_mode = _aerial_mode or _has_flag("--audit-no-fog")
	_aerial_opts = {
		"pitch_deg": _get_float_arg("--aerial-pitch=", 66.0),
		"dist": _get_float_arg("--aerial-dist=", 0.0),
		"yaw_deg": _get_float_arg("--aerial-yaw=", 0.0),
		"fov": _get_float_arg("--aerial-fov=", 42.0),
		"far": 700.0,
	}
	var out_dir := AERIAL_OUT_DIR if _aerial_mode else SHOT_OUT_DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out_dir))
	var defs: Array[Dictionary] = [
		{"id": "heist_cliff_leap", "preset": "cutscene_kestrel_escape", "setup": Callable(self, "_setup_heist_cliff_leap")},
		{"id": "heist_sky_glide", "preset": "cutscene_kestrel_escape", "setup": Callable(self, "_setup_heist_sky_glide")},
		{"id": "hatch_climax", "preset": "book2_egg_hatching", "setup": Callable(self, "_setup_hatch_climax")},
		{"id": "hatch_bond", "preset": "book2_egg_hatching", "setup": Callable(self, "_setup_hatch_bond")},
		{"id": "brabant_left", "preset": "book2_brabant_hatchling", "setup": Callable(self, "_setup_brabant_left")},
		{"id": "brabant_dragon_spew", "preset": "book2_brabant_hatchling", "setup": Callable(self, "_setup_brabant_dragon_spew")},
		{"id": "brabant_dragon_eat", "preset": "book2_brabant_hatchling", "setup": Callable(self, "_setup_brabant_dragon_eat")},
		{"id": "brabant_dialogue", "preset": "book2_brabant_hatchling", "setup": Callable(self, "_setup_brabant_dialogue")},
		{"id": "brabant_sluice", "preset": "book2_brabant_hatchling", "setup": Callable(self, "_setup_brabant_sluice")},
		{"id": "hd2d_brabant_camp_close", "preset": "book2_brabant_hd2d", "setup": Callable(self, "_setup_hd2d_brabant_camp_close")},
		{"id": "hd2d_brabant_camp_2d_compare", "preset": "book2_brabant_hd2d", "setup": Callable(self, "_setup_hd2d_brabant_camp_2d_compare")},
		{"id": "hd2d_brabant_vista", "preset": "book2_brabant_hd2d", "setup": Callable(self, "_setup_hd2d_brabant_vista")},
		{"id": "hd2d_brabant_sluice_bridge", "preset": "book2_brabant_hd2d", "setup": Callable(self, "_setup_hd2d_brabant_sluice_bridge")},
		{"id": "hd2d_brabant_dialogue", "preset": "book2_brabant_hd2d", "setup": Callable(self, "_setup_hd2d_brabant_dialogue")},
		{"id": "hd2d_brabant_orbit_angle", "preset": "book2_brabant_hd2d", "setup": Callable(self, "_setup_hd2d_brabant_orbit_angle")},
		{"id": "hd2d_brabant_farmstead_f1", "preset": "book2_brabant_farmstead", "setup": Callable(self, "_setup_hd2d_brabant_farmstead_f1")},
		{"id": "hd2d_brabant_farmstead_crops", "preset": "book2_brabant_farmstead", "setup": Callable(self, "_setup_hd2d_brabant_farmstead_crops")},
		{"id": "brabant_farmstead_f1_2d", "preset": "book2_brabant_farmstead", "setup": Callable(self, "_setup_brabant_farmstead_f1_2d")},
		{"id": "hd2d_brabant_farm_f2_hoard", "preset": "book2_farm_f2_livestock_hoard", "setup": Callable(self, "_setup_hd2d_brabant_farm_f2_hoard")},
		{"id": "hd2d_brabant_farm_f2_pens", "preset": "book2_farm_f2_livestock_hoard", "setup": Callable(self, "_setup_hd2d_brabant_farm_f2_pens")},
		{"id": "hd2d_brabant_farm_ledger_crops", "preset": "book2_farm_f2_livestock_hoard", "setup": Callable(self, "_setup_hd2d_brabant_farm_ledger_crops")},
		{"id": "hd2d_brabant_farm_ledger_livestock", "preset": "book2_farm_f2_livestock_hoard", "setup": Callable(self, "_setup_hd2d_brabant_farm_ledger_livestock")},
		{"id": "hd2d_bruges_ship_quay", "preset": "ship_docked", "setup": Callable(self, "_setup_hd2d_bruges_ship_quay")},
		{"id": "hd2d_bruges_ship_detail", "preset": "ship_docked", "setup": Callable(self, "_setup_hd2d_bruges_ship_detail")},
		{"id": "hd2d_bruges_bakery_square", "preset": "bruges_free", "setup": Callable(self, "_setup_hd2d_bruges_bakery_square")},
		{"id": "hd2d_cel_storybook", "preset": "bruges_free", "setup": Callable(self, "_setup_hd2d_cel_storybook")},
		{"id": "hd2d_cel_woodcut", "preset": "bruges_free", "setup": Callable(self, "_setup_hd2d_cel_woodcut")},
		{"id": "hd2d_bruges_cottage_2d_compare", "preset": "bruges_free", "setup": Callable(self, "_setup_hd2d_bruges_cottage_2d_compare")},
		{"id": "hd2d_bruges_dawn_stealth", "preset": "ambush", "setup": Callable(self, "_setup_hd2d_bruges_dawn_stealth")},
		{"id": "hd2d_settings_gameplay", "preset": "bruges_free", "setup": Callable(self, "_setup_hd2d_settings_gameplay")},
		{"id": "hd2d_boy_orbit_remap", "preset": "book2_brabant_hd2d", "setup": Callable(self, "_setup_hd2d_boy_orbit_remap")},
		{"id": "hd2d_willem_house_evening", "preset": "house_evening", "setup": Callable(self, "_setup_hd2d_willem_house_evening")},
		{"id": "hd2d_willem_house_dawn", "preset": "dawn_clue", "setup": Callable(self, "_setup_hd2d_willem_house_dawn")},
		{"id": "hd2d_bruges_ship_wake_vista", "preset": "boat_sailing", "setup": Callable(self, "_setup_hd2d_bruges_ship_wake_vista")},
		{"id": "hd2d_bruges_city_markt", "preset": "act4_bruges_city", "setup": Callable(self, "_setup_hd2d_bruges_city_markt")},
		{"id": "hd2d_bruges_city_canal_tail", "preset": "act4_priest_tail", "setup": Callable(self, "_setup_hd2d_bruges_city_canal_tail")},
		{"id": "hd2d_bruges_outskirts_bridge", "preset": "act4_outskirts", "setup": Callable(self, "_setup_hd2d_bruges_outskirts_bridge")},
		{"id": "louvain_west_gate", "preset": "book2_louvain_city", "setup": Callable(self, "_setup_louvain_west_gate")},
		{"id": "louvain_vismarkt", "preset": "book2_louvain_city", "setup": Callable(self, "_setup_louvain_vismarkt")},
		{"id": "louvain_grote_markt", "preset": "book2_louvain_city", "setup": Callable(self, "_setup_louvain_grote_markt")},
		{"id": "louvain_stpeters", "preset": "book2_louvain_city", "setup": Callable(self, "_setup_louvain_stpeters")},
		{"id": "louvain_mason_crane", "preset": "book2_louvain_city", "setup": Callable(self, "_setup_louvain_mason_crane")},
		{"id": "louvain_lakenhalle", "preset": "book2_louvain_city", "setup": Callable(self, "_setup_louvain_lakenhalle")},
		{"id": "louvain_cloister", "preset": "book2_louvain_abbey", "setup": Callable(self, "_setup_louvain_cloister")},
		{"id": "louvain_dungeon_nave", "preset": "book2_louvain_catacombs", "setup": Callable(self, "_setup_louvain_dungeon_nave")},
		{"id": "louvain_dungeon_catacombs", "preset": "book2_louvain_catacombs", "setup": Callable(self, "_setup_louvain_dungeon_catacombs")},
		{"id": "louvain_dungeon_library", "preset": "book2_louvain_catacombs", "setup": Callable(self, "_setup_louvain_dungeon_library")},
		{"id": "old_heverlee_woods", "preset": "book2_old_heverlee", "setup": Callable(self, "_setup_old_heverlee_woods")},
		{"id": "old_heverlee_shrine", "preset": "book2_old_heverlee_shrine", "setup": Callable(self, "_setup_old_heverlee_shrine")},
		{"id": "old_heverlee_shrine_chasm", "preset": "book2_old_heverlee_shrine", "setup": Callable(self, "_setup_old_heverlee_shrine_chasm")},
		{"id": "old_heverlee_shrine_sanctum", "preset": "book2_old_heverlee_shrine", "setup": Callable(self, "_setup_old_heverlee_shrine_sanctum")},
		{"id": "anna_sanctuary_ch1", "preset": "book2_anna_sanctuary", "setup": Callable(self, "_setup_anna_sanctuary_ch1")},
		{"id": "anna_barge_raid", "preset": "book2_anna_barge_raid", "setup": Callable(self, "_setup_anna_barge_raid")},
		{"id": "polish_title_screen", "preset": "boat_sailing", "setup": Callable(self, "_setup_polish_title_screen")},
		{"id": "polish_port_north_gate", "preset": "bruges_free", "setup": Callable(self, "_setup_polish_port_north_gate")},
		{"id": "polish_port_willem_cottage", "preset": "bruges_free", "setup": Callable(self, "_setup_polish_port_willem_cottage")},
		{"id": "polish_willem_house_4room", "preset": "house_evening", "setup": Callable(self, "_setup_polish_willem_house_4room")},
		{"id": "polish_outskirts_cover", "preset": "act4_outskirts", "setup": Callable(self, "_setup_polish_outskirts_cover")},
		{"id": "polish_bruges_south_gate", "preset": "act4_bruges_city", "setup": Callable(self, "_setup_polish_bruges_south_gate")},
		{"id": "polish_bruges_dropped_note", "preset": "act4_bruges_city", "setup": Callable(self, "_setup_polish_bruges_dropped_note")},
		{"id": "polish_sanctuary_scout", "preset": "act4_egg_debate", "setup": Callable(self, "_setup_polish_sanctuary_scout")},
		{"id": "hd2d_sanctuary_courtyard", "preset": "act2_year5", "setup": Callable(self, "_setup_hd2d_sanctuary_courtyard")},
		{"id": "hd2d_virelai_flight", "preset": "virelai_sortie1", "setup": Callable(self, "_setup_hd2d_virelai_flight")},
		{"id": "hd2d_frontier_wilds_hollow", "preset": "act3_wilds", "setup": Callable(self, "_setup_hd2d_frontier_wilds_hollow")},
		{"id": "hd2d_frontier_wilds_river", "preset": "act3_wilds", "setup": Callable(self, "_setup_hd2d_frontier_wilds_river")},
		{"id": "hd2d_frontier_wilds_waterfall", "preset": "act3_wilds", "setup": Callable(self, "_setup_hd2d_frontier_wilds_waterfall")},
		{"id": "hd2d_frontier_wilds_creek", "preset": "act3_wilds", "setup": Callable(self, "_setup_hd2d_frontier_wilds_creek")},
		{"id": "hd2d_watchtower_hearth", "preset": "cutscene_hatching", "setup": Callable(self, "_setup_hd2d_watchtower_hearth")},
		{"id": "hd2d_custom_dungeon", "preset": "book2_custom_dungeon", "setup": Callable(self, "_setup_hd2d_custom_dungeon")},
		{"id": "hd2d_dragon_s3_saddled", "preset": "book2_phase3_dragon_flight", "setup": Callable(self, "_setup_hd2d_dragon_s3_saddled")},
		{"id": "hd2d_dragon_s4_soaring", "preset": "book2_phase3_dragon_flight", "setup": Callable(self, "_setup_hd2d_dragon_s4_soaring")},
		{"id": "hd2d_dragon_s4_fly_down", "preset": "book2_phase3_dragon_flight", "setup": Callable(self, "_setup_hd2d_dragon_s4_fly_down")},
		{"id": "hd2d_dragon_s4_gust", "preset": "book2_phase3_dragon_flight", "setup": Callable(self, "_setup_hd2d_dragon_s4_gust")},
		{"id": "hd2d_dragon_s4_grab", "preset": "book2_phase3_dragon_flight", "setup": Callable(self, "_setup_hd2d_dragon_s4_grab")},
		{"id": "hd2d_dragon_s4_carry_crate", "preset": "book2_phase3_dragon_flight", "setup": Callable(self, "_setup_hd2d_dragon_s4_carry_crate")},
		{"id": "hd2d_dragon_s4_flame", "preset": "book2_phase3_dragon_flight", "setup": Callable(self, "_setup_hd2d_dragon_s4_flame")},
		{"id": "zelda_world_map", "preset": "book2_louvain_city", "setup": Callable(self, "_setup_zelda_world_map")},
		{"id": "zelda_dungeon_map", "preset": "book2_louvain_catacombs", "setup": Callable(self, "_setup_zelda_dungeon_map")},
		{"id": "boot_loading_screen", "preset": "boat_sailing", "setup": Callable(self, "_setup_boot_loading_screen")},
		{"id": "cathedral_exit_louvain", "preset": "book2_louvain_catacombs", "setup": Callable(self, "_setup_cathedral_exit_louvain")},
	]
	defs.append_array(load("res://scripts/tools/VisualAuditRageShots.gd").get_shot_defs(self))
	defs.append_array(load("res://scripts/tools/VisualAuditGhentShots.gd").get_shot_defs(self))
	defs.append_array(load("res://scripts/tools/VisualAuditOpenWorldShots.gd").get_shot_defs(self))
	var aerial_defs: Array[Dictionary] = load("res://scripts/tools/VisualAuditAerialShots.gd").get_shot_defs(self)
	var flt := _get_filter()
	_shots.clear()
	if _aerial_mode and flt.is_empty():
		_shots.append_array(aerial_defs)
	else:
		var all_defs: Array[Dictionary] = []
		all_defs.append_array(aerial_defs)
		all_defs.append_array(defs)
		for d in all_defs:
			var sid := str(d["id"])
			var preset := str(d["preset"])
			var rid := str(d.get("region_id", ""))
			if flt.is_empty():
				if not bool(d.get("is_aerial_overview", false)):
					_shots.append(d)
			elif flt.has(sid) or flt.has(preset) or (not rid.is_empty() and flt.has(rid)):
				_shots.append(d)
	if _shots.is_empty():
		print("AUDIT_SKIP no matching shots")
		main.get_tree().quit(0)
		return
	active = true
	_shot_idx = -1
	_advance_shot()


func step(delta: float) -> void:
	if not active or main == null:
		return
	if _perf_runner != null:
		_perf_runner.step(delta)
		active = _perf_runner.active
		return
	if _playthrough_runner != null:
		_playthrough_runner.step(delta)
		active = _playthrough_runner.active
		return
	if _wait_frames > 0:
		_wait_frames -= 1
		if _wait_frames == 3 and _shot_idx >= 0 and _shot_idx < _shots.size() and str(_shots[_shot_idx]["id"]) == "hd2d_settings_gameplay":
			var sp = main.ui.settings_panel if main.ui != null else null
			if sp != null and sp.tab_pages.size() > 1:
				for ch in sp.tab_pages[1].get_children():
					if ch is ScrollContainer:
						(ch as ScrollContainer).scroll_vertical = 600
		if _wait_frames == 0:
			if not _shots.is_empty() and _shot_idx >= 0 and _shot_idx < _shots.size():
				var sid := str(_shots[_shot_idx]["id"])
				if sid.begins_with("rage_") or sid == "hd2d_bruges_city_markt":
					var inv_err: String = load("res://scripts/tools/VisualAuditRageShots.gd").verify_visual_invariants(main, sid)
					if not inv_err.is_empty():
						var msg := "VISUAL_AUDIT_FAIL [%s]: %s" % [sid, inv_err]
						push_error(msg)
						print(msg)
						_invariant_failures.append(msg)
			_capture_current()
			_advance_shot()


func _advance_shot() -> void:
	if is_instance_valid(_temp_boot_overlay):
		_temp_boot_overlay.queue_free()
		_temp_boot_overlay = null
	_shot_idx += 1
	if _shot_idx >= _shots.size():
		active = false
		if not _invariant_failures.is_empty():
			print("AUDIT_INVARIANT_FAILS count=%d" % _invariant_failures.size())
		print("AUDIT_DONE count=%d" % _shots.size())
		main.get_tree().quit(1 if not _invariant_failures.is_empty() else 0)
		return
	var spec: Dictionary = _shots[_shot_idx]
	GameState.hd2d_cel_mode = "off"
	main._playtest_jump_to(str(spec["preset"]))
	var cb: Callable = spec.get("setup", Callable())
	if cb.is_valid():
		cb.call()
	var sid := str(spec["id"])
	if not (sid.begins_with("hatch_") or sid.begins_with("heist_") or sid in ["polish_title_screen", "zelda_world_map", "zelda_dungeon_map", "boot_loading_screen"]) and main.camera != null:
		main.camera.position = main.player.position
		main.camera.reset_smoothing()
	if main.companion != null:
		main.companion.queue_redraw()
	if main.active_region != null:
		main.active_region.queue_redraw()
		main.active_region.queue_foreground_redraw()
		if main.active_region.get("hd2d_stage") != null:
			main.active_region.hd2d_stage.step(0.016, Time.get_ticks_msec() * 0.001)
			main.active_region.hd2d_stage.snap_camera()
	var wh = main.get("hd2d_world_host")
	if wh != null and wh.has_method("is_hd2d_active") and wh.is_hd2d_active():
		var wsm = main.get("world_stream_manager")
		var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
		wh.step(0.016, main.active_region, mounted)
		if wh.has_method("snap_camera"):
			wh.snap_camera()
	if (_aerial_mode or _no_fog_mode) and not bool(spec.get("is_aerial_overview", false)):
		load("res://scripts/tools/VisualAuditAerialShots.gd").apply_aerial_and_fog_overrides(main, _aerial_mode, _no_fog_mode, _aerial_opts)
	_wait_frames = 5


func _setup_hatch_climax() -> void:
	var cs = main.active_region.hatching_cutscene
	if cs == null:
		return
	cs._enter_closeup_stage_1()
	cs.step(1.7)
	cs.step(1.8)
	cs.step(1.5)
	cs.step(1.85)
	if main.ui != null:
		main.ui.set_fade(0.0, true)
		main.ui.letterbox_amount = 1.0
		main.ui.process_ui(0.01)
	if cs.canvas_node != null:
		cs.canvas_node.queue_redraw()


func _setup_heist_cliff_leap() -> void:
	var cs = main.active_region.heist_cutscene
	if cs == null:
		return
	cs._enter_escape_balcony()
	cs.step(0.6)
	cs.step(0.9)
	cs.step(0.55)
	if main.ui != null:
		main.ui.set_fade(0.0, true)
		main.ui.letterbox_amount = 1.0
		main.ui.process_ui(0.01)
	if cs.canvas_node != null:
		cs.canvas_node.queue_redraw()


func _setup_heist_sky_glide() -> void:
	var cs = main.active_region.heist_cutscene
	if cs == null:
		return
	cs._enter_escape_balcony()
	cs.step(1.4)
	cs.step(1.4)
	cs.step(0.9)
	if main.ui != null:
		main.ui.set_fade(0.0, true)
		main.ui.letterbox_amount = 1.0
		main.ui.process_ui(0.01)
	if cs.canvas_node != null:
		cs.canvas_node.queue_redraw()


func _setup_hatch_bond() -> void:
	var cs = main.active_region.hatching_cutscene
	if cs == null:
		return
	_setup_hatch_climax()
	cs.step(1.1)
	cs.step(1.6)
	if main.ui != null:
		main.ui.set_fade(0.0, true)
		main.ui.letterbox_amount = 1.0
		main.ui.process_ui(0.01)
	if cs.canvas_node != null:
		cs.canvas_node.queue_redraw()


func _capture_current() -> void:
	var spec: Dictionary = _shots[_shot_idx]
	var tex: ViewportTexture = main.get_viewport().get_texture()
	if tex == null:
		push_error("AUDIT_FAIL null viewport texture on " + str(spec["id"]))
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		push_error("AUDIT_FAIL empty image on " + str(spec["id"]))
		return
	var shot_id := str(spec["id"])
	var out_dir := AERIAL_OUT_DIR if _aerial_mode else SHOT_OUT_DIR
	var file_stem := shot_id if (not _aerial_mode or shot_id.begins_with("aerial_")) else ("aerial_" + shot_id)
	var save_path := ProjectSettings.globalize_path("res://%s/%s.png" % [out_dir, file_stem])
	var err := img.save_png(save_path)
	print("AUDIT_SHOT id=%s err=%d path=%s" % [file_stem, err, save_path])


func _setup_brabant_left() -> void:
	GameState.hatchling_fed_count = 0
	main.player.position = Vector2(930, 700)
	main.player.facing = Vector2.LEFT
	main.player.is_moving = false
	main.companion.facing = Vector2.LEFT
	main.companion.global_position = Vector2(972, 704)
	main.companion.is_moving = false


func _setup_brabant_dragon_spew() -> void:
	GameState.hatchling_fed_count = 1
	var bz0 := Vector2(main.active_region.brazier_states[0]["pos"])
	main.player.position = bz0 + Vector2(0, 48)
	main.player.facing = Vector2.UP
	main.companion.global_position = bz0 + Vector2(-36, 40)
	main.companion._command_cooldown = 0.0
	main.companion.trigger_command()
	for _i in range(6):
		main.companion.step(0.05)


func _setup_brabant_dragon_eat() -> void:
	GameState.hatchling_fed_count = 1
	main.player.position = Vector2(930, 700)
	main.player.facing = Vector2.RIGHT
	main.companion.global_position = Vector2(912, 712)
	main.companion.play_eat_animation(main.active_region.CAMPFIRE_POS)
	for _i in range(7):
		main.companion.step(0.06)
	main.companion.stay_pos = main.companion.global_position


func _setup_brabant_dialogue() -> void:
	GameState.hatchling_fed_count = 1
	GameState.dragon_bond = 22
	main.player.position = Vector2(930, 695)
	main.ui.show_dialogue([
		{
			"speaker": GameState.player_name,
			"portrait": "portrait_boy17_neutral.png",
			"text": "Hold up—see those crimson Church lanterns and halberd silhouettes beyond the gate arch? Let us make sure four full wrapped lines fit cleanly without clipping near the taskbar!"
		}
	])
	if main.ui.dialogue_panel != null:
		main.ui.dialogue_panel.dialogue_visible_chars = main.ui.dialogue_panel.dialogue_full_text.length()
		main.ui.dialogue_panel.dialogue_label.text = main.ui.dialogue_panel.dialogue_full_text


func _setup_brabant_sluice() -> void:
	GameState.hatchling_fed_count = 1
	GameState.dragon_bond = 22
	GameState.brabant_vent_unlocked = false
	main.active_region.set_body_collision_enabled(main.active_region.gate_body, true)
	main.active_region.gate_open_anim = 0.0
	main.player.position = Vector2(1312, 608)
	main.player.facing = Vector2.RIGHT
	main.companion.global_position = Vector2(1284, 616)


func _setup_hd2d_brabant_camp_close() -> void:
	main.player.position = Vector2(920, 706)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.companion.global_position = Vector2(886, 718)
	main.companion.facing = Vector2.RIGHT
	main.companion.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)


func _setup_hd2d_brabant_camp_2d_compare() -> void:
	_setup_hd2d_brabant_camp_close()
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_hd2d_enabled(false)


func _setup_hd2d_brabant_vista() -> void:
	main.player.position = Vector2(1080, 690)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.companion.global_position = Vector2(1044, 706)
	main.companion.facing = Vector2.RIGHT
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_wide_vista(true)


func _setup_hd2d_brabant_sluice_bridge() -> void:
	GameState.brabant_vent_unlocked = true
	main.active_region._vent_lever_tripped = true
	main.active_region.gate_open_anim = 1.0
	main.active_region.brazier_states[1]["lit"] = true
	main.player.position = Vector2(1510, 708)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.companion.global_position = Vector2(1472, 720)
	main.companion.facing = Vector2.RIGHT


func _setup_hd2d_brabant_dialogue() -> void:
	_setup_hd2d_brabant_camp_close()
	main.active_region.last_interacted_pos = main.active_region.CAMPFIRE_POS
	main.ui.show_dialogue([
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Warm snapping embers right in my chest—look at the fen mist rising around that old waterwheel! Press [H] anytime to flip between HD-2D and classic 2D."
		}
	])
	if main.ui.dialogue_panel != null:
		main.ui.dialogue_panel.dialogue_visible_chars = main.ui.dialogue_panel.dialogue_full_text.length()
		main.ui.dialogue_panel.dialogue_label.text = main.ui.dialogue_panel.dialogue_full_text


func _setup_hd2d_brabant_orbit_angle() -> void:
	_setup_hd2d_brabant_camp_close()
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(42.0, 26.0, 14.0)


func _setup_hd2d_brabant_farmstead_f1() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(780, 660)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.companion.global_position = Vector2(822, 672)
	main.companion.facing = Vector2.LEFT
	main.companion.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(0.0, 32.0, 20.0)


func _setup_hd2d_brabant_farmstead_crops() -> void:
	main.ui.hide_all_overlays()
	if GameState.farm_plots.size() >= 2:
		GameState.farm_plots[1]["charred"] = true
	main.player.position = Vector2(460, 560)
	main.player.facing = Vector2.UP
	main.player.is_moving = false
	main.companion.global_position = Vector2(496, 548)
	main.companion.facing = Vector2.UP
	main.companion.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-12.0, 28.0, 13.5)


func _setup_brabant_farmstead_f1_2d() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(760, 650)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.companion.global_position = Vector2(800, 664)
	main.companion.facing = Vector2.LEFT
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_hd2d_enabled(false)


func _setup_hd2d_brabant_farm_f2_hoard() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(1140, 560)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.companion.global_position = Vector2(1210, 540)
	main.companion.facing = Vector2.LEFT
	main.companion.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-10.0, 30.0, 14.0)


func _setup_hd2d_brabant_farm_f2_pens() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(1432, 558)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.companion.global_position = Vector2(1402, 576)
	main.companion.facing = Vector2.RIGHT
	main.companion.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(10.0, 31.0, 15.5)


func _setup_hd2d_brabant_farm_ledger_crops() -> void:
	_setup_hd2d_brabant_farm_f2_hoard()
	main.ui.open_farm_ledger(0)


func _setup_hd2d_brabant_farm_ledger_livestock() -> void:
	_setup_hd2d_brabant_farm_f2_hoard()
	main.ui.open_farm_ledger(1)


func _setup_hd2d_bruges_ship_quay() -> void:
	main.ui.hide_all_overlays()
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-14.0, 30.5, 21.0)


func _setup_hd2d_bruges_ship_detail() -> void:
	main.ui.hide_all_overlays()
	main.player.facing = Vector2.DOWN
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(34.0, 21.0, 14.5)


func _setup_hd2d_cel_storybook() -> void:
	_setup_hd2d_bruges_bakery_square()
	GameState.hd2d_cel_mode = "storybook"


func _setup_hd2d_cel_woodcut() -> void:
	_setup_hd2d_bruges_bakery_square()
	GameState.hd2d_cel_mode = "woodcut"


func _setup_hd2d_bruges_bakery_square() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(778, 654)
	main.player.facing = Vector2.UP
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(10.0, 30.5, 21.0)


func _setup_hd2d_bruges_cottage_2d_compare() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(1312, 874)
	main.player.facing = Vector2.UP
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_hd2d_enabled(false)


func _setup_hd2d_bruges_dawn_stealth() -> void:
	main.ui.hide_all_overlays()
	main.active_region.dawn_peek_timer = 0.0
	main.player.position = Vector2(1062, 622)
	main.player.facing = Vector2.UP
	main.player.is_moving = false
	if main.active_region.watchman_patrols.size() > 0:
		main.active_region.watchman_patrols[0]["t"] = 0.25
		main.active_region.watchman_patrols[0]["dir_sign"] = 1.0
		main.active_region.watchman_patrols[0]["pos"] = Vector2(1129, 560)
		main.active_region.watchman_patrols[0]["dir"] = Vector2.LEFT
		main.active_region.watchman_patrols[0]["pause"] = 0.0
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-8.0, 31.5, 21.5)


func _setup_hd2d_settings_gameplay() -> void:
	main.ui.hide_all_overlays()
	main.ui.open_settings(1)


func _setup_hd2d_boy_orbit_remap() -> void:
	_setup_hd2d_brabant_camp_close()
	main.player.facing = Vector2.UP
	main.companion.facing = Vector2.UP
	main.player.set_camera_yaw(deg_to_rad(90.0))
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(90.0, 34.0, 14.5)


func _setup_hd2d_willem_house_evening() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(640, 488)
	main.player.facing = Vector2.UP
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(0.0, 38.0, 13.5)


func _setup_hd2d_willem_house_dawn() -> void:
	main.ui.hide_all_overlays()
	main.active_region.dawn_clue_pan_timer = 0.0
	main.player.position = Vector2(640, 492)
	main.player.facing = Vector2.DOWN
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(0.0, 38.0, 13.2)


func _setup_hd2d_bruges_ship_wake_vista() -> void:
	main.ui.hide_all_overlays()
	main.active_region.ship_pos = Vector2(150, 310)
	main.player.position = main.active_region.ship_pos + Vector2(0, 26)
	main.player.facing = Vector2.DOWN
	main.player.is_moving = false
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_wide_vista(true)


func _setup_hd2d_bruges_city_markt() -> void:
	main.ui.hide_all_overlays()
	main.active_region.city_cam_focus_t = 0.0
	main.player.position = Vector2(1445, 1265)
	main.player.facing = Vector2.UP
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-10.0, 30.0, 23.0)


func _setup_hd2d_bruges_city_canal_tail() -> void:
	main.ui.hide_all_overlays()
	main.active_region.city_cam_focus_t = 0.0
	main.player.position = Vector2(2070, 502)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.active_region.priest_pos = Vector2(2205, 498)
	main.active_region.priest_state = "glance"
	main.active_region.priest_state_timer = 1.4
	main.active_region.priest_base_look_dir = Vector2(0.75, 0.66).normalized()
	main.active_region.priest_look_dir = Vector2(0.75, 0.66).normalized()
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(8.0, 31.0, 22.0)


func _setup_hd2d_bruges_outskirts_bridge() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(1060, 548)
	main.player.facing = Vector2.RIGHT
	main.player.is_moving = false
	main.active_region.update_nearest_interactable(main.player.position)
	if main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-10.0, 30.5, 21.0)


func _setup_louvain_west_gate() -> void:
	main.player.position = Vector2(226, 1040)
	main.companion.global_position = Vector2(246, 1054)


func _setup_louvain_vismarkt() -> void:
	main.player.position = Vector2(624, 886)
	main.companion.global_position = Vector2(598, 898)


func _setup_louvain_grote_markt() -> void:
	main.player.position = Vector2(1048, 998)
	main.companion.global_position = Vector2(1018, 1006)


func _setup_louvain_stpeters() -> void:
	GameState.louvain_mason_done = true
	main.player.position = Vector2(866, 650)
	main.companion.global_position = Vector2(842, 658)


func _setup_louvain_mason_crane() -> void:
	GameState.louvain_mason_stone_hauled = true
	main.player.position = Vector2(1148, 770)
	main.companion.global_position = Vector2(1122, 776)
	main.ui.open_mason_minigame()
	if main.ui.mason_minigame != null:
		main.ui.mason_minigame.placed_tiers.assign([
			{"kind": "course", "w": 128.0, "h": 30.0, "x": 270.0, "y": 194.0},
			{"kind": "lancet", "w": 104.0, "h": 32.0, "x": 270.0, "y": 162.0},
		])
		main.ui.mason_minigame.current_tier = 2
		main.ui.mason_minigame.feedback_msg = "Plumb & mortar-locked! Ready next tier."
		main.ui.mason_minigame._sync_labels()
		main.ui.mason_minigame.board.queue_redraw()


func _setup_louvain_lakenhalle() -> void:
	main.player.position = Vector2(780, 1388)
	main.companion.global_position = Vector2(752, 1396)


func _setup_louvain_cloister() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(1410, 480)
	main.companion.global_position = Vector2(1382, 496)


func _setup_louvain_dungeon_nave() -> void:
	main.ui.hide_all_overlays()
	GameState.louvain_brazier_lit = true
	main.active_region.nave_candles.assign([true, true, true, true])
	main.active_region.altar_slide_k = 1.0
	main.active_region._rebuild_colliders()
	main.active_region._switch_floor(0, Vector2(480, 340), Vector2.UP, true)


func _setup_louvain_dungeon_catacombs() -> void:
	main.ui.hide_all_overlays()
	main.active_region.crypt_torches.assign([true, true, true, true, true])
	main.active_region.grave_states["r2c2"] = true
	main.active_region.grave_anim_offsets["r2c2"] = 44.0
	main.active_region.under_grave_traps["r2c2"] = 1.6
	GameState.louvain_crypt_treasure_open = true
	main.active_region.grave_states["r3c4"] = true
	main.active_region.grave_anim_offsets["r3c4"] = 44.0
	main.active_region._rebuild_colliders()
	main.active_region._switch_floor(1, Vector2(1340, 528), Vector2.UP, true)


func _setup_louvain_dungeon_library() -> void:
	main.ui.hide_all_overlays()
	main.active_region._switch_floor(2, Vector2(2360, 470), Vector2.UP, true)


func _setup_old_heverlee_woods() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(540, 526)
	main.player.facing = Vector2.UP
	main.companion.global_position = Vector2(512, 534)


func _setup_old_heverlee_shrine() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(328, 326)
	main.player.facing = Vector2.UP
	main.companion.global_position = Vector2(300, 336)


func _setup_old_heverlee_shrine_chasm() -> void:
	main.ui.hide_all_overlays()
	GameState.shrine_gate1_open = true
	main.active_region.plate_pressed = true
	main.active_region.sconce_w_lit = true
	main.active_region._rebuild_colliders()
	main.player.position = Vector2(732, 442)
	main.player.facing = Vector2.RIGHT
	main.companion.global_position = Vector2(704, 456)


func _setup_old_heverlee_shrine_sanctum() -> void:
	main.ui.hide_all_overlays()
	GameState.shrine_gate1_open = true
	GameState.shrine_gate2_open = true
	main.active_region.sconce_w_lit = true
	main.active_region.sconce_e_lit = true
	main.active_region._rebuild_colliders()
	main.player.position = Vector2(1284, 548)
	main.player.facing = Vector2.UP
	main.companion.global_position = Vector2(1248, 560)


func _setup_anna_sanctuary_ch1() -> void:
	main.ui.hide_all_overlays()
	main.active_region.anna_pos = Vector2(640, 450)
	main.player.position = Vector2(640, 410)


func _setup_anna_barge_raid() -> void:
	main.ui.hide_all_overlays()
	main.active_region.dragon_pos = Vector2(1140, 1020)
	main.active_region.barges[0]["bell_wave_r"] = 108.0
	main.player.position = main.active_region.dragon_pos


func _setup_polish_title_screen() -> void:
	main.load_region("bruges", {"title_bg": true})
	main.ui.show_title_screen(false)
	if main.ui.title_panel != null:
		main.ui.title_panel._process(1.2)


func _setup_polish_port_north_gate() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(720, 146)
	main.player.facing = Vector2.UP


func _setup_polish_port_willem_cottage() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(1312, 874)
	main.player.facing = Vector2.UP


func _setup_polish_willem_house_4room() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(836, 224)
	main.player.facing = Vector2.UP
	main.active_region.update_nearest_interactable(main.player.position)


func _setup_polish_outskirts_cover() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(680, 560)
	main.player.facing = Vector2.RIGHT


func _setup_polish_bruges_south_gate() -> void:
	main.ui.hide_all_overlays()
	if main.active_region.get("city_cam_focus_t") != null:
		main.active_region.city_cam_focus_t = 0.0
	main.player.position = Vector2(1440, 1915)
	main.player.facing = Vector2.DOWN
	main.camera.position = main.player.position
	main.camera.reset_smoothing()


func _setup_polish_bruges_dropped_note() -> void:
	main.ui.hide_all_overlays()
	GameState.city_watergate_skirmish_won = true
	GameState.city_clue_counting_house = false
	main.player.position = Vector2(616, 1468)
	main.player.facing = Vector2.UP
	main.active_region.update_nearest_interactable(main.player.position)
	main.active_region._on_interact_dropped_note()


func _setup_polish_sanctuary_scout() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(342, 504)
	main.ui.show_dialogue([
		{"speaker": "Outpost Scout", "portrait": "portrait_outpost_scout.png", "text": "Captain Anna! Urgent word off the western canal road—Armed Catchpoles are pouring through Bruges gates!"}
	])
	if main.ui.dialogue_panel != null:
		main.ui.dialogue_panel.dialogue_visible_chars = main.ui.dialogue_panel.dialogue_full_text.length()
		main.ui.dialogue_panel.dialogue_label.text = main.ui.dialogue_panel.dialogue_full_text


func _setup_hd2d_sanctuary_courtyard() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(560, 560)
	if main.active_region != null and main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-8.0, 34.0, 22.0)


func _setup_hd2d_virelai_flight() -> void:
	main.ui.hide_all_overlays()
	if main.active_region != null and main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(0.0, 34.0, 23.0)


func _setup_hd2d_frontier_wilds_hollow() -> void:
	_setup_wilds_hd2d(Vector2(1080, 900), Vector2.DOWN, -16.0, 34.0, 24.0)

func _setup_hd2d_frontier_wilds_river() -> void:
	_setup_wilds_hd2d(Vector2(620, 1345), Vector2.LEFT, -12.0, 34.0, 22.0)

func _setup_hd2d_frontier_wilds_waterfall() -> void:
	_setup_wilds_hd2d(Vector2(494, 430), Vector2.DOWN, -14.0, 33.0, 24.0)

func _setup_hd2d_frontier_wilds_creek() -> void:
	_setup_wilds_hd2d(Vector2(2155, 625), Vector2.UP, -10.0, 34.0, 22.0)

func _setup_wilds_hd2d(pos: Vector2, face: Vector2, yaw: float, pitch: float, dist: float) -> void:
	main.ui.hide_all_overlays()
	main.player.position = pos
	main.player.facing = face
	if main.active_region != null and main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(yaw, pitch, dist)


func _setup_hd2d_watchtower_hearth() -> void:
	main.load_region("hearth", {"skip_cutscene": true})
	main.ui.hide_all_overlays()
	var r = main.active_region
	if r != null:
		r.set("cutscene_active", false)
		r.set("egg_warmed_glow", true)
		r.set("anna_arrived", true)
		main.player.position = Vector2(560, 368)
		if r.get("hd2d_stage") != null:
			r.hd2d_stage.set_orbit(-8.0, 36.0, 16.5)


func _setup_hd2d_custom_dungeon() -> void:
	main.ui.hide_all_overlays()
	main.player.position = Vector2(320, 620)
	if main.companion != null:
		main.companion.global_position = Vector2(288, 632)
	if main.active_region != null and main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-8.0, 34.0, 20.0)


func _setup_hd2d_dragon_s3_saddled() -> void:
	main.ui.hide_all_overlays()
	GameState.active_companion_stage = 3
	GameState.max_companion_stage = 3
	main.player.position = Vector2(960, 815)
	main.player.facing = Vector2.RIGHT
	if main.companion != null:
		main.companion.global_position = Vector2(912, 822)
		main.companion.facing = Vector2.RIGHT
		main.companion.is_moving = false
	if main.active_region != null and main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(-12.0, 29.0, 13.5)


func _setup_hd2d_dragon_s4_soaring() -> void:
	_setup_hd2d_dragon_action_base(0.0, 62.0, -10.0, 30.0, 17.5)


func _setup_hd2d_dragon_action_base(hdg: float, alt_px: float, yaw: float, pitch: float, dist: float) -> void:
	main.ui.hide_all_overlays()
	GameState.active_companion_stage = 4
	GameState.max_companion_stage = 4
	var open_pos := Vector2(960, 860)
	main.player.position = open_pos
	main.player.facing = Vector2.from_angle(hdg)
	if main.companion != null:
		main.companion.global_position = open_pos
		main.companion.facing = Vector2.from_angle(hdg)
		var fh = main.companion.get("flight_helper")
		if fh != null:
			fh.toggle_mount(main.companion)
			fh.mount_anim_t = 0.0
			fh.airlift_kind = ""
			fh.airlift_label = ""
			fh.airlift_tex = ""
			fh.gust_fx_t = 0.0
			fh.grab_anim_t = 0.0
			fh.drop_anim_t = 0.0
			fh.flame_anim_t = 0.0
			fh.altitude_tier = 1 if alt_px > 10.0 else 0
			fh.altitude_px = alt_px
			fh.target_altitude_px = alt_px
			fh.heading = hdg
			fh.wing_flap_phase = 1.2
			fh.hover_grab_ready = true
			if main.player.get("mounted_on_dragon") != null:
				main.player.set("mounted_on_dragon", true)
				main.player.set("dragon_mount_lift_px", alt_px + 28.0)
			if main.player.has_method("_update_sprite"):
				main.player.call("_update_sprite")
	if main.active_region != null and main.active_region.get("hd2d_stage") != null:
		main.active_region.hd2d_stage.set_orbit(yaw, pitch, dist)


func _setup_hd2d_dragon_s4_fly_down() -> void:
	_setup_hd2d_dragon_action_base(PI * 0.5, 62.0, -8.0, 32.0, 16.5)


func _setup_hd2d_dragon_s4_gust() -> void:
	_setup_hd2d_dragon_action_base(0.0, 36.0, -10.0, 29.0, 16.5)
	if main.companion != null and main.companion.get("flight_helper") != null:
		var fh = main.companion.flight_helper
		fh.gust_fx_t = 0.42
		fh.gust_fx_origin = Vector2(960, 860)
		fh.gust_fx_dir = Vector2.RIGHT
		fh.gust_fx_range = 210.0


func _ensure_audit_crate(pos: Vector2) -> void:
	var sb = main.active_region.get("sandbox_physics") if main.active_region != null else null
	if sb != null and sb.find_prop("audit_crate").is_empty():
		sb.props.append({"id": "audit_crate", "name": "Crate", "kind": "crate", "tex": "prop_crate.png", "pos": pos, "vel": Vector2.ZERO, "z_height": 0.0, "carried": true, "detonated": false})


func _setup_hd2d_dragon_s4_grab() -> void:
	_setup_hd2d_dragon_action_base(0.0, 72.0, -10.0, 28.0, 15.0)
	_ensure_audit_crate(Vector2(960, 860))
	if main.companion != null and main.companion.get("flight_helper") != null:
		var fh = main.companion.flight_helper
		fh.grab_anim_dur = 2.0
		fh.grab_anim_t = 1.10
		fh.grab_origin_pos = Vector2(960, 860)
		fh.grab_target_pos = Vector2(960, 860)
		fh.airlift_kind = "prop"
		fh.airlift_id = "audit_crate"
		fh.airlift_label = "Crate"
		fh.airlift_tex = "prop_crate.png"


func _setup_hd2d_dragon_s4_carry_crate() -> void:
	_setup_hd2d_dragon_action_base(0.0, 66.0, -10.0, 24.0, 11.5)
	_ensure_audit_crate(Vector2(960, 860))
	if main.companion != null and main.companion.get("flight_helper") != null:
		var fh = main.companion.flight_helper
		fh.grab_anim_t = 0.0
		fh.airlift_kind = "prop"
		fh.airlift_id = "audit_crate"
		fh.airlift_label = "Crate"
		fh.airlift_tex = "prop_crate.png"


func _setup_hd2d_dragon_s4_flame() -> void:
	_setup_hd2d_dragon_action_base(0.0, 58.0, -10.0, 30.0, 17.5)
	if main.companion != null and main.companion.get("flight_helper") != null:
		main.companion.flight_helper.flame_anim_t = 1.1


func _setup_rage_shot(mode: String) -> void:
	load("res://scripts/tools/VisualAuditRageShots.gd").setup_shot(main, mode)


func _setup_ghent_shot(mode: String) -> void:
	load("res://scripts/tools/VisualAuditGhentShots.gd").setup_shot(main, mode)


func _setup_open_world_shot(mode: String) -> void:
	load("res://scripts/tools/VisualAuditOpenWorldShots.gd").setup_shot(main, mode)


func _setup_aerial_region_shot(region_id: String, default_dist: float) -> void:
	load("res://scripts/tools/VisualAuditAerialShots.gd").setup_region_shot(main, region_id, default_dist, _aerial_opts)


func _setup_zelda_world_map() -> void:
	main.ui.hide_all_overlays()
	for rn in ["bruges_port", "bruges_city", "whispering_pines", "ghent_city", "brabant_fens", "louvain", "old_heverlee"]:
		GameState.unlock_realm_node(rn)
	GameState.clear_map_pins()
	GameState.add_map_pin(main.player.position + Vector2(-420, -280), "beacon", "Guild Lookout")
	GameState.add_map_pin(main.player.position + Vector2(640, 220), "sword", "Gate Patrol")
	var mp = main.ui.map_panel
	if mp != null:
		mp.set_player_global_location(main.player.position, main.current_region_id, main._get_map_player_meta())
		mp.on_open()
		mp.set_view_mode(0)
		mp.selected_node_id = "louvain"
		mp.selected_landmark_id = ""
		mp.selected_caper_id = ""
		mp.selected_pin_id = -1
		mp.visible = true
		mp.center_on_player(true)
		mp.refresh()


func _setup_zelda_dungeon_map() -> void:
	main.ui.hide_all_overlays()
	var mp = main.ui.map_panel
	if mp != null:
		mp.set_player_global_location(main.player.position, "louvain_catacombs", main._get_map_player_meta())
		mp.on_open()
		mp.set_view_mode(1)
		mp.visible = true
		mp.refresh()


func _setup_boot_loading_screen() -> void:
	main.ui.hide_all_overlays()
	var ov: CanvasLayer = load("res://scripts/ui/BootLoadingOverlay.gd").new()
	main.add_child(ov)
	ov.set_preview_progress(0.68, "Forging HD-2D Flanders Diorama...")
	_temp_boot_overlay = ov


func _setup_cathedral_exit_louvain() -> void:
	main.ui.hide_all_overlays()
	var cat_map = load("res://scripts/regions/LouvainCatacombsMapData.gd")
	main.active_region._switch_floor(0, cat_map.NAVE_EXIT_RECT.get_center(), Vector2.DOWN, true)
	main.active_region.floor_switch_cd = 0.0
	main.active_region.portal_cooldown = 0.0
	main._process(0.016)
	var wh = main.hd2d_world_host
	var err_msg := ""
	if not main.is_in_overworld_mode() or main.current_region_id != "louvain":
		err_msg = "VISUAL_AUDIT_FAIL [cathedral_exit_louvain]: did not restore louvain overworld (rid=%s)." % str(main.current_region_id)
	elif wh == null or not wh.is_stage_visible() or wh.cam_3d == null or not wh.cam_3d.current:
		err_msg = "VISUAL_AUDIT_FAIL [cathedral_exit_louvain]: HD2DWorldHost stage or cam_3d inactive after exit."
	else:
		var f0: Vector3 = wh._cam_focus
		main.player.position += Vector2(96.0, 48.0)
		for _i in range(4):
			main._process(0.05)
		if not wh._cam_focus.is_finite() or wh._cam_focus.distance_to(f0) < 0.25:
			err_msg = "VISUAL_AUDIT_FAIL [cathedral_exit_louvain]: HD2DWorldHost _cam_focus stuck after leaving cathedral."
	if not err_msg.is_empty():
		push_error(err_msg)
		print(err_msg)
		_invariant_failures.append(err_msg)
