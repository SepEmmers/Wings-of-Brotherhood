extends CanvasLayer

## Full Debug Playthrough Mode for Wings of the Brotherhood (Full-3D).
## Provides:
##  1. Real-time Frametime Graph + Detailed Spike Attribution & JSONL/Markdown Logger
##  2. Live 3D Hitbox / Collider / Trigger / Chemistry / AI Vision Visualizer ([F4])
##  3. One-Key In-Game Problem Reporter ([F10]) & Zero-Pause Quick Pin ([F2]) with Screenshots
##  4. Streamlined Playthrough Triage: Unstuck ([F7]), Blink +6m, God+NoHeat ([Alt+G]),
##     Speed Cycle ([Alt+V]), Quick Region Jump, Local Collision Audit, and Passive Anomaly Watcher.

const ProfilerScript := preload("res://scripts/tools/DebugFrametimeProfiler3D.gd")
const HitboxVisScript := preload("res://scripts/tools/DebugHitboxVisualizer3D.gd")
const BugModalScript := preload("res://scripts/tools/DebugBugReportModal.gd")
const GraphScript := preload("res://scripts/tools/DebugFrametimeGraph.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")

const REGION_CYCLE: Array[String] = [
	"port_of_bruges",
	"ghent_city",
	"brabant_fens",
	"heverlee_valley",
]

const SPEED_PRESETS: Array[float] = [1.0, 2.0, 3.5]

var director = null
var enabled: bool = false
var god_no_heat: bool = false
var cursor_unlocked: bool = false
var toolbar_expanded: bool = false
var ui_hidden: bool = false
var hide_ui_in_screenshots: bool = true
var speed_idx: int = 0
var _capturing_shot: bool = false

var profiler = null
var hitbox_vis = null
var bug_modal = null

var session_id: String = ""
var session_dir: String = ""
var bugs_jsonl_path: String = ""
var anomalies_jsonl_path: String = ""
var bug_log_md_path: String = ""
var visuals_log_md_path: String = ""
var godot_log_path: String = ""

var bug_count: int = 0
var _bug_id_synced_path: String = ""
var visuals_count: int = 0
var _visuals_id_synced_path: String = ""
var anomaly_count: int = 0
var live_godot_error_count: int = 0
var last_godot_error_line: String = ""
var _log_poll_t: float = 0.0
var _godot_log_offset: int = 0

# UI controls
var _root_ctrl: Control = null
var _left_panel: PanelContainer = null
var _left_lbl: Label = null
var _right_panel: PanelContainer = null
var _graph_ctrl = null
var _perf_lbl: Label = null
var _spike_lbl: Label = null
var _anomaly_banner: Label = null
var _bottom_panel: PanelContainer = null
var _cheat_lbl: Label = null
var _drawer_box: VBoxContainer = null
var _btn_hitbox: Button = null
var _btn_god: Button = null
var _btn_speed: Button = null
var _btn_cursor: Button = null
var _btn_drawer: Button = null
var _btn_hide_ui: Button = null
var _btn_clean_shot: Button = null

# Pending bug capture state (shot taken BEFORE modal opens)
var _pending_shot: Image = null
var _pending_ctx: Dictionary = {}

# Passive anomaly watcher state
var _last_safe_pos: Vector3 = Vector3.ZERO
var _has_safe_pos: bool = false
var _stuck_transition_t: float = 0.0
var _low_fps_t: float = 0.0
var _last_orphan_baseline: int = 0
var _anomaly_cds: Dictionary = {}
var _ui_refresh_t: float = 0.0
var _god_tick_t: float = 0.0
var _banner_timer: float = 0.0
var last_debug_self_ms: float = 0.0


func setup(main_director) -> void:
	director = main_director
	name = "DebugPlaythroughMode3D"
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS

	profiler = ProfilerScript.new()

	hitbox_vis = HitboxVisScript.new()
	if director != null:
		director.add_child(hitbox_vis)

	_build_ui()
	set_enabled(false)


func set_enabled(on: bool) -> void:
	enabled = on
	if enabled and session_dir.is_empty():
		_init_session_storage()
	if not enabled:
		cursor_unlocked = false
		if ui_hidden:
			set_ui_hidden(false)
		if _root_ctrl != null:
			_root_ctrl.visible = false
		if hitbox_vis != null:
			hitbox_vis.set_mode(0)
		if bug_modal != null and bug_modal.visible:
			bug_modal.visible = false
		if profiler != null and profiler.spike_count > 0:
			profiler.write_summary_markdown()
	else:
		if _root_ctrl != null:
			_root_ctrl.visible = not ui_hidden
		if profiler != null:
			profiler.notify_region_transition(0.6)
		_refresh_button_labels()
	if director != null and director.has_method("_sync_mouse_and_controls"):
		director._sync_mouse_and_controls()


func toggle_enabled() -> bool:
	set_enabled(not enabled)
	if director != null and director.has_method("show_toast"):
		director.show_toast("Debug Playthrough Mode: ON ([F4] Hitboxes, [F10] Report, [F7] Unstuck)" if enabled else "Debug Playthrough Mode: OFF")
	return enabled


func is_modal_open() -> bool:
	return bug_modal != null and bug_modal.visible


func wants_mouse_cursor() -> bool:
	return enabled and (cursor_unlocked or is_modal_open())


func notify_region_transition(region_id: String) -> void:
	_has_safe_pos = false
	_stuck_transition_t = 0.0
	if hitbox_vis != null:
		hitbox_vis.uncollided_aabbs.clear()
	if profiler != null:
		profiler.notify_region_transition(2.2)
	if enabled:
		_log_anomaly("REGION_LOADED", "Entered region %s" % region_id, {"region_id": region_id}, false)


func _init_session_storage() -> void:
	var dt := Time.get_datetime_dict_from_system(false)
	session_id = "session_%04d%02d%02d_%02d%02d%02d" % [
		int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1)),
		int(dt.get("hour", 0)), int(dt.get("minute", 0)), int(dt.get("second", 0)),
	]
	var base_dir := ProjectSettings.globalize_path("res://tools/debug_playthrough")
	var err := DirAccess.make_dir_recursive_absolute(base_dir.path_join(session_id))
	if err != OK:
		base_dir = ProjectSettings.globalize_path("user://debug_playthrough")
		DirAccess.make_dir_recursive_absolute(base_dir.path_join(session_id))

	session_dir = base_dir.path_join(session_id)
	bugs_jsonl_path = session_dir.path_join("bugs.jsonl")
	anomalies_jsonl_path = session_dir.path_join("anomalies.jsonl")

	var docs_dir := ProjectSettings.globalize_path("res://docs")
	if DirAccess.dir_exists_absolute(docs_dir):
		bug_log_md_path = docs_dir.path_join("PLAYTHROUGH_BUG_LOG.md")
		visuals_log_md_path = docs_dir.path_join("PLAYTHROUGH_VISUALS_LOG.md")
	else:
		bug_log_md_path = session_dir.path_join("PLAYTHROUGH_BUG_LOG.md")
		visuals_log_md_path = session_dir.path_join("PLAYTHROUGH_VISUALS_LOG.md")

	godot_log_path = ProjectSettings.globalize_path("res://tools/debug_playthrough/latest_godot.log")
	live_godot_error_count = 0
	last_godot_error_line = ""
	_godot_log_offset = 0

	if profiler != null:
		profiler.init_session(session_dir)
	_sync_bug_counter_from_log()
	_sync_visuals_counter_from_log()
	_last_orphan_baseline = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _sync_bug_counter_from_log() -> void:
	var switched := (_bug_id_synced_path != bug_log_md_path)
	_bug_id_synced_path = bug_log_md_path
	var max_id := _scan_max_entry_id_in_file(bug_log_md_path, "Bug")
	# Also scan archive when using the real repo log so archived IDs are never reused
	if bug_log_md_path.ends_with("PLAYTHROUGH_BUG_LOG.md"):
		var arch_path := bug_log_md_path.get_base_dir().path_join("archive").path_join("PLAYTHROUGH_BUG_LOG_ARCHIVE.md")
		max_id = maxi(max_id, _scan_max_entry_id_in_file(arch_path, "Bug"))
	bug_count = max_id if switched else maxi(bug_count, max_id)


