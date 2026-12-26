class_name LivingWorld3D
extends Node3D

## Region-agnostic Full-3D Living World director.
## Drives 2-NPC Flemish street gossip, faction infighting brawls, and 7 dynamic
## medieval random encounters (tax_shakedown, runaway_cart, smuggler_drop,
## tavern_brawl, stray_sheep, bounty_crier, peddler_ambush).

signal encounter_started(encounter_id: String, title: String, pos: Vector3)
signal encounter_resolved(encounter_id: String, outcome: String)

const GOSSIP_INTERVAL := 6.5
const GOSSIP_PAIR_RADIUS := 7.0
const GOSSIP_DURATION := 5.5
const ENCOUNTER_INTERVAL := 55.0
const ENCOUNTER_LIFETIME := 65.0

const ENCOUNTER_IDS: Array[String] = [
	"tax_shakedown",
	"runaway_cart",
	"smuggler_drop",
	"tavern_brawl",
	"stray_sheep",
	"bounty_crier",
	"peddler_ambush",
]

const GOSSIP_EXCHANGES: Array = [
	[
		"Heard the Inquisitor's Copper Boiler Barge docked down the Dijle last night.",
		"Aye — belching black soot and guarded by twice the usual pikes.",
	],
	[
		"Lord Van Dalen's Prize Bull broke three oak rails again this morning!",
		"Whoever fetches that beast back will earn a heavy purse.",
	],
	[
		"Saw Lazy Hendrik snoozing behind the flour sacks before midday.",
		"The miller's going to tan his hide if the grain gets damp.",
	],
	[
		"They say the Bailiff's Vault is stuffed with confiscated Flemish silver.",
		"Keep your voice down — the Watch has ears on every corner.",
	],
	[
		"Swear on my grandmother's spindle, I saw a black-and-gold dragon glide over the eaves!",
		"Lay off the abbey ale, friend — though the crows have been awfully quiet.",
	],
]

var _encounter_anchors: Array = [] # [{"pos": Vector3, "tag": String}]
var _npcs_ref: Array = []
var _player_ref = null
var _crime_ref = null
var _sample_ground_cb: Callable = Callable()
var _asset_loader = null

var _gossip_timer: float = 4.0
var _encounter_timer: float = 28.0
var _last_encounter_id: String = ""
var _pending_replies: Array[Dictionary] = [] # {"npc": Node, "line": String, "t": float}

var _encounters_root: Node3D = null
var _active_encounter: Dictionary = {} # {"id", "title", "pos", "node", "t", "resolved", "meta"}


func setup(region_cfg: Dictionary) -> void:
	if _encounters_root != null and is_instance_valid(_encounters_root):
		_encounters_root.queue_free()
	_encounters_root = Node3D.new()
	_encounters_root.name = "LivingEncounters3D"
	add_child(_encounters_root)

	_encounter_anchors = region_cfg.get("encounter_anchors", [])
	_npcs_ref = region_cfg.get("npcs_ref", [])
	_player_ref = region_cfg.get("player_ref", null)
	_crime_ref = region_cfg.get("crime_ref", null)
	_sample_ground_cb = region_cfg.get("sample_ground_cb", Callable())
	_asset_loader = region_cfg.get("asset_loader", null)

	_gossip_timer = 4.0
	_encounter_timer = 32.0
	_pending_replies.clear()
	_active_encounter.clear()


func _sample_ground(pos: Vector3) -> Vector3:
	if _sample_ground_cb.is_valid():
		var y_val = _sample_ground_cb.call(pos.x, pos.z)
		return Vector3(pos.x, float(y_val), pos.z)
	return pos


