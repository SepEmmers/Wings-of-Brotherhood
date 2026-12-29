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
var current_region_id: String = "brabant_fens"
var active_region_id: String = "brabant_fens"
var active_saved_pos: Vector3 = Vector3.ZERO
var has_saved_pos: bool = false
var dragon_stage: int = 0
var dragon_max_stage: int = 1
var dragon_stage_swap_unlocked: bool = false
var dragon_hoard_value: int = 0
var dragon_posture: String = "assist"
var active_disguise: String = "" # "" | "watch" | "villager" | "inquisitor"
var player_soot_blood: float = 0.0
var is_imprisoned: bool = false
var confiscated_coins: int = 0
var stashed_farm_horses: int = 0
var stashed_farm_carts: int = 0
var completed_unique_encounters: Array[String] = []

var current_step: int = QuestStep.ON_THE_SHIP
var inventory: Array[String] = []
var boy_hp: int = 4
var boy_max_hp: int = 4
var player_stamina: float = 100.0
var active_knot_index: int = 0
var has_dock_knife: bool = true
var cloak_dyed_clean: bool = false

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
var active_companion_stage: int = 0 # 0=None/Egg, 1=Hatchling, 2=Fledgling, 3=Young Drake, 4=Awakened Golden
var max_companion_stage: int = 3
var _pre_sling_stage: int = 1
var companion_posture: String = "assist" # "assist" | "stay" | "sling"
var dragon_bond: int = 0
var hatchling_fed_count: int = 0
var gold_dragon_name: String = "Golden Hatchling"
var city_heat: float = 0.0
var bounty_posters_torn: int = 0
var resonance_chimes: int = 3
var smoke_pellets: int = 3
var raw_rations: int = 0
var campfire_rests: int = 0
var npc_grudges: Dictionary = {}
var district_notoriety: Dictionary = {}
var confiscated_loot: Array[String] = []
var player_coins: int = 12
var boy_burnout: int = 0
var post_leuven_flipped: bool = false
var brabant_farm_claimed: bool = false
var free_travel_unlocked: bool = true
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
var farm_stations: Dictionary = {}
var farm_defenses_built: Dictionary = {}
var tax_raids_repelled: int = 0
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
# Canonical GTA 6 Post-Snap Story Campaign State (docs/STORY_BIBLE.md)
var story_chapter: int = 1
var discovered_leads: Array[String] = []
var completed_story_beats: Array[String] = []
var discovered_secrets: Array[String] = []
var recruited_allies: Array[String] = []
var dragon_fracture_active: bool = false
var final_ending_choice: String = "" # "" | "expose_rot" | "shadow_accord" | "dragon_sovereign"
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
var music_volume: float = 0.80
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
var foliage_quality: String = "high"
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
	player_stamina = 100.0
	has_dock_knife = true
	cloak_dyed_clean = false
	active_knot_index = 0
	active_saved_pos = Vector3.ZERO
	has_saved_pos = false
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
	story_chapter = 1
	discovered_leads.clear()
	completed_story_beats.clear()
	discovered_secrets.clear()
	recruited_allies.clear()
	dragon_fracture_active = false
	final_ending_choice = ""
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
	free_travel_unlocked = true
	anna_dispatches_read = 0
	farm_plots.clear()
	farm_seeds.clear()
	farm_harvest.clear()
	farm_selected_seed = "turnip"
	farm_total_earned = 0
	farm_crows_roasted = 0
	farm_crops_harvested = 0
	max_companion_stage = 0
	dragon_max_stage = 0
	dragon_stage = 0
	dragon_stage_swap_unlocked = false
	_pre_sling_stage = 1
	farm_livestock.clear()
	farm_produce.clear()
	farm_stations.clear()
	farm_defenses_built.clear()
	tax_raids_repelled = 0
	farm_hoard_value = 0
	dragon_hoard_value = 0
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
	dragon_stage = active_companion_stage
	max_companion_stage = 1
	dragon_max_stage = 1
	_pre_sling_stage = 1
	companion_posture = "assist"
	dragon_posture = "assist"
	dragon_bond = 10 if from_book1_finale else 0
	hatchling_fed_count = 0
	gold_dragon_name = "Golden Hatchling"
	city_heat = 0.0
	bounty_posters_torn = 0
	resonance_chimes = 3 if from_book1_finale else 0
	smoke_pellets = 3 if from_book1_finale else 0
	raw_rations = 1 if from_book1_finale else 0
	campfire_rests = 0
	npc_grudges.clear()
	district_notoriety.clear()
	confiscated_loot.clear()
	player_coins = 12
	boy_burnout = 0
	post_leuven_flipped = false
	brabant_farm_claimed = false
	free_travel_unlocked = true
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
	farm_stations.clear()
	farm_defenses_built.clear()
	tax_raids_repelled = 0
	farm_hoard_value = 0
	dragon_hoard_value = 0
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
	story_chapter = 1
	discovered_leads.clear()
	completed_story_beats.clear()
	discovered_secrets.clear()
	recruited_allies.clear()
	dragon_fracture_active = false
	final_ending_choice = ""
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


