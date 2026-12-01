class_name HatchlingCompanion
extends Node2D

## Growing Golden Dragon companion controller across Stages 1-4 (Book II+).
## Handles spring follower physics, Assist/Stay/Sling AI postures [X],
## active Dragon Command [R], Gold-Sense chimes, and automatic stuck-time
## Mind-Voice telepathic hints (no hint button).

signal posture_changed(new_posture: String)
signal command_triggered(action_kind: String, origin: Vector2, target_pos: Vector2, stage: int)
signal eat_finished

const DragonFlightAirliftHelperScript := preload("res://scripts/systems/DragonFlightAirliftHelper.gd")

var assets = null
var player: CharacterBody2D = null
var ui: CanvasLayer = null
var region = null
var flight_helper = DragonFlightAirliftHelperScript.new()

var facing: Vector2 = Vector2.DOWN
var walk_phase: float = 0.0
var _idle_t: float = 0.0
var is_moving: bool = false
var stay_pos: Vector2 = Vector2.ZERO
var _active_pulse_t: float = 0.0
var _active_pulse_kind: String = ""
var _pulse_origin: Vector2 = Vector2.ZERO
var _pulse_target: Vector2 = Vector2.ZERO
var _pulse_aim: Vector2 = Vector2.DOWN
var _ember_motes: Array[Dictionary] = []
var _vent_crawl_t: float = 0.0
var _vent_return_pos: Vector2 = Vector2.ZERO
var _command_cooldown: float = 0.0
var _gold_sense_cd: float = 0.0
var _gold_sense_glow: float = 0.0

# Approach -> Ember-Spew command state machine
var _cmd_phase: String = "" # "" | "approach" | "spew"
var _cmd_timer: float = 0.0
var _cmd_stand_pos: Vector2 = Vector2.ZERO
var _cmd_target_pos: Vector2 = Vector2.ZERO
var _cmd_aim: Vector2 = Vector2.DOWN
var _cmd_kind: String = ""
var _cmd_has_region_target: bool = false
var _cmd_fired: bool = false
var _spew_emit_acc: float = 0.0

# Campfire / Ration Eating animation state
var _eat_active: bool = false
var _eat_t: float = 0.0
var _eat_stage: int = 0
var _eat_morsel_start: Vector2 = Vector2.ZERO
var _eat_morsel_pos: Vector2 = Vector2.ZERO
var _eat_stand_pos: Vector2 = Vector2.ZERO
var _eat_done_cb: Callable = Callable()

# Automatic stuck-time telepathic hint monitor
var _hint_context_id: String = ""
var _hint_lines: Array = []
var _hint_world_pos: Vector2 = Vector2.ZERO
var _hint_threshold: float = 28.0
var _hint_stall_t: float = 0.0
var _hint_tier_shown: int = 0
var _hint_cooldown: float = 0.0
var _nudge_marker_t: float = 0.0


func setup(assets_ref, player_ref: CharacterBody2D, ui_ref: CanvasLayer, region_ref = null) -> void:
	assets = assets_ref
	player = player_ref
	ui = ui_ref
	region = region_ref
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 9
	if player != null:
		global_position = player.global_position - player.facing * 32.0
		stay_pos = global_position
	if not GameState.state_updated.is_connected(notify_progress):
		GameState.state_updated.connect(notify_progress)


func is_companion_enabled() -> bool:
	return GameState.active_companion_stage >= 1 and GameState.active_perspective == "boy"


func is_concealed_in_sling() -> bool:
	return is_companion_enabled() and GameState.companion_posture == "sling"


func _to_region_local(world_pos: Vector2) -> Vector2:
	if region != null and bool(region.get("open_world_mounted")) and region.has_method("to_local_2d"):
		return region.to_local_2d(world_pos)
	return world_pos


func _to_region_world(local_pos: Vector2) -> Vector2:
	if region != null and bool(region.get("open_world_mounted")) and region.has_method("to_world_2d"):
		return region.to_world_2d(local_pos)
	return local_pos


func set_hint_context(context_id: String, lines: Array, focus_pos: Vector2 = Vector2.ZERO, threshold_sec: float = 28.0) -> void:
	var w_focus: Vector2 = _to_region_world(focus_pos) if focus_pos != Vector2.ZERO else Vector2.ZERO
	if _hint_context_id == context_id:
		_hint_lines = lines
		_hint_world_pos = w_focus
		_hint_threshold = maxf(8.0, threshold_sec)
		return
	_hint_context_id = context_id
	_hint_lines = lines
	_hint_world_pos = w_focus
	_hint_threshold = maxf(8.0, threshold_sec)
	_hint_stall_t = 0.0
	_hint_tier_shown = 0
	_hint_cooldown = 4.0


func clear_hint_context(preserve_mount: bool = false) -> void:
	_hint_context_id = ""
	_hint_lines = []
	_hint_stall_t = 0.0
	_hint_tier_shown = 0
	_vent_crawl_t = 0.0
	_vent_return_pos = Vector2.ZERO
	_cmd_phase = ""
	_cmd_timer = 0.0
	_eat_active = false
	_eat_done_cb = Callable()
	_ember_motes.clear()
	var keep_mount: bool = preserve_mount or (region != null and bool(region.get("open_world_mounted")))
	if not keep_mount and flight_helper != null:
		flight_helper.force_clear_mount(self)


func is_mounted() -> bool: return flight_helper != null and flight_helper.mounted
func get_altitude_px() -> float: return flight_helper.altitude_px if flight_helper != null else 0.0
func toggle_mount() -> bool: return flight_helper != null and flight_helper.toggle_mount(self)
func trigger_wing_gust() -> Dictionary: return flight_helper.trigger_wing_gust(self) if flight_helper != null else {"ok": false, "affected": 0}
func trigger_claw_grab() -> bool: return flight_helper != null and flight_helper.trigger_claw_grab_or_drop(self)


