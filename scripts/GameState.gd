extends Node

## Global story, non-linear quest flags, knot progression, and bestiary state.

enum QuestStep {
	ON_THE_SHIP = 0,
	EXPLORE_BRUGES = 1,
	EVENING_HOME = 2,
	DAWN_MISSING_CLARA = 3,
	SNITCH_TO_CHURCH = 4,
	BROTHERHOOD_AMBUSH = 5,
	ACT2_SANCTUARY = 6,
	ACT2_VIRELAI_SORTIE_1 = 7,
	ACT2_VIRELAI_SORTIE_2 = 8,
	ACT3_WILDS_TRACKING = 9,
	ACT3_EGG_TREK = 10,
	BOOK1_WATCHTOWER_HEARTH = 11,
	ACT4_SANCTUARY_DEBATE = 12,
	ACT4_BRUGES_CITY = 13,
	ACT4_NIGHT_HEIST = 14,
	# Book II ("The Golden Heir")
	BOOK2_BRABANT_FENS = 15,
	BOOK2_LOUVAIN_HATCH = 16,
	BOOK2_OLD_HEVERLEE = 17,
	BOOK2_ANNA_SORTIE_1 = 18,
	BOOK2_NAMUR_CROSSING = 19,
	BOOK2_ANNA_SORTIE_2 = 20,
	BOOK2_ARDENNES_SHED = 21,
	BOOK2_BLOOD_CITADEL = 22
}

const KnotCatalogScript := preload("res://scripts/data/KnotCatalog.gd")
const SettingsConfigScript := preload("res://scripts/data/SettingsConfig.gd")
const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")
const WorldClockWeatherScript := preload("res://scripts/systems/WorldClockWeather.gd")

const KNOT_ORDER: Array[String] = KnotCatalogScript.KNOT_ORDER
const KNOT_DATA: Dictionary = KnotCatalogScript.KNOT_DATA

signal state_updated
signal knot_changed(knot_id: String)
signal settings_changed
signal item_acquired(item_name: String)
signal landmark_discovered(landmark_id: String)
signal caper_updated(caper_id: String, stage: int)

var suppress_item_banner: bool = false

var player_name: String = "Bram"
var sister_name: String = "Clara"
var uncle_name: String = "Uncle Willem"
var current_region_id: String = "heverlee_valley"
var dragon_stage: int = 2
var dragon_max_stage: int = 3
var dragon_hoard_value: int = 0

var current_step: int = QuestStep.ON_THE_SHIP
var inventory: Array[String] = []
var boy_hp: int = 4
var boy_max_hp: int = 4
var has_dock_knife: bool = true

# Organic Bruges flags (no rigid hand-holding)
var ship_docked: bool = false
var ship_moored: bool = false
var carrying_crate: bool = false
var cargo_delivered: bool = false
var visited_clara: bool = false
var drifted_crate_recovered: bool = false
var shuttle_pouch_recovered: bool = false
var clara_gift_received: bool = false
var bought_bread: bool = false
var heard_herald: bool = false
var inspected_knot_clue: bool = false
var talked_to_uncle_home: bool = false
var talked_to_sister_home: bool = false
var has_mariner_compass: bool = false
var bruges_noticeboard_read: bool = false
var bruges_twine_cache_cut: bool = false
var bruges_roll_practiced: bool = false
var bruges_stealth_alerts: int = 0

# Book I Ch. 2-3: 5-Year Sanctuary Brotherhood Arc (Age 12 -> 17), Sorties & Wilds
var boy_age: int = 12
var sanctuary_phase: int = 1 # 1 = Year 1 (Age 12), 2 = Year 3 (Age 14), 3 = Year 5 (Age 17)
var dragon_trust: int = 0
var sanctuary_carrying_item: String = "" # "" | "leather" | "water"
var sanctuary_leather_chore_done: bool = false
var sanctuary_water_drawn: bool = false
var sanctuary_poultice_brewed: bool = false
var sanctuary_greyling_treated: bool = false
var sanctuary_pennants_strung: bool = false
var sanctuary_virelai_oiled: bool = false
var sanctuary_virelai_talk_done: bool = false
var sanctuary_hendrick_y3_done: bool = false
var sanctuary_kestrel_fed: bool = false
var sanctuary_virelai_fed: bool = false
var sanctuary_drill_mastered: bool = false
var sanctuary_jerkin_earned: bool = false
var sanctuary_final_brief_done: bool = false
var virelai_harness_spliced: bool = false
var greyling_cage_broken: bool = false
var greyling_documented: bool = false
var flight_sortie_id: int = 1
var flight_sortie1_done: bool = false
var flight_sortie2_done: bool = false
var flight_rescued_count: int = 0
var flight_documented_breeds: Array[String] = []
var virelai_harness_hp: int = 100
var virelai_loose_straps: int = 0
var has_forest_map: bool = false
var wilds_clue_tracks: bool = false
var wilds_clue_scorched_pine: bool = false
var discovered_wilds_landmarks: Array[String] = []
var cut_wilds_brambles: Array[String] = []
var active_wilds_zone: String = "Crash Ravine"
var last_safe_fire_pos: Vector2 = Vector2(240, 1890)
var black_dragon_found: bool = false
var carrying_egg: bool = false
var wilds_signal_flare_seen: bool = false
var egg_warmth: float = 100.0

