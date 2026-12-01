extends "res://scripts/regions/RegionBase.gd"

## Book II Act I Part 2 — Haunted Old Heverlee Woods (2200x1500):
## Features Parents' 9-Year-Old Ambush Forensics (Show, Don't Tell + Gold-Sense reaction),
## Zoet Water Creek (stepping ford & Rope Grapple gap), Church Inquisitor Scout Camp,
## Ember Puff Bramble Clearing into the First Golden Dragon Shrine, and Kestrel Courier Campfire Handoff.

const MapData := preload("res://scripts/regions/OldHeverleeMapData.gd")
const DrawHelper := preload("res://scripts/regions/OldHeverleeDraw.gd")
const PlayerCombatHelperScript := preload("res://scripts/systems/PlayerCombatHelper.gd")
const OldHeverleeHD2DStageScript := preload("res://scripts/hd2d/OldHeverleeHD2DStage.gd")

var static_colliders: Array[Rect2] = []
var scouts: Array[Dictionary] = []
var enemy_bolts: Array[Dictionary] = []
var fx_sparks: Array[Dictionary] = []
var wood_lights: Array[PointLight2D] = []
var _last_command_kind: String = ""
var hd2d_stage = null


func _ready() -> void:
	colliders = StaticBody2D.new()
	add_child(colliders)
	_rebuild_colliders()
	for lp: Vector2 in [MapData.CIPHER_TABLE_POS, MapData.SHRINE_DOOR_RECT.get_center(), MapData.OVERLOOK_FIRE_POS]:
		var pl: PointLight2D = assets.make_point_light(lp + Vector2(0, -10), 2.8, Color(1.0, 0.78, 0.36), 0.78)
		add_child(pl)
		wood_lights.append(pl)

	DrawHelper.setup_layers(self)
	_build_interactables()
	clear_walk_portals()
	register_walk_portal("hev_to_louvain", MapData.NORTH_PORTAL_RECT, Vector2.UP, _on_exit_north, "^ Louvain South Gate", "LOUVAIN — NAAMSEPOORT", "Walled University City")
	walk_portals[walk_portals.size() - 1]["is_open_world_portal"] = true
	register_walk_portal("hev_to_shrine", MapData.SHRINE_DOOR_RECT, Vector2.UP, _on_enter_shrine, "^ Descend to Golden Shrine", "FIRST GOLDEN DRAGON SHRINE", "Subterranean Relic Vault")
	register_walk_portal("hev_to_meuse", MapData.EAST_MEUSE_PORTAL_RECT, Vector2.RIGHT, _on_exit_east_meuse, "> Meuse Crossroads", "MEUSE TOLL-BRIDGE & CROSSROADS", "The Gilded Boar Inn & Noble Pastures")
	walk_portals[walk_portals.size() - 1]["is_open_world_portal"] = true
	hd2d_stage = OldHeverleeHD2DStageScript.new()
	add_child(hd2d_stage)
	if open_world_mounted and director != null and director.get("hd2d_world_host") != null:
		var wh: Node = director.get("hd2d_world_host")
		var atlas := preload("res://scripts/world/WorldAtlasData.gd")
		var meta: Dictionary = atlas.get_region_meta("old_heverlee")
		hd2d_stage.configure_as_world_chunk(
			wh, "old_heverlee", world_offset,
			float(meta.get("px_per_m", 36.0)),
			Vector2(meta.get("local_origin_2d", Vector2(1100.0, 750.0))),
			atlas.get_chunk_root_3d_pos("old_heverlee"),
			1.0
		)
		hd2d_stage.setup(self, assets)
		wh.register_chunk("old_heverlee", self, hd2d_stage)
	else:
		hd2d_stage.setup(self, assets)


