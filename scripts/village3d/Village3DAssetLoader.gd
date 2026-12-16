class_name Village3DAssetLoader
extends RefCounted

## Loads Blender-exported .glb assets and PBR textures for the Full-3D Village PoC.
## Uses Godot's imported PackedScene cache when available, with GLTFDocument fallback.

const MODEL_DIR := "res://assets/models/village_poc/"
const TEX_DIR := "res://assets/models/village_poc/textures/"

var _scene_cache: Dictionary = {}
var _tex_cache: Dictionary = {}


func instantiate_glb(asset_name: String) -> Node3D:
	var res_path := MODEL_DIR + asset_name + ".glb"
	var instance: Node3D = null

	if ResourceLoader.exists(res_path):
		if not _scene_cache.has(asset_name):
			var packed := load(res_path) as PackedScene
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

	_configure_meshes(instance)
	return instance


func _configure_meshes(root: Node) -> void:
	for child in root.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_configure_meshes(child)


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
	mat.roughness = roughness_val
	var alb := load_texture(tex_prefix + "_albedo.png")
	if alb != null:
		mat.albedo_texture = alb
	var rgh := load_texture(tex_prefix + "_rough.png")
	if rgh != null:
		mat.roughness_texture = rgh
	var nrm := load_texture(tex_prefix + "_normal.png")
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = normal_scale
	return mat
