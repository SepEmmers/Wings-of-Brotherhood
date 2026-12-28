class_name StoryDirector3D
extends Node3D

## Data-driven GTA 6-style 3D Story, Lead Discovery, Kestrel Mail, Bartel Umwelt Clue,
## and Unmarked Secret Discovery Director.
## Automatically attached per district by SystemicRegionPack3D.
## Reads res://data/story/story_campaign.json (zero hardcoded prose or meme slang).

signal story_notice(msg: String)
signal lead_discovered(lead_id: String)
signal secret_discovered(secret_id: String, title: String)
signal story_beat_completed(beat_id: String, title: String)

const CAMPAIGN_JSON_PATH := "res://data/story/story_campaign.json"
const INTERACT_RADIUS := 3.4

static var _cached_campaign: Dictionary = {}

var region = null
var region_id: String = ""
var bus = null
var sandbox_physics = null
var _sample_ground_cb: Callable = Callable()

var _props_root: Node3D = null
var _interactables: Array[Dictionary] = [] # {"id", "kind", "pos", "radius", "data_key", "node", "midnight_only"}
var _kestrel_visual: Node3D = null
var _kestrel_wing_l: Node3D = null
var _kestrel_wing_r: Node3D = null
var _kestrel_flare_t: float = 0.0
var _grate_wyrm_glow: MeshInstance3D = null
var _grate_pos: Vector3 = Vector3.INF
var _grate_groan_played: bool = false
var _elapsed: float = 0.0
var _ash_cd: float = 0.0


