class_name FarmHomesteadManager
extends RefCounted

## Milestone F1 Brabant Farmstead manager: handles persistent crop plot lifecycle,
## dragon [R] char-fertilization (2x growth) & crow-roasting, rest growth ticks,
## and Seed/Harvest Ledger market operations cleanly outside BrabantFensRegion.gd.

const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")

const HENDRIK_SHINY_LABELS: Array[String] = [
	"Tarnished Guild Spoon",
	"Bailiff's Brass Buckle",
	"Smuggled Silver Thimble",
	"Gilded Toll-Gate Coin",
	"Monk's Dropped Candlestick",
]

var crow_spawn_timer: float = 48.0
var _label_sync_t: float = 0.0


func sync_on_enter(region) -> void:
	if not GameState.post_leuven_flipped:
		return
	GameState.ensure_farm_initialized()
	var auto := _ensure_auto_state()
	if GameState.world_clock != null and bool(GameState.world_clock.enabled):
		var prev_day := int(auto.get("last_clock_day", -1))
		var prev_hour := float(auto.get("last_clock_hour", -1.0))
		var cur_day := int(GameState.world_clock.day)
		var cur_hour := float(GameState.world_clock.hour)
		if prev_day >= 0 and prev_hour >= 0.0:
			var elapsed_hours := float(cur_day - prev_day) * 24.0 + (cur_hour - prev_hour)
			if elapsed_hours > 0.02:
				var tscale := maxf(0.01, float(GameState.world_clock.time_scale))
				var catchup_sec := clampf(elapsed_hours / tscale, 0.0, 240.0)
				if catchup_sec >= 0.5:
					step_automation(catchup_sec, region, true)
		auto["last_clock_day"] = cur_day
		auto["last_clock_hour"] = cur_hour
	sync_interactable_labels(region)


func step(region, delta: float) -> void:
	if not GameState.post_leuven_flipped:
		return
	if GameState.farm_plots.is_empty():
		GameState.ensure_farm_initialized()
	_ensure_auto_state()
	if GameState.farm_rest_cooldown_t > 0.0:
		GameState.farm_rest_cooldown_t = maxf(0.0, GameState.farm_rest_cooldown_t - delta)
	var wheel_mult := 2.0 if is_station_built("great_waterwheel") else 1.0
	var any_ripened := false
	for plot: Dictionary in GameState.farm_plots:
		if str(plot.get("state", "")) != "planted":
			continue
		var crop := FarmCatalogScript.get_crop(str(plot.get("crop_id", "")))
		var grow_sec := maxf(1.0, float(crop.get("grow_sec", 150.0)))
		var mult := (2.0 if bool(plot.get("charred", false)) else 1.0) * wheel_mult
		if bool(plot.get("has_crow", false)):
			mult *= 0.20
		var ng := minf(1.0, float(plot.get("growth", 0.0)) + (delta * mult) / grow_sec)
		plot["growth"] = ng
		if ng >= 1.0:
			plot["state"] = "ripe"
			plot["has_crow"] = false
			any_ripened = true
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(Vector2(plot["pos"]), Color(1.0, 0.88, 0.36), 10)
	if any_ripened:
		SoundManager.play_chime()
		GameState.emit_signal("state_updated")
		sync_interactable_labels(region)

	step_automation(delta, region, false)

	crow_spawn_timer -= delta
	if crow_spawn_timer <= 0.0:
		crow_spawn_timer = randf_range(45.0, 70.0)
		_try_spawn_crow()

	_label_sync_t -= delta
	if _label_sync_t <= 0.0:
		_label_sync_t = 0.5
		sync_interactable_labels(region)


func _try_spawn_crow() -> void:
	var active_crows := 0
	var candidates: Array[Dictionary] = []
	for plot: Dictionary in GameState.farm_plots:
		if bool(plot.get("has_crow", false)):
			active_crows += 1
		elif str(plot.get("state", "")) == "planted":
			candidates.append(plot)
	if active_crows < 2 and not candidates.is_empty():
		var pick: Dictionary = candidates[randi() % candidates.size()]
		pick["has_crow"] = true