func _rebuild_colliders() -> void:
	for c in colliders.get_children():
		c.queue_free()
	static_colliders = MapData.get_static_colliders(GameState.heverlee_briar_burned)
	# Thin cliff-edge colliders around the +1.4m SE Overlook Bluff (leaving West & East timber stairs wide open)
	static_colliders.append_array([
		Rect2(1748.0, 1058.0, 300.0, 12.0),   # North cliff rim of SE Overlook
		Rect2(1748.0, 1334.0, 300.0, 12.0),   # South cliff rim of SE Overlook
		Rect2(1742.0, 1064.0, 12.0, 44.0),    # West rim north of West Timber Steps
		Rect2(1742.0, 1190.0, 12.0, 150.0),   # West rim south of West Timber Steps
		Rect2(2042.0, 1128.0, 12.0, 212.0),   # East rim south of East Timber Steps
	])
	if open_world_mounted:
		static_colliders = _subtract_collider_openings(static_colliders, [
			Rect2(1036.0, -24.0, 128.0, 72.0),
			Rect2(2150.0, 1020.0, 80.0, 128.0),
		])
	for crect: Rect2 in static_colliders:
		add_box_collider(colliders, crect)
	setup_navigation_grid(Rect2(Vector2.ZERO, MapData.WORLD_SIZE), static_colliders, 10.0, 20.0)


func _subtract_collider_openings(rects: Array[Rect2], openings: Array[Rect2]) -> Array[Rect2]:
	var cur: Array[Rect2] = rects.duplicate()
	for op: Rect2 in openings:
		var nxt: Array[Rect2] = []
		for r: Rect2 in cur:
			if not r.intersects(op):
				nxt.append(r)
				continue
			var ix0: float = maxf(r.position.x, op.position.x)
			var ix1: float = minf(r.end.x, op.end.x)
			var iy0: float = maxf(r.position.y, op.position.y)
			var iy1: float = minf(r.end.y, op.end.y)
			if r.position.y < iy0:
				nxt.append(Rect2(r.position.x, r.position.y, r.size.x, iy0 - r.position.y))
			if iy1 < r.end.y:
				nxt.append(Rect2(r.position.x, iy1, r.size.x, r.end.y - iy1))
			if r.position.x < ix0:
				nxt.append(Rect2(r.position.x, iy0, ix0 - r.position.x, iy1 - iy0))
			if ix1 < r.end.x:
				nxt.append(Rect2(ix1, iy0, r.end.x - ix1, iy1 - iy0))
		cur = nxt
	return cur


func _build_interactables() -> void:
	interactables = [
		{"id": "hev_ambush", "name": "Examine Shattered Yew Bow", "pos": MapData.AMBUSH_STUMP_POS, "radius": 68.0, "callback": _on_inspect_ambush},
		{"id": "hev_cipher", "name": "Read Inquisitor Scout Dispatch", "pos": MapData.CIPHER_TABLE_POS, "radius": 66.0, "callback": _on_read_cipher},
		{"id": "hev_fire", "name": "Cliff Overlook Campfire", "pos": MapData.OVERLOOK_FIRE_POS, "radius": 72.0, "callback": _on_interact_campfire},
		{"id": "hev_kestrel", "name": "Tie Dispatch to Kestrel's Band", "pos": MapData.KESTREL_ROCK_POS, "radius": 72.0, "callback": _on_handoff_kestrel},
	]


func enter_region(opts: Dictionary = {}) -> void:
	fx_sparks.clear()
	enemy_bolts.clear()
	portal_cooldown = 0.85
	_last_command_kind = ""

	GameState.active_perspective = "boy"
	GameState.book2_started = true
	if GameState.active_companion_stage < 1:
		GameState.active_companion_stage = 1
		GameState.brabant_hatched = true
	if int(GameState.current_step) < int(GameState.QuestStep.BOOK2_OLD_HEVERLEE):
		GameState.current_step = GameState.QuestStep.BOOK2_OLD_HEVERLEE
	GameState.unlock_realm_node("old_heverlee")

	scouts.assign([] if GameState.heverlee_scouts_cleared else MapData.get_scouts())
	_rebuild_colliders()

	var spawn: Vector2 = opts.get("spawn", MapData.NORTH_ENTRY_SPAWN)
	set_player_local_pos(spawn)
	player.facing = opts.get("facing", Vector2.DOWN)
	player.visible = true
	player.cutscene_hidden = false
	player.can_move = true
	player.set_carry_prop("", "")

	if director != null and director.camera != null:
		if not open_world_mounted:
			director.camera.limit_left = 0
			director.camera.limit_top = 0
			director.camera.limit_right = int(MapData.WORLD_SIZE.x)
			director.camera.limit_bottom = int(MapData.WORLD_SIZE.y)
		director.camera.position = player.position

	_sync_hint_context()
	ui.set_hud_visible(true)
	ui.set_flight_hud_mode(false)
	ui.update_world_map_state("old_heverlee", get_player_local_pos())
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
	return false