func reset_for_new_game(chosen_name: String = "Bram") -> void:
	reset_prologue(chosen_name)


func init_brabant_sandbox(chosen_name: String = "") -> void:
	var trimmed := chosen_name.strip_edges()
	if not trimmed.is_empty():
		player_name = trimmed
	current_region_id = "brabant_fens"
	active_region_id = "brabant_fens"
	active_saved_pos = Vector3.ZERO
	has_saved_pos = false
	current_step = QuestStep.BOOK2_BRABANT_FENS
	boy_age = 17
	boy_max_hp = maxi(boy_max_hp, 4)
	boy_hp = boy_max_hp
	player_stamina = 100.0
	has_dock_knife = true
	cloak_dyed_clean = false
	free_travel_unlocked = true
	post_leuven_flipped = true
	brabant_farm_claimed = true
	book2_started = true
	brabant_hatched = true
	brabant_feed_intro_done = true
	brabant_sling_practiced = true
	active_perspective = "boy"
	companion_posture = "assist"
	dragon_posture = "assist"
	set_dragon_max_stage(3)
	set_dragon_stage(2)
	dragon_bond = maxi(dragon_bond, 45)
	player_coins = maxi(player_coins, 45)
	resonance_chimes = maxi(resonance_chimes, 3)
	smoke_pellets = maxi(smoke_pellets, 3)
	raw_rations = maxi(raw_rations, 3)
	rope_unlocked = true
	unlock_all_knots()
	equipped_knot = "clove_hitch"
	active_knot_index = 0
	ensure_farm_initialized()
	var prev_sup := suppress_item_banner
	suppress_item_banner = true
	add_item("Warm Rye Loaf")
	add_item("Bronze Resonance Chime")
	add_item("Smoke-Pellet")
	add_item("Raw River Ration")
	suppress_item_banner = prev_sup
	for nid: String in ["bruges_port", "bruges_city", "ghent_city", "brabant_fens", "heverlee_valley", "louvain", "old_heverlee", "hesbaye_uplands"]:
		if not discovered_realm_nodes.has(nid):
			discovered_realm_nodes.append(nid)
	world_clock.enabled = true
	emit_signal("knot_changed", equipped_knot)
	emit_signal("state_updated")


func set_dragon_stage(stage: int) -> void:
	var clamped := clampi(stage, 0, 4)
	dragon_stage = clamped
	active_companion_stage = clamped
	if clamped > dragon_max_stage:
		dragon_max_stage = clamped
		max_companion_stage = clamped
	if clamped > 1 and companion_posture == "sling":
		companion_posture = "assist"
		dragon_posture = "assist"
	emit_signal("state_updated")