# Book I Ch. 4: Return Debate, Walled City of Bruges, Priest Tailing & Midnight Heist
var act4_egg_debate_done: bool = false
var city_clue_cloth_hall: bool = false
var city_clue_counting_house: bool = false
var city_clue_beguinage: bool = false
var city_watergate_skirmish_won: bool = false
var city_priest_tailed: bool = false
var city_bounty_overheard: bool = false
var city_keep_escape_won: bool = false
var act4_lied_to_council: bool = false
var act4_egg_stolen_back: bool = false
var act4_kestrel_escaped: bool = false

# Book II ("The Golden Heir") Companion, Heat, Campfire & Dual-Perspective State
var active_perspective: String = "boy" # "boy" | "anna"
var active_companion_stage: int = 0 # 0=Egg, 1=Hatchling, 2=Fledgling, 3=Young Drake, 4=Awakened Golden
var max_companion_stage: int = 1
var _pre_sling_stage: int = 1
var companion_posture: String = "assist" # "assist" | "stay" | "sling"
var dragon_bond: int = 0
var hatchling_fed_count: int = 0
var gold_dragon_name: String = "Golden Hatchling"
var city_heat: float = 0.0
var bounty_posters_torn: int = 0
var resonance_chimes: int = 0
var smoke_pellets: int = 0
var raw_rations: int = 0
var campfire_rests: int = 0
var npc_grudges: Dictionary = {}
var district_notoriety: Dictionary = {}
var confiscated_loot: Array[String] = []
var player_coins: int = 12
var boy_burnout: int = 0
var post_leuven_flipped: bool = false
var brabant_farm_claimed: bool = false
var free_travel_unlocked: bool = false
var anna_dispatches_read: int = 0
var farm_plots: Array[Dictionary] = []
var farm_seeds: Dictionary = {}
var farm_harvest: Dictionary = {}
var farm_selected_seed: String = "turnip"
var farm_total_earned: int = 0
var farm_crows_roasted: int = 0
var farm_crops_harvested: int = 0
var farm_livestock: Array[Dictionary] = []
var farm_produce: Dictionary = {}
var farm_hoard_value: int = 0
var farm_hoard_items: Array[String] = []
var farm_towed_livestock: Array[String] = []
var farm_carried_shinies: Array[Dictionary] = []
var farm_rest_cooldown_t: float = 0.0
var world_clock = WorldClockWeatherScript.new()
var last_campfire_region: String = "brabant_fens"
var last_campfire_pos: Vector2 = Vector2.ZERO
var discovered_realm_nodes: Array[String] = ["bruges_port"]
var discovered_landmarks: Array[String] = []
var lit_wayside_stops: Array[String] = []
var caper_flags: Dictionary = {}
var active_caper_id: String = ""
var caper_stage: Dictionary = {}
var map_custom_pins: Array[Dictionary] = []
var _next_map_pin_id: int = 1
var book2_started: bool = false
var anna_sortie1_done: bool = false
var anna_sortie2_done: bool = false
var kestrel_courier_ch1_delivered: bool = false
var heverlee_shrine_unlocked: bool = false
var boy_heverlee_relic_found: bool = false

# Book II Act I Milestone 2 flags (Brabant Fens & Louvain)
var brabant_hatched: bool = false
var brabant_feed_intro_done: bool = false
var brabant_sling_practiced: bool = false
var brabant_vent_unlocked: bool = false
var brabant_briar_burned: bool = false
var brabant_cache_looted: bool = false
var brabant_camp_rested: bool = false
var louvain_guild_visited: bool = false
var louvain_bell_mould_fixed: bool = false
var louvain_clay_collected: bool = false
var louvain_herbalist_done: bool = false
var louvain_survivor_done: bool = false
var louvain_ring_found: bool = false
var louvain_mason_started: bool = false
var louvain_mason_stone_hauled: bool = false
var louvain_mason_done: bool = false
var louvain_vent_opened: bool = false
var louvain_brazier_lit: bool = false
var louvain_crypt_ladder_open: bool = false
var louvain_crypt_treasure_open: bool = false
var louvain_crypt_treasure_taken: bool = false
var louvain_found_1422: bool = false
var louvain_found_1426: bool = false
var louvain_archive_read: bool = false
var louvain_breakout_won: bool = false
# Book II Act I Milestone 3 flags (Old Heverlee, First Golden Shrine & Anna Chapter 1)
var heverlee_ambush_inspected: bool = false
var heverlee_scouts_cleared: bool = false
var heverlee_briar_burned: bool = false
var shrine_ritual_seen: bool = false
var shrine_gate1_open: bool = false
var shrine_gate2_open: bool = false
var shrine_spikes_disabled: bool = false
var shrine_secret_chest_open: bool = false
var heverlee_kestrel_sent: bool = false
var anna_ch1_council_done: bool = false
var anna_ch1_deception_choice: String = ""
var anna_ch1_raid_done: bool = false

