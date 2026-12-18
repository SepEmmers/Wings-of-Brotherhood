extends Node3D

## Root director for the Full-3D Sint-Joris-Weert Proof of Concept (Real OSM + Flanders 1m LiDAR).
## Supports live playable sandbox, --smoke-village-poc headless test, and --capture-village-poc screenshots.

const AssetLoaderScript := preload("res://scripts/village3d/Village3DAssetLoader.gd")
const WorldBuilderScript := preload("res://scripts/village3d/Village3DSJWBuilder.gd")
const PlayerScript := preload("res://scripts/village3d/Village3DPlayer.gd")
const DragonScript := preload("res://scripts/village3d/Village3DDragon.gd")
const NpcAIScript := preload("res://scripts/village3d/Village3DNpcAI.gd")

const MOODS := ["afternoon", "sunset", "night"]
const MOOD_LABELS := {"afternoon": "Golden Afternoon", "sunset": "Amber Sunset", "night": "Lantern Night"}

var asset_loader
var world_builder
var player
var dragon
var npcs: Array = []
var watchmen: Array = []

var _mood_idx: int = 0
var _hud_elev_timer: float = 0.0
var _smoke_mode: bool = false
var _smoke_start_pos: Vector3 = Vector3.ZERO
var _capture_mode: bool = false
var _test_frame: int = 0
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
		DisplayServer.window_set_title("Wings of the Brotherhood — Sint-Joris-Weert 3D (Real OSM + LiDAR)")

	asset_loader = AssetLoaderScript.new()
	world_builder = WorldBuilderScript.new()
	world_builder.build(self, asset_loader)

	player = PlayerScript.new()
	player.world_builder_ref = world_builder
	player.setup(asset_loader, world_builder.get_player_spawn())
	add_child(player)
	player.disturbance_created.connect(_on_disturbance_created)
	player.prop_grab_changed.connect(_on_prop_grab_changed)

	dragon = DragonScript.new()
	dragon.world_builder_ref = world_builder
	dragon.setup(asset_loader, player)
	add_child(dragon)
	dragon.stage_changed.connect(_on_dragon_stage_changed)
	dragon.dragon_flame_fired.connect(_on_dragon_flame_fired)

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
	var specs: Array = world_builder.get_npc_routes()
	for s in specs:
		var npc := NpcAIScript.new()
		var typed_route: Array[Vector3] = []
		for pt in s["route"]:
			typed_route.append(pt as Vector3)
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
	ctrl_lbl.text = "WASD Move • Shift Sprint • Space Jump • C Roll • E Grab/Throw • F Rope • R Dragon Fire • X Size • V Soar/Land • G/H Greet/Taunt • T Mood • F3 HUD • ESC Menu"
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
	title.text = "Sint-Joris-Weert 3D — Menu"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.56))
	pv.add_child(title)

	var btn_resume := Button.new()
	btn_resume.text = "Resume Play"
	btn_resume.pressed.connect(_toggle_pause)
	pv.add_child(btn_resume)

	var btn_mood := Button.new()
	btn_mood.text = "Cycle Time of Day [T]"
	btn_mood.pressed.connect(_cycle_lighting_mood)
	pv.add_child(btn_mood)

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
	var st: Dictionary = world_builder.get_stats()
	var asl_m: float = world_builder.get_asl_elevation(player.global_position.x, player.global_position.z) if player != null else float(st.get("min_elev_m", 0.0))
	var bldgs := int(st.get("buildings_count", 0))
	var roads_tot := int(st.get("stone_roads_count", 0)) + int(st.get("dirt_roads_count", 0))
	var trees := int(st.get("trees_count", 0))
	_badge_label.text = "Sint-Joris-Weert (Real OSM + 1m LiDAR)  |  %s  |  %s\nElev: %.1fm ASL  •  %d Buildings  •  %d Roads  •  %d Trees" % [
		mood_str, dragon.get_stage_label(), asl_m, bldgs, roads_tot, trees,
	]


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
			if ke.physical_keycode == KEY_T:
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
	if not _pause_panel.visible:
		player.handle_input_event(event)


func _toggle_pause() -> void:
	_pause_panel.visible = not _pause_panel.visible
	player.input_enabled = not _pause_panel.visible
	if _pause_panel.visible:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_reticle.visible = false
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_reticle.visible = true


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
	_hud_elev_timer += delta
	if _hud_elev_timer >= 0.35:
		_hud_elev_timer = 0.0
		_refresh_badge()

	if _smoke_mode:
		_step_smoke_test(delta)
	elif _capture_mode:
		_step_capture_mode()


