extends Node3D

## Live 3D Hitbox, Collider, Trigger, Chemistry & AI Wireframe Visualizer for Debug Playthrough Mode.
## Uses a single pooled ImmediateMesh + capped segment budget + distance culling so visualizing
## hitboxes stays super fast (<0.5ms) and never introduces frametime spikes itself.

const CollisionAuditScript := preload("res://scripts/village3d/Village3DCollisionAudit.gd")

enum VisMode { OFF, COLLIDERS, FULL_SYSTEMS, XRAY_COLLIDERS }

const MODE_LABELS := {
	VisMode.OFF: "OFF",
	VisMode.COLLIDERS: "COLLIDERS",
	VisMode.FULL_SYSTEMS: "FULL+AI+TRIGGERS",
	VisMode.XRAY_COLLIDERS: "X-RAY COLLIDERS",
}

const REBUILD_INTERVAL := 0.08
const MAX_LINE_SEGMENTS := 3200
const LABEL_POOL_SIZE := 20

const COL_STATIC := Color(0.18, 0.88, 0.96, 0.82)
const COL_RIGID := Color(0.24, 0.96, 0.68, 0.90)
const COL_ACTOR := Color(0.28, 1.00, 0.34, 0.95)
const COL_DRAGON := Color(1.00, 0.82, 0.24, 0.95)
const COL_AREA := Color(1.00, 0.92, 0.28, 0.80)
const COL_OIL := Color(1.00, 0.48, 0.14, 0.92)
const COL_WATER := Color(0.28, 0.64, 1.00, 0.88)
const COL_FLOUR := Color(0.96, 0.94, 0.86, 0.85)
const COL_HIDE := Color(0.76, 0.42, 1.00, 0.85)
const COL_VISION := Color(1.00, 0.28, 0.28, 0.80)
const COL_UNCOLLIDED := Color(1.00, 0.18, 0.86, 0.98)
const COL_ROPE := Color(1.00, 0.72, 0.22, 0.95)

var mode: int = VisMode.OFF
var cull_radius: float = 28.0

var _mesh_inst: MeshInstance3D = null
var _imm: ImmediateMesh = null
var _mat_normal: StandardMaterial3D = null
var _mat_xray: StandardMaterial3D = null
var _rebuild_t: float = 0.0
var _ray_t: float = 0.0
var _seg_count: int = 0
var _last_shapes_drawn: int = 0

# Pooled 3D AI state labels
var _label_pool: Array[Label3D] = []

# Uncollided mesh AABBs from on-demand local collision audit
var uncollided_aabbs: Array[Dictionary] = []

# Cached local AABBs for expensive Concave/Convex polygon shapes (shape instance_id -> AABB)
var _shape_local_aabb_cache: Dictionary = {}

# Live raycast inspection cache
var look_hit: Dictionary = {}
var floor_hit: Dictionary = {}


func _ready() -> void:
	name = "DebugHitboxVisualizer3D"
	_imm = ImmediateMesh.new()
	_mat_normal = StandardMaterial3D.new()
	_mat_normal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_normal.vertex_color_use_as_albedo = true
	_mat_normal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_normal.no_depth_test = false
	_mat_normal.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_xray = _mat_normal.duplicate() as StandardMaterial3D
	_mat_xray.no_depth_test = true

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "HitboxWireframeMesh"
	_mesh_inst.mesh = _imm
	_mesh_inst.material_override = _mat_normal
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_inst.set_meta("col_audit_exempt", true)
	_mesh_inst.set_meta("zfight_ignore", true)
	add_child(_mesh_inst)

	for i in range(LABEL_POOL_SIZE):
		var lbl := Label3D.new()
		lbl.name = "DebugNpcLbl_%d" % i
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.pixel_size = 0.0085
		lbl.font_size = 24
		lbl.outline_size = 6
		lbl.modulate = Color(1.0, 0.96, 0.80)
		lbl.visible = false
		add_child(lbl)
		_label_pool.append(lbl)