func step_region(delta: float) -> void:
	step_water_layer()
	_step_scouts(delta)
	_step_bolts(delta)
	_step_fx(delta)
	if director != null and director.camera != null and player != null:
		director.camera.position = player.position
	if player != null and player.visible:
		update_nearest_interactable(get_player_local_pos())
	if not is_hd2d_stage_visible():
		queue_redraw()
		queue_foreground_redraw()
	if hd2d_stage != null:
		hd2d_stage.step(delta, Time.get_ticks_msec() * 0.001)


func _step_scouts(delta: float) -> void:
	if scouts.is_empty():
		return
	var ppos: Vector2 = get_player_local_pos() if player != null else Vector2.ZERO
	var alive_count := 0
	for s: Dictionary in scouts:
		if int(s["hp"]) <= 0:
			continue
		alive_count += 1
		if bool(s.get("permanently_bound", false)):
			continue
		if float(s.get("snared_t", 0.0)) > 0.0:
			s["snared_t"] = maxf(0.0, float(s["snared_t"]) - delta)
			continue
		if float(s.get("stun", 0.0)) > 0.0:
			s["stun"] = maxf(0.0, float(s["stun"]) - delta)
			continue
		var sp := Vector2(s["pos"])
		var d_p := sp.distance_to(ppos)
		if d_p < 220.0 and player.visible:
			var to_p := (ppos - sp).normalized()
			s["dir"] = to_p
			s["timer"] = float(s.get("timer", 0.6)) - delta
			if String(s["kind"]) == "shield":
				var nxt := sp + to_p * 62.0 * delta
				if not point_hits_colliders(nxt, static_colliders, 10.0):
					s["pos"] = nxt
				if d_p < 24.0 and float(s["timer"]) <= 0.0:
					s["timer"] = 1.1
					_damage_boy(1)
			else:
				if float(s["timer"]) <= 0.0:
					s["timer"] = 1.85
					enemy_bolts.append({"pos": sp + to_p * 14.0, "dir": to_p, "life": 1.6})
					SoundManager.play_swing()
		else:
			var pts: Array = s["pts"]
			var wp := int(s["wp"])
			var tgt := Vector2(pts[wp])
			if sp.distance_to(tgt) < 8.0:
				s["wp"] = (wp + 1) % pts.size()
			else:
				var mv := (tgt - sp).normalized()
				s["dir"] = mv
				s["pos"] = sp + mv * 34.0 * delta
	if alive_count == 0 and not GameState.heverlee_scouts_cleared:
		GameState.heverlee_scouts_cleared = true
		SoundManager.play_chime()
		_sync_hint_context()


func _step_bolts(delta: float) -> void:
	for i in range(enemy_bolts.size() - 1, -1, -1):
		var b: Dictionary = enemy_bolts[i]
		b["pos"] = Vector2(b["pos"]) + Vector2(b["dir"]) * 240.0 * delta
		b["life"] = float(b["life"]) - delta
		var bp := Vector2(b["pos"])
		var hit_wall := false
		for cr: Rect2 in static_colliders:
			if cr.has_point(bp):
				hit_wall = true
				break
		if hit_wall or float(b["life"]) <= 0.0:
			enemy_bolts.remove_at(i)
		elif player != null and player.visible and bp.distance_to(get_player_local_pos()) <= 15.0:
			enemy_bolts.remove_at(i)
			_damage_boy(1)


