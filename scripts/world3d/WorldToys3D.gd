class_name WorldToys3D
extends Node3D

## Region-agnostic Full-3D Medieval Sandbox Toybox.
## Spawns & drives interactive everyday world toys shared across all 4 3D regions:
##   - Steerable River Rowboats / Praam Barges (untie, row, load crates, Wing-Gust sail, Stage-4 airlift)
##   - Stealable Horses & Horse-Carts (NO ownership/whistle — dragon is sole bonded mount; horses spook
##     near unhidden Stage 2-4 dragon, encouraging GTA6-style Partner "Split Up"!)
##   - Grabbable Lit Wall Torches (pull off bracket to ignite oil/hay/flour/kegs/doors or throw!)
##   - Hideable Haystacks & Empty Barrels (full stealth occlusion + body hiding; fire forces you out!)
##   - Tagged Chemistry Props (oil jugs, water barrels, flour sacks, raw apples/fish/meat)
##   - Coin-Toss Distraction ([G] / quick toss)

signal toy_notice(msg: String)

const BOAT_ROW_ACCEL := 7.2
const BOAT_DRAG := 1.85
const BOAT_MAX_SPEED := 7.6
const HORSE_SPOOK_RADIUS := 9.8

var bus = null
var physics_ref = null
var world_builder = null
var player_ref = null
var dragon_ref = null
var farm_paddock_pos: Vector3 = Vector3.INF
var waterline_y: float = -0.46
var water_check_cb: Callable = Callable()

var _active_boat: Dictionary = {}
var _elapsed: float = 0.0


func setup(p_bus, p_physics, p_wb, p_player, p_dragon, p_water_y: float = -0.46, p_water_cb: Callable = Callable()) -> void:
	name = "WorldToys3D"
	bus = p_bus
	physics_ref = p_physics
	world_builder = p_wb
	player_ref = p_player
	dragon_ref = p_dragon
	waterline_y = p_water_y
	water_check_cb = p_water_cb


func _make_mat(col: Color, rough: float = 0.85, metallic: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


func spawn_boat(boat_id: String, pos: Vector3, yaw: float = 0.0, is_barge: bool = false) -> Dictionary:
	## Steerable Flemish rowboat / praam barge moored at the water's edge.
	## Untie mooring rope ([E]/[F]/knife), board ([E]), steer (WASD), or propel with Wing-Gust!
	## Airliftable ONLY by Stage 4 Awakened Golden Dragon (heavy lift tier).
	var root := Node3D.new()
	root.name = "SteerableBoat_%s" % boat_id
	root.position = Vector3(pos.x, waterline_y + 0.14, pos.z)
	root.rotation.y = yaw
	root.set_meta("material", "wood")
	root.set_meta("weight_tier", 4) # Stage 4 Dragon heavy airlift!
	root.set_meta("boat_id", boat_id)

	var w := 2.15 if is_barge else 1.48
	var l := 5.4 if is_barge else 3.65
	var oak_m := _make_mat(Color(0.30, 0.19, 0.11), 0.86)
	var trim_m := _make_mat(Color(0.20, 0.13, 0.08), 0.90)

	var hull := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(w, 0.48, l)
	hm.material = oak_m
	hull.mesh = hm
	hull.position = Vector3(0.0, 0.10, 0.0)
	root.add_child(hull)

	for sx in [-w * 0.46, w * 0.46]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.12, 0.34, l * 0.96)
		rm.material = trim_m
		rail.mesh = rm
		rail.position = Vector3(sx, 0.42, 0.0)
		root.add_child(rail)

	var bench := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w - 0.18, 0.10, 0.42)
	bm.material = trim_m
	bench.mesh = bm
	bench.position = Vector3(0.0, 0.38, 0.0)
	root.add_child(bench)

	# Mooring post & visible rope line (hides when untied)
	var moor_pos := pos + Vector3(cos(yaw) * (w * 0.8 + 0.8), 0.35, -sin(yaw) * (w * 0.8 + 0.8))
	var rope_mi := MeshInstance3D.new()
	var rcm := CylinderMesh.new()
	rcm.top_radius = 0.03
	rcm.bottom_radius = 0.03
	rcm.height = 1.4
	rcm.material = _make_mat(Color(0.70, 0.56, 0.34), 0.94)
	rope_mi.mesh = rcm
	rope_mi.rotation.z = PI * 0.5
	rope_mi.position = Vector3(w * 0.6, 0.42, l * 0.35)
	root.add_child(rope_mi)

	add_child(root)
	var rec := {
		"id": boat_id,
		"node": root,
		"rope_mesh": rope_mi,
		"moored": true,
		"moor_pos": moor_pos,
		"driver": null,
		"vel": Vector3.ZERO,
		"yaw": yaw,
		"is_barge": is_barge,
		"weight_tier": 4,
	}
	if bus != null:
		bus.boats.append(rec)
	return rec