func set_mode(new_mode: int) -> void:
	mode = clampi(new_mode, VisMode.OFF, VisMode.XRAY_COLLIDERS)
	if _mesh_inst != null:
		_mesh_inst.material_override = _mat_xray if mode == VisMode.XRAY_COLLIDERS else _mat_normal
		_mesh_inst.visible = (mode != VisMode.OFF)
	if mode == VisMode.OFF:
		if _imm != null:
			_imm.clear_surfaces()
		_hide_all_labels()
		_last_shapes_drawn = 0
	else:
		_rebuild_t = REBUILD_INTERVAL


func cycle_mode() -> int:
	set_mode((mode + 1) % 4)
	return mode


func get_mode_label() -> String:
	return str(MODE_LABELS.get(mode, "OFF"))


func get_shapes_drawn() -> int:
	return _last_shapes_drawn


func step_visualizer(delta: float, region_root: Node3D, player: Node3D, active_cam: Camera3D) -> void:
	_ray_t += delta
	if _ray_t >= 0.10:
		_ray_t = 0.0
		_update_raycasts(region_root, player, active_cam)

	if mode == VisMode.OFF or region_root == null or not is_instance_valid(region_root):
		return

	_rebuild_t += delta
	if _rebuild_t < REBUILD_INTERVAL:
		return
	_rebuild_t = 0.0
	rebuild_now(region_root, player, active_cam)


func rebuild_now(region_root: Node3D, player: Node3D, active_cam: Camera3D) -> int:
	if _imm == null or region_root == null or not is_instance_valid(region_root):
		return 0
	_imm.clear_surfaces()
	_hide_all_labels()
	_seg_count = 0
	_last_shapes_drawn = 0

	var focus_pos := Vector3.ZERO
	if player != null and is_instance_valid(player):
		focus_pos = player.global_position
	elif active_cam != null and is_instance_valid(active_cam):
		focus_pos = active_cam.global_position

	_imm.surface_begin(Mesh.PRIMITIVE_LINES)
	_walk_colliders(region_root, focus_pos)

	if mode == VisMode.FULL_SYSTEMS:
		_draw_systemic_overlays(region_root, focus_pos)

	# Always draw local-audit uncollided mesh boxes in magenta if present
	for u in uncollided_aabbs:
		var bb: AABB = u.get("aabb", AABB())
		if bb.size.length_squared() > 0.0001:
			_emit_aabb(bb, COL_UNCOLLIDED)

	if _seg_count > 0:
		_imm.surface_end()
	else:
		_imm.clear_surfaces()
	return _last_shapes_drawn


func run_local_collision_audit(region_root: Node3D, center: Vector3, radius: float = 18.0) -> Dictionary:
	uncollided_aabbs.clear()
	if region_root == null or not is_instance_valid(region_root):
		return {"uncollided_count": 0, "items": []}

	var colliders: Array[Dictionary] = []
	CollisionAuditScript._collect_colliders(region_root, colliders)

	var found: Array[Dictionary] = []
	var stack: Array[Node] = [region_root]
	var rad_sq := radius * radius
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null or cur == self:
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.is_visible_in_tree() and mi.mesh != null and mi.skin == null and not CollisionAuditScript._is_exempt_node(mi):
				var bb := CollisionAuditScript._transform_aabb(mi.get_aabb(), mi.global_transform)
				var c := bb.get_center()
				var flat_d_sq := (c.x - center.x) * (c.x - center.x) + (c.z - center.z) * (c.z - center.z)
				if flat_d_sq <= rad_sq and bb.size.length() >= 0.45 and bb.position.y < center.y + 3.2 and bb.end.y > center.y - 1.2:
					var covered := false
					for col in colliders:
						var cbb: AABB = col["aabb"]
						if cbb.grow(0.18).intersects(bb):
							covered = true
							break
					if not covered:
						var item := {
							"name": str(mi.name),
							"path": _short_path(mi),
							"aabb": bb,
							"center": [snappedf(c.x, 0.1), snappedf(c.y, 0.1), snappedf(c.z, 0.1)],
						}
						uncollided_aabbs.append(item)
						found.append({
							"name": item["name"],
							"path": item["path"],
							"center": item["center"],
						})
						if uncollided_aabbs.size() >= 40:
							break
		for ch in cur.get_children():
			stack.append(ch)

	if mode == VisMode.OFF and not uncollided_aabbs.is_empty():
		set_mode(VisMode.COLLIDERS)
	return {
		"uncollided_count": found.size(),
		"items": found,
	}