func _sync_visuals_counter_from_log() -> void:
	var switched := (_visuals_id_synced_path != visuals_log_md_path)
	_visuals_id_synced_path = visuals_log_md_path
	var max_id := _scan_max_entry_id_in_file(visuals_log_md_path, "Visual")
	if visuals_log_md_path.ends_with("PLAYTHROUGH_VISUALS_LOG.md"):
		var arch_path := visuals_log_md_path.get_base_dir().path_join("archive").path_join("PLAYTHROUGH_VISUALS_LOG_ARCHIVE.md")
		max_id = maxi(max_id, _scan_max_entry_id_in_file(arch_path, "Visual"))
	visuals_count = max_id if switched else maxi(visuals_count, max_id)


func _scan_max_entry_id_in_file(path: String, kind: String = "Bug") -> int:
	if path.is_empty() or not FileAccess.file_exists(path):
		return 0
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return 0
	var re := RegEx.new()
	if re.compile("##\\s*\\[[^\\]]+\\]\\s*" + kind + "\\s*#(\\d+)") != OK:
		return 0
	var max_id := 0
	for m in re.search_all(txt):
		var n := int(m.get_string(1))
		if n > max_id:
			max_id = n
	return max_id


func step_frame(delta: float) -> void:
	if not enabled:
		return
	var _t0_usec := Time.get_ticks_usec()

	# 1. Sample frametime & log detailed spikes (lightweight context to avoid disk I/O during spikes)
	var spike: Dictionary = {}
	if profiler != null and not is_modal_open():
		spike = profiler.sample_frame(delta, Callable(self, "_collect_spike_context"))
		if not spike.is_empty():
			var fms := float(spike.get("frame_ms", 0.0))
			if fms >= profiler.spike_freeze_ms and not bool(spike.get("during_region_load_grace", false)):
				_log_anomaly(
					"EXTREME_FREEZE",
					"Freeze %.1fms (%s)" % [fms, ", ".join(spike.get("likely_causes", []))],
					spike,
					true
				)

	# 2. Step 3D hitbox wireframe visualizer & crosshair raycaster
	var region = _get_active_region()
	var player = _get_player()
	var active_cam := _get_active_camera()
	if hitbox_vis != null:
		hitbox_vis.step_visualizer(delta, region if region is Node3D else null, player if player is Node3D else null, active_cam)

	# 3. God + No-Heat helper tick
	if god_no_heat:
		_god_tick_t += delta
		if _god_tick_t >= 0.25:
			_god_tick_t = 0.0
			_apply_god_and_no_heat()

	# 4. Passive anomaly watcher + live Godot error log tail check
	if not is_modal_open():
		_step_anomaly_watcher(delta, player)
	_log_poll_t += delta
	if _log_poll_t >= 1.2:
		_log_poll_t = 0.0
		_poll_godot_error_log()

	# 5. Refresh HUD widgets cleanly at ~12 Hz (graph repaints every frame for smooth motion)
	if _graph_ctrl != null and _graph_ctrl.visible:
		_graph_ctrl.queue_redraw()
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and _anomaly_banner != null:
			_anomaly_banner.visible = false

	_ui_refresh_t += delta
	if _ui_refresh_t >= 0.20:
		_ui_refresh_t = 0.0
		_refresh_hud_text()
	last_debug_self_ms = float(Time.get_ticks_usec() - _t0_usec) / 1000.0


func handle_shortcut_key(ke: InputEventKey) -> bool:
	if is_modal_open():
		return false
	var k: Key = ke.keycode
	if k == KEY_F3:
		toggle_enabled()
		return true
	if k == KEY_F4:
		if not enabled:
			set_enabled(true)
		cycle_hitboxes()
		return true
	if k == KEY_F7:
		if not enabled:
			set_enabled(true)
		unstuck_player()
		return true
	if k == KEY_F10:
		if not enabled:
			set_enabled(true)
		open_bug_report_modal()
		return true
	if k == KEY_F2:
		if not enabled:
			set_enabled(true)
		quick_pin_bug()
		return true
	if enabled and ke.alt_pressed:
		if k == KEY_G:
			toggle_god_mode()
			return true
		if k == KEY_V:
			cycle_speed_mult()
			return true
		if k == KEY_M:
			toggle_cursor_unlock()
			return true
		if k == KEY_H:
			toggle_toolbar_drawer()
			return true
		if k == KEY_U:
			toggle_ui_hidden()
			return true
		if k == KEY_S:
			toggle_hide_ui_in_screenshots()
			return true
	return false


func cycle_hitboxes() -> int:
	if hitbox_vis == null:
		return 0
	var m: int = hitbox_vis.cycle_mode()
	_refresh_button_labels()
	if director != null and director.has_method("show_toast"):
		director.show_toast("Hitboxes: %s" % hitbox_vis.get_mode_label())
	return m


func toggle_god_mode() -> bool:
	god_no_heat = not god_no_heat
	if god_no_heat:
		_apply_god_and_no_heat()
	_refresh_button_labels()
	if director != null and director.has_method("show_toast"):
		director.show_toast("Debug God + No-Heat: %s" % ("ON" if god_no_heat else "OFF"))
	return god_no_heat


func cycle_speed_mult() -> float:
	speed_idx = (speed_idx + 1) % SPEED_PRESETS.size()
	var mult := SPEED_PRESETS[speed_idx]
	GameState.playtest_speed_mult = mult
	_refresh_button_labels()
	if director != null and director.has_method("show_toast"):
		director.show_toast("Playtest Speed: %.1fx" % mult)
	return mult


func toggle_cursor_unlock() -> bool:
	cursor_unlocked = not cursor_unlocked
	if cursor_unlocked:
		if ui_hidden:
			set_ui_hidden(false)
		toolbar_expanded = true
		if _drawer_box != null:
			_drawer_box.visible = true
	_refresh_button_labels()
	if director != null and director.has_method("_sync_mouse_and_controls"):
		director._sync_mouse_and_controls()
	return cursor_unlocked


func set_ui_hidden(hide: bool) -> void:
	ui_hidden = hide
	if _root_ctrl != null:
		_root_ctrl.visible = enabled and not ui_hidden
	if director != null and is_instance_valid(director):
		if "ui" in director and director.ui != null and is_instance_valid(director.ui):
			if "hud_overlay" in director.ui and director.ui.hud_overlay != null and is_instance_valid(director.ui.hud_overlay):
				director.ui.hud_overlay.visible = not ui_hidden and not director.ui.is_title_visible()
		if "_hud_layer" in director and director._hud_layer != null and is_instance_valid(director._hud_layer):
			director._hud_layer.visible = not ui_hidden
	_refresh_button_labels()


func toggle_ui_hidden() -> bool:
	set_ui_hidden(not ui_hidden)
	if not ui_hidden and director != null and director.has_method("show_toast"):
		director.show_toast("UI Visible ([Alt+U] to hide UI while keeping Debug Mode active)")
	return ui_hidden


func toggle_hide_ui_in_screenshots() -> bool:
	hide_ui_in_screenshots = not hide_ui_in_screenshots
	_refresh_button_labels()
	if director != null and director.has_method("show_toast"):
		director.show_toast("Hide UI in Screenshots: %s" % ("ON" if hide_ui_in_screenshots else "OFF"))
	return hide_ui_in_screenshots


func toggle_toolbar_drawer() -> void:
	toolbar_expanded = not toolbar_expanded
	if _drawer_box != null:
		_drawer_box.visible = toolbar_expanded
	_refresh_button_labels()


func open_bug_report_modal(default_category: String = "") -> void:
	if bug_modal == null or _capturing_shot:
		return
	if session_dir.is_empty():
		_init_session_storage()

	if DisplayServer.get_name() != "headless" and hide_ui_in_screenshots:
		_open_bug_report_modal_clean_async(default_category)
		return

	_finish_open_bug_report_modal(_capture_viewport_image(), default_category)


func _open_bug_report_modal_clean_async(default_category: String) -> void:
	var shot: Image = await _capture_clean_viewport_image_async()
	_finish_open_bug_report_modal(shot, default_category)


func _finish_open_bug_report_modal(shot: Image, default_category: String) -> void:
	_pending_shot = shot
	_pending_ctx = collect_diagnostic_context()
	var cat := default_category
	if cat.is_empty() and profiler != null and not profiler.last_spike.is_empty():
		var age_sec: float = float(profiler._session_elapsed) - float(profiler.last_spike.get("session_sec", -999.0))
		if age_sec >= 0.0 and age_sec <= 4.0:
			cat = "Frametime Spike"

	var summary := _format_modal_context_summary(_pending_ctx)
	bug_modal.open_report(_pending_shot, summary, cat)
	if director != null and director.has_method("_sync_mouse_and_controls"):
		director._sync_mouse_and_controls()


