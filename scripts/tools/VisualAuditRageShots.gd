extends RefCounted

## Helper for HD-2D RAGE engine visual audit screenshots & quantitative invariants
## in VisualAuditRunner.gd.

const MIN_HORSE_TO_BOY_RATIO := 0.92
const MAX_HORSE_TO_BOY_RATIO := 1.40
const MIN_COMP_TO_BOY_SCREEN_PX := 24.0


static func get_shot_defs(runner) -> Array[Dictionary]:
	return [
		{"id": "rage_proving_grounds_hd2d", "preset": "rage_proving_grounds", "setup": Callable(runner, "_setup_rage_shot").bind("vista")},
		{"id": "rage_horse_mount_closeup_hd2d", "preset": "rage_proving_grounds", "setup": Callable(runner, "_setup_rage_shot").bind("horse_closeup")},
		{"id": "rage_horse_ride_down_hd2d", "preset": "rage_proving_grounds", "setup": Callable(runner, "_setup_rage_shot").bind("horse_down")},
		{"id": "rage_horse_kick_hd2d", "preset": "rage_proving_grounds", "setup": Callable(runner, "_setup_rage_shot").bind("horse_kick")},
		{"id": "rage_cart_crash_ragdoll_hd2d", "preset": "rage_proving_grounds", "setup": Callable(runner, "_setup_rage_shot").bind("crash")},
		{"id": "rage_rain_drift_hd2d", "preset": "rage_proving_grounds", "setup": Callable(runner, "_setup_rage_shot").bind("rain_drive")},
		{"id": "phase3_dragon_flight_hd2d", "preset": "book2_phase3_dragon_flight", "setup": Callable(runner, "_setup_rage_shot").bind("phase3_flight")},
		{"id": "phase3_wing_gust_hd2d", "preset": "book2_phase3_dragon_flight", "setup": Callable(runner, "_setup_rage_shot").bind("phase3_gust")},
		{"id": "phase5_meuse_day_hd2d", "preset": "book2_phase5_living_world", "setup": Callable(runner, "_setup_rage_shot").bind("phase5_meuse_day")},
		{"id": "phase5_meuse_dusk_rain_hd2d", "preset": "book2_phase5_living_world", "setup": Callable(runner, "_setup_rage_shot").bind("phase5_meuse_dusk_rain")},
	]


