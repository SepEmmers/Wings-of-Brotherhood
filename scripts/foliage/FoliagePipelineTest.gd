extends Node3D

## Self-contained Flight-Ready Foliage Pipeline Showcase (Godot 4.3 Forward+):
## - Rolling hillside terrain matched 1:1 with GPU heightmap, normal, albedo, biome, and macro canopy AO maps
## - FlightGrassRing3D (camera-following GPUParticles3D ring, 1 draw call, 3 clumps/cell, 80m AGL cutoff)
## - ChunkedGrassSpawner3D (16x16m MultiMesh fallback toggleable live via [G])
## - ChunkedTreeSpawner3D (32m near chunks + 128m HLOD mega-chunks, 6-tri Cross+Cap shadow proxies,
##   trimmed 8-vertex Hemispherical Octahedral Impostors with coverage-preserving mipmaps)
## - Controls: WASD + RMB Look | E/Q Up/Down | Shift Fast | [F] Toggle Ground/Aerial Demo Flight
##   [G] Toggle GPU Ring vs Chunked MultiMesh | [1/2/3] Afternoon/Sunset/Night | [H] Alpha-Hash Fade

const GoldenHourEnvScript := preload("res://scripts/3d/golden_hour_environment.gd")
const TerrainSamplerScript := preload("res://scripts/foliage/FoliageTerrainSampler.gd")
const FlightGrassRingScript := preload("res://scripts/foliage/FlightGrassRing3D.gd")
const ChunkedGrassSpawnerScript := preload("res://scripts/foliage/ChunkedGrassSpawner3D.gd")
const ChunkedTreeSpawnerScript := preload("res://scripts/foliage/ChunkedTreeSpawner3D.gd")

var _env_rig
var _sampler
var _cam: Camera3D
var _grass_ring
var _grass_spawner
var _tree_spawner
var _stats_label: Label
var _yaw: float = -0.55
var _pitch: float = -0.22
var _use_alpha_hash: bool = false
var _use_gpu_ring: bool = true
var _aerial_demo: bool = false
var _mouse_look: bool = false
var _base_stats_line: String = ""
var _tree_stats_line: String = ""
var _mm_stats_line: String = ""
var _test_dd_origin: Vector3 = Vector3.ZERO
var _test_dd_intensity: float = 0.0
var _test_dd_ring_r: float = 0.0
var _test_dd_max_r: float = 22.0


