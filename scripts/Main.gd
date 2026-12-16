extends Node2D

## Modular Scene Director for Wings of the Brotherhood (Book I — Opening Chapters & Book II+ Campaign).
## Owns the persistent PixelAssets cache, World Lighting (CanvasModulate), PlayerBoy, Camera2D,
## GameUI CanvasLayer, and swaps modular RegionBase scenes cleanly as the campaign expands.

const PixelAssetsScript := preload("res://scripts/PixelAssets.gd")
const PlayerBoyScript := preload("res://scripts/PlayerBoy.gd")
const GameUIScript := preload("res://scripts/GameUI.gd")
const PlaytestPresetsScript := preload("res://scripts/data/PlaytestPresets.gd")
const PortOfBrugesScript := preload("res://scripts/regions/PortOfBrugesRegion.gd")
const WillemHouseScript := preload("res://scripts/regions/WillemHouseRegion.gd")
const SanctuaryScript := preload("res://scripts/regions/SanctuaryRegion.gd")
const VirelaiFlightScript := preload("res://scripts/regions/VirelaiFlightRegion.gd")
const FrontierWildsScript := preload("res://scripts/regions/FrontierWildsRegion.gd")
const WatchtowerHearthScript := preload("res://scripts/regions/WatchtowerHearthRegion.gd")
const BrugesCityScript := preload("res://scripts/regions/BrugesCityRegion.gd")
const BrugesOutskirtsScript := preload("res://scripts/regions/BrugesOutskirtsRegion.gd")
const BrabantFensScript := preload("res://scripts/regions/BrabantFensRegion.gd")
const LouvainCityScript := preload("res://scripts/regions/LouvainCityRegion.gd")
const LouvainCatacombsScript := preload("res://scripts/regions/LouvainCatacombsRegion.gd")
const OldHeverleeScript := preload("res://scripts/regions/OldHeverleeRegion.gd")
const OldHeverleeShrineScript := preload("res://scripts/regions/OldHeverleeShrineRegion.gd")
const AnnaSanctuaryCh1Script := preload("res://scripts/regions/AnnaSanctuaryCh1Region.gd")
const VirelaiConvoyRaidScript := preload("res://scripts/regions/VirelaiConvoyRaidRegion.gd")
const CustomDungeonScript := preload("res://scripts/regions/CustomDungeonRegion.gd")
const RageProvingGroundsScript := preload("res://scripts/regions/RageProvingGroundsRegion.gd")
const MeuseCrossroadsScript := preload("res://scripts/regions/MeuseCrossroadsRegion.gd")
const GhentCityScript := preload("res://scripts/regions/GhentCityRegion.gd")
const GhentInteriorsScript := preload("res://scripts/regions/GhentInteriorsRegion.gd")
const SmokeRunnerScript := preload("res://scripts/tools/HeadlessSmokeRunner.gd")
const VisualAuditRunnerScript := preload("res://scripts/tools/VisualAuditRunner.gd")
const CanalAuditRunnerScript := preload("res://scripts/tools/CanalNetworkAudit.gd")
const WorldAuditRunnerScript := preload("res://scripts/tools/GameplayWorldAudit.gd")
const HatchlingCompanionScript := preload("res://scripts/companions/HatchlingCompanion.gd")
const WorldAtlasDataScript := preload("res://scripts/world/WorldAtlasData.gd")
const HD2DWorldHostScript := preload("res://scripts/hd2d/HD2DWorldHost.gd")
const WorldStreamManagerScript := preload("res://scripts/world/WorldStreamManager.gd")
const BootLoadingOverlayScript := preload("res://scripts/ui/BootLoadingOverlay.gd")

var assets
var current_region_id: String = "bruges"
var world_modulate: CanvasModulate
var world_root: Node2D
var active_region: Node2D
var isolated_region: Node2D = null
var hd2d_world_host = null
var world_stream_manager = null
var player: CharacterBody2D
var companion: Node2D
var camera: Camera2D
var ui: CanvasLayer

var _current_ambience_key: String = ""
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _smoke_runner = null
var _visual_audit = null
var _canal_audit = null
var _world_audit = null
var _default_cam_zoom: Vector2 = Vector2(1.5, 1.5)
var _boot_ready: bool = false
var _boot_overlay: CanvasLayer = null


func _apply_window_branding() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_title("Wings of the Brotherhood")
	var icon_img: Image = null
	var abs_icon := ProjectSettings.globalize_path("res://assets/branding/app_icon.png")
	if FileAccess.file_exists(abs_icon):
		icon_img = Image.load_from_file(abs_icon)
	if (icon_img == null or icon_img.is_empty()) and ResourceLoader.exists("res://assets/branding/app_icon.png"):
		var tex := load("res://assets/branding/app_icon.png") as Texture2D
		if tex != null:
			icon_img = tex.get_image()
	if icon_img != null and not icon_img.is_empty():
		DisplayServer.set_icon(icon_img)


