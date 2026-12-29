extends Node3D

## Native Full-3D Main Game Director for Wings of the Brotherhood.
## Hosts the live 3D Title Screen, active WorldRegion3D (`heverlee_valley` inside WorldAtlas3D),
## lazy PixelAssets UI cache, GameUI (HUD, Dialogue, Journal, Realm Map, Playtest [F1], Parchment),
## SoundManager audio crossfades, and automated --smoke-3d-main / --capture-main-3d runners.

const PixelAssetsScript := preload("res://scripts/PixelAssets.gd")
const GameUIScript := preload("res://scripts/GameUI.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")
const SeamlessOverworldScript := preload("res://scripts/world3d/SeamlessOverworld3D.gd")
const BrabantFensScript := preload("res://scripts/world3d/BrabantFensRegion3D.gd")
const GhentKorenleiScript := preload("res://scripts/world3d/GhentKorenleiRegion3D.gd")
const PortOfBrugesScript := preload("res://scripts/world3d/PortOfBrugesRegion3D.gd")
const HeverleeValleyScript := preload("res://scripts/world3d/HeverleeValleyRegion3D.gd")
const SaveManager3DScript := preload("res://scripts/systems/SaveManager3D.gd")
const DebugPlaythroughScript := preload("res://scripts/tools/DebugPlaythroughMode3D.gd")
const KnotRadialWheelScript := preload("res://scripts/ui/KnotRadialWheel3D.gd")

var assets
var ui: CanvasLayer
var debug_mode = null
var knot_wheel = null
var active_region = null
var current_region_id: String = WorldAtlas3DScript.ACTIVE_REGION_ID

var _title_cam: Camera3D = null
var _title_orbit_t: float = 0.35
var _reticle: ColorRect = null
var _status_toast: Label = null
var _status_timer: float = 0.0
var _hud_layer: CanvasLayer = null
var _drone_active: bool = false
var _boot_ready: bool = false

# Automated CLI runners (wired in Main3DSmokeRunner.gd)
var _smoke_mode: bool = false
var _capture_mode: bool = false
var _cli_runner = null


func _ready() -> void:
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	_smoke_mode = all_args.has("--smoke-3d-main")
	_capture_mode = all_args.has("--capture-main-3d")
	var verify_systemic := all_args.has("--verify-systemic")
	var verify_debug_mode := all_args.has("--verify-debug-mode")
	var verify_fixes := all_args.has("--verify-playthrough-fixes")
	var verify_streaming := all_args.has("--verify-streaming-perf")
	var verify_corridors_barge := all_args.has("--verify-corridors-barge")
	var capture_map_ui := all_args.has("--capture-map-ui")
	var start_debug_playthrough := all_args.has("--debug-playthrough")

	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("Wings of the Brotherhood")
		_apply_window_icon()

	# Lazy PixelAssets: zero upfront 832-PNG bulk scan!
	assets = PixelAssetsScript.new(true)

	var app_theme := Theme.new()
	app_theme.default_font = assets.get_ui_font()
	get_tree().root.theme = app_theme

	SoundManager.ensure_audio_loaded()
	SoundManager.start_ambience()
	SoundManager.set_music("mus_title_theme", 1.8)

	# Load the playable 3D Kingdom region immediately for live 3D Title Screen
	if not verify_systemic and not verify_debug_mode and not verify_fixes and not verify_streaming and not verify_corridors_barge and not capture_map_ui:
		load_region(WorldAtlas3DScript.ACTIVE_REGION_ID)

	# Build medieval parchment GameUI coordinator
	ui = GameUIScript.new()
	add_child(ui)
	ui.setup_ui(assets)
	ui.start_game_requested.connect(_on_start_game_requested)
	ui.playtest_jump_requested.connect(_on_playtest_jump_requested)
	ui.lighting_mode_changed.connect(_on_lighting_mode_changed)
	ui.replay_requested.connect(_on_replay_requested)
	ui.quit_requested.connect(_on_quit_requested)
	ui.modal_state_changed.connect(_sync_mouse_and_controls)
	ui.fast_travel_requested.connect(_on_fast_travel_requested)
	ui.debug_playthrough_toggled.connect(func():
		if debug_mode != null:
			debug_mode.toggle_enabled()
	)

	debug_mode = DebugPlaythroughScript.new()
	add_child(debug_mode)
	debug_mode.setup(self)
	if start_debug_playthrough:
		debug_mode.set_enabled(true)

	_build_3d_hud_extras()
	_build_title_camera()

	ui.show_title_screen()
	_sync_mouse_and_controls()
	_boot_ready = true

	if capture_map_ui:
		var mpath := "res://tools/capture_map_ui.gd"
		if ResourceLoader.exists(mpath):
			var MScript = load(mpath)
			_cli_runner = MScript.new()
			add_child(_cli_runner)
			_cli_runner.start(self)
	elif verify_corridors_barge:
		var cbpath := "res://tools/verify_corridors_barge.gd"
		if ResourceLoader.exists(cbpath):
			var CBScript = load(cbpath)
			_cli_runner = CBScript.new()
			add_child(_cli_runner)
			_cli_runner.start(self)
	elif verify_streaming:
		var spath := "res://tools/verify_streaming_perf.gd"
		if ResourceLoader.exists(spath):
			var SScript = load(spath)
			_cli_runner = SScript.new()
			add_child(_cli_runner)
			_cli_runner.start(self)
	elif verify_fixes:
		var fpath := "res://tools/verify_playthrough_fixes.gd"
		if ResourceLoader.exists(fpath):
			var FScript = load(fpath)
			_cli_runner = FScript.new()
			add_child(_cli_runner)
			_cli_runner.start(self)
	elif verify_debug_mode:
		var dpath := "res://tools/verify_debug_playthrough.gd"
		if ResourceLoader.exists(dpath):
			var DScript = load(dpath)
			_cli_runner = DScript.new()
			add_child(_cli_runner)
			_cli_runner.start(self)
	elif verify_systemic:
		var vpath := "res://tools/verify_systemic_freedom.gd"
		if ResourceLoader.exists(vpath):
			var VScript = load(vpath)
			_cli_runner = VScript.new()
			add_child(_cli_runner)
			_cli_runner.start(self)
	elif _smoke_mode or _capture_mode:
		var runner_path := "res://scripts/tools/Main3DSmokeRunner.gd"
		if ResourceLoader.exists(runner_path):
			var RunnerScript = load(runner_path)
			_cli_runner = RunnerScript.new()
			add_child(_cli_runner)
			_cli_runner.start(self, _smoke_mode, _capture_mode)


