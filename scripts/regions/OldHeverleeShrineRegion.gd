extends "res://scripts/regions/RegionBase.gd"

## Isolated Subterranean First Golden Dragon Shrine (1600x960):
## Room 1 (Hall of the Devildragon Relief):
##   - Fallen Inquisitor Sapper's stained journal + Devildragon Ritual Relief
##   - Smooth-gliding Keystone Boulder + Reset Counterweight Lever -> Bronze Weight Plate
##   - Glowing Runic Floor Conduit unlatches Serpent Vent for Hatchling -> Gate 1
## Room 2 (Chasm of the Flooded Conduit):
##   - Subterranean waterfall chasm + Rope Grapple Posts + Rhythmic Floor Spike Traps
##   - Twin Golden Ember Braziers -> Gate 2
##   - Bronze Spike Suppression Lever + Secret Brotherhood Reliquary Chest (Golden Scale Medallion)
## Room 3 (Golden Sanctum Vault):
##   - Ancient Golden-Dragon Vow Tablet + 4 Sanctum Flame Columns
##   - Claim Old Heverlee Shrine Key -> Golden Bond Pulse -> Sliding East Wall Seal & Sun-Lit Escape Stairs.

const MapData := preload("res://scripts/regions/OldHeverleeShrineMapData.gd")
const DrawHelper := preload("res://scripts/regions/OldHeverleeShrineDraw.gd")
const OldHeverleeShrineHD2DStageScript := preload("res://scripts/hd2d/OldHeverleeShrineHD2DStage.gd")

const SPIKE_CYCLE_SEC := 3.6
const SPIKE_WARN_START := 2.15
const SPIKE_UP_START := 2.50

var static_colliders: Array[Rect2] = []
var boulder_body: StaticBody2D
var shrine_lights: Array[PointLight2D] = []
var boulder_pos: Vector2 = MapData.BOULDER_START_POS
var boulder_visual_pos: Vector2 = MapData.BOULDER_START_POS
var boulder_push_t: float = 0.0
var reset_lever_pulled_t: float = 0.0
var plate_pressed: bool = false
var sconce_w_lit: bool = false
var sconce_e_lit: bool = false
var spike_traps: Array[Dictionary] = []
var trap_time: float = 0.0
var trap_cooldown: float = 0.0
var bond_pulse_t: float = -1.0
var fx_sparks: Array[Dictionary] = []
var _last_command_kind: String = ""
var hd2d_stage = null


func _ready() -> void:
	colliders = StaticBody2D.new()
	add_child(colliders)
	boulder_body = StaticBody2D.new()
	add_child(boulder_body)
	spike_traps = MapData.get_spike_traps()
	_rebuild_colliders()

	for lp: Vector2 in [MapData.RELIEF_POS, MapData.PLATE_POS, MapData.SCONCE_W_POS, MapData.SCONCE_E_POS, MapData.PEDESTAL_POS]:
		var pl: PointLight2D = assets.make_point_light(lp, 2.8, Color(1.0, 0.80, 0.38), 0.72)
		add_child(pl)
		shrine_lights.append(pl)

	DrawHelper.setup_layers(self)
	_build_interactables()
	clear_walk_portals()
	register_walk_portal("shrine_exit_south", MapData.EXIT_SOUTH_RECT, Vector2.DOWN, _on_exit_south, "v Return to Old Heverlee", "OLD HEVERLEE WOODS", "Zoet Water Creek")
	register_walk_portal("shrine_escape_east", MapData.BACK_STAIRS_RECT, Vector2.RIGHT, _on_exit_back_tunnel, "-> Ascend Cliffside Overlook", "OLD HEVERLEE LOOKOUT", "Cliffside Campfire & Kestrel")
	hd2d_stage = OldHeverleeShrineHD2DStageScript.new()
	add_child(hd2d_stage)
	hd2d_stage.setup(self, assets)