func _build_core_world_and_ui() -> void:
	var app_theme := Theme.new()
	app_theme.default_font = assets.get_ui_font()
	get_tree().root.theme = app_theme

	world_modulate = CanvasModulate.new()
	world_modulate.color = Color(0.84, 0.76, 0.88)
	add_child(world_modulate)

	world_root = Node2D.new()
	world_root.y_sort_enabled = true
	world_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(world_root)

	player = PlayerBoyScript.new()
	player.set_assets(assets)
	player.visible = false
	player.can_move = false
	player.rope_cast_hit.connect(_on_player_rope_cast_hit)
	player.knife_slash.connect(_on_player_knife_slash)
	world_root.add_child(player)

	camera = Camera2D.new()
	camera.zoom = Vector2(1.5, 1.5)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)

	ui = GameUIScript.new()
	add_child(ui)
	ui.setup_ui(assets)
	ui.start_game_requested.connect(_on_start_game_requested)
	ui.playtest_jump_requested.connect(_playtest_jump_to)
	ui.lighting_mode_changed.connect(_on_lighting_mode_changed)
	ui.replay_requested.connect(_on_replay_requested)
	ui.quit_requested.connect(_on_quit_requested)
	ui.modal_state_changed.connect(_sync_player_can_move)
	ui.companion_eat_requested.connect(_on_companion_eat_requested)
	ui.fast_travel_requested.connect(_on_fast_travel_requested)

	companion = HatchlingCompanionScript.new()
	companion.setup(assets, player, ui, null)
	companion.visible = false
	companion.command_triggered.connect(_on_companion_command_triggered)
	world_root.add_child(companion)


func _build_hd2d_streaming() -> void:
	hd2d_world_host = HD2DWorldHostScript.new()
	hd2d_world_host.name = "HD2DWorldHost"
	add_child(hd2d_world_host)
	hd2d_world_host.setup(self, assets)

	world_stream_manager = WorldStreamManagerScript.new()
	world_stream_manager.name = "WorldStreamManager"
	add_child(world_stream_manager)
	world_stream_manager.setup(self, assets, hd2d_world_host, world_root)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_window_branding()
	var fast_sync := (
		DisplayServer.get_name() == "headless"
		or SmokeRunnerScript.should_run()
		or CanalAuditRunnerScript.should_run()
		or WorldAuditRunnerScript.should_run()
		or VisualAuditRunnerScript.should_run()
	)
	if fast_sync:
		assets = PixelAssetsScript.new()
		_build_core_world_and_ui()
		_build_hd2d_streaming()
		SoundManager.ensure_audio_loaded()
		SoundManager.start_ambience()
		load_region("bruges", {"title_bg": true})
		ui.show_title_screen()
		_sync_player_can_move()
		_boot_ready = true

		if SmokeRunnerScript.should_run():
			_smoke_runner = SmokeRunnerScript.new()
			_smoke_runner.start(self)
		elif CanalAuditRunnerScript.should_run():
			_canal_audit = CanalAuditRunnerScript.new()
			_canal_audit.start(self)
		elif WorldAuditRunnerScript.should_run():
			_world_audit = WorldAuditRunnerScript.new()
			_world_audit.start(self)
		elif VisualAuditRunnerScript.should_run():
			_visual_audit = VisualAuditRunnerScript.new()
			_visual_audit.start(self)
	else:
		_boot_overlay = BootLoadingOverlayScript.new()
		add_child(_boot_overlay)
		_boot_overlay.set_progress(0.05, "Unfurling Royal Cartography...")
		call_deferred("_run_staged_boot")


func _run_staged_boot() -> void:
	await get_tree().process_frame
	assets = PixelAssetsScript.new(true)
	assets.begin_chunked_texture_load()
	var tex_p := 0.0
	while tex_p < 1.0:
		tex_p = assets.step_chunked_texture_load(36)
		if is_instance_valid(_boot_overlay):
			_boot_overlay.set_progress(lerpf(0.06, 0.44, tex_p), "Illuminating Pixel Atlas...")
		await get_tree().process_frame

	SoundManager.begin_chunked_audio_load()
	var aud_p := 0.0
	while aud_p < 1.0:
		aud_p = SoundManager.step_chunked_audio_load(8)
		if is_instance_valid(_boot_overlay):
			_boot_overlay.set_progress(lerpf(0.44, 0.64, aud_p), "Tuning Flemish Harbors & Bells...")
		await get_tree().process_frame

	if is_instance_valid(_boot_overlay):
		_boot_overlay.set_progress(0.72, "Assembling Characters & HUD...")
	await get_tree().process_frame
	_build_core_world_and_ui()

	if is_instance_valid(_boot_overlay):
		_boot_overlay.set_progress(0.84, "Forging HD-2D Flanders Diorama...")
	await get_tree().process_frame
	_build_hd2d_streaming()

	if is_instance_valid(_boot_overlay):
		_boot_overlay.set_progress(0.94, "Awakening Port of Bruges...")
	await get_tree().process_frame
	SoundManager.start_ambience()
	load_region("bruges", {"title_bg": true})
	ui.show_title_screen()
	_sync_player_can_move()
	_boot_ready = true

	if is_instance_valid(_boot_overlay):
		_boot_overlay.set_progress(1.0, "Ready")
	await get_tree().create_timer(0.22).timeout
	if is_instance_valid(_boot_overlay):
		_boot_overlay.fade_out_and_free(0.55)
		_boot_overlay = null