func _update_raycasts(region_root: Node3D, player: Node3D, active_cam: Camera3D) -> void:
	look_hit = {"hit": false}
	floor_hit = {"hit": false}
	if region_root == null or not is_instance_valid(region_root):
		return
	var w3d := region_root.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return
	var space := w3d.direct_space_state
	var exclude: Array[RID] = []
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())

	if active_cam != null and is_instance_valid(active_cam):
		var origin := active_cam.global_position
		var fwd := -active_cam.global_transform.basis.z
		var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 45.0)
		q.exclude = exclude
		q.collide_with_areas = true
		q.collide_with_bodies = true
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var col = hit.get("collider", null)
			var pos: Vector3 = hit.get("position", Vector3.ZERO)
			var nrm: Vector3 = hit.get("normal", Vector3.UP)
			var col_name := _short_path(col) if col is Node else str(col)
			var col_script := _ancestor_script_file(col) if col is Node else ""
			var clayer := int(col.collision_layer) if col is CollisionObject3D else 0
			look_hit = {
				"hit": true,
				"node": col_name,
				"script": col_script,
				"pos": [snappedf(pos.x, 0.05), snappedf(pos.y, 0.05), snappedf(pos.z, 0.05)],
				"dist": snappedf(origin.distance_to(pos), 0.1),
				"normal": [snappedf(nrm.x, 0.05), snappedf(nrm.y, 0.05), snappedf(nrm.z, 0.05)],
				"layer": clayer,
			}

	if player != null and is_instance_valid(player):
		var p_origin := player.global_position + Vector3(0.0, 0.65, 0.0)
		var qf := PhysicsRayQueryParameters3D.create(p_origin, p_origin + Vector3(0.0, -4.0, 0.0))
		qf.exclude = exclude
		qf.collide_with_areas = false
		qf.collide_with_bodies = true
		var fhit: Dictionary = space.intersect_ray(qf)
		if not fhit.is_empty():
			var fcol = fhit.get("collider", null)
			var fpos: Vector3 = fhit.get("position", Vector3.ZERO)
			floor_hit = {
				"hit": true,
				"node": _short_path(fcol) if fcol is Node else str(fcol),
				"script": _ancestor_script_file(fcol) if fcol is Node else "",
				"ground_y": snappedf(fpos.y, 0.03),
				"clearance": snappedf(player.global_position.y - fpos.y, 0.03),
			}


func _walk_colliders(root: Node, focus_pos: Vector3) -> void:
	var rad_sq := cull_radius * cull_radius
	var stack: Array[Node] = [root]
	var show_areas := (mode == VisMode.FULL_SYSTEMS)

	while not stack.is_empty():
		if _seg_count >= MAX_LINE_SEGMENTS:
			break
		var cur: Node = stack.pop_back()
		if cur == null or cur == self:
			continue

		if cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if not cs.disabled and cs.shape != null and cs.is_visible_in_tree():
				var parent_body := cs.get_parent()
				var col := Color.TRANSPARENT
				if parent_body is CharacterBody3D:
					var pname := str(parent_body.name).to_lower()
					col = COL_DRAGON if pname.find("dragon") != -1 else COL_ACTOR
				elif parent_body is RigidBody3D:
					col = COL_RIGID
				elif parent_body is StaticBody3D or parent_body is AnimatableBody3D:
					col = COL_STATIC
				elif parent_body is Area3D and show_areas:
					col = COL_AREA

				if col.a > 0.0:
					var d_sq := cs.global_position.distance_squared_to(focus_pos)
					if d_sq <= rad_sq or (cs.shape is ConcavePolygonShape3D and d_sq <= rad_sq * 4.0):
						_draw_collision_shape(cs, col)
						_last_shapes_drawn += 1

		for ch in cur.get_children():
			stack.append(ch)


