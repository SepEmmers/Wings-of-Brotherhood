class_name OrganicCrime3D
extends Node3D

## Region-agnostic Full-3D organic crime, heat, and stealth-tool system.
## Builds 3D Wanted Posters, Alarm Bell Posts, Cloak Dye Tub, and Evidence Chest,
## and drives 3D Resonance Chimes, Smoke-Pellet clouds, Bailiff bribes, and passive heat decay.

signal heat_changed(new_heat: int)
signal alarm_rung(bell_pos: Vector3)
signal alarm_rope_cut(bell_pos: Vector3)
signal ward_bell_disrupted_dragon(bell_pos: Vector3, label: String)
signal ward_bell_disabled(bell_pos: Vector3, label: String)
signal poster_torn(remaining: int)
signal evidence_recovered(items: int, coins: int)
signal lockup_entered(cell_pos: Vector3)
signal lockup_escaped(method: String)

const HEAT_POSTER_THRESHOLD := 15.0
const CHIME_DURATION := 9.0
const CHIME_LURE_RADIUS := 18.0
const SMOKE_DURATION := 10.0
const SMOKE_RADIUS := 6.0
const ALARM_ALERT_RADIUS := 48.0
const BAILIFF_BRIBE_COST := 25
const PushDoorScript := preload("res://scripts/world3d/PushDoor3D.gd")

var _props_root: Node3D = null
var _fx_root: Node3D = null
var _sample_ground_cb: Callable = Callable()
var bus = null

var _posters: Array[Dictionary] = [] # {"node": Node3D, "pos": Vector3, "torn": bool}
var _alarm_bells: Array[Dictionary] = [] # {"node": Node3D, "bell_pivot": Node3D, "rope_mesh": MeshInstance3D, "pos": Vector3, "ring_t": float, "rope_intact": bool}
var _ward_bells: Array[Dictionary] = [] # {"node": Node3D, "bell_pivot": Node3D, "rope_mesh": MeshInstance3D, "ring_mesh": MeshInstance3D, "pos": Vector3, "radius": float, "label": String, "rope_intact": bool, "pulse_t": float, "warn_cd": float}
var _chimes: Array[Dictionary] = [] # {"node": Node3D, "ring": MeshInstance3D, "pos": Vector3, "t": float, "pulse_cd": float}
var _smoke_clouds: Array[Dictionary] = [] # {"node": Node3D, "puffs": Array, "pos": Vector3, "t": float, "radius": float}

var dye_tub_pos: Vector3 = Vector3.INF
var evidence_chest_pos: Vector3 = Vector3.INF
var bailiff_pos: Vector3 = Vector3.INF
var lockup_cell_pos: Vector3 = Vector3.INF
var lockup_cell_door: Node3D = null
var lockup_key_pos: Vector3 = Vector3.INF
var lockup_key_node: Node3D = null
var lockup_vent_pos: Vector3 = Vector3.INF
var player_has_cell_key: bool = false

var _chest_glint: MeshInstance3D = null
var _confiscated_coins: int = 0
var _last_npcs_ref: Array = []
var _last_emitted_heat: int = -1


func setup(region_cfg: Dictionary) -> void:
	if _props_root != null and is_instance_valid(_props_root):
		_props_root.queue_free()
	if _fx_root != null and is_instance_valid(_fx_root):
		_fx_root.queue_free()

	_props_root = Node3D.new()
	_props_root.name = "CrimeProps3D"
	add_child(_props_root)

	_fx_root = Node3D.new()
	_fx_root.name = "CrimeStealthFX3D"
	add_child(_fx_root)

	_posters.clear()
	_alarm_bells.clear()
	_ward_bells.clear()
	_chimes.clear()
	_smoke_clouds.clear()

	_sample_ground_cb = region_cfg.get("sample_ground_cb", Callable())
	bus = region_cfg.get("bus", bus)
	dye_tub_pos = region_cfg.get("dye_tub_pos", Vector3.INF)
	evidence_chest_pos = region_cfg.get("evidence_chest_pos", Vector3.INF)
	bailiff_pos = region_cfg.get("bailiff_pos", Vector3.INF)
	lockup_cell_pos = region_cfg.get("lockup_cell_pos", Vector3.INF)
	_confiscated_coins = GameState.confiscated_coins

	var poster_spots: Array = region_cfg.get("poster_spots", [])
	for i in range(poster_spots.size()):
		var sp = poster_spots[i]
		if sp is Dictionary:
			var pos: Vector3 = sp.get("pos", Vector3.ZERO)
			var rot_y: float = float(sp.get("rot_y", 0.0))
			_build_wanted_poster(pos, rot_y, i)

	var bells: Array = region_cfg.get("alarm_bells", [])
	for i in range(bells.size()):
		if bells[i] is Vector3:
			_build_alarm_bell_post(bells[i], i)

	var wards: Array = region_cfg.get("ward_bells", [])
	for i in range(wards.size()):
		if wards[i] is Dictionary:
			var wd: Dictionary = wards[i]
			_build_ward_bell_post(wd.get("pos", Vector3.ZERO), float(wd.get("radius", 40.0)), str(wd.get("label", "Acoustic Ward-Bell")), i)

	if dye_tub_pos != Vector3.INF:
		_build_dye_tub(dye_tub_pos)

	if evidence_chest_pos != Vector3.INF:
		_build_evidence_chest(evidence_chest_pos)
		if lockup_cell_pos == Vector3.INF:
			lockup_cell_pos = _sample_ground(evidence_chest_pos + Vector3(3.4, 0.0, 1.8))

	if lockup_cell_pos != Vector3.INF:
		_build_lockup_cell(lockup_cell_pos)

	_refresh_posters_visibility()
	_refresh_chest_glint()


