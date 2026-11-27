class_name FarmLivestockHoardHelper
extends RefCounted

## Milestone F2 Brabant Farmstead manager: handles fenced livestock pens,
## wandering & produce generation, stolen cattle/sheep/hog intake,
## live shiny prop absorption on the Hoard Mound, and Stage 2-4 dragon unlocking.

const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")

var _label_sync_t: float = 0.0


func sync_on_enter(region) -> void:
	if not GameState.post_leuven_flipped:
		return
	GameState.ensure_farm_initialized()
	if not GameState.farm_towed_livestock.is_empty():
		var delivered := 0
		for kind: String in GameState.farm_towed_livestock:
			if add_livestock(kind, true):
				delivered += 1
		GameState.farm_towed_livestock.clear()
		if delivered > 0:
			SoundManager.play_chime()
			if region != null and region.has_method("_spawn_fx"):
				region._spawn_fx(Vector2(FarmCatalogScript.PEN_SPECS[1]["gate_pos"]), Color(1.0, 0.88, 0.36), 18)
	sync_interactable_labels(region)


func step(region, delta: float) -> void:
	if not GameState.post_leuven_flipped:
		return
	GameState.ensure_farm_initialized()

	var prod_changed := false
	for anim: Dictionary in GameState.farm_livestock:
		var pen_idx := clampi(int(anim.get("pen", 0)), 0, FarmCatalogScript.PEN_SPECS.size() - 1)
		var pen_rect: Rect2 = Rect2(FarmCatalogScript.PEN_SPECS[pen_idx]["rect"]).grow(-22.0)
		var pos := Vector2(anim.get("pos", pen_rect.get_center()))
		var pause_t := float(anim.get("pause_t", 0.0))
		if pause_t > 0.0:
			anim["pause_t"] = pause_t - delta
		else:
			var tgt := Vector2(anim.get("target", pos))
			if pos.distance_to(tgt) < 8.0 or not pen_rect.has_point(tgt):
				anim["pause_t"] = randf_range(0.8, 2.6)
				anim["target"] = Vector2(
					randf_range(pen_rect.position.x, pen_rect.end.x),
					randf_range(pen_rect.position.y, pen_rect.end.y)
				)
			else:
				var mv := (tgt - pos).normalized()
				pos += mv * 18.0 * delta
				anim["pos"] = pos
				anim["dir"] = mv

		var info := FarmCatalogScript.get_livestock(str(anim.get("kind", "chicken")))
		var p_sec := maxf(5.0, float(info.get("produce_sec", 35.0)))
		var pt := float(anim.get("prod_t", 0.0)) + delta
		if pt >= p_sec:
			pt -= p_sec
			var pid := str(info.get("produce_id", "eggs"))
			GameState.farm_produce[pid] = int(GameState.farm_produce.get(pid, 0)) + 1
			prod_changed = true
		anim["prod_t"] = pt

	if prod_changed:
		GameState.emit_signal("state_updated")
		sync_interactable_labels(region)
	else:
		_label_sync_t -= delta
		if _label_sync_t <= 0.0:
			_label_sync_t = 1.5
			sync_interactable_labels(region)

	# Auto-absorb any loose shiny loot thrown or dropped near the Hoard Alcove
	if region != null and region.get("sandbox_physics") != null:
		var sb = region.sandbox_physics
		for p: Dictionary in sb.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			var sval := int(p.get("shiny_value", 0))
			if sval <= 0:
				continue
			if Vector2(p.get("pos", Vector2.ZERO)).distance_to(FarmCatalogScript.HOARD_ALCOVE_POS) <= 92.0:
				_absorb_shiny_prop(region, p)


func _absorb_shiny_prop(region, prop: Dictionary) -> Dictionary:
	var sval := int(prop.get("shiny_value", 15))
	var pname := str(prop.get("name", "Shiny Trinket"))
	prop["detonated"] = true
	prop["carried"] = false
	var res := GameState.add_hoard_value(sval, pname)
	SoundManager.play_chime()
	SoundManager.play_dragon_purr()
	if region != null and region.has_method("_spawn_fx"):
		region._spawn_fx(FarmCatalogScript.HOARD_ALCOVE_POS + Vector2(0, -8), Color(1.0, 0.88, 0.34), 22)
	if bool(res.get("unlocked_stage", false)):
		SoundManager.play_dragon_cry()
		if region != null and region.ui != null:
			region.ui.show_dialogue([
				{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "WHOA—sleeping on all this shiny loot just cracked my scales wider! Stage %d form feels huge—I can stretch out or tuck small whenever we need!" % int(res.get("max_stage", 2))}
			])
	sync_interactable_labels(region)
	return res


