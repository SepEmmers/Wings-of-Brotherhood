class_name Village3DDroneCamera
extends Node3D

## Free-fly 6-DOF Drone Inspection Camera for the Full-3D Village PoC.
## Toggle with [Tab] or [F2]. Supports mouse-look, WASD/arrows flight, Space/E up,
## Ctrl/Q down, Shift fast / Alt macro-inspect speed, Wheel base-speed adjust,
## [1]-[6] viewpoint bookmarks, [F] drop protagonist here, and [H] hide HUD.

signal teleport_player_requested(world_pos: Vector3)
signal hud_visibility_toggled(hidden: bool)

const MIN_SPEED := 1.5
const MAX_SPEED := 95.0
const MAX_RADIUS := 1500.0
const MIN_Y := -1.2

var camera: Camera3D
var active: bool = false
var fly_speed: float = 12.0
var hud_hidden: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _vel: Vector3 = Vector3.ZERO
var _bookmarks: Array[Dictionary] = []


func _ready() -> void:
	name = "DroneCameraRig"
	camera = Camera3D.new()
	camera.name = "DroneCamera3D"
	camera.fov = 56.0
	camera.near = 0.04
	camera.far = 760.0
	camera.current = false
	add_child(camera)


func activate(from_camera: Camera3D, bookmarks: Array[Dictionary] = []) -> void:
	_bookmarks = bookmarks
	if from_camera != null:
		global_position = from_camera.global_position
		var fwd := -from_camera.global_transform.basis.z.normalized()
		_yaw = atan2(-fwd.x, -fwd.z)
		_pitch = clampf(asin(clampf(fwd.y, -1.0, 1.0)), -1.53, 1.53)
		_apply_rotation()
	_vel = Vector3.ZERO
	hud_hidden = false
	active = true
	camera.current = true


func deactivate(return_camera: Camera3D) -> void:
	active = false
	_vel = Vector3.ZERO
	if hud_hidden:
		hud_hidden = false
		hud_visibility_toggled.emit(false)
	if return_camera != null:
		return_camera.current = true


func _apply_rotation() -> void:
	rotation = Vector3(_pitch, _yaw, 0.0)


func snap_to_bookmark(idx: int) -> bool:
	if idx < 0 or idx >= _bookmarks.size():
		return false
	var bm := _bookmarks[idx]
	if not bm.has("pos") or not bm.has("target"):
		return false
	var pos: Vector3 = bm["pos"]
	var target: Vector3 = bm["target"]
	global_position = pos
	var fwd := (target - pos).normalized()
	if fwd.length_squared() > 0.0001:
		_yaw = atan2(-fwd.x, -fwd.z)
		_pitch = clampf(asin(clampf(fwd.y, -1.0, 1.0)), -1.53, 1.53)
		_apply_rotation()
	_vel = Vector3.ZERO
	return true


func handle_input_event(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.0032
		_pitch = clampf(_pitch - mm.relative.y * 0.0028, -1.53, 1.53)
		_apply_rotation()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			fly_speed = clampf(fly_speed * 1.2, MIN_SPEED, MAX_SPEED)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			fly_speed = clampf(fly_speed / 1.2, MIN_SPEED, MAX_SPEED)
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.physical_keycode:
				KEY_1:
					snap_to_bookmark(0)
				KEY_2:
					snap_to_bookmark(1)
				KEY_3:
					snap_to_bookmark(2)
				KEY_4:
					snap_to_bookmark(3)
				KEY_5:
					snap_to_bookmark(4)
				KEY_6:
					snap_to_bookmark(5)
				KEY_H:
					hud_hidden = not hud_hidden
					hud_visibility_toggled.emit(hud_hidden)
				KEY_F:
					_request_drop_player()


func _request_drop_player() -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var origin := global_position
	var look_dir := -global_transform.basis.z.normalized()
	# Prefer a forward ground ray if looking downward, else drop straight below drone
	var ray_end := origin + look_dir * 85.0 if look_dir.y < -0.15 else origin + Vector3(0.0, -120.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(origin, ray_end)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		var q_down := PhysicsRayQueryParameters3D.create(origin + Vector3(0.0, 5.0, 0.0), origin + Vector3(0.0, -120.0, 0.0))
		hit = space.intersect_ray(q_down)
	if not hit.is_empty():
		var pos: Vector3 = hit["position"]
		teleport_player_requested.emit(pos + Vector3(0.0, 0.15, 0.0))


func _process(delta: float) -> void:
	if not active:
		return
	_apply_rotation()

	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish := Vector3.ZERO

	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		wish += fwd
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		wish -= fwd
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		wish += right
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		wish -= right
	if Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_E):
		wish += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_Q):
		wish -= Vector3.UP

	var mult := 1.0
	if Input.is_physical_key_pressed(KEY_SHIFT):
		mult = 2.8
	elif Input.is_physical_key_pressed(KEY_ALT):
		mult = 0.22

	var target_vel := wish.normalized() * (fly_speed * mult) if wish.length_squared() > 0.0001 else Vector3.ZERO
	_vel = _vel.lerp(target_vel, minf(1.0, delta * 10.0))
	global_position += _vel * delta

	global_position.y = maxf(MIN_Y, global_position.y)
	var horiz := Vector2(global_position.x, global_position.z)
	if horiz.length() > MAX_RADIUS:
		horiz = horiz.normalized() * MAX_RADIUS
		global_position.x = horiz.x
		global_position.z = horiz.y


func get_hud_text() -> String:
	return "[DRONE CAM] Pos (%.1f, %.1f, %.1f)  |  Speed %.1f m/s  |  Tab: Exit  |  Wheel: Speed  |  Shift/Alt: Fast/Macro  |  1-6: Views  |  F: Drop Boy  |  H: Hide HUD" % [
		global_position.x,
		global_position.y,
		global_position.z,
		fly_speed,
	]