func notify_progress() -> void:
	_hint_stall_t = 0.0
	_hint_cooldown = maxf(_hint_cooldown, 6.0)


func handle_input(event: InputEvent) -> bool:
	if not is_companion_enabled() or player == null:
		return false
	if ui != null and ui.is_blocking_gameplay():
		return false
	if region != null and not region.uses_standard_player_movement():
		return false

	var pkc := KEY_NONE
	if event is InputEventKey:
		var kev := event as InputEventKey
		pkc = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode

	if is_mounted():
		if event is InputEventKey and event.pressed:
			if pkc == KEY_Q or pkc == KEY_E:
				return true
			if not event.echo:
				if pkc == KEY_U or pkc == KEY_SPACE:
					toggle_mount()
					queue_redraw()
					return true
				if pkc == KEY_Z and GameState.max_companion_stage > 1:
					if event.shift_pressed:
						flight_helper.compress_to_hatchling(self)
					else:
						var ns_m := GameState.cycle_companion_stage()
						flight_helper.on_stage_shifted(self, ns_m)
						_gold_sense_glow = 0.85
						SoundManager.play_dragon_purr() if ns_m == 1 else SoundManager.play_dragon_cry()
					queue_redraw()
					return true
		if event.is_action_pressed("dodge"):
			flight_helper.cycle_altitude(self)
			queue_redraw()
			return true
		if event.is_action_pressed("rope_action"):
			flight_helper.trigger_claw_grab_or_drop(self)
			queue_redraw()
			return true
		if event.is_action_pressed("dragon_command"):
			flight_helper.trigger_mounted_flame(self)
			queue_redraw()
			return true
		if event.is_action_pressed("dragon_posture"):
			flight_helper.trigger_dive_slam(self)
			queue_redraw()
			return true
		var mb_claw := (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT and (event as InputEventMouseButton).pressed)
		if mb_claw:
			flight_helper.trigger_claw_grab_or_drop(self)
			queue_redraw()
			return true
		var mb_gust := (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (event as InputEventMouseButton).pressed)
		if event.is_action_pressed("knife_attack") or mb_gust:
			flight_helper.trigger_wing_gust(self)
			queue_redraw()
			return true
		return false

	if event.is_action_pressed("dragon_posture") and _cmd_phase == "" and not _eat_active:
		var np := GameState.cycle_companion_posture()
		if np == "stay":
			stay_pos = global_position
		elif np == "assist" and GameState.companion_posture == "assist":
			if global_position.distance_to(player.global_position) > 420.0:
				global_position = player.global_position - player.facing * 28.0
		_gold_sense_glow = 0.65
		SoundManager.play_blip(1.45 if np != "sling" else 0.92)
		emit_signal("posture_changed", np)
		queue_redraw()
		return true

	if event.is_action_pressed("dragon_command") and _command_cooldown <= 0.0:
		trigger_command()
		return true
	if event is InputEventKey and event.pressed and not event.echo and pkc == KEY_K and GameState.active_companion_stage >= 2 and _cmd_phase == "" and not _eat_active:
		flight_helper.trigger_wing_gust(self)
		queue_redraw()
		return true
	if event is InputEventKey and event.pressed and not event.echo and pkc == KEY_U and GameState.active_companion_stage >= 3 and _cmd_phase == "" and not _eat_active:
		if not (region.has_method("is_rage_driving") and region.is_rage_driving()):
			toggle_mount()
			queue_redraw()
			return true
	if event is InputEventKey and event.pressed and not event.echo and pkc == KEY_Z and GameState.max_companion_stage > 1 and _cmd_phase == "" and not _eat_active:
		if event.shift_pressed:
			if GameState.active_companion_stage > 1:
				flight_helper.compress_to_hatchling(self)
			else:
				flight_helper.expand_to_max_stage(self)
		else:
			var ns := GameState.cycle_companion_stage()
			flight_helper.on_stage_shifted(self, ns)
			SoundManager.play_dragon_purr() if ns == 1 else SoundManager.play_dragon_cry()
		_gold_sense_glow = 0.85
		queue_redraw()
		return true
	return false


func trigger_command() -> void:
	if player == null or _vent_crawl_t > 0.0 or _cmd_phase != "" or _eat_active:
		return
	var pf: Vector2 = player.facing
	var aim: Vector2 = pf.normalized() if pf.length_squared() > 0.01 else Vector2.DOWN
	if GameState.companion_posture == "sling":
		GameState.set_companion_posture("assist")
		global_position = player.global_position + aim * 12.0
	var stage := GameState.active_companion_stage

	var default_kind := _command_kind_for_stage(stage)
	var reach: float = 72.0 + float(stage) * 16.0
	var origin: Vector2 = global_position
	var raw_target: Vector2 = player.global_position + aim * reach
	var tinfo: Dictionary = {}
	if region != null and region.has_method("find_dragon_command_target"):
		tinfo = region.find_dragon_command_target(_to_region_local(origin), _to_region_local(raw_target), aim, stage)

	_cmd_fired = false
	_spew_emit_acc = 0.0
	if not tinfo.is_empty():
		_cmd_has_region_target = true
		_cmd_target_pos = _to_region_world(Vector2(tinfo["target_pos"]))
		_cmd_kind = String(tinfo.get("kind", default_kind))
		var default_stand: Vector2 = _cmd_target_pos - (_cmd_target_pos - origin).normalized() * 24.0
		_cmd_stand_pos = _to_region_world(Vector2(tinfo["stand_pos"])) if tinfo.has("stand_pos") else default_stand
		var ta := _cmd_target_pos - _cmd_stand_pos
		_cmd_aim = ta.normalized() if ta.length_squared() > 0.01 else aim
	else:
		_cmd_has_region_target = false
		_cmd_kind = default_kind
		_cmd_stand_pos = player.global_position + aim * 26.0
		_cmd_target_pos = _cmd_stand_pos + aim * reach
		_cmd_aim = aim

	_command_cooldown = 0.85
	# If target is already right in front of snout (`<= 9px`), skip travel and begin spew immediately
	if global_position.distance_to(_cmd_stand_pos) <= 9.0:
		global_position = _cmd_stand_pos
		_begin_command_action()
	else:
		_cmd_phase = "approach"
		_cmd_timer = 0.45
		facing = (_cmd_stand_pos - global_position).normalized()
	queue_redraw()


