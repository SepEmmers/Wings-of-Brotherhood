class_name WorldRegion3D
extends Node3D

## Base class for modular native Full-3D Kingdom regions (`heverlee_valley`, future Bruges/Ghent/Louvain/Namur).
## Defines a clean lifecycle contract so Main.gd can host and swap/stream 3D regions uniformly.

signal region_status_changed(text: String)

var region_id: String = ""
var region_display_name: String = ""
var world_origin: Vector3 = Vector3.ZERO
var director = null
var player = null
var dragon = null
var drone_cam = null
var world_clock = null


func enter_region(main_director, _opts: Dictionary = {}) -> void:
	director = main_director


func exit_region() -> void:
	pass


func step_region(_delta: float) -> void:
	pass


func get_spawn_transform(_spawn_id: String = "default") -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0))


func get_world_clock():
	return world_clock


func get_camera_orbit_target() -> Vector3:
	return Vector3(0.0, 2.5, 0.0)


func get_player_kingdom_xz() -> Vector2:
	if player != null and is_instance_valid(player):
		return Vector2(world_origin.x + player.global_position.x, world_origin.z + player.global_position.z)
	return Vector2(world_origin.x, world_origin.z)


func get_player_local_xz() -> Vector2:
	if player != null and is_instance_valid(player):
		return Vector2(player.global_position.x, player.global_position.z)
	return Vector2.ZERO


func get_hud_summary() -> Dictionary:
	return {
		"region_name": region_display_name,
		"clock_text": "14:30",
		"weather": "clear",
		"dragon_name": "Golden Drake",
		"dragon_stage": 2,
		"status": "",
	}