func _sample_ground(pos: Vector3) -> Vector3:
	if _sample_ground_cb.is_valid():
		var y_val = _sample_ground_cb.call(pos.x, pos.z)
		return Vector3(pos.x, float(y_val), pos.z)
	return pos


func _make_mat(col: Color, rough: float = 0.85, metallic: float = 0.0, emission: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_e
	return m


func _build_wanted_poster(pos: Vector3, rot_y: float, idx: int) -> void:
	var root := StaticBody3D.new()
	root.name = "WantedPoster_%d" % idx
	root.position = pos
	root.rotation.y = rot_y
	var pcol := CollisionShape3D.new()
	var pbs := BoxShape3D.new()
	pbs.size = Vector3(0.74, 0.94, 0.12)
	pcol.shape = pbs
	root.add_child(pcol)

	# Timber backing board
	var board := MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(0.72, 0.92, 0.05)
	b_mesh.material = _make_mat(Color(0.32, 0.22, 0.14), 0.92)
	board.mesh = b_mesh
	root.add_child(board)

	# Parchment sheet
	var paper := MeshInstance3D.new()
	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3(0.58, 0.76, 0.02)
	p_mesh.material = _make_mat(Color(0.89, 0.82, 0.64), 0.88)
	paper.mesh = p_mesh
	paper.position = Vector3(0.0, 0.0, 0.03)
	root.add_child(paper)

	# Charcoal sketch silhouette block + red wax seal
	var ink := MeshInstance3D.new()
	var i_mesh := BoxMesh.new()
	i_mesh.size = Vector3(0.28, 0.30, 0.015)
	i_mesh.material = _make_mat(Color(0.14, 0.12, 0.11), 0.95)
	ink.mesh = i_mesh
	ink.position = Vector3(0.0, 0.08, 0.042)
	root.add_child(ink)

	var seal := MeshInstance3D.new()
	var s_mesh := CylinderMesh.new()
	s_mesh.top_radius = 0.06
	s_mesh.bottom_radius = 0.06
	s_mesh.height = 0.02
	s_mesh.material = _make_mat(Color(0.74, 0.14, 0.12), 0.6)
	seal.mesh = s_mesh
	seal.rotation.x = PI * 0.5
	seal.position = Vector3(0.16, -0.22, 0.045)
	root.add_child(seal)

	_props_root.add_child(root)
	_posters.append({"node": root, "pos": pos, "torn": false})


func _build_alarm_bell_post(pos: Vector3, idx: int) -> void:
	var grounded := _sample_ground(pos)
	var root := StaticBody3D.new()
	root.name = "AlarmBellPost_%d" % idx
	root.position = grounded
	var bcol := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(0.45, 3.2, 0.45)
	bcol.shape = bbs
	bcol.position = Vector3(0.0, 1.6, 0.0)
	root.add_child(bcol)

	var wood_mat := _make_mat(Color(0.30, 0.20, 0.12), 0.9)
	var iron_mat := _make_mat(Color(0.22, 0.23, 0.26), 0.45, 0.72)

	var post := MeshInstance3D.new()
	var post_m := BoxMesh.new()
	post_m.size = Vector3(0.22, 3.2, 0.22)
	post_m.material = wood_mat
	post.mesh = post_m
	post.position = Vector3(0.0, 1.6, 0.0)
	root.add_child(post)

	var arm := MeshInstance3D.new()
	var arm_m := BoxMesh.new()
	arm_m.size = Vector3(0.18, 0.18, 1.05)
	arm_m.material = wood_mat
	arm.mesh = arm_m
	arm.position = Vector3(0.0, 3.05, 0.38)
	root.add_child(arm)

	var bell_pivot := Node3D.new()
	bell_pivot.position = Vector3(0.0, 2.95, 0.78)
	root.add_child(bell_pivot)

	var bell := MeshInstance3D.new()
	var bell_m := CylinderMesh.new()
	bell_m.top_radius = 0.12
	bell_m.bottom_radius = 0.28
	bell_m.height = 0.42
	bell_m.material = iron_mat
	bell.mesh = bell_m
	bell.position = Vector3(0.0, -0.24, 0.0)
	bell_pivot.add_child(bell)

	var rope := MeshInstance3D.new()
	var rope_m := CylinderMesh.new()
	rope_m.top_radius = 0.02
	rope_m.bottom_radius = 0.02
	rope_m.height = 1.65
	rope_m.material = _make_mat(Color(0.66, 0.54, 0.34), 0.95)
	rope.mesh = rope_m
	rope.position = Vector3(0.0, -1.25, 0.0)
	bell_pivot.add_child(rope)

	_props_root.add_child(root)
	_alarm_bells.append({"node": root, "bell_pivot": bell_pivot, "rope_mesh": rope, "pos": grounded, "ring_t": 0.0, "rope_intact": true})


func _build_ward_bell_post(pos: Vector3, radius: float, label: String, idx: int) -> void:
	## Wave A2: Heavy Copper Acoustic Ward-Bell (forces flying dragons down until rope is cut or blasted!)
	var grounded := _sample_ground(pos)
	var root := StaticBody3D.new()
	root.name = "AcousticWardBell_%d" % idx
	root.position = grounded
	var bcol := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(0.68, 3.8, 0.68)
	bcol.shape = bbs
	bcol.position = Vector3(0.0, 1.9, 0.0)
	root.add_child(bcol)

	var stone_mat := _make_mat(Color(0.42, 0.41, 0.39), 0.90)
	var timber_mat := _make_mat(Color(0.26, 0.18, 0.12), 0.88)
	var copper_mat := _make_mat(Color(0.74, 0.44, 0.22), 0.34, 0.82, Color(0.66, 0.36, 0.14), 0.22)
	var rope_mat := _make_mat(Color(0.70, 0.58, 0.36), 0.95)

	var plinth := MeshInstance3D.new()
	var pl_m := BoxMesh.new()
	pl_m.size = Vector3(0.78, 0.55, 0.78)
	pl_m.material = stone_mat
	plinth.mesh = pl_m
	plinth.position = Vector3(0.0, 0.275, 0.0)
	root.add_child(plinth)

	var post := MeshInstance3D.new()
	var p_m := BoxMesh.new()
	p_m.size = Vector3(0.28, 3.25, 0.28)
	p_m.material = timber_mat
	post.mesh = p_m
	post.position = Vector3(0.0, 2.18, 0.0)
	root.add_child(post)

	var arm := MeshInstance3D.new()
	var a_m := BoxMesh.new()
	a_m.size = Vector3(0.22, 0.22, 1.26)
	a_m.material = timber_mat
	arm.mesh = a_m
	arm.position = Vector3(0.0, 3.68, 0.48)
	root.add_child(arm)

	var bell_pivot := Node3D.new()
	bell_pivot.position = Vector3(0.0, 3.55, 0.96)
	root.add_child(bell_pivot)

	var bell := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.18
	bm.bottom_radius = 0.42
	bm.height = 0.62
	bm.material = copper_mat
	bell.mesh = bm
	bell.position = Vector3(0.0, -0.34, 0.0)
	bell_pivot.add_child(bell)

	var rope := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.028
	rm.bottom_radius = 0.028
	rm.height = 2.15
	rm.material = rope_mat
	rope.mesh = rm
	rope.position = Vector3(0.0, -1.68, 0.0)
	bell_pivot.add_child(rope)

	var ring := MeshInstance3D.new()
	ring.name = "WardHarmonicRing"
	ring.set_meta("zfight_ignore", true)
	ring.set_meta("col_audit_exempt", true)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.72
	tm.outer_radius = 0.84
	var rmat := _make_mat(Color(0.92, 0.62, 0.26, 0.44), 0.25, 0.2, Color(0.96, 0.58, 0.20), 1.35)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.material = rmat
	ring.mesh = tm
	ring.position = Vector3(0.0, 3.25, 0.96)
	root.add_child(ring)

	_props_root.add_child(root)
	_ward_bells.append({
		"node": root,
		"bell_pivot": bell_pivot,
		"rope_mesh": rope,
		"ring_mesh": ring,
		"pos": grounded,
		"radius": radius,
		"label": label,
		"rope_intact": true,
		"pulse_t": 0.0,
		"warn_cd": 0.0,
	})


func _build_dye_tub(pos: Vector3) -> void:
	var grounded := _sample_ground(pos)
	var root := StaticBody3D.new()
	root.name = "CloakDyeTub"
	root.position = grounded
	var tcol := CollisionShape3D.new()
	var tcs := CylinderShape3D.new()
	tcs.radius = 0.56
	tcs.height = 0.90
	tcol.shape = tcs
	tcol.position = Vector3(0.0, 0.45, 0.0)
	root.add_child(tcol)

	var barrel := MeshInstance3D.new()
	var b_m := CylinderMesh.new()
	b_m.top_radius = 0.56
	b_m.bottom_radius = 0.48
	b_m.height = 0.88
	b_m.material = _make_mat(Color(0.34, 0.23, 0.14), 0.88)
	barrel.mesh = b_m
	barrel.position = Vector3(0.0, 0.44, 0.0)
	root.add_child(barrel)

	var liquid := MeshInstance3D.new()
	var l_m := CylinderMesh.new()
	l_m.top_radius = 0.48
	l_m.bottom_radius = 0.48
	l_m.height = 0.04
	l_m.material = _make_mat(Color(0.11, 0.18, 0.46), 0.18, 0.12, Color(0.10, 0.22, 0.55), 0.35)
	liquid.mesh = l_m
	liquid.position = Vector3(0.0, 0.905, 0.0)
	root.add_child(liquid)

	var paddle := MeshInstance3D.new()
	var p_m := BoxMesh.new()
	p_m.size = Vector3(0.08, 1.15, 0.04)
	p_m.material = _make_mat(Color(0.42, 0.30, 0.18), 0.9)
	paddle.mesh = p_m
	paddle.position = Vector3(0.18, 0.95, 0.0)
	paddle.rotation.z = -0.32
	root.add_child(paddle)

	_props_root.add_child(root)


func _build_evidence_chest(pos: Vector3) -> void:
	var grounded := _sample_ground(pos)
	var root := StaticBody3D.new()
	root.name = "EvidenceChest"
	root.position = Vector3(grounded.x, maxf(grounded.y, pos.y) + 0.04, grounded.z)
	var ccol := CollisionShape3D.new()
	var cbs := BoxShape3D.new()
	cbs.size = Vector3(1.18, 0.68, 0.74)
	ccol.shape = cbs
	ccol.position = Vector3(0.0, 0.34, 0.0)
	root.add_child(ccol)

	var body := MeshInstance3D.new()
	var b_m := BoxMesh.new()
	b_m.size = Vector3(1.12, 0.64, 0.68)
	b_m.material = _make_mat(Color(0.28, 0.18, 0.11), 0.86)
	body.mesh = b_m
	body.position = Vector3(0.0, 0.32, 0.0)
	root.add_child(body)

	var band := MeshInstance3D.new()
	var band_m := BoxMesh.new()
	band_m.size = Vector3(1.16, 0.12, 0.72)
	band_m.material = _make_mat(Color(0.20, 0.21, 0.24), 0.42, 0.75)
	band.mesh = band_m
	band.position = Vector3(0.0, 0.48, 0.0)
	root.add_child(band)

	_chest_glint = MeshInstance3D.new()
	var g_m := SphereMesh.new()
	g_m.radius = 0.14
	g_m.height = 0.28
	g_m.material = _make_mat(Color(1.0, 0.84, 0.30), 0.2, 0.6, Color(1.0, 0.80, 0.24), 1.8)
	_chest_glint.mesh = g_m
	_chest_glint.position = Vector3(0.0, 0.84, 0.0)
	root.add_child(_chest_glint)

	_props_root.add_child(root)


func _build_lockup_cell(pos: Vector3) -> void:
	## Interactive medieval Watch Lockup Cell (barred enclosure + lockable cell door
	## + Stage-1 Dragon barred vent + hanging cell key right outside!).
	var grounded := _sample_ground(pos)
	lockup_cell_pos = grounded
	var root := Node3D.new()
	root.name = "WatchLockupCell3D"
	root.position = grounded
	_props_root.add_child(root)

	var stone_mat := _make_mat(Color(0.32, 0.30, 0.28), 0.92)
	var iron_mat := _make_mat(Color(0.18, 0.19, 0.22), 0.42, 0.78)
	var gold_mat := _make_mat(Color(0.95, 0.78, 0.26), 0.25, 0.85, Color(0.96, 0.76, 0.22), 0.65)

	# 3 stone walls (flush corners, zero overlap -> zero Z-fighting!)
	var wall_defs := [
		{"pos": Vector3(0.0, 1.35, -1.65), "size": Vector3(3.55, 2.7, 0.24)},
		{"pos": Vector3(-1.65, 1.35, 0.06), "size": Vector3(0.24, 2.7, 3.16)},
		{"pos": Vector3(1.65, 1.35, 0.06), "size": Vector3(0.24, 2.7, 3.16)},
	]
	for wd in wall_defs:
		var sb := StaticBody3D.new()
		sb.position = wd["pos"]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = wd["size"]
		col.shape = bs
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = wd["size"]
		bm.material = stone_mat
		mi.mesh = bm
		sb.add_child(mi)
		root.add_child(sb)

	var roof_body := StaticBody3D.new()
	roof_body.name = "LockupRoof"
	roof_body.position = Vector3(0.0, 2.82, 0.0)
	var rcol := CollisionShape3D.new()
	var rbs := BoxShape3D.new()
	rbs.size = Vector3(3.6, 0.22, 3.6)
	rcol.shape = rbs
	roof_body.add_child(rcol)
	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(3.6, 0.22, 3.6)
	rm.material = stone_mat
	roof.mesh = rm
	roof_body.add_child(roof)
	root.add_child(roof_body)

	for sx in [-1.15, 1.15]:
		var jamb := StaticBody3D.new()
		jamb.position = Vector3(sx, 1.35, 1.65)
		var jc := CollisionShape3D.new()
		var jbs := BoxShape3D.new()
		jbs.size = Vector3(0.95, 2.7, 0.22)
		jc.shape = jbs
		jamb.add_child(jc)
		for bx in [-0.30, 0.0, 0.30]:
			var bar := MeshInstance3D.new()
			var bcm := CylinderMesh.new()
			bcm.top_radius = 0.035
			bcm.bottom_radius = 0.035
			bcm.height = 2.65
			bcm.material = iron_mat
			bar.mesh = bcm
			bar.position = Vector3(bx, 0.0, 0.0)
			jamb.add_child(bar)
		root.add_child(jamb)

	lockup_cell_door = PushDoorScript.new()
	lockup_cell_door.position = Vector3(0.0, 0.0, 1.65)
	root.add_child(lockup_cell_door)
	lockup_cell_door.setup("lockup_cell_door", 1.24, 2.28)
	if lockup_cell_door.has_method("set_locked"):
		lockup_cell_door.call("set_locked", true, "iron_lock")
	if lockup_cell_door.has_signal("door_unlocked"):
		lockup_cell_door.door_unlocked.connect(func(_id, method): _on_lockup_door_opened(method))
	if lockup_cell_door.has_signal("door_broken"):
		lockup_cell_door.door_broken.connect(func(_id, cause): _on_lockup_door_opened(cause))
	if bus != null:
		bus.lockable_doors.append(lockup_cell_door)

	lockup_vent_pos = grounded + Vector3(1.15, 0.55, 1.75)
	lockup_key_pos = grounded + Vector3(1.45, 1.32, 2.10)
	lockup_key_node = StaticBody3D.new()
	lockup_key_node.name = "LockupCellKey3D"
	lockup_key_node.position = Vector3(1.45, 1.32, 2.10)
	var kcol := CollisionShape3D.new()
	var kbs := BoxShape3D.new()
	kbs.size = Vector3(0.14, 0.30, 0.08)
	kcol.shape = kbs
	lockup_key_node.add_child(kcol)
	var kmesh := MeshInstance3D.new()
	var kbm := BoxMesh.new()
	kbm.size = Vector3(0.10, 0.28, 0.04)
	kbm.material = gold_mat
	kmesh.mesh = kbm
	lockup_key_node.add_child(kmesh)
	root.add_child(lockup_key_node)

	if bus != null:
		bus.lockup_cell = {
			"cell_pos": grounded,
			"door": lockup_cell_door,
			"key_pos": lockup_key_pos,
			"key_node": lockup_key_node,
			"vent_pos": lockup_vent_pos,
			"evidence_chest_pos": evidence_chest_pos,
			"active_imprisoned": false,
		}


func _on_lockup_door_opened(method: String) -> void:
	if GameState.is_imprisoned:
		GameState.is_imprisoned = false
		if bus != null and not bus.lockup_cell.is_empty():
			bus.lockup_cell["active_imprisoned"] = false
		lockup_escaped.emit(method)


func imprison_player(player_node: Node3D) -> Dictionary:
	## Places player inside the Lockup Cell and confiscates ALL coins & ALL goods into Evidence Chest!
	var conf := confiscate_player_loot()
	player_has_cell_key = false
	GameState.is_imprisoned = true
	GameState.boy_hp = GameState.boy_max_hp
	if lockup_cell_door != null and is_instance_valid(lockup_cell_door):
		if lockup_cell_door.has_method("repair_door"):
			lockup_cell_door.call("repair_door")
		if lockup_cell_door.has_method("set_locked"):
			lockup_cell_door.call("set_locked", true, "iron_lock")
	if lockup_key_node != null and is_instance_valid(lockup_key_node):
		lockup_key_node.visible = true
	if player_node != null and is_instance_valid(player_node) and lockup_cell_pos != Vector3.INF:
		player_node.global_position = lockup_cell_pos + Vector3(0.0, 0.15, -0.25)
		if player_node is CharacterBody3D:
			(player_node as CharacterBody3D).velocity = Vector3.ZERO
	if bus != null and not bus.lockup_cell.is_empty():
		bus.lockup_cell["active_imprisoned"] = true
	lockup_entered.emit(lockup_cell_pos)
	return conf


func grant_lockup_cell_key(method: String = "dragon_stage1") -> bool:
	player_has_cell_key = true
	if lockup_key_node != null and is_instance_valid(lockup_key_node):
		lockup_key_node.visible = false
	if lockup_cell_door != null and is_instance_valid(lockup_cell_door) and lockup_cell_door.has_method("unlock_door"):
		lockup_cell_door.call("unlock_door", method)
	GameState.is_imprisoned = false
	if bus != null and not bus.lockup_cell.is_empty():
		bus.lockup_cell["active_imprisoned"] = false
	SoundManager.play_chime()
	lockup_escaped.emit(method)
	return true


func is_alarm_bell_intact(pos: Vector3) -> bool:
	for b in _alarm_bells:
		if (b["pos"] as Vector3).distance_to(pos) < 3.2:
			return bool(b.get("rope_intact", true))
	return true


func cut_alarm_bell_rope_near(pos: Vector3, radius: float = 2.8) -> bool:
	for w in _ward_bells:
		if not bool(w.get("rope_intact", true)):
			continue
		if (w["pos"] as Vector3).distance_to(pos) <= maxf(radius, 3.4):
			_silence_ward_bell(w)
			return true
	for b in _alarm_bells:
		if not bool(b.get("rope_intact", true)):
			continue
		if (b["pos"] as Vector3).distance_to(pos) <= radius:
			b["rope_intact"] = false
			var rm = b.get("rope_mesh", null)
			if is_instance_valid(rm):
				(rm as Node3D).visible = false
			if bus != null:
				bus.register_repair_job("bell_rope_cut", b["pos"], b)
			alarm_rope_cut.emit(b["pos"])
			return true
	return false


func disable_ward_bell_near(pos: Vector3, radius: float = 7.5) -> bool:
	var any_cut := false
	for w in _ward_bells:
		if not bool(w.get("rope_intact", true)):
			continue
		var w_node := w.get("node", null) as Node3D
		var w_world: Vector3 = w_node.global_position if is_instance_valid(w_node) else (w["pos"] as Vector3)
		if w_world.distance_to(pos) <= radius or (w["pos"] as Vector3).distance_to(pos) <= radius:
			_silence_ward_bell(w)
			any_cut = true
	return any_cut


func _silence_ward_bell(w: Dictionary) -> void:
	w["rope_intact"] = false
	var rm = w.get("rope_mesh", null)
	if is_instance_valid(rm):
		(rm as Node3D).visible = false
	var ring = w.get("ring_mesh", null)
	if is_instance_valid(ring):
		(ring as Node3D).visible = false
	if SoundManager != null and SoundManager.has_method("play_chime"):
		SoundManager.play_chime()
	var wpos: Vector3 = w["pos"]
	alarm_rope_cut.emit(wpos)
	ward_bell_disabled.emit(wpos, str(w.get("label", "Acoustic Ward-Bell")))


func has_active_ward_bell_near(world_pos: Vector3) -> bool:
	for w in _ward_bells:
		if not bool(w.get("rope_intact", true)):
			continue
		var w_node := w.get("node", null) as Node3D
		var w_world: Vector3 = w_node.global_position if is_instance_valid(w_node) else (w["pos"] as Vector3)
		if w_world.distance_to(world_pos) <= float(w.get("radius", 40.0)):
			return true
	return false


func repair_alarm_bell(bell_entry: Dictionary) -> void:
	bell_entry["rope_intact"] = true
	var rm = bell_entry.get("rope_mesh", null)
	if is_instance_valid(rm):
		(rm as Node3D).visible = true


func _refresh_posters_visibility() -> void:
	var show_posters := GameState.city_heat >= HEAT_POSTER_THRESHOLD
	for p in _posters:
		var n := p["node"] as Node3D
		if is_instance_valid(n):
			n.visible = show_posters and not bool(p["torn"])


func _refresh_chest_glint() -> void:
	if is_instance_valid(_chest_glint):
		_chest_glint.visible = (not GameState.confiscated_loot.is_empty()) or _confiscated_coins > 0


func _emit_heat_if_changed() -> void:
	var cur := int(round(GameState.city_heat))
	if cur != _last_emitted_heat:
		_last_emitted_heat = cur
		heat_changed.emit(cur)


func try_tear_nearest_poster(player_pos: Vector3) -> bool:
	if GameState.city_heat < HEAT_POSTER_THRESHOLD:
		return false
	var best_idx := -1
	var best_d := 3.2
	for i in range(_posters.size()):
		if bool(_posters[i]["torn"]):
			continue
		var d := player_pos.distance_to(_posters[i]["pos"])
		if d <= best_d:
			best_d = d
			best_idx = i
	if best_idx < 0:
		return false

	_posters[best_idx]["torn"] = true
	var n := _posters[best_idx]["node"] as Node3D
	if is_instance_valid(n):
		n.visible = false
	GameState.bounty_posters_torn += 1
	GameState.add_city_heat(-18.0)
	SoundManager.play_paper_tear()

	var remaining := 0
	for p in _posters:
		if not bool(p["torn"]):
			remaining += 1
	_refresh_posters_visibility()
	poster_torn.emit(remaining)
	_emit_heat_if_changed()
	return true


func ring_alarm_bell(pos: Vector3, npcs: Array = []) -> int:
	if not is_alarm_bell_intact(pos):
		return 0
	SoundManager.play_distant_bell()
	SoundManager.notify_combat_activity(12.0)
	GameState.add_city_heat(14.0)
	for b in _alarm_bells:
		if (b["pos"] as Vector3).distance_to(pos) < 3.0:
			b["ring_t"] = 3.2

	var pool := npcs if not npcs.is_empty() else _last_npcs_ref
	var alerted := 0
	for npc in pool:
		if not is_instance_valid(npc):
			continue
		var is_auth := false
		if "is_watchman" in npc and bool(npc.get("is_watchman")):
			is_auth = true
		elif "faction" in npc and str(npc.get("faction")) in ["watch", "inquisitor"]:
			is_auth = true
		if not is_auth:
			continue
		var n3d := npc as Node3D
		if n3d != null and n3d.global_position.distance_to(pos) <= ALARM_ALERT_RADIUS:
			if npc.has_method("alert_from_witness"):
				npc.call("alert_from_witness", pos)
				alerted += 1

	_refresh_posters_visibility()
	alarm_rung.emit(pos)
	_emit_heat_if_changed()
	return alerted


func use_cloak_dye_tub() -> bool:
	GameState.city_heat = 0.0
	GameState.cloak_dyed_clean = true
	GameState.player_soot_blood = 0.0
	GameState.active_disguise = ""
	GameState.emit_signal("state_updated")
	SoundManager.play_splash()
	_refresh_posters_visibility()
	_emit_heat_if_changed()
	return true


func confiscate_player_loot() -> Dictionary:
	## Full Lockup Confiscation: Watch seizes ALL carried coins AND ALL goods/items
	## and locks them physically inside the region's Evidence Chest!
	var stolen_coins := maxi(0, GameState.player_coins)
	if stolen_coins > 0:
		GameState.player_coins = 0
		_confiscated_coins += stolen_coins
		GameState.confiscated_coins = _confiscated_coins

	var stolen_items := GameState.inventory.size()
	for item_name in GameState.inventory:
		GameState.confiscated_loot.append(item_name)
	GameState.inventory.clear()
	GameState.emit_signal("state_updated")
	_refresh_chest_glint()
	return {"items": stolen_items, "coins": stolen_coins}


func recover_evidence_chest() -> Dictionary:
	var recovered_items := GameState.confiscated_loot.size()
	for item_name in GameState.confiscated_loot:
		GameState.add_item(item_name)
	GameState.confiscated_loot.clear()

	var recovered_coins := maxi(_confiscated_coins, GameState.confiscated_coins)
	if recovered_coins > 0:
		GameState.player_coins += recovered_coins
		_confiscated_coins = 0
		GameState.confiscated_coins = 0

	GameState.emit_signal("state_updated")
	_refresh_chest_glint()
	if recovered_items > 0 or recovered_coins > 0:
		SoundManager.play_coins()
		evidence_recovered.emit(recovered_items, recovered_coins)
	return {"items": recovered_items, "coins": recovered_coins}


func replenish_stealth_tools() -> void:
	GameState.resonance_chimes = maxi(GameState.resonance_chimes, 3)
	GameState.smoke_pellets = maxi(GameState.smoke_pellets, 3)
	GameState.emit_signal("state_updated")


func drop_resonance_chime(pos: Vector3) -> bool:
	if GameState.resonance_chimes <= 0:
		return false
	GameState.resonance_chimes -= 1
	GameState.emit_signal("state_updated")

	var grounded := _sample_ground(pos)
	var root := Node3D.new()
	root.name = "ResonanceChime3D"
	root.set_meta("zfight_ignore", true)
	root.set_meta("col_audit_exempt", true)
	root.position = grounded + Vector3(0.0, 0.12, 0.0)

	var bell := MeshInstance3D.new()
	var b_m := CylinderMesh.new()
	b_m.top_radius = 0.07
	b_m.bottom_radius = 0.14
	b_m.height = 0.22
	b_m.material = _make_mat(Color(0.92, 0.74, 0.26), 0.25, 0.75, Color(1.0, 0.82, 0.30), 1.6)
	bell.mesh = b_m
	root.add_child(bell)

	var ring := MeshInstance3D.new()
	var r_m := TorusMesh.new()
	r_m.inner_radius = 0.45
	r_m.outer_radius = 0.55
	var r_mat := _make_mat(Color(1.0, 0.85, 0.32, 0.65), 0.2, 0.0, Color(1.0, 0.82, 0.30), 1.4)
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_m.material = r_mat
	ring.mesh = r_m
	ring.position = Vector3(0.0, 0.06, 0.0)
	root.add_child(ring)

	if _fx_root != null:
		_fx_root.add_child(root)
	else:
		add_child(root)

	_chimes.append({
		"node": root,
		"ring": ring,
		"pos": grounded,
		"t": CHIME_DURATION,
		"pulse_cd": 0.0,
	})
	SoundManager.play_chime()
	_lure_guards_to(grounded, _last_npcs_ref)
	return true


func throw_smoke_pellet(pos: Vector3) -> bool:
	if GameState.smoke_pellets <= 0:
		return false
	GameState.smoke_pellets -= 1
	GameState.add_city_heat(-10.0)
	GameState.emit_signal("state_updated")

	var grounded := _sample_ground(pos)
	var root := Node3D.new()
	root.name = "SmokeCloud3D"
	root.set_meta("zfight_ignore", true)
	root.set_meta("col_audit_exempt", true)
	root.set_meta("zfight_ignore", true)
	root.set_meta("col_audit_exempt", true)
	root.position = grounded + Vector3(0.0, 0.4, 0.0)

	var particles := CPUParticles3D.new()
	particles.amount = 28
	particles.lifetime = 2.4
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 2.2
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 65.0
	particles.initial_velocity_min = 0.4
	particles.initial_velocity_max = 1.2
	particles.gravity = Vector3(0.0, 0.15, 0.0)
	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.65
	p_mesh.height = 1.3
	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_color = Color(0.16, 0.17, 0.20, 0.58)
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mesh.material = p_mat
	particles.mesh = p_mesh
	root.add_child(particles)

	var puffs: Array = []
	var offsets := [
		Vector3(0.0, 0.9, 0.0),
		Vector3(1.8, 0.7, 1.2),
		Vector3(-1.7, 0.8, 1.1),
		Vector3(1.4, 0.7, -1.6),
		Vector3(-1.5, 0.8, -1.4),
	]
	for off in offsets:
		var puff := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 1.85
		s.height = 3.2
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.14, 0.15, 0.18, 0.52)
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.roughness = 1.0
		s.material = sm
		puff.mesh = s
		puff.position = off
		puff.scale = Vector3(0.35, 0.35, 0.35)
		root.add_child(puff)
		puffs.append(puff)

	if _fx_root != null:
		_fx_root.add_child(root)
	else:
		add_child(root)

	_smoke_clouds.append({
		"node": root,
		"puffs": puffs,
		"pos": grounded,
		"t": SMOKE_DURATION,
		"radius": SMOKE_RADIUS,
	})
	SoundManager.play_smoke_pellet()
	_emit_heat_if_changed()
	return true