func advance_growth_on_rest(region, seconds: float = 25.0) -> int:
	if not GameState.post_leuven_flipped:
		return 0
	GameState.ensure_farm_initialized()
	_ensure_auto_state()
	var wheel_mult := 2.0 if is_station_built("great_waterwheel") else 1.0
	var ripened := 0
	for plot: Dictionary in GameState.farm_plots:
		if str(plot.get("state", "")) != "planted":
			continue
		var crop := FarmCatalogScript.get_crop(str(plot.get("crop_id", "")))
		var grow_sec := maxf(1.0, float(crop.get("grow_sec", 150.0)))
		var mult := (2.0 if bool(plot.get("charred", false)) else 1.0) * wheel_mult
		if bool(plot.get("has_crow", false)):
			mult *= 0.20
		var ng := minf(1.0, float(plot.get("growth", 0.0)) + (seconds * mult) / grow_sec)
		plot["growth"] = ng
		if ng >= 1.0:
			plot["state"] = "ripe"
			plot["has_crow"] = false
			ripened += 1
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(Vector2(plot["pos"]), Color(1.0, 0.88, 0.36), 10)
	step_automation(seconds, region, true)
	sync_interactable_labels(region)
	if ripened > 0:
		GameState.emit_signal("state_updated")
	return ripened


func sync_interactable_labels(region) -> void:
	if region == null:
		return
	for item: Dictionary in region.interactables:
		var iid := str(item.get("id", ""))
		if iid.begins_with("farm_plot_"):
			var idx := int(iid.trim_prefix("farm_plot_"))
			if idx >= 0 and idx < GameState.farm_plots.size():
				item["name"] = get_plot_prompt(GameState.farm_plots[idx], idx)


func get_plot_prompt(plot: Dictionary, plot_idx: int = -1) -> String:
	var st := str(plot.get("state", "untilled"))
	if st == "locked" or not bool(plot.get("unlocked", true)):
		var cost := FarmCatalogScript.get_plot_unlock_cost(plot_idx)
		return "Clear Overgrown Bed (%d Gr)" % cost
	if st == "untilled":
		return "Till Fen Soil"
	if st == "tilled":
		var sid := get_active_plant_seed()
		if sid == "":
			return "Open Seed Ledger (No Seeds)"
		var cname := str(FarmCatalogScript.get_crop(sid).get("name", sid))
		var cnt := int(GameState.farm_seeds.get(sid, 0))
		return "Plant %s (%d left)" % [cname, cnt]
	var c_info := FarmCatalogScript.get_crop(str(plot.get("crop_id", "")))
	var cname := str(c_info.get("name", "Crop"))
	if st == "ripe":
		return "Harvest %s!" % cname
	if bool(plot.get("has_crow", false)):
		return "Shoo Crow (or [R] Roast!)"
	var pct := int(round(float(plot.get("growth", 0.0)) * 100.0))
	var char_tag := " (Char 2x)" if bool(plot.get("charred", false)) else ""
	return "%s %d%%%s" % [cname, pct, char_tag]


static func get_active_plant_seed() -> String:
	var sel := GameState.farm_selected_seed
	if int(GameState.farm_seeds.get(sel, 0)) > 0:
		return sel
	for cid: String in FarmCatalogScript.CROP_ORDER:
		if int(GameState.farm_seeds.get(cid, 0)) > 0:
			GameState.farm_selected_seed = cid
			return cid
	return ""


