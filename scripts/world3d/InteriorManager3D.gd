class_name InteriorManager3D
extends Node3D

## Manages seamless walk-in 3D interiors & GTA-style walk-through PushDoor3D instances.
## Region-agnostic: reads door/interior definitions from any layout JSON or custom array,
## supports optional furniture presets ("cottage", "tavern", "watermill", "guildhouse")
## and custom prop callbacks, and coordinates camera distance via player.set_interior_camera_override()
## so interior transitions never fight the player's spring-arm rig.

const PushDoorScript := preload("res://scripts/world3d/PushDoor3D.gd")
const LAYOUT_JSON_PATH := "res://data/village_poc_layout.json"

var world_builder = null
var push_doors: Array = []
var interior_zones: Array[Dictionary] = []
var _hearth_lights: Array[Dictionary] = []
var _inside_zone_id: String = ""
var _last_acoustics_zone_id: String = "__init__"
var _cam_target_dist: float = 3.9
var _default_cam_dist: float = 3.9
var _was_inside_fallback: bool = false
var _cottage_hoard_anchor: Vector3 = Vector3.ZERO
var _elapsed: float = 0.0


func build_interiors(wb, layout_json_path: String = LAYOUT_JSON_PATH, interior_props_cb: Callable = Callable()) -> void:
	name = "InteriorManager3D"
	world_builder = wb
	var door_defs: Array = _load_push_door_defs(layout_json_path)
	for d in door_defs:
		_spawn_door_and_interior(d, interior_props_cb)


func build_custom_interiors(wb, door_defs: Array, interior_props_cb: Callable = Callable()) -> void:
	name = "InteriorManager3D"
	world_builder = wb
	for d in door_defs:
		_spawn_door_and_interior(d, interior_props_cb)


func _load_push_door_defs(layout_json_path: String = LAYOUT_JSON_PATH) -> Array:
	if not layout_json_path.is_empty() and FileAccess.file_exists(layout_json_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(layout_json_path))
		if parsed is Dictionary and parsed.has("push_doors"):
			return parsed["push_doors"]
	if layout_json_path != LAYOUT_JSON_PATH:
		return []
	# Fallback canonical definitions for Heverlee Valley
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


func _spawn_door_and_interior(d: Dictionary, interior_props_cb: Callable = Callable()) -> void:
	var bid := str(d.get("id", "door"))
	var bp_arr: Array = d.get("building_pos", [0.0, 0.0])
	var bx := float(bp_arr[0])
	var bz := float(bp_arr[1])
	var by: float = float(d.get("building_y", 0.0))
	if not d.has("building_y") and world_builder != null and world_builder.has_method("sample_ground_y"):
		by = float(world_builder.sample_ground_y(bx, bz))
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
	var hoard_world := Vector3.ZERO
	if d.has("hoard_local"):
		var ho_arr: Array = d["hoard_local"]
		hoard_world = b_xf * Vector3(float(ho_arr[0]), float(ho_arr[1]), float(ho_arr[2]))
		_cottage_hoard_anchor = hoard_world

	interior_zones.append({
		"id": bid,
		"label": str(d.get("label", bid)),
		"building_xf": b_xf,
		"floor_y_world": by + fl_y,
		"floor_y_local": fl_y,
		"room_size": room_sz,
		"center_world": room_world_center,
		"door_world": door.global_position,
		"hoard_world": hoard_world,
		"camera_dist": float(d.get("camera_dist", 2.25)),
		"preset": str(d.get("preset", "")),
	})

	# Warm flickering hearth light + ember particles (distance-culled beyond 32m)
	var hl_arr: Array = d.get("hearth_local", [1.9, 1.38, -2.15])
	var hearth_pos: Vector3 = b_xf * Vector3(float(hl_arr[0]), float(hl_arr[1]), float(hl_arr[2]))
	var show_embers := bool(d.get("has_embers", true))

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
	embers.emitting = show_embers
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

	# Cozy spatial 3D hearth fireplace crackle (routed to AmbienceIndoor so it stays crisp indoors)
	if show_embers and SoundManager != null:
		var hearth_sfx: AudioStreamPlayer3D = SoundManager.spawn_spatial_loop_3d(
			"amb_loop_hearth_3d", self, Vector3.ZERO, -6.5, 13.5, 2.4, "AmbienceIndoor"
		)
		if hearth_sfx != null:
			hearth_sfx.global_position = hearth_pos

	_hearth_lights.append({
		"light": hlight,
		"fill": fill_light,
		"embers": embers,
		"base_pos": hearth_pos,
		"has_embers": show_embers,
		"phase": randf() * TAU,
	})

	# Optional procedural furniture preset (only spawned when explicitly requested via "preset")
	var preset_name := str(d.get("preset", ""))
	if not preset_name.is_empty():
		var props_root := Node3D.new()
		props_root.name = "InteriorProps_%s" % bid
		props_root.transform = b_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, fl_y + 0.035, 0.0))
		add_child(props_root)
		_spawn_preset_furniture(props_root, preset_name, room_sz)

	if interior_props_cb.is_valid():
		interior_props_cb.call(bid, b_xf, self, d)