func _step_smoke_test(_delta: float) -> void:
	_test_frame += 1
	if _test_frame == 1:
		_smoke_start_pos = player.global_position
	elif _test_frame >= 5 and _test_frame <= 32:
		player.velocity.x = 4.5
		player.velocity.z = 0.0
	if _test_frame == 12:
		dragon.cycle_stage()
	elif _test_frame == 18:
		_cycle_lighting_mood()
	elif _test_frame == 24:
		dragon.fire_flame_breath()
	elif _test_frame == 30:
		_on_disturbance_created(player.global_position, "keg_blast", 1.0)
	elif _test_frame >= 45:
		var any_alert := false
		for npc in npcs:
			if npc.state != NpcAIScript.State.PATROL:
				any_alert = true
				break
		var p_anims: int = player._anim_player.get_animation_list().size() if player._anim_player != null else 0
		var d_anims: int = dragon._anim_player.get_animation_list().size() if dragon._anim_player != null else 0
		var ground_y: float = world_builder.sample_ground_height(player.global_position.x, player.global_position.z)
		var g_diff := absf(player.global_position.y - ground_y)
		var moved := Vector2(player.global_position.x - _smoke_start_pos.x, player.global_position.z - _smoke_start_pos.z).length()
		if not is_finite(player.global_position.x) or world_builder.physics_props.is_empty() or not any_alert or p_anims < 5 or d_anims < 3 or g_diff > 2.5 or moved < 0.35:
			push_error("VILLAGE3D_SMOKE_FAIL player=%s moved=%.2f ground_y=%.2f diff=%.2f props=%d alert=%s p_anims=%d d_anims=%d" % [str(player.global_position), moved, ground_y, g_diff, world_builder.physics_props.size(), str(any_alert), p_anims, d_anims])
			get_tree().quit(1)
			return
		var st: Dictionary = world_builder.get_stats()
		print("VILLAGE3D_SMOKE_PASS props=%d npcs=%d stage=%d mood=%s p_anims=%d d_anims=%d bldgs=%d glb_bldgs=%d trees=%d elev_span=%.1f g_diff=%.2f moved=%.2f" % [
			world_builder.physics_props.size(),
			npcs.size(),
			dragon.stage,
			MOODS[_mood_idx],
			p_anims,
			d_anims,
			int(st.get("buildings_count", 0)),
			int(st.get("glb_buildings_count", 0)),
			int(st.get("trees_count", 0)),
			float(st.get("elev_span_m", 0.0)),
			g_diff,
			moved,
		])
		get_tree().quit(0)


func _setup_capture_shots() -> void:
	_hud_layer.visible = false
	_capture_cam = Camera3D.new()
	_capture_cam.fov = 54.0
	_capture_cam.near = 0.15
	_capture_cam.far = 1800.0
	add_child(_capture_cam)
	_capture_cam.current = true
	var sp: Vector3 = world_builder.get_player_spawn()
	var cc: Vector3 = world_builder.get_church_center()
	var h := func(x: float, z: float, dy: float) -> Vector3:
		return Vector3(x, world_builder.sample_ground_height(x, z) + dy, z)
	_capture_shots = [
		{
			"name": "village_poc_sjw_church_hero.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": h.call(sp.x - 1.5, sp.z + 7.5, 4.2),
			"target": Vector3(cc.x + 2.0, cc.y + 8.5, cc.z + 3.0),
		},
		{
			"name": "village_poc_sjw_main_road_slope.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": h.call(48.0, 12.0, 11.0),
			"target": h.call(85.0, -75.0, 5.0),
		},
		{
			"name": "village_poc_sjw_dirt_woods.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": h.call(220.0, 120.0, 9.0),
			"target": h.call(305.0, 55.0, 3.5),
		},
		{
			"name": "village_poc_sjw_aerial_center.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(cc.x - 65.0, cc.y + 105.0, cc.z + 115.0),
			"target": Vector3(cc.x + 15.0, cc.y + 2.0, cc.z - 10.0),
		},
		{
			"name": "village_poc_sjw_aerial_wide.png",
			"mood": "afternoon",
			"stage": 2,
			"pos": Vector3(-180.0, 300.0, 340.0),
			"target": Vector3(45.0, 14.0, -30.0),
		},
		{
			"name": "village_poc_sjw_sunset.png",
			"mood": "sunset",
			"stage": 2,
			"pos": Vector3(cc.x - 28.0, cc.y + 26.0, cc.z + 52.0),
			"target": Vector3(cc.x + 2.0, cc.y + 8.0, cc.z + 2.0),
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
