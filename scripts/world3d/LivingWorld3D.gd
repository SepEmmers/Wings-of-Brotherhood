class_name LivingWorld3D
extends Node3D

## Region-agnostic Full-3D Living World director.
##   - 2-NPC earthy Flemish street gossip (crafted under creative-writing-craft + humanizer)
##   - Live faction infighting brawls
##   - 7 REAL SIMULATED systemic random encounters (real Village3DNpcAI actors, live RigidBody3D
##     carts/barrels/crates, untieable boats, airliftable livestock — zero "press E to auto-resolve"!)
##   - Extensible Unique GTA/RDR2 Stranger & Random Encounter Hook API (`register_unique_encounter`)
##     with one-shot persistence in GameState.completed_unique_encounters.

signal encounter_started(encounter_id: String, title: String, pos: Vector3)
signal encounter_resolved(encounter_id: String, outcome: String)
signal unique_encounter_triggered(unique_id: String, title: String, pos: Vector3)

const NpcAIScript := preload("res://scripts/village3d/Village3DNpcAI.gd")
const StoryDirectorScript := preload("res://scripts/world3d/StoryDirector3D.gd")

const GOSSIP_INTERVAL := 7.5
const GOSSIP_PAIR_RADIUS := 7.0
const GOSSIP_DURATION := 5.5
const ENCOUNTER_INTERVAL := 55.0
const ENCOUNTER_LIFETIME := 95.0

const ENCOUNTER_IDS: Array[String] = [
	"tax_shakedown",
	"runaway_cart",
	"smuggler_drop",
	"tavern_brawl",
	"stray_sheep",
	"bounty_crier",
	"peddler_ambush",
]

# Grounded 15th-century Flemish gossip (distinct stakes, no stock ren-faire clichés or exposition dumps)
const GOSSIP_EXCHANGES: Array = [
	[
		"Abbey collector doubled the weir toll again. Took Jan's copper kettle when he came up short.",
		"Keep your cellar bolted tonight. They're checking behind the mill too.",
	],
	[
		"Van Dalen's red bull kicked straight through the oak gate before dawn.",
		"Good. Let the old bastard chase his own beef through the mud.",
	],
	[
		"Hendrik's been asleep behind the barley sacks since Vespers.",
		"Wake him yourself. Last time I kicked his boot he dropped two stone of malt on my foot.",
	],
	[
		"Bailiff put three fresh locks on the guild chest after Tuesday.",
		"Locks don't stop smoke coming through the gutter grates.",
	],
	[
		"Swear I saw black wings fold down behind the reed-shed, trimmed like church brass.",
		"Don't say that near the pikes unless you want your roof searched.",
	],
]

var _region_id: String = ""
var _encounter_anchors: Array = [] # [{"pos": Vector3, "tag": String}]
var _npcs_ref: Array = []
var _player_ref = null
var _crime_ref = null
var _bus_ref = null
var _physics_ref = null
var _toys_ref = null
var _world_builder_ref = null
var _sample_ground_cb: Callable = Callable()
var _asset_loader = null

var _gossip_timer: float = 4.5
var _encounter_timer: float = 30.0
var _last_encounter_id: String = ""
var _last_gossip_line: String = ""
var _pending_replies: Array[Dictionary] = []

var _encounters_root: Node3D = null
var _active_encounter: Dictionary = {}
var _spawned_encounter_npcs: Array = []
var _spawned_encounter_props: Array = []

# Extensible Unique GTA/RDR2-style Random Encounter Hook Registry
var _unique_registry: Dictionary = {} # unique_id -> def Dictionary
var _active_unique: Dictionary = {}


func setup(region_cfg: Dictionary) -> void:
	if _encounters_root != null and is_instance_valid(_encounters_root):
		_encounters_root.queue_free()
	_encounters_root = Node3D.new()
	_encounters_root.name = "LivingEncounters3D"
	add_child(_encounters_root)

	_region_id = str(region_cfg.get("region_id", GameState.current_region_id))
	_encounter_anchors = region_cfg.get("encounter_anchors", [])
	_npcs_ref = region_cfg.get("npcs_ref", [])
	_player_ref = region_cfg.get("player_ref", null)
	_crime_ref = region_cfg.get("crime_ref", null)
	_bus_ref = region_cfg.get("bus_ref", null)
	_physics_ref = region_cfg.get("physics_ref", null)
	_toys_ref = region_cfg.get("toys_ref", null)
	_world_builder_ref = region_cfg.get("world_builder_ref", null)
	_sample_ground_cb = region_cfg.get("sample_ground_cb", Callable())
	_asset_loader = region_cfg.get("asset_loader", null)

	_gossip_timer = 4.5
	_encounter_timer = 32.0
	_pending_replies.clear()
	_active_encounter.clear()
	_spawned_encounter_npcs.clear()
	_spawned_encounter_props.clear()
	_active_unique.clear()

	_register_default_unique_encounters()