func spawn_stealable_horse(horse_id: String, pos: Vector3, yaw: float = 0.0, with_cart: bool = false) -> Dictionary:
	## Stealable world horse (and optional hitched horse-cart).
	## NOT an owned mount (no whistle!) — can be stolen, ridden, and stashed at your Brabant farm!
	## Spooks & bolts if your unhidden Stage 2-4 Dragon comes too close!
	var gy: float = float(bus.sample_ground_y(pos.x, pos.z)) if bus != null else pos.y
	var root := Node3D.new()
	root.name = "StealableHorse_%s" % horse_id
	root.position = Vector3(pos.x, gy, pos.z)
	root.rotation.y = yaw
	root.set_meta("stealable_horse", true)
	root.set_meta("weight_tier", 3) # Stage 3 Dragon can airlift horse/cattle!

	var coat_m := _make_mat(Color(0.36, 0.22, 0.12), 0.80)
	var mane_m := _make_mat(Color(0.14, 0.10, 0.08), 0.92)
	var leather_m := _make_mat(Color(0.22, 0.14, 0.08), 0.72)

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.72, 0.68, 1.72)
	bm.material = coat_m
	body.mesh = bm
	body.position = Vector3(0.0, 1.18, 0.0)
	root.add_child(body)

	var neck := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(0.36, 0.72, 0.42)
	nm.material = coat_m
	neck.mesh = nm
	neck.position = Vector3(0.0, 1.56, 0.82)
	neck.rotation.x = 0.42
	root.add_child(neck)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.30, 0.34, 0.62)
	hm.material = coat_m
	head.mesh = hm
	head.position = Vector3(0.0, 1.80, 1.10)
	head.rotation.x = 0.25
	root.add_child(head)

	var saddle := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.76, 0.14, 0.62)
	sm.material = leather_m
	saddle.mesh = sm
	saddle.position = Vector3(0.0, 1.54, -0.05)
	root.add_child(saddle)

	for lx in [-0.24, 0.24]:
		for lz in [-0.62, 0.62]:
			var leg := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = 0.085
			lm.bottom_radius = 0.065
			lm.height = 0.94
			lm.material = mane_m
			leg.mesh = lm
			leg.position = Vector3(lx, 0.47, lz)
			root.add_child(leg)

	add_child(root)

	var cart_body: RigidBody3D = null
	if with_cart:
		cart_body = _spawn_hitched_cart(root.global_position - Vector3(sin(yaw), 0.0, cos(yaw)) * 2.4, yaw)
		if physics_ref != null and physics_ref.has_method("create_tether"):
			physics_ref.create_tether(
				{"node": root, "pos": root.global_position + Vector3(0.0, 0.9, 0.0), "local_offset": Vector3(0.0, 0.9, -0.8)},
				{"node": cart_body, "pos": cart_body.global_position + Vector3(0.0, 0.5, 0.0), "local_offset": Vector3(0.0, 0.5, 0.9)},
				2.3
			)

	var rec := {
		"id": horse_id,
		"node": root,
		"stolen": false,
		"mounted": false,
		"spook_timer": 0.0,
		"spook_dir": Vector3.ZERO,
		"stashed_at_farm": false,
		"hitched_cart": cart_body,
	}
	if bus != null:
		bus.stealable_horses.append(rec)
	return rec