func set_dragon_max_stage(max_stage: int) -> void:
	var clamped := clampi(max_stage, 1, 4)
	dragon_max_stage = clamped
	max_companion_stage = clamped
	emit_signal("state_updated")


func damage_boy(amount: int) -> bool:
	var dmg := maxi(0, amount)
	boy_hp = clampi(boy_hp - dmg, 0, boy_max_hp)
	emit_signal("state_updated")
	return boy_hp <= 0


func heal_boy(amount: int) -> void:
	var heal := maxi(0, amount)
	boy_hp = clampi(boy_hp + heal, 0, boy_max_hp)
	emit_signal("state_updated")


func use_inventory_item(item_id: String) -> Dictionary:
	var raw := item_id.strip_edges()
	var key := raw.to_lower()
	if key.is_empty():
		return {"ok": false, "msg": "No item selected.", "effect": "none"}

	# Healing / Bread / Rations
	if key in ["bread", "baked_bread"] or "bread" in key or "rye" in key or "loaf" in key:
		if boy_hp >= boy_max_hp and player_stamina >= 99.0:
			return {"ok": false, "msg": "Already at full vigor.", "effect": "none"}
		var prev_hp := boy_hp
		boy_hp = clampi(boy_hp + 2, 0, boy_max_hp)
		player_stamina = minf(100.0, player_stamina + 40.0)
		_consume_named_inventory_item(raw, ["bread", "rye", "loaf"])
		emit_signal("state_updated")
		var gained := boy_hp - prev_hp
		return {
			"ok": true,
			"msg": "Ate crusty bread! Restored +%d Heart%s & stamina." % [gained, "s" if gained != 1 else ""],
			"effect": "heal",
		}

	if key in ["raw_rations", "ration", "rations"] or "ration" in key or "biscuit" in key:
		if boy_hp >= boy_max_hp and player_stamina >= 99.0:
			return {"ok": false, "msg": "Already at full vigor.", "effect": "none"}
		if raw_rations > 0:
			raw_rations -= 1
		if raw_rations <= 0:
			_consume_named_inventory_item(raw, ["ration", "biscuit"])
		boy_hp = clampi(boy_hp + 1, 0, boy_max_hp)
		player_stamina = minf(100.0, player_stamina + 30.0)
		emit_signal("state_updated")
		return {"ok": true, "msg": "Ate travel ration! Restored +1 Heart & vigor.", "effect": "heal"}

	if key == "fen_moonshine" or "moonshine" in key:
		boy_hp = clampi(boy_hp + 2, 0, boy_max_hp)
		player_stamina = 100.0
		_consume_named_inventory_item(raw, ["moonshine"])
		emit_signal("state_updated")
		return {"ok": true, "msg": "Drank Fen Moonshine! +2 Hearts & full stamina.", "effect": "moonshine"}

	if key == "resonance_chime" or "chime" in key:
		if resonance_chimes <= 0 and not _has_matching_inventory_item(raw, ["chime"]):
			return {"ok": false, "msg": "No Resonance Chimes remaining.", "effect": "none"}
		if resonance_chimes > 0:
			resonance_chimes -= 1
		if resonance_chimes <= 0:
			_consume_named_inventory_item(raw, ["chime"])
		emit_signal("state_updated")
		return {"ok": true, "msg": "Primed Resonance Chime (%d left)." % resonance_chimes, "effect": "chime"}

	if key == "smoke_pellet" or "smoke" in key:
		if smoke_pellets <= 0 and not _has_matching_inventory_item(raw, ["smoke"]):
			return {"ok": false, "msg": "No Smoke-Pellets remaining.", "effect": "none"}
		if smoke_pellets > 0:
			smoke_pellets -= 1
		if smoke_pellets <= 0:
			_consume_named_inventory_item(raw, ["smoke"])
		city_heat = maxf(0.0, city_heat - 12.0)
		emit_signal("state_updated")
		return {"ok": true, "msg": "Popped Smoke-Pellet! Soot-fog masks your trail (%d left)." % smoke_pellets, "effect": "smoke"}

	if key == "torch" or "torch" in key:
		egg_warmth = minf(100.0, egg_warmth + 25.0)
		emit_signal("state_updated")
		return {"ok": true, "msg": "Kindled pitch-torch flame.", "effect": "torch"}

	return {"ok": false, "msg": "%s cannot be used directly from the satchel." % raw, "effect": "none"}