static func get_campaign_data() -> Dictionary:
	if not _cached_campaign.is_empty():
		return _cached_campaign
	if not FileAccess.file_exists(CAMPAIGN_JSON_PATH):
		return {}
	var raw := FileAccess.get_file_as_string(CAMPAIGN_JSON_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		_cached_campaign = parsed
	return _cached_campaign


func setup(p_region: Node, p_region_id: String, p_bus, p_sandbox_physics, sample_cb: Callable) -> void:
	name = "StoryDirector3D"
	region = p_region
	region_id = p_region_id
	bus = p_bus
	sandbox_physics = p_sandbox_physics
	_sample_ground_cb = sample_cb

	if _props_root != null and is_instance_valid(_props_root):
		_props_root.queue_free()
	_props_root = Node3D.new()
	_props_root.name = "StoryProps3D"
	add_child(_props_root)
	_interactables.clear()
	_kestrel_visual = null
	_grate_wyrm_glow = null
	_grate_pos = Vector3.INF
	_grate_groan_played = false

	# Wire Dual-Signature Dragon Umwelt signal (cold slate-blue Master Bartel ash clues)
	if sandbox_physics != null and sandbox_physics.has_signal("ash_clue_sensed"):
		if not sandbox_physics.ash_clue_sensed.is_connected(_on_ash_clue_sensed):
			sandbox_physics.ash_clue_sensed.connect(_on_ash_clue_sensed)

	match region_id:
		"brabant_fens":
			_populate_brabant_fens()
		"heverlee_valley":
			_populate_heverlee_valley()
		"ghent_city":
			_populate_ghent_city()
		"port_of_bruges":
			_populate_port_of_bruges()


func _sample_y(x: float, z: float, y_off: float = 0.0) -> float:
	if _sample_ground_cb.is_valid():
		return float(_sample_ground_cb.call(x, z)) + y_off
	if bus != null and bus.has_method("sample_ground_y"):
		return float(bus.sample_ground_y(x, z)) + y_off
	return y_off


func _make_mat(col: Color, rough: float = 0.82, metallic: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


func _resolve_tokens(text: String) -> String:
	return text.replace("{BOY}", GameState.player_name).replace("{DRAGON}", GameState.gold_dragon_name)


func _build_dialogue_lines(raw_lines: Array) -> Array:
	var out: Array = []
	for entry in raw_lines:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry
		var spk := _resolve_tokens(str(d.get("speaker", "")))
		var port_key := str(d.get("portrait", "portrait_uncle.png"))
		var port := port_key
		if port_key == "boy_neutral":
			port = GameState.get_boy_portrait(false)
		elif port_key == "boy_angry":
			port = GameState.get_boy_portrait(true)
		elif port_key == "dragon":
			port = GameState.get_hatchling_portrait()
		var item := {
			"speaker": spk,
			"portrait": port,
			"text": _resolve_tokens(str(d.get("text", ""))),
		}
		if bool(d.get("telepathic", false)):
			item["telepathic"] = true
		out.append(item)
	return out


func _register_ash_clue(clue_id: String, pos: Vector3) -> void:
	if sandbox_physics == null or not ("ash_clues_ref" in sandbox_physics):
		return
	var data := get_campaign_data()
	var clues: Array = data.get("ash_clues", [])
	for c in clues:
		if c is Dictionary and str(c.get("id", "")) == clue_id:
			sandbox_physics.ash_clues_ref.append({
				"id": clue_id,
				"pos": pos,
				"title": str(c.get("title", "Cold-Ash Trace")),
				"mind_voice": str(c.get("mind_voice", "")),
			})
			return


# ==============================================================================
# REGION POPULATORS (WAVE A: EXISTING 4 PLAYABLE 3D DISTRICTS)
# ==============================================================================

func _populate_brabant_fens() -> void:
	# 1. Kestrel Porch Perch-Post at Brabant Water-Mill (-50.5, 19.2)
	var kestrel_pos := Vector3(-50.5, _sample_y(-50.5, 19.2), 19.2)
	var kestrel_node := _build_kestrel_perch_post(kestrel_pos)
	_interactables.append({
		"id": "kestrel_porch",
		"kind": "kestrel_mail",
		"pos": kestrel_pos,
		"radius": 3.4,
		"data_key": "kestrel_dynamic",
		"node": kestrel_node,
	})

	# 2. Tavern Noticeboard outside The Reed & Flagon (11.5, -10.5)
	var board_pos := Vector3(11.5, _sample_y(11.5, -10.5), -10.5)
	var board_node := _build_noticeboard_prop(board_pos, 0.35)
	_interactables.append({
		"id": "brabant_tavern_board",
		"kind": "noticeboard",
		"pos": board_pos,
		"radius": 3.4,
		"data_key": "brabant_tavern_board",
		"node": board_node,
	})

	# 3. St. Dymphna's Ridge Carved Ash-Herald Lintel & Scout Cache (102.0, 86.0)
	var shrine_pos := Vector3(102.0, _sample_y(102.0, 86.0), 86.0)
	var shrine_prop := _build_ash_lintel_cache(shrine_pos)
	_interactables.append({
		"id": "ch1_dymphna_stones",
		"kind": "story_scene",
		"pos": shrine_pos,
		"radius": 3.8,
		"data_key": "ch1_dymphna_stones",
		"node": shrine_prop,
	})
	_register_ash_clue("ash_brabant_dymphna", shrine_pos + Vector3(0.0, 1.0, 0.0))
	_register_ash_clue("ash_brabant_reliquary", Vector3(23.5, _sample_y(23.5, -84.0, 1.0), -84.0))

	# 4. UNMARKED DISCOVERY: The Sunken Bell of Reed-Hollow (-112.0, -34.0)
	var bell_pos := Vector3(-112.0, _sample_y(-112.0, -34.0), -34.0)
	var bell_node := _build_sunken_bell_prop(bell_pos)
	_interactables.append({
		"id": "secret_sunken_bell",
		"kind": "discovery",
		"pos": bell_pos,
		"radius": 3.8,
		"data_key": "secret_sunken_bell",
		"node": bell_node,
	})

	# 5. UNMARKED DISCOVERY: St. Dymphna's Echo Pocket (107.0, 91.5)
	var echo_pos := Vector3(107.0, _sample_y(107.0, 91.5), 91.5)
	var echo_node := _build_secret_cairn_prop(echo_pos, Color(0.56, 0.54, 0.48))
	_interactables.append({
		"id": "secret_dymphna_echo",
		"kind": "discovery",
		"pos": echo_pos,
		"radius": 3.5,
		"data_key": "secret_dymphna_echo",
		"node": echo_node,
	})

	# 6. UNMARKED DISCOVERY: The Willow Rope-Swing (-54.0, 56.0)
	var swing_pos := Vector3(-54.0, _sample_y(-54.0, 56.0), 56.0)
	var swing_node := _build_willow_swing_prop(swing_pos)
	_interactables.append({
		"id": "secret_willow_swing",
		"kind": "discovery",
		"pos": swing_pos,
		"radius": 3.8,
		"data_key": "secret_willow_swing",
		"node": swing_node,
	})

	# 7. Wave A2: Stealable Social Disguise Racks (Inquisitor Tabard & City Watch Cloak)
	var inq_rack_pos := Vector3(34.5, _sample_y(34.5, -74.0), -74.0)
	var inq_rack := _build_disguise_rack_prop(inq_rack_pos, "inquisitor", 0.3)
	_interactables.append({
		"id": "disguise_brabant_inquisitor",
		"kind": "disguise_rack",
		"pos": inq_rack_pos,
		"radius": 3.4,
		"data_key": "inquisitor",
		"node": inq_rack,
	})
	var watch_rack_pos := Vector3(46.0, _sample_y(46.0, 16.5), 16.5)
	var watch_rack := _build_disguise_rack_prop(watch_rack_pos, "watch", -0.5)
	_interactables.append({
		"id": "disguise_brabant_watch",
		"kind": "disguise_rack",
		"pos": watch_rack_pos,
		"radius": 3.4,
		"data_key": "watch",
		"node": watch_rack,
	})

	# 8. Wave A3: Chapter 1 Finale Set-Piece (Weir-Bastion Siege Signal Brazier)
	var brazier_pos := Vector3(46.5, _sample_y(46.5, -86.5), -86.5)
	var brazier_node := _build_siege_brazier_prop(brazier_pos)
	_interactables.append({
		"id": "ch1_finale_weir",
		"kind": "story_scene",
		"pos": brazier_pos,
		"radius": 4.0,
		"data_key": "ch1_finale_weir",
		"node": brazier_node,
	})


func _populate_heverlee_valley() -> void:
	# 1. Golden Goose Market Tax Noticeboard (-12.0, 3.0)
	var board_pos := Vector3(-12.0, _sample_y(-12.0, 3.0), 3.0)
	var board_node := _build_noticeboard_prop(board_pos, -0.4)
	_interactables.append({
		"id": "heverlee_market_board",
		"kind": "noticeboard",
		"pos": board_pos,
		"radius": 3.4,
		"data_key": "heverlee_market_board",
		"node": board_node,
	})

	# 2. Windmill Ridge Spare Crown-Gear (80.5, -14.5) -> ch1_windmill_rig
	var gear_pos := Vector3(80.5, _sample_y(80.5, -14.5), -14.5)
	var gear_node := _build_iron_gear_crate(gear_pos)
	_interactables.append({
		"id": "ch1_windmill_rig",
		"kind": "story_scene",
		"pos": gear_pos,
		"radius": 3.6,
		"data_key": "ch1_windmill_rig",
		"node": gear_node,
	})

	# 3. West Farmstead Lazy Hendrik Camp (-95.0, 19.0) -> chain_lazy_hendrik_p1
	var hendrik_pos := Vector3(-95.0, _sample_y(-95.0, 19.0), 19.0)
	var hendrik_node := _build_crate_camp_prop(hendrik_pos)
	_interactables.append({
		"id": "chain_lazy_hendrik_p1",
		"kind": "story_scene",
		"pos": hendrik_pos,
		"radius": 3.8,
		"data_key": "chain_lazy_hendrik_p1",
		"node": hendrik_node,
	})

	# Bartel cold-ash phial at Tithe-Cart Camp (28.5, 62.0)
	_register_ash_clue("ash_heverlee_phial", Vector3(28.5, _sample_y(28.5, 62.0, 1.0), 62.0))

	# 4. UNMARKED DISCOVERY: The "Fasting" Root Cellar behind Church Hill (-22.0, -114.0)
	var cellar_pos := Vector3(-22.0, _sample_y(-22.0, -114.0), -114.0)
	var cellar_node := _build_fasting_cellar_prop(cellar_pos)
	_interactables.append({
		"id": "secret_fasting_cellar",
		"kind": "discovery",
		"pos": cellar_pos,
		"radius": 3.6,
		"data_key": "secret_fasting_cellar",
		"node": cellar_node,
	})

	# 5. UNMARKED DISCOVERY: Windmill Daredevil Haystack (64.0, -8.0)
	var hay_pos := Vector3(64.0, _sample_y(64.0, -8.0), -8.0)
	var hay_node := _build_secret_cairn_prop(hay_pos, Color(0.76, 0.64, 0.28))
	_interactables.append({
		"id": "secret_windmill_haystack",
		"kind": "discovery",
		"pos": hay_pos,
		"radius": 3.6,
		"data_key": "secret_windmill_haystack",
		"node": hay_node,
	})

	# 6. Wave A2: Stealable Watch Cloak Line behind The Golden Goose yard (-18.5, -16.0)
	var h_rack_pos := Vector3(-18.5, _sample_y(-18.5, -16.0), -16.0)
	var h_rack := _build_disguise_rack_prop(h_rack_pos, "watch", 0.45)
	_interactables.append({
		"id": "disguise_heverlee_watch",
		"kind": "disguise_rack",
		"pos": h_rack_pos,
		"radius": 3.4,
		"data_key": "watch",
		"node": h_rack,
	})


func _populate_ghent_city() -> void:
	# 1. Sint-Michielsbrug Guild Toll Noticeboard (-13.5, 4.0)
	var board_pos := Vector3(-13.5, _sample_y(-13.5, 4.0), 4.0)
	var board_node := _build_noticeboard_prop(board_pos, 0.2)
	_interactables.append({
		"id": "ghent_bridge_board",
		"kind": "noticeboard",
		"pos": board_pos,
		"radius": 3.4,
		"data_key": "ghent_bridge_board",
		"node": board_node,
	})

	# 2. CHAPTER 2 FINALE: Gravensteen Subterranean Holding Grate (-48.0, -52.0)
	var grate_pos := Vector3(-48.0, _sample_y(-48.0, -52.0), -52.0)
	var grate_node := _build_gravensteen_holding_grate(grate_pos)
	_interactables.append({
		"id": "ch2_finale_gravensteen",
		"kind": "story_scene",
		"pos": grate_pos,
		"radius": 4.2,
		"data_key": "ch2_finale_gravensteen",
		"node": grate_node,
	})
	_register_ash_clue("ash_ghent_gravensteen", grate_pos + Vector3(0.0, 0.8, 0.0))

	# 3. Willemijn's Alley Woodcut Press (46.0, -18.0) -> chain_ghent_printer
	var press_pos := Vector3(46.0, _sample_y(46.0, -18.0), -18.0)
	var press_node := _build_woodcut_press_prop(press_pos)
	_interactables.append({
		"id": "chain_ghent_printer",
		"kind": "story_scene",
		"pos": press_pos,
		"radius": 3.6,
		"data_key": "chain_ghent_printer",
		"node": press_node,
	})

	# 4. UNMARKED DISCOVERY: The Wet Cellar (Midnight Fight Club under Sint-Michielsbrug, -16.0, -3.5)
	var wet_pos := Vector3(-16.0, _sample_y(-16.0, -3.5), -3.5)
	var wet_node := _build_wet_cellar_door(wet_pos)
	_interactables.append({
		"id": "secret_wet_cellar",
		"kind": "discovery",
		"pos": wet_pos,
		"radius": 3.5,
		"data_key": "secret_wet_cellar",
		"node": wet_node,
		"midnight_only": true,
	})

	# 5. UNMARKED DISCOVERY: Graslei Pigeon-King Dovecote (22.0, 14.0)
	var pigeon_pos := Vector3(22.0, _sample_y(22.0, 14.0), 14.0)
	var pigeon_node := _build_secret_cairn_prop(pigeon_pos, Color(0.68, 0.66, 0.64))
	_interactables.append({
		"id": "secret_pigeon_king",
		"kind": "discovery",
		"pos": pigeon_pos,
		"radius": 3.5,
		"data_key": "secret_pigeon_king",
		"node": pigeon_node,
	})

	# 6. UNMARKED DISCOVERY: Bad Poet's Gargoyle (-60.0, -60.0)
	var garg_pos := Vector3(-60.0, _sample_y(-60.0, -60.0), -60.0)
	var garg_node := _build_secret_cairn_prop(garg_pos, Color(0.38, 0.40, 0.42))
	_interactables.append({
		"id": "secret_bad_poet_gargoyle",
		"kind": "discovery",
		"pos": garg_pos,
		"radius": 3.6,
		"data_key": "secret_bad_poet_gargoyle",
		"node": garg_node,
	})

	# 7. Wave A2: Stealable Social Disguise Racks in Ghent (Gravensteen Inquisitor Tabard & Bridge Watch Cloak)
	var g_inq_pos := Vector3(-34.0, _sample_y(-34.0, -46.0), -46.0)
	var g_inq := _build_disguise_rack_prop(g_inq_pos, "inquisitor", -0.35)
	_interactables.append({
		"id": "disguise_ghent_inquisitor",
		"kind": "disguise_rack",
		"pos": g_inq_pos,
		"radius": 3.4,
		"data_key": "inquisitor",
		"node": g_inq,
	})
	var g_watch_pos := Vector3(-22.0, _sample_y(-22.0, 6.5), 6.5)
	var g_watch := _build_disguise_rack_prop(g_watch_pos, "watch", 0.65)
	_interactables.append({
		"id": "disguise_ghent_watch",
		"kind": "disguise_rack",
		"pos": g_watch_pos,
		"radius": 3.4,
		"data_key": "watch",
		"node": g_watch,
	})


func _populate_port_of_bruges() -> void:
	# 1. UNMARKED DISCOVERY: Low-Tide Smuggler's Mermaid Figurehead (-15.5, -14.5)
	var fig_pos := Vector3(-15.5, _sample_y(-15.5, -14.5), -14.5)
	var fig_node := _build_secret_cairn_prop(fig_pos, Color(0.32, 0.56, 0.52))
	_interactables.append({
		"id": "secret_bruges_figurehead",
		"kind": "discovery",
		"pos": fig_pos,
		"radius": 3.6,
		"data_key": "secret_bruges_figurehead",
		"node": fig_node,
	})

	# 2. Age-17 Post-Snap Return: Boudewijn's Bruges Staple-Charter Chest (-4.5, -14.0)
	if GameState.post_leuven_flipped or GameState.story_chapter >= 2:
		var ch_pos := Vector3(-4.5, _sample_y(-4.5, -14.0), -14.0)
		var ch_node := _build_ash_lintel_cache(ch_pos)
		_interactables.append({
			"id": "ch2_bruges_charter",
			"kind": "story_scene",
			"pos": ch_pos,
			"radius": 3.6,
			"data_key": "ch2_bruges_charter",
			"node": ch_node,
		})


# ==============================================================================
# INTERACTION & STEP LOOP
# ==============================================================================

func step_story(delta: float) -> void:
	_elapsed += delta
	_ash_cd = maxf(0.0, _ash_cd - delta)
	if _kestrel_visual != null and is_instance_valid(_kestrel_visual):
		var bob := sin(_elapsed * 2.4) * 0.04
		_kestrel_visual.position.y = 1.56 + bob
		var wing_ang := 0.14 + sin(_elapsed * 1.9) * 0.06
		if _kestrel_flare_t > 0.0:
			_kestrel_flare_t = maxf(0.0, _kestrel_flare_t - delta)
			wing_ang = 0.85 + sin(_elapsed * 18.0) * 0.25
		if _kestrel_wing_l != null:
			_kestrel_wing_l.rotation.z = wing_ang
		if _kestrel_wing_r != null:
			_kestrel_wing_r.rotation.z = -wing_ang
	# Wave A3: Chained Ochre Gale-Wing breathing glow & proximity audio cue beneath Gravensteen grate
	if _grate_wyrm_glow != null and is_instance_valid(_grate_wyrm_glow):
		var breath := 0.55 + 0.45 * sin(_elapsed * 1.45)
		var gmat := _grate_wyrm_glow.material_override as StandardMaterial3D
		if gmat != null:
			gmat.emission_energy_multiplier = 0.45 + breath * 1.15
		if not _grate_groan_played and region != null and "player" in region and is_instance_valid(region.player):
			var ppos: Vector3 = (region.player as Node3D).global_position
			if ppos.distance_to(_grate_pos) <= 10.5:
				_grate_groan_played = true
				if SoundManager != null and SoundManager.has_method("play_dragon_roar"):
					SoundManager.play_dragon_roar(2)
				story_notice.emit("Heavy chains rattle and a low breath rumbles beneath the Gravensteen grate...")


func trigger_chapter1_finale() -> bool:
	if GameState.is_story_beat_complete("ch1_finale_weir"):
		return false
	return _trigger_story_scene("ch1_finale_weir")


func try_interact(player_pos: Vector3) -> bool:
	var best: Dictionary = {}
	var best_d := 999.0
	for item in _interactables:
		var pos: Vector3 = item.get("pos", Vector3.ZERO)
		var rad: float = float(item.get("radius", INTERACT_RADIUS))
		var d := player_pos.distance_to(pos)
		if d <= rad and d < best_d:
			best_d = d
			best = item
	if best.is_empty():
		return false

	var kind := str(best.get("kind", ""))
	var key := str(best.get("data_key", ""))
	match kind:
		"kestrel_mail":
			return _trigger_kestrel_mail()
		"noticeboard":
			return _trigger_noticeboard(key)
		"story_scene":
			return _trigger_story_scene(key)
		"discovery":
			return _trigger_discovery(key, bool(best.get("midnight_only", false)))
		"disguise_rack":
			return _trigger_disguise_rack(key)
	return false


func _trigger_disguise_rack(disguise_kind: String) -> bool:
	var label := "Inquisitor Tabard" if disguise_kind == "inquisitor" else "City Watch Cloak"
	if GameState.active_disguise == disguise_kind:
		GameState.active_disguise = ""
		GameState.emit_signal("state_updated")
		story_notice.emit("Doffed %s." % label)
	else:
		GameState.active_disguise = disguise_kind
		GameState.emit_signal("state_updated")
		if SoundManager != null and SoundManager.has_method("play_chime"):
			SoundManager.play_chime()
		story_notice.emit("Equipped %s! Keep %s out of sight near patrols." % [label, GameState.gold_dragon_name])
	return true


func _get_ui():
	if region != null and "director" in region and region.director != null and "ui" in region.director:
		return region.director.ui
	return null


func _trigger_kestrel_mail() -> bool:
	_kestrel_flare_t = 1.4
	if SoundManager != null and SoundManager.has_method("play_hatch_chirp"):
		SoundManager.play_hatch_chirp()
	var data := get_campaign_data()
	var letters: Dictionary = data.get("kestrel_letters", {})
	var letter_id := "ch1_weir_warning"
	if GameState.story_chapter >= 2 or GameState.is_story_beat_complete("ch2_leie_toll"):
		letter_id = "ch2_ghent_warning"
	elif GameState.is_caper_complete("copper_boiler_heist"):
		letter_id = "ch1_reliquary_fury"
	var ldef: Dictionary = letters.get(letter_id, {})
	if ldef.is_empty():
		return false
	var unlocked_cnt := 0
	for lid in ldef.get("unlocks_leads", []):
		if GameState.discover_lead(str(lid)):
			unlocked_cnt += 1
			lead_discovered.emit(str(lid))
	GameState.anna_dispatches_read += 1
	var ui = _get_ui()
	if ui != null and ui.has_method("show_parchment_note"):
		ui.show_parchment_note(
			str(ldef.get("title", "Kestrel Dispatch")),
			_resolve_tokens(str(ldef.get("body", ""))),
			str(ldef.get("seal", "Captain Anna")),
		)
	if unlocked_cnt > 0:
		story_notice.emit("Kestrel delivered Anna's dispatch (+%d map lead%s)" % [unlocked_cnt, "s" if unlocked_cnt > 1 else ""])
	return true


func _trigger_noticeboard(board_key: String) -> bool:
	var data := get_campaign_data()
	var boards: Dictionary = data.get("noticeboards", {})
	var bdef: Dictionary = boards.get(board_key, {})
	if bdef.is_empty():
		return false
	if SoundManager != null and SoundManager.has_method("play_journal"):
		SoundManager.play_journal()
	var unlocked_cnt := 0
	for lid in bdef.get("unlocks_leads", []):
		if GameState.discover_lead(str(lid)):
			unlocked_cnt += 1
			lead_discovered.emit(str(lid))
	var ui = _get_ui()
	if ui != null and ui.has_method("show_parchment_note"):
		ui.show_parchment_note(
			str(bdef.get("title", "Noticeboard")),
			_resolve_tokens(str(bdef.get("body", ""))),
			"Parish Noticeboard",
		)
	if unlocked_cnt > 0:
		story_notice.emit("Pinned %d new map lead%s from noticeboard" % [unlocked_cnt, "s" if unlocked_cnt > 1 else ""])
	return true


func _trigger_story_scene(scene_key: String) -> bool:
	var data := get_campaign_data()
	var scenes: Dictionary = data.get("story_scenes", {})
	var sdef: Dictionary = scenes.get(scene_key, {})
	if sdef.is_empty():
		return false
	var already := GameState.is_story_beat_complete(scene_key)
	var lines := _build_dialogue_lines(sdef.get("lines", []))
	var ui = _get_ui()
	var on_done := func():
		if not already:
			GameState.complete_story_beat(scene_key)
			GameState.complete_caper(scene_key)
			var hoard_r := int(sdef.get("reward_hoard", 0))
			var gold_r := int(sdef.get("reward_gold", 0))
			if hoard_r > 0:
				GameState.farm_hoard_value += hoard_r
			if gold_r > 0:
				GameState.player_coins += gold_r
			var ally := str(sdef.get("ally_id", ""))
			if not ally.is_empty():
				GameState.recruit_ally(ally)
			if bool(sdef.get("sets_fracture", false)):
				GameState.set_dragon_fracture(true)
			var next_ch := int(sdef.get("advances_chapter", 0))
			if next_ch > GameState.story_chapter:
				GameState.story_chapter = next_ch
			for lid in sdef.get("unlocks_leads", []):
				if GameState.discover_lead(str(lid)):
					lead_discovered.emit(str(lid))
			GameState.emit_signal("state_updated")
			story_beat_completed.emit(scene_key, str(sdef.get("title", scene_key)))
			story_notice.emit("%s complete! (+%d Hoard, +%d Groats)" % [str(sdef.get("title", scene_key)), hoard_r, gold_r])
	if ui != null and ui.has_method("show_dialogue") and not lines.is_empty():
		ui.show_dialogue(lines, on_done)
	else:
		on_done.call()
	return true


func _trigger_discovery(disc_key: String, midnight_only: bool) -> bool:
	if midnight_only and GameState.world_clock != null and "hour" in GameState.world_clock:
		var hr := float(GameState.world_clock.hour)
		var is_midnight_window := (hr >= 23.5 or hr <= 4.5)
		if not is_midnight_window:
			var ui_day = _get_ui()
			if ui_day != null and ui_day.has_method("show_parchment_note"):
				ui_day.show_parchment_note(
					"Bolted Cellar Door",
					"Heavy iron bolts bar the cellar stair beneath Sint-Michielsbrug. Fresh chalk marks on the stone lintel read: 'AFTER MIDNIGHT ONLY. NO WATCH PIKES.'",
					"Sint-Michielsbrug Underpass",
				)
			return true

	var data := get_campaign_data()
	var discs: Dictionary = data.get("discoveries", {})
	var ddef: Dictionary = discs.get(disc_key, {})
	if ddef.is_empty():
		return false

	if disc_key == "secret_sunken_bell" and SoundManager != null and SoundManager.has_method("play_bell_toll"):
		SoundManager.play_bell_toll()
	elif SoundManager != null and SoundManager.has_method("play_chime"):
		SoundManager.play_chime()

	var already := GameState.is_secret_discovered(disc_key)
	var lines := _build_dialogue_lines(ddef.get("lines", []))
	var ui = _get_ui()
	var on_done := func():
		if not already:
			GameState.record_secret_discovery(disc_key)
			var hoard_r := int(ddef.get("hoard_reward", 40))
			var gold_r := int(ddef.get("gold_reward", 15))
			var item_lbl := str(ddef.get("item_label", ""))
			GameState.farm_hoard_value += hoard_r
			GameState.player_coins += gold_r
			if not item_lbl.is_empty() and not GameState.farm_hoard_items.has(item_lbl):
				GameState.farm_hoard_items.append(item_lbl)
			GameState.emit_signal("state_updated")
			secret_discovered.emit(disc_key, str(ddef.get("title", disc_key)))
			story_notice.emit("Secret Discovered: %s! (+%d Hoard, %s)" % [str(ddef.get("title", disc_key)), hoard_r, item_lbl])
	if ui != null and ui.has_method("show_dialogue") and not lines.is_empty():
		ui.show_dialogue(lines, on_done)
	else:
		on_done.call()
	return true


func _on_ash_clue_sensed(clue: Dictionary) -> void:
	if _ash_cd > 0.0:
		return
	_ash_cd = 6.0
	var mv := _resolve_tokens(str(clue.get("mind_voice", "")))
	if mv.is_empty():
		return
	var ui = _get_ui()
	if ui != null and ui.has_method("show_dialogue"):
		ui.show_dialogue([{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": mv,
		}])
	else:
		story_notice.emit("%s senses cold ash: %s" % [GameState.gold_dragon_name, str(clue.get("title", ""))])


# ==============================================================================
# GROUNDED 3D MEDIEVAL STORY PROPS (MODULAR & HEADLESS-SAFE)
# ==============================================================================

func _build_noticeboard_prop(pos: Vector3, yaw: float) -> Node3D:
	var root := Node3D.new()
	root.name = "StoryNoticeboard"
	_props_root.add_child(root)
	root.position = pos
	root.rotation.y = yaw

	var oak := _make_mat(Color(0.32, 0.21, 0.12), 0.88)
	var paper := _make_mat(Color(0.90, 0.84, 0.70), 0.78)
	var wax := _make_mat(Color(0.72, 0.12, 0.12), 0.45)

	for sx in [-0.62, 0.62]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.14, 2.25, 0.14)
		post.mesh = pm
		post.material_override = oak
		post.position = Vector3(sx, 1.12, 0.0)
		root.add_child(post)

	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.42, 0.96, 0.09)
	board.mesh = bm
	board.material_override = oak
	board.position = Vector3(0.0, 1.62, 0.0)
	root.add_child(board)

	for px in [-0.34, 0.28]:
		var sheet := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.42, 0.56, 0.02)
		sheet.mesh = sm
		sheet.material_override = paper
		sheet.position = Vector3(px, 1.64, 0.055)
		root.add_child(sheet)

		var seal := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.055
		cm.bottom_radius = 0.055
		cm.height = 0.02
		seal.mesh = cm
		seal.material_override = wax
		seal.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		seal.position = Vector3(px, 1.44, 0.07)
		root.add_child(seal)
	return root