func _ready() -> void:
	_env_rig = GoldenHourEnvScript.new()
	_env_rig.build(self)
	_env_rig.apply_mood("afternoon")

	_sampler = TerrainSamplerScript.create_rolling_hills_sampler(96.0)
	var maps: Dictionary = _sampler.bake_terrain_maps(192)

	_tree_spawner = ChunkedTreeSpawnerScript.new()
	_tree_spawner.name = "ChunkedTreeSpawner3D"
	_tree_spawner.world_bounds_min = Vector2(-88.0, -88.0)
	_tree_spawner.world_bounds_size = Vector2(176.0, 176.0)
	_tree_spawner.chunk_size = 32.0
	_tree_spawner.mega_chunk_size = 128.0
	_tree_spawner.scatter_count = 72
	_tree_spawner.lod0_end = 76.0
	_tree_spawner.lod1_end = 148.0
	_tree_spawner.impostor_end = 520.0
	_tree_spawner.shadow_max_distance = 160.0
	add_child(_tree_spawner)
	var t_stats: Dictionary = _tree_spawner.rebuild_editor_forest(_sampler)

	# Collect tree positions to bake Macro Canopy AO directly into the hillside terrain shader
	var tree_pts: Array[Vector2] = []
	for ch in _tree_spawner.find_children("TreeNearChunk_*", "Node3D", true, false):
		tree_pts.append(Vector2((ch as Node3D).position.x, (ch as Node3D).position.z))
	var canopy_ao: Texture2D = TerrainSamplerScript.bake_canopy_ao_map(
		tree_pts, _sampler.world_min, _sampler.world_size, 128, 10.5
	)
	_build_hillside_terrain(_sampler, maps, canopy_ao)

	_use_gpu_ring = (RenderingServer.get_rendering_device() != null and DisplayServer.get_name() != "headless")

	_grass_ring = FlightGrassRingScript.new()
	_grass_ring.name = "FlightGrassRing3D"
	_grass_ring.grid_rows = 30
	_grass_ring.grid_spacing = 1.50
	_grass_ring.clumps_per_cell = 3
	_grass_ring.blades_per_clump = 3
	_grass_ring.clump_radius = 0.78
	_grass_ring.wildflower_chance = 0.16
	_grass_ring.clover_patch_density = 0.62
	_grass_ring.max_ring_distance = 175.0
	_grass_ring.fade_start = 132.0
	_grass_ring.fade_end = 175.0
	_grass_ring.altitude_cutoff_agl = 95.0
	var r_stats: Dictionary = _grass_ring.configure_from_maps(maps, _sampler.height_cb)
	add_child(_grass_ring)

	_grass_spawner = ChunkedGrassSpawnerScript.new()
	_grass_spawner.name = "ChunkedGrassSpawner3D"
	_grass_spawner.world_bounds_min = Vector2(-92.0, -92.0)
	_grass_spawner.world_bounds_size = Vector2(184.0, 184.0)
	_grass_spawner.chunk_size = 16.0
	_grass_spawner.clump_cell_size = 3.0
	_grass_spawner.clumps_per_cell = 3
	_grass_spawner.instances_per_clump = 9
	_grass_spawner.clump_radius = 0.90
	_grass_spawner.wildflower_chance = 0.14
	_grass_spawner.clover_patch_density = 0.58
	_grass_spawner.fade_start = 60.0
	_grass_spawner.fade_end = 86.0
	_grass_spawner.visibility_range_end = 94.0
	_grass_spawner.altitude_cutoff_agl = 80.0
	add_child(_grass_spawner)
	var g_stats: Dictionary = _grass_spawner.bake_from_sampler(_sampler, Callable(), Callable(), maps)

	_sync_grass_mode()

	_cam = Camera3D.new()
	_cam.name = "FlightPreviewCamera"
	_cam.fov = 52.0
	_cam.far = 900.0
	_cam.position = Vector3(-16.0, _sampler.sample_height(-16.0, 26.0) + 5.2, 26.0)
	add_child(_cam)
	_cam.current = true
	_apply_camera_rotation()

	_mm_stats_line = "%d inst / %d chunks" % [int(g_stats.get("total_instances", 0)), int(g_stats.get("chunks", 0))]
	_tree_stats_line = "HLOD Trees: %d trees | %d near (32m) + %d distant mega-chunks (128m) | %d shadow tris (6/tree)" % [
		int(t_stats.get("trees", 0)),
		int(t_stats.get("near_chunks", 0)),
		int(t_stats.get("hlod_mega_chunks", 0)),
		int(t_stats.get("shadow_triangles", 0)),
	]
	_refresh_stats_line(r_stats)
	_build_hud()
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	if args.has("--bench-presets"):
		_run_preset_benchmark()
	elif args.has("--bench-foliage"):
		_run_benchmark()
	elif args.has("--capture-foliage-test"):
		_run_capture_sequence()


func _refresh_stats_line(r_stats: Dictionary) -> void:
	_base_stats_line = (
		"Preset: [%s] | GPU LOD Clipmap: %d particles (%d DCs, %d max tris -> %dm) | MultiMesh: %s\n%s" % [
			str(r_stats.get("quality", "high")).to_upper(),
			int(r_stats.get("gpu_particles", 0)),
			int(r_stats.get("draw_calls", 5)),
			int(r_stats.get("max_triangles", 0)),
			int(round(float(r_stats.get("max_distance_m", 175.0)))),
			_mm_stats_line,
			_tree_stats_line,
		]
	)