func is_in_smoke(check_pos: Vector3) -> bool:
	for sc in _smoke_clouds:
		var c_pos: Vector3 = sc["pos"]
		var flat_d := Vector2(check_pos.x - c_pos.x, check_pos.z - c_pos.z).length()
		if flat_d <= float(sc["radius"]):
			return true
	return false


func report_witnessed_crime(pos: Vector3, kind: String, severity: float, witness_name: String = "") -> void:
	var base := 18.0
	if kind in ["keg_blast", "dragon_fire", "assault"]:
		base = 24.0
	elif kind in ["theft", "trespass"]:
		base = 15.0
	var gain := clampf(severity * base, 5.0, 32.0)
	GameState.add_city_heat(gain)
	if SoundManager != null and gain >= 14.0:
		SoundManager.play_guard_alert()
	if SoundManager != null:
		if kind in ["assault", "keg_blast", "dragon_fire"] or GameState.city_heat >= 50.0:
			SoundManager.notify_combat_activity(9.5)
		else:
			SoundManager.notify_stealth_tension(6.0)
	if not witness_name.is_empty():
		GameState.add_npc_grudge(witness_name, clampf(severity * 22.0, 8.0, 35.0))

	# Re-pin torn wanted posters if heat escalates significantly
	if GameState.city_heat >= 35.0:
		var any_active := false
		for p in _posters:
			if not bool(p["torn"]):
				any_active = true
				break
		if not any_active:
			for p in _posters:
				p["torn"] = false

	_refresh_posters_visibility()
	_emit_heat_if_changed()