func _apply_window_icon() -> void:
	var abs_icon := ProjectSettings.globalize_path("res://assets/branding/app_icon.png")
	if FileAccess.file_exists(abs_icon):
		var icon_img := Image.load_from_file(abs_icon)
		if icon_img != null and not icon_img.is_empty():
			DisplayServer.set_icon(icon_img)


func _build_title_camera() -> void:
	_title_cam = Camera3D.new()
	_title_cam.name = "TitleOrbitCamera3D"
	_title_cam.fov = 48.0
	_title_cam.far = 1200.0
	add_child(_title_cam)
	_title_cam.current = true
	_update_title_camera(0.0)


func _build_3d_hud_extras() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 1
	add_child(_hud_layer)

	_reticle = ColorRect.new()
	_reticle.size = Vector2(4, 4)
	_reticle.color = Color(0.98, 0.92, 0.72, 0.72)
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.set_anchors_preset(Control.PRESET_CENTER)
	_reticle.offset_left = -2
	_reticle.offset_top = -2
	_reticle.offset_right = 2
	_reticle.offset_bottom = 2
	_hud_layer.add_child(_reticle)

	_status_toast = Label.new()
	_status_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status_toast.offset_left = -260
	_status_toast.offset_right = 260
	_status_toast.offset_top = -92
	_status_toast.offset_bottom = -64
	_status_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_toast.add_theme_font_size_override("font_size", 15)
	_status_toast.add_theme_color_override("font_color", Color(0.98, 0.91, 0.66))
	_status_toast.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.04, 0.92))
	_status_toast.add_theme_constant_override("shadow_offset_x", 1)
	_status_toast.add_theme_constant_override("shadow_offset_y", 2)
	_status_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_toast.visible = false
	_hud_layer.add_child(_status_toast)

	knot_wheel = KnotRadialWheelScript.new()
	knot_wheel.setup(assets.get_ui_font() if assets != null else null)
	_hud_layer.add_child(knot_wheel)


func load_region(region_id: String, opts: Dictionary = {}) -> void:
	var use_standalone: bool = (opts.get("standalone", false) == true)
	if not use_standalone:
		if active_region != null and is_instance_valid(active_region) and (active_region is SeamlessOverworldScript):
			var sp_id := str(opts.get("spawn_id", "default"))
			active_region.teleport_to_district(region_id, sp_id, opts)
			current_region_id = region_id
			GameState.active_region_id = region_id
			if debug_mode != null:
				debug_mode.notify_region_transition(region_id)
			return
		if active_region != null and is_instance_valid(active_region):
			active_region.exit_region()
			remove_child(active_region)
			active_region.queue_free()
			active_region = null
		current_region_id = region_id
		GameState.active_region_id = region_id
		_status_timer = 0.0
		if _status_toast != null:
			_status_toast.text = ""
			_status_toast.visible = false
		var open_world = SeamlessOverworldScript.new()
		active_region = open_world
		add_child(active_region)
		active_region.region_status_changed.connect(_on_region_status_changed)
		var ow_opts := opts.duplicate()
		ow_opts["region_id"] = region_id
		active_region.enter_region(self, ow_opts)
		if debug_mode != null:
			debug_mode.notify_region_transition(region_id)
		return

	if active_region != null and is_instance_valid(active_region):
		active_region.exit_region()
		remove_child(active_region)
		active_region.queue_free()
		active_region = null

	current_region_id = region_id
	GameState.active_region_id = region_id
	_status_timer = 0.0
	if _status_toast != null:
		_status_toast.text = ""
		_status_toast.visible = false
	match region_id:
		"brabant_fens":
			active_region = BrabantFensScript.new()
		"ghent_city":
			active_region = GhentKorenleiScript.new()
		"port_of_bruges":
			active_region = PortOfBrugesScript.new()
		"heverlee_valley", _:
			active_region = HeverleeValleyScript.new()
	add_child(active_region)
	active_region.region_status_changed.connect(_on_region_status_changed)
	active_region.enter_region(self, opts)
	if debug_mode != null:
		debug_mode.notify_region_transition(region_id)