func _spawn_hitched_cart(pos: Vector3, yaw: float) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.name = "StealableHorseCart3D"
	rb.mass = 14.0
	rb.linear_damp = 1.6
	rb.angular_damp = 2.4
	rb.set_meta("material", "wood")
	rb.set_meta("weight_tier", 4)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.5, 0.85, 2.0)
	col.shape = bs
	col.position = Vector3(0.0, 0.55, 0.0)
	rb.add_child(col)
	var bed := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.48, 0.58, 1.95)
	bm.material = _make_mat(Color(0.36, 0.24, 0.14), 0.88)
	bed.mesh = bm
	bed.position = Vector3(0.0, 0.62, 0.0)
	rb.add_child(bed)
	add_child(rb)
	var gy: float = float(bus.sample_ground_y(pos.x, pos.z)) if bus != null else pos.y
	rb.global_position = Vector3(pos.x, gy + 0.15, pos.z)
	rb.rotation.y = yaw
	if world_builder != null and "physics_props" in world_builder:
		world_builder.physics_props.append(rb)
	return rb


func spawn_wall_torch(torch_id: String, pos: Vector3) -> Dictionary:
	## Grabbable lit medieval wall torch — yank off bracket ([E]) to carry live fire or hurl!
	var rb := RigidBody3D.new()
	rb.name = "WallTorch_%s" % torch_id
	rb.freeze = true
	rb.mass = 1.2
	rb.set_meta("material", "wood")
	rb.set_meta("is_lit_torch", true)
	rb.set_meta("wall_torch_id", torch_id)

	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.09
	cs.height = 0.72
	col.shape = cs
	rb.add_child(col)

	var handle := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.045
	hm.bottom_radius = 0.032
	hm.height = 0.68
	hm.material = _make_mat(Color(0.28, 0.18, 0.10), 0.90)
	handle.mesh = hm
	rb.add_child(handle)

	var tip := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.09
	tm.height = 0.18
	tm.material = _make_mat(Color(1.0, 0.62, 0.16), 0.2, 0.0, Color(1.0, 0.52, 0.10), 2.8)
	tip.mesh = tm
	tip.position = Vector3(0.0, 0.36, 0.0)
	rb.add_child(tip)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.60, 0.18)
	light.light_energy = 1.65
	light.omni_range = 6.5
	light.shadow_enabled = false
	light.position = Vector3(0.0, 0.42, 0.0)
	rb.add_child(light)

	add_child(rb)
	rb.global_position = pos
	if world_builder != null and "physics_props" in world_builder:
		world_builder.physics_props.append(rb)
	var rec := {"id": torch_id, "node": rb, "bracket_pos": pos, "lit": true, "grabbed": false}
	if bus != null:
		bus.wall_torches.append(rec)
	return rec


func spawn_hiding_spot(spot_id: String, kind: String, pos: Vector3) -> void:
	## Hideable haystack or empty oak barrel (player stealth hide + body hiding; catches fire!).
	var gy: float = float(bus.sample_ground_y(pos.x, pos.z)) if bus != null else pos.y
	var grounded := Vector3(pos.x, gy, pos.z)
	var root := Node3D.new()
	root.name = "HideSpot_%s" % spot_id
	root.position = grounded
	var rad := 1.65 if kind == "haystack" else 0.95
	if kind == "haystack":
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.65
		cm.bottom_radius = 1.45
		cm.height = 1.55
		cm.radial_segments = 12
		cm.material = _make_mat(Color(0.76, 0.62, 0.26), 0.96)
		mi.mesh = cm
		mi.position = Vector3(0.0, 0.77, 0.0)
		root.add_child(mi)
	else:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.56
		cm.bottom_radius = 0.52
		cm.height = 1.25
		cm.radial_segments = 12
		cm.material = _make_mat(Color(0.32, 0.21, 0.12), 0.88)
		mi.mesh = cm
		mi.position = Vector3(0.0, 0.62, 0.0)
		root.add_child(mi)
	add_child(root)
	if bus != null:
		bus.register_hiding_spot(spot_id, kind, grounded, rad, root)