func is_in_overworld_mode() -> bool:
	return world_stream_manager != null and world_stream_manager.is_overworld_active() and isolated_region == null


func load_region(region_id: String, opts: Dictionary = {}) -> void:
	var target_is_overworld: bool = WorldAtlasDataScript.is_overworld_region(region_id) and not bool(opts.get("force_isolated", false))

	# Clean up previous isolated region if any
	if isolated_region != null:
		if companion != null and companion.is_mounted():
			if GameState.post_leuven_flipped and current_region_id != "brabant_fens":
				companion.flight_helper.harvest_airlift_on_region_exit(isolated_region)
			companion.flight_helper.force_clear_mount(companion)
		if GameState.post_leuven_flipped and current_region_id != "brabant_fens" and isolated_region.get("sandbox_physics") != null:
			isolated_region.sandbox_physics.harvest_towed_loot_on_exit()
		isolated_region.set_process(false)
		isolated_region.exit_region()
		world_root.remove_child(isolated_region)
		isolated_region.queue_free()
		isolated_region = null
		active_region = null
	elif active_region != null and not target_is_overworld:
		# Entering a Tier-2 cutaway interior or Tier-3 instance from overworld: harvest towed/airlifted loot & dismount
		if companion != null and companion.is_mounted():
			if GameState.post_leuven_flipped and current_region_id != "brabant_fens":
				companion.flight_helper.harvest_airlift_on_region_exit(active_region)
			companion.flight_helper.force_clear_mount(companion)
		if GameState.post_leuven_flipped and current_region_id != "brabant_fens" and active_region.get("sandbox_physics") != null:
			active_region.sandbox_physics.harvest_towed_loot_on_exit()

	if player != null:
		player.set_cutscene_pose("")
		player.cutscene_hidden = false
		player.winch_dash_active = false
		player.hurt_flash_timer = 0.0
		player.dodge_timer = 0.0
		player.collision_layer = 1
		player.collision_mask = 1
		player.z_index = 10
	ui.set_cinematic_mode(false)
	camera.zoom = Vector2(1.5, 1.5)

	# --- TIER 1 OVERWORLD STREAMED ROUTER ---
	if target_is_overworld and world_stream_manager != null:
		var local_spawn: Vector2 = opts.get("spawn", Vector2.INF)
		if local_spawn == Vector2.INF and region_id == "bruges":
			var bmode: String = str(opts.get("mode", "free"))
			if bool(opts.get("title_bg", false)):
				local_spawn = Vector2(500.0, 210.0)
			elif bmode == "sailing":
				local_spawn = Vector2(150.0, 86.0)
			elif bmode == "docked":
				local_spawn = Vector2(150.0, 486.0)
		active_region = world_stream_manager.teleport_to_region(region_id, local_spawn, opts)
		current_region_id = region_id
		# Guard against double-offset when a region's enter_region() used set_player_local_pos() with local_spawn == Vector2.INF
		if local_spawn == Vector2.INF and player != null:
			var r_rect: Rect2 = WorldAtlasDataScript.get_region_rect(region_id)
			var w_off: Vector2 = r_rect.position
			if w_off != Vector2.ZERO and not r_rect.grow(320.0).has_point(player.position) and r_rect.grow(320.0).has_point(player.position - w_off):
				player.position -= w_off
				if camera != null:
					camera.position = player.position
				if hd2d_world_host != null:
					hd2d_world_host.snap_camera()
		if companion != null:
			companion.region = active_region
			companion.clear_hint_context()
			companion.step(0.0)
		if ui.map_panel != null and ui.map_panel.has_method("set_player_global_location"):
			ui.map_panel.set_player_global_location(player.position, current_region_id, _get_map_player_meta())
		else:
			ui.update_world_map_state(current_region_id, active_region.get_player_local_pos() if active_region != null else player.position)
		camera.reset_smoothing()
		_sync_ambience_and_lighting(true)
		_sync_player_can_move()
		return

	# --- TIER 2 CUTAWAY INTERIORS & TIER 3 SCRIPTED INSTANCES (Overworld paused warm in RAM) ---
	if world_stream_manager != null:
		world_stream_manager.set_overworld_active(false)

	match region_id:
		"bruges":
			active_region = PortOfBrugesScript.new()
		"house":
			active_region = WillemHouseScript.new()
		"sanctuary":
			active_region = SanctuaryScript.new()
		"flight":
			active_region = VirelaiFlightScript.new()
		"wilds":
			active_region = FrontierWildsScript.new()
		"hearth":
			active_region = WatchtowerHearthScript.new()
		"bruges_city":
			active_region = BrugesCityScript.new()
		"outskirts":
			active_region = BrugesOutskirtsScript.new()
		"brabant_fens":
			active_region = BrabantFensScript.new()
		"louvain":
			active_region = LouvainCityScript.new()
		"louvain_catacombs":
			active_region = LouvainCatacombsScript.new()
		"old_heverlee":
			active_region = OldHeverleeScript.new()
		"old_heverlee_shrine":
			active_region = OldHeverleeShrineScript.new()
		"anna_ch1_sanctuary":
			active_region = AnnaSanctuaryCh1Script.new()
		"anna_ch1_raid":
			active_region = VirelaiConvoyRaidScript.new()
		"custom_dungeon":
			active_region = CustomDungeonScript.new()
		"rage_proving_grounds":
			active_region = RageProvingGroundsScript.new()
		"meuse_crossroads":
			active_region = MeuseCrossroadsScript.new()
		"ghent_city":
			active_region = GhentCityScript.new()
		"ghent_interiors":
			active_region = GhentInteriorsScript.new()
		_:
			push_warning("Unknown region_id '%s', defaulting to Port of Bruges." % region_id)
			active_region = PortOfBrugesScript.new()

	isolated_region = active_region
	active_region.initialize_region(self, assets, player, ui)
	world_root.add_child(active_region)
	world_root.move_child(active_region, 0)
	current_region_id = region_id
	active_region.portal_cooldown = 0.85
	active_region.enter_region(opts)
	active_region.init_sandbox_systems(region_id)
	if companion != null:
		companion.region = active_region
		companion.clear_hint_context()
		companion.step(0.0)
	if ui.map_panel != null and ui.map_panel.has_method("set_player_global_location"):
		ui.map_panel.set_player_global_location(player.position, current_region_id, _get_map_player_meta())
	else:
		ui.update_world_map_state(current_region_id, player.position)
	camera.reset_smoothing()

	_sync_ambience_and_lighting(true)
	_sync_player_can_move()


