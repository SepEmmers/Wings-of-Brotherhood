class_name FarmAndHoard3D
extends Node3D

## West Farmstead 3D Crop Beds & Growing Physical 3D Dragon Shiny Hoard Mound.
##   - 4 raised tilled soil beds at West Farmstead (-98, 16) with plant/grow/harvest loop
##   - Growing 3D Shiny Hoard Mound in Boy's Cottage alcove (spawns visible gold coins,
##     chalices, candlesticks & helmets as GameState.dragon_hoard_value grows!)
##   - Unlocks Dragon Max Potential Stage 3 (>= 120) and Stage 4 (>= 260)

signal hoard_upgraded(value: int, max_stage: int)
signal crop_harvested(crop_name: String, coins: int)

const CROP_DEFS := [
	{"name": "Turnips", "col": Color(0.68, 0.42, 0.62), "coins": 18, "offset": Vector2(-88.0, 22.0)},
	{"name": "Barley", "col": Color(0.84, 0.72, 0.30), "coins": 22, "offset": Vector2(-84.5, 22.0)},
	{"name": "Hops", "col": Color(0.32, 0.56, 0.24), "coins": 26, "offset": Vector2(-88.0, 25.5)},
	{"name": "Fen-Herbs", "col": Color(0.28, 0.64, 0.48), "coins": 32, "offset": Vector2(-84.5, 25.5)},
]

var world_builder = null
var interior_mgr = null
var crop_beds: Array[Dictionary] = []
var _hoard_root: Node3D = null
var _hoard_items: Array[Node3D] = []
var _still_installed_node: Node3D = null
var _last_hoard_val: int = -1
var _delivery_pad_pos: Vector3 = Vector3.ZERO


func setup(wb, p_interior_mgr = null) -> void:
	name = "FarmAndHoard3D"
	world_builder = wb
	interior_mgr = p_interior_mgr
	_build_crop_beds()
	_build_delivery_pad()
	_build_hoard_mound()
	_refresh_hoard_visuals()


func _build_crop_beds() -> void:
	var timber_mat := StandardMaterial3D.new()
	timber_mat.albedo_color = Color(0.28, 0.19, 0.11)
	timber_mat.roughness = 0.88

	var soil_mat := StandardMaterial3D.new()
	soil_mat.albedo_color = Color(0.22, 0.15, 0.09)
	soil_mat.roughness = 0.96

	for def in CROP_DEFS:
		var p2: Vector2 = def["offset"]
		var gy: float = world_builder.sample_ground_y(p2.x, p2.y) if world_builder != null else 0.0
		var bed := Node3D.new()
		bed.name = "CropBed_%s" % str(def["name"])
		add_child(bed)
		bed.global_position = Vector3(p2.x, gy, p2.y)

		# Raised timber frame + tilled soil box (solid StaticBody3D collider)
		var bed_body := StaticBody3D.new()
		bed_body.name = "CropBedBody_%s" % str(def["name"])
		bed.add_child(bed_body)

		var bed_col := CollisionShape3D.new()
		var bed_shape := BoxShape3D.new()
		bed_shape.size = Vector3(2.8, 0.34, 2.2)
		bed_col.shape = bed_shape
		bed_col.position = Vector3(0.0, 0.08, 0.0)
		bed_body.add_child(bed_col)

		var frame := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(2.8, 0.34, 2.2)
		frame.mesh = fbox
		frame.material_override = timber_mat
		frame.position = Vector3(0.0, 0.08, 0.0)
		bed_body.add_child(frame)

		var soil := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(2.5, 0.28, 1.9)
		soil.mesh = sbox
		soil.material_override = soil_mat
		soil.position = Vector3(0.0, 0.14, 0.0)
		bed_body.add_child(soil)

		# 6 growing crop sprouts (non-blocking vegetation)
		var crop_mat := StandardMaterial3D.new()
		crop_mat.albedo_color = def["col"]
		crop_mat.roughness = 0.72
		var sprouts: Array[MeshInstance3D] = []
		for r in range(2):
			for c in range(3):
				var sp := MeshInstance3D.new()
				sp.name = "CropSprout_%s_%d_%d" % [str(def["name"]), r, c]
				var sm := SphereMesh.new()
				sm.radius = 0.24
				sm.height = 0.34
				sm.radial_segments = 8
				sm.rings = 5
				sp.mesh = sm
				sp.material_override = crop_mat
				sp.position = Vector3(-0.75 + c * 0.75, 0.36, -0.45 + r * 0.90)
				bed.add_child(sp)
				sprouts.append(sp)

		crop_beds.append({
			"name": str(def["name"]),
			"coins": int(def["coins"]),
			"node": bed,
			"sprouts": sprouts,
			"growth": 0.65,
		})


func _build_delivery_pad() -> void:
	var px := -82.0
	var pz := 20.5
	var py: float = world_builder.sample_ground_y(px, pz) if world_builder != null else 0.0
	_delivery_pad_pos = Vector3(px, py + 0.08, pz)

	var pad_body := StaticBody3D.new()
	pad_body.name = "CopperStillDeliveryPad"
	add_child(pad_body)
	pad_body.global_position = _delivery_pad_pos

	var pcol := CollisionShape3D.new()
	var pcyl := CylinderShape3D.new()
	pcyl.radius = 2.8
	pcyl.height = 0.14
	pcol.shape = pcyl
	pad_body.add_child(pcol)

	var ring := MeshInstance3D.new()
	ring.name = "CopperStillDeliveryPadMesh"
	var cm := CylinderMesh.new()
	cm.top_radius = 2.6
	cm.bottom_radius = 2.8
	cm.height = 0.14
	cm.radial_segments = 20
	ring.mesh = cm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.42, 0.36, 0.26)
	rmat.roughness = 0.90
	ring.material_override = rmat
	pad_body.add_child(ring)