func spawn_chemistry_prop(prop_id: String, mat_kind: String, pos: Vector3) -> RigidBody3D:
	## Spawns a carryable/throwable physics prop tagged for MaterialChemistry3D
	## ("oil", "water", "flour", "powder", "food_raw", "wood").
	var rb := RigidBody3D.new()
	rb.name = "%s_%s" % [mat_kind.capitalize(), prop_id]
	rb.mass = 3.5 if mat_kind != "food_raw" else 0.8
	rb.set_meta("material", mat_kind)
	if mat_kind == "powder":
		rb.set_meta("explosive", true)

	var col := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	match mat_kind:
		"oil":
			var cs := CylinderShape3D.new(); cs.radius = 0.24; cs.height = 0.52
			col.shape = cs
			var cm := CylinderMesh.new(); cm.top_radius = 0.16; cm.bottom_radius = 0.24; cm.height = 0.52
			cm.material = _make_mat(Color(0.18, 0.13, 0.08), 0.32, 0.15)
			mi.mesh = cm
		"water":
			var cs := CylinderShape3D.new(); cs.radius = 0.28; cs.height = 0.58
			col.shape = cs
			var cm := CylinderMesh.new(); cm.top_radius = 0.28; cm.bottom_radius = 0.24; cm.height = 0.58
			cm.material = _make_mat(Color(0.26, 0.42, 0.52), 0.55)
			mi.mesh = cm
		"flour":
			var cs := SphereShape3D.new(); cs.radius = 0.30
			col.shape = cs
			var sm := SphereMesh.new(); sm.radius = 0.30; sm.height = 0.48
			sm.material = _make_mat(Color(0.88, 0.84, 0.72), 0.96)
			mi.mesh = sm
		"powder":
			var cs := CylinderShape3D.new(); cs.radius = 0.30; cs.height = 0.66
			col.shape = cs
			var cm := CylinderMesh.new(); cm.top_radius = 0.28; cm.bottom_radius = 0.28; cm.height = 0.66
			cm.material = _make_mat(Color(0.54, 0.16, 0.12), 0.75)
			mi.mesh = cm
		"food_raw":
			var cs := SphereShape3D.new(); cs.radius = 0.16
			col.shape = cs
			var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.24
			sm.material = _make_mat(Color(0.76, 0.22, 0.18), 0.58)
			mi.mesh = sm
		_:
			var cs := BoxShape3D.new(); cs.size = Vector3(0.68, 0.68, 0.68)
			col.shape = cs
			var bm := BoxMesh.new(); bm.size = Vector3(0.68, 0.68, 0.68)
			bm.material = _make_mat(Color(0.42, 0.28, 0.16), 0.88)
			mi.mesh = bm

	rb.add_child(col)
	rb.add_child(mi)
	add_child(rb)
	var gy: float = float(bus.sample_ground_y(pos.x, pos.z)) if bus != null else pos.y
	rb.global_position = Vector3(pos.x, gy + 0.38, pos.z)
	if world_builder != null and "physics_props" in world_builder:
		world_builder.physics_props.append(rb)
	return rb


