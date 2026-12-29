class_name BrugesChapter1Controller3D
extends Node

## Full Chapter 1 (Port of Bruges — Smoke Over Flanders) story progression,
## ship arrival, cutscenes, and [E] interactables inside SeamlessOverworld3D.
## All canonical positions are stored in Bruges-district local space and
## translated by the seamless slot's origin (-560, 0, 0).

const BurnoutDialogueDataScript := preload("res://scripts/data/BurnoutDialogueData.gd")

const CLEAT_LOCAL := Vector3(-14.45, 1.38, 2.0)
const BOLLARD_LOCAL := Vector3(-10.85, 0.85, 2.0)
const NOTICEBOARD_LOCAL := Vector3(-5.2, 1.2, -7.2)
const SHUTTLE_POUCH_LOCAL := Vector3(-14.2, -0.32, -5.2)
const PULPIT_LOCAL := Vector3(9.5, 0.0, -2.5)
const BED_LOCAL := Vector3(25.2, 0.56, 13.8)
const KNOT_CLUE_LOCAL := Vector3(21.6, 0.66, 16.0)
const SHIP_DECK_SPAWN_LOCAL := Vector3(-16.2, 0.85, 4.6)

var overworld = null
var slot: Dictionary = {}

var _prompt_layer: CanvasLayer = null
var _prompt_panel: PanelContainer = null
var _prompt_lbl: Label = null
var _nearest_interact: Dictionary = {}

var _ship_intro_active: bool = false
var _ship_intro_t: float = 0.0
var _sleep_active: bool = false
var _sleep_t: float = 0.0
var _sleep_stage: int = 0
var _ambush_active: bool = false
var _ambush_stage: int = 0
var _ambush_t: float = 0.0
var _in_cottage_last: bool = false
var _unmoored_away_t: float = 0.0
var _unmoored_warn_stage: int = 0
var _mission_failed_shown: bool = false


func setup(overworld_ref, slot_ref: Dictionary) -> void:
	overworld = overworld_ref
	slot = slot_ref
	_build_prompt_hud()


func _exit_tree() -> void:
	if _prompt_layer != null and is_instance_valid(_prompt_layer):
		_prompt_layer.queue_free()
	_prompt_layer = null


func _origin() -> Vector3:
	return slot.get("origin", Vector3.ZERO) as Vector3


func _builder():
	return slot.get("builder", null)


func _state() -> Dictionary:
	return slot.get("state", {}) as Dictionary


func _player():
	return overworld.player if (overworld != null and is_instance_valid(overworld)) else null


func _director():
	return overworld.director if (overworld != null and is_instance_valid(overworld)) else null


func _ui():
	var d = _director()
	return d.ui if (d != null and "ui" in d) else null


func _emit_status(msg: String) -> void:
	if overworld != null and overworld.has_method("_emit_status"):
		overworld._emit_status(msg)


func _build_prompt_hud() -> void:
	_prompt_layer = CanvasLayer.new()
	_prompt_layer.layer = 2
	add_child(_prompt_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -175
	_prompt_panel.offset_right = 175
	_prompt_panel.offset_top = -142
	_prompt_panel.offset_bottom = -108
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.10, 0.86)
	sb.border_color = Color(0.84, 0.66, 0.34, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_prompt_panel.add_theme_stylebox_override("panel", sb)
	_prompt_panel.visible = false

	_prompt_lbl = Label.new()
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 14)
	_prompt_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.72))
	_prompt_panel.add_child(_prompt_lbl)
	_prompt_layer.add_child(_prompt_panel)


func _set_dawn_watchmen_active(active: bool) -> void:
	var st := _state()
	for w in st.get("dawn_watchmen", []):
		if w != null and is_instance_valid(w):
			w.visible = active
			w.set_physics_process(active)
			w.collision_layer = 1 if active else 0
	for c in st.get("dawn_cones", []):
		if c != null and is_instance_valid(c):
			c.visible = active


func _set_ambush_cast_visible(vis: bool) -> void:
	var st := _state()
	for k in ["anna", "rider_l", "rider_r"]:
		var a = st.get(k, null)
		if a != null and is_instance_valid(a):
			a.visible = vis
			a.set_physics_process(vis)
			a.collision_layer = 1 if vis else 0


func _sync_clara_location(loc: String) -> void:
	# Bug #16: Guarantee Clara NEVER appears in two places at once (ropewalk vs cottage vs missing)
	var st := _state()
	var clara_rope = st.get("clara_rope", null)
	var clara_home = st.get("clara_home", null)
	var at_rope := (loc == "ropewalk")
	var at_home := (loc == "cottage")
	if clara_rope != null and is_instance_valid(clara_rope):
		clara_rope.visible = at_rope
		clara_rope.set_physics_process(at_rope)
		clara_rope.collision_layer = 1 if at_rope else 0
	if clara_home != null and is_instance_valid(clara_home):
		clara_home.visible = at_home
		clara_home.set_physics_process(at_home)
		clara_home.collision_layer = 1 if at_home else 0


