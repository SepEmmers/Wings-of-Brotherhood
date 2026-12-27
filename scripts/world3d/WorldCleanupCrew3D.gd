class_name WorldCleanupCrew3D
extends Node3D

## In-universe medieval repair & cleanup crew manager.
## Instead of magical off-screen resets, damaged doors, cut alarm bell ropes,
## oil spills, charred debris, and KO'd townsfolk are physically repaired or cleaned
## in-world by a visible Town Carpenter / Street Sweeper walking over to do the work.

signal repair_completed(job_id: int, kind: String, pos: Vector3)

const WORK_DURATION := 3.5
const WALK_SPEED := 2.4

var bus = null
var crime_mgr = null
var _worker_node: Node3D = null
var _home_pos: Vector3 = Vector3.ZERO
var _active_job: Dictionary = {}
var _work_sfx_cd: float = 0.0
var _walk_anim_t: float = 0.0


func setup(p_bus, p_crime_mgr, home_pos: Vector3) -> void:
	name = "WorldCleanupCrew3D"
	bus = p_bus
	crime_mgr = p_crime_mgr
	_home_pos = home_pos
	_build_handyman_visual(home_pos)


func _build_handyman_visual(pos: Vector3) -> void:
	if _worker_node != null and is_instance_valid(_worker_node):
		_worker_node.queue_free()
	var root := Node3D.new()
	root.name = "TownHandyman3D"
	root.position = pos

	var apron_m := StandardMaterial3D.new()
	apron_m.albedo_color = Color(0.42, 0.30, 0.19)
	apron_m.roughness = 0.90
	var skin_m := StandardMaterial3D.new()
	skin_m.albedo_color = Color(0.82, 0.68, 0.56)
	skin_m.roughness = 0.78
	var iron_m := StandardMaterial3D.new()
	iron_m.albedo_color = Color(0.24, 0.25, 0.28)
	iron_m.metallic = 0.75
	iron_m.roughness = 0.42

	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.24
	tm.height = 1.15
	tm.material = apron_m
	torso.mesh = tm
	torso.position = Vector3(0.0, 0.92, 0.0)
	root.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.17
	hm.height = 0.34
	hm.material = skin_m
	head.mesh = hm
	head.position = Vector3(0.0, 1.62, 0.0)
	root.add_child(head)

	# Carpenter's mallet/broom prop held in hand
	var tool_handle := MeshInstance3D.new()
	var thm := CylinderMesh.new()
	thm.top_radius = 0.022
	thm.bottom_radius = 0.022
	thm.height = 0.75
	thm.material = apron_m
	tool_handle.mesh = thm
	tool_handle.position = Vector3(0.28, 1.02, 0.22)
	tool_handle.rotation.x = 0.5
	root.add_child(tool_handle)

	var mallet_head := MeshInstance3D.new()
	var mhm := BoxMesh.new()
	mhm.size = Vector3(0.18, 0.10, 0.10)
	mhm.material = iron_m
	mallet_head.mesh = mhm
	mallet_head.position = Vector3(0.28, 1.28, 0.36)
	root.add_child(mallet_head)

	add_child(root)
	_worker_node = root


func step_cleanup(delta: float, force_instant: bool = false) -> void:
	if bus == null or _worker_node == null or not is_instance_valid(_worker_node):
		return

	# Pick next open repair job (waits 4s after damage so the player enjoys the chaos first!)
	if _active_job.is_empty() or bool(_active_job.get("done", false)):
		_active_job = {}
		for j in bus.repair_jobs:
			if bool(j.get("done", false)):
				continue
			if force_instant or float(j.get("age", 0.0)) >= 4.0:
				_active_job = j
				j["claimed_by"] = _worker_node
				break

	if _active_job.is_empty():
		_move_worker_toward(_home_pos, delta)
		return

	var target_pos: Vector3 = _active_job["pos"]
	if force_instant:
		_worker_node.global_position = target_pos
		_finish_active_job()
		return

	var dist := Vector2(_worker_node.global_position.x - target_pos.x, _worker_node.global_position.z - target_pos.z).length()
	if dist > 1.45:
		_move_worker_toward(target_pos, delta)
		return

	# Physically hammer / sweep / re-string in-world!
	_active_job["progress"] = float(_active_job.get("progress", 0.0)) + delta
	_walk_anim_t += delta * 10.0
	_worker_node.position.y = bus.sample_ground_y(_worker_node.global_position.x, _worker_node.global_position.z) + absf(sin(_walk_anim_t)) * 0.06
	_work_sfx_cd = maxf(0.0, _work_sfx_cd - delta)
	if _work_sfx_cd <= 0.0:
		_work_sfx_cd = 0.85
		if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
			SoundManager.play_sfx_3d("sfx_hit", target_pos, self, -9.0, 18.0, randf_range(1.1, 1.3))

	if float(_active_job["progress"]) >= WORK_DURATION:
		_finish_active_job()


func _move_worker_toward(goal: Vector3, delta: float) -> void:
	var cur := _worker_node.global_position
	var to_g := Vector3(goal.x - cur.x, 0.0, goal.z - cur.z)
	var d := to_g.length()
	if d > 0.25:
		var step := to_g.normalized() * minf(d, WALK_SPEED * delta)
		var nx := cur.x + step.x
		var nz := cur.z + step.z
		var ny: float = float(bus.sample_ground_y(nx, nz))
		_worker_node.global_position = Vector3(nx, ny, nz)
		_worker_node.rotation.y = atan2(step.x, step.z)


func _finish_active_job() -> void:
	var jid := int(_active_job.get("id", -1))
	var kind := str(_active_job.get("kind", ""))
	var pos: Vector3 = _active_job.get("pos", Vector3.ZERO)
	var target = _active_job.get("target", null)

	match kind:
		"door_broken":
			if is_instance_valid(target) and target.has_method("repair_door"):
				target.call("repair_door")
		"bell_rope_cut":
			if crime_mgr != null and target is Dictionary and crime_mgr.has_method("repair_alarm_bell"):
				crime_mgr.call("repair_alarm_bell", target)
		"oil_spill":
			var meta: Dictionary = _active_job.get("meta", {})
			var puddle = meta.get("puddle", null)
			if puddle is Dictionary:
				puddle["life"] = 0.0
			if is_instance_valid(target) and target is Node:
				(target as Node).queue_free()
		"charred_debris":
			if is_instance_valid(target) and target is Node:
				(target as Node).queue_free()

	bus.complete_repair_job(jid)
	repair_completed.emit(jid, kind, pos)
	_active_job = {}