func interact_plot(region, plot_idx: int) -> Dictionary:
	if not GameState.post_leuven_flipped:
		return {"ok": false}
	GameState.ensure_farm_initialized()
	if plot_idx < 0 or plot_idx >= GameState.farm_plots.size():
		return {"ok": false}
	var plot: Dictionary = GameState.farm_plots[plot_idx]
	var ppos := Vector2(plot["pos"])
	var st := str(plot.get("state", "untilled"))

	if st == "locked" or not bool(plot.get("unlocked", true)):
		var cost := FarmCatalogScript.get_plot_unlock_cost(plot_idx)
		if GameState.player_coins >= cost:
			GameState.player_coins -= cost
			plot["unlocked"] = true
			plot["state"] = "untilled"
			SoundManager.play_chime()
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(ppos, Color(0.56, 0.84, 0.44), 14)
			sync_interactable_labels(region)
			GameState.emit_signal("state_updated")
			return {"ok": true, "action": "unlocked"}
		if region != null and region.ui != null and region.ui.has_method("open_farm_ledger"):
			region.ui.open_farm_ledger(0)
		return {"ok": false, "action": "locked"}

	if st == "untilled":
		plot["state"] = "tilled"
		SoundManager.play_hit()
		if region != null and region.has_method("_spawn_fx"):
			region._spawn_fx(ppos, Color(0.54, 0.38, 0.24), 10)
		sync_interactable_labels(region)
		GameState.emit_signal("state_updated")
		return {"ok": true, "action": "tilled"}

	if st == "tilled":
		var sid := get_active_plant_seed()
		if sid == "":
			if region != null and region.ui != null and region.ui.has_method("open_farm_ledger"):
				region.ui.open_farm_ledger()
			return {"ok": false, "action": "no_seeds"}
		GameState.farm_seeds[sid] = maxi(0, int(GameState.farm_seeds.get(sid, 0)) - 1)
		plot["state"] = "planted"
		plot["crop_id"] = sid
		plot["growth"] = 0.0
		plot["has_crow"] = false
		SoundManager.play_chime()
		if region != null and region.has_method("_spawn_fx"):
			region._spawn_fx(ppos, Color(0.56, 0.88, 0.44), 10)
		sync_interactable_labels(region)
		GameState.emit_signal("state_updated")
		return {"ok": true, "action": "planted", "crop_id": sid}

	if st == "planted":
		if bool(plot.get("has_crow", false)):
			plot["has_crow"] = false
			SoundManager.play_hatch_chirp()
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(ppos + Vector2(0, -8), Color(0.24, 0.26, 0.34), 12)
			sync_interactable_labels(region)
			return {"ok": true, "action": "shoo_crow"}
		return {"ok": false, "action": "growing"}

	if st == "ripe":
		var cid := str(plot.get("crop_id", "turnip"))
		var crop := FarmCatalogScript.get_crop(cid)
		var qty := int(crop.get("yield", 1))
		var bonus_bond := int(crop.get("bond_bonus", 0))
		GameState.farm_harvest[cid] = int(GameState.farm_harvest.get(cid, 0)) + qty
		GameState.farm_crops_harvested += qty
		plot["state"] = "tilled"
		plot["crop_id"] = ""
		plot["growth"] = 0.0
		plot["charred"] = false
		plot["has_crow"] = false
		if bonus_bond > 0:
			GameState.add_dragon_bond(bonus_bond)
		SoundManager.play_chime()
		if region != null:
			if region.has_method("_spawn_fx"):
				region._spawn_fx(ppos, Color(0.98, 0.84, 0.36), 16)
			if region.ui != null:
				region.ui.pulse_hud_icon("bag")
		sync_interactable_labels(region)
		GameState.emit_signal("state_updated")
		return {"ok": true, "action": "harvested", "crop_id": cid, "qty": qty}

	return {"ok": false}


func shoo_crows_near(region, tip_pos: Vector2, radius: float = 52.0) -> bool:
	if not GameState.post_leuven_flipped:
		return false
	var any := false
	for plot: Dictionary in GameState.farm_plots:
		if bool(plot.get("has_crow", false)) and Vector2(plot["pos"]).distance_to(tip_pos) <= radius:
			plot["has_crow"] = false
			any = true
			SoundManager.play_hatch_chirp()
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(Vector2(plot["pos"]) + Vector2(0, -8), Color(0.24, 0.26, 0.34), 12)
	if any:
		sync_interactable_labels(region)
	return any


func find_dragon_farm_target(origin: Vector2, target_pos: Vector2, ppos: Vector2) -> Dictionary:
	if not GameState.post_leuven_flipped:
		return {}
	GameState.ensure_farm_initialized()
	var best_crow: Dictionary = {}
	var best_crow_d := 9999.0
	var best_soil: Dictionary = {}
	var best_soil_d := 9999.0
	for plot: Dictionary in GameState.farm_plots:
		var pp := Vector2(plot["pos"])
		var d := minf(origin.distance_to(pp), minf(ppos.distance_to(pp), target_pos.distance_to(pp)))
		if d > 118.0:
			continue
		var dir_v := (ppos - pp).normalized() if ppos.distance_to(pp) > 1.0 else Vector2.DOWN
		if bool(plot.get("has_crow", false)) and d < best_crow_d:
			best_crow_d = d
			best_crow = {"kind": "ember_puff", "target_pos": pp, "stand_pos": pp + dir_v * 36.0}
		elif str(plot.get("state", "")) in ["tilled", "planted"] and not bool(plot.get("charred", false)) and d < best_soil_d:
			best_soil_d = d
			best_soil = {"kind": "ember_puff", "target_pos": pp, "stand_pos": pp + dir_v * 36.0}
	if not best_crow.is_empty():
		return best_crow
	if not best_soil.is_empty():
		return best_soil
	if is_station_built("copper_boiler_still"):
		var bpos := FarmCatalogScript.BOILER_STILL_POS
		var bd := minf(origin.distance_to(bpos), minf(ppos.distance_to(bpos), target_pos.distance_to(bpos)))
		var auto := _ensure_auto_state()
		if bd <= 130.0 and float(auto.get("boiler_fired_t", 0.0)) <= 8.0:
			var bdir := (ppos - bpos).normalized() if ppos.distance_to(bpos) > 1.0 else Vector2.LEFT
			return {"kind": "ember_puff", "target_pos": bpos, "stand_pos": bpos + bdir * 42.0}
	return {}