func quick_pin_bug(note: String = "Quick-pinned issue during playthrough", category: String = "Quick Flag", severity: String = "Major") -> Dictionary:
	if _capturing_shot:
		return {}
	if session_dir.is_empty():
		_init_session_storage()
	if DisplayServer.get_name() != "headless" and hide_ui_in_screenshots:
		_quick_pin_clean_async(note, category, severity)
		return {"pending": true}
	var shot := _capture_viewport_image()
	var ctx := collect_diagnostic_context()
	var rec := _save_bug_report(category, severity, note, shot, ctx)
	if director != null and director.has_method("show_toast"):
		director.show_toast("Pinned Bug #%d -> docs/PLAYTHROUGH_BUG_LOG.md" % int(rec.get("bug_id", bug_count)))
	return rec


func _quick_pin_clean_async(note: String, category: String, severity: String) -> void:
	var shot: Image = await _capture_clean_viewport_image_async()
	var ctx := collect_diagnostic_context()
	var rec := _save_bug_report(category, severity, note, shot, ctx)
	if not ui_hidden and director != null and director.has_method("show_toast"):
		director.show_toast("Pinned Clean Bug #%d -> docs/PLAYTHROUGH_BUG_LOG.md" % int(rec.get("bug_id", bug_count)))


func unstuck_player() -> Dictionary:
	var region = _get_active_region()
	var player = _get_player()
	if player == null or not is_instance_valid(player):
		return {"ok": false, "reason": "no_player"}

	var before_pos: Vector3 = player.global_position
	var cleared_flags: Array[String] = []

	# 1. Clear stuck booleans / states safely
	if "is_hidden_in_cover" in player and bool(player.is_hidden_in_cover):
		player.is_hidden_in_cover = false
		if "visual_root" in player and player.visual_root != null:
			player.visual_root.visible = true
		cleared_flags.append("hidden_in_cover")
	if "driving_boat" in player and bool(player.driving_boat):
		player.driving_boat = false
		cleared_flags.append("driving_boat")
	if "move_state" in player and int(player.move_state) != 0:
		if player.has_method("dismount_dragon") and int(player.move_state) in [4, 5]:
			player.dismount_dragon()
		player.move_state = 0 # MoveState.GROUND
		cleared_flags.append("move_state->GROUND")
	if GameState.is_imprisoned:
		GameState.is_imprisoned = false
		cleared_flags.append("imprisoned")

	# 2. Compute safe target position
	var target_pos := before_pos
	if not before_pos.is_finite() or before_pos.y < -25.0 or before_pos.length() > 5000.0:
		if _has_safe_pos and _last_safe_pos.is_finite():
			target_pos = _last_safe_pos + Vector3(0.0, 1.0, 0.0)
			cleared_flags.append("restored_last_safe_pos")
		elif region != null and region.has_method("get_spawn_transform"):
			var sp: Transform3D = region.get_spawn_transform("default")
			target_pos = sp.origin + Vector3(0.0, 1.0, 0.0)
			cleared_flags.append("restored_region_spawn")
		else:
			target_pos = Vector3(0.0, 2.0, 0.0)
	else:
		var safe_y := _find_safe_ground_y(region, before_pos.x, before_pos.z, before_pos.y)
		target_pos = Vector3(before_pos.x, safe_y + 1.15, before_pos.z)

	player.global_position = target_pos
	if "velocity" in player:
		player.velocity = Vector3.ZERO
	_stuck_transition_t = 0.0

	if director != null and "_drone_active" in director and bool(director._drone_active):
		director._toggle_drone_mode()

	var info := {
		"ok": true,
		"from": [snappedf(before_pos.x, 0.1), snappedf(before_pos.y, 0.1), snappedf(before_pos.z, 0.1)],
		"to": [snappedf(target_pos.x, 0.1), snappedf(target_pos.y, 0.1), snappedf(target_pos.z, 0.1)],
		"cleared": cleared_flags,
	}
	_log_anomaly("UNSTUCK_USED", "Player unstuck from (%.1f,%.1f,%.1f) -> (%.1f,%.1f,%.1f)" % [
		before_pos.x, before_pos.y, before_pos.z, target_pos.x, target_pos.y, target_pos.z
	], info, false)
	if director != null and director.has_method("show_toast"):
		director.show_toast("Unstuck! Safe ground (%.1f, %.1f, %.1f)" % [target_pos.x, target_pos.y, target_pos.z])
	return info


func blink_forward(dist: float = 6.0) -> void:
	var region = _get_active_region()
	var player = _get_player()
	var cam := _get_active_camera()
	if player == null or cam == null:
		return
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var dest: Vector3 = (player.global_position as Vector3) + fwd * dist
	dest.y = _find_safe_ground_y(region, dest.x, dest.z, float(player.global_position.y)) + 0.9
	player.global_position = dest
	if "velocity" in player:
		player.velocity = Vector3.ZERO
	if director != null and director.has_method("show_toast"):
		director.show_toast("Blinked +%.0fm -> (%.1f, %.1f, %.1f)" % [dist, dest.x, dest.y, dest.z])


func clear_heat_and_heal() -> void:
	GameState.boy_hp = GameState.boy_max_hp
	if GameState.carrying_egg:
		GameState.egg_warmth = 100.0
	GameState.city_heat = 0.0
	GameState.is_imprisoned = false
	var region = _get_active_region()
	if region != null and "crime_mgr" in region and region.crime_mgr != null and is_instance_valid(region.crime_mgr):
		region.crime_mgr.emit_signal("heat_changed", 0)
	if region != null and "npcs" in region and region.npcs is Array:
		for n in region.npcs:
			if is_instance_valid(n) and "_suspicion" in n:
				n._suspicion = 0.0
	GameState.emit_signal("state_updated")
	if director != null and director.has_method("show_toast"):
		director.show_toast("Healed HP + Cleared Heat & Suspicion")


func run_local_collision_audit() -> Dictionary:
	var region = _get_active_region()
	var player = _get_player()
	if hitbox_vis == null or region == null or player == null:
		return {"uncollided_count": 0, "items": []}
	var res: Dictionary = hitbox_vis.run_local_collision_audit(region, player.global_position, 18.0)
	var cnt := int(res.get("uncollided_count", 0))
	_refresh_button_labels()
	if director != null and director.has_method("show_toast"):
		director.show_toast("Local 18m Audit: %d uncollided mesh(es) [Magenta]" % cnt if cnt > 0 else "Local 18m Audit: 0 uncollided meshes!")
	if cnt > 0:
		_log_anomaly("LOCAL_UNCOLLIDED_MESHES", "Found %d uncollided meshes within 18m" % cnt, res, false)
	return res


func cycle_region_quick() -> void:
	if director == null:
		return
	var cur := str(director.current_region_id) if "current_region_id" in director else "port_of_bruges"
	var idx := REGION_CYCLE.find(cur)
	var nxt := REGION_CYCLE[(idx + 1) % REGION_CYCLE.size()]
	if director.has_method("transition_to_region"):
		director.transition_to_region(nxt, "default")
	elif director.has_method("load_region"):
		director.load_region(nxt, {"skip_intro": true})
	notify_region_transition(nxt)


func dump_spike_summary() -> String:
	if session_dir.is_empty():
		_init_session_storage()
	var path: String = str(profiler.write_summary_markdown()) if profiler != null else ""
	if director != null and director.has_method("show_toast"):
		director.show_toast("Saved spike summary -> %s" % path.get_file())
	return path


