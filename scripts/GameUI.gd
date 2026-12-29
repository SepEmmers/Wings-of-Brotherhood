extends CanvasLayer

## Centralized medieval parchment UI coordinator owning HUD, Title Prompt, Letterbox/Fade,
## Checkpoint Screen, Knot Minigame bridge, and modular subpanels under scripts/ui/.

signal start_game_requested(player_name: String)
signal playtest_jump_requested(scene_id: String)
signal lighting_mode_changed(mode: String)
signal replay_requested
signal quit_requested
signal modal_state_changed
signal companion_eat_requested(fire_pos: Vector2, on_done: Callable)
signal fast_travel_requested(region_id: String)
signal debug_playthrough_toggled

const KnotMinigameScript := preload("res://scripts/KnotMinigame.gd")
const ButcherMinigameScript := preload("res://scripts/ui/ButcherMinigamePanel.gd")
const MasonCraneMinigameScript := preload("res://scripts/ui/MasonCraneMinigamePanel.gd")
const DialogueBoxScript := preload("res://scripts/ui/DialogueBox.gd")
const JournalModalScript := preload("res://scripts/ui/JournalModal.gd")
const ForestMapPanelScript := preload("res://scripts/ui/ForestMapPanel.gd")
const PlaytestMenuPanelScript := preload("res://scripts/ui/PlaytestMenuPanel.gd")
const TimeSkipPanelScript := preload("res://scripts/ui/TimeSkipPanel.gd")
const FailureScreenPanelScript := preload("res://scripts/ui/FailureScreenPanel.gd")
const BorderBannerPanelScript := preload("res://scripts/ui/BorderBannerPanel.gd")
const CampfirePanelScript := preload("res://scripts/ui/CampfirePanel.gd")
const TitleScreenPanelScript := preload("res://scripts/ui/TitleScreenPanel.gd")
const SettingsPanelScript := preload("res://scripts/ui/SettingsPanel.gd")
const PauseMenuPanelScript := preload("res://scripts/ui/PauseMenuPanel.gd")
const HudOverlayScript := preload("res://scripts/ui/HudOverlay.gd")
const DragonNamePanelScript := preload("res://scripts/ui/DragonNamePanel.gd")
const FarmBuildPanelScript := preload("res://scripts/ui/FarmBuildPanel.gd")

var assets
var lighting_mode: String = "auto"

var title_panel: Control
var name_panel: Control
var name_input: LineEdit
var settings_panel: Control
var pause_panel: Control
var hud_overlay: Control
var parchment_note_panel: Control
var item_acquire_banner: Control

var dialogue_panel: PanelContainer
var journal_panel: PanelContainer
var knot_minigame: Control
var butcher_minigame: Control
var mason_minigame: Control
var map_panel: PanelContainer
var playtest_panel: PanelContainer
var failure_panel: Control
var campfire_panel: PanelContainer
var dragon_name_panel: PanelContainer
var farm_panel: PanelContainer

var checkpoint_panel: ColorRect
var checkpoint_label: Label
var checkpoint_sub_label: Label
var checkpoint_continue_btn: Button
var pending_checkpoint_continue: Callable = Callable()

var time_skip_panel: ColorRect
var border_banner: Control

var letterbox_top: ColorRect
var letterbox_bot: ColorRect
var cutscene_skip_hint: Label
var fade_overlay: ColorRect

var cutscene_active: bool = false
var letterbox_target: float = 0.0
var letterbox_amount: float = 0.0
var fade_target: float = 0.0
var fade_alpha: float = 0.0
var skip_cutscene_cb: Callable

var dialogue_active: bool:
	get:
		return dialogue_panel != null and dialogue_panel.dialogue_active

var pending_knot_callback: Callable
var pending_knot_fail_callback: Callable
var pending_butcher_callback: Callable
var pending_butcher_cancel_callback: Callable
var pending_mason_callback: Callable
var pending_mason_cancel_callback: Callable
var _pending_ui_queue: Array[Dictionary] = []


func setup_ui(assets_ref) -> void:
	layer = 2
	assets = assets_ref
	_build_ui()
	GameState.state_updated.connect(func(): refresh_current_hud())
	GameState.knot_changed.connect(func(_id): refresh_current_hud())
	GameState.settings_changed.connect(_on_settings_changed)


func is_blocking_gameplay() -> bool:
	for p in [title_panel, settings_panel, pause_panel, journal_panel, map_panel, playtest_panel, knot_minigame, butcher_minigame, mason_minigame, campfire_panel, dragon_name_panel, farm_panel, parchment_note_panel, item_acquire_banner, checkpoint_panel, failure_panel]:
		if p != null and p.visible:
			return true
	return dialogue_active or cutscene_active