func trigger_camera_shake(strength: float, duration: float = 0.25) -> void:
	if not GameState.screen_shake_enabled:
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_timer = maxf(_shake_timer, duration)


func _process(delta: float) -> void:
	if not _boot_ready:
		return
	assets.time_elapsed += delta
	ui.process_ui(delta)
	if DisplayServer.get_name() != "headless" and ui.is_blocking_gameplay() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sync_player_can_move()

	if _smoke_runner != null and _smoke_runner.active:
		_smoke_runner.step(delta)
	elif _canal_audit != null and _canal_audit.active:
		_canal_audit.step(delta)
	elif _world_audit != null and _world_audit.active:
		_world_audit.step(delta)
	elif _visual_audit != null and _visual_audit.active:
		_visual_audit.step(delta)

	if not GameState.screen_shake_enabled and _shake_timer > 0.0:
		_shake_timer = 0.0
		_shake_strength = 0.0
		camera.offset = Vector2.ZERO
	elif _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		camera.offset = Vector2(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength)
		)
		if _shake_timer <= 0.0:
			_shake_strength = 0.0
			camera.offset = Vector2.ZERO

	if is_in_overworld_mode():
		if not ui.is_blocking_gameplay() and GameState.world_clock != null and active_region != null:
			GameState.world_clock.step(delta, active_region)
		world_stream_manager.step(delta)
		if companion != null:
			if ui.is_title_visible():
				companion.visible = false
			else:
				companion.region = active_region
				companion.step(delta)
		if hd2d_world_host != null:
			hd2d_world_host.step(delta, active_region, world_stream_manager.mounted_regions)
		if ui.map_panel != null and ui.map_panel.visible:
			if ui.map_panel.has_method("set_player_global_location"):
				ui.map_panel.set_player_global_location(player.position, current_region_id, _get_map_player_meta())
			elif active_region != null:
				ui.update_world_map_state(current_region_id, active_region.get_player_local_pos())
		_sync_ambience_and_lighting(false, delta)
	elif active_region != null:
		var stepped_reg: Node2D = active_region
		if not ui.is_blocking_gameplay() and GameState.world_clock != null:
			GameState.world_clock.step(delta, active_region)
		if active_region.uses_standard_player_movement():
			active_region.step_sandbox_systems(delta)
		active_region.step_region(delta)
		if is_in_overworld_mode() or active_region != stepped_reg or active_region == null:
			if is_in_overworld_mode() and hd2d_world_host != null:
				hd2d_world_host.step(delta, active_region, world_stream_manager.mounted_regions)
				_sync_ambience_and_lighting(true)
			return
		if active_region.uses_standard_player_movement():
			active_region.sync_npc_colliders()
			SoundManager.current_surface = active_region.get_surface_at(player.position)
			active_region.update_nearest_interactable(player.position)
			active_region.step_walk_portals(delta)
		if companion != null:
			if ui.is_title_visible():
				companion.visible = false
			else:
				companion.step(delta)
		if ui.map_panel != null and ui.map_panel.visible:
			if ui.map_panel.has_method("set_player_global_location"):
				ui.map_panel.set_player_global_location(player.position, current_region_id, _get_map_player_meta())
			else:
				ui.update_world_map_state(current_region_id, player.position)
		active_region.update_region_lights(assets.time_elapsed)
		_sync_ambience_and_lighting(false, delta)

	var target_zoom: Vector2 = active_region.get_default_camera_zoom() if (active_region != null and active_region.has_method("get_default_camera_zoom")) else _default_cam_zoom
	if ui.is_item_banner_visible():
		target_zoom = Vector2(2.15, 2.15)
		if player != null and active_region != null and active_region.uses_standard_player_movement():
			camera.position = camera.position.lerp(player.position + Vector2(0, -10), minf(1.0, delta * 6.0))
	elif ui.dialogue_active and not ui.cutscene_active and current_region_id != "flight" and current_region_id != "anna_ch1_raid":
		target_zoom = Vector2(2.05, 2.05)
		var anna_pos_v: Variant = active_region.get("anna_pos") if active_region != null else null
		var std_move: bool = active_region != null and active_region.uses_standard_player_movement()
		if active_region != null and (std_move or anna_pos_v is Vector2):
			var focus_origin: Vector2 = player.position if std_move else Vector2(anna_pos_v)
			var focus_pos: Vector2 = focus_origin
			var ipos_v: Variant = active_region.get("roadblock_speaker_pos")
			if not (ipos_v is Vector2 and ipos_v.is_finite()):
				ipos_v = active_region.get("last_interacted_pos")
			if ipos_v is Vector2 and ipos_v.is_finite() and ipos_v.distance_to(focus_origin) <= 190.0:
				focus_pos = focus_origin.lerp(ipos_v, 0.45) + Vector2(0, 14)
				assets.active_dialogue_speaker_pos = ipos_v
				assets.active_dialogue_player_pos = focus_origin
			else:
				focus_pos = focus_origin + Vector2(0, 14)
				assets.active_dialogue_speaker_pos = Vector2.INF
			camera.position = camera.position.lerp(focus_pos, minf(1.0, delta * 5.2))
	else:
		assets.active_dialogue_speaker_pos = Vector2.INF
		if active_region != null and active_region.has_method("clear_dialogue_focus"):
			active_region.clear_dialogue_focus()
	camera.zoom = camera.zoom.lerp(target_zoom, minf(1.0, delta * 5.2))


