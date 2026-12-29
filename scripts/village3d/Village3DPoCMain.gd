extends Node3D

## Root director for the Full-3D Medieval Flemish Village Proof of Concept ("Heverlee Mill-Crossroads").
## Supports live playable sandbox, --smoke-village-poc headless test, and --capture-village-poc screenshots.

const AssetLoaderScript := preload("res://scripts/village3d/Village3DAssetLoader.gd")
const WorldBuilderScript := preload("res://scripts/village3d/Village3DWorldBuilder.gd")
const PlayerScript := preload("res://scripts/village3d/Village3DPlayer.gd")
const DragonScript := preload("res://scripts/village3d/Village3DDragon.gd")
const NpcAIScript := preload("res://scripts/village3d/Village3DNpcAI.gd")
const DroneCamScript := preload("res://scripts/village3d/Village3DDroneCamera.gd")
const ZFightAuditScript := preload("res://scripts/village3d/Village3DZFightAudit.gd")
const RageBridgeScript := preload("res://scripts/village3d/Village3DRageBridge.gd")
const LedgeSystemScript := preload("res://scripts/village3d/Village3DLedgeSystem.gd")
const CollisionAuditScript := preload("res://scripts/village3d/Village3DCollisionAudit.gd")
const AnimAuditScript := preload("res://scripts/village3d/Village3DAnimAudit.gd")

const MOODS := ["afternoon", "sunset", "night"]
const MOOD_LABELS := {"afternoon": "Golden Afternoon", "sunset": "Amber Sunset", "night": "Lantern Night"}

var asset_loader
var world_builder
var rage_bridge
var ledge_system
var player
var dragon
var drone_cam
var npcs: Array = []
var watchmen: Array = []

var _mood_idx: int = 0
var _smoke_mode: bool = false
var _capture_mode: bool = false
var _capture_anim_mode: bool = false
var _test_frame: int = 0
var _drone_smoke_ok: bool = false
var _swim_smoke_ok: bool = false
var _swim_idle_head_ok: bool = false
var _swim_bridge_ok: bool = false
var _water_climb_ok: bool = false
var _crate_climb_ok: bool = false
var _crouch_ok: bool = false
var _ride_smoke_ok: bool = false
var _ride_air_y0: float = 0.0
var _impact_smoke_ok: bool = false
var _capture_cam: Camera3D = null
var _capture_shots: Array[Dictionary] = []
var _capture_idx: int = 0

var _hud_layer: CanvasLayer
var _badge_label: Label
var _status_label: Label
var _controls_bar: PanelContainer
var _reticle: ColorRect
var _pause_panel: PanelContainer
var _btn_foliage_quality: Button = null

const FOLIAGE_QUALITY_ORDER: Array[String] = ["low", "medium", "high", "ultra"]
const FOLIAGE_QUALITY_LABELS: Dictionary = {
	"low": "Low (iGPU 60 FPS)",
	"medium": "Medium",
	"high": "High",
	"ultra": "Ultra (Desktop)",
}


func _ready() -> void:
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	_smoke_mode = all_args.has("--smoke-village-poc")
	_capture_mode = all_args.has("--capture-village-poc")
	_capture_anim_mode = all_args.has("--capture-anim-audit")

	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("Wings of the Brotherhood — 3D Village Proof of Concept")

	var t_ready0 := Time.get_ticks_msec()
	var meadow_bench := all_args.has("--capture-meadow-bench")
	var interactive_stream := not _smoke_mode and not _capture_mode and not _capture_anim_mode and not meadow_bench and DisplayServer.get_name() != "headless"
	asset_loader = AssetLoaderScript.new()
	world_builder = WorldBuilderScript.new()
	world_builder.build(self, asset_loader, interactive_stream)
	var t_wb := Time.get_ticks_msec()

	rage_bridge = RageBridgeScript.new()
	ledge_system = LedgeSystemScript.new()
	ledge_system.build_ledges(self, world_builder, rage_bridge)
	var t_ledge := Time.get_ticks_msec()

	player = PlayerScript.new()
	player.rage_bridge = rage_bridge
	player.surface_check_cb = Callable(world_builder, "sample_surface_type")
	player.setup(asset_loader, Vector3(-3.4, 0.15, 3.6))
	add_child(player)
	player.disturbance_created.connect(_on_disturbance_created)
	player.prop_grab_changed.connect(_on_prop_grab_changed)

	dragon = DragonScript.new()
	dragon.setup(asset_loader, player)
	add_child(dragon)
	player.dragon_ref = dragon
	dragon.stage_changed.connect(_on_dragon_stage_changed)
	dragon.dragon_flame_fired.connect(_on_dragon_flame_fired)

	drone_cam = DroneCamScript.new()
	add_child(drone_cam)
	drone_cam.teleport_player_requested.connect(_on_drone_teleport_player)
	drone_cam.hud_visibility_toggled.connect(_on_drone_hud_toggled)

	_spawn_npcs()
	var t_actors := Time.get_ticks_msec()
	print("VILLAGE3D_BOOT_TIMING: world=%dms ledges=%dms actors=%dms ready_total=%dms" % [
		t_wb - t_ready0, t_ledge - t_wb, t_actors - t_ledge, t_actors - t_ready0
	])

	player.world_props_ref = world_builder.physics_props
	player.npcs_ref = npcs
	dragon.props_ref = world_builder.physics_props
	dragon.npcs_ref = npcs

	_build_hud()
	_refresh_badge()

	if _capture_anim_mode:
		_setup_anim_capture_shots()
	elif _capture_mode:
		_setup_capture_shots()
	elif meadow_bench:
		_run_meadow_bench()
	elif not _smoke_mode and DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		# Turn on village audio (ambience + SFX banks)
		if SoundManager != null:
			SoundManager.ensure_audio_loaded()
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_heverlee_valley", "amb_wilds", 2.0)


