class_name CharacterRigWrapper3D
extends RefCounted

## Modular 3D Character & Prop Loader with graceful procedural fallback and
## BoneAttachment3D equipment hooks (RightHand for knife/rope knot, Head for hats).
##
## Lookup priority for characters:
##   1. res://assets/3d/characters/<ai_slug>.glb   (Mixamo / Rigify rigged AI 3D asset)
##   2. Existing Village3DAssetLoader fallback     (e.g. char_boy_3d / char_villager_3d)
##
## Automatically upgrades skin & fabric StandardMaterial3D roughness + Forward+
## subsurface scattering so even procedural fallbacks respond warmly to golden-hour light.

const AI_CHARACTER_DIR := "res://assets/3d/characters/"
const AI_PROP_DIR := "res://assets/3d/props/"
const AI_EQUIPMENT_DIR := "res://assets/3d/equipment/"

const RIGHT_HAND_BONES := [
	"mixamorig:RightHand",
	"RightHand",
	"HandR",
	"Hand_R",
	"hand.R",
	"DEF-hand.R",
	"Wrist_R",
]

const LEFT_HAND_BONES := [
	"mixamorig:LeftHand",
	"LeftHand",
	"HandL",
	"Hand_L",
	"hand.L",
	"DEF-hand.L",
	"Wrist_L",
]

const HEAD_BONES := [
	"mixamorig:Head",
	"Head",
	"head",
	"DEF-head",
	"Skull",
]

var visual_root: Node3D = null
var skeleton: Skeleton3D = null
var anim_player: AnimationPlayer = null
var using_external_glb: bool = false
var sockets: Dictionary = {}


func load_character(asset_loader, ai_slug: String, fallback_asset_name: String) -> Node3D:
	using_external_glb = false
	visual_root = null
	sockets.clear()

	# 1. Try external rigged .glb in assets/3d/characters/
	if not ai_slug.is_empty():
		var ext_path := AI_CHARACTER_DIR + ai_slug + ".glb"
		visual_root = _try_instantiate_path(ext_path)
		if visual_root != null:
			using_external_glb = true

	# 2. Graceful fallback to existing procedural/baked character asset
	if visual_root == null and asset_loader != null:
		visual_root = asset_loader.instantiate_glb(fallback_asset_name)

	if visual_root == null:
		visual_root = _build_emergency_fallback()

	_upgrade_character_materials(visual_root)
	skeleton = _find_skeleton(visual_root)
	anim_player = _find_animation_player(visual_root)
	_setup_equipment_sockets()
	return visual_root


static func load_prop_or_fallback(asset_loader, ai_prop_slug: String, fallback_asset_name: String) -> Node3D:
	if not ai_prop_slug.is_empty():
		var ext_path := AI_PROP_DIR + ai_prop_slug + ".glb"
		var ext_node := _try_instantiate_path(ext_path)
		if ext_node != null:
			return ext_node
	if asset_loader != null and not fallback_asset_name.is_empty():
		return asset_loader.instantiate_glb(fallback_asset_name)
	return null


func get_socket(slot_name: String) -> Node3D:
	return sockets.get(slot_name, null) as Node3D


func attach_equipment(slot_name: String, item: Node3D, local_offset: Vector3 = Vector3.ZERO, local_rot_deg: Vector3 = Vector3.ZERO) -> bool:
	var sock := get_socket(slot_name)
	if sock == null or item == null:
		return false
	clear_equipment(slot_name)
	item.position = local_offset
	item.rotation_degrees = local_rot_deg
	sock.add_child(item)
	return true


func attach_equipment_glb(slot_name: String, equip_slug: String, local_offset: Vector3 = Vector3.ZERO, local_rot_deg: Vector3 = Vector3.ZERO) -> bool:
	var ext_path := AI_EQUIPMENT_DIR + equip_slug + ".glb"
	var item := _try_instantiate_path(ext_path)
	if item == null:
		return false
	return attach_equipment(slot_name, item, local_offset, local_rot_deg)


func clear_equipment(slot_name: String) -> void:
	var sock := get_socket(slot_name)
	if sock == null:
		return
	for ch in sock.get_children():
		ch.queue_free()


