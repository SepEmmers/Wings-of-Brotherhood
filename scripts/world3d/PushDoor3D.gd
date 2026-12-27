class_name PushDoor3D
extends Node3D

## GTA-style walk-through hinged oak physics door.
## Approaching CharacterBody3D actors (Player or NPCs) automatically swing the door leaf
## open AWAY from their walking direction with zero snagging and zero prompt required.
## Plays spatial oak door SFX, self-closes smoothly with spring-damping, and reacts to blasts.

@export var door_id: String = "door"
@export var door_width: float = 1.24
@export var door_height: float = 2.24
@export var door_thick: float = 0.075
@export var max_swing_deg: float = 104.0
@export var auto_close_delay: float = 1.6

signal door_unlocked(door_id: String, method: String)
signal door_broken(door_id: String, cause: String)

var is_locked: bool = false
var lock_kind: String = "wood_bolt" # "wood_bolt" | "iron_lock"
var hp: float = 100.0
var max_hp: float = 100.0
var is_broken: bool = false
var bus_ref = null
var vent_pos: Vector3 = Vector3.INF

var _hinge_pivot: Node3D = null
var _trigger_area: Area3D = null
var _lock_blocker: StaticBody3D = null
var _lock_blocker_col: CollisionShape3D = null
var _lock_mesh: MeshInstance3D = null
var _angle: float = 0.0
var _ang_vel: float = 0.0
var _target_angle: float = 0.0
var _close_timer: float = 0.0
var _sfx_cooldown: float = 0.0
var _actors_inside: Array[Node3D] = []
var _last_swing_sign: float = 0.0


func setup(p_id: String, p_width: float = 1.24, p_height: float = 2.24) -> void:
	door_id = p_id
	door_width = p_width
	door_height = p_height
	name = "PushDoor_%s" % p_id
	_build_door()


func _ready() -> void:
	if _hinge_pivot == null:
		_build_door()


func _build_door() -> void:
	if _hinge_pivot != null:
		return
	# Hinge placed at left jamb (local X = -door_width * 0.5)
	_hinge_pivot = Node3D.new()
	_hinge_pivot.name = "HingePivot"
	_hinge_pivot.position = Vector3(-door_width * 0.5, 0.0, 0.0)
	add_child(_hinge_pivot)

	var oak_mat := StandardMaterial3D.new()
	oak_mat.albedo_color = Color(0.32, 0.20, 0.11)
	oak_mat.roughness = 0.78

	var dark_oak_mat := StandardMaterial3D.new()
	dark_oak_mat.albedo_color = Color(0.19, 0.12, 0.07)
	dark_oak_mat.roughness = 0.84

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.16, 0.17, 0.19)
	iron_mat.metallic = 0.82
	iron_mat.roughness = 0.42

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.76, 0.58, 0.22)
	brass_mat.metallic = 0.88
	brass_mat.roughness = 0.30

	# Main planked oak leaf
	var leaf_w := door_width - 0.05
	var leaf_h := door_height - 0.06
	var leaf_mi := MeshInstance3D.new()
	var leaf_box := BoxMesh.new()
	leaf_box.size = Vector3(leaf_w, leaf_h, door_thick)
	leaf_mi.mesh = leaf_box
	leaf_mi.material_override = oak_mat
	leaf_mi.position = Vector3(door_width * 0.5, leaf_h * 0.5 + 0.03, 0.0)
	_hinge_pivot.add_child(leaf_mi)

	# 3 horizontal dark-oak ledgers (proud on both sides -> zero Z-fighting)
	for fz in [0.18, 0.50, 0.82]:
		var ledge := MeshInstance3D.new()
		var lbox := BoxMesh.new()
		lbox.size = Vector3(leaf_w - 0.06, 0.10, door_thick + 0.036)
		ledge.mesh = lbox
		ledge.material_override = dark_oak_mat
		ledge.position = Vector3(door_width * 0.5, 0.03 + leaf_h * fz, 0.0)
		_hinge_pivot.add_child(ledge)

	# 2 forged-iron strap hinges
	for fz in [0.22, 0.76]:
		var strap := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(leaf_w * 0.46, 0.052, door_thick + 0.052)
		strap.mesh = sbox
		strap.material_override = iron_mat
		strap.position = Vector3(leaf_w * 0.25, 0.03 + leaf_h * fz, 0.0)
		_hinge_pivot.add_child(strap)

	# Brass ring handles on both faces
	for sz in [-1.0, 1.0]:
		var ring := MeshInstance3D.new()
		var rsph := SphereMesh.new()
		rsph.radius = 0.042
		rsph.height = 0.084
		ring.mesh = rsph
		ring.material_override = brass_mat
		ring.position = Vector3(leaf_w * 0.84, 1.04, sz * (door_thick * 0.5 + 0.045))
		_hinge_pivot.add_child(ring)

	# Dual-sided GTA walk-through trigger (zero physical snag!)
	_trigger_area = Area3D.new()
	_trigger_area.name = "PushTrigger"
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 1
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(door_width + 0.45, door_height + 0.2, 1.85)
	col.shape = box
	col.position = Vector3(0.0, door_height * 0.5, 0.0)
	_trigger_area.add_child(col)
	add_child(_trigger_area)
	_trigger_area.body_entered.connect(_on_body_entered)
	_trigger_area.body_exited.connect(_on_body_exited)

	# Solid blocker active ONLY while locked and intact
	_lock_blocker = StaticBody3D.new()
	_lock_blocker.name = "LockedDoorBlocker"
	_lock_blocker_col = CollisionShape3D.new()
	var lb := BoxShape3D.new()
	lb.size = Vector3(door_width, door_height, 0.24)
	_lock_blocker_col.shape = lb
	_lock_blocker_col.position = Vector3(0.0, door_height * 0.5, 0.0)
	_lock_blocker_col.disabled = true
	_lock_blocker.add_child(_lock_blocker_col)
	add_child(_lock_blocker)

	# Visual forged-iron padlock badge on locked doors
	_lock_mesh = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.16, 0.22, door_thick + 0.10)
	lm.material = iron_mat
	_lock_mesh.mesh = lm
	_lock_mesh.position = Vector3(leaf_w * 0.84, 0.94, 0.0)
	_lock_mesh.visible = false
	_hinge_pivot.add_child(_lock_mesh)
	_sync_lock_state()