func _build_kestrel_perch_post(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "KestrelPorchPerch"
	_props_root.add_child(root)
	root.position = pos

	var oak := _make_mat(Color(0.30, 0.20, 0.12), 0.88)
	var slate := _make_mat(Color(0.56, 0.62, 0.70), 0.48, 0.22)
	var wing_m := _make_mat(Color(0.42, 0.48, 0.56), 0.52, 0.18)
	var parchment := _make_mat(Color(0.92, 0.86, 0.72), 0.72, 0.0, Color(0.95, 0.80, 0.40), 0.18)

	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.09
	pm.bottom_radius = 0.12
	pm.height = 1.50
	post.mesh = pm
	post.material_override = oak
	post.position = Vector3(0.0, 0.75, 0.0)
	root.add_child(post)

	var bar := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.06
	bm.bottom_radius = 0.06
	bm.height = 0.92
	bar.mesh = bm
	bar.material_override = oak
	bar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	bar.position = Vector3(0.0, 1.46, 0.0)
	root.add_child(bar)

	# Mute silver-slate courier dragon Kestrel (she/her) perched on the oak rail
	_kestrel_visual = Node3D.new()
	_kestrel_visual.name = "KestrelCourierDragon"
	_kestrel_visual.position = Vector3(0.0, 1.56, 0.0)
	root.add_child(_kestrel_visual)

	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.18
	tm.height = 0.56
	torso.mesh = tm
	torso.material_override = slate
	torso.rotation_degrees = Vector3(22.0, 0.0, 0.0)
	_kestrel_visual.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.13
	head.mesh = hm
	head.material_override = slate
	head.position = Vector3(0.0, 0.30, 0.16)
	_kestrel_visual.add_child(head)

	_kestrel_wing_l = MeshInstance3D.new()
	var wlm := BoxMesh.new()
	wlm.size = Vector3(0.55, 0.04, 0.34)
	_kestrel_wing_l.mesh = wlm
	_kestrel_wing_l.material_override = wing_m
	_kestrel_wing_l.position = Vector3(-0.32, 0.12, -0.04)
	_kestrel_visual.add_child(_kestrel_wing_l)

	_kestrel_wing_r = MeshInstance3D.new()
	_kestrel_wing_r.mesh = wlm
	_kestrel_wing_r.material_override = wing_m
	_kestrel_wing_r.position = Vector3(0.32, 0.12, -0.04)
	_kestrel_visual.add_child(_kestrel_wing_r)

	var scroll := MeshInstance3D.new()
	var scm := CylinderMesh.new()
	scm.top_radius = 0.045
	scm.bottom_radius = 0.045
	scm.height = 0.28
	scroll.mesh = scm
	scroll.material_override = parchment
	scroll.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	scroll.position = Vector3(0.0, -0.16, 0.14)
	_kestrel_visual.add_child(scroll)
	return root


func _build_ash_lintel_cache(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "AshLintelCache"
	_props_root.add_child(root)
	root.position = pos

	var stone := _make_mat(Color(0.42, 0.43, 0.46), 0.92)
	var ash_glow := _make_mat(Color(0.36, 0.64, 0.88), 0.55, 0.15, Color(0.30, 0.62, 0.90), 0.32)
	var chest_m := _make_mat(Color(0.34, 0.22, 0.12), 0.82)

	var slab := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.6, 1.35, 0.42)
	slab.mesh = sm
	slab.material_override = stone
	slab.position = Vector3(0.0, 0.68, -0.5)
	root.add_child(slab)

	var rune := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(0.75, 0.55, 0.06)
	rune.mesh = rm
	rune.material_override = ash_glow
	rune.position = Vector3(0.0, 0.82, -0.27)
	root.add_child(rune)

	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.86, 0.48, 0.52)
	box.mesh = bm
	box.material_override = chest_m
	box.position = Vector3(0.0, 0.24, 0.28)
	root.add_child(box)
	return root