func is_title_visible() -> bool:
	return title_panel != null and title_panel.visible


func is_rebind_active() -> bool:
	return settings_panel != null and settings_panel.visible and settings_panel.is_rebind_active()


func process_ui(delta: float) -> void:
	if letterbox_top != null and letterbox_bot != null:
		letterbox_amount = move_toward(letterbox_amount, letterbox_target, delta * 3.2)
		var vp_sz := get_viewport().get_visible_rect().size
		var vp_w := vp_sz.x if vp_sz.x > 0.0 else 1280.0
		var vp_h := vp_sz.y if vp_sz.y > 0.0 else 720.0
		var bar_h := 68.0 * letterbox_amount
		letterbox_top.position = Vector2.ZERO
		letterbox_top.size = Vector2(vp_w, bar_h)
		letterbox_bot.position = Vector2(0.0, vp_h - bar_h)
		letterbox_bot.size = Vector2(vp_w, bar_h)
		letterbox_top.visible = bar_h > 0.5
		letterbox_bot.visible = bar_h > 0.5

	if fade_overlay != null:
		var fade_speed := 3.6 if (fade_target == 0.0 and fade_alpha <= 0.72) else 2.2
		fade_alpha = move_toward(fade_alpha, fade_target, delta * fade_speed)
		fade_overlay.color.a = fade_alpha
		fade_overlay.visible = fade_alpha > 0.01

	if time_skip_panel != null:
		time_skip_panel.process_stamp(delta)
	if border_banner != null:
		border_banner.step(delta)
	if dialogue_panel != null:
		dialogue_panel.process_typewriter(delta)
	if item_acquire_banner != null:
		item_acquire_banner.step_banner(delta)
	if hud_overlay != null:
		hud_overlay.step(delta)


func pulse_hud_icon(kind: String, duration: float = 2.6) -> void:
	if hud_overlay != null:
		hud_overlay.pulse_icon(kind, duration)


func show_title_screen(open_name_step: bool = false) -> void:
	hide_all_overlays()
	set_hud_visible(false)
	if title_panel != null:
		title_panel.visible = true
		if open_name_step:
			title_panel.show_name_entry()
		else:
			title_panel.show_main_menu()
	emit_signal("modal_state_changed")


func show_name_prompt() -> void:
	show_title_screen(false)


func open_settings(initial_tab: int = -1) -> void:
	if settings_panel != null:
		SoundManager.play_ui_click()
		settings_panel.open_settings(initial_tab)
		emit_signal("modal_state_changed")


func close_settings() -> void:
	if settings_panel != null and settings_panel.visible:
		settings_panel.close_settings()
		emit_signal("modal_state_changed")


func toggle_pause_menu(region_title: String = "") -> void:
	if pause_panel == null:
		return
	SoundManager.play_ui_click()
	if pause_panel.visible:
		pause_panel.visible = false
	else:
		pause_panel.open_pause(region_title)
	emit_signal("modal_state_changed")


func _on_settings_changed() -> void:
	if not GameState.hints_enabled and hud_overlay != null:
		hud_overlay.clear_pulses()
	if settings_panel != null:
		settings_panel.sync_from_state()
	if title_panel != null:
		title_panel.refresh_status()
	if journal_panel != null and journal_panel.visible:
		journal_panel.refresh()
	if hud_overlay != null:
		hud_overlay.sync_playtest_btn_visibility()
	if cutscene_skip_hint != null:
		cutscene_skip_hint.visible = cutscene_active and skip_cutscene_cb.is_valid() and GameState.control_prompts_enabled
	refresh_current_hud()


func hide_all_overlays() -> void:
	_pending_ui_queue.clear()
	if dialogue_panel != null:
		dialogue_panel.hide_box()
	if time_skip_panel != null:
		time_skip_panel.hide_stamp()
	if border_banner != null:
		border_banner.hide_banner()
	if settings_panel != null and settings_panel.has_method("close_settings"):
		settings_panel.close_settings()
	for node in [title_panel, settings_panel, pause_panel, journal_panel, map_panel, playtest_panel, knot_minigame, butcher_minigame, mason_minigame, campfire_panel, dragon_name_panel, farm_panel, parchment_note_panel, item_acquire_banner, checkpoint_panel, failure_panel, letterbox_top, letterbox_bot, fade_overlay, cutscene_skip_hint]:
		if node != null:
			node.visible = false
	pending_checkpoint_continue = Callable()
	cutscene_active = false
	letterbox_target = 0.0
	letterbox_amount = 0.0
	fade_target = 0.0
	fade_alpha = 0.0
	skip_cutscene_cb = Callable()
	pending_knot_callback = Callable()
	pending_knot_fail_callback = Callable()
	pending_butcher_callback = Callable()
	pending_mason_callback = Callable()
	pending_mason_cancel_callback = Callable()
	_pending_ui_queue.clear()