func get_delivery_pad_world_pos() -> Vector3:
	return _delivery_pad_pos


func install_copper_still() -> void:
	if _still_installed_node != null:
		return
	var copper_mat := StandardMaterial3D.new()
	copper_mat.albedo_color = Color(0.84, 0.46, 0.22)
	copper_mat.metallic = 0.88
	copper_mat.roughness = 0.28

	var sbody := StaticBody3D.new()
	sbody.name = "InstalledCopperStill"
	add_child(sbody)
	sbody.global_position = _delivery_pad_pos + Vector3(0.0, 0.08, 0.0)
	_still_installed_node = sbody

	var scol := CollisionShape3D.new()
	var scyl := CylinderShape3D.new()
	scyl.radius = 0.72
	scyl.height = 1.85
	scol.shape = scyl
	scol.position = Vector3(0.0, 0.92, 0.0)
	sbody.add_child(scol)

	var body := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.72
	sph.height = 1.38
	body.mesh = sph
	body.material_override = copper_mat
	body.position = Vector3(0.0, 0.72, 0.0)
	_still_installed_node.add_child(body)

	var neck := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16
	cm.bottom_radius = 0.26
	cm.height = 1.15
	neck.mesh = cm
	neck.material_override = copper_mat
	neck.position = Vector3(0.0, 1.55, 0.0)
	_still_installed_node.add_child(neck)

	var steam := CPUParticles3D.new()
	steam.amount = 14
	steam.lifetime = 1.1
	steam.direction = Vector3.UP
	steam.initial_velocity_min = 0.7
	steam.initial_velocity_max = 1.3
	steam.gravity = Vector3(0.0, 0.5, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 0.14)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.92, 0.90, 0.86, 0.65)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = sm
	steam.mesh = bm
	steam.position = Vector3(0.0, 2.25, 0.0)
	_still_installed_node.add_child(steam)


func _build_hoard_mound() -> void:
	_hoard_root = Node3D.new()
	_hoard_root.name = "DragonHoardMound"
	add_child(_hoard_root)
	var anchor := Vector3(26.2, 0.62, -16.8)
	if interior_mgr != null and interior_mgr.has_method("get_cottage_hoard_world_pos"):
		var cpos: Vector3 = interior_mgr.get_cottage_hoard_world_pos()
		if cpos != Vector3.ZERO:
			anchor = cpos
	_hoard_root.global_position = anchor

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.96, 0.76, 0.18)
	gold_mat.metallic = 0.92
	gold_mat.roughness = 0.24

	var silver_mat := StandardMaterial3D.new()
	silver_mat.albedo_color = Color(0.84, 0.87, 0.92)
	silver_mat.metallic = 0.88
	silver_mat.roughness = 0.26

	for i in range(18):
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.10 + float(i % 3) * 0.04
		cm.bottom_radius = 0.12 + float(i % 3) * 0.04
		cm.height = 0.10 + float(i % 4) * 0.06
		cm.radial_segments = 8
		mi.mesh = cm
		mi.material_override = gold_mat if i % 3 != 0 else silver_mat
		var ang := float(i) * 1.15
		var rad := 0.14 + float(i) * 0.032
		mi.position = Vector3(cos(ang) * rad, 0.06 + float(i % 3) * 0.05, sin(ang) * rad)
		mi.visible = false
		_hoard_root.add_child(mi)
		_hoard_items.append(mi)


func _refresh_hoard_visuals() -> void:
	var val: int = GameState.dragon_hoard_value
	if val == _last_hoard_val:
		return
	_last_hoard_val = val
	var visible_count := clampi(int(val / 25) + 2, 0, _hoard_items.size())
	for i in range(_hoard_items.size()):
		_hoard_items[i].visible = (i < visible_count)

	var prev_max: int = GameState.dragon_max_stage
	if val >= 260:
		GameState.dragon_max_stage = 4
	elif val >= 120:
		GameState.dragon_max_stage = maxi(GameState.dragon_max_stage, 3)
	if GameState.dragon_max_stage > prev_max:
		hoard_upgraded.emit(val, GameState.dragon_max_stage)
		if SoundManager != null and SoundManager.has_method("play_stinger"):
			SoundManager.play_stinger("dragon_bond")


func step_farm(delta: float, player, _dragon) -> void:
	_refresh_hoard_visuals()
	var has_p := (player != null and is_instance_valid(player))
	for bed in crop_beds:
		var g: float = minf(1.0, float(bed["growth"]) + delta * 0.045)
		bed["growth"] = g
		var sc := 0.25 + g * 0.85
		for sp in bed["sprouts"]:
			sp.scale = Vector3(sc, sc, sc)
		if g >= 0.99 and has_p:
			var bn: Node3D = bed["node"]
			if player.global_position.distance_to(bn.global_position) <= 2.4:
				bed["growth"] = 0.08
				GameState.dragon_hoard_value += int(bed["coins"])
				crop_harvested.emit(str(bed["name"]), int(bed["coins"]))
				if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
					SoundManager.play_sfx_3d("sfx_harvest", bn.global_position, self, -4.5, 16.0)


func run_smoke_check() -> Dictionary:
	var prev_val := GameState.dragon_hoard_value
	GameState.dragon_hoard_value = 280
	_refresh_hoard_visuals()
	var unlocked_4 := (GameState.dragon_max_stage >= 4)
	GameState.dragon_hoard_value = prev_val
	_last_hoard_val = -1
	_refresh_hoard_visuals()
	return {"ok": crop_beds.size() == 4 and unlocked_4, "crops": crop_beds.size(), "hoard_value": GameState.dragon_hoard_value}