func _spawn_npcs() -> void:
	var specs := [
		{
			"role": "Tavernkeeper",
			"watch": false,
			"tint": Color(0.48, 0.18, 0.20),
			"route": [Vector3(-12.5, 0.1, -8.5), Vector3(-10.2, 0.1, -6.5), Vector3(-13.0, 0.1, -5.0)],
		},
		{
			"role": "Blacksmith",
			"watch": false,
			"tint": Color(0.28, 0.22, 0.18),
			"route": [Vector3(-11.2, 0.1, 10.6), Vector3(-12.6, 0.1, 8.8), Vector3(-10.2, 0.1, 11.4)],
		},
		{
			"role": "Merchant",
			"watch": false,
			"tint": Color(0.22, 0.30, 0.44),
			"route": [Vector3(3.8, 0.1, 3.8), Vector3(5.2, 0.1, 2.2), Vector3(4.4, 0.1, 4.6)],
		},
		{
			"role": "Townswoman",
			"watch": false,
			"tint": Color(0.45, 0.18, 0.23),
			"route": [Vector3(3.6, 0.1, -3.4), Vector3(5.2, 0.1, -2.4), Vector3(2.8, 0.1, -4.4)],
		},
		{
			"role": "Orchardist",
			"watch": false,
			"tint": Color(0.24, 0.36, 0.20),
			"route": [Vector3(21.2, 0.1, -1.2), Vector3(16.0, 0.72, 0.0), Vector3(11.0, 0.1, 1.0), Vector3(21.8, 0.1, 2.2)],
		},
		{
			"role": "Sexton",
			"watch": false,
			"tint": Color(0.22, 0.22, 0.26),
			"route": [Vector3(-16.0, 0.1, -99.5), Vector3(-16.0, 0.1, -110.0), Vector3(-22.5, 0.1, -104.5), Vector3(-10.5, 0.1, -104.5)],
		},
		{
			"role": "Baker",
			"watch": false,
			"tint": Color(0.76, 0.70, 0.58),
			"route": [Vector3(-20.8, 0.1, 8.5), Vector3(-20.8, 0.1, 15.5), Vector3(-16.5, 0.1, 10.5)],
		},
		{
			"role": "Dockhand",
			"watch": false,
			"tint": Color(0.25, 0.32, 0.36),
			"route": [Vector3(10.8, 0.1, 18.0), Vector3(10.8, 0.1, 25.5), Vector3(16.0, 0.32, 23.5), Vector3(22.5, 0.1, 23.5)],
		},
		{
			"role": "Miller",
			"watch": false,
			"tint": Color(0.68, 0.64, 0.54),
			"route": [Vector3(77.5, 0.1, -11.5), Vector3(92.0, 0.1, -17.5), Vector3(104.0, 0.1, -21.5)],
		},
		{
			"role": "Farmer Willem",
			"watch": false,
			"tint": Color(0.42, 0.34, 0.22),
			"route": [Vector3(-96.0, 0.1, 22.0), Vector3(-88.0, 0.1, 26.0), Vector3(-104.0, 0.1, 25.5)],
		},
		{
			"role": "Lockkeeper Bram",
			"watch": false,
			"tint": Color(0.20, 0.30, 0.34),
			"route": [Vector3(23.5, 0.1, 88.0), Vector3(23.5, 0.1, 95.5), Vector3(16.0, 0.45, 90.0), Vector3(10.5, 0.1, 92.0)],
		},
		{
			"role": "Watchman Pieter",
			"watch": true,
			"tint": Color.WHITE,
			"route": [Vector3(-4.8, 0.1, -4.2), Vector3(-1.8, 0.1, -4.6), Vector3(1.8, 0.1, -4.2), Vector3(-3.8, 0.1, -3.0)],
		},
		{
			"role": "Watchman Hendrik",
			"watch": true,
			"tint": Color.WHITE,
			"route": [Vector3(10.5, 0.1, -1.4), Vector3(16.0, 0.72, 0.0), Vector3(21.0, 0.1, 0.0), Vector3(10.5, 0.1, 1.8)],
		},
		{
			"role": "Watchman Jan",
			"watch": true,
			"tint": Color.WHITE,
			"route": [Vector3(3.6, 0.1, -56.0), Vector3(3.6, 0.1, -42.5), Vector3(3.6, 0.1, -29.0), Vector3(3.6, 0.1, -46.0)],
		},
	]
	for s in specs:
		var npc := NpcAIScript.new()
		var typed_route: Array[Vector3] = []
		for pt in s["route"]:
			var v := pt as Vector3
			var gy: float = world_builder.sample_ground_y(v.x, v.z)
			typed_route.append(Vector3(v.x, maxf(gy + 0.1, v.y), v.z))
		npc.setup(asset_loader, s["role"], s["watch"], typed_route, s["tint"], player)
		add_child(npc)
		npcs.append(npc)
		if s["watch"]:
			watchmen.append(npc)
	for npc in npcs:
		npc.watchmen_ref = watchmen


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)

	# Top-left diegetic parchment badge
	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(18, 16)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.06, 0.78)
	style.border_color = Color(0.76, 0.62, 0.34, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	top_panel.add_theme_stylebox_override("panel", style)
	_hud_layer.add_child(top_panel)

	var vbox := VBoxContainer.new()
	top_panel.add_child(vbox)

	_badge_label = Label.new()
	_badge_label.add_theme_font_size_override("font_size", 15)
	_badge_label.add_theme_color_override("font_color", Color(0.96, 0.89, 0.72))
	vbox.add_child(_badge_label)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.78))
	_status_label.text = "Click viewport to orbit mouse"
	vbox.add_child(_status_label)

	# Center aim reticle
	_reticle = ColorRect.new()
	_reticle.color = Color(1.0, 0.92, 0.72, 0.75)
	_reticle.size = Vector2(4, 4)
	_reticle.anchors_preset = Control.PRESET_CENTER
	_reticle.offset_left = -2
	_reticle.offset_top = -2
	_reticle.offset_right = 2
	_reticle.offset_bottom = 2
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_reticle)

	# Bottom control strip (hideable with F3)
	_controls_bar = PanelContainer.new()
	_controls_bar.anchors_preset = Control.PRESET_BOTTOM_WIDE
	_controls_bar.offset_left = 80
	_controls_bar.offset_right = -80
	_controls_bar.offset_top = -48
	_controls_bar.offset_bottom = -12
	_controls_bar.add_theme_stylebox_override("panel", style.duplicate())
	_hud_layer.add_child(_controls_bar)

	var ctrl_lbl := Label.new()
	ctrl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctrl_lbl.add_theme_font_size_override("font_size", 13)
	ctrl_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	ctrl_lbl.text = "WASD Move • Shift Sprint • Ctrl Crouch • Space Jump/Climb/Fly • B Ride Dragon • C Roll/Drop/Descend • E Grab • F Rope • R Flame • X Size • T Mood • Tab Drone • F7 Ledges • ESC Menu"
	_controls_bar.add_child(ctrl_lbl)

	# Pause Overlay
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.anchor_left = 0.5
	_pause_panel.anchor_right = 0.5
	_pause_panel.anchor_top = 0.5
	_pause_panel.anchor_bottom = 0.5
	_pause_panel.offset_left = -190
	_pause_panel.offset_right = 190
	_pause_panel.offset_top = -190
	_pause_panel.offset_bottom = 190
	_pause_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_panel.add_theme_stylebox_override("panel", style.duplicate())
	_pause_panel.visible = false
	_hud_layer.add_child(_pause_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(pv)

	var title := Label.new()
	title.text = "Heverlee 3D PoC — Menu"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.56))
	pv.add_child(title)

	var btn_resume := Button.new()
	btn_resume.text = "Resume Play"
	btn_resume.pressed.connect(_toggle_pause)
	pv.add_child(btn_resume)

	var btn_drone := Button.new()
	btn_drone.text = "Toggle Drone Camera [Tab]"
	btn_drone.pressed.connect(func():
		_toggle_pause()
		_toggle_drone_mode()
	)
	pv.add_child(btn_drone)

	var btn_mood := Button.new()
	btn_mood.text = "Cycle Time of Day [T]"
	btn_mood.pressed.connect(_cycle_lighting_mood)
	pv.add_child(btn_mood)

	_btn_foliage_quality = Button.new()
	_refresh_foliage_quality_button()
	_btn_foliage_quality.pressed.connect(_cycle_foliage_quality)
	pv.add_child(_btn_foliage_quality)

	var btn_reload := Button.new()
	btn_reload.text = "Reload Layout JSON [F6]"
	btn_reload.pressed.connect(func():
		var cnt: int = world_builder.reload_settlement_layout()
		_status_label.text = "Reloaded %d buildings from village_poc_layout.json" % cnt
	)
	pv.add_child(btn_reload)

	var btn_reset := Button.new()
	btn_reset.text = "Reset Village Props & NPCs [F5]"
	btn_reset.pressed.connect(_reset_sandbox)
	pv.add_child(btn_reset)

	var btn_main := Button.new()
	btn_main.text = "Return to Main Game"
	btn_main.pressed.connect(func():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		get_tree().change_scene_to_file("res://scenes/Main.tscn")
	)
	pv.add_child(btn_main)

	var btn_quit := Button.new()
	btn_quit.text = "Quit"
	btn_quit.pressed.connect(func(): get_tree().quit(0))
	pv.add_child(btn_quit)


func _refresh_badge() -> void:
	if _badge_label == null:
		return
	var mood_str := str(MOOD_LABELS.get(MOODS[_mood_idx], "Afternoon"))
	_badge_label.text = "Heverlee Mill-Crossroads (Full-3D PoC)  |  %s  |  %s" % [mood_str, dragon.get_stage_label()]