func transition_to_region(region_id: String, spawn_id: String = "default", banner_title: String = "", banner_sub: String = "") -> void:
	_drone_active = false
	if region_id == "brabant_fens" or region_id == "ghent_city":
		GameState.init_brabant_sandbox()
	if active_region != null and is_instance_valid(active_region) and (active_region is SeamlessOverworldScript):
		active_region.teleport_to_district(region_id, spawn_id, {
			"banner_title": banner_title,
			"banner_sub": banner_sub,
		})
		current_region_id = region_id
		GameState.active_region_id = region_id
		if debug_mode != null:
			debug_mode.notify_region_transition(region_id)
		if ui != null:
			ui.hide_all_overlays()
			ui.set_hud_visible(true)
		_sync_mouse_and_controls()
		return
	load_region(region_id, {"skip_intro": true, "spawn_id": spawn_id})
	SoundManager.clear_dynamic_music_state()
	match region_id:
		"port_of_bruges":
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)
		"ghent_city":
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)
		_:
			SoundManager.set_region_music("mus_heverlee_valley", "amb_wilds", 2.0)
	if ui != null:
		ui.hide_all_overlays()
		ui.set_hud_visible(true)
		if DisplayServer.get_name() != "headless":
			var b_title := banner_title if not banner_title.is_empty() else WorldAtlas3DScript.get_region_name(region_id).to_upper()
			var b_sub := banner_sub
			if b_sub.is_empty():
				var rmeta: Dictionary = WorldAtlas3DScript.get_region(region_id)
				b_sub = str(rmeta.get("subtitle", ""))
			ui.play_border_transition(b_title, b_sub)
	_sync_mouse_and_controls()


func _process(delta: float) -> void:
	if not _boot_ready:
		return
	if ui != null:
		ui.process_ui(delta)

	if ui != null and ui.is_title_visible():
		_update_title_camera(delta)
	elif active_region != null:
		if debug_mode == null or not debug_mode.is_modal_open():
			active_region.step_region(delta)

	if debug_mode != null:
		debug_mode.step_frame(delta)

	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0 and _status_toast != null:
			_status_toast.visible = false


func _update_title_camera(delta: float) -> void:
	if _title_cam == null or active_region == null:
		return
	_title_orbit_t += delta * 0.14
	var target: Vector3 = active_region.get_camera_orbit_target()
	var radius := 24.0
	var cam_pos := target + Vector3(
		cos(_title_orbit_t) * radius,
		8.8 + sin(_title_orbit_t * 0.7) * 1.4,
		sin(_title_orbit_t) * radius
	)
	_title_cam.global_position = cam_pos
	_title_cam.look_at(target, Vector3.UP)