func apply_beat(beat_id: String, skip_intro: bool = false, preserve_cutscene: bool = false) -> void:
	var builder = _builder()
	var player = _player()
	var st := _state()
	var origin := _origin()
	var ui = _ui()

	_ship_intro_active = false
	if not preserve_cutscene:
		_sleep_active = false
		if ui != null:
			if ui.has_method("set_cinematic_mode"):
				ui.set_cinematic_mode(false)
			if ui.has_method("set_fade"):
				ui.set_fade(0.0, false)
	_ambush_active = false
	_unmoored_away_t = 0.0
	_unmoored_warn_stage = 0
	_mission_failed_shown = false
	_set_ambush_cast_visible(false)
	if overworld != null and overworld.has_method("set_dragon_awakened"):
		overworld.set_dragon_awakened(false)

	var vir = st.get("virelai", null)
	if vir != null and is_instance_valid(vir):
		vir.visible = false

	var clara_rope = st.get("clara_rope", null)
	var clara_home = st.get("clara_home", null)
	var clock = overworld.world_clock if overworld != null else null

	match beat_id:
		"ch1_harbor_errands":
			GameState.current_step = GameState.QuestStep.EXPLORE_BRUGES
			GameState.ship_docked = true
			GameState.ship_moored = true
			if builder != null:
				builder.set_ship_arrival_progress(1.0)
				builder.set_gangplank_deployed(true)
				if builder.knot_clue_node != null:
					builder.knot_clue_node.visible = false
			_set_dawn_watchmen_active(false)
			_sync_clara_location("ropewalk")
			if clock != null:
				if clock.has_method("set_moonless_night"):
					clock.set_moonless_night(false)
				clock.set_time_and_weather(16.8, false)
			if player != null and is_instance_valid(player):
				player.global_position = origin + Vector3(-8.4, 0.15, 4.0)
				player.velocity = Vector3.ZERO
				if player.has_method("set_camera_angles"):
					player.set_camera_angles(deg_to_rad(-88.0), -0.18)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)

		"ch1_willem_cottage":
			GameState.current_step = GameState.QuestStep.EVENING_HOME
			GameState.ship_docked = true
			GameState.ship_moored = true
			GameState.cargo_delivered = true
			if builder != null:
				builder.set_ship_arrival_progress(1.0)
				builder.set_gangplank_deployed(true)
				if builder.knot_clue_node != null:
					builder.knot_clue_node.visible = false
			_set_dawn_watchmen_active(false)
			_sync_clara_location("cottage")
			if clock != null:
				if clock.has_method("set_moonless_night"):
					clock.set_moonless_night(false)
				clock.set_time_and_weather(19.2, false)
			if player != null and is_instance_valid(player):
				player.global_position = origin + Vector3(19.4, 0.18, 16.0)
				player.velocity = Vector3.ZERO
				if player.has_method("set_camera_angles"):
					player.set_camera_angles(deg_to_rad(-90.0), -0.16)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)
			SoundManager.set_interior_acoustics(true)

		"ch1_dawn_missing_clara":
			GameState.current_step = GameState.QuestStep.DAWN_MISSING_CLARA
			GameState.ship_docked = true
			GameState.ship_moored = true
			GameState.cargo_delivered = true
			GameState.inspected_knot_clue = false
			if builder != null:
				builder.set_ship_arrival_progress(1.0)
				builder.set_gangplank_deployed(true)
				if builder.knot_clue_node != null:
					builder.knot_clue_node.visible = true
			_set_dawn_watchmen_active(false)
			_sync_clara_location("missing")
			var interiors = slot.get("interiors", null)
			if interiors != null and interiors.has_method("get_door_by_id"):
				var door = interiors.get_door_by_id("willem_cottage")
				if door != null and door.has_method("apply_blast_impulse"):
					door.apply_blast_impulse(door.global_position + Vector3(-1.0, 1.0, 0.0), 8.0)
			if clock != null:
				# Bug #25: True moonless dark night when Clara is taken — only lamps & Watchman cones light the streets!
				if clock.has_method("set_moonless_night"):
					clock.set_moonless_night(true)
				clock.set_time_and_weather(2.4, false)
			if player != null and is_instance_valid(player):
				player.global_position = origin + Vector3(23.2, 0.66, 16.0)
				player.velocity = Vector3.ZERO
				if player.has_method("set_camera_angles"):
					player.set_camera_angles(deg_to_rad(90.0), -0.22)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_stealth_night", "amb_dawn_tension", 2.0)

		"ch1_brotherhood_ambush":
			GameState.current_step = GameState.QuestStep.SNITCH_TO_CHURCH
			GameState.ship_docked = true
			GameState.ship_moored = true
			GameState.inspected_knot_clue = true
			if builder != null:
				builder.set_ship_arrival_progress(1.0)
				builder.set_gangplank_deployed(true)
				if builder.knot_clue_node != null:
					builder.knot_clue_node.visible = false
			_sync_clara_location("missing")
			_set_dawn_watchmen_active(true)
			if clock != null:
				if clock.has_method("set_moonless_night"):
					clock.set_moonless_night(true)
				clock.set_time_and_weather(3.1, false)
			if player != null and is_instance_valid(player):
				player.global_position = origin + Vector3(6.2, 0.15, 0.8)
				player.velocity = Vector3.ZERO
				if player.has_method("set_camera_angles"):
					player.set_camera_angles(deg_to_rad(15.0), -0.08)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_stealth_night", "amb_dawn_tension", 1.6)
			SoundManager.notify_combat_activity(16.0)
			_trigger_brotherhood_ambush(DisplayServer.get_name() == "headless")

		_: # ch1_ship_arrival
			GameState.current_step = GameState.QuestStep.ON_THE_SHIP
			GameState.ship_docked = skip_intro
			GameState.ship_moored = false
			GameState.cargo_delivered = false
			if builder != null:
				if builder.knot_clue_node != null:
					builder.knot_clue_node.visible = false
				builder.set_gangplank_deployed(false)
			_set_dawn_watchmen_active(false)
			_sync_clara_location("ropewalk")
			if clock != null:
				if clock.has_method("set_moonless_night"):
					clock.set_moonless_night(false)
				clock.set_time_and_weather(16.8, false)
			if skip_intro or DisplayServer.get_name() == "headless":
				GameState.ship_docked = true
				if builder != null:
					builder.set_ship_arrival_progress(1.0)
					if builder.herring_crate != null and is_instance_valid(builder.herring_crate):
						builder.herring_crate.freeze = false
				if player != null and is_instance_valid(player):
					player.global_position = origin + SHIP_DECK_SPAWN_LOCAL
			else:
				if builder != null:
					builder.set_ship_arrival_progress(0.0)
				if player != null and is_instance_valid(player):
					if builder != null and builder.de_zwaan_root != null:
						player.global_position = builder.de_zwaan_root.global_position + Vector3(0.6, 0.85, 0.6)
					else:
						player.global_position = origin + Vector3(-16.2, 0.85, -21.4)
				_ship_intro_active = true
				_ship_intro_t = 0.0
			if player != null and is_instance_valid(player):
				player.velocity = Vector3.ZERO
				if player.has_method("set_camera_angles"):
					player.set_camera_angles(deg_to_rad(-18.0), -0.22)
			SoundManager.clear_dynamic_music_state()
			SoundManager.set_region_music("mus_bruges_harbor", "amb_harbor", 2.0)

	_sync_hendrick_to_deck()