func _draw_systemic_overlays(region_root: Node3D, focus_pos: Vector3) -> void:
	var rad_sq := cull_radius * cull_radius

	# 1. SystemicWorldBus3D puddles, clouds, hiding spots, tripwires
	var bus = region_root.get("systemic_bus") if "systemic_bus" in region_root else region_root.get_node_or_null("SystemicWorldBus3D")
	if bus == null and "systemic_pack" in region_root and region_root.systemic_pack != null and is_instance_valid(region_root.systemic_pack):
		bus = region_root.systemic_pack.bus
	if bus != null and is_instance_valid(bus):
		for p in bus.oil_puddles:
			var pos: Vector3 = p.get("pos", Vector3.ZERO)
			if pos.distance_squared_to(focus_pos) <= rad_sq:
				_emit_circle(pos + Vector3(0.0, 0.08, 0.0), float(p.get("radius", 1.2)), COL_OIL, 12)
		for p in bus.water_puddles:
			var pos: Vector3 = p.get("pos", Vector3.ZERO)
			if pos.distance_squared_to(focus_pos) <= rad_sq:
				_emit_circle(pos + Vector3(0.0, 0.08, 0.0), float(p.get("radius", 1.2)), COL_WATER, 12)
		for f in bus.flour_clouds:
			var pos: Vector3 = f.get("pos", Vector3.ZERO)
			if pos.distance_squared_to(focus_pos) <= rad_sq:
				_emit_sphere(Transform3D(Basis.IDENTITY, pos), float(f.get("radius", 2.0)), COL_FLOUR)
		for h in bus.hiding_spots:
			var pos: Vector3 = h.get("pos", Vector3.ZERO)
			if pos.distance_squared_to(focus_pos) <= rad_sq:
				_emit_circle(pos + Vector3(0.0, 0.25, 0.0), float(h.get("radius", 1.1)), COL_HIDE, 10)
		for tw in bus.active_tripwires:
			var a: Vector3 = tw.get("a", Vector3.ZERO)
			var b: Vector3 = tw.get("b", Vector3.ZERO)
			if a.distance_squared_to(focus_pos) <= rad_sq:
				_emit_line(a, b, COL_ROPE)

	# 2. NPC AI vision cones & floating state badges
	var npcs_arr = region_root.get("npcs") if "npcs" in region_root else []
	if npcs_arr is Array:
		var lbl_idx := 0
		for n in npcs_arr:
			if not is_instance_valid(n) or not (n is Node3D):
				continue
			var npos: Vector3 = (n as Node3D).global_position
			if npos.distance_squared_to(focus_pos) > rad_sq:
				continue
			var is_w := bool(n.get("is_watchman")) if "is_watchman" in n else false
			var state_s := "?"
			if n.has_method("get_state_name"):
				state_s = str(n.get_state_name())
			elif "state" in n:
				state_s = str(n.get("state"))
			var role_s := str(n.get("role_name")) if "role_name" in n else str(n.name)
			var susp := float(n.get("_suspicion")) if "_suspicion" in n else 0.0

			if is_w:
				var fwd := -(n as Node3D).global_transform.basis.z
				if "visual_root" in n and n.visual_root != null and is_instance_valid(n.visual_root):
					fwd = -n.visual_root.global_transform.basis.z
				fwd.y = 0.0
				fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
				var eye := npos + Vector3(0.0, 1.45, 0.0)
				var left := fwd.rotated(Vector3.UP, 0.55) * 9.0
				var right := fwd.rotated(Vector3.UP, -0.55) * 9.0
				_emit_line(eye, eye + left, COL_VISION)
				_emit_line(eye, eye + right, COL_VISION)
				_emit_line(eye + left, eye + right, COL_VISION)

			if lbl_idx < _label_pool.size():
				var lbl := _label_pool[lbl_idx]
				lbl_idx += 1
				lbl.global_position = npos + Vector3(0.0, 2.35, 0.0)
				lbl.text = "%s [%s] %.0f%%" % [role_s, state_s, susp * 100.0] if susp > 0.05 else "%s [%s]" % [role_s, state_s]
				lbl.modulate = Color(1.0, 0.42, 0.36) if is_w else Color(0.86, 0.96, 1.0)
				lbl.visible = true


