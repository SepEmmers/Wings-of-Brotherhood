extends Node

## Automated Headless Systemic Freedom Verification Suite (GTA6 / RDR2 / TOTK Engine)
## Runs inside Godot 4.3 headless via `-- --verify-systemic` against BrabantFensRegion3D.

const BrabantRegionScript := preload("res://scripts/world3d/BrabantFensRegion3D.gd")
const PushDoorScript := preload("res://scripts/world3d/PushDoor3D.gd")

var _failures: Array[String] = []
var _passes: int = 0
var _main_dir = null


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  [PASS] %s" % label)
	else:
		_failures.append(label)
		printerr("  [FAIL] %s" % label)


func start(main_dir) -> void:
	_main_dir = main_dir
	call_deferred("_run_suite")


func _run_suite() -> void:
	print("=== SYSTEMIC FREEDOM VERIFICATION SUITE ===")
	var gs = GameState
	var region := BrabantRegionScript.new()
	add_child(region)
	region.enter_region(null, {"spawn_id": "default"})
	await get_tree().process_frame
	await get_tree().process_frame

	var pack = region.systemic_pack
	_assert(pack != null and pack.bus != null, "SystemicRegionPack3D & SystemicWorldBus3D attached")
	var bus = pack.bus
	var sp = region.sandbox_physics
	var chem = sp.chemistry
	var cm = region.crime_mgr
	var toys = pack.toys
	var partner = pack.partner
	var crew = pack.cleanup_crew
	var player = region.player
	var dragon = region.dragon

	# 1. IRL Oil-Fire Boilover + Oil-Only Slipping + Normal Fire Water Dousing
	var oil_pos := Vector3(24.0, float(bus.sample_ground_y(24.0, 12.0)), 12.0)
	var puddle: Dictionary = chem.spawn_oil_puddle(oil_pos, 2.2)
	_assert(not puddle.is_empty(), "Oil puddle spawned on ground")
	_assert(bool(chem.check_oil_slip(oil_pos, 3.5)), "NPCs slip on OIL puddle")
	chem.ignite_oil_puddle(puddle)
	var boil_res: Dictionary = chem.splash_water(oil_pos, 2.5)
	_assert(int(boil_res.get("boilovers", 0)) >= 1 and bool(bus.has_recent_event("OIL_BOILOVER", 5.0)), "Water on oil fire triggers IRL boilover explosion")

	var water_only_pos := Vector3(32.0, float(bus.sample_ground_y(32.0, 20.0)), 20.0)
	sp.ignite_sphere(water_only_pos, 1.0, 1)
	var douse_res: Dictionary = chem.splash_water(water_only_pos, 2.5)
	_assert(int(douse_res.get("doused", 0)) >= 1 and int(douse_res.get("boilovers", 0)) == 0, "Water cleanly douses normal fire without boilover")
	_assert(not bool(chem.check_oil_slip(water_only_pos, 4.0)), "NPCs do NOT slip on plain water puddle")

	# 2. Wind Gust fans fires & propels untied river boat
	var boat_rec: Dictionary = bus.boats[0]
	boat_rec["moored"] = false
	var boat_pos: Vector3 = (boat_rec["node"] as Node3D).global_position
	var gust_res: Dictionary = chem.apply_wind_gust(boat_pos, Vector3(1.0, 0.0, 0.0), 10.0, 14.0)
	_assert(int(gust_res.get("pushed_boats", 0)) >= 1, "Wing-Gust wind propels untied river boat")

	# 3. Alley Tripwire + Cuttable Alarm Bell Rope + In-Universe Carpenter Repair
	var gy_tw: float = float(bus.sample_ground_y(20.0, 10.0))
	sp.create_tether(
		{"node": null, "pos": Vector3(19.0, gy_tw + 0.45, 10.0), "local_offset": Vector3.ZERO},
		{"node": null, "pos": Vector3(23.0, gy_tw + 0.45, 10.0), "local_offset": Vector3.ZERO},
		3.8
	)
	_assert(bus.active_tripwires.size() >= 1, "Shin-height static rope registered as alley tripwire")
	var bell_pos: Vector3 = cm._alarm_bells[0]["pos"]
	var cut_res: Dictionary = sp.try_cut_rope_near(bell_pos, 2.5)
	_assert(bool(cut_res.get("bell_rope", false)) and not cm.is_alarm_bell_intact(bell_pos), "Knife cut disables alarm bell rope")
	_assert(cm.ring_alarm_bell(bell_pos, region.npcs) == 0, "Disabled alarm bell cannot be rung")
	crew.step_cleanup(0.1, true)
	crew.step_cleanup(0.1, true)
	crew.step_cleanup(0.1, true)
	_assert(cm.is_alarm_bell_intact(bell_pos), "In-universe Town Carpenter re-strung the cut alarm bell rope")

	# 4. Zero-Omniscience Witness Chain & Dragon Roar Interception
	gs.city_heat = 0.0
	var civ = null
	for n in region.npcs:
		if not n.is_watchman and not n.story_protected:
			civ = n
			break
	_assert(civ != null, "Found non-story civilian for witness chain test")
	civ.witness_crime(civ.global_position, "theft", 0.8)
	_assert(gs.city_heat == 0.0 and not civ.pending_crime_report.is_empty(), "Zero-omniscience: witnessed crime does NOT raise city_heat before witness reaches Watch/bell")
	dragon.set_stage(2)
	dragon.global_position = civ.global_position + Vector3(2.0, 0.0, 0.0)
	var scared: int = int(dragon.trigger_roar_intimidate())
	_assert(scared >= 1 and civ.pending_crime_report.is_empty() and gs.city_heat == 0.0, "Stage 2 Dragon Roar intimidates witness and cancels crime report")

	# 5. GTA/RDR2 Story-Essential NPC: direct attack blocked, indirect kill triggers failstate!
	var bailiff = region.bailiff_npc
	_assert(bailiff != null and bailiff.story_protected, "Bailiff Vermeer marked story_protected")
	var killed_story_flag := {"fired": false, "name": ""}
	bus.story_npc_killed.connect(func(nm, _c): killed_story_flag["fired"] = true; killed_story_flag["name"] = nm)
	player.global_position = bailiff.global_position - Vector3(0.0, 0.0, 1.4)
	player.visual_root.rotation.y = 0.0
	var atk_res: Dictionary = player.combat_helper.trigger_attack(player, region.npcs, sp)
	_assert(bool(atk_res.get("blocked_story_npc", false)) and bailiff.hp == bailiff.max_hp, "Direct attack on story-essential NPC is blocked (GTA/RDR2 rule)")
	bailiff.apply_indirect_damage(99.0, "oil_boilover")
	_assert(bool(killed_story_flag["fired"]), "Indirect systemic damage kills story-essential NPC and triggers GTA/RDR2 failstate")
	bailiff.reset_to_patrol()

	# 6. Full-Confiscation Watch Lockup Cell + Stage-1 Dragon Key Escape + Evidence Recovery
	gs.player_coins = 45
	gs.inventory.clear()
	gs.add_item("Golden Goblet")
	gs.add_item("Smuggled Salt")
	gs.confiscated_loot.clear()
	gs.confiscated_coins = 0
	var conf: Dictionary = pack.handle_watch_capture()
	_assert(gs.is_imprisoned and gs.player_coins == 0 and gs.inventory.is_empty() and int(conf.get("coins", 0)) == 45 and int(conf.get("items", 0)) == 2, "Watch Lockup confiscates 100% of coins & goods into Evidence Chest")
	dragon.set_stage(1)
	var tac: String = dragon.trigger_tactical_command()
	_assert(tac == "lockup_key" and not gs.is_imprisoned, "Stage-1 Dragon crawls through bars to fetch cell key and unlock Lockup Cell")
	var rec: Dictionary = cm.recover_evidence_chest()
	_assert(gs.player_coins == 45 and gs.inventory.size() == 2 and int(rec.get("coins", 0)) == 45, "Evidence Chest restores 100% of confiscated coins & goods")

	# 7. Dragon Stage 1-4 Progression Gates + Stage-Swap Mastery Lock/Unlock
	gs.set_dragon_max_stage(4)
	gs.dragon_stage_swap_unlocked = false
	dragon.set_stage(1)
	_assert(dragon.cycle_stage() == 1, "Stage-Swap Mastery locked: [X] cannot freely swap stages early")
	_assert(not dragon.toggle_sky_mode(), "Stage 1 Hatchling cannot fly")
	_assert(not player.try_mount_dragon(), "Stage 1 Hatchling cannot be mounted")
	dragon.set_stage(2)
	_assert(dragon.toggle_sky_mode(), "Stage 2 Fledgling unlocks unmounted flight")
	_assert(not player.try_mount_dragon(), "Stage 2 Fledgling still cannot be mounted")
	dragon.set_stage(3)
	player.global_position = dragon.global_position + Vector3(1.5, 0.0, 0.0)
	_assert(player.try_mount_dragon(), "Stage 3 Young Drake unlocks mounted flight")
	player.dismount_mount()
	var boat_haul_s3: Dictionary = partner.command_haul_or_fence("farm", boat_rec["node"])
	_assert(not bool(boat_haul_s3.get("ok", false)), "Stage 3 Dragon cannot airlift/haul Stage 4 river boat")
	gs.dragon_stage_swap_unlocked = true
	dragon.set_stage(4)
	var boat_haul_s4: Dictionary = partner.command_haul_or_fence("farm", boat_rec["node"])
	_assert(bool(boat_haul_s4.get("ok", false)), "Stage 4 Awakened Dragon airlifts/hauls river boat!")
	partner.step_partner(0.1, true)
	_assert(dragon.cycle_stage() == 1, "Stage-Swap Mastery unlocked: [X] freely shifts stages")

	# 8. GTA 6 Partner System: Split Up prevents horse spook, Distract Watch pulls guards!
	var horse_rec: Dictionary = bus.stealable_horses[0]
	var hnode: Node3D = horse_rec["node"]
	dragon.set_stage(3)
	dragon.posture = "assist"
	dragon.global_position = hnode.global_position + Vector3(2.0, 0.0, 0.0)
	toys.step_toys(0.05)
	_assert(bool(bus.has_recent_event("HORSE_SPOOKED", 3.0)), "Stealable horse spooks near unhidden Stage 3 Dragon")
	horse_rec["spook_timer"] = 0.0
	var sp_cmd: Dictionary = partner.command_split_up(hnode.global_position + Vector3(30.0, 0.0, 0.0))
	_assert(bool(sp_cmd.get("ok", false)) and int(partner.current_order) == 1, "GTA 6 Partner Split Up sends dragon away so horses stay calm")
	var guard = region.watchmen[1]
	guard.state = Village3DNpcAI.State.PURSUE
	player.global_position = guard.global_position + Vector3(3.0, 0.0, 0.0)
	var dist_cmd: Dictionary = partner.command_split_or_distract()
	_assert(bool(dist_cmd.get("ok", false)) and str(dist_cmd.get("order", "")) == "Distract Watch" and int(dist_cmd.get("pulled", 0)) >= 1, "GTA 6 Partner Split Up context-shifts to Distract Watch under pursuit and pulls guards!")

	# 9. Multi-Method Locked PushDoor3D Break-In (Iron Melt + Wood Smash + Carpenter Repair)
	var test_door := PushDoorScript.new()
	region.add_child(test_door)
	test_door.setup("test_locked_door", 1.24, 2.24)
	test_door.set_locked(true, "iron_lock", bus)
	_assert(test_door.is_locked and not test_door.melt_iron_lock() == false, "Iron-locked door melts cleanly on Stage 3+ Golden Flame")
	test_door.set_locked(true, "wood_bolt", bus)
	_assert(test_door.apply_breach_damage(100.0, "melee", Vector3.ZERO) and test_door.is_broken, "Wooden door smashes open on breach damage")
	crew.step_cleanup(0.1, true)
	_assert(not test_door.is_broken, "In-universe Town Carpenter repairs smashed door")

	# 10. Live Simulated Random Encounter + Unique GTA/RDR2 Encounter Hook Persistence
	var enc_res: Dictionary = region.living_world.trigger_random_encounter("tax_shakedown")
	_assert(bool(enc_res.get("ok", false)) and region.living_world._spawned_encounter_npcs.size() >= 2, "Live simulated tax_shakedown spawns real Village3DNpcAI actors")
	gs.completed_unique_encounters.clear()
	var ue1: Dictionary = region.living_world.trigger_unique_encounter("brabant_drunk_knight_windmill")
	var ue2: Dictionary = region.living_world.trigger_unique_encounter("brabant_drunk_knight_windmill")
	_assert(bool(ue1.get("ok", false)) and not bool(ue2.get("ok", false)) and gs.completed_unique_encounters.has("brabant_drunk_knight_windmill"), "Unique GTA/RDR2 encounter hook fires once and persists cleanly")

	print("=== SUITE SUMMARY: PASSED=%d FAILED=%d ===" % [_passes, _failures.size()])
	if not _failures.is_empty():
		for f in _failures:
			printerr("FAILED ASSERTION: %s" % f)
		get_tree().quit(1)
		return
	get_tree().quit(0)
