extends "res://scripts/regions/RegionBase.gd"

## Uncle Willem & Clara's Cottage Interior (Book I — Chapter 1).
## Evening supper conversation, bedtime cliffhanger, and Misty Dawn missing-Clara threshold clue.

const WillemHouseHD2DStageScript := preload("res://scripts/hd2d/WillemHouseHD2DStage.gd")

var hearth_light: PointLight2D
var hd2d_stage = null

var sleep_cutscene_active: bool = false
var sleep_stage: int = 0
var sleep_t: float = 0.0
var boy_sleeping_in_bed: bool = false
var door_creak_open: float = 0.0
var sleep_sfx_step: int = 0
var willem_pos: Vector2 = Vector2(544, 456)
var clara_visible_in_room: bool = true
var sleep_tint_override: Color = Color(0.76, 0.70, 0.78)
var draft_wisps: Array[Dictionary] = []
var clue_hold_timer: float = 0.0
var dawn_clue_pan_timer: float = 0.0
var clue_pulse_boost: float = 0.0


func _ready() -> void:
	colliders = StaticBody2D.new()
	add_child(colliders)
	# Outer cottage bounds (4 rooms: 3 bedrooms north + main hearth hall south)
	add_box_collider(colliders, Rect2(328, 120, 624, 34))
	add_box_collider(colliders, Rect2(328, 554, 624, 34))
	add_box_collider(colliders, Rect2(314, 140, 34, 420))
	add_box_collider(colliders, Rect2(932, 140, 34, 420))
	# Horizontal partition between bedrooms (y = 152..322) and hearth hall (y = 344..554), with 3 doorways
	add_box_collider(colliders, Rect2(344, 322, 74, 22))
	add_box_collider(colliders, Rect2(470, 322, 142, 22))
	add_box_collider(colliders, Rect2(668, 322, 142, 22))
	add_box_collider(colliders, Rect2(866, 322, 70, 22))
	# Vertical bedroom dividers
	add_box_collider(colliders, Rect2(524, 148, 18, 178))
	add_box_collider(colliders, Rect2(728, 148, 18, 178))
	# Bedroom furnishings: Willem bed/chest, Clara bed/spindle hamper, Boy bed
	add_box_collider(colliders, Rect2(368, 170, 78, 52))
	add_box_collider(colliders, Rect2(468, 176, 36, 26))
	add_box_collider(colliders, Rect2(598, 170, 78, 52))
	add_box_collider(colliders, Rect2(552, 176, 28, 28))
	add_box_collider(colliders, Rect2(796, 170, 78, 52))
	# Main hearth hall: supper table & hearth
	add_box_collider(colliders, Rect2(585, 426, 110, 62))
	add_box_collider(colliders, Rect2(352, 384, 56, 84))

	hearth_light = assets.make_point_light(Vector2(416, 444), 3.4, Color(1.0, 0.70, 0.35), 1.05)
	add_child(hearth_light)

	interactables = [
		{"id": "uncle_willem", "name": "Uncle Willem", "pos": Vector2(544, 456), "radius": 68.0, "callback": _on_talk_uncle},
		{"id": "sister_home", "name": "Clara", "pos": Vector2(718, 462), "radius": 68.0, "callback": _on_talk_sister_home},
		{"id": "bed", "name": "Your Straw Pallet Bed", "pos": Vector2(836, 196), "radius": 66.0, "callback": _on_interact_bed},
		{"id": "knot_clue", "name": "Torn Dragon-Leather Strap", "pos": Vector2(640, 514), "radius": 62.0, "callback": _on_inspect_knot_clue},
	]
	register_walk_portal("house_exit", Rect2(610, 524, 60, 34), Vector2.DOWN, _on_exit_house_door, "v Port of Bruges Wharf", "PORT OF BRUGES", "Harbor Cottage Step")
	hd2d_stage = WillemHouseHD2DStageScript.new()
	add_child(hd2d_stage)
	hd2d_stage.setup(self, assets)