func apply_dragon_ember(region, origin: Vector2, target_pos: Vector2) -> bool:
	if not GameState.post_leuven_flipped:
		return false
	GameState.ensure_farm_initialized()
	var hit_any := false
	var roasted_crow := false
	for plot: Dictionary in GameState.farm_plots:
		var pp := Vector2(plot["pos"])
		if pp.distance_to(target_pos) > 78.0 and pp.distance_to(origin) > 84.0:
			continue
		var plot_hit := false
		if bool(plot.get("has_crow", false)):
			plot["has_crow"] = false
			GameState.farm_crows_roasted += 1
			GameState.raw_rations += 1
			var prev_sup := GameState.suppress_item_banner
			GameState.suppress_item_banner = true
			GameState.add_item("Raw River Ration")
			GameState.suppress_item_banner = prev_sup
			roasted_crow = true
			plot_hit = true
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(pp + Vector2(0, -10), Color(0.98, 0.56, 0.22), 18)
		if str(plot.get("state", "")) in ["tilled", "planted"] and not bool(plot.get("charred", false)):
			plot["charred"] = true
			plot_hit = true
			if str(plot.get("state", "")) == "planted":
				var ng := minf(1.0, float(plot.get("growth", 0.0)) + 0.05)
				plot["growth"] = ng
				if ng >= 1.0:
					plot["state"] = "ripe"
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(pp, Color(0.98, 0.72, 0.26), 14)
		if plot_hit:
			hit_any = true
	if is_station_built("copper_boiler_still"):
		var bpos := FarmCatalogScript.BOILER_STILL_POS
		if bpos.distance_to(target_pos) <= 95.0 or bpos.distance_to(origin) <= 95.0:
			if fire_boiler_with_dragon(region):
				hit_any = true
	if hit_any:
		SoundManager.play_campfire_warm()
		if roasted_crow:
			SoundManager.play_dragon_purr()
		sync_interactable_labels(region)
		GameState.emit_signal("state_updated")
		if region != null and region.ui != null:
			region.ui.refresh_hud()
	return hit_any


static func get_unlocked_plot_count() -> int:
	GameState.ensure_farm_initialized()
	var cnt := 0
	for p: Dictionary in GameState.farm_plots:
		if bool(p.get("unlocked", true)) and str(p.get("state", "")) != "locked":
			cnt += 1
	return cnt


static func get_next_locked_plot_index() -> int:
	GameState.ensure_farm_initialized()
	for i in range(GameState.farm_plots.size()):
		var p: Dictionary = GameState.farm_plots[i]
		if not bool(p.get("unlocked", true)) or str(p.get("state", "")) == "locked":
			return i
	return -1


static func get_next_plot_unlock_cost() -> int:
	var idx := get_next_locked_plot_index()
	return FarmCatalogScript.get_plot_unlock_cost(idx) if idx >= 0 else 0


static func unlock_next_plot() -> bool:
	var idx := get_next_locked_plot_index()
	if idx < 0:
		return false
	var cost := FarmCatalogScript.get_plot_unlock_cost(idx)
	if GameState.player_coins < cost:
		return false
	GameState.player_coins -= cost
	GameState.farm_plots[idx]["unlocked"] = true
	GameState.farm_plots[idx]["state"] = "untilled"
	GameState.emit_signal("state_updated")
	return true