func advance_on_rest(seconds: float = 35.0) -> int:
	if not GameState.post_leuven_flipped:
		return 0
	GameState.ensure_farm_initialized()
	var yielded := 0
	for anim: Dictionary in GameState.farm_livestock:
		var info := FarmCatalogScript.get_livestock(str(anim.get("kind", "chicken")))
		var p_sec := maxf(5.0, float(info.get("produce_sec", 35.0)))
		var pt := float(anim.get("prod_t", 0.0)) + seconds
		while pt >= p_sec:
			pt -= p_sec
			var pid := str(info.get("produce_id", "eggs"))
			GameState.farm_produce[pid] = int(GameState.farm_produce.get(pid, 0)) + 1
			yielded += 1
		anim["prod_t"] = pt
	if yielded > 0:
		GameState.emit_signal("state_updated")
	return yielded


func sync_interactable_labels(region) -> void:
	if region == null:
		return
	for item: Dictionary in region.interactables:
		var iid := str(item.get("id", ""))
		if iid == "farm_pen_0":
			item["name"] = "Small Stock Yard (%d/%d) — Hens & Hogs" % [count_in_pen(0), int(FarmCatalogScript.PEN_SPECS[0]["max_animals"])]
		elif iid == "farm_pen_1":
			item["name"] = "East Fen Pasture (%d/%d) — Sheep & Cows" % [count_in_pen(1), int(FarmCatalogScript.PEN_SPECS[1]["max_animals"])]
		elif iid == "bf_hoard_alcove":
			var tier := FarmCatalogScript.get_hoard_tier(GameState.farm_hoard_value)
			item["name"] = "Dragon's Hoard Roost (Tier %d • %d Val)" % [tier + 1, GameState.farm_hoard_value]


func interact_pen(region, pen_idx: int) -> void:
	if not GameState.post_leuven_flipped:
		return
	GameState.ensure_farm_initialized()
	SoundManager.play_chime()
	if region != null and region.has_method("_spawn_fx") and pen_idx >= 0 and pen_idx < FarmCatalogScript.PEN_SPECS.size():
		region._spawn_fx(Vector2(FarmCatalogScript.PEN_SPECS[pen_idx]["gate_pos"]), Color(0.98, 0.84, 0.44), 10)
	if region != null and region.ui != null and region.ui.has_method("open_farm_ledger"):
		region.ui.open_farm_ledger(1)


func interact_hoard(region) -> void:
	if not GameState.post_leuven_flipped:
		return
	GameState.ensure_farm_initialized()
	# 1. Absorb carried shiny prop directly
	if region != null and region.get("sandbox_physics") != null:
		var sb = region.sandbox_physics
		if sb.is_player_carrying_prop():
			var cp: Dictionary = sb.get_carried_prop()
			if int(cp.get("shiny_value", 0)) > 0:
				sb.carried_prop_id = ""
				if region.player != null:
					region.player.set_carry_prop("", "")
				_absorb_shiny_prop(region, cp)
				return
	# 2. Deposit cross-region carried shinies
	if not GameState.farm_carried_shinies.is_empty():
		var unlocked := false
		for sh: Dictionary in GameState.farm_carried_shinies:
			var r := GameState.add_hoard_value(int(sh.get("value", 15)), str(sh.get("name", "Stolen Loot")))
			if bool(r.get("unlocked_stage", false)):
				unlocked = true
		GameState.farm_carried_shinies.clear()
		SoundManager.play_chime()
		SoundManager.play_dragon_purr()
		if region != null and region.has_method("_spawn_fx"):
			region._spawn_fx(FarmCatalogScript.HOARD_ALCOVE_POS, Color(1.0, 0.88, 0.34), 24)
		sync_interactable_labels(region)
		if unlocked and region != null and region.ui != null:
			SoundManager.play_dragon_cry()
			region.ui.show_dialogue([
				{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "Pure stolen glory! Stage %d form unlocked—I can swell up or shrink right back down to cloak-size whenever you say the word!" % GameState.max_companion_stage}
			])
		return
	# 3. Otherwise open Ledger directly on Livestock & Hoard tab
	if region != null and region.ui != null and region.ui.has_method("open_farm_ledger"):
		region.ui.open_farm_ledger(1)