func _unhandled_input(event: InputEvent) -> void:
	if not _boot_ready:
		return
	if ui.is_rebind_active():
		return

	if event.is_action_pressed("playtest_menu"):
		if ui.settings_panel != null and ui.settings_panel.visible:
			pass
		elif ui.playtest_panel.visible or not ui.is_title_visible() or (event is InputEventKey and event.physical_keycode == KEY_F1):
			if ui.pause_panel != null and ui.pause_panel.visible:
				ui.pause_panel.visible = false
			ui.toggle_playtest_menu()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_cancel"):
		if ui.settings_panel != null and ui.settings_panel.visible:
			ui.close_settings()
			get_viewport().set_input_as_handled()
			return
		if ui.playtest_panel.visible:
			ui.toggle_playtest_menu()
			get_viewport().set_input_as_handled()
			return
		if ui.campfire_panel != null and ui.campfire_panel.visible:
			ui.campfire_panel.close_panel()
			get_viewport().set_input_as_handled()
			return
		if ui.farm_panel != null and ui.farm_panel.visible:
			ui.farm_panel.close_panel()
			get_viewport().set_input_as_handled()
			return
		if ui.is_parchment_open():
			ui.dismiss_parchment_note()
			get_viewport().set_input_as_handled()
			return
		if ui.is_item_banner_visible():
			ui.item_acquire_banner.dismiss()
			get_viewport().set_input_as_handled()
			return
		if ui.map_panel != null and ui.map_panel.visible:
			ui.toggle_map()
			get_viewport().set_input_as_handled()
			return
		if ui.journal_panel != null and ui.journal_panel.visible:
			ui.toggle_journal()
			get_viewport().set_input_as_handled()
			return
		if ui.pause_panel != null and ui.pause_panel.visible:
			ui.toggle_pause_menu()
			get_viewport().set_input_as_handled()
			return
		if ui.is_title_visible():
			if ui.title_panel != null and ui.title_panel.is_name_entry_visible():
				SoundManager.play_ui_click()
				ui.title_panel.show_main_menu()
				get_viewport().set_input_as_handled()
			return
		if not ui.is_blocking_gameplay():
			ui.toggle_pause_menu(_get_current_region_label())
			get_viewport().set_input_as_handled()
			return

	if ui.checkpoint_panel.visible:
		return

	if ui.is_item_banner_visible():
		if event.is_action_pressed("inventory_screen"):
			ui.item_acquire_banner.open_in_bag()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("interact") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER]):
			ui.item_acquire_banner.dismiss()
			get_viewport().set_input_as_handled()
		return

	if ui.is_parchment_open():
		if event.is_action_pressed("interact") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER]):
			ui.dismiss_parchment_note()
			get_viewport().set_input_as_handled()
		return

	if ui.dialogue_active:
		if event is InputEventKey and event.pressed and not event.echo and ui.has_dialogue_choices():
			if event.keycode == KEY_1 and ui.select_dialogue_choice(0):
				get_viewport().set_input_as_handled()
				return
			if event.keycode == KEY_2 and ui.select_dialogue_choice(1):
				get_viewport().set_input_as_handled()
				return
			if event.keycode == KEY_3 and ui.select_dialogue_choice(2):
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed("interact"):
			ui.advance_dialogue()
			get_viewport().set_input_as_handled()
		return

	if ui.cutscene_active and not ui.playtest_panel.visible:
		var skip_key: bool = event.is_action_pressed("interact") or (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode in [KEY_SPACE, KEY_ENTER])
		if skip_key and ui.trigger_cutscene_skip():
			get_viewport().set_input_as_handled()
		return

	var menus_locked: bool = (
		ui.is_title_visible()
		or ui.knot_minigame.visible
		or (ui.butcher_minigame != null and ui.butcher_minigame.visible)
		or (ui.mason_minigame != null and ui.mason_minigame.visible)
		or (ui.farm_panel != null and ui.farm_panel.visible)
		or ui.playtest_panel.visible
		or (ui.settings_panel != null and ui.settings_panel.visible)
		or (ui.pause_panel != null and ui.pause_panel.visible)
	)
	if event.is_action_pressed("inventory_screen") and not menus_locked:
		ui.toggle_character_inventory()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("journal") and not menus_locked:
		ui.toggle_journal()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_map") and not menus_locked and not ui.dialogue_active:
		ui.toggle_map()
		get_viewport().set_input_as_handled()
		return

	if ui.is_blocking_gameplay():
		return

	if companion != null and companion.handle_input(event):
		get_viewport().set_input_as_handled()
		return

	if active_region != null:
		if event is InputEventKey and event.pressed and not event.echo:
			var pkc_m: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			if GameState.world_clock != null and bool(GameState.world_clock.enabled):
				if pkc_m == KEY_N:
					GameState.world_clock.advance_hours(3.0, active_region)
					SoundManager.play_chime()
					get_viewport().set_input_as_handled()
					return
				if pkc_m == KEY_B:
					GameState.world_clock.cycle_weather(active_region)
					SoundManager.play_blip(1.15)
					get_viewport().set_input_as_handled()
					return
			if pkc_m == KEY_T:
				var rb_w = active_region.get("rage_bridge")
				if rb_w != null and rb_w.whistle_nearest_horse():
					get_viewport().set_input_as_handled()
					return
		if event.is_action_pressed("rope_action") and active_region.has_method("is_rage_driving") and active_region.is_rage_driving():
			var rb_r = active_region.get("rage_bridge")
			if rb_r != null and rb_r.cast_mounted_rope():
				get_viewport().set_input_as_handled()
				return
		var click_kick := (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (event as InputEventMouseButton).pressed)
		if (event.is_action_pressed("knife_attack") or click_kick) and active_region.has_method("is_rage_driving") and active_region.is_rage_driving():
			var rb_k = active_region.get("rage_bridge")
			if rb_k != null:
				var kick_aim := Vector2.ZERO
				var yaw: float = float(player.camera_yaw_rad) if player != null else 0.0
				if click_kick and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					var st = active_region.get("hd2d_stage")
					if st != null and st.get("cam_3d") != null and st.get("_boy_spr") != null:
						var scr_p: Vector2 = (st.cam_3d as Camera3D).unproject_position((st._boy_spr as Sprite3D).global_position)
						var scr_d: Vector2 = get_viewport().get_mouse_position() - scr_p
						if scr_d.length_squared() > 16.0:
							kick_aim = scr_d.rotated(-yaw).normalized()
				if kick_aim.length_squared() <= 0.01:
					var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
					if mv.length_squared() > 0.01:
						kick_aim = (mv.rotated(-yaw) if absf(yaw) > 0.001 else mv).normalized()
				if rb_k.trigger_mounted_kick(kick_aim):
					get_viewport().set_input_as_handled()
					return

	if is_in_overworld_mode() and hd2d_world_host != null and hd2d_world_host.handle_input(event):
		get_viewport().set_input_as_handled()
		return

	if active_region != null and active_region.handle_region_input(event):
		get_viewport().set_input_as_handled()
		return

	if active_region != null and active_region.uses_standard_player_movement() and player != null and player.handle_tool_input(event):
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("interact") and active_region != null:
		if active_region.interact_with_nearest():
			get_viewport().set_input_as_handled()
			return
		# Silent proximity mount with [E] when no other interactable is nearby (no floating mount popup)
		if companion != null and companion.is_companion_enabled() and not companion.is_mounted() and GameState.active_companion_stage >= 3 and GameState.companion_posture != "sling":
			if not (active_region.has_method("is_rage_driving") and active_region.is_rage_driving()):
				if player != null and player.global_position.distance_to(companion.global_position) <= 84.0:
					if companion.toggle_mount():
						get_viewport().set_input_as_handled()
						return

	if event.is_action_pressed("cycle_knot"):
		GameState.cycle_knot()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("practice_knot"):
		ui.open_knot_minigame(GameState.equipped_knot)
		get_viewport().set_input_as_handled()