static func buy_seed(crop_id: String, qty: int = 1) -> bool:
	if qty <= 0:
		return false
	var crop := FarmCatalogScript.get_crop(crop_id)
	if crop.is_empty():
		return false
	var total_cost := int(crop.get("seed_cost", 999)) * qty
	if GameState.player_coins < total_cost:
		return false
	GameState.player_coins -= total_cost
	GameState.farm_seeds[crop_id] = int(GameState.farm_seeds.get(crop_id, 0)) + qty
	GameState.farm_selected_seed = crop_id
	GameState.emit_signal("state_updated")
	return true


static func select_seed(crop_id: String) -> void:
	if FarmCatalogScript.CROPS.has(crop_id):
		GameState.farm_selected_seed = crop_id
		GameState.emit_signal("state_updated")


static func sell_crop(crop_id: String) -> int:
	var count := int(GameState.farm_harvest.get(crop_id, 0))
	if count <= 0:
		return 0
	var price := int(FarmCatalogScript.get_crop(crop_id).get("sell_price", 0))
	var earned := count * price
	GameState.farm_harvest[crop_id] = 0
	GameState.player_coins += earned
	GameState.farm_total_earned += earned
	GameState.emit_signal("state_updated")
	return earned


static func sell_all_harvest() -> int:
	var total := 0
	for cid: String in FarmCatalogScript.CROP_ORDER:
		var cnt := int(GameState.farm_harvest.get(cid, 0))
		if cnt > 0:
			var price := int(FarmCatalogScript.get_crop(cid).get("sell_price", 0))
			total += cnt * price
			GameState.farm_harvest[cid] = 0
	if total > 0:
		GameState.player_coins += total
		GameState.farm_total_earned += total
		GameState.emit_signal("state_updated")
	return total


static func pack_turnip_ration() -> bool:
	var count := int(GameState.farm_harvest.get("turnip", 0))
	if count < 2:
		return false
	GameState.farm_harvest["turnip"] = count - 2
	GameState.raw_rations += 1
	var prev_sup := GameState.suppress_item_banner
	GameState.suppress_item_banner = true
	GameState.add_item("Raw River Ration")
	GameState.suppress_item_banner = prev_sup
	GameState.emit_signal("state_updated")
	return true


static func get_total_harvest_value() -> int:
	var total := 0
	for cid: String in FarmCatalogScript.CROP_ORDER:
		var cnt := int(GameState.farm_harvest.get(cid, 0))
		if cnt > 0:
			total += cnt * int(FarmCatalogScript.get_crop(cid).get("sell_price", 0))
	return total


# ── Phase 4 Medieval-Dragon Automation & Syndicate Loop ─────────────────────

static func _ensure_auto_state() -> Dictionary:
	GameState.ensure_farm_initialized()
	if not GameState.farm_produce.has("_auto") or not (GameState.farm_produce["_auto"] is Dictionary):
		GameState.farm_produce["_auto"] = {
			"built": {
				"great_waterwheel": false,
				"copper_boiler_still": false,
				"rope_pulley_conveyor": false,
				"slacker_brewery_hand": false,
			},
			"boiler_progress": 0.0,
			"boiler_fired_t": 0.0,
			"pulley_timer": 0.0,
			"hendrik_timer": 0.0,
			"hendrik_cycles": 0,
			"moonshine_casks": 0,
			"stored_coins": 0,
			"total_casks_brewed": 0,
			"total_pulley_hauled": 0,
			"total_shinies_deposited": 0,
			"last_clock_day": -1,
			"last_clock_hour": -1.0,
		}
	var auto: Dictionary = GameState.farm_produce["_auto"]
	if not auto.has("built") or not (auto["built"] is Dictionary):
		auto["built"] = {}
	var built: Dictionary = auto["built"]
	for sid: String in FarmCatalogScript.AUTOMATION_ORDER:
		if not built.has(sid):
			built[sid] = false
	return auto


static func is_caper_complete(caper_id: String) -> bool:
	if caper_id.is_empty() or GameState == null:
		return false
	return GameState.has_method("is_caper_complete") and bool(GameState.call("is_caper_complete", caper_id))


static func is_station_built(station_id: String) -> bool:
	var auto := _ensure_auto_state()
	var built: Dictionary = auto.get("built", {})
	return bool(built.get(station_id, false))