func toss_coin(origin: Vector3, forward: Vector3) -> bool:
	## Toss a glinting coin onto cobbles to distract nearby civilians & guards!
	if bus == null or GameState.player_coins <= 0:
		return false
	GameState.player_coins -= 1
	GameState.emit_signal("state_updated")
	var flat_f := Vector3(forward.x, 0.0, forward.z).normalized()
	if flat_f.length_squared() < 0.01:
		flat_f = Vector3.FORWARD
	var land_xz := origin + flat_f * 4.8
	var gy: float = float(bus.sample_ground_y(land_xz.x, land_xz.z))
	var land_pos := Vector3(land_xz.x, gy + 0.09, land_xz.z)

	var mi := MeshInstance3D.new()
	mi.name = "TossedCoin3D"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.08
	cm.bottom_radius = 0.08
	cm.height = 0.025
	cm.material = _make_mat(Color(0.98, 0.82, 0.24), 0.2, 0.9, Color(1.0, 0.84, 0.24), 1.4)
	mi.mesh = cm
	add_child(mi)
	mi.global_position = land_pos

	bus.tossed_coins.append({"pos": land_pos, "node": mi, "life": 18.0, "claimed": false})
	bus.emit_world_event("COIN_TOSSED", land_pos, 11.0, player_ref, {})
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_coins", land_pos, self, -4.0, 18.0)
	return true


func try_interact_boat(player_node: Node3D) -> String:
	if bus == null or player_node == null:
		return ""
	# Exit active boat
	if not _active_boat.is_empty():
		_active_boat["driver"] = null
		var bnode: Node3D = _active_boat["node"]
		player_node.global_position = bnode.global_position + Vector3(1.8, 0.8, 0.0)
		if "driving_boat" in player_node:
			player_node.set("driving_boat", false)
		_active_boat = {}
		return "Stepped ashore"

	for b in bus.boats:
		var bn: Node3D = b.get("node", null)
		if not is_instance_valid(bn):
			continue
		if bn.global_position.distance_to(player_node.global_position) <= 3.8:
			if bool(b.get("moored", true)):
				b["moored"] = false
				var rm = b.get("rope_mesh", null)
				if is_instance_valid(rm):
					(rm as Node3D).visible = false
				bus.emit_world_event("BOAT_UNTIED", bn.global_position, 10.0, player_node, {"boat_id": b["id"]})
			b["driver"] = player_node
			_active_boat = b
			if "driving_boat" in player_node:
				player_node.set("driving_boat", true)
			toy_notice.emit("Untied & boarded %s" % str(b["id"]))
			return "Boarded boat"
	return ""


func try_toggle_hiding_spot(player_node: Node3D) -> String:
	if bus == null or player_node == null:
		return ""
	# Exit current hiding spot
	if "is_hidden_in_cover" in player_node and bool(player_node.get("is_hidden_in_cover")):
		for sp in bus.hiding_spots:
			if sp.get("occupant") == player_node:
				sp["occupant"] = null
		player_node.set("is_hidden_in_cover", false)
		if "visual_root" in player_node and is_instance_valid(player_node.visual_root):
			(player_node.visual_root as Node3D).visible = true
		return "Stepped out of cover"

	var spot: Dictionary = bus.find_nearest_hiding_spot(player_node.global_position, 2.6)
	if spot.is_empty():
		return ""
	# If carrying a KO'd NPC, hide the BODY inside this haystack/barrel!
	if "_carried_npc" in player_node and is_instance_valid(player_node.get("_carried_npc")):
		var cnpc = player_node.get("_carried_npc")
		if player_node.has_method("_release_carried_npc"):
			player_node.call("_release_carried_npc", false)
		cnpc.global_position = spot["pos"]
		if "hidden_in_cover" in cnpc:
			cnpc.set("hidden_in_cover", true)
		(cnpc as Node3D).visible = false
		(spot["hidden_bodies"] as Array).append(cnpc)
		toy_notice.emit("Hid body in %s" % str(spot["kind"]))
		return "Hid body"

	spot["occupant"] = player_node
	player_node.global_position = spot["pos"]
	player_node.set("is_hidden_in_cover", true)
	if "visual_root" in player_node and is_instance_valid(player_node.visual_root):
		(player_node.visual_root as Node3D).visible = false
	return "Hidden in %s" % str(spot["kind"])