# Knot progression
var rope_unlocked: bool = true
var unlocked_knots: Array[String] = ["clove_hitch"]
var equipped_knot: String = "clove_hitch"
var playtest_speed_mult: float = 1.0

# Persistent player settings (preserved across New Game resets)
var master_volume: float = 0.90
var ambience_volume: float = 0.80
var sfx_volume: float = 0.85
var voices_volume: float = 0.85
var audio_muted: bool = false
var hints_enabled: bool = true
var control_prompts_enabled: bool = true
var dialogue_speed_mode: String = "normal"
var screen_shake_enabled: bool = true
var display_mode: String = "windowed"
var show_fps: bool = false
var show_playtest_hud_btn: bool = false
var hd2d_mode_enabled: bool = true
var hd2d_aa_mode: String = "msaa4x_fxaa"
var hd2d_cel_mode: String = "off"
var invert_cam_x_arrows: bool = false
var invert_cam_y_arrows: bool = false


func _ready() -> void:
	SettingsConfigScript.load_into_state(self)
	apply_audio_and_display()

func reset_prologue(chosen_name: String) -> void:
	var trimmed := chosen_name.strip_edges()
	player_name = trimmed if not trimmed.is_empty() else "Bram"
	current_step = QuestStep.ON_THE_SHIP
	inventory.clear()
	boy_hp = boy_max_hp
	has_dock_knife = true
	ship_docked = false
	ship_moored = false
	carrying_crate = false
	cargo_delivered = false
	visited_clara = false
	drifted_crate_recovered = false
	shuttle_pouch_recovered = false
	clara_gift_received = false
	bought_bread = false
	heard_herald = false
	inspected_knot_clue = false
	talked_to_uncle_home = false
	talked_to_sister_home = false
	has_mariner_compass = false
	bruges_noticeboard_read = false
	bruges_twine_cache_cut = false
	bruges_roll_practiced = false
	bruges_stealth_alerts = 0
	boy_age = 12
	sanctuary_phase = 1
	dragon_trust = 0
	sanctuary_carrying_item = ""
	sanctuary_leather_chore_done = false
	sanctuary_water_drawn = false
	sanctuary_poultice_brewed = false
	sanctuary_greyling_treated = false
	sanctuary_pennants_strung = false
	sanctuary_virelai_oiled = false
	sanctuary_virelai_talk_done = false
	sanctuary_hendrick_y3_done = false
	sanctuary_kestrel_fed = false
	sanctuary_virelai_fed = false
	sanctuary_drill_mastered = false
	sanctuary_jerkin_earned = false
	sanctuary_final_brief_done = false
	virelai_harness_spliced = false
	greyling_cage_broken = false
	greyling_documented = false
	flight_sortie_id = 1
	flight_sortie1_done = false
	flight_sortie2_done = false
	flight_rescued_count = 0
	flight_documented_breeds.clear()
	virelai_harness_hp = 100
	virelai_loose_straps = 0
	has_forest_map = false
	wilds_clue_tracks = false
	wilds_clue_scorched_pine = false
	discovered_wilds_landmarks.clear()
	discovered_landmarks.clear()
	lit_wayside_stops.clear()
	caper_flags.clear()
	active_caper_id = ""
	caper_stage.clear()
	map_custom_pins.clear()
	_next_map_pin_id = 1
	cut_wilds_brambles.clear()
	active_wilds_zone = "Crash Ravine"
	last_safe_fire_pos = Vector2(240, 1890)
	black_dragon_found = false
	carrying_egg = false
	wilds_signal_flare_seen = false
	egg_warmth = 100.0
	act4_egg_debate_done = false
	city_clue_cloth_hall = false
	city_clue_counting_house = false
	city_clue_beguinage = false
	city_watergate_skirmish_won = false
	city_priest_tailed = false
	city_bounty_overheard = false
	city_keep_escape_won = false
	act4_lied_to_council = false
	act4_egg_stolen_back = false
	act4_kestrel_escaped = false
	npc_grudges.clear()
	district_notoriety.clear()
	confiscated_loot.clear()
	player_coins = 12
	boy_burnout = 0
	post_leuven_flipped = false
	brabant_farm_claimed = false
	free_travel_unlocked = false
	anna_dispatches_read = 0
	farm_plots.clear()
	farm_seeds.clear()
	farm_harvest.clear()
	farm_selected_seed = "turnip"
	farm_total_earned = 0
	farm_crows_roasted = 0
	farm_crops_harvested = 0
	max_companion_stage = 1
	_pre_sling_stage = 1
	farm_livestock.clear()
	farm_produce.clear()
	farm_hoard_value = 0
	farm_hoard_items.clear()
	farm_towed_livestock.clear()
	farm_carried_shinies.clear()
	farm_rest_cooldown_t = 0.0
	world_clock.reset(10.5, 0, false)
	reset_book2_state(false)
	rope_unlocked = true
	unlocked_knots = ["clove_hitch"]
	equipped_knot = "clove_hitch"
	emit_signal("knot_changed", equipped_knot)
	emit_signal("state_updated")