func _refresh_foliage_quality_button() -> void:
	if _btn_foliage_quality == null:
		return
	var cur: String = str(world_builder.get_foliage_quality()) if world_builder != null else "high"
	_btn_foliage_quality.text = "Foliage Quality: %s" % str(FOLIAGE_QUALITY_LABELS.get(cur, cur.capitalize()))


func _cycle_foliage_quality() -> void:
	if world_builder == null:
		return
	var cur: String = str(world_builder.get_foliage_quality())
	var idx := FOLIAGE_QUALITY_ORDER.find(cur)
	var next_q := FOLIAGE_QUALITY_ORDER[(idx + 1) % FOLIAGE_QUALITY_ORDER.size()]
	var st: Dictionary = world_builder.set_foliage_quality(next_q)
	if GameState != null:
		GameState.foliage_quality = next_q
		GameState.apply_and_save_settings()
	_refresh_foliage_quality_button()
	if _status_label != null:
		_status_label.text = "Foliage Quality: %s (%dK max tris, %dm reach)" % [
			str(FOLIAGE_QUALITY_LABELS.get(next_q, next_q)),
			int(round(float(st.get("max_triangles", 0)) / 1000.0)),
			int(round(float(st.get("max_distance_m", 175.0)))),
		]


func _exit_tree() -> void:
	if world_builder != null and world_builder.settlement_layout != null:
		world_builder.settlement_layout.world_builder = null
		world_builder.settlement_layout = null
	if world_builder != null:
		world_builder.tree_generator = null
		world_builder.foliage_system = null
	if player != null:
		player.rage_bridge = null
		player.dragon_ref = null
	ledge_system = null
	rage_bridge = null
	world_builder = null


func _input(event: InputEvent) -> void:
	if _smoke_mode or _capture_mode:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _pause_panel.visible:
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				_status_label.text = "Mouse captured (ESC for menu)"
				return
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_ESCAPE:
				_toggle_pause()
				return
			if _pause_panel.visible:
				return
			if ke.physical_keycode == KEY_TAB or ke.physical_keycode == KEY_F2:
				_toggle_drone_mode()
				return
			elif ke.physical_keycode == KEY_F4:
				_hud_layer.visible = not _hud_layer.visible
				return
			elif ke.physical_keycode == KEY_T:
				_cycle_lighting_mood()
			elif ke.physical_keycode == KEY_X:
				dragon.cycle_stage()
			elif ke.physical_keycode == KEY_R:
				dragon.fire_flame_breath()
			elif ke.physical_keycode == KEY_V:
				var sky_on: bool = dragon.toggle_sky_mode()
				_status_label.text = "Golden Dragon soaring overhead!" if sky_on else "Golden Dragon landing beside you."
			elif ke.physical_keycode == KEY_F3:
				_controls_bar.visible = not _controls_bar.visible
			elif ke.physical_keycode == KEY_F5:
				_reset_sandbox()
			elif ke.physical_keycode == KEY_F6:
				var cnt: int = world_builder.reload_settlement_layout()
				if ledge_system != null:
					ledge_system.build_ledges(self, world_builder, rage_bridge)
				_status_label.text = "Reloaded %d buildings from village_poc_layout.json" % cnt
			elif ke.physical_keycode == KEY_F7:
				if ledge_system != null:
					var vis: bool = ledge_system.toggle_debug_visuals()
					_status_label.text = "Ledge debug lines: %s" % ("ON" if vis else "OFF")
	if not _pause_panel.visible:
		if drone_cam != null and drone_cam.active:
			drone_cam.handle_input_event(event)
		else:
			player.handle_input_event(event)


func _get_drone_bookmarks() -> Array[Dictionary]:
	return [
		{"name": "Market Square", "pos": Vector3(10.2, 4.2, 6.2), "target": Vector3(-4.5, 2.0, -5.0)},
		{"name": "Church Hill & Graveyard", "pos": Vector3(-34.0, 16.5, -82.0), "target": Vector3(-16.0, 11.5, -115.0)},
		{"name": "West Valley Farmstead", "pos": Vector3(-62.0, 14.0, 44.0), "target": Vector3(-98.0, 4.0, 20.0)},
		{"name": "Windmill Ridge", "pos": Vector3(68.0, 15.5, 4.0), "target": Vector3(112.0, 14.5, -24.0)},
		{"name": "Canal Quay & South Lock", "pos": Vector3(15.0, 10.5, 58.0), "target": Vector3(17.0, 2.0, 92.0)},
		{"name": "Full Valley Overview", "pos": Vector3(-24.0, 106.0, 148.0), "target": Vector3(0.0, 4.0, -20.0)},
	]


func _toggle_drone_mode() -> void:
	if drone_cam == null:
		return
	if drone_cam.active:
		drone_cam.deactivate(player.camera)
		player.input_enabled = not _pause_panel.visible
		_reticle.visible = not _pause_panel.visible
		_hud_layer.visible = true
		_status_label.text = "Returned to player camera."
	else:
		drone_cam.activate(player.camera, _get_drone_bookmarks())
		player.input_enabled = false
		_reticle.visible = false
		_status_label.text = drone_cam.get_hud_text()


func _on_drone_teleport_player(world_pos: Vector3) -> void:
	player.global_position = world_pos
	player.velocity = Vector3.ZERO
	if drone_cam != null and drone_cam.active:
		_toggle_drone_mode()
	_status_label.text = "Moved to drone target (%.1f, %.1f, %.1f)" % [world_pos.x, world_pos.y, world_pos.z]


func _on_drone_hud_toggled(hidden: bool) -> void:
	_hud_layer.visible = not hidden


func _toggle_pause() -> void:
	_pause_panel.visible = not _pause_panel.visible
	var drone_on: bool = drone_cam != null and drone_cam.active
	player.input_enabled = (not _pause_panel.visible) and (not drone_on)
	if _pause_panel.visible:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_reticle.visible = false
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_reticle.visible = not drone_on


func _cycle_lighting_mood() -> void:
	_mood_idx = (_mood_idx + 1) % MOODS.size()
	world_builder.set_time_mood(MOODS[_mood_idx])
	_refresh_badge()


func _reset_sandbox() -> void:
	world_builder.reset_physics_props()
	player.carried_prop = null
	player.world_props_ref = world_builder.physics_props
	dragon.props_ref = world_builder.physics_props
	for npc in npcs:
		npc.reset_to_patrol()
	_status_label.text = "Village props & townsfolk reset."


func _on_dragon_stage_changed(st: int) -> void:
	_refresh_badge()
	_status_label.text = "Golden Dragon shifted to Stage %d" % st


func _on_dragon_flame_fired(_pos: Vector3, exploded_kegs: int) -> void:
	if exploded_kegs > 0:
		_status_label.text = "Powder keg detonated! Watchmen alerted!"
		if SoundManager != null:
			SoundManager.notify_combat_activity(10.0)
	else:
		_status_label.text = "Golden Flame unleashed!"


func _on_prop_grab_changed(prop_name: String) -> void:
	if prop_name.is_empty():
		_status_label.text = "Prop thrown!"
	else:
		_status_label.text = "Carrying %s (E or LMB to throw)" % prop_name


func _on_disturbance_created(pos: Vector3, kind: String, severity: float) -> void:
	for npc in npcs:
		if is_instance_valid(npc):
			npc.on_disturbance(pos, kind, severity, player.global_position)


func _physics_process(_delta: float) -> void:
	world_builder.update_physics_machinery(Time.get_ticks_msec() * 0.001)