func update_world_map_state(region_id: String, player_pos: Vector2, params: Dictionary = {}) -> void:
	if map_panel == null:
		return
	if map_panel.has_method("set_player_global_location"):
		map_panel.set_player_global_location(player_pos, region_id, params)
	elif map_panel.has_method("set_player_location"):
		map_panel.set_player_location(region_id, player_pos)


func set_cinematic_mode(active: bool, on_skip: Callable = Callable()) -> void:
	cutscene_active = active
	letterbox_target = 1.0 if active else 0.0
	skip_cutscene_cb = on_skip if active else Callable()
	if cutscene_skip_hint != null:
		var interact_k := GameState.get_action_key_label("interact")
		cutscene_skip_hint.text = "[%s] Skip Cutscene" % interact_k
		cutscene_skip_hint.visible = active and on_skip.is_valid() and GameState.control_prompts_enabled
	if hud_overlay != null and not is_title_visible() and not checkpoint_panel.visible:
		set_hud_visible(not active)
	emit_signal("modal_state_changed")


func set_fade(alpha_val: float, immediate: bool = false) -> void:
	fade_target = clampf(alpha_val, 0.0, 1.0)
	if immediate:
		fade_alpha = fade_target
		if fade_overlay != null:
			fade_overlay.color.a = fade_alpha
			fade_overlay.visible = fade_alpha > 0.01


func play_border_transition(title_txt: String, sub_txt: String = "") -> void:
	set_fade(0.64, true)
	set_fade(0.0, false)
	if border_banner != null and title_txt != "":
		border_banner.show_banner(title_txt, sub_txt)


func trigger_cutscene_skip() -> bool:
	if cutscene_active and skip_cutscene_cb.is_valid():
		var cb := skip_cutscene_cb
		skip_cutscene_cb = Callable()
		if cutscene_skip_hint != null:
			cutscene_skip_hint.visible = false
		cb.call()
		return true
	return false


func set_hud_visible(show_hud: bool) -> void:
	if hud_overlay != null:
		hud_overlay.set_hud_visible(show_hud)


func set_flight_hud_mode(active: bool, mission_status: String = "") -> void:
	if hud_overlay != null:
		hud_overlay.set_flight_mode(active, mission_status)


func toggle_character_inventory() -> void:
	if map_panel != null and map_panel.visible:
		map_panel.visible = false
	SoundManager.play_journal()
	if journal_panel.visible and journal_panel.tab_idx == 0:
		journal_panel.visible = false
	else:
		journal_panel.tab_idx = 0
		journal_panel.visible = true
		journal_panel.refresh()
	emit_signal("modal_state_changed")


func toggle_journal() -> void:
	if map_panel != null and map_panel.visible:
		map_panel.visible = false
	SoundManager.play_journal()
	if journal_panel.visible:
		journal_panel.visible = false
	else:
		if journal_panel.tab_idx == 0:
			journal_panel.tab_idx = 1
		journal_panel.visible = true
		journal_panel.refresh()
	emit_signal("modal_state_changed")


func toggle_map() -> void:
	if map_panel == null:
		return
	if journal_panel.visible:
		journal_panel.visible = false
	map_panel.visible = not map_panel.visible
	SoundManager.play_map_open()
	if map_panel.visible:
		if map_panel.has_method("on_open"):
			map_panel.on_open()
		else:
			map_panel.refresh()
	emit_signal("modal_state_changed")


func toggle_playtest_menu() -> void:
	SoundManager.play_ui_click()
	playtest_panel.visible = not playtest_panel.visible
	if playtest_panel.visible:
		if playtest_panel.has_method("refresh"):
			playtest_panel.refresh(true)
		if playtest_panel.has_method("grab_initial_focus"):
			playtest_panel.grab_initial_focus()
	emit_signal("modal_state_changed")


func show_dialogue(lines: Array, on_done: Callable = Callable()) -> void:
	if lines.is_empty() or dialogue_panel == null:
		return
	if is_item_banner_visible() or is_parchment_open():
		_pending_ui_queue.append({"type": "dialogue", "lines": lines, "cb": on_done})
		return
	dialogue_panel.show_dialogue(lines, on_done)
	emit_signal("modal_state_changed")


func advance_dialogue() -> void:
	if dialogue_panel != null:
		dialogue_panel.advance()


func has_dialogue_choices() -> bool:
	return dialogue_panel != null and dialogue_panel.has_active_choices()


func select_dialogue_choice(idx: int) -> bool:
	return dialogue_panel != null and dialogue_panel.select_choice(idx)