func _collect_spike_context() -> Dictionary:
	# Compact, flat context for spike logs — NEVER nests `perf` or `last_spike`!
	var region = _get_active_region()
	var player = _get_player()
	var reg_id := str(director.current_region_id) if (director != null and is_instance_valid(director) and "current_region_id" in director) else "unknown"
	var ppos: Vector3 = (player.global_position as Vector3) if (player != null and is_instance_valid(player)) else Vector3.ZERO
	var mstate := "NONE"
	if player != null and is_instance_valid(player) and "move_state" in player and "MOVE_STATE_NAMES" in player:
		mstate = str(player.MOVE_STATE_NAMES.get(int(player.move_state), str(player.move_state)))
	var npc_cnt := (region.npcs as Array).size() if (region != null and "npcs" in region and region.npcs is Array) else 0
	return {
		"region_id": reg_id,
		"player_pos": [snappedf(ppos.x, 0.1), snappedf(ppos.y, 0.1), snappedf(ppos.z, 0.1)],
		"move_state": mstate,
		"npc_count": npc_cnt,
		"hitbox_mode": hitbox_vis.get_mode_label() if hitbox_vis != null else "OFF",
	}


func collect_diagnostic_context(include_heavy: bool = true) -> Dictionary:
	var region = _get_active_region()
	var player = _get_player()
	var cam := _get_active_camera()
	var reg_id := str(director.current_region_id) if (director != null and "current_region_id" in director) else "unknown"
	var district_id := reg_id
	if region != null and "current_district_id" in region:
		district_id = str(region.current_district_id)

	var ppos := Vector3.ZERO
	var pvel := Vector3.ZERO
	var mstate := "NONE"
	var on_floor := false
	var hidden := false
	var boat := false
	if player != null and is_instance_valid(player):
		ppos = player.global_position
		if "velocity" in player:
			pvel = player.velocity
		if "move_state" in player and "MOVE_STATE_NAMES" in player:
			mstate = str(player.MOVE_STATE_NAMES.get(int(player.move_state), str(player.move_state)))
		if player is CharacterBody3D:
			on_floor = (player as CharacterBody3D).is_on_floor()
		if "is_hidden_in_cover" in player:
			hidden = bool(player.is_hidden_in_cover)
		if "driving_boat" in player:
			boat = bool(player.driving_boat)

	var cpos := cam.global_position if (cam != null and is_instance_valid(cam)) else Vector3.ZERO
	var crot := cam.global_rotation_degrees if (cam != null and is_instance_valid(cam)) else Vector3.ZERO

	# Dragon state
	var dragon_info: Dictionary = {}
	if region != null and "dragon" in region and region.dragon != null and is_instance_valid(region.dragon):
		var dr = region.dragon
		var dr_stage := int(dr.stage) if "stage" in dr else (int(dr.growth_stage) if "growth_stage" in dr else -1)
		var dr_posture := str(dr.posture) if "posture" in dr else (str(dr.posture_mode) if "posture_mode" in dr else "follow")
		dragon_info = {
			"stage": dr_stage,
			"posture": dr_posture,
			"pos": [snappedf(dr.global_position.x, 0.1), snappedf(dr.global_position.y, 0.1), snappedf(dr.global_position.z, 0.1)],
		}
		if "partner_ctrl" in dr and dr.partner_ctrl != null and "current_order" in dr.partner_ctrl:
			dragon_info["partner_order"] = str(dr.partner_ctrl.current_order)

	# NPCs breakdown
	var npc_count := 0
	var npc_states: Dictionary = {}
	if region != null and "npcs" in region and region.npcs is Array:
		for n in region.npcs:
			if not is_instance_valid(n):
				continue
			npc_count += 1
			var st := str(n.get_state_name()) if n.has_method("get_state_name") else (str(n.state) if "state" in n else "?")
			npc_states[st] = int(npc_states.get(st, 0)) + 1

	# Systemic counts & recent bus events
	var bus = null
	if region != null:
		if "systemic_bus" in region and region.systemic_bus != null:
			bus = region.systemic_bus
		elif "systemic_pack" in region and region.systemic_pack != null and "bus" in region.systemic_pack:
			bus = region.systemic_pack.bus
		else:
			bus = region.get_node_or_null("SystemicWorldBus3D")

	var recent_evts: Array[String] = []
	var sys_counts: Dictionary = {}
	if bus != null and is_instance_valid(bus):
		sys_counts = {
			"oil_puddles": bus.oil_puddles.size(),
			"water_puddles": bus.water_puddles.size(),
			"flour_clouds": bus.flour_clouds.size(),
			"tripwires": bus.active_tripwires.size(),
			"repair_jobs": bus.repair_jobs.size(),
		}
		var ev_arr: Array = bus.recent_events
		var start_i := maxi(0, ev_arr.size() - 5)
		for i in range(start_i, ev_arr.size()):
			var ev: Dictionary = ev_arr[i]
			recent_evts.append("%s@%.1fs" % [str(ev.get("type", "?")), float(ev.get("time", 0.0))])

	var heat := snappedf(float(GameState.city_heat), 0.01)
	var imprisoned := bool(GameState.is_imprisoned)

	var props_arr := _get_region_physics_props(region)
	var physics_props_n := props_arr.size()

	# Root-cause forensics (only for bug reports / modal, skipped on 10Hz HUD refresh & spikes!)
	var nearby_entities: Array[Dictionary] = []
	var recent_errors: Array[String] = []
	if include_heavy:
		nearby_entities = _collect_nearby_entities(region, ppos, 8.0)
		recent_errors = _read_recent_godot_errors(8)

	return {
		"region_id": reg_id,
		"district_id": district_id,
		"region_script": _node_script_path(region),
		"player_pos": [snappedf(ppos.x, 0.05), snappedf(ppos.y, 0.05), snappedf(ppos.z, 0.05)],
		"player_vel": [snappedf(pvel.x, 0.05), snappedf(pvel.y, 0.05), snappedf(pvel.z, 0.05)],
		"move_state": mstate,
		"is_on_floor": on_floor,
		"is_hidden_in_cover": hidden,
		"driving_boat": boat,
		"is_imprisoned": imprisoned,
		"camera_pos": [snappedf(cpos.x, 0.05), snappedf(cpos.y, 0.05), snappedf(cpos.z, 0.05)],
		"camera_rot_deg": [snappedf(crot.x, 0.1), snappedf(crot.y, 0.1), snappedf(crot.z, 0.1)],
		"dragon": dragon_info,
		"city_heat": heat,
		"npc_count": npc_count,
		"npc_states": npc_states,
		"physics_props": physics_props_n,
		"systemic_counts": sys_counts,
		"recent_bus_events": recent_evts,
		"nearby_entities": nearby_entities,
		"recent_godot_errors": recent_errors,
		"look_hit": hitbox_vis.look_hit if hitbox_vis != null else {},
		"floor_hit": hitbox_vis.floor_hit if hitbox_vis != null else {},
		"hitbox_mode": hitbox_vis.get_mode_label() if hitbox_vis != null else "OFF",
		"perf": profiler.get_compact_summary() if profiler != null else {},
		"drone_active": bool(director._drone_active) if (director != null and "_drone_active" in director) else false,
	}


func _on_modal_submitted(category: String, severity: String, note: String, include_sections: Dictionary = {}) -> void:
	var rec := _save_bug_report(category, severity, note, _pending_shot, _pending_ctx, include_sections)
	_pending_shot = null
	_pending_ctx = {}
	if profiler != null:
		profiler.reset_tick_clock()
	if director != null:
		if director.has_method("_sync_mouse_and_controls"):
			director._sync_mouse_and_controls()
		if director.has_method("show_toast"):
			var is_vis: bool = (severity.strip_edges().to_lower() == "visuals")
			if is_vis:
				director.show_toast("Saved Visual #%d [%s] -> docs/PLAYTHROUGH_VISUALS_LOG.md" % [int(rec.get("bug_id", visuals_count)), category])
			else:
				director.show_toast("Saved Bug #%d [%s] -> docs/PLAYTHROUGH_BUG_LOG.md" % [int(rec.get("bug_id", bug_count)), category])


func _on_modal_cancelled() -> void:
	_pending_shot = null
	_pending_ctx = {}
	if profiler != null:
		profiler.reset_tick_clock()
	if director != null and director.has_method("_sync_mouse_and_controls"):
		director._sync_mouse_and_controls()


