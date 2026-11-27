extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for dynamic JSON dungeons (`custom_dungeon`).
## Rebuilds the `CustomDungeonWorld` container inside `on_region_enter` whenever
## a new JSON dungeon is loaded, and syncs all live puzzle nodes, bolts, sparks, and lights.

const DioramaBuilder := preload("res://scripts/hd2d/CustomDungeonHD2DBuilder.gd")
const DrawHelper := preload("res://scripts/regions/CustomDungeonDraw.gd")
const LogicScript := preload("res://scripts/regions/CustomDungeonLogic.gd")

const MAX_BOLT_SLOTS := 12
const MAX_SPARK_SLOTS := 32

var _origin_2d: Vector2 = Vector2(800.0, 480.0)
var _dungeon_world: Node3D = null
var _bolt_pool: Array[MeshInstance3D] = []
var _spark_pool: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 36.0
	default_dist = 17.5
	default_fov_deg = 38.0
	vista_pitch_deg = 40.0
	vista_dist = 28.5
	vista_fov_deg = 42.0
	max_dist = 38.0
	boy_base_pixel_size = 0.056
	world_3d.name = "CustomDungeonDiorama3D"
	return _rebuild_custom_world()


func _rebuild_custom_world() -> Dictionary:
	if world_3d == null:
		return {}
	var old_batch := world_3d.get_node_or_null("StaticBatchedChunks")
	if old_batch != null:
		world_3d.remove_child(old_batch)
		old_batch.queue_free()
	if _dungeon_world != null and is_instance_valid(_dungeon_world):
		world_3d.remove_child(_dungeon_world)
		_dungeon_world.queue_free()
		_dungeon_world = null
	var wsz: Vector2 = region.world_size if region != null else Vector2(1600.0, 960.0)
	_origin_2d = wsz * 0.5
	_dungeon_world = Node3D.new()
	_dungeon_world.name = "CustomDungeonWorld"
	world_3d.add_child(_dungeon_world)
	return DioramaBuilder.build_diorama(_dungeon_world, region, assets, _origin_2d)


func _ground_y_at(_p2d: Vector2) -> float:
	return 0.0


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = 0.0 if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, _origin_2d, y)


func _on_create_dynamic_actors() -> void:
	_bolt_pool.clear()
	var bolt_mat := StandardMaterial3D.new()
	bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_mat.albedo_color = Color(0.92, 0.88, 0.72)
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.08, 0.08, 0.36)
	for _bi in range(MAX_BOLT_SLOTS):
		var bmi := MeshInstance3D.new()
		bmi.mesh = bmesh
		bmi.material_override = bolt_mat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.visible = false
		world_3d.add_child(bmi)
		_bolt_pool.append(bmi)

	_spark_pool.clear()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.11, 0.11, 0.11)
	for _si in range(MAX_SPARK_SLOTS):
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color.WHITE
		var smi := MeshInstance3D.new()
		smi.mesh = smesh
		smi.material_override = smat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		world_3d.add_child(smi)
		_spark_pool.append(smi)


func on_region_enter(opts: Dictionary = {}) -> void:
	if _ensure_setup_valid():
		_handles = _rebuild_custom_world()
		MeshBatcher.bake_static_diorama_meshes(world_3d, _handles, 28.0)
	super.on_region_enter(opts)


func _on_sync_stage(delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_nodes(delta, t_now)
	_sync_bolts_and_sparks()
	_sync_lights(t_now)


func _sync_nodes(delta: float, t_now: float) -> void:
	var visuals: Dictionary = _handles.get("node_visuals", {})
	for n in region.nodes:
		if not (n is Dictionary):
			continue
		var nid: String = String(n.get("id", ""))
		if not visuals.has(nid):
			continue
		var entry: Dictionary = visuals[nid]
		var t: String = String(entry.get("type", ""))
		var active: bool = bool(region.node_states.get(nid, false))
		var ctr: Vector2 = LogicScript.node_center(region, n)

		if t == "gate" or t == "locked_door":
			var mesh: MeshInstance3D = entry.get("mesh")
			if mesh != null:
				var target_y := float(entry.get("base_y", 1.075)) + (2.05 if active else 0.0)
				mesh.position.y = move_toward(mesh.position.y, target_y, delta * 5.2)
		elif t == "drawbridge":
			var bmesh: MeshInstance3D = entry.get("mesh")
			if bmesh != null:
				bmesh.visible = active
		elif t == "color_block":
			var cmesh: MeshInstance3D = entry.get("mesh")
			if cmesh != null:
				var solid: bool = LogicScript.color_block_solid(region, n)
				cmesh.scale.y = 1.0 if solid else 0.08
				cmesh.position.y = 0.625 if solid else 0.05
		else:
			var spr: Sprite3D = entry.get("spr")
			if spr == null:
				continue
			if active and t in ["briar_barrier", "secret_wall", "cracked_wall", "key_small", "key_boss", "heart_pickup", "heart_container", "coin"]:
				spr.visible = false
				continue
			spr.visible = true
			var is_flat: bool = DioramaBuilder.FLAT_FLOOR_TYPES.has(t)
			spr.position = _to_3d(ctr, 0.015 if is_flat else 0.0)

			var tex_name: String = ""
			if t == "spike_trap":
				var up: bool = region.is_spike_up(n) and LogicScript.hazard_armed(region, n)
				tex_name = "prop_floor_spikes_up.png" if up else "prop_floor_spikes_down.png"
			elif t in ["weight_plate", "pressure_pad", "heat_plate", "rune_tile", "collapsing_floor"]:
				tex_name = DioramaBuilder._initial_tex_for_node(region, n, active)
			elif t in ["ember_brazier", "lever", "treasure", "crystal_switch", "resonance_crystal", "timer_switch", "checkpoint", "flame_jet", "breakable_pot"]:
				tex_name = DrawHelper._tex_for_y_node(region, n, active)
			elif t == "serpent_vent":
				spr.modulate = Color(1.0, 0.92, 0.65) if active else (Color.WHITE if region.is_node_enabled(nid) else Color(0.55, 0.55, 0.62))

			if not tex_name.is_empty():
				var emit := 0.65 if (t == "ember_brazier" and active) else (0.45 if t in ["treasure", "healing_spring", "resonance_crystal"] else 0.0)
				HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(tex_name, "prop_crate.png"), tex_name, emit, not is_flat)
				if is_flat:
					spr.offset = Vector2.ZERO

			var halo = entry.get("halo")
			if halo is MeshInstance3D:
				var hm := halo as MeshInstance3D
				if t == "ember_brazier":
					hm.visible = active
				elif t == "treasure":
					hm.visible = not active
					if hm.visible:
						hm.position.y = 0.85 + sin(t_now * 3.8) * 0.06


