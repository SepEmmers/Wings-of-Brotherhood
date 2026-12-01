extends "res://scripts/regions/RegionBase.gd"

## Book II Anna Chapter 1 Part 2 — Twilight River Blood-Barge Convoy Raid (2400x1600):
## Fly Captain Anna aboard Virelai down the misty Brabant/Meuse gorge, smash 2 Iron River
## Chain-Booms and 3 Armored Acoustic Ward-Bell Barges ([Space]/Click bolts or [F]/[E] fire dive),
## dodge ringing bell sonar bursts with [Shift] Barrel Roll, free captive wild dragons, and send Kestrel west!

const DrawHelper := preload("res://scripts/regions/VirelaiConvoyRaidDraw.gd")
const HD2DStageScript := preload("res://scripts/hd2d/VirelaiConvoyRaidHD2DStage.gd")

var dragon_pos: Vector2 = Vector2(1200, 1340)
var dragon_vel: Vector2 = Vector2.ZERO
var dragon_angle: float = -PI * 0.5
var barrel_timer: float = 0.0
var barrel_cd: float = 0.0
var barrel_dir: Vector2 = Vector2.UP
var hurt_timer: float = 0.0
var bolt_cd: float = 0.0
var breath_timer: float = 0.0
var breath_cd: float = 0.0
var breath_target: Vector2 = Vector2.ZERO
var surge_timer: float = 0.0
var altitude_offset_m: float = 0.0
var target_altitude_offset_m: float = 0.0
var lock_target_pos: Vector2 = Vector2.ZERO
var raid_ended: bool = false

var chain_booms: Array[Dictionary] = []
var barges: Array[Dictionary] = []
var freed_dragons: Array[Dictionary] = []
var player_bolts: Array[Dictionary] = []
var enemy_bolts: Array[Dictionary] = []
var hit_puffs: Array[Dictionary] = []
var hd2d_stage = null


func _ready() -> void:
	interactables = []
	DrawHelper.setup_layers(self)
	hd2d_stage = HD2DStageScript.new()
	add_child(hd2d_stage)
	hd2d_stage.setup(self, assets)


func uses_standard_player_movement() -> bool:
	return false


func enter_region(opts: Dictionary = {}) -> void:
	GameState.active_perspective = "anna"
	GameState.book2_started = true
	if int(GameState.current_step) < int(GameState.QuestStep.BOOK2_ANNA_SORTIE_1):
		GameState.current_step = GameState.QuestStep.BOOK2_ANNA_SORTIE_1
	GameState.virelai_harness_hp = 100
	GameState.virelai_loose_straps = 0
	GameState.unlock_realm_node("brabant_fens")

	raid_ended = false
	hurt_timer = 0.0
	barrel_timer = 0.0
	barrel_cd = 0.0
	barrel_dir = Vector2.UP
	bolt_cd = 0.0
	breath_timer = 0.0
	breath_cd = 0.0
	breath_target = Vector2.ZERO
	surge_timer = 0.0
	altitude_offset_m = 0.0
	target_altitude_offset_m = 0.0
	lock_target_pos = Vector2.ZERO
	dragon_pos = Vector2(1200, 1340)
	dragon_angle = -PI * 0.5
	dragon_vel = Vector2.ZERO
	player_bolts.clear()
	enemy_bolts.clear()
	freed_dragons.clear()
	hit_puffs.clear()

	chain_booms.assign([
		{"id": "boom_s", "pos": Vector2(1200, 1080), "hp": 2, "max_hp": 2, "alive": true, "burn_t": 0.0},
		{"id": "boom_n", "pos": Vector2(1200, 620),  "hp": 2, "max_hp": 2, "alive": true, "burn_t": 0.0},
	])
	barges.assign([
		{"id": "barge_1", "pos": Vector2(1060, 960), "hp": 3, "max_hp": 3, "alive": true, "bell_charge": 0.4, "bell_wave_r": 0.0, "bolt_cd": 1.4, "flash": 0.0, "burn_t": 0.0, "burn_tick": 0.0, "tex": "dragon_reaper"},
		{"id": "barge_2", "pos": Vector2(1340, 740), "hp": 3, "max_hp": 3, "alive": true, "bell_charge": 0.0, "bell_wave_r": 0.0, "bolt_cd": 1.8, "flash": 0.0, "burn_t": 0.0, "burn_tick": 0.0, "tex": "dragon_longwing"},
		{"id": "barge_3", "pos": Vector2(1200, 380), "hp": 4, "max_hp": 4, "alive": true, "bell_charge": 0.2, "bell_wave_r": 0.0, "bolt_cd": 1.5, "flash": 0.0, "burn_t": 0.0, "burn_tick": 0.0, "tex": "dragon_reaper"},
	])

	if player != null:
		player.visible = false
		player.cutscene_hidden = true
		player.can_move = false
		player.position = dragon_pos

	if director != null and director.camera != null:
		director.camera.limit_left = 0
		director.camera.limit_top = 0
		director.camera.limit_right = 2400
		director.camera.limit_bottom = 1600
		director.camera.position = dragon_pos

	ui.set_hud_visible(true)
	ui.set_flight_hud_mode(true)
	ui.update_world_map_state("brabant_fens", dragon_pos)
	ui.refresh_hud()
	SoundManager.set_ambience("amb_combat")
	if hd2d_stage != null:
		hd2d_stage.on_region_enter(opts)
	ui.show_dialogue([
		{"speaker": "Captain Anna", "portrait": "portrait_anna.png", "text": "Three iron blood-harvest barges below the mist, Virelai! Snap their boom-chains, dodge those Ward-Bell rings, and tear the cages open!"}
	])


