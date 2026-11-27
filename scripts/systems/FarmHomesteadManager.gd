class_name FarmHomesteadManager
extends RefCounted

## Milestone F1 Brabant Farmstead manager: handles persistent crop plot lifecycle,
## dragon [R] char-fertilization (2x growth) & crow-roasting, rest growth ticks,
## and Seed/Harvest Ledger market operations cleanly outside BrabantFensRegion.gd.

const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")

var crow_spawn_timer: float = 48.0
var _label_sync_t: float = 0.0


func sync_on_enter(region) -> void:
	if not GameState.post_leuven_flipped:
		return
	GameState.ensure_farm_initialized()
	sync_interactable_labels(region)


func step(region, delta: float) -> void:
	if not GameState.post_leuven_flipped:
		return
	if GameState.farm_plots.is_empty():
		GameState.ensure_farm_initialized()
	if GameState.farm_rest_cooldown_t > 0.0:
		GameState.farm_rest_cooldown_t = maxf(0.0, GameState.farm_rest_cooldown_t - delta)
	var any_ripened := false
	for plot: Dictionary in GameState.farm_plots:
		if str(plot.get("state", "")) != "planted":
			continue
		var crop := FarmCatalogScript.get_crop(str(plot.get("crop_id", "")))
		var grow_sec := maxf(1.0, float(crop.get("grow_sec", 150.0)))
		var mult := 2.0 if bool(plot.get("charred", false)) else 1.0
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
	var ripened := 0
	for plot: Dictionary in GameState.farm_plots:
		if str(plot.get("state", "")) != "planted":
			continue
		var crop := FarmCatalogScript.get_crop(str(plot.get("crop_id", "")))
		var grow_sec := maxf(1.0, float(crop.get("grow_sec", 150.0)))
		var mult := 2.0 if bool(plot.get("charred", false)) else 1.0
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
	return best_crow if not best_crow.is_empty() else best_soil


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