static func setup_shot(main, mode: String) -> void:
	main.ui.hide_all_overlays()
	GameState.hd2d_mode_enabled = true
	var reg = main.active_region
	if reg == null:
		return
	var rb = reg.get("rage_bridge")
	var st = reg.get("hd2d_stage")
	match mode:
		"vista":
			main.player.position = Vector2(640, 650)
			if st != null:
				st.set_orbit(-14.0, 33.0, 24.5)
				st.snap_camera()
				st.step(0.016, 1.0)
		"horse_closeup":
			GameState.companion_posture = "follow"
			main.player.position = Vector2(780, 665)
			if rb != null:
				rb.toggle_drive_nearest()
				var vid := int(rb.driving_vehicle_id)
				if vid >= 0:
					var core = rb.ensure_core()
					for _i in range(24):
						core.call("set_vehicle_controls", vid, -2, 2.0, 0.0, false)
						core.call("step_simulation", 0.02, main.player.position.x, main.player.position.y, 180.0, 0.0)
					rb._vehicles_snap = core.call("get_vehicles_snapshot")
					rb._sync_back_to_region(reg.get("organic_crime"))
			if st != null:
				st.set_orbit(-14.0, 25.0, 10.6)
				st.snap_camera()
				st.step(0.016, 1.2)
		"horse_down":
			GameState.companion_posture = "follow"
			main.player.position = Vector2(780, 665)
			if rb != null:
				rb.toggle_drive_nearest()
				var vid := int(rb.driving_vehicle_id)
				if vid >= 0:
					var core = rb.ensure_core()
					for _i in range(18):
						core.call("set_vehicle_controls", vid, -2, 0.0, 2.0, false)
						core.call("step_simulation", 0.02, main.player.position.x, main.player.position.y, 0.0, 180.0)
					rb._vehicles_snap = core.call("get_vehicles_snapshot")
					rb._sync_back_to_region(reg.get("organic_crime"))
			if st != null:
				st.set_orbit(-8.0, 26.0, 10.4)
				st.snap_camera()
				st.step(0.016, 1.2)
		"horse_kick":
			GameState.companion_posture = "follow"
			if rb != null:
				# Spawn facing East (0.0) in front of pg_merch_1 (1244, 560); kick flips 180 deg & launches him!
				rb.spawn_vehicle(3, Vector2(1195, 560), 0.0, "")
				main.player.position = Vector2(1195, 560)
				rb.toggle_drive_nearest()
				rb.trigger_mounted_kick()
				for _i in range(4):
					rb.step(0.02)
			if st != null:
				st.set_orbit(-16.0, 26.0, 10.8)
				st.snap_camera()
				st.step(0.016, 1.2)
		"crash":
			main.player.position = Vector2(1155, 670)
			main.player.facing = Vector2.UP
			if rb != null:
				var core = rb.ensure_core()
				var cvid: int = rb.spawn_vehicle(0, Vector2(1140, 590), 0.06, "")
				core.call("set_vehicle_controls", cvid, -1, 1.0, 0.22, false)
				for _s in range(14):
					core.call("step_simulation", 0.02, 1155.0, 670.0, 0.0, 0.0)
				core.call("damage_vehicle_part", cvid, 1)       # PART_WHEEL_FL
				core.call("damage_vehicle_part", cvid, 1 << 4)  # PART_RAIL_L
				rb.trigger_shockwave(Vector2(1205, 595), 150.0, 295.0, true)
				for nid: String in ["pg_merch_1", "pg_watch_1"]:
					var aid := int(rb.agent_id_to_actor.get(nid, -1))
					if aid >= 0:
						core.call("apply_actor_impulse", aid, 95.0, -140.0, 75.0)
				for _i in range(24):
					rb.step(0.02)
			if st != null:
				st.set_orbit(-16.0, 28.5, 14.8)
				st.snap_camera()
				st.step(0.016, 1.5)
		"rain_drive":
			reg.weather_cycle_idx = 2
			if rb != null:
				rb.set_weather_and_time(2, 17.5)
				rb.trigger_shockwave(Vector2(1205, 595), 95.0, 210.0, true)
				main.player.position = Vector2(780, 665)
				rb.toggle_drive_nearest()
				var vid := int(rb.driving_vehicle_id)
				if vid >= 0:
					var core = rb.ensure_core()
					for _i in range(40):
						core.call("set_vehicle_controls", vid, -2, 2.0, -0.05, false)
						core.call("step_simulation", 0.02, main.player.position.x, main.player.position.y, 160.0, 0.0)
					rb._vehicles_snap = core.call("get_vehicles_snapshot")
					rb._sync_back_to_region(reg.get("organic_crime"))
			if st != null:
				st.set_orbit(-22.0, 26.5, 14.0)
				st.snap_camera()
				st.step(0.016, 2.2)
		"phase3_flight":
			var comp = main.companion
			main.player.position = Vector2(390, 960)
			if comp != null:
				comp.global_position = Vector2(390, 960)
				comp.toggle_mount()
				comp.flight_helper.altitude_tier = 2
				comp.flight_helper.target_altitude_px = 108.0
				comp.flight_helper.altitude_px = 96.0
				comp.flight_helper.heading = 0.0
				comp.trigger_claw_grab()
				comp.global_position = Vector2(950, 930)
				main.player.position = Vector2(950, 930)
				comp.flight_helper._sync_carried_airlift(comp)
				comp.step(0.02)
			if st != null:
				st.set_orbit(-16.0, 29.0, 15.8)
				st.snap_camera()
				st.step(0.016, 2.0)
		"phase3_gust":
			var comp2 = main.companion
			main.player.position = Vector2(940, 895)
			var oc2 = reg.get("organic_crime")
			if oc2 != null:
				oc2.register_agent({"id": "audit_gust_guard", "faction": "watch", "courage": 0.7, "pos": Vector2(1000, 895)})
			if rb != null:
				rb.spawn_vehicle(0, Vector2(1070, 895), 0.0, "")
				rb.step(0.016)
			if comp2 != null:
				comp2.global_position = Vector2(965, 895)
				comp2.facing = Vector2.RIGHT
				comp2.trigger_wing_gust()
				if rb != null:
					for _i in range(6):
						rb.step(0.025)
				comp2.flight_helper.gust_fx_t = 0.92
				comp2.step(0.01)
			if st != null:
				st.set_orbit(-14.0, 38.0, 12.6)
				st.snap_camera()
				st.step(0.016, 2.4)
		"phase5_meuse_day":
			GameState.world_clock.reset(11.0, 0, true)
			main.player.position = Vector2(650, 740)
			if main.companion != null:
				main.companion.global_position = Vector2(610, 740)
			var rt5 = reg.get("living_routines")
			if rt5 != null:
				for _i in range(6):
					rt5.step(reg, 0.1, GameState.world_clock)
			var oc5 = reg.get("organic_crime")
			if oc5 != null and not oc5.agents.is_empty():
				oc5.agents[0]["bark"] = "Fresh ale on tap at the Gilded Boar!"
				oc5.agents[0]["bark_t"] = 4.0
			if rb != null:
				rb.step(0.016)
			if st != null:
				st.set_orbit(-12.0, 34.0, 17.5)
				st.snap_camera()
				st.step(0.016, 2.0)
		"phase5_meuse_dusk_rain":
			GameState.world_clock.reset(19.2, 2, true)
			GameState.world_clock.wetness = 0.85
			GameState.world_clock.sync_rage_bridge(reg)
			main.player.position = Vector2(1140, 748)
			if main.companion != null:
				main.companion.global_position = Vector2(1100, 748)
			var rt6 = reg.get("living_routines")
			if rt6 != null:
				for _i in range(10):
					rt6.step(reg, 0.1, GameState.world_clock)
			var oc6 = reg.get("organic_crime")
			if oc6 != null:
				for ag6: Dictionary in oc6.agents:
					if str(ag6.get("faction", "")) == "watch":
						ag6["bark"] = "Light the bridge braziers—squall rolling off the Meuse!"
						ag6["bark_t"] = 4.5
						break
			if rb != null:
				for _i in range(6):
					rb.step(0.025)
			if st != null:
				st.set_orbit(16.0, 33.0, 18.2)
				st.snap_camera()
				st.step(0.016, 3.0)