func _sync_player_can_move() -> void:
	if player == null:
		return
	var blocked: bool = ui.is_blocking_gameplay()
	var uses_foot: bool = active_region != null and active_region.uses_standard_player_movement()
	var driving: bool = active_region != null and active_region.has_method("is_rage_driving") and active_region.is_rage_driving()
	var dragon_mounted: bool = companion != null and companion.is_mounted()
	player.can_move = uses_foot and not blocked and not driving and not dragon_mounted
	player.allow_tools = uses_foot and not blocked and not driving and not dragon_mounted and (GameState.current_step > GameState.QuestStep.ON_THE_SHIP or GameState.ship_docked)
	if uses_foot and not blocked and not ui.cutscene_active and player.cutscene_pose == "boy_kneel.png":
		player.set_cutscene_pose("")


func _sync_ambience_and_lighting(immediate: bool, delta: float = 0.016) -> void:
	if active_region == null:
		return
	var want_amb: String = active_region.get_ambience_track()
	if want_amb != _current_ambience_key:
		var combat_swap := want_amb.ends_with("combat") or _current_ambience_key.ends_with("combat")
		_current_ambience_key = want_amb
		SoundManager.set_ambience(want_amb, 0.38 if combat_swap else 1.4)

	var target_tint: Color = active_region.get_lighting_tint()
	if ui.lighting_mode == "auto" and GameState.world_clock != null and bool(GameState.world_clock.enabled) and current_region_id in ["meuse_crossroads", "louvain", "bruges_city", "bruges", "outskirts", "sanctuary", "old_heverlee", "wilds", "ghent_city", "brabant_fens"]:
		var wc_prof: Dictionary = GameState.world_clock.get_environment_profile()
		target_tint = target_tint.lerp(Color(wc_prof["tint_2d"]), 0.78)
	match ui.lighting_mode:
		"dusk":
			target_tint = Color(0.84, 0.76, 0.88)
		"night":
			target_tint = Color(0.45, 0.48, 0.64)
		"dawn":
			target_tint = Color(0.66, 0.75, 0.86)

	if immediate:
		world_modulate.color = target_tint
	else:
		world_modulate.color = world_modulate.color.lerp(target_tint, minf(1.0, delta * 3.5))


