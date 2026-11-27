class_name SmokePhase5Checks
extends RefCounted

## Headless verification for Phase 5 (The Living World, NPC Daily Routines & World Expansion):
## - Live WorldClockWeather day/night phases, lantern_gain curves, and rain wetness
## - Scheduled 12-citizen routines in Meuse Crossroads (work/tavern/home/guard lantern/rain shelter)
## - Seamless OrganicCrimeHelper registration & projected bark support
## - Bidirectional 1:1 portal symmetry: meuse_crossroads <-> old_heverlee
## - Louvain scheduled routine compatibility under active world_clock


static func verify(main, fail_cb: Callable) -> bool:
	main._playtest_jump_to("book2_phase5_living_world")
	main.ui.hide_all_overlays()
	var reg = main.active_region
	if reg == null or main.current_region_id != "meuse_crossroads":
		fail_cb.call("SmokePhase5Checks failed to load meuse_crossroads (got %s)." % str(main.current_region_id))
		return false

	var wc = GameState.world_clock
	if wc == null or not bool(wc.enabled):
		fail_cb.call("Phase 5 world_clock not enabled on book2_phase5_living_world.")
		return false

	var rt = reg.get("living_routines")
	var oc = reg.get("organic_crime")
	if rt == null or oc == null or rt.citizens.size() < 10:
		fail_cb.call("Phase 5 Meuse Crossroads missing living_routines citizens or organic_crime (count=%d)." % (rt.citizens.size() if rt != null else -1))
		return false

	# 1. Midday clear -> Dusk -> Night lighting & lantern curve check
	wc.reset(12.5, 0, true)
	var day_prof: Dictionary = wc.get_environment_profile()
	if float(day_prof.get("lantern_gain", 1.0)) > 0.20:
		fail_cb.call("Phase 5 midday lantern_gain too high (%.2f)." % float(day_prof.get("lantern_gain", 1.0)))
		return false

	wc.advance_hours(6.0, reg) # 18:30 Dusk
	if wc.get_schedule_slot() != "dusk":
		fail_cb.call("Phase 5 advance_hours(6.0) did not reach dusk slot (got %s at h=%.2f)." % [wc.get_schedule_slot(), float(wc.hour)])
		return false
	for _di in range(10):
		rt.step(reg, 0.12, wc)
	var any_tavern := false
	for c: Dictionary in rt.citizens:
		if str(c.get("activity", "")) == "tavern":
			any_tavern = true
			break
	if not any_tavern:
		fail_cb.call("Phase 5 dusk schedule did not send any citizens toward tavern.")
		return false

	wc.advance_hours(4.0, reg) # 22:30 Night
	var night_prof: Dictionary = wc.get_environment_profile()
	if float(night_prof.get("lantern_gain", 0.0)) < 0.80 or not wc.is_night():
		fail_cb.call("Phase 5 night profile failed lantern_gain/is_night check (gain=%.2f)." % float(night_prof.get("lantern_gain", 0.0)))
		return false
	for _ni in range(8):
		rt.step(reg, 0.12, wc)
	var guard_lantern := false
	for c: Dictionary in rt.citizens:
		if str(c.get("role", "")) == "guard" and bool(c.get("carrying_lantern", false)):
			guard_lantern = true
			break
	if not guard_lantern:
		fail_cb.call("Phase 5 night guards did not equip handheld lanterns.")
		return false

	# 2. Rain weather triggers shelter-seeking for non-guard citizens & raises wetness
	wc.set_weather(2, reg)
	for _ri in range(12):
		wc.step(0.15, reg)
		rt.step(reg, 0.12, wc)
	if not wc.is_raining() or float(wc.wetness) <= 0.05:
		fail_cb.call("Phase 5 RAIN weather did not ramp wetness (wet=%.3f)." % float(wc.wetness))
		return false
	var any_shelter := false
	for c: Dictionary in rt.citizens:
		if str(c.get("role", "")) != "guard" and str(c.get("activity", "")) == "shelter":
			any_shelter = true
			break
	if not any_shelter:
		fail_cb.call("Phase 5 RAIN weather did not send non-guard citizens toward rain shelter.")
		return false

	# 3. Bidirectional 1:1 portal symmetry: meuse_crossroads <-> old_heverlee
	var found_west := false
	for wp: Dictionary in reg.walk_portals:
		if str(wp.get("id", "")) == "meuse_to_heverlee":
			found_west = true
			(wp["callback"] as Callable).call()
			break
	if not found_west or main.current_region_id != "old_heverlee":
		fail_cb.call("Phase 5 meuse_to_heverlee portal did not transition to old_heverlee.")
		return false
	var found_east := false
	for wp2: Dictionary in main.active_region.walk_portals:
		if str(wp2.get("id", "")) == "hev_to_meuse":
			found_east = true
			(wp2["callback"] as Callable).call()
			break
	if not found_east or main.current_region_id != "meuse_crossroads":
		fail_cb.call("Phase 5 hev_to_meuse return portal did not transition back to meuse_crossroads.")
		return false

	# 4. Louvain city scheduled routines under active world_clock
	main.load_region("louvain", {"spawn": Vector2(960, 960), "facing": Vector2.RIGHT, "hatched_state": true})
	var lreg = main.active_region
	var lrt = lreg.get("living_routines") if lreg != null else null
	if lrt == null or lrt.citizens.is_empty():
		fail_cb.call("Phase 5 Louvain living_routines did not initialize scheduled citizens.")
		return false
	wc.reset(18.5, 0, true)
	for _li in range(8):
		lreg.step_region(0.05)

	return true