func _make_mat(col: Color, rough: float = 0.86, metallic: float = 0.0, emission: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_e
	return m


func _make_bark_label(text: String, y_offset: float = 2.0) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = Vector3(0.0, y_offset, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.pixel_size = 0.0055
	lbl.font_size = 32
	lbl.outline_size = 6
	lbl.modulate = Color(1.0, 0.94, 0.78)
	lbl.outline_modulate = Color(0.08, 0.06, 0.05)
	return lbl


func spark_faction_brawl(instigator, victim) -> int:
	if not is_instance_valid(instigator) or not is_instance_valid(victim) or instigator == victim:
		return 0
	if instigator.has_method("start_brawl_with"):
		instigator.call("start_brawl_with", victim)
	if victim.has_method("start_brawl_with"):
		victim.call("start_brawl_with", instigator)

	var count := 2
	var f_a := str(instigator.get("faction")) if "faction" in instigator else "townfolk"
	var f_b := str(victim.get("faction")) if "faction" in victim else "watch"
	var center := ((instigator as Node3D).global_position + (victim as Node3D).global_position) * 0.5
	var rallied := 0

	for npc in _npcs_ref:
		if rallied >= 2:
			break
		if not is_instance_valid(npc) or npc == instigator or npc == victim:
			continue
		if "state" in npc and int(npc.get("state")) != Village3DNpcAI.State.PATROL:
			continue
		var n3d := npc as Node3D
		if n3d == null or n3d.global_position.distance_to(center) > 16.0:
			continue
		var f_n := str(npc.get("faction")) if "faction" in npc else "townfolk"
		var is_civil_side := f_n in ["townfolk", "smuggler", "merchant"]
		var a_is_civil := f_a in ["townfolk", "smuggler", "merchant"]
		var b_is_civil := f_b in ["townfolk", "smuggler", "merchant"]
		if is_civil_side != a_is_civil:
			if npc.has_method("start_brawl_with"):
				npc.call("start_brawl_with", instigator)
				rallied += 1
				count += 1
		elif is_civil_side != b_is_civil:
			if npc.has_method("start_brawl_with"):
				npc.call("start_brawl_with", victim)
				rallied += 1
				count += 1
	return count


func _pick_anchor(preferred_tags: Array[String]) -> Vector3:
	for tag in preferred_tags:
		for a in _encounter_anchors:
			if a is Dictionary and str(a.get("tag", "")).to_lower() == tag:
				return _sample_ground(a.get("pos", Vector3.ZERO))
	if not _encounter_anchors.is_empty():
		var pick = _encounter_anchors[randi() % _encounter_anchors.size()]
		if pick is Dictionary:
			return _sample_ground(pick.get("pos", Vector3.ZERO))
	if is_instance_valid(_player_ref):
		var p := (_player_ref as Node3D).global_position
		return _sample_ground(p + Vector3(8.5, 0.0, 5.5))
	return Vector3.ZERO


func _clear_active_encounter() -> void:
	if _active_encounter.is_empty():
		return
	var node = _active_encounter.get("node", null)
	if is_instance_valid(node):
		(node as Node).queue_free()
	_active_encounter.clear()


func trigger_random_encounter(encounter_id: String = "") -> Dictionary:
	_clear_active_encounter()

	var chosen := encounter_id
	if chosen.is_empty() or not ENCOUNTER_IDS.has(chosen):
		var candidates: Array[String] = []
		for eid in ENCOUNTER_IDS:
			if eid != _last_encounter_id:
				candidates.append(eid)
		chosen = candidates[randi() % candidates.size()]
	_last_encounter_id = chosen

	var root := Node3D.new()
	root.name = "Encounter_%s" % chosen
	_encounters_root.add_child(root)

	var title := ""
	var pos := Vector3.ZERO
	var meta: Dictionary = {}

	match chosen:
		"tax_shakedown":
			title = "Inquisitor Tax Shakedown"
			pos = _pick_anchor(["square", "road", "crossroads"])
			root.position = pos
			_build_tax_shakedown_props(root)
			meta = {"reward_coins": 14, "help_text": "Farmer thanks you (+14 coins)!"}
		"runaway_cart":
			title = "Runaway Brewer's Cart"
			pos = _pick_anchor(["road", "steenweg", "square"])
			root.position = pos
			meta = _build_runaway_cart_props(root)
		"smuggler_drop":
			title = "Reedbank Smuggler Drop"
			pos = _pick_anchor(["river", "reeds", "dock", "outskirts"])
			root.position = pos
			_build_smuggler_drop_props(root)
			meta = {"reward_coins": 18, "grant_smoke": true}
		"tavern_brawl":
			title = "Tavern Yard Brawl"
			pos = _pick_anchor(["tavern", "square"])
			root.position = pos
			_trigger_tavern_brawl(pos)
			meta = {"auto_brawl": true}
		"stray_sheep":
			title = "Stray Flock Sheep"
			pos = _pick_anchor(["crossroads", "farm", "meadow", "road"])
			root.position = pos
			meta = _build_stray_sheep_props(root)
		"bounty_crier":
			title = "Town Bounty Crier"
			pos = _pick_anchor(["square", "market"])
			root.position = pos
			_trigger_bounty_crier(root, pos)
			meta = {"crier": true}
		"peddler_ambush":
			title = "Steenweg Peddler Ambush"
			pos = _pick_anchor(["steenweg", "road", "outskirts"])
			root.position = pos
			_build_peddler_ambush_props(root)
			meta = {"reward_coins": 15}

	_active_encounter = {
		"id": chosen,
		"title": title,
		"pos": pos,
		"node": root,
		"t": ENCOUNTER_LIFETIME,
		"resolved": false,
		"meta": meta,
	}
	encounter_started.emit(chosen, title, pos)
	return {"ok": true, "id": chosen, "title": title, "pos": pos}


func _build_tax_shakedown_props(root: Node3D) -> void:
	var cart := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.5, 0.72, 0.95)
	cm.material = _make_mat(Color(0.38, 0.25, 0.14))
	cart.mesh = cm
	cart.position = Vector3(0.0, 0.52, 0.0)
	root.add_child(cart)

	var sack := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.44
	sm.material = _make_mat(Color(0.74, 0.64, 0.42))
	sack.mesh = sm
	sack.position = Vector3(0.95, 0.24, 0.35)
	root.add_child(sack)

	root.add_child(_make_bark_label("Pay the tithe, farmer — every last groat!", 1.85))


func _build_runaway_cart_props(root: Node3D) -> Dictionary:
	var cart := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.7, 0.65, 1.05)
	cm.material = _make_mat(Color(0.36, 0.24, 0.14))
	cart.mesh = cm
	cart.position = Vector3(0.0, 0.45, 0.0)
	cart.rotation = Vector3(0.22, 0.35, 0.42)
	root.add_child(cart)

	var barrels: Array = []
	var offsets := [Vector3(1.6, 0.32, 0.5), Vector3(-1.4, 0.32, 1.1), Vector3(0.7, 0.32, -1.5)]
	for off in offsets:
		var b := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.30
		bm.bottom_radius = 0.30
		bm.height = 0.68
		bm.material = _make_mat(Color(0.44, 0.28, 0.15))
		b.mesh = bm
		b.position = off
		b.rotation.z = PI * 0.5
		root.add_child(b)
		barrels.append(b)

	var glint := MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.18
	gm.height = 0.36
	gm.material = _make_mat(Color(1.0, 0.84, 0.28), 0.2, 0.6, Color(1.0, 0.80, 0.22), 1.6)
	glint.mesh = gm
	glint.position = Vector3(1.1, 0.38, 0.9)
	root.add_child(glint)
	return {"barrels": barrels, "reward_coins": 12}