func _rebuild_colliders() -> void:
	for c in colliders.get_children():
		c.queue_free()
	static_colliders = MapData.get_static_colliders(GameState.shrine_gate1_open, GameState.shrine_gate2_open)
	for crect: Rect2 in static_colliders:
		add_box_collider(colliders, crect)
	for bc in boulder_body.get_children():
		bc.queue_free()
	var brect := Rect2(boulder_pos - Vector2(16, 15), Vector2(32, 30))
	add_box_collider(boulder_body, brect)
	var nav_cols := static_colliders.duplicate()
	nav_cols.append(brect)
	setup_navigation_grid(Rect2(Vector2.ZERO, MapData.WORLD_SIZE), nav_cols, 10.0, 20.0)


func _build_interactables() -> void:
	interactables = [
		{"id": "shr_relief", "name": "Examine Devildragon Relief", "pos": MapData.RELIEF_POS + Vector2(0, 24), "radius": 68.0, "callback": _on_inspect_relief},
		{"id": "shr_scout_note", "name": "Read Stained Field Journal", "pos": MapData.SCOUT_NOTE_POS, "radius": 58.0, "callback": _on_read_scout_note},
		{"id": "shr_reset_lever", "name": "Pull Counterweight Reset Lever", "pos": MapData.RESET_LEVER_POS, "radius": 58.0, "callback": _on_pull_reset_lever},
		{"id": "shr_spike_lever", "name": "Pull Bronze Spike Lever", "pos": MapData.SPIKE_LEVER_POS, "radius": 60.0, "callback": _on_pull_spike_lever},
		{"id": "shr_secret_chest", "name": "Open Brotherhood Reliquary", "pos": MapData.SECRET_CHEST_POS, "radius": 60.0, "callback": _on_open_secret_chest},
		{"id": "shr_tablet", "name": "Read Golden Vow Inscription", "pos": MapData.TABLET_POS + Vector2(0, 20), "radius": 64.0, "callback": _on_read_vow_tablet},
		{"id": "shr_key", "name": "Take Old Heverlee Shrine Key", "pos": MapData.PEDESTAL_POS, "radius": 66.0, "callback": _on_claim_relic_key},
	]


func enter_region(opts: Dictionary = {}) -> void:
	fx_sparks.clear()
	portal_cooldown = 0.85
	_last_command_kind = ""
	trap_time = 0.0
	trap_cooldown = 0.4
	reset_lever_pulled_t = 0.0
	bond_pulse_t = 2.0 if GameState.boy_heverlee_relic_found else -1.0
	GameState.active_perspective = "boy"
	GameState.book2_started = true
	if GameState.active_companion_stage < 1:
		GameState.active_companion_stage = 1
		GameState.brabant_hatched = true
	if int(GameState.current_step) < int(GameState.QuestStep.BOOK2_OLD_HEVERLEE):
		GameState.current_step = GameState.QuestStep.BOOK2_OLD_HEVERLEE
	GameState.unlock_realm_node("old_heverlee")

	boulder_pos = MapData.PLATE_POS if GameState.shrine_gate1_open else MapData.BOULDER_START_POS
	boulder_visual_pos = boulder_pos
	plate_pressed = (boulder_pos.distance_to(MapData.PLATE_POS) <= 18.0) or GameState.shrine_gate1_open
	sconce_w_lit = GameState.shrine_gate2_open
	sconce_e_lit = GameState.shrine_gate2_open
	_rebuild_colliders()

	player.position = opts.get("spawn", MapData.ENTRY_SPAWN)
	player.facing = opts.get("facing", Vector2.UP)
	player.visible = true
	player.cutscene_hidden = false
	player.can_move = true
	player.set_carry_prop("", "")

	if director != null and director.camera != null:
		director.camera.limit_left = 0
		director.camera.limit_top = 0
		director.camera.limit_right = int(MapData.WORLD_SIZE.x)
		director.camera.limit_bottom = int(MapData.WORLD_SIZE.y)
		director.camera.position = player.position

	_sync_hint_context()
	ui.set_hud_visible(true)
	ui.set_flight_hud_mode(false)
	ui.update_world_map_state("old_heverlee", player.position)
	ui.refresh_hud()
	SoundManager.set_ambience(get_ambience_track())
	if hd2d_stage != null:
		hd2d_stage.on_region_enter(opts)