func _input(event: InputEvent) -> void:
	if not _boot_ready or ui == null:
		return
	if debug_mode != null and debug_mode.is_modal_open():
		return
	if ui.is_title_visible():
		return

	# 1. Dialogue, Cutscene, Parchment & Banner modal inputs
	if ui.dialogue_active:
		if event is InputEventKey and event.pressed and not event.echo:
			var ke := event as InputEventKey
			if ui.has_dialogue_choices():
				if ke.physical_keycode >= KEY_1 and ke.physical_keycode <= KEY_4:
					if ui.select_dialogue_choice(int(ke.physical_keycode - KEY_1)):
						get_viewport().set_input_as_handled()
						return
			elif ke.physical_keycode in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				ui.advance_dialogue()
				get_viewport().set_input_as_handled()
				return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not ui.has_dialogue_choices():
				ui.advance_dialogue()
				get_viewport().set_input_as_handled()
				return
		return

	if ui.cutscene_active:
		if event is InputEventKey and event.pressed and not event.echo:
			if (event as InputEventKey).physical_keycode in [KEY_E, KEY_SPACE]:
				if ui.trigger_cutscene_skip():
					get_viewport().set_input_as_handled()
		return

	if ui.is_parchment_open():
		if event is InputEventKey and event.pressed and not event.echo:
			if (event as InputEventKey).physical_keycode in [KEY_E, KEY_SPACE, KEY_ESCAPE]:
				ui.dismiss_parchment_note()
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
		return

	if ui.is_item_banner_visible():
		if event is InputEventKey and event.pressed and not event.echo:
			if (event as InputEventKey).physical_keycode in [KEY_E, KEY_SPACE, KEY_ESCAPE]:
				if ui.item_acquire_banner != null and ui.item_acquire_banner.has_method("dismiss"):
					ui.item_acquire_banner.dismiss()
				elif ui.item_acquire_banner != null:
					ui.item_acquire_banner.visible = false
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
		return

	if ui.is_blocking_gameplay():
		return

	if debug_mode != null and debug_mode.wants_mouse_cursor():
		return

	# Knot Radial Wheel hold-to-select handling (physical [4] or physical bottom-left [Z] — AZERTY safe!)
	if knot_wheel != null and knot_wheel.active:
		if event is InputEventMouseMotion:
			knot_wheel.handle_mouse_motion((event as InputEventMouseMotion).relative)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and not event.pressed:
			var rpk: Key = (event as InputEventKey).physical_keycode
			if rpk == KEY_4 or rpk == KEY_Z:
				var kres: Dictionary = knot_wheel.close_and_commit()
				if not kres.is_empty():
					show_toast("Knot: %s" % str(kres.get("name", "")))
				get_viewport().set_input_as_handled()
				return
		return

	# 2. Re-capture mouse on click when playing in windowed mode
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and DisplayServer.get_name() != "headless":
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return

	# 3. Route active camera & gameplay input to Drone Camera or 3D Player
	if _drone_active and active_region != null and active_region.drone_cam != null:
		active_region.drone_cam.handle_input_event(event)
		return

	if active_region != null and active_region.player != null:
		if event is InputEventKey and event.pressed and not event.echo:
			if (event as InputEventKey).physical_keycode == KEY_E:
				if active_region.has_method("try_interact") and active_region.try_interact():
					_sync_mouse_and_controls()
					get_viewport().set_input_as_handled()
					return
		active_region.player.handle_input_event(event)


