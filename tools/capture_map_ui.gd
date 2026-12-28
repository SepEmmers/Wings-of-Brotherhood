extends Node

## Reusable Forward+ UI Screenshot Capture Runner for the [M] RDR2+GTA6 Map Menu.
## Invoked via: Godot --windowed --resolution 1280x720 --audio-driver Dummy --path . -- --capture-map-ui

var _main = null
var _frame: int = 0
var _out_dir: String = "tools/audit_shots"


func start(main_node) -> void:
	_main = main_node
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out_dir))

	# Seed realistic Chapter 2 open-world story state so all Wave A4 wax-seal families render
	GameState.init_brabant_sandbox()
	GameState.story_chapter = 2
	GameState.city_heat = 42.0
	GameState.free_travel_unlocked = true
	GameState.discover_lead("ch1_copper_boiler")
	GameState.discover_lead("ch1_prize_bull")
	GameState.discover_lead("ch1_dymphna_stones")
	GameState.discover_lead("ch1_windmill_rig")
	GameState.discover_lead("chain_lazy_hendrik")
	GameState.discover_lead("ch1_finale_weir")
	GameState.discover_lead("ch2_leie_toll")
	GameState.discover_lead("chain_ghent_printer")
	GameState.discover_lead("ch2_bruges_charter")
	GameState.discover_lead("ch2_finale_gravensteen")
	GameState.complete_caper("copper_boiler_heist")
	GameState.complete_story_beat("ch1_finale_weir")
	GameState.record_secret_discovery("secret_sunken_bell")
	GameState.record_secret_discovery("secret_wet_cellar")
	GameState.record_secret_discovery("corridor_b_bartel_wreck")
	GameState.add_map_pin(Vector2(1015.0, 795.0), "campfire")

	if _main.ui != null:
		if "title_panel" in _main.ui and _main.ui.title_panel != null:
			_main.ui.title_panel.visible = false
		if _main.ui.has_method("hide_all_overlays"):
			_main.ui.hide_all_overlays()
		var mp = _main.ui.map_panel
		if mp != null:
			mp.set_player_global_location(Vector2(1140.0, 910.0), "brabant_fens", {
				"facing": Vector2(-0.85, -0.52),
				"camera_yaw": 0.55,
			})
			mp.visible = true
			mp.on_open()
			# Shot 1: Full Realm Overview (Flanders -> Brabant -> Meuse) + Waypoint + Wanted Aura + Dossier
			mp.target_cam_center = Vector2(1160.0, 790.0)
			mp.cam_center_world = mp.target_cam_center
			mp.target_zoom = 0.96
			mp.map_zoom = 0.96
			mp.waypoint_world_pos = Vector2(872.0, 558.0)
			mp.selected_caper_id = "ch2_finale_gravensteen"
			mp.refresh()


func _process(_delta: float) -> void:
	_frame += 1
	if _main == null or _main.ui == null or _main.ui.map_panel == null:
		return
	var mp = _main.ui.map_panel
	if _frame == 6:
		_save_shot("map_01_realm_overview.png")
		# Shot 2: Brabant Mill-Weir & Corridor B Closeup with Left Index Drawer OPEN
		mp.toggle_index_drawer()
		mp.target_cam_center = Vector2(1110.0, 885.0)
		mp.cam_center_world = mp.target_cam_center
		mp.target_zoom = 2.35
		mp.map_zoom = 2.35
		mp.selected_caper_id = "corridor_b_bartel_wreck"
		mp.refresh()
	elif _frame == 12:
		_save_shot("map_02_brabant_index_closeup.png")
		# Shot 3: Deep Town Blueprint Zoom into Ghent (Korenlei, Graslei, Gravensteen Keep)
		mp.toggle_index_drawer()
		mp.target_cam_center = Vector2(905.0, 598.0)
		mp.cam_center_world = mp.target_cam_center
		mp.target_zoom = 3.2
		mp.map_zoom = 3.2
		mp.selected_caper_id = "chain_ghent_printer"
		mp.refresh()
	elif _frame == 18:
		_save_shot("map_03_ghent_townplan.png")
		print("MAP_UI_CAPTURE_PASS=3")
		get_tree().quit(0)


func _save_shot(fname: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var abs_path := ProjectSettings.globalize_path("res://" + _out_dir + "/" + fname)
	img.save_png(abs_path)
	print("CAPTURED: " + abs_path)