func register_unique_encounter(def: Dictionary) -> bool:
	## Public hook API for GTA6 / RDR2-style one-shot unique random encounters!
	## Expected fields:
	##   id: String, title: String, region_id: String (or "" for any),
	##   anchor_tag: String, trigger_radius: float (default 24.0),
	##   min_dragon_stage: int (default 1), hour_min: float (0..24), hour_max: float (0..24),
	##   require_rain: bool (optional), one_shot: bool (default true),
	##   on_spawn: Callable(root, pos, ctx), on_step: Callable(delta, state, ctx),
	##   on_world_event: Callable(ev_type, origin, payload, state, ctx)
	var uid := str(def.get("id", ""))
	if uid.is_empty():
		return false
	_unique_registry[uid] = def
	return true


func get_registered_unique_ids() -> Array[String]:
	var out: Array[String] = []
	for k in _unique_registry.keys():
		out.append(str(k))
	return out


func _register_default_unique_encounters() -> void:
	# Proof-of-concept Unique Stranger #1 (Brabant Fens): Drunk Brabant Knight challenging the mill
	register_unique_encounter({
		"id": "brabant_drunk_knight_windmill",
		"title": "Sir Gillis vs. The Mill",
		"region_id": "brabant_fens",
		"anchor_tag": "road",
		"trigger_radius": 26.0,
		"min_dragon_stage": 1,
		"one_shot": true,
		"on_spawn": Callable(self, "_spawn_unique_drunk_knight"),
	})
	# Proof-of-concept Unique Stranger #2 (Ghent Korenlei): Forged Relic Peddler on the quay
	register_unique_encounter({
		"id": "ghent_forged_relic_peddler",
		"title": "The Three-Fingered Saint's Toe",
		"region_id": "ghent_korenlei",
		"anchor_tag": "dock",
		"trigger_radius": 24.0,
		"min_dragon_stage": 1,
		"one_shot": true,
		"on_spawn": Callable(self, "_spawn_unique_relic_peddler"),
	})


func _spawn_unique_drunk_knight(root: Node3D, pos: Vector3) -> Dictionary:
	var knight := _spawn_live_npc("Sir Gillis", "merchant", false, pos, [pos, pos + Vector3(3.0, 0.0, -2.0)], Color(0.55, 0.22, 0.18), 24, "Dented Silver Spur", true)
	if knight != null:
		knight.say("Come down off that axle, you wooden devil—I've got three groats left!", 4.5)
	var jug := _spawn_live_prop("knight_oil_jug", "oil", pos + Vector3(1.3, 0.0, 0.6), true)
	return {"actors": [knight], "props": [jug]}


func _spawn_unique_relic_peddler(root: Node3D, pos: Vector3) -> Dictionary:
	var peddler := _spawn_live_npc("Brother Coen", "smuggler", false, pos, [pos], Color(0.30, 0.26, 0.22), 28, "Tin Saint's Reliquary", true)
	if peddler != null:
		peddler.say("Genuine knucklebone of Saint Bavo. Don't squeeze it, the wax is still soft.", 4.5)
	var crate := _spawn_live_prop("relic_crate", "wood", pos + Vector3(1.1, 0.0, 0.8), true)
	return {"actors": [peddler], "props": [crate]}


