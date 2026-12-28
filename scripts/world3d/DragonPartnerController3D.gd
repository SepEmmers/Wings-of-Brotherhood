class_name DragonPartnerController3D
extends Node3D

## GTA 6-Inspired Companion / Partner AI Controller for the Golden Dragon (Zero Character Switching).
## Drives context-sensitive partner commands inspired by real-time criminal duo teamwork:
##   - SPLIT_UP: Dragon peels off to a distant perch/treeline so it doesn't spook horses or cause town panic.
##   - DISTRACT_WATCH: Context shift during active pursuit — dragon peels away, roars & pulls guards off you!
##   - REGROUP ([H] whistle): Recalls your dragon (your ONLY bonded mount) from anywhere in the region.
##   - HAUL_TO_FARM / FENCE_LOOT: Physicalized partner logistics — dragon carries stolen cattle, crates,
##     carts, or boats (respecting Stage 1-4 weight gates!) to your Brabant Farm or Smuggler Fence, then returns.
##   - GUARD_ASSET: Dragon watches over your moored boat, stolen cart, or gate while you work on foot.

signal partner_order_changed(order: String, detail: String)
signal partner_delivery_completed(mode: String, item_label: String, value: int)

enum Order { FOLLOW, SPLIT_UP, DISTRACT_WATCH, HAUL_TO_FARM, FENCE_LOOT, GUARD_ASSET }

const ORDER_NAMES := {
	Order.FOLLOW: "Follow",
	Order.SPLIT_UP: "Split Up",
	Order.DISTRACT_WATCH: "Distract Watch",
	Order.HAUL_TO_FARM: "Haul to Farm",
	Order.FENCE_LOOT: "Fence Loot",
	Order.GUARD_ASSET: "Guard Spot",
}

var dragon = null
var player = null
var bus = null
var npcs_ref: Array = []

var current_order: int = Order.FOLLOW
var order_anchor: Vector3 = Vector3.ZERO
var _haul_target: Node3D = null
var _haul_dest: Vector3 = Vector3.ZERO
var _haul_mode: String = "farm" # "farm" | "fence"
var _haul_phase: int = 0 # 0=approach, 1=deliver, 2=return
var _haul_value: int = 0
var _haul_label: String = ""
var _distract_timer: float = 0.0


func setup(p_dragon, p_player, p_bus, p_npcs: Array) -> void:
	name = "DragonPartnerController3D"
	dragon = p_dragon
	player = p_player
	bus = p_bus
	npcs_ref = p_npcs
	current_order = Order.FOLLOW


func is_watch_pursuing() -> bool:
	for npc in npcs_ref:
		if is_instance_valid(npc) and "state" in npc:
			if int(npc.get("state")) == Village3DNpcAI.State.PURSUE:
				return true
	return false


func get_required_stage_for_node(node: Node3D) -> int:
	if node == null or not is_instance_valid(node):
		return 1
	if node.has_meta("weight_tier"):
		return clampi(int(node.get_meta("weight_tier")), 1, 4)
	var n := str(node.name).to_lower()
	if n.contains("boat") or n.contains("barge") or n.contains("cart"):
		return 4
	if n.contains("bull") or n.contains("cow") or n.contains("cattle") or n.contains("horse") or n.contains("npc") or n.contains("sheep") or n.contains("pig"):
		return 3
	if n.contains("crate") or n.contains("barrel") or n.contains("keg"):
		return 2
	return 1


func command_split_or_distract() -> Dictionary:
	## Contextual GTA 6 Partner Command:
	##   - Under Watch pursuit -> "Distract Watch" (peels away & pulls guards off you!)
	##   - Calm / Stealth -> "Split Up" (retreats 24m out of sight so horses & townsfolk stay calm!)
	if dragon == null or player == null:
		return {"ok": false, "order": ""}
	if is_watch_pursuing():
		return command_distract_watch()
	return command_split_up()


func _get_player_facing_basis() -> Basis:
	if player != null and "visual_root" in player and is_instance_valid(player.visual_root):
		return (player.visual_root as Node3D).global_transform.basis
	if player is Node3D:
		return (player as Node3D).global_transform.basis
	return Basis.IDENTITY


