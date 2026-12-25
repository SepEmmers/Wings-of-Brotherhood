class_name TitheCaper3D
extends Node3D

## First Multi-Approach Full-3D Open-World Caper:
## "The Tithe-Cart & Copper Still Heist"
## Placed at the South Canal Lock / Quay approach (16.0, 62.0).
## Steal the gleaming Copper Moonshine Still by ANY method (stealth, rope, powder keg blast,
## or Stage 3-4 Dragon claw-airlift) and bring it to the West Farmstead delivery circle!

signal caper_completed

var world_builder = null
var farm_hoard = null
var copper_still_body: RigidBody3D = null
var tithe_coffer: Node3D = null
var completed: bool = false
var _camp_pos: Vector3 = Vector3(28.5, 0.0, 62.0)


func setup(wb, p_farm_hoard) -> void:
	name = "TitheCaper3D"
	world_builder = wb
	farm_hoard = p_farm_hoard
	var gy: float = world_builder.sample_ground_y(28.5, 62.0) if world_builder != null else 0.0
	_camp_pos = Vector3(28.5, gy, 62.0)
	_build_camp()


func _build_camp() -> void:
	var oak_mat := StandardMaterial3D.new()
	oak_mat.albedo_color = Color(0.32, 0.21, 0.12)
	oak_mat.roughness = 0.85

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.18, 0.19, 0.21)
	iron_mat.metallic = 0.82
	iron_mat.roughness = 0.44

	var copper_mat := StandardMaterial3D.new()
	copper_mat.albedo_color = Color(0.86, 0.48, 0.22)
	copper_mat.metallic = 0.88
	copper_mat.roughness = 0.26

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.96, 0.78, 0.22)
	gold_mat.metallic = 0.90
	gold_mat.roughness = 0.25

	# Timber Tithe-Wagon body (static cover + landmark)
	var wagon := StaticBody3D.new()
	wagon.name = "TitheWagon"
	add_child(wagon)
	wagon.global_position = _camp_pos

	var wbox := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(3.6, 1.35, 2.0)
	wbox.mesh = wm
	wbox.material_override = oak_mat
	wbox.position = Vector3(0.0, 1.15, 0.0)
	wagon.add_child(wbox)

	var wcol := CollisionShape3D.new()
	var wshape := BoxShape3D.new()
	wshape.size = Vector3(3.6, 1.4, 2.0)
	wcol.shape = wshape
	wcol.position = Vector3(0.0, 1.15, 0.0)
	wagon.add_child(wcol)

	for wx in [-1.25, 1.25]:
		for wz in [-1.06, 1.06]:
			var wh := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.56
			cm.bottom_radius = 0.56
			cm.height = 0.14
			cm.radial_segments = 12
			wh.mesh = cm
			wh.material_override = iron_mat
			wh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			wh.position = Vector3(wx, 0.56, wz)
			wagon.add_child(wh)

	# Carryable / Airliftable Copper Moonshine Still (RigidBody3D objective!)
	copper_still_body = RigidBody3D.new()
	copper_still_body.name = "CopperMoonshineStill_Objective"
	copper_still_body.mass = 2.4
	add_child(copper_still_body)
	copper_still_body.global_position = _camp_pos + Vector3(2.8, 0.85, 0.8)

	var scol := CollisionShape3D.new()
	var scyl := CylinderShape3D.new()
	scyl.radius = 0.56
	scyl.height = 1.45
	scol.shape = scyl
	copper_still_body.add_child(scol)

	var boiler := MeshInstance3D.new()
	var bsph := SphereMesh.new()
	bsph.radius = 0.56
	bsph.height = 1.08
	boiler.mesh = bsph
	boiler.material_override = copper_mat
	copper_still_body.add_child(boiler)

	var coil := MeshInstance3D.new()
	var ccm := CylinderMesh.new()
	ccm.top_radius = 0.14
	ccm.bottom_radius = 0.22
	ccm.height = 0.72
	coil.mesh = ccm
	coil.material_override = copper_mat
	coil.position = Vector3(0.0, 0.68, 0.0)
	copper_still_body.add_child(coil)

	if world_builder != null and "physics_props" in world_builder:
		world_builder.physics_props.append(copper_still_body)

	# Sealed Tax Coffer (high-value shiny loot, solid StaticBody3D)
	var coffer_body := StaticBody3D.new()
	coffer_body.name = "SealedTaxCoffer"
	add_child(coffer_body)
	coffer_body.global_position = _camp_pos + Vector3(-2.6, 0.34, 0.9)
	var ccol := CollisionShape3D.new()
	var cshape := BoxShape3D.new()
	cshape.size = Vector3(0.95, 0.58, 0.62)
	ccol.shape = cshape
	coffer_body.add_child(ccol)
	var cmesh := MeshInstance3D.new()
	var cof := BoxMesh.new()
	cof.size = Vector3(0.95, 0.58, 0.62)
	cmesh.mesh = cof
	cmesh.material_override = gold_mat
	coffer_body.add_child(cmesh)
	tithe_coffer = coffer_body

	# 2 Explosive Powder Kegs & 2 Stackable Oak Crates flanking the Tithe-Wagon
	var keg_mat := StandardMaterial3D.new()
	keg_mat.albedo_color = Color(0.56, 0.16, 0.14)
	keg_mat.roughness = 0.72
	for ki in range(2):
		var keg := RigidBody3D.new()
		keg.name = "TithePowderKeg_%d" % ki
		keg.mass = 1.6
		add_child(keg)
		keg.global_position = _camp_pos + Vector3(-1.4 + float(ki) * 4.8, 0.55, -1.8)
		var kcol := CollisionShape3D.new()
		var kcyl := CylinderShape3D.new()
		kcyl.radius = 0.36
		kcyl.height = 0.88
		kcol.shape = kcyl
		keg.add_child(kcol)
		var kmi := MeshInstance3D.new()
		var km := CylinderMesh.new()
		km.top_radius = 0.34
		km.bottom_radius = 0.34
		km.height = 0.86
		km.radial_segments = 10
		kmi.mesh = km
		kmi.material_override = keg_mat
		keg.add_child(kmi)
		if world_builder != null and "physics_props" in world_builder:
			world_builder.physics_props.append(keg)

	for ci in range(2):
		var crate := RigidBody3D.new()
		crate.name = "TitheCrate_%d" % ci
		crate.mass = 1.4
		add_child(crate)
		crate.global_position = _camp_pos + Vector3(1.8 + float(ci) * 1.1, 0.5, -1.9)
		var crcol := CollisionShape3D.new()
		var crbox := BoxShape3D.new()
		crbox.size = Vector3(0.78, 0.78, 0.78)
		crcol.shape = crbox
		crate.add_child(crcol)
		var crmi := MeshInstance3D.new()
		var crm := BoxMesh.new()
		crm.size = Vector3(0.78, 0.78, 0.78)
		crmi.mesh = crm
		crmi.material_override = oak_mat
		crate.add_child(crmi)
		if world_builder != null and "physics_props" in world_builder:
			world_builder.physics_props.append(crate)