func _has_matching_inventory_item(exact_name: String, tokens: Array[String]) -> bool:
	if inventory.has(exact_name):
		return true
	for it: String in inventory:
		var low := it.to_lower()
		for tk: String in tokens:
			if tk in low:
				return true
	return false


func _consume_named_inventory_item(exact_name: String, tokens: Array[String]) -> void:
	if inventory.has(exact_name):
		inventory.erase(exact_name)
		return
	for i in range(inventory.size()):
		var low := inventory[i].to_lower()
		for tk: String in tokens:
			if tk in low:
				inventory.remove_at(i)
				return


static func _json_encode_variant(v: Variant) -> Variant:
	if v is Vector2:
		var v2 := v as Vector2
		return {"__v2__": [v2.x, v2.y]}
	if v is Vector3:
		var v3 := v as Vector3
		return {"__v3__": [v3.x, v3.y, v3.z]}
	if v is Dictionary:
		var out := {}
		for k in (v as Dictionary).keys():
			out[str(k)] = _json_encode_variant((v as Dictionary)[k])
		return out
	if v is Array:
		var arr: Array = []
		for item in (v as Array):
			arr.append(_json_encode_variant(item))
		return arr
	return v


static func _json_decode_variant(v: Variant) -> Variant:
	if v is Dictionary:
		var d := v as Dictionary
		if d.has("__v2__") and d["__v2__"] is Array and (d["__v2__"] as Array).size() >= 2:
			var a: Array = d["__v2__"]
			return Vector2(float(a[0]), float(a[1]))
		if d.has("__v3__") and d["__v3__"] is Array and (d["__v3__"] as Array).size() >= 3:
			var a3: Array = d["__v3__"]
			return Vector3(float(a3[0]), float(a3[1]), float(a3[2]))
		var out := {}
		for k in d.keys():
			out[k] = _json_decode_variant(d[k])
		return out
	if v is Array:
		var arr: Array = []
		for item in (v as Array):
			arr.append(_json_decode_variant(item))
		return arr
	return v