func _save_bug_report(category: String, severity: String, note: String, shot: Image, ctx: Dictionary, include_sections: Dictionary = {}) -> Dictionary:
	var is_visuals: bool = (severity.strip_edges().to_lower() == "visuals")
	var entry_id: int = 0
	var entry_kind: String = "Visual" if is_visuals else "Bug"
	var target_md_path: String = visuals_log_md_path if is_visuals else bug_log_md_path
	if is_visuals:
		if _visuals_id_synced_path != visuals_log_md_path:
			_sync_visuals_counter_from_log()
		visuals_count += 1
		entry_id = visuals_count
	else:
		if _bug_id_synced_path != bug_log_md_path:
			_sync_bug_counter_from_log()
		bug_count += 1
		entry_id = bug_count

	var inc: Dictionary = include_sections if not include_sections.is_empty() else BugModalScript.default_include_for_category(category)
	var slug := category.to_lower().replace("/", "_").replace(" ", "_").replace("-", "_")
	var prefix := "vis" if is_visuals else "bug"
	var img_name := "%s_%03d_%s.png" % [prefix, entry_id, slug]
	var img_abs := session_dir.path_join(img_name)
	var saved_img := false
	if shot != null and not shot.is_empty():
		saved_img = (shot.save_png(img_abs) == OK)

	var rec := {
		"bug_id": entry_id,
		"entry_kind": entry_kind,
		"session_id": session_id,
		"utc_time": Time.get_datetime_string_from_system(false, true),
		"category": category,
		"severity": severity,
		"note": note if not note.is_empty() else "(no note)",
		"screenshot": img_abs if saved_img else "",
		"include_sections": inc,
		"context": ctx,
	}

	_append_jsonl(bugs_jsonl_path, rec)
	_append_markdown_bug_entry(rec, img_name if saved_img else "", inc, target_md_path, entry_kind)
	if profiler != null:
		profiler.write_summary_markdown()
	return rec


func _append_markdown_bug_entry(rec: Dictionary, img_name: String, inc: Dictionary = {}, target_path: String = "", entry_kind: String = "Bug") -> void:
	var md_path := target_path if not target_path.is_empty() else bug_log_md_path
	if md_path.is_empty():
		return
	var needs_header := not FileAccess.file_exists(md_path)
	var fa: FileAccess = null
	if needs_header:
		fa = FileAccess.open(md_path, FileAccess.WRITE)
	else:
		fa = FileAccess.open(md_path, FileAccess.READ_WRITE)
		if fa != null:
			fa.seek_end()
	if fa == null:
		return

	if needs_header:
		if entry_kind == "Visual":
			fa.store_line("# Playthrough Visuals & Art Polish Log")
			fa.store_line("")
			fa.store_line("Non-bug visual polish notes logged via **Debug Playthrough Mode** (`[F10]` with Severity = `Visuals`).")
			fa.store_line("Manage with `python tools/bug_log.py --visuals list|stats|renumber|archive`.")
			fa.store_line("")
		else:
			fa.store_line("# Playthrough Bug & Frametime Log")
			fa.store_line("")
			fa.store_line("Generated automatically by **Debug Playthrough Mode** (`[F10]` Report Bug / `[F2]` Quick Pin).")
			fa.store_line("Full raw telemetry is archived in `tools/debug_playthrough/<session>/bugs.jsonl`; entries below include only the sections toggled in `[F10]`.")
			fa.store_line("")

	var ctx: Dictionary = rec.get("context", {})
	var ppos: Array = ctx.get("player_pos", [0.0, 0.0, 0.0])
	var cpos: Array = ctx.get("camera_pos", [0.0, 0.0, 0.0])
	var perf: Dictionary = ctx.get("perf", {})
	var look: Dictionary = ctx.get("look_hit", {})
	var flr: Dictionary = ctx.get("floor_hit", {})
	var dr: Dictionary = ctx.get("dragon", {})

	var inc_loc: bool = bool(inc.get("location", true))
	var inc_ray: bool = bool(inc.get("raycasts", false))
	var inc_perf: bool = bool(inc.get("perf", false))
	var inc_world: bool = bool(inc.get("world", false))
	var inc_err: bool = bool(inc.get("errors", true))

	fa.store_line("---")
	fa.store_line("## [%s] %s #%d — %s (`%s`)" % [
		str(rec.get("severity", "Major")).to_upper(),
		entry_kind,
		int(rec.get("bug_id", 0)),
		str(rec.get("category", "Other")),
		str(rec.get("utc_time", "")),
	])
	fa.store_line("")
	fa.store_line("- **Note:** %s" % str(rec.get("note", "")))
	if not img_name.is_empty():
		fa.store_line("- **Screenshot:** [%s](../tools/debug_playthrough/%s/%s)" % [img_name, session_id, img_name])
	if inc_loc:
		fa.store_line("- **Location:** region=`%s` district=`%s` | Player=`(%.2f, %.2f, %.2f)` | Cam=`(%.2f, %.2f, %.2f)`" % [
			str(ctx.get("region_id", "?")), str(ctx.get("district_id", "?")),
			float(ppos[0]), float(ppos[1]), float(ppos[2]),
			float(cpos[0]), float(cpos[1]), float(cpos[2]),
		])
	if inc_ray:
		var look_sc := str(look.get("script", ""))
		var flr_sc := str(flr.get("script", ""))
		var look_str := "%s%s (%.1fm, layer=%d)" % [str(look.get("node", "none")), " [%s]" % look_sc if not look_sc.is_empty() else "", float(look.get("dist", 0.0)), int(look.get("layer", 0))] if bool(look.get("hit", false)) else "none"
		var flr_str := "%s%s (dy=%.2fm)" % [str(flr.get("node", "none")), " [%s]" % flr_sc if not flr_sc.is_empty() else "", float(flr.get("clearance", 0.0))] if bool(flr.get("hit", false)) else "AIRBORNE/NONE"
		fa.store_line("- **Raycasts:** Look=`%s` | Floor=`%s`" % [look_str, flr_str])
	if inc_world:
		var flags: PackedStringArray = PackedStringArray()
		flags.append(str(ctx.get("move_state", "?")))
		if not bool(ctx.get("is_on_floor", true)):
			flags.append("airborne")
		if bool(ctx.get("is_hidden_in_cover", false)):
			flags.append("hidden")
		if bool(ctx.get("driving_boat", false)):
			flags.append("boat")
		if bool(ctx.get("is_imprisoned", false)):
			flags.append("imprisoned")
		if bool(ctx.get("drone_active", false)):
			flags.append("drone")
		fa.store_line("- **World & State:** State=`%s` | Dragon=`S%s/%s` | NPCs=`%d` | Heat=`%.2f`" % [
			", ".join(flags),
			str(dr.get("stage", "?")), str(dr.get("posture", "?")),
			int(ctx.get("npc_count", 0)),
			float(ctx.get("city_heat", 0.0)),
		])
		var evts: Array = ctx.get("recent_bus_events", [])
		if not evts.is_empty():
			fa.store_line("- **Recent Bus Events:** `%s`" % ", ".join(evts))
		var near: Array = ctx.get("nearby_entities", [])
		if not near.is_empty():
			var near_parts: PackedStringArray = PackedStringArray()
			for ne in near:
				near_parts.append("%s(%.1fm,%s)" % [str(ne.get("name", "?")), float(ne.get("dist", 0.0)), str(ne.get("script", ""))])
			fa.store_line("- **Nearby (<8m):** `%s`" % " | ".join(near_parts))
	if inc_perf:
		fa.store_line("- **Perf:** `%.1f FPS` (`%.1fms`, 1%% low `%.1f`, peak5s `%.1fms`) | proc=`%.1fms` phys=`%.1fms` | draw=`%d` nodes=`%d` spikes=`%d` (`tools/debug_playthrough/%s/session_summary.md`)" % [
			float(perf.get("current_fps", 0.0)), float(perf.get("current_ms", 0.0)),
			float(perf.get("low1_fps", 0.0)), float(perf.get("peak_5s_ms", 0.0)),
			float(perf.get("process_ms", 0.0)), float(perf.get("physics_ms", 0.0)),
			int(perf.get("draw_calls", 0)), int(perf.get("nodes", 0)),
			int(perf.get("spike_count", 0)), session_id,
		])
		var ls_ms := float(perf.get("last_spike_ms", 0.0))
		if ls_ms > 0.0:
			fa.store_line("- **Last Spike:** `%.1fms` (%s) causes=`%s`" % [
				ls_ms,
				str(perf.get("last_spike_sev", "?")),
				", ".join(perf.get("last_spike_causes", [])),
			])
	if inc_err:
		var gerrs: Array = ctx.get("recent_godot_errors", [])
		if not gerrs.is_empty():
			fa.store_line("- **Recent Godot Errors:**")
			fa.store_line("  ```text")
			for ge in gerrs:
				fa.store_line("  %s" % str(ge))
			fa.store_line("  ```")
	fa.store_line("")
	fa.flush()
	fa.close()