func try_mount_stealable_horse(player_node: Node3D) -> Dictionary:
	if bus == null or player_node == null:
		return {}
	for h in bus.stealable_horses:
		var hn: Node3D = h.get("node", null)
		if not is_instance_valid(hn):
			continue
		if hn.global_position.distance_to(player_node.global_position) <= 3.6:
			h["stolen"] = true
			h["mounted"] = true
			h["spook_timer"] = 0.0
			if "horse_ref" in player_node:
				player_node.set("horse_ref", hn)
			if player_node.has_method("try_mount_horse"):
				player_node.call("try_mount_horse")
			return h
	return {}


func step_toys(delta: float) -> void:
	_elapsed += delta
	if bus == null:
		return

	# 1. Step active boat steering, buoyancy & Wing-Gust velocity
	for b in bus.boats:
		var bn: Node3D = b.get("node", null)
		if not is_instance_valid(bn):
			continue
		var vel: Vector3 = b.get("vel", Vector3.ZERO)
		var driver = b.get("driver", null)
		if is_instance_valid(driver) and driver == player_ref:
			var move_in := Vector2.ZERO
			if Input.is_physical_key_pressed(KEY_W): move_in.y += 1.0
			if Input.is_physical_key_pressed(KEY_S): move_in.y -= 1.0
			if Input.is_physical_key_pressed(KEY_A): move_in.x += 1.0
			if Input.is_physical_key_pressed(KEY_D): move_in.x -= 1.0
			b["yaw"] = float(b["yaw"]) + move_in.x * delta * 1.9
			bn.rotation.y = float(b["yaw"])
			var fwd := Vector3(sin(float(b["yaw"])), 0.0, cos(float(b["yaw"])))
			vel += fwd * (move_in.y * BOAT_ROW_ACCEL * delta)
		vel = vel.lerp(Vector3.ZERO, minf(1.0, delta * BOAT_DRAG))
		if vel.length() > BOAT_MAX_SPEED:
			vel = vel.normalized() * BOAT_MAX_SPEED
		b["vel"] = vel
		if not bool(b.get("moored", true)) and vel.length_squared() > 0.001:
			var next_p := bn.global_position + Vector3(vel.x, 0.0, vel.z) * delta
			next_p.y = waterline_y + 0.14 + sin(_elapsed * 2.2) * 0.04
			var allow_move := true
			if water_check_cb.is_valid():
				allow_move = bool(water_check_cb.call(Vector3(next_p.x, waterline_y - 0.15, next_p.z)))
			if allow_move:
				bn.global_position = next_p
			else:
				b["vel"] = Vector3.ZERO
		if is_instance_valid(driver) and driver is Node3D:
			(driver as Node3D).global_position = bn.global_position + Vector3(0.0, 0.45, 0.0)

	# 2. Step stealable horses: real mounted riding/steering + dragon proximity spooking + farm paddock stashing!
	var drg_spooks := false
	var drg_pos := Vector3.ZERO
	if is_instance_valid(dragon_ref) and dragon_ref is Node3D:
		var d_stage := int(dragon_ref.get("stage")) if "stage" in dragon_ref else 1
		var d_posture := str(dragon_ref.get("posture")) if "posture" in dragon_ref else "assist"
		if d_stage >= 2 and d_posture != "sling":
			drg_spooks = true
			drg_pos = (dragon_ref as Node3D).global_position

	for h in bus.stealable_horses:
		var hn: Node3D = h.get("node", null)
		if not is_instance_valid(hn):
			continue
		var p_mstate := int(player_ref.get("move_state")) if (is_instance_valid(player_ref) and "move_state" in player_ref) else 0
		var is_mounted_now: bool = (is_instance_valid(player_ref) and "horse_ref" in player_ref and player_ref.get("horse_ref") == hn and p_mstate in [4, 5])
		h["mounted"] = is_mounted_now

		# Drive stolen horse smoothly when player is mounted (MoveState.RIDING == 5)
		if is_mounted_now and p_mstate == 5:
			var move_in := Vector2.ZERO
			if Input.is_physical_key_pressed(KEY_W): move_in.y += 1.0
			if Input.is_physical_key_pressed(KEY_S): move_in.y -= 1.0
			if Input.is_physical_key_pressed(KEY_A): move_in.x += 1.0
			if Input.is_physical_key_pressed(KEY_D): move_in.x -= 1.0
			if absf(move_in.x) > 0.05:
				hn.rotation.y += move_in.x * delta * 2.2
			if absf(move_in.y) > 0.05:
				var hspd := (9.2 if Input.is_physical_key_pressed(KEY_SHIFT) else 5.2) * move_in.y
				var hfwd := Vector3(sin(hn.rotation.y), 0.0, cos(hn.rotation.y))
				var nx := hn.global_position.x + hfwd.x * hspd * delta
				var nz := hn.global_position.z + hfwd.z * hspd * delta
				var ny: float = float(bus.sample_ground_y(nx, nz))
				hn.global_position = Vector3(nx, ny, nz)
			(player_ref as Node3D).global_position = hn.global_position + Vector3(0.0, 1.55, 0.0)

		# Check if parked at Brabant Farm paddock!
		if not bool(h.get("stashed_at_farm", false)) and not bool(hn.get_meta("_partner_delivered", false)) and farm_paddock_pos != Vector3.INF:
			if hn.global_position.distance_to(farm_paddock_pos) <= 12.0:
				h["stashed_at_farm"] = true
				hn.set_meta("_partner_delivered", true)
				GameState.stashed_farm_horses += 1
				if is_instance_valid(h.get("hitched_cart", null)):
					GameState.stashed_farm_carts += 1
				GameState.emit_signal("state_updated")
				toy_notice.emit("Stashed stolen horse at Brabant paddock!")

		# Systemic Horse Spooking if unhidden Stage 2-4 Dragon gets too close (encourage Split Up!)
		if drg_spooks and not is_mounted_now and float(h.get("spook_timer", 0.0)) <= 0.0:
			if hn.global_position.distance_to(drg_pos) <= HORSE_SPOOK_RADIUS:
				var away := hn.global_position - drg_pos
				away.y = 0.0
				h["spook_dir"] = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
				h["spook_timer"] = 4.2
				bus.emit_world_event("HORSE_SPOOKED", hn.global_position, 14.0, hn, {"horse_id": h["id"]})
				toy_notice.emit("The horse spooked at your dragon! Split up first.")

		if float(h.get("spook_timer", 0.0)) > 0.0 and not is_mounted_now:
			h["spook_timer"] = float(h["spook_timer"]) - delta
			var sdir: Vector3 = h["spook_dir"]
			var nx := hn.global_position.x + sdir.x * 5.8 * delta
			var nz := hn.global_position.z + sdir.z * 5.8 * delta
			var ny: float = float(bus.sample_ground_y(nx, nz))
			hn.global_position = Vector3(nx, ny, nz)
			hn.rotation.y = atan2(sdir.x, sdir.z)

	# 3. Lit wall torches thrown onto oil/hay/flour/doors ignite chemistry!
	for wt in bus.wall_torches:
		var tn = wt.get("node", null)
		if not is_instance_valid(tn) or not (tn is RigidBody3D):
			continue
		var trb := tn as RigidBody3D
		if not trb.freeze and bool(wt.get("lit", true)) and physics_ref != null:
			if trb.linear_velocity.length() < 1.2 and trb.global_position.distance_to(wt["bracket_pos"]) > 1.8:
				wt["lit"] = false
				physics_ref.ignite_sphere(trb.global_position, 2.2, 1)

	# 4. Burning haystacks force hidden occupants out!
	for sp in bus.hiding_spots:
		if bool(sp.get("burning", false)) and sp.get("occupant") != null:
			var occ = sp["occupant"]
			sp["occupant"] = null
			if is_instance_valid(occ):
				if "is_hidden_in_cover" in occ:
					occ.set("is_hidden_in_cover", false)
				if "visual_root" in occ and is_instance_valid(occ.visual_root):
					(occ.visual_root as Node3D).visible = true
				if occ is Node3D:
					(occ as Node3D).global_position += Vector3(1.8, 0.3, 0.0)
				toy_notice.emit("Haystack caught fire!")