func to_save_dict() -> Dictionary:
	var unified_hoard := maxi(farm_hoard_value, dragon_hoard_value)
	var wc_dict := {
		"enabled": bool(world_clock.enabled),
		"day": int(world_clock.day),
		"hour": float(world_clock.hour),
		"weather_kind": int(world_clock.weather_kind),
		"wetness": float(world_clock.wetness),
	}
	return {
		"player_name": player_name,
		"dragon_name": gold_dragon_name,
		"quest_step": int(current_step),
		"boy_hp": boy_hp,
		"boy_max_hp": boy_max_hp,
		"player_stamina": player_stamina,
		"coins": player_coins,
		"inventory": inventory.duplicate(),
		"dragon_stage": dragon_stage,
		"dragon_max_stage": dragon_max_stage,
		"dragon_stage_swap_unlocked": dragon_stage_swap_unlocked,
		"dragon_posture": dragon_posture,
		"dragon_bond": dragon_bond,
		"active_disguise": active_disguise,
		"player_soot_blood": player_soot_blood,
		"confiscated_coins": confiscated_coins,
		"stashed_farm_horses": stashed_farm_horses,
		"stashed_farm_carts": stashed_farm_carts,
		"completed_unique_encounters": completed_unique_encounters.duplicate(),
		"dragon_hoard_value": unified_hoard,
		"farm_hoard_value": unified_hoard,
		"farm_plots": _json_encode_variant(farm_plots),
		"farm_seeds": farm_seeds.duplicate(true),
		"farm_harvest": farm_harvest.duplicate(true),
		"farm_livestock": _json_encode_variant(farm_livestock),
		"farm_produce": farm_produce.duplicate(true),
		"farm_stations": farm_stations.duplicate(true),
		"farm_defenses_built": farm_defenses_built.duplicate(true),
		"tax_raids_repelled": tax_raids_repelled,
		"caper_stage": caper_stage.duplicate(true),
		"caper_flags": caper_flags.duplicate(true),
		"story_chapter": story_chapter,
		"discovered_leads": discovered_leads.duplicate(),
		"completed_story_beats": completed_story_beats.duplicate(),
		"discovered_secrets": discovered_secrets.duplicate(),
		"recruited_allies": recruited_allies.duplicate(),
		"dragon_fracture_active": dragon_fracture_active,
		"final_ending_choice": final_ending_choice,
		"city_heat": city_heat,
		"npc_grudges": npc_grudges.duplicate(true),
		"confiscated_loot": confiscated_loot.duplicate(),
		"unlocked_knots": unlocked_knots.duplicate(),
		"equipped_knot": equipped_knot,
		"active_knot_index": active_knot_index,
		"discovered_landmarks": discovered_landmarks.duplicate(),
		"discovered_realm_nodes": discovered_realm_nodes.duplicate(),
		"free_travel_unlocked": free_travel_unlocked,
		"cloak_dyed_clean": cloak_dyed_clean,
		"world_clock": wc_dict,
		"active_region_id": active_region_id,
		"active_saved_pos": [active_saved_pos.x, active_saved_pos.y, active_saved_pos.z],
		"has_saved_pos": has_saved_pos,
		"resonance_chimes": resonance_chimes,
		"smoke_pellets": smoke_pellets,
		"raw_rations": raw_rations,
	}