func _sync_hendrick_to_deck() -> void:
	var builder = _builder()
	var hendrick = _state().get("hendrick", null)
	if hendrick != null and is_instance_valid(hendrick) and builder != null and builder.de_zwaan_root != null and is_instance_valid(builder.de_zwaan_root):
		hendrick.global_position = builder.de_zwaan_root.global_position + Vector3(0.6, 0.72, -2.8)


func step_chapter1(delta: float) -> void:
	if overworld == null or not is_instance_valid(overworld):
		return
	var in_bruges: bool = (overworld.current_district_id == "port_of_bruges")
	if not in_bruges:
		if _prompt_panel != null:
			_prompt_panel.visible = false
		_nearest_interact = {}
		return

	var builder = _builder()
	var player = _player()
	var origin := _origin()

	_sync_hendrick_to_deck()

	# Interior acoustics/music shift for Uncle Willem's cottage
	var interiors = slot.get("interiors", null)
	if interiors != null and interiors.has_method("get_inside_zone_id"):
		var in_cottage: bool = (interiors.get_inside_zone_id() == "willem_cottage")
		if in_cottage != _in_cottage_last:
			_in_cottage_last = in_cottage
			if in_cottage and GameState.current_step < GameState.QuestStep.DAWN_MISSING_CLARA and GameState.visited_clara:
				_sync_clara_location("cottage")
			var is_dawn := GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA
			SoundManager.set_region_music(
				"mus_stealth_night" if is_dawn else "mus_bruges_harbor",
				"amb_dawn_tension" if is_dawn else "amb_harbor",
				2.0
			)

	if _ship_intro_active and builder != null:
		_ship_intro_t += delta
		var prog := clampf(_ship_intro_t / 2.4, 0.0, 1.0)
		var smooth := prog * prog * (3.0 - 2.0 * prog)
		builder.set_ship_arrival_progress(smooth)
		if player != null and is_instance_valid(player) and builder.de_zwaan_root != null:
			player.global_position = builder.de_zwaan_root.global_position + Vector3(0.6, 0.85, 0.6)
			player.velocity = Vector3.ZERO
		if prog >= 1.0:
			_finish_ship_arrival()

	if _sleep_active:
		_step_sleep_cutscene(delta)

	if _ambush_active:
		_step_ambush_virelai(delta)

	if player != null and is_instance_valid(player):
		var local_p: Vector3 = player.global_position - origin

		# Auto-collect Brass Shuttle Pouch if player swims up to it
		if not GameState.shuttle_pouch_recovered and local_p.distance_to(SHUTTLE_POUCH_LOCAL) < 2.2:
			_collect_shuttle_pouch()

		# Auto-advance from ship to Bruges harbor once walking across gangplank
		if GameState.current_step == GameState.QuestStep.ON_THE_SHIP and GameState.ship_moored and local_p.x > -11.4:
			GameState.current_step = GameState.QuestStep.EXPLORE_BRUGES
			GameState.emit_signal("state_updated")

		# BLOCKER #15: Zero invisible walls — player CAN jump off De Zwaan before mooring,
		# but Hendrik shouts escalating call-backs and straying too far / too long triggers GTA-style Mission Failed.
		if GameState.current_step == GameState.QuestStep.ON_THE_SHIP and GameState.ship_docked and not GameState.ship_moored and not _ship_intro_active and not _mission_failed_shown:
			_step_unmoored_abandon_check(delta, local_p)

		# Auto-trigger Brotherhood Ambush when slipping toward Church Pulpit during Dawn
		var ui = _ui()
		if (
			GameState.current_step == GameState.QuestStep.SNITCH_TO_CHURCH
			and not _ambush_active
			and local_p.distance_to(PULPIT_LOCAL) < 6.5
			and (ui == null or not ui.is_blocking_gameplay())
		):
			_trigger_brotherhood_ambush(false)

	_update_interact_prompt()


