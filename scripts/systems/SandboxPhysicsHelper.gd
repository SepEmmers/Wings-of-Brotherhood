class_name SandboxPhysicsHelper
extends RefCounted

## TOTK-style universal physics, 2-point rope tethering [F], carry/parabolic throw [E],
## and systemic spreading fire, water dousing, and keg explosion chemistry [R].

const FarmLivestockHoardHelperScript := preload("res://scripts/systems/FarmLivestockHoardHelper.gd")
const TETHER_EXPIRE_SEC := 6.0

var props: Array[Dictionary] = []
var tethers: Array[Dictionary] = []
var pending_tether_a: Dictionary = {}
var fire_patches: Array[Dictionary] = []
var blast_fx: Array[Dictionary] = []
var carried_prop_id: String = ""
var _next_uid: int = 1
var _cached_cols: Array[Rect2] = []


func setup_for_region(region: Node2D, region_id: String) -> void:
	props.clear()
	tethers.clear()
	pending_tether_a = {}
	fire_patches.clear()
	blast_fx.clear()
	carried_prop_id = ""
	_next_uid = 1
	_cached_cols = _read_region_colliders(region)
	for spec: Dictionary in _get_curated_props(region_id):
		spawn_prop(spec)


func _get_curated_props(region_id: String) -> Array[Dictionary]:
	match region_id:
		"bruges":
			return [
				{"kind": "crate", "name": "Herring Crate", "tex": "prop_crate.png", "pos": Vector2(410, 440), "weight": 1.2, "flammable": true},
				{"kind": "barrel", "name": "Brine Barrel", "tex": "prop_barrel.png", "pos": Vector2(448, 448), "weight": 1.4, "flammable": true},
				{"kind": "powder_keg", "name": "Ship Powder Keg", "tex": "prop_barrel.png", "pos": Vector2(560, 470), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(1.0, 0.56, 0.42)},
				{"kind": "hay_bale", "name": "Dry Hay Bale", "tex": "prop_hay_bale.png", "pos": Vector2(855, 530), "weight": 1.0, "flammable": true},
				{"kind": "bread_loaf", "name": "Baker's Rye Loaf", "tex": "prop_mutton_joint.png", "pos": Vector2(768, 638), "weight": 0.6, "flammable": true, "owner_faction": "merchant", "owner_id": "pob_baker"},
			]
		"bruges_city":
			return [
				{"kind": "crate", "name": "Cloth Crate", "tex": "prop_crate.png", "pos": Vector2(1480, 1264), "weight": 1.2, "flammable": true, "owner_faction": "merchant", "owner_id": "city_joris"},
				{"kind": "bread_loaf", "name": "Market Loaf", "tex": "prop_mutton_joint.png", "pos": Vector2(1532, 1266), "weight": 0.6, "flammable": true, "owner_faction": "merchant", "owner_id": "tf_baker_wife"},
				{"kind": "oil_keg", "name": "Lamp Oil Keg", "tex": "prop_barrel.png", "pos": Vector2(1140, 1244), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(0.98, 0.72, 0.36)},
				{"kind": "hay_bale", "name": "Market Hay", "tex": "prop_hay_bale.png", "pos": Vector2(1612, 1296), "weight": 1.0, "flammable": true},
				{"kind": "candlestick", "name": "Gilded Candlestick", "tex": "prop_altar_candle.png", "pos": Vector2(2268, 520), "weight": 0.7, "flammable": false, "shiny_value": 15, "owner_faction": "inquisitor", "owner_id": "tf_cloister_monk"},
				{"kind": "powder_keg", "name": "Catchpole Powder Keg", "tex": "prop_barrel.png", "pos": Vector2(616, 1344), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.54, 0.40)},
				{"kind": "livestock", "animal_kind": "pig", "name": "Guild Prize Hog", "tex": "animal_pig_0.png", "pos": Vector2(1570, 1280), "weight": 1.4, "flammable": false, "owner_faction": "merchant", "owner_id": "city_joris"},
			]
		"outskirts":
			return [
				{"kind": "hay_bale", "name": "Roadside Hay", "tex": "prop_hay_bale.png", "pos": Vector2(660, 444), "weight": 1.0, "flammable": true},
				{"kind": "barrel", "name": "Toll Ale Cask", "tex": "prop_barrel.png", "pos": Vector2(692, 434), "weight": 1.4, "flammable": true, "owner_faction": "merchant", "owner_id": "outskirts_toll"},
				{"kind": "powder_keg", "name": "Dike Blasting Keg", "tex": "prop_barrel.png", "pos": Vector2(1096, 512), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(1.0, 0.56, 0.42)},
				{"kind": "livestock", "animal_kind": "pig", "name": "Tollhouse Hog", "tex": "animal_pig_0.png", "pos": Vector2(730, 466), "weight": 1.4, "flammable": false, "owner_faction": "merchant", "owner_id": "outskirts_toll"},
				{"kind": "livestock", "animal_kind": "cow", "name": "Roadside Dairy Cow", "tex": "animal_cow_0.png", "pos": Vector2(1010, 488), "weight": 1.9, "flammable": false, "owner_faction": "civilian", "owner_id": "outskirts_farmer"},
			]
		"louvain":
			return [
				{"kind": "crate", "name": "Market Crate", "tex": "prop_crate.png", "pos": Vector2(936, 944), "weight": 1.2, "flammable": true, "owner_faction": "merchant", "owner_id": "lv_market_vendor"},
				{"kind": "cheese_wheel", "name": "Brabant Cheese", "tex": "prop_mutton_joint.png", "pos": Vector2(964, 886), "weight": 0.8, "flammable": true, "owner_faction": "merchant", "owner_id": "lv_market_vendor"},
				{"kind": "powder_keg", "name": "Foundry Powder Keg", "tex": "prop_barrel.png", "pos": Vector2(822, 534), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.54, 0.40)},
				{"kind": "oil_keg", "name": "Abbey Lamp Oil", "tex": "prop_barrel.png", "pos": Vector2(1296, 840), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(0.98, 0.72, 0.36)},
				{"kind": "hay_bale", "name": "Stables Hay Bale", "tex": "prop_hay_bale.png", "pos": Vector2(360, 1020), "weight": 1.0, "flammable": true},
				{"kind": "candlestick", "name": "Silver Chalice", "tex": "prop_altar_candle.png", "pos": Vector2(1386, 540), "weight": 0.7, "flammable": false, "shiny_value": 20, "owner_faction": "inquisitor", "owner_id": "patrol_abbey"},
				{"kind": "livestock", "animal_kind": "cow", "name": "Bishop's Prize Cow", "tex": "animal_cow_0.png", "pos": Vector2(390, 960), "weight": 1.9, "flammable": false, "owner_faction": "inquisitor", "owner_id": "lv_bishop_drover"},
				{"kind": "livestock", "animal_kind": "sheep", "name": "Market Ewe", "tex": "animal_sheep_0.png", "pos": Vector2(900, 968), "weight": 1.4, "flammable": false, "owner_faction": "merchant", "owner_id": "lv_market_vendor"},
			]
		"brabant_fens":
			return [
				{"kind": "crate", "name": "Mill Supply Crate", "tex": "prop_crate.png", "pos": Vector2(890, 624), "weight": 1.2, "flammable": true},
				{"kind": "barrel", "name": "Fen Mash Barrel", "tex": "prop_barrel.png", "pos": Vector2(996, 616), "weight": 1.4, "flammable": true},
				{"kind": "powder_keg", "name": "Old Blasting Keg", "tex": "prop_barrel.png", "pos": Vector2(1272, 650), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(1.0, 0.56, 0.42)},
				{"kind": "hay_bale", "name": "Dry Reed Bale", "tex": "prop_hay_bale.png", "pos": Vector2(1038, 764), "weight": 1.0, "flammable": true},
				{"kind": "shiny", "name": "Tarnished Abbey Goblet", "tex": "prop_altar_candle.png", "pos": Vector2(1240, 588), "weight": 0.6, "flammable": false, "shiny_value": 25, "tint": Color(1.0, 0.90, 0.45)},
			]
		_:
			return [
				{"kind": "crate", "name": "Wooden Crate", "tex": "prop_crate.png", "pos": Vector2(-9999, -9999), "weight": 1.2, "flammable": true},
			]