func _process(delta: float) -> void:
	world_builder.step_deferred_loads(2)
	world_builder.update_ambient_motion(Time.get_ticks_msec() * 0.001)
	if player != null and dragon != null:
		world_builder.update_foliage_actors(
			player.global_position,
			dragon.global_position,
			dragon.scale.x,
			dragon.get_downdraft_state()
		)
		world_builder.update_water_swimmer(
			player.global_position,
			player.velocity,
			player.move_state == PlayerScript.MoveState.SWIM,
			player.get_swim_splash_pulse()
		)
		if SoundManager != null and SoundManager.is_music_director_enabled():
			var riding_air: bool = (player.move_state == PlayerScript.MoveState.RIDING and dragon.is_airborne())
			SoundManager.set_flight_music_active(riding_air)
	if drone_cam != null and drone_cam.active and _status_label != null and not _smoke_mode and not _capture_mode and not _capture_anim_mode:
		_status_label.text = drone_cam.get_hud_text()

	if _smoke_mode:
		_step_smoke_test(delta)
	elif _capture_anim_mode:
		_step_anim_capture_mode()
	elif _capture_mode:
		_step_capture_mode()


func _step_smoke_test(_delta: float) -> void:
	_test_frame += 1
	if _test_frame == 5:
		player.velocity = Vector3(2.5, 0.0, -2.5)
	elif _test_frame == 8:
		_toggle_drone_mode()
		if drone_cam != null:
			drone_cam.snap_to_bookmark(4)
	elif _test_frame == 11:
		if drone_cam != null and drone_cam.active and is_finite(drone_cam.global_position.x):
			_drone_smoke_ok = true
		_toggle_drone_mode()
	elif _test_frame == 11:
		for npc in npcs:
			if is_instance_valid(npc) and npc.get("speech_label") != null:
				npc.speech_label.visible = false
	elif _test_frame == 12:
		dragon.cycle_stage()
	elif _test_frame == 18:
		_cycle_lighting_mood()
	elif _test_frame == 24:
		dragon.fire_flame_breath()
	elif _test_frame == 30:
		_on_disturbance_created(Vector3(0.0, 0.2, 0.0), "keg_blast", 1.0)
		rage_bridge.apply_player_impact(Vector3(4.0, 1.0, -2.0), 0.9)
	elif _test_frame == 32:
		if player._last_pose_snap.size() >= 13 and player._last_pose_snap[12] > 0.1:
			_impact_smoke_ok = true
		# Test 1: Stationary SwimIdle in deepened canal (head MUST stay above waterline!)
		player.global_position = Vector3(16.0, PlayerScript.WATERLINE_Y + PlayerScript.SWIM_IDLE_OFFSET, 8.0)
		player.velocity = Vector3.ZERO
		player.visual_root.rotation.y = 0.0
		player.manual_control_override = true
		player.override_move_input = Vector2.ZERO
		player.override_sprint = false
		player.override_ascend = false
	elif _test_frame == 48:
		var sk: Skeleton3D = player.get_skeleton()
		var i_hd := sk.find_bone("Head") if sk != null else -1
		var head_world_y: float = (sk.global_transform * sk.get_bone_global_pose(i_hd).origin).y if i_hd >= 0 else -9.0
		if player.move_state == PlayerScript.MoveState.SWIM and player._cur_anim == "SwimIdle" and head_world_y > (PlayerScript.WATERLINE_Y + 0.08):
			_swim_idle_head_ok = true
		if player.move_state == PlayerScript.MoveState.SWIM and player.global_position.y > -2.2:
			_swim_smoke_ok = true
		# Test 2a: Swim straight UNDER stone_canal_bridge (Z=+4.5 -> Z=-2.5)
		player._set_move_state(PlayerScript.MoveState.SWIM)
		player.global_position = Vector3(16.0, PlayerScript.WATERLINE_Y + PlayerScript.SWIM_FWD_OFFSET, 4.5)
		player.velocity = Vector3(0.0, 0.0, -5.0)
		player._cam_yaw = 0.0
		player.force_update_transform()
		player.override_move_input = Vector2(0.0, -1.0)
		player.override_sprint = true
		var p_dt := maxf(0.016, get_physics_process_delta_time())
		for _s in range(280):
			player._step_swim(p_dt, Vector2(0.0, -1.0), true, false)
		var z_stone: float = player.global_position.z
		var passed_stone: bool = z_stone < -2.2
		# Test 2b: Swim straight UNDER Placeholder_TimberFootbridge (Z=+20 -> Z=+27)
		player.global_position = Vector3(16.0, PlayerScript.WATERLINE_Y + PlayerScript.SWIM_FWD_OFFSET, 20.0)
		player.velocity = Vector3(0.0, 0.0, 5.0)
		player._cam_yaw = PI
		player.force_update_transform()
		for _s in range(280):
			player._step_swim(p_dt, Vector2(0.0, -1.0), true, false)
		var z_timber: float = player.global_position.z
		var passed_timber: bool = z_timber > 26.5
		_swim_bridge_ok = passed_stone and passed_timber
		if not _swim_bridge_ok:
			print("SWIM_BRIDGE_DEBUG z_stone=%.2f (want<-2.2) z_timber=%.2f (want>26.5)" % [z_stone, z_timber])
		# Test 3: Climb out of water onto West Quay coping kerb!
		player.global_position = Vector3(13.25, -1.94, 8.0)
		player.velocity = Vector3.ZERO
		player.visual_root.rotation.y = -PI * 0.5
		player.visual_root.force_update_transform()
		if player.try_grab_ledge(2):
			for _m in range(25):
				player._step_mantle(0.04)
			if player.global_position.x < 12.6 and player.global_position.y >= 0.22:
				_water_climb_ok = true
		# Test 4: Dynamic Crate Climb onto a real RigidBody3D crate!
		var test_crate: RigidBody3D = null
		for p in world_builder.physics_props:
			if is_instance_valid(p) and str(p.get_meta("prop_kind", "")) == "crate":
				test_crate = p
				break
		if test_crate != null:
			var cp := test_crate.global_position
			player._set_move_state(PlayerScript.MoveState.GROUND)
			player._ledge_cooldown = 0.0
			player.global_position = cp + Vector3(0.0, 0.02, 0.92)
			player.velocity = Vector3.ZERO
			player.visual_root.rotation.y = PI
			player.visual_root.force_update_transform()
			if player.try_grab_ledge(0):
				for _m in range(20):
					player._step_mantle(0.04)
				if player.global_position.y >= (cp.y + 0.65):
					_crate_climb_ok = true
		# Test 5: Crouch & CrouchRun capsule shrink + restore (grounded on flat square!)
		player._set_move_state(PlayerScript.MoveState.GROUND)
		player.global_position = Vector3(-3.4, 0.02, 3.6)
		player.force_update_transform()
		player.velocity = Vector3(0.0, -4.0, 0.0)
		for _g in range(8):
			player.move_and_slide()
		player.set_crouching(true)
		var cap_c: float = (player._body_col.shape as CapsuleShape3D).height
		player.velocity = Vector3(0.0, 0.0, -4.2)
		player._animate_body(0.016, true)
		var cr_anim: String = player._cur_anim
		player.set_crouching(false)
		var cap_s: float = (player._body_col.shape as CapsuleShape3D).height
		_crouch_ok = (cap_c <= 1.12 and cap_s >= 1.48 and cr_anim == "CrouchRun")
		if not _crouch_ok:
			print("CROUCH_DEBUG cap_c=%.2f cap_s=%.2f anim=%s on_floor=%s" % [cap_c, cap_s, cr_anim, str(player.is_on_floor())])
		# Setup Test 6: Dragon Mount & Aerial Ride
		player.manual_control_override = false
		player.override_move_input = Vector2.ZERO
		player.override_sprint = false
		dragon.global_position = Vector3(-1.5, 0.0, 2.5)
		dragon.move_mode = DragonScript.MoveMode.GROUND
		player.global_position = dragon.global_position + Vector3(1.2, 0.2, 0.0)
		player.try_mount_dragon()
		player._mount_t = 1.0
	elif _test_frame == 50:
		player._step_mounting(0.016)
		_ride_air_y0 = dragon.global_position.y
		player.manual_control_override = true
		player.override_ascend = true
		player.override_sprint = true
		player.override_move_input = Vector2(0.0, -1.0)
	elif _test_frame == 60:
		for _k in range(18):
			dragon.control_mounted(0.05, Vector2(0.0, -1.0), 0.0, 0.0, true, true, false, _k == 0)
		var climbed_y: float = dragon.global_position.y - _ride_air_y0
		if player.move_state == PlayerScript.MoveState.RIDING and dragon.is_airborne() and climbed_y > 1.8:
			_ride_smoke_ok = true
		player.override_ascend = false
		player.override_sprint = false
		player.override_move_input = Vector2.ZERO
		player.manual_control_override = false
		player.dismount_dragon()
	elif _test_frame >= 64:
		var any_alert := false
		for npc in npcs:
			if npc.state != NpcAIScript.State.PATROL:
				any_alert = true
				break
		var zf: Dictionary = ZFightAuditScript.run_audit(self)
		var zf_h: int = int(zf["h_hits"])
		var zf_v: int = int(zf["v_hits"])
		if zf_h > 0 or zf_v > 0:
			push_error("VILLAGE3D_ZFIGHT_FAIL h_hits=%d v_hits=%d" % [zf_h, zf_v])
			get_tree().quit(1)
			return
		var col_audit: Dictionary = CollisionAuditScript.run_audit(self, world_builder.settlement_layout)
		if int(col_audit["missing"]) > 0 or int(col_audit["windmill_blade_hit"]) == 0 or int(col_audit["watermill_wheel_hit"]) == 0:
			push_error("VILLAGE3D_COLLISION_FAIL missing=%d wm_hit=%d water_hit=%d" % [int(col_audit["missing"]), int(col_audit["windmill_blade_hit"]), int(col_audit["watermill_wheel_hit"])])
			get_tree().quit(1)
			return
		var anim_res: Dictionary = AnimAuditScript.run_static_clip_audit(player, dragon)
		var ledge_ik_err: float = AnimAuditScript.run_ik_ledge_check(player, rage_bridge)
		if not bool(anim_res["ok"]) or ledge_ik_err > 0.25 or not _swim_smoke_ok or not _swim_idle_head_ok or not _swim_bridge_ok or not _water_climb_ok or not _crate_climb_ok or not _crouch_ok or not _ride_smoke_ok or not _impact_smoke_ok:
			push_error("VILLAGE3D_ANIM_AUDIT_FAIL ok=%s errs=%s ik_err=%.3f swim=%s swim_head=%s swim_bridge=%s water_climb=%s crate_climb=%s crouch=%s ride=%s impact=%s" % [
				str(anim_res["ok"]), str(anim_res["errors"]), ledge_ik_err,
				str(_swim_smoke_ok), str(_swim_idle_head_ok), str(_swim_bridge_ok),
				str(_water_climb_ok), str(_crate_climb_ok), str(_crouch_ok),
				str(_ride_smoke_ok), str(_impact_smoke_ok)
			])
			get_tree().quit(1)
			return
		var p_anims: int = int(anim_res["p_clips"])
		var d_anims: int = int(anim_res["d_clips"])
		print("VILLAGE3D_ANIM_AUDIT_PASS clips=%d dragon_clips=%d rage3d_native=%d ledge_ik_err=%.3f max_elbow_x=%.3f max_hand_x=%.3f max_loop_err=%.3f swim_ok=%d swim_idle_head_ok=%d swim_bridge_ok=%d water_climb_ok=%d crate_climb_ok=%d crouch_ok=%d ride_ok=%d impact_ok=%d rear_arms_ok=%d" % [
			p_anims, d_anims, 1 if rage_bridge.is_native else 0, ledge_ik_err,
			float(anim_res["max_elbow_x"]), float(anim_res["max_hand_x"]), float(anim_res["max_loop_err"]),
			1 if _swim_smoke_ok else 0, 1 if _swim_idle_head_ok else 0, 1 if _swim_bridge_ok else 0,
			1 if _water_climb_ok else 0, 1 if _crate_climb_ok else 0, 1 if _crouch_ok else 0,
			1 if _ride_smoke_ok else 0, 1 if _impact_smoke_ok else 0,
			1 if bool(anim_res["rear_arms_ok"]) else 0,
		])
		if not is_finite(player.global_position.x) or world_builder.physics_props.is_empty() or not any_alert or p_anims < 24 or d_anims < 7 or not _drone_smoke_ok:
			push_error("VILLAGE3D_SMOKE_FAIL player=%s props=%d alert=%s p_anims=%d d_anims=%d drone_ok=%s" % [str(player.global_position), world_builder.physics_props.size(), str(any_alert), p_anims, d_anims, str(_drone_smoke_ok)])
			get_tree().quit(1)
			return
		var f_st: Dictionary = world_builder.foliage_system.get_stats() if world_builder.foliage_system != null else {}
		print("VILLAGE3D_FOLIAGE_SUMMARY grass=%d sedge=%d wheat=%d reeds=%d flowers=%d ferns=%d batches=%d" % [
			int(f_st.get("grass", 0)),
			int(f_st.get("sedge", 0)),
			int(f_st.get("wheat", 0)),
			int(f_st.get("reeds", 0)),
			int(f_st.get("flowers", 0)),
			int(f_st.get("ferns", 0)),
			int(f_st.get("batches", 0)),
		])
		print("VILLAGE3D_SMOKE_PASS props=%d npcs=%d stage=%d mood=%s p_anims=%d d_anims=%d drone_ok=%d zfight_h=%d zfight_v=%d rage3d=%s ledges=%d" % [
			world_builder.physics_props.size(),
			npcs.size(),
			dragon.stage,
			MOODS[_mood_idx],
			p_anims,
			d_anims,
			1 if _drone_smoke_ok else 0,
			zf_h,
			zf_v,
			rage_bridge.get_engine_info(),
			rage_bridge.get_ledge_count(),
		])
		get_tree().quit(0)


