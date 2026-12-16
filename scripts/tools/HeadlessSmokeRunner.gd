class_name HeadlessSmokeRunner
extends RefCounted

## Automated multi-preset & multi-region headless smoke verifier (--smoke-regions).
## Cycles every PlaytestPresets entry, steps live region ticks, checks [M] Realm
## Charter modes, Mind-Voice telepathy, and Journal formatting before quitting.

const PlaytestPresetsScript := preload("res://scripts/data/PlaytestPresets.gd")
const RealmChartDataScript := preload("res://scripts/data/WorldRealmChartData.gd")
const JournalLoreScript := preload("res://scripts/data/JournalLoreData.gd")
const PlayerCombatHelperScript := preload("res://scripts/systems/PlayerCombatHelper.gd")
const CityHeatHelperScript := preload("res://scripts/systems/CityHeatHelper.gd")
const SmokeRageChecksScript := preload("res://scripts/tools/SmokeRageChecks.gd")
const SmokePhase3ChecksScript := preload("res://scripts/tools/SmokePhase3Checks.gd")
const SmokePhase5ChecksScript := preload("res://scripts/tools/SmokePhase5Checks.gd")
const SmokeGhentChecksScript := preload("res://scripts/tools/SmokeGhentChecks.gd")
const SmokeOpenWorldChecksScript := preload("res://scripts/tools/SmokeOpenWorldChecks.gd")

const EXPECTED_BOOK1_REGIONS := [
	"bruges",
	"house",
	"sanctuary",
	"flight",
	"wilds",
	"hearth",
	"bruges_city",
	"outskirts",
]
const EXPECTED_BOOK2_M2_REGIONS := [
	"brabant_fens",
	"louvain",
	"louvain_catacombs",
	"old_heverlee",
	"old_heverlee_shrine",
	"anna_ch1_sanctuary",
	"anna_ch1_raid",
	"custom_dungeon",
	"rage_proving_grounds",
	"meuse_crossroads",
	"ghent_city",
	"ghent_interiors",
]

var main = null
var active: bool = false
var _in_book2_verify: bool = false
var _preset_queue: Array[String] = []
var _current_preset_id: String = ""
var _frames_on_stage: int = 0
var _tested_presets: int = 0
var _visited_regions: Array[String] = []
var _portal_total: int = 0


static func should_run() -> bool:
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	return all_args.has("--smoke-regions") or all_args.has("--smoke-all")


func start(main_node) -> void:
	main = main_node
	active = true
	GameState.suppress_item_banner = true
	_preset_queue.clear()
	_visited_regions.clear()
	_tested_presets = 0
	_portal_total = 0

	for p in PlaytestPresetsScript.get_all_presets():
		if p.has("standalone_scene"):
			continue
		var pid := str(p.get("id", ""))
		if not pid.is_empty():
			_preset_queue.append(pid)

	if _preset_queue.is_empty():
		_fail("PlaytestPresets.get_all_presets() returned no presets.")
		return

	print("SMOKE_START queued_presets=%d" % _preset_queue.size())
	_advance_next_preset()


func step(_delta: float) -> void:
	if not active or main == null or _in_book2_verify:
		return
	_frames_on_stage += 1
	if _frames_on_stage < 3:
		return

	if not _verify_current_stage():
		return
	_advance_next_preset()


func _advance_next_preset() -> void:
	if _preset_queue.is_empty():
		if _verify_book2_systems() and _verify_all_regions_covered():
			print("SMOKE_PASS presets=%d regions=%d portals=%d" % [_tested_presets, _visited_regions.size(), _portal_total])
			active = false
			main.get_tree().quit(0)
		return

	_current_preset_id = str(_preset_queue.pop_front())
	_frames_on_stage = 0
	main.ui.hide_all_overlays()
	main._playtest_jump_to(_current_preset_id)


func _verify_current_stage() -> bool:
	if main.active_region == null or not is_instance_valid(main.active_region):
		_fail("active_region is null/invalid on preset '%s'." % _current_preset_id)
		return false
	if main.player == null or not is_finite(main.player.position.x) or not is_finite(main.player.position.y):
		_fail("player position invalid on preset '%s'." % _current_preset_id)
		return false

	var rid := str(main.current_region_id)
	if not _visited_regions.has(rid):
		_visited_regions.append(rid)

	var portals_prop = main.active_region.get("walk_portals")
	if portals_prop is Array:
		_portal_total += portals_prop.size()

	# Exercise [M] panel location tracking & refresh without crashing
	if main.ui != null and main.ui.map_panel != null:
		main.ui.map_panel.set_player_location(rid, main.player.position)
		main.ui.map_panel.refresh()

	# Dismiss any modal/dialogue spawned by the preset before moving on
	if main.ui != null:
		main.ui.hide_all_overlays()

	_tested_presets += 1
	print("SMOKE_STAGE ok preset=%s region=%s pos=(%.0f,%.0f)" % [
		_current_preset_id, rid, main.player.position.x, main.player.position.y
	])
	return true