func _run_preset_benchmark() -> void:
	for preset in FlightGrassRingScript.QUALITY_ORDER:
		var st: Dictionary = _grass_ring.set_quality_preset(preset)
		_refresh_stats_line(st)
		for _i in range(12):
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		var frames := 30
		for _i in range(frames):
			await get_tree().process_frame
		var avg_ms := (float(Time.get_ticks_usec() - t0) / 1000.0) / float(frames)
		var fps := 1000.0 / maxf(avg_ms, 0.001)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("PRESET_BENCH [%s]: avg_ms=%.2f fps=%.1f primitives=%d max_tris=%d reach=%dm" % [
			preset.to_upper(), avg_ms, fps, prims, int(st.get("max_triangles", 0)), int(round(float(st.get("max_distance_m", 175.0))))
		])
	# Also trigger a visible radial downdraft gust in front of camera and capture mid-ripple frame!
	_grass_ring.set_quality_preset("high")
	_trigger_test_downdraft()
	for _i in range(14):
		await get_tree().process_frame
	var img_dd := get_viewport().get_texture().get_image()
	img_dd.save_png("tools/audit_shots/foliage_downdraft_ripple.png")
	print("CAPTURED: tools/audit_shots/foliage_downdraft_ripple.png")
	get_tree().quit(0)


func _trigger_test_downdraft() -> void:
	var fwd := -_cam.global_transform.basis.z
	var target_xz := Vector2(_cam.position.x, _cam.position.z) + Vector2(fwd.x, fwd.z).normalized() * 14.0
	var gy: float = _sampler.sample_height(target_xz.x, target_xz.y)
	_test_dd_origin = Vector3(target_xz.x, gy, target_xz.y)
	_test_dd_intensity = 1.55
	_test_dd_ring_r = 1.2
	_test_dd_max_r = 22.0


func _run_benchmark() -> void:
	# Warm up pipeline & shaders
	for _i in range(15):
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var frames := 40
	for _i in range(frames):
		await get_tree().process_frame
	var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms := dt_ms / float(frames)
	var avg_fps := 1000.0 / maxf(avg_ms, 0.001)
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	print("BENCH_GROUND: avg_ms=%.2f fps=%.1f draw_calls=%d primitives=%d objects=%d" % [avg_ms, avg_fps, dc, prims, objs])

	# Aerial check (145m AGL)
	_cam.position = Vector3(-18.0, 145.0, 58.0)
	_pitch = -0.92
	_yaw = -0.25
	_apply_camera_rotation()
	for _i in range(10):
		await get_tree().process_frame
	var t1 := Time.get_ticks_usec()
	for _i in range(frames):
		await get_tree().process_frame
	var dt_air := float(Time.get_ticks_usec() - t1) / 1000.0
	var air_ms := dt_air / float(frames)
	var air_fps := 1000.0 / maxf(air_ms, 0.001)
	var dc_air := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims_air := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("BENCH_AERIAL: avg_ms=%.2f fps=%.1f draw_calls=%d primitives=%d" % [air_ms, air_fps, dc_air, prims_air])
	get_tree().quit(0)


func _run_capture_sequence() -> void:
	for _i in range(6):
		await get_tree().process_frame
	var img_ground := get_viewport().get_texture().get_image()
	img_ground.save_png("tools/audit_shots/foliage_test_ground.png")
	print("CAPTURED: tools/audit_shots/foliage_test_ground.png")

	# Climb to 145m aerial overflight to verify altitude cutoff, HLOD mega-chunks, & canopy AO
	_aerial_demo = true
	_cam.position = Vector3(-18.0, 145.0, 58.0)
	_pitch = -0.92
	_yaw = -0.25
	_apply_camera_rotation()
	for _i in range(6):
		await get_tree().process_frame
	var img_air := get_viewport().get_texture().get_image()
	img_air.save_png("tools/audit_shots/foliage_test_aerial.png")
	print("CAPTURED: tools/audit_shots/foliage_test_aerial.png")
	get_tree().quit(0)


func _sync_grass_mode() -> void:
	if _grass_ring != null:
		_grass_ring.set_process(_use_gpu_ring)
		_grass_ring.visible = _use_gpu_ring
		_grass_ring.emitting = _use_gpu_ring
	if _grass_spawner != null:
		_grass_spawner.set_process(not _use_gpu_ring)
		_grass_spawner.visible = not _use_gpu_ring