func set_locked(locked: bool, p_lock_kind: String = "wood_bolt", p_bus = null, p_vent_pos: Vector3 = Vector3.INF) -> void:
	is_locked = locked
	lock_kind = p_lock_kind
	if p_bus != null:
		bus_ref = p_bus
	if p_vent_pos != Vector3.INF:
		vent_pos = p_vent_pos
	_sync_lock_state()


func _sync_lock_state() -> void:
	var blocked := is_locked and not is_broken
	if _lock_blocker_col != null:
		_lock_blocker_col.disabled = not blocked
	if _lock_mesh != null:
		_lock_mesh.visible = blocked
	if _hinge_pivot != null:
		_hinge_pivot.visible = not is_broken


func unlock_door(method: String = "key") -> bool:
	if not is_locked and not is_broken:
		return false
	is_locked = false
	_sync_lock_state()
	_target_angle = deg_to_rad(72.0)
	_ang_vel = 5.5
	_close_timer = auto_close_delay + 1.5
	_play_door_sfx(1.08)
	door_unlocked.emit(door_id, method)
	return true


func try_lockpick(_actor_pos: Vector3 = Vector3.ZERO) -> bool:
	if not is_locked or is_broken:
		return false
	return unlock_door("lockpick")


func melt_iron_lock() -> bool:
	if not is_locked or is_broken or lock_kind != "iron_lock":
		return false
	return unlock_door("dragon_melt")


func apply_breach_damage(amount: float, cause: String = "melee", hit_pos: Vector3 = Vector3.ZERO) -> bool:
	if is_broken:
		return false
	if lock_kind == "iron_lock" and cause == "fire":
		return false # Iron lock requires Stage 3+ Golden Flame melt or explosion/lockpick/key!
	hp = maxf(0.0, hp - maxf(0.0, amount))
	if hp <= 0.0:
		is_broken = true
		is_locked = false
		_sync_lock_state()
		_play_door_sfx(0.76)
		if bus_ref != null:
			bus_ref.register_repair_job("door_broken", global_position, self)
			bus_ref.emit_world_event("DOOR_BREACHED", global_position, 14.0, self, {"door_id": door_id, "cause": cause})
		door_broken.emit(door_id, cause)
		return true
	# Rattle the door on partial hit
	_ang_vel += 2.2
	_play_door_sfx(0.88)
	return false


func repair_door() -> void:
	## Called in-universe by WorldCleanupCrew3D's Town Carpenter!
	is_broken = false
	hp = max_hp
	_angle = 0.0
	_target_angle = 0.0
	_sync_lock_state()