func command_split_up(custom_spot: Vector3 = Vector3.INF) -> Dictionary:
	if dragon == null or player == null or ("is_mounted" in dragon and bool(dragon.is_mounted)):
		return {"ok": false, "order": "Split Up"}
	var p_pos: Vector3 = (player as Node3D).global_position
	var spot := custom_spot
	if spot == Vector3.INF:
		var back_dir: Vector3 = -_get_player_facing_basis().z
		back_dir.y = 0.0
		back_dir = back_dir.normalized() if back_dir.length_squared() > 0.01 else Vector3.BACK
		spot = p_pos + back_dir * 24.0
		if bus != null:
			spot.y = float(bus.sample_ground_y(spot.x, spot.z))
	current_order = Order.SPLIT_UP
	order_anchor = spot
	_haul_target = null
	dragon.posture = "stay"
	dragon._stay_anchor = spot
	dragon.force_sky_orbit = false
	GameState.dragon_posture = "stay"
	if GameState.dragon_fracture_active:
		partner_order_changed.emit("Split Up", "Holding out of sight, watching the eastern road")
	else:
		partner_order_changed.emit("Split Up", "Holding back so horses and town stay calm")
	return {"ok": true, "order": "Split Up", "anchor": spot}


func command_distract_watch() -> Dictionary:
	if dragon == null or player == null or ("is_mounted" in dragon and bool(dragon.is_mounted)):
		return {"ok": false, "order": "Distract Watch"}
	var d_stage := int(dragon.stage)
	if d_stage < 2:
		return {"ok": false, "order": "Distract Watch", "reason": "Needs Stage 2+ to distract the Watch"}
	var p_pos: Vector3 = (player as Node3D).global_position
	var side: Vector3 = _get_player_facing_basis().x
	side.y = 0.0
	side = side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT
	var lure_pt := p_pos + side * 20.0
	if bus != null:
		lure_pt.y = float(bus.sample_ground_y(lure_pt.x, lure_pt.z)) + (3.5 if d_stage >= 2 else 0.2)
	current_order = Order.DISTRACT_WATCH
	order_anchor = lure_pt
	_distract_timer = 11.0 + float(GameState.dragon_bond) * 0.08
	dragon.posture = "stay"
	dragon._stay_anchor = lure_pt
	dragon.global_position = dragon.global_position.lerp(lure_pt, 0.35)
	if SoundManager != null and SoundManager.has_method("play_dragon_cry"):
		SoundManager.play_dragon_cry()

	var pulled := 0
	var pull_r := 26.0 + float(GameState.dragon_bond) * 0.15
	for npc in npcs_ref:
		if not is_instance_valid(npc) or not (npc is Node3D):
			continue
		if (npc as Node3D).global_position.distance_to(p_pos) <= pull_r:
			var is_auth: bool = ("is_watchman" in npc and bool(npc.get("is_watchman"))) or ("faction" in npc and str(npc.get("faction")) in ["watch", "inquisitor"])
			if is_auth and npc.has_method("pull_to_distraction"):
				npc.call("pull_to_distraction", lure_pt, _distract_timer)
				pulled += 1
	if bus != null:
		bus.emit_world_event("DRAGON_DISTRACT", lure_pt, pull_r, dragon, {"pulled": pulled})
	GameState.dragon_bond = mini(100, GameState.dragon_bond + 2)
	partner_order_changed.emit("Distract Watch", "Pulled %d watchmen away!" % pulled)
	return {"ok": true, "order": "Distract Watch", "pulled": pulled, "anchor": lure_pt}


func command_regroup() -> Dictionary:
	## [H] Dragon Whistle — recalls your dragon (sole bonded mount) from anywhere!
	if dragon == null or player == null:
		return {"ok": false}
	current_order = Order.FOLLOW
	_haul_target = null
	dragon.posture = "assist"
	dragon.force_sky_orbit = false
	GameState.dragon_posture = "assist"
	if SoundManager != null and SoundManager.has_method("play_hatch_chirp"):
		if int(dragon.stage) == 1:
			SoundManager.play_hatch_chirp()
		else:
			SoundManager.play_dragon_cry()
	partner_order_changed.emit("Follow", "Regrouping on you")
	return {"ok": true, "order": "Follow"}


func command_guard_asset(asset_pos: Vector3) -> Dictionary:
	if dragon == null:
		return {"ok": false}
	current_order = Order.GUARD_ASSET
	order_anchor = asset_pos
	dragon.posture = "stay"
	dragon._stay_anchor = asset_pos
	GameState.dragon_posture = "stay"
	partner_order_changed.emit("Guard Spot", "Watching over your haul")
	return {"ok": true, "order": "Guard Spot", "anchor": asset_pos}


