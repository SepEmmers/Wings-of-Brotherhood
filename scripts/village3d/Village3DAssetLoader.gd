class_name Village3DAssetLoader
extends RefCounted

## Loads Blender-exported .glb assets and PBR textures for the Full-3D Village PoC.
## Automatically configures glTF vertex-color AO multiply and crisp alpha-scissor foliage
## materials for Godot 4.3 gl_compatibility.

const MODEL_DIR := "res://assets/models/village_poc/"
const TEX_DIR := "res://assets/models/village_poc/textures/"
const SHARED_MAT_MANIFEST_PATH := "res://data/shared_glb_materials.json"

var _scene_cache: Dictionary = {}
var _tex_cache: Dictionary = {}
var _threaded_requests: Dictionary = {}
var _shared_mat_pool: Dictionary = {}
var _shared_mat_manifest: Dictionary = {}
var _shared_mat_manifest_lc: Dictionary = {}
var _shared_mat_manifest_loaded: bool = false
var _contact_decal_tex: GradientTexture2D = null
var _canal_stone_mat: ShaderMaterial = null


func get_cache_stats() -> Dictionary:
	return {
		"scenes": _scene_cache.size(),
		"textures": _tex_cache.size(),
		"shared_materials": _shared_mat_pool.size(),
	}


func clear_caches() -> void:
	_scene_cache.clear()
	_tex_cache.clear()
	_threaded_requests.clear()
	_shared_mat_pool.clear()
	_canal_stone_mat = null
	_contact_decal_tex = null


func is_glb_cached(asset_name: String) -> bool:
	return _scene_cache.has(asset_name)


func request_glb_preload(asset_name: String) -> bool:
	if asset_name.is_empty() or _scene_cache.has(asset_name) or _threaded_requests.has(asset_name):
		return false
	var res_path := MODEL_DIR + asset_name + ".glb"
	if not ResourceLoader.exists(res_path):
		return false
	var err := ResourceLoader.load_threaded_request(res_path, "PackedScene")
	if err == OK:
		_threaded_requests[asset_name] = res_path
		return true
	return false


func request_glbs_preload(asset_names: PackedStringArray) -> int:
	var queued := 0
	for n in asset_names:
		if request_glb_preload(str(n)):
			queued += 1
	return queued


func poll_glb_preloads(max_finish: int = 8) -> int:
	if _threaded_requests.is_empty():
		return 0
	var finished := 0
	var done_keys: Array[String] = []
	for asset_name in _threaded_requests.keys():
		if finished >= max_finish:
			break
		var res_path: String = str(_threaded_requests[asset_name])
		var st := ResourceLoader.load_threaded_get_status(res_path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var packed := ResourceLoader.load_threaded_get(res_path) as PackedScene
			if packed != null:
				_scene_cache[asset_name] = packed
			done_keys.append(str(asset_name))
			finished += 1
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			done_keys.append(str(asset_name))
	for k in done_keys:
		_threaded_requests.erase(k)
	return _threaded_requests.size()


func get_pending_preload_count(asset_names: PackedStringArray = PackedStringArray()) -> int:
	if asset_names.is_empty():
		return _threaded_requests.size()
	var pending := 0
	for n in asset_names:
		if _threaded_requests.has(str(n)):
			pending += 1
	return pending


func _ensure_shared_mat_manifest() -> void:
	if _shared_mat_manifest_loaded:
		return
	_shared_mat_manifest_loaded = true
	if not FileAccess.file_exists(SHARED_MAT_MANIFEST_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SHARED_MAT_MANIFEST_PATH))
	if not (parsed is Dictionary):
		return
	var mats = (parsed as Dictionary).get("materials", {})
	if not (mats is Dictionary):
		return
	_shared_mat_manifest = mats as Dictionary
	for k in _shared_mat_manifest.keys():
		_shared_mat_manifest_lc[str(k).to_lower()] = _shared_mat_manifest[k]


func _lookup_shared_mat_spec(mat_name: String) -> Dictionary:
	_ensure_shared_mat_manifest()
	if mat_name.is_empty():
		return {}
	if _shared_mat_manifest.has(mat_name):
		return _shared_mat_manifest[mat_name] as Dictionary
	var lc := mat_name.to_lower()
	if _shared_mat_manifest_lc.has(lc):
		return _shared_mat_manifest_lc[lc] as Dictionary
	# Strip Blender/Godot numeric duplicate suffixes like ".001" or "_001"
	var dot_idx := lc.rfind(".")
	if dot_idx > 0 and lc.substr(dot_idx + 1).is_valid_int():
		var stem := lc.substr(0, dot_idx)
		if _shared_mat_manifest_lc.has(stem):
			return _shared_mat_manifest_lc[stem] as Dictionary
	return {}


func get_canal_stone_material() -> ShaderMaterial:
	if _canal_stone_mat != null:
		return _canal_stone_mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D tex_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 stone_tint : source_color = vec3(0.92, 0.86, 0.80);