func _build_smuggler_drop_props(root: Node3D) -> void:
	var crate := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.95, 0.72, 0.78)
	cm.material = _make_mat(Color(0.26, 0.19, 0.13))
	crate.mesh = cm
	crate.position = Vector3(0.0, 0.36, 0.0)
	root.add_child(crate)

	var lantern := OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.66, 0.26)
	lantern.light_energy = 1.8
	lantern.omni_range = 6.5
	lantern.position = Vector3(0.55, 0.65, 0.35)
	lantern.shadow_enabled = false
	root.add_child(lantern)

	var orb := MeshInstance3D.new()
	var om := SphereMesh.new()
	om.radius = 0.14
	om.height = 0.28
	om.material = _make_mat(Color(1.0, 0.78, 0.30), 0.2, 0.1, Color(1.0, 0.68, 0.22), 2.2)
	orb.mesh = om
	orb.position = Vector3(0.55, 0.52, 0.35)
	root.add_child(orb)

	root.add_child(_make_bark_label("Keep low... the barge men will be here by dusk.", 1.55))


func _trigger_tavern_brawl(pos: Vector3) -> void:
	var pair: Array = []
	for npc in _npcs_ref:
		if not is_instance_valid(npc):
			continue
		if "state" in npc and int(npc.get("state")) == Village3DNpcAI.State.PATROL:
			pair.append(npc)
		if pair.size() >= 2:
			break
	if pair.size() >= 2:
		spark_faction_brawl(pair[0], pair[1])
		if pair[0].has_method("say"):
			pair[0].call("say", "You spilled my abbey ale, you lout!", 3.2)


