class_name InteriorManager3D
extends Node3D

## Manages seamless walk-in 3D interiors & GTA-style walk-through PushDoor3D instances.
## Currently wires:
##   1. Boy's Cottage (`Hero_PlayerHouse` / `player_house_hero.glb`)
##   2. The Golden Goose Tavern (`village_tavern.glb`)
## Distance-culls interior hearth lights/embers beyond 32m for crisp framerate.

const PushDoorScript := preload("res://scripts/world3d/PushDoor3D.gd")
const LAYOUT_JSON_PATH := "res://data/village_poc_layout.json"

var world_builder = null
var push_doors: Array = []
var interior_zones: Array[Dictionary] = []
var _hearth_lights: Array[Dictionary] = []
var _inside_zone_id: String = ""
var _cam_target_dist: float = 3.9
var _default_cam_dist: float = 3.9
var _cottage_hoard_anchor: Vector3 = Vector3.ZERO
var _elapsed: float = 0.0


func build_interiors(wb) -> void:
	name = "InteriorManager3D"
	world_builder = wb
	var door_defs: Array = _load_push_door_defs()
	for d in door_defs:
		_spawn_door_and_interior(d)


func build_custom_interiors(wb, door_defs: Array) -> void:
	name = "InteriorManager3D"
	world_builder = wb
	for d in door_defs:
		_spawn_door_and_interior(d)


func _load_push_door_defs() -> Array:
	if FileAccess.file_exists(LAYOUT_JSON_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_JSON_PATH))
		if parsed is Dictionary and parsed.has("push_doors"):
			return parsed["push_doors"]
	# Fallback canonical definitions
	return [
		{
			"id": "boys_cottage",
			"label": "Boy's Cottage",
			"building_pos": [27.0, -18.5],
			"yaw_deg": -65.0,
			"door_local": [0.0, 0.56, 2.74],
			"door_size": [1.24, 2.28],
			"room_size": [7.2, 3.0, 4.8],
			"floor_y_local": 0.56,
			"hearth_local": [1.9, 1.38, -2.15],
			"hoard_local": [-1.85, 0.62, 1.45],
		},
		{
			"id": "golden_goose_tavern",
			"label": "The Golden Goose Tavern",
			"building_pos": [-11.2, -10.8],
			"yaw_deg": 46.0,
			"door_local": [0.0, 0.62, 2.94],
			"door_size": [1.65, 2.40],
			"room_size": [8.6, 3.1, 5.2],
			"floor_y_local": 0.62,
			"hearth_local": [2.75, 1.45, -2.25],
		},
	]