func _verify_book2_systems() -> bool:
	_in_book2_verify = true
	GameState.reset_book2_state(true)
	if int(GameState.current_step) != int(GameState.QuestStep.BOOK2_BRABANT_FENS):
		_fail("reset_book2_state(true) did not enter BOOK2_BRABANT_FENS.")
		return false

	# Cycle all 3 [M] views & inspect nodes
	var mp = main.ui.map_panel
	if mp == null:
		_fail("GameUI.map_panel missing.")
		return false
	mp.set_player_location("louvain", Vector2(400, 400))
	for mode_i in range(3):
		mp.set_view_mode(mode_i)
		mp.refresh()
	for node in RealmChartDataScript.REALM_NODES:
		var _nid := str(node.get("id", ""))
		var _disc := RealmChartDataScript.is_node_discovered(node)
	mp.visible = false

	# Verify Mind-Voice telepathy dialogue setup & cleanup
	main.ui.name_panel.visible = false
	main.ui.hide_all_overlays()
	main.ui.show_dialogue([
		{"speaker": GameState.gold_dragon_name, "telepathic": true, "text": "Smoke check telepathy bond."}
	], Callable())
	main.ui.hide_all_overlays()

	# Verify Book II Journal & Bestiary formatters
	var diary := JournalLoreScript.get_diary_summary()
	var bestiary := JournalLoreScript.get_bestiary_bbcode()
	var controls := JournalLoreScript.get_controls_bbcode()
	if diary.is_empty() or bestiary.is_empty() or controls.is_empty():
		_fail("JournalLoreData returned empty output in Book II mode.")
		return false

	# Verify PlayerCombatHelper 3-hit combo, post-dodge counter, and Knot combat resolution
	var combat := PlayerCombatHelperScript.new()
	var hit0: Dictionary = combat.begin_slash()
	combat.step(0.18, false, false)
	var hit1: Dictionary = combat.begin_slash()
	combat.step(0.18, false, false)
	var hit2: Dictionary = combat.begin_slash()
	if int(hit0.get("combo_step", -1)) != 0 or int(hit1.get("combo_step", -1)) != 1 or int(hit2.get("combo_step", -1)) != 2 or int(hit2.get("damage", 0)) < 2:
		_fail("PlayerCombatHelper 3-hit combo sequence failed.")
		return false
	combat.on_dodge_finished()
	var counter_hit: Dictionary = combat.begin_slash()
	if not bool(counter_hit.get("is_counter", false)):
		_fail("PlayerCombatHelper post-dodge counter thrust failed.")
		return false
	var mock_foes := [
		{"pos": Vector2(100, 100), "has_shield": true, "hp": 3, "alive": true},
		{"pos": Vector2(130, 110), "has_shield": false, "hp": 2, "alive": true},
	]
	var bind1_res: Dictionary = PlayerCombatHelperScript.resolve_knot_targets("clove_hitch", Vector2(20, 100), Vector2(102, 100), mock_foes)
	if not bool(bind1_res.get("hit", false)) or not bool(mock_foes[0].get("permanently_bound", false)) or bool(mock_foes[1].get("permanently_bound", false)):
		_fail("PlayerCombatHelper clove_hitch single-target permanent bind failed.")
		return false
	var bind2_res: Dictionary = PlayerCombatHelperScript.resolve_knot_targets("clove_hitch", Vector2(20, 100), Vector2(130, 110), mock_foes)
	if not bool(bind2_res.get("hit", false)) or bool(mock_foes[0].get("permanently_bound", false)) or not bool(mock_foes[1].get("permanently_bound", false)):
		_fail("PlayerCombatHelper clove_hitch rebinding second foe did not release the first.")
		return false
	var yank_res: Dictionary = PlayerCombatHelperScript.resolve_knot_targets("bruges_whipping", Vector2(20, 100), Vector2(105, 100), mock_foes)
	if not bool(yank_res.get("hit", false)) or bool(mock_foes[0].get("has_shield", true)) or int(mock_foes[0].get("hp", 3)) != 2:
		_fail("PlayerCombatHelper bruges_whipping whip damage or shield-yank failed.")
		return false
	var snare_res: Dictionary = PlayerCombatHelperScript.resolve_knot_targets("bowline", Vector2(20, 100), Vector2(115, 105), mock_foes)
	if (snare_res.get("snared", []) as Array).size() < 2:
		_fail("PlayerCombatHelper bowline AoE snare failed.")
		return false
	var zip_res: Dictionary = PlayerCombatHelperScript.resolve_knot_targets("dragon_splice", Vector2(20, 100), Vector2(110, 105), mock_foes)
	if zip_res.get("zipped_target", null) == null:
		_fail("PlayerCombatHelper dragon_splice combat zip failed.")
		return false

	# Verify CityHeatHelper wanted posters, chimes, and smoke pellets
	var heat := CityHeatHelperScript.new()
	heat.reset([{"id": "louvain_1", "pos": Vector2(100, 100)}])
	if not heat.drop_resonance_chime(Vector2(150, 150)):
		_fail("CityHeatHelper failed to drop initial resonance chime.")
		return false
	if heat.get_active_lure_near(Vector2(180, 150)) == Vector2.ZERO:
		_fail("CityHeatHelper did not report active chime lure.")
		return false
	if not heat.trigger_smoke_pellet(Vector2(200, 200)) or not heat.is_point_concealed_by_smoke(Vector2(220, 200)):
		_fail("CityHeatHelper smoke pellet concealment failed.")
		return false
	heat.step(1.0, true)
	if not heat.tear_poster("louvain_1") or GameState.bounty_posters_torn != 1 or heat.get_heat_tier().is_empty():
		_fail("CityHeatHelper poster tear-down or heat tier check failed.")
		return false

	# Verify HatchlingCompanion posture cycling, dragon command, and automatic stuck-time Mind-Voice hint
	if main.companion == null:
		_fail("Main.companion not instantiated.")
		return false
	GameState.active_companion_stage = 2
	GameState.cycle_companion_posture() # assist -> stay
	GameState.cycle_companion_posture() # stay -> sling
	if not main.companion.is_concealed_in_sling():
		_fail("HatchlingCompanion failed to conceal in cloak-sling posture.")
		return false
	main.companion.trigger_command()
	if GameState.companion_posture != "assist":
		_fail("HatchlingCompanion dragon command did not unfold out of sling.")
		return false
	main.companion.set_hint_context("smoke_stuck", ["Those dark scales on the reeds gleam like hammered bronze."], Vector2(300, 300), 8.0)
	for _tick in range(15):
		main.companion.step(1.0)
	if not main.ui.dialogue_active:
		_fail("HatchlingCompanion automatic stuck-time Mind-Voice hint did not fire after stall threshold.")
		return false
	main.companion.clear_hint_context()
	main.ui.hide_all_overlays()

	# Verify CampfirePanel roost opening, rest heal, and closing
	GameState.boy_hp = maxi(1, GameState.boy_max_hp - 2)
	main.ui.open_campfire_roost("brabant_fens", Vector2(240, 240), "Wayside Fen Fire", true)
	if main.ui.campfire_panel == null or not main.ui.campfire_panel.visible:
		_fail("CampfirePanel failed to open.")
		return false
	main.ui.campfire_panel._on_rest_pressed()
	if GameState.boy_hp != GameState.boy_max_hp or GameState.campfire_rests < 1:
		_fail("CampfirePanel rest did not restore health or record rest count.")
		return false
	main.ui.campfire_panel.close_panel()

	# Verify DragonNamePanel naming prompt
	main.ui.open_dragon_name_prompt(Callable())
	if main.ui.dragon_name_panel == null or not main.ui.dragon_name_panel.visible:
		_fail("DragonNamePanel failed to open.")
		return false
	main.ui.dragon_name_panel._name_input.text = "Aurelius"
	main.ui.dragon_name_panel._confirm()
	if GameState.gold_dragon_name != "Aurelius" or main.ui.dragon_name_panel.visible:
		_fail("DragonNamePanel confirmation did not persist gold_dragon_name.")
		return false

	# Verify [F1] CHAPTERS puts Book II before Cutscenes
	var ch_ids: Array = []
	for ch in PlaytestPresetsScript.CHAPTERS:
		ch_ids.append(str(ch.get("id", "")))
	if ch_ids.find("book2") < 0 or ch_ids.find("cutscenes") < 0 or ch_ids.find("book2") > ch_ids.find("cutscenes"):
		_fail("PlaytestPresets.CHAPTERS did not order 'book2' before 'cutscenes'.")
		return false

	# Verify Sanctuary Kestrel escape flows continuously into Brabant night arrival + farewell + camera follow
	main._playtest_jump_to("cutscene_kestrel_escape")
	for _t in range(28):
		main.active_region.step_region(0.25)
		if main.current_region_id == "brabant_fens":
			break
	if main.current_region_id != "brabant_fens" or main.ui.checkpoint_panel.visible:
		_fail("cutscene_kestrel_escape did not transition directly into brabant_fens without an end screen.")
		return false
	var night_tint: Color = main.active_region.get_lighting_tint()
	if night_tint.r > 0.50:
		_fail("BrabantFens arrival did not begin in midnight lighting before hatching.")
		return false
	for _t in range(18):
		main.active_region.step_region(0.25)
		if main.ui.dialogue_active:
			break
	if not main.ui.dialogue_active:
		_fail("BrabantFens arrival did not present Kestrel farewell & explanation dialogue.")
		return false
	for _d in range(6):
		if not main.ui.dialogue_active:
			break
		main.ui.advance_dialogue()
	for _t in range(18):
		main.active_region.step_region(0.25)
		if not bool(main.active_region.get("intro_active")):
			break
	main.active_region.set_player_local_pos(Vector2(620, 700))
	main.active_region.step_region(0.1)
	if main.camera.position.distance_to(main.player.position) > 2.0:
		_fail("BrabantFens camera remained stuck instead of following player.")
		return false

	# Verify hand-drawn animated dramatic hatching cutscene progresses through stages & opens naming modal
	main._playtest_jump_to("book2_egg_hatching")
	if not bool(main.active_region.get("hatch_anim_active")) or main.active_region.hatching_cutscene == null or not main.active_region.hatching_cutscene.active:
		_fail("book2_egg_hatching preset did not launch BrabantHatchingCutscene cleanly.")
		return false
	for _ht in range(60):
		if not bool(main.active_region.get("hatch_anim_active")):
			break
		main.active_region.step_region(0.25)
		main.ui.process_ui(0.25)
	if not GameState.brabant_hatched or bool(main.active_region.get("hatch_anim_active")) or not main.ui.dragon_name_panel.visible:
		_fail("BrabantHatchingCutscene did not finish into dragon_name_panel cleanly.")
		return false
	main.ui.dragon_name_panel._name_input.text = "Aurelius"
	main.ui.dragon_name_panel._confirm()
	main.ui.hide_all_overlays()

	# Verify Milestone 2 Brabant Fens & Louvain Dragon Assist puzzle triggers & camera follow end-to-end
	main._playtest_jump_to("book2_brabant_hatchling")
	if not main.active_region.on_dragon_command(Vector2(1378, 565), Vector2(1378, 554), Vector2.UP, 1) or not GameState.brabant_vent_unlocked or main.active_region.get_last_dragon_command_kind() != "vent_crawl":
		_fail("BrabantFens Hatchling Vent Crawl did not trigger cleanly without fireball.")
		return false
	for _v in range(14):
		main.active_region.step_region(0.25)
	if float(main.active_region.get("gate_open_anim")) <= 0.1:
		_fail("BrabantFens sluice portcullis gate did not animate open after inside lever pull.")
		return false
	if main.active_region.on_dragon_command(Vector2(1078, 840), Vector2(1078, 860), Vector2.DOWN, 1) or main.active_region.get_last_dragon_command_kind() != "dry_cough":
		_fail("Unfed hatchling should only cough dry soot before eating warm ration at camp.")
		return false
	main.ui.hide_all_overlays()
	GameState.hatchling_fed_count = 1
	GameState.dragon_bond = 22
	# Verify live companion eating animation runs & finishes cleanly
	main.active_region.set_player_local_pos(Vector2(930, 700))
	main.player.facing = Vector2.RIGHT
	main.companion.global_position = main.active_region.to_world_2d(Vector2(910, 712))
	main.companion.play_eat_animation(main.active_region.CAMPFIRE_POS)
	for _et in range(18):
		main.companion.step(0.12)
	if bool(main.companion.get("_eat_active")):
		_fail("HatchlingCompanion eating animation did not finish within expected timeline.")
		return false
	# Verify live companion moves to unlit Way-Brazier -> spews embers -> ignites it asynchronously!
	main.active_region.brazier_states[0]["lit"] = false
	var bz0 := Vector2(main.active_region.brazier_states[0]["pos"])
	main.active_region.set_player_local_pos(bz0 + Vector2(0, 48))
	main.player.facing = Vector2.UP
	main.companion.global_position = main.active_region.to_world_2d(bz0 + Vector2(-42, 54))
	main.companion._command_cooldown = 0.0
	main.companion.trigger_command()
	if bool(main.active_region.brazier_states[0].get("lit", false)) or String(main.companion.get("_cmd_phase")) != "approach":
		_fail("HatchlingCompanion [R] did not enter approach-and-spew phase before igniting brazier.")
		return false
	for _kt in range(20):
		main.companion.step(0.06)
	if not bool(main.active_region.brazier_states[0].get("lit", false)) or String(main.companion.get("_cmd_phase")) != "":
		_fail("HatchlingCompanion [R] approach-and-spew did not move to brazier and ignite it cleanly.")
		return false
	if not main.active_region.on_dragon_command(Vector2(1078, 840), Vector2(1078, 860), Vector2.DOWN, 1) or not GameState.brabant_briar_burned or main.active_region.get_last_dragon_command_kind() != "ember_puff":
		_fail("BrabantFens Hatchling Ember Puff did not burn fen briars after feeding.")
		return false
	main._playtest_jump_to("book2_louvain_abbey")
	main.active_region.set_player_local_pos(Vector2(1050, 960))
	main.active_region.step_region(0.1)
	if main.camera.position.distance_to(main.player.position) > 2.0:
		_fail("LouvainCity camera remained stuck instead of following player.")
		return false
	# Verify Master Mason Matthijs Tower-Race sidequest & block-stacking crane minigame
	var lv_map = main.active_region.MapData
	var qh = main.active_region.QuestsHelper
	qh.on_interact_mason(main.active_region)
	main.ui.hide_all_overlays()
	qh.on_interact_mason_stone(main.active_region, lv_map)
	main.ui.hide_all_overlays()
	qh.open_crane_builder(main.active_region)
	if not main.ui.mason_minigame.visible:
		_fail("Louvain Sint-Pieterskerk Crane Minigame did not open after hauling stone.")
		return false
	main.ui.mason_minigame.debug_complete_all_tiers()
	main.ui.hide_all_overlays()
	if not GameState.louvain_mason_done or not GameState.inventory.has("Master Mason's Plumb-Signet"):
		_fail("Louvain Masonry Tower-Race sidequest failed to complete and crown St. Peter's.")
		return false
	for top_x: float in [1256.0, 1340.0, 1410.0, 1480.0, 1560.0]:
		if main.active_region.has_clear_line(Vector2(top_x, 220), Vector2(top_x, 320), main.active_region.static_colliders, 6.0):
			_fail("Louvain Abbey Cloister north perimeter has an open bypass gap at x=%s." % str(top_x))
			return false
	if not main.active_region.on_dragon_command(Vector2(1458, 770), Vector2(1458, 754), Vector2.UP, 1) or not GameState.louvain_vent_opened or main.active_region.get_last_dragon_command_kind() != "vent_crawl":
		_fail("Louvain Abbey Vent Crawl did not trigger cleanly without fireball.")
		return false
	# Verify 3-Floor Abbey Cathedral -> Catacombs -> Hidden Library Dungeon
	main._playtest_jump_to("book2_louvain_catacombs")
	var cat_map = load("res://scripts/regions/LouvainCatacombsMapData.gd")
	for cpos: Vector2 in cat_map.get_nave_candles():
		main.active_region.on_dragon_command(cpos + Vector2(0, 18), cpos, Vector2.UP, 1)
	if not GameState.louvain_brazier_lit:
		_fail("Cathedral Nave 4-candle Ember Puff failed to slide the High Altar.")
		return false
	main.active_region._switch_floor(1, cat_map.CRYPT_ENTRY_SPAWN, Vector2.UP, true)
	var hp_before: int = GameState.boy_hp
	var max_hp_before: int = GameState.boy_max_hp
	var pellets_before: int = GameState.smoke_pellets
	var graves: Array = cat_map.get_graves_data()
	var wrong_grave: Dictionary = graves[0] # r1c1 (cross)
	main.active_region._on_read_tapestry_west()
	main.active_region._on_read_tapestry_north()
	main.active_region._on_inspect_grave(wrong_grave)
	main.ui.dialogue_panel.hide_box()
	main.player.position = Vector2(wrong_grave["pos"]) + Vector2(0, 32)
	main.active_region._attempt_push_grave(wrong_grave)
	var gid_wrong := String(wrong_grave["id"])
	if GameState.boy_hp >= hp_before or not bool(main.active_region.grave_states.get(gid_wrong, false)) or float(main.active_region.under_grave_traps.get(gid_wrong, 0.0)) <= 0.0:
		_fail("Catacombs wrong-grave push failed to slide lid and expose under-grave spike trap.")
		return false
	var lib_grave: Dictionary = {}
	var tres_grave: Dictionary = {}
	for gd: Dictionary in graves:
		if String(gd.get("secret", "")) == "library":
			lib_grave = gd
		elif String(gd.get("secret", "")) == "treasure":
			tres_grave = gd
	# Test actual [F] (rope_action) shove input near the Hidden Library Stag grave (r3c2)
	main.player.position = Vector2(lib_grave["pos"]) + Vector2(0, 32)
	var push_ev := InputEventAction.new()
	push_ev.action = "rope_action"
	push_ev.pressed = true
	if not main.active_region.handle_region_input(push_ev) or not GameState.louvain_crypt_ladder_open:
		_fail("Catacombs [F] shove on Library Stag tomb (r3c2) did not reveal Hidden Library ladder.")
		return false
	# Test second secret grave: Treasure Chalice (r3c4) -> crimson chest -> +1 Max Heart & Reliquary
	main.player.position = Vector2(tres_grave["pos"]) + Vector2(0, 32)
	if not main.active_region.handle_region_input(push_ev) or not GameState.louvain_crypt_treasure_open:
		_fail("Catacombs [F] shove on Treasure Chalice tomb (r3c4) did not reveal secret chest.")
		return false
	main.active_region._on_interact_treasure_chest()
	main.ui.dialogue_panel.hide_box()
	if not GameState.louvain_crypt_treasure_taken or GameState.boy_max_hp != max_hp_before + 1 or GameState.smoke_pellets < pellets_before + 2 or not GameState.inventory.has("Prior's Crimson Reliquary"):
		_fail("Catacombs secret Chalice chest did not award +1 Max Heart, Smoke-Pellets, and Prior's Crimson Reliquary.")
		return false
	main.active_region._switch_floor(2, cat_map.LIBRARY_ENTRY_SPAWN, Vector2.UP, true)
	for lc: Dictionary in cat_map.get_library_lecterns():
		if String(lc["year"]) == "1422" or String(lc["year"]) == "1426":
			main.active_region._on_inspect_lectern(lc)
	if not GameState.louvain_archive_read or not GameState.inventory.has("Abbey Scriptorium Decree"):
		_fail("Hidden Library dated ledgers (1422 + 1426) did not complete Abbey Decree discovery.")
		return false
	# Regression check: exiting Louvain Cathedral Nave via walk-portal must restore overworld camera tracking
	main.active_region._switch_floor(0, cat_map.NAVE_EXIT_RECT.get_center(), Vector2.DOWN, true)
	main.active_region.floor_switch_cd = 0.0
	main.active_region.portal_cooldown = 0.0
	main.ui.hide_all_overlays()
	main._process(0.016)
	if not main.is_in_overworld_mode() or main.isolated_region != null or main.current_region_id != "louvain":
		_fail("Exiting Louvain Cathedral failed to restore overworld mode (rid=%s)." % str(main.current_region_id))
		return false
	if main.hd2d_world_host == null or not bool(main.hd2d_world_host._overworld_visible) or main.camera.limit_right <= 10000:
		_fail("Exiting Louvain Cathedral left HD2DWorldHost hidden or camera bounds clamped.")
		return false
	var cam2d_before_lv: Vector2 = main.camera.position
	var cam3d_before_lv: Vector3 = main.hd2d_world_host._cam_focus
	main.player.position += Vector2(80.0, 40.0)
	for _cf_lv in range(4):
		main._process(0.05)
	if not main.camera.position.is_finite() or main.camera.position.distance_to(cam2d_before_lv) < 20.0:
		_fail("Overworld 2D camera stuck after leaving Louvain Cathedral.")
		return false
	if main.hd2d_world_host.cam_3d != null and (not main.hd2d_world_host._cam_focus.is_finite() or main.hd2d_world_host._cam_focus.distance_to(cam3d_before_lv) < 0.25):
		_fail("Overworld HD-2D camera focus stuck after leaving Louvain Cathedral.")
		return false

	# Regression check: exiting Ghent St. Bavo Cathedral interior must restore overworld camera tracking
	main.load_region("ghent_interiors", {"wing_id": "st_bavo", "entry_kind": "door"})
	main.ui.hide_all_overlays()
	var gh_int_map = load("res://scripts/regions/GhentInteriorsMapData.gd")
	main.player.position = gh_int_map.get_exit_rect("st_bavo").get_center()
	main.active_region._exit_cd = 0.0
	main.active_region.portal_cooldown = 0.0
	main._process(0.016)
	if not main.is_in_overworld_mode() or main.isolated_region != null or main.current_region_id != "ghent_city":
		_fail("Exiting Ghent St. Bavo Cathedral failed to restore overworld mode (rid=%s)." % str(main.current_region_id))
		return false
	if main.hd2d_world_host == null or not bool(main.hd2d_world_host._overworld_visible) or main.camera.limit_right <= 10000:
		_fail("Exiting St. Bavo Cathedral left HD2DWorldHost hidden or camera bounds clamped.")
		return false
	var cam2d_before_gh: Vector2 = main.camera.position
	var cam3d_before_gh: Vector3 = main.hd2d_world_host._cam_focus
	main.player.position += Vector2(80.0, 40.0)
	for _cf_gh in range(4):
		main._process(0.05)
	if not main.camera.position.is_finite() or main.camera.position.distance_to(cam2d_before_gh) < 20.0:
		_fail("Overworld 2D camera stuck after leaving St. Bavo Cathedral.")
		return false
	if main.hd2d_world_host.cam_3d != null and (not main.hd2d_world_host._cam_focus.is_finite() or main.hd2d_world_host._cam_focus.distance_to(cam3d_before_gh) < 0.25):
		_fail("Overworld HD-2D camera focus stuck after leaving St. Bavo Cathedral.")
		return false

	main._playtest_jump_to("book2_louvain_abbey")
	GameState.louvain_vent_opened = true
	# Verify segment-based rope ensnaring & checkpoint Retry restoring gate/state
	main.active_region._spawn_abbey_breakout()
	main.active_region.set_player_local_pos(Vector2(1276, 860))
	main.active_region.on_rope_cast_hit(Vector2(1276, 700), "bowline")
	if float(main.active_region.breakout_enemies[0].get("snared_t", 0.0)) <= 0.0:
		_fail("Louvain Bowline rope cast did not snare enemy along cast segment.")
		return false
	main.active_region._restore_checkpoint()
	if GameState.louvain_vent_opened or float(main.active_region.get("abbey_gate_open_anim")) > 0.01:
		_fail("Louvain checkpoint restore did not reset Abbey gate/flags cleanly.")
		return false
	main.ui.show_dialogue([{"speaker": "Test", "text": "Line one wraps onto line two and wraps onto line three and continues onto a long fourth line so the portrait box must expand vertically without clipping."}])
	if (main.ui.dialogue_panel.offset_bottom - main.ui.dialogue_panel.offset_top) <= 155.0:
		_fail("DialogueBox failed to auto-expand height for long wrapped lines.")
		return false
	main.ui.hide_all_overlays()

	# Verify Milestone 3: Old Heverlee Woods, Golden Dragon Shrine, Kestrel Dispatch & Anna Ch. 1 Raid
	main._playtest_jump_to("book2_old_heverlee")
	var hev_map = load("res://scripts/regions/OldHeverleeMapData.gd")
	main.active_region._on_inspect_ambush()
	main.ui.hide_all_overlays()
	main.active_region._on_read_cipher()
	main.ui.hide_all_overlays()
	main.active_region.set_player_local_pos(hev_map.ROPE_POST_N + Vector2(0, -18))
	main.active_region.on_rope_cast_hit(hev_map.ROPE_POST_S, "bowline")
	for _wd in range(14):
		if not main.player.winch_dash_active:
			break
		main.player._physics_process(0.1)
	if main.active_region.get_player_local_pos().y < hev_map.ROPE_POST_S.y or not GameState.heverlee_ambush_inspected or not GameState.inventory.has("Inquisitor Field Cipher"):
		_fail("OldHeverlee Woods ambush forensics, cipher, or creek rope grapple failed.")
		return false
	if not main.active_region.on_dragon_command(hev_map.BRIAR_POS + Vector2(0, 26), hev_map.BRIAR_POS, Vector2.UP, 1) or not GameState.heverlee_briar_burned:
		_fail("OldHeverlee Ember Puff did not burn dry shrine brambles.")
		return false

	main._playtest_jump_to("book2_old_heverlee_shrine")
	var shr_map = load("res://scripts/regions/OldHeverleeShrineMapData.gd")
	main.active_region._on_inspect_relief()
	main.ui.hide_all_overlays()
	main.active_region._on_read_scout_note()
	main.ui.hide_all_overlays()
	main.active_region._attempt_slide_boulder(Vector2.RIGHT)
	main.active_region._on_pull_reset_lever()
	if main.active_region.boulder_pos.distance_to(shr_map.BOULDER_START_POS) > 2.0:
		_fail("Golden Shrine counterweight reset lever failed to return boulder.")
		return false
	for _s in range(4):
		main.active_region._attempt_slide_boulder(Vector2.RIGHT)
	if not main.active_region.plate_pressed:
		_fail("Golden Shrine keystone boulder failed to lock Bronze Weight Plate.")
		return false
	if not main.active_region.on_dragon_command(shr_map.SERPENT_VENT_POS + Vector2(0, 20), shr_map.SERPENT_VENT_POS, Vector2.UP, 1) or not GameState.shrine_gate1_open:
		_fail("Golden Shrine Hatchling Serpent Vent crawl did not unseal Gate 1.")
		return false
	main.active_region.on_dragon_command(shr_map.SCONCE_W_POS + Vector2(0, 20), shr_map.SCONCE_W_POS, Vector2.UP, 1)
	main.player.position = shr_map.CHASM_POST_W + Vector2(-18, 0)
	main.active_region.on_rope_cast_hit(shr_map.CHASM_POST_E, "bowline")
	for _wd2 in range(14):
		if not main.player.winch_dash_active:
			break
		main.player._physics_process(0.1)
	main.active_region._on_pull_spike_lever()
	if not GameState.shrine_spikes_disabled:
		_fail("Golden Shrine bronze spike lever failed to disarm Room 2 floor spikes.")
		return false
	main.active_region._on_open_secret_chest()
	main.ui.hide_all_overlays()
	if not GameState.shrine_secret_chest_open or not GameState.inventory.has("Golden Scale Medallion"):
		_fail("Golden Shrine secret reliquary chest did not award Golden Scale Medallion.")
		return false
	main.active_region.on_dragon_command(shr_map.SCONCE_E_POS + Vector2(0, 20), shr_map.SCONCE_E_POS, Vector2.UP, 1)
	if not GameState.shrine_gate2_open:
		_fail("Golden Shrine Twin Braziers + Chasm Rope anchor did not open Gate 2.")
		return false
	main.active_region._on_read_vow_tablet()
	main.ui.hide_all_overlays()
	main.active_region._on_claim_relic_key()
	main.ui.hide_all_overlays()
	if not GameState.boy_heverlee_relic_found or not GameState.inventory.has("Old Heverlee Shrine Key"):
		_fail("Golden Shrine Relic Key claim did not update state and inventory.")
		return false

	main._playtest_jump_to("book2_anna_sanctuary")
	main.ui.hide_all_overlays()
	main.active_region._choose_deception("ostend")
	main.ui.hide_all_overlays()
	main.active_region._on_pack_satchel()
	main.ui.hide_all_overlays()
	if GameState.active_perspective != "anna" or not GameState.anna_ch1_council_done or not GameState.inventory.has("Anna's Hesbaye Supply Satchel"):
		_fail("Anna Ch. 1 Sanctuary Council bluff or Hesbaye satchel packing failed.")
		return false

	main._playtest_jump_to("book2_anna_barge_raid")
	main.ui.hide_all_overlays()
	for bg: Dictionary in main.active_region.barges:
		bg["hp"] = 0
		bg["alive"] = false
	main.active_region._check_raid_victory()
	main.ui.hide_all_overlays()
	if not GameState.anna_ch1_raid_done or not GameState.anna_sortie1_done or not GameState.kestrel_courier_ch1_delivered:
		_fail("Anna Ch. 1 Virelai River Blood-Barge Raid did not complete victory state.")
		return false

	# Verify DialogueOverrides & CustomDungeonRegion puzzle chain (Meuse Reliquary Vault)
	var ov_script = load("res://scripts/data/DialogueOverrides.gd")
	var ov_res: Dictionary = ov_script.apply_line_override({"speaker": "%DRAGON%", "text": "Hello %PLAYER%"})
	if String(ov_res.get("text", "")) != ("Hello " + GameState.player_name):
		_fail("DialogueOverrides failed to substitute %PLAYER% / %DRAGON% tokens.")
		return false
	main._playtest_jump_to("book2_custom_dungeon")
	main.ui.hide_all_overlays()
	var boulder_node: Dictionary = main.active_region._find_node("boulder_1")
	for _bs in range(4):
		main.active_region._slide_boulder(boulder_node, Vector2.RIGHT)
	if not bool(main.active_region.node_states.get("plate_1", false)):
		_fail("CustomDungeonRegion boulder did not trigger weight plate.")
		return false
	var vent_pos: Vector2 = main.active_region.get_node_pos(main.active_region._find_node("vent_1"))
	if not main.active_region.on_dragon_command(vent_pos + Vector2(0, 20), vent_pos, Vector2.UP, 1) or not bool(main.active_region.node_states.get("gate_1", false)):
		_fail("CustomDungeonRegion serpent vent did not open Gate 1.")
		return false
	var bw_pos: Vector2 = main.active_region.get_node_pos(main.active_region._find_node("brazier_w"))
	var be_pos: Vector2 = main.active_region.get_node_pos(main.active_region._find_node("brazier_e"))
	main.active_region.on_dragon_command(bw_pos + Vector2(0, 20), bw_pos, Vector2.UP, 1)
	main.active_region.on_dragon_command(be_pos + Vector2(0, 20), be_pos, Vector2.UP, 1)
	if not bool(main.active_region.node_states.get("gate_2", false)):
		_fail("CustomDungeonRegion twin ember braziers did not open Gate 2.")
		return false
	main.active_region._push_sarcophagus(main.active_region._find_node("tomb_secret"))
	main.active_region._on_claim_treasure(main.active_region._find_node("chest_1"))
	main.ui.hide_all_overlays()
	if not GameState.inventory.has("Meuse Reliquary Seal"):
		_fail("CustomDungeonRegion secret tomb + reliquary chest did not award reward item.")
		return false

	# Verify TitleScreenPanel, PauseMenuPanel, SettingsPanel, AudioServer buses & hints/controls wiring
	if AudioServer.get_bus_index("Ambience") < 0 or AudioServer.get_bus_index("SFX") < 0 or AudioServer.get_bus_index("Voices") < 0:
		_fail("SoundManager did not initialize Ambience/SFX/Voices audio buses.")
		return false
	main.ui.show_title_screen(false)
	if not main.ui.is_title_visible() or main.ui.title_panel.is_name_entry_visible():
		_fail("TitleScreenPanel failed to open in main menu view.")
		return false
	main.ui.title_panel.show_name_entry()
	if not main.ui.title_panel.is_name_entry_visible():
		_fail("TitleScreenPanel failed to switch to Boy name entry view.")
		return false
	main.ui.hide_all_overlays()
	main.ui.toggle_pause_menu("Port of Bruges")
	if main.ui.pause_panel == null or not main.ui.pause_panel.visible:
		_fail("PauseMenuPanel failed to open.")
		return false
	main.ui.open_settings(2)
	if main.ui.settings_panel == null or not main.ui.settings_panel.visible:
		_fail("SettingsPanel failed to open on Controls tab.")
		return false
	var prev_hints := GameState.hints_enabled
	var prev_speed := GameState.dialogue_speed_mode
	GameState.hints_enabled = false
	GameState.dialogue_speed_mode = "fast"
	if GameState.get_dialogue_speed_cps() <= 80.0:
		_fail("Fast dialogue speed multiplier did not update CPS.")
		return false
	main.ui.close_settings()
	main.ui.hide_all_overlays()
	GameState.hints_enabled = prev_hints
	GameState.dialogue_speed_mode = prev_speed
	if not _verify_phase1_sandbox_systems():
		return false
	if not _verify_phase2_burnout_and_snap():
		return false
	if not SmokeRageChecksScript.verify(main, Callable(self, "_fail")):
		return false
	if not SmokePhase3ChecksScript.verify(main, Callable(self, "_fail")):
		return false
	if not SmokePhase5ChecksScript.verify(main, Callable(self, "_fail")):
		return false
	if not SmokeGhentChecksScript.verify(main, Callable(self, "_fail")):
		return false
	if not SmokeOpenWorldChecksScript.verify(main, Callable(self, "_fail")):
		return false
	return true