func reset_book2_state(from_book1_finale: bool = false) -> void:
	active_perspective = "boy"
	active_companion_stage = 1 if from_book1_finale else 0
	max_companion_stage = 1
	_pre_sling_stage = 1
	companion_posture = "assist"
	dragon_bond = 10 if from_book1_finale else 0
	hatchling_fed_count = 0
	gold_dragon_name = "Golden Hatchling"
	city_heat = 0.0
	bounty_posters_torn = 0
	resonance_chimes = 1 if from_book1_finale else 0
	smoke_pellets = 1 if from_book1_finale else 0
	raw_rations = 1 if from_book1_finale else 0
	campfire_rests = 0
	npc_grudges.clear()
	district_notoriety.clear()
	confiscated_loot.clear()
	player_coins = 12
	boy_burnout = 0
	post_leuven_flipped = false
	brabant_farm_claimed = false
	free_travel_unlocked = false
	anna_dispatches_read = 0
	farm_plots.clear()
	farm_seeds.clear()
	farm_harvest.clear()
	farm_selected_seed = "turnip"
	farm_total_earned = 0
	farm_crows_roasted = 0
	farm_crops_harvested = 0
	farm_rest_cooldown_t = 0.0
	farm_livestock.clear()
	farm_produce.clear()
	farm_hoard_value = 0
	farm_hoard_items.clear()
	farm_towed_livestock.clear()
	farm_carried_shinies.clear()
	world_clock.reset(10.5, 0, from_book1_finale)
	last_campfire_region = "brabant_fens"
	last_campfire_pos = Vector2.ZERO
	if from_book1_finale:
		discovered_realm_nodes.assign(["bruges_port", "bruges_city", "bruges_sanctuary", "whispering_pines", "brabant_fens"])
	else:
		discovered_realm_nodes.assign(["bruges_port"])
	discovered_landmarks.clear()
	lit_wayside_stops.clear()
	caper_flags.clear()
	active_caper_id = ""
	caper_stage.clear()
	map_custom_pins.clear()
	_next_map_pin_id = 1
	book2_started = from_book1_finale
	anna_sortie1_done = false
	anna_sortie2_done = false
	kestrel_courier_ch1_delivered = false
	heverlee_shrine_unlocked = false
	boy_heverlee_relic_found = false
	brabant_hatched = false
	brabant_feed_intro_done = false
	brabant_sling_practiced = false
	brabant_vent_unlocked = false
	brabant_briar_burned = false
	brabant_cache_looted = false
	brabant_camp_rested = false
	louvain_guild_visited = false
	louvain_bell_mould_fixed = false
	louvain_clay_collected = false
	louvain_herbalist_done = false
	louvain_survivor_done = false
	louvain_ring_found = false
	louvain_mason_started = false
	louvain_mason_stone_hauled = false
	louvain_mason_done = false
	louvain_vent_opened = false
	louvain_brazier_lit = false
	louvain_crypt_ladder_open = false
	louvain_crypt_treasure_open = false
	louvain_crypt_treasure_taken = false
	louvain_found_1422 = false
	louvain_found_1426 = false
	louvain_archive_read = false
	louvain_breakout_won = false
	heverlee_ambush_inspected = false
	heverlee_scouts_cleared = false
	heverlee_briar_burned = false
	shrine_ritual_seen = false
	shrine_gate1_open = false
	shrine_gate2_open = false
	shrine_spikes_disabled = false
	shrine_secret_chest_open = false
	heverlee_kestrel_sent = false
	anna_ch1_council_done = false
	anna_ch1_deception_choice = ""
	anna_ch1_raid_done = false
	if from_book1_finale:
		boy_age = 17
		boy_hp = boy_max_hp
		sanctuary_phase = 4
		sanctuary_jerkin_earned = true
		active_companion_stage = 0
		unlock_all_knots()
		current_step = QuestStep.BOOK2_BRABANT_FENS
	emit_signal("state_updated")


func unlock_realm_node(node_id: String) -> bool:
	if node_id.is_empty() or discovered_realm_nodes.has(node_id):
		return false
	discovered_realm_nodes.append(node_id)
	emit_signal("state_updated")
	return true


func discover_landmark(landmark_id: String) -> bool:
	var lid := landmark_id.strip_edges()
	if lid.is_empty() or discovered_landmarks.has(lid):
		return false
	discovered_landmarks.append(lid)
	emit_signal("landmark_discovered", lid)
	emit_signal("state_updated")
	return true


func is_landmark_discovered(landmark_id: String) -> bool:
	return discovered_landmarks.has(landmark_id)


func get_discovered_landmark_count() -> int:
	return discovered_landmarks.size()


func mark_wayside_stop_lit(landmark_id: String) -> bool:
	var lid := landmark_id.strip_edges()
	if lid.is_empty() or lit_wayside_stops.has(lid):
		return false
	lit_wayside_stops.append(lid)
	emit_signal("state_updated")
	return true


func is_wayside_stop_lit(landmark_id: String) -> bool:
	return lit_wayside_stops.has(landmark_id)


func serialize_discovered_landmarks() -> Dictionary:
	return {
		"discovered_landmarks": discovered_landmarks.duplicate(),
		"lit_wayside_stops": lit_wayside_stops.duplicate(),
	}