static func count_in_pen(pen_idx: int) -> int:
	var c := 0
	for a: Dictionary in GameState.farm_livestock:
		if int(a.get("pen", 0)) == pen_idx:
			c += 1
	return c


static func add_livestock(kind: String, stolen: bool = false) -> bool:
	GameState.ensure_farm_initialized()
	var info := FarmCatalogScript.get_livestock(kind)
	if info.is_empty():
		return false
	var pen_idx := int(info.get("pen", 0))
	var max_a := int(FarmCatalogScript.PEN_SPECS[pen_idx]["max_animals"])
	if count_in_pen(pen_idx) >= max_a:
		return false
	var rect: Rect2 = Rect2(FarmCatalogScript.PEN_SPECS[pen_idx]["rect"]).grow(-24.0)
	var idx := GameState.farm_livestock.size()
	var px := lerpf(rect.position.x, rect.end.x, fmod(0.25 + float(idx) * 0.27, 0.85))
	var py := lerpf(rect.position.y, rect.end.y, fmod(0.30 + float(idx) * 0.37, 0.85))
	GameState.farm_livestock.append({
		"id": "liv_%s_%d" % [kind, idx + 1],
		"kind": kind,
		"pen": pen_idx,
		"pos": Vector2(px, py),
		"target": Vector2(px, py),
		"dir": Vector2.RIGHT,
		"pause_t": 0.6,
		"prod_t": 0.0,
		"stolen": stolen,
	})
	GameState.emit_signal("state_updated")
	return true


static func buy_livestock(kind: String) -> bool:
	var info := FarmCatalogScript.get_livestock(kind)
	if info.is_empty():
		return false
	var cost := int(info.get("buy_cost", 999))
	if GameState.player_coins < cost:
		return false
	if not add_livestock(kind, false):
		return false
	GameState.player_coins -= cost
	GameState.emit_signal("state_updated")
	return true


static func sell_produce(prod_id: String) -> int:
	var cnt := int(GameState.farm_produce.get(prod_id, 0))
	if cnt <= 0:
		return 0
	var price := int(FarmCatalogScript.PRODUCE_INFO.get(prod_id, {}).get("sell_price", 0))
	var earned := cnt * price
	GameState.farm_produce[prod_id] = 0
	GameState.player_coins += earned
	GameState.farm_total_earned += earned
	GameState.emit_signal("state_updated")
	return earned


static func sell_all_produce() -> int:
	var total := 0
	for pid: String in FarmCatalogScript.PRODUCE_ORDER:
		var cnt := int(GameState.farm_produce.get(pid, 0))
		if cnt > 0:
			var price := int(FarmCatalogScript.PRODUCE_INFO.get(pid, {}).get("sell_price", 0))
			total += cnt * price
			GameState.farm_produce[pid] = 0
	if total > 0:
		GameState.player_coins += total
		GameState.farm_total_earned += total
		GameState.emit_signal("state_updated")
	return total


static func pack_pork_ration() -> bool:
	var cnt := int(GameState.farm_produce.get("pork", 0))
	if cnt < 1:
		return false
	GameState.farm_produce["pork"] = cnt - 1
	GameState.raw_rations += 1
	var prev_sup := GameState.suppress_item_banner
	GameState.suppress_item_banner = true
	GameState.add_item("Raw River Ration")
	GameState.suppress_item_banner = prev_sup
	GameState.emit_signal("state_updated")
	return true


static func deposit_coins_to_hoard(amount: int) -> Dictionary:
	if amount <= 0 or GameState.player_coins < amount:
		return {"ok": false}
	GameState.player_coins -= amount
	var res := GameState.add_hoard_value(amount, "%d Groschen" % amount)
	res["ok"] = true
	return res


static func get_total_produce_value() -> int:
	var total := 0
	for pid: String in FarmCatalogScript.PRODUCE_ORDER:
		var cnt := int(GameState.farm_produce.get(pid, 0))
		if cnt > 0:
			total += cnt * int(FarmCatalogScript.PRODUCE_INFO.get(pid, {}).get("sell_price", 0))
	return total