func exit_region() -> void:
	if hd2d_stage != null:
		hd2d_stage.on_region_exit()


func _get_cursor_world_2d() -> Vector2:
	if is_hd2d_stage_visible() and hd2d_stage != null and hd2d_stage.get("cam_3d") != null:
		var cam: Camera3D = hd2d_stage.cam_3d
		var vp := get_viewport()
		if cam != null and vp != null:
			var mpos := vp.get_mouse_position()
			var r_orig := cam.project_ray_origin(mpos)
			var r_dir := cam.project_ray_normal(mpos)
			if absf(r_dir.y) > 0.001:
				var plane_y: float = float(hd2d_stage.DioramaBuilder.WATER_Y) + 0.65
				var t := (plane_y - r_orig.y) / r_dir.y
				if t > 0.1 and t < 240.0:
					var hit := r_orig + r_dir * t
					return hd2d_stage.DioramaBuilder.ORIGIN_2D + Vector2(hit.x, hit.z) * float(hd2d_stage.px_per_m)
	return get_global_mouse_position()


func _find_best_lock_target() -> Vector2:
	var best_pos := Vector2.ZERO
	var best_d := 760.0
	for bm: Dictionary in chain_booms:
		if bool(bm["alive"]):
			var d := dragon_pos.distance_to(Vector2(bm["pos"]))
			if d < best_d:
				best_d = d
				best_pos = Vector2(bm["pos"])
	for bg: Dictionary in barges:
		if bool(bg["alive"]):
			var d2 := dragon_pos.distance_to(Vector2(bg["pos"]))
			if d2 < best_d:
				best_d = d2
				best_pos = Vector2(bg["pos"])
	return best_pos


func _assist_aim_dir(raw_dir: Vector2) -> Vector2:
	var best_dir := raw_dir
	var best_score := 0.945
	for bm: Dictionary in chain_booms:
		if bool(bm["alive"]):
			var dv := Vector2(bm["pos"]) - dragon_pos
			var dl := dv.length()
			if dl > 16.0 and dl < 760.0:
				var nd := dv / dl
				var dot := raw_dir.dot(nd)
				if dot > best_score:
					best_score = dot
					best_dir = nd
	for bg: Dictionary in barges:
		if bool(bg["alive"]):
			var dv2 := Vector2(bg["pos"]) - dragon_pos
			var dl2 := dv2.length()
			if dl2 > 16.0 and dl2 < 760.0:
				var nd2 := dv2 / dl2
				var dot2 := raw_dir.dot(nd2)
				if dot2 > best_score:
					best_score = dot2
					best_dir = nd2
	return best_dir