func exit_region() -> void:
	if director != null and director.companion != null:
		director.companion.clear_hint_context()
	if hd2d_stage != null:
		hd2d_stage.on_region_exit()


func handle_region_input(event: InputEvent) -> bool:
	if hd2d_stage != null and hd2d_stage.handle_input(event):
		return true
	if player == null or not player.visible or (ui != null and ui.is_blocking_gameplay()):
		return false
	if event.is_action_pressed("rope_action") and not GameState.shrine_gate1_open and player.position.distance_to(boulder_pos) <= 46.0:
		var push_dir := (boulder_pos - player.position).normalized()
		if absf(push_dir.x) >= absf(push_dir.y):
			push_dir = Vector2(signf(push_dir.x), 0.0)
		else:
			push_dir = Vector2(0.0, signf(push_dir.y))
		_attempt_slide_boulder(push_dir)
		return true
	return false


func step_region(delta: float) -> void:
	step_water_layer()
	boulder_visual_pos = boulder_visual_pos.lerp(boulder_pos, clampf(delta * 14.0, 0.0, 1.0))
	if reset_lever_pulled_t > 0.0:
		reset_lever_pulled_t = maxf(0.0, reset_lever_pulled_t - delta)
	if bond_pulse_t >= 0.0 and bond_pulse_t < 2.5:
		bond_pulse_t += delta
	_step_boulder_push(delta)
	_step_spike_traps(delta)
	_step_fx(delta)
	if director != null and director.camera != null and player != null:
		director.camera.position = player.position
	if player != null and player.visible:
		update_nearest_interactable(player.position)
	if not is_hd2d_stage_visible():
		queue_redraw()
		queue_foreground_redraw()
	if hd2d_stage != null:
		hd2d_stage.step(delta, Time.get_ticks_msec() * 0.001)


func is_spike_up(trap: Dictionary) -> bool:
	if GameState.shrine_spikes_disabled:
		return false
	var cyc := fposmod(trap_time + float(trap.get("phase", 0.0)) * SPIKE_CYCLE_SEC, SPIKE_CYCLE_SEC)
	return cyc >= SPIKE_UP_START


func is_spike_warning(trap: Dictionary) -> bool:
	if GameState.shrine_spikes_disabled:
		return false
	var cyc := fposmod(trap_time + float(trap.get("phase", 0.0)) * SPIKE_CYCLE_SEC, SPIKE_CYCLE_SEC)
	return cyc >= SPIKE_WARN_START and cyc < SPIKE_UP_START


func _step_spike_traps(delta: float) -> void:
	if ui != null and ui.is_blocking_gameplay():
		return
	trap_time += delta
	if trap_cooldown > 0.0:
		trap_cooldown = maxf(0.0, trap_cooldown - delta)
	if GameState.shrine_spikes_disabled or player == null or not player.visible or not player.can_move or player.winch_dash_active:
		return
	if trap_cooldown > 0.0:
		return
	for tr: Dictionary in spike_traps:
		if is_spike_up(tr) and player.position.distance_to(Vector2(tr["pos"])) <= 20.0:
			trap_cooldown = 0.95
			_damage_player(1)
			break


func _damage_player(dmg: int) -> void:
	if player == null or player.is_invulnerable():
		return
	GameState.boy_hp = maxi(0, GameState.boy_hp - dmg)
	player.trigger_hurt_flash()
	SoundManager.play_hit()
	director.trigger_camera_shake(3.0, 0.22)
	_spawn_sparks(player.position, Color(0.96, 0.28, 0.24), 10)
	ui.refresh_hud()
	if GameState.boy_hp <= 0:
		ui.show_death_screen("Claimed by an ancient Golden Shrine floor trap.", Callable(self, "_retry_shrine"))