func _unhandled_input(event: InputEvent) -> void:
	if not _boot_ready or ui == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if debug_mode != null and debug_mode.handle_shortcut_key(event as InputEventKey):
			get_viewport().set_input_as_handled()
			return
	if debug_mode != null and debug_mode.is_modal_open():
		return
	if ui.is_title_visible():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# Use physical_keycode so AZERTY movement keys (Z/Q/S/D -> physical W/A/S/D) NEVER collide with actions!
		var k: Key = event.physical_keycode
		if k == KEY_ESCAPE:
			if knot_wheel != null and knot_wheel.active:
				knot_wheel.close_and_commit()
			elif _drone_active:
				_toggle_drone_mode()
			elif ui.is_blocking_gameplay():
				ui.hide_all_overlays()
				_sync_mouse_and_controls()
			else:
				ui.toggle_pause_menu(active_region.region_display_name if active_region != null else "")
				_sync_mouse_and_controls()
			get_viewport().set_input_as_handled()
		elif k == KEY_F1:
			ui.toggle_playtest_menu()
			_sync_mouse_and_controls()
			get_viewport().set_input_as_handled()
		elif k == KEY_F8:
			_toggle_drone_mode()
			get_viewport().set_input_as_handled()
		elif k == KEY_F6:
			if active_region != null and active_region.has_method("reload_layout_json"):
				active_region.reload_layout_json()
			get_viewport().set_input_as_handled()
		elif k == KEY_M:
			if not ui.is_blocking_gameplay():
				_open_realm_map()
				get_viewport().set_input_as_handled()
			elif ui.map_panel != null and ui.map_panel.visible:
				ui.hide_all_overlays()
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
		elif k == KEY_J or k == KEY_TAB:
			if not ui.is_blocking_gameplay():
				ui.toggle_journal()
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
			elif ui.journal_panel != null and ui.journal_panel.visible:
				ui.hide_all_overlays()
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
		elif k == KEY_I:
			if not ui.is_blocking_gameplay():
				ui.toggle_character_inventory()
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
			elif ui.journal_panel != null and ui.journal_panel.visible:
				ui.hide_all_overlays()
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
		elif k == KEY_O:
			if not ui.is_blocking_gameplay():
				ui.open_farm_ledger(0)
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
			elif ui.farm_panel != null and ui.farm_panel.visible:
				ui.hide_all_overlays()
				_sync_mouse_and_controls()
				get_viewport().set_input_as_handled()
		elif k == KEY_F5:
			if not ui.is_blocking_gameplay() and active_region != null and active_region.player != null:
				var sres: Dictionary = SaveManager3DScript.save_game(current_region_id, active_region.player.global_position)
				show_toast("Game Saved (%s)" % WorldAtlas3DScript.get_region_name(current_region_id) if bool(sres.get("ok", false)) else "Save failed")
				get_viewport().set_input_as_handled()
		elif k == KEY_F9:
			if not ui.is_blocking_gameplay():
				var lres: Dictionary = SaveManager3DScript.load_game()
				if bool(lres.get("ok", false)):
					var target_reg: String = str(lres.get("region_id", current_region_id))
					if target_reg != current_region_id:
						load_region(target_reg, {"skip_intro": true})
					if active_region != null and active_region.player != null and GameState.has_saved_pos:
						active_region.player.global_position = GameState.active_saved_pos
						active_region.player.velocity = Vector3.ZERO
					show_toast("Loaded Save (%s)" % WorldAtlas3DScript.get_region_name(target_reg))
					_sync_mouse_and_controls()
				else:
					show_toast("No saved game found ([F5] to quick-save)")
				get_viewport().set_input_as_handled()
		elif k == KEY_L:
			if active_region != null and active_region.world_clock != null:
				active_region.world_clock.cycle_time_preset()
				show_toast("Time: %s" % GameState.world_clock.format_clock_text())
			get_viewport().set_input_as_handled()
		elif k == KEY_K:
			if active_region != null and active_region.world_clock != null:
				var rain: bool = active_region.world_clock.toggle_rain()
				show_toast("Weather: Flemish Rain" if rain else "Weather: Clear Skies")
			get_viewport().set_input_as_handled()
		elif k == KEY_F:
			if not ui.is_blocking_gameplay() and active_region != null and active_region.sandbox_physics != null:
				if event.shift_pressed:
					var cleared: int = active_region.sandbox_physics.clear_all_tethers()
					if cleared > 0:
						show_toast("Cut %d rope tether(s)" % cleared)
				else:
					var msg: String = active_region.sandbox_physics.try_tether_from_camera()
					if not msg.is_empty():
						show_toast(msg)
				get_viewport().set_input_as_handled()
		elif k == KEY_4 or k == KEY_Z:
			if not ui.is_blocking_gameplay() and knot_wheel != null and not knot_wheel.active:
				knot_wheel.open_wheel()
				get_viewport().set_input_as_handled()
		elif k == KEY_R:
			if not ui.is_blocking_gameplay() and active_region != null and active_region.dragon != null:
				active_region.dragon.fire_flame_breath()
				get_viewport().set_input_as_handled()
		elif k == KEY_X:
			if not ui.is_blocking_gameplay() and active_region != null and active_region.dragon != null:
				if event.shift_pressed and active_region.dragon.has_method("cycle_posture"):
					var pmode: String = active_region.dragon.cycle_posture()
					show_toast("Dragon Posture: %s" % pmode.capitalize())
				else:
					var stg: int = active_region.dragon.cycle_stage()
					show_toast("Dragon Stage %d / %d" % [stg, GameState.dragon_max_stage])
				get_viewport().set_input_as_handled()
		elif k == KEY_V:
			if not ui.is_blocking_gameplay() and active_region != null and active_region.dragon != null and active_region.dragon.has_method("trigger_tactical_command"):
				var cmd: String = active_region.dragon.trigger_tactical_command()
				match cmd:
					"culvert":
						show_toast("Dragon slips through the drainage culvert!")
					"tackle":
						show_toast("Dragon Guard Tackle!")
					"gold_sense":
						show_toast("Gold-Sense Pulse!")
				get_viewport().set_input_as_handled()
		elif k == KEY_Q:
			if not ui.is_blocking_gameplay() and active_region != null and active_region.dragon != null and active_region.player != null:
				if active_region.player.move_state != active_region.player.MoveState.RIDING:
					if active_region.dragon.trigger_wing_gust(active_region.interior_mgr):
						show_toast("Wing-Gust!")
					get_viewport().set_input_as_handled()


func _find_nearest_npc(max_dist: float = 4.2):
	if active_region == null or active_region.player == null:
		return null
	var ppos: Vector3 = active_region.player.global_position
	var best = null
	var bd := max_dist
	for n in active_region.npcs:
		if not is_instance_valid(n):
			continue
		var d: float = n.global_position.distance_to(ppos)
		if d < bd:
			bd = d
			best = n
	return best


func _try_greet_nearest_npc() -> void:
	var npc = _find_nearest_npc()
	if npc == null:
		return
	var bname := GameState.player_name
	var is_w: bool = bool(npc.is_watchman) if "is_watchman" in npc else false
	var port: String = "portrait_watchman.png" if is_w else "portrait_uncle.png"
	if ui != null:
		if npc.has_method("on_player_social"):
			npc.on_player_social(true, active_region.player.global_position)
		ui.show_dialogue([
			{"speaker": str(npc.role_name) if "role_name" in npc else "Villager", "portrait": port, "text": "Morning, %s. Keep that scaled shadow off my roof tiles." % bname},
			{"speaker": bname, "portrait": "portrait_boy_neutral.png", "text": "No promises. He likes the warm chimney smoke."},
		])
		_sync_mouse_and_controls()


func _try_antagonize_nearest_npc() -> void:
	var npc = _find_nearest_npc()
	if npc == null:
		return
	if npc.has_method("on_player_social"):
		npc.on_player_social(false, active_region.player.global_position)
	elif npc.has_method("on_disturbance"):
		npc.on_disturbance(active_region.player.global_position, "shove", 0.85, active_region.player.global_position)