func _verify_phase2_burnout_and_snap() -> bool:
	# 1. DialogueBox interactive choices + burnout counter + inline reply insertion
	GameState.boy_burnout = 0
	var bdata := load("res://scripts/data/BurnoutDialogueData.gd")
	main.ui.show_dialogue([
		{"speaker": "Quartermaster Vos", "text": "Three coppers.", "choices": bdata.get_port_vos_choices()}
	])
	main.ui.dialogue_panel.advance() # Reveal full line and populate choices
	if not main.ui.has_dialogue_choices():
		_fail("DialogueBox failed to expose interactive burnout choices.")
		return false
	if not main.ui.select_dialogue_choice(1) or GameState.boy_burnout != 15 or not main.ui.dialogue_active:
		_fail("DialogueBox choice selection did not increment boy_burnout or queue inline reply.")
		return false
	main.ui.hide_all_overlays()

	# 2. Post-Leuven Snap preset sets flip state & opens world travel
	main._playtest_jump_to("book2_post_leuven_snap")
	if not GameState.post_leuven_flipped or not GameState.brabant_farm_claimed or not GameState.free_travel_unlocked or GameState.active_perspective != "boy":
		_fail("book2_post_leuven_snap did not activate post-Leuven flip flags.")
		return false
	main.ui.hide_all_overlays()

	# 3. Old Heverlee Kestrel handoff stays in Boy perspective (playable Anna retired)
	main._playtest_jump_to("book2_old_heverlee")
	main.ui.hide_all_overlays()
	GameState.boy_heverlee_relic_found = true
	main.active_region._on_handoff_kestrel()
	if GameState.active_perspective != "boy" or not GameState.heverlee_kestrel_sent or not GameState.post_leuven_flipped:
		_fail("OldHeverlee Kestrel handoff unexpectedly switched to Anna or failed flip state.")
		return false
	main.ui.hide_all_overlays()

	# 4. Brabant Farmstead Mail, Travel Post, Post-Louvain Continuity & [M] Realm Charter fast travel
	main._playtest_jump_to("book2_brabant_farmstead")
	main.ui.hide_all_overlays()
	if int(GameState.current_step) < int(GameState.QuestStep.BOOK2_OLD_HEVERLEE):
		_fail("book2_brabant_farmstead rewound current_step before BOOK2_OLD_HEVERLEE (got %d)." % int(GameState.current_step))
		return false
	if not GameState.brabant_hatched or not GameState.brabant_feed_intro_done or not GameState.brabant_sling_practiced or not GameState.brabant_vent_unlocked or not GameState.brabant_briar_burned:
		_fail("book2_brabant_farmstead left pre-Louvain Brabant flags incomplete.")
		return false
	if GameState.hatchling_fed_count < 1 or not GameState.louvain_vent_opened or not GameState.louvain_archive_read or not GameState.louvain_breakout_won:
		_fail("book2_brabant_farmstead missing Louvain completion flags or hatchling feed count.")
		return false
	if not main.active_region.is_portal_unlocked("brabant_to_louvain"):
		_fail("book2_brabant_farmstead did not keep brabant_to_louvain portal unlocked.")
		return false
	if PlaytestPresetsScript.get_active_preset_id() != "book2_brabant_farmstead":
		_fail("PlaytestPresets.get_active_preset_id() did not return book2_brabant_farmstead after flip.")
		return false
	if not main.active_region.is_interactable_active("bf_kestrel_mail") or not main.active_region.is_interactable_active("bf_farm_sign"):
		_fail("Brabant Farmstead mail perch or travel post not active after flip.")
		return false
	# 4b. Milestone F1 Farmstead Crop Plots, Dragon Char-Fertilization & Seed/Harvest Ledger
	var farm_reg = main.active_region
	if GameState.farm_plots.size() != 8 or int(GameState.farm_seeds.get("turnip", 0)) < 1:
		_fail("Milestone F1 farm plots or starter turnip seeds did not initialize.")
		return false
	if not farm_reg.is_interactable_active("bf_seed_shed") or not farm_reg.is_interactable_active("farm_plot_0"):
		_fail("Milestone F1 seed shed or crop plot interactables not active.")
		return false
	var FarmMgrScript = load("res://scripts/systems/FarmHomesteadManager.gd")
	if FarmMgrScript.get_unlocked_plot_count() != 4:
		_fail("Milestone F1 expected 4 unlocked starter beds, got %d." % FarmMgrScript.get_unlocked_plot_count())
		return false
	farm_reg.farm_mgr.step(farm_reg, 65.0)
	var harv_res: Dictionary = farm_reg.farm_mgr.interact_plot(farm_reg, 0)
	if not bool(harv_res.get("ok", false)) or int(GameState.farm_harvest.get("turnip", 0)) < 2 or str(GameState.farm_plots[0]["state"]) != "tilled":
		_fail("Milestone F1 ripe Plot 0 harvest failed.")
		return false
	var till_res: Dictionary = farm_reg.farm_mgr.interact_plot(farm_reg, 3)
	var plant_res: Dictionary = farm_reg.farm_mgr.interact_plot(farm_reg, 3)
	if not bool(till_res.get("ok", false)) or not bool(plant_res.get("ok", false)) or str(GameState.farm_plots[3]["state"]) != "planted":
		_fail("Milestone F1 till & plant sequence on Plot 3 failed.")
		return false
	var p1_pos := Vector2(GameState.farm_plots[1]["pos"])
	if not farm_reg.on_dragon_command(p1_pos + Vector2(0, 28), p1_pos, Vector2.UP, 1):
		_fail("Milestone F1 dragon [R] ember command failed on crow-infested Plot 1.")
		return false
	if GameState.farm_crows_roasted < 1 or not bool(GameState.farm_plots[1]["charred"]) or bool(GameState.farm_plots[1]["has_crow"]):
		_fail("Milestone F1 dragon ember did not roast crow and char Plot 1.")
		return false
	farm_reg.farm_mgr.advance_growth_on_rest(farm_reg, 120.0)
	if str(GameState.farm_plots[1]["state"]) != "ripe":
		_fail("Milestone F1 charred Plot 1 did not ripen cleanly on 2x speed tick (state=%s growth=%.2f)." % [str(GameState.farm_plots[1]["state"]), float(GameState.farm_plots[1]["growth"])])
		return false
	if not FarmMgrScript.unlock_next_plot() or FarmMgrScript.get_unlocked_plot_count() != 5:
		_fail("Milestone F1 clearing 5th fen bed failed.")
		return false
	main.ui.open_farm_ledger(0)
	if main.ui.farm_panel == null or not main.ui.farm_panel.visible:
		_fail("Milestone F1 FarmBuildPanel Tab 0 failed to open.")
		return false
	main.ui.open_farm_ledger(1)
	if main.ui.farm_panel == null or not main.ui.farm_panel.visible:
		_fail("Milestone F1 FarmBuildPanel Tab 1 failed to open.")
		return false
	var coins_before := GameState.player_coins
	var sold_val: int = FarmMgrScript.sell_all_harvest()
	if sold_val <= 0 or GameState.player_coins <= coins_before or not FarmMgrScript.buy_seed("barley", 1):
		_fail("Milestone F1 harvest sale or seed purchase failed.")
		return false
	main.ui.farm_panel.close_panel()

	main.active_region._on_read_kestrel_mail()
	if GameState.anna_dispatches_read < 1:
		_fail("Brabant Farmstead Kestrel mail did not increment anna_dispatches_read.")
		return false
	main.ui.hide_all_overlays()
	var mp = main.ui.map_panel
	mp.set_view_mode(2)
	mp.selected_node_id = "louvain"
	mp.refresh()
	if not mp.travel_btn.visible:
		_fail("ForestMapPanel fast travel button not visible on discovered province after flip.")
		return false
	mp.visible = false
	main._on_fast_travel_requested("bruges_city")
	main.ui.hide_all_overlays()
	if not GameState.post_leuven_flipped or int(GameState.current_step) < int(GameState.QuestStep.BOOK2_OLD_HEVERLEE):
		_fail("Fast-traveling to bruges_city post-flip rewound current_step or cleared post_leuven_flipped.")
		return false

	# Milestone F2: Livestock pens, produce, hoard mound, [Z] size-shifting, and cattle airlift
	main._playtest_jump_to("book2_farm_f2_livestock_hoard")
	if GameState.farm_livestock.size() < 5 or GameState.max_companion_stage < 2 or GameState.active_companion_stage != 2:
		_fail("Milestone F2 preset did not initialize livestock or Stage 2 companion.")
		return false
	if GameState.cycle_companion_stage() != 1 or GameState.active_companion_stage != 1:
		_fail("Milestone F2 [Z] size-shift failed to cycle Stage 2 -> Stage 1.")
		return false
	if GameState.cycle_companion_stage() != 2 or GameState.active_companion_stage != 2:
		_fail("Milestone F2 [Z] size-shift failed to restore Stage 1 -> Stage 2.")
		return false
	GameState.set_companion_posture("sling")
	if GameState.active_companion_stage != 1:
		_fail("Milestone F2 sling posture did not auto-compress Stage 2 dragon to Stage 1.")
		return false
	GameState.set_companion_posture("assist")
	if GameState.active_companion_stage != 2:
		_fail("Milestone F2 unfolding from sling did not restore Stage 2.")
		return false
	var LivestockHelperScript = load("res://scripts/systems/FarmLivestockHoardHelper.gd")
	if not LivestockHelperScript.buy_livestock("sheep"):
		_fail("Milestone F2 buy_livestock('sheep') failed.")
		return false
	var f2_reg = main.active_region
	f2_reg.livestock_mgr.advance_on_rest(420.0)
	if LivestockHelperScript.sell_all_produce() <= 0:
		_fail("Milestone F2 produce tick or sell_all_produce failed.")
		return false
	var hoard_before := int(GameState.farm_hoard_value)
	var goblet_found := false
	for p in f2_reg.sandbox_physics.props:
		if str(p.get("name", "")) == "Tarnished Abbey Goblet":
			p["pos"] = Vector2(1196, 512)
			goblet_found = true
			break
	if not goblet_found:
		_fail("Milestone F2 Tarnished Abbey Goblet prop missing in brabant_fens.")
		return false
	f2_reg.livestock_mgr.step(f2_reg, 0.1)
	if int(GameState.farm_hoard_value) <= hoard_before:
		_fail("Milestone F2 Hoard Alcove did not absorb dropped shiny goblet.")
		return false
	main._playtest_jump_to("book2_farm_f2_livestock_hoard")
	main._on_fast_travel_requested("louvain")
	main.ui.hide_all_overlays()
	var cows_before := 0
	for a in GameState.farm_livestock:
		if str(a.get("kind", "")) == "cow":
			cows_before += 1
	main.active_region.sandbox_physics.on_dragon_command(main.active_region, "resonance_lunge", Vector2(390, 960), Vector2(390, 960), 2)
	var cows_after := 0
	for a in GameState.farm_livestock:
		if str(a.get("kind", "")) == "cow":
			cows_after += 1
	if cows_after <= cows_before:
		_fail("Milestone F2 Stage 2+ Louvain cattle airlift did not deliver cow to Brabant.")
		return false
	return true


