extends RefCounted

## Helper for HD-2D Ghent Metropolis (`ghent_city`) and Cutaway Interiors (`ghent_interiors`)
## visual audit screenshots in VisualAuditRunner.gd.


static func get_shot_defs(runner) -> Array[Dictionary]:
	return [
		{"id": "ghent_korenlei_quays_hd2d", "preset": "book2_ghent_sandbox", "setup": Callable(runner, "_setup_ghent_shot").bind("korenlei_quays")},
		{"id": "ghent_three_towers_hd2d", "preset": "book2_ghent_dragon_flight", "setup": Callable(runner, "_setup_ghent_shot").bind("three_towers")},
		{"id": "ghent_gravensteen_hd2d", "preset": "book2_ghent_sandbox", "setup": Callable(runner, "_setup_ghent_shot").bind("gravensteen")},
		{"id": "ghent_patershol_vrijdagmarkt_hd2d", "preset": "book2_ghent_sandbox", "setup": Callable(runner, "_setup_ghent_shot").bind("patershol_vrijdagmarkt")},
		{"id": "ghent_foundry_arena_hd2d", "preset": "book2_ghent_sandbox", "setup": Callable(runner, "_setup_ghent_shot").bind("foundry_arena")},
		{"id": "ghent_vault_docks_hd2d", "preset": "book2_ghent_vault_heist", "setup": Callable(runner, "_setup_ghent_shot").bind("vault_docks")},
		{"id": "ghent_interior_tavern_hd2d", "preset": "book2_ghent_tavern_interior", "setup": Callable(runner, "_setup_ghent_shot").bind("interior_tavern")},
		{"id": "ghent_interior_vault_hd2d", "preset": "book2_ghent_tavern_interior", "setup": Callable(runner, "_setup_ghent_shot").bind("interior_vault")},
		{"id": "ghent_interior_cathedral_hd2d", "preset": "book2_ghent_tavern_interior", "setup": Callable(runner, "_setup_ghent_shot").bind("interior_cathedral")},
	]


static func setup_shot(main, mode: String) -> void:
	main.ui.hide_all_overlays()
	GameState.hd2d_mode_enabled = true
	var reg = main.active_region
	if reg == null:
		return

	match mode:
		"korenlei_quays":
			GameState.world_clock.reset(10.5, 0, true)
			_place_hero(main, Vector2(2720.0, 1740.0), Vector2.DOWN)
			_step_city_and_orbit(reg, -14.0, 31.0, 26.0)
		"three_towers":
			GameState.world_clock.reset(11.0, 0, true)
			_place_hero(main, Vector2(3040.0, 2560.0), Vector2.UP)
			_step_city_and_orbit(reg, -18.0, 32.0, 32.0)
		"gravensteen":
			GameState.world_clock.reset(11.5, 0, true)
			_place_hero(main, Vector2(736.0, 960.0), Vector2.UP)
			_step_city_and_orbit(reg, -12.0, 33.0, 30.0)
		"patershol_vrijdagmarkt":
			GameState.world_clock.reset(12.0, 0, true)
			_place_hero(main, Vector2(3620.0, 620.0), Vector2.RIGHT)
			_step_city_and_orbit(reg, 16.0, 31.0, 27.0)
		"foundry_arena":
			GameState.world_clock.reset(14.5, 0, true)
			_place_hero(main, Vector2(1010.0, 3320.0), Vector2.DOWN)
			_step_city_and_orbit(reg, -14.0, 32.0, 29.0)
		"vault_docks":
			GameState.world_clock.reset(16.5, 0, true)
			_place_hero(main, Vector2(4520.0, 3560.0), Vector2.RIGHT)
			_step_city_and_orbit(reg, -16.0, 32.0, 29.0)
		"interior_tavern":
			_load_interior_wing(main, "tavern", -12.0, 36.0, 16.5)
		"interior_vault":
			_load_interior_wing(main, "ghent_vault", -14.0, 36.0, 17.0)
		"interior_cathedral":
			_load_interior_wing(main, "st_bavo", 0.0, 35.0, 18.0)


static func _place_hero(main, pos: Vector2, facing: Vector2) -> void:
	main.player.position = pos
	main.player.facing = facing
	if main.companion != null:
		main.companion.global_position = pos - facing * 32.0 + Vector2(-24.0, 8.0)


static func _step_city_and_orbit(reg, yaw: float, pitch: float, dist: float) -> void:
	var rt = reg.get("living_routines")
	if rt != null:
		for _i in range(4):
			rt.step(reg, 0.1, GameState.world_clock)
	var rb = reg.get("rage_bridge")
	if rb != null and rb.is_native_active():
		rb.step(0.016)
	var st = reg.get("hd2d_stage")
	if st != null:
		st.set_orbit(yaw, pitch, dist)
		st.snap_camera()
		st.step(0.016, 1.5)


static func _load_interior_wing(main, wing_id: String, yaw: float, pitch: float, dist: float) -> void:
	main.load_region("ghent_interiors", {"wing_id": wing_id, "entry_kind": "door", "hatched_state": true, "force_hd2d": true})
	main.ui.hide_all_overlays()
	var ireg = main.active_region
	if ireg == null:
		return
	var st = ireg.get("hd2d_stage")
	if st != null:
		st.set_orbit(yaw, pitch, dist)
		st.snap_camera()
		st.step(0.016, 1.2)