func _open_realm_map() -> void:
	if ui == null or active_region == null:
		return
	var kpos: Vector2 = active_region.get_player_kingdom_xz()
	var map_params: Dictionary = {}
	if active_region.player != null and is_instance_valid(active_region.player):
		var p = active_region.player
		if "visual_root" in p and p.visual_root != null:
			var yaw: float = p.visual_root.rotation.y
			map_params["facing"] = Vector2(sin(yaw), cos(yaw))
		if "_cam_yaw" in p:
			map_params["camera_yaw"] = float(p._cam_yaw)
	ui.update_world_map_state(current_region_id, kpos, map_params)
	ui.toggle_map()
	_sync_mouse_and_controls()


func _toggle_drone_mode() -> void:
	if active_region == null or active_region.drone_cam == null or active_region.player == null:
		return
	var dc = active_region.drone_cam
	if dc.active:
		dc.deactivate(active_region.player.camera)
		_drone_active = false
		show_toast("Player Camera")
	else:
		dc.activate(active_region.player.camera)
		_drone_active = true
		show_toast("6-DOF Drone Camera ([F8] exit, [T] teleport)")
	_sync_mouse_and_controls()


func _sync_mouse_and_controls() -> void:
	var dbg_modal: bool = (debug_mode != null and debug_mode.is_modal_open())
	var dbg_cursor: bool = (debug_mode != null and debug_mode.wants_mouse_cursor())
	var blocked: bool = (ui != null and ui.is_blocking_gameplay()) or dbg_modal
	var on_title: bool = (ui != null and ui.is_title_visible())
	if on_title:
		if _title_cam != null:
			_title_cam.current = true
		if active_region != null:
			active_region.set_controls_enabled(false)
		if _reticle != null:
			_reticle.visible = false
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	if active_region != null:
		active_region.set_controls_enabled(not blocked and not _drone_active and not dbg_cursor)
		if active_region.drone_cam != null and is_instance_valid(active_region.drone_cam):
			active_region.drone_cam.set_process(_drone_active and not blocked and not dbg_cursor)
		if not _drone_active and active_region.player != null and active_region.player.camera != null:
			active_region.player.camera.current = true

	if _reticle != null:
		_reticle.visible = (not blocked and not _drone_active and not dbg_cursor)

	if DisplayServer.get_name() != "headless":
		if blocked or dbg_cursor:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif _drone_active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func embark_from_title(boy_name: String = "Bram") -> void:
	var trimmed := boy_name.strip_edges()
	GameState.player_name = trimmed if not trimmed.is_empty() else "Bram"
	if ui != null:
		ui.hide_all_overlays()
		ui.set_hud_visible(true)
	if active_region != null and active_region.player != null and active_region.player.camera != null:
		active_region.player.camera.current = true
	if current_region_id == "port_of_bruges":
		GameState.reset_prologue(GameState.player_name)
		SoundManager.clear_dynamic_music_state()
		SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.2)
		if active_region != null and active_region.has_method("set_dragon_awakened"):
			active_region.set_dragon_awakened(false)
		if active_region != null and active_region.has_method("apply_beat"):
			active_region.apply_beat("ch1_ship_arrival", false)
	elif current_region_id == "brabant_fens":
		GameState.init_brabant_sandbox()
		SoundManager.clear_dynamic_music_state()
		SoundManager.set_region_music("mus_heverlee_valley", "amb_wilds", 2.4)
		if ui != null and DisplayServer.get_name() != "headless":
			ui.play_border_transition("BRABANT MILL-WEIR", "Reed-Fens • Water-Mill & Inquisitor Bastion")
	elif current_region_id == "ghent_city":
		GameState.init_brabant_sandbox()
		SoundManager.clear_dynamic_music_state()
		SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.4)
		if ui != null and DisplayServer.get_name() != "headless":
			ui.play_border_transition("GRAND CITY OF GHENT", "Korenlei & Graslei • River Leie & Gravensteen")
	else:
		SoundManager.clear_dynamic_music_state()
		SoundManager.set_region_music("mus_heverlee_valley", "amb_wilds", 2.4)
	_sync_mouse_and_controls()


func _on_start_game_requested(boy_name: String) -> void:
	embark_from_title(boy_name)


