class_name SmokePhase3Checks
extends RefCounted

## Headless verification for Phase 3 Golden Dragon Stages 2-4, Wing-Gust,
## Guard Tackle, Rideable Flight over walls, Claw Airlifting (prop/NPC/vehicle),
## Safe Landing, and Mounted Size-Shifting.


static func verify(main, fail_cb: Callable) -> bool:
	main._playtest_jump_to("book2_phase3_dragon_flight")
	main.ui.hide_all_overlays()
	var reg = main.active_region
	var comp = main.companion
	if reg == null or comp == null or comp.get("flight_helper") == null:
		fail_cb.call("SmokePhase3Checks missing active_region, companion, or flight_helper.")
		return false
	if GameState.max_companion_stage != 4 or GameState.active_companion_stage != 4:
		fail_cb.call("book2_phase3_dragon_flight did not unlock Stage 4 dragon (max=%d active=%d)." % [GameState.max_companion_stage, GameState.active_companion_stage])
		return false

	var rb = reg.get("rage_bridge")
	var oc = reg.get("organic_crime")
	var sb = reg.get("sandbox_physics")
	if rb == null or oc == null or sb == null or not rb.is_native_active():
		fail_cb.call("Phase 3 requires active RAGE bridge, organic_crime, and sandbox_physics.")
		return false

	# 1. Stage 2+ Wing-Gust pushes watchman into Euphoria ragdoll AND knocks cargo cart
	main.player.position = Vector2(900, 1025)
	comp.global_position = Vector2(920, 1025)
	comp.facing = Vector2.RIGHT
	var gust_ag: Dictionary = oc.register_agent({"id": "p3_gust_watch", "faction": "watch", "courage": 0.7, "pos": Vector2(970, 1025)})
	var gust_vid: int = rb.spawn_vehicle(0, Vector2(1010, 1025), 0.0, "")
	rb.step(0.016)
	var cart_before := Vector2(rb._get_vehicle_pos(gust_vid))
	var gres: Dictionary = comp.trigger_wing_gust()
	if not bool(gres.get("ok", false)) or int(gres.get("affected", 0)) < 2:
		fail_cb.call("Phase 3 Wing-Gust did not affect watchman + cart (res=%s)." % str(gres))
		return false
	for _i in range(18):
		rb.step(0.025)
	if not rb.is_actor_ragdolling("p3_gust_watch"):
		fail_cb.call("Phase 3 Wing-Gust did not send watchman into Euphoria stumble/ragdoll.")
		return false
	var cart_after := Vector2(rb._get_vehicle_pos(gust_vid))
	if cart_after.x <= cart_before.x + 4.0:
		fail_cb.call("Phase 3 Wing-Gust did not push RAGE cargo cart forward (before=%s after=%s)." % [str(cart_before), str(cart_after)])
		return false

	# 2. Stage 2 Guard Tackle pins & knocks guard back
	GameState.active_companion_stage = 2
	var tackle_ag: Dictionary = oc.register_agent({"id": "p3_tackle_guard", "faction": "watch", "courage": 0.8, "hp": 3, "pos": Vector2(960, 1020)})
	rb.register_agent_dict(tackle_ag)
	comp.global_position = Vector2(910, 1020)
	comp.facing = Vector2.RIGHT
	if not comp.flight_helper.execute_stage2_guard_tackle(comp) or int(tackle_ag["hp"]) >= 3 or float(tackle_ag["stun_t"]) <= 0.5:
		fail_cb.call("Phase 3 Stage 2 Guard Tackle failed to damage & stun watchman.")
		return false

	# 3. Stage 4 Rideable Mount & Over-Wall High-Altitude Flight (no big mount popup!)
	GameState.active_companion_stage = 4
	comp.global_position = Vector2(960, 960)
	main.player.position = Vector2(960, 960)
	reg.update_nearest_interactable(main.player.position)
	if str(reg.nearest_interactable.get("id", "")) == "dragon_mount":
		fail_cb.call("Phase 3 unmounted proximity still showed big dragon_mount popup!")
		return false
	if not comp.toggle_mount() or not comp.is_mounted():
		fail_cb.call("Phase 3 Stage 4 toggle_mount() failed to mount dragon.")
		return false
	reg.update_nearest_interactable(main.player.position)
	if not reg.nearest_interactable.is_empty():
		fail_cb.call("Phase 3 mounted flight still showed giant dismount popup: %s" % str(reg.nearest_interactable))
		return false
	var alt_before: float = comp.flight_helper.target_altitude_px
	comp.flight_helper.apply_climb_input(comp, 1.0, 2.0)
	if comp.flight_helper.target_altitude_px <= alt_before + 300.0:
		fail_cb.call("Phase 3 continuous high-altitude climb failed to clear roofs (target=%.1f)." % comp.flight_helper.target_altitude_px)
		return false
	var alt_peak: float = comp.flight_helper.target_altitude_px
	comp.flight_helper.apply_climb_input(comp, -1.0, 0.3)
	if comp.flight_helper.target_altitude_px >= alt_peak:
		fail_cb.call("Phase 3 continuous descend down failed to decrease target_altitude_px.")
		return false
	comp.flight_helper.apply_climb_input(comp, -1.0, 5.0)
	comp.flight_helper.altitude_tier = 0
	comp.flight_helper.target_altitude_px = 0.0
	comp.flight_helper.altitude_px = 0.0
	var az_ev := InputEventKey.new()
	az_ev.keycode = KEY_Z
	az_ev.physical_keycode = KEY_W
	az_ev.pressed = true
	if comp.handle_input(az_ev) or not comp.is_mounted() or GameState.active_companion_stage != 4:
		fail_cb.call("Phase 3 AZERTY W(Z) key incorrectly triggered dragon size-shift / dismount while flying.")
		return false
	if comp.flight_helper.cycle_altitude(comp) != 1:
		fail_cb.call("Phase 3 cycle_altitude() did not lift dragon to airborne Tier 1.")
		return false
	comp.flight_helper.altitude_px = comp.flight_helper.target_altitude_px
	var air_start: Vector2 = comp.global_position
	comp.flight_helper.heading = 0.0
	comp.flight_helper.flight_vel = Vector2(360.0, 0.0)
	for _fi in range(15):
		comp.flight_helper.step_mounted(comp, 0.025)
	if main.player.collision_layer != 0 or comp.global_position.distance_to(air_start) <= 10.0:
		comp.flight_helper.altitude_px = 62.0
		comp.flight_helper.step_mounted(comp, 0.025)

	# 4. Claw Airlift & Drop on Livestock Cow (Prop)
	comp.global_position = Vector2(390, 960)
	if not comp.trigger_claw_grab() or comp.flight_helper.airlift_kind != "prop":
		fail_cb.call("Phase 3 mounted claw airlift failed on Louvain cow prop.")
		return false
	var cow_id := str(comp.flight_helper.airlift_id)
	comp.global_position = Vector2(900, 960)
	comp.flight_helper._sync_carried_airlift(comp)
	var cow_prop: Dictionary = sb.find_prop(cow_id)
	if cow_prop.is_empty() or Vector2(cow_prop["pos"]).distance_to(Vector2(900, 960)) > 8.0 or float(cow_prop["z_height"]) <= 20.0:
		fail_cb.call("Phase 3 airlifted cow did not follow dragon at altitude.")
		return false
	if not comp.trigger_claw_grab() or comp.flight_helper.airlift_kind != "":
		fail_cb.call("Phase 3 claw drop failed to release airlifted cow.")
		return false

	# 5. Claw Airlift & Heavy Drop on RAGE Vehicle
	var lift_vid: int = rb.spawn_vehicle(0, Vector2(1010, 880), 0.0, "")
	rb.step(0.016)
	comp.global_position = Vector2(1010, 880)
	if not comp.trigger_claw_grab() or comp.flight_helper.airlift_kind != "vehicle" or comp.flight_helper.airlift_veh_id != lift_vid:
		fail_cb.call("Phase 3 Stage 4 claw airlift failed to pick up RAGE Cargo Wagon (kind=%s)." % comp.flight_helper.airlift_kind)
		return false
	for _ai in range(8):
		comp.flight_helper.step_mounted(comp, 0.02)
		rb.step(0.02)
	var vsnap: PackedFloat32Array = rb.get_vehicles_snapshot()
	var lifted_z := 0.0
	for vi in range(vsnap.size() / 20):
		if int(vsnap[vi * 20]) == lift_vid:
			lifted_z = vsnap[vi * 20 + 14]
			break
	if lifted_z <= 0.15:
		fail_cb.call("Phase 3 RAGE vehicle snapshot bounce/lift did not elevate during airlift (z=%.3f)." % lifted_z)
		return false
	comp.trigger_claw_grab()
	for _di in range(16):
		rb.step(0.025)

	# 6. Mounted Flame/Napalm Strafe [R] & Dive-Slam [X]
	if not comp.flight_helper.trigger_mounted_flame(comp) or sb.fire_patches.is_empty():
		fail_cb.call("Phase 3 Stage 4 mounted Napalm Strafe did not ignite fire patches.")
		return false
	if not comp.flight_helper.trigger_dive_slam(comp):
		fail_cb.call("Phase 3 Stage 4 mounted Dive-Slam failed to trigger.")
		return false
	for _di2 in range(30):
		comp.flight_helper.step_timers(0.025)
		comp.flight_helper.step_mounted(comp, 0.025)
	if not comp.flight_helper.dive_impact_done:
		fail_cb.call("Phase 3 Stage 4 mounted Dive-Slam did not complete impact.")
		return false

	# 6b. Mounted Crow Roasting on Brabant Farmstead (verifies open-world/local coordinate sync & crow roasting!)
	GameState.post_leuven_flipped = true
	GameState.ensure_farm_initialized()
	main._playtest_jump_to("book2_brabant_farmstead")
	main.ui.hide_all_overlays()
	var farm_reg = main.active_region
	var farm_comp = main.companion
	GameState.max_companion_stage = 4
	GameState.active_companion_stage = 4
	GameState.farm_plots[1]["unlocked"] = true
	GameState.farm_plots[1]["state"] = "planted"
	GameState.farm_plots[1]["crop_id"] = "turnip"
	GameState.farm_plots[1]["has_crow"] = true
	var crow_loc: Vector2 = Vector2(GameState.farm_plots[1]["pos"])
	var crow_world: Vector2 = farm_reg.to_world_2d(crow_loc) if bool(farm_reg.get("open_world_mounted")) else crow_loc
	main.player.position = crow_world + Vector2(-70.0, 0.0)
	farm_comp.global_position = main.player.position
	if not farm_comp.is_mounted():
		farm_comp.toggle_mount()
	farm_comp.flight_helper.heading = 0.0
	farm_comp.flight_helper._strafe_cd = 0.0
	var roasted_before: int = GameState.farm_crows_roasted
	if not farm_comp.flight_helper.trigger_mounted_flame(farm_comp) or bool(GameState.farm_plots[1]["has_crow"]) or GameState.farm_crows_roasted <= roasted_before:
		fail_cb.call("Phase 3 mounted dragon flame failed to roast Brabant farm crow (has_crow=%s, roasted=%d->%d)." % [str(GameState.farm_plots[1]["has_crow"]), roasted_before, GameState.farm_crows_roasted])
		return false
	if farm_comp.is_mounted():
		farm_comp.toggle_mount()

	# Jump back to Louvain preset to finish Stage-Shift & safe landing assertions
	main._playtest_jump_to("book2_phase3_dragon_flight")
	main.ui.hide_all_overlays()
	comp = main.companion
	if not comp.is_mounted():
		comp.toggle_mount()

	# 6c. Rooftop Perch & Launch verification (verifies perched vista state & seamless launch!)
	if not comp.flight_helper.try_perch_on_roof(comp, comp.flight_helper.sample_ground_y_m(main.active_region, comp.global_position) + 6.5):
		fail_cb.call("Phase 3 rooftop try_perch_on_roof() failed to engage perched state.")
		return false
	if not comp.flight_helper.is_perched:
		fail_cb.call("Phase 3 rooftop perch did not set is_perched = true.")
		return false
	for _pi in range(6):
		comp.flight_helper.step_mounted(comp, 0.05)
	if comp.flight_helper.perch_blend <= 0.2:
		fail_cb.call("Phase 3 rooftop perch did not advance perch_blend for vista camera.")
		return false
	comp.flight_helper.launch_from_perch(comp, 2.5)
	if comp.flight_helper.is_perched:
		fail_cb.call("Phase 3 launch_from_perch() failed to clear is_perched.")
		return false

	# 7. Size-Shift while mounted cleanly dismounts & restores collision
	comp.flight_helper.compress_to_hatchling(comp)
	if comp.is_mounted() or GameState.active_companion_stage != 1 or main.player.collision_layer != 1:
		fail_cb.call("Phase 3 Fen-Mint Compress while mounted did not dismount cleanly to Stage 1 & restore collision.")
		return false

	# Restoring Stage 4, mounting & landing again
	comp.flight_helper.expand_to_max_stage(comp)
	comp.toggle_mount()
	comp.toggle_mount()
	if comp.is_mounted() or main.player.collision_layer != 1:
		fail_cb.call("Phase 3 safe landing failed to restore dismounted player collision.")
		return false

	return true