func _build_stray_sheep_props(root: Node3D) -> Dictionary:
	var sheep := Node3D.new()
	sheep.name = "StraySheep3D"

	var body := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.42
	bm.height = 0.72
	bm.material = _make_mat(Color(0.93, 0.91, 0.85), 0.95)
	body.mesh = bm
	body.scale = Vector3(0.88, 0.82, 1.25)
	body.position = Vector3(0.0, 0.56, 0.0)
	sheep.add_child(body)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.20
	hm.height = 0.34
	hm.material = _make_mat(Color(0.20, 0.18, 0.17), 0.88)
	head.mesh = hm
	head.position = Vector3(0.0, 0.68, 0.52)
	sheep.add_child(head)

	for lx in [-0.18, 0.18]:
		for lz in [-0.26, 0.26]:
			var leg := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = 0.05
			lm.bottom_radius = 0.04
			lm.height = 0.42
			lm.material = _make_mat(Color(0.18, 0.16, 0.15))
			leg.mesh = lm
			leg.position = Vector3(lx, 0.21, lz)
			sheep.add_child(leg)

	sheep.add_child(_make_bark_label("Baa!", 1.25))
	root.add_child(sheep)
	return {"sheep": sheep, "wander_t": 0.0}


func _trigger_bounty_crier(root: Node3D, pos: Vector3) -> void:
	SoundManager.play_chime()
	var msg := "Hear ye! All's peaceful on the Heverlee road today!"
	if GameState.city_heat >= 55.0:
		msg = "Hear ye! High bounty on a cloaked rascal — Watch on full alert!"
	elif GameState.city_heat >= 15.0:
		msg = "Hear ye! Chalk writs posted for a brazen troublemaker in town!"
	elif GameState.bounty_posters_torn > 0:
		msg = "Hear ye! Somebody's been tearing down the Bailiff's writs!"

	var announced := false
	for npc in _npcs_ref:
		if not is_instance_valid(npc):
			continue
		if "state" in npc and int(npc.get("state")) == Village3DNpcAI.State.PATROL:
			if (npc as Node3D).global_position.distance_to(pos) < 16.0 and npc.has_method("say"):
				npc.call("say", msg, 4.5)
				announced = true
				break
	if not announced:
		root.add_child(_make_bark_label(msg, 2.0))


func _build_peddler_ambush_props(root: Node3D) -> void:
	var pack := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.85, 0.56, 0.62)
	pm.material = _make_mat(Color(0.56, 0.26, 0.18))
	pack.mesh = pm
	pack.position = Vector3(0.0, 0.28, 0.0)
	root.add_child(pack)

	var spice := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.52, 0.42, 0.52)
	sm.material = _make_mat(Color(0.84, 0.62, 0.24))
	spice.mesh = sm
	spice.position = Vector3(0.85, 0.21, 0.45)
	root.add_child(spice)

	root.add_child(_make_bark_label("Help! Cutthroats on the Steenweg!", 1.65))


func interact_active_encounter(player_pos: Vector3) -> Dictionary:
	if _active_encounter.is_empty() or bool(_active_encounter.get("resolved", false)):
		return {"ok": false}
	var e_pos: Vector3 = _active_encounter["pos"]
	if player_pos.distance_to(e_pos) > 3.5:
		return {"ok": false}

	var eid := str(_active_encounter["id"])
	var meta: Dictionary = _active_encounter.get("meta", {})
	var outcome := "resolved"

	match eid:
		"tax_shakedown":
			var coins := int(meta.get("reward_coins", 14))
			GameState.player_coins += coins
			outcome = "Helped the farmer (+%d coins)" % coins
		"runaway_cart":
			var coins := int(meta.get("reward_coins", 12))
			GameState.player_coins += coins
			outcome = "Salvaged spilled wares (+%d coins)" % coins
		"smuggler_drop":
			var coins := int(meta.get("reward_coins", 18))
			GameState.player_coins += coins
			GameState.smoke_pellets += 1
			outcome = "Looted smuggler stash (+%d coins, +1 Smoke-Pellet)" % coins
		"stray_sheep":
			GameState.player_coins += 10
			outcome = "Herded stray sheep safely (+10 coins)"
		"peddler_ambush":
			var coins := int(meta.get("reward_coins", 15))
			GameState.player_coins += coins
			outcome = "Rescued the traveling peddler (+%d coins)" % coins
		_:
			outcome = "Witnessed %s" % str(_active_encounter.get("title", eid))

	_active_encounter["resolved"] = true
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	encounter_resolved.emit(eid, outcome)
	_clear_active_encounter()
	return {"ok": true, "id": eid, "outcome": outcome}