func enter_region(opts: Dictionary = {}) -> void:
	if opts.has("step"):
		GameState.current_step = int(opts["step"])
	SoundManager.play_door()
	player.position = opts.get("spawn", Vector2(640, 504))
	player.facing = opts.get("facing", Vector2.UP)
	player.visible = true
	player.set_cutscene_pose("")

	sleep_cutscene_active = false
	sleep_sfx_step = 0
	boy_sleeping_in_bed = false
	door_creak_open = 0.0
	willem_pos = Vector2(544, 456)
	clara_visible_in_room = GameState.current_step < GameState.QuestStep.DAWN_MISSING_CLARA
	sleep_tint_override = get_lighting_tint()
	draft_wisps.clear()
	clue_hold_timer = 0.0
	dawn_clue_pan_timer = 0.0
	clue_pulse_boost = 0.0

	var cam: Camera2D = director.camera
	cam.limit_left = 290
	cam.limit_top = 100
	cam.limit_right = 990
	cam.limit_bottom = 605
	cam.position = player.position

	ui.set_hud_visible(true)
	ui.set_flight_hud_mode(false)
	ui.refresh_hud()

	if bool(opts.get("caught_return", false)):
		ui.set_fade(1.0, true)
		ui.set_fade(0.0, false)
		ui.show_dialogue([
			{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Hold on, officer—he's half out of his wits looking for his sister! I'll keep him by the hearth... Now stay low behind the barrels if you slip back out, lad (%d/%d HP)." % [GameState.boy_hp, GameState.boy_max_hp]}
		])
	elif bool(opts.get("cutscene_sleep", false)):
		_start_sleep_cutscene()
	elif bool(opts.get("first_entry", false)):
		player.show_held_item(assets.get_tex("icon_bread.png"), 1.0)
		ui.show_dialogue([
			{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Evening, %s. Set the loaf by the hearth and scrub the salt off your hands before supper." % GameState.player_name},
			{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "Sit a spell if your legs aren't giving out—pottage is still hot."}
		])
	if hd2d_stage != null:
		hd2d_stage.on_region_enter(opts)


func exit_region() -> void:
	if hd2d_stage != null:
		hd2d_stage.on_region_exit()


func get_ambience_track() -> String:
	return "dawn_tension" if GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA else "hearth"


func get_lighting_tint() -> Color:
	if sleep_cutscene_active:
		return sleep_tint_override
	return Color(0.62, 0.66, 0.78) if GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA else Color(0.76, 0.70, 0.78)


func get_surface_at(_pos: Vector2) -> String:
	return "wood"


func update_region_lights(time_val: float) -> void:
	if hearth_light != null:
		if is_hd2d_stage_visible():
			hearth_light.visible = false
			return
		hearth_light.visible = true
		var base_energy := 0.24 if (sleep_cutscene_active and sleep_stage in [1, 2]) else 1.0
		hearth_light.energy = base_energy + sin(time_val * 8.5) * 0.10


func step_region(delta: float) -> void:
	clue_pulse_boost = maxf(0.0, clue_pulse_boost - delta)
	if dawn_clue_pan_timer > 0.0:
		var prev_p := dawn_clue_pan_timer
		dawn_clue_pan_timer = maxf(0.0, dawn_clue_pan_timer - delta)
		var pan_arc := sin(clampf(1.0 - dawn_clue_pan_timer / 1.65, 0.0, 1.0) * PI)
		director.camera.position = player.position.lerp(Vector2(640, 506), pan_arc * 0.82)
		if int(prev_p * 10.0) > int(dawn_clue_pan_timer * 10.0):
			draft_wisps.append({
				"pos": Vector2(640 + randf_range(-14, 14), 538),
				"vel": Vector2(randf_range(-14, 14), randf_range(-92, -62)),
				"t": 0.75,
				"max_t": 0.75,
			})
	elif player != null:
		director.camera.position = player.position.clamp(Vector2(540, 260), Vector2(740, 410))
	if clue_hold_timer > 0.0:
		clue_hold_timer = maxf(0.0, clue_hold_timer - delta)
		if clue_hold_timer <= 0.0:
			player.can_move = true
			player.set_cutscene_pose("")
	for i in range(draft_wisps.size() - 1, -1, -1):
		var dw: Dictionary = draft_wisps[i]
		dw["t"] = float(dw["t"]) - delta
		dw["pos"] = Vector2(dw["pos"]) + Vector2(dw["vel"]) * delta
		if float(dw["t"]) <= 0.0:
			draft_wisps.remove_at(i)
	if sleep_cutscene_active:
		_process_sleep_cutscene(delta)
	if hd2d_stage != null:
		hd2d_stage.step(delta, Time.get_ticks_msec() * 0.001)
	if not is_hd2d_stage_visible():
		queue_redraw()


func handle_region_input(event: InputEvent) -> bool:
	if hd2d_stage != null and hd2d_stage.handle_input(event):
		return true
	return false


func get_interactable_pos(item: Dictionary) -> Vector2:
	if item["id"] == "uncle_willem":
		return willem_pos
	return item["pos"]


func get_interact_bubble_offset(id: String) -> Vector2:
	if id == "bed":
		return Vector2(-96, 8)
	return Vector2(0, -44)


func is_interactable_active(id: String) -> bool:
	if sleep_cutscene_active:
		return false
	var is_dawn := GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA
	match id:
		"sister_home": return not is_dawn
		"knot_clue": return is_dawn and not GameState.inspected_knot_clue
		_: return true


func _on_talk_uncle() -> void:
	if GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA:
		ui.show_dialogue([{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Check by the threshold—something caught on the sill when the door swung open!"}])
		return
	GameState.talked_to_uncle_home = true
	ui.show_dialogue([
		{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Saw the Church herald whipping up a crowd by the square again. Keep clear of his pulpit, %s." % GameState.player_name},
		{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "Folks in Louvain swore a wild dragon caught your parents in Old Heverlee woods, yet your father's iron quiver came home sheared by forged steel—no scorch marks anywhere. Let buried ashes rest, %s, and look after your sister." % GameState.player_name}
	])


func _on_talk_sister_home() -> void:
	if GameState.shuttle_pouch_recovered and not GameState.clara_gift_received:
		GameState.clara_gift_received = true
		GameState.remove_item("Clara's Brass Shuttle")
		GameState.add_item("Louvain Beeswax & Thimble")
		player.show_held_item(assets.get_tex("prop_shuttle_pouch.png"), 1.25)
		SoundManager.play_chime()
		ui.refresh_hud()
		ui.pulse_hud_icon("bag")
		ui.show_dialogue([
			{"speaker": GameState.player_name, "portrait": "portrait_boy_neutral.png", "text": "Here—fished this out of the eddy by the north pilings. Yours?"},
			{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "My oilskin pouch! Look—Mother's Louvain brass thimble was still wrapped inside. Keep it, %s, and rub this beeswax into your hemp lines." % GameState.player_name}
		], func(): GameState.talked_to_sister_home = true)
		return
	GameState.talked_to_sister_home = true
	ui.show_dialogue([
		{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "Heard the shouting in the square from halfway down the lane, didn't you? You always go dead quiet when the Hunters come up."},
		{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "Climb into the straw, %s. Dawn tide doesn't wait for sore shoulders." % GameState.player_name}
	])


func _on_interact_bed() -> void:
	if GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA:
		SoundManager.play_knot_snag()
		clue_pulse_boost = 1.4
		dawn_clue_pan_timer = 0.85
		return
	_start_sleep_cutscene()


func _start_sleep_cutscene() -> void:
	sleep_cutscene_active = true
	sleep_stage = 0
	sleep_t = 0.0
	sleep_sfx_step = 0
	boy_sleeping_in_bed = false
	door_creak_open = 0.0
	willem_pos = Vector2(544, 456)
	clara_visible_in_room = true
	sleep_tint_override = Color(0.76, 0.70, 0.78)
	ui.set_cinematic_mode(true, _skip_sleep_cutscene)
	player.facing = Vector2.UP
	player.set_cutscene_pose("", true)


func _process_sleep_cutscene(delta: float) -> void:
	sleep_t += delta
	match sleep_stage:
		0:
			player.position = player.position.move_toward(Vector2(836, 224), delta * 155.0)
			if player.position.distance_to(Vector2(836, 224)) < 5.0 or sleep_t >= 1.25:
				player.position = Vector2(836, 206)
				boy_sleeping_in_bed = true
				player.set_cutscene_pose("", false, false, true)
				sleep_stage = 1
				sleep_t = 0.0
		1:
			sleep_tint_override = Color(0.76, 0.70, 0.78).lerp(Color(0.24, 0.26, 0.40), minf(1.0, sleep_t / 0.95))
			if sleep_t >= 1.05:
				ui.set_fade(1.0, false)
				sleep_stage = 2
				sleep_t = 0.0
				sleep_sfx_step = 0
		2:
			# Complete fade-to-black with audio-only cues of Clara's midnight abduction
			if sleep_t >= 0.55 and sleep_sfx_step < 1:
				sleep_sfx_step = 1
				clara_visible_in_room = false
				SoundManager.play_door()
			if sleep_t >= 1.05 and sleep_sfx_step < 2:
				sleep_sfx_step = 2
				SoundManager.play_step(true)
			if sleep_t >= 1.55 and sleep_sfx_step < 3:
				sleep_sfx_step = 3
				SoundManager.play_hit()
				SoundManager.play_knot_snag()
			if sleep_t >= 2.15 and sleep_sfx_step < 4:
				sleep_sfx_step = 4
				GameState.current_step = GameState.QuestStep.DAWN_MISSING_CLARA
				SoundManager.play_door()
			if sleep_t >= 2.65:
				ui.set_fade(0.0, false)
				willem_pos = Vector2(838, 300)
				sleep_stage = 3
				sleep_t = 0.0
		3:
			sleep_tint_override = Color(0.24, 0.26, 0.40).lerp(Color(0.62, 0.66, 0.78), minf(1.0, sleep_t / 1.1))
			willem_pos = willem_pos.move_toward(Vector2(836, 268), delta * 115.0)
			if sleep_t >= 1.25:
				_wake_at_misty_dawn()


func _skip_sleep_cutscene() -> void:
	GameState.current_step = GameState.QuestStep.DAWN_MISSING_CLARA
	clara_visible_in_room = false
	door_creak_open = 0.0
	willem_pos = Vector2(836, 268)
	ui.set_fade(0.0, true)
	_wake_at_misty_dawn()


func _wake_at_misty_dawn() -> void:
	sleep_cutscene_active = false
	boy_sleeping_in_bed = false
	clara_visible_in_room = false
	door_creak_open = 0.0
	GameState.current_step = GameState.QuestStep.DAWN_MISSING_CLARA
	player.position = Vector2(836, 236)
	player.facing = Vector2.DOWN
	player.set_cutscene_pose("")
	ui.set_fade(0.0, false)
	ui.set_cinematic_mode(false)
	SoundManager.play_chime()
	ui.refresh_hud()
	ui.show_dialogue([
		{"speaker": "Uncle Willem", "portrait": "portrait_uncle.png", "text": "%s! Up—get up now! Clara's pallet hasn't been touched, and the front latch is unbarred!" % GameState.player_name}
	], func():
		player.facing = Vector2.DOWN
		dawn_clue_pan_timer = 1.65
		clue_pulse_boost = 1.8
	)


func _on_inspect_knot_clue() -> void:
	GameState.inspected_knot_clue = true
	GameState.add_item("Dragon-Leather Strap (Ropewalk Knot)")
	GameState.current_step = GameState.QuestStep.SNITCH_TO_CHURCH
	SoundManager.play_chime()
	player.facing = Vector2.DOWN
	player.can_move = false
	player.set_cutscene_pose("boy_kneel.png")
	player.show_held_item(assets.get_tex("prop_knot_clue.png"), 1.5)
	clue_hold_timer = 1.35
	ui.refresh_hud()


func _on_exit_house_door() -> void:
	if GameState.current_step == GameState.QuestStep.DAWN_MISSING_CLARA and not GameState.inspected_knot_clue:
		SoundManager.play_knot_snag()
		clue_pulse_boost = 1.8
		for _i in range(6):
			draft_wisps.append({
				"pos": Vector2(640 + randf_range(-16, 16), 540),
				"vel": Vector2(randf_range(-16, 16), randf_range(-95, -62)),
				"t": 0.72,
				"max_t": 0.72,
			})
		return
	if GameState.current_step == GameState.QuestStep.SNITCH_TO_CHURCH:
		director.load_region("bruges", {"mode": "free", "spawn": Vector2(1310, 888), "facing": Vector2.DOWN, "dawn_exit": true})
		return
	director.load_region("bruges", {"mode": "free", "spawn": Vector2(1310, 888), "facing": Vector2.DOWN})


func get_active_npc_colliders() -> Array:
	if sleep_cutscene_active:
		return []
	var list: Array = [willem_pos]
	if clara_visible_in_room and GameState.current_step < GameState.QuestStep.DAWN_MISSING_CLARA:
		list.append(Vector2(718, 462))
	return list


func _draw() -> void:
	if is_hd2d_stage_visible():
		return
	var font := ThemeDB.fallback_font
	var is_dawn := GameState.current_step >= GameState.QuestStep.DAWN_MISSING_CLARA
	var t_now: float = assets.time_elapsed

	draw_rect(get_camera_rect(80.0), Color(0.05, 0.04, 0.07))
	draw_rect(Rect2(336, 138, 608, 424), Color(0.18, 0.14, 0.12))
	assets.draw_tiled_rect(self, Rect2(346, 148, 588, 406), assets.get_tex("tile_wood_floor.png"), 32.0)
	draw_rect(Rect2(346, 148, 588, 406), Color(0.24, 0.16, 0.10), false, 8.0)

	# 3-Bedroom Partition Walls & Doorway Thresholds (NW Willem, NC Clara, NE Boy)
	for pw: Rect2 in [
		Rect2(344, 322, 74, 22), Rect2(470, 322, 142, 22),
		Rect2(668, 322, 142, 22), Rect2(866, 322, 70, 22),
		Rect2(524, 148, 18, 178), Rect2(728, 148, 18, 178),
	]:
		draw_rect(pw, Color(0.24, 0.17, 0.12))
		draw_rect(pw, Color(0.12, 0.09, 0.07), false, 2.0)
	for dr in [Vector2(444, 332), Vector2(640, 332), Vector2(838, 332)]:
		draw_rect(Rect2(dr - Vector2(22, 5), Vector2(44, 10)), Color(0.38, 0.27, 0.17, 0.55))

	# Small rugs in bedrooms & main supper rug
	draw_rect(Rect2(394, 240, 92, 52), Color(0.24, 0.32, 0.36, 0.72))
	draw_rect(Rect2(588, 240, 96, 52), Color(0.36, 0.28, 0.40, 0.72))
	draw_rect(Rect2(786, 240, 100, 52), Color(0.26, 0.36, 0.28, 0.72))
	draw_rect(Rect2(552, 412, 176, 98), Color(0.42, 0.18, 0.18, 0.85))
	draw_rect(Rect2(556, 416, 168, 90), Color(0.76, 0.60, 0.34, 0.65), false, 2.0)
	draw_rect(Rect2(616, 336, 48, 76), Color(0.42, 0.18, 0.18, 0.72))
	draw_rect(Rect2(616, 510, 48, 30), Color(0.42, 0.18, 0.18, 0.72))

	var hearth_tex: Texture2D = assets.get_tex("prop_hearth.png")
	if hearth_tex != null:
		draw_texture_rect(hearth_tex, Rect2(352, 376, 64, 96), false)
	var dim_mul := 0.35 if (sleep_cutscene_active and sleep_stage in [1, 2]) else 1.0
	var flicker := (10.0 + sin(t_now * 9.0) * 2.5) * dim_mul
	draw_circle(Vector2(384, 452), flicker + 8.0, Color(0.98, 0.56, 0.18, 0.25 * dim_mul))
	if dim_mul > 0.5:
		assets.draw_campfire_sparks(self, Vector2(384, 448), true)

	var tbl_tex: Texture2D = assets.get_tex("prop_table_supper.png")
	if tbl_tex != null:
		draw_texture_rect(tbl_tex, Rect2(584, 424, 112, 64), false)

	var chest_tex: Texture2D = assets.get_tex("prop_treasure_chest_closed.png", "prop_crate.png")
	if chest_tex != null:
		draw_texture_rect(chest_tex, Rect2(468, 176, 36, 28), false)
	var coil_tex: Texture2D = assets.get_tex("prop_rope_coil.png")
	if coil_tex != null:
		draw_texture_rect(coil_tex, Rect2(552, 176, 28, 28), false)

	# 3 Beds: Willem (NW), Clara (NC), Boy (NE)
	var plain_bed: Texture2D = assets.get_tex("prop_bed.png")
	if plain_bed != null:
		draw_texture_rect(plain_bed, Rect2(368, 168, 80, 56), false)
		draw_texture_rect(plain_bed, Rect2(598, 168, 80, 56), false)
	var bed_tex: Texture2D = assets.get_tex("prop_bed_sleeping.png" if boy_sleeping_in_bed else "prop_bed.png", "prop_bed.png")
	if bed_tex != null:
		draw_texture_rect(bed_tex, Rect2(796, 168, 80, 56), false)
	if not is_dawn and not boy_sleeping_in_bed:
		var bed_pulse: float = 0.5 + 0.5 * sin(t_now * 3.2)
		var pillow_pos := Vector2(858, 184.0 + sin(t_now * 2.4) * 2.0)
		draw_circle(pillow_pos, 9.0 + bed_pulse * 3.5, Color(0.98, 0.86, 0.48, 0.16 + bed_pulse * 0.14))
		draw_arc(pillow_pos + Vector2(0, -10), 6.0 + bed_pulse * 2.5, PI * 0.15, PI * 0.85, 12, Color(0.98, 0.90, 0.62, 0.52 + bed_pulse * 0.28), 1.5)

	draw_rect(Rect2(616, 540, 48, 14), Color(0.55, 0.42, 0.24))
	draw_rect(Rect2(616, 540, 48, 14), Color(0.28, 0.20, 0.12), false, 2.0)

	for dw in draft_wisps:
		var a := clampf(float(dw["t"]) / float(dw["max_t"]), 0.0, 1.0)
		draw_circle(dw["pos"], 4.0 * a, Color(0.70, 0.82, 0.98, 0.42 * a))

	assets.draw_npc_sprite(self, willem_pos, "npc_uncle.png", "Uncle Willem", font)
	if clara_visible_in_room and not is_dawn:
		assets.draw_npc_sprite(self, Vector2(718, 462), "npc_clara.png", "Clara", font)
	elif is_dawn and not GameState.inspected_knot_clue:
		var ktex: Texture2D = assets.get_tex("prop_knot_clue.png")
		if ktex != null:
			var flutter := sin(t_now * 14.0) * (3.2 if clue_pulse_boost > 0.0 or dawn_clue_pan_timer > 0.0 else 1.2)
			draw_texture_rect(ktex, Rect2(Vector2(624 + flutter * 0.4, 498 + absf(flutter) * 0.25), Vector2(32, 32)), false)
			var boost_r := 6.0 if clue_pulse_boost > 0.0 else 0.0
			var clue_pulse := 18.0 + boost_r + sin(t_now * 4.5) * 3.0
			draw_arc(Vector2(640, 514), clue_pulse, 0.0, TAU, 16, Color(0.98, 0.80, 0.36, 0.82 if clue_pulse_boost > 0.0 else 0.55), 2.0 if clue_pulse_boost > 0.0 else 1.5)

	if not sleep_cutscene_active:
		draw_interact_bubble_if_active(font)