func handle_region_input(event: InputEvent) -> bool:
	if hd2d_stage != null and hd2d_stage.handle_input(event):
		return true
	if raid_ended or (ui != null and ui.is_blocking_gameplay()):
		return false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var tgt := _get_cursor_world_2d() if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED else (dragon_pos + Vector2.from_angle(dragon_angle) * 240.0)
		fire_bolt(tgt)
		return true
	var rmb_fire: bool = (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT)
	if (event.is_action_pressed("dragon_command") or rmb_fire) and breath_cd <= 0.0:
		trigger_virelai_flame_strafe()
		return true
	if event.is_action_pressed("dodge") and barrel_cd <= 0.0:
		_trigger_barrel_dodge()
		return true
	var space_fire: bool = (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_SPACE)
	if event.is_action_pressed("knife_attack") or event.is_action_pressed("rope_action") or space_fire:
		var aim_d := _assist_aim_dir(Vector2(cos(dragon_angle), sin(dragon_angle)))
		fire_bolt(dragon_pos + aim_d * 220.0, "fire" if event.is_action_pressed("rope_action") else "bolt")
		return true
	return false


func _trigger_barrel_dodge() -> void:
	barrel_timer = 0.40
	barrel_cd = 0.82
	var iv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if is_hd2d_stage_visible() and hd2d_stage != null and iv.length_squared() > 0.01:
		iv = iv.rotated(-float(hd2d_stage.get_camera_yaw_rad()))
	barrel_dir = iv.normalized() if iv.length_squared() > 0.01 else Vector2.from_angle(dragon_angle)
	SoundManager.play_sonic_dive_whoosh(false)
	# Perfect Sonic Slipstream Dodge near Ward-Bell ring or enemy quarrel!
	var close_danger := false
	for bg: Dictionary in barges:
		var wr := float(bg.get("bell_wave_r", 0.0))
		if bool(bg["alive"]) and wr > 10.0 and absf(dragon_pos.distance_to(Vector2(bg["pos"])) - wr) <= 68.0:
			close_danger = true
			break
	if not close_danger:
		for eb: Dictionary in enemy_bolts:
			if Vector2(eb["pos"]).distance_to(dragon_pos) <= 88.0:
				close_danger = true
				break
	if close_danger:
		surge_timer = 1.65
		breath_cd = 0.0
		SoundManager.play_chime()
		_spawn_puff(dragon_pos, Color(0.98, 0.88, 0.36), 12)


func trigger_virelai_flame_strafe() -> void:
	breath_cd = 1.45
	breath_timer = 0.72
	var aim_d := _assist_aim_dir(Vector2.from_angle(dragon_angle))
	var tgt := dragon_pos + aim_d * 210.0
	var lpos := _find_best_lock_target()
	if lpos != Vector2.ZERO and dragon_pos.distance_to(lpos) <= 420.0:
		tgt = lpos
		dragon_angle = (tgt - dragon_pos).angle()
	breath_target = tgt
	SoundManager.play_dragon_roar()
	SoundManager.play_oven_crackle()
	if director != null:
		director.trigger_camera_shake(7.2, 0.32)

	# Incinerate enemy quarrels in the flame cone!
	for i in range(enemy_bolts.size() - 1, -1, -1):
		var ep := Vector2(enemy_bolts[i]["pos"])
		if ep.distance_to(dragon_pos) <= 220.0 or ep.distance_to(tgt) <= 155.0:
			_spawn_puff(ep, Color(1.0, 0.68, 0.24), 6)
			enemy_bolts.remove_at(i)

	for bm: Dictionary in chain_booms:
		if bool(bm["alive"]) and (Vector2(bm["pos"]).distance_to(tgt) <= 165.0 or Vector2(bm["pos"]).distance_to(dragon_pos) <= 185.0):
			bm["hp"] = int(bm["hp"]) - 2
			bm["burn_t"] = 3.5
			_spawn_puff(Vector2(bm["pos"]), Color(1.0, 0.66, 0.22), 14)
			if int(bm["hp"]) <= 0:
				bm["alive"] = false
				SoundManager.play_cage_break()

	for bg: Dictionary in barges:
		if bool(bg["alive"]) and (Vector2(bg["pos"]).distance_to(tgt) <= 165.0 or Vector2(bg["pos"]).distance_to(dragon_pos) <= 185.0):
			_damage_barge(bg, 2, true)