static func get_station_unlock_status(station_id: String) -> Dictionary:
	var spec: Dictionary = FarmCatalogScript.get_station(station_id)
	var caper_states := {}
	for cid_v in spec.get("unlock_capers", []):
		var cid := str(cid_v)
		caper_states[cid] = is_caper_complete(cid)
	return FarmCatalogScript.get_station_unlock_status(
		station_id,
		get_unlocked_plot_count(),
		int(GameState.farm_hoard_value),
		caper_states
	)


static func build_station(station_id: String, region = null) -> Dictionary:
	if not GameState.post_leuven_flipped:
		return {"ok": false, "reason": "Farmstead not claimed"}
	var auto := _ensure_auto_state()
	var spec := FarmCatalogScript.get_station(station_id)
	if spec.is_empty():
		return {"ok": false, "reason": "Unknown station"}
	if is_station_built(station_id):
		return {"ok": false, "reason": "Already built"}
	var status := get_station_unlock_status(station_id)
	if not bool(status.get("unlocked", false)):
		return {"ok": false, "reason": str(status.get("lock_reason", "Locked"))}
	var cost := int(status.get("cost", spec.get("cost", 0)))
	if GameState.player_coins < cost:
		return {"ok": false, "reason": "Need %d Groschen" % cost}

	GameState.player_coins -= cost
	auto["built"][station_id] = true
	if station_id == "copper_boiler_still":
		auto["boiler_fired_t"] = 30.0
	SoundManager.play_chime()
	if station_id == "copper_boiler_still":
		SoundManager.play_dragon_purr()
	if region != null and region.has_method("_spawn_fx"):
		region._spawn_fx(Vector2(spec.get("pos", FarmCatalogScript.SEED_SHED_POS)), Color(0.98, 0.82, 0.34), 20)
	GameState.emit_signal("state_updated")
	return {"ok": true, "station_id": station_id, "cost": cost}


static func fire_boiler_with_dragon(region = null) -> bool:
	if not is_station_built("copper_boiler_still"):
		return false
	var auto := _ensure_auto_state()
	auto["boiler_fired_t"] = 45.0
	auto["boiler_progress"] = minf(1.5, float(auto.get("boiler_progress", 0.0)) + 0.25)
	if region != null and region.has_method("_spawn_fx"):
		region._spawn_fx(FarmCatalogScript.BOILER_STILL_POS + Vector2(0, -10), Color(1.0, 0.56, 0.18), 20)
	SoundManager.play_campfire_warm()
	SoundManager.play_dragon_purr()
	GameState.emit_signal("state_updated")
	return true