func from_save_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	player_name = str(d.get("player_name", player_name))
	gold_dragon_name = str(d.get("dragon_name", gold_dragon_name))
	current_step = int(d.get("quest_step", current_step))
	boy_max_hp = maxi(1, int(d.get("boy_max_hp", boy_max_hp)))
	boy_hp = clampi(int(d.get("boy_hp", boy_hp)), 0, boy_max_hp)
	player_stamina = clampf(float(d.get("player_stamina", 100.0)), 0.0, 100.0)
	player_coins = maxi(0, int(d.get("coins", player_coins)))

	inventory.clear()
	var raw_inv: Variant = d.get("inventory", [])
	if raw_inv is Array:
		for item in (raw_inv as Array):
			var s := str(item)
			if not s.is_empty():
				inventory.append(s)

	var saved_max := clampi(int(d.get("dragon_max_stage", dragon_max_stage)), 1, 4)
	var saved_stage := clampi(int(d.get("dragon_stage", dragon_stage)), 0, 4)
	dragon_max_stage = saved_max
	max_companion_stage = saved_max
	dragon_stage = saved_stage
	active_companion_stage = saved_stage
	dragon_stage_swap_unlocked = bool(d.get("dragon_stage_swap_unlocked", dragon_stage_swap_unlocked))
	active_disguise = str(d.get("active_disguise", ""))
	player_soot_blood = clampf(float(d.get("player_soot_blood", 0.0)), 0.0, 1.0)
	confiscated_coins = maxi(0, int(d.get("confiscated_coins", 0)))
	stashed_farm_horses = maxi(0, int(d.get("stashed_farm_horses", 0)))
	stashed_farm_carts = maxi(0, int(d.get("stashed_farm_carts", 0)))
	completed_unique_encounters.clear()
	var raw_ue: Variant = d.get("completed_unique_encounters", [])
	if raw_ue is Array:
		for u in (raw_ue as Array):
			completed_unique_encounters.append(str(u))
	var saved_posture := str(d.get("dragon_posture", "assist"))
	if saved_posture in ["assist", "stay", "sling"]:
		dragon_posture = saved_posture
		companion_posture = saved_posture
	dragon_bond = clampi(int(d.get("dragon_bond", dragon_bond)), 0, 100)
	var saved_hoard := maxi(int(d.get("dragon_hoard_value", 0)), int(d.get("farm_hoard_value", 0)))
	dragon_hoard_value = saved_hoard
	farm_hoard_value = saved_hoard

	farm_plots.clear()
	var raw_plots: Variant = _json_decode_variant(d.get("farm_plots", []))
	if raw_plots is Array:
		for pl in (raw_plots as Array):
			if pl is Dictionary:
				farm_plots.append(pl)

	if d.get("farm_seeds") is Dictionary:
		farm_seeds = (d["farm_seeds"] as Dictionary).duplicate(true)
	if d.get("farm_harvest") is Dictionary:
		farm_harvest = (d["farm_harvest"] as Dictionary).duplicate(true)

	farm_livestock.clear()
	var raw_liv: Variant = _json_decode_variant(d.get("farm_livestock", []))
	if raw_liv is Array:
		for lv in (raw_liv as Array):
			if lv is Dictionary:
				farm_livestock.append(lv)

	if d.get("farm_produce") is Dictionary:
		farm_produce = (d["farm_produce"] as Dictionary).duplicate(true)
	if d.get("farm_stations") is Dictionary:
		farm_stations = (d["farm_stations"] as Dictionary).duplicate(true)
	if d.get("farm_defenses_built") is Dictionary:
		farm_defenses_built = (d["farm_defenses_built"] as Dictionary).duplicate(true)
	tax_raids_repelled = maxi(0, int(d.get("tax_raids_repelled", 0)))

	caper_stage.clear()
	if d.get("caper_stage") is Dictionary:
		for k in (d["caper_stage"] as Dictionary).keys():
			caper_stage[str(k)] = int((d["caper_stage"] as Dictionary)[k])
	caper_flags.clear()
	if d.get("caper_flags") is Dictionary:
		for k in (d["caper_flags"] as Dictionary).keys():
			caper_flags[str(k)] = (d["caper_flags"] as Dictionary)[k]

	story_chapter = clampi(int(d.get("story_chapter", 1)), 1, 5)
	discovered_leads.clear()
	if d.get("discovered_leads") is Array:
		for v in (d["discovered_leads"] as Array):
			var sv := str(v)
			if not sv.is_empty() and not discovered_leads.has(sv):
				discovered_leads.append(sv)
	completed_story_beats.clear()
	if d.get("completed_story_beats") is Array:
		for v in (d["completed_story_beats"] as Array):
			var sv := str(v)
			if not sv.is_empty() and not completed_story_beats.has(sv):
				completed_story_beats.append(sv)
	discovered_secrets.clear()
	if d.get("discovered_secrets") is Array:
		for v in (d["discovered_secrets"] as Array):
			var sv := str(v)
			if not sv.is_empty() and not discovered_secrets.has(sv):
				discovered_secrets.append(sv)
	recruited_allies.clear()
	if d.get("recruited_allies") is Array:
		for v in (d["recruited_allies"] as Array):
			var sv := str(v)
			if not sv.is_empty() and not recruited_allies.has(sv):
				recruited_allies.append(sv)
	dragon_fracture_active = bool(d.get("dragon_fracture_active", false))
	final_ending_choice = str(d.get("final_ending_choice", ""))

	city_heat = clampf(float(d.get("city_heat", 0.0)), 0.0, 100.0)
	npc_grudges.clear()
	if d.get("npc_grudges") is Dictionary:
		for k in (d["npc_grudges"] as Dictionary).keys():
			npc_grudges[str(k)] = float((d["npc_grudges"] as Dictionary)[k])

	confiscated_loot.clear()
	var raw_conf: Variant = d.get("confiscated_loot", [])
	if raw_conf is Array:
		for c_item in (raw_conf as Array):
			confiscated_loot.append(str(c_item))

	unlocked_knots.clear()
	var raw_knots: Variant = d.get("unlocked_knots", ["clove_hitch"])
	if raw_knots is Array:
		for kn in (raw_knots as Array):
			var ks := str(kn)
			if KNOT_DATA.has(ks) and not unlocked_knots.has(ks):
				unlocked_knots.append(ks)
	if unlocked_knots.is_empty():
		unlocked_knots.append("clove_hitch")
	var eq_k := str(d.get("equipped_knot", unlocked_knots[0]))
	equipped_knot = eq_k if unlocked_knots.has(eq_k) else unlocked_knots[0]
	active_knot_index = clampi(int(d.get("active_knot_index", unlocked_knots.find(equipped_knot))), 0, maxi(0, unlocked_knots.size() - 1))

	discovered_landmarks.clear()
	var raw_dlm: Variant = d.get("discovered_landmarks", [])
	if raw_dlm is Array:
		for lid in (raw_dlm as Array):
			var ls := str(lid)
			if not ls.is_empty() and not discovered_landmarks.has(ls):
				discovered_landmarks.append(ls)

	if d.get("discovered_realm_nodes") is Array:
		discovered_realm_nodes.clear()
		for nid in (d["discovered_realm_nodes"] as Array):
			var ns := str(nid)
			if not ns.is_empty() and not discovered_realm_nodes.has(ns):
				discovered_realm_nodes.append(ns)

	free_travel_unlocked = bool(d.get("free_travel_unlocked", true))
	cloak_dyed_clean = bool(d.get("cloak_dyed_clean", false))

	if d.get("world_clock") is Dictionary:
		var wc: Dictionary = d["world_clock"]
		world_clock.enabled = bool(wc.get("enabled", true))
		world_clock.day = maxi(1, int(wc.get("day", 1)))
		world_clock.hour = fposmod(float(wc.get("hour", 10.5)), 24.0)
		world_clock.weather_kind = clampi(int(wc.get("weather_kind", 0)), 0, 3)
		world_clock.wetness = clampf(float(wc.get("wetness", 0.0)), 0.0, 1.0)

	active_region_id = str(d.get("active_region_id", d.get("region_id", "brabant_fens")))
	current_region_id = active_region_id
	var raw_pos: Variant = d.get("active_saved_pos", d.get("player_pos", null))
	if raw_pos is Array and (raw_pos as Array).size() >= 3:
		var pa: Array = raw_pos
		active_saved_pos = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	elif raw_pos is Vector3:
		active_saved_pos = raw_pos
	has_saved_pos = bool(d.get("has_saved_pos", raw_pos != null))
	resonance_chimes = maxi(0, int(d.get("resonance_chimes", resonance_chimes)))
	smoke_pellets = maxi(0, int(d.get("smoke_pellets", smoke_pellets)))
	raw_rations = maxi(0, int(d.get("raw_rations", raw_rations)))

	emit_signal("knot_changed", equipped_knot)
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


