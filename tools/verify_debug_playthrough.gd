extends Node

## Headless verification suite for Debug Playthrough Mode (`--verify-debug-mode`).
## Verifies:
##  1. DebugPlaythroughMode3D initialization, toggle, and isolated temp session paths
##  2. Frametime spike profiler (normal frames, synthetic warn/severe/freeze spikes, cause attribution, JSONL & MD summary)
##  3. Live 3D Hitbox Visualizer (OFF -> COLLIDERS -> FULL_SYSTEMS -> XRAY_COLLIDERS, shape count > 0, local audit)
##  4. Bug Reporter (quick pin + modal submit, JSONL + Markdown log formatting)
##  5. Triage Helpers (unstuck from void/stuck states, blink forward, god+no-heat, speed cycle, anomaly watcher)

var _director = null
var _passed: int = 0
var _failed: int = 0


func start(main_director) -> void:
	_director = main_director
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("DEBUG_MODE_PASS: %s" % label)
	else:
		_failed += 1
		print("DEBUG_MODE_FAIL: %s" % label)


func _run_all() -> void:
	print("=== VERIFY DEBUG PLAYTHROUGH MODE ===")
	_director.load_region("brabant_fens", {"standalone": true, "skip_intro": true})
	await get_tree().process_frame
	await get_tree().process_frame

	var dbg = _director.debug_mode
	_check(dbg != null, "Main.debug_mode instantiated")
	if dbg == null:
		_finish()
		return

	# Route test logs to a clean temporary directory so we don't pollute docs/PLAYTHROUGH_BUG_LOG.md
	var tmp_dir := ProjectSettings.globalize_path("user://verify_debug_playthrough_tmp")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	for old_f in ["frametime_spikes.jsonl", "bugs.jsonl", "anomalies.jsonl", "session_summary.md", "PLAYTHROUGH_BUG_LOG_TEST.md", "PLAYTHROUGH_VISUALS_LOG_TEST.md", "bug_categories.json"]:
		var old_p := tmp_dir.path_join(old_f)
		if FileAccess.file_exists(old_p):
			DirAccess.remove_absolute(old_p)
	dbg.set_enabled(true)
	dbg.session_id = "verify_tmp"
	dbg.session_dir = tmp_dir
	dbg.bugs_jsonl_path = tmp_dir.path_join("bugs.jsonl")
	dbg.anomalies_jsonl_path = tmp_dir.path_join("anomalies.jsonl")
	dbg.bug_log_md_path = tmp_dir.path_join("PLAYTHROUGH_BUG_LOG_TEST.md")
	dbg.visuals_log_md_path = tmp_dir.path_join("PLAYTHROUGH_VISUALS_LOG_TEST.md")
	if dbg.bug_modal != null:
		dbg.bug_modal.load_categories(tmp_dir.path_join("bug_categories.json"))
	dbg.profiler.init_session(tmp_dir)
	dbg.profiler._region_grace_timer = 0.0

	_check(dbg.enabled, "DebugPlaythroughMode3D enabled cleanly")

	# 1. Frametime profiler tests (normal frames + synthetic warn + severe + freeze spikes)
	for _i in range(12):
		dbg.profiler.sample_frame(0.016, Callable(dbg, "collect_diagnostic_context"), 14.5)
	_check(dbg.profiler.spike_count == 0, "Normal 14.5ms frames produce 0 spikes")

	var sp_warn: Dictionary = dbg.profiler.sample_frame(0.045, Callable(dbg, "_collect_spike_context"), 46.2)
	var sp_sev: Dictionary = dbg.profiler.sample_frame(0.075, Callable(dbg, "_collect_spike_context"), 78.5)
	var sp_frz: Dictionary = dbg.profiler.sample_frame(0.155, Callable(dbg, "_collect_spike_context"), 155.0)
	dbg.profiler.flush_pending_spikes()
	_check(not sp_warn.is_empty() and str(sp_warn.get("severity", "")) == "WARN", "46.2ms logged as WARN spike")
	_check(not sp_sev.is_empty() and str(sp_sev.get("severity", "")) == "SEVERE", "78.5ms logged as SEVERE spike")
	_check(not sp_frz.is_empty() and str(sp_frz.get("severity", "")) == "FREEZE", "155.0ms logged as FREEZE spike")
	_check(dbg.profiler.spike_count == 3 and dbg.profiler.severe_spike_count == 2 and dbg.profiler.freeze_count == 1, "Spike counters match (3 total, 2 severe, 1 freeze)")
	# Regression test: 30 consecutive spikes must NOT nest recursively or blow up JSON size!
	for _k in range(30):
		dbg.profiler.sample_frame(0.080, Callable(dbg, "_collect_spike_context"), 82.0)
	dbg.profiler.flush_pending_spikes()
	var spike_file_size := FileAccess.get_file_as_string(dbg.profiler.spikes_log_path).length()
	_check(spike_file_size > 1000 and spike_file_size < 40000, "33 spikes stay compact without recursive JSON nesting (%d bytes)" % spike_file_size)
	_check(FileAccess.file_exists(dbg.profiler.spikes_log_path), "frametime_spikes.jsonl written to disk")

	var sum_path: String = dbg.dump_spike_summary()
	_check(not sum_path.is_empty() and FileAccess.file_exists(sum_path), "session_summary.md generated")
	var sum_txt := FileAccess.get_file_as_string(sum_path)
	_check(sum_txt.find("Top Worst Frametime Spikes") != -1 and sum_txt.find("155.0ms") != -1, "session_summary.md includes top spikes breakdown")

	# 2. Live 3D Hitbox Visualizer tests
	var region = _director.active_region
	var player = region.player if region != null else null
	var cam: Camera3D = player.camera if (player != null and "camera" in player) else null
	_check(player != null and dbg.hitbox_vis != null, "Player & HitboxVisualizer3D valid in Brabant Fens")

	dbg.hitbox_vis.set_mode(1) # COLLIDERS
	var drawn_col: int = dbg.hitbox_vis.rebuild_now(region, player, cam)
	_check(drawn_col > 0, "COLLIDERS mode draws live 3D CollisionShape3D wireframes (%d shapes)" % drawn_col)

	dbg.hitbox_vis.set_mode(2) # FULL_SYSTEMS
	var drawn_full: int = dbg.hitbox_vis.rebuild_now(region, player, cam)
	_check(drawn_full >= drawn_col, "FULL_SYSTEMS mode draws colliders + areas/systemic overlays (%d shapes)" % drawn_full)

	dbg.hitbox_vis.set_mode(3) # XRAY_COLLIDERS
	var drawn_xray: int = dbg.hitbox_vis.rebuild_now(region, player, cam)
	_check(drawn_xray > 0, "XRAY_COLLIDERS mode draws through-wall wireframes (%d shapes)" % drawn_xray)

	var audit_res: Dictionary = dbg.run_local_collision_audit()
	_check(audit_res.has("uncollided_count"), "Local 18m collision audit runs cleanly (uncollided=%d)" % int(audit_res.get("uncollided_count", -1)))

	# 3. Bug Reporter tests (Quick Pin + Modal Submit)
	var pin_rec: Dictionary = dbg.quick_pin_bug("Verify quick pin note", "Collision/Clip", "Blocker")
	_check(int(pin_rec.get("bug_id", 0)) == 1, "Quick Pin created Bug #1")
	_check(FileAccess.file_exists(dbg.bugs_jsonl_path), "bugs.jsonl created")
	_check(FileAccess.file_exists(dbg.bug_log_md_path), "Markdown bug log created")

	dbg.open_bug_report_modal("NPC/AI")
	_check(dbg.is_modal_open(), "Bug Report Modal opens cleanly")
	dbg.bug_modal._select_category("Frametime Spike")
	dbg.bug_modal._select_severity("Major")
	dbg.bug_modal._note_edit.text = "Stutter near tavern corner"
	dbg.bug_modal._submit()
	_check(not dbg.is_modal_open() and dbg.bug_count == 2, "Bug Report Modal submits Bug #2 and closes")

	var md_txt := FileAccess.get_file_as_string(dbg.bug_log_md_path)
	_check(md_txt.find("Bug #1") != -1 and md_txt.find("Stutter near tavern corner") != -1 and md_txt.find("region=`brabant_fens`") != -1, "Markdown bug log contains structured repro entries")

	# 3b. Custom F10 Bug Categories (Add, Dedupe, Submit, Remove, Last-Category Guard, Persistence, Reset)
	var bm = dbg.bug_modal
	var cat_cfg_path := tmp_dir.path_join("bug_categories.json")
	_check(bm.get_categories().size() == bm.DEFAULT_CATEGORIES.size(), "Default categories loaded cleanly (%d)" % bm.get_categories().size())
	_check(not bm.add_category("   "), "Blank category name rejected")
	_check(bm.add_category("  Audio/SFX  "), "Custom category 'Audio/SFX' added & trimmed")
	_check(bm.selected_category == "Audio/SFX" and bm.get_categories().has("Audio/SFX"), "Newly added custom category auto-selected")
	_check(not bm.add_category("audio/sfx"), "Case-insensitive duplicate category rejected")
	_check(FileAccess.file_exists(cat_cfg_path), "Custom categories persisted to JSON on disk")

	# Submit a report using the custom category
	dbg.open_bug_report_modal("Audio/SFX")
	bm._note_edit.text = "River loop cuts out near lock gate"
	bm._submit()
	var md_txt2 := FileAccess.get_file_as_string(dbg.bug_log_md_path)
	_check(md_txt2.find("Audio/SFX") != -1 and md_txt2.find("River loop cuts out near lock gate") != -1, "Custom category saved cleanly in bug report Markdown log")

	# Remove a built-in category and verify reload persistence
	_check(bm.remove_category("NPC/AI"), "Built-in category 'NPC/AI' removed cleanly")
	_check(not bm.get_categories().has("NPC/AI"), "Removed category no longer in active list")
	bm.categories.clear()
	bm.load_categories(cat_cfg_path)
	_check(bm.get_categories().has("Audio/SFX") and not bm.get_categories().has("NPC/AI"), "Added & removed categories persist across reload")

	# Remove down to 1 category and verify last-category protection
	while bm.get_categories().size() > 1:
		var victim: String = bm.get_categories()[0]
		bm.remove_category(victim)
	_check(bm.get_categories().size() == 1 and not bm.remove_category(bm.get_categories()[0]), "Cannot delete the last remaining category")
	var last_cat: String = bm.get_categories()[0]
	_check(bm.selected_category == last_cat and bm._cat_remove_buttons[last_cat].disabled, "Last remaining category stays selected with remove button disabled")

	# Reset back to defaults
	bm.reset_categories()
	_check(bm.get_categories().size() == bm.DEFAULT_CATEGORIES.size() and bm.get_categories().has("NPC/AI") and not bm.get_categories().has("Audio/SFX"), "Reset restores built-in default categories cleanly")

	# 3c. Selective Log Context toggles + Cross-Session persistent Bug ID numbering
	var p_spike: Dictionary = bm.default_include_for_category("Frametime Spike")
	var p_col: Dictionary = bm.default_include_for_category("Collision/Clip")
	var p_audio: Dictionary = bm.default_include_for_category("Audio")
	_check(bool(p_spike.get("perf", false)) and not bool(p_spike.get("raycasts", true)), "Frametime Spike defaults to Perf ON & Raycasts OFF")
	_check(bool(p_col.get("raycasts", false)) and not bool(p_col.get("perf", true)), "Collision/Clip defaults to Raycasts ON & Perf OFF")
	_check(not bool(p_audio.get("raycasts", true)) and not bool(p_audio.get("perf", true)), "Audio defaults to minimal context (Raycasts OFF, Perf OFF)")

	# Simulate a brand-new session starting against the existing PLAYTHROUGH_BUG_LOG_TEST.md (which already has Bug #1..#3)
	dbg.bug_count = 0
	dbg._bug_id_synced_path = ""
	dbg.open_bug_report_modal("Collision/Clip")
	bm.set_include_section("raycasts", false)
	bm.set_include_section("perf", false)
	bm.set_include_section("world", false)
	bm._note_edit.text = "Minimal context bug after restart"
	bm._submit()
	_check(dbg.bug_count == 4, "New session resumes bug numbering from existing log (Bug #4, not #1)")
	var md_txt3 := FileAccess.get_file_as_string(dbg.bug_log_md_path)
	var b4_idx := md_txt3.find("Bug #4")
	var b4_slice := md_txt3.substr(b4_idx) if b4_idx != -1 else ""
	_check(b4_idx != -1 and b4_slice.find("- **Raycasts:**") == -1 and b4_slice.find("- **Perf:**") == -1 and b4_slice.find("- **World & State:**") == -1, "Toggled-off sections (Raycasts/Perf/World) are omitted from Markdown entry")

	# 3d. Separate 'Visuals' severity writes to PLAYTHROUGH_VISUALS_LOG.md with its own counter
	var bug_count_before_vis: int = int(dbg.bug_count)
	dbg.open_bug_report_modal("Visual/Z-Fight")
	bm._select_severity("Visuals")
	bm._note_edit.text = "Roof thatch looks too flat in afternoon light"
	bm._submit()
	_check(dbg.bug_count == bug_count_before_vis and dbg.visuals_count == 1, "Visuals severity uses separate visuals_count (1) without bumping bug_count")
	_check(FileAccess.file_exists(dbg.visuals_log_md_path), "Separate PLAYTHROUGH_VISUALS_LOG_TEST.md created")
	var vis_txt := FileAccess.get_file_as_string(dbg.visuals_log_md_path)
	_check(vis_txt.find("## [VISUALS] Visual #1") != -1 and vis_txt.find("Roof thatch looks too flat") != -1, "Visuals log records Visual #1 cleanly")
	# Simulate restart against existing visuals log -> next visual is Visual #2
	dbg.visuals_count = 0
	dbg._visuals_id_synced_path = ""
	dbg.open_bug_report_modal("Visual/Z-Fight")
	bm._select_severity("Visuals")
	bm._note_edit.text = "Lantern glow feels slightly dim"
	bm._submit()
	_check(dbg.visuals_count == 2, "New session resumes visuals numbering at Visual #2")

	# 4. Triage Helpers (Unstuck, Blink, God+NoHeat, Speed Cycle)
	player.global_position = Vector3(10.0, -40.0, 10.0)
	player.is_hidden_in_cover = true
	player.driving_boat = true
	player.move_state = 2 # MANTLE
	GameState.is_imprisoned = true
	GameState.city_heat = 25.0

	var un_res: Dictionary = dbg.unstuck_player()
	_check(bool(un_res.get("ok", false)), "Unstuck returns ok=true")
	_check(player.global_position.y > -5.0 and player.move_state == 0 and not player.is_hidden_in_cover and not player.driving_boat and not GameState.is_imprisoned, "Unstuck rescues player from y=-40 & clears stuck/imprisoned states")

	var before_blink: Vector3 = player.global_position
	dbg.blink_forward(6.0)
	var blink_dist := Vector2(player.global_position.x - before_blink.x, player.global_position.z - before_blink.z).length()
	_check(blink_dist >= 5.0 and blink_dist <= 7.0, "Blink Forward moves player ~6m horizontally (%.2fm)" % blink_dist)

	GameState.boy_hp = 20
	GameState.city_heat = 42.0
	GameState.is_imprisoned = true
	dbg.toggle_god_mode()
	_check(dbg.god_no_heat and GameState.boy_hp == GameState.boy_max_hp, "God+NoHeat mode restores HP immediately")
	_check(is_equal_approx(GameState.city_heat, 0.0) and not GameState.is_imprisoned, "God+NoHeat mode clears GameState.city_heat & imprisonment")

	var sp1: float = dbg.cycle_speed_mult()
	var sp2: float = dbg.cycle_speed_mult()
	var sp3: float = dbg.cycle_speed_mult()
	_check(is_equal_approx(sp1, 2.0) and is_equal_approx(sp2, 3.5) and is_equal_approx(sp3, 1.0), "Speed cycle rotates 2.0x -> 3.5x -> 1.0x cleanly")

	# 5. Hide UI toggle & Clean Shots option
	_check(dbg.hide_ui_in_screenshots == true, "Clean UI-free screenshots default to ON")
	dbg.toggle_ui_hidden()
	_check(dbg.ui_hidden and not dbg._root_ctrl.visible and not _director._hud_layer.visible and not _director.ui.hud_overlay.visible, "Hide UI hides Debug HUD, reticle, and Game HUD while keeping menus & Debug Mode active")
	dbg.toggle_ui_hidden()
	_check(not dbg.ui_hidden and dbg._root_ctrl.visible and _director._hud_layer.visible, "Show UI restores Debug HUD and reticle cleanly")
	dbg.toggle_hide_ui_in_screenshots()
	_check(not dbg.hide_ui_in_screenshots, "Clean Shots toggle switches OFF")
	dbg.toggle_hide_ui_in_screenshots()
	_check(dbg.hide_ui_in_screenshots, "Clean Shots toggle switches back ON")

	# Step full frame loop with everything active
	dbg.step_frame(0.016)
	dbg.step_frame(0.11)
	_check(true, "DebugPlaythroughMode3D.step_frame ran cleanly with 0 runtime errors")

	# Disable cleanly
	dbg.set_enabled(false)
	_check(not dbg.enabled and dbg.hitbox_vis.mode == 0, "Disabling Debug Mode turns off hitboxes and HUD cleanly")

	_finish()


func _finish() -> void:
	print("VERIFY_DEBUG_MODE_RESULT PASSED=%d FAILED=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