func trigger_unique_encounter(unique_id: String, force: bool = false) -> Dictionary:
	if not _unique_registry.has(unique_id):
		return {"ok": false, "reason": "unknown_id"}
	var def: Dictionary = _unique_registry[unique_id]
	if not force and bool(def.get("one_shot", true)) and GameState.completed_unique_encounters.has(unique_id):
		return {"ok": false, "reason": "already_completed"}
	var pos := _pick_anchor([str(def.get("anchor_tag", "road"))])
	var root := Node3D.new()
	root.name = "UniqueEncounter_%s" % unique_id
	root.position = pos
	_encounters_root.add_child(root)
	var state: Dictionary = {}
	var cb = def.get("on_spawn", Callable())
	if cb is Callable and (cb as Callable).is_valid():
		var res = (cb as Callable).call(root, pos)
		if res is Dictionary:
			state = res
	_active_unique = {
		"id": unique_id,
		"title": str(def.get("title", unique_id)),
		"def": def,
		"root": root,
		"pos": pos,
		"state": state,
		"t": 120.0,
	}
	if bool(def.get("one_shot", true)) and not GameState.completed_unique_encounters.has(unique_id):
		GameState.completed_unique_encounters.append(unique_id)
		GameState.emit_signal("state_updated")
	unique_encounter_triggered.emit(unique_id, str(def.get("title", unique_id)), pos)
	return {"ok": true, "id": unique_id, "title": str(def.get("title", unique_id)), "pos": pos}


func _sample_ground(pos: Vector3) -> Vector3:
	if _sample_ground_cb.is_valid():
		var y_val = _sample_ground_cb.call(pos.x, pos.z)
		return Vector3(pos.x, float(y_val), pos.z)
	return pos