func _spawn_door_and_interior(d: Dictionary) -> void:
	var bid := str(d.get("id", "door"))
	var bp_arr: Array = d.get("building_pos", [0.0, 0.0])
	var bx := float(bp_arr[0])
	var bz := float(bp_arr[1])
	var by: float = float(world_builder.sample_ground_y(bx, bz)) if world_builder != null else 0.0
	var yaw_rad := deg_to_rad(float(d.get("yaw_deg", 0.0)))
	var b_xf := Transform3D(Basis(Vector3.UP, yaw_rad), Vector3(bx, by, bz))

	var dl_arr: Array = d.get("door_local", [0.0, 0.56, 2.8])
	var door_local := Vector3(float(dl_arr[0]), float(dl_arr[1]), float(dl_arr[2]))
	var ds_arr: Array = d.get("door_size", [1.24, 2.28])
	var dw := float(ds_arr[0])
	var dh := float(ds_arr[1])

	var door = PushDoorScript.new()
	door.setup(bid, dw, dh)
	add_child(door)
	door.global_transform = Transform3D(Basis(Vector3.UP, yaw_rad), b_xf * door_local)
	push_doors.append(door)

	# Interior camera-tightening volume
	var rs_arr: Array = d.get("room_size", [7.2, 3.0, 4.8])
	var room_sz := Vector3(float(rs_arr[0]), float(rs_arr[1]), float(rs_arr[2]))
	var fl_y := float(d.get("floor_y_local", 0.56))
	var room_world_center: Vector3 = b_xf * Vector3(0.0, fl_y + room_sz.y * 0.5, 0.0)
	interior_zones.append({
		"id": bid,
		"label": str(d.get("label", bid)),
		"building_xf": b_xf,
		"floor_y_world": by + fl_y,
		"room_size": room_sz,
		"center_world": room_world_center,
		"door_world": door.global_position,
	})

	# Warm flickering hearth light + ember particles (distance-culled beyond 32m)
	var hl_arr: Array = d.get("hearth_local", [1.9, 1.38, -2.15])
	var hearth_pos: Vector3 = b_xf * Vector3(float(hl_arr[0]), float(hl_arr[1]), float(hl_arr[2]))

	var hlight := OmniLight3D.new()
	hlight.name = "HearthLight_%s" % bid
	hlight.light_color = Color(1.0, 0.68, 0.30)
	hlight.light_energy = 5.4
	hlight.omni_range = 12.0
	hlight.omni_attenuation = 1.15
	hlight.shadow_enabled = false
	add_child(hlight)
	hlight.global_position = hearth_pos + b_xf.basis.z * 0.62 + Vector3(0.0, 0.35, 0.0)

	# Soft warm overhead bounce light so oak floors/bar/tables read clearly inside
	var fill_light := OmniLight3D.new()
	fill_light.name = "InteriorFill_%s" % bid
	fill_light.light_color = Color(1.0, 0.78, 0.50)
	fill_light.light_energy = 3.1
	fill_light.omni_range = 11.0
	fill_light.omni_attenuation = 1.15
	fill_light.shadow_enabled = false
	add_child(fill_light)
	fill_light.global_position = room_world_center + Vector3(0.0, 0.45, 0.0)

	var embers := CPUParticles3D.new()
	embers.name = "HearthEmbers_%s" % bid
	embers.amount = 14
	embers.lifetime = 0.85
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(0.32, 0.12, 0.14)
	embers.direction = Vector3(0.0, 1.0, 0.0)
	embers.spread = 22.0
	embers.initial_velocity_min = 0.6
	embers.initial_velocity_max = 1.4
	embers.gravity = Vector3(0.0, 0.4, 0.0)
	var em_mesh := BoxMesh.new()
	em_mesh.size = Vector3(0.05, 0.05, 0.05)
	var em_mat := StandardMaterial3D.new()
	em_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em_mat.albedo_color = Color(1.0, 0.56, 0.16)
	em_mesh.material = em_mat
	embers.mesh = em_mesh
	add_child(embers)
	embers.global_position = hearth_pos + Vector3(0.0, -0.45, 0.0)

	_hearth_lights.append({
		"light": hlight,
		"fill": fill_light,
		"embers": embers,
		"base_pos": hearth_pos,
		"phase": randf() * TAU,
	})

	if d.has("hoard_local"):
		var ho_arr: Array = d["hoard_local"]
		_cottage_hoard_anchor = b_xf * Vector3(float(ho_arr[0]), float(ho_arr[1]), float(ho_arr[2]))


func get_cottage_hoard_world_pos() -> Vector3:
	return _cottage_hoard_anchor


func get_inside_zone_id() -> String:
	return _inside_zone_id


func get_door_by_id(door_id: String):
	for d in push_doors:
		if is_instance_valid(d) and d.door_id == door_id:
			return d
	return null


func apply_blast_to_doors(origin: Vector3, radius: float = 8.0, strength: float = 12.0) -> int:
	var hit := 0
	for d in push_doors:
		if is_instance_valid(d):
			var dist: float = d.global_position.distance_to(origin)
			if dist <= radius:
				d.apply_blast_impulse(origin, strength * (1.0 - dist / (radius * 1.4)))
				hit += 1
	return hit