func _finish_ship_arrival() -> void:
	_ship_intro_active = false
	GameState.ship_docked = true
	var builder = _builder()
	if builder != null:
		builder.set_ship_arrival_progress(1.0)
		if builder.herring_crate != null and is_instance_valid(builder.herring_crate):
			builder.herring_crate.freeze = false
	SoundManager.play_ship_bell()
	var ui = _ui()
	var d = _director()
	if ui != null:
		ui.show_dialogue([
			{"speaker": "Shipmaster Hendrik", "portrait": "portrait_shipmaster.png", "text": "Way enough! Tie the bow line at the forward cleat so I can drop the plank, then heave that salt-herring crate up to Vos."}
		])
		if d != null and d.has_method("_sync_mouse_and_controls"):
			d._sync_mouse_and_controls()


func _step_unmoored_abandon_check(delta: float, local_p: Vector3) -> void:
	var ui = _ui()
	if ui != null and ui.is_blocking_gameplay():
		return
	var ship_anchor := Vector3(-15.5, 0.7, 3.5)
	var dist := Vector2(local_p.x - ship_anchor.x, local_p.z - ship_anchor.z).length()
	var left_ship := (local_p.x > -12.6) or (dist > 6.5)
	if not left_ship:
		_unmoored_away_t = 0.0
		return

	_unmoored_away_t += delta
	var hendrick = _state().get("hendrick", null)

	if _unmoored_warn_stage == 0:
		_unmoored_warn_stage = 1
		var line1 := "You might be young and able to get off without the plank, boy, but not this old body! Tie that bow line!"
		if hendrick != null and is_instance_valid(hendrick) and hendrick.has_method("say"):
			hendrick.say(line1, 4.5)
		_emit_status("Hendrik: \"%s\"" % line1)
	elif _unmoored_warn_stage == 1 and (_unmoored_away_t >= 4.0 or dist >= 12.0):
		_unmoored_warn_stage = 2
		var line2 := "Don't forget to unload the salt-herring crate!"
		if hendrick != null and is_instance_valid(hendrick) and hendrick.has_method("say"):
			hendrick.say(line2, 4.2)
		_emit_status("Hendrik: \"%s\"" % line2)
	elif _unmoored_warn_stage == 2 and (_unmoored_away_t >= 8.0 or dist >= 18.0):
		_unmoored_warn_stage = 3
		var line3 := "Boy, get back here! Moor De Zwaan before she drifts!"
		if hendrick != null and is_instance_valid(hendrick) and hendrick.has_method("say"):
			hendrick.say(line3, 4.5)
		_emit_status("Hendrik: \"%s\"" % line3)

	if _unmoored_away_t >= 14.0 or dist >= 25.0:
		_trigger_unmoored_mission_failed()


func _trigger_unmoored_mission_failed() -> void:
	if _mission_failed_shown:
		return
	_mission_failed_shown = true
	var ui = _ui()
	var d = _director()
	var player = _player()
	if player != null and is_instance_valid(player) and player.has_method("reset_to_idle_pose"):
		player.reset_to_idle_pose()
	var retry_cb := func():
		apply_beat("ch1_ship_arrival", true)
		if ui != null:
			ui.hide_all_overlays()
			ui.set_hud_visible(true)
		if d != null and d.has_method("_sync_mouse_and_controls"):
			d._sync_mouse_and_controls()
	if ui != null and ui.has_method("show_mission_failed_screen"):
		ui.show_mission_failed_screen(
			"You went too far from De Zwaan before mooring the ship and unloading the salt-herring crate.",
			retry_cb
		)
	elif ui != null and ui.has_method("show_chapter_checkpoint"):
		ui.show_chapter_checkpoint(
			"MISSION FAILED",
			"You went too far from De Zwaan before mooring the ship and unloading the salt-herring crate.",
			"Retry From Deck",
			retry_cb
		)
	if d != null and d.has_method("_sync_mouse_and_controls"):
		d._sync_mouse_and_controls()


func complete_mooring() -> void:
	if GameState.ship_moored:
		return
	GameState.ship_docked = true
	GameState.ship_moored = true
	_unmoored_away_t = 0.0
	_unmoored_warn_stage = 0
	_mission_failed_shown = false
	var builder = _builder()
	if builder != null and builder.has_method("set_gangplank_deployed"):
		builder.set_gangplank_deployed(true)
	SoundManager.play_knot_cinch()
	_emit_status("De Zwaan moored! Gangplank lowered.")