func _on_playtest_jump_requested(preset_id: String) -> void:
	if ui != null:
		if ui.has_method("set_cinematic_mode"):
			ui.set_cinematic_mode(false)
		if ui.has_method("set_fade"):
			ui.set_fade(0.0, false)
		ui.hide_all_overlays()
		ui.set_hud_visible(true)
	_drone_active = false
	GameState.city_heat = 0.0
	GameState.is_imprisoned = false
	GameState.boy_hp = GameState.boy_max_hp
	if preset_id.begins_with("brabant_"):
		GameState.init_brabant_sandbox()
		if current_region_id != "brabant_fens":
			load_region("brabant_fens", {"skip_intro": true})
		if active_region != null and active_region.has_method("set_dragon_awakened"):
			active_region.set_dragon_awakened(true)
		SoundManager.clear_dynamic_music_state()
		SoundManager.set_region_music("mus_heverlee_valley", "amb_wilds", 1.8)
		if active_region == null:
			_sync_mouse_and_controls()
			return
		match preset_id:
			"brabant_crossroads":
				active_region.teleport_player("default")
				if active_region.world_clock != null:
					active_region.world_clock.set_time_and_weather(16.8, false)
			"brabant_farmstead":
				active_region.teleport_player("farm")
			"brabant_copper_heist":
				active_region.teleport_player("bastion")
				if active_region.dragon != null:
					active_region.dragon.set_stage(1)
			"brabant_prize_bull":
				active_region.teleport_player("pasture")
				GameState.set_dragon_max_stage(4)
				if active_region.dragon != null:
					active_region.dragon.set_stage(3)
			"brabant_tax_raid":
				active_region.teleport_player("farm")
				if "farm_mgr_3d" in active_region and active_region.farm_mgr_3d != null:
					active_region.farm_mgr_3d.build_all_defenses_demo()
					active_region.farm_mgr_3d.start_tax_collector_raid(active_region.asset_loader, active_region.player)
			"brabant_stage4_ridge":
				active_region.teleport_player("ridge")
				GameState.set_dragon_max_stage(4)
				GameState.dragon_stage_swap_unlocked = true
				if active_region.dragon != null:
					active_region.dragon.set_stage(4)
			"brabant_freedom_playground":
				active_region.teleport_player("default")
				GameState.set_dragon_max_stage(4)
				GameState.dragon_stage_swap_unlocked = true
				GameState.player_coins = maxi(GameState.player_coins, 60)
				if active_region.dragon != null:
					active_region.dragon.set_stage(3)
			"dragon_stage1_stealth":
				active_region.teleport_player("guildhouse")
				GameState.set_dragon_max_stage(1)
				GameState.dragon_stage_swap_unlocked = false
				if active_region.dragon != null:
					active_region.dragon.set_stage(1)
			"dragon_stage4_swap":
				active_region.teleport_player("smuggler")
				GameState.set_dragon_max_stage(4)
				GameState.dragon_stage_swap_unlocked = true
				if active_region.dragon != null:
					active_region.dragon.set_stage(4)
			"brabant_crime_tavern":
				active_region.teleport_player("guildhouse")
				if "crime_mgr" in active_region and active_region.crime_mgr != null:
					active_region.crime_mgr.report_witnessed_crime(active_region.player.global_position, "heist", 0.9, "Watch")
			"brabant_campfire_minigames":
				active_region.teleport_player("campfire")
			"brabant_random_encounter":
				active_region.teleport_player("default")
				if "living_world" in active_region and active_region.living_world != null:
					active_region.living_world.trigger_random_encounter("tax_shakedown")
			"brabant_smuggler_quay":
				active_region.teleport_player("smuggler")
			"brabant_story_kestrel":
				active_region.teleport_player("farm")
				if active_region.player != null:
					var b_off := Vector3.ZERO
					if active_region.has_method("get_district_origin"):
						b_off = active_region.get_district_origin("brabant_fens")
					active_region.player.global_position = b_off + Vector3(-48.5, 1.2, 19.2)
				if active_region.dragon != null:
					active_region.dragon.set_stage(2)
			"brabant_ch1_finale_disguise":
				active_region.teleport_player("inquisitor_camp")
				GameState.complete_caper("copper_boiler_heist")
				GameState.record_secret_discovery("secret_sunken_bell")
				if active_region.player != null:
					var bf_off := Vector3.ZERO
					if active_region.has_method("get_district_origin"):
						bf_off = active_region.get_district_origin("brabant_fens")
					active_region.player.global_position = bf_off + Vector3(36.0, 1.2, -74.0)
				if active_region.dragon != null:
					active_region.dragon.set_stage(2)
		_sync_mouse_and_controls()
		return
	if preset_id.begins_with("ghent_"):
		GameState.init_brabant_sandbox()
		if current_region_id != "ghent_city":
			load_region("ghent_city", {"skip_intro": true})
		SoundManager.clear_dynamic_music_state()
		SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 1.8)
		if active_region == null:
			_sync_mouse_and_controls()
			return
		match preset_id:
			"ghent_korenlei":
				active_region.teleport_player("korenlei")
				if active_region.world_clock != null:
					active_region.world_clock.set_time_and_weather(16.8, false)
			"ghent_gravensteen":
				active_region.teleport_player("gravensteen")
				if active_region.dragon != null:
					active_region.dragon.set_stage(1)
			"ghent_vrijdagmarkt":
				active_region.teleport_player("vrijdagmarkt")
			"ghent_tavern":
				active_region.teleport_player("tavern")
			"ghent_toll_caper":
				active_region.teleport_player("korenlei")
				if active_region.player != null:
					var g_off := Vector3.ZERO
					if active_region.has_method("get_district_origin"):
						g_off = active_region.get_district_origin("ghent_city")
					active_region.player.global_position = g_off + Vector3(13.5, 1.0, -28.0)
			"ghent_brabant_gate":
				active_region.teleport_player("brabant_gate")
			"ghent_gravensteen_finale":
				active_region.teleport_player("gravensteen")
				GameState.set_dragon_max_stage(3)
				if active_region.dragon != null:
					active_region.dragon.set_stage(3)
				if active_region.player != null:
					var gf_off := Vector3.ZERO
					if active_region.has_method("get_district_origin"):
						gf_off = active_region.get_district_origin("ghent_city")
					active_region.player.global_position = gf_off + Vector3(-45.5, 1.0, -52.0)
			"ghent_wet_cellar_midnight":
				active_region.teleport_player("korenlei")
				if active_region.world_clock != null:
					active_region.world_clock.set_time_and_weather(0.5, false)
				if active_region.player != null:
					var gm_off := Vector3.ZERO
					if active_region.has_method("get_district_origin"):
						gm_off = active_region.get_district_origin("ghent_city")
					active_region.player.global_position = gm_off + Vector3(-16.0, 1.0, -1.2)
			"ghent_ward_bell_infiltration":
				active_region.teleport_player("gravensteen")
				GameState.set_dragon_max_stage(3)
				GameState.complete_story_beat("chain_ghent_printer")
				GameState.complete_story_beat("ch1_finale_weir")
				if active_region.dragon != null:
					active_region.dragon.set_stage(3)
				if active_region.player != null:
					var gw_off := Vector3.ZERO
					if active_region.has_method("get_district_origin"):
						gw_off = active_region.get_district_origin("ghent_city")
					active_region.player.global_position = gw_off + Vector3(-36.0, 1.0, -45.5)
		_sync_mouse_and_controls()
		return
	if preset_id.begins_with("ch1_"):
		GameState.reset_prologue(GameState.player_name)
		if current_region_id != "port_of_bruges":
			load_region("port_of_bruges", {"beat": preset_id, "skip_intro": true, "show_dragon": false})
		if active_region != null and active_region.has_method("set_dragon_awakened"):
			active_region.set_dragon_awakened(false)
		if active_region != null and active_region.has_method("apply_beat"):
			active_region.apply_beat(preset_id, preset_id != "ch1_ship_arrival")
		_sync_mouse_and_controls()
		return
	if current_region_id != "heverlee_valley":
		load_region("heverlee_valley")
	SoundManager.clear_dynamic_music_state()
	SoundManager.set_region_music("mus_heverlee_valley", "amb_wilds", 1.8)
	if active_region == null:
		_sync_mouse_and_controls()
		return
	match preset_id:
		"heverlee_square":
			active_region.teleport_player("default")
			if active_region.world_clock != null:
				active_region.world_clock.set_time_and_weather(14.5, false)
		"heverlee_cottage_interior":
			active_region.teleport_player("cottage")
		"heverlee_tavern_interior":
			active_region.teleport_player("tavern")
		"heverlee_farm_hoard":
			active_region.teleport_player("farm")
		"heverlee_tithe_caper":
			active_region.teleport_player("tithe_camp")
		"heverlee_stage4_flight":
			active_region.teleport_player("windmill")
			if active_region.dragon != null:
				active_region.dragon.set_stage(4)
		"heverlee_sunset_rain":
			active_region.teleport_player("kerkstraat")
			if active_region.world_clock != null:
				active_region.world_clock.set_time_and_weather(18.6, true)
		"heverlee_lantern_night":
			active_region.teleport_player("default")
			if active_region.world_clock != null:
				active_region.world_clock.set_time_and_weather(22.2, false)
		"drone_inspector":
			_toggle_drone_mode()
			return
	_sync_mouse_and_controls()


func _on_lighting_mode_changed(_mode: String) -> void:
	pass


func _on_replay_requested() -> void:
	if active_region != null:
		active_region.teleport_player("default")
	if ui != null:
		ui.hide_all_overlays()
		ui.set_hud_visible(true)
	_sync_mouse_and_controls()


func _on_quit_requested() -> void:
	get_tree().quit()


func _on_fast_travel_requested(region_id: String) -> void:
	if WorldAtlas3DScript.is_playable(region_id):
		if region_id != current_region_id:
			transition_to_region(region_id, "default")
		else:
			if ui != null:
				ui.hide_all_overlays()
				ui.set_hud_visible(true)
			_sync_mouse_and_controls()
	else:
		show_toast("%s — Coming in future 3D expansion" % WorldAtlas3DScript.get_region_name(region_id))


func _on_region_status_changed(msg: String) -> void:
	show_toast(msg)


func show_toast(msg: String, duration: float = 2.8) -> void:
	if _status_toast == null:
		return
	if msg.is_empty():
		_status_toast.visible = false
		_status_timer = 0.0
		return
	_status_toast.text = msg
	_status_toast.visible = true
	_status_timer = duration