func deserialize_discovered_landmarks(data: Dictionary) -> void:
	discovered_landmarks.clear()
	var raw_lm: Variant = data.get("discovered_landmarks", [])
	if raw_lm is Array:
		for item in raw_lm:
			var lid := str(item).strip_edges()
			if not lid.is_empty() and not discovered_landmarks.has(lid):
				discovered_landmarks.append(lid)
	lit_wayside_stops.clear()
	var raw_lit: Variant = data.get("lit_wayside_stops", [])
	if raw_lit is Array:
		for item in raw_lit:
			var sid := str(item).strip_edges()
			if not sid.is_empty() and not lit_wayside_stops.has(sid):
				lit_wayside_stops.append(sid)
	emit_signal("state_updated")


func save_discovered_landmarks(save_path: String = "user://wotb_landmarks.cfg") -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("landmarks", "discovered", discovered_landmarks.duplicate())
	cfg.set_value("landmarks", "lit_stops", lit_wayside_stops.duplicate())
	return cfg.save(save_path) == OK


func load_discovered_landmarks(save_path: String = "user://wotb_landmarks.cfg") -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return false
	deserialize_discovered_landmarks({
		"discovered_landmarks": cfg.get_value("landmarks", "discovered", []),
		"lit_wayside_stops": cfg.get_value("landmarks", "lit_stops", []),
	})
	return true


func is_caper_complete(caper_id: String) -> bool:
	var cid := caper_id.strip_edges()
	if cid.is_empty():
		return false
	if bool(caper_flags.get("complete:" + cid, false)):
		return true
	return int(caper_stage.get(cid, 0)) >= 100


func get_caper_stage(caper_id: String) -> int:
	var cid := caper_id.strip_edges()
	if cid.is_empty():
		return 0
	if bool(caper_flags.get("complete:" + cid, false)):
		return 100
	return int(caper_stage.get(cid, 0))


func set_caper_stage(caper_id: String, stage: int, make_active: bool = true) -> void:
	var cid := caper_id.strip_edges()
	if cid.is_empty():
		return
	var clamped_stage := maxi(0, stage)
	if is_caper_complete(cid) and clamped_stage < 100:
		return
	caper_stage[cid] = clamped_stage
	if clamped_stage >= 100:
		caper_flags["complete:" + cid] = true
		if active_caper_id == cid:
			active_caper_id = ""
	elif make_active and clamped_stage > 0:
		active_caper_id = cid
	emit_signal("caper_updated", cid, clamped_stage)
	emit_signal("state_updated")


func set_caper_flag(caper_id: String, flag_key: String, value: Variant = true) -> void:
	var cid := caper_id.strip_edges()
	var fk := flag_key.strip_edges()
	if cid.is_empty() or fk.is_empty():
		return
	caper_flags[cid + ":" + fk] = value
	emit_signal("state_updated")


func get_caper_flag(caper_id: String, flag_key: String, default_val: Variant = false) -> Variant:
	var cid := caper_id.strip_edges()
	var fk := flag_key.strip_edges()
	if cid.is_empty() or fk.is_empty():
		return default_val
	return caper_flags.get(cid + ":" + fk, default_val)


func complete_caper(caper_id: String) -> bool:
	var cid := caper_id.strip_edges()
	if cid.is_empty() or is_caper_complete(cid):
		return false
	caper_stage[cid] = 100
	caper_flags["complete:" + cid] = true
	if active_caper_id == cid:
		active_caper_id = ""
	emit_signal("caper_updated", cid, 100)
	emit_signal("state_updated")
	return true


func serialize_caper_state() -> Dictionary:
	return {
		"active_caper_id": active_caper_id,
		"caper_stage": caper_stage.duplicate(true),
		"caper_flags": caper_flags.duplicate(true),
	}


func deserialize_caper_state(data: Dictionary) -> void:
	active_caper_id = str(data.get("active_caper_id", "")).strip_edges()
	caper_stage.clear()
	var raw_st: Variant = data.get("caper_stage", {})
	if raw_st is Dictionary:
		for k in (raw_st as Dictionary).keys():
			caper_stage[str(k)] = int((raw_st as Dictionary)[k])
	caper_flags.clear()
	var raw_fl: Variant = data.get("caper_flags", {})
	if raw_fl is Dictionary:
		for k in (raw_fl as Dictionary).keys():
			caper_flags[str(k)] = (raw_fl as Dictionary)[k]
	emit_signal("state_updated")


func save_caper_state(save_path: String = "user://wotb_capers.cfg") -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("capers", "active_caper_id", active_caper_id)
	cfg.set_value("capers", "caper_stage", caper_stage.duplicate(true))
	cfg.set_value("capers", "caper_flags", caper_flags.duplicate(true))
	return cfg.save(save_path) == OK


func load_caper_state(save_path: String = "user://wotb_capers.cfg") -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return false
	deserialize_caper_state({
		"active_caper_id": cfg.get_value("capers", "active_caper_id", ""),
		"caper_stage": cfg.get_value("capers", "caper_stage", {}),
		"caper_flags": cfg.get_value("capers", "caper_flags", {}),
	})
	return true