func deliver_herring_crate() -> void:
	if GameState.cargo_delivered:
		return
	if not GameState.ship_moored:
		var ui_warn = _ui()
		var d_warn = _director()
		if ui_warn != null:
			ui_warn.show_dialogue([
				{"speaker": "Quartermaster Vos", "portrait": "portrait_quartermaster.png", "text": "Hold on—where's the plank and where's my salt-herring crate? Get back and moor De Zwaan first, %s!" % GameState.player_name}
			])
			if d_warn != null and d_warn.has_method("_sync_mouse_and_controls"):
				d_warn._sync_mouse_and_controls()
		return
	GameState.cargo_delivered = true
	GameState.carrying_crate = false
	GameState.player_coins += 12
	GameState.current_step = maxi(GameState.current_step, GameState.QuestStep.EXPLORE_BRUGES)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	var builder = _builder()
	var player = _player()
	if builder != null and builder.herring_crate != null and is_instance_valid(builder.herring_crate):
		if player != null and is_instance_valid(player) and ("carried_prop" in player) and player.carried_prop == builder.herring_crate:
			if player.has_method("release_carried_prop"):
				player.release_carried_prop()
			else:
				player.carried_prop = null
		builder.herring_crate.global_position = _origin() + Vector3(-1.4, 0.45, -11.4)
		builder.herring_crate.freeze = true
	_emit_status("Salt-herring crate delivered to Vos (+12 Groats).")
	var ui = _ui()
	var d = _director()
	if ui != null:
		ui.show_dialogue([
			{"speaker": "Quartermaster Vos", "portrait": "portrait_quartermaster.png", "text": "Sharp haul, %s. Three copper groats for your shoulders—go see your sister at the Ropewalk." % GameState.player_name, "choices": BurnoutDialogueDataScript.get_port_vos_choices()}
		])
		if d != null and d.has_method("_sync_mouse_and_controls"):
			d._sync_mouse_and_controls()


func _collect_shuttle_pouch() -> void:
	if GameState.shuttle_pouch_recovered:
		return
	GameState.shuttle_pouch_recovered = true
	GameState.add_item("Clara's Brass Shuttle")
	var builder = _builder()
	if builder != null and builder.shuttle_pouch_node != null and is_instance_valid(builder.shuttle_pouch_node):
		builder.shuttle_pouch_node.visible = false
	SoundManager.play_splash()
	SoundManager.play_chime()
	_emit_status("Found Clara's Brass Shuttle!")


func inspect_knot_clue() -> void:
	if GameState.inspected_knot_clue:
		return
	GameState.inspected_knot_clue = true
	GameState.add_item("Dragon-Leather Strap (Ropewalk Knot)")
	GameState.current_step = GameState.QuestStep.SNITCH_TO_CHURCH
	var builder = _builder()
	if builder != null and builder.knot_clue_node != null and is_instance_valid(builder.knot_clue_node):
		builder.knot_clue_node.visible = false
	_set_dawn_watchmen_active(true)
	SoundManager.play_chime()
	_emit_status("Found torn dragon-leather strap — Dawn Watchmen patrol the square!")
	var ui = _ui()
	var d = _director()
	if ui != null:
		ui.show_dialogue([
			{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "A dragon-harness strap—snapped with Clara's own whipping knot! Stay clear of the Church Watchmen's lanterns in the square!"}
		])
		if d != null and d.has_method("_sync_mouse_and_controls"):
			d._sync_mouse_and_controls()


func _start_sleep_cutscene() -> void:
	if _sleep_active or GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA:
		return
	_sleep_active = true
	_sleep_stage = 0
	_sleep_t = 0.0
	var player = _player()
	if player != null and is_instance_valid(player):
		if player.has_method("reset_to_idle_pose"):
			player.reset_to_idle_pose()
		player.global_position = _origin() + Vector3(BED_LOCAL.x - 0.65, 0.65, BED_LOCAL.z)
	var ui = _ui()
	var d = _director()
	if ui != null:
		ui.set_cinematic_mode(true)
		# Bug #17: Cut cleanly into darkness right as the boy gets into bed instead of standing around in daylight with black bars
		ui.set_fade(1.0, false)
	if d != null and d.has_method("_sync_mouse_and_controls"):
		d._sync_mouse_and_controls()


func _step_sleep_cutscene(delta: float) -> void:
	_sleep_t += delta
	var ui = _ui()
	var d = _director()
	if _sleep_stage == 0 and _sleep_t >= 0.75:
		_sleep_stage = 1
		SoundManager.play_door()
	elif _sleep_stage == 1 and _sleep_t >= 1.55:
		_sleep_stage = 2
		SoundManager.play_hit()
	elif _sleep_stage == 2 and _sleep_t >= 2.25:
		_sleep_stage = 3
		SoundManager.play_door()
		apply_beat("ch1_dawn_missing_clara", true, true)
		if ui != null:
			ui.set_fade(0.0, false)
	elif _sleep_stage == 3 and _sleep_t >= 3.05:
		_sleep_active = false
		if ui != null:
			ui.set_cinematic_mode(false)
			ui.show_dialogue([
				{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "%s! Up—get up now! Clara's pallet hasn't been touched, and the front latch is unbarred!" % GameState.player_name}
			])
			if d != null and d.has_method("_sync_mouse_and_controls"):
				d._sync_mouse_and_controls()