func _damage_boy(amt: int) -> void:
	if player != null and player.is_invulnerable():
		return
	GameState.boy_hp = maxi(0, GameState.boy_hp - amt)
	if player != null:
		player.trigger_hurt_flash()
	SoundManager.play_hit()
	ui.refresh_hud()
	if GameState.boy_hp <= 0:
		GameState.boy_hp = GameState.boy_max_hp
		set_player_local_pos(MapData.NORTH_ENTRY_SPAWN)
		ui.refresh_hud()


func get_rope_anchors() -> Array[Vector2]:
	return [MapData.ROPE_POST_N, MapData.ROPE_POST_S]


func on_rope_cast_hit(target_pos: Vector2, knot_id: String) -> void:
	var ppos := get_player_local_pos()
	if target_pos.distance_to(MapData.ROPE_POST_S) <= 68.0 and ppos.y < 765.0:
		player.start_winch_dash(to_world_2d(MapData.ROPE_POST_S + Vector2(0, 26)), to_world_2d(MapData.ROPE_POST_S))
		_spawn_sparks(MapData.ROPE_POST_S, Color(0.96, 0.84, 0.40), 12)
		return
	if target_pos.distance_to(MapData.ROPE_POST_N) <= 68.0 and ppos.y > 830.0:
		player.start_winch_dash(to_world_2d(MapData.ROPE_POST_N + Vector2(0, -26)), to_world_2d(MapData.ROPE_POST_N))
		_spawn_sparks(MapData.ROPE_POST_N, Color(0.96, 0.84, 0.40), 12)
		return
	var res := PlayerCombatHelperScript.resolve_knot_targets(knot_id, ppos, target_pos, scouts)
	if bool(res.get("hit", false)):
		var zipped = res.get("zipped_target", null)
		if zipped is Dictionary and not zipped.is_empty():
			var z_ref: Dictionary = zipped
			var zpos := Vector2(z_ref["pos"])
			var pull_dir := (zpos - ppos).normalized()
			if pull_dir.length_squared() < 0.01:
				pull_dir = Vector2.RIGHT
			var dest := zpos - pull_dir * 26.0
			player.start_winch_dash(to_world_2d(dest), to_world_2d(zpos), func():
				var cur_p := Vector2(z_ref["pos"])
				z_ref["stun"] = maxf(float(z_ref.get("stun", 0.0)), 0.7)
				_spawn_sparks(cur_p, Color(1.0, 0.86, 0.36), 16)
				SoundManager.play_hit()
			)
		for b in res.get("bound", []):
			_spawn_sparks(Vector2(b["pos"]), Color(0.95, 0.72, 0.24), 14)
		for snared in res.get("snared", []):
			snared["snared_t"] = maxf(float(snared.get("snared_t", 0.0)), 3.2)
			_spawn_sparks(Vector2(snared["pos"]), Color(0.45, 0.90, 0.72), 12)
		for yanked in res.get("yanked", []):
			_spawn_sparks(Vector2(yanked["pos"]), Color(0.98, 0.56, 0.30), 14)
			SoundManager.play_cage_break()
		SoundManager.play_rope()


func on_knife_slash(tip_pos: Vector2, aim_dir: Vector2) -> void:
	var slash_meta: Dictionary = player.get_last_slash_meta() if player != null and player.has_method("get_last_slash_meta") else {}
	var dmg: int = maxi(1, int(slash_meta.get("damage", 1)))
	for s: Dictionary in scouts:
		if int(s["hp"]) <= 0:
			continue
		var sp := Vector2(s["pos"])
		var diff := sp - get_player_local_pos()
		if sp.distance_to(tip_pos) <= 36.0 or (diff.length() <= 46.0 and diff.normalized().dot(aim_dir.normalized()) >= 0.10):
			if bool(s.get("has_shield", false)) and float(s.get("snared_t", 0.0)) <= 0.0 and float(s.get("stun", 0.0)) <= 0.0:
				_spawn_sparks(Vector2(s["pos"]), Color(0.75, 0.82, 0.90), 8)
				SoundManager.play_hit()
			else:
				s["hp"] = int(s["hp"]) - dmg
				s["stun"] = 0.45
				_spawn_sparks(Vector2(s["pos"]), Color(0.96, 0.56, 0.32), 12)
				SoundManager.play_cage_break()