func _spawn_preset_furniture(root: Node3D, preset: String, room_sz: Vector3) -> void:
	var oak_mat := _make_mat(Color(0.36, 0.24, 0.14), 0.80)
	var dark_oak := _make_mat(Color(0.22, 0.14, 0.08), 0.84)
	var stone_mat := _make_mat(Color(0.52, 0.50, 0.46), 0.90)
	var linen_mat := _make_mat(Color(0.68, 0.62, 0.50), 0.96)
	var iron_mat := _make_mat(Color(0.18, 0.19, 0.22), 0.52, 0.55)
	var brass_mat := _make_mat(Color(0.74, 0.56, 0.20), 0.38, 0.68)
	var sack_mat := _make_mat(Color(0.46, 0.37, 0.25), 0.96)
	var paper_mat := _make_mat(Color(0.74, 0.66, 0.50), 0.95)
	var hw := room_sz.x * 0.5
	var hd := room_sz.z * 0.5

	match preset:
		"watermill":
			# Twin grinding millstones in rear-left corner
			_add_cyl(root, "MillstoneBase", 0.92, 0.34, Vector3(-hw + 1.45, 0.17, -hd + 1.35), stone_mat)
			_add_cyl(root, "MillstoneRunner", 0.82, 0.26, Vector3(-hw + 1.45, 0.48, -hd + 1.35), stone_mat)
			_add_cyl(root, "MillSpindle", 0.12, 1.85, Vector3(-hw + 1.45, 1.15, -hd + 1.35), dark_oak)
			# Overhead timber rafters
			for rz in [-hd * 0.5, 0.0, hd * 0.5]:
				_add_box(root, "RafterBeam", Vector3(room_sz.x - 0.3, 0.22, 0.22), Vector3(0.0, room_sz.y - 0.32, rz), dark_oak)
			# Hoard alcove timber shelf & glint chest (left-front nook)
			_add_box(root, "HoardAlcoveShelf", Vector3(1.5, 0.12, 0.72), Vector3(-hw + 1.05, 0.92, hd - 1.05), dark_oak)
			_add_box(root, "HoardChest", Vector3(0.92, 0.54, 0.56), Vector3(-hw + 1.05, 0.27, hd - 1.05), oak_mat)
			_add_box(root, "HoardChestBand", Vector3(0.94, 0.06, 0.58), Vector3(-hw + 1.05, 0.42, hd - 1.05), iron_mat)
			_add_box(root, "HoardChestLock", Vector3(0.14, 0.14, 0.08), Vector3(-hw + 1.05, 0.36, hd - 0.75), brass_mat)
			# Miller's ledger desk with parchment
			_add_box(root, "LedgerDeskTop", Vector3(1.42, 0.09, 0.74), Vector3(hw - 1.35, 0.78, -hd + 1.15), oak_mat)
			for lx in [-0.60, 0.60]:
				_add_box(root, "DeskLeg", Vector3(0.10, 0.76, 0.62), Vector3(hw - 1.35 + lx, 0.38, -hd + 1.15), dark_oak)
			_add_box(root, "LedgerScroll", Vector3(0.36, 0.03, 0.28), Vector3(hw - 1.38, 0.84, -hd + 1.12), paper_mat)
			# Straw cot against right-front wall
			_add_box(root, "CotFrame", Vector3(1.90, 0.28, 0.88), Vector3(hw - 1.25, 0.14, hd - 1.15), dark_oak)
			_add_box(root, "CotMattress", Vector3(1.78, 0.18, 0.78), Vector3(hw - 1.25, 0.34, hd - 1.15), linen_mat)
			# Stacked flour sacks
			for idx in range(3):
				_add_box(root, "FlourSack_%d" % idx, Vector3(0.56, 0.42, 0.40), Vector3(-0.35 + idx * 0.58, 0.21, -hd + 0.92), sack_mat)

		"guildhouse":
			# Stout bailiff ledger desk centered near rear wall
			_add_box(root, "BailiffDeskTop", Vector3(2.25, 0.11, 0.95), Vector3(0.0, 0.82, -hd + 1.45), oak_mat)
			for lx in [-0.95, 0.95]:
				_add_box(root, "BailiffDeskPedestal", Vector3(0.24, 0.78, 0.80), Vector3(lx, 0.39, -hd + 1.45), dark_oak)
			_add_box(root, "BailiffLedger", Vector3(0.46, 0.04, 0.34), Vector3(-0.22, 0.89, -hd + 1.40), paper_mat)
			_add_cyl(root, "BrassCandle", 0.07, 0.26, Vector3(0.68, 0.98, -hd + 1.42), brass_mat)
			# Iron-bound evidence chest
			_add_box(root, "EvidenceChest", Vector3(1.18, 0.64, 0.68), Vector3(-hw + 1.25, 0.32, -hd + 1.20), dark_oak)
			_add_box(root, "EvidenceBandL", Vector3(0.08, 0.58, 0.72), Vector3(-hw + 0.92, 0.37, -hd + 1.20), iron_mat)
			_add_box(root, "EvidenceBandR", Vector3(0.08, 0.58, 0.72), Vector3(-hw + 1.58, 0.37, -hd + 1.20), iron_mat)
			_add_box(root, "EvidenceClasp", Vector3(0.16, 0.18, 0.08), Vector3(-hw + 1.25, 0.44, -hd + 0.82), brass_mat)
			# Archive shelf & heavy timber bench
			_add_box(root, "ArchiveShelf", Vector3(1.65, 1.95, 0.42), Vector3(hw - 1.15, 0.98, -hd + 0.55), dark_oak)
			_add_box(root, "BailiffBench", Vector3(1.85, 0.46, 0.44), Vector3(0.0, 0.23, hd - 1.35), oak_mat)

		"tavern":
			# Trestle bar counter, casks, and dining table
			_add_box(root, "BarCounter", Vector3(room_sz.x * 0.48, 0.86, 0.68), Vector3(-hw + room_sz.x * 0.34, 0.46, -hd + 1.85), dark_oak)
			for ci in range(2):
				_add_cyl(root, "AleCask_%d" % ci, 0.34, 0.76, Vector3(hw - 1.15 - ci * 0.82, 0.38, -hd + 1.05), oak_mat)
			_add_box(root, "TavernTable", Vector3(1.90, 0.09, 0.92), Vector3(0.85, 0.76, hd - 1.75), oak_mat)
			_add_box(root, "TavernBenchA", Vector3(1.80, 0.44, 0.36), Vector3(0.85, 0.22, hd - 1.05), dark_oak)
			_add_box(root, "TavernBenchB", Vector3(1.80, 0.44, 0.36), Vector3(0.85, 0.22, hd - 2.45), dark_oak)

		"cottage":
			_add_box(root, "CottageTable", Vector3(1.42, 0.08, 0.82), Vector3(-0.35, 0.74, -0.35), oak_mat)
			_add_box(root, "CottageStool", Vector3(0.42, 0.44, 0.42), Vector3(-0.35, 0.22, 0.45), dark_oak)
			_add_box(root, "CottageBedFrame", Vector3(1.88, 0.30, 0.92), Vector3(-hw + 1.25, 0.15, -hd + 1.05), dark_oak)
			_add_box(root, "CottageBedding", Vector3(1.76, 0.18, 0.82), Vector3(-hw + 1.25, 0.36, -hd + 1.05), linen_mat)
			_add_box(root, "CottageChest", Vector3(0.95, 0.52, 0.54), Vector3(hw - 1.05, 0.26, hd - 0.95), oak_mat)