func step_automation(delta: float, region = null, offline_catchup: bool = false) -> void:
	if delta <= 0.0 or not GameState.post_leuven_flipped:
		return
	var auto := _ensure_auto_state()
	if GameState.world_clock != null and bool(GameState.world_clock.enabled):
		auto["last_clock_day"] = int(GameState.world_clock.day)
		auto["last_clock_hour"] = float(GameState.world_clock.hour)

	var built: Dictionary = auto["built"]
	var wheel_built := bool(built.get("great_waterwheel", false))
	var boiler_built := bool(built.get("copper_boiler_still", false))
	var pulley_built := bool(built.get("rope_pulley_conveyor", false))
	var hendrik_built := bool(built.get("slacker_brewery_hand", false))

	var torque_mult := 1.60 if wheel_built else 1.0
	var changed := false

	# 1. Overhead Rope-Pulley Chute: auto-harvest ripe crops, feed boiler mash, & replant seeds
	if pulley_built:
		var pt := float(auto.get("pulley_timer", 0.0)) + delta * torque_mult
		var pulley_guard := 0
		while pt >= 3.6 and pulley_guard < 16:
			pt -= 3.6
			pulley_guard += 1
			if _pulley_harvest_one_ripe_plot(auto, boiler_built, region, offline_catchup):
				changed = true
		auto["pulley_timer"] = pt

	# 2. Dragon-Fired Copper Boiler Still: brews high-value Brabant Fen-Moonshine casks
	var fired_t := maxf(0.0, float(auto.get("boiler_fired_t", 0.0)) - delta)
	auto["boiler_fired_t"] = fired_t
	if boiler_built:
		var heat_mult := 2.40 if fired_t > 0.0 else (1.25 if GameState.active_companion_stage >= 2 else 1.0)
		var brew_sec := 28.0
		var bp := float(auto.get("boiler_progress", 0.0)) + (delta * torque_mult * heat_mult) / brew_sec
		var brew_guard := 0
		while bp >= 1.0 and brew_guard < 12:
			bp -= 1.0
			brew_guard += 1
			var casks := int(auto.get("moonshine_casks", 0))
			if casks < 24:
				var batch := 1
				if int(GameState.farm_harvest.get("hops", 0)) > 0:
					GameState.farm_harvest["hops"] = int(GameState.farm_harvest["hops"]) - 1
					batch = 2
				elif int(GameState.farm_harvest.get("barley", 0)) > 0:
					GameState.farm_harvest["barley"] = int(GameState.farm_harvest["barley"]) - 1
					batch = 2
				var added := mini(24 - casks, batch)
				auto["moonshine_casks"] = casks + added
				auto["total_casks_brewed"] = int(auto.get("total_casks_brewed", 0)) + added
				changed = true
				if not offline_catchup and region != null and region.has_method("_spawn_fx"):
					region._spawn_fx(FarmCatalogScript.BOILER_STILL_POS + Vector2(0, -14), Color(0.98, 0.72, 0.28), 10)
		auto["boiler_progress"] = clampf(bp, 0.0, 0.999)

	# 3. Lazy Hendrik ("slacker_brewery_hand"): passive smuggling proceeds + shiny hoard drops
	if hendrik_built:
		var smuggle_done := is_caper_complete("bruges_moonshine_smuggle")
		var bull_done := is_caper_complete("prize_bull_heist")
		var unit_price := FarmCatalogScript.get_moonshine_unit_price(smuggle_done)
		var hendrik_speed := 1.25 if wheel_built else 1.0
		var ht := float(auto.get("hendrik_timer", 0.0)) + (delta * hendrik_speed) / 16.0
		var h_guard := 0
		while ht >= 1.0 and h_guard < 10:
			ht -= 1.0
			h_guard += 1
			var cyc := int(auto.get("hendrik_cycles", 0)) + 1
			auto["hendrik_cycles"] = cyc
			var stipend := 12 + (8 if smuggle_done else 0) + (4 if bull_done else 0)
			# Skim 1 unit of barn produce when available
			for pid: String in ["milk", "eggs", "wool", "pork"]:
				if int(GameState.farm_produce.get(pid, 0)) > 0:
					GameState.farm_produce[pid] = int(GameState.farm_produce[pid]) - 1
					stipend += int(FarmCatalogScript.PRODUCE_INFO.get(pid, {}).get("sell_price", 10))
					break
			# Fence surplus moonshine casks into passive payout when 2+ casks are stacked
			if int(auto.get("moonshine_casks", 0)) >= 2:
				auto["moonshine_casks"] = int(auto["moonshine_casks"]) - 1
				stipend += unit_price
			auto["stored_coins"] = mini(4000, int(auto.get("stored_coins", 0)) + stipend)
			# Drop shiny trinkets straight into the Dragon's Hoard every 2nd cycle
			if cyc % 2 == 0:
				var sval := 14 if bull_done else 10
				var label := HENDRIK_SHINY_LABELS[(cyc / 2) % HENDRIK_SHINY_LABELS.size()]
				GameState.add_hoard_value(sval, label)
				auto["total_shinies_deposited"] = int(auto.get("total_shinies_deposited", 0)) + sval
			changed = true
			if not offline_catchup and region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(FarmCatalogScript.HENDRIK_POS + Vector2(0, -10), Color(0.98, 0.86, 0.34), 8)
		auto["hendrik_timer"] = clampf(ht, 0.0, 0.999)

	if changed:
		GameState.emit_signal("state_updated")