func open_knot_minigame(knot_id: String, on_done: Callable = Callable(), on_fail: Callable = Callable()) -> void:
	pending_knot_callback = on_done
	pending_knot_fail_callback = on_fail
	knot_minigame.start_knot(knot_id)
	emit_signal("modal_state_changed")


func open_butcher_minigame(on_done: Callable = Callable(), on_cancel: Callable = Callable()) -> void:
	pending_butcher_callback = on_done
	pending_butcher_cancel_callback = on_cancel
	if butcher_minigame != null:
		butcher_minigame.start_butchering()
	emit_signal("modal_state_changed")


func open_mason_minigame(on_done: Callable = Callable(), on_cancel: Callable = Callable()) -> void:
	pending_mason_callback = on_done
	pending_mason_cancel_callback = on_cancel
	if mason_minigame != null:
		mason_minigame.start_crane_build()
	emit_signal("modal_state_changed")


func open_campfire_roost(region_id: String, fire_pos: Vector2, site_title: String = "Wayside Campfire", kestrel_ready: bool = false, kestrel_label: String = "Meet Kestrel Courier") -> void:
	if campfire_panel != null:
		campfire_panel.open_roost(region_id, fire_pos, site_title, kestrel_ready, kestrel_label)


func open_farm_ledger(tab_idx: int = 0) -> void:
	if farm_panel != null:
		farm_panel.open_ledger(tab_idx)


func trigger_companion_eat(fire_pos: Vector2, on_done: Callable = Callable()) -> void:
	emit_signal("companion_eat_requested", fire_pos, on_done)


func open_dragon_name_prompt(on_done: Callable = Callable()) -> void:
	if dragon_name_panel != null:
		dragon_name_panel.open_prompt(on_done)
		emit_signal("modal_state_changed")


func show_chapter_checkpoint(title_txt: String, body_txt: String = "", continue_label: String = "Continue Free Roam", on_continue: Callable = Callable()) -> void:
	set_hud_visible(false)
	checkpoint_label.text = title_txt
	checkpoint_sub_label.text = body_txt
	checkpoint_sub_label.visible = body_txt.strip_edges() != ""
	pending_checkpoint_continue = on_continue
	if checkpoint_continue_btn != null:
		checkpoint_continue_btn.text = continue_label
		checkpoint_continue_btn.custom_minimum_size.x = maxi(180, continue_label.length() * 8 + 36)
	checkpoint_panel.visible = true
	emit_signal("modal_state_changed")


func show_death_screen(cause_text: String, on_retry: Callable = Callable()) -> void:
	if dialogue_panel != null:
		dialogue_panel.hide_box()
	if failure_panel != null:
		SoundManager.play_hit()
		failure_panel.show_death(cause_text, on_retry)


func show_mission_failed_screen(reason_text: String, on_retry: Callable = Callable()) -> void:
	if dialogue_panel != null:
		dialogue_panel.hide_box()
	if failure_panel != null:
		SoundManager.play_alert_horn()
		failure_panel.show_mission_failed(reason_text, on_retry)


func refresh_current_hud() -> void:
	if journal_panel != null and journal_panel.visible:
		journal_panel.refresh()
	if hud_overlay != null:
		hud_overlay.refresh_current()


func refresh_hud(flight_mode: bool = false, flight_status: String = "") -> void:
	if journal_panel != null and journal_panel.visible:
		journal_panel.refresh()
	if hud_overlay != null:
		hud_overlay.refresh(flight_mode, flight_status)