func _make_mat(col: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var sb := StaticBody3D.new()
	sb.name = node_name + "_Body"
	sb.position = pos
	parent.add_child(sb)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var sb := StaticBody3D.new()
	sb.name = node_name + "_Body"
	sb.position = pos
	parent.add_child(sb)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = radius
	cs.height = height
	col.shape = cs
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = mat
	sb.add_child(mi)
	return mi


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
		em.visible = near and bool(entry.get("has_embers", true))
		if near:
			var ph: float = float(entry["phase"])
			hl.light_energy = 5.2 + sin(_elapsed * 7.8 + ph) * 0.55 + cos(_elapsed * 13.1 + ph) * 0.22

	# 2. Detect if player is inside any seamless interior & coordinate camera distance cleanly
	var found_zone := ""
	var desired_dist := 0.0
	if has_p:
		for z in interior_zones:
			var bxf: Transform3D = z["building_xf"]
			var lp: Vector3 = bxf.affine_inverse() * p_pos
			var sz: Vector3 = z["room_size"]
			var fl: float = float(z["floor_y_world"]) - bxf.origin.y
			if absf(lp.x) < sz.x * 0.5 and absf(lp.z) < sz.z * 0.5 and lp.y >= fl - 0.6 and lp.y <= fl + sz.y + 0.5:
				found_zone = str(z["id"])
				desired_dist = float(z.get("camera_dist", 2.25))
				break

	_inside_zone_id = found_zone
	_cam_target_dist = desired_dist if not found_zone.is_empty() else _default_cam_dist

	if found_zone != _last_acoustics_zone_id:
		_last_acoustics_zone_id = found_zone
		if SoundManager != null and SoundManager.has_method("set_interior_acoustics"):
			if not found_zone.is_empty():
				var r_sz := 0.34
				for z in interior_zones:
					if str(z["id"]) == found_zone:
						var v: Vector3 = z["room_size"]
						r_sz = clampf((v.x + v.z) / 28.0, 0.24, 0.60)
						break
				SoundManager.set_interior_acoustics(true, r_sz, 980.0)
			else:
				SoundManager.set_interior_acoustics(false)


	if has_p:
		if player.has_method("set_interior_camera_override"):
			player.set_interior_camera_override(desired_dist)
		elif "spring_arm" in player and player.spring_arm != null:
			# Graceful fallback when player doesn't expose set_interior_camera_override():
			# only adjust inside or on exit frame so exterior manual zoom isn't fought.
			if not found_zone.is_empty():
				player.spring_arm.spring_length = lerpf(player.spring_arm.spring_length, desired_dist, clampf(delta * 5.0, 0.0, 1.0))
				_was_inside_fallback = true
			elif _was_inside_fallback:
				player.spring_arm.spring_length = _default_cam_dist
				_was_inside_fallback = false


func _exit_tree() -> void:
	if SoundManager != null and SoundManager.has_method("set_interior_acoustics"):
		SoundManager.set_interior_acoustics(false)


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
	if push_doors.is_empty() or interior_zones.is_empty():
		return {"ok": false, "reason": "expected >=1 push door & interior zone"}

	# Simulate push impulse on the first door to prove spring-hinge opens cleanly
	var test_door = push_doors[0]
	if not is_instance_valid(test_door):
		return {"ok": false, "reason": "first PushDoor3D invalid"}
	test_door.apply_blast_impulse(test_door.global_position + test_door.global_transform.basis.z * 1.0 + Vector3(0.0, 1.0, 0.0), 12.0)
	test_door._physics_process(0.18)
	if not test_door.is_open():
		return {"ok": false, "reason": "push door '%s' did not swing open (deg=%.1f)" % [str(test_door.door_id), test_door.get_angle_deg()]}

	# Verify zone floor lookup works for every registered interior
	for z in interior_zones:
		var zid := str(z["id"])
		if get_interior_zone_floor_pos(zid) == Vector3.ZERO:
			return {"ok": false, "reason": "invalid interior floor center for %s" % zid}

	# Raycast straight through every doorway to prove split -colonly walls leave walk-in clearance
	var world_3d := get_world_3d()
	var space := world_3d.direct_space_state if world_3d != null else null
	if space != null:
		for door_n in push_doors:
			if not is_instance_valid(door_n):
				continue
			var label := str(door_n.door_id)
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