func bribe_bailiff() -> Dictionary:
	if GameState.player_coins < BAILIFF_BRIBE_COST:
		return {
			"ok": false,
			"msg": "Need %d coins to square things with the Bailiff." % BAILIFF_BRIBE_COST,
		}
	GameState.player_coins -= BAILIFF_BRIBE_COST
	GameState.city_heat = 0.0
	GameState.npc_grudges.clear()
	GameState.emit_signal("state_updated")
	SoundManager.play_coins()
	_refresh_posters_visibility()
	_emit_heat_if_changed()
	return {
		"ok": true,
		"msg": "The Bailiff pockets %d coins and burns the writ." % BAILIFF_BRIBE_COST,
	}


func _lure_guards_to(pos: Vector3, npcs: Array) -> void:
	for npc in npcs:
		if not is_instance_valid(npc):
			continue
		var n3d := npc as Node3D
		if n3d == null or n3d.global_position.distance_to(pos) > CHIME_LURE_RADIUS:
			continue
		var is_auth := false
		if "is_watchman" in npc and bool(npc.get("is_watchman")):
			is_auth = true
		elif "faction" in npc and str(npc.get("faction")) in ["watch", "inquisitor"]:
			is_auth = true
		if is_auth and npc.has_method("lure_to_position"):
			npc.call("lure_to_position", pos, "chime")