func discover_lead(lead_id: String) -> bool:
	var lid := lead_id.strip_edges()
	if lid.is_empty() or discovered_leads.has(lid):
		return false
	discovered_leads.append(lid)
	emit_signal("state_updated")
	return true


func has_lead(lead_id: String) -> bool:
	return discovered_leads.has(lead_id.strip_edges())


func complete_story_beat(beat_id: String) -> bool:
	var bid := beat_id.strip_edges()
	if bid.is_empty() or completed_story_beats.has(bid):
		return false
	completed_story_beats.append(bid)
	if not discovered_leads.has(bid):
		discovered_leads.append(bid)
	emit_signal("state_updated")
	return true


func is_story_beat_complete(beat_id: String) -> bool:
	return completed_story_beats.has(beat_id.strip_edges())


func record_secret_discovery(secret_id: String) -> bool:
	var sid := secret_id.strip_edges()
	if sid.is_empty() or discovered_secrets.has(sid):
		return false
	discovered_secrets.append(sid)
	emit_signal("state_updated")
	return true


func is_secret_discovered(secret_id: String) -> bool:
	return discovered_secrets.has(secret_id.strip_edges())


func recruit_ally(ally_id: String) -> bool:
	var aid := ally_id.strip_edges()
	if aid.is_empty() or recruited_allies.has(aid):
		return false
	recruited_allies.append(aid)
	emit_signal("state_updated")
	return true