func _draw_collision_shape(cs: CollisionShape3D, col: Color) -> void:
	var sh := cs.shape
	var xf := cs.global_transform
	if sh is BoxShape3D:
		var hs := (sh as BoxShape3D).size * 0.5
		_emit_box_xf(xf, hs, col)
	elif sh is CapsuleShape3D:
		var cap := sh as CapsuleShape3D
		_emit_cylinder_or_capsule(xf, cap.radius, cap.height, col)
	elif sh is CylinderShape3D:
		var cyl := sh as CylinderShape3D
		_emit_cylinder_or_capsule(xf, cyl.radius, cyl.height, col)
	elif sh is SphereShape3D:
		_emit_sphere(xf, (sh as SphereShape3D).radius, col)
	else:
		var bb := _cached_shape_world_aabb(cs)
		if bb.size.length_squared() > 0.0001 and bb.size.length() < 120.0:
			_emit_aabb(bb, col)


func _cached_shape_world_aabb(cs: CollisionShape3D) -> AABB:
	var sh := cs.shape
	if sh == null:
		return AABB()
	var sid := sh.get_instance_id()
	var local_bb: AABB
	if _shape_local_aabb_cache.has(sid):
		local_bb = _shape_local_aabb_cache[sid]
	else:
		local_bb = AABB()
		if sh is ConcavePolygonShape3D:
			var faces := (sh as ConcavePolygonShape3D).get_faces()
			if not faces.is_empty():
				var mn := faces[0]
				var mx := faces[0]
				for v in faces:
					mn = mn.min(v)
					mx = mx.max(v)
				local_bb = AABB(mn, mx - mn)
		elif sh is ConvexPolygonShape3D:
			var pts := (sh as ConvexPolygonShape3D).points
			if not pts.is_empty():
				var mn := pts[0]
				var mx := pts[0]
				for v in pts:
					mn = mn.min(v)
					mx = mx.max(v)
				local_bb = AABB(mn, mx - mn)
		if _shape_local_aabb_cache.size() > 512:
			_shape_local_aabb_cache.clear()
		_shape_local_aabb_cache[sid] = local_bb
	if local_bb.size.length_squared() <= 0.0001:
		return AABB()
	return CollisionAuditScript._transform_aabb(local_bb, cs.global_transform)


func _emit_line(a: Vector3, b: Vector3, col: Color) -> void:
	if _seg_count >= MAX_LINE_SEGMENTS:
		return
	_imm.surface_set_color(col)
	_imm.surface_add_vertex(a)
	_imm.surface_set_color(col)
	_imm.surface_add_vertex(b)
	_seg_count += 1


func _emit_box_xf(xf: Transform3D, hs: Vector3, col: Color) -> void:
	var c0 := xf * Vector3(-hs.x, -hs.y, -hs.z)
	var c1 := xf * Vector3( hs.x, -hs.y, -hs.z)
	var c2 := xf * Vector3( hs.x, -hs.y,  hs.z)
	var c3 := xf * Vector3(-hs.x, -hs.y,  hs.z)
	var c4 := xf * Vector3(-hs.x,  hs.y, -hs.z)
	var c5 := xf * Vector3( hs.x,  hs.y, -hs.z)
	var c6 := xf * Vector3( hs.x,  hs.y,  hs.z)
	var c7 := xf * Vector3(-hs.x,  hs.y,  hs.z)
	_emit_line(c0, c1, col); _emit_line(c1, c2, col); _emit_line(c2, c3, col); _emit_line(c3, c0, col)
	_emit_line(c4, c5, col); _emit_line(c5, c6, col); _emit_line(c6, c7, col); _emit_line(c7, c4, col)
	_emit_line(c0, c4, col); _emit_line(c1, c5, col); _emit_line(c2, c6, col); _emit_line(c3, c7, col)
	if hs.x >= 2.2 or hs.z >= 2.2:
		_emit_line(c4, c6, col)
		_emit_line(c5, c7, col)