func _damage_barge(bg: Dictionary, dmg: int, ignite: bool = false) -> void:
	if not bool(bg.get("alive", false)):
		return
	bg["hp"] = int(bg["hp"]) - dmg
	bg["flash"] = 0.24
	if ignite:
		bg["burn_t"] = maxf(float(bg.get("burn_t", 0.0)), 4.2)
		bg["burn_tick"] = 1.25
	_spawn_puff(Vector2(bg["pos"]), Color(0.98, 0.56, 0.24), 12)
	SoundManager.play_cage_break()
	if int(bg["hp"]) <= 0:
		bg["alive"] = false
		bg["burn_t"] = 999.0
		var bpos := Vector2(bg["pos"])
		freed_dragons.append({"pos": bpos, "tex": String(bg["tex"]), "swoop_t": 0.9})
		SoundManager.play_dragon_roar()
		_spawn_puff(bpos, Color(0.98, 0.86, 0.38), 24)
		if director != null:
			director.trigger_camera_shake(6.8, 0.28)
		# Freed captive dragon scorches the nearest surviving barge on its way out!
		for other_bg: Dictionary in barges:
			if bool(other_bg["alive"]) and other_bg["id"] != bg["id"]:
				other_bg["burn_t"] = maxf(float(other_bg.get("burn_t", 0.0)), 3.5)
				other_bg["flash"] = 0.25
				_spawn_puff(Vector2(other_bg["pos"]), Color(1.0, 0.72, 0.28), 14)
				break
		_check_raid_victory()


func fire_bolt(world_target: Vector2, kind: String = "bolt") -> void:
	if bolt_cd > 0.0:
		return
	var surged := surge_timer > 0.0
	bolt_cd = 0.16 if surged else 0.20
	var d := (world_target - dragon_pos).normalized()
	if d.length() < 0.1:
		d = Vector2(cos(dragon_angle), sin(dragon_angle))
	d = _assist_aim_dir(d)
	dragon_angle = d.angle()
	var eff_kind := "fire" if (kind == "fire" or surged) else "bolt"
	player_bolts.append({"pos": dragon_pos + d * 24.0, "dir": d, "life": 1.05, "kind": eff_kind})
	SoundManager.play_bolt()


