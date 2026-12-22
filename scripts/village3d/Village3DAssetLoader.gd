class_name Village3DAssetLoader
extends RefCounted

## Loads Blender-exported .glb assets and PBR textures for the Full-3D Village PoC.
## Automatically configures glTF vertex-color AO multiply and crisp alpha-scissor foliage
## materials for Godot 4.3 gl_compatibility.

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
			var mi := child as MeshInstance3D
			# Hide collision-only proxies if GLTFDocument runtime fallback ever leaves them as MeshInstance3D
			if str(mi.name).to_lower().ends_with("-colonly"):
				mi.visible = false
				continue
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_configure_mesh_materials(mi)
		_configure_meshes(child)


func _configure_mesh_materials(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	var scount := mesh.get_surface_count()
	for s in range(scount):
		var mat := mi.get_active_material(s)
		if not (mat is BaseMaterial3D):
			continue
		var bmat := mat as BaseMaterial3D
		# Enable glTF Vertex Color AO multiply whenever the surface carries vertex colors
		var has_vcol := false
		if mesh is ArrayMesh:
			var fmt := (mesh as ArrayMesh).surface_get_format(s)
			has_vcol = (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0
		if has_vcol:
			bmat.vertex_color_use_as_albedo = true
			bmat.vertex_color_is_srgb = true

		# Use crisp linear+anisotropic filtering on 3D PBR textures & hair cards (never 2D Nearest!)
		bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

		# Ensure alpha-cutout foliage & realistic hair cards use crisp alpha scissor & double-sided rendering
		var mname := bmat.resource_name.to_lower()
		var is_dragon_gold := mname.find("dragon") != -1 and (mname.find("gold") != -1 or mname.find("ember") != -1)
		var is_dragon_body := (not is_dragon_gold) and (
			mname.find("dragon") != -1 or mname.find("scale") != -1 or mname.find("obsidian") != -1
			or mname.find("horn") != -1 or mname.find("claw") != -1 or mname.find("membrane") != -1
			or mname.find("ventral") != -1
		)
		var is_dark_iron := (not is_dragon_body) and (not is_dragon_gold) and (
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
			# Canon Golden Dragon: deep matte-satin obsidian scales & dark wing leather (zero cool-sky Fresnel!)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.albedo_color = Color(0.04, 0.042, 0.05) if mname.find("wing") == -1 else Color(0.06, 0.052, 0.045)
			bmat.metallic = 0.06
			bmat.roughness = 0.72
			bmat.metallic_specular = 0.14
			bmat.emission_enabled = false
		elif is_dragon_gold:
			# Antique royal-gold filigree & wing spars (warm metallic gold, never self-lit canary yellow)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.albedo_color = Color(0.72, 0.52, 0.14)
			bmat.metallic = 0.48
			bmat.roughness = 0.44
			bmat.metallic_specular = 0.30
			bmat.emission_enabled = false
		elif is_dark_iron:
			# Unified dark charcoal matte wrought iron (lantern post + cap, hoops, crate brackets, wall anchors)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			bmat.albedo_color = Color(0.07, 0.072, 0.08)
			bmat.metallic = 0.18
			bmat.roughness = 0.68
			bmat.metallic_specular = 0.16
			if mname.find("glow") != -1 and bmat.emission_enabled:
				bmat.albedo_color = Color(0.92, 0.78, 0.44)
				bmat.emission = Color(0.95, 0.74, 0.34)
				bmat.emission_energy_multiplier = 0.35
		elif is_steel_or_brass:
			# Watchman helmet, halberd, buckles: weathered warm-grey steel / brass (zero cool-blue chrome!)
			bmat.albedo_texture = null
			bmat.metallic_texture = null
			bmat.roughness_texture = null
			if mname.find("brass") != -1 or mname.find("gold") != -1 or mname.find("buckle") != -1:
				bmat.albedo_color = Color(0.58, 0.44, 0.18)
				bmat.metallic = 0.42
				bmat.roughness = 0.50
			else:
				bmat.albedo_color = Color(0.24, 0.24, 0.25)
				bmat.metallic = 0.28
				bmat.roughness = 0.58
			bmat.metallic_specular = 0.20
		elif not is_glass_or_water:
			# Also catch any unnamed high-metallic surface from Blender exports
			if bmat.metallic > 0.35:
				bmat.metallic_texture = null
				bmat.roughness_texture = null
				bmat.metallic = 0.30
				bmat.roughness = maxf(bmat.roughness, 0.58)
				bmat.albedo_color = bmat.albedo_color.darkened(0.35)
			else:
				bmat.metallic = 0.0
				bmat.roughness = maxf(bmat.roughness, 0.78)
				bmat.metallic_specular = minf(bmat.metallic_specular, 0.22)
		if mname.find("roof") != -1 or mname.find("slate") != -1 or mname.find("shingle") != -1 or mname.find("thatch") != -1:
			bmat.metallic_texture = null
			bmat.metallic = 0.0
			bmat.roughness = maxf(bmat.roughness, 0.86)
			bmat.metallic_specular = minf(bmat.metallic_specular, 0.16)
		if bmat.emission_enabled and mname.find("window") == -1 and mname.find("flame") == -1 and mname.find("ember") == -1:
			bmat.emission_energy_multiplier = minf(bmat.emission_energy_multiplier, 0.55)
		if mname.find("haircard") != -1 or mname.find("hair_card") != -1:
			bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			bmat.alpha_scissor_threshold = 0.34
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			bmat.roughness = maxf(bmat.roughness, 0.70)
			bmat.metallic_specular = 0.14
		elif mname.find("foliage") != -1 or mname.find("leaf") != -1 or mname.find("ivy") != -1:
			bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			bmat.alpha_scissor_threshold = 0.44
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			bmat.roughness = maxf(bmat.roughness, 0.72)
		elif mname.find("bunting") != -1 or mname.find("membrane") != -1 or mname.find("wing") != -1:
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif mname.find("awning") != -1 or mname.find("canvas") != -1 or mname.find("canopy") != -1 or mname.find("cloth") != -1:
			bmat.roughness = maxf(bmat.roughness, 0.92)
			bmat.metallic_specular = minf(bmat.metallic_specular, 0.25)
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			if bmat is StandardMaterial3D:
				var smat_c := bmat as StandardMaterial3D
				smat_c.backlight_enabled = true
				smat_c.backlight = Color(0.92, 0.62, 0.42)
		elif mname.find("skin") != -1 or mname.find("face") != -1 or mname.find("flesh") != -1:
			bmat.roughness = clampf(bmat.roughness, 0.62, 0.78)
			bmat.metallic = 0.0
			bmat.metallic_specular = 0.32
			if bmat is StandardMaterial3D and RenderingServer.get_rendering_device() != null:
				var smat_s := bmat as StandardMaterial3D
				smat_s.subsurf_scatter_enabled = true
				smat_s.subsurf_scatter_strength = 0.24
				smat_s.subsurf_scatter_skin_mode = true
		# Daytime windows: dark recessed leaded glass (never blazing cream/white bulbs!)
		if mname.find("window") != -1:
			bmat.albedo_color = Color(0.11, 0.09, 0.08)
			bmat.roughness = 0.36
			bmat.metallic = 0.0
			bmat.metallic_specular = 0.20
			bmat.emission_enabled = false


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
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