func _verify_phase1_sandbox_systems() -> bool:
	main._playtest_jump_to("book2_sandbox_playground")
	main.ui.hide_all_overlays()
	var reg = main.active_region
	if reg == null or reg.get("sandbox_physics") == null or reg.get("organic_crime") == null:
		_fail("Phase 1 sandbox helpers missing on active_region.")
		return false
	var sb = reg.sandbox_physics
	var oc = reg.organic_crime

	# 1. HUD heat bar must stay hidden (zero star/bell meter)
	if main.ui.hud_overlay._heat_row.visible:
		_fail("HudOverlay _heat_row should stay hidden under organic crime model.")
		return false

	# 2. Universal Grab & Parabolic Throw [E]
	var plocal: Vector2 = reg.get_player_local_pos()
	var crate: Dictionary = sb.spawn_prop({"id": "test_crate", "kind": "crate", "name": "Test Crate", "pos": plocal + Vector2(20, 0), "weight": 1.2, "flammable": true})
	if not sb.grab_prop(reg, "test_crate") or not sb.is_player_carrying_prop():
		_fail("SandboxPhysicsHelper failed to grab prop.")
		return false
	if not sb.throw_carried_prop(reg, Vector2.RIGHT) or sb.is_player_carrying_prop():
		_fail("SandboxPhysicsHelper failed to throw carried prop.")
		return false
	for _i in range(8):
		sb.step(0.05, reg)
	if Vector2(crate["pos"]).x <= plocal.x + 25.0:
		_fail("Thrown prop did not travel along throw trajectory.")
		return false

	# 3. Universal 2-Point Rope Tethering & Tripwire Clothesline [F]
	var anc_a: Dictionary = sb.spawn_prop({"id": "post_a", "kind": "crate", "pos": Vector2(1000, 900), "weight": 2.0})
	var anc_b: Dictionary = sb.spawn_prop({"id": "post_b", "kind": "crate", "pos": Vector2(1070, 900), "weight": 2.0})
	sb.on_rope_cast_hit(reg, Vector2(1000, 900), "clove_hitch")
	sb.on_rope_cast_hit(reg, Vector2(1070, 900), "clove_hitch")
	if sb.tethers.is_empty() or not bool(sb.tethers[-1].get("is_tripwire", false)):
		_fail("Two-point rope cast did not establish a tripwire tether.")
		return false
	var chaser: Dictionary = oc.register_agent({"id": "test_chaser", "faction": "watch", "courage": 0.8, "pos": Vector2(1035, 900), "state": "pursue_player"})
	sb.step(0.02, reg)
	if float(chaser["stun_t"]) <= 0.0:
		_fail("Tripwire clothesline did not stun pursuing guard.")
		return false

	# 4. Systemic Fire, Spread & Powder Keg Detonation [R]
	var hay: Dictionary = sb.spawn_prop({"id": "test_hay", "kind": "hay_bale", "pos": Vector2(1200, 900), "flammable": true})
	var keg: Dictionary = sb.spawn_prop({"id": "test_keg", "kind": "powder_keg", "pos": Vector2(1224, 900), "flammable": true, "explosive": true})
	var victim_burn: Dictionary = oc.register_agent({"id": "test_burn_ag", "faction": "civilian", "pos": Vector2(1216, 916)})
	sb.ignite_at(reg, Vector2(1200, 900), 22.0)
	for _ft in range(28):
		sb.step(0.05, reg)
	if float(hay["burning_t"]) <= 0.0 or not bool(keg["detonated"]) or str(victim_burn["state"]) != "burning_panic":
		_fail("Systemic fire spread, keg detonation, or burning panic failed.")
		return false

	# 5. Organic Witness, Bribe, Dragon Hesitation & Faction Infighting
	var unseen_cnt: int = oc.report_crime(reg, "theft", Vector2(1800, 1800), "", 20.0)
	if unseen_cnt != 0:
		_fail("Unseen crime triggered phantom witnesses.")
		return false
	var merch: Dictionary = oc.register_agent({"id": "test_merch", "faction": "merchant", "courage": 0.7, "pos": Vector2(1020, 960)})
	var civ: Dictionary = oc.register_agent({"id": "test_civ", "faction": "civilian", "courage": 0.2, "pos": Vector2(1040, 960)})
	var lone_g: Dictionary = oc.register_agent({"id": "test_lone_guard", "faction": "watch", "courage": 0.4, "pos": Vector2(1500, 1500)})
	oc.report_crime(reg, "theft", Vector2(1030, 960), "test_merch", 25.0)
	if str(merch["state"]) != "brawl_player" or GameState.get_npc_grudge("test_merch") <= 0.0:
		_fail("Merchant witness did not brawl and record personal grudge.")
		return false
	if str(civ["state"]) != "flee_to_guard":
		_fail("Cowardly witness did not flee toward guard.")
		return false
	if not oc.bribe_or_intimidate_witness(reg, "test_civ") or str(civ["state"]) != "normal":
		_fail("Witness bribe/intimidation failed to silence fleeing witness.")
		return false
	oc.report_crime(reg, "dragon_menace", Vector2(1510, 1500), "", 35.0)
	if str(lone_g["state"]) != "hesitate_dragon":
		_fail("Lone underpaid watchman did not hesitate when facing dragon menace.")
		return false
	if not oc.trigger_faction_hit(reg, "watch", "merchant", Vector2(1020, 960)) or str(merch["state"]) != "fight_faction":
		_fail("Faction infighting failed to trigger street brawl.")
		return false
	return true


func _verify_all_regions_covered() -> bool:
	for req_id in EXPECTED_BOOK1_REGIONS + EXPECTED_BOOK2_M2_REGIONS:
		if not _visited_regions.has(req_id):
			_fail("Expected region '%s' was never loaded by PlaytestPresets." % req_id)
			return false
	return true


func _fail(msg: String) -> void:
	push_error("SMOKE_FAIL: " + msg)
	print("SMOKE_FAIL: " + msg)
	active = false
	if main != null and main.get_tree() != null:
		main.get_tree().quit(1)