func _retry_shrine() -> void:
	GameState.boy_hp = GameState.boy_max_hp
	player.position = MapData.ENTRY_SPAWN
	player.facing = Vector2.UP
	trap_cooldown = 1.0
	ui.refresh_hud()


func _step_boulder_push(delta: float) -> void:
	if GameState.shrine_gate1_open or player == null or not player.can_move or (ui != null and ui.is_blocking_gameplay()):
		boulder_push_t = 0.0
		return
	var move_in := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if move_in.length() < 0.25 or player.position.distance_to(boulder_pos) > 42.0:
		boulder_push_t = 0.0
		return
	var to_b := (boulder_pos - player.position).normalized()
	if to_b.dot(move_in.normalized()) < 0.45:
		boulder_push_t = 0.0
		return
	boulder_push_t += delta
	if boulder_push_t >= 0.16:
		boulder_push_t = 0.0
		var axis := Vector2(signf(to_b.x), 0.0) if absf(to_b.x) >= absf(to_b.y) else Vector2(0.0, signf(to_b.y))
		_attempt_slide_boulder(axis)


func _attempt_slide_boulder(dir_v: Vector2) -> void:
	var nxt := boulder_pos + dir_v * 42.0
	if point_hits_colliders(nxt, static_colliders, 15.0):
		return
	boulder_pos = nxt
	SoundManager.play_cage_break()
	director.trigger_camera_shake(1.6, 0.14)
	_spawn_sparks(boulder_pos, Color(0.86, 0.80, 0.62), 10)
	if boulder_pos.distance_to(MapData.PLATE_POS) <= 22.0 and not plate_pressed:
		boulder_pos = MapData.PLATE_POS
		plate_pressed = true
		SoundManager.play_chime()
		director.trigger_camera_shake(2.6, 0.25)
		_spawn_sparks(MapData.PLATE_POS, Color(0.98, 0.84, 0.34), 14)
		_spawn_sparks(MapData.SERPENT_VENT_POS, Color(0.98, 0.84, 0.34), 16)
		_sync_hint_context()
	_rebuild_colliders()


func _on_pull_reset_lever() -> void:
	if GameState.shrine_gate1_open:
		return
	reset_lever_pulled_t = 0.9
	boulder_pos = MapData.BOULDER_START_POS
	plate_pressed = false
	_rebuild_colliders()
	SoundManager.play_cage_break()
	director.trigger_camera_shake(2.0, 0.20)
	_spawn_sparks(MapData.RESET_LEVER_POS, Color(0.94, 0.78, 0.34), 10)
	_spawn_sparks(MapData.BOULDER_START_POS, Color(0.88, 0.82, 0.66), 14)
	_sync_hint_context()


func _on_pull_spike_lever() -> void:
	if GameState.shrine_spikes_disabled:
		return
	GameState.shrine_spikes_disabled = true
	SoundManager.play_cage_break()
	SoundManager.play_chime()
	director.trigger_camera_shake(2.8, 0.28)
	_spawn_sparks(MapData.SPIKE_LEVER_POS, Color(0.98, 0.84, 0.34), 16)
	for tr: Dictionary in spike_traps:
		_spawn_sparks(Vector2(tr["pos"]), Color(0.82, 0.86, 0.92), 5)