func find_dragon_command_target(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> Dictionary:
	var ppos := get_player_local_pos() if player != null else origin
	if not GameState.heverlee_briar_burned and (origin.distance_to(MapData.BRIAR_POS) <= 95.0 or ppos.distance_to(MapData.BRIAR_POS) <= 95.0 or target_pos.distance_to(MapData.BRIAR_POS) <= 85.0):
		return {"kind": "ember_puff", "target_pos": MapData.BRIAR_POS, "stand_pos": MapData.BRIAR_POS + Vector2(0, 32)}
	return {}


func on_dragon_command(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> bool:
	_last_command_kind = ""
	if not GameState.heverlee_briar_burned and (origin.distance_to(MapData.BRIAR_POS) <= 95.0 or target_pos.distance_to(MapData.BRIAR_POS) <= 85.0):
		_last_command_kind = "ember_puff"
		GameState.heverlee_briar_burned = true
		_rebuild_colliders()
		SoundManager.play_campfire_warm()
		SoundManager.play_cage_break()
		_spawn_sparks(MapData.BRIAR_POS, Color(1.0, 0.72, 0.24), 22)
		if director != null and director.companion != null:
			director.companion.notify_progress()
		_sync_hint_context()
		return true
	return false


func get_last_dragon_command_kind() -> String:
	return _last_command_kind


func _on_inspect_ambush() -> void:
	GameState.heverlee_ambush_inspected = true
	GameState.add_dragon_bond(8)
	SoundManager.play_chime()
	ui.refresh_hud()
	ui.show_dialogue([
		{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": "Father's yew stave snapped in half... and crimson-fletched Inquisitor bolts buried deep inside the oak heartwood."},
		{"speaker": GameState.gold_dragon_name, "telepathic": true, "text": "Old bronze hums south across the creek below thick brambles. Your folk buried something fierce down there."}
	])
	_sync_hint_context()


func _on_read_cipher() -> void:
	if not GameState.inventory.has("Inquisitor Field Cipher"):
		GameState.add_item("Inquisitor Field Cipher")
		SoundManager.play_chime()
		ui.pulse_hud_icon("bag")
	ui.show_parchment_note(
		"Inquisitor Field Dispatch",
		"\"SWEEP ZOET WATER SOUTH BANK FOR SUNKEN SHRINE ENTRANCE.\n\nBARGE CONVOY SHIPS CAPTURED DRAKES TO NAMUR UPON BELL SIGNAL.\"",
		"Inquisitor Scout Cipher — Old Heverlee"
	)


func _on_interact_campfire() -> void:
	ui.open_campfire_roost(
		"old_heverlee",
		MapData.OVERLOOK_FIRE_POS,
		"Old Heverlee Cliff Lookout Fire",
		GameState.boy_heverlee_relic_found and not GameState.heverlee_kestrel_sent,
		"Dispatch Kestrel East to Captain Anna"
	)
	if ui.campfire_panel != null and not ui.campfire_panel.kestrel_handoff_requested.is_connected(_on_handoff_kestrel):
		ui.campfire_panel.kestrel_handoff_requested.connect(_on_handoff_kestrel, CONNECT_ONE_SHOT)


func _on_handoff_kestrel() -> void:
	if not GameState.boy_heverlee_relic_found or GameState.heverlee_kestrel_sent:
		return
	var already_flipped := GameState.post_leuven_flipped
	GameState.heverlee_kestrel_sent = true
	if not already_flipped:
		GameState.trigger_post_leuven_flip()
	GameState.player_coins += 25
	SoundManager.play_chime()
	ui.refresh_hud()
	var boy_line := (
		"Fly east to Anna, girl—tell her we pulled the Shrine Key out of Old Heverlee, the Church is bleeding dragons at Namur, and yes, I'm still retired at the Brabant Mill. Tell her to bring turnip seed if she visits."
		if already_flipped
		else "Fly east to Anna, girl—tell her the Church bleeds dragons at Namur, they took Clara, and oh yeah: I quit. Moved to a rent-free mill in Brabant. Tell her not to write."
	)
	ui.show_dialogue([
		{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(false), "text": boy_line},
		{
			"speaker": GameState.gold_dragon_name,
			"telepathic": true,
			"text": "Kestrel's wings vanish over the beech ridge. Anna is going to lose her mind—shall we head back to our Brabant Farmstead or keep roaming the open realm?",
			"choices": [
				{
					"label": "Head back to Brabant Water-Mill Farmstead!",
					"callback": func():
						if director != null:
							director.load_region("brabant_fens", {"spawn": Vector2(930, 680), "facing": Vector2.RIGHT, "hatched_state": true, "farm_claimed_arrival": true}),
					"reply": [],
				},
				{
					"label": "Stay in Old Heverlee Woods (Open World active)",
					"reply": [],
				},
			],
		},
	])


func _on_enter_shrine() -> void:
	SoundManager.play_door()
	director.load_region("old_heverlee_shrine", {"spawn": Vector2(360, 740), "facing": Vector2.UP})


func _on_exit_north() -> void:
	director.load_region("louvain", {"spawn": Vector2(1050, 1924), "facing": Vector2.UP})


func _on_exit_east_meuse() -> void:
	director.load_region("meuse_crossroads", {"spawn": Vector2(128, 752), "facing": Vector2.RIGHT, "hatched_state": true, "skip_intro": true})


func is_portal_unlocked(id: String) -> bool:
	if id == "hev_to_shrine":
		return GameState.heverlee_briar_burned
	return true


func is_interactable_active(id: String) -> bool:
	if id == "hev_kestrel":
		return GameState.boy_heverlee_relic_found and not GameState.heverlee_kestrel_sent
	return true


func _sync_hint_context() -> void:
	if director == null or director.companion == null:
		return
	if not GameState.heverlee_ambush_inspected:
		director.companion.set_hint_context("hev_ambush", ["Smoke and iron cling to that western oak clearing ahead—something wooden lies half-buried in the moss."], MapData.AMBUSH_STUMP_POS, 26.0)
	elif not GameState.heverlee_briar_burned:
		director.companion.set_hint_context("hev_briar", ["Dry brambles choke old golden stairs south of Zoet Water creek—one spark ought to clear them cleanly."], MapData.BRIAR_POS, 26.0)
	elif GameState.boy_heverlee_relic_found and not GameState.heverlee_kestrel_sent:
		director.companion.set_hint_context("hev_kestrel", ["A grey courier dragon settled on the overlook rock by our southern campfire—she's carrying empty message bands."], MapData.KESTREL_ROCK_POS, 28.0)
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


func get_surface_at(pos: Vector2) -> String:
	for fs: Rect2 in MapData.get_ford_stones():
		if fs.has_point(pos):
			return "cobble"
	return "grass"


func get_active_npc_colliders() -> Array:
	var list: Array = []
	if GameState.boy_heverlee_relic_found and not GameState.heverlee_kestrel_sent:
		list.append({"pos": MapData.KESTREL_ROCK_POS, "radius": 24.0})
	for s: Dictionary in scouts:
		if int(s.get("hp", 0)) > 0:
			list.append(Vector2(s["pos"]))
	return list


func get_ambience_track() -> String:
	return "amb_dawn_tension"


func get_lighting_tint() -> Color:
	return Color(0.70, 0.72, 0.80) if GameState.boy_heverlee_relic_found else Color(0.76, 0.78, 0.70)


func update_region_lights(_time_val: float) -> void:
	sync_light_frustum(wood_lights, true)


func _draw() -> void:
	if is_hd2d_stage_visible():
		return
	DrawHelper.draw_region_entities(self, Time.get_ticks_msec() * 0.001)