func _begin_command_action() -> void:
	var stage := GameState.active_companion_stage
	facing = _cmd_aim
	_pulse_origin = global_position
	_pulse_target = _cmd_target_pos
	_pulse_aim = _cmd_aim
	_active_pulse_kind = _cmd_kind

	if _cmd_kind == "vent_crawl":
		_cmd_phase = ""
		if region != null and region.has_method("on_dragon_command"):
			region.on_dragon_command(_to_region_local(_cmd_stand_pos), _to_region_local(_cmd_target_pos), _cmd_aim, stage)
			notify_progress()
		_vent_crawl_t = float(region.get_vent_crawl_duration()) if (region != null and region.has_method("get_vent_crawl_duration")) else 1.25
		var raw_ret: Vector2 = Vector2(region.get_vent_return_pos()) if (region != null and region.has_method("get_vent_return_pos")) else Vector2.ZERO
		_vent_return_pos = _to_region_world(raw_ret) if raw_ret != Vector2.ZERO else Vector2.ZERO
		_active_pulse_t = 0.0
		_ember_motes.clear()
		_command_cooldown = _vent_crawl_t + 0.12
		SoundManager.play_hatch_chirp()
		emit_signal("command_triggered", _cmd_kind, _pulse_origin, _pulse_target, stage)
		queue_redraw()
		return

	_cmd_phase = "spew"
	_cmd_timer = 0.36
	_spew_emit_acc = 0.0
	_active_pulse_t = 0.44
	is_moving = false
	if _cmd_kind == "dry_cough":
		_spawn_breath_motes("dry_cough", _cmd_aim)
		SoundManager.play_blip(1.38)
	elif _cmd_kind == "ember_puff":
		_spawn_aimed_ember_stream(_cmd_aim, _cmd_target_pos, 5)
		SoundManager.play_oven_crackle()
		SoundManager.play_hatch_chirp()
	else:
		_spawn_breath_motes(_cmd_kind, _cmd_aim)
		SoundManager.play_chime()
	if not _cmd_has_region_target:
		if _cmd_kind == "resonance_lunge" and flight_helper != null:
			flight_helper.execute_stage2_guard_tackle(self)
		emit_signal("command_triggered", _cmd_kind, _pulse_origin, _pulse_target, stage)
	queue_redraw()


func _spawn_aimed_ember_stream(aim: Vector2, target_pos: Vector2, count: int) -> void:
	var snout := aim * 12.0 + Vector2(0.0, -9.0)
	var to_t := to_local(target_pos) - snout
	var travel_dir := to_t.normalized() if to_t.length_squared() > 0.01 else aim
	var base_ang := travel_dir.angle()
	var dist := clampf(to_t.length(), 28.0, 96.0)
	for i in range(count):
		var a := base_ang + randf_range(-0.22, 0.22)
		var spd := randf_range(maxf(80.0, dist * 2.2), maxf(135.0, dist * 3.6))
		var ml := randf_range(0.22, 0.36)
		var col := Color(0.98, 0.86, 0.34, 0.95) if (i % 2 == 0) else Color(0.94, 0.46, 0.16, 0.95)
		_ember_motes.append({
			"pos": snout + Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0)),
			"vel": Vector2(cos(a), sin(a)) * spd,
			"life": ml,
			"max_life": ml,
			"sz": randf_range(1.8, 3.0),
			"col": col,
			"smoke": false,
		})
	_ember_motes.append({
		"pos": snout,
		"vel": travel_dir * randf_range(38.0, 62.0),
		"life": 0.38,
		"max_life": 0.38,
		"sz": randf_range(2.6, 3.8),
		"col": Color(0.46, 0.42, 0.40, 0.42),
		"smoke": true,
	})


func play_eat_animation(fire_pos: Vector2 = Vector2.ZERO, on_done: Callable = Callable()) -> void:
	if player == null:
		if on_done.is_valid():
			on_done.call()
		return
	var p_face: Vector2 = player.facing
	if GameState.companion_posture == "sling":
		GameState.set_companion_posture("assist")
		global_position = player.global_position + p_face * 12.0
	_cmd_phase = ""
	_vent_crawl_t = 0.0
	_eat_done_cb = on_done
	_eat_active = true
	_eat_t = 0.0
	_eat_stage = 0
	var to_fire: Vector2 = p_face
	if fire_pos != Vector2.ZERO:
		to_fire = _to_region_world(fire_pos) - player.global_position
	var side_sign := 1.0 if (to_fire.x >= -4.0) else -1.0
	if absf(to_fire.x) < 6.0 and global_position.x > player.global_position.x:
		side_sign = 1.0
	_eat_morsel_start = player.global_position + Vector2(side_sign * 4.0, -14.0)
	_eat_morsel_pos = player.global_position + Vector2(side_sign * 26.0, 6.0)
	_eat_stand_pos = _eat_morsel_pos + Vector2(-side_sign * 13.0 if global_position.x < _eat_morsel_pos.x else side_sign * 13.0, -1.0)
	# Ensure dragonet always approaches from opposite side of meat vs Boy if clear
	if absf(_eat_stand_pos.x - player.global_position.x) < 16.0:
		_eat_stand_pos = _eat_morsel_pos + Vector2(side_sign * 14.0, 0.0)
	facing = (_eat_morsel_pos - _eat_stand_pos).normalized()
	_ember_motes.clear()
	SoundManager.play_ui_click()
	queue_redraw()