func _build_sunken_bell_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "SunkenBellReedHollow"
	_props_root.add_child(root)
	root.position = pos

	var bronze := _make_mat(Color(0.42, 0.46, 0.32), 0.46, 0.72)
	var gold := _make_mat(Color(0.92, 0.76, 0.24), 0.26, 0.88)

	var bell := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.48
	cm.bottom_radius = 0.92
	cm.height = 1.25
	bell.mesh = cm
	bell.material_override = bronze
	bell.position = Vector3(0.0, 0.45, 0.0)
	bell.rotation_degrees = Vector3(24.0, 15.0, -18.0)
	root.add_child(bell)

	var vane := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.42, 0.32, 0.06)
	vane.mesh = vm
	vane.material_override = gold
	vane.position = Vector3(0.55, 0.25, 0.35)
	root.add_child(vane)
	return root


func _build_willow_swing_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "WillowRopeSwing"
	_props_root.add_child(root)
	root.position = pos

	var bark := _make_mat(Color(0.28, 0.20, 0.13), 0.92)
	var hemp := _make_mat(Color(0.68, 0.56, 0.34), 0.90)

	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.18
	bm.bottom_radius = 0.24
	bm.height = 3.8
	beam.mesh = bm
	beam.material_override = bark
	beam.position = Vector3(-0.8, 1.9, 0.0)
	beam.rotation_degrees = Vector3(0.0, 0.0, -24.0)
	root.add_child(beam)

	var rope := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.035
	rm.bottom_radius = 0.035
	rm.height = 2.4
	rope.mesh = rm
	rope.material_override = hemp
	rope.position = Vector3(0.45, 1.65, 0.0)
	root.add_child(rope)

	var seat := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.56, 0.09, 0.26)
	seat.mesh = sm
	seat.material_override = bark
	seat.position = Vector3(0.45, 0.48, 0.0)
	root.add_child(seat)
	return root