func command_haul_or_fence(mode: String = "farm", explicit_target: Node3D = null) -> Dictionary:
	## Physicalized GTA 6 loot/cattle hauling:
	## Hand loot/cattle/crates/boats to your dragon to fly back to Brabant Farm or Smuggler Fence!
	if dragon == null or player == null or bus == null:
		return {"ok": false, "reason": "No partner ready"}
	# Ludonarrative Fracture State (Ch. 2 Ghent Finale -> Ch. 3 Namur Reconciliation):
	# Aurelius still covers Bram in danger, but refuses frivolous smuggling errands!
	if GameState.dragon_fracture_active and mode == "fence":
		var msg := "Fence your own barrels, %s. We have real business east of the Meuse." % GameState.player_name
		partner_order_changed.emit("Refused", msg)
		return {"ok": false, "order": "Refused", "reason": msg}
	var p_pos: Vector3 = (player as Node3D).global_position
	var target := explicit_target
	if target == null:
		target = _find_best_haul_target(p_pos)
	if target == null or not is_instance_valid(target) or bool(target.get_meta("_partner_delivered", false)):
		if not GameState.inventory.is_empty():
			var item_name: String = GameState.inventory.pop_back()
			var val := 22
			_complete_delivery(mode, item_name, val, null)
			return {"ok": true, "order": "Fence Loot" if mode == "fence" else "Haul to Farm", "item": item_name, "value": val}
		return {"ok": false, "reason": "Nothing nearby to haul or fence"}

	var req_stage := get_required_stage_for_node(target)
	if int(dragon.stage) < req_stage:
		return {"ok": false, "reason": "Needs Stage %d Dragon to haul %s" % [req_stage, str(target.name)]}

	_haul_target = target
	_haul_mode = mode
	_haul_label = str(target.name)
	_haul_value = 35 if req_stage >= 3 else 18
	_haul_phase = 0
	var drops: Dictionary = bus.farm_drop_points
	if mode == "fence":
		_haul_dest = drops.get("fence_pos", p_pos + Vector3(-28.0, 0.0, 22.0))
		current_order = Order.FENCE_LOOT
	else:
		var is_livestock := _haul_label.to_lower().contains("bull") or _haul_label.to_lower().contains("cow") or _haul_label.to_lower().contains("sheep") or _haul_label.to_lower().contains("horse")
		_haul_dest = drops.get("livestock_pos" if is_livestock else "hoard_pos", p_pos + Vector3(-32.0, 0.0, 0.0))
		current_order = Order.HAUL_TO_FARM
	dragon.posture = "stay"
	dragon._stay_anchor = target.global_position
	partner_order_changed.emit(ORDER_NAMES[current_order], "Hauling %s" % _haul_label)
	return {"ok": true, "order": ORDER_NAMES[current_order], "target": _haul_label, "req_stage": req_stage}