func add_map_pin(global_pos: Vector2, icon: String = "beacon", label: String = "") -> Dictionary:
	var valid_icons := ["beacon", "sword", "chest", "skull", "campfire", "star"]
	var use_icon := icon if valid_icons.has(icon) else "beacon"
	if map_custom_pins.size() >= 12:
		map_custom_pins.remove_at(0)
	var pin := {
		"id": _next_map_pin_id,
		"global_pos": global_pos,
		"icon": use_icon,
		"label": label if not label.is_empty() else ("%s Marker #%d" % [use_icon.capitalize(), _next_map_pin_id]),
	}
	_next_map_pin_id += 1
	map_custom_pins.append(pin)
	emit_signal("state_updated")
	return pin


func remove_map_pin_near(global_pos: Vector2, radius_px: float = 420.0) -> bool:
	var best_idx := -1
	var best_d := radius_px
	for i in range(map_custom_pins.size()):
		var p: Dictionary = map_custom_pins[i]
		var d := global_pos.distance_to(Vector2(p.get("global_pos", Vector2.ZERO)))
		if d <= best_d:
			best_d = d
			best_idx = i
	if best_idx >= 0:
		map_custom_pins.remove_at(best_idx)
		emit_signal("state_updated")
		return true
	return false


func clear_map_pins() -> void:
	if map_custom_pins.is_empty():
		return
	map_custom_pins.clear()
	emit_signal("state_updated")


func add_dragon_bond(amount: int) -> void:
	dragon_bond = clampi(dragon_bond + amount, 0, 100)
	emit_signal("state_updated")


func set_companion_posture(new_posture: String) -> void:
	if new_posture in ["assist", "stay", "sling"] and companion_posture != new_posture:
		var prev_posture := companion_posture
		companion_posture = new_posture
		if companion_posture == "sling" and active_companion_stage > 1:
			_pre_sling_stage = active_companion_stage
			active_companion_stage = 1
		elif prev_posture == "sling" and companion_posture != "sling" and _pre_sling_stage > 1:
			active_companion_stage = _pre_sling_stage
			_pre_sling_stage = 1
		emit_signal("state_updated")


func cycle_companion_posture() -> String:
	var order: Array[String] = ["assist", "stay", "sling"]
	var idx := order.find(companion_posture)
	set_companion_posture(order[(idx + 1) % order.size()])
	return companion_posture


func cycle_companion_stage() -> int:
	if max_companion_stage <= 1:
		return active_companion_stage
	_pre_sling_stage = 1
	var next_s := 1 + (active_companion_stage % max_companion_stage)
	active_companion_stage = next_s
	if active_companion_stage > 1 and companion_posture == "sling":
		companion_posture = "assist"
	emit_signal("state_updated")
	return active_companion_stage


func add_city_heat(delta_heat: float) -> void:
	city_heat = clampf(city_heat + delta_heat, 0.0, 100.0)
	emit_signal("state_updated")


func add_npc_grudge(npc_id: String, amount: float) -> void:
	if npc_id.is_empty():
		return
	var cur := float(npc_grudges.get(npc_id, 0.0))
	npc_grudges[npc_id] = clampf(cur + amount, 0.0, 100.0)
	emit_signal("state_updated")


func get_npc_grudge(npc_id: String) -> float:
	return float(npc_grudges.get(npc_id, 0.0))


func add_district_notoriety(region_id: String, amount: float) -> void:
	if region_id.is_empty():
		return
	var cur := float(district_notoriety.get(region_id, 0.0))
	district_notoriety[region_id] = clampf(cur + amount, 0.0, 100.0)
	emit_signal("state_updated")


func get_district_notoriety(region_id: String) -> float:
	return float(district_notoriety.get(region_id, 0.0))


func add_burnout(amount: int) -> void:
	boy_burnout = clampi(boy_burnout + amount, 0, 100)
	emit_signal("state_updated")


func trigger_post_leuven_flip() -> void:
	post_leuven_flipped = true
	brabant_farm_claimed = true
	free_travel_unlocked = true
	boy_burnout = 100
	boy_age = maxi(boy_age, 17)
	active_perspective = "boy"
	book2_started = true
	carrying_egg = false
	remove_item("Black-and-Gold Dragon Egg")
	brabant_hatched = true
	brabant_feed_intro_done = true
	brabant_sling_practiced = true
	brabant_vent_unlocked = true
	brabant_briar_burned = true
	brabant_camp_rested = true
	hatchling_fed_count = maxi(hatchling_fed_count, 2)
	louvain_guild_visited = true
	louvain_vent_opened = true
	louvain_brazier_lit = true
	louvain_crypt_ladder_open = true
	louvain_found_1422 = true
	louvain_found_1426 = true
	louvain_archive_read = true
	louvain_breakout_won = true
	active_companion_stage = maxi(1, active_companion_stage)
	dragon_bond = maxi(dragon_bond, 45)
	resonance_chimes = maxi(resonance_chimes, 2)
	smoke_pellets = maxi(smoke_pellets, 2)
	raw_rations = maxi(raw_rations, 2)
	player_coins = maxi(player_coins, 30)
	if int(current_step) < int(QuestStep.BOOK2_OLD_HEVERLEE):
		current_step = QuestStep.BOOK2_OLD_HEVERLEE
	var prev_sup := suppress_item_banner
	suppress_item_banner = true
	add_item("Abbey Scriptorium Decree")
	add_item("Bronze Resonance Chime")
	add_item("Smoke-Pellet")
	add_item("Raw River Ration")
	suppress_item_banner = prev_sup
	for nid: String in ["bruges_port", "bruges_city", "bruges_sanctuary", "whispering_pines", "ghent_city", "brabant_fens", "louvain", "old_heverlee", "hesbaye_uplands"]:
		if not discovered_realm_nodes.has(nid):
			discovered_realm_nodes.append(nid)
	world_clock.enabled = true
	ensure_farm_initialized()
	emit_signal("state_updated")