func _build_hillside_terrain(sampler, maps: Dictionary, canopy_ao: Texture2D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 72
	var nz := 72
	var x0: float = sampler.world_min.x
	var z0: float = sampler.world_min.y
	var sx: float = sampler.world_size.x
	var sz: float = sampler.world_size.y

	var grid: Array = []
	for iz in range(nz + 1):
		var vz := float(iz) / float(nz)
		var z: float = z0 + vz * sz
		var row: Array = []
		for ix in range(nx + 1):
			var ux := float(ix) / float(nx)
			var x: float = x0 + ux * sx
			var y: float = sampler.sample_height(x, z)
			var n: Vector3 = sampler.sample_normal(x, z, 0.55)
			row.append([Vector3(x, y, z), Vector2(ux, vz), n])
		grid.append(row)

	for iz in range(nz):
		for ix in range(nx):
			var a = grid[iz][ix]
			var b = grid[iz][ix + 1]
			var c = grid[iz + 1][ix + 1]
			var d = grid[iz + 1][ix]
			for v in [a, b, c, a, c, d]:
				st.set_normal(v[2])
				st.set_uv(v[1])
				st.add_vertex(v[0])

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D tex_alb : source_color, filter_linear;
uniform sampler2D tex_ao : filter_linear;
varying vec3 v_wp;
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 col = texture(tex_alb, UV).rgb;
	float ao = texture(tex_ao, UV).r;
	float cam_d = distance(INV_VIEW_MATRIX[3].xyz, v_wp);
	float dt = smoothstep(20.0, 68.0, cam_d);
	if (dt > 0.001) {
		float clov_n = vnoise(v_wp.xz * 0.088 + vec2(4.2, 11.7));
		float flw_n = vnoise(v_wp.xz * 0.078 + vec2(19.4, -7.3));
		float sp_n = vnoise(v_wp.xz * 0.052 + vec2(-12.1, 8.6));
		float grain = vnoise(v_wp.xz * 2.65);
		float aerial_soften = 1.0 - smoothstep(95.0, 185.0, cam_d) * 0.45;
		vec3 sunlit = col * vec3(1.10, 1.13, 0.96);
		sunlit = mix(sunlit, col * vec3(0.84, 1.20, 0.76), smoothstep(0.46, 0.74, clov_n) * 0.24);
		float fw = smoothstep(0.52, 0.80, flw_n) * smoothstep(0.35, 0.88, grain) * 0.15 * aerial_soften;
		vec3 fcol = (sp_n < 0.34) ? vec3(0.96, 0.94, 0.84) : ((sp_n < 0.64) ? vec3(0.94, 0.78, 0.20) : ((sp_n < 0.83) ? vec3(0.54, 0.62, 0.90) : vec3(0.84, 0.24, 0.16)));
		sunlit = mix(sunlit, fcol, fw);
		col = mix(col, sunlit, dt);
	}
	ALBEDO = col * mix(1.0, ao, 0.85);
	ROUGHNESS = 0.92;
	SPECULAR = 0.14;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tex_alb", maps["albedo_map"])
	mat.set_shader_parameter("tex_ao", canopy_ao)

	var mi := MeshInstance3D.new()
	mi.name = "HillsideTerrain"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_stats_label = Label.new()
	_stats_label.position = Vector2(16, 16)
	_stats_label.add_theme_font_size_override("font_size", 14)
	_stats_label.add_theme_color_override("font_color", Color(0.98, 0.95, 0.84))
	_stats_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_stats_label.add_theme_constant_override("shadow_offset_x", 1)
	_stats_label.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_stats_label)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_look = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _mouse_look else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _mouse_look:
		_yaw -= event.relative.x * 0.0032
		_pitch = clampf(_pitch - event.relative.y * 0.0032, -1.48, 1.35)
		_apply_camera_rotation()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_env_rig.apply_mood("afternoon")
			KEY_2:
				_env_rig.apply_mood("sunset")
			KEY_3:
				_env_rig.apply_mood("night")
			KEY_G:
				_use_gpu_ring = not _use_gpu_ring
				_sync_grass_mode()
			KEY_F:
				_aerial_demo = not _aerial_demo
				if _aerial_demo:
					_cam.position = Vector3(-18.0, 145.0, 58.0)
					_pitch = -0.92
					_yaw = -0.25
				else:
					_cam.position = Vector3(-16.0, _sampler.sample_height(-16.0, 26.0) + 5.2, 26.0)
					_pitch = -0.22
					_yaw = -0.55
				_apply_camera_rotation()
			KEY_H:
				_use_alpha_hash = not _use_alpha_hash
				var gm: ShaderMaterial = _grass_spawner.get_active_material()
				if gm != null:
					gm.set_shader_parameter("use_alpha_hash_fade", _use_alpha_hash)
				if _grass_ring != null:
					_grass_ring.set_alpha_hash_fade(_use_alpha_hash)
			KEY_P:
				if _grass_ring != null:
					var order: Array[String] = FlightGrassRingScript.QUALITY_ORDER
					var cur: String = _grass_ring.get_quality_preset()
					var nxt := order[(order.find(cur) + 1) % order.size()]
					var st: Dictionary = _grass_ring.set_quality_preset(nxt)
					_refresh_stats_line(st)
			KEY_B:
				_trigger_test_downdraft()