func _setup_capture_shots() -> void:
	_hud_layer.visible = false
	_capture_cam = Camera3D.new()
	_capture_cam.fov = 52.0
	_capture_cam.near = 0.1
	_capture_cam.far = 760.0
	add_child(_capture_cam)
	_capture_cam.current = true
	_capture_shots = [
		{
			"name": "village_poc_valley_overview.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-24.0, 106.0, 148.0),
			"target": Vector3(0.0, 4.0, -20.0),
		},
		{
			"name": "village_poc_church_hill_graveyard.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-34.0, 16.5, -82.0),
			"target": Vector3(-16.0, 11.5, -115.0),
		},
		{
			"name": "village_poc_west_farmstead.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-62.0, 14.0, 44.0),
			"target": Vector3(-98.0, 4.0, 20.0),
		},
		{
			"name": "village_poc_windmill_ridge.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(68.0, 15.5, 4.0),
			"target": Vector3(112.0, 14.5, -24.0),
		},
		{
			"name": "village_poc_kerkstraat_sightline.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-2.0, 3.4, -4.5),
			"target": Vector3(-9.0, 11.5, -105.0),
		},
		{
			"name": "village_poc_canal_lock_watermill.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(15.0, 10.5, 58.0),
			"target": Vector3(17.0, 2.0, 92.0),
		},
		{
			"name": "village_poc_square_hero.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(9.0, 3.7, 5.2),
			"target": Vector3(-2.6, 1.65, -1.2),
			"player_pos": Vector3(1.1, 0.0, 3.8),
			"player_yaw": -0.45,
			"dragon_pos": Vector3(-2.6, 0.0, 3.3),
			"dragon_yaw": 1.05,
			"pose_square_npcs": true,
		},
		{
			"name": "village_poc_player_pov_canal.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(8.5, 2.05, 7.2),
			"target": Vector3(20.5, 1.05, -3.5),
			"player_pos": Vector3(10.8, 0.0, 4.2),
		},
		{
			"name": "village_poc_player_pov_square.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(1.85, 1.80, 6.9),
			"target": Vector3(-2.1, 1.45, -1.2),
			"player_pos": Vector3(0.55, 0.0, 3.65),
			"player_yaw": -0.48,
			"dragon_pos": Vector3(-2.15, 0.0, 1.45),
			"dragon_yaw": 1.08,
			"pose_square_npcs": true,
		},
		{
			"name": "village_poc_sunset_dragon.png",
			"mood": "sunset",
			"stage": 2,
			"pos": Vector3(-1.2, 1.72, -31.2),
			"target": Vector3(-3.8, 0.92, -37.2),
			"player_pos": Vector3(-1.3, 0.0, -36.6),
			"player_yaw": -0.45,
			"dragon_pos": Vector3(-4.4, 0.0, -37.2),
			"dragon_yaw": 0.88,
		},
		{
			"name": "village_poc_dragon_stage1.png",
			"mood": "afternoon",
			"stage": 1,
			"pos": Vector3(-2.1, 0.98, -33.2),
			"target": Vector3(-3.4, 0.56, -36.8),
			"player_pos": Vector3(-2.3, 0.0, -36.6),
			"player_yaw": -0.45,
			"dragon_pos": Vector3(-4.0, 0.0, -36.8),
			"dragon_yaw": 0.58,
		},
		{
			"name": "village_poc_dragon_stage2.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-1.2, 1.65, -31.2),
			"target": Vector3(-3.8, 0.90, -37.2),
			"player_pos": Vector3(-1.3, 0.0, -36.6),
			"player_yaw": -0.45,
			"dragon_pos": Vector3(-4.4, 0.0, -37.2),
			"dragon_yaw": 0.88,
		},
		{
			"name": "village_poc_dragon_stage3.png",
			"mood": "afternoon",
			"stage": 3,
			"pos": Vector3(-0.6, 2.35, -28.6),
			"target": Vector3(-4.2, 1.42, -37.8),
			"player_pos": Vector3(-0.5, 0.0, -36.6),
			"player_yaw": -0.50,
			"dragon_pos": Vector3(-5.0, 0.0, -37.8),
			"dragon_yaw": 0.90,
		},
		{
			"name": "village_poc_dragon_stage4.png",
			"mood": "afternoon",
			"stage": 4,
			"pos": Vector3(-0.2, 3.25, -26.2),
			"target": Vector3(-4.5, 2.05, -38.8),
			"player_pos": Vector3(0.4, 0.0, -36.8),
			"player_yaw": -0.55,
			"dragon_pos": Vector3(-5.4, 0.0, -38.8),
			"dragon_yaw": 0.92,
		},
		{
			"name": "village_poc_player_house.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(19.8, 3.6, -11.5),
			"target": Vector3(26.5, 3.2, -18.5),
			"player_pos": Vector3(22.2, 0.25, -16.2),
		},
		{
			"name": "village_poc_tavern_guildhall.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-1.5, 4.4, 2.8),
			"target": Vector3(-13.8, 4.0, -5.2),
		},
		{
			"name": "village_poc_watermill_quay.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(15.6, 5.2, 14.5),
			"target": Vector3(15.5, 3.2, 29.0),
		},
		{
			"name": "village_poc_church_closeup.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-24.5, 11.2, -91.5),
			"target": Vector3(-16.0, 12.0, -116.5),
		},
		{
			"name": "village_poc_windmill_closeup.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(95.5, 14.5, -12.5),
			"target": Vector3(112.0, 14.8, -24.0),
		},
		{
			"name": "village_poc_farm_closeup.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-88.0, 5.8, 30.5),
			"target": Vector3(-98.0, 3.6, 16.5),
		},
		{
			"name": "village_poc_foliage_meadow.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(31.5, 2.5, 48.0),
			"target": Vector3(14.0, 2.0, 74.0),
		},
		{
			"name": "village_poc_foliage_farm_wheat.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-60.0, 3.2, 58.0),
			"target": Vector3(-92.0, 2.4, 38.0),
		},
	]
	_test_frame = 0