func _try_trigger_gossip() -> void:
	var idle_civs: Array = []
	for npc in _npcs_ref:
		if not is_instance_valid(npc):
			continue
		if "state" in npc and int(npc.get("state")) != Village3DNpcAI.State.PATROL:
			continue
		var fac := str(npc.get("faction")) if "faction" in npc else "townfolk"
		if fac in ["townfolk", "merchant"]:
			idle_civs.append(npc)

	for i in range(idle_civs.size()):
		for j in range(i + 1, idle_civs.size()):
			var a = idle_civs[i]
			var b = idle_civs[j]
			var d := (a as Node3D).global_position.distance_to((b as Node3D).global_position)
			if d <= GOSSIP_PAIR_RADIUS:
				a.set("state", Village3DNpcAI.State.GOSSIP)
				b.set("state", Village3DNpcAI.State.GOSSIP)
				a.set("gossip_partner", b)
				b.set("gossip_partner", a)
				a.set("gossip_timer", GOSSIP_DURATION)
				b.set("gossip_timer", GOSSIP_DURATION)
				var ex: Array = GOSSIP_EXCHANGES[randi() % GOSSIP_EXCHANGES.size()]
				if a.has_method("say"):
					a.call("say", str(ex[0]), 3.0)
				_pending_replies.append({"npc": b, "line": str(ex[1]), "t": 2.3})
				return


func step_living_world(delta: float) -> void:
	# Step delayed gossip replies
	for i in range(_pending_replies.size() - 1, -1, -1):
		_pending_replies[i]["t"] = float(_pending_replies[i]["t"]) - delta
		if float(_pending_replies[i]["t"]) <= 0.0:
			var target_npc = _pending_replies[i]["npc"]
			if is_instance_valid(target_npc) and "state" in target_npc and int(target_npc.get("state")) == Village3DNpcAI.State.GOSSIP:
				if target_npc.has_method("say"):
					target_npc.call("say", str(_pending_replies[i]["line"]), 3.0)
			_pending_replies.remove_at(i)

	# 2-NPC Street Gossip cadence
	_gossip_timer -= delta
	if _gossip_timer <= 0.0:
		_gossip_timer = GOSSIP_INTERVAL
		_try_trigger_gossip()

	# Active encounter animation & lifetime
	if not _active_encounter.is_empty():
		_active_encounter["t"] = float(_active_encounter["t"]) - delta
		var eid := str(_active_encounter["id"])
		var meta: Dictionary = _active_encounter.get("meta", {})
		if eid == "stray_sheep" and meta.has("sheep"):
			var sheep := meta["sheep"] as Node3D
			if is_instance_valid(sheep):
				meta["wander_t"] = float(meta.get("wander_t", 0.0)) + delta
				var wt := float(meta["wander_t"])
				sheep.position.x = sin(wt * 0.7) * 1.8
				sheep.position.z = cos(wt * 0.5) * 1.4
				sheep.rotation.y = atan2(cos(wt * 0.7) * 1.26, -sin(wt * 0.5) * 0.7)
		elif eid == "runaway_cart" and meta.has("barrels"):
			for b in meta["barrels"]:
				if is_instance_valid(b):
					(b as Node3D).rotation.x += delta * 0.8
		if float(_active_encounter["t"]) <= 0.0:
			encounter_resolved.emit(eid, "expired")
			_clear_active_encounter()
	else:
		_encounter_timer -= delta
		if _encounter_timer <= 0.0:
			_encounter_timer = ENCOUNTER_INTERVAL
			trigger_random_encounter()
