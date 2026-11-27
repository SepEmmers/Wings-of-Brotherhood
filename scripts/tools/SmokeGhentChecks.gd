class_name SmokeGhentChecks
extends RefCounted

## Headless verification for The Grand Metropolis of Ghent (`ghent_city`, 5760x4320)
## and its 8-Wing Cutaway Interior Suite (`ghent_interiors`):
## - All 4 HD-2D Ghent presets load cleanly with zero errors
## - 48 scheduled citizens in living_routines & RAGE horses/wagons (when native active)
## - Bidirectional 1:1 portal symmetry: ghent_city <-> brabant_fens
## - All 8 cutaway interior wings load cleanly and have valid return spawns back to ghent_city

const GHENT_PRESETS := [
	"book2_ghent_sandbox",
	"book2_ghent_dragon_flight",
	"book2_ghent_vault_heist",
	"book2_ghent_tavern_interior",
]

const GHENT_INTERIOR_WINGS := [
	"tavern",
	"gravensteen",
	"ghent_vault",
	"st_bavo",
	"belfry",
	"vleeshuis",
	"foundry",
	"beguinage",
]


static func verify(main, fail_cb: Callable) -> bool:
	# 1. Verify all 4 Ghent presets load cleanly
	for pid: String in GHENT_PRESETS:
		main._playtest_jump_to(pid)
		main.ui.hide_all_overlays()
		if main.active_region == null or not is_instance_valid(main.active_region):
			fail_cb.call("SmokeGhentChecks preset '%s' failed to load active_region." % pid)
			return false
		main.active_region.step_region(0.05)

	# 2. Verify ghent_city living_routines (48 citizens) & RAGE vehicles (when native active)
	main._playtest_jump_to("book2_ghent_sandbox")
	main.ui.hide_all_overlays()
	var reg = main.active_region
	if reg == null or main.current_region_id != "ghent_city":
		fail_cb.call("SmokeGhentChecks failed to load ghent_city (got %s)." % str(main.current_region_id))
		return false

	var rt = reg.get("living_routines")
	if rt == null or rt.citizens.size() < 48:
		fail_cb.call("SmokeGhentChecks expected living_routines with >= 48 citizens in ghent_city (got %d)." % (rt.citizens.size() if rt != null else -1))
		return false
	for _step_i in range(4):
		rt.step(reg, 0.1, GameState.world_clock)

	var rb = reg.get("rage_bridge")
	if rb != null and rb.is_native_active():
		rb.step(0.016)
		if rb.get_vehicles_snapshot().is_empty():
			fail_cb.call("SmokeGhentChecks expected RAGE horses/wagons in ghent_city when native active.")
			return false

	# 3. Bidirectional 1:1 portal symmetry: ghent_city <-> brabant_fens
	var found_east := false
	for wp: Dictionary in reg.walk_portals:
		if str(wp.get("id", "")) == "ghent_east_brabant":
			found_east = true
			(wp["callback"] as Callable).call()
			break
	if not found_east or main.current_region_id != "brabant_fens":
		fail_cb.call("SmokeGhentChecks ghent_east_brabant portal did not transition to brabant_fens.")
		return false

	var found_west := false
	for wp2: Dictionary in main.active_region.walk_portals:
		if str(wp2.get("id", "")) == "brabant_west_ghent":
			found_west = true
			(wp2["callback"] as Callable).call()
			break
	if not found_west or main.current_region_id != "ghent_city":
		fail_cb.call("SmokeGhentChecks brabant_west_ghent return portal did not transition back to ghent_city.")
		return false

	# 4. Verify all 8 cutaway interior wings load cleanly and have valid return spawns to ghent_city
	var city_bounds := Rect2(Vector2.ZERO, Vector2(5760.0, 4320.0))
	for wid: String in GHENT_INTERIOR_WINGS:
		main.load_region("ghent_interiors", {"wing_id": wid, "entry_kind": "door", "hatched_state": true})
		main.ui.hide_all_overlays()
		var ireg = main.active_region
		if ireg == null or main.current_region_id != "ghent_interiors" or str(ireg.get("current_wing_id")) != wid:
			fail_cb.call("SmokeGhentChecks failed to load ghent_interiors wing '%s'." % wid)
			return false
		ireg.step_region(0.05)
		var rspawn = ireg.get("return_spawn")
		if not (rspawn is Vector2) or not is_finite((rspawn as Vector2).x) or not is_finite((rspawn as Vector2).y) or not city_bounds.has_point(rspawn as Vector2):
			fail_cb.call("SmokeGhentChecks wing '%s' has invalid return_spawn back to ghent_city: %s." % [wid, str(rspawn)])
			return false

	return true