static func _opaque_world_height(spr: Sprite3D) -> float:
	if spr == null or spr.texture == null:
		return 0.0
	var img: Image = spr.texture.get_image()
	if img == null or img.get_width() <= 0 or img.get_height() <= 0:
		return 0.0
	var w := img.get_width()
	var h := img.get_height()
	var min_y := h
	var max_y := -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.1:
				if y < min_y:
					min_y = y
				if y > max_y:
					max_y = y
				break
	if max_y < min_y:
		return 0.0
	return float(max_y - min_y + 1) * spr.pixel_size


static func verify_visual_invariants(main, shot_id: String) -> String:
	var reg = main.active_region
	if reg == null:
		return ""
	var st = reg.get("hd2d_stage")
	if st == null:
		return ""
	var rig: Dictionary = st.get("_rage_fx_rig") if st.get("_rage_fx_rig") is Dictionary else {}
	if rig.is_empty():
		return ""

	var boy_spr: Sprite3D = st.get("_boy_spr")
	var boy_h := _opaque_world_height(boy_spr)
	if boy_h <= 0.45:
		return "Boy Sprite3D opaque height invalid (%.3f)." % boy_h

	var vehicles: Array = rig.get("vehicles", [])
	for vslot: Dictionary in vehicles:
		var v_root: Node3D = vslot.get("root")
		if v_root == null or not v_root.visible:
			continue
		var horse: Dictionary = vslot.get("horse", {})
		var h_root: Node3D = horse.get("root")
		if h_root != null and h_root.visible:
			var h_spr: Sprite3D = horse.get("spr")
			if h_spr == null or h_spr.texture == null:
				return "Visible horse slot missing pixel-art Sprite3D texture."
			if h_spr.texture_filter != BaseMaterial3D.TEXTURE_FILTER_NEAREST:
				return "Horse Sprite3D filter is not TEXTURE_FILTER_NEAREST."
			var horse_h := _opaque_world_height(h_spr)
			var ratio := horse_h / boy_h
			if ratio < MIN_HORSE_TO_BOY_RATIO or ratio > MAX_HORSE_TO_BOY_RATIO:
				return "Horse-to-Boy proportion out of bounds (ratio=%.2f, horse_h=%.3f, boy_h=%.3f)." % [ratio, horse_h, boy_h]
		var wagon_root: Node3D = vslot.get("wagon_root")
		if wagon_root != null and wagon_root.visible:
			var bed_pivot: Node3D = vslot.get("bed_pivot")
			if bed_pivot != null:
				for ch in bed_pivot.get_children():
					if ch is MeshInstance3D:
						var mat := (ch as MeshInstance3D).material_override
						if not (mat is StandardMaterial3D) or (mat as StandardMaterial3D).albedo_texture == null:
							return "Visible wagon bed MeshInstance3D is missing oak/timber albedo_texture."
						break

	var rb = reg.get("rage_bridge")
	var comp_spr: Sprite3D = st.get("_comp_spr")
	var cam: Camera3D = st.get("cam_3d")
	if rb != null and rb.is_player_driving() and comp_spr != null and comp_spr.visible and cam != null:
		var comp_px := cam.unproject_position(comp_spr.global_position)
		var boy_px := cam.unproject_position(boy_spr.global_position)
		var screen_d := comp_px.distance_to(boy_px)
		if screen_d < MIN_COMP_TO_BOY_SCREEN_PX:
			return "Mounted Hatchling overlaps Boy in screen space (dist=%.1fpx < %.1fpx)." % [screen_d, MIN_COMP_TO_BOY_SCREEN_PX]

	if shot_id == "rage_cart_crash_ragdoll_hd2d":
		var any_fire := false
		for fslot: Dictionary in rig.get("fires", []):
			var froot: Node3D = fslot.get("root")
			if froot != null and froot.visible:
				any_fire = true
				break
		if not any_fire:
			return "Crash shot has no visible 3D FireZone pool flame active."

	return ""