func _command_kind_for_stage(stage: int) -> String:
	if stage >= 3:
		return "golden_flame"
	if stage == 2:
		return "resonance_lunge"
	if GameState.brabant_hatched and GameState.hatchling_fed_count == 0 and GameState.current_step == GameState.QuestStep.BOOK2_BRABANT_FENS and not GameState.post_leuven_flipped:
		return "dry_cough"
	return "ember_puff"


func _spawn_breath_motes(kind: String, aim: Vector2) -> void:
	_ember_motes.clear()
	if kind != "ember_puff" and kind != "dry_cough":
		return
	var snout := aim * 11.0 + Vector2(0.0, -10.0)
	var base_ang := aim.angle()
	if kind == "dry_cough":
		for i in range(4):
			var a := base_ang + randf_range(-0.48, 0.48)
			var spd := randf_range(18.0, 34.0)
			var ml := randf_range(0.28, 0.40)
			_ember_motes.append({"pos": snout, "vel": Vector2(cos(a), sin(a)) * spd, "life": ml, "max_life": ml, "sz": randf_range(2.2, 3.6), "col": Color(0.58, 0.60, 0.64, 0.52), "smoke": true})
		return
	for i in range(9):
		var a := base_ang + randf_range(-0.42, 0.42)
		var spd := randf_range(34.0, 78.0)
		var ml := randf_range(0.26, 0.44)
		var col := Color(0.98, 0.84, 0.34, 0.95) if (i % 2 == 0) else Color(0.92, 0.46, 0.16, 0.95)
		_ember_motes.append({"pos": snout, "vel": Vector2(cos(a), sin(a)) * spd, "life": ml, "max_life": ml, "sz": randf_range(1.6, 2.8), "col": col, "smoke": false})
	for i in range(3):
		var sa := base_ang + randf_range(-0.32, 0.32)
		var sspd := randf_range(22.0, 42.0)
		_ember_motes.append({"pos": snout, "vel": Vector2(cos(sa), sin(sa)) * sspd, "life": 0.42, "max_life": 0.42, "sz": randf_range(2.8, 4.2), "col": Color(0.46, 0.42, 0.40, 0.42), "smoke": true})


func step(delta: float) -> void:
	var enabled := is_companion_enabled()
	visible = enabled
	if not enabled or player == null:
		return

	_command_cooldown = maxf(0.0, _command_cooldown - delta)
	_active_pulse_t = maxf(0.0, _active_pulse_t - delta)
	_gold_sense_cd = maxf(0.0, _gold_sense_cd - delta)
	_gold_sense_glow = maxf(0.0, _gold_sense_glow - delta)
	_nudge_marker_t = maxf(0.0, _nudge_marker_t - delta)
	_hint_cooldown = maxf(0.0, _hint_cooldown - delta)
	if flight_helper != null:
		flight_helper.step_timers(delta)

	for i in range(_ember_motes.size() - 1, -1, -1):
		var m: Dictionary = _ember_motes[i]
		m["life"] = float(m["life"]) - delta
		m["vel"] = Vector2(m["vel"]) * maxf(0.0, 1.0 - delta * 2.8) + Vector2(0.0, -22.0 * delta)
		m["pos"] = Vector2(m["pos"]) + Vector2(m["vel"]) * delta
		if float(m["life"]) <= 0.0:
			_ember_motes.remove_at(i)

	if is_mounted():
		flight_helper.step_mounted(self, delta)
		queue_redraw()
		return

	if _vent_crawl_t > 0.0:
		_vent_crawl_t = maxf(0.0, _vent_crawl_t - delta)
		if _vent_crawl_t <= 0.0:
			global_position = _vent_return_pos if _vent_return_pos != Vector2.ZERO else (player.global_position - player.facing * 26.0)
			_vent_return_pos = Vector2.ZERO
			_gold_sense_glow = 0.65
		queue_redraw()
		return

	if _eat_active:
		_step_eating(delta)
		queue_redraw()
		return

	if _cmd_phase != "":
		_step_command_sequence(delta)
		queue_redraw()
		return

	_update_follow_movement(delta)
	_step_gold_sense()
	_step_automatic_hint(delta)
	queue_redraw()


func _step_command_sequence(delta: float) -> void:
	_cmd_timer -= delta
	if _cmd_phase == "approach":
		var diff := _cmd_stand_pos - global_position
		var dist := diff.length()
		if dist <= 6.0 or _cmd_timer <= 0.0:
			global_position = _cmd_stand_pos
			_begin_command_action()
		else:
			var step_d := minf(dist, 240.0 * delta)
			global_position += diff.normalized() * step_d
			facing = diff.normalized()
			is_moving = true
			walk_phase += delta * 15.0
	elif _cmd_phase == "spew":
		is_moving = false
		facing = _cmd_aim
		if _cmd_kind == "ember_puff" and _cmd_timer > 0.12:
			_spew_emit_acc += delta
			if _spew_emit_acc >= 0.045:
				_spew_emit_acc = 0.0
				_spawn_aimed_ember_stream(_cmd_aim, _cmd_target_pos, 3)
		if not _cmd_fired and _cmd_timer <= 0.22:
			_cmd_fired = true
			if _cmd_has_region_target and region != null and region.has_method("on_dragon_command"):
				var handled := bool(region.on_dragon_command(_to_region_local(_cmd_stand_pos), _to_region_local(_cmd_target_pos), _cmd_aim, GameState.active_companion_stage))
				if handled:
					notify_progress()
				emit_signal("command_triggered", _cmd_kind, _pulse_origin, _cmd_target_pos, GameState.active_companion_stage)
		if _cmd_timer <= 0.0:
			_cmd_phase = ""
			if GameState.companion_posture == "stay":
				stay_pos = global_position