func _step_anomaly_watcher(delta: float, player) -> void:
	for k in _anomaly_cds.keys():
		_anomaly_cds[k] = maxf(0.0, float(_anomaly_cds[k]) - delta)

	if player != null and is_instance_valid(player):
		var pos: Vector3 = player.global_position
		if not pos.is_finite():
			_log_anomaly("NAN_POSITION", "Player position became NaN/Inf — auto-unstuck!", {}, true)
			unstuck_player()
			return

		if player is CharacterBody3D and (player as CharacterBody3D).is_on_floor() and pos.y > -4.0:
			_last_safe_pos = pos
			_has_safe_pos = true

		if pos.y < -12.0:
			_log_anomaly("FALL_OUT_OF_WORLD", "Player fell below y=-12 (y=%.1f) — Press [F7] Unstuck!" % pos.y, {
				"pos": [snappedf(pos.x, 0.1), snappedf(pos.y, 0.1), snappedf(pos.z, 0.1)]
			}, true)

		if "move_state" in player and int(player.move_state) in [2, 4]: # MANTLE or MOUNTING
			_stuck_transition_t += delta
			if _stuck_transition_t >= 3.5:
				_log_anomaly("STUCK_TRANSITION_STATE", "Stuck in MoveState=%d for %.1fs — Press [F7] Unstuck!" % [int(player.move_state), _stuck_transition_t], {
					"move_state": int(player.move_state),
					"duration": snappedf(_stuck_transition_t, 0.1),
				}, true)
				_stuck_transition_t = 0.0
		else:
			_stuck_transition_t = 0.0

	if profiler != null:
		if profiler.current_fps < 15.0 and profiler._region_grace_timer <= 0.0:
			_low_fps_t += delta
			if _low_fps_t >= 3.0:
				_log_anomaly("SUSTAINED_LOW_FPS", "Sustained <15 FPS (%.1f FPS, %.1fms)" % [profiler.current_fps, profiler.current_ms], profiler.get_compact_summary(), true)
				_low_fps_t = 0.0
		else:
			_low_fps_t = 0.0

		var cur_orphans: int = int(profiler.last_orphans)
		if cur_orphans - _last_orphan_baseline >= 25:
			_log_anomaly("ORPHAN_NODE_SPIKE", "Orphan nodes jumped +%d (total %d)" % [cur_orphans - _last_orphan_baseline, cur_orphans], {
				"orphans": cur_orphans,
				"delta": cur_orphans - _last_orphan_baseline,
			}, false)
			_last_orphan_baseline = cur_orphans


func _log_anomaly(kind: String, message: String, payload: Dictionary = {}, show_banner: bool = true) -> void:
	if float(_anomaly_cds.get(kind, 0.0)) > 0.0:
		return
	_anomaly_cds[kind] = 4.0
	anomaly_count += 1
	var rec := {
		"anomaly_id": anomaly_count,
		"utc_time": Time.get_datetime_string_from_system(false, true),
		"kind": kind,
		"message": message,
		"payload": payload,
	}
	_append_jsonl(anomalies_jsonl_path, rec)
	if show_banner and _anomaly_banner != null:
		_anomaly_banner.text = "[!] %s: %s" % [kind, message]
		_anomaly_banner.visible = true
		_banner_timer = 4.5


func _apply_god_and_no_heat() -> void:
	GameState.boy_hp = GameState.boy_max_hp
	if GameState.carrying_egg:
		GameState.egg_warmth = 100.0
	GameState.city_heat = 0.0
	GameState.is_imprisoned = false
	var region = _get_active_region()
	if region != null and "crime_mgr" in region and region.crime_mgr != null and is_instance_valid(region.crime_mgr):
		region.crime_mgr.emit_signal("heat_changed", 0)


func _find_safe_ground_y(region, x: float, z: float, fallback_y: float) -> float:
	if region != null and region is Node3D and is_instance_valid(region):
		var w3d := (region as Node3D).get_world_3d()
		if w3d != null and w3d.direct_space_state != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, maxf(fallback_y + 18.0, 24.0), z), Vector3(x, -20.0, z))
			var player = _get_player()
			if player is CollisionObject3D:
				q.exclude = [(player as CollisionObject3D).get_rid()]
			q.collide_with_areas = false
			q.collide_with_bodies = true
			var hit := w3d.direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				return float((hit["position"] as Vector3).y)
	if region != null and "systemic_bus" in region and region.systemic_bus != null:
		return float(region.systemic_bus.sample_ground_y(x, z))
	return maxf(fallback_y, 0.5)


func _capture_viewport_image() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var vp := get_viewport()
	if vp == null:
		return null
	var tex := vp.get_texture()
	if tex == null:
		return null
	return tex.get_image()


func _capture_clean_viewport_image_async() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	_capturing_shot = true
	var prev_root_vis := _root_ctrl.visible if _root_ctrl != null else false
	var prev_game_ui_vis := true
	var prev_hud_layer_vis := true
	if _root_ctrl != null:
		_root_ctrl.visible = false
	if director != null and is_instance_valid(director):
		if "ui" in director and director.ui != null and is_instance_valid(director.ui):
			prev_game_ui_vis = director.ui.visible
			director.ui.visible = false
		if "_hud_layer" in director and director._hud_layer != null and is_instance_valid(director._hud_layer):
			prev_hud_layer_vis = director._hud_layer.visible
			director._hud_layer.visible = false

	await RenderingServer.frame_post_draw
	var img := _capture_viewport_image()

	if _root_ctrl != null:
		_root_ctrl.visible = prev_root_vis and not ui_hidden
	if director != null and is_instance_valid(director):
		if "ui" in director and director.ui != null and is_instance_valid(director.ui):
			director.ui.visible = prev_game_ui_vis
		if "_hud_layer" in director and director._hud_layer != null and is_instance_valid(director._hud_layer):
			director._hud_layer.visible = prev_hud_layer_vis and not ui_hidden
	if profiler != null:
		profiler.reset_tick_clock()
	_capturing_shot = false
	return img


func _get_active_region():
	if director != null and is_instance_valid(director) and "active_region" in director:
		var r = director.active_region
		if r != null and is_instance_valid(r):
			return r
	return null


func _get_player():
	var reg = _get_active_region()
	if reg != null and "player" in reg:
		var p = reg.player
		if p != null and is_instance_valid(p):
			return p
	return null


func _get_region_physics_props(region) -> Array:
	if region == null or not is_instance_valid(region):
		return []
	if "physics_props" in region and region.physics_props is Array and not region.physics_props.is_empty():
		return region.physics_props
	if "world_builder" in region and region.world_builder != null and is_instance_valid(region.world_builder):
		if "physics_props" in region.world_builder and region.world_builder.physics_props is Array:
			return region.world_builder.physics_props
	return []


func _get_active_camera() -> Camera3D:
	var vp := get_viewport()
	if vp != null:
		var c := vp.get_camera_3d()
		if c != null and is_instance_valid(c):
			return c
	var p = _get_player()
	if p != null and "camera" in p and p.camera != null:
		return p.camera
	return null


func _append_jsonl(path: String, data: Dictionary) -> void:
	if path.is_empty():
		return
	var fa: FileAccess = null
	if FileAccess.file_exists(path):
		fa = FileAccess.open(path, FileAccess.READ_WRITE)
		if fa != null:
			fa.seek_end()
	else:
		fa = FileAccess.open(path, FileAccess.WRITE)
	if fa != null:
		fa.store_line(JSON.stringify(data))
		fa.flush()
		fa.close()