func _position_ambush_cast_around_player() -> void:
	var player = _player()
	if player == null or not is_instance_valid(player):
		return
	var ppos: Vector3 = player.global_position
	var origin := _origin()
	# Face toward the Church Pulpit / square center so the ambush frames dramatically
	var to_sq := (origin + PULPIT_LOCAL) - ppos
	to_sq.y = 0.0
	var fwd := to_sq.normalized() if to_sq.length_squared() > 0.25 else Vector3(0.0, 0.0, -1.0)
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	var st := _state()
	var placements := [
		[st.get("anna", null), ppos + fwd * 3.1],
		[st.get("rider_l", null), ppos + fwd * 1.9 - right * 2.1],
		[st.get("rider_r", null), ppos + fwd * 1.9 + right * 2.1],
	]
	for item in placements:
		var npc = item[0]
		var target_w: Vector3 = item[1]
		if npc == null or not is_instance_valid(npc):
			continue
		var gy := origin.y + 0.08
		if overworld != null and overworld.has_method("sample_ground_y"):
			gy = float(overworld.sample_ground_y(target_w.x, target_w.z)) + 0.08
		npc.visible = true
		npc.patrol_enabled = false
		npc.set_physics_process(false)
		npc.collision_layer = 1
		if "velocity" in npc:
			npc.velocity = Vector3.ZERO
		npc.global_position = Vector3(target_w.x, gy, target_w.z)
		var look_dir: Vector3 = ppos - (npc as Node3D).global_position
		look_dir.y = 0.0
		if look_dir.length_squared() > 0.01 and "visual_root" in npc and npc.visual_root != null:
			npc.visual_root.rotation.y = atan2(look_dir.x, look_dir.z)

	# Turn the boy toward Captain Anna and force clean Idle pose (never stuck mid-run!)
	if player.has_method("reset_to_idle_pose"):
		player.reset_to_idle_pose()
	if "visual_root" in player and player.visual_root != null:
		player.visual_root.rotation.y = atan2(fwd.x, fwd.z)