func _build_iron_gear_crate(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "WindmillCrownGearCrate"
	_props_root.add_child(root)
	root.position = pos

	var iron := _make_mat(Color(0.24, 0.25, 0.28), 0.42, 0.84)
	var oak := _make_mat(Color(0.36, 0.24, 0.14), 0.86)

	var crate := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.1, 0.72, 0.9)
	crate.mesh = cm
	crate.material_override = oak
	crate.position = Vector3(0.0, 0.36, 0.0)
	root.add_child(crate)

	var gear := MeshInstance3D.new()
	var gm := TorusMesh.new()
	gm.inner_radius = 0.26
	gm.outer_radius = 0.48
	gear.mesh = gm
	gear.material_override = iron
	gear.position = Vector3(0.0, 0.82, 0.0)
	root.add_child(gear)
	return root


func _build_crate_camp_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "LazyHendrikCamp"
	_props_root.add_child(root)
	root.position = pos

	var oak := _make_mat(Color(0.38, 0.25, 0.14), 0.88)
	var copper := _make_mat(Color(0.82, 0.46, 0.20), 0.30, 0.82)

	var keg := MeshInstance3D.new()
	var km := CylinderMesh.new()
	km.top_radius = 0.42
	km.bottom_radius = 0.44
	km.height = 0.98
	keg.mesh = km
	keg.material_override = oak
	keg.position = Vector3(0.0, 0.49, 0.0)
	root.add_child(keg)

	var ladle := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.18
	lm.bottom_radius = 0.14
	lm.height = 0.34
	ladle.mesh = lm
	ladle.material_override = copper
	ladle.position = Vector3(0.56, 0.17, 0.25)
	root.add_child(ladle)
	return root