func _step_capture_mode() -> void:
	_test_frame += 1
	if _capture_idx >= _capture_shots.size():
		get_tree().quit(0)
		return
	var shot := _capture_shots[_capture_idx]
	if _test_frame == 2:
		# Hide floating 3D NPC speech barks during showcase screenshots so overlapping text never blocks characters!
		for npc in npcs:
			if is_instance_valid(npc) and npc.get("speech_label") != null:
				npc.speech_label.visible = false
		world_builder.set_time_mood(shot["mood"])
		dragon.set_stage(int(shot["stage"]))
		if shot.has("dragon_pos"):
			# Freeze autonomous follow/perch logic during showcase shots so all 4 stages frame cleanly!
			dragon.set_process(false)
			dragon.move_mode = dragon.MoveMode.GROUND
			var dpos: Vector3 = shot["dragon_pos"]
			var dgy: float = world_builder.sample_ground_y(dpos.x, dpos.z)
			dragon.global_position = Vector3(dpos.x, dgy, dpos.z)
			dragon.rotation = Vector3(0.0, float(shot.get("dragon_yaw", 0.55)), 0.0)
			dragon.force_update_transform()
			if dragon._anim_player != null and dragon._anim_player.has_animation("GroundIdle"):
				dragon._anim_player.play("GroundIdle")
				dragon._anim_player.seek(0.45, true)
		else:
			dragon.set_process(true)
		_capture_cam.global_position = shot["pos"]
		_capture_cam.look_at(shot["target"], Vector3.UP)
		if shot.has("player_pos"):
			var ppos: Vector3 = shot["player_pos"]
			var pgy: float = world_builder.sample_ground_y(ppos.x, ppos.z)
			player.global_position = Vector3(ppos.x, pgy, ppos.z)
			player.velocity = Vector3.ZERO
			if shot.has("player_yaw") and player.visual_root != null:
				player.visual_root.rotation.y = float(shot["player_yaw"])
			player.force_update_transform()
			var p_ap: AnimationPlayer = player.get_anim_player()
			if p_ap != null and p_ap.has_animation("Idle"):
				p_ap.play("Idle", 0.0)
				p_ap.seek(0.60, true)
		if bool(shot.get("pose_square_npcs", false)):
			# Place square NPCs cleanly spaced with zero overlap/clipping for showcase framing
			var npc_poses := {
				"Merchant": [Vector3(4.3, 0.0, 2.6), -1.15],
				"Townswoman": [Vector3(4.4, 0.0, -1.6), -1.85],
				"Watchman Pieter": [Vector3(-4.8, 0.0, -4.4), 0.65],
			}
			for npc in npcs:
				if is_instance_valid(npc) and npc_poses.has(npc.role_name):
					var entry: Array = npc_poses[npc.role_name]
					var npos: Vector3 = entry[0]
					var ngy: float = world_builder.sample_ground_y(npos.x, npos.z)
					npc.global_position = Vector3(npos.x, ngy, npos.z)
					npc.velocity = Vector3.ZERO
					if npc.get("visual_root") != null:
						npc.visual_root.rotation.y = float(entry[1])
					npc.force_update_transform()
	elif _test_frame == 11:
		for npc in npcs:
			if is_instance_valid(npc) and npc.get("speech_label") != null:
				npc.speech_label.visible = false
	elif _test_frame == 12:
		var out_dir := ProjectSettings.globalize_path("res://tools/audit_shots")
		DirAccess.make_dir_recursive_absolute(out_dir)
		var out_path := out_dir.path_join(shot["name"])
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			img.save_png(out_path)
			print("CAPTURED: " + out_path)
		_capture_idx += 1
		_test_frame = 0