func step_region(delta: float) -> void:
	step_water_layer()
	hurt_timer = maxf(0.0, hurt_timer - delta)
	barrel_timer = maxf(0.0, barrel_timer - delta)
	barrel_cd = maxf(0.0, barrel_cd - delta)
	bolt_cd = maxf(0.0, bolt_cd - delta)
	breath_timer = maxf(0.0, breath_timer - delta)
	breath_cd = maxf(0.0, breath_cd - delta)
	surge_timer = maxf(0.0, surge_timer - delta)
	lock_target_pos = _find_best_lock_target()

	for i in range(hit_puffs.size() - 1, -1, -1):
		var hp: Dictionary = hit_puffs[i]
		hp["life"] = float(hp["life"]) - delta
		hp["pos"] = Vector2(hp["pos"]) + Vector2(hp["vel"]) * delta
		if float(hp["life"]) <= 0.0:
			hit_puffs.remove_at(i)

	for wd: Dictionary in freed_dragons:
		wd["pos"] = Vector2(wd["pos"]) + Vector2(22, -125) * delta

	if not raid_ended and not (ui != null and ui.is_blocking_gameplay()):
		var alt_in := (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0)
		if absf(alt_in) > 0.01:
			target_altitude_offset_m = clampf(target_altitude_offset_m + alt_in * 4.2 * delta, -1.1, 2.6)
		altitude_offset_m = lerpf(altitude_offset_m, target_altitude_offset_m, clampf(delta * 6.5, 0.0, 1.0))

		if barrel_timer > 0.0:
			dragon_vel = barrel_dir * 520.0
		else:
			var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
			if is_hd2d_stage_visible() and hd2d_stage != null and mv.length_squared() > 0.01:
				mv = mv.rotated(-float(hd2d_stage.get_camera_yaw_rad()))
			var boost := Input.is_action_pressed("sprint") or surge_timer > 0.0
			var spd := 410.0 if boost else 310.0
			dragon_vel = dragon_vel.lerp(mv * spd, clampf(delta * 8.5, 0.0, 1.0))
			if mv.length() > 0.12:
				dragon_angle = lerp_angle(dragon_angle, mv.angle(), clampf(delta * 9.5, 0.0, 1.0))
		dragon_pos = Vector2(
			clampf(dragon_pos.x + dragon_vel.x * delta, 120.0, 2280.0),
			clampf(dragon_pos.y + dragon_vel.y * delta, 120.0, 1500.0)
		)
		if player != null:
			player.position = dragon_pos
		_step_player_bolts(delta)
		_step_barges_and_enemy_bolts(delta)

	if director != null and director.camera != null:
		director.camera.position = dragon_pos
	if not is_hd2d_stage_visible():
		queue_redraw()
	if hd2d_stage != null:
		hd2d_stage.step(delta, Time.get_ticks_msec() * 0.001)


func _step_player_bolts(delta: float) -> void:
	for i in range(player_bolts.size() - 1, -1, -1):
		var b: Dictionary = player_bolts[i]
		b["pos"] = Vector2(b["pos"]) + Vector2(b["dir"]) * 660.0 * delta
		b["life"] = float(b["life"]) - delta
		var bp := Vector2(b["pos"])
		var consumed := false
		for bm: Dictionary in chain_booms:
			if bool(bm["alive"]) and bp.distance_to(Vector2(bm["pos"])) <= 58.0:
				bm["hp"] = int(bm["hp"]) - 1
				consumed = true
				_spawn_puff(bp, Color(0.96, 0.80, 0.36), 8)
				if int(bm["hp"]) <= 0:
					bm["alive"] = false
					SoundManager.play_cage_break()
				break
		if not consumed:
			for bg: Dictionary in barges:
				if bool(bg["alive"]) and bp.distance_to(Vector2(bg["pos"])) <= 56.0:
					var is_f := String(b.get("kind", "bolt")) == "fire"
					consumed = true
					_damage_barge(bg, 2 if is_f else 1, is_f)
					break
		if consumed or float(b["life"]) <= 0.0:
			player_bolts.remove_at(i)