func spawn_prop(spec: Dictionary) -> Dictionary:
	var pid := str(spec.get("id", "sp_%d" % _next_uid))
	_next_uid += 1
	var p := {
		"id": pid,
		"kind": str(spec.get("kind", "crate")),
		"animal_kind": str(spec.get("animal_kind", "")),
		"name": str(spec.get("name", "Crate")),
		"tex": str(spec.get("tex", "prop_crate.png")),
		"pos": Vector2(spec.get("pos", Vector2.ZERO)),
		"vel": Vector2(spec.get("vel", Vector2.ZERO)),
		"z_height": float(spec.get("z_height", 0.0)),
		"z_vel": float(spec.get("z_vel", 0.0)),
		"thrown_t": float(spec.get("thrown_t", 0.0)),
		"weight": float(spec.get("weight", 1.2)),
		"flammable": bool(spec.get("flammable", true)),
		"explosive": bool(spec.get("explosive", false)),
		"burning_t": float(spec.get("burning_t", 0.0)),
		"burn_age": 0.0,
		"in_water": false,
		"detonated": false,
		"carried": false,
		"boarded_boat": -1,
		"shiny_value": int(spec.get("shiny_value", 0)),
		"owner_faction": str(spec.get("owner_faction", "")),
		"owner_id": str(spec.get("owner_id", "")),
		"tint": spec.get("tint", Color.WHITE),
	}
	if p["pos"].x > -5000.0:
		props.append(p)
	return p