func _build_ui() -> void:
	_root_ctrl = Control.new()
	_root_ctrl.name = "DebugHudRoot"
	_root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_ctrl)

	var dark_sb := _flat_sb(Color(0.05, 0.06, 0.09, 0.84), Color(0.32, 0.42, 0.54, 0.85), 1, 8, 6)

	# 1. Top-Left Compact Telemetry Strip
	_left_panel = PanelContainer.new()
	_left_panel.position = Vector2(10, 10)
	_left_panel.custom_minimum_size = Vector2(360, 0)
	_left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_panel.add_theme_stylebox_override("panel", dark_sb)
	_root_ctrl.add_child(_left_panel)

	_left_lbl = Label.new()
	_left_lbl.add_theme_font_size_override("font_size", 11)
	_left_lbl.add_theme_color_override("font_color", Color(0.86, 0.94, 0.90))
	_left_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_panel.add_child(_left_lbl)

	# 2. Top-Right Live Frametime Graph & Metrics
	_right_panel = PanelContainer.new()
	_right_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_right_panel.offset_left = -304
	_right_panel.offset_right = -10
	_right_panel.offset_top = 10
	_right_panel.offset_bottom = 178
	_right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_panel.add_theme_stylebox_override("panel", dark_sb)
	_root_ctrl.add_child(_right_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_panel.add_child(rv)

	_perf_lbl = Label.new()
	_perf_lbl.add_theme_font_size_override("font_size", 11)
	_perf_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 0.84))
	_perf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(_perf_lbl)

	_graph_ctrl = GraphScript.new()
	_graph_ctrl.profiler = profiler
	rv.add_child(_graph_ctrl)

	_spike_lbl = Label.new()
	_spike_lbl.add_theme_font_size_override("font_size", 10)
	_spike_lbl.add_theme_color_override("font_color", Color(1.0, 0.70, 0.44))
	_spike_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spike_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(_spike_lbl)

	# 3. Top-Center Anomaly Alert Banner
	_anomaly_banner = Label.new()
	_anomaly_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_anomaly_banner.offset_left = -280
	_anomaly_banner.offset_right = 280
	_anomaly_banner.offset_top = 12
	_anomaly_banner.offset_bottom = 38
	_anomaly_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anomaly_banner.add_theme_font_size_override("font_size", 13)
	_anomaly_banner.add_theme_color_override("font_color", Color(1.0, 0.36, 0.30))
	_anomaly_banner.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	_anomaly_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anomaly_banner.visible = false
	_root_ctrl.add_child(_anomaly_banner)

	# 4. Bottom-Right Cheat-Sheet + Expandable Triage Toolbar
	_bottom_panel = PanelContainer.new()
	_bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_bottom_panel.offset_left = -580
	_bottom_panel.offset_right = -10
	_bottom_panel.offset_top = -175
	_bottom_panel.offset_bottom = -10
	_bottom_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom_panel.add_theme_stylebox_override("panel", dark_sb)
	_root_ctrl.add_child(_bottom_panel)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 5)
	_bottom_panel.add_child(bv)

	_drawer_box = VBoxContainer.new()
	_drawer_box.add_theme_constant_override("separation", 4)
	_drawer_box.visible = false
	bv.add_child(_drawer_box)

	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 4)
	_drawer_box.add_child(g)

	_make_btn(g, "Report Bug [F10]", func(): open_bug_report_modal())
	_make_btn(g, "Quick Pin [F2]", func(): quick_pin_bug())
	_btn_hitbox = _make_btn(g, "Hitboxes: OFF [F4]", func(): cycle_hitboxes())
	_make_btn(g, "18m Collision Audit", func(): run_local_collision_audit())

	_make_btn(g, "Unstuck [F7]", func(): unstuck_player())
	_make_btn(g, "Blink Fwd +6m", func(): blink_forward(6.0))
	_btn_god = _make_btn(g, "God+NoHeat: OFF", func(): toggle_god_mode())
	_btn_speed = _make_btn(g, "Speed: 1.0x", func(): cycle_speed_mult())

	_make_btn(g, "Heal + Clear Heat", func(): clear_heat_and_heal())
	_make_btn(g, "Next Region >>", func(): cycle_region_quick())
	_make_btn(g, "Dump Spike Report", func(): dump_spike_summary())
	_btn_cursor = _make_btn(g, "Lock Mouse [Alt+M]", func(): toggle_cursor_unlock())

	_btn_hide_ui = _make_btn(g, "Hide UI [Alt+U]", func(): toggle_ui_hidden())
	_btn_clean_shot = _make_btn(g, "Clean Shots: ON [Alt+S]", func(): toggle_hide_ui_in_screenshots())

	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 6)
	bv.add_child(bar_row)

	_cheat_lbl = Label.new()
	_cheat_lbl.text = "[F3] Debug  [F4] Hitbox  [F2] Pin  [F10] Report  [F7] Unstuck  [Alt+U] Hide UI  [Alt+M] Mouse"
	_cheat_lbl.add_theme_font_size_override("font_size", 10)
	_cheat_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96))
	_cheat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_row.add_child(_cheat_lbl)

	_btn_drawer = Button.new()
	_btn_drawer.text = "Tools [Alt+H]"
	_btn_drawer.add_theme_font_size_override("font_size", 10)
	_btn_drawer.pressed.connect(toggle_toolbar_drawer)
	bar_row.add_child(_btn_drawer)

	# 5. Bug Report Modal
	bug_modal = BugModalScript.new()
	bug_modal.report_submitted.connect(_on_modal_submitted)
	bug_modal.report_cancelled.connect(_on_modal_cancelled)
	add_child(bug_modal)


func _make_btn(parent: Node, txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 24)
	b.add_theme_font_size_override("font_size", 10)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _refresh_button_labels() -> void:
	if _btn_hitbox != null and hitbox_vis != null:
		_btn_hitbox.text = "Hitbox: %s [F4]" % hitbox_vis.get_mode_label()
	if _btn_god != null:
		_btn_god.text = "God+NoHeat: %s" % ("ON" if god_no_heat else "OFF")
	if _btn_speed != null:
		_btn_speed.text = "Speed: %.1fx" % SPEED_PRESETS[speed_idx]
	if _btn_cursor != null:
		_btn_cursor.text = "Resume Mouse [Alt+M]" if cursor_unlocked else "Free Cursor [Alt+M]"
	if _btn_drawer != null:
		_btn_drawer.text = "Hide [Alt+H]" if toolbar_expanded else "Tools [Alt+H]"
	if _btn_hide_ui != null:
		_btn_hide_ui.text = "Show UI [Alt+U]" if ui_hidden else "Hide UI [Alt+U]"
	if _btn_clean_shot != null:
		_btn_clean_shot.text = "Clean Shots: %s [Alt+S]" % ("ON" if hide_ui_in_screenshots else "OFF")


func _refresh_hud_text() -> void:
	var ctx := collect_diagnostic_context(false)
	var ppos: Array = ctx.get("player_pos", [0.0, 0.0, 0.0])
	var pvel: Array = ctx.get("player_vel", [0.0, 0.0, 0.0])
	var spd := Vector3(float(pvel[0]), float(pvel[1]), float(pvel[2])).length()
	var look: Dictionary = ctx.get("look_hit", {})
	var flr: Dictionary = ctx.get("floor_hit", {})
	var dr: Dictionary = ctx.get("dragon", {})

	var look_s := "%s (%.1fm L%d)" % [str(look.get("node", "-")), float(look.get("dist", 0.0)), int(look.get("layer", 0))] if bool(look.get("hit", false)) else "-"
	var flr_s := "%s (dy=%.2f)" % [str(flr.get("node", "-")), float(flr.get("clearance", 0.0))] if bool(flr.get("hit", false)) else "AIRBORNE"
	var hb_s := "%s (%d shapes)" % [hitbox_vis.get_mode_label(), hitbox_vis.get_shapes_drawn()] if hitbox_vis != null else "OFF"
	var flags_s := ""
	if god_no_heat:
		flags_s += " [GOD]"
	if SPEED_PRESETS[speed_idx] > 1.01:
		flags_s += " [%.1fx]" % SPEED_PRESETS[speed_idx]
	if cursor_unlocked:
		flags_s += " [CURSOR]"

	if _left_lbl != null:
		var err_tail := "  ERR:%d" % live_godot_error_count if live_godot_error_count > 0 else ""
		_left_lbl.text = (
			"DEBUG PLAYTHROUGH%s  |  Bugs:%d  Anom:%d%s\n" +
			"Region: %s (%s)  Pos: (%.1f, %.1f, %.1f)\n" +
			"State: %s  Floor:%s  Spd:%.1fm/s  Heat:%.1f\n" +
			"Dragon: S%s %s  NPCs:%d  Props:%d  Hitbox:%s\n" +
			"Look: %s\n" +
			"Ground: %s"
		) % [
			flags_s, bug_count, anomaly_count, err_tail,
			str(ctx.get("region_id", "?")), str(ctx.get("district_id", "?")),
			float(ppos[0]), float(ppos[1]), float(ppos[2]),
			str(ctx.get("move_state", "?")), "Y" if bool(ctx.get("is_on_floor", false)) else "N",
			spd, float(ctx.get("city_heat", 0.0)),
			str(dr.get("stage", "?")), str(dr.get("posture", "?")),
			int(ctx.get("npc_count", 0)), int(ctx.get("physics_props", 0)), hb_s,
			look_s, flr_s,
		]

	if profiler != null and _perf_lbl != null:
		_perf_lbl.text = (
			"FPS: %4.0f (%5.1fms) | 1%%Low: %3.0f | Dbg:%.2fms\n" +
			"CPU Proc:%.1f Phys:%.1f GPU/W:%.1f | DC:%d Nodes:%d"
		) % [
			profiler.current_fps, profiler.current_ms, profiler.low1_fps, last_debug_self_ms,
			profiler.last_process_ms, profiler.last_physics_ms, profiler.last_gpu_wait_ms,
			profiler.last_draw_calls, profiler.last_nodes,
		]

	if profiler != null and _spike_lbl != null:
		if profiler.last_spike.is_empty():
			_spike_lbl.text = "Spikes (>=%.0fms): 0  |  Log: %s" % [profiler.spike_warn_ms, session_id]
		else:
			var ls: Dictionary = profiler.last_spike
			var bd: Dictionary = ls.get("breakdown_ms", {})
			_spike_lbl.text = "Spikes:%d (Sev:%d) | Last: %.1fms [%s] P:%.1f Ph:%.1f G:%.1f" % [
				profiler.spike_count, profiler.severe_spike_count,
				float(ls.get("frame_ms", 0.0)),
				", ".join(ls.get("likely_causes", [])),
				float(bd.get("process", 0.0)),
				float(bd.get("physics", 0.0)),
				float(bd.get("gpu_or_wait", 0.0)),
			]