func _trigger_brotherhood_ambush(instant_pose: bool = false) -> void:
	_ambush_active = true
	_ambush_stage = 0
	_ambush_t = 0.0
	GameState.current_step = GameState.QuestStep.BROTHERHOOD_AMBUSH
	_position_ambush_cast_around_player()
	var vir = _state().get("virelai", null)
	if vir != null and is_instance_valid(vir):
		vir.visible = true
		vir.position = Vector3(11.0, 6.2 if instant_pose else 22.0, -7.0 if instant_pose else -18.0)
		vir.rotation_degrees = Vector3(0.0, -140.0, 0.0)
	SoundManager.play_wing_beat()
	var ui = _ui()
	var d = _director()
	var player = _player()
	if not instant_pose and ui != null:
		ui.show_dialogue([
			{"speaker": "Brotherhood Rider", "portrait": "portrait_brotherhood.png", "text": "Hold it, boy. Turn around and walk away from the square."},
			{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Let go of me! You took Clara—I found your strap!"},
			{"speaker": "Captain Anna", "portrait": "portrait_anna.png", "text": "Put the blade away. I'm not slitting a twelve-year-old's throat over a scrap of leather—bring him aboard Virelai."},
		], func():
			_ambush_stage = 1
			_ambush_t = 0.0
			SoundManager.play_wing_beat()
			if player != null and is_instance_valid(player) and player.has_method("add_camera_shake"):
				player.add_camera_shake(0.14, 0.45)
		)
		if d != null and d.has_method("_sync_mouse_and_controls"):
			d._sync_mouse_and_controls()


func _step_ambush_virelai(delta: float) -> void:
	var vir = _state().get("virelai", null)
	if vir == null or not is_instance_valid(vir):
		return
	var t_now := Time.get_ticks_msec() * 0.001
	var target_pos := Vector3(11.0, 5.2 + sin(t_now * 2.1) * 0.28, -5.8)
	vir.position = vir.position.lerp(target_pos, minf(1.0, delta * 1.8))
	vir.rotation_degrees.z = sin(t_now * 1.4) * 3.5
	if _ambush_stage == 1:
		_ambush_t += delta
		if _ambush_t >= 1.65:
			_ambush_stage = 2
			_ambush_active = false
			var ui = _ui()
			var d = _director()
			if ui != null:
				ui.show_chapter_checkpoint(
					"Chapter I Complete — Smoke Over Flanders",
					"Bound for the Brotherhood Sanctuary atop Virelai. Months later, you and your bonded Golden Dragon begin your stand in the Brabant Fens.",
					"Continue to Brabant Fens (3D Sandbox)",
					func():
						if d != null:
							GameState.init_brabant_sandbox()
							d.load_region("brabant_fens", {"skip_intro": true})
							if d.ui != null:
								d.ui.hide_all_overlays()
								d.ui.set_hud_visible(true)
							if d.has_method("_sync_mouse_and_controls"):
								d._sync_mouse_and_controls()
				)
				if d != null and d.has_method("_sync_mouse_and_controls"):
					d._sync_mouse_and_controls()


func _is_looking_toward(target_world: Vector3, player, max_dist: float) -> Dictionary:
	var ppos: Vector3 = player.global_position
	var to_t := target_world - ppos
	var dist := to_t.length()
	if dist > max_dist:
		return {"ok": false, "dist": dist, "dot": -1.0}
	# Headless tests or point-blank touching (< 1.15m) always succeed cleanly
	if DisplayServer.get_name() == "headless" or dist < 1.15:
		return {"ok": true, "dist": dist, "dot": 1.0}
	var fwd := Vector3.ZERO
	if "camera" in player and player.camera != null and is_instance_valid(player.camera):
		fwd = -(player.camera as Camera3D).global_transform.basis.z
	elif "visual_root" in player and player.visual_root != null:
		fwd = (player.visual_root as Node3D).global_transform.basis.z
	fwd.y = 0.0
	var flat_to := Vector3(to_t.x, 0.0, to_t.z)
	if fwd.length_squared() < 0.001 or flat_to.length_squared() < 0.001:
		return {"ok": true, "dist": dist, "dot": 1.0}
	var dot := fwd.normalized().dot(flat_to.normalized())
	return {"ok": dot >= 0.35, "dist": dist, "dot": dot}


func _get_nearest_interactable() -> Dictionary:
	var player = _player()
	if player == null or not is_instance_valid(player):
		return {}
	var origin := _origin()
	var st := _state()
	var candidates: Array[Dictionary] = []

	# Bug #11: Tight realistic interact ranges + forward camera look-cone check
	if not GameState.ship_moored:
		var r_cleat := _is_looking_toward(origin + CLEAT_LOCAL, player, 2.75)
		var r_bollard := _is_looking_toward(origin + BOLLARD_LOCAL, player, 2.75)
		if bool(r_cleat["ok"]) or bool(r_bollard["ok"]):
			var dm := minf(float(r_cleat["dist"]), float(r_bollard["dist"]))
			var dot_m := maxf(float(r_cleat["dot"]), float(r_bollard["dot"]))
			candidates.append({"id": "moor", "label": "Moor De Zwaan", "score": dm - 0.5 + (1.0 - dot_m) * 0.8, "npc": null})

	var r_board := _is_looking_toward(origin + NOTICEBOARD_LOCAL, player, 2.35)
	if bool(r_board["ok"]):
		candidates.append({"id": "noticeboard", "label": "Read Harbor Ordinance", "score": float(r_board["dist"]) + (1.0 - float(r_board["dot"])) * 0.8, "npc": null})

	if GameState.current_step == GameState.QuestStep.DAWN_MISSING_CLARA and not GameState.inspected_knot_clue:
		var r_clue := _is_looking_toward(origin + KNOT_CLUE_LOCAL, player, 2.35)
		if bool(r_clue["ok"]):
			candidates.append({"id": "knot_clue", "label": "Inspect Torn Leather Strap", "score": float(r_clue["dist"]) - 0.6 + (1.0 - float(r_clue["dot"])) * 0.6, "npc": null})

	if GameState.current_step < GameState.QuestStep.DAWN_MISSING_CLARA:
		var r_bed := _is_looking_toward(origin + BED_LOCAL, player, 2.35)
		if bool(r_bed["ok"]):
			candidates.append({"id": "bed", "label": "Rest on Straw Pallet", "score": float(r_bed["dist"]) - 0.2 + (1.0 - float(r_bed["dot"])) * 0.7, "npc": null})

	if not GameState.shuttle_pouch_recovered:
		var r_shut := _is_looking_toward(origin + SHUTTLE_POUCH_LOCAL, player, 2.35)
		if bool(r_shut["ok"]):
			candidates.append({"id": "shuttle", "label": "Recover Brass Shuttle", "score": float(r_shut["dist"]) - 0.3, "npc": null})

	var barge = slot.get("barge_portal", null)
	if barge != null and is_instance_valid(barge):
		var r_barge := _is_looking_toward(barge.global_position, player, 3.0)
		if bool(r_barge["ok"]):
			candidates.append({"id": "barge", "label": "Hail Zwin Canal Barge", "score": float(r_barge["dist"]) + (1.0 - float(r_barge["dot"])) * 0.8, "npc": null})

	for pair in [
		[st.get("hendrick", null), "hendrick", "Speak — Shipmaster Hendrik"],
		[st.get("vos", null), "vos", "Deliver Cargo — Vos" if not GameState.cargo_delivered else "Speak — Quartermaster Vos"],
		[st.get("clara_rope", null), "clara", "Speak — Clara"],
		[st.get("clara_home", null), "clara_home", "Speak — Clara"],
		[st.get("baker", null), "baker", "Speak — Baker Pieter"],
		[st.get("herald", null), "herald", "Listen — Church Inquisitor"],
		[st.get("jan", null), "jan", "Speak — Dockhand Jan"],
		[st.get("piet", null), "piet", "Speak — Dockhand Piet"],
		[st.get("willem", null), "willem", "Speak — Uncle Willem"],
	]:
		var n = pair[0]
		if n != null and is_instance_valid(n) and n.visible:
			var rn := _is_looking_toward((n as Node3D).global_position, player, 2.45)
			if bool(rn["ok"]):
				candidates.append({"id": str(pair[1]), "label": str(pair[2]), "score": float(rn["dist"]) + (1.0 - float(rn["dot"])) * 0.9, "npc": n})

	if candidates.is_empty():
		return {}
	var best: Dictionary = candidates[0]
	var best_score: float = float(best["score"])
	for i in range(1, candidates.size()):
		var sc: float = float(candidates[i]["score"])
		if sc < best_score:
			best_score = sc
			best = candidates[i]
	return best


func _update_interact_prompt() -> void:
	var ui = _ui()
	var d = _director()
	var blocked: bool = (ui != null and ui.is_blocking_gameplay())
	var dbg_hidden: bool = false
	if d != null and "debug_mode" in d and d.debug_mode != null:
		dbg_hidden = bool(d.debug_mode.ui_hidden) or bool(d.debug_mode.is_modal_open())
	if blocked or dbg_hidden or _ship_intro_active or _sleep_active:
		if _prompt_panel != null:
			_prompt_panel.visible = false
		_nearest_interact = {}
		return
	_nearest_interact = _get_nearest_interactable()
	if _prompt_panel != null and _prompt_lbl != null:
		if _nearest_interact.is_empty():
			_prompt_panel.visible = false
		else:
			_prompt_lbl.text = "[E] %s" % str(_nearest_interact["label"])
			_prompt_panel.visible = true


func try_interact() -> bool:
	if _ship_intro_active or _sleep_active:
		return false
	var target: Dictionary = _nearest_interact
	if target.is_empty():
		target = _get_nearest_interactable()
	if target.is_empty():
		return false
	var id := str(target.get("id", ""))
	var ui = _ui()

	match id:
		"moor":
			if ui != null and ui.has_method("open_knot_minigame") and DisplayServer.get_name() != "headless":
				ui.open_knot_minigame("clove_hitch", func(_kid): complete_mooring())
			else:
				complete_mooring()
			return true

		"noticeboard":
			GameState.bruges_noticeboard_read = true
			SoundManager.play_journal()
			if ui != null:
				ui.show_parchment_note(
					"Bruges Harbor Ordinance & Bounties",
					"[b]BY ORDER OF THE HOLY INQUISITION[/b]\n\n"
					+ "• Five silver groats for any slain wyrm-hide brought to Steenstraat.\n"
					+ "• [b]TWENTY gold florins[/b] for any living dragon delivered in iron chains.\n"
					+ "• Severe penalties for Ropewalk spinners supplying greased hemp to outlawed riders.\n\n"
					+ "[i]Tacked beside the decree on faded grey paper:[/i]\n"
					+ "\"Missing near Old Heverlee, four winters past — two Hunter Guilders of Louvain.\"",
					"Magistrate's Wax Seal — Port of Bruges"
				)
			return true

		"shuttle":
			_collect_shuttle_pouch()
			return true

		"knot_clue":
			inspect_knot_clue()
			return true

		"bed":
			_start_sleep_cutscene()
			return true

		"barge":
			return false # Let SeamlessOverworld3D handle the shared barge portal dialogue cleanly

		"hendrick":
			if ui != null:
				if not GameState.ship_moored:
					ui.show_dialogue([
						{"speaker": "Shipmaster Hendrik", "portrait": "portrait_shipmaster.png", "text": "Mind that bow cleat first, then haul the herring crate up to Quartermaster Vos by the crane."}
					])
				else:
					ui.show_dialogue([
						{"speaker": "Shipmaster Hendrik", "portrait": "portrait_shipmaster.png", "text": "Clean hitch, %s. Plank's down—get that salt-herring crate up to Vos before he docks our tally." % GameState.player_name}
					])
			return true

		"vos":
			if not GameState.cargo_delivered:
				deliver_herring_crate()
			elif ui != null:
				ui.show_dialogue([
					{"speaker": "Quartermaster Vos", "portrait": "portrait_quartermaster.png", "text": "Warehouse is tallied for the night. Safe walk home to Willem's, boy."}
				])
			return true

		"clara", "clara_home":
			if GameState.shuttle_pouch_recovered and not GameState.clara_gift_received:
				GameState.clara_gift_received = true
				GameState.add_item("Louvain Beeswax & Thimble")
				SoundManager.play_chime()
				if ui != null:
					ui.show_dialogue([
						{"speaker": GameState.player_name, "portrait": "portrait_boy_neutral.png", "text": "Here—fished this out of the eddy by the north pilings. Yours?"},
						{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "My oilskin pouch! Mother's Louvain brass thimble was still inside. Keep it, %s, and rub this beeswax into your hemp." % GameState.player_name},
					])
			elif id == "clara" and ui != null:
				GameState.visited_clara = true
				ui.show_dialogue([
					{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "You smell like salt herring, %s. Swing by Baker Pieter's for a warm loaf before you head home to Willem." % GameState.player_name, "choices": BurnoutDialogueDataScript.get_port_clara_choices()}
				])
			elif ui != null:
				GameState.talked_to_sister_home = true
				ui.show_dialogue([
					{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "Sit by the fire a spell—pottage is still hot. Dawn tide doesn't wait for sore shoulders, %s." % GameState.player_name}
				])
			return true

		"baker":
			if not GameState.bought_bread:
				GameState.bought_bread = true
				GameState.add_item("Warm Rye Loaf")
				SoundManager.play_chime()
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Baker Pieter", "portrait": "portrait_baker.png", "text": "Fresh from the brick oven. Tell Willem I cut the crust thick for you two."}
				])
			return true

		"herald":
			GameState.heard_herald = true
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Church Inquisitor", "portrait": "portrait_inquisitor.png", "text": "Twenty gold florins for any living wyrm chained and brought to the Steenstraat gate! Turn your eyes to the dunes, citizens!"}
				])
			return true

		"jan":
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Dockhand Jan", "portrait": "portrait_quartermaster.png", "text": "Current sucked a coil of Clara's brass shuttles off the north piling earlier today. Mind the quay edge."}
				])
			return true

		"piet":
			if ui != null:
				ui.show_dialogue([
					{"speaker": "Dockhand Piet", "portrait": "portrait_uncle.png", "text": "Seen iron-helmeted Watchmen unloading fresh ballista bolts on the east pier. Something's flying past the dunes at night."}
				])
			return true

		"willem":
			if ui != null:
				if GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA:
					ui.show_dialogue([
						{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Check by the threshold—something caught on the sill when the door swung open!"}
					])
				else:
					GameState.talked_to_uncle_home = true
					ui.show_dialogue([
						{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Saw the Church herald whipping up a crowd by the square again. Keep clear of his pulpit, %s." % GameState.player_name},
						{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Folks in Louvain swore a dragon caught your parents in Old Heverlee, yet your father's iron quiver came home sheared by forged steel."}
					])
			return true

	return false