func _find_best_haul_target(origin: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := 9.5
	# Priority: livestock -> boats -> props
	if dragon != null and "livestock_ref" in dragon:
		for lv in dragon.livestock_ref:
			if is_instance_valid(lv) and lv is Node3D and not bool(lv.get_meta("_partner_delivered", false)):
				var d := (lv as Node3D).global_position.distance_to(origin)
				if d < best_d:
					best_d = d
					best = lv as Node3D
	if bus != null:
		for h in bus.stealable_horses:
			var hn = h.get("node", null)
			if is_instance_valid(hn) and hn is Node3D and not bool(hn.get_meta("_partner_delivered", false)):
				var d := (hn as Node3D).global_position.distance_to(origin)
				if d < best_d:
					best_d = d
					best = hn as Node3D
		for b in bus.boats:
			var bn = b.get("node", null)
			if is_instance_valid(bn) and bn is Node3D and not bool(bn.get_meta("_partner_delivered", false)):
				var d := (bn as Node3D).global_position.distance_to(origin)
				if d < best_d:
					best_d = d
					best = bn as Node3D
	if dragon != null and "props_ref" in dragon:
		for p in dragon.props_ref:
			if is_instance_valid(p) and not bool(p.get_meta("_shattered", false)) and not bool(p.get_meta("_partner_delivered", false)):
				var d := (p as Node3D).global_position.distance_to(origin)
				if d < best_d:
					best_d = d
					best = p as Node3D
	return best


func _complete_delivery(mode: String, label: String, value: int, delivered_node: Node3D = null) -> void:
	if delivered_node != null and is_instance_valid(delivered_node):
		delivered_node.set_meta("_partner_delivered", true)
		if delivered_node is RigidBody3D:
			(delivered_node as RigidBody3D).gravity_scale = 1.0
			(delivered_node as RigidBody3D).linear_velocity = Vector3.ZERO
	if mode == "fence":
		GameState.player_coins += value
		if delivered_node != null and is_instance_valid(delivered_node) and delivered_node is RigidBody3D:
			delivered_node.visible = false
	else:
		GameState.dragon_hoard_value += value
		GameState.farm_hoard_value += value
		var low := label.to_lower()
		if low.contains("bull") or low.contains("cow") or low.contains("sheep") or low.contains("pig"):
			GameState.farm_towed_livestock.append(label)
		elif low.contains("horse"):
			if bus != null:
				for h in bus.stealable_horses:
					if h.get("node") == delivered_node:
						h["stashed_at_farm"] = true
			GameState.stashed_farm_horses += 1
	GameState.dragon_bond = mini(100, GameState.dragon_bond + 3)
	GameState.emit_signal("state_updated")
	partner_delivery_completed.emit(mode, label, value)


func get_contextual_hud_hint() -> String:
	var order_txt := str(ORDER_NAMES.get(current_order, "Follow"))
	var split_lbl := "Distract Watch" if is_watch_pursuing() else "Split Up"
	return "Partner: %s | [U] %s | [Y] Haul/Fence | [H] Whistle" % [order_txt, split_lbl]


func step_partner(delta: float, force_instant_haul: bool = false) -> void:
	if dragon == null or not is_instance_valid(dragon):
		return

	match current_order:
		Order.DISTRACT_WATCH:
			_distract_timer -= delta
			dragon._stay_anchor = order_anchor
			if _distract_timer <= 0.0:
				command_regroup()
		Order.GUARD_ASSET:
			dragon._stay_anchor = order_anchor
			# Pin or roar at any hostile approaching the guarded asset
			if int(dragon.stage) >= 2:
				for npc in npcs_ref:
					if not is_instance_valid(npc) or not (npc is Node3D):
						continue
					if (npc as Node3D).global_position.distance_to(order_anchor) <= 5.5:
						if "state" in npc and int(npc.get("state")) == Village3DNpcAI.State.PURSUE:
							if npc.has_method("on_dragon_intimidated"):
								npc.call("on_dragon_intimidated", dragon.global_position, int(dragon.stage))
		Order.HAUL_TO_FARM, Order.FENCE_LOOT:
			if not is_instance_valid(_haul_target):
				command_regroup()
				return
			var speed := 14.0 + float(GameState.dragon_bond) * 0.06
			if force_instant_haul:
				_haul_target.global_position = _haul_dest
				_complete_delivery(_haul_mode, _haul_label, _haul_value, _haul_target)
				_haul_target = null
				command_regroup()
				return
			if _haul_phase == 0:
				var to_t: Vector3 = _haul_target.global_position - (dragon as Node3D).global_position
				if to_t.length() < 2.2:
					_haul_phase = 1
					if _haul_target is RigidBody3D:
						(_haul_target as RigidBody3D).gravity_scale = 0.0
						(_haul_target as RigidBody3D).linear_velocity = Vector3.ZERO
				else:
					(dragon as Node3D).global_position += to_t.normalized() * minf(to_t.length(), speed * delta)
					dragon._stay_anchor = (dragon as Node3D).global_position
			elif _haul_phase == 1:
				var fly_dest := _haul_dest + Vector3(0.0, 4.5, 0.0)
				var to_d: Vector3 = fly_dest - (dragon as Node3D).global_position
				if to_d.length() < 2.6:
					_haul_target.global_position = _haul_dest + Vector3(0.0, 0.3, 0.0)
					_complete_delivery(_haul_mode, _haul_label, _haul_value, _haul_target)
					_haul_target = null
					command_regroup()
				else:
					dragon.global_position += to_d.normalized() * minf(to_d.length(), speed * delta)
					dragon._stay_anchor = dragon.global_position
					if _haul_target is RigidBody3D:
						(_haul_target as RigidBody3D).linear_velocity = Vector3.ZERO
					_haul_target.global_position = dragon.global_position + Vector3(0.0, -1.6, 0.0)