uniform vec3 coping_tint : source_color = vec3(1.04, 0.99, 0.92);

varying vec3 v_wp;
varying vec3 v_wn;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// True world-space horizontal ashlar triplanar: X-facing quay walls AND Z-facing bridge walls
	// sample the exact same horizontal 2:1 course aspect ratio (0.38 horiz x 0.64 vert) with zero 90-deg rotation!
	vec3 w = pow(abs(v_wn), vec3(6.0));
	w /= max(w.x + w.y + w.z, 0.0001);

	vec2 uv_x = vec2(v_wp.z * 0.38, -v_wp.y * 0.64);
	vec2 uv_z = vec2(v_wp.x * 0.38, -v_wp.y * 0.64);
	vec2 uv_y = vec2(v_wp.x * 0.44, v_wp.z * 0.44);

	vec3 alb = texture(tex_alb, uv_x).rgb * w.x
		+ texture(tex_alb, uv_y).rgb * w.y
		+ texture(tex_alb, uv_z).rgb * w.z;
	vec3 nrm = texture(tex_nrm, uv_x).rgb * w.x
		+ texture(tex_nrm, uv_y).rgb * w.y
		+ texture(tex_nrm, uv_z).rgb * w.z;

	// Calm olive-moss green excess so sunlit bridge spandrels and shadowed quay walls read as one unified sandstone!
	alb.g = min(alb.g, (alb.r + alb.b) * 0.505);
	// Subtle weathered coping cap lift on upward-facing top ledges (both quay kerbs & bridge parapet crests)
	vec3 tint = mix(stone_tint, coping_tint, smoothstep(0.55, 0.90, v_wn.y));
	// Gentle damp waterline darkening right above canal surface (Y = -0.46)
	float wet_band = 1.0 - smoothstep(-0.48, -0.06, v_wp.y);
	alb *= tint * mix(1.0, 0.68, wet_band);

	ALBEDO = alb;
	NORMAL_MAP = normalize(nrm);
	NORMAL_MAP_DEPTH = 0.95;
	ROUGHNESS = mix(0.88, 0.56, wet_band);
	SPECULAR = mix(0.12, 0.28, wet_band);
	METALLIC = 0.0;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	var t_alb := load_texture("stone_masonry_albedo.png")
	var t_nrm := load_texture("stone_masonry_normal.png")
	if t_alb != null:
		smat.set_shader_parameter("tex_alb", t_alb)
	if t_nrm != null:
		smat.set_shader_parameter("tex_nrm", t_nrm)
	_canal_stone_mat = smat
	return _canal_stone_mat


func attach_contact_shadow(parent: Node3D, diameter: float = 0.95, opacity: float = 0.48) -> Decal:
	if _contact_decal_tex == null:
		var gt := GradientTexture2D.new()
		gt.width = 64
		gt.height = 64
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_offset(0, 0.0)
		g.set_color(0, Color(0.02, 0.02, 0.025, 1.0))
		g.set_offset(1, 1.0)
		g.set_color(1, Color(0.02, 0.02, 0.025, 0.0))
		g.add_point(0.38, Color(0.02, 0.02, 0.025, 0.72))
		g.add_point(0.72, Color(0.02, 0.02, 0.025, 0.22))
		gt.gradient = g
		_contact_decal_tex = gt
	var d := Decal.new()
	d.name = "ContactShadowDecal"
	d.texture_albedo = _contact_decal_tex
	d.size = Vector3(diameter, 0.55, diameter)
	d.position = Vector3(0.0, 0.04, 0.0)
	d.modulate = Color(1.0, 1.0, 1.0, clampf(opacity * 1.32, 0.0, 0.85))
	d.albedo_mix = 1.0
	d.upper_fade = 0.25
	d.lower_fade = 0.25
	d.cull_mask = 1
	parent.add_child(d)
	return d


func instantiate_packed(asset_name: String, packed: PackedScene) -> Node3D:
	if packed != null:
		_scene_cache[asset_name] = packed
		var inst := packed.instantiate() as Node3D
		if inst != null:
			_configure_meshes(inst, asset_name)
			_attach_supplemental_colliders(inst, asset_name)
			return inst
	return instantiate_glb(asset_name)


func instantiate_glb(asset_name: String) -> Node3D:
	var res_path := MODEL_DIR + asset_name + ".glb"
	var instance: Node3D = null

	if ResourceLoader.exists(res_path):
		if not _scene_cache.has(asset_name):
			var packed: PackedScene = null
			if _threaded_requests.has(asset_name):
				var st := ResourceLoader.load_threaded_get_status(res_path)
				if st == ResourceLoader.THREAD_LOAD_LOADED or st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					packed = ResourceLoader.load_threaded_get(res_path) as PackedScene
				_threaded_requests.erase(asset_name)
			if packed == null:
				packed = load(res_path) as PackedScene
			if packed != null:
				_scene_cache[asset_name] = packed
		if _scene_cache.has(asset_name):
			instance = (_scene_cache[asset_name] as PackedScene).instantiate() as Node3D

	if instance == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var gltf := GLTFDocument.new()
			var state := GLTFState.new()
			var err := gltf.append_from_file(abs_path, state)
			if err == OK:
				instance = gltf.generate_scene(state) as Node3D

	if instance == null:
		push_warning("Village3DAssetLoader: Missing GLB '%s', creating placeholder box." % res_path)
		var fallback := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		fallback.add_child(mi)
		instance = fallback

	_configure_meshes(instance, asset_name)
	_attach_supplemental_colliders(instance, asset_name)
	return instance


func _configure_meshes(root: Node, asset_name: String = "") -> void:
	var is_bridge := asset_name == "stone_canal_bridge"
	for child in root.get_children():
		if child is CollisionShape3D:
			var cs := child as CollisionShape3D
			if cs.shape is ConcavePolygonShape3D:
				(cs.shape as ConcavePolygonShape3D).backface_collision = true
		elif child is MeshInstance3D:
			var mi := child as MeshInstance3D
			# Hide collision-only proxies if GLTFDocument runtime fallback ever leaves them as MeshInstance3D
			if str(mi.name).to_lower().ends_with("-colonly"):
				mi.visible = false
				continue
			# Double-sided shadow casting on arched bridges eliminates underside light leaks & thin-joint gaps
			mi.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
				if is_bridge
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			)
			_configure_mesh_materials(mi, asset_name)
		_configure_meshes(child, asset_name)


func _add_sup_box(sb: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	sb.add_child(cs)


func _add_sup_cyl(sb: StaticBody3D, radius: float, height: float, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = pos
	sb.add_child(cs)


## Precision-fitted supplemental primitive colliders for GLB ground-level features that extend
## beyond embedded -colonly shells (pulpit stairs & brazier, cottage interior props, rowboats,
## windmill tailpole/stairs, stone entrance stoops, exterior chimneys, ship castles, well curb, oak roots).
func _attach_supplemental_colliders(root: Node3D, asset_name: String) -> void:
	if root == null or asset_name.is_empty():
		return
	if root.get_node_or_null("SupplementalColliders") != null:
		return
	var sb := StaticBody3D.new()
	sb.name = "SupplementalColliders"
	match asset_name:
		"church_pulpit":
			# Replace the crude single-box -colonly with a true walkable deck, front/side parapets,
			# 3 climbable rear timber steps, and solid wrought-iron brazier!
			for old_sb in root.find_children("*", "StaticBody3D", true, false):
				if old_sb != sb:
					for ch_cs in old_sb.get_children():
						if ch_cs is CollisionShape3D:
							(ch_cs as CollisionShape3D).disabled = true
			# Solid raised oak platform deck (walkable at y=0.73m)
			_add_sup_box(sb, Vector3(2.82, 0.73, 2.42), Vector3(0.0, 0.365, 0.0))
			# Front parapet + angled lectern wall (Godot +Z = Blender -Y)
			_add_sup_box(sb, Vector3(2.86, 1.24, 0.44), Vector3(0.0, 1.35, 1.04))
			# Left & right side timber rails
			_add_sup_box(sb, Vector3(0.24, 1.04, 2.24), Vector3(-1.26, 1.24, 0.0))
			_add_sup_box(sb, Vector3(0.24, 1.04, 2.24), Vector3(1.26, 1.24, 0.0))
			# 3 walkable rear timber steps (Blender y=2.15,1.75,1.35 -> Godot z=-2.15,-1.75,-1.35)
			_add_sup_box(sb, Vector3(1.16, 0.22, 0.44), Vector3(0.0, 0.11, -2.15))
			_add_sup_box(sb, Vector3(1.16, 0.44, 0.44), Vector3(0.0, 0.22, -1.75))
			_add_sup_box(sb, Vector3(1.16, 0.66, 0.44), Vector3(0.0, 0.33, -1.35))
			# Flanking wrought-iron glowing brazier (Blender x=-1.82, y=-0.95 -> Godot x=-1.82, z=+0.95)
			_add_sup_cyl(sb, 0.36, 1.82, Vector3(-1.82, 0.91, 0.95))
		"willem_cottage_props":
			# Boy's & Clara's timber pallet beds, hearth firewood/pot, coiled rope & stool
			_add_sup_box(sb, Vector3(1.24, 0.46, 1.90), Vector3(-2.12, 0.82, -1.02))
			_add_sup_box(sb, Vector3(1.24, 0.46, 1.90), Vector3(2.12, 0.82, -1.02))
			_add_sup_box(sb, Vector3(0.86, 0.92, 0.72), Vector3(0.0, 1.04, -1.54))
			_add_sup_cyl(sb, 0.42, 0.26, Vector3(-2.25, 0.72, 1.25))
			_add_sup_cyl(sb, 0.26, 0.48, Vector3(2.10, 0.84, 1.10))
		"wooden_rowboat":
			_add_sup_box(sb, Vector3(1.36, 0.62, 3.88), Vector3(0.0, 0.31, 0.0))
		"post_windmill":
			# Rear wooden access staircase & tailpole frame extending to z=-9.42
			_add_sup_box(sb, Vector3(2.10, 3.20, 6.20), Vector3(0.0, 1.60, -6.30))
		"cog_de_zwaan":
			# Forecastle & sterncastle hull overhang past midship -colonly
			_add_sup_box(sb, Vector3(4.20, 2.20, 1.20), Vector3(0.0, 1.10, -7.10))
			_add_sup_box(sb, Vector3(4.40, 2.50, 1.55), Vector3(0.0, 1.25, 7.42))
		"parish_church":
			# Stone wall buttresses (z=±5.4) & west/east entrance portico steps
			_add_sup_box(sb, Vector3(22.2, 4.2, 0.95), Vector3(1.9, 2.1, -5.40))
			_add_sup_box(sb, Vector3(22.2, 4.2, 0.95), Vector3(1.9, 2.1, 5.40))
			_add_sup_box(sb, Vector3(1.05, 3.6, 5.20), Vector3(-9.42, 1.8, 0.0))
			_add_sup_box(sb, Vector3(1.05, 0.46, 3.60), Vector3(13.58, 0.23, 0.0))
		"player_house_hero":
			# Exterior stone chimney stack on -X wall + walkable front stone stoop (+Z)
			_add_sup_box(sb, Vector3(1.02, 5.20, 2.20), Vector3(-4.52, 2.60, 0.0))
			_add_sup_box(sb, Vector3(2.80, 0.44, 1.38), Vector3(0.0, 0.22, 3.60))
		"canal_watermill":
			# Water-wheel axle housing (-Z) & walkable front entrance stoop (+Z)
			_add_sup_box(sb, Vector3(3.60, 3.00, 1.16), Vector3(0.0, 1.50, -3.56))
			_add_sup_box(sb, Vector3(2.80, 0.44, 0.72), Vector3(0.0, 0.22, 3.24))
		"quay_warehouse_crane":
			# Front harbor loading porch/stoop (+Z)
			_add_sup_box(sb, Vector3(4.80, 0.46, 0.86), Vector3(0.0, 0.23, 3.60))
		"village_stone_well":
			# Full circular stone well rim (matches visual radius 1.44m)
			_add_sup_cyl(sb, 1.38, 2.80, Vector3(0.0, 1.40, 0.0))
		"stylized_oak_tree":
			# Guaranteed solid flared oak trunk (r=0.64m)
			_add_sup_cyl(sb, 0.64, 3.40, Vector3(0.0, 1.70, 0.0))
		"wooden_horse_cart":
			# Front pulling timber shafts (+Z)
			_add_sup_box(sb, Vector3(1.48, 0.65, 0.64), Vector3(0.0, 0.55, 1.88))
		"market_stall":
			# Full counter & corner posts envelope
			_add_sup_box(sb, Vector3(3.40, 1.15, 1.80), Vector3(0.0, 0.58, 0.0))
		"village_tavern":
			_add_sup_box(sb, Vector3(3.20, 0.44, 1.16), Vector3(0.0, 0.22, 3.66))
		"guildhall_bailiff":
			_add_sup_box(sb, Vector3(3.40, 0.44, 1.16), Vector3(0.0, 0.22, 3.86))
		"farm_longhouse":
			_add_sup_box(sb, Vector3(3.20, 0.44, 1.16), Vector3(0.0, 0.22, 4.16))
		"cottage_brick_terra", "cottage_plaster_thatch":
			_add_sup_box(sb, Vector3(2.80, 0.44, 1.18), Vector3(0.0, 0.22, 3.15))
		"cottage_plaster_terra":
			_add_sup_box(sb, Vector3(2.80, 0.44, 1.18), Vector3(0.0, 0.22, 3.05))
		"flemish_cottage_a", "flemish_cottage_b":
			_add_sup_box(sb, Vector3(2.60, 0.44, 1.04), Vector3(0.0, 0.22, 3.22))
		"rowhouse_step_a", "rowhouse_step_b":
			_add_sup_box(sb, Vector3(2.80, 0.44, 1.18), Vector3(0.0, 0.22, 3.20))
		"village_bakery", "village_parsonage":
			_add_sup_box(sb, Vector3(2.80, 0.44, 1.18), Vector3(0.0, 0.22, 3.55))
		"farm_granary":
			# 3-step entrance stairway rising to z_fl=0.72m (each riser solid so feet never clip steps!)
			_add_sup_box(sb, Vector3(2.40, 0.24, 1.32), Vector3(0.0, 0.12, 3.12))
			_add_sup_box(sb, Vector3(2.40, 0.48, 0.92), Vector3(0.0, 0.24, 2.92))
			_add_sup_box(sb, Vector3(2.40, 0.72, 0.56), Vector3(0.0, 0.36, 2.74))
		"farm_timber_barn":
			_add_sup_box(sb, Vector3(3.20, 0.22, 1.00), Vector3(0.0, 0.11, 3.55))
			_add_sup_box(sb, Vector3(3.20, 0.44, 0.62), Vector3(0.0, 0.22, 3.36))
		"boatbuilder_shed":
			_add_sup_box(sb, Vector3(2.80, 0.44, 0.86), Vector3(0.0, 0.22, 3.08))
		"tavern_stables":
			_add_sup_box(sb, Vector3(3.20, 0.44, 0.86), Vector3(0.0, 0.22, 2.88))
		"timber_shed_slate":
			_add_sup_box(sb, Vector3(2.40, 0.44, 0.86), Vector3(0.0, 0.22, 2.58))
		"tithe_barn":
			_add_sup_box(sb, Vector3(3.20, 0.44, 0.86), Vector3(0.0, 0.22, 3.68))
		"toll_watch_hut":
			_add_sup_box(sb, Vector3(2.40, 0.44, 1.18), Vector3(0.0, 0.22, 2.75))
		"village_cooperage":
			_add_sup_box(sb, Vector3(2.80, 0.44, 0.86), Vector3(0.0, 0.22, 3.18))
		"woodcutter_cabin":
			_add_sup_box(sb, Vector3(2.60, 0.44, 1.30), Vector3(0.0, 0.22, 3.10))
		_:
			sb.free()
			return
	if sb.get_child_count() > 0:
		root.add_child(sb)
	else:
		sb.free()


func _configure_mesh_materials(mi: MeshInstance3D, asset_name: String = "") -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	var is_bridge := asset_name == "stone_canal_bridge"
	var scount := mesh.get_surface_count()
	for s in range(scount):
		if mi.get_surface_override_material(s) != null:
			continue
		var mat := mesh.surface_get_material(s)
		if mat == null:
			mat = mi.get_active_material(s)
		if not (mat is BaseMaterial3D):
			continue
		var src_mat := mat as BaseMaterial3D
		var has_vcol := false
		if mesh is ArrayMesh:
			var fmt := (mesh as ArrayMesh).surface_get_format(s)
			has_vcol = (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0

		var raw_name := src_mat.resource_name
		var mname := raw_name.to_lower()
		# Bridge masonry shares the exact horizontal-ashlar world-triplanar shader with CanalWallWest/East
		if is_bridge and mname.find("stone_masonry") != -1 and mname.find("cobble") == -1:
			mi.set_surface_override_material(s, get_canal_stone_material())
			continue

		var can_pool := not raw_name.is_empty()
		var alb_id := src_mat.albedo_texture.get_instance_id() if src_mat.albedo_texture != null else 0
		var pool_key := "%s|%d|%d|%d|%s|%d|%s|%.2f|%.2f|%d|%d" % [
			raw_name,
			int(is_bridge),
			int(has_vcol),
			alb_id,
			src_mat.albedo_color.to_html(true),
			int(src_mat.emission_enabled),
			src_mat.emission.to_html(false) if src_mat.emission_enabled else "0",
			src_mat.metallic,
			src_mat.roughness,
			int(src_mat.transparency),
			int(src_mat.cull_mode),
		]
		if can_pool and _shared_mat_pool.has(pool_key):
			mi.set_surface_override_material(s, _shared_mat_pool[pool_key] as Material)
			continue

		var bmat := src_mat.duplicate() as BaseMaterial3D
		if bmat == null:
			continue

		# Re-bind deduplicated external PBR textures from data/shared_glb_materials.json
		var spec := _lookup_shared_mat_spec(raw_name)
		if not spec.is_empty():
			if bmat.albedo_texture == null and spec.has("albedo"):
				var t_alb := load_texture(str(spec["albedo"]))
				if t_alb != null:
					bmat.albedo_texture = t_alb
			if bmat.normal_texture == null and spec.has("normal"):
				var t_nrm := load_texture(str(spec["normal"]))
				if t_nrm != null:
					bmat.normal_enabled = true
					bmat.normal_texture = t_nrm
					bmat.normal_scale = float(spec.get("normal_scale", 1.0))
			if bmat.emission_texture == null and spec.has("emissive"):
				var t_em := load_texture(str(spec["emissive"]))
				if t_em != null:
					bmat.emission_enabled = true
					bmat.emission_texture = t_em
			if str(spec.get("alpha_mode", "")) == "MASK":
				bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				bmat.alpha_scissor_threshold = float(spec.get("alpha_cutoff", 0.45))
			if bool(spec.get("double_sided", false)):
				bmat.cull_mode = BaseMaterial3D.CULL_DISABLED

		# Enable glTF Vertex Color AO multiply whenever the surface carries vertex colors.
		# Exception: stone_canal_bridge has overlapping arched box segments whose baked Blender vertex AO
		# swings from 0.0 to 1.0 (causing dark blotches on inner walls & a pitch-black cobble roadway);
		# letting Forward+ SSAO + directional shadows shade it produces consistent Flanders masonry!
		if is_bridge:
			bmat.vertex_color_use_as_albedo = false
			bmat.vertex_color_is_srgb = false
		elif has_vcol:
			bmat.vertex_color_use_as_albedo = true
			bmat.vertex_color_is_srgb = true

		# Use crisp linear+anisotropic filtering on 3D PBR textures & hair cards (never 2D Nearest!)
		bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

		# Ensure alpha-cutout foliage & realistic hair cards use crisp alpha scissor & double-sided rendering
		var is_dragon_gold := mname.find("dragon") != -1 and (mname.find("gold") != -1 or mname.find("ember") != -1)
		var is_dragon_body := (not is_dragon_gold) and (
			mname.find("dragon") != -1 or mname.find("scale") != -1 or mname.find("obsidian") != -1
			or mname.find("horn") != -1 or mname.find("claw") != -1 or mname.find("membrane") != -1
			or mname.find("ventral") != -1
		)
		var is_lantern_glass := (
			mname.find("lantern") != -1 and (
				mname.find("glass") != -1 or mname.find("amber") != -1 or mname.find("glow") != -1
			)
		)
		var is_dark_iron := (not is_dragon_body) and (not is_dragon_gold) and (not is_lantern_glass) and (
			mname.find("iron") != -1 or mname.find("lantern") != -1 or mname.find("hoop") != -1
			or mname.find("bracket") != -1 or mname.find("hinge") != -1 or mname.find("anchor") != -1
			or mname.find("chain") != -1 or mname.find("forge") != -1
		)
		var is_steel_or_brass := (not is_dragon_body) and (not is_dragon_gold) and (not is_dark_iron) and (
			mname.find("metal") != -1 or mname.find("steel") != -1 or mname.find("blade") != -1
			or mname.find("armor") != -1 or mname.find("helm") != -1 or mname.find("brass") != -1
			or mname.find("gold") != -1 or mname.find("buckle") != -1 or mname.find("ring") != -1
		)
		var is_glass_or_water := (
			mname.find("glass") != -1 or mname.find("window") != -1 or mname.find("water") != -1
			or mname.find("eye") != -1
		)
		# IMPORTANT: Legacy glTF ORM textures (roughness_texture / metallic_texture) multiply against
		# bmat.roughness & bmat.metallic, causing mirror-white IBL blowouts in Forward+. Clear packed
		# ORM maps on blown-out metallic/dragon/iron surfaces so our stylized PBR values take effect!
		if is_dragon_body:
			# Canon Golden Dragon: sculpted satin obsidian scales + leathery backlit wing membrane with rim sheen
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.emission_texture = null
			var is_wing := mname.find("wing") != -1 or mname.find("membrane") != -1
			bmat.albedo_color = Color(0.15, 0.14, 0.165) if is_wing else Color(0.145, 0.15, 0.175)
			bmat.metallic = 0.12 if is_wing else 0.16
			bmat.roughness = 0.38 if is_wing else 0.35
			bmat.metallic_specular = 0.42
			bmat.normal_scale = minf(bmat.normal_scale, 0.60)
			bmat.emission_enabled = false
			bmat.emission = Color.BLACK
			bmat.emission_energy_multiplier = 0.0
			if is_wing and bmat is StandardMaterial3D:
				var smat_w := bmat as StandardMaterial3D
				smat_w.rim_enabled = true
				smat_w.rim = 0.30
				smat_w.rim_tint = 0.45
				smat_w.backlight_enabled = true
				smat_w.backlight = Color(0.32, 0.20, 0.10)
		elif is_dragon_gold:
			# Brushed metallic royal-gold filigree catching real directional highlights (never flat yellow paint!)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.emission_texture = null
			bmat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			bmat.albedo_color = Color(0.88, 0.66, 0.22)
			bmat.metallic = 0.90
			bmat.roughness = 0.28
			bmat.metallic_specular = 0.55
			bmat.emission_enabled = false
			bmat.emission = Color.BLACK
			bmat.emission_energy_multiplier = 0.0
		elif is_lantern_glass:
			# Warm buttery-yellow glowing street lantern panes triggering selective screen-bloom halation (>1.35 HDR)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.albedo_color = Color(1.0, 0.88, 0.44)
			bmat.metallic = 0.0
			bmat.roughness = 0.20
			bmat.metallic_specular = 0.18
			bmat.emission_enabled = true
			bmat.emission = Color(1.0, 0.82, 0.32)
			bmat.emission_energy_multiplier = 3.20
		elif is_dark_iron:
			# Forged dark gunmetal wrought iron catching metallic edge highlights (never flat #000 silhouette!)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.albedo_color = Color(0.18, 0.185, 0.195)
			bmat.metallic = 0.58
			bmat.roughness = 0.42
			bmat.metallic_specular = 0.44
		elif is_steel_or_brass:
			# Watchman helmet, halberd, buckles: weathered warm-grey steel / antique brass (zero toy-blue chrome!)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			if mname.find("brass") != -1 or mname.find("gold") != -1 or mname.find("buckle") != -1:
				bmat.albedo_color = Color(0.60, 0.45, 0.18)
				bmat.metallic = 0.48
				bmat.roughness = 0.46
			else:
				bmat.albedo_color = Color(0.28, 0.27, 0.26)
				bmat.metallic = 0.18
				bmat.roughness = 0.56
			bmat.metallic_specular = 0.18
		elif not is_glass_or_water:
			# Also catch any unnamed high-metallic surface from Blender exports
			if bmat.metallic > 0.35:
				bmat.metallic_texture = null
				bmat.roughness_texture = null
				bmat.metallic = 0.30
				bmat.roughness = maxf(bmat.roughness, 0.58)
				bmat.albedo_color = bmat.albedo_color.darkened(0.35)
				bmat.metallic_specular = minf(bmat.metallic_specular, 0.22)
			else:
				# Clear legacy glTF ORM roughness maps on matte surfaces so low green-channel values
				# cannot multiply roughness down to plastic/cellophane glare in Forward+!
				bmat.metallic_texture = null
				bmat.roughness_texture = null
				bmat.metallic = 0.0
				bmat.roughness = maxf(bmat.roughness, 0.86)
				bmat.metallic_specular = minf(bmat.metallic_specular, 0.14)
		if mname.find("roof") != -1 or mname.find("slate") != -1 or mname.find("shingle") != -1 or mname.find("thatch") != -1 or mname.find("terracotta") != -1:
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.metallic = 0.0
			bmat.roughness = maxf(bmat.roughness, 0.88)
			bmat.metallic_specular = minf(bmat.metallic_specular, 0.12)
			if mname.find("terracotta") != -1 and bmat.albedo_color.is_equal_approx(Color.WHITE):
				# Quiet weathered Flemish dusty clay roof tiles (matches reference restraint!)
				bmat.albedo_color = Color(0.54, 0.49, 0.46)
		elif mname.find("shutter") != -1:
			if bmat.albedo_color.is_equal_approx(Color.WHITE):
				bmat.albedo_color = Color(0.60, 0.66, 0.58)
		elif mname.find("keg") != -1 or mname.find("powder") != -1 or mname.find("crimson") != -1:
			# Calm neon fire-engine red powder kegs & tunics into weathered earthy Venetian crimson
			bmat.albedo_color = bmat.albedo_color * Color(0.68, 0.60, 0.56)
		if mname.find("wool") != -1 or mname.find("linen") != -1 or mname.find("coat") != -1 or mname.find("tunic") != -1 or mname.find("burlap") != -1:
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.metallic = 0.0
			bmat.roughness = 0.90
			bmat.metallic_specular = 0.10
			if (mname.find("burlap") != -1 or mname.find("linen") != -1) and bmat.albedo_color.get_luminance() > 0.72:
				bmat.albedo_color = bmat.albedo_color * Color(0.78, 0.74, 0.68)
		elif mname.find("leather") != -1 or mname.find("cuirass") != -1 or mname.find("boot") != -1 or mname.find("saddle") != -1 or mname.find("belt") != -1:
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.metallic = 0.0
			bmat.roughness = 0.76
			bmat.metallic_specular = 0.15
			if mname.find("cuirass") != -1:
				bmat.albedo_color = Color(0.54, 0.41, 0.30)
		if bmat.emission_enabled and mname.find("window") == -1 and mname.find("flame") == -1 and mname.find("ember") == -1:
			bmat.emission_energy_multiplier = minf(bmat.emission_energy_multiplier, 0.55)
		if mname.find("haircard") != -1 or mname.find("hair_card") != -1 or mname.find("hair") != -1:
			bmat.roughness_texture = null
			bmat.metallic_texture = null
			bmat.metallic = 0.0
			bmat.roughness = 0.78
			bmat.metallic_specular = 0.14
			if mname.find("haircard") != -1 or mname.find("hair_card") != -1:
				bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				bmat.alpha_scissor_threshold = 0.34
				bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif mname.find("foliage") != -1 or mname.find("leaf") != -1 or mname.find("ivy") != -1:
			bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			bmat.alpha_scissor_threshold = 0.44
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			bmat.roughness = maxf(bmat.roughness, 0.76)
			bmat.metallic_specular = 0.12
		elif mname.find("bunting") != -1 or mname.find("membrane") != -1 or mname.find("wing") != -1:
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif mname.find("awning") != -1 or mname.find("canvas") != -1 or mname.find("canopy") != -1 or mname.find("cloth") != -1:
			bmat.roughness_texture = null
			bmat.metallic_texture = null
			bmat.roughness = maxf(bmat.roughness, 0.94)
			bmat.metallic_specular = minf(bmat.metallic_specular, 0.08)
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			if bmat.albedo_color.is_equal_approx(Color.WHITE):
				# Sun-bleached dusty wine-red & muted cream matte canvas (matches reference!)
				bmat.albedo_color = Color(0.56, 0.52, 0.49)
			if bmat is StandardMaterial3D:
				var smat_c := bmat as StandardMaterial3D
				smat_c.backlight_enabled = true
				smat_c.backlight = Color(0.70, 0.48, 0.34)
		elif mname.find("skin") != -1 or mname.find("face") != -1 or mname.find("flesh") != -1 or mname.find("blush") != -1 or mname.find("lip") != -1:
			bmat.roughness_texture = null
			bmat.metallic_texture = null
			bmat.roughness = 0.74
			bmat.metallic = 0.0
			bmat.metallic_specular = 0.16
			if bmat is StandardMaterial3D and RenderingServer.get_rendering_device() != null:
				var smat_s := bmat as StandardMaterial3D
				smat_s.subsurf_scatter_enabled = true
				smat_s.subsurf_scatter_strength = 0.22
				smat_s.subsurf_scatter_skin_mode = true
		if mname.find("rope") != -1 or mname.find("hemp") != -1:
			bmat.roughness_texture = null
			bmat.metallic_texture = null
			bmat.metallic = 0.0
			bmat.roughness = 0.94
			bmat.metallic_specular = 0.06
		elif mname.find("oak") != -1 or mname.find("timber") != -1 or mname.find("wood") != -1 or mname.find("plank") != -1:
			# Lift dark linear oak textures so stall counters, crates, carts & well beams show warm grain in shadow
			if bmat.albedo_texture != null and bmat.albedo_color.is_equal_approx(Color.WHITE):
				bmat.albedo_color = Color(1.42, 1.32, 1.20)
		elif mname.find("stone_masonry") != -1 or mname.find("cobble") != -1:
			if is_bridge:
				# World-space triplanar UVs tuned so bridge parapet stone, piers, roadway & quay walls match!
				bmat.uv1_triplanar = true
				bmat.uv1_world_triplanar = true
				if mname.find("cobble") != -1:
					bmat.uv1_scale = Vector3(0.21, 0.21, 0.21)
					# Match the rich warm golden-brown sandstone contrast of the adjoining plaza cobbles
					bmat.albedo_color = Color(0.84, 0.71, 0.56)
					bmat.roughness = 0.66
					bmat.metallic_specular = 0.28
					bmat.normal_scale = 1.35
			elif bmat.albedo_texture != null and bmat.albedo_color.is_equal_approx(Color.WHITE):
				bmat.albedo_color = Color(1.26, 1.19, 1.10)
		elif mname.find("brick") != -1:
			if bmat.albedo_texture != null and bmat.albedo_color.is_equal_approx(Color.WHITE):
				# Subtle russet desaturation so brick reads weathered Venetian clay instead of loud tomato-red
				bmat.albedo_color = Color(1.06, 1.02, 0.98)
		# Dark reflective recessed medieval leaded glass catching subtle sky sheen (never opaque peanut-butter fills!)
		if mname.find("window") != -1:
			bmat.roughness_texture = null
			bmat.metallic_texture = null
			bmat.albedo_color = Color(0.08, 0.075, 0.075) if bmat.albedo_texture != null else Color(0.06, 0.06, 0.065)
			bmat.roughness = 0.12
			bmat.metallic = 0.08
			bmat.metallic_specular = 0.56
			bmat.emission_enabled = false
			bmat.emission_energy_multiplier = 0.0

		if can_pool:
			_shared_mat_pool[pool_key] = bmat
		mi.set_surface_override_material(s, bmat)


func has_static_collider(root: Node) -> bool:
	if root is StaticBody3D:
		return true
	for child in root.get_children():
		if has_static_collider(child):
			return true
	return false


func ensure_static_collider(root: Node3D, fallback_size: Vector3, center_offset: Vector3 = Vector3.ZERO) -> void:
	if has_static_collider(root):
		return
	var sb := StaticBody3D.new()
	sb.name = "FallbackCollider"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = fallback_size
	cs.shape = box
	cs.position = center_offset
	sb.add_child(cs)
	root.add_child(sb)


func load_texture(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename] as Texture2D
	var res_path := TEX_DIR + filename
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[filename] = tex
	return tex


func make_pbr_material(tex_prefix: String, uv_scale: Vector3 = Vector3(4.0, 4.0, 4.0), roughness_val: float = 0.85, normal_scale: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.uv1_scale = uv_scale
	mat.roughness = maxf(roughness_val, 0.86)
	mat.metallic = 0.0
	mat.metallic_specular = 0.10
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var alb := load_texture(tex_prefix + "_albedo.png")
	if alb != null:
		mat.albedo_texture = alb
	var nrm := load_texture(tex_prefix + "_normal.png")
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = normal_scale
	return mat