func _pulley_harvest_one_ripe_plot(auto: Dictionary, boiler_built: bool, region, offline_catchup: bool) -> bool:
	for plot: Dictionary in GameState.farm_plots:
		if str(plot.get("state", "")) != "ripe":
			continue
		var cid := str(plot.get("crop_id", "turnip"))
		var crop := FarmCatalogScript.get_crop(cid)
		var qty := int(crop.get("yield", 1))
		var bonus_bond := int(crop.get("bond_bonus", 0))
		var to_barn := qty
		if boiler_built and cid in ["turnip", "barley", "hops"] and qty >= 1:
			auto["boiler_progress"] = float(auto.get("boiler_progress", 0.0)) + 0.30
			to_barn = qty - 1
		if to_barn > 0:
			GameState.farm_harvest[cid] = int(GameState.farm_harvest.get(cid, 0)) + to_barn
		GameState.farm_crops_harvested += qty
		auto["total_pulley_hauled"] = int(auto.get("total_pulley_hauled", 0)) + qty
		if bonus_bond > 0:
			GameState.add_dragon_bond(bonus_bond)

		var replant_id := cid if int(GameState.farm_seeds.get(cid, 0)) > 0 else get_active_plant_seed()
		if replant_id != "" and int(GameState.farm_seeds.get(replant_id, 0)) > 0:
			GameState.farm_seeds[replant_id] = int(GameState.farm_seeds[replant_id]) - 1
			plot["state"] = "planted"
			plot["crop_id"] = replant_id
		else:
			plot["state"] = "tilled"
			plot["crop_id"] = ""
		plot["growth"] = 0.0
		plot["charred"] = false
		plot["has_crow"] = false
		if not offline_catchup and region != null and region.has_method("_spawn_fx"):
			region._spawn_fx(Vector2(plot["pos"]), Color(0.68, 0.94, 0.46), 10)
		return true
	return false


static func get_automation_summary() -> Dictionary:
	var auto := _ensure_auto_state()
	var built: Dictionary = auto.get("built", {})
	var built_count := 0
	for sid: String in FarmCatalogScript.AUTOMATION_ORDER:
		if bool(built.get(sid, false)):
			built_count += 1
	var smuggle_done := is_caper_complete("bruges_moonshine_smuggle")
	var unit_price := FarmCatalogScript.get_moonshine_unit_price(smuggle_done)
	var casks := int(auto.get("moonshine_casks", 0))
	var stored_coins := int(auto.get("stored_coins", 0))
	var moonshine_val := casks * unit_price
	var fired_t := float(auto.get("boiler_fired_t", 0.0))
	return {
		"built": built.duplicate(),
		"built_count": built_count,
		"power_pct": 200 if bool(built.get("great_waterwheel", false)) else 100,
		"moonshine_casks": casks,
		"moonshine_unit_price": unit_price,
		"moonshine_value": moonshine_val,
		"stored_coins": stored_coins,
		"pending_payout": stored_coins + moonshine_val,
		"boiler_progress": clampf(float(auto.get("boiler_progress", 0.0)), 0.0, 1.0),
		"boiler_dragon_fired": fired_t > 0.0,
		"boiler_fired_t": fired_t,
		"hendrik_progress": clampf(float(auto.get("hendrik_timer", 0.0)), 0.0, 1.0),
		"total_casks_brewed": int(auto.get("total_casks_brewed", 0)),
		"total_pulley_hauled": int(auto.get("total_pulley_hauled", 0)),
		"total_shinies_deposited": int(auto.get("total_shinies_deposited", 0)),
		"smuggle_route_active": smuggle_done,
	}


static func collect_syndicate_payout() -> Dictionary:
	var auto := _ensure_auto_state()
	var casks := int(auto.get("moonshine_casks", 0))
	var stipend := int(auto.get("stored_coins", 0))
	var unit_price := FarmCatalogScript.get_moonshine_unit_price(is_caper_complete("bruges_moonshine_smuggle"))
	var moonshine_gold := casks * unit_price
	var total := stipend + moonshine_gold
	if total <= 0:
		return {"ok": false, "coins_collected": 0, "casks_sold": 0, "stipend_coins": 0}
	auto["moonshine_casks"] = 0
	auto["stored_coins"] = 0
	GameState.player_coins += total
	GameState.farm_total_earned += total
	GameState.emit_signal("state_updated")
	return {
		"ok": true,
		"coins_collected": total,
		"casks_sold": casks,
		"stipend_coins": stipend,
		"moonshine_gold": moonshine_gold,
	}


static func sell_moonshine_casks() -> int:
	var auto := _ensure_auto_state()
	var casks := int(auto.get("moonshine_casks", 0))
	if casks <= 0:
		return 0
	var unit_price := FarmCatalogScript.get_moonshine_unit_price(is_caper_complete("bruges_moonshine_smuggle"))
	var earned := casks * unit_price
	auto["moonshine_casks"] = 0
	GameState.player_coins += earned
	GameState.farm_total_earned += earned
	GameState.emit_signal("state_updated")
	return earned