func _emit_aabb(bb: AABB, col: Color) -> void:
	var p := bb.position
	var e := bb.end
	var c0 := Vector3(p.x, p.y, p.z)
	var c1 := Vector3(e.x, p.y, p.z)
	var c2 := Vector3(e.x, p.y, e.z)
	var c3 := Vector3(p.x, p.y, e.z)
	var c4 := Vector3(p.x, e.y, p.z)
	var c5 := Vector3(e.x, e.y, p.z)
	var c6 := Vector3(e.x, e.y, e.z)
	var c7 := Vector3(p.x, e.y, e.z)
	_emit_line(c0, c1, col); _emit_line(c1, c2, col); _emit_line(c2, c3, col); _emit_line(c3, c0, col)
	_emit_line(c4, c5, col); _emit_line(c5, c6, col); _emit_line(c6, c7, col); _emit_line(c7, c4, col)
	_emit_line(c0, c4, col); _emit_line(c1, c5, col); _emit_line(c2, c6, col); _emit_line(c3, c7, col)
	if bb.size.x >= 4.4 or bb.size.z >= 4.4:
		_emit_line(c4, c6, col)
		_emit_line(c5, c7, col)


func _emit_cylinder_or_capsule(xf: Transform3D, r: float, h: float, col: Color) -> void:
	var hh := h * 0.5
	var segs := 8
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * r, -hh, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, -hh, sin(a1) * r)
		var q0 := Vector3(cos(a0) * r,  hh, sin(a0) * r)
		var q1 := Vector3(cos(a1) * r,  hh, sin(a1) * r)
		_emit_line(xf * p0, xf * p1, col)
		_emit_line(xf * q0, xf * q1, col)
		if i % 2 == 0:
			_emit_line(xf * p0, xf * q0, col)


func _emit_sphere(xf: Transform3D, r: float, col: Color) -> void:
	var segs := 10
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		_emit_line(xf * Vector3(cos(a0) * r, 0.0, sin(a0) * r), xf * Vector3(cos(a1) * r, 0.0, sin(a1) * r), col)
		_emit_line(xf * Vector3(cos(a0) * r, sin(a0) * r, 0.0), xf * Vector3(cos(a1) * r, sin(a1) * r, 0.0), col)
		_emit_line(xf * Vector3(0.0, sin(a0) * r, cos(a0) * r), xf * Vector3(0.0, sin(a1) * r, cos(a1) * r), col)


func _emit_circle(center: Vector3, r: float, col: Color, segs: int = 12) -> void:
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		_emit_line(
			center + Vector3(cos(a0) * r, 0.0, sin(a0) * r),
			center + Vector3(cos(a1) * r, 0.0, sin(a1) * r),
			col
		)


func _hide_all_labels() -> void:
	for lbl in _label_pool:
		if is_instance_valid(lbl):
			lbl.visible = false


func _short_path(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return "none"
	var parts: PackedStringArray = PackedStringArray()
	var cur: Node = node
	var depth := 0
	while cur != null and depth < 3:
		parts.append(str(cur.name))
		cur = cur.get_parent()
		depth += 1
	parts.reverse()
	return "/".join(parts)


func _ancestor_script_file(node: Node) -> String:
	var cur: Node = node
	var depth := 0
	while cur != null and is_instance_valid(cur) and depth < 5:
		var sc = cur.get_script()
		if sc is Script:
			return str((sc as Script).resource_path).get_file()
		cur = cur.get_parent()
		depth += 1
	return ""
