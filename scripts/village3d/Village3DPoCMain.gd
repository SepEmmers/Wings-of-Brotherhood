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

const MOODS := ["afternoon", "sunset", "night"]
const MOOD_LABELS := {"afternoon": "Golden Afternoon", "sunset": "Amber Sunset", "night": "Lantern Night"}

var asset_loader
var world_builder
var player
var dragon
var drone_cam
var npcs: Array = []
var watchmen: Array = []

var _mood_idx: int = 0
var _smoke_mode: bool = false
var _capture_mode: bool = false
var _test_frame: int = 0
var _drone_smoke_ok: bool = false
var _capture_cam: Camera3D = null
var _capture_shots: Array[Dictionary] = []
var _capture_idx: int = 0

var _hud_layer: CanvasLayer
var _badge_label: Label
var _status_label: Label
var _controls_bar: PanelContainer
var _reticle: ColorRect
var _pause_panel: PanelContainer


func _ready() -> void:
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	_smoke_mode = all_args.has("--smoke-village-poc")
	_capture_mode = all_args.has("--capture-village-poc")

	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("Wings of the Brotherhood — 3D Village Proof of Concept")

	asset_loader = AssetLoaderScript.new()
	world_builder = WorldBuilderScript.new()
	world_builder.build(self, asset_loader)

	player = PlayerScript.new()
	player.setup(asset_loader, Vector3(-3.4, 0.15, 3.6))
	add_child(player)
	player.disturbance_created.connect(_on_disturbance_created)
	player.prop_grab_changed.connect(_on_prop_grab_changed)

	dragon = DragonScript.new()
	dragon.setup(asset_loader, player)
	add_child(dragon)
	dragon.stage_changed.connect(_on_dragon_stage_changed)
	dragon.dragon_flame_fired.connect(_on_dragon_flame_fired)

	drone_cam = DroneCamScript.new()
	add_child(drone_cam)
	drone_cam.teleport_player_requested.connect(_on_drone_teleport_player)
	drone_cam.hud_visibility_toggled.connect(_on_drone_hud_toggled)

	_spawn_npcs()

	player.world_props_ref = world_builder.physics_props
	player.npcs_ref = npcs
	dragon.props_ref = world_builder.physics_props
	dragon.npcs_ref = npcs

	_build_hud()
	_refresh_badge()

	if _capture_mode:
		_setup_capture_shots()
	elif not _smoke_mode and DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _spawn_npcs() -> void:
	var specs := [
		{
			"role": "Tavernkeeper",
			"watch": false,
			"tint": Color(0.48, 0.18, 0.20),
			"route": [Vector3(-6.2, 0.1, -6.5), Vector3(-2.5, 0.1, -4.5), Vector3(-6.5, 0.1, -3.5)],
		},
		{
			"role": "Blacksmith",
			"watch": false,
			"tint": Color(0.28, 0.22, 0.18),
			"route": [Vector3(-7.6, 0.1, 7.6), Vector3(-5.8, 0.1, 4.2), Vector3(-8.4, 0.1, 5.2)],
		},
		{
			"role": "Merchant",
			"watch": false,
			"tint": Color(0.22, 0.30, 0.44),
			"route": [Vector3(2.8, 0.1, -3.6), Vector3(-1.8, 0.1, 4.0), Vector3(3.4, 0.1, 2.2)],
		},
		{
			"role": "Townswoman",
			"watch": false,
			"tint": Color(0.45, 0.18, 0.23),
			"route": [Vector3(4.5, 0.1, -7.2), Vector3(2.0, 0.1, 0.8), Vector3(-2.6, 0.1, -1.8)],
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
			"route": [Vector3(-4.2, 0.1, -2.5), Vector3(4.2, 0.1, -2.5), Vector3(4.2, 0.1, 3.8), Vector3(-4.2, 0.1, 3.8)],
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
			"route": [Vector3(-2.0, 0.1, -14.0), Vector3(-2.0, 0.1, -29.0), Vector3(-2.0, 0.1, -42.5), Vector3(-2.0, 0.1, -24.0)],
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
	ctrl_lbl.text = "WASD Move • Shift Sprint • Space Jump • C Roll • E Grab • F Rope • R Flame • X Size • V Soar • T Mood • Tab Drone Cam • F6 Reload JSON • F4 HUD • ESC Menu"
	_controls_bar.add_child(ctrl_lbl)

	# Pause Overlay
	_pause_panel = PanelContainer.new()
	_pause_panel.anchors_preset = Control.PRESET_CENTER
	_pause_panel.offset_left = -190
	_pause_panel.offset_right = 190
	_pause_panel.offset_top = -150
	_pause_panel.offset_bottom = 150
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


func _exit_tree() -> void:
	if world_builder != null and world_builder.settlement_layout != null:
		world_builder.settlement_layout.world_builder = null
		world_builder.settlement_layout = null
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
				_status_label.text = "Reloaded %d buildings from village_poc_layout.json" % cnt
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


func _process(delta: float) -> void:
	world_builder.update_ambient_motion(Time.get_ticks_msec() * 0.001)
	if drone_cam != null and drone_cam.active and _status_label != null and not _smoke_mode and not _capture_mode:
		_status_label.text = drone_cam.get_hud_text()

	if _smoke_mode:
		_step_smoke_test(delta)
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
	elif _test_frame == 12:
		dragon.cycle_stage()
	elif _test_frame == 18:
		_cycle_lighting_mood()
	elif _test_frame == 24:
		dragon.fire_flame_breath()
	elif _test_frame == 30:
		_on_disturbance_created(Vector3(0.0, 0.2, 0.0), "keg_blast", 1.0)
	elif _test_frame >= 45:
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
		var p_anims: int = player._anim_player.get_animation_list().size() if player._anim_player != null else 0
		var d_anims: int = dragon._anim_player.get_animation_list().size() if dragon._anim_player != null else 0
		if not is_finite(player.global_position.x) or world_builder.physics_props.is_empty() or not any_alert or p_anims < 5 or d_anims < 3 or not _drone_smoke_ok:
			push_error("VILLAGE3D_SMOKE_FAIL player=%s props=%d alert=%s p_anims=%d d_anims=%d drone_ok=%s" % [str(player.global_position), world_builder.physics_props.size(), str(any_alert), p_anims, d_anims, str(_drone_smoke_ok)])
			get_tree().quit(1)
			return
		print("VILLAGE3D_SMOKE_PASS props=%d npcs=%d stage=%d mood=%s p_anims=%d d_anims=%d drone_ok=%d zfight_h=%d zfight_v=%d" % [
			world_builder.physics_props.size(),
			npcs.size(),
			dragon.stage,
			MOODS[_mood_idx],
			p_anims,
			d_anims,
			1 if _drone_smoke_ok else 0,
			zf_h,
			zf_v,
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
			"pos": Vector3(10.2, 3.8, 5.2),
			"target": Vector3(-4.5, 2.2, -5.0),
		},
		{
			"name": "village_poc_sunset_dragon.png",
			"mood": "sunset",
			"stage": 2,
			"pos": Vector3(-0.2, 2.05, 7.6),
			"target": Vector3(-4.2, 1.35, 3.2),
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
		world_builder.set_time_mood(shot["mood"])
		dragon.stage = int(shot["stage"])
		dragon._cur_scale = float(DragonScript.STAGE_SCALES[dragon.stage])
		dragon.scale = Vector3.ONE * dragon._cur_scale
		_capture_cam.global_position = shot["pos"]
		_capture_cam.look_at(shot["target"], Vector3.UP)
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