func _build_ui() -> void:
	var seal_tex: Texture2D = assets.get_tex("ui_wax_seal.png")
	title_panel = TitleScreenPanelScript.new()
	title_panel.z_index = 60
	title_panel.setup_panel(assets)
	title_panel.start_game_requested.connect(func(nm: String): _emit_start(nm))
	title_panel.settings_requested.connect(func(): open_settings())
	title_panel.playtest_requested.connect(toggle_playtest_menu)
	title_panel.quit_requested.connect(func(): emit_signal("quit_requested"))
	add_child(title_panel)
	name_panel = title_panel
	name_input = title_panel.name_input

	hud_overlay = HudOverlayScript.new()
	hud_overlay.setup(assets)
	hud_overlay.bag_pressed.connect(func(): SoundManager.play_ui_click(); toggle_character_inventory())
	hud_overlay.menu_pressed.connect(func(): toggle_pause_menu())
	hud_overlay.playtest_pressed.connect(toggle_playtest_menu)
	add_child(hud_overlay)
	_build_cinematic_curtains()

	dialogue_panel = DialogueBoxScript.new()
	dialogue_panel.setup(assets)
	dialogue_panel.dialogue_completed.connect(_on_dialogue_panel_completed)
	add_child(dialogue_panel)

	journal_panel = JournalModalScript.new()
	journal_panel.setup(assets)
	journal_panel.close_requested.connect(_on_journal_panel_closed)
	journal_panel.visibility_changed.connect(_on_journal_visibility_changed)
	add_child(journal_panel)

	knot_minigame = KnotMinigameScript.new()
	knot_minigame.knot_completed.connect(_on_knot_minigame_completed)
	knot_minigame.knot_failed.connect(_on_knot_minigame_failed)
	knot_minigame.knot_cancelled.connect(_on_knot_minigame_cancelled)
	add_child(knot_minigame)

	butcher_minigame = ButcherMinigameScript.new()
	butcher_minigame.chop_completed.connect(_on_butcher_minigame_completed)
	butcher_minigame.chop_cancelled.connect(_on_butcher_minigame_cancelled)
	add_child(butcher_minigame)

	mason_minigame = MasonCraneMinigameScript.new()
	mason_minigame.setup(assets)
	mason_minigame.crane_completed.connect(_on_mason_minigame_completed)
	mason_minigame.crane_cancelled.connect(_on_mason_minigame_cancelled)
	add_child(mason_minigame)

	campfire_panel = CampfirePanelScript.new()
	campfire_panel.setup(assets, self)
	add_child(campfire_panel)

	farm_panel = FarmBuildPanelScript.new()
	farm_panel.setup(assets, self)
	add_child(farm_panel)

	dragon_name_panel = DragonNamePanelScript.new()
	dragon_name_panel.z_index = 68
	dragon_name_panel.setup(assets)
	dragon_name_panel.name_confirmed.connect(func(_nm: String): emit_signal("modal_state_changed"))
	add_child(dragon_name_panel)

	map_panel = ForestMapPanelScript.new()
	map_panel.setup(assets)
	map_panel.close_requested.connect(toggle_map)
	map_panel.travel_requested.connect(func(rid: String): emit_signal("fast_travel_requested", rid))
	add_child(map_panel)

	failure_panel = FailureScreenPanelScript.new()
	failure_panel.setup(assets, toggle_playtest_menu, func(): emit_signal("modal_state_changed"))
	add_child(failure_panel)

	playtest_panel = PlaytestMenuPanelScript.new()
	playtest_panel.z_index = 75
	playtest_panel.setup(assets)
	playtest_panel.jump_requested.connect(func(scene_id: String): emit_signal("playtest_jump_requested", scene_id))
	playtest_panel.lighting_mode_changed.connect(func(mode: String): lighting_mode = mode; emit_signal("lighting_mode_changed", mode))
	playtest_panel.debug_playthrough_requested.connect(func():
		toggle_playtest_menu()
		emit_signal("debug_playthrough_toggled")
	)
	playtest_panel.open_knot_requested.connect(func(knot_id: String): open_knot_minigame(knot_id))
	playtest_panel.title_requested.connect(func():
		if is_title_visible():
			if playtest_panel.visible:
				toggle_playtest_menu()
		else:
			playtest_panel.visible = false
			emit_signal("replay_requested")
	)
	playtest_panel.close_requested.connect(toggle_playtest_menu)
	add_child(playtest_panel)

	pause_panel = PauseMenuPanelScript.new()
	pause_panel.z_index = 72
	pause_panel.setup_panel(assets)
	pause_panel.resume_requested.connect(func(): toggle_pause_menu())
	pause_panel.settings_requested.connect(func(): open_settings())
	pause_panel.journal_requested.connect(func(): pause_panel.visible = false; toggle_journal())
	pause_panel.map_requested.connect(func(): pause_panel.visible = false; toggle_map())
	pause_panel.playtest_requested.connect(func(): pause_panel.visible = false; toggle_playtest_menu())
	pause_panel.title_requested.connect(func(): pause_panel.visible = false; emit_signal("replay_requested"))
	pause_panel.quit_requested.connect(func(): emit_signal("quit_requested"))
	add_child(pause_panel)

	settings_panel = SettingsPanelScript.new()
	settings_panel.z_index = 80
	settings_panel.setup_panel(assets)
	settings_panel.close_requested.connect(close_settings)
	add_child(settings_panel)

	_build_checkpoint_panel(seal_tex)

	var ParchmentNotePanelScript := preload("res://scripts/ui/ParchmentNotePanel.gd")
	parchment_note_panel = ParchmentNotePanelScript.new()
	parchment_note_panel.setup(assets)
	parchment_note_panel.visibility_changed.connect(_on_parchment_note_visibility_changed)
	add_child(parchment_note_panel)

	var ItemAcquireBannerScript := preload("res://scripts/ui/ItemAcquireBanner.gd")
	item_acquire_banner = ItemAcquireBannerScript.new()
	item_acquire_banner.setup(assets)
	item_acquire_banner.open_inventory_requested.connect(open_inventory_to_item)
	item_acquire_banner.dismissed.connect(_on_item_banner_dismissed)
	add_child(item_acquire_banner)
	if not GameState.item_acquired.is_connected(_on_game_item_acquired):
		GameState.item_acquired.connect(_on_game_item_acquired)

	assets.style_buttons_recursive(self)
	journal_panel.apply_post_theme_fixes()
	for themed in [title_panel, pause_panel, settings_panel, playtest_panel, hud_overlay]:
		if themed != null and themed.has_method("apply_post_theme_fixes"):
			themed.apply_post_theme_fixes()
	var p_sb: StyleBox = assets.make_ui_9slice_style("ui_panel_9slice.png", 12.0, 20.0, 16.0)
	var b_norm: StyleBox = assets.make_ui_9slice_style("ui_btn_normal.png", 6.0, 14.0, 6.0)
	var b_hov: StyleBox = assets.make_ui_9slice_style("ui_btn_hover.png", 6.0, 14.0, 6.0)
	var b_prs: StyleBox = assets.make_ui_9slice_style("ui_btn_pressed.png", 6.0, 14.0, 6.0)
	if knot_minigame != null and knot_minigame.has_method("apply_medieval_ui_theme"):
		knot_minigame.apply_medieval_ui_theme(p_sb, b_norm, b_hov, b_prs)
	if butcher_minigame != null and butcher_minigame.has_method("apply_medieval_ui_theme"):
		butcher_minigame.apply_medieval_ui_theme(p_sb, b_norm, b_hov, b_prs)
	if mason_minigame != null and mason_minigame.has_method("apply_medieval_ui_theme"):
		mason_minigame.apply_medieval_ui_theme(p_sb, b_norm, b_hov, b_prs)


