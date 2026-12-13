class_name OrganicCrimeHelper
extends RefCounted

## GTA-style organic sight/earshot witness, personal grudge, faction infighting,
## RDR2-style quick social loop (Greet / Antagonize / Defuse), rumor contagion,
## acoustic chaos reactivity, and burning-panic simulation.

const MEM_HELPED := 1 << 0
const MEM_WRONGED := 1 << 1
const MEM_SAW_DRAGON := 1 << 2
const MEM_SAW_CRIME := 1 << 3
const MEM_GREETED := 1 << 4
const MEM_ANTAGONIZED := 1 << 5

const SOCIAL_GREET := 0
const SOCIAL_ANTAGONIZE := 1
const SOCIAL_DEFUSE := 2
const SOCIAL_HELP := 3
const SOCIAL_CRIME_WITNESS := 4

var agents: Array[Dictionary] = []
var _next_uid: int = 1
var _cached_cols: Array[Rect2] = []


func setup_for_region(region: Node2D, _region_id: String) -> void:
	agents.clear()
	_next_uid = 1
	_cached_cols.clear()
	if region == null:
		return
	_cached_cols = _read_cols(region)
	_ingest_array(region.get("townsfolk_states"), "civilian", 0.32, 0.45)
	_ingest_array(region.get("ambient_citizens"), "civilian", 0.35, 0.55)
	_ingest_array(region.get("watchman_patrols"), "watch", 0.55, 0.20)
	_ingest_array(region.get("wardens"), "inquisitor", 0.78, 0.15)
	_ingest_array(region.get("patrols"), "inquisitor", 0.72, 0.15)
	_ingest_array(region.get("act4_guards"), "watch", 0.70, 0.10)
	_ingest_array(region.get("enemies"), "inquisitor", 0.85, 0.05)
	_ingest_array(region.get("breakout_enemies"), "inquisitor", 0.85, 0.05)


func _ingest_array(arr_v: Variant, default_faction: String, def_courage: float, def_greed: float) -> void:
	if not (arr_v is Array):
		return
	for raw in arr_v:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var aid := str(d.get("id", "ag_%d" % _next_uid))
		_next_uid += 1
		var tex := str(d.get("tex", ""))
		var nm := str(d.get("name", "Citizen"))
		var faction := default_faction
		var courage := def_courage
		var greed := def_greed
		if "guard" in tex or "watch" in nm.to_lower() or "pikeman" in nm.to_lower():
			faction = "watch"
			courage = 0.52
		elif "cooper" in tex or "fishwife" in tex or "apothecary" in tex or "baker" in nm.to_lower():
			faction = "merchant"
			courage = 0.62
			greed = 0.60
		elif "sailor" in tex or "apprentice" in tex:
			greed = 0.72
		agents.append({
			"id": aid,
			"name": nm,
			"faction": faction,
			"tex": tex,
			"courage": courage,
			"greed": greed,
			"state": "normal",
			"pos": Vector2(d.get("pos", Vector2.ZERO)),
			"dir": Vector2(d.get("dir", Vector2.DOWN)),
			"hp": int(d.get("hp", 3)),
			"stun_t": 0.0,
			"burning_t": 0.0,
			"in_water": false,
			"attack_cd": 0.0,
			"chase_lose_t": 0.0,
			"target_id": "",
			"bark": "",
			"bark_t": 0.0,
			"mood": float(d.get("mood", 0.0)),
			"mem_flags": int(d.get("mem_flags", 0)),
			"antag_strikes": 0,
			"social_cd": 0.0,
			"follow_warn_cd": 0.0,
			"rubberneck_t": 0.0,
			"rubberneck_pos": Vector2.ZERO,
			"encounter_uid": int(d.get("encounter_uid", 0)),
			"encounter_role": str(d.get("encounter_role", "")),
			"ref_dict": d,
		})


func register_agent(spec: Dictionary) -> Dictionary:
	var aid := str(spec.get("id", "ag_%d" % _next_uid))
	_next_uid += 1
	var ag := {
		"id": aid,
		"name": str(spec.get("name", "Citizen")),
		"faction": str(spec.get("faction", "civilian")),
		"tex": str(spec.get("tex", "")),
		"courage": float(spec.get("courage", 0.4)),
		"greed": float(spec.get("greed", 0.4)),
		"state": str(spec.get("state", "normal")),
		"pos": Vector2(spec.get("pos", Vector2.ZERO)),
		"dir": Vector2(spec.get("dir", Vector2.DOWN)),
		"hp": int(spec.get("hp", 3)),
		"stun_t": 0.0,
		"burning_t": 0.0,
		"in_water": false,
		"attack_cd": 0.0,
		"chase_lose_t": 0.0,
		"target_id": "",
		"bark": str(spec.get("bark", "")),
		"bark_t": float(spec.get("bark_t", 0.0)),
		"mood": float(spec.get("mood", 0.0)),
		"mem_flags": int(spec.get("mem_flags", 0)),
		"antag_strikes": 0,
		"social_cd": 0.0,
		"follow_warn_cd": 0.0,
		"rubberneck_t": 0.0,
		"rubberneck_pos": Vector2.ZERO,
		"encounter_uid": int(spec.get("encounter_uid", 0)),
		"encounter_role": str(spec.get("encounter_role", "")),
		"ref_dict": spec.get("ref_dict", null),
	}
	agents.append(ag)
	return ag