func ensure_farm_initialized() -> void:
	if farm_plots.is_empty():
		for i in range(FarmCatalogScript.PLOT_POSITIONS.size()):
			var p_pos: Vector2 = FarmCatalogScript.PLOT_POSITIONS[i]
			var is_open := (i < 4)
			var st := "untilled" if is_open else "locked"
			var cid := ""
			var gr := 0.0
			var crow := false
			if i == 0:
				st = "planted"
				cid = "turnip"
				gr = 0.60
			elif i == 1:
				st = "planted"
				cid = "barley"
				gr = 0.25
				crow = true
			elif i == 2:
				st = "tilled"
			farm_plots.append({
				"id": "farm_plot_%d" % i,
				"pos": p_pos,
				"unlocked": is_open,
				"state": st,
				"crop_id": cid,
				"growth": gr,
				"charred": false,
				"has_crow": crow,
			})
		farm_seeds = {"turnip": 3, "barley": 1, "hops": 0, "flax": 0, "fen_herb": 0}
		farm_harvest = {"turnip": 0, "barley": 0, "hops": 0, "flax": 0, "fen_herb": 0}
		farm_selected_seed = "turnip"
	else:
		for i in range(farm_plots.size()):
			if not farm_plots[i].has("unlocked"):
				farm_plots[i]["unlocked"] = (i < 4)
				if not bool(farm_plots[i]["unlocked"]):
					farm_plots[i]["state"] = "locked"
	if farm_produce.is_empty():
		farm_produce = {"eggs": 0, "pork": 0, "wool": 0, "milk": 0}
	if farm_livestock.is_empty():
		farm_livestock.append({
			"id": "liv_chicken_1",
			"kind": "chicken",
			"pen": 0,
			"pos": Vector2(1210, 900),
			"target": Vector2(1240, 912),
			"dir": Vector2.RIGHT,
			"pause_t": 0.8,
			"prod_t": 0.0,
			"stolen": false,
		})
	max_companion_stage = maxi(max_companion_stage, maxi(active_companion_stage, FarmCatalogScript.get_max_stage_for_hoard(farm_hoard_value)))


func add_hoard_value(amount: int, item_label: String = "") -> Dictionary:
	farm_hoard_value += maxi(0, amount)
	if not item_label.is_empty():
		farm_hoard_items.append(item_label)
	var new_tier := FarmCatalogScript.get_hoard_tier(farm_hoard_value)
	var new_max := FarmCatalogScript.get_max_stage_for_hoard(farm_hoard_value)
	var unlocked_stage := new_max > max_companion_stage
	if unlocked_stage:
		max_companion_stage = new_max
		active_companion_stage = new_max
		if companion_posture == "sling":
			companion_posture = "assist"
	dragon_bond = clampi(dragon_bond + 5, 0, 100)
	emit_signal("state_updated")
	return {"tier": new_tier, "unlocked_stage": unlocked_stage, "max_stage": max_companion_stage}


func get_hatchling_portrait() -> String:
	match active_companion_stage:
		1: return "portrait_hatchling_stage1.png"
		2: return "portrait_hatchling_stage2.png"
		3: return "portrait_hatchling_stage3.png"
		4: return "portrait_hatchling_stage4.png"
		_: return "portrait_dragon_black.png"

func get_boy_portrait(angry: bool = false) -> String:
	if boy_age >= 17 or sanctuary_jerkin_earned:
		return "portrait_boy17_angry.png" if angry else "portrait_boy17_neutral.png"
	if boy_age >= 14 or sanctuary_phase >= 2:
		return "portrait_boy14_angry.png" if angry else "portrait_boy14_neutral.png"
	return "portrait_boy_angry.png" if angry else "portrait_boy_neutral.png"


func get_greyling_portrait() -> String:
	if boy_age >= 17 or sanctuary_phase >= 3:
		return "portrait_greyling_y5.png"
	if boy_age >= 14 or sanctuary_phase >= 2:
		return "portrait_greyling_y3.png"
	return "portrait_greyling.png"


func add_dragon_trust(amount: int) -> void:
	dragon_trust = clampi(dragon_trust + amount, 0, 100)
	emit_signal("state_updated")


func record_landmark(lid: String, zone_title: String = "") -> bool:
	if zone_title != "":
		active_wilds_zone = zone_title
	if discovered_wilds_landmarks.has(lid):
		return false
	discovered_wilds_landmarks.append(lid)
	emit_signal("state_updated")
	return true