func _make_lbl(txt: String, fsize: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	return l


func _make_icon_rect(tex: Texture2D, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.custom_minimum_size = sz
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture = tex
	return r


func _make_c_rect(col: Color, pos: Vector2, sz: Vector2, parent: Node = null) -> ColorRect:
	var c := ColorRect.new()
	c.color = col
	c.position = pos
	c.size = sz
	if parent != null:
		parent.add_child(c)
	return c


func _build_cinematic_curtains() -> void:
	letterbox_top = _make_c_rect(Color(0.03, 0.03, 0.05, 0.96), Vector2.ZERO, Vector2.ZERO, self)
	letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letterbox_top.visible = false
	letterbox_bot = _make_c_rect(Color(0.03, 0.03, 0.05, 0.96), Vector2.ZERO, Vector2.ZERO, self)
	letterbox_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letterbox_bot.visible = false

	cutscene_skip_hint = _make_lbl("[Space / E] Skip Cutscene", 13, Color(0.84, 0.80, 0.72, 0.78), HORIZONTAL_ALIGNMENT_RIGHT)
	cutscene_skip_hint.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	cutscene_skip_hint.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.04, 0.88))
	cutscene_skip_hint.add_theme_constant_override("shadow_offset_x", 1)
	cutscene_skip_hint.add_theme_constant_override("shadow_offset_y", 2)
	cutscene_skip_hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cutscene_skip_hint.offset_left = -220
	cutscene_skip_hint.offset_top = 20
	cutscene_skip_hint.offset_right = -24
	cutscene_skip_hint.offset_bottom = 44
	cutscene_skip_hint.visible = false
	add_child(cutscene_skip_hint)

	border_banner = BorderBannerPanelScript.new()
	add_child(border_banner)

	fade_overlay = _make_c_rect(Color(0.02, 0.02, 0.04, 0.0), Vector2.ZERO, Vector2.ZERO, self)
	fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_overlay.visible = false

	time_skip_panel = TimeSkipPanelScript.new()
	time_skip_panel.setup(assets)
	time_skip_panel.dismissed.connect(func(): emit_signal("modal_state_changed"))
	add_child(time_skip_panel)


func show_time_stamp(era_title: String, sub_title: String = "", duration: float = 2.4) -> void:
	if time_skip_panel != null:
		time_skip_panel.show_stamp(era_title, sub_title, duration)


func hide_time_stamp() -> void:
	if time_skip_panel != null:
		time_skip_panel.hide_stamp()


func show_time_skip(era_title: String, sub_title: String, chronicle_text: String, on_continue: Callable = Callable()) -> void:
	time_skip_panel.show_card(era_title, sub_title, chronicle_text, on_continue)
	emit_signal("modal_state_changed")


func dismiss_time_skip() -> void:
	if time_skip_panel != null:
		time_skip_panel.dismiss()