func _process(delta: float) -> void:
	if _cam == null:
		return
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): dir -= _cam.global_transform.basis.z
	if Input.is_key_pressed(KEY_S): dir += _cam.global_transform.basis.z
	if Input.is_key_pressed(KEY_A): dir -= _cam.global_transform.basis.x
	if Input.is_key_pressed(KEY_D): dir += _cam.global_transform.basis.x
	if Input.is_key_pressed(KEY_E): dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q): dir -= Vector3.UP
	if dir.length_squared() > 0.0001:
		var spd := 48.0 if Input.is_key_pressed(KEY_SHIFT) else 14.0
		_cam.position += dir.normalized() * spd * delta

	if _test_dd_intensity > 0.002:
		_test_dd_ring_r += 18.0 * delta
		var prog := clampf(_test_dd_ring_r / _test_dd_max_r, 0.0, 1.0)
		_test_dd_intensity = maxf(0.0, _test_dd_intensity - delta * (1.05 + prog * 1.45))
		if prog >= 1.0:
			_test_dd_intensity = 0.0
	var dd_state := {
		"origin": _test_dd_origin,
		"max_radius": _test_dd_max_r,
		"intensity": _test_dd_intensity,
		"ring_radius": _test_dd_ring_r,
		"ring_width": 4.2,
		"hover_wash": _test_dd_intensity * 0.45,
	}
	if _grass_ring != null:
		_grass_ring.update_actors(Vector3(0.0, -100.0, 0.0), _test_dd_origin, 1.0, dd_state)
	if _grass_spawner != null:
		_grass_spawner.update_actors(Vector3(0.0, -100.0, 0.0), _test_dd_origin, 1.0, dd_state)

	if _stats_label != null:
		var gy: float = _sampler.sample_height(_cam.position.x, _cam.position.z)
		var agl := maxf(0.0, _cam.position.y - gy)
		var grass_mode := "GPU LOD Clipmap (5 DCs)" if _use_gpu_ring else "Chunked MultiMesh (16m)"
		var agl_lim := float(_grass_ring.altitude_cutoff_agl) if _grass_ring != null else 95.0
		var grass_state := "CULLED (>%dm AGL)" % int(round(agl_lim)) if agl >= agl_lim else "ACTIVE"
		_stats_label.text = (
			"Flight-Ready Foliage Pipeline (Forward+) | FPS: %d | AGL: %.1fm | Grass: %s [%s]\n" % [Engine.get_frames_per_second(), agl, grass_mode, grass_state]
			+ _base_stats_line + "\n"
			+ "WASD+RMB Fly | E/Q Alt | [P] Quality Preset | [B] Dragon Downdraft Gust | [F] Aerial | [G] Mode | [1/2/3] Mood | [H] Fade"
		)


func _apply_camera_rotation() -> void:
	_cam.rotation = Vector3(_pitch, _yaw, 0.0)