func _build_fasting_cellar_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "FastingRootCellar"
	_props_root.add_child(root)
	root.position = pos

	var stone := _make_mat(Color(0.46, 0.45, 0.42), 0.90)
	var cheese := _make_mat(Color(0.92, 0.78, 0.32), 0.65)

	var hatch := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(1.5, 0.22, 1.2)
	hatch.mesh = hm
	hatch.material_override = stone
	hatch.position = Vector3(0.0, 0.11, 0.0)
	root.add_child(hatch)

	var wheel := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.28
	wm.bottom_radius = 0.28
	wm.height = 0.16
	wheel.mesh = wm
	wheel.material_override = cheese
	wheel.position = Vector3(0.42, 0.30, 0.18)
	root.add_child(wheel)
	return root


func _build_gravensteen_holding_grate(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "GravensteenHoldingGrate"
	_props_root.add_child(root)
	root.position = pos

	var iron := _make_mat(Color(0.18, 0.19, 0.22), 0.45, 0.82)
	var pit := _make_mat(Color(0.05, 0.05, 0.07), 0.95)
	var crimson := _make_mat(Color(0.68, 0.10, 0.12), 0.42, 0.32, Color(0.62, 0.08, 0.10), 0.35)

	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.8, 0.18, 2.2)
	base.mesh = bm
	base.material_override = pit
	base.position = Vector3(0.0, 0.09, 0.0)
	root.add_child(base)

	for i in range(-3, 4):
		var bar := MeshInstance3D.new()
		var barm := BoxMesh.new()
		barm.size = Vector3(0.08, 0.24, 2.24)
		bar.mesh = barm
		bar.material_override = iron
		bar.position = Vector3(float(i) * 0.38, 0.16, 0.0)
		root.add_child(bar)

	# Brass & crimson blood-siphon jugs standing beside Master Bartel's grate
	for jx in [-1.55, -1.18]:
		var jug := MeshInstance3D.new()
		var jm := CylinderMesh.new()
		jm.top_radius = 0.12
		jm.bottom_radius = 0.18
		jm.height = 0.48
		jug.mesh = jm
		jug.material_override = crimson
		jug.position = Vector3(jx, 0.24, 0.42)
		root.add_child(jug)

	# Wave A3: Breathing ochre-amber glow of the chained Ochre Gale-Wing beneath the bars
	var wyrm_glow := MeshInstance3D.new()
	wyrm_glow.name = "ChainedWyrmBreathGlow"
	wyrm_glow.set_meta("col_audit_exempt", true)
	wyrm_glow.set_meta("zfight_ignore", true)
	var wm := SphereMesh.new()
	wm.radius = 0.46
	wm.height = 0.26
	wyrm_glow.mesh = wm
	wyrm_glow.material_override = _make_mat(Color(0.86, 0.56, 0.18), 0.35, 0.0, Color(0.95, 0.58, 0.14), 1.1)
	wyrm_glow.position = Vector3(0.15, 0.06, -0.18)
	root.add_child(wyrm_glow)
	_grate_wyrm_glow = wyrm_glow
	_grate_pos = pos
	return root