func _on_game_item_acquired(item_name: String) -> void:
	if GameState.suppress_item_banner or item_acquire_banner == null:
		return
	if is_title_visible() or (checkpoint_panel != null and checkpoint_panel.visible):
		return
	if dialogue_active or is_parchment_open() or is_item_banner_visible() or (journal_panel != null and journal_panel.visible):
		_pending_ui_queue.append({"type": "item", "name": item_name})
		return
	item_acquire_banner.show_item(item_name)
	emit_signal("modal_state_changed")


func show_parchment_note(title: String, body_text: String, signature: String = "", on_close: Callable = Callable()) -> void:
	if parchment_note_panel == null:
		return
	if is_item_banner_visible() or dialogue_active:
		_pending_ui_queue.append({"type": "parchment", "title": title, "body": body_text, "sig": signature, "cb": on_close})
		return
	parchment_note_panel.show_note(title, body_text, signature, on_close)
	emit_signal("modal_state_changed")


func _on_item_banner_dismissed() -> void:
	emit_signal("modal_state_changed")
	_drain_ui_queue()


func _on_parchment_note_visibility_changed() -> void:
	emit_signal("modal_state_changed")
	if parchment_note_panel != null and not parchment_note_panel.visible:
		_drain_ui_queue()


func _on_dialogue_panel_completed() -> void:
	emit_signal("modal_state_changed")
	_drain_ui_queue()


func _on_journal_panel_closed() -> void:
	emit_signal("modal_state_changed")
	_drain_ui_queue()


func _on_journal_visibility_changed() -> void:
	if journal_panel != null and not journal_panel.visible:
		_drain_ui_queue()


func _drain_ui_queue() -> void:
	if _pending_ui_queue.is_empty():
		return
	if is_item_banner_visible() or is_parchment_open() or dialogue_active or (journal_panel != null and journal_panel.visible):
		return
	var next_entry: Dictionary = _pending_ui_queue.pop_front()
	var kind := String(next_entry.get("type", ""))
	if kind == "item":
		if item_acquire_banner != null:
			item_acquire_banner.show_item(String(next_entry.get("name", "")))
			emit_signal("modal_state_changed")
	elif kind == "parchment":
		if parchment_note_panel != null:
			parchment_note_panel.show_note(String(next_entry.get("title", "")), String(next_entry.get("body", "")), String(next_entry.get("sig", "")), next_entry.get("cb", Callable()))
			emit_signal("modal_state_changed")
	elif kind == "dialogue":
		if dialogue_panel != null:
			var d_lines: Array = next_entry.get("lines", [])
			if not d_lines.is_empty():
				dialogue_panel.show_dialogue(d_lines, next_entry.get("cb", Callable()))
				emit_signal("modal_state_changed")
			else:
				_drain_ui_queue()


func dismiss_parchment_note() -> void:
	if parchment_note_panel != null and parchment_note_panel.visible:
		parchment_note_panel.dismiss()
		emit_signal("modal_state_changed")


func is_parchment_open() -> bool:
	return parchment_note_panel != null and parchment_note_panel.visible


func is_item_banner_visible() -> bool:
	return item_acquire_banner != null and item_acquire_banner.visible


func open_inventory_to_item(item_name: String) -> void:
	if item_acquire_banner != null:
		item_acquire_banner.visible = false
	if journal_panel != null:
		if journal_panel.has_method("open_to_item"):
			journal_panel.open_to_item(item_name)
		elif journal_panel.has_method("open_modal"):
			journal_panel.open_modal(1)
	emit_signal("modal_state_changed")