func _step_barges_and_enemy_bolts(delta: float) -> void:
	for bg: Dictionary in barges:
		bg["flash"] = maxf(0.0, float(bg.get("flash", 0.0)) - delta)
		if not bool(bg["alive"]):
			continue
		if float(bg.get("burn_t", 0.0)) > 0.0:
			bg["burn_t"] = maxf(0.0, float(bg["burn_t"]) - delta)
			bg["burn_tick"] = float(bg.get("burn_tick", 0.0)) - delta
			if float(bg["burn_tick"]) <= 0.0:
				bg["burn_tick"] = 1.35
				_damage_barge(bg, 1, false)
				if not bool(bg["alive"]):
					continue
		var bp := Vector2(bg["pos"])
		if float(bg.get("bell_wave_r", 0.0)) > 0.0:
			var r_prev := float(bg["bell_wave_r"])
			var r_next := r_prev + 210.0 * delta
			bg["bell_wave_r"] = r_next
			var d_d := dragon_pos.distance_to(bp + Vector2(14, -12))
			if absf(d_d - r_next) <= 22.0 and barrel_timer <= 0.0 and hurt_timer <= 0.0:
				_damage_harness(14)
			if r_next >= 240.0:
				bg["bell_wave_r"] = 0.0
		elif bp.distance_to(dragon_pos) <= 420.0:
			bg["bell_charge"] = float(bg.get("bell_charge", 0.0)) + delta
			if float(bg["bell_charge"]) >= 1.45:
				bg["bell_charge"] = 0.0
				bg["bell_wave_r"] = 12.0
				SoundManager.play_chime()
			bg["bolt_cd"] = float(bg.get("bolt_cd", 1.2)) - delta
			if float(bg["bolt_cd"]) <= 0.0:
				bg["bolt_cd"] = 2.1
				var aim := (dragon_pos - bp).normalized()
				enemy_bolts.append({"pos": bp + aim * 20.0, "dir": aim, "life": 2.2})

	for i in range(enemy_bolts.size() - 1, -1, -1):
		var eb: Dictionary = enemy_bolts[i]
		eb["pos"] = Vector2(eb["pos"]) + Vector2(eb["dir"]) * 230.0 * delta
		eb["life"] = float(eb["life"]) - delta
		if Vector2(eb["pos"]).distance_to(dragon_pos) <= 26.0 and barrel_timer <= 0.0 and hurt_timer <= 0.0:
			enemy_bolts.remove_at(i)
			_damage_harness(12)
		elif float(eb["life"]) <= 0.0:
			enemy_bolts.remove_at(i)


func _damage_harness(amt: int) -> void:
	hurt_timer = 0.55
	GameState.virelai_harness_hp = maxi(0, GameState.virelai_harness_hp - amt)
	SoundManager.play_hit()
	ui.refresh_hud()
	if GameState.virelai_harness_hp <= 0:
		GameState.virelai_harness_hp = 100
		dragon_pos = Vector2(1200, 1340)
		ui.refresh_hud()


func _check_raid_victory() -> void:
	for bg: Dictionary in barges:
		if bool(bg["alive"]):
			return
	raid_ended = true
	GameState.anna_ch1_raid_done = true
	GameState.anna_sortie1_done = true
	GameState.kestrel_courier_ch1_delivered = true
	GameState.active_perspective = "boy"
	GameState.raw_rations += 2
	GameState.smoke_pellets += 2
	GameState.add_dragon_bond(15)
	SoundManager.play_chime()
	ui.show_dialogue([
		{"speaker": "Virelai", "portrait": "portrait_virelai.png", "text": "Every river chain snapped and all three harvest cages smashed clean! Those captive drakes are clearing the southern mist!"},
		{"speaker": "Captain Anna", "portrait": "portrait_anna.png", "text": "Fly straight for Hesbaye, Kestrel—bring that supply satchel to my nephew and keep him alive till I break east!"}
	], func():
		ui.show_chapter_checkpoint(
			"ACT I COMPLETE — THE GOLDEN HEIR RIDES EAST",
			"Relic Key recovered under Old Heverlee, Church river blood-barges shattered, and Kestrel winging Hesbaye supplies to the Boy! Act II opens toward Namur Cliff-Citadel next.",
			"Return to Old Heverlee Overlook",
			func():
				GameState.active_perspective = "boy"
				director.load_region("old_heverlee", {"spawn": preload("res://scripts/regions/OldHeverleeMapData.gd").SHRINE_BACK_SPAWN, "facing": Vector2.DOWN})
		)
	)


func _spawn_puff(origin: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		var a := randf() * TAU
		var s := randf_range(30.0, 120.0)
		hit_puffs.append({"pos": origin, "vel": Vector2(cos(a), sin(a)) * s, "life": 0.45, "sz": randf_range(2.5, 4.5), "col": col})


func get_ambience_track() -> String:
	return "amb_combat"


func get_lighting_tint() -> Color:
	return Color(0.74, 0.78, 0.88)


func _draw() -> void:
	if is_hd2d_stage_visible():
		return
	DrawHelper.draw_raid(self)