func remove_encounter_agents(enc_uid: int) -> void:
	if enc_uid <= 0:
		return
	for i in range(agents.size() - 1, -1, -1):
		if int(agents[i].get("encounter_uid", 0)) == enc_uid:
			agents.remove_at(i)


func find_agent(agent_id: String) -> Dictionary:
	for ag: Dictionary in agents:
		if str(ag["id"]) == agent_id:
			return ag
	return {}


func find_nearest_bribeable_witness(pos: Vector2, max_dist: float = 56.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for ag: Dictionary in agents:
		if str(ag["state"]) in ["flee_to_guard", "brawl_player"]:
			var d := pos.distance_to(Vector2(ag["pos"]))
			if d <= best_d:
				best_d = d
				best = ag
	return best


func report_crime(region: Node2D, kind: String, crime_pos: Vector2, victim_id: String = "", _severity: float = 25.0) -> int:
	if region == null:
		return 0
	var cols := _get_cols(region)
	var ear_r := 220.0 if kind in ["arson", "explosion", "dragon_menace"] else 125.0
	var witnesses := 0
	var dragon_out := GameState.active_companion_stage >= 2 or kind == "dragon_menace"

	for ag: Dictionary in agents:
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0 or float(ag["stun_t"]) > 0.0:
			continue
		var apos := Vector2(ag["pos"])
		var d := apos.distance_to(crime_pos)
		var can_see: bool = d <= 245.0 and bool(region.has_clear_line(apos, crime_pos, cols, 6.0))
		var can_hear := d <= ear_r
		if not can_see and not can_hear and str(ag["id"]) != victim_id:
			continue
		witnesses += 1
		ag["mem_flags"] = int(ag.get("mem_flags", 0)) | (MEM_SAW_DRAGON if kind == "dragon_menace" else MEM_SAW_CRIME)
		ag["mood"] = clampf(float(ag.get("mood", 0.0)) - 0.35, -1.0, 1.0)
		var rb = region.get("rage_bridge")
		if rb != null and rb.has_method("record_social_action"):
			rb.record_social_action(str(ag["id"]), SOCIAL_CRIME_WITNESS, -0.35, MEM_SAW_DRAGON if kind == "dragon_menace" else MEM_SAW_CRIME)
		var fac := str(ag["faction"])
		if str(ag["id"]) == victim_id or fac == "merchant":
			GameState.add_npc_grudge(str(ag["id"]), 45.0)
			ag["state"] = "brawl_player"
			ag["bark"] = "Hey! Drop that, you little shit!"
			ag["bark_t"] = 2.6
			ag["chase_lose_t"] = 7.0
		elif fac in ["watch", "inquisitor"]:
			if dragon_out and fac == "watch" and _count_allies_near(apos, 180.0) <= 1 and float(ag["courage"]) < 0.65:
				ag["state"] = "hesitate_dragon"
				ag["bark"] = "Two groschen a week... nope!"
				ag["bark_t"] = 2.6
			else:
				ag["state"] = "pursue_player"
				ag["bark"] = "Halt right there!"
				ag["bark_t"] = 2.2
				ag["chase_lose_t"] = 8.0
		else:
			if float(ag["courage"]) < 0.45:
				ag["state"] = "flee_to_guard"
				ag["bark"] = "Watchmen! Help!"
				ag["bark_t"] = 2.8
			elif float(ag["greed"]) >= 0.65:
				ag["state"] = "looting"
				ag["bark"] = "Free coin in the mess!"
				ag["bark_t"] = 2.2
	return witnesses


func bribe_or_intimidate_witness(region: Node2D, agent_id: String) -> bool:
	var ag := find_agent(agent_id)
	if ag.is_empty():
		return false
	var dragon_intimidate := GameState.active_companion_stage >= 1 and GameState.companion_posture != "sling"
	if not dragon_intimidate:
		if GameState.player_coins < 2:
			return false
		GameState.player_coins -= 2
		GameState.emit_signal("state_updated")
	ag["state"] = "normal"
	ag["bark"] = "Never saw a thing!" if dragon_intimidate else "Coin talks—walk on."
	ag["bark_t"] = 2.4
	SoundManager.play_chime()
	if region != null and region.ui != null:
		region.ui.refresh_hud()
	return true


func find_nearest_social_npc(pos: Vector2, max_dist: float = 54.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for ag: Dictionary in agents:
		if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0 or float(ag.get("stun_t", 0.0)) > 0.0:
			continue
		if int(ag.get("encounter_uid", 0)) > 0:
			continue
		var st := str(ag.get("state", "normal"))
		if not (st in ["normal", "brawl_player", "pursue_player"]):
			continue
		var fac := str(ag.get("faction", "civilian"))
		if fac == "inquisitor" and st != "normal":
			continue
		var d := pos.distance_to(Vector2(ag["pos"]))
		if d <= best_d:
			best_d = d
			best = ag
	return best


func social_interact(region: Node2D, agent_id: String, mode: String = "greet") -> Dictionary:
	var ag := find_agent(agent_id)
	if ag.is_empty():
		return {"ok": false, "mode": mode, "state": ""}
	if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0:
		return {"ok": false, "mode": mode, "state": str(ag.get("state", ""))}

	var rb = region.get("rage_bridge") if region != null else null
	var ppos: Vector2 = region.get_player_local_pos() if (region != null and region.has_method("get_player_local_pos")) else (Vector2(region.player.position) if (region != null and region.get("player") != null) else Vector2(ag["pos"]))
	var apos := Vector2(ag["pos"])
	if apos.distance_to(ppos) > 2.0:
		ag["dir"] = (ppos - apos).normalized()

	var fac := str(ag.get("faction", "civilian"))
	var rid := str(region.director.current_region_id) if (region != null and region.get("director") != null) else ""
	var notoriety := float(GameState.get_district_notoriety(rid)) if not rid.is_empty() else 0.0
	var wc = GameState.world_clock
	var is_raining := wc != null and bool(wc.is_raining())
	var is_night := wc != null and bool(wc.is_night())
	var dragon_out := GameState.active_companion_stage >= 2 and GameState.companion_posture != "sling"
	var mem := int(ag.get("mem_flags", 0))
	var cur_mood := float(ag.get("mood", 0.0))

	match mode:
		"greet":
			var new_mood := clampf(cur_mood + 0.25, -1.0, 1.0)
			ag["mood"] = new_mood
			ag["mem_flags"] = mem | MEM_GREETED
			ag["social_cd"] = 2.4
			var grudge := float(GameState.get_npc_grudge(agent_id))
			if grudge > 0.0 and grudge < 35.0:
				GameState.add_npc_grudge(agent_id, -8.0)
			var line := "Good day to you, lad."
			if (mem & MEM_HELPED) != 0:
				line = "Good to see you again—folk haven't forgotten your help."
			elif dragon_out:
				line = "Saints keep us... mind that black-and-gold winged shadow!"
			elif is_raining:
				line = "Foul Flemish rain—keep your cloak dry, lad."
			elif is_night:
				line = "Keep to the lantern light tonight, boy."
			elif notoriety >= 30.0:
				line = "Watch your step round here—the watch is jumpy."
			elif fac == "watch":
				line = "Keep the peace and move along, lad."
			elif fac == "merchant":
				line = "Fair coin and dry goods—good day, young friend."
			ag["bark"] = line
			ag["bark_t"] = 2.8
			if rb != null and rb.has_method("record_social_action"):
				rb.record_social_action(agent_id, SOCIAL_GREET, 0.25, MEM_GREETED)
			_sync_social_bark_to_ref(ag, true)
			return {"ok": true, "mode": "greet", "state": str(ag["state"]), "mood": new_mood, "bark": line}

		"antagonize":
			var new_mood := clampf(cur_mood - 0.40, -1.0, 1.0)
			ag["mood"] = new_mood
			ag["mem_flags"] = mem | MEM_ANTAGONIZED
			var strikes := int(ag.get("antag_strikes", 0)) + 1
			ag["antag_strikes"] = strikes
			ag["social_cd"] = 1.6
			if rb != null and rb.has_method("record_social_action"):
				rb.record_social_action(agent_id, SOCIAL_ANTAGONIZE, -0.40, MEM_ANTAGONIZED)
			var line := ""
			if strikes == 1:
				line = "Watch your tongue, boy." if fac == "watch" else "Mind your manners—keep walking!"
			elif strikes == 2:
				line = "One more word and you'll taste cobbles!"
				if rb != null and rb.has_method("emit_acoustic_event"):
					rb.emit_acoustic_event(0, apos, 160.0, 0.9)
			else:
				if float(ag.get("courage", 0.4)) >= 0.45 or fac in ["watch", "merchant", "inquisitor"]:
					ag["state"] = "brawl_player"
					ag["chase_lose_t"] = 7.0
					line = "That's it—come here, you little whelp!"
					if rb != null and rb.has_method("emit_acoustic_event"):
						rb.emit_acoustic_event(1, apos, 210.0, 1.1)
				else:
					ag["state"] = "flee_to_guard"
					line = "Watchmen! This boy's looking for blood!"
			ag["bark"] = line
			ag["bark_t"] = 2.8
			_sync_social_bark_to_ref(ag, true)
			return {"ok": true, "mode": "antagonize", "state": str(ag["state"]), "mood": new_mood, "strikes": strikes, "bark": line}

		"defuse":
			var st := str(ag.get("state", "normal"))
			var can_defuse := (cur_mood > -0.82) or (GameState.dragon_bond >= 20) or (int(ag.get("antag_strikes", 0)) <= 3)
			if can_defuse and (st in ["brawl_player", "pursue_player"] or cur_mood < 0.0 or int(ag.get("antag_strikes", 0)) > 0):
				ag["state"] = "normal"
				ag["chase_lose_t"] = 0.0
				ag["antag_strikes"] = 0
				ag["mood"] = clampf(maxf(cur_mood + 0.35, -0.10), -1.0, 1.0)
				ag["social_cd"] = 2.5
				var line := "Alright—move along then, no more trouble."
				ag["bark"] = line
				ag["bark_t"] = 2.6
				if rb != null and rb.has_method("record_social_action"):
					rb.record_social_action(agent_id, SOCIAL_DEFUSE, 0.35, 0)
				_sync_social_bark_to_ref(ag, false)
				return {"ok": true, "mode": "defuse", "state": "normal", "mood": float(ag["mood"]), "bark": line}
			var fail_line := "Too late for soft words now!"
			ag["bark"] = fail_line
			ag["bark_t"] = 2.2
			_sync_social_bark_to_ref(ag, false)
			return {"ok": false, "mode": "defuse", "state": st, "mood": cur_mood, "bark": fail_line}

	return {"ok": false, "mode": mode, "state": str(ag.get("state", "normal"))}


func on_acoustic_chaos(region: Node2D, kind: int, pos: Vector2, radius: float) -> int:
	if region == null or radius <= 1.0:
		return 0
	var reacted := 0
	var barked := 0
	for ag: Dictionary in agents:
		if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0 or float(ag.get("stun_t", 0.0)) > 0.0:
			continue
		if str(ag.get("state", "normal")) != "normal":
			continue
		var apos := Vector2(ag["pos"])
		var d := apos.distance_to(pos)
		if d > radius:
			continue
		reacted += 1
		var fac := str(ag.get("faction", "civilian"))
		var to_ev := (pos - apos).normalized() if d > 2.0 else Vector2.DOWN
		if kind == 1:  # ACOUSTIC_BRAWL -> nearby folk rubberneck
			if fac in ["watch", "inquisitor"] and d <= radius * 0.85:
				ag["dir"] = to_ev
				if barked < 2 and float(ag.get("bark_t", 0.0)) <= 0.0:
					ag["bark"] = "Break it up! What's that ruckus?!"
					ag["bark_t"] = 2.6
					barked += 1
			else:
				ag["rubberneck_t"] = 4.2
				ag["rubberneck_pos"] = pos
				ag["dir"] = to_ev
				if barked < 2 and float(ag.get("bark_t", 0.0)) <= 0.0:
					ag["bark"] = "A scuffle in the lane—stand back!"
					ag["bark_t"] = 2.4
					barked += 1
		elif kind in [2, 3, 4]:  # CRASH, BLAST, DRAGON_ROAR
			ag["dir"] = to_ev if fac in ["watch", "inquisitor"] else -to_ev
			if kind == 4:
				ag["mem_flags"] = int(ag.get("mem_flags", 0)) | MEM_SAW_DRAGON
			if barked < 2 and float(ag.get("bark_t", 0.0)) <= 0.0:
				if kind == 4:
					ag["bark"] = "Merciful saints—hear that roar!"
				elif kind == 3:
					ag["bark"] = "Powder keg! Take cover!"
				else:
					ag["bark"] = "Watch the timber—clear the road!"
				ag["bark_t"] = 2.6
				barked += 1
		_sync_social_bark_to_ref(ag, true)
	return reacted


func spread_rumor(region: Node2D, origin_pos: Vector2, mem_bit: int, mood_delta: float, radius: float = 240.0) -> int:
	var reached := 0
	var seed_id := ""
	var best_d := radius
	for ag: Dictionary in agents:
		if bool(ag.get("in_water", false)) or int(ag.get("hp", 0)) <= 0:
			continue
		var d := Vector2(ag["pos"]).distance_to(origin_pos)
		if d <= radius:
			ag["mem_flags"] = int(ag.get("mem_flags", 0)) | mem_bit
			ag["mood"] = clampf(float(ag.get("mood", 0.0)) + mood_delta * 0.45, -1.0, 1.0)
			reached += 1
			if d < best_d:
				best_d = d
				seed_id = str(ag["id"])
	if region != null and not seed_id.is_empty():
		var rb = region.get("rage_bridge")
		if rb != null and rb.has_method("record_social_action"):
			rb.record_social_action(seed_id, SOCIAL_HELP if (mem_bit & MEM_HELPED) != 0 else SOCIAL_CRIME_WITNESS, mood_delta, mem_bit)
		if rb != null and rb.has_method("propagate_gossip"):
			rb.propagate_gossip(seed_id, radius)
	return reached


func _sync_social_bark_to_ref(ag: Dictionary, do_hop: bool) -> void:
	var rd = ag.get("ref_dict", null)
	if rd is Dictionary:
		rd["dir"] = Vector2(ag["dir"])
		if float(ag.get("bark_t", 0.0)) > 0.0:
			rd["bark"] = str(ag["bark"])
			rd["bark_t"] = float(ag["bark_t"])
		if do_hop and rd.has("hop_t"):
			rd["hop_t"] = maxf(float(rd["hop_t"]), 0.24)


func trigger_faction_hit(_region: Node2D, attacker_faction: String, victim_faction: String, epicenter: Vector2) -> bool:
	if attacker_faction.is_empty() or victim_faction.is_empty() or attacker_faction == victim_faction:
		return false
	var sparked := false
	for ag: Dictionary in agents:
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0:
			continue
		if Vector2(ag["pos"]).distance_to(epicenter) <= 240.0:
			if str(ag["faction"]) in [attacker_faction, victim_faction]:
				ag["state"] = "fight_faction"
				ag["target_id"] = victim_faction if str(ag["faction"]) == attacker_faction else attacker_faction
				ag["bark"] = "Watch your swing, idiot!"
				ag["bark_t"] = 2.5
				sparked = true
	return sparked


func on_dragon_display(region: Node2D, pos: Vector2, stage: int) -> void:
	if stage >= 2:
		report_crime(region, "dragon_menace", pos, "", 35.0)


func ignite_actor_at(region: Node2D, pos: Vector2, radius: float) -> int:
	var n := 0
	for ag: Dictionary in agents:
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0:
			continue
		if Vector2(ag["pos"]).distance_to(pos) <= radius:
			ag["burning_t"] = 4.5
			ag["state"] = "burning_panic"
			ag["bark"] = "MY CLOAK! WATER!"
			ag["bark_t"] = 2.8
			n += 1
	if n > 0 and region != null:
		SoundManager.play_alert_horn()
	return n


func apply_blast_at(region: Node2D, pos: Vector2, radius: float) -> void:
	for ag: Dictionary in agents:
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0:
			continue
		var d := Vector2(ag["pos"]).distance_to(pos)
		if d <= radius:
			var push := (Vector2(ag["pos"]) - pos).normalized() if d > 1.0 else Vector2.RIGHT
			ag["hp"] = maxi(0, int(ag["hp"]) - 2)
			ag["stun_t"] = maxf(float(ag["stun_t"]), 3.0)
			ag["burning_t"] = maxf(float(ag["burning_t"]), 3.5)
			ag["state"] = "burning_panic" if int(ag["hp"]) > 0 else "downed"
			force_move_agent(region, str(ag["id"]), Vector2(ag["pos"]) + push * 34.0)


func on_knife_slash(region: Node2D, tip_pos: Vector2, dir: Vector2) -> bool:
	var hit := false
	for ag: Dictionary in agents:
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0:
			continue
		if Vector2(ag["pos"]).distance_to(tip_pos) <= 44.0:
			ag["hp"] = maxi(0, int(ag["hp"]) - 1)
			ag["stun_t"] = maxf(float(ag["stun_t"]), 0.65)
			force_move_agent(region, str(ag["id"]), Vector2(ag["pos"]) + dir.normalized() * 14.0)
			if int(ag["hp"]) <= 0:
				ag["state"] = "downed"
			SoundManager.play_hit()
			hit = true
	if hit:
		report_crime(region, "assault", tip_pos, "", 30.0)
	return hit


func check_prop_impact(region: Node2D, prop: Dictionary, prop_pos: Vector2) -> bool:
	for ag: Dictionary in agents:
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0:
			continue
		if Vector2(ag["pos"]).distance_to(prop_pos) <= 26.0:
			ag["hp"] = maxi(0, int(ag["hp"]) - 1)
			ag["stun_t"] = maxf(float(ag["stun_t"]), 2.0)
			var push := Vector2(prop["vel"]).normalized() * 24.0
			force_move_agent(region, str(ag["id"]), Vector2(ag["pos"]) + push)
			SoundManager.play_hit()
			report_crime(region, "assault", prop_pos, str(ag["id"]), 25.0)
			return true
	return false


func check_tripwire_hit(region: Node2D, pa: Vector2, pb: Vector2) -> bool:
	for ag: Dictionary in agents:
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0 or float(ag["stun_t"]) > 0.0:
			continue
		if str(ag["state"]) in ["pursue_player", "brawl_player", "flee_to_guard"] or str(ag["faction"]) in ["watch", "inquisitor"]:
			var cp := Geometry2D.get_closest_point_to_segment(Vector2(ag["pos"]), pa, pb)
			if Vector2(ag["pos"]).distance_to(cp) <= 18.0:
				ag["stun_t"] = 3.2
				ag["bark"] = "Gah—rope!"
				ag["bark_t"] = 1.8
				_sync_to_ref(ag, region)
				return true
	return false


func force_move_agent(region: Node2D, agent_id: String, target_pos: Vector2) -> void:
	var ag := find_agent(agent_id)
	if ag.is_empty():
		return
	ag["pos"] = target_pos
	if region != null and region.get("sandbox_physics") != null and region.sandbox_physics.is_point_in_water(region, target_pos):
		ag["in_water"] = true
		ag["burning_t"] = 0.0
		ag["hp"] = 0
		ag["state"] = "in_water"
		SoundManager.play_splash()
	_sync_to_ref(ag, region)


func step(delta: float, region: Node2D) -> void:
	if region == null:
		return
	var cols: Array[Rect2] = []
	var cols_loaded := false
	var ppos: Vector2 = region.get_player_local_pos() if region.has_method("get_player_local_pos") else (region.get("player").position if region.get("player") != null else Vector2.ZERO)
	var rid := str(region.get("director").current_region_id) if region.get("director") != null else ""
	const AGENT_ACTIVE_DIST_SQ := 1100.0 * 1100.0
	var frame_i := Engine.get_process_frames()

	for idx in range(agents.size()):
		var ag: Dictionary = agents[idx]
		ag["bark_t"] = maxf(0.0, float(ag["bark_t"]) - delta)
		ag["attack_cd"] = maxf(0.0, float(ag["attack_cd"]) - delta)
		ag["social_cd"] = maxf(0.0, float(ag.get("social_cd", 0.0)) - delta)
		ag["follow_warn_cd"] = maxf(0.0, float(ag.get("follow_warn_cd", 0.0)) - delta)
		if float(ag.get("rubberneck_t", 0.0)) > 0.0:
			ag["rubberneck_t"] = maxf(0.0, float(ag["rubberneck_t"]) - delta)
		if bool(ag["in_water"]) or int(ag["hp"]) <= 0:
			_sync_to_ref(ag, region)
			continue
		if float(ag["stun_t"]) > 0.0:
			ag["stun_t"] = maxf(0.0, float(ag["stun_t"]) - delta)
			_sync_to_ref(ag, region)
			continue

		var st := str(ag["state"])
		var apos := Vector2(ag["pos"])
		if st == "normal":
			if ag["ref_dict"] is Dictionary and (ag["ref_dict"] as Dictionary).has("pos"):
				ag["pos"] = Vector2(ag["ref_dict"]["pos"])
				if float(ag.get("rubberneck_t", 0.0)) > 0.0:
					var rpos := Vector2(ag.get("rubberneck_pos", apos))
					if apos.distance_to(rpos) > 4.0:
						ag["dir"] = (rpos - apos).normalized()
						ag["ref_dict"]["dir"] = ag["dir"]
				else:
					ag["dir"] = Vector2(ag["ref_dict"].get("dir", ag["dir"]))
			continue
		# Throttle distant active witnesses/agents beyond 1100px from player
		if apos.distance_squared_to(ppos) > AGENT_ACTIVE_DIST_SQ and ((frame_i + idx) % 6 != 0):
			continue
		if not cols_loaded:
			cols = _get_cols(region)
			cols_loaded = true

		match st:
			"burning_panic":
				ag["burning_t"] = maxf(0.0, float(ag["burning_t"]) - delta)
				var wtarget := _nearest_water_point(region, apos)
				var mdir := (wtarget - apos).normalized() if apos.distance_to(wtarget) > 4.0 else Vector2.DOWN
				apos = region.steer_and_move_actor(apos, mdir, 148.0, delta, cols, 10.0)
				ag["pos"] = apos
				ag["dir"] = mdir
				if region.sandbox_physics.is_point_in_water(region, apos) or float(ag["burning_t"]) <= 0.0:
					ag["burning_t"] = 0.0
					ag["state"] = "normal"
					SoundManager.play_splash()
			"flee_to_guard":
				var g_near := _nearest_guard(apos)
				if g_near.is_empty():
					var away: Vector2 = (apos - ppos).normalized() if apos.distance_to(ppos) > 1.0 else Vector2.RIGHT
					ag["pos"] = region.steer_and_move_actor(apos, away, 128.0, delta, cols, 10.0)
					ag["dir"] = away
				else:
					var gpos := Vector2(g_near["pos"])
					var to_g := (gpos - apos).normalized() if apos.distance_to(gpos) > 1.0 else Vector2.RIGHT
					ag["pos"] = region.steer_and_move_actor(apos, to_g, 132.0, delta, cols, 10.0)
					ag["dir"] = to_g
					if apos.distance_to(gpos) <= 42.0:
						g_near["state"] = "pursue_player"
						g_near["chase_lose_t"] = 8.0
						g_near["bark"] = "Get that troublemaker!"
						g_near["bark_t"] = 2.4
						GameState.add_district_notoriety(rid, 6.0)
						ag["state"] = "normal"
			"hesitate_dragon":
				var away_d: Vector2 = (apos - ppos).normalized() if apos.distance_to(ppos) > 1.0 else Vector2.LEFT
				ag["pos"] = region.steer_and_move_actor(apos, away_d, 94.0, delta, cols, 10.0)
				ag["dir"] = away_d
				if apos.distance_to(ppos) > 280.0:
					ag["state"] = "normal"
			"brawl_player", "pursue_player":
				var to_p: Vector2 = (ppos - apos).normalized() if apos.distance_to(ppos) > 1.0 else Vector2.DOWN
				var dist_p := apos.distance_to(ppos)
				if dist_p > 380.0:
					ag["chase_lose_t"] = float(ag["chase_lose_t"]) - delta
					if float(ag["chase_lose_t"]) <= 0.0:
						ag["state"] = "normal"
						continue
				if dist_p > 34.0:
					var spd := 98.0 if st == "pursue_player" else 88.0
					var mv: Vector2 = region.compute_nav_move_dir(apos, ppos, cols, 10.0)
					ag["pos"] = region.steer_and_move_actor(apos, mv, spd, delta, cols, 10.0)
					ag["dir"] = mv if mv.length_squared() > 0.01 else to_p
				elif float(ag["attack_cd"]) <= 0.0 and region.player != null and not region.player.is_invulnerable():
					ag["attack_cd"] = 1.15
					GameState.boy_hp = maxi(0, GameState.boy_hp - 1)
					region.player.trigger_hurt_flash()
					SoundManager.play_hit()
					if region.ui != null:
						region.ui.refresh_hud()
					if GameState.boy_hp <= 0:
						_handle_busted_recovery(region)
			"fight_faction":
				var enemy_ag := _nearest_faction_foe(apos, str(ag["target_id"]))
				if enemy_ag.is_empty():
					ag["state"] = "normal"
				else:
					var epos := Vector2(enemy_ag["pos"])
					var mv := (epos - apos).normalized() if apos.distance_to(epos) > 1.0 else Vector2.RIGHT
					if apos.distance_to(epos) > 30.0:
						ag["pos"] = region.steer_and_move_actor(apos, mv, 96.0, delta, cols, 10.0)
						ag["dir"] = mv
					elif float(ag["attack_cd"]) <= 0.0:
						ag["attack_cd"] = 0.95
						enemy_ag["hp"] = maxi(0, int(enemy_ag["hp"]) - 1)
						SoundManager.play_hit()
			"looting":
				var down_ag := _nearest_downed_actor(apos)
				if down_ag.is_empty():
					ag["state"] = "normal"
				else:
					var mv := (Vector2(down_ag["pos"]) - apos).normalized()
					ag["pos"] = region.steer_and_move_actor(apos, mv, 84.0, delta, cols, 10.0)
					if apos.distance_to(Vector2(down_ag["pos"])) <= 24.0:
						ag["state"] = "normal"
		_sync_to_ref(ag, region)


func _handle_busted_recovery(region: Node2D) -> void:
	for ag: Dictionary in agents:
		if str(ag["state"]) in ["pursue_player", "brawl_player"]:
			ag["state"] = "normal"
	GameState.boy_hp = GameState.boy_max_hp
	var fine := mini(GameState.player_coins, 4)
	GameState.player_coins -= fine
	if region.ui != null:
		region.ui.refresh_hud()


func _sync_to_ref(ag: Dictionary, region: Node2D) -> void:
	var rd = ag.get("ref_dict", null)
	if not (rd is Dictionary):
		return
	var d: Dictionary = rd
	d["pos"] = Vector2(ag["pos"])
	d["dir"] = Vector2(ag["dir"])
	if d.has("stun"):
		d["stun"] = maxf(float(d["stun"]), float(ag["stun_t"]))
	if d.has("hp") and int(ag["hp"]) < int(d["hp"]):
		d["hp"] = int(ag["hp"])
	if bool(ag["in_water"]) and region != null and d.has("suspicion"):
		d["suspicion"] = 0.0


func _count_allies_near(pos: Vector2, radius: float) -> int:
	var n := 0
	for ag: Dictionary in agents:
		if str(ag["faction"]) in ["watch", "inquisitor"] and int(ag["hp"]) > 0 and Vector2(ag["pos"]).distance_to(pos) <= radius:
			n += 1
	return n


func _nearest_guard(pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 480.0
	for ag: Dictionary in agents:
		if str(ag["faction"]) in ["watch", "inquisitor"] and int(ag["hp"]) > 0 and not bool(ag["in_water"]):
			var d := pos.distance_to(Vector2(ag["pos"]))
			if d < best_d:
				best_d = d
				best = ag
	return best


func _nearest_faction_foe(pos: Vector2, target_faction: String) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 360.0
	for ag: Dictionary in agents:
		if str(ag["faction"]) == target_faction and int(ag["hp"]) > 0 and not bool(ag["in_water"]):
			var d := pos.distance_to(Vector2(ag["pos"]))
			if d < best_d:
				best_d = d
				best = ag
	return best


func _nearest_downed_actor(pos: Vector2) -> Dictionary:
	for ag: Dictionary in agents:
		if int(ag["hp"]) <= 0 and Vector2(ag["pos"]).distance_to(pos) <= 280.0:
			return ag
	return {}


func _nearest_water_point(region: Node2D, pos: Vector2) -> Vector2:
	var best_pt := pos + Vector2(0, 120)
	var best_d := INF
	var wl = region.get_node_or_null("EnvWaterLayer")
	if wl != null and wl.get("water_rects") is Array:
		for wr: Rect2 in wl.water_rects:
			var cp := Vector2(clampf(pos.x, wr.position.x + 8.0, wr.end.x - 8.0), clampf(pos.y, wr.position.y + 8.0, wr.end.y - 8.0))
			var d := pos.distance_to(cp)
			if d < best_d:
				best_d = d
				best_pt = cp
	return best_pt


func _get_cols(region: Node2D) -> Array[Rect2]:
	if not _cached_cols.is_empty():
		return _cached_cols
	return _read_cols(region)


func _read_cols(region: Node2D) -> Array[Rect2]:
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


func draw_crime_overlays(canvas: Node2D, region: Node2D, assets) -> void:
	if canvas == null or region == null:
		return
	var cam: Rect2 = region.get_camera_rect(120.0) if region.has_method("get_camera_rect") else Rect2(-1000, -1000, 4000, 4000)
	var font: Font = assets.get_ui_font() if assets != null else ThemeDB.fallback_font
	for ag: Dictionary in agents:
		var pos := Vector2(ag["pos"])
		if not cam.has_point(pos):
			continue
		var st := str(ag["state"])
		if float(ag["burning_t"]) > 0.0:
			canvas.draw_circle(pos + Vector2(0, -18), 7.0, Color(1.0, 0.45, 0.12, 0.72))
		elif st == "flee_to_guard":
			canvas.draw_circle(pos + Vector2(0, -34), 6.0, Color(0.98, 0.82, 0.24))
		elif st in ["brawl_player", "pursue_player", "fight_faction"]:
			canvas.draw_circle(pos + Vector2(0, -34), 6.0, Color(0.95, 0.24, 0.20))
		elif st == "hesitate_dragon":
			canvas.draw_circle(pos + Vector2(0, -34), 6.0, Color(0.48, 0.78, 0.96))
		if float(ag["bark_t"]) > 0.0 and str(ag["bark"]) != "":
			canvas.draw_string(font, pos + Vector2(-46, -42), str(ag["bark"]), HORIZONTAL_ALIGNMENT_CENTER, 120, 10, Color(0.98, 0.94, 0.78))