func _setup_anim_capture_shots() -> void:
	_hud_layer.visible = false
	player.input_enabled = false
	player.set_physics_process(false)
	player.set_process(false)
	dragon.set_process(false)
	_capture_cam = Camera3D.new()
	_capture_cam.fov = 48.0
	_capture_cam.near = 0.08
	_capture_cam.far = 480.0
	add_child(_capture_cam)
	_capture_cam.current = true
	_capture_shots = [
		{"name": "anim_walk_rear.png", "kind": "pose", "clip": "Walk", "phase": 0.25, "pos": Vector3(-3.4, 0.1, 3.6), "yaw": PI, "cam_off": Vector3(0.0, 1.32, 2.35), "tgt_off": Vector3(0.0, 1.05, 0.0)},
		{"name": "anim_walk_side.png", "kind": "pose", "clip": "Walk", "phase": 0.25, "pos": Vector3(-0.5, 0.1, -3.6), "yaw": PI * 0.5, "cam_off": Vector3(0.0, 1.25, 2.75), "tgt_off": Vector3(0.0, 0.96, 0.0)},
		{"name": "anim_run_rear.png", "kind": "pose", "clip": "Run", "phase": 0.25, "pos": Vector3(-3.4, 0.1, 3.6), "yaw": PI, "cam_off": Vector3(0.0, 1.32, 2.35), "tgt_off": Vector3(0.0, 1.05, 0.0)},
		{"name": "anim_run_side.png", "kind": "pose", "clip": "Run", "phase": 0.25, "pos": Vector3(-0.5, 0.1, -3.6), "yaw": PI * 0.5, "cam_off": Vector3(0.0, 1.25, 2.85), "tgt_off": Vector3(0.0, 0.96, 0.0)},
		{"name": "anim_jump_takeoff.png", "kind": "pose", "clip": "JumpStart", "phase": 0.78, "pos": Vector3(2.8, 0.55, 2.2), "yaw": PI * 0.65, "cam_off": Vector3(0.45, 1.28, 2.70), "tgt_off": Vector3(0.0, 1.02, 0.0)},
		{"name": "anim_jump_fall.png", "kind": "pose", "clip": "JumpFall", "phase": 0.25, "pos": Vector3(2.8, 0.95, 2.2), "yaw": PI, "cam_off": Vector3(0.0, 1.30, 2.75), "tgt_off": Vector3(0.0, 1.05, 0.0)},
		{"name": "anim_crouch_idle.png", "kind": "pose", "clip": "CrouchIdle", "phase": 0.25, "pos": Vector3(-0.5, 0.1, -3.6), "yaw": PI * 0.65, "cam_off": Vector3(0.35, 1.08, 2.50), "tgt_off": Vector3(0.0, 0.76, 0.0)},
		{"name": "anim_crouch_run.png", "kind": "pose", "clip": "CrouchRun", "phase": 0.25, "pos": Vector3(-0.5, 0.1, -3.6), "yaw": PI * 0.5, "cam_off": Vector3(0.0, 1.08, 2.65), "tgt_off": Vector3(0.0, 0.76, 0.0)},
		{"name": "anim_swim_idle.png", "kind": "swim_idle"},
		{"name": "anim_swim_under_bridge.png", "kind": "swim_bridge"},
		{"name": "anim_climb_water_quay.png", "kind": "climb_quay"},
		{"name": "anim_climb_crate.png", "kind": "climb_crate"},
		{"name": "anim_dragon_ride_ground.png", "kind": "ride_ground"},
		{"name": "anim_dragon_ride_ground_pov.png", "kind": "ride_ground_pov"},
		{"name": "anim_dragon_ride_air.png", "kind": "ride_air"},
		{"name": "anim_dragon_ride_air_pov.png", "kind": "ride_air_pov"},
	]
	_test_frame = 0
	_capture_idx = 0