func step_crime(delta: float, npcs: Array, dragon_ref = null) -> void:
	_last_npcs_ref = npcs

	# Step active chimes
	for i in range(_chimes.size() - 1, -1, -1):
		var ch: Dictionary = _chimes[i]
		ch["t"] = float(ch["t"]) - delta
		ch["pulse_cd"] = float(ch["pulse_cd"]) - delta
		var ring := ch["ring"] as MeshInstance3D
		if is_instance_valid(ring):
			var phase := fmod((CHIME_DURATION - float(ch["t"])) * 2.4, 1.0)
			var sc := 0.8 + phase * 3.8
			ring.scale = Vector3(sc, 1.0, sc)
		if float(ch["pulse_cd"]) <= 0.0:
			ch["pulse_cd"] = 1.6
			_lure_guards_to(ch["pos"], npcs)
		if float(ch["t"]) <= 0.0:
			var node := ch["node"] as Node3D
			if is_instance_valid(node):
				node.queue_free()
			_chimes.remove_at(i)

	# Step active smoke clouds
	for i in range(_smoke_clouds.size() - 1, -1, -1):
		var sc: Dictionary = _smoke_clouds[i]
		sc["t"] = float(sc["t"]) - delta
		var t_rem := float(sc["t"])
		var grow := clampf((SMOKE_DURATION - t_rem) * 1.4, 0.35, 1.35)
		var fade := clampf(t_rem / 2.0, 0.0, 1.0)
		for puff in sc["puffs"]:
			var pm := puff as MeshInstance3D
			if is_instance_valid(pm):
				pm.scale = Vector3(grow, grow * 0.88, grow)
				var s_mesh := pm.mesh as SphereMesh
				if s_mesh != null and s_mesh.material is StandardMaterial3D:
					var mat := s_mesh.material as StandardMaterial3D
					mat.albedo_color.a = 0.52 * fade
		if t_rem <= 0.0:
			var node := sc["node"] as Node3D
			if is_instance_valid(node):
				node.queue_free()
			_smoke_clouds.remove_at(i)

	# Animate ringing bells
	for b in _alarm_bells:
		var rt := float(b["ring_t"])
		if rt > 0.0:
			rt = maxf(0.0, rt - delta)
			b["ring_t"] = rt
			var pivot := b["bell_pivot"] as Node3D
			if is_instance_valid(pivot):
				pivot.rotation.z = sin(rt * 18.0) * 0.38 * clampf(rt, 0.0, 1.0)

	# Wave A2: Step Gravensteen Acoustic Ward-Bells (pulsing bronze harmonics + dragon flight disruption!)
	for w in _ward_bells:
		w["warn_cd"] = maxf(0.0, float(w.get("warn_cd", 0.0)) - delta)
		if not bool(w.get("rope_intact", true)):
			continue
		w["pulse_t"] = float(w.get("pulse_t", 0.0)) + delta
		var pt := float(w["pulse_t"])
		var wpivot := w.get("bell_pivot", null) as Node3D
		if is_instance_valid(wpivot):
			wpivot.rotation.z = sin(pt * 4.2) * 0.14
		var wring := w.get("ring_mesh", null) as MeshInstance3D
		if is_instance_valid(wring):
			var cyc := fmod(pt * 0.72, 1.0)
			var sc := 0.85 + cyc * 4.2
			wring.scale = Vector3(sc, 1.0, sc)
			var tmesh := wring.mesh as TorusMesh
			if tmesh != null and tmesh.material is StandardMaterial3D:
				(tmesh.material as StandardMaterial3D).albedo_color.a = (1.0 - cyc) * 0.44
		if dragon_ref != null and is_instance_valid(dragon_ref) and dragon_ref is Node3D:
			var wnode := w.get("node", null) as Node3D
			var bell_world: Vector3 = wnode.global_position if is_instance_valid(wnode) else (w["pos"] as Vector3)
			var d_node := dragon_ref as Node3D
			var flat_d := Vector2(d_node.global_position.x - bell_world.x, d_node.global_position.z - bell_world.z).length()
			if flat_d <= float(w.get("radius", 40.0)):
				var is_flying := bool(dragon_ref.call("is_airborne")) if dragon_ref.has_method("is_airborne") else false
				var d_stage := int(dragon_ref.get("stage")) if "stage" in dragon_ref else 1
				if d_stage >= 2 and dragon_ref.has_method("apply_ward_bell_disruption"):
					dragon_ref.call("apply_ward_bell_disruption", bell_world, delta)
					if is_flying and float(w["warn_cd"]) <= 0.0:
						w["warn_cd"] = 6.5
						if SoundManager != null and SoundManager.has_method("play_distant_bell"):
							SoundManager.play_distant_bell()
						ward_bell_disrupted_dragon.emit(bell_world, str(w.get("label", "Acoustic Ward-Bell")))

	# Gentle passive heat decay when no authority is actively pursuing
	var active_pursuit := false
	for npc in npcs:
		if is_instance_valid(npc) and "state" in npc:
			if int(npc.get("state")) == Village3DNpcAI.State.PURSUE:
				active_pursuit = true
				break
	if not active_pursuit and GameState.city_heat > 0.0:
		GameState.add_city_heat(-0.85 * delta)
		_refresh_posters_visibility()
		_emit_heat_if_changed()