func _step_eating(delta: float) -> void:
	var prev_t := _eat_t
	_eat_t += delta
	if _eat_t < 0.34:
		var diff := _eat_stand_pos - global_position
		var dist := diff.length()
		if dist > 2.5:
			global_position += diff.normalized() * minf(dist, 220.0 * delta)
			facing = diff.normalized()
			is_moving = true
			walk_phase += delta * 15.0
		else:
			facing = (_eat_morsel_pos - _eat_stand_pos).normalized()
			is_moving = false
	else:
		is_moving = false
		facing = (_eat_morsel_pos - _eat_stand_pos).normalized()

	for t_hit in [0.42, 0.78, 1.14]:
		if prev_t < t_hit and _eat_t >= t_hit:
			if t_hit < 1.0:
				SoundManager.play_dragon_chomp()
			else:
				SoundManager.play_dragon_purr()
			var m_loc := to_local(_eat_morsel_pos)
			for _c in range(6):
				var ang := randf() * TAU
				var spd := randf_range(16.0, 48.0)
				_ember_motes.append({
					"pos": m_loc + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 2.0)),
					"vel": Vector2(cos(ang), sin(ang) - 0.5) * spd,
					"life": 0.35, "max_life": 0.35, "sz": randf_range(1.6, 2.6),
					"col": Color(0.86, 0.32, 0.24, 0.95), "smoke": false,
				})
	if prev_t < 1.40 and _eat_t >= 1.40:
		SoundManager.play_hatch_chirp()
		var n_loc := facing * 10.0 + Vector2(0.0, -10.0)
		for i in range(6):
			var sa := randf_range(-PI * 0.85, -PI * 0.15)
			_ember_motes.append({
				"pos": n_loc,
				"vel": Vector2(cos(sa), sin(sa)) * randf_range(18.0, 44.0),
				"life": 0.45, "max_life": 0.45, "sz": randf_range(1.8, 2.8),
				"col": Color(0.98, 0.82, 0.32, 0.95) if (i % 2 == 0) else Color(0.94, 0.50, 0.18, 0.95),
				"smoke": false,
			})
	if _eat_t >= 1.72:
		_eat_active = false
		if GameState.companion_posture == "stay":
			stay_pos = global_position
		emit_signal("eat_finished")
		var cb := _eat_done_cb
		_eat_done_cb = Callable()
		if cb.is_valid():
			cb.call()


func _update_follow_movement(delta: float) -> void:
	if GameState.companion_posture == "sling":
		global_position = player.global_position + Vector2(0.0, -4.0)
		is_moving = false
		return

	if GameState.companion_posture == "stay":
		if global_position.distance_to(player.global_position) > 640.0:
			global_position = player.global_position - player.facing * 32.0
			stay_pos = global_position
		else:
			global_position = stay_pos
		is_moving = false
		_idle_t += delta * 2.0
		return

	if player.winch_dash_active:
		global_position = player.global_position + Vector2(0.0, -18.0)
		facing = player.facing
		is_moving = false
		_idle_t += delta * 2.0
		return

	var pf: Vector2 = player.facing
	var side := Vector2(-pf.y, pf.x) * 14.0
	var desired: Vector2 = player.global_position - pf * 30.0 + side
	var diff: Vector2 = desired - global_position
	var dist: float = diff.length()
	if dist > 420.0:
		global_position = desired
		is_moving = false
		_idle_t += delta * 2.0
	elif dist > 10.0:
		var spd := clampf(dist * 4.6, 86.0, 195.0)
		global_position += diff.normalized() * minf(dist, spd * delta)
		facing = diff.normalized()
		is_moving = true
		walk_phase += delta * 8.5
	else:
		is_moving = false
		_idle_t += delta * 2.0


func _step_gold_sense() -> void:
	if region == null or not region.has_method("get_gold_sense_targets"):
		return
	var is_ow: bool = bool(region.get("open_world_mounted"))
	var targets: Array = region.get_gold_sense_targets()
	for tp in targets:
		if tp is Vector2:
			var world_tp: Vector2 = region.to_world_2d(tp) if is_ow else tp
			if global_position.distance_to(world_tp) < 210.0:
				_gold_sense_glow = maxf(_gold_sense_glow, 0.55)
				if _gold_sense_cd <= 0.0:
					_gold_sense_cd = 4.5
					SoundManager.play_blip(1.65)
				break