func _format_modal_context_summary(ctx: Dictionary) -> String:
	var ppos: Array = ctx.get("player_pos", [0.0, 0.0, 0.0])
	var perf: Dictionary = ctx.get("perf", {})
	var look: Dictionary = ctx.get("look_hit", {})
	var flr: Dictionary = ctx.get("floor_hit", {})
	var look_s := "%s (%.1fm)" % [str(look.get("node", "-")), float(look.get("dist", 0.0))] if bool(look.get("hit", false)) else "none"
	var flr_s := "%s (dy=%.2f)" % [str(flr.get("node", "-")), float(flr.get("clearance", 0.0))] if bool(flr.get("hit", false)) else "AIRBORNE"
	var ls_ms := float(perf.get("last_spike_ms", 0.0))
	var sp_s := "%.1fms (%s)" % [ls_ms, ", ".join(perf.get("last_spike_causes", []))] if ls_ms > 0.0 else "none"
	return (
		"Region: %s (%s)\n" +
		"Pos: (%.2f, %.2f, %.2f) | State: %s | Floor: %s\n" +
		"Crosshair: %s\n" +
		"FPS: %.0f (%.1fms, 1%%Low %.0f) | Spikes: %d | Last: %s\n" +
		"NPCs: %d | Heat: %.1f | Hitboxes: %s"
	) % [
		str(ctx.get("region_id", "?")), str(ctx.get("district_id", "?")),
		float(ppos[0]), float(ppos[1]), float(ppos[2]),
		str(ctx.get("move_state", "?")), flr_s,
		look_s,
		float(perf.get("current_fps", 0.0)), float(perf.get("current_ms", 0.0)),
		float(perf.get("low1_fps", 0.0)), int(perf.get("spike_count", 0)), sp_s,
		int(ctx.get("npc_count", 0)), float(ctx.get("city_heat", 0.0)),
		str(ctx.get("hitbox_mode", "OFF")),
	]


func _node_script_path(node) -> String:
	if node == null or not is_instance_valid(node) or not (node is Object):
		return ""
	var sc = (node as Object).get_script()
	if sc is Script:
		return str((sc as Script).resource_path).get_file()
	return ""


func _collect_nearby_entities(region, center: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if region == null or not is_instance_valid(region):
		return out
	if "npcs" in region and region.npcs is Array:
		for n in region.npcs:
			if not is_instance_valid(n) or not (n is Node3D):
				continue
			var d := (n as Node3D).global_position.distance_to(center)
			if d <= radius:
				var st := str(n.get_state_name()) if n.has_method("get_state_name") else (str(n.state) if "state" in n else "?")
				out.append({
					"kind": "npc",
					"name": "%s[%s]" % [str(n.role_name) if "role_name" in n else str(n.name), st],
					"dist": snappedf(d, 0.1),
					"script": _node_script_path(n),
				})
	for pr in _get_region_physics_props(region):
		if not is_instance_valid(pr) or not (pr is Node3D):
			continue
		var d := (pr as Node3D).global_position.distance_to(center)
		if d <= radius:
			out.append({
				"kind": "prop",
				"name": str(pr.name),
				"dist": snappedf(d, 0.1),
				"script": _node_script_path(pr),
			})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("dist", 999.0)) < float(b.get("dist", 999.0))
	)
	if out.size() > 6:
		out.resize(6)
	return out


func _is_ignorable_godot_log_line(t: String) -> bool:
	return (
		t.find("leaked at exit") != -1
		or t.find("still in use at exit") != -1
		or t.find("were never freed") != -1
		or t.find("Parameter \"m\" is null") != -1
	)


func _read_recent_godot_errors(max_lines: int = 5) -> Array[String]:
	var out: Array[String] = []
	if godot_log_path.is_empty() or not FileAccess.file_exists(godot_log_path):
		return out
	var fa := FileAccess.open(godot_log_path, FileAccess.READ)
	if fa == null:
		return out
	var flen := fa.get_length()
	# Read last 24 KB so polling stays instant even on long sessions
	if flen > 24576:
		fa.seek(flen - 24576)
	var chunk := fa.get_as_text()
	fa.close()
	var lines := chunk.split("\n", false)
	var prev_was_err := false
	for l in lines:
		var t := l.strip_edges()
		if t.find("SCRIPT ERROR") != -1 or t.begins_with("ERROR:") or t.begins_with("USER SCRIPT ERROR") or t.begins_with("USER ERROR"):
			if _is_ignorable_godot_log_line(t):
				prev_was_err = false
				continue
			out.append(t)
			prev_was_err = true
		elif prev_was_err and t.begins_with("at:"):
			if not out.is_empty():
				out[out.size() - 1] = "%s  (%s)" % [out[out.size() - 1], t]
			prev_was_err = false
		else:
			prev_was_err = false
	# Deduplicate consecutive/repeated identical errors so logs stay compact
	var dedup: Array[String] = []
	var seen: Dictionary = {}
	for i in range(out.size() - 1, -1, -1):
		var item := out[i]
		if not seen.has(item):
			seen[item] = true
			dedup.push_front(item)
			if dedup.size() >= max_lines:
				break
	return dedup


func _poll_godot_error_log() -> void:
	if godot_log_path.is_empty() or not FileAccess.file_exists(godot_log_path):
		return
	var fa := FileAccess.open(godot_log_path, FileAccess.READ)
	if fa == null:
		return
	var flen := fa.get_length()
	if flen < _godot_log_offset:
		_godot_log_offset = 0
	if flen == _godot_log_offset:
		fa.close()
		return
	fa.seek(_godot_log_offset)
	var new_chunk := fa.get_as_text()
	_godot_log_offset = flen
	fa.close()
	var lines := new_chunk.split("\n", false)
	var new_errs := 0
	for l in lines:
		var t := l.strip_edges()
		if (t.find("SCRIPT ERROR") != -1 or t.begins_with("ERROR:") or t.begins_with("USER SCRIPT ERROR") or t.begins_with("USER ERROR")) and not _is_ignorable_godot_log_line(t):
			new_errs += 1
			last_godot_error_line = t
	if new_errs > 0:
		live_godot_error_count += new_errs
		if _anomaly_banner != null and not is_modal_open():
			_anomaly_banner.text = "[SCRIPT ERROR #%d] %s" % [live_godot_error_count, last_godot_error_line.left(105)]
			_anomaly_banner.visible = true
			_banner_timer = 5.0


func _flat_sb(bg: Color, border: Color, bw: int, pad_h: int = 6, pad_v: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb
