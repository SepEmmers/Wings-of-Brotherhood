class_name PlayerCombat3D
extends RefCounted

## Full-3D Player Melee Combat, Stamina, I-Frames, and Procedural Dock Knife VFX.
## Owns:
##   - 3-hit Dock Knife combo (1.0 / 1.0 / 2.0 dmg, 0.72s combo window, 0.34s swing cd)
##   - Stamina consumption & regeneration (GameState.player_stamina 0..100)
##   - Dodge-roll (0.42s) & post-damage grace (0.65s) invulnerability timers
##   - Procedural medieval Dock Knife attached to RightHand BoneAttachment3D socket
##   - Temporary crescent slash arc MeshInstance3D fading over 0.22s

const COMBO_WINDOW := 0.72
const SWING_COOLDOWN := 0.34
const COMBO_FINISHER_COOLDOWN := 0.48
const DODGE_STAMINA_COST := 24.0
const DODGE_MIN_STAMINA := 18.0
const HEAVY_SWING_STAMINA_COST := 14.0
const STAMINA_REGEN_RATE := 22.0
const DODGE_IFRAME_DURATION := 0.42
const DAMAGE_IFRAME_DURATION := 0.65
const KNIFE_KEEP_VISIBLE_DURATION := 2.2
const SLASH_VFX_DURATION := 0.22
const HIT_RANGE := 2.65
const HIT_CONE_DOT := 0.25

var combo_step: int = 0
var _combo_timer: float = 0.0
var _swing_cd: float = 0.0
var _dodge_iframe_timer: float = 0.0
var _damage_iframe_timer: float = 0.0
var _dodge_active_timer: float = 0.0
var _knife_visible_timer: float = 0.0

var _knife_root: Node3D = null
var _knife_parent_player: Node3D = null
var _slash_arcs: Array[Dictionary] = []


func attach_knife_to_player(player_node: Node3D) -> Node3D:
	if player_node == null:
		return null
	_knife_parent_player = player_node
	if _knife_root != null and is_instance_valid(_knife_root):
		_knife_root.queue_free()
	_knife_root = _build_dock_knife_mesh()
	_knife_root.visible = false

	var socket := _find_right_hand_socket(player_node)
	if socket != null:
		socket.add_child(_knife_root)
		# Orient knife blade forward/up along the grip axis
		_knife_root.position = Vector3(0.0, 0.02, 0.04)
		_knife_root.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	elif "visual_root" in player_node and player_node.visual_root != null:
		(player_node.visual_root as Node3D).add_child(_knife_root)
		_knife_root.position = Vector3(0.28, 0.96, 0.24)
	else:
		player_node.add_child(_knife_root)
		_knife_root.position = Vector3(0.28, 0.96, 0.24)
	return _knife_root


func _find_right_hand_socket(player_node: Node3D) -> Node3D:
	if "rig_wrapper" in player_node and player_node.rig_wrapper != null:
		if player_node.rig_wrapper.has_method("get_socket"):
			var sock = player_node.rig_wrapper.get_socket("RightHand")
			if sock is Node3D:
				return sock as Node3D
	var by_name := player_node.find_child("RightHandSocket", true, false)
	if by_name is Node3D:
		return by_name as Node3D
	var skel: Skeleton3D = null
	if player_node.has_method("get_skeleton"):
		skel = player_node.get_skeleton()
	if skel != null:
		for cand in ["mixamorig:RightHand", "RightHand", "HandR", "Hand_R", "hand.R", "DEF-hand.R", "Wrist_R"]:
			var idx := skel.find_bone(cand)
			if idx != -1:
				var ba := BoneAttachment3D.new()
				ba.name = "RightHandSocket"
				ba.bone_name = skel.get_bone_name(idx)
				skel.add_child(ba)
				return ba
	return null


func _build_dock_knife_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "DockKnife3D"

	# Materials
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.76, 0.79, 0.84)
	steel_mat.metallic = 0.90
	steel_mat.roughness = 0.28

	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color(0.92, 0.95, 0.99)
	edge_mat.metallic = 0.95
	edge_mat.roughness = 0.16

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.78, 0.60, 0.24)
	brass_mat.metallic = 0.82
	brass_mat.roughness = 0.34

	var oak_mat := StandardMaterial3D.new()
	oak_mat.albedo_color = Color(0.28, 0.17, 0.10)
	oak_mat.roughness = 0.82
	oak_mat.metallic = 0.0

	var wrap_mat := StandardMaterial3D.new()
	wrap_mat.albedo_color = Color(0.18, 0.13, 0.09)
	wrap_mat.roughness = 0.90

	# Handle (wrapped oak grip)
	var handle := MeshInstance3D.new()
	var h_mesh := CylinderMesh.new()
	h_mesh.top_radius = 0.020
	h_mesh.bottom_radius = 0.017
	h_mesh.height = 0.135
	h_mesh.radial_segments = 8
	handle.mesh = h_mesh
	handle.material_override = oak_mat
	handle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	handle.position = Vector3(0.0, 0.0, -0.045)
	root.add_child(handle)

	# Leather grip cord rings
	for i in range(3):
		var ring := MeshInstance3D.new()
		var r_mesh := CylinderMesh.new()
		r_mesh.top_radius = 0.022
		r_mesh.bottom_radius = 0.022
		r_mesh.height = 0.012
		r_mesh.radial_segments = 8
		ring.mesh = r_mesh
		ring.material_override = wrap_mat
		ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		ring.position = Vector3(0.0, 0.0, -0.015 - float(i) * 0.032)
		root.add_child(ring)

	# Brass pommel cap
	var pommel := MeshInstance3D.new()
	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.024
	p_mesh.height = 0.036
	p_mesh.radial_segments = 8
	p_mesh.rings = 4
	pommel.mesh = p_mesh
	pommel.material_override = brass_mat
	pommel.position = Vector3(0.0, 0.0, -0.118)
	root.add_child(pommel)

	# Brass crossguard
	var guard := MeshInstance3D.new()
	var g_mesh := BoxMesh.new()
	g_mesh.size = Vector3(0.026, 0.092, 0.018)
	guard.mesh = g_mesh
	guard.material_override = brass_mat
	guard.position = Vector3(0.0, 0.0, 0.024)
	root.add_child(guard)

	# Forged steel blade spine
	var blade := MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(0.010, 0.044, 0.255)
	blade.mesh = b_mesh
	blade.material_override = steel_mat
	blade.position = Vector3(0.0, 0.004, 0.160)
	root.add_child(blade)

	# Honed cutting edge strip
	var edge := MeshInstance3D.new()
	var e_mesh := BoxMesh.new()
	e_mesh.size = Vector3(0.004, 0.012, 0.245)
	edge.mesh = e_mesh
	edge.material_override = edge_mat
	edge.position = Vector3(0.0, -0.020, 0.155)
	root.add_child(edge)

	# Clipped-point blade tip
	var tip := MeshInstance3D.new()
	var t_mesh := PrismMesh.new()
	t_mesh.size = Vector3(0.010, 0.088, 0.042)
	tip.mesh = t_mesh
	tip.material_override = steel_mat
	tip.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	tip.position = Vector3(0.0, 0.003, 0.328)
	root.add_child(tip)

	return root


func can_attack() -> bool:
	return _swing_cd <= 0.0


func can_dodge() -> bool:
	return GameState.player_stamina >= DODGE_MIN_STAMINA


func consume_dodge_stamina() -> void:
	GameState.player_stamina = maxf(0.0, GameState.player_stamina - DODGE_STAMINA_COST)
	grant_dodge_iframes()


func grant_dodge_iframes(duration: float = DODGE_IFRAME_DURATION) -> void:
	_dodge_iframe_timer = maxf(_dodge_iframe_timer, duration)
	_dodge_active_timer = maxf(_dodge_active_timer, duration)


func grant_damage_iframes(duration: float = DAMAGE_IFRAME_DURATION) -> void:
	_damage_iframe_timer = maxf(_damage_iframe_timer, duration)


func is_invulnerable() -> bool:
	return _dodge_iframe_timer > 0.0 or _damage_iframe_timer > 0.0


func set_knife_drawn(drawn: bool) -> void:
	if drawn:
		_knife_visible_timer = maxf(_knife_visible_timer, KNIFE_KEEP_VISIBLE_DURATION)
	else:
		_knife_visible_timer = 0.0
	if _knife_root != null and is_instance_valid(_knife_root):
		_knife_root.visible = drawn


func step(delta: float) -> void:
	_swing_cd = maxf(0.0, _swing_cd - delta)
	_dodge_iframe_timer = maxf(0.0, _dodge_iframe_timer - delta)
	_damage_iframe_timer = maxf(0.0, _damage_iframe_timer - delta)
	_dodge_active_timer = maxf(0.0, _dodge_active_timer - delta)

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo_step = 0

	if _knife_visible_timer > 0.0:
		_knife_visible_timer -= delta
	if _knife_root != null and is_instance_valid(_knife_root):
		_knife_root.visible = (_knife_visible_timer > 0.0)

	# Regenerate stamina when not actively rolling or swinging
	if _dodge_active_timer <= 0.0 and _swing_cd <= 0.0:
		GameState.player_stamina = minf(100.0, GameState.player_stamina + STAMINA_REGEN_RATE * delta)

	# Update & fade slash arc VFX meshes
	var i := _slash_arcs.size() - 1
	while i >= 0:
		var entry: Dictionary = _slash_arcs[i]
		var mi: MeshInstance3D = entry.get("mesh", null)
		var life: float = float(entry.get("life", 0.0)) - delta
		if mi == null or not is_instance_valid(mi) or life <= 0.0:
			if mi != null and is_instance_valid(mi):
				mi.queue_free()
			_slash_arcs.remove_at(i)
		else:
			entry["life"] = life
			var frac := clampf(life / SLASH_VFX_DURATION, 0.0, 1.0)
			var mat := mi.material_override as StandardMaterial3D
			if mat != null:
				var col: Color = entry.get("base_color", Color(1.0, 0.92, 0.72))
				mat.albedo_color = Color(col.r, col.g, col.b, frac * 0.88)
			mi.scale = Vector3.ONE * lerpf(1.20, 0.92, frac)
			_slash_arcs[i] = entry
		i -= 1


func trigger_attack(player: Node3D, npcs_ref: Array, sandbox_physics_ref) -> Dictionary:
	if player == null or _swing_cd > 0.0:
		return {"hit_count": 0, "combo": combo_step, "knocked_out": 0, "blocked_story_npc": false}

	# Compute facing forward vector first so GTA/RDR2 story-NPC refusal triggers BEFORE lunge/stamina/VFX!
	var fwd := Vector3.BACK
	if "visual_root" in player and player.visual_root != null:
		fwd = (player.visual_root as Node3D).global_transform.basis.z
	else:
		fwd = player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.BACK

	var found_direct_story := false
	var found_valid_target := false
	for npc in npcs_ref:
		if npc == null or not is_instance_valid(npc) or not (npc is Node3D):
			continue
		var npc_n := npc as Node3D
		var to_npc := npc_n.global_position - player.global_position
		var horiz := Vector3(to_npc.x, 0.0, to_npc.z)
		var dist := horiz.length()
		if dist > HIT_RANGE or dist < 0.01 or absf(to_npc.y) > 2.1:
			continue
		if fwd.dot(horiz / dist) <= HIT_CONE_DOT:
			continue
		if "story_protected" in npc and bool(npc.get("story_protected")):
			found_direct_story = true
		else:
			found_valid_target = true
	if found_direct_story and not found_valid_target:
		_swing_cd = 0.22
		return {"hit_count": 0, "combo": combo_step, "knocked_out": 0, "blocked_story_npc": true}

	# Advance 1 -> 2 -> 3 combo step
	if _combo_timer <= 0.0:
		combo_step = 0
	var active_step := combo_step
	var is_finisher := (active_step == 2)
	var dmg: float = 2.0 if is_finisher else 1.0
	var active_combo := active_step + 1

	if is_finisher:
		GameState.player_stamina = maxf(0.0, GameState.player_stamina - HEAVY_SWING_STAMINA_COST)
		_swing_cd = COMBO_FINISHER_COOLDOWN
		combo_step = 0
		_combo_timer = 0.0
	else:
		_swing_cd = SWING_COOLDOWN
		combo_step = active_step + 1
		_combo_timer = COMBO_WINDOW

	_knife_visible_timer = KNIFE_KEEP_VISIBLE_DURATION
	if _knife_root != null and is_instance_valid(_knife_root):
		_knife_root.visible = true

	# Forward micro-lunge impulse
	if player is CharacterBody3D:
		var cb := player as CharacterBody3D
		var lunge_spd := 6.6 if is_finisher else 4.2
		cb.velocity.x = fwd.x * lunge_spd
		cb.velocity.z = fwd.z * lunge_spd

	# Audio feedback with ascending pitch across 3-hit chain
	var pitch := 0.86 if is_finisher else (0.98 + float(active_step) * 0.12)
	SoundManager.play_slash(pitch)

	# Visual crescent slash arc
	_spawn_slash_arc(player, fwd, active_step)

	var origin := player.global_position + Vector3(0.0, 1.05, 0.0)
	var hit_count := 0
	var knocked_out := 0

	# 1. Hit NPCs in 2.65m forward cone (dot > 0.25), skipping story_protected NPCs
	for npc in npcs_ref:
		if npc == null or not is_instance_valid(npc) or not (npc is Node3D):
			continue
		if "story_protected" in npc and bool(npc.get("story_protected")):
			continue
		var npc_n := npc as Node3D
		var to_npc := npc_n.global_position - player.global_position
		var horiz := Vector3(to_npc.x, 0.0, to_npc.z)
		var dist := horiz.length()
		if dist > HIT_RANGE or dist < 0.01:
			continue
		var dot := fwd.dot(horiz / dist)
		if dot <= HIT_CONE_DOT:
			continue
		if absf(to_npc.y) > 2.1:
			continue
		var knock_strength := 9.2 if is_finisher else 5.2
		var knock := (horiz.normalized() + Vector3(0.0, 0.28, 0.0)) * knock_strength
		var was_ko := (npc_n.has_method("is_unconscious") and bool(npc_n.call("is_unconscious")))
		if npc_n.has_method("apply_melee_hit"):
			var res = npc_n.call("apply_melee_hit", dmg, knock, player.global_position)
			hit_count += 1
			var now_ko := (npc_n.has_method("is_unconscious") and bool(npc_n.call("is_unconscious")))
			if res is bool and res:
				now_ko = true
			elif res is Dictionary and bool(res.get("knocked_out", false)):
				now_ko = true
			if now_ko and not was_ko:
				knocked_out += 1
		elif npc_n.has_method("on_rope_yanked"):
			npc_n.call("on_rope_yanked", knock)
			hit_count += 1

	if hit_count > 0:
		SoundManager.play_hit()
		GameState.player_soot_blood = minf(1.0, GameState.player_soot_blood + 0.22)

	# 2. Cut nearby rope tethers, boat mooring lines & alarm bell ropes + bash locked doors & props
	var strike_center := origin + fwd * 1.15
	_cut_nearby_tethers(sandbox_physics_ref, strike_center, HIT_RANGE)
	_hit_nearby_props(player, fwd, sandbox_physics_ref, is_finisher)
	if sandbox_physics_ref != null and "bus" in sandbox_physics_ref and sandbox_physics_ref.bus != null:
		for d in sandbox_physics_ref.bus.lockable_doors:
			if is_instance_valid(d) and (d as Node3D).global_position.distance_to(strike_center) <= HIT_RANGE:
				if d.has_method("apply_breach_damage"):
					d.call("apply_breach_damage", 38.0 if is_finisher else 22.0, "melee", strike_center)

	return {
		"hit_count": hit_count,
		"combo": active_combo,
		"knocked_out": knocked_out,
		"blocked_story_npc": false,
	}


func _cut_nearby_tethers(sandbox_physics_ref, strike_center: Vector3, radius: float) -> int:
	if sandbox_physics_ref == null:
		return 0
	if sandbox_physics_ref.has_method("try_cut_rope_near"):
		var cres: Dictionary = sandbox_physics_ref.call("try_cut_rope_near", strike_center, radius)
		return int(cres.get("tethers", 0)) + (1 if bool(cres.get("bell_rope", false)) else 0) + (1 if bool(cres.get("boat_moor", false)) else 0)
	if sandbox_physics_ref.has_method("cut_tethers_near"):
		return int(sandbox_physics_ref.call("cut_tethers_near", strike_center, radius))
	if not ("_tethers" in sandbox_physics_ref):
		return 0
	var tethers: Array = sandbox_physics_ref._tethers
	var cut := 0
	var i := tethers.size() - 1
	while i >= 0:
		var t: Dictionary = tethers[i]
		var pa: Vector3 = _safe_anchor_pos(sandbox_physics_ref, t.get("a", {}))
		var pb: Vector3 = _safe_anchor_pos(sandbox_physics_ref, t.get("b", {}))
		var closest := Geometry3D.get_closest_point_to_segment(strike_center, pa, pb)
		if closest.distance_to(strike_center) <= radius * 0.72:
			var mi = t.get("mesh", null)
			if mi != null and is_instance_valid(mi):
				mi.queue_free()
			tethers.remove_at(i)
			cut += 1
		i -= 1
	if cut > 0:
		SoundManager.play_rope()
	return cut


func _safe_anchor_pos(sandbox_physics_ref, anchor: Dictionary) -> Vector3:
	if sandbox_physics_ref.has_method("_anchor_world_pos"):
		return sandbox_physics_ref.call("_anchor_world_pos", anchor)
	return anchor.get("pos", Vector3.ZERO)


func _hit_nearby_props(player: Node3D, fwd: Vector3, sandbox_physics_ref, is_finisher: bool) -> void:
	var props: Array = []
	if "world_props_ref" in player:
		props.append_array(player.world_props_ref)
	if sandbox_physics_ref != null and "world_builder" in sandbox_physics_ref and sandbox_physics_ref.world_builder != null:
		if "physics_props" in sandbox_physics_ref.world_builder:
			for p in sandbox_physics_ref.world_builder.physics_props:
				if not props.has(p):
					props.append(p)

	var impulse_str := 14.0 if is_finisher else 7.5
	var hit_prop_count := 0
	for prop in props:
		if prop == null or not is_instance_valid(prop) or not (prop is RigidBody3D):
			continue
		var rb := prop as RigidBody3D
		if "carried_prop" in player and rb == player.carried_prop:
			continue
		var to_p := rb.global_position - player.global_position
		var horiz := Vector3(to_p.x, 0.0, to_p.z)
		var dist := horiz.length()
		if dist > HIT_RANGE or dist < 0.05:
			continue
		if fwd.dot(horiz / dist) <= HIT_CONE_DOT:
			continue
		rb.apply_central_impulse((horiz.normalized() + Vector3(0.0, 0.30, 0.0)) * impulse_str * maxf(1.0, rb.mass * 0.65))
		hit_prop_count += 1
		var pname := str(rb.name).to_lower()
		var pkind := str(rb.get_meta("prop_kind", "")).to_lower()
		if (pname.find("keg") != -1 or pname.find("powder") != -1 or pkind.find("keg") != -1) and sandbox_physics_ref != null:
			if is_finisher and sandbox_physics_ref.has_method("_queue_keg_fuse"):
				sandbox_physics_ref.call("_queue_keg_fuse", rb, 0.55)
			elif sandbox_physics_ref.has_method("ignite_sphere"):
				sandbox_physics_ref.call("ignite_sphere", rb.global_position, 1.8)
	if hit_prop_count > 0 and SoundManager != null:
		SoundManager.play_wood_impact()


func _spawn_slash_arc(player: Node3D, fwd: Vector3, step_idx: int) -> void:
	var parent := player.get_parent()
	if parent == null:
		parent = player
	var mi := MeshInstance3D.new()
	mi.mesh = _build_crescent_mesh(1.25 if step_idx == 2 else 1.02, 1.85 if step_idx == 2 else 1.48)
	var base_col := Color(1.0, 0.78, 0.30, 0.90) if step_idx == 2 else Color(0.92, 0.95, 1.0, 0.85)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = base_col
	mi.material_override = mat
	mi.top_level = true
	parent.add_child(mi)

	var yaw := atan2(fwd.x, fwd.z)
	var roll_deg := -24.0 if step_idx == 0 else (28.0 if step_idx == 1 else 2.0)
	mi.global_position = player.global_position + Vector3(0.0, 1.12, 0.0) + fwd * 0.45
	mi.rotation = Vector3(0.0, yaw, deg_to_rad(roll_deg))

	_slash_arcs.append({
		"mesh": mi,
		"life": SLASH_VFX_DURATION,
		"base_color": base_col,
	})


func _build_crescent_mesh(inner_r: float, outer_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var start_ang := -deg_to_rad(68.0)
	var end_ang := deg_to_rad(68.0)
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := lerpf(start_ang, end_ang, t0)
		var a1 := lerpf(start_ang, end_ang, t1)
		# Taper crescent ribbon thickness at both ends
		var w0 := sin(t0 * PI)
		var w1 := sin(t1 * PI)
		var ir0 := lerpf(outer_r, inner_r, w0)
		var ir1 := lerpf(outer_r, inner_r, w1)

		var o0 := Vector3(sin(a0) * outer_r, 0.0, cos(a0) * outer_r)
		var p0 := Vector3(sin(a0) * ir0, 0.0, cos(a0) * ir0)
		var o1 := Vector3(sin(a1) * outer_r, 0.0, cos(a1) * outer_r)
		var p1 := Vector3(sin(a1) * ir1, 0.0, cos(a1) * ir1)

		st.add_vertex(p0)
		st.add_vertex(o0)
		st.add_vertex(o1)
		st.add_vertex(p0)
		st.add_vertex(o1)
		st.add_vertex(p1)
	return st.commit()