func has_ally(ally_id: String) -> bool:
	return recruited_allies.has(ally_id.strip_edges())


func set_dragon_fracture(active: bool) -> void:
	dragon_fracture_active = active
	emit_signal("state_updated")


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
		dragon_posture = new_posture
		if companion_posture == "sling" and active_companion_stage > 1:
			_pre_sling_stage = active_companion_stage
			active_companion_stage = 1
			dragon_stage = 1
		elif prev_posture == "sling" and companion_posture != "sling" and _pre_sling_stage > 1:
			active_companion_stage = _pre_sling_stage
			dragon_stage = _pre_sling_stage
			_pre_sling_stage = 1
		emit_signal("state_updated")


func cycle_companion_posture() -> String:
	var order: Array[String] = ["assist", "stay", "sling"]
	var idx := order.find(companion_posture)
	set_companion_posture(order[(idx + 1) % order.size()])
	return companion_posture


func cycle_companion_stage() -> int:
	var eff_max := maxi(max_companion_stage, dragon_max_stage)
	max_companion_stage = eff_max
	dragon_max_stage = eff_max
	if eff_max <= 1:
		return active_companion_stage
	_pre_sling_stage = 1
	var next_s := 1 + (active_companion_stage % eff_max)
	active_companion_stage = next_s
	dragon_stage = next_s
	if active_companion_stage > 1 and companion_posture == "sling":
		companion_posture = "assist"
		dragon_posture = "assist"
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
	var unified := maxi(farm_hoard_value, dragon_hoard_value) + maxi(0, amount)
	farm_hoard_value = unified
	dragon_hoard_value = unified
	if not item_label.is_empty():
		farm_hoard_items.append(item_label)
	var new_tier := FarmCatalogScript.get_hoard_tier(unified)
	var threshold_stage := 4 if unified >= 260 else (3 if unified >= 120 else (2 if unified >= 40 else 1))
	var new_max := maxi(threshold_stage, FarmCatalogScript.get_max_stage_for_hoard(unified))
	var prev_max := maxi(max_companion_stage, dragon_max_stage)
	var unlocked_stage := new_max > prev_max
	if unlocked_stage:
		max_companion_stage = new_max
		dragon_max_stage = new_max
		active_companion_stage = new_max
		dragon_stage = new_max
		if companion_posture == "sling":
			companion_posture = "assist"
			dragon_posture = "assist"
	dragon_bond = clampi(dragon_bond + 5, 0, 100)
	emit_signal("state_updated")
	return {"tier": new_tier, "unlocked_stage": unlocked_stage, "max_stage": dragon_max_stage}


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
	active_knot_index = (idx + 1) % unlocked_knots.size()
	equipped_knot = unlocked_knots[active_knot_index]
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
			audio_muted,
			music_volume
		)
	SettingsConfigScript.apply_display_mode(display_mode)


func apply_and_save_settings() -> void:
	apply_audio_and_display()
	SettingsConfigScript.save_from_state(self)
	emit_signal("settings_changed")


func _apply_audio_defaults() -> void:
	var defs: Dictionary = SettingsConfigScript.DEFAULTS
	master_volume = float(defs["master_volume"])
	music_volume = float(defs["music_volume"])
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
