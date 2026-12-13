extends RefCounted

## Headless verification checks for the C++20 `RageEngineCore` GDExtension:
## Pass 4 — Solo Riding Horse default mount, narrow-bridge slalom, [T] whistle AI,
## mounted [F] rope lasso drag, compact cargo wagon durability (no fragile breaks),
## multi-part breakage + rolling wheels, FirePool + rain wetness, & Bruges handoff.


static func verify(main, fail_cb: Callable) -> bool:
	var bridge_script = load("res://scripts/systems/RageRuntimeBridge.gd")
	var core: RefCounted = bridge_script.ensure_core()

	if core == null or str(core.call("get_version")) != "wotb_rage_cpp_1.0":
		fail_cb.call("RageEngineCore native GDExtension failed to load or report version.")
		return false

	# 1. Jump to RAGE Proving Grounds
	main._playtest_jump_to("rage_proving_grounds")
	main.ui.hide_all_overlays()
	var reg = main.active_region
	var rb = reg.get("rage_bridge") if reg != null else null
	if rb == null or not rb.is_native_active():
		fail_cb.call("RageProvingGroundsRegion did not initialize active RageRuntimeBridge.")
		return false

	# 2. Euphoria impulse -> verify transition out of GROUNDED_WALK + 4-phase GETTING_UP recovery
	var watch_id := int(rb.agent_id_to_actor.get("pg_watch_1", -1))
	if watch_id < 0:
		fail_cb.call("Bridge watchman pg_watch_1 not registered in RageEngineCore.")
		return false
	core.call("apply_actor_impulse", watch_id, 130.0, -165.0, 65.0)
	for _i in range(14):
		rb.step(0.016)
	var asnap: PackedFloat32Array = rb.get_actors_snapshot()
	var watch_state := -1
	for i in range(asnap.size() / 24):
		if int(asnap[i * 24]) == watch_id:
			watch_state = int(asnap[i * 24 + 1])
			break
	if watch_state <= 0:
		fail_cb.call("Euphoria impulse did not transition watchman out of GROUNDED_WALK (state=%d)." % watch_state)
		return false

	var rec_id := int(rb.agent_id_to_actor.get("pg_cit_1", -1))
	if rec_id >= 0:
		core.call("apply_actor_impulse", rec_id, -95.0, 0.0, 35.0)
		for _r in range(180):
			rb.step(0.02)
		var rsnap: PackedFloat32Array = rb.get_actors_snapshot()
		var rec_state := -1
		for i in range(rsnap.size() / 24):
			if int(rsnap[i * 24]) == rec_id:
				rec_state = int(rsnap[i * 24 + 1])
				break
		if rec_state != 0:
			fail_cb.call("Euphoria 4-phase GETTING_UP did not recover back to GROUNDED_WALK (state=%d)." % rec_state)
			return false

	# 3. Default Solo Riding Horse (VEH_RIDING_HORSE == 3), narrow bridge slalom, [C] rear-up, & [T] Whistle AI
	main.player.position = Vector2(455, 620)
	rb.step(0.016)
	var p1: Dictionary = rb.get_nearest_vehicle_prompt(main.player.position)
	if str(p1.get("name", "")) != "Mount Saddle Horse":
		fail_cb.call("Expected default West mount prompt 'Mount Saddle Horse', got '%s'." % str(p1.get("name", "")))
		return false
	if not rb.toggle_drive_nearest() or int(rb.get_driven_vehicle_telemetry().get("kind", -1)) != 3:
		fail_cb.call("Default West mount was not VEH_RIDING_HORSE (kind=3).")
		return false
	rb.toggle_drive_nearest()  # dismount hitched Saddle Horse 1

	# Mount Saddle Horse 2 near bridge (780, 665), gallop East across narrow canal bridge, then rear-up
	main.player.position = Vector2(780, 665)
	if not rb.toggle_drive_nearest() or not rb.is_player_driving():
		fail_cb.call("Failed to mount Bridge Saddle Horse 2 at (780, 665).")
		return false
	var horse_vid := int(rb.driving_vehicle_id)
	for _f in range(42):
		core.call("set_vehicle_controls", horse_vid, -2, 2.0, 0.0, false)
		core.call("step_simulation", 0.02, main.player.position.x, main.player.position.y, 160.0, 0.0)
	rb._vehicles_snap = core.call("get_vehicles_snapshot")
	var hpos_east: Vector2 = rb._get_vehicle_pos(horse_vid)
	var tel_east: Dictionary = rb.get_driven_vehicle_telemetry()
	if hpos_east.x <= 995.0 or int(tel_east.get("gait_level", 0)) != 4 or float(tel_east.get("speed", 0.0)) <= 290.0:
		fail_cb.call("Solo Riding Horse Sprint Gallop failed (x=%.1f gait=%s spd=%.1f)." % [hpos_east.x, str(tel_east.get("gait_level", 0)), float(tel_east.get("speed", 0.0))])
		return false

	# Character-style directional control: releasing Sprint & pressing South (0.0, 1.0) moves & turns South at Trot
	for _sf in range(18):
		core.call("set_vehicle_controls", horse_vid, -2, 0.0, 1.0, false)
		core.call("step_simulation", 0.02, hpos_east.x, hpos_east.y, 0.0, 120.0)
	rb._vehicles_snap = core.call("get_vehicles_snapshot")
	var hpos_south: Vector2 = rb._get_vehicle_pos(horse_vid)
	var tel_south: Dictionary = rb.get_driven_vehicle_telemetry()
	if hpos_south.y <= hpos_east.y + 18.0 or absf(wrapf(float(tel_south.get("horse_heading", 0.0)) - PI * 0.5, -PI, PI)) > 0.35 or int(tel_south.get("gait_level", 0)) != 2:
		fail_cb.call("Horse did not turn/move South at Trot (dy=%.1f hdg=%.2f gait=%s)." % [hpos_south.y - hpos_east.y, float(tel_south.get("horse_heading", 0.0)), str(tel_south.get("gait_level", 0))])
		return false

	# Test [C] handbrake sliding stop -> stationary rear-up
	for _rf in range(28):
		core.call("set_vehicle_controls", horse_vid, -2, 0.0, 0.0, true)
		core.call("step_simulation", 0.02, hpos_east.x, hpos_east.y, 0.0, 0.0)
	rb._vehicles_snap = core.call("get_vehicles_snapshot")
	var rear_t := float(rb.get_driven_vehicle_telemetry().get("rear_t", 0.0))
	if rear_t <= 0.05:
		fail_cb.call("Solo Riding Horse handbrake did not trigger rear-up (rear_t=%.3f)." % rear_t)
		return false

	# Dismount 170 px away -> Whistle [T] -> assert autonomous steering moves horse > 55 px closer
	rb.toggle_drive_nearest()
	rb.step(0.016)
	var h_before: Vector2 = rb._get_vehicle_pos(horse_vid)
	main.player.position = Vector2(clampf(h_before.x + 25.0, 1085.0, 1110.0), h_before.y + 190.0)
	var whistled: bool = rb.whistle_nearest_horse()
	if not whistled:
		fail_cb.call("whistle_nearest_horse() returned false for nearby free Saddle Horse.")
		return false
	for _wf in range(65):
		rb.step(0.025)
	var h_after: Vector2 = rb._get_vehicle_pos(horse_vid)
	var d_before := h_before.distance_to(main.player.position)
	var d_after := h_after.distance_to(main.player.position)
	if d_after >= d_before - 55.0:
		fail_cb.call("[T] Whistle horse AI did not close distance enough (before=%.1f after=%.1f hb=%s ha=%s p=%s)." % [d_before, d_after, str(h_before), str(h_after), str(main.player.position)])
		return false

	# 4. Mounted [F] Rope Lasso on open East cobbles -> gallop East and drag pg_cit_2 > 25 px
	rb.spawn_vehicle(3, Vector2(1515, 700), 0.0, "")
	main.player.position = Vector2(1515, 700)
	if not rb.toggle_drive_nearest():
		fail_cb.call("Failed to mount Saddle Horse for lasso test at (1515, 700).")
		return false
	horse_vid = int(rb.driving_vehicle_id)
	GameState.rope_unlocked = true
	var oc = reg.get("organic_crime")
	var lasso_hit: bool = rb.cast_mounted_rope()
	if not lasso_hit or reg.get("sandbox_physics") == null or reg.sandbox_physics.tethers.is_empty():
		fail_cb.call("Mounted cast_mounted_rope() did not tether a nearby NPC.")
		return false
	var last_tether: Dictionary = reg.sandbox_physics.tethers[reg.sandbox_physics.tethers.size() - 1]
	var ea: Dictionary = last_tether.get("a", {})
	var eb: Dictionary = last_tether.get("b", {})
	var dragged_id := str(ea.get("id", "")) if str(ea.get("kind", "")) == "npc" else str(eb.get("id", ""))
	var dragged_ag: Dictionary = oc.find_agent(dragged_id)
	var dragged_before := Vector2(dragged_ag["pos"]) if not dragged_ag.is_empty() else Vector2.ZERO
	for _lf in range(42):
		var cur_h: Vector2 = rb._get_vehicle_pos(horse_vid)
		core.call("set_vehicle_controls", horse_vid, -2, 2.0, 0.0, false)
		rb.driving_vehicle_id = -1
		main.player.position = cur_h
		rb.step(0.02)
		rb.driving_vehicle_id = horse_vid
		main.player.position = rb._get_vehicle_pos(horse_vid)
	var dragged_after := Vector2(oc.find_agent(dragged_id).get("pos", dragged_before))
	if dragged_after.distance_to(dragged_before) <= 25.0:
		fail_cb.call("Mounted rope lasso gallop did not drag %s (dist=%.1f db=%s da=%s h=%s)." % [dragged_id, dragged_after.distance_to(dragged_before), str(dragged_before), str(dragged_after), str(rb._get_vehicle_pos(horse_vid))])
		return false
	reg.sandbox_physics.tethers.clear()
	rb.toggle_drive_nearest()

	# 4b. Test [V/LMB] Turn-Around Back Kick: horse facing East toward pg_merch_2 (1394, 560)
	# turns 180 deg to face West and kicks pg_merch_2 IN FRONT of the rider!
	rb.spawn_vehicle(3, Vector2(1345, 560), 0.0, "")
	main.player.position = Vector2(1345, 560)
	rb.toggle_drive_nearest()
	var m2_before := Vector2(oc.find_agent("pg_merch_2").get("pos", Vector2.ZERO))
	if not rb.trigger_mounted_kick():
		fail_cb.call("trigger_mounted_kick() returned false on Saddle Horse.")
		return false
	var tel_kick: Dictionary = rb.get_driven_vehicle_telemetry()
	if float(tel_kick.get("kick_t", 0.0)) <= 0.05 or absf(wrapf(float(tel_kick.get("horse_heading", 0.0)) - PI, -PI, PI)) > 0.25:
		fail_cb.call("Horse kick did not turn horse around 180 deg or set kick_t (tel=%s)." % str(tel_kick))
		return false
	for _kf in range(16):
		rb.step(0.02)
	var m2_after := Vector2(oc.find_agent("pg_merch_2").get("pos", m2_before))
	if m2_after.distance_to(m2_before) <= 22.0 or not rb.is_actor_ragdolling("pg_merch_2"):
		fail_cb.call("Turn-around horse kick did not launch pg_merch_2 in front into ragdoll (dist=%.1f)." % m2_after.distance_to(m2_before))
		return false
	rb.toggle_drive_nearest()

	# 5. Compact Cargo Wagon Durability Regression Test (45 frames Trot scrape) + Explicit Part Break
	main.player.position = Vector2(280, 825)
	if not rb.toggle_drive_nearest() or int(rb.get_driven_vehicle_telemetry().get("kind", -1)) != 0:
		fail_cb.call("Failed to mount South-West Compact Cargo Wagon at (280, 825).")
		return false
	var cart_vid := int(rb.driving_vehicle_id)
	for _df in range(45):
		core.call("set_vehicle_controls", cart_vid, -2, 1.0, -0.35, false)
		core.call("step_simulation", 0.02, main.player.position.x, main.player.position.y, 85.0, -25.0)
	rb._vehicles_snap = core.call("get_vehicles_snapshot")
	var tel_dur: Dictionary = rb.get_driven_vehicle_telemetry()
	if int(tel_dur.get("wheels_ok", 0)) != 4 or int(tel_dur.get("rails_ok", 0)) != 2:
		fail_cb.call("Cargo wagon failed durability check (broke during normal Trot scrape: %s)." % str(tel_dur))
		return false

	# Explicit FL Wheel & Hitch breakage -> verify rolling DetachedPart & panic rear
	core.call("damage_vehicle_part", cart_vid, 1)       # PART_WHEEL_FL
	core.call("damage_vehicle_part", cart_vid, 1 << 7)  # PART_HITCH
	rb.step(0.016)
	var tel_brk: Dictionary = rb.get_driven_vehicle_telemetry()
	if int(tel_brk.get("wheels_ok", 4)) != 3 or bool(tel_brk.get("hitch_ok", true)) or float(tel_brk.get("rear_t", 0.0)) <= 0.0:
		fail_cb.call("Wagon multi-part breakage or hitch snap failed (tel=%s)." % str(tel_brk))
		return false
	if rb.get_detached_parts_snapshot().is_empty():
		fail_cb.call("Breaking wagon wheel did not spawn a rolling DetachedPart.")
		return false
	rb.toggle_drive_nearest()

	# 6. Ignited Shockwave -> FireZone pool + splinters, plus Heavy Rain wetness
	var hit_cnt: int = rb.trigger_shockwave(Vector2(1205, 595), 140.0, 300.0, true)
	rb.step(0.016)
	if hit_cnt <= 0 or rb.get_splinters_snapshot().is_empty():
		fail_cb.call("Destruction shockwave did not affect targets or spawn 3D splinters.")
		return false
	if rb.get_fire_zones_snapshot().size() < 5:
		fail_cb.call("Ignited shockwave did not ignite C++ FirePool zone (size=%d)." % rb.get_fire_zones_snapshot().size())
		return false

	reg.cycle_weather()
	reg.cycle_weather()
	rb.step(0.05)
	var env_s: PackedFloat32Array = rb.get_env_state()
	if env_s.size() < 4 or env_s[3] <= 0.1:
		fail_cb.call("RAGE weather cycle to Rain did not raise surface wetness.")
		return false

	# 7. Cross-border Saddle Horse handoff into Bruges City
	core.call("set_horse_hitched", 1, false)
	main.player.position = Vector2(455, 620)
	if not rb.toggle_drive_nearest() or int(rb.get_driven_vehicle_telemetry().get("kind", -1)) != 3:
		fail_cb.call("Could not mount Saddle Horse 1 at (455, 620) for Bruges border transition.")
		return false
	main.player.position = Vector2(1820, 620)
	rb.prepare_portal_handoff("bruges_city", Vector2.ZERO, Vector2.RIGHT)
	main.load_region("bruges_city", {"spawn": Vector2(1440, 1940), "facing": Vector2.UP, "skip_intro": true})
	var br_rb = main.active_region.get("rage_bridge")
	if br_rb == null or not br_rb.is_player_driving() or int(br_rb.get_driven_vehicle_telemetry().get("kind", -1)) != 3:
		fail_cb.call("Cross-border portal transition did not carry player's Saddle Horse into Bruges City.")
		return false
	br_rb.toggle_drive_nearest()

	# 8. Bruges City canal bridge crossings (both Saddle Horse AND Cargo Cart)
	main.player.position = Vector2(1015, 1308)
	if not br_rb.toggle_drive_nearest() or int(br_rb.get_driven_vehicle_telemetry().get("kind", -1)) != 3:
		fail_cb.call("Could not mount Bruges City West Guildhall Horse at (1015, 1308).")
		return false
	var br_core = br_rb.ensure_core()
	var br_horse_id := int(br_rb.driving_vehicle_id)
	for _i in range(90):
		var cur_hp: Vector2 = br_rb._get_vehicle_pos(br_horse_id)
		br_core.call("set_vehicle_controls", br_horse_id, -2, -2.0, 0.0, false)
		br_core.call("step_simulation", 0.02, cur_hp.x, cur_hp.y, -180.0, 0.0)
		br_rb._vehicles_snap = br_core.call("get_vehicles_snapshot")
	var h_bridge_pos: Vector2 = br_rb._get_vehicle_pos(br_horse_id)
	if h_bridge_pos.x >= 890.0:
		fail_cb.call("Saddle Horse failed to cross Bruges West Guildhall Bridge (pos=%s)." % str(h_bridge_pos))
		return false
	br_core.call("set_vehicle_controls", br_horse_id, -2, 0.0, 0.0, true)
	br_rb.toggle_drive_nearest()

	var br_cart_id: int = br_rb.spawn_vehicle(0, Vector2(1085.0, 1304.0), PI, "")
	br_core.call("step_simulation", 0.016, 1085.0, 1304.0, 0.0, 0.0)
	br_rb._vehicles_snap = br_core.call("get_vehicles_snapshot")
	main.player.position = Vector2(1085, 1304)
	if not br_rb.toggle_drive_nearest() or int(br_rb.driving_vehicle_id) != br_cart_id:
		fail_cb.call("Could not mount Cargo Cart in front of Bruges West Guildhall Bridge (got id=%d, want=%d)." % [int(br_rb.driving_vehicle_id), br_cart_id])
		return false
	for _i in range(180):
		var cur_cp: Vector2 = br_rb._get_vehicle_pos(br_cart_id)
		br_core.call("set_vehicle_controls", br_cart_id, -2, 1.0, 0.0, false)
		br_core.call("step_simulation", 0.02, cur_cp.x, cur_cp.y, 0.0, 0.0)
		br_rb._vehicles_snap = br_core.call("get_vehicles_snapshot")
	var c_bridge_pos: Vector2 = br_rb._get_vehicle_pos(br_cart_id)
	if c_bridge_pos.x >= 895.0:
		fail_cb.call("Cargo Cart failed to cross horizontal Bruges West Guildhall Bridge (pos=%s)." % str(c_bridge_pos))
		return false
	br_core.call("set_vehicle_controls", br_cart_id, -2, 0.0, 0.0, true)
	br_rb.toggle_drive_nearest()

	# Also verify vertical Bruges bridge crossing (East Cloister Stone Bridge: x=1626..1710, y=800..936)
	var br_cart_v: int = br_rb.spawn_vehicle(0, Vector2(1668.0, 985.0), -PI * 0.5, "")
	br_core.call("step_simulation", 0.016, 1668.0, 985.0, 0.0, 0.0)
	br_rb._vehicles_snap = br_core.call("get_vehicles_snapshot")
	main.player.position = Vector2(1668, 985)
	if not br_rb.toggle_drive_nearest() or int(br_rb.driving_vehicle_id) != br_cart_v:
		fail_cb.call("Could not mount Cargo Cart in front of Bruges East Cloister Bridge.")
		return false
	for _i in range(190):
		var cur_cv: Vector2 = br_rb._get_vehicle_pos(br_cart_v)
		br_core.call("set_vehicle_controls", br_cart_v, -2, 1.0, 0.0, false)
		br_core.call("step_simulation", 0.02, cur_cv.x, cur_cv.y, 0.0, 0.0)
		br_rb._vehicles_snap = br_core.call("get_vehicles_snapshot")
	var cv_bridge_pos: Vector2 = br_rb._get_vehicle_pos(br_cart_v)
	if cv_bridge_pos.y >= 785.0:
		fail_cb.call("Cargo Cart failed to cross vertical Bruges East Cloister Bridge (pos=%s)." % str(cv_bridge_pos))
		return false
	br_core.call("set_vehicle_controls", br_cart_v, -2, 0.0, 0.0, true)
	br_rb.toggle_drive_nearest()

	# 9. Acoustic Event Bus + Social Memory + Gossip Contagion + Greet/Antagonize/Defuse
	var br_reg = main.active_region
	var br_oc = br_reg.get("organic_crime") if br_reg != null else null
	if br_oc == null or br_oc.agents.size() < 2:
		fail_cb.call("Bruges City missing OrganicCrimeHelper agents for Living World social test.")
		return false
	var a_soc: Dictionary = br_oc.agents[0]
	var b_soc: Dictionary = br_oc.agents[1]
	var a_id := str(a_soc["id"])
	var b_id := str(b_soc["id"])
	b_soc["pos"] = Vector2(a_soc["pos"]) + Vector2(36.0, 0.0)
	br_rb.step(0.02)

	br_rb.emit_acoustic_event(1, Vector2(a_soc["pos"]), 220.0, 1.0)
	var r_greet: Dictionary = br_oc.social_interact(br_reg, a_id, "greet")
	if not bool(r_greet.get("ok", false)) or float(r_greet.get("mood", 0.0)) <= 0.0:
		fail_cb.call("OrganicCrimeHelper greet failed or did not raise mood (%s)." % str(r_greet))
		return false
	br_oc.social_interact(br_reg, a_id, "antagonize")
	br_oc.social_interact(br_reg, a_id, "antagonize")
	var r_ant3: Dictionary = br_oc.social_interact(br_reg, a_id, "antagonize")
	if not (str(r_ant3.get("state", "")) in ["brawl_player", "flee_to_guard"]):
		fail_cb.call("3x antagonize did not escalate agent state (got %s)." % str(r_ant3))
		return false
	a_soc["state"] = "brawl_player"
	var r_def: Dictionary = br_oc.social_interact(br_reg, a_id, "defuse")
	if not bool(r_def.get("ok", false)) or str(a_soc.get("state", "")) != "normal":
		fail_cb.call("Defuse did not calm brawling agent back to normal (%s)." % str(r_def))
		return false

	br_rb.record_social_action(a_id, 3, 0.50, 1)  # SOCIAL_HELP + MEM_HELPED
	var gossip_cnt: int = br_rb.propagate_gossip(a_id, 140.0)
	var b_social: Dictionary = br_rb.get_actor_social(b_id)
	if gossip_cnt <= 0 or (int(b_social.get("mem_flags", 0)) & 1) == 0:
		fail_cb.call("C++ WorldBrain propagate_gossip did not transfer MEM_HELPED to neighbor (cnt=%d, b_social=%s)." % [gossip_cnt, str(b_social)])
		return false

	# 10. Spatial Random Encounter Director (BROKEN_WHEEL_CART + PICKPOCKET_CHASE)
	var coins_before: int = GameState.player_coins
	var enc1_uid: int = br_rb.force_trigger_encounter(0, Vector2(1260.0, 1420.0))
	br_rb.step(0.02)
	var enc1_snap: PackedFloat32Array = br_rb.get_active_encounter_snapshot()
	if enc1_uid <= 0 or enc1_snap.size() < 7 or int(enc1_snap[0]) != enc1_uid or int(enc1_snap[2]) != 1:
		fail_cb.call("force_trigger_encounter(BROKEN_WHEEL_CART) did not activate in C++ WorldBrain (snap=%s)." % str(enc1_snap))
		return false
	if br_rb.get_encounter_actors_render_list().is_empty():
		fail_cb.call("BROKEN_WHEEL_CART encounter did not materialize HD-2D renderable actors.")
		return false
	if not br_rb.resolve_active_encounter(2, "helped"):
		fail_cb.call("resolve_active_encounter(BROKEN_WHEEL_CART) returned false.")
		return false
	var enc1_after: PackedFloat32Array = br_rb.get_active_encounter_snapshot()
	if enc1_after.size() < 7 or int(enc1_after[2]) != 2 or GameState.player_coins <= coins_before:
		fail_cb.call("BROKEN_WHEEL_CART resolution did not set RESOLVED_GOOD or award coins (snap=%s coins=%d->%d)." % [str(enc1_after), coins_before, GameState.player_coins])
		return false

	var coins_before2: int = GameState.player_coins
	var enc2_uid: int = br_rb.force_trigger_encounter(1, Vector2(1540.0, 1460.0))
	br_rb.step(0.02)
	if enc2_uid <= enc1_uid:
		fail_cb.call("force_trigger_encounter(PICKPOCKET_CHASE) did not allocate incremented uid (%d)." % enc2_uid)
		return false
	var enc2_prompt: Dictionary = br_rb.get_nearest_vehicle_prompt(Vector2(1568.0, 1452.0))
	if str(enc2_prompt.get("name", "")) != "Stop Pickpocket":
		fail_cb.call("Expected encounter prompt 'Stop Pickpocket', got '%s'." % str(enc2_prompt.get("name", "")))
		return false
	(enc2_prompt["callback"] as Callable).call()
	br_rb.step(0.02)
	if GameState.player_coins <= coins_before2:
		fail_cb.call("PICKPOCKET_CHASE resolution did not reward coins.")
		return false

	# 11. RageHD2DRenderer MultiMesh Optimization & Node Budget Verification
	var renderer_script = load("res://scripts/hd2d/RageHD2DRenderer.gd")
	if renderer_script == null:
		fail_cb.call("Failed to load RageHD2DRenderer.gd.")
		return false
	var rconsts: Dictionary = renderer_script.get_script_constant_map()
	if int(rconsts.get("MAX_SPLINTER_SLOTS", 0)) != 96 or int(rconsts.get("MAX_RAIN_SLOTS", 0)) != 72 or int(rconsts.get("MAX_ENC_ACTOR_SLOTS", 0)) < 8:
		fail_cb.call("RageHD2DRenderer constants missing expected MultiMesh / encounter pool budgets (%s)." % str(rconsts.keys()))
		return false
	if DisplayServer.get_name() != "headless":
		var test_world := Node3D.new()
		var test_rig: Dictionary = renderer_script.build_rig(test_world, main.assets)
		var test_root: Node3D = test_rig.get("root", null)
		var sp_ok: bool = test_rig.get("splinters_mmi", null) is MultiMeshInstance3D
		var rn_ok: bool = test_rig.get("rain_mmi", null) is MultiMeshInstance3D
		var enc_cnt: int = (test_rig.get("enc_actors", []) as Array).size()
		var direct_kids: int = test_root.get_child_count() if test_root != null else 999
		test_world.free()
		if not sp_ok or not rn_ok:
			fail_cb.call("RageHD2DRenderer did not build MultiMeshInstance3D for splinters and rain.")
			return false
		if enc_cnt < 8 or direct_kids >= 110:
			fail_cb.call("RageHD2DRenderer failed node budget or encounter actor pool check (direct_kids=%d enc_pool=%d)." % [direct_kids, enc_cnt])
			return false

	return true