func _step_automatic_hint(delta: float) -> void:
	if not GameState.hints_enabled:
		return
	if _hint_context_id.is_empty() or _hint_lines.is_empty():
		return
	if ui != null and ui.is_blocking_gameplay():
		return
	if _hint_cooldown > 0.0 or player.knife_timer > 0.0 or player.dodge_timer > 0.0:
		return

	_hint_stall_t += delta
	if _hint_stall_t < _hint_threshold:
		return

	_hint_stall_t = 0.0
	_hint_cooldown = 40.0

	# Pre-telepathy or mute early Act I: subtle golden visual flare + soft chirp instead of words
	var stage := maxi(GameState.active_companion_stage, GameState.max_companion_stage)
	var can_speak := stage >= 2 or GameState.dragon_bond >= 15
	if not can_speak:
		_gold_sense_glow = 1.4
		_nudge_marker_t = 2.2
		SoundManager.play_blip(1.55)
		return

	if _hint_tier_shown < _hint_lines.size():
		var idx := mini(_hint_tier_shown, _hint_lines.size() - 1)
		_hint_tier_shown += 1
		var line_text := str(_hint_lines[idx])
		if ui != null and not line_text.is_empty():
			ui.show_dialogue([
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": line_text,
				}
			], Callable())


func _draw() -> void:
	if not is_companion_enabled() or _vent_crawl_t > 0.0:
		return
	if region != null and region.has_method("is_hd2d_stage_visible") and bool(region.is_hd2d_stage_visible()):
		return

	if GameState.companion_posture == "sling":
		# Worn sling visual is rendered natively on PlayerBoy.sling_sprite; only render Gold-Sense pulse rings here.
		if _gold_sense_glow > 0.0:
			var pulse_r := 14.0 + (1.0 - fmod(_gold_sense_glow, 1.0)) * 12.0
			draw_arc(Vector2(0, -8), pulse_r, 0.0, TAU, 20, Color(0.98, 0.82, 0.32, clampf(_gold_sense_glow, 0.0, 0.75)), 1.6)
		return

	var stage := clampi(GameState.active_companion_stage, 1, 4)
	var sprefix := "dragon_gold_s%d" % stage
	var fh = flight_helper
	var is_mounted: bool = fh != null and bool(fh.mounted)
	var alt_lift: float = float(fh.altitude_px) if (is_mounted and fh != null) else 0.0
	var walk_mod := 2 if stage == 1 else 4
	var step_idx := 0
	var bob := 0.0
	if is_moving:
		step_idx = int(floor(walk_phase * 1.4)) % walk_mod
		bob = -2.2 * absf(sin(walk_phase * 0.6))
	else:
		bob = -1.2 + sin(_idle_t * 1.45) * 1.9
		step_idx = 1 if fmod(_idle_t * 0.48, 1.0) > 0.68 else 0

	var tackle_hop := 0.0
	var tackle_t := float(fh.tackle_anim_t) if fh != null else 0.0
	if tackle_t > 0.0 and stage == 2:
		tackle_hop = sin(clampf(1.0 - tackle_t / 0.34, 0.0, 1.0) * PI) * 26.0
	var total_lift: float = alt_lift + tackle_hop

	# Ground shadow + diegetic landing/drop reticle
	if total_lift > 6.0 and fh != null:
		var hdg := float(fh.heading)
		var fdir := Vector2.from_angle(hdg)
		var rdir := Vector2(-fdir.y, fdir.x)
		var flap_span := 0.80 + 0.34 * absf(sin(float(fh.wing_flap_phase) * PI * 0.5))
		var sh_sc := (0.95 + float(stage) * 0.35) * clampf(1.0 - total_lift * 0.0022, 0.68, 1.02)
		var sh_alpha := clampf(0.56 - total_lift * 0.0018, 0.34, 0.56)
		var sh_col := Color(0.04, 0.05, 0.09, sh_alpha)
		var wing_pts := PackedVector2Array([
			fdir * (10.0 * sh_sc),
			fdir * (3.0 * sh_sc) + rdir * (22.0 * sh_sc * flap_span),
			-fdir * (11.0 * sh_sc) + rdir * (14.0 * sh_sc * flap_span),
			-fdir * (18.0 * sh_sc),
			-fdir * (11.0 * sh_sc) - rdir * (14.0 * sh_sc * flap_span),
			fdir * (3.0 * sh_sc) - rdir * (22.0 * sh_sc * flap_span),
		])
		draw_colored_polygon(wing_pts, sh_col)
		var ret_col := Color(0.95, 0.78, 0.38, 0.62)
		if bool(fh.hover_grab_ready) or not str(fh.airlift_kind).is_empty():
			ret_col = Color(1.0, 0.88, 0.32, 0.84)
		elif not bool(fh.can_land_here):
			ret_col = Color(0.90, 0.32, 0.28, 0.56)
		draw_arc(Vector2(0, 2), 14.0 + float(stage) * 3.0, 0.0, TAU, 24, ret_col, 1.8)
		draw_line(Vector2(0, 2), Vector2(0, -total_lift + 4.0), Color(ret_col.r, ret_col.g, ret_col.b, 0.22), 1.2)
	else:
		var shadow_s := clampf(1.0 + bob * 0.03, 0.84, 1.06)
		draw_set_transform(Vector2(0, 2), 0.0, Vector2(shadow_s, 0.45 * shadow_s))
		draw_circle(Vector2.ZERO, 9.0 + float(stage) * 2.2, Color(0.05, 0.06, 0.08, 0.44))
		draw_set_transform(Vector2.ZERO)

	if _gold_sense_glow > 0.0:
		var pulse_r := 14.0 + (1.0 - fmod(_gold_sense_glow, 1.0)) * 12.0
		draw_arc(Vector2(0, -8), pulse_r, 0.0, TAU, 20, Color(0.98, 0.82, 0.32, clampf(_gold_sense_glow, 0.0, 0.75)), 1.6)

	if _nudge_marker_t > 0.0 and _hint_world_pos != Vector2.ZERO:
		var nudge_dir := (_hint_world_pos - global_position).normalized()
		var p_dot := nudge_dir * (18.0 + 6.0 * sin(_nudge_marker_t * 6.0)) + Vector2(0, -10)
		draw_circle(p_dot, 4.5, Color(0.98, 0.84, 0.34, clampf(_nudge_marker_t, 0.0, 0.85)))

	var dir_key := "down"
	var flip_x := false
	var lunge_off := Vector2.ZERO
	if absf(facing.x) > 0.30 and absf(facing.y) > 0.30:
		dir_key = "diag_down" if facing.y >= 0.0 else "diag_up"
		flip_x = facing.x < 0.0
	elif absf(facing.x) > absf(facing.y) * 1.05:
		dir_key = "side"
		flip_x = facing.x < 0.0
	elif facing.y < 0.0:
		dir_key = "up"

	var tex_key := "%s_%s_%d.png" % [sprefix, dir_key, step_idx]
	var swoop_dip := 0.0
	if ((fh != null and float(fh.flame_anim_t) > 0.0) or str(_cmd_phase) == "spew") and stage >= 2:
		var aim_v: Vector2 = Vector2.from_angle(float(fh.heading)) if is_mounted else Vector2(_cmd_aim)
		flip_x = aim_v.x < 0.0
		var ff := 0
		if fh != null and float(fh.flame_anim_t) > 0.0:
			var fp := clampf(1.0 - float(fh.flame_anim_t) / 0.34, 0.0, 1.0)
			ff = 0 if fp < 0.20 else (1 + int(floor(_idle_t * 16.0)) % 2)
		else:
			ff = 1 + int(floor(_idle_t * 14.0)) % 2
		tex_key = "%s_flame_%d.png" % [sprefix, ff]
		lunge_off = aim_v * 4.5
		var adir := aim_v.normalized() if aim_v.length_squared() > 0.01 else facing
		var aper := Vector2(-adir.y, adir.x)
		var snout := Vector2(0, -total_lift - 10.0) + adir * 16.0
		draw_colored_polygon(PackedVector2Array([snout, snout + adir * 44.0 + aper * 14.0, snout + adir * 44.0 - aper * 14.0]), Color(1.0, 0.72, 0.22, 0.56))
	elif fh != null and float(fh.gust_fx_t) > 0.0 and stage >= 2:
		var gp := clampf(1.0 - float(fh.gust_fx_t) / 0.62, 0.0, 1.0)
		var gf := 0 if gp < 0.24 else (1 if gp < 0.65 else 2)
		tex_key = "%s_gust_%d.png" % [sprefix, gf]
		flip_x = Vector2(fh.gust_fx_dir).x < 0.0
	elif fh != null and (float(fh.grab_anim_t) > 0.0 or float(fh.drop_anim_t) > 0.0) and stage >= 2:
		if float(fh.grab_anim_t) > 0.0:
			var gdur: float = maxf(0.01, float(fh.grab_anim_dur))
			var gp2 := clampf(1.0 - float(fh.grab_anim_t) / gdur, 0.0, 1.0)
			var sw_u := sin((gp2 / 0.46) * PI * 0.5) if gp2 < 0.46 else cos(((gp2 - 0.46) / 0.54) * PI * 0.5)
			swoop_dip = maxf(0.0, alt_lift - 4.0) * sw_u
			tex_key = "%s_grab_%d.png" % [sprefix, 0 if gp2 < 0.44 else 1]
			flip_x = cos(float(fh.heading)) < 0.0
		else:
			var gp3 := clampf(1.0 - float(fh.drop_anim_t) / 0.26, 0.0, 1.0)
			tex_key = "%s_grab_%d.png" % [sprefix, 0 if gp3 < 0.55 else 1]
			flip_x = cos(float(fh.heading)) < 0.0
	elif tackle_t > 0.0 and stage == 2:
		var tp := clampf(1.0 - tackle_t / 0.34, 0.0, 1.0)
		tex_key = "dragon_gold_s2_tackle_%d.png" % (0 if tp < 0.50 else 1)
		flip_x = (Vector2(fh.tackle_end_pos) - Vector2(fh.tackle_start_pos)).x < 0.0
	elif _eat_active and _eat_t >= 0.32:
		flip_x = facing.x < 0.0
		var phase_bite := fmod(_eat_t - 0.32, 0.36)
		var is_open := (_eat_t < 1.38) and (phase_bite < 0.17)
		tex_key = "%s_eat_%d.png" % [sprefix, 0 if is_open else 1]
		if is_open:
			lunge_off = facing * 3.0
	elif _cmd_phase == "spew":
		lunge_off = _cmd_aim * 4.0
		if absf(_cmd_aim.x) >= 0.25 or _cmd_aim.y >= 0.0:
			flip_x = _cmd_aim.x < 0.0
			tex_key = "%s_eat_0.png" % sprefix
	elif is_mounted and stage >= 2 and (alt_lift > 6.0 or not str(fh.airlift_kind).is_empty()):
		var hv := Vector2.from_angle(float(fh.heading))
		var f_dir := "down"
		if absf(hv.x) > 0.30 and absf(hv.y) > 0.30:
			f_dir = "diag_down" if hv.y >= 0.0 else "diag_up"
			flip_x = hv.x < 0.0
		elif absf(hv.x) > absf(hv.y) * 1.05:
			f_dir = "side"
			flip_x = hv.x < 0.0
		elif hv.y < 0.0:
			f_dir = "up"
		var f_idx := int(floor(float(fh.wing_flap_phase))) % 4
		var act_verb := "carry" if not str(fh.airlift_kind).is_empty() else "fly"
		tex_key = "%s_%s_%s_%d.png" % [sprefix, act_verb, f_dir, f_idx]

	var tex: Texture2D = null
	if assets != null:
		tex = assets.get_tex_flipped(tex_key) if flip_x else assets.get_tex(tex_key)
	if tex != null:
		const STAGE_SIZES_2D: Array[Vector2] = [Vector2(26, 24), Vector2(44, 38), Vector2(60, 52), Vector2(76, 64)]
		var sz: Vector2 = STAGE_SIZES_2D[stage - 1]
		var pos := Vector2(-sz.x * 0.5, -sz.y + 4.0 + bob - total_lift + swoop_dip) + lunge_off
		draw_texture_rect(tex, Rect2(pos, sz), false)
	else:
		draw_circle(Vector2(0, -8 - total_lift), 8.0, Color(0.24, 0.22, 0.24))
		draw_circle(Vector2(0, -10 - total_lift), 4.0, Color(0.94, 0.76, 0.26))
	if fh != null:
		if float(fh.gust_fx_t) > 0.0:
			var g_dir := Vector2(fh.gust_fx_dir)
			var g_ang: float = g_dir.angle()
			var gp: float = clampf(1.0 - float(fh.gust_fx_t) / 0.62, 0.0, 1.0)
			for gi in range(3):
				var stag := clampf((gp - float(gi) * 0.14) / 0.86, 0.0, 1.0)
				if stag > 0.01:
					draw_arc(to_local(Vector2(fh.gust_fx_origin)), 22.0 + stag * float(fh.gust_fx_range), g_ang - 0.65, g_ang + 0.65, 16, Color(1.0, 0.92, 0.62, (0.85 - float(gi) * 0.22) * (1.0 - stag)), 3.6 - float(gi) * 0.8)
		if float(fh.shift_fx_t) > 0.0:
			var sp: float = 1.0 - float(fh.shift_fx_t) / 0.55
			var sc: Color = Color(fh.shift_fx_color)
			sc.a = 0.85 * (1.0 - sp)
			draw_arc(Vector2(0, -10 - total_lift), 14.0 + sp * 34.0, 0.0, TAU, 24, sc, 3.0)
		if fh.airlift_kind == "prop" and assets != null and not str(fh.airlift_tex).is_empty():
			var ctex: Texture2D = assets.get_tex(str(fh.airlift_tex))
			if ctex != null:
				var gprog_c := clampf(1.0 - float(fh.grab_anim_t) / maxf(0.01, float(fh.grab_anim_dur)), 0.0, 1.0) if float(fh.grab_anim_t) > 0.0 else 1.0
				var cy_cargo := -10.0 if (float(fh.grab_anim_t) > 0.0 and gprog_c < 0.46) else (-total_lift + swoop_dip - 10.0)
				draw_texture_rect(ctex, Rect2(-12.0, cy_cargo, 24.0, 24.0), false)

	# Draw carved meat ration tossed on the ground / flying arc while eating
	if _eat_active and _eat_t < 1.24 and assets != null:
		var meat_tex: Texture2D = assets.get_tex("prop_meat_cut.png")
		if meat_tex != null:
			var mp_world: Vector2 = _eat_morsel_pos
			var arc_y: float = 0.0
			if _eat_t < 0.34:
				var pu := clampf(_eat_t / 0.34, 0.0, 1.0)
				mp_world = _eat_morsel_start.lerp(_eat_morsel_pos, pu)
				arc_y = -sin(pu * PI) * 18.0
			var m_sc := 1.0 if _eat_t < 0.44 else (0.78 if _eat_t < 0.80 else 0.48)
			var mp_loc := to_local(mp_world)
			draw_circle(mp_loc + Vector2(0, 2), 4.5 * m_sc, Color(0.05, 0.06, 0.08, 0.36))
			var m_sz := Vector2(12.0, 12.0) * m_sc
			draw_texture_rect(meat_tex, Rect2(mp_loc - Vector2(m_sz.x * 0.5, m_sz.y - 2.0) + Vector2(0.0, arc_y), m_sz), false)

	for m: Dictionary in _ember_motes:
		var a := clampf(float(m["life"]) / float(m["max_life"]), 0.0, 1.0)
		var col: Color = Color(m["col"])
		col.a *= a
		var mp: Vector2 = Vector2(m["pos"])
		var sz: float = float(m["sz"]) * (1.2 - 0.3 * a if bool(m.get("smoke", false)) else 0.5 + 0.5 * a)
		if bool(m.get("smoke", false)):
			draw_circle(mp, sz, col)
		else:
			draw_rect(Rect2(mp - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), col)

	if _active_pulse_t > 0.0:
		var p := 1.0 - (_active_pulse_t / 0.44)
		if _active_pulse_kind == "ember_puff":
			if p < 0.35:
				var mpos := _pulse_aim * 11.0 + Vector2(0.0, -10.0)
				draw_circle(mpos, 3.2 * (1.0 - p / 0.35), Color(1.0, 0.80, 0.32, 0.85))
		elif _active_pulse_kind == "resonance_lunge":
			var world_loc := to_local(_pulse_origin).lerp(to_local(_pulse_target), minf(1.0, p * 1.4)) + Vector2(0, -8)
			draw_arc(world_loc, 8.0 + p * 18.0, 0.0, TAU, 18, Color(0.98, 0.86, 0.36, 0.85 * (1.0 - p)), 2.2)
		elif _active_pulse_kind == "golden_flame":
			var world_loc := to_local(_pulse_origin).lerp(to_local(_pulse_target), minf(1.0, p * 1.4)) + Vector2(0, -8)
			draw_circle(world_loc, 6.0 + p * 8.0, Color(1.0, 0.84, 0.34, 0.88 * (1.0 - p)))
			draw_arc(world_loc, 9.0 + p * 14.0, 0.0, TAU, 16, Color(1.0, 0.94, 0.62, 0.85 * (1.0 - p)), 2.0)