func _on_open_secret_chest() -> void:
	if GameState.shrine_secret_chest_open:
		return
	GameState.shrine_secret_chest_open = true
	GameState.add_item("Golden Scale Medallion")
	GameState.add_dragon_bond(15)
	GameState.boy_hp = GameState.boy_max_hp
	SoundManager.play_chime()
	director.trigger_camera_shake(2.2, 0.22)
	_spawn_sparks(MapData.SECRET_CHEST_POS, Color(1.0, 0.86, 0.36), 24)
	ui.refresh_hud()
	ui.show_dialogue([
		{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": "An obsidian-and-gold scale medallion wrapped in Brotherhood oilcloth... still warm to the touch."},
		{"speaker": GameState.gold_dragon_name, "telepathic": true, "text": "It hums like my own ribs! Our ancestors hid keepsakes here for whoever came after them."}
	])


func _on_read_scout_note() -> void:
	SoundManager.play_chime()
	ui.show_parchment_note(
		"Stained Inquisitor Sapper's Page",
		"Third night beneath the Old Heverlee roots. Brother Hendriks broke his crowbar on the iron portcullis.\n\n"
		+ "The basalt keystone slides cleanly along its floor groove onto the bronze counterweight—we heard the narrow serpent-grate unlatch in the east wall, yet no man born can squeeze through a flue built for a drake.\n\n"
		+ "Water rises from the northern sluice beyond the gate. If the Cardinal wants this vault cracked, let him send black-powder—my lantern oil is spent.",
		"— Sapper Willem, Inquisitor Detachment IV"
	)


func _on_read_vow_tablet() -> void:
	SoundManager.play_chime()
	ui.show_parchment_note(
		"Carved Vow of the First Golden Shrine",
		"\"Here slept the First Sovereign of Obsidian and Gold, whose wing-spars shone like forged sun-wire against the night.\n\n"
		+ "When the Red Prelates sought to bleed a living wyrm into iron chains to birth a Devildragon, the Three Houses of Brabant forged three warded keys—one buried beneath the roots of Old Heverlee, one lost to the Meuse Gorge, and one sealed in the eastern crags.\n\n"
		+ "Only hand and wing bound in trust may wake the gold and walk out into daylight.\"",
		"— Brotherhood Masonry Charter, Year of the Comet"
	)


func get_rope_anchors() -> Array[Vector2]:
	return [MapData.CHASM_POST_W, MapData.CHASM_POST_E]


func on_rope_cast_hit(target_pos: Vector2, _knot_id: String) -> void:
	if target_pos.distance_to(MapData.CHASM_POST_E) <= 70.0 and player.position.x < MapData.CHASM_RECT.position.x:
		player.start_winch_dash(MapData.CHASM_POST_E + Vector2(28, 0), MapData.CHASM_POST_E)
		_spawn_sparks(MapData.CHASM_POST_E, Color(0.96, 0.84, 0.36), 12)
	elif target_pos.distance_to(MapData.CHASM_POST_W) <= 70.0 and player.position.x > MapData.CHASM_RECT.end.x:
		player.start_winch_dash(MapData.CHASM_POST_W + Vector2(-28, 0), MapData.CHASM_POST_W)
		_spawn_sparks(MapData.CHASM_POST_W, Color(0.96, 0.84, 0.36), 12)


func find_dragon_command_target(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> Dictionary:
	var ppos := player.position if player != null else origin
	if not GameState.shrine_gate1_open and (origin.distance_to(MapData.SERPENT_VENT_POS) <= 95.0 or ppos.distance_to(MapData.SERPENT_VENT_POS) <= 95.0 or target_pos.distance_to(MapData.SERPENT_VENT_POS) <= 88.0):
		return {"kind": "vent_crawl", "target_pos": MapData.SERPENT_VENT_POS, "stand_pos": MapData.SERPENT_VENT_POS + Vector2(0, 26)}
	if not sconce_w_lit and (origin.distance_to(MapData.SCONCE_W_POS) <= 95.0 or ppos.distance_to(MapData.SCONCE_W_POS) <= 95.0 or target_pos.distance_to(MapData.SCONCE_W_POS) <= 88.0):
		return {"kind": "ember_puff", "target_pos": MapData.SCONCE_W_POS, "stand_pos": MapData.SCONCE_W_POS + Vector2(0, 26)}
	if not sconce_e_lit and (origin.distance_to(MapData.SCONCE_E_POS) <= 95.0 or ppos.distance_to(MapData.SCONCE_E_POS) <= 95.0 or target_pos.distance_to(MapData.SCONCE_E_POS) <= 88.0):
		return {"kind": "ember_puff", "target_pos": MapData.SCONCE_E_POS, "stand_pos": MapData.SCONCE_E_POS + Vector2(0, 26)}
	return {}


func on_dragon_command(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> bool:
	_last_command_kind = ""
	if not GameState.shrine_gate1_open and (origin.distance_to(MapData.SERPENT_VENT_POS) <= 95.0 or target_pos.distance_to(MapData.SERPENT_VENT_POS) <= 88.0):
		if not plate_pressed:
			SoundManager.play_hit()
			_spawn_sparks(MapData.SERPENT_VENT_POS, Color(0.75, 0.42, 0.36), 8)
			return false
		_last_command_kind = "vent_crawl"
		GameState.shrine_gate1_open = true
		_rebuild_colliders()
		SoundManager.play_cage_break()
		SoundManager.play_chime()
		director.trigger_camera_shake(3.2, 0.30)
		_spawn_sparks(MapData.GATE1_RECT.get_center(), Color(0.98, 0.84, 0.38), 22)
		_sync_hint_context()
		return true
	if not sconce_w_lit and (origin.distance_to(MapData.SCONCE_W_POS) <= 95.0 or target_pos.distance_to(MapData.SCONCE_W_POS) <= 88.0):
		_last_command_kind = "ember_puff"
		sconce_w_lit = true
		SoundManager.play_campfire_warm()
		_spawn_sparks(MapData.SCONCE_W_POS, Color(1.0, 0.78, 0.28), 18)
		_check_gate2()
		return true
	if not sconce_e_lit and (origin.distance_to(MapData.SCONCE_E_POS) <= 95.0 or target_pos.distance_to(MapData.SCONCE_E_POS) <= 88.0):
		_last_command_kind = "ember_puff"
		sconce_e_lit = true
		SoundManager.play_campfire_warm()
		_spawn_sparks(MapData.SCONCE_E_POS, Color(1.0, 0.78, 0.28), 18)
		_check_gate2()
		return true
	return false


func _check_gate2() -> void:
	if sconce_w_lit and sconce_e_lit and not GameState.shrine_gate2_open:
		GameState.shrine_gate2_open = true
		_rebuild_colliders()
		SoundManager.play_cage_break()
		SoundManager.play_chime()
		director.trigger_camera_shake(3.4, 0.34)
		_spawn_sparks(MapData.GATE2_RECT.get_center(), Color(0.98, 0.84, 0.38), 24)
		_sync_hint_context()


func get_last_dragon_command_kind() -> String:
	return _last_command_kind


func _on_inspect_relief() -> void:
	GameState.shrine_ritual_seen = true
	SoundManager.play_chime()
	ui.show_dialogue([
		{"speaker": GameState.gold_dragon_name, "telepathic": true, "text": "Look at that horned shadow above the chained dragons... crimson veins pouring into an iron vessel. That's why Church inquisitors harvest hearts alive."},
		{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": "A Devildragon ritual... Mother and Father sealed the key inside this vault so nobody could awaken it."}
	])


func _on_claim_relic_key() -> void:
	if GameState.boy_heverlee_relic_found:
		return
	GameState.boy_heverlee_relic_found = true
	GameState.boy_hp = GameState.boy_max_hp
	GameState.add_item("Old Heverlee Shrine Key")
	GameState.add_dragon_bond(20)
	bond_pulse_t = 0.0
	SoundManager.play_chime()
	director.trigger_camera_shake(4.5, 0.45)
	_spawn_sparks(MapData.PEDESTAL_POS, Color(1.0, 0.88, 0.36), 32)
	for sc: Vector2 in MapData.get_sanctum_columns():
		_spawn_sparks(sc, Color(1.0, 0.82, 0.30), 10)
	_spawn_sparks(MapData.BACK_STAIRS_RECT.get_center(), Color(0.96, 0.90, 0.68), 16)
	ui.refresh_hud()
	ui.show_dialogue([
		{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": "The Old Heverlee Shrine Key... still warm beneath the dust! And look—the eastern wall just parted to reveal stairs toward daylight!"},
		{"speaker": GameState.gold_dragon_name, "telepathic": true, "text": "Our bond just rang like sun-struck gold! Follow that breeze east—Kestrel will find us on the ridge above."}
	])
	_sync_hint_context()


func _on_exit_south() -> void:
	director.load_region("old_heverlee", {"spawn": preload("res://scripts/regions/OldHeverleeMapData.gd").SHRINE_EXIT_SPAWN, "facing": Vector2.DOWN})


func _on_exit_back_tunnel() -> void:
	director.load_region("old_heverlee", {"spawn": preload("res://scripts/regions/OldHeverleeMapData.gd").SHRINE_BACK_SPAWN, "facing": Vector2.RIGHT})


func is_portal_unlocked(id: String) -> bool:
	if id == "shrine_escape_east":
		return GameState.boy_heverlee_relic_found
	return true


func is_interactable_active(id: String) -> bool:
	if id == "shr_key":
		return not GameState.boy_heverlee_relic_found
	if id == "shr_reset_lever":
		return not GameState.shrine_gate1_open and boulder_pos.distance_to(MapData.BOULDER_START_POS) > 8.0
	if id == "shr_spike_lever":
		return not GameState.shrine_spikes_disabled
	if id == "shr_secret_chest":
		return not GameState.shrine_secret_chest_open
	return true


func _sync_hint_context() -> void:
	if director == null or director.companion == null:
		return
	if not GameState.shrine_gate1_open:
		if not plate_pressed:
			director.companion.set_hint_context("shr_boulder", ["Notice that bronze floor plate east of the carved stone cube? Something heavy needs to anchor it down first."], MapData.BOULDER_START_POS, 28.0)
		else:
			director.companion.set_hint_context("shr_vent", ["The bronze counterweight dropped open the serpent grate! Let me slip through and unbolt the stone gate."], MapData.SERPENT_VENT_POS, 28.0)
	elif not GameState.shrine_gate2_open:
		director.companion.set_hint_context("shr_sconces", ["Watch the rhythmic floor spikes ahead! Two unlit braziers guard each bank of the chasm—kindle both to wake the golden conduit."], MapData.SCONCE_W_POS, 28.0)
	elif not GameState.boy_heverlee_relic_found:
		director.companion.set_hint_context("shr_key", ["Gold light sings off that sanctum plinth ahead!"], MapData.PEDESTAL_POS, 28.0)
	else:
		director.companion.clear_hint_context()


func _step_fx(delta: float) -> void:
	for i in range(fx_sparks.size() - 1, -1, -1):
		var sp: Dictionary = fx_sparks[i]
		sp["life"] = float(sp["life"]) - delta
		sp["pos"] = Vector2(sp["pos"]) + Vector2(sp["vel"]) * delta
		if float(sp["life"]) <= 0.0:
			fx_sparks.remove_at(i)


func _spawn_sparks(origin: Vector2, col: Color, count: int = 12) -> void:
	for _i in range(count):
		var a := randf() * TAU
		var s := randf_range(28.0, 92.0)
		fx_sparks.append({"pos": origin, "vel": Vector2(cos(a), sin(a)) * s, "life": randf_range(0.28, 0.55), "max_life": 0.55, "sz": randf_range(2.2, 3.8), "col": col})


func get_surface_at(_pos: Vector2) -> String:
	return "cobble"


func get_ambience_track() -> String:
	return "amb_catacombs" if AudioServer.get_bus_count() >= 0 else "amb_dawn_tension"


func get_lighting_tint() -> Color:
	return Color(0.68, 0.66, 0.72)


func update_region_lights(_time_val: float) -> void:
	sync_light_frustum(shrine_lights, true)


func _draw() -> void:
	if is_hd2d_stage_visible():
		return
	DrawHelper.draw_region_entities(self, Time.get_ticks_msec() * 0.001)