func _on_player_rope_cast_hit(target_pos: Vector2, knot_id: String) -> void:
	if active_region != null:
		var loc_pos: Vector2 = active_region.to_local_2d(target_pos) if active_region.get("open_world_mounted") else target_pos
		active_region.on_rope_cast_hit(loc_pos, knot_id)
		if player != null and not player.winch_dash_active and not player.pulled_crate_active:
			active_region.sandbox_physics.on_rope_cast_hit(active_region, loc_pos, knot_id)


func _on_player_knife_slash(tip_pos: Vector2, dir: Vector2) -> void:
	if active_region != null:
		var loc_tip: Vector2 = active_region.to_local_2d(tip_pos) if active_region.get("open_world_mounted") else tip_pos
		active_region.on_knife_slash(loc_tip, dir)
		active_region.sandbox_physics.on_knife_slash(active_region, loc_tip, dir)
		active_region.organic_crime.on_knife_slash(active_region, loc_tip, dir)
		if active_region.get("rage_bridge") != null:
			active_region.rage_bridge.apply_knife_impulse(loc_tip, dir)


func _on_companion_command_triggered(action_kind: String, origin: Vector2, target_pos: Vector2, stage: int) -> void:
	if active_region != null:
		var ow: bool = bool(active_region.get("open_world_mounted"))
		var loc_o: Vector2 = active_region.to_local_2d(origin) if ow else origin
		var loc_t: Vector2 = active_region.to_local_2d(target_pos) if ow else target_pos
		active_region.sandbox_physics.on_dragon_command(active_region, action_kind, loc_o, loc_t, stage)
		if active_region.get("rage_bridge") != null and action_kind in ["ember_puff", "golden_flame", "resonance_lunge"]:
			active_region.rage_bridge.trigger_shockwave(loc_t, 96.0 + float(stage) * 18.0, 210.0 + float(stage) * 45.0, true)


func _on_lighting_mode_changed(_mode: String) -> void:
	_sync_ambience_and_lighting(true)


func _on_companion_eat_requested(fire_pos: Vector2, on_done: Callable) -> void:
	if companion != null and companion.has_method("play_eat_animation") and companion.is_companion_enabled():
		companion.play_eat_animation(fire_pos, on_done)
	elif on_done.is_valid():
		on_done.call()