func _step_anim_capture_mode() -> void:
	_test_frame += 1
	if _capture_idx >= _capture_shots.size():
		get_tree().quit(0)
		return
	var shot: Dictionary = _capture_shots[_capture_idx]
	if _test_frame == 2:
		world_builder.set_time_mood("afternoon")
		var p_ap: AnimationPlayer = player.get_anim_player()
		var p_sk: Skeleton3D = player.get_skeleton()
		var zero_snap := PackedFloat32Array()
		zero_snap.resize(16)
		var kind := str(shot["kind"])
		if kind == "pose":
			dragon.visible = false
			player.global_position = shot["pos"]
			player.visual_root.rotation.y = float(shot["yaw"])
			player.visual_root.force_update_transform()
			var clip := str(shot["clip"])
			var dur: float = p_ap.get_animation(clip).length
			p_ap.play(clip, 0.0)
			p_ap.seek(dur * float(shot["phase"]), true)
			p_ap.advance(0.0)
			_capture_cam.global_position = (shot["pos"] as Vector3) + (shot["cam_off"] as Vector3)
			_capture_cam.look_at((shot["pos"] as Vector3) + (shot["tgt_off"] as Vector3), Vector3.UP)
		elif kind == "climb" or kind == "mantle":
			dragon.visible = false
			var lg: Dictionary = rage_bridge.find_best_ledge(Vector3(-24.0, 6.5, -95.8), Vector3(0.0, 0.0, -1.0), 0, 0.35, 2.55, 2.5)
			if bool(lg.get("found", false)):
				var grab: Vector3 = lg["grab"]
				var nrm: Vector3 = lg["normal"]
				player.global_position = grab + nrm * 0.36 - Vector3(0.0, 1.62 if kind == "climb" else 1.05, 0.0)
				player.visual_root.rotation.y = atan2(-nrm.x, -nrm.z)
				player.force_update_transform()
				player.visual_root.force_update_transform()
				var cl := "ClimbHang" if kind == "climb" else "MantleUp"
				p_ap.play(cl, 0.0)
				p_ap.seek(0.18 if kind == "climb" else 0.28, true)
				p_ap.advance(0.0)
				rage_bridge.apply_pose_layer(p_sk, zero_snap, {
					"active": true, "weight": 1.0 if kind == "climb" else 0.75,
					"hand_l": lg["hand_l"], "hand_r": lg["hand_r"], "normal": nrm,
				})
				_capture_cam.global_position = grab + nrm * 2.7 + Vector3(1.55, 0.35, 0.0)
				_capture_cam.look_at(grab - Vector3(0.0, 0.45, 0.0), Vector3.UP)
		elif kind == "swim_idle":
			dragon.visible = false
			player.global_position = Vector3(16.0, PlayerScript.WATERLINE_Y + PlayerScript.SWIM_IDLE_OFFSET, 11.5)
			player.visual_root.rotation.y = -PI * 0.35
			p_ap.play("SwimIdle", 0.0)
			p_ap.seek(0.35, true)
			p_ap.advance(0.0)
			world_builder.update_water_swimmer(player.global_position, Vector3.ZERO, true, 0.35)
			_capture_cam.global_position = Vector3(13.6, 0.75, 14.3)
			_capture_cam.look_at(Vector3(16.0, -0.45, 11.5), Vector3.UP)
		elif kind == "swim_bridge":
			dragon.visible = false
			player.global_position = Vector3(16.0, PlayerScript.WATERLINE_Y + PlayerScript.SWIM_FWD_OFFSET, 0.2)
			player.visual_root.rotation.y = PI
			p_ap.play("SwimForward", 0.0)
			p_ap.seek(0.24, true)
			p_ap.advance(0.0)
			world_builder.update_water_swimmer(player.global_position, Vector3(0.0, 0.0, -3.6), true, 0.0)
			_capture_cam.global_position = Vector3(15.6, 0.45, 6.2)
			_capture_cam.look_at(Vector3(16.0, -0.25, 0.0), Vector3.UP)
		elif kind == "climb_quay":
			dragon.visible = false
			var lgq: Dictionary = rage_bridge.find_best_ledge(Vector3(13.25, -1.94, 8.0), Vector3(-1.0, 0.0, 0.0), 2, -0.25, 2.65, 2.2)
			if bool(lgq.get("found", false)):
				var grabq: Vector3 = lgq["grab"]
				var nrmq: Vector3 = lgq["normal"]
				player.global_position = grabq + nrmq * 0.45 - Vector3(0.0, 1.32, 0.0)
				player.visual_root.rotation.y = atan2(-nrmq.x, -nrmq.z)
				player.force_update_transform()
				player.visual_root.force_update_transform()
				p_ap.play("MantleUp", 0.0)
				p_ap.seek(0.26, true)
				p_ap.advance(0.0)
				rage_bridge.apply_pose_layer(p_sk, zero_snap, {
					"active": true, "weight": 1.0,
					"hand_l": lgq["hand_l"], "hand_r": lgq["hand_r"], "normal": nrmq,
				})
				_capture_cam.global_position = grabq + Vector3(2.85, 1.15, 2.35)
				_capture_cam.look_at(grabq - Vector3(0.0, 0.28, 0.0), Vector3.UP)
		elif kind == "climb_crate":
			dragon.visible = false
			var crate_ref: RigidBody3D = null
			for p in world_builder.physics_props:
				if is_instance_valid(p) and str(p.get_meta("prop_kind", "")) == "crate" and p.global_position.x > 1.5 and p.global_position.x < 4.0:
					crate_ref = p
					break
			if crate_ref != null:
				var cp := crate_ref.global_position
				var top_y := cp.y + 0.74
				var grabc := Vector3(cp.x, top_y, cp.z + 0.37)
				player.global_position = Vector3(cp.x, cp.y, cp.z + 0.80)
				player.visual_root.rotation.y = PI
				player.force_update_transform()
				player.visual_root.force_update_transform()
				p_ap.play("MantleUp", 0.0)
				p_ap.seek(0.22, true)
				p_ap.advance(0.0)
				rage_bridge.apply_pose_layer(p_sk, zero_snap, {
					"active": true, "weight": 0.9,
					"hand_l": grabc + Vector3(-0.20, 0.0, 0.0), "hand_r": grabc + Vector3(0.20, 0.0, 0.0), "normal": Vector3.BACK,
				})
				_capture_cam.global_position = cp + Vector3(2.25, 1.45, 2.25)
				_capture_cam.look_at(cp + Vector3(0.0, 0.65, 0.15), Vector3.UP)
		elif kind == "ride_ground" or kind == "ride_air" or kind == "ride_ground_pov" or kind == "ride_air_pov":
			dragon.visible = true
			dragon.stage = 2
			dragon._cur_scale = float(DragonScript.STAGE_SCALES[2])
			dragon.scale = Vector3.ONE * dragon._cur_scale
			if kind == "ride_ground" or kind == "ride_ground_pov":
				dragon.global_position = Vector3(-1.5, 0.05, 3.0)
				dragon.rotation.y = 0.65 if kind == "ride_ground" else 0.0
				dragon.force_update_transform()
				dragon._play_anim("GroundRun" if kind == "ride_ground" else "GroundIdle", 0.0, 1.0, true)
				dragon._anim_player.seek(0.18, true)
				dragon._anim_player.advance(0.0)
				player.global_position = dragon.get_saddle_global_transform().origin
				player.visual_root.rotation.y = dragon.rotation.y
				p_ap.play("RideRun" if kind == "ride_ground" else "RideIdle", 0.0)
				p_ap.seek(0.18, true)
				p_ap.advance(0.0)
				if kind == "ride_ground":
					_capture_cam.global_position = dragon.global_position + Vector3(3.6, 1.85, 2.2)
					_capture_cam.look_at(dragon.global_position + Vector3(0.0, 0.95, 0.0), Vector3.UP)
				else:
					# True behind-the-dragon player-POV camera looking straight over rider & dragon neck!
					var back_dir: Vector3 = -dragon.global_transform.basis.z
					_capture_cam.global_position = dragon.global_position + back_dir * 3.15 + Vector3(0.0, 2.05, 0.0)
					_capture_cam.look_at(dragon.global_position + dragon.global_transform.basis.z * 0.45 + Vector3(0.0, 1.15, 0.0), Vector3.UP)
			else:
				dragon.global_position = Vector3(-1.5, 8.5, 2.0)
				dragon.rotation.y = 0.72 if kind == "ride_air" else 0.0
				dragon.force_update_transform()
				dragon._play_anim("FlyGlide", 0.0, 1.0, true)
				dragon._anim_player.seek(0.25, true)
				dragon._anim_player.advance(0.0)
				player.global_position = dragon.get_saddle_global_transform().origin
				player.visual_root.rotation.y = dragon.rotation.y
				p_ap.play("RideAir", 0.0)
				p_ap.seek(0.25, true)
				p_ap.advance(0.0)
				if kind == "ride_air":
					_capture_cam.global_position = dragon.global_position + Vector3(4.8, 1.4, 2.8)
					_capture_cam.look_at(dragon.global_position + Vector3(0.0, 0.85, 0.0), Vector3.UP)
				else:
					var back_dir_air: Vector3 = -dragon.global_transform.basis.z
					_capture_cam.global_position = dragon.global_position + back_dir_air * 3.85 + Vector3(0.0, 1.85, 0.0)
					_capture_cam.look_at(dragon.global_position + dragon.global_transform.basis.z * 0.65 + Vector3(0.0, 1.05, 0.0), Vector3.UP)
		elif kind == "windmill":
			dragon.visible = false
			var wp: Vector3 = world_builder.settlement_layout.windmill_sails_pivot.global_position
			_capture_cam.global_position = wp + Vector3(-11.0, -2.5, 11.5)
			_capture_cam.look_at(wp, Vector3.UP)
	elif _test_frame == 6:
		var out_dir := ProjectSettings.globalize_path("res://tools/audit_shots")
		DirAccess.make_dir_recursive_absolute(out_dir)
		var out_path := out_dir.path_join(shot["name"])
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			img.save_png(out_path)
			print("CAPTURED: " + out_path)
		_capture_idx += 1
		_test_frame = 0


func _run_meadow_bench() -> void:
	# Place player & dragon in the open meadow looking across the rolling Heverlee Valley hills
	var px := -48.0
	var pz := 58.0
	var py := float(world_builder.sample_ground_y(px, pz))
	player.global_position = Vector3(px, py + 0.05, pz)
	dragon.global_position = Vector3(px - 2.6, float(world_builder.sample_ground_y(px - 2.6, pz - 1.5)) + 0.05, pz - 1.5)
	var cam := Camera3D.new()
	cam.fov = 52.0
	cam.near = 0.1
	cam.far = 760.0
	cam.position = Vector3(px, py + 2.35, pz + 4.2)
	add_child(cam)
	cam.current = true
	cam.look_at(Vector3(px - 42.0, py + 2.8, pz - 92.0), Vector3.UP)
	if _hud_layer != null:
		_hud_layer.visible = false
	for _i in range(18):
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var frames := 30
	for _i in range(frames):
		await get_tree().process_frame
	var avg_ms := (float(Time.get_ticks_usec() - t0) / 1000.0) / float(frames)
	var fps := 1000.0 / maxf(avg_ms, 0.001)
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("VILLAGE_MEADOW_BENCH: avg_ms=%.2f fps=%.1f draw_calls=%d primitives=%d" % [avg_ms, fps, dc, prims])
	var img := get_viewport().get_texture().get_image()
	img.save_png("tools/audit_shots/village_meadow_lod_check.png")
	print("CAPTURED: tools/audit_shots/village_meadow_lod_check.png")
	get_tree().quit(0)