func _sync_bolts_and_sparks() -> void:
	var bolts: Array = region.dart_bolts
	for i in range(_bolt_pool.size()):
		var mi := _bolt_pool[i]
		if i < bolts.size():
			var b: Dictionary = bolts[i]
			var bp := Vector2(b.get("pos", Vector2.ZERO))
			var bdir := Vector2(b.get("dir", Vector2.RIGHT)).normalized()
			mi.visible = true
			mi.position = _to_3d(bp, 0.55)
			if bdir.length_squared() > 0.01:
				mi.look_at(mi.position + Vector3(bdir.x, 0.0, bdir.y), Vector3.UP)
		else:
			mi.visible = false

	var sparks: Array = region.fx_sparks
	for si in range(_spark_pool.size()):
		var smi := _spark_pool[si]
		if si < sparks.size():
			var sp: Dictionary = sparks[si]
			var c: Color = sp.get("col", Color.WHITE)
			var a := clampf(float(sp.get("life", 0.0)) / maxf(0.01, float(sp.get("max_life", 0.55))), 0.0, 1.0)
			var p2 := Vector2(sp.get("pos", Vector2.ZERO))
			smi.visible = true
			smi.position = _to_3d(p2, 0.35)
			smi.scale = Vector3.ONE * clampf(float(sp.get("sz", 2.5)) * 0.35 * a, 0.2, 1.5)
			var mat := smi.material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color = Color(c.r, c.g, c.b, a)
		else:
			smi.visible = false


func _sync_lights(t_now: float) -> void:
	var candidates: Array = []
	for n in region.nodes:
		if not (n is Dictionary):
			continue
		var nid: String = String(n.get("id", ""))
		var t: String = String(n.get("type", ""))
		var active: bool = bool(region.node_states.get(nid, false))
		var ctr: Vector2 = LogicScript.node_center(region, n)
		if t == "ember_brazier" and active:
			candidates.append({
				"pos": _to_3d(ctr, 1.05),
				"color": Color(1.0, 0.76, 0.30),
				"energy": 2.8,
				"range": 9.5,
				"attenuation": 1.4,
				"flicker_phase": float(ctr.x) * 0.01,
				"flicker_amp": 0.10,
				"priority_bias": 2.0,
			})
		elif t == "treasure" and not active:
			candidates.append({
				"pos": _to_3d(ctr, 1.15),
				"color": Color(1.0, 0.84, 0.36),
				"energy": 2.2,
				"range": 8.0,
				"attenuation": 1.45,
				"flicker_phase": 1.5,
				"flicker_amp": 0.06,
			})
		elif t == "decor" and bool(n.get("light", false)):
			candidates.append({
				"pos": _to_3d(ctr, 1.15),
				"color": Color(1.0, 0.78, 0.40),
				"energy": 2.2,
				"range": 8.5,
				"attenuation": 1.45,
				"flicker_phase": 0.8,
				"flicker_amp": 0.08,
			})
	if region.player != null:
		candidates.append({
			"pos": _to_3d(region.player.position, 1.35),
			"color": Color(1.0, 0.92, 0.76),
			"energy": 1.55 + float(region.darkness) * 1.1,
			"range": 8.8,
			"attenuation": 1.5,
			"flicker_phase": -1.0,
			"priority_bias": 3.5,
		})
	sync_pooled_lights(candidates, _cam_focus, t_now, 42.0)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.player.position
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var r := Rect2(d.get("rect", Rect2()))
		var center := r.get_center()
		if ppos.distance_to(center) <= 82.0:
			var label := str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 1.85)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