func find_prop(prop_id: String) -> Dictionary:
	for p: Dictionary in props:
		if str(p["id"]) == prop_id:
			return p
	return {}


func is_player_carrying_prop() -> bool:
	return carried_prop_id != "" and not find_prop(carried_prop_id).is_empty()


func get_carried_prop() -> Dictionary:
	return find_prop(carried_prop_id)


func find_nearest_grabbable_prop(pos: Vector2, max_dist: float = 52.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for p: Dictionary in props:
		if bool(p["carried"]) or bool(p["detonated"]):
			continue
		var d := pos.distance_to(Vector2(p["pos"]))
		if d <= best_d:
			best_d = d
			best = p
	return best


func grab_prop(region: Node2D, prop_id: String) -> bool:
	if is_player_carrying_prop():
		return false
	var p := find_prop(prop_id)
	if p.is_empty() or bool(p["detonated"]):
		return false
	carried_prop_id = prop_id
	p["carried"] = true
	p["vel"] = Vector2.ZERO
	p["thrown_t"] = 0.0
	p["boarded_boat"] = -1
	if region != null and region.player != null:
		var p_loc: Vector2 = region.get_player_local_pos() if region.has_method("get_player_local_pos") else region.player.position
		var posture := "overhead" if float(p["weight"]) >= 1.0 else "cradle"
		region.player.set_carry_prop(str(p["tex"]), posture, 1.42)
		SoundManager.play_crate_pickup()
		if str(p["owner_faction"]) != "" and region.get("organic_crime") != null:
			region.organic_crime.report_crime(region, "theft", p_loc, str(p["owner_id"]), 25.0)
	return true


func throw_carried_prop(region: Node2D, dir: Vector2) -> bool:
	var p := get_carried_prop()
	if p.is_empty():
		carried_prop_id = ""
		return false
	var throw_dir := dir.normalized() if dir.length_squared() > 0.01 else Vector2.DOWN
	carried_prop_id = ""
	p["carried"] = false
	if region != null and region.player != null:
		var p_loc: Vector2 = region.get_player_local_pos() if region.has_method("get_player_local_pos") else region.player.position
		p["pos"] = p_loc + throw_dir * 18.0
		region.player.set_carry_prop("", "")
	var spd := 290.0 / maxf(0.8, sqrt(float(p["weight"])))
	p["vel"] = throw_dir * spd
	p["z_height"] = 18.0
	p["z_vel"] = 95.0
	p["thrown_t"] = 0.72
	SoundManager.play_dodge()
	return true


func try_interact_or_throw(region: Node2D) -> bool:
	if region == null or region.player == null:
		return false
	if is_player_carrying_prop():
		return throw_carried_prop(region, region.player.facing)
	var p_loc: Vector2 = region.get_player_local_pos() if region.has_method("get_player_local_pos") else region.player.position
	var np := find_nearest_grabbable_prop(p_loc, 52.0)
	if not np.is_empty():
		return grab_prop(region, str(np["id"]))
	return false


func on_knife_slash(region: Node2D, tip_pos: Vector2, dir: Vector2) -> bool:
	var hit := false
	for p: Dictionary in props:
		if bool(p["carried"]) or bool(p["detonated"]):
			continue
		if Vector2(p["pos"]).distance_to(tip_pos) <= 40.0:
			p["vel"] = Vector2(p["vel"]) + dir.normalized() * 140.0
			SoundManager.play_hit()
			hit = true
			if bool(p["explosive"]) and float(p["burning_t"]) > 0.0:
				detonate_at(region, Vector2(p["pos"]), 118.0)
	return hit


func on_dragon_command(region: Node2D, action_kind: String, origin: Vector2, target_pos: Vector2, stage: int) -> void:
	if GameState.post_leuven_flipped and stage >= 2:
		var airlifted := false
		for p: Dictionary in props:
			if bool(p["detonated"]) or bool(p["carried"]):
				continue
			if str(p.get("kind", "")) != "livestock":
				continue
			var ak := str(p.get("animal_kind", ""))
			if ak.is_empty():
				continue
			var pp := Vector2(p["pos"])
			if pp.distance_to(target_pos) <= 96.0 or pp.distance_to(origin) <= 96.0:
				if FarmLivestockHoardHelperScript.add_livestock(ak, true):
					p["detonated"] = true
					airlifted = true
					blast_fx.append({"pos": pp, "t": 0.45, "max_t": 0.45, "radius": 68.0, "col": Color(1.0, 0.86, 0.36)})
					SoundManager.play_wing_beat()
					SoundManager.play_dragon_cry()
					if str(p.get("owner_faction", "")) != "" and region != null and region.get("organic_crime") != null:
						region.organic_crime.report_crime(region, "theft", pp, str(p.get("owner_id", "")), 35.0)
		if airlifted:
			return
	if action_kind in ["ember_puff", "golden_flame", "resonance_lunge"]:
		ignite_at(region, target_pos, 56.0 + float(stage) * 14.0)
	if region != null and region.get("organic_crime") != null:
		region.organic_crime.on_dragon_display(region, target_pos, stage)


func harvest_towed_loot_on_exit() -> void:
	var seen_ids: Dictionary = {}
	for t: Dictionary in tethers:
		for side in [t["a"], t["b"]]:
			if str(side.get("kind", "")) == "prop":
				var pid := str(side.get("id", ""))
				if seen_ids.has(pid):
					continue
				var p := find_prop(pid)
				if not p.is_empty() and not bool(p["detonated"]):
					if str(p.get("kind", "")) == "livestock" and not str(p.get("animal_kind", "")).is_empty():
						seen_ids[pid] = true
						GameState.farm_towed_livestock.append(str(p["animal_kind"]))
	if is_player_carrying_prop():
		var cp := get_carried_prop()
		if not cp.is_empty():
			if str(cp.get("kind", "")) == "livestock" and not str(cp.get("animal_kind", "")).is_empty():
				GameState.farm_towed_livestock.append(str(cp["animal_kind"]))
			elif int(cp.get("shiny_value", 0)) > 0:
				GameState.farm_carried_shinies.append({"name": str(cp["name"]), "value": int(cp["shiny_value"])})


func on_rope_cast_hit(region: Node2D, tip_pos: Vector2, knot_id: String) -> bool:
	if region == null or region.player == null:
		return false
	var target := _find_tether_target(region, tip_pos)
	if target.is_empty():
		return false
	if str(target.get("kind", "")) == "prop":
		var tp := find_prop(str(target.get("id", "")))
		if str(tp.get("kind", "")) == "livestock" and str(tp.get("owner_faction", "")) != "" and region.get("organic_crime") != null:
			region.organic_crime.report_crime(region, "theft", Vector2(tp["pos"]), str(tp.get("owner_id", "")), 25.0)

	# Clear expired pending selection
	if not pending_tether_a.is_empty() and float(pending_tether_a.get("timer", 0.0)) <= 0.0:
		pending_tether_a = {}

	if pending_tether_a.is_empty():
		# Instant neighbor tether if an NPC is cast near a moving boat or another NPC
		if str(target["kind"]) == "npc":
			var boat_b := _find_boat_near(region, tip_pos, 105.0)
			if not boat_b.is_empty():
				create_tether(target, boat_b, 82.0, knot_id)
				SoundManager.play_knot_cinch()
				return true
			var npc_b := _find_second_npc_near(region, tip_pos, str(target["id"]), 95.0)
			if not npc_b.is_empty():
				create_tether(target, npc_b, 74.0, knot_id)
				SoundManager.play_knot_cinch()
				return true
		pending_tether_a = target.duplicate()
		pending_tether_a["timer"] = TETHER_EXPIRE_SEC
		_remove_player_tethers()
		create_tether(target, {"kind": "player", "id": "player", "pos": region.player.position}, 96.0, knot_id)
		SoundManager.play_rope()
		return true

	# Second endpoint cast -> link Entity A <-> Entity B!
	if str(pending_tether_a["id"]) == str(target["id"]) and str(pending_tether_a["kind"]) == str(target["kind"]):
		pending_tether_a = {}
		_remove_player_tethers()
		return true

	var end_a := pending_tether_a.duplicate()
	end_a.erase("timer")
	pending_tether_a = {}
	_remove_player_tethers()
	var dist := _get_endpoint_pos(region, end_a).distance_to(_get_endpoint_pos(region, target))
	var tether := create_tether(end_a, target, clampf(dist, 56.0, 148.0), knot_id)
	tether["is_tripwire"] = (str(end_a["kind"]) in ["anchor", "prop"]) and (str(target["kind"]) in ["anchor", "prop"])
	SoundManager.play_knot_cinch()
	return true


func create_tether(end_a: Dictionary, end_b: Dictionary, max_len: float = 84.0, knot_id: String = "clove_hitch") -> Dictionary:
	var t := {
		"id": "tether_%d" % _next_uid,
		"a": end_a,
		"b": end_b,
		"max_len": max_len,
		"knot_id": knot_id,
		"is_tripwire": (str(end_a.get("kind", "")) in ["anchor", "prop"]) and (str(end_b.get("kind", "")) in ["anchor", "prop"]),
		"life": 28.0,
	}
	_next_uid += 1
	tethers.append(t)
	return t


func ignite_at(region: Node2D, world_pos: Vector2, radius: float = 54.0) -> int:
	if is_point_in_water(region, world_pos):
		return 0
	var count := 0
	fire_patches.append({"pos": world_pos, "t": 5.5, "max_t": 5.5, "radius": clampf(radius * 0.52, 18.0, 34.0)})
	count += 1
	for p: Dictionary in props:
		if bool(p["detonated"]) or bool(p["in_water"]) or not bool(p["flammable"]):
			continue
		if Vector2(p["pos"]).distance_to(world_pos) <= radius:
			if float(p["burning_t"]) <= 0.0:
				p["burning_t"] = 6.5
				count += 1
	if region != null and region.get("organic_crime") != null:
		count += region.organic_crime.ignite_actor_at(region, world_pos, radius)
		region.organic_crime.report_crime(region, "arson", world_pos, "", 30.0)
	SoundManager.play_oven_crackle()
	return count


func detonate_at(region: Node2D, world_pos: Vector2, radius: float = 115.0) -> void:
	blast_fx.append({"pos": world_pos, "t": 0.45, "max_t": 0.45, "radius": radius, "col": Color(1.0, 0.56, 0.20)})
	SoundManager.play_ballista()
	if region != null and region.director != null:
		region.director.trigger_camera_shake(9.0, 0.35)
	for p: Dictionary in props:
		if bool(p["detonated"]) or bool(p["carried"]):
			continue
		var d := Vector2(p["pos"]).distance_to(world_pos)
		if d <= radius:
			if bool(p["explosive"]) and d > 2.0:
				p["burning_t"] = maxf(float(p["burning_t"]), 0.95)
			var push := (Vector2(p["pos"]) - world_pos).normalized() if d > 1.0 else Vector2.RIGHT
			p["vel"] = Vector2(p["vel"]) + push * 260.0
			p["z_vel"] = maxf(float(p["z_vel"]), 90.0)
			if bool(p["flammable"]):
				p["burning_t"] = maxf(float(p["burning_t"]), 5.0)
	if region != null and region.get("organic_crime") != null:
		region.organic_crime.apply_blast_at(region, world_pos, radius)
		region.organic_crime.report_crime(region, "arson", world_pos, "", 45.0)
	if region != null and region.get("rage_bridge") != null:
		region.rage_bridge.trigger_shockwave(world_pos, radius * 1.15, 290.0, true)
	ignite_at(region, world_pos, radius * 0.65)


func is_point_in_water(region: Node2D, pt: Vector2) -> bool:
	if region == null:
		return false
	var wl = region.get_node_or_null("EnvWaterLayer")
	if wl != null and wl.get("water_rects") is Array:
		for wr: Rect2 in wl.water_rects:
			if wr.has_point(pt):
				return true
	if region.has_method("get_water_rects"):
		for wr2: Rect2 in region.get_water_rects():
			if wr2.has_point(pt):
				return true
	return false


func step(delta: float, region: Node2D) -> void:
	if not pending_tether_a.is_empty():
		pending_tether_a["timer"] = float(pending_tether_a.get("timer", 0.0)) - delta
		if float(pending_tether_a["timer"]) <= 0.0:
			pending_tether_a = {}
			_remove_player_tethers()

	for i in range(blast_fx.size() - 1, -1, -1):
		blast_fx[i]["t"] = float(blast_fx[i]["t"]) - delta
		if float(blast_fx[i]["t"]) <= 0.0:
			blast_fx.remove_at(i)

	_step_fire_patches(delta, region)
	_step_props(delta, region)
	_step_tethers(delta, region)


func _step_fire_patches(delta: float, region: Node2D) -> void:
	for i in range(fire_patches.size() - 1, -1, -1):
		var fp: Dictionary = fire_patches[i]
		fp["t"] = float(fp["t"]) - delta
		if float(fp["t"]) <= 0.0 or is_point_in_water(region, Vector2(fp["pos"])):
			fire_patches.remove_at(i)
			continue
		var fpos := Vector2(fp["pos"])
		for p: Dictionary in props:
			if not bool(p["detonated"]) and bool(p["flammable"]) and not bool(p["in_water"]) and float(p["burning_t"]) <= 0.0:
				if Vector2(p["pos"]).distance_to(fpos) <= float(fp["radius"]) + 14.0:
					p["burning_t"] = 6.0


func _step_props(delta: float, region: Node2D) -> void:
	var cols := _get_region_colliders(region)
	var boats := _get_boats(region)
	for p: Dictionary in props:
		if bool(p["detonated"]):
			continue
		if bool(p["carried"]) and region != null and region.player != null:
			p["pos"] = region.get_player_local_pos() if region.has_method("get_player_local_pos") else region.player.position
			continue

		var pos := Vector2(p["pos"])
		var b_idx := int(p["boarded_boat"])
		if b_idx >= 0 and b_idx < boats.size():
			var br: Rect2 = boats[b_idx]["rect"]
			pos += Vector2(boats[b_idx].get("vel", Vector2.ZERO))
			pos = Vector2(clampf(pos.x, br.position.x + 8.0, br.end.x - 8.0), clampf(pos.y, br.position.y + 8.0, br.end.y - 8.0))
			p["pos"] = pos

		if float(p["thrown_t"]) > 0.0:
			p["thrown_t"] = maxf(0.0, float(p["thrown_t"]) - delta)
			p["z_vel"] = float(p["z_vel"]) - 360.0 * delta
			p["z_height"] = maxf(0.0, float(p["z_height"]) + float(p["z_vel"]) * delta)
			if float(p["z_height"]) <= 0.0:
				p["z_vel"] = 0.0
				p["thrown_t"] = 0.0

		var vel := Vector2(p["vel"])
		if vel.length_squared() > 1.0:
			var next_p := pos + vel * delta
			var on_boat := _find_boat_rect_at(boats, next_p)
			if on_boat >= 0:
				p["boarded_boat"] = on_boat
				pos = next_p
			elif float(p["z_height"]) <= 4.0 and region != null and region.point_hits_colliders(next_p, cols, 8.0) and not is_point_in_water(region, next_p):
				vel = -vel * 0.35
			else:
				pos = next_p
			p["pos"] = pos
			p["vel"] = vel * maxf(0.0, 1.0 - delta * (1.8 if float(p["z_height"]) > 0.0 else 6.5))
			# Impact against NPCs while moving fast
			if vel.length() > 75.0 and region != null and region.get("organic_crime") != null:
				if region.organic_crime.check_prop_impact(region, p, pos):
					p["vel"] = -vel * 0.25
					if bool(p["explosive"]) and float(p["burning_t"]) > 0.0:
						p["detonated"] = true
						detonate_at(region, pos, 118.0)
						continue

		var in_w := is_point_in_water(region, Vector2(p["pos"])) and int(p["boarded_boat"]) < 0 and float(p["z_height"]) <= 2.0
		if in_w and not bool(p["in_water"]):
			SoundManager.play_splash()
		p["in_water"] = in_w
		if in_w:
			p["burning_t"] = 0.0
			p["burn_age"] = 0.0
		elif float(p["burning_t"]) > 0.0:
			p["burning_t"] = maxf(0.0, float(p["burning_t"]) - delta)
			p["burn_age"] = float(p["burn_age"]) + delta
			if bool(p["explosive"]) and float(p["burn_age"]) >= 1.1:
				p["detonated"] = true
				detonate_at(region, Vector2(p["pos"]), 120.0)
				continue
			# Spread fire to nearby flammables within 38px
			for other: Dictionary in props:
				if other["id"] != p["id"] and not bool(other["detonated"]) and bool(other["flammable"]) and not bool(other["in_water"]) and float(other["burning_t"]) <= 0.0:
					if Vector2(other["pos"]).distance_to(Vector2(p["pos"])) <= 38.0:
						other["burning_t"] = 5.5


func _step_tethers(delta: float, region: Node2D) -> void:
	for i in range(tethers.size() - 1, -1, -1):
		var t: Dictionary = tethers[i]
		t["life"] = float(t["life"]) - delta
		if float(t["life"]) <= 0.0:
			tethers.remove_at(i)
			continue
		var pa := _get_endpoint_pos(region, t["a"])
		var pb := _get_endpoint_pos(region, t["b"])
		if not pa.is_finite() or not pb.is_finite():
			tethers.remove_at(i)
			continue
		var diff := pb - pa
		var dist := diff.length()
		var max_len := float(t["max_len"])
		if dist > max_len and dist > 0.1:
			var pull_dir := diff / dist
			var excess := dist - max_len
			var a_mov := _is_endpoint_movable(t["a"])
			var b_mov := _is_endpoint_movable(t["b"])
			if a_mov and not b_mov:
				_move_endpoint(region, t["a"], pa + pull_dir * minf(excess, 240.0 * delta))
			elif b_mov and not a_mov:
				_move_endpoint(region, t["b"], pb - pull_dir * minf(excess, 240.0 * delta))
			elif a_mov and b_mov:
				_move_endpoint(region, t["a"], pa + pull_dir * minf(excess * 0.5, 180.0 * delta))
				_move_endpoint(region, t["b"], pb - pull_dir * minf(excess * 0.5, 180.0 * delta))

		# Tripwire clothesline check against moving NPCs/guards
		if bool(t.get("is_tripwire", false)) and region != null and region.get("organic_crime") != null:
			if region.organic_crime.check_tripwire_hit(region, pa, pb):
				SoundManager.play_knot_snag()
				tethers.remove_at(i)


func _find_tether_target(region: Node2D, tip_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 76.0
	for p: Dictionary in props:
		if bool(p["carried"]) or bool(p["detonated"]):
			continue
		var d := tip_pos.distance_to(Vector2(p["pos"]))
		if d < best_d:
			best_d = d
			best = {"kind": "prop", "id": str(p["id"]), "pos": Vector2(p["pos"])}
	if region.get("organic_crime") != null:
		for ag: Dictionary in region.organic_crime.agents:
			if bool(ag.get("in_water", false)):
				continue
			var d := tip_pos.distance_to(Vector2(ag["pos"]))
			if d < best_d:
				best_d = d
				best = {"kind": "npc", "id": str(ag["id"]), "pos": Vector2(ag["pos"])}
	var boats := _get_boats(region)
	for bi in range(boats.size()):
		var bpos: Vector2 = Rect2(boats[bi]["rect"]).get_center()
		var d := tip_pos.distance_to(bpos)
		if d < best_d:
			best_d = d
			best = {"kind": "boat", "id": "boat_%d" % bi, "boat_idx": bi, "pos": bpos}
	for ap: Vector2 in _get_static_anchors(region):
		var d := tip_pos.distance_to(ap)
		if d < best_d:
			best_d = d
			best = {"kind": "anchor", "id": "anc_%d_%d" % [int(ap.x), int(ap.y)], "pos": ap}
	return best


func _find_boat_near(region: Node2D, pos: Vector2, max_d: float) -> Dictionary:
	var boats := _get_boats(region)
	for bi in range(boats.size()):
		var bpos: Vector2 = Rect2(boats[bi]["rect"]).get_center()
		if pos.distance_to(bpos) <= max_d:
			return {"kind": "boat", "id": "boat_%d" % bi, "boat_idx": bi, "pos": bpos}
	return {}


func _find_second_npc_near(region: Node2D, pos: Vector2, exclude_id: String, max_d: float) -> Dictionary:
	if region.get("organic_crime") == null:
		return {}
	for ag: Dictionary in region.organic_crime.agents:
		if str(ag["id"]) != exclude_id and Vector2(ag["pos"]).distance_to(pos) <= max_d:
			return {"kind": "npc", "id": str(ag["id"]), "pos": Vector2(ag["pos"])}
	return {}


func _remove_player_tethers() -> void:
	for i in range(tethers.size() - 1, -1, -1):
		if str(tethers[i]["a"].get("kind", "")) == "player" or str(tethers[i]["b"].get("kind", "")) == "player":
			tethers.remove_at(i)


func _is_endpoint_movable(ep: Dictionary) -> bool:
	return str(ep.get("kind", "")) in ["prop", "npc"]


func _get_endpoint_pos(region: Node2D, ep: Dictionary) -> Vector2:
	match str(ep.get("kind", "")):
		"player":
			if region != null and region.player != null:
				return region.get_player_local_pos() if region.has_method("get_player_local_pos") else region.player.position
			return Vector2.INF
		"prop":
			var p := find_prop(str(ep.get("id", "")))
			return Vector2(p["pos"]) if not p.is_empty() else Vector2.INF
		"npc":
			if region != null and region.get("organic_crime") != null:
				var ag: Dictionary = region.organic_crime.find_agent(str(ep.get("id", "")))
				if not ag.is_empty():
					return Vector2(ag["pos"])
			return Vector2.INF
		"boat":
			var boats := _get_boats(region)
			var bi := int(ep.get("boat_idx", -1))
			if bi >= 0 and bi < boats.size():
				return Rect2(boats[bi]["rect"]).get_center()
			return Vector2.INF
		_:
			return Vector2(ep.get("pos", Vector2.INF))


func _move_endpoint(region: Node2D, ep: Dictionary, new_pos: Vector2) -> void:
	match str(ep.get("kind", "")):
		"prop":
			var p := find_prop(str(ep.get("id", "")))
			if not p.is_empty() and not bool(p["carried"]):
				p["pos"] = new_pos
		"npc":
			if region != null and region.get("organic_crime") != null:
				region.organic_crime.force_move_agent(region, str(ep.get("id", "")), new_pos)


func _get_boats(region: Node2D) -> Array:
	if region != null and region.has_meta("canal_boats_dyn"):
		return region.get_meta("canal_boats_dyn")
	return []


func _find_boat_rect_at(boats: Array, pos: Vector2) -> int:
	for bi in range(boats.size()):
		if Rect2(boats[bi]["rect"]).has_point(pos):
			return bi
	return -1


func _get_region_colliders(region: Node2D) -> Array[Rect2]:
	if not _cached_cols.is_empty():
		return _cached_cols
	return _read_region_colliders(region)


func _read_region_colliders(region: Node2D) -> Array[Rect2]:
	if region == null:
		return []
	var sc = region.get("static_colliders")
	if sc is Array:
		var out: Array[Rect2] = []
		out.assign(sc)
		return out
	var sr = region.get("solid_rects")
	if sr is Array:
		var out2: Array[Rect2] = []
		out2.assign(sr)
		return out2
	return []


func _get_static_anchors(region: Node2D) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if region == null:
		return out
	for key in ["lantern_positions", "lanterns", "PINE_POSITIONS", "FEN_TREES", "WHARF_BOLLARDS"]:
		var arr = region.get(key)
		if arr is Array:
			for pt in arr:
				if pt is Vector2:
					out.append(pt)
	return out


func draw_sandbox(canvas: Node2D, region: Node2D, assets) -> void:
	if canvas == null or region == null:
		return
	var cam: Rect2 = region.get_camera_rect(120.0) if region.has_method("get_camera_rect") else Rect2(-1000, -1000, 4000, 4000)
	var t_now: float = float(assets.time_elapsed) if assets != null else 0.0

	for fp: Dictionary in fire_patches:
		var fpos := Vector2(fp["pos"])
		if cam.has_point(fpos):
			var p := clampf(float(fp["t"]) / maxf(0.1, float(fp["max_t"])), 0.0, 1.0)
			var flick := 0.8 + 0.25 * sin(t_now * 16.0 + fpos.x)
			canvas.draw_circle(fpos, float(fp["radius"]) * 0.55 * flick, Color(0.95, 0.42, 0.14, 0.38 * p))
			canvas.draw_circle(fpos + Vector2(0, -4), float(fp["radius"]) * 0.30 * flick, Color(1.0, 0.82, 0.30, 0.65 * p))

	for t: Dictionary in tethers:
		var pa := _get_endpoint_pos(region, t["a"])
		var pb := _get_endpoint_pos(region, t["b"])
		if pa.is_finite() and pb.is_finite():
			canvas.draw_line(pa, pb, Color(0.12, 0.09, 0.08, 0.85), 4.0)
			canvas.draw_line(pa, pb, Color(0.84, 0.68, 0.36, 0.95), 2.0)
			canvas.draw_circle(pa, 3.5, Color(0.94, 0.78, 0.40))
			canvas.draw_circle(pb, 3.5, Color(0.94, 0.78, 0.40))

	for p: Dictionary in props:
		if bool(p["carried"]) or bool(p["detonated"]):
			continue
		var pos := Vector2(p["pos"])
		if not cam.has_point(pos):
			continue
		var zh := float(p["z_height"])
		canvas.draw_circle(pos + Vector2(0, 6), 11.0, Color(0.05, 0.04, 0.07, 0.32))
		var draw_pos := pos - Vector2(0, zh + (sin(t_now * 3.5 + pos.x) * 2.0 if bool(p["in_water"]) else 0.0))
		var ptex: Texture2D = assets.get_tex(str(p["tex"])) if assets != null else null
		var col: Color = p.get("tint", Color.WHITE)
		if bool(p["in_water"]):
			col = col.lerp(Color(0.55, 0.78, 0.92), 0.45)
		if ptex != null:
			canvas.draw_texture_rect(ptex, Rect2(draw_pos - Vector2(14, 18), Vector2(28, 28)), false, col)
		else:
			canvas.draw_rect(Rect2(draw_pos - Vector2(10, 12), Vector2(20, 20)), col)
		if float(p["burning_t"]) > 0.0:
			var f_bob := sin(t_now * 18.0 + pos.y) * 2.5
			canvas.draw_circle(draw_pos + Vector2(0, -14 + f_bob), 8.0, Color(1.0, 0.48, 0.14, 0.75))
			canvas.draw_circle(draw_pos + Vector2(0, -16 + f_bob), 4.5, Color(1.0, 0.88, 0.36, 0.92))

	for bf: Dictionary in blast_fx:
		var prog := 1.0 - float(bf["t"]) / maxf(0.05, float(bf["max_t"]))
		var r := float(bf["radius"]) * prog
		canvas.draw_arc(Vector2(bf["pos"]), r, 0.0, TAU, 28, Color(1.0, 0.62, 0.22, 1.0 - prog), 5.0)