func _on_body_entered(body: Node3D) -> void:
	if body == null or not (body is CharacterBody3D):
		return
	if is_locked and not is_broken:
		return
	if not _actors_inside.has(body):
		_actors_inside.append(body)
	var local_pos := to_local(body.global_position)
	var side := 1.0 if local_pos.z >= 0.0 else -1.0
	var speed := (body as CharacterBody3D).velocity.length()
	var push_dir := -side
	_last_swing_sign = push_dir
	_target_angle = push_dir * deg_to_rad(max_swing_deg)
	_ang_vel += push_dir * clampf(4.2 + speed * 1.4, 4.2, 11.5)
	_close_timer = auto_close_delay
	_play_door_sfx(clampf(speed * 0.08 + 0.96, 0.90, 1.16))


func _on_body_exited(body: Node3D) -> void:
	_actors_inside.erase(body)
	if _actors_inside.is_empty():
		_close_timer = auto_close_delay


func apply_blast_impulse(origin: Vector3, strength: float = 10.0) -> void:
	if is_locked and not is_broken and strength >= 11.0:
		apply_breach_damage(100.0, "explosion", origin)
		return
	var local_o := to_local(origin)
	var side := 1.0 if local_o.z >= 0.0 else -1.0
	var push_dir := -side
	_target_angle = push_dir * deg_to_rad(max_swing_deg)
	_ang_vel += push_dir * clampf(strength, 6.0, 16.0)
	_close_timer = auto_close_delay + 1.2
	_play_door_sfx(0.84)


func nudge_open_from(actor_pos: Vector3, actor_speed: float = 2.4) -> void:
	if is_locked and not is_broken:
		return
	var local_pos := to_local(actor_pos)
	var side := 1.0 if local_pos.z >= 0.0 else -1.0
	var push_dir := -side
	if absf(_angle) >= deg_to_rad(58.0) and signf(_angle) == signf(push_dir):
		_close_timer = auto_close_delay + 0.6
		return
	_last_swing_sign = push_dir
	_target_angle = push_dir * deg_to_rad(max_swing_deg * 0.92)
	_ang_vel += push_dir * clampf(2.8 + actor_speed * 0.9, 2.8, 7.0)
	_close_timer = auto_close_delay + 0.6
	_play_door_sfx(clampf(actor_speed * 0.08 + 0.95, 0.90, 1.14))


func is_open() -> bool:
	return absf(_angle) > deg_to_rad(28.0)


func get_angle_deg() -> float:
	return rad_to_deg(_angle)


func _play_door_sfx(pitch: float = 1.0) -> void:
	if _sfx_cooldown > 0.0:
		return
	_sfx_cooldown = 0.45
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_door", global_position + Vector3(0.0, 1.1, 0.0), self, -3.5, 24.0, pitch)


func _physics_process(delta: float) -> void:
	if _sfx_cooldown > 0.0:
		_sfx_cooldown = maxf(0.0, _sfx_cooldown - delta)

	# Keep door pushed open while any actor is walking through the threshold
	if not _actors_inside.is_empty():
		var valid: Array[Node3D] = []
		for a in _actors_inside:
			if is_instance_valid(a):
				valid.append(a)
		_actors_inside = valid
		if not _actors_inside.is_empty():
			_close_timer = auto_close_delay
			if absf(_target_angle) < 0.05:
				var s := -1.0 if to_local(_actors_inside[0].global_position).z >= 0.0 else 1.0
				_target_angle = s * deg_to_rad(max_swing_deg)
	elif _close_timer > 0.0:
		_close_timer -= delta
		if _close_timer <= 0.0:
			_target_angle = 0.0

	# Spring-damper hinge dynamics
	var stiffness := 34.0 if absf(_target_angle) > 0.1 else 16.0
	var damping := 7.2 if absf(_target_angle) > 0.1 else 5.8
	var accel := (_target_angle - _angle) * stiffness - _ang_vel * damping
	_ang_vel += accel * delta
	_angle = clampf(_angle + _ang_vel * delta, -deg_to_rad(max_swing_deg + 8.0), deg_to_rad(max_swing_deg + 8.0))
	if absf(_angle) < 0.005 and absf(_ang_vel) < 0.02 and absf(_target_angle) < 0.01:
		_angle = 0.0
		_ang_vel = 0.0

	if _hinge_pivot != null:
		_hinge_pivot.rotation.y = _angle