func _build_checkpoint_panel(seal_tex: Texture2D) -> void:
	checkpoint_panel = _make_c_rect(Color(0.02, 0.03, 0.06, 0.72), Vector2.ZERO, Vector2.ZERO, self)
	checkpoint_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	checkpoint_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	checkpoint_panel.z_index = 62
	checkpoint_panel.visible = false

	var cp_center := CenterContainer.new()
	cp_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cp_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	checkpoint_panel.add_child(cp_center)

	var cp_banner := PanelContainer.new()
	cp_banner.custom_minimum_size = Vector2(680, 190)
	cp_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	var cp_sb := StyleBoxFlat.new()
	cp_sb.bg_color = Color(0.05, 0.06, 0.11, 0.96); cp_sb.border_color = Color(0.86, 0.70, 0.36, 0.96)
	cp_sb.set_border_width_all(2); cp_sb.set_corner_radius_all(8)
	cp_sb.content_margin_left = 24; cp_sb.content_margin_right = 24; cp_sb.content_margin_top = 18; cp_sb.content_margin_bottom = 18
	cp_banner.add_theme_stylebox_override("panel", cp_sb)
	cp_center.add_child(cp_banner)

	var cp_box := VBoxContainer.new()
	cp_box.alignment = BoxContainer.ALIGNMENT_CENTER
	cp_box.add_theme_constant_override("separation", 12)
	cp_banner.add_child(cp_box)
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 10)
	cp_box.add_child(title_row)
	var cp_crest: Texture2D = assets.get_tex("ui_brotherhood_emblem.png") if assets != null else null
	if cp_crest == null: cp_crest = seal_tex
	if cp_crest != null: title_row.add_child(_make_icon_rect(cp_crest, Vector2(44, 44)))
	checkpoint_label = _make_lbl("", 22, Color(0.96, 0.84, 0.48), HORIZONTAL_ALIGNMENT_CENTER)
	title_row.add_child(checkpoint_label)

	checkpoint_sub_label = _make_lbl("", 14, Color(0.88, 0.88, 0.92), HORIZONTAL_ALIGNMENT_CENTER)
	checkpoint_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	checkpoint_sub_label.custom_minimum_size = Vector2(600, 36)
	checkpoint_sub_label.visible = false
	cp_box.add_child(checkpoint_sub_label)

	var cp_btns := HBoxContainer.new()
	cp_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	cp_btns.add_theme_constant_override("separation", 12)
	cp_box.add_child(cp_btns)
	checkpoint_continue_btn = Button.new()
	checkpoint_continue_btn.text = "Continue Free Roam"
	checkpoint_continue_btn.custom_minimum_size = Vector2(180, 34)
	checkpoint_continue_btn.pressed.connect(func():
		checkpoint_panel.visible = false
		set_hud_visible(true)
		var cb := pending_checkpoint_continue
		pending_checkpoint_continue = Callable()
		emit_signal("modal_state_changed")
		if cb.is_valid():
			cb.call()
	)
	cp_btns.add_child(checkpoint_continue_btn)
	for bd in [
		["Scene Jump [F1]", 150, func(): checkpoint_panel.visible = false; pending_checkpoint_continue = Callable(); toggle_playtest_menu()],
		["Replay from Title", 150, func(): pending_checkpoint_continue = Callable(); emit_signal("replay_requested")]
	]:
		var btn := Button.new()
		btn.text = bd[0]
		btn.custom_minimum_size = Vector2(int(bd[1]), 34)
		btn.pressed.connect(bd[2])
		cp_btns.add_child(btn)


func _emit_start(boy_name: String = "") -> void:
	SoundManager.play_ui_click()
	if title_panel != null:
		title_panel.visible = false
	var chosen := boy_name.strip_edges()
	if chosen == "" and name_input != null:
		chosen = name_input.text.strip_edges()
	emit_signal("start_game_requested", chosen if chosen != "" else "Bram")


func _on_knot_minigame_completed(knot_id: String) -> void:
	emit_signal("modal_state_changed")
	if pending_knot_callback.is_valid():
		var cb := pending_knot_callback
		pending_knot_callback = Callable()
		pending_knot_fail_callback = Callable()
		cb.call(knot_id)


func _on_knot_minigame_cancelled() -> void:
	pending_knot_callback = Callable()
	pending_knot_fail_callback = Callable()
	emit_signal("modal_state_changed")


func _on_butcher_minigame_completed() -> void:
	pending_butcher_cancel_callback = Callable()
	emit_signal("modal_state_changed")
	if pending_butcher_callback.is_valid():
		var cb := pending_butcher_callback
		pending_butcher_callback = Callable()
		cb.call()

func _on_butcher_minigame_cancelled() -> void:
	pending_butcher_callback = Callable()
	emit_signal("modal_state_changed")
	if pending_butcher_cancel_callback.is_valid():
		var cb := pending_butcher_cancel_callback
		pending_butcher_cancel_callback = Callable()
		cb.call()


func _on_mason_minigame_completed() -> void:
	pending_mason_cancel_callback = Callable()
	emit_signal("modal_state_changed")
	if pending_mason_callback.is_valid():
		var cb := pending_mason_callback
		pending_mason_callback = Callable()
		cb.call()


func _on_mason_minigame_cancelled() -> void:
	pending_mason_callback = Callable()
	emit_signal("modal_state_changed")
	if pending_mason_cancel_callback.is_valid():
		var cb := pending_mason_cancel_callback
		pending_mason_cancel_callback = Callable()
		cb.call()


func _on_knot_minigame_failed(knot_id: String) -> void:
	pending_knot_callback = Callable()
	var fail_cb := pending_knot_fail_callback
	pending_knot_fail_callback = Callable()
	emit_signal("modal_state_changed")
	if fail_cb.is_valid():
		fail_cb.call(knot_id)