func _setup_equipment_sockets() -> void:
	if visual_root == null:
		return
	sockets["RightHand"] = _create_bone_socket("RightHandSocket", RIGHT_HAND_BONES, Vector3(0.28, 0.92, 0.14))
	sockets["LeftHand"] = _create_bone_socket("LeftHandSocket", LEFT_HAND_BONES, Vector3(-0.28, 0.92, 0.14))
	sockets["Head"] = _create_bone_socket("HeadSocket", HEAD_BONES, Vector3(0.0, 1.56, 0.0))


func _create_bone_socket(socket_name: String, candidate_bones: Array, fallback_pos: Vector3) -> Node3D:
	if skeleton != null:
		var matched_bone := _match_bone_name(skeleton, candidate_bones)
		if not matched_bone.is_empty():
			var ba := BoneAttachment3D.new()
			ba.name = socket_name
			ba.bone_name = matched_bone
			skeleton.add_child(ba)
			return ba

	# Fallback Node3D anchor when mesh has no matching skeleton bone
	var anchor := Node3D.new()
	anchor.name = socket_name
	anchor.position = fallback_pos
	visual_root.add_child(anchor)
	return anchor


func _match_bone_name(skel: Skeleton3D, candidates: Array) -> String:
	for cand in candidates:
		var idx := skel.find_bone(str(cand))
		if idx != -1:
			return skel.get_bone_name(idx)
	# Fuzzy case-insensitive suffix match (handles custom Mixamo/Rigify prefixes)
	var bcount := skel.get_bone_count()
	for i in range(bcount):
		var bname := skel.get_bone_name(i)
		var bl := bname.to_lower()
		for cand in candidates:
			var cl := str(cand).to_lower()
			if bl == cl or bl.ends_with(cl):
				return bname
	return ""


func _upgrade_character_materials(root: Node) -> void:
	var has_rd := DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null
	for child in root.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					var mat := mi.get_active_material(s)
					if not (mat is StandardMaterial3D):
						continue
					var smat := mat as StandardMaterial3D
					smat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					if using_external_glb:
						# World-harmonized stylized PBR integration: match Flemish golden-hour gamut,
						# low world specular budget (0.16), baked Cycles ORM-Red AO, and subtle warm rim wrap
						# so hero characters sit natively inside the town lighting instead of popping like stickers!
						smat.metallic_specular = minf(smat.metallic_specular, 0.16)
						if smat.roughness_texture != null:
							smat.ao_enabled = true
							smat.ao_texture = smat.roughness_texture
							smat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
							smat.ao_light_affect = 0.58
						else:
							smat.roughness = maxf(smat.roughness, 0.78)
						smat.albedo_color = smat.albedo_color * Color(0.90, 0.87, 0.82)
						smat.rim_enabled = true
						smat.rim = 0.08
						smat.rim_tint = 0.60
						continue
					var mname := smat.resource_name.to_lower()
					if mname.find("skin") != -1 or mname.find("face") != -1 or mname.find("head") != -1:
						smat.roughness_texture = null
						smat.metallic_texture = null
						smat.roughness = 0.74
						smat.metallic = 0.0
						smat.metallic_specular = 0.16
						if has_rd:
							smat.subsurf_scatter_enabled = true
							smat.subsurf_scatter_strength = 0.22
							smat.subsurf_scatter_skin_mode = true
					elif mname.find("cloth") != -1 or mname.find("tunic") != -1 or mname.find("coat") != -1 or mname.find("cloak") != -1 or mname.find("shirt") != -1:
						smat.roughness = maxf(smat.roughness, 0.84)
						smat.metallic_specular = minf(smat.metallic_specular, 0.28)
					elif mname.find("leather") != -1 or mname.find("boot") != -1 or mname.find("belt") != -1:
						smat.roughness = clampf(smat.roughness, 0.56, 0.74)
		_upgrade_character_materials(child)


static func _try_instantiate_path(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var packed := load(res_path) as PackedScene
		if packed != null:
			return packed.instantiate() as Node3D

	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(abs_path, state) == OK:
			return gltf.generate_scene(state) as Node3D
	return null


func _find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	if root is Skeleton3D:
		return root as Skeleton3D
	for c in root.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for c in root.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


func _build_emergency_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "FallbackCharacter"
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.24
	cap.height = 1.45
	body.mesh = cap
	body.position = Vector3(0.0, 0.725, 0.0)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "fallback_cloth"
	mat.albedo_color = Color(0.24, 0.42, 0.26)
	mat.roughness = 0.86
	body.material_override = mat
	root.add_child(body)
	return root