func complete_caper() -> void:
	if completed:
		return
	completed = true
	if copper_still_body != null and is_instance_valid(copper_still_body):
		copper_still_body.visible = false
	if farm_hoard != null and farm_hoard.has_method("install_copper_still"):
		farm_hoard.install_copper_still()
	GameState.dragon_hoard_value += 140
	GameState.add_item("Church Copper Boiler Still")
	if SoundManager != null and SoundManager.has_method("play_stinger"):
		SoundManager.play_stinger("caper_complete")
	caper_completed.emit()


func step_caper(_delta: float, player, dragon) -> void:
	if completed or farm_hoard == null:
		return
	var pad_pos: Vector3 = farm_hoard.get_delivery_pad_world_pos()
	if copper_still_body != null and is_instance_valid(copper_still_body):
		if copper_still_body.global_position.distance_to(pad_pos) <= 3.6:
			complete_caper()
	# Also allow auto-claim of tax coffer on proximity
	if tithe_coffer != null and tithe_coffer.visible and player != null and is_instance_valid(player):
		if player.global_position.distance_to(tithe_coffer.global_position) <= 2.0:
			tithe_coffer.visible = false
			GameState.dragon_hoard_value += 95
			GameState.add_item("Inquisitor's Sealed Tax Coffer")
			if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
				SoundManager.play_sfx_3d("sfx_coins", tithe_coffer.global_position, self, -2.0, 18.0)


func get_anna_letter_text() -> String:
	var bname := GameState.player_name
	return (
		"%s,\n\n" % bname
		+ "Three couriers report a black-and-gold wyrm vanished south of Louvain "
		+ "carrying an entire brass monastery boiler over the reeds.\n\n"
		+ "Stop stealing church plumbing. The Inquisition moves on Namur at dusk.\n\n"
		+ "— Captain Anna"
	)


func run_smoke_check() -> Dictionary:
	complete_caper()
	return {"ok": completed and GameState.dragon_hoard_value >= 140, "completed": completed}