func _build_disguise_rack_prop(pos: Vector3, disguise_kind: String, yaw: float) -> Node3D:
	## Wave A2: Grounded wooden laundry/uniform rack holding a stealable Inquisitor Tabard or Watch Cloak.
	var root := StaticBody3D.new()
	root.name = "DisguiseRack_%s" % disguise_kind
	_props_root.add_child(root)
	root.position = pos
	root.rotation.y = yaw

	var col := CollisionShape3D.new()
	var cbox := BoxShape3D.new()
	cbox.size = Vector3(1.45, 1.85, 0.45)
	col.shape = cbox
	col.position = Vector3(0.0, 0.92, 0.0)
	root.add_child(col)

	var oak := _make_mat(Color(0.34, 0.23, 0.14), 0.88)
	var cloth_col := Color(0.58, 0.13, 0.14) if disguise_kind == "inquisitor" else Color(0.22, 0.34, 0.56)
	var trim_col := Color(0.84, 0.68, 0.24) if disguise_kind == "inquisitor" else Color(0.76, 0.78, 0.82)
	var cloth := _make_mat(cloth_col, 0.82)
	var trim := _make_mat(trim_col, 0.55, 0.35)

	for sx in [-0.64, 0.64]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.12, 1.80, 0.12)
		post.mesh = pm
		post.material_override = oak
		post.position = Vector3(sx, 0.90, 0.0)
		root.add_child(post)

	var bar := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.045
	bm.bottom_radius = 0.045
	bm.height = 1.40
	bar.mesh = bm
	bar.material_override = oak
	bar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	bar.position = Vector3(0.0, 1.72, 0.0)
	root.add_child(bar)

	var cloak := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.76, 1.06, 0.14)
	cloak.mesh = cm
	cloak.material_override = cloth
	cloak.position = Vector3(0.0, 1.12, 0.0)
	root.add_child(cloak)

	var badge := MeshInstance3D.new()
	var bgm := BoxMesh.new()
	bgm.size = Vector3(0.24, 0.24, 0.03)
	badge.mesh = bgm
	badge.material_override = trim
	badge.position = Vector3(0.0, 1.28, 0.09)
	root.add_child(badge)
	return root