func _on_start_game_requested(chosen_name: String) -> void:
	GameState.reset_prologue(chosen_name)
	ui.hide_all_overlays()
	load_region("bruges", {"mode": "sailing"})


func _on_fast_travel_requested(region_id: String) -> void:
	ui.hide_all_overlays()
	SoundManager.play_wing_beat()
	match region_id:
		"brabant_fens":
			load_region("brabant_fens", {"hatched_state": true, "spawn": Vector2(930, 680)})
		"louvain":
			load_region("louvain", {"hatched_state": true, "spawn": Vector2(226, 1040), "facing": Vector2.RIGHT})
		"old_heverlee":
			load_region("old_heverlee", {"hatched_state": true, "spawn": Vector2(1100, 128), "facing": Vector2.DOWN})
		"meuse_crossroads":
			load_region("meuse_crossroads", {"hatched_state": true, "spawn": Vector2(128, 752), "facing": Vector2.RIGHT})
		"ghent_city":
			load_region("ghent_city", {"hatched_state": true, "spawn": Vector2(2860.0, 1568.0), "facing": Vector2.DOWN})
		"bruges_city":
			load_region("bruges_city", {"skip_intro": true, "hatched_state": true})
		"bruges":
			load_region("bruges", {"mode": "free", "spawn": Vector2(720, 120), "hatched_state": true})
		"sanctuary":
			load_region("sanctuary", {"skip_intro": true, "preserve_step": true})
		"wilds":
			load_region("wilds", {"hatched_state": true})
		_:
			load_region(region_id, {"skip_intro": true, "hatched_state": true})


func _on_replay_requested() -> void:
	ui.hide_all_overlays()
	load_region("bruges", {"title_bg": true})
	ui.show_title_screen()
	_sync_player_can_move()

	if SmokeRunnerScript.should_run():
		_smoke_runner = SmokeRunnerScript.new()
		_smoke_runner.start(self)
	elif CanalAuditRunnerScript.should_run():
		_canal_audit = CanalAuditRunnerScript.new()
		_canal_audit.start(self)
	elif WorldAuditRunnerScript.should_run():
		_world_audit = WorldAuditRunnerScript.new()
		_world_audit.start(self)
	elif VisualAuditRunnerScript.should_run():
		_visual_audit = VisualAuditRunnerScript.new()
		_visual_audit.start(self)


func _on_quit_requested() -> void:
	GameState.apply_and_save_settings()
	get_tree().quit()


func _get_map_player_meta() -> Dictionary:
	var yaw := 0.0
	if is_in_overworld_mode() and hd2d_world_host != null and hd2d_world_host.has_method("get_camera_yaw_rad"):
		yaw = float(hd2d_world_host.get_camera_yaw_rad())
	elif active_region != null and active_region.get("hd2d_stage") != null:
		var st = active_region.get("hd2d_stage")
		var cy = st.get("_cam_yaw_cur")
		if cy != null:
			yaw = float(cy)
	var meta: Dictionary = {
		"facing": player.facing if player != null else Vector2.DOWN,
		"camera_yaw": yaw,
	}
	if active_region != null:
		if active_region.get("current_floor") != null:
			meta["floor"] = int(active_region.get("current_floor"))
		if active_region.get("current_wing_id") != null:
			meta["wing_id"] = str(active_region.get("current_wing_id"))
	return meta


func _get_current_region_label() -> String:
	match current_region_id:
		"bruges":
			return "Port of Bruges"
		"willem_house":
			return "Uncle Willem's Cottage"
		"outskirts":
			return "Bruges Outskirts"
		"sanctuary":
			return "Brotherhood Sanctuary"
		"frontier_wilds":
			return "Flemish Frontier Wilds"
		"watchtower_hearth":
			return "Coastal Watchtower"
		"bruges_city":
			return "Walled City of Bruges"
		"brabant_fens":
			return "Brabant Mill Farmstead" if GameState.post_leuven_flipped else "Brabant Reed-Fens"
		"louvain":
			return "Louvain (Dijle City)"
		"louvain_catacombs":
			return "Abbey Cathedral & Catacombs"
		"custom_dungeon":
			return "Custom Studio Dungeon"
		"rage_proving_grounds":
			return "RAGE Engine Proving Grounds"
		"meuse_crossroads":
			return "Meuse Toll-Bridge & Crossroads"
		"ghent_city":
			return "Grand Metropolis of Ghent"
		"ghent_interiors":
			return "Ghent — Notable Interior"
	return "Flanders"


func _playtest_jump_to(scene_id: String) -> void:
	var saved_name := GameState.player_name if not GameState.player_name.is_empty() else "Bram"
	GameState.reset_prologue(saved_name)
	ui.hide_all_overlays()
	SoundManager.play_chime()
	var target := PlaytestPresetsScript.apply_preset(scene_id)
	if target.has("standalone_scene"):
		get_tree().change_scene_to_file(str(target["standalone_scene"]))
		return
	if not target.is_empty():
		load_region(target["region"], target["params"])