func record_flight_breed(breed_name: String) -> bool:
	if flight_documented_breeds.has(breed_name):
		return false
	flight_documented_breeds.append(breed_name)
	emit_signal("state_updated")
	return true

func all_evening_errands_done() -> bool:
	return cargo_delivered and visited_clara and bought_bread


func all_city_clues_found() -> bool:
	return city_watergate_skirmish_won and city_clue_counting_house

func unlock_knot(knot_id: String) -> bool:
	var is_new := not unlocked_knots.has(knot_id)
	if is_new and KNOT_DATA.has(knot_id):
		unlocked_knots.append(knot_id)
	equipped_knot = knot_id
	emit_signal("knot_changed", equipped_knot)
	emit_signal("state_updated")
	return is_new

func unlock_all_knots() -> void:
	for k in KNOT_ORDER:
		if not unlocked_knots.has(k):
			unlocked_knots.append(k)
	emit_signal("knot_changed", equipped_knot)
	emit_signal("state_updated")

func cycle_knot() -> void:
	if unlocked_knots.size() <= 1:
		return
	var idx := unlocked_knots.find(equipped_knot)
	equipped_knot = unlocked_knots[(idx + 1) % unlocked_knots.size()]
	SoundManager.play_blip(1.35)
	emit_signal("knot_changed", equipped_knot)
	emit_signal("state_updated")

func get_knot_display(knot_id: String = "") -> String:
	var kid := equipped_knot if knot_id.is_empty() else knot_id
	if KNOT_DATA.has(kid):
		return KNOT_DATA[kid]["name"]
	return kid

func add_item(item_name: String) -> void:
	if not inventory.has(item_name):
		inventory.append(item_name)
		emit_signal("state_updated")
		if not suppress_item_banner:
			emit_signal("item_acquired", item_name)

func remove_item(item_name: String) -> void:
	if inventory.has(item_name):
		inventory.erase(item_name)
		emit_signal("state_updated")

func get_diary_summary() -> String:
	var lore_script := load("res://scripts/data/JournalLoreData.gd")
	return lore_script.get_diary_summary()


func get_bestiary_bbcode() -> String:
	var lore_script := load("res://scripts/data/JournalLoreData.gd")
	return lore_script.get_bestiary_bbcode()

func _ensure_input_actions() -> void:
	SettingsConfigScript.ensure_default_input_actions()


func apply_audio_and_display() -> void:
	if SoundManager != null:
		SoundManager.apply_audio_settings(
			master_volume,
			ambience_volume,
			sfx_volume,
			voices_volume,
			audio_muted
		)
	SettingsConfigScript.apply_display_mode(display_mode)


func apply_and_save_settings() -> void:
	apply_audio_and_display()
	SettingsConfigScript.save_from_state(self)
	emit_signal("settings_changed")


func _apply_audio_defaults() -> void:
	var defs: Dictionary = SettingsConfigScript.DEFAULTS
	master_volume = float(defs["master_volume"])
	ambience_volume = float(defs["ambience_volume"])
	sfx_volume = float(defs["sfx_volume"])
	voices_volume = float(defs["voices_volume"])
	audio_muted = bool(defs["audio_muted"])


func _apply_gameplay_defaults() -> void:
	var defs: Dictionary = SettingsConfigScript.DEFAULTS
	hints_enabled = bool(defs["hints_enabled"])
	control_prompts_enabled = bool(defs["control_prompts_enabled"])
	dialogue_speed_mode = str(defs["dialogue_speed_mode"])
	screen_shake_enabled = bool(defs["screen_shake_enabled"])
	display_mode = str(defs["display_mode"])
	show_fps = bool(defs["show_fps"])
	show_playtest_hud_btn = bool(defs["show_playtest_hud_btn"])
	hd2d_mode_enabled = bool(defs["hd2d_mode_enabled"])
	hd2d_aa_mode = str(defs["hd2d_aa_mode"])
	hd2d_cel_mode = str(defs["hd2d_cel_mode"])
	invert_cam_x_arrows = bool(defs["invert_cam_x_arrows"])
	invert_cam_y_arrows = bool(defs["invert_cam_y_arrows"])


func reset_audio_settings() -> void:
	_apply_audio_defaults()
	apply_and_save_settings()


func reset_gameplay_settings() -> void:
	_apply_gameplay_defaults()
	apply_and_save_settings()


func reset_all_settings() -> void:
	_apply_audio_defaults()
	_apply_gameplay_defaults()
	SettingsConfigScript.reset_controls_to_defaults()
	apply_and_save_settings()


func reset_controls() -> void:
	SettingsConfigScript.reset_controls_to_defaults()
	SettingsConfigScript.save_from_state(self)
	emit_signal("settings_changed")


func rebind_action(action_name: String, key_code: int) -> Dictionary:
	var res := SettingsConfigScript.rebind_action_primary_key(action_name, key_code)
	if bool(res.get("ok", false)):
		SettingsConfigScript.save_from_state(self)
		emit_signal("settings_changed")
	return res


func get_action_key_label(action_name: String) -> String:
	return SettingsConfigScript.get_action_key_label(action_name)


func get_dialogue_speed_cps() -> float:
	return SettingsConfigScript.get_dialogue_speed_cps(dialogue_speed_mode)