func _build_siege_brazier_prop(pos: Vector3) -> Node3D:
	## Wave A3: Chapter 1 Finale Weir-Bastion Siege Signal Brazier
	var root := StaticBody3D.new()
	root.name = "WeirBastionSiegeBrazier"
	_props_root.add_child(root)
	root.position = pos

	var col := CollisionShape3D.new()
	var csh := CylinderShape3D.new()
	csh.radius = 0.55
	csh.height = 1.45
	col.shape = csh
	col.position = Vector3(0.0, 0.72, 0.0)
	root.add_child(col)

	var iron := _make_mat(Color(0.20, 0.21, 0.24), 0.45, 0.78)
	var ember := _make_mat(Color(0.95, 0.42, 0.12), 0.4, 0.0, Color(0.98, 0.46, 0.10), 1.4)

	var stand := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.24
	sm.bottom_radius = 0.42
	sm.height = 1.10
	stand.mesh = sm
	stand.material_override = iron
	stand.position = Vector3(0.0, 0.55, 0.0)
	root.add_child(stand)

	var bowl := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.56
	bm.bottom_radius = 0.28
	bm.height = 0.34
	bowl.mesh = bm
	bowl.material_override = iron
	bowl.position = Vector3(0.0, 1.24, 0.0)
	root.add_child(bowl)

	var coals := MeshInstance3D.new()
	coals.set_meta("col_audit_exempt", true)
	coals.set_meta("zfight_ignore", true)
	var cm := SphereMesh.new()
	cm.radius = 0.36
	cm.height = 0.24
	coals.mesh = cm
	coals.material_override = ember
	coals.position = Vector3(0.0, 1.40, 0.0)
	root.add_child(coals)
	return root


func _build_woodcut_press_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "WillemijnWoodcutPress"
	_props_root.add_child(root)
	root.position = pos

	var oak := _make_mat(Color(0.32, 0.21, 0.12), 0.86)
	var paper := _make_mat(Color(0.92, 0.88, 0.78), 0.76)

	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.25, 1.45, 0.75)
	frame.mesh = fm
	frame.material_override = oak
	frame.position = Vector3(0.0, 0.72, 0.0)
	root.add_child(frame)

	var stack := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.52, 0.26, 0.38)
	stack.mesh = sm
	stack.material_override = paper
	stack.position = Vector3(0.85, 0.13, 0.10)
	root.add_child(stack)
	return root


func _build_wet_cellar_door(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "WetCellarFightClubDoor"
	_props_root.add_child(root)
	root.position = pos

	var iron := _make_mat(Color(0.22, 0.20, 0.18), 0.75, 0.55)
	var lantern := _make_mat(Color(0.98, 0.74, 0.28), 0.35, 0.0, Color(0.98, 0.66, 0.18), 0.55)

	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(1.3, 1.9, 0.24)
	door.mesh = dm
	door.material_override = iron
	door.position = Vector3(0.0, 0.95, 0.0)
	root.add_child(door)

	var lamp := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.12
	lamp.mesh = lm
	lamp.material_override = lantern
	lamp.position = Vector3(0.75, 1.72, 0.18)
	root.add_child(lamp)
	return root


func _build_secret_cairn_prop(pos: Vector3, col: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "SecretDiscoveryAnchor"
	_props_root.add_child(root)
	root.position = pos

	var mat := _make_mat(col, 0.80, 0.12)
	var rock := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(1.05, 0.65, 0.95)
	rock.mesh = rm
	rock.material_override = mat
	rock.position = Vector3(0.0, 0.32, 0.0)
	root.add_child(rock)
	return root