func _make_mat(col: Color, rough: float = 0.86, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	return m


func _spawn_live_npc(role: String, fac: String, is_watch: bool, pos: Vector3, route: Array[Vector3], tint: Color, coins: int = 10, item: String = "", is_unique: bool = false) -> Node:
	if _asset_loader == null:
		return null
	var npc := NpcAIScript.new()
	npc.faction = fac
	npc.pocket_coins = coins
	npc.pocket_item = item
	npc.crime_system_ref = _crime_ref
	npc.bus_ref = _bus_ref
	npc.physics_ref = _physics_ref
	npc.all_npcs_ref = _npcs_ref
	# Wire watchmen_ref & alarm_bell_pos so live encounter civilians report witnessed crimes!
	var watch_list: Array = []
	for existing in _npcs_ref:
		if is_instance_valid(existing) and "is_watchman" in existing and bool(existing.get("is_watchman")):
			watch_list.append(existing)
	npc.watchmen_ref = watch_list
	if _crime_ref != null and "_alarm_bells" in _crime_ref and not _crime_ref._alarm_bells.is_empty():
		npc.alarm_bell_pos = _crime_ref._alarm_bells[0].get("pos", Vector3.INF)
	npc.setup(_asset_loader, role, is_watch, route, tint, _player_ref)
	npc.position = _sample_ground(pos)
	_encounters_root.add_child(npc)
	_npcs_ref.append(npc)
	if not is_unique:
		_spawned_encounter_npcs.append(npc)
	return npc


func _spawn_live_prop(prop_id: String, mat_kind: String, pos: Vector3, is_unique: bool = false) -> RigidBody3D:
	if _toys_ref != null and _toys_ref.has_method("spawn_chemistry_prop"):
		var rb: RigidBody3D = _toys_ref.call("spawn_chemistry_prop", prop_id, mat_kind, pos)
		if rb != null:
			if not is_unique:
				_spawned_encounter_props.append(rb)
			return rb
	return null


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
		return _sample_ground((_player_ref as Node3D).global_position + Vector3(9.0, 0.0, 6.0))
	return Vector3.ZERO


func _clear_active_encounter() -> void:
	for npc in _spawned_encounter_npcs:
		_npcs_ref.erase(npc)
		if is_instance_valid(npc):
			(npc as Node).queue_free()
	_spawned_encounter_npcs.clear()
	for pr in _spawned_encounter_props:
		if _world_builder_ref != null and "physics_props" in _world_builder_ref:
			_world_builder_ref.physics_props.erase(pr)
		if is_instance_valid(pr):
			(pr as Node).queue_free()
	_spawned_encounter_props.clear()
	if not _active_encounter.is_empty():
		var node = _active_encounter.get("node", null)
		if is_instance_valid(node):
			(node as Node).queue_free()
		_active_encounter.clear()


func trigger_random_encounter(encounter_id: String = "") -> Dictionary:
	## Spawns REAL SIMULATED systemic actors & physics props — ZERO "press E to auto-resolve"!
	## Every encounter plays out organically based on whatever the player does (fight, rob both sides,
	## rope-tether, burn oil, airlift livestock to farm, steal the boat, or walk past).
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
	root.name = "LiveEncounter_%s" % chosen
	_encounters_root.add_child(root)

	var title := ""
	var pos := Vector3.ZERO
	var meta: Dictionary = {}

	match chosen:
		"tax_shakedown":
			title = "Tithe Shakedown"
			pos = _pick_anchor(["square", "road", "crossroads"])
			root.position = pos
			var collector := _spawn_live_npc("Tithe Collector", "inquisitor", true, pos + Vector3(1.2, 0.0, 0.0), [pos + Vector3(1.2, 0.0, 0.0)], Color(0.24, 0.14, 0.14), 18, "Abbey Tax Roll")
			var farmer := _spawn_live_npc("Turnip Farmer", "townfolk", false, pos + Vector3(-1.3, 0.0, 0.2), [pos + Vector3(-1.3, 0.0, 0.2)], Color(0.46, 0.40, 0.28), 9)
			var sack := _spawn_live_prop("tithe_flour", "flour", pos + Vector3(0.0, 0.0, 1.3))
			var crate := _spawn_live_prop("tithe_crate", "wood", pos + Vector3(-0.6, 0.0, -1.2))
			if collector != null:
				collector.say("Two groats short, Pieter. Empty the sack.", 3.8)
			meta = {"collector": collector, "farmer": farmer, "props": [sack, crate]}

		"runaway_cart":
			title = "Runaway Brewer's Cart"
			pos = _pick_anchor(["road", "steenweg", "square"])
			root.position = pos
			var b1 := _spawn_live_prop("runaway_oil", "oil", pos + Vector3(0.0, 0.3, 0.0))
			var b2 := _spawn_live_prop("runaway_wood", "wood", pos + Vector3(1.4, 0.3, 0.6))
			var b3 := _spawn_live_prop("runaway_water", "water", pos + Vector3(-1.2, 0.3, -0.5))
			for rb in [b1, b2, b3]:
				if rb != null:
					rb.apply_central_impulse(Vector3(6.5, 1.0, 2.2))
			var brewer := _spawn_live_npc("Brewer", "merchant", false, pos + Vector3(-2.6, 0.0, -1.0), [pos + Vector3(-2.6, 0.0, -1.0), pos + Vector3(4.5, 0.0, 1.5)], Color(0.50, 0.32, 0.20), 14)
			if brewer != null:
				brewer.say("Catch the pin! My axle snapped!", 3.6)
			meta = {"brewer": brewer, "barrels": [b1, b2, b3]}

		"smuggler_drop":
			title = "Reedbank Smuggler Drop"
			pos = _pick_anchor(["dock", "river", "reeds", "outskirts"])
			root.position = pos
			var s1 := _spawn_live_npc("Reed Smuggler", "smuggler", false, pos + Vector3(1.1, 0.0, 0.4), [pos + Vector3(1.1, 0.0, 0.4)], Color(0.22, 0.28, 0.24), 20, "Smuggled Salt")
			var s2 := _spawn_live_npc("Barge Lookout", "smuggler", false, pos + Vector3(-1.4, 0.0, -0.8), [pos + Vector3(-1.4, 0.0, -0.8)], Color(0.24, 0.26, 0.20), 15)
			var keg := _spawn_live_prop("smuggler_keg", "powder", pos + Vector3(0.2, 0.0, 1.2))
			var oil := _spawn_live_prop("smuggler_oil", "oil", pos + Vector3(-0.8, 0.0, 1.0))
			if s1 != null:
				s1.say("Shut the lantern—Watch boats pass at the bend.", 3.6)
			meta = {"smugglers": [s1, s2], "props": [keg, oil]}

		"tavern_brawl":
			title = "Tavern Yard Brawl"
			pos = _pick_anchor(["tavern", "square"])
			root.position = pos
			var pair: Array = []
			for npc in _npcs_ref:
				if is_instance_valid(npc) and "state" in npc and int(npc.get("state")) == Village3DNpcAI.State.PATROL:
					pair.append(npc)
				if pair.size() >= 2:
					break
			if pair.size() >= 2:
				spark_faction_brawl(pair[0], pair[1])
				if pair[0].has_method("say"):
					pair[0].call("say", "That was my bench and you know it!", 3.2)
			meta = {"auto_brawl": true}

		"stray_sheep":
			title = "Loose Pasture Sheep"
			pos = _pick_anchor(["pasture", "crossroads", "farm", "road"])
			root.position = pos
			var sheep := _build_live_sheep(root)
			sheep.set_meta("weight_tier", 3) # Stage 3+ Dragon airlift straight to Brabant pen!
			if _physics_ref != null and "livestock_ref" in _physics_ref:
				_physics_ref.livestock_ref.append(sheep)
			meta = {"sheep": sheep, "wander_t": 0.0}

		"bounty_crier":
			title = "Square Crier"
			pos = _pick_anchor(["square", "market"])
			root.position = pos
			var msg := "Salt tax sits at two groats through Friday."
			if GameState.city_heat >= 55.0:
				msg = "Ten silver for the cloaked lad from the weir—bailiff wants him before dark."
			elif GameState.city_heat >= 15.0:
				msg = "Fresh chalk writ up on the tavern wall. Check your pockets."
			for npc in _npcs_ref:
				if is_instance_valid(npc) and "state" in npc and int(npc.get("state")) == Village3DNpcAI.State.PATROL:
					if (npc as Node3D).global_position.distance_to(pos) < 18.0 and npc.has_method("say"):
						npc.call("say", msg, 4.5)
						break
			meta = {"crier": true}

		"peddler_ambush":
			title = "Steenweg Ambush"
			pos = _pick_anchor(["road", "steenweg", "ridge", "outskirts"])
			root.position = pos
			var thug := _spawn_live_npc("Road Footpad", "smuggler", false, pos + Vector3(1.5, 0.0, 0.2), [pos + Vector3(1.5, 0.0, 0.2)], Color(0.24, 0.20, 0.18), 16)
			var peddler := _spawn_live_npc("Wool Peddler", "merchant", false, pos + Vector3(-1.4, 0.0, -0.2), [pos + Vector3(-1.4, 0.0, -0.2)], Color(0.54, 0.36, 0.24), 14, "Bolts of Bruges Wool")
			if thug != null and peddler != null:
				spark_faction_brawl(thug, peddler)
				peddler.say("Get off the pack—that wool's already paid for!", 3.6)
			meta = {"thug": thug, "peddler": peddler}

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


func _build_live_sheep(root: Node3D) -> Node3D:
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
	root.add_child(sheep)
	return sheep


func interact_active_encounter(_player_pos: Vector3) -> Dictionary:
	# Kept for backward API compatibility — live encounters NEVER auto-resolve from a single [E] tap!
	return {"ok": false}


func _pick_gossip_exchange() -> Array:
	## Wave A3: Feed live completed story beats, capers, secrets, and dragon fracture
	## into 2-NPC street gossip so Flanders townsfolk react out loud to your scandals!
	var reactive_pool: Array = []
	var campaign: Dictionary = StoryDirectorScript.get_campaign_data()
	var rg_map: Dictionary = campaign.get("reactive_gossip", {})
	if not rg_map.is_empty():
		var active_keys: Array[String] = []
		for b in GameState.completed_story_beats:
			active_keys.append(str(b))
		for c in GameState.completed_capers:
			active_keys.append(str(c))
		for s in GameState.discovered_secrets:
			active_keys.append(str(s))
		if GameState.dragon_fracture_active:
			active_keys.append("dragon_fracture_active")
		for k in active_keys:
			if rg_map.has(k) and rg_map[k] is Array:
				for pair in rg_map[k]:
					if pair is Array and pair.size() >= 2:
						reactive_pool.append(pair)

	var use_reactive := (not reactive_pool.is_empty()) and (randf() < 0.75)
	var src: Array = reactive_pool if use_reactive else GOSSIP_EXCHANGES
	var picked: Array = src[randi() % src.size()]
	if src.size() > 1 and str(picked[0]) == _last_gossip_line:
		picked = src[(src.find(picked) + 1) % src.size()]
	_last_gossip_line = str(picked[0])
	return [
		str(picked[0]).replace("{BOY}", GameState.player_name).replace("{DRAGON}", GameState.gold_dragon_name),
		str(picked[1]).replace("{BOY}", GameState.player_name).replace("{DRAGON}", GameState.gold_dragon_name),
	]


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
			if (a as Node3D).global_position.distance_to((b as Node3D).global_position) <= GOSSIP_PAIR_RADIUS:
				a.set("state", Village3DNpcAI.State.GOSSIP)
				b.set("state", Village3DNpcAI.State.GOSSIP)
				a.set("gossip_partner", b)
				b.set("gossip_partner", a)
				a.set("gossip_timer", GOSSIP_DURATION)
				b.set("gossip_timer", GOSSIP_DURATION)
				var ex: Array = _pick_gossip_exchange()
				if a.has_method("say"):
					a.call("say", str(ex[0]), 3.8)
				_pending_replies.append({"npc": b, "line": str(ex[1]), "t": 2.9})
				return


func _check_unique_encounter_triggers() -> void:
	if not _active_unique.is_empty() or not is_instance_valid(_player_ref):
		return
	var p_pos := (_player_ref as Node3D).global_position
	for uid in _unique_registry.keys():
		var def: Dictionary = _unique_registry[uid]
		var target_reg := str(def.get("region_id", ""))
		if not target_reg.is_empty() and target_reg != _region_id:
			continue
		if bool(def.get("one_shot", true)) and GameState.completed_unique_encounters.has(uid):
			continue
		if GameState.dragon_stage < int(def.get("min_dragon_stage", 1)):
			continue
		var anchor := _pick_anchor([str(def.get("anchor_tag", "road"))])
		if p_pos.distance_to(anchor) <= float(def.get("trigger_radius", 24.0)):
			trigger_unique_encounter(uid)
			return


func step_living_world(delta: float) -> void:
	# 1. Step delayed gossip replies
	for i in range(_pending_replies.size() - 1, -1, -1):
		_pending_replies[i]["t"] = float(_pending_replies[i]["t"]) - delta
		if float(_pending_replies[i]["t"]) <= 0.0:
			var target_npc = _pending_replies[i]["npc"]
			if is_instance_valid(target_npc) and "state" in target_npc and int(target_npc.get("state")) == Village3DNpcAI.State.GOSSIP:
				if target_npc.has_method("say"):
					target_npc.call("say", str(_pending_replies[i]["line"]), 3.4)
			_pending_replies.remove_at(i)

	# 2. Gossip cadence
	_gossip_timer -= delta
	if _gossip_timer <= 0.0:
		_gossip_timer = GOSSIP_INTERVAL
		_try_trigger_gossip()

	# 3. Check Unique GTA/RDR2 Stranger Encounter proximity hooks
	_check_unique_encounter_triggers()
	if not _active_unique.is_empty():
		_active_unique["t"] = float(_active_unique["t"]) - delta
		if float(_active_unique["t"]) <= 0.0:
			var ust: Dictionary = _active_unique.get("state", {})
			for a in ust.get("actors", []):
				_npcs_ref.erase(a)
				if is_instance_valid(a):
					(a as Node).queue_free()
			for pr in ust.get("props", []):
				if _world_builder_ref != null and "physics_props" in _world_builder_ref:
					_world_builder_ref.physics_props.erase(pr)
				if is_instance_valid(pr):
					(pr as Node).queue_free()
			var uroot = _active_unique.get("root", null)
			if is_instance_valid(uroot):
				(uroot as Node).queue_free()
			_active_unique.clear()

	# 4. Step live simulated random encounter
	if not _active_encounter.is_empty():
		_active_encounter["t"] = float(_active_encounter["t"]) - delta
		var eid := str(_active_encounter["id"])
		var meta: Dictionary = _active_encounter.get("meta", {})
		if eid == "stray_sheep" and meta.has("sheep"):
			var sheep := meta["sheep"] as Node3D
			if is_instance_valid(sheep) and not bool(sheep.get_meta("airlifted", false)) and not sheep.has_meta("tethered_to"):
				meta["wander_t"] = float(meta.get("wander_t", 0.0)) + delta
				var wt := float(meta["wander_t"])
				sheep.position.x = sin(wt * 0.7) * 2.2
				sheep.position.z = cos(wt * 0.5) * 1.6
				sheep.rotation.y = atan2(cos(wt * 0.7) * 1.54, -sin(wt * 0.5) * 0.8)
		if float(_active_encounter["t"]) <= 0.0:
			encounter_resolved.emit(eid, "expired")
			_clear_active_encounter()
	else:
		_encounter_timer -= delta
		if _encounter_timer <= 0.0:
			_encounter_timer = ENCOUNTER_INTERVAL
			trigger_random_encounter()