func step_interiors(delta: float, player) -> void:
	_elapsed += delta
	var p_pos := Vector3.ZERO
	var has_p := (player != null and is_instance_valid(player))
	if has_p:
		p_pos = player.global_position

	# 1. Distance-cull & flicker hearth lights
	for entry in _hearth_lights:
		var hl: OmniLight3D = entry["light"]
		var fl: OmniLight3D = entry.get("fill", null)
		var em: CPUParticles3D = entry["embers"]
		var bp: Vector3 = entry["base_pos"]
		var near := (not has_p) or (p_pos.distance_squared_to(bp) <= 32.0 * 32.0)
		hl.visible = near
		if fl != null:
			fl.visible = near
		em.visible = near
		if near:
			var ph: float = float(entry["phase"])
			hl.light_energy = 5.2 + sin(_elapsed * 7.8 + ph) * 0.55 + cos(_elapsed * 13.1 + ph) * 0.22

	# 2. Detect if player is inside any seamless interior & smoothly tighten camera spring arm
	var found_zone := ""
	if has_p:
		for z in interior_zones:
			var bxf: Transform3D = z["building_xf"]
			var lp: Vector3 = bxf.affine_inverse() * p_pos
			var sz: Vector3 = z["room_size"]
			var fl: float = float(z["floor_y_world"]) - bxf.origin.y
			if absf(lp.x) < sz.x * 0.5 and absf(lp.z) < sz.z * 0.5 and lp.y >= fl - 0.6 and lp.y <= fl + sz.y + 0.5:
				found_zone = str(z["id"])
				break

	_inside_zone_id = found_zone
	_cam_target_dist = 2.25 if not found_zone.is_empty() else _default_cam_dist
	if has_p and player.spring_arm != null:
		player.spring_arm.spring_length = lerpf(player.spring_arm.spring_length, _cam_target_dist, clampf(delta * 5.0, 0.0, 1.0))


func get_interior_zone_center(zone_id: String) -> Vector3:
	for z in interior_zones:
		if str(z["id"]) == zone_id:
			return z["center_world"]
	return Vector3.ZERO


func get_interior_zone_floor_pos(zone_id: String) -> Vector3:
	for z in interior_zones:
		if str(z["id"]) == zone_id:
			var c: Vector3 = z["center_world"]
			return Vector3(c.x, float(z["floor_y_world"]) + 0.12, c.z)
	return Vector3.ZERO


func run_smoke_check(player) -> Dictionary:
	if push_doors.size() < 2 or interior_zones.size() < 2:
		return {"ok": false, "reason": "expected >=2 push doors & interior zones"}
	# Verify both doorways physically allow raycast / open passage & door impulse swings leaf
	var d_cottage = get_door_by_id("boys_cottage")
	var d_tavern = get_door_by_id("golden_goose_tavern")
	if d_cottage == null or d_tavern == null:
		return {"ok": false, "reason": "missing cottage or tavern PushDoor3D"}
	# Simulate push impulse from outside
	d_cottage.apply_blast_impulse(d_cottage.global_position + Vector3(0.0, 1.0, 1.0), 12.0)
	d_cottage._physics_process(0.18)
	if not d_cottage.is_open():
		return {"ok": false, "reason": "cottage push door did not swing open (deg=%.1f)" % d_cottage.get_angle_deg()}
	# Check that zone lookup works for both interiors
	var cc := get_interior_zone_floor_pos("boys_cottage")
	var tc := get_interior_zone_floor_pos("golden_goose_tavern")
	if cc == Vector3.ZERO or tc == Vector3.ZERO:
		return {"ok": false, "reason": "invalid interior floor centers"}
	# Raycast straight through both doorways to prove split -colonly walls leave walk-in clearance!
	var space := get_world_3d().direct_space_state
	if space != null:
		for pair in [[d_cottage, "boys_cottage"], [d_tavern, "golden_goose_tavern"]]:
			var door_n = pair[0]
			var label: String = pair[1]
			var fwd: Vector3 = door_n.global_transform.basis.z
			var from_pt: Vector3 = door_n.global_position + fwd * 1.45 + Vector3(0.0, 1.15, 0.0)
			var to_pt: Vector3 = door_n.global_position - fwd * 1.45 + Vector3(0.0, 1.15, 0.0)
			var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt)
			if player != null and player is CollisionObject3D:
				q.exclude = [player.get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var col_name := str(hit.get("collider", null))
				return {"ok": false, "reason": "doorway blocked on %s by %s" % [label, col_name]}
	return {"ok": true, "doors": push_doors.size(), "interiors": interior_zones.size()}
